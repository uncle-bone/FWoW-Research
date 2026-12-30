import { readJson, SMALL } from "./body.js";
// The owner's view of the collectors (user, 2026-12-12): who has ForeverDB Sync open, who is playing, when they last
// played, game / app versions, which addons they run, and all their stats. Players don't see any of it (the public
// stats have no online count either).
//
//   POST /v1/presence          the app checks in every 3 minutes: { app, wow, running, lastPlayed, game, addonsHash, addons? }  (X-Install)
//                              answers { needAddons } when the server doesn't have that addon list yet
//   GET  /v1/owner/collectors  everyone, newest activity first, + totals and the most used addons                     (X-Install, owner)
//   POST /v1/builder/finds      { finds: [{ k, t }] } what a player found with DB-Builder -> { ok, have, points, nick }              (X-Install)
//   POST /v1/owner/points       { user, p, why } the owner gives points (or takes some back)                            (X-Install, owner)
//   GET  /v1/owner/collector   ?id=<user id>  one collector in full                                                   (X-Install, owner)
const FIND = /^(?:[vtre]:[1-9]\d{0,8}|g:[cqoi][1-9]\d{0,8})$/, FINDS_MAX = 20000, FINDS_AT_ONCE = 500;
const DAY_USER = 1000, DAY_IP = 2000, DAY_ALL = 20000;                 // new finds a day (the free plan: 100,000 rows written, 5 million read)
const ONLINE_MS = 7 * 60000;        // checked in within this -> "app open"
const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });
const line = (s, n) => String(s == null ? "" : s).replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, n);

export class Collectors {
  constructor(hub) {
    this.hub = hub;
    hub.sql.exec(`CREATE TABLE IF NOT EXISTS presence (
      user TEXT PRIMARY KEY, at INTEGER, first INTEGER, app TEXT, wow INTEGER, running INTEGER, playing_since INTEGER, last_played INTEGER,
      game TEXT, addons_hash TEXT, addons TEXT, addons_at INTEGER, os TEXT)`);
    // DB-Builder: one row a player and find, so the same one never counts twice; points are only ever given by hand
    hub.sql.exec("CREATE TABLE IF NOT EXISTS finds (user TEXT, k TEXT, at INTEGER, got INTEGER, PRIMARY KEY (user, k)) WITHOUT ROWID");
    // how many a player has, today's, and his points: one small row instead of counting each time
    hub.sql.exec("CREATE TABLE IF NOT EXISTS finders (user TEXT PRIMARY KEY, n INTEGER, day INTEGER, today INTEGER, points INTEGER) WITHOUT ROWID");
    this.day = { d: 0, all: 0, ip: new Map() };
    hub.sql.exec("CREATE TABLE IF NOT EXISTS points (id INTEGER PRIMARY KEY AUTOINCREMENT, user TEXT, p INTEGER, why TEXT, at INTEGER)");
    hub.sql.exec("CREATE INDEX IF NOT EXISTS points_user ON points (user)");
  }
  checkIn(b, u) {
    const now = Date.now();
    const was = this.hub.one("SELECT running, playing_since, addons_hash, first FROM presence WHERE user = ?", u.id);
    const running = b.running ? 1 : 0;
    const since = running ? (was && was.running && was.playing_since ? was.playing_since : now) : null;
    const last = running ? now : Math.max(Number(b.lastPlayed) || 0, 0) || null;
    const hash = line(b.addonsHash, 64);
    let addons = null;
    if (Array.isArray(b.addons)) {
      addons = JSON.stringify(b.addons.slice(0, 400).map((a) => ({ n: line(a && a.n, 64), t: line(a && a.t, 80), v: line(a && a.v, 40), on: !!(a && a.on), mine: !!(a && a.mine) })).filter((a) => a.n));
    }
    this.hub.sql.exec(`INSERT INTO presence (user, at, first, app, wow, running, playing_since, last_played, game, addons_hash, addons, addons_at, os)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT (user) DO UPDATE SET at = excluded.at, app = excluded.app, wow = excluded.wow, running = excluded.running,
        playing_since = excluded.playing_since, last_played = COALESCE(excluded.last_played, presence.last_played), game = excluded.game,
        os = excluded.os, addons_hash = CASE WHEN excluded.addons IS NOT NULL THEN excluded.addons_hash ELSE presence.addons_hash END,
        addons = COALESCE(excluded.addons, presence.addons), addons_at = CASE WHEN excluded.addons IS NOT NULL THEN excluded.addons_at ELSE presence.addons_at END`,
      u.id, now, (was && was.first) || now, line(b.app, 20), b.wow ? 1 : 0, running, since, last, line(b.game, 40), hash, addons, addons ? now : null, line(b.os, 30));
    const have = this.hub.one("SELECT addons_hash, addons FROM presence WHERE user = ?", u.id);
    return json({ ok: true, needAddons: !!hash && (!have.addons || have.addons_hash !== hash) });
  }

