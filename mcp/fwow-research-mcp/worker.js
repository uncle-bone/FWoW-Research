/**
 * FWoW Research MCP server - a Cloudflare Worker (streamable HTTP, stateless).
 *
 * Serves read-only access to https://github.com/uncle-bone/FWoW-Research (branch main):
 * research notes, data sets and the wow-forever-kb mirror (items, quests, loot).
 *
 * Endpoint: POST https://fwow-research-mcp.unclebone.workers.dev/mcp
 * Methods: initialize, ping, tools/list, tools/call. No auth, public data only.
 * Also serves GET /mcp as an SSE stream (for older HTTP+SSE clients) and answers POST with SSE when the client asks for it.
 * search_repo uses the sharded word index in docs/search/ (see tools/build_search_index.py).
 */

const REPO = "uncle-bone/FWoW-Research";
const BRANCH = "main";
const RAW = `https://raw.githubusercontent.com/${REPO}/${BRANCH}/`;
const MANIFEST = "docs/manifest.json";
const MAX_FETCH_BYTES = 30 * 1024 * 1024;
const MAX_OUT_CHARS = 48000;
const BINARY_EXT = /\.(db|sqlite|sqlite3|png|jpe?g|gif|webp|zip|gz|7z|rar|pdf|exe|dll|bin|woff2?|ttf|ico)$/i;
const CLASSES = ["warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid"];
const KB = "data/wow-forever-kb/";
const SERVER_INFO = { name: "fwow-research", version: "1.2.1" };

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, GET, OPTIONS",
  "access-control-allow-headers": "content-type, authorization, mcp-protocol-version, accept, mcp-session-id",
  "access-control-expose-headers": "mcp-session-id",
  "access-control-max-age": "86400",
};

class ToolError extends Error {}

function clamp(n, lo, hi, dflt) {
  const v = Number.isFinite(Number(n)) ? Math.trunc(Number(n)) : dflt;
  return Math.max(lo, Math.min(hi, v));
}

function isSafePath(path) {
  return typeof path === "string" && path.length > 0 && path.length < 400 &&
    !path.startsWith("/") && !path.includes("..") && !path.includes("\\") && !path.startsWith("~");
}

