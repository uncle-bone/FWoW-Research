// What the game's own combat log says about creatures: where they stood, their level and health, what they cast, were immune
// to, were interrupted at and summoned (and lib/logstats.js: armor, damage, resistances, timings, procs, deaths). The same rules as tools/import_clog.py (one test log, one answer: tests/clog).
// Since 1.0.45 also what the game calls a creature (names: English clients' only, never one with a player's name in it).
// Reading changes nothing. clearSent() deletes logs whose every line was read and sent (a switch in Settings). What leaves this file is numbers and creatures' names - nothing about players, no GUIDs, no times.
"use strict";
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { Stats, clock, plus } = require("./logstats");
const LOGDATA = require("./logdata.json");

const NPC = 0x800, BY_NPC = 0x200, BY_PLAYER = 0x100;
const wild = (fl) => (fl & NPC) !== 0 && (fl & BY_NPC) !== 0 && (fl & BY_PLAYER) === 0;
const SPELL = /^[1-9]\d{0,7}$/, FACTS = /^(SWING|SPELL|RANGE|DAMAGE_SHIELD)/, HEX = /^0x[0-9a-f]{1,8}$/i, NUM = /^-?\d+(\.\d+)?$/;
const HEAD = 2048;                    // a log is known by its first bytes: the archived copy of it is the same log
const PIECE = 4 * 1024 * 1024, LONGEST = 1024 * 1024;
const CREATURES = 20000;              // creatures remembered, so none counts twice
const FILES = 400;                    // logs remembered that aren't on the disk any more (those that are: all)
const BATCH_DAYS = 7, BATCH_ENTRIES = 15000;

