// What the game's own combat log says about creatures: where they stood, their level and health, what they cast, were immune
// to, were interrupted at and summoned. The same rules as tools/import_clog.py (one test log, one answer: tests/clog).
// Reading changes nothing. clearSent() deletes logs whose every line was read and sent (a switch in Settings). What leaves this file is numbers - no names, no GUIDs, no times.
"use strict";
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const NPC = 0x800, BY_NPC = 0x200, BY_PLAYER = 0x100;
const wild = (fl) => (fl & NPC) !== 0 && (fl & BY_NPC) !== 0 && (fl & BY_PLAYER) === 0;
const SPELL = /^[1-9]\d{0,7}$/, FACTS = /^(SWING|SPELL|RANGE|DAMAGE_SHIELD)/, HEX = /^0x[0-9a-f]{1,8}$/i, NUM = /^-?\d+(\.\d+)?$/;
const HEAD = 2048;                    // a log is known by its first bytes: the archived copy of it is the same log
const PIECE = 4 * 1024 * 1024, LONGEST = 1024 * 1024;
const CREATURES = 20000;              // creatures remembered, so none counts twice
const FILES = 400;                    // logs remembered that aren't on the disk any more (those that are: all)
const BATCH_DAYS = 7, BATCH_ENTRIES = 15000;

function creature(g) {
  const p = g.split("-");
  if (p.length !== 7 || p[0] !== "Creature" || !/^\d{1,5}$/.test(p[3]) || !/^\d{1,7}$/.test(p[5]) || !Number(p[5])) return null;
  return [Number(p[3]), Number(p[5])];
}
// one decimal, halves to the even digit where the number is exactly between two (the log has two decimals; as Python's round)
function tenth(v) {
  const n = Number(v), a = Math.abs(n), r = Number(a.toFixed(1));
  const c = Math.round(a * 100);
  const even = c % 10 === 5 && a * 100 === c && Number.isInteger(a * 4) ? (Math.floor(c / 10) % 2 ? Math.floor(c / 10) + 1 : Math.floor(c / 10)) / 10 : r;
  return n < 0 ? -even || 0 : even;
}