  finder(user) { return this.hub.one("SELECT n, day, today, points FROM finders WHERE user = ?", user) || { n: 0, day: 0, today: 0, points: 0 }; }
  keepFinder(user, f) {
    this.hub.sql.exec(`INSERT INTO finders (user, n, day, today, points) VALUES (?, ?, ?, ?, ?) ON CONFLICT (user) DO UPDATE SET n = excluded.n,
      day = excluded.day, today = excluded.today, points = excluded.points`, user, f.n, f.day, f.today, f.points);
  }
  finds(b, u, ip) {
    const now = Date.now(), list = Array.isArray(b.finds) ? b.finds.slice(0, FINDS_AT_ONCE) : [], day = Math.floor(now / 86400000);
    if (this.day.d !== day) this.day = { d: day, all: 0, ip: new Map() };
    const f = this.finder(u.id), got = [], seen = new Set(), n0 = f.n;
    if (f.day !== day) { f.day = day; f.today = 0; }
    let enough = false;                                              // -> the app comes back with the rest much later
    for (const e of list) {
      const k = String((e && e.k) || ""), t = Math.floor(Number(e && e.t));
      if (!FIND.test(k) || seen.has(k)) continue;
      const from = (ip && this.day.ip.get(ip)) || 0;
      if (f.n >= FINDS_MAX || f.today >= DAY_USER || from >= DAY_IP || this.day.all >= DAY_ALL) { enough = true; break; }
      seen.add(k); got.push(k);
      if (this.hub.one("SELECT 1 AS y FROM finds WHERE user = ? AND k = ?", u.id, k)) continue;
      this.hub.sql.exec("INSERT INTO finds (user, k, at, got) VALUES (?, ?, ?, ?)", u.id, k, t > 0 && t * 1000 < now + 86400000 ? t : Math.floor(now / 1000), now);
      f.n++; f.today++; this.day.all++; if (ip) this.day.ip.set(ip, from + 1);
    }
    if (f.n !== n0) this.keepFinder(u.id, f);
    return json({ ok: true, got, have: f.n, points: f.points, nick: u.nick, enough });
  }
  givePoints(b) {
    const user = String(b.user || ""), p = Number(b.p);
    if (!Number.isInteger(p) || !p || Math.abs(p) > 1000000) return json({ error: "a whole number, please" }, 400);
    if (!this.hub.one("SELECT 1 AS y FROM users WHERE id = ?", user)) return json({ error: "no such collector" }, 404);
    this.hub.sql.exec("INSERT INTO points (user, p, why, at) VALUES (?, ?, ?, ?)", user, p, line(b.why, 120), Date.now());
    const f = this.finder(user);
    f.points = this.hub.one("SELECT COALESCE(SUM(p), 0) AS n FROM points WHERE user = ?", user).n;
    this.keepFinder(user, f);
    return json({ ok: true, points: f.points });
  }
  // a junk sender's finds go with its uploads; points stay: the owner gave them by hand and can take them back by hand
  dropFinds(user) { this.hub.sql.exec("DELETE FROM finds WHERE user = ?", user); const f = this.finder(user); f.n = 0; this.keepFinder(user, f); }

