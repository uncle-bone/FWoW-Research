import { readJson, LARGE, MEDIUM } from "./body.js";
// Testing (CC Tester, requests-sync-app.md R-1, 2026-12-24): the owner's app uploads the chats' test lists, testers'
// apps fetch them (Tests.lua for the CC Tester addon) and send what testers answered; points = how many different
// tests (test id + rev) a tester answered. Only testers (signed in through the dev portal) and the owner may read or answer.
//
//   GET  /v1/testing/state?v=<n>   { same, v } when nothing changed (2 small rows read), else everything below    (X-Install, tester / owner)
//        { v, role, me: { name, points, ok }, list: [entries as in Tests.lua], by: { id: [results] }, board: [...] }
//   POST /v1/testing/results       { results: [{ rid, id, rev, r, u, x, at, av, gv, cl, lv, fa, src }] } -> { got: { rid: at }, failed: { rid: why } }
//   POST /v1/owner/tests           { lists: { <slug>: [entries] } }   the chats' test lists, as the owner's app checked them (owner)
//   POST /v1/owner/test            { id, closed: true | false | null }  Jeffrey closes / reopens a test (null = as the chat's file says)
//   POST /v1/owner/void            { w, id, rev, why } voids a junk result (its points go) / { w, id, rev, lift: true } lifts it
//   POST /v1/owner/approve         { w, id, rev } or { w, all: true }   a waiting result counts (Jeffrey's OK)
//   GET  /v1/owner/tshot           ?w=&id=&rev=&n=1|2   a proof picture (JPEG), only for the owner
//   POST /v1/testing/shot          { rid, n: 1 | 2, data: base64 JPEG }   a proof picture for my result (tester)
//
// Was it really tested? (addon 1.2.0, R-1 4a): what the game saw while the test ran (ev) is checked here again against the
// server's own copy of the test - every proof sign with its number, the time played, an answer to the question. Results that
// miss something, look impossible, repeat someone's words, a new tester's first 10 and about 1 in 10 at random wait for Jeffrey's
// OK (c = "wait"); the others count at once (c = "ok"). ev comes from a file on the tester's PC: this makes cheating more work,
// not impossible.
//
// Points are money (addon 1.1.0): a test is worth w points (worked out here from its effort, never taken from a tester), a point is
// CENTS cents. A result keeps the points its test was worth when it first arrived. A voided result earns nothing and every rid
// received for it before the void is refused from then on; a changed answer (a new rid) is taken but earns 0 until the void is lifted.
//
// Testers' feedback (x) is player text: one block of at most 1000 letters, control characters out (line breaks kept).

const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });
const line = (s, n) => String(s == null ? "" : s).replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().slice(0, n);
const block = (s, n) => [...String(s == null ? "" : s).replace(/\r\n?|[\u0085\u2028\u2029]/g, "\n").replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, "").trim()].slice(0, n).join("");
const ID = /^[a-z0-9-]{3,60}$/, SLUG = /^[a-z0-9-]{2,30}$/, RID = /^[0-9a-z]{12}$/, FOLDER = /^[A-Za-z0-9_.-]{1,64}$/;
const DAY = 86400;
const MAX_TESTS = 3000, MAX_RESULTS = 300;
export const OWNER_NAME = "Owner";
export const CENTS = 0.0528374;               // what a point is worth, in cents (Jeffrey, 2026-12-24 01:56 - ask him before changing it)
const MAX_SHOT = 1600 * 1024;                 // base64 characters per proof picture (the app keeps them near 1 MB)
// proof signs (tests.py PROOF) and how many of each the game must have seen (Proof.lua KIND: counts, or seconds for places)
const PROOF = /^(?:(?:dungeon|raid|group|worldmap|death|reload|relog|bank|vendor|auction|flightmap|talk|whisper|mark|screenshot|picture)|(?:fight|loot|boss|quest)(?::[1-9]\d?)?|zone:\d+(?:\|\d+)*|cast:\d+(?:\|\d+)*|class:[A-Z]+|(?:window|addon):[A-Za-z0-9_!.-]+(?:\|[A-Za-z0-9_!.-]+)*)(?:=[^=]{3,60})?$/;
const SECS = { dungeon: 60, raid: 60, group: 30, zone: 10, worldmap: 1, class: 1, addon: 1, window: 0.5 };
const COUNTED = new Set(["fight", "loot", "boss", "death", "quest", "reload", "relog", "cast", "bank", "vendor", "auction", "flightmap", "talk", "whisper", "mark", "screenshot", "picture"]);
function needOf(sign) {
  const head = String(sign).split("=")[0], m = /^([a-z]+):?(.*)$/.exec(head);
  if (!m) return { k: "", need: 1 };
  const k = m[1];
  if (k === "relog") return { k, need: 2 };
  if (["fight", "loot", "boss", "quest"].includes(k)) return { k, need: Math.max(1, Math.min(50, Number(m[2]) || 1)) };
  if (COUNTED.has(k)) return { k, need: 1 };
  return { k, need: SECS[k] || 1 };
}
const OVERLAP = "His test times overlap: more time played than the tests span";
const timeNeed = (m, r) => { const s = Math.max(20, Math.floor((Number(m) || 5) * 60 * 0.4)); return r === "fail" ? Math.floor(s / 2) : s; };
const letters = (x) => (String(x || "").match(/\p{L}|\p{N}/gu) || []).length;
const normText = (x) => String(x || "").toLowerCase().normalize("NFKD").replace(/[^\p{L}\p{N}]/gu, "");
// what the game sent about the run, kept small and plain
function cleanEv(ev) {
  if (!ev || typeof ev !== "object") return null;
  const sig = (a) => (Array.isArray(a) ? a : []).filter((s) => typeof s === "string" && s.length <= 80 && PROOF.test(s)).slice(0, 8);
  const n = {};
  if (ev.n && typeof ev.n === "object") for (const [k, v] of Object.entries(ev.n).slice(0, 12)) if (k.length <= 80 && PROOF.test(k)) n[k] = Math.max(0, Math.min(36000, Math.ceil(Number(v) || 0)));
  const num = (v, hi) => Math.max(0, Math.min(hi, Math.floor(Number(v) || 0)));
  // need = 0: every step ticked and every sign seen (addon 1.3.0, R-3); a missing need stays null, never a 0
  return { t: num(ev.t, 86400), need: ev.need === undefined || ev.need === null || ev.need === "" ? null : num(ev.need, 86400), st: num(ev.st, 4e9) || 0, ok: sig(ev.ok), miss: sig(ev.miss), n,
    shots: (Array.isArray(ev.shots) ? ev.shots : []).map((v) => num(v, 4e9)).filter(Boolean).slice(0, 6) };
}
const clampInt = (v, lo, hi, d) => { const n = Number(v); return Number.isInteger(n) && n >= lo && n <= hi ? n : d; };
// tests.py points(): minutes / 5 (rounded, halves up) + 2 per difficulty step above 1 + 2 per travel step + 3 per group step, at least 1
export const points = (m, h, g, o) => Math.max(1, Math.floor((m * 2 + 5) / 10) + 2 * (h - 1) + 2 * g + 3 * o);