// units: Map creature -> { m, n, w (its first line had it as a wild one), o (somebody's), p (its place is known), f: Set of facts }.
// found(kind, unit, key) is told every new thing once per creature.
class Reader {
  constructor(units, found) { this.units = units || new Map(); this.found = found || (() => {}); this.adv = false; this.ours = false; this.seq = 0; }
  unit(g, fl) {
    if (!g.startsWith("Creature-")) return null;
    const key = short(g);
    let u = this.units.get(key);
    if (!u) {
      const c = creature(g);
      if (!c) return null;
      u = { m: c[0], n: c[1], w: wild(fl), o: false, p: false, f: new Set() };
      this.units.set(key, u);
    }
    u.t = ++this.seq;                    // (the ones seen last are remembered longest)
    return u;
  }
  fact(u, k) { if (!u.f.has(k)) { u.f.add(k); this.found("cfact", u, k); } }
  line(ln) {
    const at = ln.indexOf("  ");
    if (at < 0) return;
    const comma = ln.indexOf(",", at + 2);
    if (comma < 0) return;
    const ev = ln.slice(at + 2, comma);
    if (ev === "COMBAT_LOG_VERSION") {
      const f = ln.slice(comma + 1).trim().split(","), a = f.indexOf("ADVANCED_LOG_ENABLED"), b = f.indexOf("BUILD_VERSION");
      this.adv = a >= 0 && f[a + 1] === "1";
      this.ours = b >= 0 && /^1\.[6-9]\d\.\d{1,3}$/.test(f[b + 1] || "");   // (only WoW Forever's own logs: 1.60 and later)
      if (this.adv && this.ours) this.build = f[b + 1];
      return;
    }
    if (!this.adv || !this.ours || !FACTS.test(ev) || ln.indexOf("Creature-", comma) < 0) return;
    const f = ln.slice(comma + 1).replace(/[\r\n]+$/, "").replace(/"[^"]*"/g, "").split(",");
    if (f.length < 9 || !HEX.test(f[2]) || !HEX.test(f[6])) return;
    const sf = parseInt(f[2], 16), df = parseInt(f[6], 16);
    const src = this.unit(f[0], sf), dst = this.unit(f[4], df);
    const k = ev.startsWith("SWING") ? 8 : 11;                          // who did it, to whom (4 each), the spell (3), then the unit's details
    const g = f.length > k + 18 ? f[k] : "";
    const u = g === "" ? null : g === f[0] ? src : g === f[4] ? dst : null;
    const nobody = u && /^0*$/.test(f[k + 1]);
    if (u) {
      if (!nobody) u.o = true;                                          // somebody's: a pet, a totem, called in the fight
      else if (!u.p && u.w && !u.o && !ev.startsWith("DAMAGE") && NUM.test(f[k + 14]) && NUM.test(f[k + 15])) {
        const x = tenth(f[k + 14]), y = tenth(f[k + 15]);
        if ((x || y) && Math.abs(x) < 17100 && Math.abs(y) < 17100) { u.p = true; this.found("clog", u, x + "," + y); }
      }
    }
    if (ev === "SPELL_ABSORBED") return;                                // (another layout)
    if (u && wild(u === src ? sf : df) && (nobody || f[k + 1].startsWith("Creature-"))) {
      const lv = f[k + 18], hp = f[k + 3];                              // (a line without details has level 0)
      if (/^\d{1,2}$/.test(lv) && Number(lv) >= 1 && /^\d{1,8}$/.test(hp) && Number(hp) >= 1) this.fact(u, "h" + u.m + ":" + Number(lv) + ":" + Number(hp));
    }
    const spell = k === 8 ? "0" : SPELL.test(f[8]) ? f[8] : null;
    if (spell === null) return;
    if (src && k === 11 && wild(sf)) {
      if (ev === "SPELL_CAST_START" || ev === "SPELL_CAST_SUCCESS") this.fact(src, "c" + spell);
      else if (ev === "SPELL_SUMMON" && dst) this.fact(src, "s" + spell + ":" + dst.n);
    }
    if (dst && wild(df)) {
      if (sf & BY_PLAYER) {
        if (ev.endsWith("_MISSED")) { if (f[k] === "IMMUNE") this.fact(dst, "i" + spell); }
        else if (ev.endsWith("_DAMAGE") || ev === "DAMAGE_SHIELD" || ev === "SPELL_AURA_APPLIED") this.fact(dst, "l" + spell);
      }
      if (sf & BY_PLAYER && ev === "SPELL_INTERRUPT" && SPELL.test(f[11] || "")) this.fact(dst, "k" + f[11]);
    }
  }
}
// a creature is remembered by a short hash of its id: nothing readable about where or when stays on disk
const short = (g) => crypto.createHash("sha1").update(g).digest("base64").slice(0, 12);