function normPath(path) {
  return String(path || "").trim().replace(/^\/+/, "").replace(/^\.\//, "");
}

async function rawText(ctx, path, maxBytes = MAX_FETCH_BYTES) {
  if (!isSafePath(path)) throw new ToolError(`invalid path: ${JSON.stringify(path)}`);
  const url = RAW + path.split("/").map(encodeURIComponent).join("/");
  const cache = caches.default;
  const key = new Request(url);
  try {
    const hit = await cache.match(key);
    if (hit) return await hit.text();
  } catch (e) { /* cache unavailable: fall through to network */ }
  const res = await fetch(url, {
    headers: { "user-agent": "fwow-research-mcp/1.0", "accept": "text/plain, application/json, */*" },
    cf: { cacheTtl: 600, cacheEverything: true },
  });
  if (res.status === 404) throw new ToolError(`file not found in the repository: ${path}`);
  if (!res.ok) throw new ToolError(`could not read ${path}: HTTP ${res.status}`);
  const len = Number(res.headers.get("content-length") || 0);
  if (len > maxBytes) throw new ToolError(`${path} is ${(len / 1e6).toFixed(1)} MB; the limit for text reading is ${(maxBytes / 1e6).toFixed(0)} MB`);
  const body = await res.text();
  try {
    ctx.waitUntil(cache.put(key, new Response(body, {
      headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=1800" },
    })));
  } catch (e) { /* ignore cache errors */ }
  return body;
}

async function loadManifest(ctx) {
  const text = await rawText(ctx, MANIFEST, 5 * 1024 * 1024);
  return JSON.parse(text);
}

// Count newlines in text[a,b) without slicing.
function countNewlines(text, a, b) {
  let n = 0;
  for (let i = a; i < b; i++) if (text.charCodeAt(i) === 10) n++;
  return n;
}

function totalLines(text) {
  if (!text.length) return 0;
  let n = text.split("\n").length;
  if (text.endsWith("\n")) n--;
  return n;
}

// Return {text, first, last, total, more} for lines [start, start+maxLines) and <= maxChars characters.
function sliceLines(text, startLine, maxLines, maxChars) {
  const len = text.length;
  let pos = 0;
  let line = 1;
  while (line < startLine && pos < len) {
    const nl = text.indexOf("\n", pos);
    if (nl === -1) { pos = len; break; }
    pos = nl + 1;
    line++;
  }
  if (pos >= len) return null;
  const out = [];
  let chars = 0;
  let last = startLine - 1;
  while (out.length < maxLines && pos < len) {
    let nl = text.indexOf("\n", pos);
    if (nl === -1) nl = len;
    let end = nl;
    if (end > pos && text.charCodeAt(end - 1) === 13) end--;
    let piece = text.slice(pos, end);
    if (piece.length > Math.max(200, maxChars - chars)) piece = piece.slice(0, Math.max(200, maxChars - chars)) + " ...[line cut]";
    if (chars + piece.length > maxChars && out.length > 0) break;
    out.push(`${line}: ${piece}`);
    chars += piece.length + 4;
    last = line;
    pos = nl + 1;
    line++;
  }
  const total = len <= 3e6 ? totalLines(text) : null;
  return { text: out.join("\n"), first: startLine, last, total, more: last < (total ?? Infinity) || pos < len };
}

const SEARCH_DIR = "docs/search/";

async function rawBytes(ctx, path, maxBytes = 12 * 1024 * 1024) {
  if (!isSafePath(path)) throw new ToolError(`invalid path: ${JSON.stringify(path)}`);
  const url = RAW + path.split("/").map(encodeURIComponent).join("/");
  const cache = caches.default;
  const key = new Request(url);
  try {
    const hit = await cache.match(key);
    if (hit) return new Uint8Array(await hit.arrayBuffer());
  } catch (e) { /* cache unavailable */ }
  const res = await fetch(url, {
    headers: { "user-agent": "fwow-research-mcp/1.2", "accept": "*/*" },
    cf: { cacheTtl: 600, cacheEverything: true },
  });
  if (res.status === 404) throw new ToolError(`file not found in the repository: ${path}`);
  if (!res.ok) throw new ToolError(`could not read ${path}: HTTP ${res.status}`);
  const len = Number(res.headers.get("content-length") || 0);
  if (len > maxBytes) throw new ToolError(`${path} is too big for the search index (${(len / 1e6).toFixed(1)} MB)`);
  const buf = await res.arrayBuffer();
  try {
    ctx.waitUntil(cache.put(key, new Response(buf, {
      headers: { "content-type": "application/octet-stream", "cache-control": "public, max-age=1800" },
    })));
  } catch (e) { /* ignore cache errors */ }
  return new Uint8Array(buf);
}

async function gunzipBytes(bytes) {
  if (typeof DecompressionStream === "undefined") throw new ToolError("this runtime cannot decompress gzip");
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

// Decode one shard: repeated [tokenLen varint][token][count varint][id delta varints]. Keeps only wanted tokens.
function decodeShard(bytes, wanted) {
  const out = new Map();
  const dec = new TextDecoder("utf-8");
  const n = bytes.length;
  let i = 0;
  const readVar = () => {
    let r = 0, s = 0;
    for (;;) {
      const b = bytes[i++];
      r += (b & 0x7f) * Math.pow(2, s);
      if (!(b & 0x80)) return r;
      s += 7;
    }
  };
  while (i < n) {
    const tl = readVar();
    const tok = dec.decode(bytes.subarray(i, i + tl));
    i += tl;
    const cnt = readVar();
    let prev = 0;
    const keep = !wanted || wanted.has(tok);
    const ids = keep ? new Array(cnt) : null;
    for (let k = 0; k < cnt; k++) {
      prev += readVar();
      if (keep) ids[k] = prev;
    }
    if (keep) out.set(tok, ids);
  }
  return out;
}

function queryTokens(q) {
  const raw = String(q || "").toLowerCase();
  const toks = raw.match(/[a-z0-9]{2,40}/g) || [];
  // A longer alphanumeric run is not in the index (words over 40 characters were skipped).
  const tooLong = (raw.match(/[a-z0-9]{41,}/g) || []);
  return { toks: [...new Set(toks)], tooLong };
}

/* ------------------------------ tools ------------------------------ */

async function toolListFiles(ctx, args) {
  const mani = await loadManifest(ctx);
  const path = normPath(args.path);
  const prefix = path && !path.endsWith("/") ? path + "/" : path;
  const recursive = !!args.recursive;
  const limit = clamp(args.limit, 1, 500, 200);
  const files = mani.files || [];
  const under = files.filter((f) => f[0].startsWith(prefix));
  const header = `Repository ${REPO} (branch ${BRANCH}). Manifest built ${mani.generated_utc}. ` +
    `Files in the repo: ${mani.file_count} (${(mani.total_bytes / 1e6).toFixed(1)} MB)`;
  const omitted = mani.omitted && Object.keys(mani.omitted).length
    ? "\nNot in the manifest (served directly): " + Object.entries(mani.omitted).map(([k, v]) => `${k} (${v} files)`).join(", ")
    : "";
  if (!under.length) {
    return `${header}${omitted}\n\nNo files under "${path || "/"}". Use list_files with an empty path to see the top level.`;
  }
  if (recursive) {
    const shown = under.slice(0, limit);
    const lines = shown.map((f) => `- ${f[0]}  (${f[1]} bytes${f[2] ? `, ${f[2]} lines` : ""})`);
    return `${header}${omitted}\n\n${prefix || "(root)"}: ${under.length} files\n` + lines.join("\n") +
      (under.length > limit ? `\n... and ${under.length - limit} more (narrow the path or raise limit)` : "");
  }
  const folders = new Map();
  const direct = [];
  for (const f of under) {
    const rest = f[0].slice(prefix.length);
    const i = rest.indexOf("/");
    if (i === -1) direct.push(f);
    else {
      const name = rest.slice(0, i) + "/";
      const cur = folders.get(name) || { count: 0, bytes: 0 };
      cur.count++;
      cur.bytes += f[1];
      folders.set(name, cur);
    }
  }
  const out = [`${header}${omitted}`, "", `Folder: ${prefix || "(root)"}`];
  for (const [name, info] of [...folders].sort()) out.push(`- ${name}  (${info.count} files, ${(info.bytes / 1e6).toFixed(2)} MB)`);
  const shown = direct.slice(0, limit);
  for (const f of shown) out.push(`- ${f[0].slice(prefix.length)}  (${f[1]} bytes${f[2] ? `, ${f[2]} lines` : ""})`);
  if (direct.length > shown.length) out.push(`... and ${direct.length - shown.length} more files`);
  if (folders.size) out.push("", "Use recursive=true or a folder path to list a subfolder.");
  return out.join("\n");
}

async function toolReadFile(ctx, args) {
  const path = normPath(args.path);
  if (!path) throw new ToolError("path is required");
  if (BINARY_EXT.test(path)) throw new ToolError(`${path} is a binary file; read_file returns text only`);
  const start = clamp(args.start_line, 1, 100000000, 1);
  const maxLines = clamp(args.max_lines, 1, 400, 200);
  const text = await rawText(ctx, path);
  const sl = sliceLines(text, start, maxLines, MAX_OUT_CHARS);
  const size = text.length;
  if (!sl) return `${path}: ${size} bytes. There is no line ${start} (the file has fewer lines).`;
  const total = sl.total != null ? `${sl.total} lines` : "many lines";
  const head = `# ${path} (${size} bytes, ${total}) - showing lines ${sl.first}-${sl.last}`;
  const tail = sl.more ? `\n... more lines follow. Call read_file again with start_line=${sl.last + 1}.` : "";
  return head + "\n" + sl.text + tail;
}

async function toolSearchFile(ctx, args) {
  const path = normPath(args.path);
  const q = String(args.query ?? "");
  if (!path) throw new ToolError("path is required");
  if (!q) throw new ToolError("query is required");
  if (BINARY_EXT.test(path)) throw new ToolError(`${path} is a binary file`);
  const limit = clamp(args.limit, 1, 100, 20);
  const text = await rawText(ctx, path);
  const low = text.toLowerCase();
  const needle = q.toLowerCase();
  const matches = [];
  let idx = 0;
  let lineNo = 1;
  let countedTo = 0;
  while (matches.length < limit) {
    const at = low.indexOf(needle, idx);
    if (at === -1) break;
    lineNo += countNewlines(text, countedTo, at);
    countedTo = at;
    let ls = text.lastIndexOf("\n", at) + 1;
    let le = text.indexOf("\n", at);
    if (le === -1) le = text.length;
    let line = text.slice(ls, le).replace(/\r$/, "");
    if (line.length > 500) line = line.slice(0, 500) + " ...[cut, use read_file for the full line]";
    matches.push(`${lineNo}: ${line}`);
    idx = le + 1;
    if (idx <= countedTo) idx = countedTo + 1;
  }
  const totalMatches = matches.length;
  if (!totalMatches) return `${path}: no line contains ${JSON.stringify(q)} (case-insensitive).`;
  const more = idx < text.length && low.indexOf(needle, idx) !== -1;
  return `${path}: lines containing ${JSON.stringify(q)} (case-insensitive, up to ${limit} shown${more ? ", more may follow" : ""})\n` + matches.join("\n");
}

async function toolQueryJsonl(ctx, args) {
  const path = normPath(args.path);
  const field = args.field ? String(args.field) : "";
  const value = args.value !== undefined && args.value !== null ? String(args.value) : "";
  const limit = clamp(args.limit, 1, 50, 10);
  if (!path) throw new ToolError("path is required");
  const text = await rawText(ctx, path);
  const out = [];
  let matched = 0;
  let chars = 0;
  const valueLow = value.toLowerCase();
  const check = (rec) => {
    if (!field) return true;
    const v = rec[field];
    if (v === undefined || v === null) return false;
    if (!value) return true;
    if (typeof v === "string") return v.toLowerCase().includes(valueLow);
    if (typeof v === "number" || typeof v === "boolean") return String(v) === value || String(v) === valueLow;
    return JSON.stringify(v).toLowerCase().includes(valueLow);
  };
  const consider = (rec) => {
    if (!check(rec)) return false;
    matched++;
    if (out.length < limit) {
      const s = JSON.stringify(rec);
      if (chars + s.length > MAX_OUT_CHARS && out.length > 0) return true;
      out.push(s);
      chars += s.length + 1;
    }
    return true;
  };
  if (/\.json$/i.test(path)) {
    const parsed = JSON.parse(text);
    const arr = Array.isArray(parsed) ? parsed : [parsed];
    for (const rec of arr) {
      if (rec && typeof rec === "object" && consider(rec) && out.length >= limit) break;
      if (matched >= 100000) break;
    }
  } else {
    let pos = 0;
    const len = text.length;
    while (pos < len) {
      let nl = text.indexOf("\n", pos);
      if (nl === -1) nl = len;
      if (nl > pos) {
        const line = text.slice(pos, nl);
        // Cheap prefilter before JSON.parse when a value is given.
        if (!value || line.toLowerCase().includes(valueLow)) {
          let rec;
          try { rec = JSON.parse(line); } catch (e) { rec = null; }
          if (rec && typeof rec === "object") {
            consider(rec);
            if (out.length >= limit) break;
          }
        }
      }
      pos = nl + 1;
    }
  }
  const desc = field ? `${field}${value ? " ~ " + JSON.stringify(value) : " (any)"}` : "first records";
  if (!matched) {
    return `${path}: no record matches ${desc}.\nTip: call query_jsonl without field or value to see a few example records and their field names.`;
  }
  return `${path}: ${matched} record(s) match ${desc}; showing ${out.length}\n` + out.join("\n");
}

async function toolSearchRepo(ctx, args) {
  const query = String(args.query ?? "").trim();
  if (!query) throw new ToolError("query is required: text to find across all repository files");
  const limit = clamp(args.limit, 1, 60, 20);
  const maxFiles = clamp(args.max_files, 1, 12, 6);
  const folder = normPath(args.path);

  const { toks, tooLong } = queryTokens(query);
  if (tooLong.length) throw new ToolError(`word too long for the index: ${tooLong[0].slice(0, 50)}...`);
  if (!toks.length) throw new ToolError("query needs at least one word of two or more letters or digits");

  const metaText = await rawText(ctx, SEARCH_DIR + "index.json", 5 * 1024 * 1024);
  const meta = JSON.parse(metaText);

  // Load only the shards for the first two letters of each query word.
  const byPrefix = new Map();
  for (const t of toks) {
    const p = t.slice(0, 2);
    if (!byPrefix.has(p)) byPrefix.set(p, new Set());
    byPrefix.get(p).add(t);
  }
  const lists = new Map();
  for (const [prefix, set] of byPrefix) {
    const sm = meta.shards && meta.shards[prefix];
    if (!sm) { for (const t of set) lists.set(t, null); continue; }
    let bytes = await rawBytes(ctx, SEARCH_DIR + "shards/" + sm.file, 12 * 1024 * 1024);
    if (sm.file.endsWith(".gz")) bytes = await gunzipBytes(bytes);
    const found = decodeShard(bytes, set);
    for (const t of set) lists.set(t, found.get(t) || null);
  }

  const missing = toks.filter((t) => !lists.get(t));
  const foundLine = toks.filter((t) => lists.get(t)).map((t) => `${t}: ${lists.get(t).length} files`).join(", ");
  if (missing.length) {
    return `search_repo ${JSON.stringify(query)}: no file in the repository contains the word(s): ${missing.join(", ")}.` +
      (foundLine ? `\nWords that do exist (${foundLine}).` : "") +
      `\nThe index covers ${meta.file_count} text files (built ${meta.built_utc}). Check the spelling, try fewer words, or use search_file on one file.`;
  }

  // Intersect the file lists, starting with the shortest list.
  const ordered = toks.map((t) => ({ t, ids: lists.get(t) })).sort((a, b) => a.ids.length - b.ids.length);
  const base = ordered[0].ids;
  const others = ordered.slice(1).map((x) => new Set(x.ids));
  let cand = others.length ? base.filter((id) => others.every((s) => s.has(id))) : base.slice();

  const filesText = await rawText(ctx, SEARCH_DIR + "files.txt", 8 * 1024 * 1024);
  const files = filesText.split("\n");
  if (folder) {
    const pre = folder.endsWith("/") ? folder : folder + "/";
    cand = cand.filter((id) => files[id] && files[id].startsWith(pre));
  }
  const scope = folder ? ` under "${folder}"` : "";
  if (!cand.length) {
    const counts = ordered.map((x) => `${x.t}: ${x.ids.length} files`).join(", ");
    return `search_repo ${JSON.stringify(query)}: no single file${scope} contains all the words at once (${counts}).\n` +
      `Try fewer words, or search one of the data files with query_jsonl or search_file.`;
  }

  // Prefer notes, README and data markdown pages over tool code and big structured data files.
  const rank = (id) => {
    const p = files[id] || "";
    const low = p.toLowerCase();
    const side = /^(mcp|docs|tests|tools|\.github)\//.test(low) ? 1 : 0;
    const structured = /\.(json|jsonl|csv)$/.test(low) ? 1 : 0;
    return side * 2000000 + structured * 1000000 + p.length;
  };
  cand.sort((a, b) => rank(a) - rank(b) || a - b);

  const phrase = query.toLowerCase().replace(/\s+/g, " ");
  const scan = cand.slice(0, maxFiles);
  const matches = [];
  const fallback = [];
  let scanned = 0;
  for (const id of scan) {
    const path = files[id];
    if (!path) continue;
    let text;
    try { text = await rawText(ctx, path); } catch (e) { continue; }
    scanned++;
    const lines = text.split("\n");
    for (let i = 0; i < lines.length && matches.length < limit; i++) {
      const line = lines[i];
      const low = line.toLowerCase();
      if (low.includes(phrase)) {
        const at = Math.max(0, low.indexOf(phrase) - 60);
        let snippet = line.slice(at, at + 360).trim();
        if (at > 0) snippet = "..." + snippet;
        if (at + 360 < line.length) snippet += "...";
        matches.push(`${path}:${i + 1}: ${snippet}`);
      } else if (fallback.length < limit && toks.length > 1 && toks.every((t) => low.includes(t))) {
        let snippet = line.trim();
        if (snippet.length > 360) snippet = snippet.slice(0, 360) + "...";
        fallback.push(`${path}:${i + 1}: ${snippet}`);
      }
    }
    if (matches.length >= limit) break;
  }
  const shown = matches.length ? matches : fallback;
  const how = matches.length ? "matching lines" : "lines with all the words (in any order)";
  const head = `search_repo ${JSON.stringify(query)}: ${cand.length} file(s)${scope} contain all the words ` +
    `(${toks.join(", ")}); scanned ${scanned} of them (index: ${meta.file_count} files, built ${meta.built_utc}).`;
  if (!shown.length) {
    return `${head}\nNo matching line was found in the ${scanned} file(s) scanned. ` +
      (cand.length > scanned ? `${cand.length - scanned} more candidate file(s) were not scanned; add words, set path to narrow the folder, or raise max_files.\n` : "") +
      `Candidate files: ${cand.slice(0, 10).map((id) => files[id]).join(", ")}${cand.length > 10 ? ", ..." : ""}`;
  }
  const tail = (shown.length >= limit || cand.length > scanned)
    ? `\n... more may follow (${cand.length - scanned} candidate file(s) not scanned; set path to a folder, add words, or raise limit / max_files).`
    : "";
  return `${head}\nShowing ${shown.length} ${how}:\n` + shown.join("\n") + tail;
}

async function toolFindWowItem(ctx, args) {
  const q = String(args.query ?? "").trim();
  if (!q) throw new ToolError("query is required: an item name or an item ID");
  if (/^\d+$/.test(q)) {
    const page = await rawText(ctx, `${KB}ai/item/${q}.md`);
    return `# item ${q}\n` + page;
  }
  const low = q.toLowerCase();
  const letters = low.replace(/^[^a-z0-9]+/, "");
  if (!letters) {
    const page = await rawText(ctx, `${KB}ai/names/0.md`);
    const hits = page.split("\n").filter((l) => l.toLowerCase().includes(low));
    return hits.length ? hits.slice(0, 25).join("\n") : `No item name index match for ${JSON.stringify(q)} in ${KB}ai/names/0.md.`;
  }
  if (letters.length === 1) {
    const page = await rawText(ctx, `${KB}ai/names/${letters}.md`);
    return `Item names that start with "${letters.toUpperCase()}" are split by their first two letters. ` +
      `Call find_wow_item with at least two letters, or read ${KB}ai/names/${letters}.md:\n` + page;
  }
  const prefix = letters.slice(0, 2);
  let page;
  try {
    page = await rawText(ctx, `${KB}ai/names/${prefix}.md`);
  } catch (e) {
    if (e instanceof ToolError && /not found/.test(e.message)) {
      return `No name index page for the first two letters "${prefix}". The index groups item names by their first two letters ` +
        `(see ${KB}ai/names.md links). Check the spelling, or use the item ID with find_wow_item.`;
    }
    throw e;
  }
  const hits = page.split("\n").filter((l) => l.startsWith("- [") && l.toLowerCase().includes(low));
  if (!hits.length) {
    const short = letters.slice(0, 3);
    const alt = page.split("\n").filter((l) => l.startsWith("- [") && l.toLowerCase().includes(short)).slice(0, 10);
    return `No item starting with "${q}" in ${KB}ai/names/${prefix}.md (that page lists names starting with ${prefix.toUpperCase()}).` +
      (alt.length ? `\nClosest names on the page:\n${alt.join("\n")}` : "") +
      `\nThe index only covers the first two letters of item names. Try a fuller name or the item ID.`;
  }
  return `Item names matching ${JSON.stringify(q)} (from ${KB}ai/names/${prefix}.md):\n` + hits.slice(0, 25).join("\n") +
    `\n\nUse read_file on the ai/item/<id>.md path, or find_wow_item with the ID, for stats and every source.`;
}

async function toolWowKbGear(ctx, args) {
  const cls = String(args.class ?? "").trim().toLowerCase();
  const level = Number(args.level);
  const page = String(args.page ?? "gear").toLowerCase();
  if (!CLASSES.includes(cls)) throw new ToolError(`class must be one of: ${CLASSES.join(", ")}`);
  if (!Number.isInteger(level) || level < 1 || level > 60) throw new ToolError("level must be an integer from 1 to 60");
  const rel = page === "quests" ? `${KB}ai/${cls}/${level}-quests.md` : `${KB}ai/${cls}/${level}.md`;
  const text = await rawText(ctx, rel);
  return `# ${rel}\n` + text;
}

async function toolWowKbZone(ctx, args) {
  const name = String(args.name ?? "").trim();
  if (!name) throw new ToolError("name is required: a zone, dungeon or raid name, for example 'Uldaman' or 'Dun Morogh'");
  const slug = name.toLowerCase().replace(/['’]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  const rel = `${KB}ai/zone/${slug}.md`;
  try {
    return `# ${rel}\n` + await rawText(ctx, rel);
  } catch (e) {
    if (e instanceof ToolError && /not found/.test(e.message)) {
      const index = await rawText(ctx, `${KB}ai/zones.md`);
      return `No zone page for "${name}" (tried ${rel}). Here is the list of zones, dungeons and raids:\n` + index;
    }
    throw e;
  }
}

const TOOLS = [
  {
    name: "list_files",
    description: "List files and folders in the uncle-bone/FWoW-Research repository (notes in research/, data in data/, tools, tests, docs, and the wow-forever-kb mirror in data/wow-forever-kb/). Call with no path for the top level.",
    inputSchema: {
      type: "object",
      properties: {
        path: { type: "string", description: "Folder path, for example 'research' or 'data/foreverdb'. Empty for the repository root." },
        recursive: { type: "boolean", description: "true lists every file under the path instead of direct children." },
        limit: { type: "integer", description: "Max files to list (1-500, default 200)." },
      },
    },
  },
  {
    name: "read_file",
    description: "Read a text file from the repository (README, research notes, docs, .jsonl data, markdown pages). Use start_line and max_lines for big files. Examples: 'README.md', 'data/quests.jsonl' (1 record per line), 'data/wow-forever-kb/llms.txt', 'data/wow-forever-kb/ai/item/7717.md'.",
    inputSchema: {
      type: "object",
      properties: {
        path: { type: "string", description: "Path in the repository, for example 'research/addons/README.md'." },
        start_line: { type: "integer", description: "First line to return (1-based, default 1)." },
        max_lines: { type: "integer", description: "How many lines to return (1-400, default 200)." },
      },
      required: ["path"],
    },
  },
  {
    name: "search_file",
    description: "Find lines that contain a text in one text file of the repository (case-insensitive). Good for .jsonl data sets, .md notes and the wow-forever-kb pages. Returns line numbers; use read_file with start_line to see more of a matching line.",
    inputSchema: {
      type: "object",
      properties: {
        path: { type: "string", description: "Path in the repository." },
        query: { type: "string", description: "Text to find (case-insensitive)." },
        limit: { type: "integer", description: "Max matching lines (1-100, default 20)." },
      },
      required: ["path", "query"],
    },
  },
  {
    name: "search_repo",
    description: "Search text across ALL repository files at once (research notes, README, docs, addon source mirrors and data files) with the sharded word index in docs/search/. Use this first when you do not know which file holds something; it returns matching lines with file path and line number. Words are matched case-insensitively; every word must be in the same file; a phrase is matched as written first. Then use read_file on a hit for the full context.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Text to find: one or more words, for example 'Kel Thuzad' or 'Stormwind Brie' or 'GetGain'." },
        path: { type: "string", description: "Optional folder to search in, for example 'research' or 'data/foreverdb'. Empty = whole repository." },
        limit: { type: "integer", description: "Max matching lines to show (1-60, default 20)." },
        max_files: { type: "integer", description: "Max candidate files to open and scan (1-12, default 6)." },
      },
      required: ["query"],
    },
  },
  {
    name: "query_jsonl",
    description: "Filter a .jsonl (one JSON object per line) or .json array file by one field. Example: path 'data/quests.jsonl', field 'name', value 'Defias' finds quests with Defias in the name. Leave field and value empty to see the first example records (to learn the fields). Works for every data file under data/ and data/foreverdb/.",
    inputSchema: {
      type: "object",
      properties: {
        path: { type: "string", description: "Path to a .jsonl or .json file, for example 'data/foreverdb/Items.jsonl'." },
        field: { type: "string", description: "Record field to match, for example 'name' or 'id'. Empty = any record." },
        value: { type: "string", description: "Value to look for: text contains (case-insensitive) or exact number. Empty = any value." },
        limit: { type: "integer", description: "Max records to return (1-50, default 10)." },
      },
      required: ["path"],
    },
  },
  {
    name: "find_wow_item",
    description: "Find a WoW Forever item by name (or item ID) in the wow-forever-kb mirror. By name it searches the name index and returns matching items with IDs; by ID (or after picking an ID) read the item page for stats, drop chances and quest/vendor sources. Prefer this over searching items.json for a single item.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Item name (at least the first two letters, best the full name) or an item ID like 7717." },
      },
      required: ["query"],
    },
  },
  {
    name: "wow_kb_gear",
    description: "Read the wow-forever-kb best-gear page for a class and level (1-60): items per slot with stats, sources and Wowhead links. page 'quests' gives the quests with gear rewards for that level instead.",
    inputSchema: {
      type: "object",
      properties: {
        class: { type: "string", description: `One of: ${CLASSES.join(", ")}` },
        level: { type: "integer", description: "Character level, 1-60." },
        page: { type: "string", enum: ["gear", "quests"], description: "'gear' (default) or 'quests'." },
      },
      required: ["class", "level"],
    },
  },
  {
    name: "wow_kb_zone",
    description: "Read the wow-forever-kb page for one zone, dungeon or raid: bosses, rares and their loot. If the name is not found, it returns the list of zones.",
    inputSchema: {
      type: "object",
      properties: {
        name: { type: "string", description: "Zone, dungeon or raid name, for example 'Uldaman', 'Dungeon', 'Dun Morogh'." },
      },
      required: ["name"],
    },
  },
];