export class Testing {
  constructor(hub) {
    this.hub = hub;
    hub.sql.exec(`
      CREATE TABLE IF NOT EXISTS tests (id TEXT PRIMARY KEY, slug TEXT, rev INTEGER, data TEXT, fclosed INTEGER DEFAULT 0,
        oclosed INTEGER, gone INTEGER DEFAULT 0, closed_at INTEGER, at INTEGER);
      CREATE INDEX IF NOT EXISTS tests_slug ON tests (slug);
      CREATE TABLE IF NOT EXISTS testrevs (id TEXT, rev INTEGER, PRIMARY KEY (id, rev));
      CREATE TABLE IF NOT EXISTS tresults (w TEXT, id TEXT, rev INTEGER, rid TEXT, r TEXT, u INTEGER, x TEXT, at INTEGER,
        av TEXT, gv TEXT, cl TEXT, lv INTEGER, fa TEXT, src TEXT, recv INTEGER, PRIMARY KEY (w, id, rev));
      CREATE INDEX IF NOT EXISTS tresults_id ON tresults (id, rev);
      -- every rid received for a result (tester, test, rev), with when it first came: a void refuses the ones received before it
      CREATE TABLE IF NOT EXISTS trids (rid TEXT, w TEXT, id TEXT, rev INTEGER, first INTEGER, PRIMARY KEY (w, id, rev, rid));
      -- proof pictures: only the owner sees them; gone 30 days after his decision
      CREATE TABLE IF NOT EXISTS tshots (w TEXT, id TEXT, rev INTEGER, n INTEGER, data TEXT, size INTEGER, at INTEGER, del_after INTEGER, PRIMARY KEY (w, id, rev, n));
      CREATE INDEX IF NOT EXISTS tshots_del ON tshots (del_after);
    `);
    // c: ok / wait; why: what Jeffrey reads about a waiting one; sample: picked to wait (first 10 / at random / changed after a void)
    // until he decides; decided: when he approved; xn: the feedback, normalized, to find the same words elsewhere
    for (const c of ["p INTEGER DEFAULT 1", "void TEXT", "void_at INTEGER", "ev TEXT", "c TEXT DEFAULT 'ok'", "why TEXT", "sample TEXT", "decided INTEGER", "xn TEXT", "pics INTEGER DEFAULT 0", "proofok INTEGER DEFAULT 0", "vwhy TEXT"]) {
      try { hub.sql.exec("ALTER TABLE tresults ADD COLUMN " + c); } catch (e) { /* already there */ }
    }
    try { hub.sql.exec("ALTER TABLE testrevs ADD COLUMN data TEXT"); } catch (e) { /* already there */ }
    // when each rev was published and when a newer one replaced it (audit 2026-12-26 #2, #3: answers dated before a rev
    // existed, or to an older rev long after, wait for Jeffrey). Revs from before this have none: no date check for them.
    for (const c of ["at INTEGER", "until INTEGER"]) { try { hub.sql.exec("ALTER TABLE testrevs ADD COLUMN " + c); } catch (e) { /* already there */ } }
    hub.sql.exec("CREATE INDEX IF NOT EXISTS tresults_xn ON tresults (xn)");
    hub.sql.exec("CREATE INDEX IF NOT EXISTS tresults_w ON tresults (w)");
    // the tester addon's repository in the dev portal list (requests-sync-app.md R-1 #6), once
    if (!hub.one("SELECT v FROM meta WHERE k = 'testerfr_repo'")) {
      hub.sql.exec("INSERT OR IGNORE INTO devrepos (repo, name, added) VALUES ('foreverfraddons/Testerfr', 'Guinea Pig', ?)", Date.now());
      hub.sql.exec("INSERT INTO meta (k, v) VALUES ('testerfr_repo', '1') ON CONFLICT(k) DO UPDATE SET v = '1'");
    }
    this.cache = new Map();       // v -> the shared part of testing/state, worked out once per change (the newest two kept)
    this.pub = null;              // { v, at }: the version testers are given (moves on at most every 30 s; audit #16)
  }