// ---- the state between two reads (clog.json in the app's folder)
const today = (now) => Math.floor(now / 86400000);
function freshBatch(epoch, now) { return { epoch, saved: 0, from: now, clog: {}, cfact: {}, n: 0 }; }
function loadState(raw, now, readBefore) {
  const obj = (o) => !!o && typeof o === "object" && !Array.isArray(o);
  const batchOk = (b) => obj(b) && Number.isInteger(b.epoch) && b.epoch > 0 && Number.isFinite(b.saved) && Number.isFinite(b.from) && Number.isFinite(b.n) && obj(b.clog) && obj(b.cfact)
    && [b.clog, b.cfact].every((t) => Object.values(t).every((e) => obj(e) && Object.values(e).every(obj)));
  const s = obj(raw) && raw.v === 1 && obj(raw.files) && Object.values(raw.files).every((f) => obj(f) && Number.isFinite(f.off) && f.off >= 0)
    && batchOk(raw.batch) && Array.isArray(raw.done) && raw.done.every(batchOk) && Array.isArray(raw.units) ? raw : null;
  // readBefore = the number of the last batch this PC began (kept in the settings): never used again, the server has it
  if (!s) return { v: 1, files: {}, units: new Map(), done: [], batch: freshBatch(Math.max(today(now), (Number(readBefore) || 0) + 1), now), seq: 0, imm: {}, skip: readBefore ? now : 0, since: now };
  for (const f of Object.values(s.files)) if (f.took === undefined) {          // (1.0.41 didn't note it, nor whether the server refused what was read)
    f.took = !!(f.ours && f.adv);
    if (s.batch.saved && s.batch.saved === s.batch.sent && block(s.batch, "", obj(s.imm) ? s.imm : {}).entries !== s.batch.sentEntries) f.keep = 1;
  }
  const units = new Map();
  for (const u of s.units) if (Array.isArray(u) && u.length >= 7) units.set(u[0], { m: u[1], n: u[2], w: !!u[3], o: !!u[4], p: !!u[5], t: u[6], f: new Set(u[7] ? String(u[7]).split(" ") : []) });
  return { v: 1, files: s.files, units, done: s.done, batch: s.batch, seq: Number(s.seq) || 0, imm: obj(s.imm) ? s.imm : {}, skip: Number(s.skip) || 0, since: Number(s.since) || now };
}
function saveState(s) {
  let units = [...s.units];
  if (units.length > CREATURES) { units.sort((a, b) => b[1].t - a[1].t); units = units.slice(0, CREATURES); s.units = new Map(units); }
  const all = Object.entries(s.files), here = Math.max(0, ...all.map((f) => f[1].t || 0));
  const files = all.filter((f) => f[1].t === here).concat(all.filter((f) => f[1].t !== here).sort((a, b) => (b[1].t || 0) - (a[1].t || 0)).slice(0, FILES));
  return { v: 1, files: Object.fromEntries(files), done: s.done, batch: s.batch, seq: s.seq, imm: s.imm, skip: s.skip, since: s.since,
    units: units.map(([k, u]) => [k, u.m, u.n, u.w ? 1 : 0, u.o ? 1 : 0, u.p ? 1 : 0, u.t, [...u.f].join(" ")]) };
}

// the oldest first, by the date and time in the name (WoWCombatLog-MMDDYY_HHMMSS.txt); others after them
function when(n) { const m = /(\d\d)(\d\d)(\d\d)_(\d{6})/.exec(n); return m ? "0" + m[3] + m[1] + m[2] + m[4] + n : "1" + n; }
function logFiles(wowPath) {
  const root = path.join(wowPath, "Logs"), out = [];          // (arch: moved there by the Warcraft Logs app, its own)
  for (const dir of [root, path.join(root, "warcraftlogsarchive")]) {
    let names = [];
    try { names = fs.readdirSync(dir); } catch (e) { continue; }
    for (const n of names) {
      if (!/WoWCombatLog.*\.txt$/i.test(n)) continue;
      try { const st = fs.statSync(path.join(dir, n)); if (st.isFile()) out.push({ file: path.join(dir, n), size: st.size, at: st.mtimeMs, born: st.birthtimeMs || st.mtimeMs, key: when(n), arch: dir !== root }); } catch (e) { /* gone meanwhile */ }
    }
  }
  return out.sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : 0));
}
const logBytes = (wowPath) => logFiles(wowPath).reduce((n, f) => n + (f.arch ? 0 : f.size), 0);
const archiveBytes = (wowPath) => logFiles(wowPath).reduce((n, f) => n + (f.arch ? f.size : 0), 0);

// does this PC upload to Warcraft Logs? Its app's archive in the Logs folder, or the app itself. dirs = where apps keep things
function usesWarcraftLogs(wowPath, dirs = [process.env.APPDATA, process.env.LOCALAPPDATA, process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, "Programs"), process.env.HOME && path.join(process.env.HOME, ".config")]) {
  if (fs.existsSync(path.join(wowPath, "Logs", "warcraftlogsarchive"))) return true;
  return dirs.some((d) => { try { return !!d && fs.readdirSync(d).some((n) => /warcraft ?-?logs|^archon/i.test(n)); } catch (e) { return false; } });
}