const HANDLERS = {
  list_files: toolListFiles,
  read_file: toolReadFile,
  search_file: toolSearchFile,
  search_repo: toolSearchRepo,
  query_jsonl: toolQueryJsonl,
  find_wow_item: toolFindWowItem,
  wow_kb_gear: toolWowKbGear,
  wow_kb_zone: toolWowKbZone,
};

const INSTRUCTIONS =
  "Read-only access to the FWoW-Research repository (WoW Forever addon research and game data). " +
  "To find where something is, call search_repo with a few words; use list_files to browse, read_file for a file, search_file for one file. Data sets in data/ and data/foreverdb/ are .jsonl " +
  "(one JSON record per line): use query_jsonl with a field and value, or without them to see example records. " +
  "For WoW Forever items use find_wow_item (name then ID); gear questions: wow_kb_gear(class, level) or " +
  "read_file('data/wow-forever-kb/llms.txt') for the full guide. " +
  "Item data is from the game client tables, QuestieDB (GPLv3) and vmangos (GPLv2); credit those sources when you quote them.";

async function callTool(ctx, name, args) {
  const fn = HANDLERS[name];
  if (!fn) return { text: `Unknown tool: ${name}. Available: ${Object.keys(HANDLERS).join(", ")}`, isError: true };
  try {
    const text = await fn(ctx, args && typeof args === "object" ? args : {});
    return { text, isError: false };
  } catch (e) {
    const msg = e instanceof ToolError ? e.message : `internal error: ${e && e.message ? e.message : String(e)}`;
    return { text: `Error: ${msg}`, isError: true };
  }
}