  // who may test: a tester (dev portal name) or the owner's install
  who(u) {
    const dev = this.hub.dev && this.hub.dev.devOf(u);
    if (u.owner) {
      // the owner tests under one fixed name: his nick the first time (so a later nick change doesn't split his points)
      // (always this one name on every one of his PCs, signed into the dev portal or not - review R-1 #4)
      let r = this.hub.one("SELECT v FROM meta WHERE k = 'testing_owner'");
      if (!r) {
        const nick = String(u.nick || "").replace(/[^\p{L}\p{N} _\-]/gu, "").trim().slice(0, 24);
        const name = dev || (nick && !/^Collector-/.test(nick) && !this.hub.one("SELECT 1 AS x FROM devs WHERE lower(name) = lower(?)", nick) ? nick : OWNER_NAME);
        this.hub.sql.exec("INSERT INTO meta (k, v) VALUES ('testing_owner', ?) ON CONFLICT(k) DO NOTHING", name);
        r = { v: name };
      }
      return { role: "owner", name: r.v };
    }
    if (dev) return { role: "tester", name: dev };
    return null;
  }
  ver() { const r = this.hub.one("SELECT v FROM meta WHERE k = 'testing_v'"); return r ? Number(r.v) || 0 : 0; }
  bump() {
    this.hub.sql.exec("INSERT INTO meta (k, v) VALUES ('testing_v', '1') ON CONFLICT(k) DO UPDATE SET v = CAST(CAST(v AS INTEGER) + 1 AS TEXT)");
  }
  // the version a tester is given: every answer raised it, and each raise made every tester's app fetch (and the server work
  // out) the whole state again. Testers follow at most every 30 s; the owner always sees the newest. (audit #16)
  // A tester who just sent answers gets the newest version himself (he sees his own answers at once).
  testerVer(w) {
    const v = this.ver(), now = Date.now();
    const given = (this.given || (this.given = new Map())).get(w.name) || 0;
    const out = this.pickVer(w, v, now);
    // never an older one than he had (his own answers would vanish for a while): then the newest - so only two versions are
    // ever given out, the testers' one and the newest, and the state is worked out once for each (review)
    const res = given > out ? v : out;
    this.given.set(w.name, res);
    if (this.given.size > 500) this.given.delete(this.given.keys().next().value);
    return res;
  }
  pickVer(w, v, now) {
    if (this.fresh && this.fresh.get(w.name) === v) return v;
    const env = Number(this.hub.env && this.hub.env.TESTING_PUB_MS);          // (the local test server only)
    const every = Number.isFinite(env) && env >= 0 ? env : 30000;
    if (!this.pub || (this.pub.v !== v && now - this.pub.at >= every)) this.pub = { v, at: now };
    return this.pub.v;
  }

  async handle(path, request, url, u) {
    const method = request.method;
    if (path === "owner/tshot" && method === "GET") return u.owner ? this.shot(url) : json({ error: "locked" }, 403);
    if (path === "owner/tests" || path === "owner/test" || path === "owner/void" || path === "owner/approve") {
      if (!u.owner) return json({ error: "locked" }, 403);
      let tooBig = false;
      const b = await readJson(request, 16 * 1024 * 1024).catch((e) => { tooBig = /too large/.test(String(e && e.message)); return null; });
      if (!b || typeof b !== "object") return json({ error: tooBig ? "The test lists are too large (16 MB at most)." : "bad body" }, tooBig ? 413 : 400);
      if (method !== "POST") return json({ error: "not found" }, 404);
      return path === "owner/tests" ? this.upload(b) : path === "owner/test" ? this.close(b) : path === "owner/void" ? this.voidIt(b) : this.approve(b);
    }
    const w = this.who(u);
    if (!w) return json({ error: "Only testers can see the tests - sign in to the dev portal first.", tester: false }, 403);
    if (path === "testing/state" && method === "GET") return this.state(url, w);
    if (path === "testing/results" && method === "POST") {
      const b = await readJson(request, LARGE).catch(() => null);
      if (!b || !Array.isArray(b.results)) return json({ error: "bad body" }, 400);
      return this.results(b.results, w);
    }
    if (path === "testing/shot" && method === "POST") {
      if (Number(request.headers.get("content-length") || 0) > MAX_SHOT + 4096) return json({ error: "too large" }, 413);
      const b = await readJson(request, MEDIUM).catch(() => null);
      if (!b) return json({ error: "bad body" }, 400);
      return this.addShot(b, w);
    }
    return json({ error: "not found" }, 404);
  }

  // ------------------------------------------------------------------ the owner
  // one entry of a list, as the owner's app checked it (tests.py's rules): cleaned again, never trusted blindly
  entry(t, slug) {
    if (!t || typeof t !== "object") return null;
    const id = String(t.id || ""), rev = Number(t.rev);
    if (!ID.test(id) || !id.startsWith(slug + "-") || !Number.isInteger(rev) || rev < 1 || rev > 100000) return null;
    const title = line(t.t, 90), expect = block(t.x, 500);
    const steps = (Array.isArray(t.s) ? t.s : []).slice(0, 8).map((s) => line(s, 300)).filter(Boolean);
    if (!title || !expect || !steps.length) return null;
    return {
      id, rev, a: slug, n: line(t.n, 60) || slug, f: FOLDER.test(String(t.f || "")) ? String(t.f) : "", v: line(t.v, 30),
      k: ["new", "change", "fix"].includes(t.k) ? t.k : "change", p: [1, 2, 3].includes(Number(t.p)) ? Number(t.p) : 2,
      d: Math.max(0, Math.floor(Number(t.d) || 0)), needs: line(t.needs, 200), closed: t.closed === true, t: title, x: expect, s: steps,
      why: line(t.why, 200),
      pr: (Array.isArray(t.pr) ? t.pr : []).filter((x) => typeof x === "string" && PROOF.test(x)).slice(0, 6), q: line(t.q, 160),
      ...(() => { const m = clampInt(t.m, 1, 240, 5), h = clampInt(t.h, 1, 5, 1), g = clampInt(t.g, 0, 3, 0), o = clampInt(t.o, 0, 2, 0); return { m, h, g, o, w: points(m, h, g, o) }; })(),
    };
  }
  upload(b) {
    const lists = b.lists && typeof b.lists === "object" ? b.lists : null;
    if (!lists) return json({ error: "no lists" }, 400);
    const now = Date.now();
    let changed = 0, count = 0;
    const slugs = Object.keys(lists).filter((s) => SLUG.test(s) && Array.isArray(lists[s]));
    const total = this.hub.one("SELECT COUNT(*) AS n FROM tests").n;
    for (const slug of slugs) {
      const keep = new Set();
      for (const raw of lists[slug].slice(0, 400)) {
        const t = this.entry(raw, slug);
        if (!t || keep.has(t.id)) continue;
        keep.add(t.id); count++;
        const old = this.hub.one("SELECT * FROM tests WHERE id = ?", t.id);
        if (!old && total + changed >= MAX_TESTS) continue;
        const data = JSON.stringify(t);
        if (old && old.data === data && old.slug === slug && !old.gone) continue;
        const was = old ? (old.oclosed === null || old.oclosed === undefined ? !!old.fclosed : !!old.oclosed) : false;
        const oclosed = old ? old.oclosed : null;
        const now2 = oclosed === null || oclosed === undefined ? t.closed : !!oclosed;
        const closedAt = now2 ? (was && old.closed_at ? old.closed_at : now) : null;
        this.hub.sql.exec(`INSERT INTO tests (id, slug, rev, data, fclosed, oclosed, gone, closed_at, at) VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?)
          ON CONFLICT(id) DO UPDATE SET slug = excluded.slug, rev = excluded.rev, data = excluded.data, fclosed = excluded.fclosed, gone = 0,
          closed_at = excluded.closed_at, at = excluded.at`, t.id, slug, t.rev, data, t.closed ? 1 : 0, oclosed === undefined ? null : oclosed, closedAt, now);
        // only revs that were really published count (review R-1 #1: filling the gaps let testers earn for revs nobody saw)
        if (!this.hub.one("SELECT 1 AS x FROM testrevs WHERE id = ? AND rev = ?", t.id, t.rev)) {
          // (TESTING_PUB_BACK: the local test server only - its answers are dated hours back)
          const back = Math.max(0, Number(this.hub.env && this.hub.env.TESTING_PUB_BACK) || 0) * 1000;
          this.hub.sql.exec("INSERT INTO testrevs (id, rev, at) VALUES (?, ?, ?)", t.id, t.rev, now - back);
          this.hub.sql.exec("UPDATE testrevs SET until = ? WHERE id = ? AND rev < ? AND until IS NULL", now, t.id, t.rev);
        }
        // what this rev asked for (proof, time, version, question): a late answer to an older rev is checked against its own rev
        this.hub.sql.exec("UPDATE testrevs SET data = ? WHERE id = ? AND rev = ?", data, t.id, t.rev);
        changed++;
      }
      // tests no longer in the chat's file: kept (their results and points stay), just not listed
      for (const r of this.hub.rows("SELECT id FROM tests WHERE slug = ? AND gone = 0", slug)) {
        if (!keep.has(r.id)) { this.hub.sql.exec("UPDATE tests SET gone = 1 WHERE id = ?", r.id); changed++; }
      }
    }
    if (changed) this.bump();
    return json({ ok: true, changed, tests: count, v: this.ver() });
  }
  close(b) {
    const id = String(b.id || "");
    const t = ID.test(id) && this.hub.one("SELECT * FROM tests WHERE id = ?", id);
    if (!t) return json({ error: "no such test" }, 404);
    const oc = b.closed === true ? 1 : b.closed === false ? 0 : null;
    const eff = oc === null ? !!t.fclosed : !!oc;
    const was = t.oclosed === null ? !!t.fclosed : !!t.oclosed;
    this.hub.sql.exec("UPDATE tests SET oclosed = ?, closed_at = ? WHERE id = ?", oc, eff ? (was && t.closed_at ? t.closed_at : Date.now()) : null, id);
    this.bump();
    return json({ ok: true, closed: eff, v: this.ver() });
  }