  // everything known about each collector: one grouped pass over each table (not one query per collector -
  // that read the whole sync history once per player and used up the free plan's daily reads, 2026-12-12)
  rows(onlyId) {
    const now = Date.now(), day = now - 86400000;
    const inChat = new Set(this.hub.ctx.getWebSockets().map((ws) => { try { return (ws.deserializeAttachment() || {}).id; } catch (e) { return null; } }));
    const by = (list) => new Map(list.map((r) => [r.user, r]));
    const one = !!onlyId;
    const W = one ? "WHERE user = ?" : "", A = one ? [onlyId] : [];
    // running totals per player (sum_users); "today" only for one collector (index syncs_user) - the list shows it per day overall
    const up = by(this.hub.rows(`SELECT user, entries, batches, syncs, last_sync AS last FROM sum_users ${W}`, ...A));
    const sy = new Map();
    if (one) sy.set(onlyId, this.hub.one(`SELECT COUNT(*) AS today, COALESCE(SUM(entries), 0) AS etoday FROM syncs WHERE user = ? AND at > ?`, onlyId, day));
    const bg = by(this.hub.rows(`SELECT user, COUNT(*) AS n FROM bugs ${W} GROUP BY user`, ...A));
    const ch = by(this.hub.rows(`SELECT user, COUNT(*) AS n FROM chat ${W} GROUP BY user`, ...A));
    const totalEntries = one ? this.hub.everyone().all.entries : [...up.values()].reduce((n, r) => n + r.entries, 0);
    const people = this.hub.rows(`SELECT u.id, u.nick, u.created, u.muted, u.dev, u.owner,
        p.at AS seen, p.first, p.app, p.wow, p.running, p.playing_since, p.last_played, p.game, p.addons, p.addons_at, p.os
      FROM users u LEFT JOIN presence p ON p.user = u.id ${one ? "WHERE u.id = ?" : ""}`, ...A);
    return people.map((r) => {
      const U = up.get(r.id) || {}, S = sy.get(r.id) || {}, B = bg.get(r.id) || {}, C = ch.get(r.id) || {};
      if (!(r.seen || U.entries || U.syncs || B.n || C.n)) return null;
      let addons = [];
      try { addons = JSON.parse(r.addons || "[]"); } catch (e) { addons = []; }
      const online = !!(r.seen && now - r.seen < ONLINE_MS);
      return {
        id: r.id, nick: r.nick, joined: r.created, muted: !!r.muted, tester: !!r.dev, owner: !!r.owner,
        online, playing: online && !!r.running, inChat: inChat.has(r.id), seen: r.seen || null, firstSeen: r.first || null,
        playingSince: online && r.running ? r.playing_since : null, lastPlayed: r.last_played || null,
        app: r.app || "", game: r.game || "", os: r.os || "", wowFound: !!r.wow,
        addons, addonsOn: addons.filter((a) => a.on).length, addonsAt: r.addons_at || null,
        entries: U.entries || 0, batches: U.batches || 0, share: totalEntries ? (U.entries || 0) / totalEntries : 0,
        syncs: U.syncs || 0, lastSync: U.last || null, syncsToday: S.today || 0, entriesToday: S.etoday || 0, bugs: B.n || 0, chats: C.n || 0,
      };
    }).filter(Boolean);
  }
  list() { return this.hub.cached("collectors", 60000, () => this.build()); }
  build() {
    const all = this.rows();
    const score = (c) => (c.playing ? 3e15 : c.online ? 2e15 : 0) + Math.max(c.seen || 0, c.lastSync || 0, c.joined || 0);
    all.sort((a, b) => score(b) - score(a));
    const addonUse = {}, apps = {}, games = {};
    for (const c of all) {
      for (const a of c.addons) if (a.on) { const k = a.n; addonUse[k] = addonUse[k] || { n: a.n, t: a.t, mine: a.mine, players: 0 }; addonUse[k].players++; }
      if (c.app) apps[c.app] = (apps[c.app] || 0) + 1;
      if (c.game) games[c.game] = (games[c.game] || 0) + 1;
    }
    const day = Date.now() - 86400000, week = Date.now() - 7 * 86400000;
    return {
      totals: {
        collectors: all.length, online: all.filter((c) => c.online).length, playing: all.filter((c) => c.playing).length,
        inChat: all.filter((c) => c.inChat).length, activeToday: all.filter((c) => Math.max(c.seen || 0, c.lastSync || 0) > day).length,
        activeWeek: all.filter((c) => Math.max(c.seen || 0, c.lastSync || 0) > week).length,
        entries: all.reduce((n, c) => n + c.entries, 0),
        entriesToday: (this.hub.one("SELECT COALESCE(SUM(entries), 0) AS n FROM sum_days WHERE day = ?", Math.floor(Date.now() / 86400000)) || {}).n || 0,
      },
      apps, games,
      addons: Object.values(addonUse).sort((a, b) => b.players - a.players || a.n.localeCompare(b.n)).slice(0, 60),
      collectors: all.map(({ addons, ...c }) => c),
    };
  }
  one(url) {
    const id = String(url.searchParams.get("id") || "");
    const c = this.rows(id)[0];
    if (!c) return json({ error: "no such collector" }, 404);
    const perTable = {};
    for (const r of this.hub.rows("SELECT counts FROM uploads WHERE user = ?", id)) {
      let x = {};
      try { x = JSON.parse(r.counts || "{}"); } catch (e) { x = {}; }
      for (const [t, n] of Object.entries(x)) perTable[t] = (perTable[t] || 0) + n;
    }
    const recent = this.hub.rows("SELECT at, entries FROM syncs WHERE user = ? ORDER BY at DESC LIMIT 25", id);   // index syncs_user
    const days = this.hub.rows(`SELECT CAST(at / 86400000 AS INTEGER) AS day, SUM(entries) AS entries, COUNT(*) AS syncs FROM syncs
      WHERE user = ? AND at > ? GROUP BY day ORDER BY day`, id, Date.now() - 30 * 86400000);
    const tickets = this.hub.rows("SELECT id, title, status, created FROM bugs WHERE user = ? ORDER BY id DESC LIMIT 20", id);
    const kinds = {};
    for (const r of this.hub.rows("SELECT SUBSTR(k, 1, 1) AS kind, COUNT(*) AS n FROM finds WHERE user = ? GROUP BY kind", id)) kinds[r.kind] = r.n;
    const builder = { kinds, last: this.hub.rows("SELECT k, at FROM finds WHERE user = ? ORDER BY got DESC, k LIMIT 40", id), points: this.finder(id).points,
      given: this.hub.rows("SELECT p, why, at FROM points WHERE user = ? ORDER BY id DESC LIMIT 20", id) };
    return json({ collector: Object.assign(c, { perTable, recent, days, tickets, builder }) });
  }

  async handle(path, request, url, u, ip) {
    if (path === "presence" && request.method === "POST") {
      const b = await readJson(request, SMALL).catch(() => ({}));
      return this.checkIn(b && typeof b === "object" ? b : {}, u);
    }
    if (path === "builder/finds" && request.method === "POST") {
      const b = await readJson(request, SMALL).catch(() => null);
      return b ? this.finds(b, u, ip) : json({ error: "not a list of finds" }, 400);
    }
    if (!(u && u.owner)) return json({ error: "locked" }, 403);
    if (path === "owner/points" && request.method === "POST") return this.givePoints(await readJson(request, SMALL).catch(() => ({})));
    if (path === "owner/collectors") return json(this.list());
    if (path === "owner/collector") return this.one(url);
    return json({ error: "not found" }, 404);
  }
}