async function handleRpc(ctx, msg) {
  const { id, method, params } = msg || {};
  const isNotification = id === undefined || id === null;
  if (method === "notifications/initialized" || (typeof method === "string" && method.startsWith("notifications/"))) {
    return null; // notification: no response
  }
  const ok = (result) => ({ jsonrpc: "2.0", id, result });
  const fail = (code, message) => ({ jsonrpc: "2.0", id: id ?? null, error: { code, message } });
  try {
    switch (method) {
      case "initialize": {
        const v = params && params.protocolVersion ? params.protocolVersion : "2025-03-26";
        return ok({
          protocolVersion: v,
          capabilities: { tools: { listChanged: false } },
          serverInfo: SERVER_INFO,
          instructions: INSTRUCTIONS,
        });
      }
      case "ping":
        return ok({});
      case "tools/list":
        return ok({ tools: TOOLS });
      case "tools/call": {
        const name = params && params.name;
        const args = (params && params.arguments) || {};
        const r = await callTool(ctx, name, args);
        return ok({ content: [{ type: "text", text: r.text }], isError: r.isError });
      }
      default:
        if (isNotification) return null;
        return fail(-32601, `Method not found: ${method}`);
    }
  } catch (e) {
    if (isNotification) return null;
    return fail(-32603, `Internal error: ${e && e.message ? e.message : String(e)}`);
  }
}