  voidIt(b) {
    const w = line(b.w, 40), id = String(b.id || ""), rev = Number(b.rev);
    const row = w && ID.test(id) && Number.isInteger(rev) && this.hub.one("SELECT void, rid, at FROM tresults WHERE w = ? AND id = ? AND rev = ?", w, id, rev);
    if (!row) return json({ error: "no such result" }, 404);
    // (audit #5) a void is for the answer he saw: refused when it was replaced since (the app sends its rid and time)
    if (b.lift !== true && (String(b.rid || "") !== row.rid || Math.floor(Number(b.at)) !== row.at)) return json({ error: "The answer changed since you looked at it - look again." }, 409);
    const now = Date.now();
    if (b.lift === true) this.hub.sql.exec("UPDATE tresults SET void = NULL, void_at = NULL, vwhy = NULL WHERE w = ? AND id = ? AND rev = ?", w, id, rev);
    else {
      const why = line(b.why, 120) || "Voided by the developer.";
      this.hub.sql.exec("UPDATE tresults SET void = ?, void_at = ?, vwhy = ? WHERE w = ? AND id = ? AND rev = ?", why, now, why, w, id, rev);
    }
    this.hub.sql.exec("UPDATE tshots SET del_after = ? WHERE w = ? AND id = ? AND rev = ?", now + 30 * DAY * 1000, w, id, rev);
    this.bump();
    return json({ ok: true, v: this.ver() });
  }
  // Jeffrey's OK: one result, or every waiting one of a tester - only the answers as he saw them (audit #5: an answer
  // replaced or added after he opened the page was approved too). The app sends each answer's rid and time.
  approve(b) {
    const w = line(b.w, 40), now = Date.now();
    if (!w) return json({ error: "no tester" }, 400);
    const items = (b.all === true ? (Array.isArray(b.items) ? b.items : []) : [b]).slice(0, 500)
      .filter((x) => x && ID.test(String(x.id || "")) && Number.isInteger(Number(x.rev)) && RID.test(String(x.rid || "")) && Number.isFinite(Number(x.at)));
    if (!items.length) return json({ error: "This list changed since you opened it - look again (update ForeverDB Sync if this stays)." }, 409);
    const rows = [];
    for (const x of items) {
      const r = this.hub.one("SELECT id, rev FROM tresults WHERE w = ? AND id = ? AND rev = ? AND rid = ? AND at = ? AND void IS NULL" + (b.all === true ? " AND c = 'wait'" : ""),
        w, String(x.id), Number(x.rev), String(x.rid), Math.floor(Number(x.at)));
      if (r) rows.push(r);
    }
    if (!rows.length) return json({ error: "The answer changed since you looked at it - look again." }, 409);
    for (const r of rows) {
      this.hub.sql.exec("UPDATE tresults SET c = 'ok', decided = ?, sample = NULL WHERE w = ? AND id = ? AND rev = ?", now, w, r.id, r.rev);
      this.hub.sql.exec("UPDATE tshots SET del_after = ? WHERE w = ? AND id = ? AND rev = ?", now + 30 * DAY * 1000, w, r.id, r.rev);
    }
    this.bump();
    return json({ ok: true, approved: rows.length, changed: items.length - rows.length, v: this.ver() });
  }
  shot(url) {
    const r = this.hub.one("SELECT data FROM tshots WHERE w = ? AND id = ? AND rev = ? AND n = ?", line(url.searchParams.get("w"), 40),
      String(url.searchParams.get("id") || ""), Number(url.searchParams.get("rev")), Number(url.searchParams.get("n")));
    if (!r) return json({ error: "no such picture" }, 404);
    return json({ data: r.data });
  }
  // a proof picture for my current result (at most 2)
  addShot(b, w) {
    const rid = String(b.rid || ""), n = Number(b.n), data = String(b.data || "");
    if (!RID.test(rid) || ![1, 2].includes(n)) return json({ error: "bad picture" }, 400);
    if (data.length > MAX_SHOT || !/^\/9j\/[A-Za-z0-9+/=]+$/.test(data)) return json({ error: "not a JPEG, or too large" }, 400);
    const row = this.hub.one("SELECT id, rev, c, decided, void FROM tresults WHERE w = ? AND rid = ?", w.name, rid);
    if (!row) return json({ error: "no such result" }, 404);
    // once Jeffrey decided, the pictures he saw stay as they were (audit #13)
    if (row.decided) return json({ error: "already decided" }, 409);
    // only where a picture can matter: the test asks for one, or the result waits for Jeffrey
    const t = this.hub.one("SELECT data FROM tests WHERE id = ?", row.id);
    let pr = []; try { pr = JSON.parse(t.data).pr || []; } catch (e) { pr = []; }
    if (row.c !== "wait" && !pr.some((x) => /^(picture|screenshot)\b/.test(x))) return json({ error: "no picture needed" }, 409);
    // at most 40 MB of pictures per tester at a time (they go 30 days after the decision, 60 days at the latest)
    const size = Math.floor(data.length * 3 / 4);
    const used = this.hub.one("SELECT COALESCE(SUM(size), 0) AS s FROM tshots WHERE w = ? AND NOT (id = ? AND rev = ? AND n = ?)", w.name, row.id, row.rev, n).s;
    if (used + size > 40 * 1024 * 1024) return json({ error: "too many pictures waiting" }, 507);
    const now = Date.now();
    const del = now + (row.decided || row.void !== null || row.c === "ok" ? 30 : 60) * DAY * 1000;
    this.hub.sql.exec("INSERT INTO tshots (w, id, rev, n, data, size, at, del_after) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(w, id, rev, n) DO UPDATE SET data = excluded.data, size = excluded.size, at = excluded.at, del_after = excluded.del_after",
      w.name, row.id, row.rev, n, data, size, now, del);
    const pics = this.hub.one("SELECT COUNT(*) AS n FROM tshots WHERE w = ? AND id = ? AND rev = ?", w.name, row.id, row.rev).n;
    this.hub.sql.exec("UPDATE tresults SET pics = ? WHERE w = ? AND id = ? AND rev = ?", pics, w.name, row.id, row.rev);
    this.recheck(w.name, row.id, row.rev);
    this.bump();
    return json({ ok: true, pics });
  }
  // out of 256: about 1 in 10 (TESTING_SAMPLE overrides it, for the local test server only)
  sampleRate() { const v = Number(this.hub.env && this.hub.env.TESTING_SAMPLE); return Number.isFinite(v) && v >= 0 && v <= 256 ? v : 26; }
  sweep() {
    if (Date.now() - (this.swept || 0) < 3600000) return;
    this.swept = Date.now();
    this.hub.sql.exec("DELETE FROM tshots WHERE del_after IS NOT NULL AND del_after < ?", Date.now());
  }