// the game's own name for a log, WoWCombatLog-MMDDYY_HHMMSS.txt -> when it was begun (this PC's time), 0 for any other name
function begun(name) {
  const m = /^WoWCombatLog-(\d\d)(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)\.txt$/.exec(name);
  return m ? new Date(2000 + Number(m[3]), Number(m[1]) - 1, Number(m[2]), Number(m[4]), Number(m[5]), Number(m[6])).getTime() : 0;
}
// the game's logs (by its own names, never the Warcraft Logs app's archive) begun before a time: { files, bytes }
function logsBefore(wowPath, time) {
  const l = logFiles(wowPath).filter((f) => !f.arch && begun(path.basename(f.file)) && !(Math.min(begun(path.basename(f.file)), f.born, f.at) >= time));
  return { files: l.length, bytes: l.reduce((n, f) => n + f.size, 0) };
}
// what was read so far and didn't reach the server for good (refused): those logs are never cleared
function keepAll(state) { for (const f of Object.values(state.files)) f.keep = 1; }

// deletes the logs that are done with: the game's own files, WoW Forever's with advanced logging, read to the last byte under this
// very name, everything in them received by the server. Nothing at all while the game runs (it keeps its log open) or when that
// isn't known. from = only logs begun, made and last written since then (a copied folder has new creation times); 0 = older ones too.
function clearSent(state, wowPath, { from = Infinity, running = true } = {}) {
  const out = { files: 0, bytes: 0 };
  if (running !== false || state.done.length || (state.batch.saved || 0) !== (state.batch.sent || 0)) return out;
  for (const f of logFiles(wowPath)) {
    const name = path.basename(f.file), at = begun(name);
    if (f.arch || !at || !(Math.min(at, f.born, f.at) >= from)) continue;
    try {
      const s = state.files[headOf(f.file)];
      if (!s || !s.took || s.keep || s.name !== name || s.off !== f.size) continue;
      const st = fs.statSync(f.file);
      if (st.size !== s.off || st.mtimeMs !== f.at) continue;          // (written to just now)
      fs.unlinkSync(f.file);
      out.files++; out.bytes += f.size;
    } catch (e) { /* still open somewhere: at a later sync */ }
  }
  return out;
}
function headOf(file) {
  const fd = fs.openSync(file, "r");
  try {
    const head = Buffer.alloc(HEAD);
    return fs.readSync(fd, head, 0, HEAD, 0) < HEAD ? null : crypto.createHash("sha1").update(head).digest("hex").slice(0, 16);
  } finally { fs.closeSync(fd); }
}

function add(batch, table, u, key) {
  const a = batch[table][u.n] || (batch[table][u.n] = {});
  const part = table === "clog" ? String(u.m) : key[0], k = table === "clog" ? key : key.slice(1);
  const e = a[part] || (a[part] = {});
  if (!e[k] && key[0] !== "l") batch.n++;
  e[k] = (e[k] || 0) + 1;
}