function json(body, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...CORS, ...extraHeaders },
  });
}


function sseHeaders() {
  return {
    "content-type": "text/event-stream; charset=utf-8",
    "cache-control": "no-cache, no-transform",
    ...CORS,
  };
}

// SSE reply for one JSON-RPC message (used by older HTTP+SSE clients).
function sseMessage(payload) {
  return new Response(`event: message\ndata: ${JSON.stringify(payload)}\n\n`, { status: 200, headers: sseHeaders() });
}

// Open SSE stream for GET /mcp: sends an endpoint event (older HTTP+SSE clients) and keeps alive.
function sseStream(request) {
  const enc = new TextEncoder();
  const sid = (crypto.randomUUID && crypto.randomUUID()) || String(Math.random()).slice(2);
  let timer = null;
  const stream = new ReadableStream({
    start(controller) {
      controller.enqueue(enc.encode(`event: endpoint\ndata: /mcp?sessionId=${sid}\n\n`));
      timer = setInterval(() => {
        try { controller.enqueue(enc.encode(": ping\n\n")); } catch (e) { clearInterval(timer); timer = null; }
      }, 20000);
      try {
        if (request.signal) request.signal.addEventListener("abort", () => {
          if (timer) { clearInterval(timer); timer = null; }
          try { controller.close(); } catch (e) {}
        });
      } catch (e) {}
    },
    cancel() { if (timer) { clearInterval(timer); timer = null; } },
  });
  return new Response(stream, { status: 200, headers: sseHeaders() });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (request.method === "GET" && (url.pathname === "/" || url.pathname === "/info")) {
      const lines = [
        "FWoW Research MCP server (Cloudflare Worker, read-only).",
        "",
        `Repository: https://github.com/${REPO}`,
        "MCP endpoint (streamable HTTP, POST JSON-RPC 2.0): /mcp",
        "",
        "Tools: " + TOOLS.map((t) => t.name).join(", "),
        "",
        "Add this URL as a remote MCP server in your client: " + url.origin + "/mcp",
      ];
      return new Response(lines.join("\n") + "\n", {
        headers: { "content-type": "text/plain; charset=utf-8", ...CORS },
      });
    }
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, server: SERVER_INFO, repo: REPO });
    }
    const rpcPaths = new Set(["/mcp", "/", "/sse"]);
    if (!rpcPaths.has(url.pathname)) return json({ error: "not found; POST JSON-RPC to /mcp" }, 404);
    if (request.method === "GET") {
      const accept = (request.headers.get("accept") || "").toLowerCase();
      if (accept.includes("text/event-stream")) return sseStream(request);
      return json({
        ok: true,
        server: SERVER_INFO,
        endpoint: url.origin + "/mcp",
        transport: "streamable HTTP (POST JSON-RPC 2.0; GET with Accept: text/event-stream opens an SSE stream)",
        tools: TOOLS.map((t) => t.name),
      });
    }
    if (request.method !== "POST") {
      return json({ error: "use POST with a JSON-RPC 2.0 body (streamable HTTP)" }, 405, { allow: "POST, GET, OPTIONS" });
    }
    let body;
    try {
      body = await request.json();
    } catch (e) {
      return json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error: body must be JSON" } }, 400);
    }
    const accept = (request.headers.get("accept") || "").toLowerCase();
    const wantsSse = url.searchParams.has("sessionId") ||
      (accept.includes("text/event-stream") && !accept.includes("application/json")) ||
      (accept === "" && url.searchParams.has("sse"));
    if (Array.isArray(body)) {
      const out = [];
      for (const msg of body) {
        const r = await handleRpc(ctx, msg);
        if (r) out.push(r);
      }
      if (!out.length) return new Response(null, { status: 202, headers: CORS });
      return wantsSse ? sseMessage(out.length === 1 ? out[0] : out) : json(out);
    }
    const resp = await handleRpc(ctx, body);
    if (!resp) return new Response(null, { status: 202, headers: CORS });
    return wantsSse ? sseMessage(resp) : json(resp);
  },
};