  // ------------------------------------------------------------------ was it really tested?
  // the reasons a result waits (empty = it counts by itself). test = the server's copy, row = the stored result.
  reasons(test, row, w) {
    const why = [];
    let ev = null;
    try { ev = row.ev ? JSON.parse(row.ev) : null; } catch (e) { ev = null; }
    const fail = row.r !== "ok";
    if (!ev) why.push("Nothing seen in game (answered without the test running)");
    else {
      let seenOne = false;                                                 // at least one of the test's signs really there
      for (const sgn of test.pr || []) {
        const { k, need } = needOf(sgn);
        let have = Math.ceil(Number(ev.n[sgn]) || 0);
        if (k === "picture") have = Math.min(have, row.pics || 0);          // only pictures that really arrived count
        const there = ev.ok.includes(sgn) && have >= need;
        if (fail && (k === "window" || k === "picture")) { if (there && k === "window") seenOne = true; continue; }   // (a seen window counts for "Not working")
        if (there) seenOne = true;
        else why.push("Not seen: " + sgn + " (" + have + " of " + need + ")");
      }
      // every step ticked (need = 0) with a sign really seen: done before the time is up (R-3); a test with only a question still needs the time
      const stepsDone = ev.need === 0 && seenOne;
      const tn = timeNeed(test.m, row.r);
      if (ev.t < tn && !stepsDone) why.push(`Played ${ev.t} s of ${tn} s`);
      // (the answer's time can't be later than when it arrived: a time set ahead can't make room for more play)
      const at = Math.min(row.at || 0, Math.floor((row.recv || Date.now()) / 1000));
      if (!ev.st) why.push("Start time not seen");
      else if (ev.t > at - ev.st + 60) why.push("More time played than since the test was started");
    }
    // (audit #2) an answer or a run from before this version of the test was published (test.pub: seconds, when known)
    // (15 minutes' room for a PC clock that's a little behind)
    // (by the server's clock where it has one: an answer's time can't be later than when it arrived)
    const atEff = Math.min(row.at || 0, Math.floor((row.recv || Date.now()) / 1000));
    if (test.pub && (atEff < test.pub - 900 || (ev && ev.st && ev.st < test.pub - 900))) why.push("Answered before this version of the test was published");
    if (test.q && letters(row.x) < 3) why.push("No answer to the question");
    if (test.v && (!row.av || newer(test.v, row.av))) why.push(row.av ? `Addon ${row.av} is older than the test (${test.v})` : "The addon's version wasn't sent");
    if (row.xn && row.xn.length > 15) {
      const same = this.hub.one("SELECT w, id FROM tresults WHERE xn = ? AND NOT (w = ? AND id = ?) LIMIT 1", row.xn, w, test.id);
      if (same) why.push(same.w === w ? "Same words as his answer to another test" : "Same words as another tester's answer");
    }
    return why;
  }
  // a tester's active time over all his results can't be longer than the time they span
  // (results() works it out once after its whole batch is in - review r3 L4 / round 2)
  overlap(w) {
    // runs that overlap in time are grouped; a group's active time can't be longer than the time it spans.
    // -> the "id@rev" of every run in a group that doesn't fit
    const rows = this.hub.rows("SELECT id, rev, ev, at, recv FROM tresults WHERE w = ? AND ev IS NOT NULL", w);
    const runs = [];
    for (const r of rows) {
      let ev; try { ev = JSON.parse(r.ev); } catch (e) { continue; }
      if (!ev.st) continue;
      const end = Math.min(r.at || 0, Math.floor((r.recv || 0) / 1000) || r.at || 0);
      // (audit #4) a run spans its active time plus some room, not back to a start days ago: one long run made every run
      // inside it fit
      const t = ev.t || 0, s0 = Math.max(ev.st, end - Math.max(2 * t, t + 1800));
      if (end > s0) runs.push({ k: r.id + "@" + r.rev, s: s0, e: end, t });
    }
    runs.sort((x, y) => x.s - y.s);
    const bad = new Set();
    for (let i = 0; i < runs.length;) {
      let j = i, end = runs[i].e, sum = 0;
      while (j < runs.length && runs[j].s < end) { end = Math.max(end, runs[j].e); sum += runs[j].t; j++; }
      if (j - i > 1 && sum > end - runs[i].s + 60) for (let k = i; k < j; k++) bad.add(runs[k].k);
      i = j;
    }
    return bad;
  }
  // work c out again (a waiting one can get its proof later); Jeffrey's decision and a picked sample stay
  // strict: the run itself changed (another result or what was seen) - worked out from scratch, an earlier ok doesn't carry over
  recheck(w, id, rev, noOverlap, strict) {
    const row = this.hub.one("SELECT * FROM tresults WHERE w = ? AND id = ? AND rev = ?", w, id, rev);
    const t = this.hub.one("SELECT data FROM testrevs WHERE id = ? AND rev = ? AND data IS NOT NULL", id, rev) || this.hub.one("SELECT data FROM tests WHERE id = ?", id);
    if (!row || !t) return;
    let test; try { test = JSON.parse(t.data); } catch (e) { return; }
    const pub = this.hub.one("SELECT at FROM testrevs WHERE id = ? AND rev = ?", id, rev);
    if (pub && pub.at) test.pub = Math.floor(pub.at / 1000);
    const why = this.reasons(test, row, w);
    const proofok = why.length ? 0 : 1;
    if (!why.length && !noOverlap && this.overlap(w).has(id + "@" + rev)) why.push(OVERLAP);
    if (row.sample) why.push(row.sample);
    let c = row.c;
    if (row.decided) c = "ok";
    else if (strict || row.c !== "ok" || row.sample) c = why.length ? "wait" : "ok";          // an ok stays ok; a waiting one can become ok
    this.hub.sql.exec("UPDATE tresults SET c = ?, why = ?, proofok = ? WHERE w = ? AND id = ? AND rev = ?", c, why.join("; ").slice(0, 600), proofok, w, id, rev);
  }