// (some bosses are vehicles to the game: Vehicle-0-...)
function creature(g) {
  const p = g.split("-");
  if (p.length !== 7 || p[0] !== "Creature" && p[0] !== "Vehicle" || !/^\d{1,5}$/.test(p[3]) || !/^\d{1,7}$/.test(p[5]) || !Number(p[5])) return null;
  return [Number(p[3]), Number(p[5])];
}
const NOT_A_NAME = /(?<!\p{L}|\p{N}|_)(DNT|UNUSED|PH|test|debug|placeholder|unknown|trigger|bunny|visual|dummy|invisible)(?!\p{L}|\p{N}|_)|unknown|[\[\](){}<>|\\/\d_:@#*]|^\s*$/iu;
const TWO = /^[^,"]*,(?:("[^"]*")|[^,"]*),[^,"]*,[^,"]*,[^,"]*,(?:("[^"]*")|[^,"]*),/;       // who did it, to whom: id, name, flags, flags
const utf8 = (s) => Buffer.from(s, "latin1").toString("utf8");          // (logs are read byte by byte)
// one decimal, halves to the even digit where the number is exactly between two (the log has two decimals; as Python's round)
function tenth(v) {
  const n = Number(v), a = Math.abs(n), r = Number(a.toFixed(1));
  const c = Math.round(a * 100);
  const even = c % 10 === 5 && a * 100 === c && Number.isInteger(a * 4) ? (Math.floor(c / 10) % 2 ? Math.floor(c / 10) + 1 : Math.floor(c / 10)) / 10 : r;
  return n < 0 ? -even || 0 : even;
}

// units: Map creature -> { m, n, w (its first line had it as a wild one), o (somebody's), p (its place is known), f: Set of facts }.
// found(kind, unit, key) is told every new thing once per creature; stat(table, key, kind, what, value) what lib/logstats.js counts.
// only = just those numbers (logs an older app read without them).
class Reader {
  constructor(units, found, stat, { only = false, more = false, data = LOGDATA } = {}) {
    this.units = units || new Map(); this.adv = false; this.ours = false; this.seq = 0; this.reading = 0;
    this.told = found || (() => {}); this.found = (kind, u, key) => { if (!only || u.v) this.told(kind, u, key); }; this.stat = stat || (() => {}); this.only = only;
    this.stats = new Stats(data, (...a) => this.stat(...a), more);
    this.names = new Map(); this.players = new Set(); this.seen = {};
    this.fresh = (u) => u.r === this.reading;
    this.statFact = (u, k) => { if (!u.f.has(k)) { u.f.add(k); this.stat("cstat", u.n, k[0], k.slice(1), 1); } };
  }
  // another log, or another piece of one: what went on before isn't known
  begin() { this.reading++; this.stats.reset(); }
  // the two names of a line, looked at once a creature: who did it, to whom
  name(rest, f, src, dst) {
    let m = null;
    for (const [i, g, u] of [[1, f[0], src], [2, f[4], dst]]) {
      if (!(u ? u.w && !u.o && u.q !== this.seen : g.startsWith("Player-") && !this.players.has(g))) continue;
      m = m || TWO.exec(rest) || [];
      const n = m[i] ? utf8(m[i].slice(1, -1)) : "";                  // (nil without quotes: nobody, or not known: the next line then)
      if (!n) continue;
      if (!u) { this.players.add(g); this.players.add(n.split("-", 1)[0].toLowerCase()); continue; }
      u.q = this.seen;
      let e = this.names.get(u.n);
      if (!e) this.names.set(u.n, e = new Map());
      if (!e.has(n)) e.set(n, []);
      e.get(n).push(u);
    }
  }
  // the name of each kind: { npc: name }, "" where one goes by two. Not somebody's after all (a pet's name), not one with a player's name in it
  called() {
    const out = {};
    for (const [npc, names] of this.names) {
      const l = [...names].filter(([, us]) => us.some((u) => !u.o)).map((e) => e[0]);
      if (l.length > 1) { out[npc] = ""; continue; }
      if (l.length && [...l[0]].length <= 60 && !NOT_A_NAME.test(l[0]) && !l[0].toLowerCase().split(/[^\p{L}\p{N}_]+/u).some((w) => this.players.has(w))) out[npc] = l[0];
    }
    return out;
  }
  unit(g, fl) {
    if (!g.startsWith("Creature-") && !g.startsWith("Vehicle-")) return null;
    const key = short(g);
    let u = this.units.get(key);
    if (!u) {
      const c = creature(g);
      if (!c) return null;
      u = { m: c[0], n: c[1], w: wild(fl), o: false, p: false, f: new Set(), r: this.reading, key };
      if (g[0] === "V") u.v = true;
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
    if (!this.adv || !this.ours) return;
    const other = ev === "ZONE_CHANGE" || ev === "ENCOUNTER_START" || ev === "ENCOUNTER_END" || ev === "COMBATANT_INFO", died = ev === "UNIT_DIED", nature = ev === "ENVIRONMENTAL_DAMAGE";
    if (!other && !died && !nature && (!FACTS.test(ev) || ln.indexOf("Creature-", comma) < 0 && ln.indexOf("Vehicle-", comma) < 0 && ln.indexOf("Player-", comma) < 0)) return;
    const said = ln.slice(comma + 1).replace(/[\r\n]+$/, ""), rest = said.replace(/"[^"]*"/g, "");
    const t = clock(ln.slice(0, at));
    if (other) return this.stats.other(t, ev, rest);
    const f = rest.split(",");
    if (died) return this.stats.died(t, f);
    if (nature) return f.length < 9 ? undefined : this.stats.nature(t, f);
    if (f.length < 9 || !HEX.test(f[2]) || !HEX.test(f[6])) return;
    const sf = parseInt(f[2], 16), df = parseInt(f[6], 16);
    const src = this.unit(f[0], sf), dst = this.unit(f[4], df);
    this.name(said, f, src, dst);
    const k = ev.startsWith("SWING") ? 8 : 11;                          // who did it, to whom (4 each), the spell (3), then the unit's details
    const g = f.length > k + 18 ? f[k] : "";
    const u = g === "" ? null : g === f[0] ? src : g === f[4] ? dst : null;
    const nobody = u && /^0*$/.test(f[k + 1]), its = u && (nobody || /^(Creature|Vehicle)-/.test(f[k + 1]));      // (or another creature's)
    if (u) {
      if (!nobody) u.o = true;                                          // somebody's: a pet, a totem, called in the fight
      else if (!u.p && u.w && !u.o && !ev.startsWith("DAMAGE") && NUM.test(f[k + 14]) && NUM.test(f[k + 15])) {
        const x = tenth(f[k + 14]), y = tenth(f[k + 15]);
        if ((x || y) && Math.abs(x) < 17100 && Math.abs(y) < 17100) { u.p = true; this.found("clog", u, x + "," + y); }
      }
    }
    if (ev === "SPELL_ABSORBED") return;                                // (another layout)
    this.stats.player(t, ev, f, k);
    this.stats.line(t, ev, f, k, src, dst, wild(sf), wild(df), its ? u : null, sf, df, this.fresh, this.statFact);
    if (its && wild(u === src ? sf : df)) {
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
function freshBatch(epoch, now) { return { epoch, saved: 0, from: now, clog: {}, cfact: {}, cstat: {}, cdead: {}, cproc: {}, npc: {}, n: 0 }; }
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
  for (const b of [s.batch, ...s.done]) for (const t of [...STAT_TABLES, "npc"]) if (!obj(b[t])) b[t] = {};      // (1.0.43 and older didn't count these, 1.0.44 by a stricter rule:
  for (const f of Object.values(s.files)) if (f.st === undefined) f.st = f.took && f.off > 0 ? 0 : 2;      // what they read is read for the rest once more: st 0, 1; 2 = done)
  const units = new Map();
  for (const u of s.units) if (Array.isArray(u) && u.length >= 7) units.set(u[0], { m: u[1], n: u[2], w: !!u[3], o: !!u[4], p: !!u[5], t: u[6], f: new Set(u[7] ? String(u[7]).split(" ") : []), a: !!u[8] && Number(s.rule) >= RULE });
  return { v: 1, files: s.files, units, done: s.done, batch: s.batch, seq: Number(s.seq) || 0, imm: obj(s.imm) ? s.imm : {}, skip: Number(s.skip) || 0, since: Number(s.since) || now };
}
function saveState(s) {
  let units = [...s.units];
  if (units.length > CREATURES) { units.sort((a, b) => b[1].t - a[1].t); units = units.slice(0, CREATURES); s.units = new Map(units); }
  const all = Object.entries(s.files), here = Math.max(0, ...all.map((f) => f[1].t || 0));
  const files = all.filter((f) => f[1].t === here).concat(all.filter((f) => f[1].t !== here).sort((a, b) => (b[1].t || 0) - (a[1].t || 0)).slice(0, FILES));
  return { v: 1, rule: RULE, files: Object.fromEntries(files), done: s.done, batch: s.batch, seq: s.seq, imm: s.imm, skip: s.skip, since: s.since,
    units: units.map(([k, u]) => [k, u.m, u.n, u.w ? 1 : 0, u.o ? 1 : 0, u.p ? 1 : 0, u.t, [...u.f].join(" "), ...(u.a ? [1] : [])]) };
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
      if (!s || !s.took || s.st !== 2 || s.keep || s.name !== name || s.off !== f.size) continue;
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

// what the numbers are counted by: 2 = "own" (1.0.45). A creature marked "an earlier log had it" was so for a second pass by the older rule
const RULE = 2;
const STAT_TABLES = ["cstat", "cdead", "cproc"];
function addStat(batch, table, key, kind, what, v) {
  const way = [key, kind, what].filter((k) => k !== null).map(String), last = way.pop();
  let t = batch[table];
  for (const k of way) t = Object.hasOwn(t, k) ? t[k] : (t[k] = {});
  if (!Object.hasOwn(t, last)) batch.n++;
  if (typeof v === "object") t[last] = plus(Object.hasOwn(t, last) ? t[last] : {}, v);
  else t[last] = (Object.hasOwn(t, last) ? t[last] : 0) + v;
}
// a whole table of these into a batch: how many entries came in
function merge(batch, table, from) {
  let n = 0;
  for (const [a, v] of Object.entries(from)) {
    if (table === "cproc") { addStat(batch, table, a, null, null, v); n++; continue; }
    for (const [b, w] of Object.entries(v)) {
      if (table === "cdead") { addStat(batch, table, a, null, b, w); n++; continue; }
      for (const [c, x] of Object.entries(w)) { addStat(batch, table, a, b, c, x); n++; }
    }
  }
  return n;
}
function add(batch, table, u, key) {
  const a = batch[table][u.n] || (batch[table][u.n] = {});
  const part = table === "clog" ? String(u.m) : key[0], k = table === "clog" ? key : key.slice(1);
  const e = a[part] || (a[part] = {});
  if (!e[k] && key[0] !== "l") batch.n++;
  e[k] = (e[k] || 0) + 1;
}

// one stretch of a log through a reader: { read, end (bytes read to), off (whole lines to), took }. done = told after every piece
// how far it is, so nothing counts twice when the next one can't be read
async function pieces(reader, fd, from, to, most, was, pause, done = () => {}) {
  reader.begin();
  if (was.map) reader.stats.map = was.map;
  reader.adv = was.adv; reader.ours = was.ours;
  const buf = Buffer.alloc(PIECE);
  let rest = "", off = from, left = most, took = false;
  while (left > 0 && off < to) {
    const n = fs.readSync(fd, buf, 0, Math.min(PIECE, to - off), off);
    if (!n) break;
    off += n; left -= n;
    const text = rest + buf.toString("latin1", 0, n), lines = text.split("\n");
    rest = lines.pop();                                                 // (the game may still be writing this line)
    if (rest.length > LONGEST) rest = "";
    for (const ln of lines) { try { reader.line(ln); } catch (e) { /* a damaged line says nothing */ } if (reader.adv && reader.ours) took = true; }
    done(off - rest.length, took);
    await pause();
  }
  return { read: off - from, end: off, off: off - rest.length, took };
}
// reads what is new in every log, at most maxBytes of it. The app stays usable: a short piece at a time.
async function readNew(state, wowPath, { english = false, maxBytes = 512 * 1024 * 1024, now = Date.now(), pause = () => new Promise((ok) => setImmediate(ok)) } = {}) {
  let left = maxBytes, read = 0, more = false;
  const b0 = state.batch;
  if (b0.n && (now - b0.from > BATCH_DAYS * 86400000 || b0.n > BATCH_ENTRIES)) nextBatch(state, now);
  const n0 = state.batch;
  let news = 0;
  const tellNew = (table, u, key) => {
    const pair = u.n + ":" + key.slice(1);
    if (table === "cfact" && key[0] === "i") state.imm[pair] = 1;
    add(state.batch, table, u, key);
    if (table === "clog" || key[0] !== "l" || state.imm[pair]) news++;      // (a hit only matters where it was immune once)
  };
  const reader = new Reader(state.units, tellNew, (...a) => { addStat(state.batch, ...a); news++; });
  reader.seq = state.seq;
  // logs an older app read: from their start to where it was, for what it left out only - all of lib/logstats.js (st 0, before 1.0.44),
  // or what its rule from before 2026-12-30 and its blindness for vehicles cost (st 1)
  // (counted apart and put in when the whole log is through: one that can't be read to the end is begun again next time)
  let apart = [], marks = [];
  const tell = (...a) => { apart.push(a); if (apart.length > 50000) pack(); };
  let places = [];
  const older = [0, 1].map((st) => new Reader(new Map(), (...a) => places.push(a), tell, { only: true, more: st === 1 }));
  // (u.a: an earlier log, read once more, had it already - then this isn't its first sight)
  for (const again of older) again.fresh = (u) => u.r === again.reading && !(state.units.get(u.key) || {}).a;
  let sum = freshBatch(0, now), stuck = false;
  const pack = () => { for (const a of apart) addStat(sum, ...a); apart = []; };
  for (const again of older) { const counted = again.statFact; again.statFact = (u, k) => { const was = state.units.get(u.key); if (was && was.f.has(k)) { u.f.add(k); return; } if (was && !u.f.has(k)) marks.push([was, k]); counted(u, k); }; }
  // (a creature 1.0.44 took nothing from, though nothing seemed to be on it: it knew it from a log that is gone by now)
  older[1].stats.had = (u, k) => { const was = state.units.get(u.key); return !!was && was.f.has(k); };
  // a vehicle's place and facts: as reader's, known from now on
  const known = (u) => {
    let was = state.units.get(u.key);
    if (!was) { was = { m: u.m, n: u.n, w: u.w, o: u.o, p: false, f: new Set(), t: ++state.seq, r: 0, key: u.key }; state.units.set(u.key, was); }
    return was;
  };
  const vehicle = (table, u, key) => {
    const was = known(u);
    if (table === "clog" ? was.p : was.f.has(key)) return;
    if (table === "clog") was.p = true; else was.f.add(key);
    tellNew(table, was, key);
  };
  const again1 = async (fd, s) => {
    const again = older[s.st === 1 ? 1 : 0];
    const seen = new Map([...again.units].map(([k, u]) => [k, new Set(u.f)]));
    sum = freshBatch(0, now); apart = []; marks = []; places = [];
    try {
      const r = await pieces(again, fd, 0, s.off, s.off, { adv: false, ours: false }, pause);
      if (r.end < s.off) throw new Error("the log got shorter");
      pack();
      for (const [u, k] of marks) u.f.add(k);
      for (const [table, u, key] of places) vehicle(table, u, key);
      for (const [k, u] of again.units) if (u.v && (u.r === again.reading || !seen.has(k))) { const was = known(u); for (const x of u.f) was.f.add(x); if (u.o) was.o = true; }
      for (const [k, u] of again.units) if (u.r === again.reading || !seen.has(k)) { const was = state.units.get(k); if (was) was.a = true; }
      if (s.map === undefined) s.map = again.stats.map;
      for (const t of STAT_TABLES) news += merge(state.batch, t, sum[t]);
      return r;
    } catch (e) {
      stuck = true;                                                     // (the later ones wait for it: their creatures may be in here)
      for (const [k, u] of [...again.units]) { const f0 = seen.get(k); if (f0) u.f = f0; else again.units.delete(k); }
      throw e;
    }
  };
  for (const f of logFiles(wowPath)) {
    if (f.size < HEAD) continue;
    let fd;
    try { fd = fs.openSync(f.file, "r"); } catch (e) {       // (somebody has it locked: next time, and the later ones that are to be read once more with it)
      if (Object.values(state.files).some((x) => x.name === path.basename(f.file) && x.st !== 2)) { stuck = true; more = true; }
      continue;
    }
    try {
      const head = Buffer.alloc(HEAD);
      if (fs.readSync(fd, head, 0, HEAD, 0) < HEAD) continue;
      const id = crypto.createHash("sha1").update(head).digest("hex").slice(0, 16);
      let s = state.files[id];
      if (!s) {
        s = state.files[id] = { off: 0, adv: false, ours: false, took: false, t: now };
        s.st = 2;
        if (state.skip && f.born < state.skip) { s.off = f.size; s.keep = 1; }          // the memory was lost: logs from before that count as read
      }
      s.t = now;
      if (!s.name) s.name = path.basename(f.file);                      // (only the file that was read is ever cleared)
      if (s.st !== 2 && s.off > f.size) { s.st = 2; s.keep = 1; }             // (cut short since: what it said can't be read once more)
      if (s.st !== 2) {
        if (left <= 0 || stuck) { more = more || !stuck; continue; }
        const r = await again1(fd, s);                                  // (one log whole: a creature's story isn't cut in two)
        read += r.read; left -= r.read;
        s.st = 2;
      }
      if (s.off >= f.size) continue;
      if (left <= 0) { more = true; continue; }
      const r = await pieces(reader, fd, s.off, f.size + PIECE, left, s, pause, (o, took) => {
        s.off = o; s.adv = reader.adv; s.ours = reader.ours; s.map = reader.stats.map; if (took) s.took = true;
      });
      read += r.read; left -= r.read;
      const off = r.end;
      if (off < f.size) more = true;
    } catch (e) { /* unreadable now: next time from where it was */
    } finally { fs.closeSync(fd); }
  }
  state.seq = Math.max(state.seq, reader.seq);
  if (english) for (const r of [reader, ...older]) for (const [npc, name] of Object.entries(r.called())) {
    const was = n0.npc[npc];
    if (was === name || was === "") continue;
    n0.npc[npc] = was === undefined ? name : "";                      // ("" = goes by two names: not said)
    n0.n++; news++;
  }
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
  const clog = {}, cfact = {}, counts = { clog: 0, cfact: 0, cstat: 0, cdead: 0, cproc: 0, npc: 0 };
  const npc = Object.fromEntries(Object.entries(batch.npc || {}).filter((e) => e[1]).map(([k, n]) => [k, [n]]));
  counts.npc = Object.keys(npc).length;
  for (const [n, maps] of Object.entries(batch.clog)) { clog[n] = maps; for (const e of Object.values(maps)) counts.clog += Object.keys(e).length; }
  for (const [n, kinds] of Object.entries(batch.cfact)) {
    const o = {};
    for (const k of "hciks") if (kinds[k]) o[k] = kinds[k];
    if (kinds.l) { const l = Object.fromEntries(Object.entries(kinds.l).filter(([s]) => (kinds.i && kinds.i[s]) || imm[n + ":" + s])); if (Object.keys(l).length) o.l = l; }    // hits only where it was immune once
    if (!Object.keys(o).length) continue;
    cfact[n] = o;
    for (const e of Object.values(o)) counts.cfact += Object.keys(e).length;
  }
  for (const e of Object.values(batch.cstat || {})) for (const kind of Object.values(e)) counts.cstat += Object.keys(kind).length;
  for (const e of Object.values(batch.cdead || {})) counts.cdead += Object.keys(e).length;
  counts.cproc = Object.keys(batch.cproc || {}).length;
  const entries = Object.values(counts).reduce((a, b) => a + b, 0);
  const lua = (v, d) => typeof v === "number" ? String(v) : typeof v === "string" ? '"' + v.replace(/["\\\u0000-\u001f\u007f]/g, "") + '"' : Array.isArray(v) ? "{ " + v.map((e) => lua(e, d)).join(", ") + " }"
    : "{\n" + Object.entries(v).map(([k, e]) => "\t".repeat(d) + "[" + JSON.stringify(k) + "] = " + lua(e, d + 1) + ",\n").join("") + "\t".repeat(d - 1) + "}";
  const id = batchId(install);
  const text = `DBCollectorData = {\n\t["v"] = 1,\n\t["id"] = "${id}",\n\t["epoch"] = ${batch.epoch},\n\t["saved"] = ${batch.saved},\n\t["build"] = "${batch.build || ""}",\n`
    + `\t["clog"] = ${lua(clog, 2)},\n\t["cfact"] = ${lua(cfact, 2)},\n`
    + (counts.npc ? `\t["loc"] = "enUS",\n\t["npc"] = ${lua(npc, 2)},\n` : "")
    + STAT_TABLES.filter((t) => counts[t]).map((t) => `\t["${t}"] = ${lua(batch[t], 2)},\n`).join("") + "}";
  for (const k of Object.keys(counts)) if (!counts[k]) delete counts[k];
  return { id, epoch: batch.epoch, saved: batch.saved, block: text, bytes: Buffer.byteLength(text), counts, entries, clog, cfact, cstat: batch.cstat || {}, cdead: batch.cdead || {}, cproc: batch.cproc || {}, npc };
}

module.exports = { Reader, loadState, saveState, readNew, nextBatch, block, batchId, logFiles, logBytes, archiveBytes, usesWarcraftLogs, clearSent, keepAll, logsBefore, begun, tenth, addStat };