// reads what is new in every log, at most maxBytes of it. The app stays usable: a short piece at a time.
async function readNew(state, wowPath, { maxBytes = 512 * 1024 * 1024, now = Date.now(), pause = () => new Promise((ok) => setImmediate(ok)) } = {}) {
  let left = maxBytes, read = 0, more = false;
  const b0 = state.batch;
  if (b0.n && (now - b0.from > BATCH_DAYS * 86400000 || b0.n > BATCH_ENTRIES)) nextBatch(state, now);
  const n0 = state.batch;
  let news = 0;
  const reader = new Reader(state.units, (table, u, key) => { 
    const pair = u.n + ":" + key.slice(1);
    if (table === "cfact" && key[0] === "i") state.imm[pair] = 1;
    add(state.batch, table, u, key);
    if (table === "clog" || key[0] !== "l" || state.imm[pair]) news++;      // (a hit only matters where it was immune once)
  });
  reader.seq = state.seq;
  for (const f of logFiles(wowPath)) {
    if (f.size < HEAD) continue;
    let fd;
    try { fd = fs.openSync(f.file, "r"); } catch (e) { continue; }       // (somebody has it locked: next time)
    try {
      const head = Buffer.alloc(HEAD);
      if (fs.readSync(fd, head, 0, HEAD, 0) < HEAD) continue;
      const id = crypto.createHash("sha1").update(head).digest("hex").slice(0, 16);
      let s = state.files[id];
      if (!s) {
        s = state.files[id] = { off: 0, adv: false, ours: false, took: false, t: now };
        if (state.skip && f.born < state.skip) { s.off = f.size; s.keep = 1; }          // the memory was lost: logs from before that count as read
      }
      s.t = now;
      if (!s.name) s.name = path.basename(f.file);                      // (only the file that was read is ever cleared)
      if (s.off >= f.size) continue;
      if (left <= 0) { more = true; continue; }
      reader.adv = s.adv; reader.ours = s.ours;
      const buf = Buffer.alloc(PIECE);
      let rest = "", off = s.off;
      while (left > 0) {
        const n = fs.readSync(fd, buf, 0, PIECE, off);
        if (!n) break;
        off += n; left -= n; read += n;
        const text = rest + buf.toString("latin1", 0, n);
        const lines = text.split("\n");
        rest = lines.pop();                                             // (the game may still be writing this line)
        if (rest.length > LONGEST) rest = "";
        for (const ln of lines) { reader.line(ln); if (reader.adv && reader.ours) s.took = true; }
        await pause();
      }
      s.off = off - rest.length; s.adv = reader.adv; s.ours = reader.ours;
      if (off < f.size) more = true;
    } catch (e) { /* unreadable now: next time from where it was */
    } finally { fs.closeSync(fd); }
  }
  state.seq = reader.seq;
  if (reader.build) n0.build = reader.build;
  if (news) n0.saved = Math.max(n0.saved + 1, Math.floor(now / 1000));
  return { read, more, news };
}
// a full batch stays as it is until it was sent
function nextBatch(state, now) {
  const b = state.batch;
  state.done.push(b);
  state.batch = freshBatch(Math.max(today(now), b.epoch + 1), now);
}

// a batch as the DBCollectorData block the server takes. Its id is this install's own, apart from the collectors' of the game.
const batchId = (install) => crypto.createHash("sha256").update("clog:" + install).digest("hex").slice(0, 12);
function block(batch, install, imm = {}) {
  const clog = {}, cfact = {}, counts = { clog: 0, cfact: 0 };
  for (const [n, maps] of Object.entries(batch.clog)) { clog[n] = maps; for (const e of Object.values(maps)) counts.clog += Object.keys(e).length; }
  for (const [n, kinds] of Object.entries(batch.cfact)) {
    const o = {};
    for (const k of "hciks") if (kinds[k]) o[k] = kinds[k];
    if (kinds.l) { const l = Object.fromEntries(Object.entries(kinds.l).filter(([s]) => (kinds.i && kinds.i[s]) || imm[n + ":" + s])); if (Object.keys(l).length) o.l = l; }    // hits only where it was immune once
    if (!Object.keys(o).length) continue;
    cfact[n] = o;
    for (const e of Object.values(o)) counts.cfact += Object.keys(e).length;
  }
  const lua = (v, d) => typeof v === "number" ? String(v)
    : "{\n" + Object.entries(v).map(([k, e]) => "\t".repeat(d) + "[" + JSON.stringify(k) + "] = " + lua(e, d + 1) + ",\n").join("") + "\t".repeat(d - 1) + "}";
  const id = batchId(install);
  const text = `DBCollectorData = {\n\t["v"] = 1,\n\t["id"] = "${id}",\n\t["epoch"] = ${batch.epoch},\n\t["saved"] = ${batch.saved},\n\t["build"] = "${batch.build || ""}",\n`
    + `\t["clog"] = ${lua(clog, 2)},\n\t["cfact"] = ${lua(cfact, 2)},\n}`;
  for (const k of Object.keys(counts)) if (!counts[k]) delete counts[k];
  return { id, epoch: batch.epoch, saved: batch.saved, block: text, bytes: Buffer.byteLength(text), counts, entries: (counts.clog || 0) + (counts.cfact || 0), clog, cfact };
}

module.exports = { Reader, loadState, saveState, readNew, nextBatch, block, batchId, logFiles, logBytes, archiveBytes, usesWarcraftLogs, clearSent, keepAll, logsBefore, begun, tenth };