  // ------------------------------------------------------------------ testers
  // R-3: answers sent before the server knew need = 0 are worked out again, once
  stepsDoneOnce() {
    if (this.hub.one("SELECT v FROM meta WHERE k = 'testing_r3'")) return false;
    // (CC Tester 1.2.0's Proof.lua always sent need >= 10, so a stored 0 is a real "all steps done")
    const rows = this.hub.rows("SELECT w, id, rev FROM tresults WHERE c = 'wait' AND void IS NULL AND ev LIKE '%\"need\":0,%'");
    for (const r of rows) this.recheck(r.w, r.id, r.rev);
    this.hub.sql.exec("INSERT INTO meta (k, v) VALUES ('testing_r3', '1') ON CONFLICT(k) DO UPDATE SET v = '1'");
    return rows.length > 0;
  }
  shared(v) {
    if (this.cache.has(v)) return this.cache.get(v);
    this.sweep();
    const now = Date.now();
    const tests = this.hub.rows("SELECT * FROM tests");
    const list = [], open = [], info = new Map();
    for (const t of tests) {
      let d;
      try { d = JSON.parse(t.data); } catch (e) { continue; }
      const closed = t.oclosed === null ? !!t.fclosed : !!t.oclosed;
      d.closed = closed;
      d.byOwner = t.oclosed !== null;
      if (t.closed_at) d.closedAt = Math.floor(t.closed_at / 1000);
      info.set(t.id, { rev: t.rev, closed, gone: !!t.gone, recent: !closed || (t.closed_at && now - t.closed_at < 30 * DAY * 1000), n: d.n, t: d.t });
      if (!t.gone) list.push(d);
      if (!t.gone && !closed) open.push(d);
    }
    const all = this.hub.rows("SELECT w, id, rev, rid, r, u, x, at, av, gv, cl, lv, src, p, void, void_at, c, why, ev, pics, proofok FROM tresults");
    // voided rids per tester (received before the void): refused, never in got / by / points
    // (also after a changed answer cleared the void itself: the rids from before it stay refused - vwhy keeps the reason)
    const voids = this.hub.rows("SELECT r.w, t.rid, r.vwhy FROM tresults r JOIN trids t ON t.w = r.w AND t.id = r.id AND t.rev = r.rev WHERE r.void_at IS NOT NULL AND t.first <= r.void_at");
    const voided = {};
    for (const x of voids) (voided[x.w] || (voided[x.w] = {}))[x.rid] = x.vwhy || "Voided by the developer.";
    const by = {}, owner = {}, board = new Map(), earned = {}, mineAll = {}, waiting = [];
    for (const r of all) {
      const hidden = r.void !== null;
      const c = r.c === "wait" ? "wait" : "ok";
      const e = { w: r.w, rev: r.rev, r: r.r, u: r.u, x: r.x, at: r.at, av: r.av, gv: r.gv, cl: r.cl, lv: r.lv, src: r.src, p: r.p || 0, c };
      (owner[r.id] || (owner[r.id] = [])).push(Object.assign({ rid: r.rid }, e, hidden ? { void: r.void, pts: r.p || 0, hidden } : {}));      // (rid: the owner's app says which answer it approves / voids)
      if (hidden) continue;
      const b = board.get(r.w) || { w: r.w, p: 0, wait: 0, ok: 0, fail: 0, at: 0 };
      if (c === "ok") b.p += r.p || 0; else b.wait += r.p || 0;
      if (r.r === "ok") b.ok++; else b.fail++; b.at = Math.max(b.at, r.at || 0);
      board.set(r.w, b);
      const t = info.get(r.id);
      (earned[r.w] || (earned[r.w] = [])).push({ id: r.id, rev: r.rev, n: t ? t.n : "", t: t ? t.t : r.id, p: r.p || 0, c, at: r.at });
      (mineAll[r.w] || (mineAll[r.w] = [])).push(Object.assign({ id: r.id }, e));
      if (t && !t.gone && t.rev === r.rev && t.recent) (by[r.id] || (by[r.id] = [])).push(e);
      if (c === "wait") {
        let ev = null; try { ev = r.ev ? JSON.parse(r.ev) : null; } catch (err) { ev = null; }
        waiting.push({ w: r.w, id: r.id, rev: r.rev, rid: r.rid, r: r.r, u: r.u, x: r.x, at: r.at, av: r.av, p: r.p || 0, why: r.why || "", pics: r.pics || 0, ev, t: t ? t.t : r.id, n: t ? t.n : "" });
      }
    }
    // a second tester with the same answer and full proof: a hint next to a waiting one
    for (const x of waiting) x.same = all.filter((r) => r.id === x.id && r.rev === x.rev && r.w !== x.w && r.r === x.r && r.proofok && r.void === null).map((r) => r.w);
    for (const k of Object.keys(by)) by[k].sort((a, b) => b.at - a.at);
    for (const k of Object.keys(owner)) owner[k].sort((a, b) => b.at - a.at);
    for (const k of Object.keys(earned)) earned[k].sort((a, b) => b.at - a.at);
    waiting.sort((a, b) => a.at - b.at);
    const value = { list, open, by, owner, voided, earned, mineAll, waiting, board: [...board.values()].sort((a, b) => b.p - a.p || b.at - a.at) };
    this.cache.set(v, value);
    for (const k of [...this.cache.keys()].sort((a, b) => a - b).slice(0, -2)) this.cache.delete(k);
    return value;
  }
  state(url, w) {
    // (the one-off R-3 recheck: one meta row per server start, then nothing; it bumps the version so every app fetches again)
    if (!this.r3done) { this.r3done = true; if (this.stepsDoneOnce()) this.bump(); }
    const v = w.role === "owner" ? this.ver() : this.testerVer(w);
    const asked = url.searchParams.get("v");
    // the app's own check: the version and who it is (a tester removed or added changes the answer)
    const sig = v + ":" + w.role + ":" + w.name;
    if (asked && asked === sig) return json({ same: true, v: sig });
    const s = this.shared(v);
    const mark = (arr) => arr.map((e) => (e.w === w.name ? Object.assign({ me: true }, e) : e));
    const by = {};
    const src = w.role === "owner" ? s.owner : s.by;
    for (const [id, arr] of Object.entries(src)) by[id] = mark(arr);
    const mine = s.board.find((b) => b.w === w.name);
    const board = s.board.map((b) => { const o = { w: b.w, p: b.p, ok: b.ok, fail: b.fail, at: b.at }; if (b.w === w.name) o.me = true; if (w.role === "owner") o.wait = b.wait; return o; });
    const out = {
      v: sig, role: w.role, cents: CENTS, me: { name: w.name, points: mine ? mine.p : 0, wait: mine ? mine.wait : 0, ok: true },
      // (R-12, Jeffrey 2026-12-26: "closed test should be removed") testers see only open tests; the owner all, to reopen one
      list: w.role === "owner" ? s.list : s.open, by, board, voided: s.voided[w.name] || {},
      mine: s.mineAll[w.name] || [],                              // all my results the server has (older revs too), for the game's Earnings
      // Earnings: a tester sees his own list, the owner everybody's
      earned: w.role === "owner" ? s.earned : { [w.name]: s.earned[w.name] || [] },
    };
    if (w.role === "owner") out.waiting = s.waiting;           // the reasons and what was seen: Jeffrey only
    return json(out);
  }
  results(list, w) {
    const got = {}, failed = {}, touched = [];
    const now = Date.now(), nowS = Math.floor(now / 1000);
    let changed = 0;
    for (const x of list.slice(0, MAX_RESULTS)) {
      if (!x || typeof x !== "object" || !RID.test(String(x.rid || ""))) continue;
      const rid = String(x.rid), id = String(x.id || ""), rev = Number(x.rev), at = Math.floor(Number(x.at));
      const t = ID.test(id) && this.hub.one("SELECT rev, data, gone, fclosed, oclosed FROM tests WHERE id = ?", id);
      if (!t) { failed[rid] = "There's no such test (any more)."; continue; }
      const rv = Number.isInteger(rev) && this.hub.one("SELECT data, at, until FROM testrevs WHERE id = ? AND rev = ?", id, rev);
      if (!rv) { failed[rid] = "That version of the test never existed."; continue; }
      // (R-12) a closed or removed test takes no new answers; one already here is confirmed as it is
      const shut = !!t.gone || (t.oclosed === null || t.oclosed === undefined ? !!t.fclosed : !!t.oclosed);
      if (x.r !== "ok" && x.r !== "fail") { failed[rid] = "The answer has to be working or not working."; continue; }
      if (!Number.isFinite(at) || at < 1600000000 || at > nowS + DAY) { failed[rid] = "The time on the answer is wrong."; continue; }
      const u = [1, -1, 0].includes(Number(x.u)) ? Number(x.u) : 0;
      const lv = Math.max(0, Math.min(100, Math.floor(Number(x.lv) || 0)));
      const row = this.hub.one("SELECT at, rid, r, void, void_at, vwhy, c, ev, decided FROM tresults WHERE w = ? AND id = ? AND rev = ?", w.name, id, rev);
      const seen = this.hub.one("SELECT first FROM trids WHERE w = ? AND id = ? AND rev = ? AND rid = ?", w.name, id, rev, rid);
      // a voided result: every rid received before the void stays refused, however often it comes
      if (row && row.void_at && seen && seen.first <= row.void_at) { failed[rid] = row.vwhy || "Voided by the developer."; continue; }
      // while it is voided, nothing no newer than the voided answer is taken, a new rid or not (review r3 L3)
      if (row && row.void !== null && row.at >= at) { failed[rid] = row.vwhy || "Voided by the developer."; continue; }
      if (shut && !(row && row.at >= at)) { failed[rid] = "This test is closed - it takes no new answers."; continue; }
      if (!seen) {
        this.hub.sql.exec("INSERT OR IGNORE INTO trids (rid, w, id, rev, first) VALUES (?, ?, ?, ?, ?)", rid, w.name, id, rev, now);
        // (audit #15) about 20 rids per answer; those from before a void are kept (they stay refused)
        const extra = this.hub.rows("SELECT rid FROM trids WHERE w = ? AND id = ? AND rev = ? AND first > ? ORDER BY first DESC LIMIT -1 OFFSET 20",
          w.name, id, rev, (row && row.void_at) || 0);
        for (const e of extra) this.hub.sql.exec("DELETE FROM trids WHERE w = ? AND id = ? AND rev = ? AND rid = ?", w.name, id, rev, e.rid);
      }
      const ev = cleanEv(x.ev);
      if (row && row.at >= at) {
        // older or the same answer: confirmed as it is. Proof that came later for the same answer still counts (4a #7).
        if (ev && row.at === at && row.c === "wait" && JSON.stringify(ev) !== row.ev) {
          this.hub.sql.exec("UPDATE tresults SET ev = ? WHERE w = ? AND id = ? AND rev = ?", JSON.stringify(ev), w.name, id, rev);
          this.recheck(w.name, id, rev, true); touched.push([id, rev, row.c !== "ok"]); changed++;
        }
        got[rid] = at; continue;
      }
      let p = 1, sample = null;
      if (!row) {
        // the points: what the answered version was worth, fixed when the result first arrives (a changed answer keeps
        // them; audit #3: they came from the newest version)
        try { p = Math.max(1, Math.floor(Number(JSON.parse(rv.data || t.data).w) || 1)); } catch (e) { p = 1; }
        // a new tester's answers wait until 10 of his were approved (audit #2: it counted answers sent, so the 11th
        // counted by itself); after that about 1 in 10, picked here, waits too (the tester isn't told why)
        const n = this.hub.one("SELECT COUNT(*) AS n FROM tresults WHERE w = ? AND decided IS NOT NULL AND void IS NULL", w.name).n;
        if (w.role === "owner") sample = null;                      // (Jeffrey doesn't approve his own answers; the proof checks still apply)
        else if (n < 10) sample = "One of his first 10 answers";
        else if (rev !== t.rev && !(rv.at && (!rv.until || nowS <= Math.floor(rv.until / 1000) + DAY))) sample = "An answer to an older version of the test, given after it was replaced";
        else if (crypto.getRandomValues(new Uint8Array(1))[0] < this.sampleRate()) sample = "Picked at random for a look";
      } else if (row.void !== null) sample = "Changed after it was voided";
      const xx = block(x.x, 1000);
      this.hub.sql.exec(`INSERT INTO tresults (w, id, rev, rid, r, u, x, at, av, gv, cl, lv, fa, src, recv, p, ev, xn, c, sample) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'wait', ?)
        ON CONFLICT(w, id, rev) DO UPDATE SET rid = excluded.rid, r = excluded.r, u = excluded.u, x = excluded.x, at = excluded.at, av = excluded.av,
        gv = excluded.gv, cl = excluded.cl, lv = excluded.lv, fa = excluded.fa, src = excluded.src, recv = excluded.recv, ev = excluded.ev, xn = excluded.xn`,
      w.name, id, rev, rid, x.r, u, xx, at, line(x.av, 30), line(x.gv, 30), line(x.cl, 20).toUpperCase().replace(/[^A-Z]/g, ""), lv,
      ["Horde", "Alliance"].includes(x.fa) ? x.fa : "", x.src === "app" ? "app" : "game", now, p, ev ? JSON.stringify(ev) : null, normText(xx).slice(0, 200), sample);
      if (row && row.void !== null) this.hub.sql.exec("UPDATE tresults SET void = NULL, sample = ?, c = 'wait', decided = NULL WHERE w = ? AND id = ? AND rev = ?", sample, w.name, id, rev);
      // (audit #14) another result, or another run, replacing one that counted: checked again from scratch, and an earlier
      // OK of Jeffrey's no longer covers it. Changed words or thumb alone keep it as it was.
      const strict = !!row && row.void === null && (row.r !== x.r || (ev ? JSON.stringify(ev) : null) !== row.ev);
      // (a tester's own answers never wait for Jeffrey: the owner's don't either)
      if (strict && row.decided) this.hub.sql.exec("UPDATE tresults SET decided = NULL, sample = ? WHERE w = ? AND id = ? AND rev = ?", w.role === "owner" ? null : "Changed after it was approved", w.name, id, rev);
      this.recheck(w.name, id, rev, true, strict); touched.push([id, rev, !row || row.c !== "ok" || strict]);
      got[rid] = at;
      changed++;
    }
    // one tester's test times can't overlap: checked once, with the whole batch in; what just arrived and would count waits
    const lap = touched.length ? this.overlap(w.name) : new Set();
    if (lap.size) {
      for (const [id, rev, fresh] of touched) {
        if (!lap.has(id + "@" + rev)) continue;
        const r = this.hub.one("SELECT c, decided, why FROM tresults WHERE w = ? AND id = ? AND rev = ?", w.name, id, rev);
        // (by what it was before this batch: one that was waiting and got its proof now is checked too - review round 3)
        if (r && !r.decided && fresh && !String(r.why || "").includes(OVERLAP)) this.hub.sql.exec("UPDATE tresults SET c = 'wait', why = ? WHERE w = ? AND id = ? AND rev = ?", (r.why ? r.why + "; " : "") + OVERLAP, w.name, id, rev);
      }
    }
    if (changed) {
      this.bump();
      (this.fresh || (this.fresh = new Map())).set(w.name, this.ver());
      if (this.fresh.size > 200) this.fresh.delete(this.fresh.keys().next().value);
    }
    return json({ ok: true, got, failed, v: this.ver() });
  }
}
// "0.6.79" newer than "0.6.71"? (numbers part by part)
function newer(a, b) {
  const x = String(a).split(/[^0-9]+/).filter(Boolean).map(Number), y = String(b).split(/[^0-9]+/).filter(Boolean).map(Number);
  for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
  return false;
}
