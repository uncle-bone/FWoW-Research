import { Tries, checkAdminKey } from "./guard.js";
import { readJson, SMALL } from "./body.js";
// Dev portal: tester accounts and direct access to the addons' GitHub repositories.
//
// Accounts are made only by the owner, with his admin tool (Bearer ADMIN_KEY, or MOD_KEY when no ADMIN_KEY is set).
// Passwords are stored here as PBKDF2 hashes only. A tester signs in once from the sync app; the server then marks
// that app install as unlocked (users.dev), so the app never keeps a password or token and never asks again.
// Removing an account (or resetting its password) locks every install that used it.
//
//   POST /v1/dev/login     { name, password }                          (X-Install)
//   GET  /v1/dev/me                                                    (X-Install)
//   GET  /v1/dev/repos     repositories with their branches            (X-Install, unlocked)
//   GET  /v1/dev/commits   ?repo=&branch=   newest commits             (X-Install, unlocked)
//   GET  /v1/dev/head      ?repo=&branch=   newest commit id           (X-Install, unlocked)
//   GET  /v1/dev/zip       ?repo=&ref=<commit id>   the files, as zip  (X-Install, unlocked)
//   /v1/admin/devs  GET list, POST {name} add, POST /v1/admin/devs/reset {name}, POST /v1/admin/devs/remove {name}
//   /v1/admin/repos GET list, POST {repo, name} add, POST /v1/admin/repos/remove {repo}
const PBKDF2_ROUNDS = 100000;            // the most Workers allow
const DEFAULT_REPOS = [
  ["foreverfraddons/Questicus", "Questicus"],
  ["foreverfraddons/iNeed", "EyeKneed"],
  ["foreverfraddons/HealAssist", "HealAssist"],
];
// added after the list was seeded: each goes in once, so one the owner removes with his admin tool stays removed
const LATER_REPOS = [
  ["foreverfraddons/BOAB", "B.O.A.B."],
  ["foreverfraddons/Psst-", "Psst!"],
  ["foreverfraddons/AltOrders", "AltOrders"],
  ["foreverfraddons/WelcomeMat", "Welcome Mat"],
  ["foreverfraddons/ItemRightClickMenu", "ItemRightClickMenu"],
  // The Collective's addons (Jeffrey 2026-12-26: "make a repo for all of them aswell to be used in the sync tool dev portal")
  ["foreverfraddons/AnySecond", "Any Second"],
  ["foreverfraddons/BadIdea", "Bad Idea"],
  ["foreverfraddons/Baseline", "Baseline"],
  ["foreverfraddons/BlahBlah", "Blah Blah"],
  ["foreverfraddons/BuddySystem", "Buddy System"],
  ["foreverfraddons/CatToy", "Cat Toy"],
  ["foreverfraddons/Convene", "Convene"],
  ["foreverfraddons/EverybodyIn", "Everybody In"],
  ["foreverfraddons/FreshPaint", "Fresh Paint"],
  ["foreverfraddons/GoodHabits", "Good Habits"],
  ["foreverfraddons/TheCollective", "The Collective"],
  ["foreverfraddons/EyeContact", "Eye Contact"],
  ["foreverfraddons/HappyDance", "Happy Dance"],
  ["foreverfraddons/Keyline", "Keyline"],
  ["foreverfraddons/RunningOnEmpty", "Running on Empty"],
  ["foreverfraddons/ShelfLife", "Shelf Life"],
  ["foreverfraddons/StageName", "Stage Name"],
  ["foreverfraddons/Tidbits", "Tidbits"],
  ["foreverfraddons/DB-Builder", "DB-Builder"],
];
// changes to repos already in the list, each done once (Jeffrey 2026-12-25: the new addon names, Command Center out of the portal)
const REPO_RENAMES = [
  ["foreverfraddons/CCMessenger", "foreverfraddons/Psst-", "Psst!"],       // CC Messenger is Psst! (the repository was renamed on GitHub)
];
const REPO_NAMES = [
  ["foreverfraddons/Testerfr", "Guinea Pig"],                               // CC Tester is Guinea Pig
];
const REPO_REMOVED = ["foreverfraddons/CommandCenter"];
// what each addon is, shown on its card (Jeffrey 2026-12-26: "Provide a description of what each addon is in the dev portal").
// A repository not listed here shows its GitHub description instead.
const ABOUT = {
  "foreverfraddons/db-builder": "Shows what the database still lacks and where to go for it: shops and trainers to open, enemies to fight, rares to time. EverArrow leads you there, each job ticks itself off, and your finds can earn points.",
  "foreverfraddons/questicus": "A questing guide. It plans the quickest route through your quests for your level, shows one step at a time with waypoints and map info, and points out gear upgrades along the way.",
  "foreverfraddons/ineed": "An \"I need...\" button. Find the nearest repairs, food and water, innkeeper, banker, mailbox, flight master, stable master or your trainers, and get led there. It also has farming routes for herbs, ore and more.",
  "foreverfraddons/healassist": "Healing frames for party and raid: click a member to heal with the right spell and rank, cure buttons, debuffs, heal-over-time timers and a glow when they're in reach.",
  "foreverfraddons/everarrow": "The arrow that leads you to your objective, used by Questicus, EyeKneed and AltOrders. An arrow and a route line that take you around walls and up stairs; it also follows Questie, map pins or the game's own quest tracking.",
  "foreverfraddons/boab": "Bag of All Bags. All your bags in one window, sorted into boxes and tabs, with search, your bank from anywhere, the guild bank, your other characters' bags, currencies and gold.",
  "foreverfraddons/psst-": "Whispers and chats that work like a messenger app: pop-up chat windows or a full Messages tab in the chat box, a profile for each player and your history with them.",
  "foreverfraddons/altorders": "Work orders between your own characters. Send a crafting, farming or mailing order to the right alt, see who already has the materials, get led to farm or buy what's missing, and follow each order's progress.",
  "foreverfraddons/welcomemat": "A login and AFK screen laid over the game. Pick the information panels you want, move and style them, add music, camera turns and your character with an emote; share your layout with others.",
  "foreverfraddons/itemrightclickmenu": "Alt + right-click any item in your bags or in chat for a menu: open all, preview, link it, copy its name, Wowhead link, where it comes from, mark it unwanted, delete several, disenchant or pick a lock.",
  "foreverfraddons/testerfr": "For testers. The list of things to check in game for every addon: say whether each works, leave feedback, earn points. It syncs with ForeverDB Sync by itself.",
  "foreverfraddons/anysecond": "Your cooldowns, buffs, trinkets and potions in rows, on a runway or in wings. It shows what is coming back, never what to press.",
  "foreverfraddons/badidea": "Who the monster is after, how close everybody is to pulling it, and a warning before you do.",
  "foreverfraddons/baseline": "Before a fight: which of your buffs, foods, elixirs and weapon buffs are missing, one click each.",
  "foreverfraddons/blahblah": "The main chat box, redrawn: your own tabs, links you can click, copy and search, loot folded into one line, and a mark where you left off.",
  "foreverfraddons/buddysystem": "Friends, Battle.net friends, guild and people you met lately in one window, each person once, with who is on and where.",
  "foreverfraddons/cattoy": "A ring, a trail and your casts, right where your mouse is. Shake the mouse and it shows you where it went.",
  "foreverfraddons/convene": "Summons for warlocks: people type 123, you click their name. See who is waiting, who is coming and who is here.",
  "foreverfraddons/everybodyin": "Your party and raids of 10, 20 and 40, each with its own layout. Who is hurt, far, dead, summoned or not ready, at a glance.",
  "foreverfraddons/freshpaint": "The game's own windows in one quiet look, each with its own switch. Item levels on your gear, a gear list, and a search at the vendor.",
  "foreverfraddons/goodhabits": "Small comforts, each with its own switch: repairs, faster looting, a loot feed, one key for fishing, restocking and more.",
  "foreverfraddons/thecollective": "One interface from all of our addons: every setting in one window, whole-screen layouts, looks, moving everything at once, profiles, the minimap and a flight timer. Get the other addons too.",
  "foreverfraddons/eyecontact": "You, your target, its target, your focus, your pet and bosses. Three looks, cast bars, buffs, and an eye that opens when they look at you.",
  "foreverfraddons/happydance": "A short show when something good happens: a boss falls, a level, exalted, a good drop. Never over a fight.",
  "foreverfraddons/keyline": "Action bars with the key on a line of its own under each button. The line tells you: too far, no mana, lit up, switched on.",
  "foreverfraddons/runningonempty": "What you run on, close to your character: health, mana, rage or energy, combo points, casts, swings, totems, ammo and shards.",
  "foreverfraddons/shelflife": "A row of icons at the edge of your screen that grow under the mouse: windows, game menu, bags, items, spells and macros you drag in.",
  "foreverfraddons/stagename": "For streaming: one switch gives you a stage name, covers whispers and Battle.net names, and shows a small lamp while it is on.",
  "foreverfraddons/tidbits": "Slim bars with the bits you want to know: gold, bags, gear, experience, friends, mail, the clock and more. Put them on any edge or anywhere.",
};
// an addon that lives in a folder of another repository: listed under a name of its own, with the updates that touch that folder,
// and its files packed here (Jeffrey 2026-12-31: DB-Builder into the dev portal; the database's whole repository is far too big)
const PARTS = { "foreverfraddons/DB-Builder": { repo: "foreverfraddons/forever-db", path: "DBBuilder" } };
const about = (repo, gh) => String(ABOUT[String(repo).toLowerCase()] || (gh && gh.description) || "").replace(/\s+/g, " ").trim().slice(0, 400);
const CACHE_MS = 30000;

const json = (data, status = 200, extra = {}) =>
  new Response(JSON.stringify(data), { status, headers: Object.assign({ "content-type": "application/json" }, extra) });
const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, content-type",
  "access-control-allow-methods": "GET, POST, OPTIONS",
  "access-control-max-age": "86400",
};
const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let x = 0;
  for (let i = 0; i < a.length; i++) x |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return x === 0;
}
async function hashPassword(password, saltHex) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
  const salt = new Uint8Array(saltHex.match(/../g).map((h) => parseInt(h, 16)));
  return hex(await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt, iterations: PBKDF2_ROUNDS }, key, 256));
}
function newPassword() {
  // 4 groups of 5 from an alphabet without look-alikes: easy to read out to a tester
  const abc = "abcdefghjkmnpqrstuvwxyz23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(20));
  let s = "";
  for (let i = 0; i < 20; i++) s += abc[bytes[i] % abc.length] + (i % 5 === 4 && i < 19 ? "-" : "");
  return s;
}
const cleanName = (s) => String(s || "").trim().replace(/[^\p{L}\p{N} _.\-]/gu, "").replace(/\s+/g, " ").slice(0, 24);
// a zip without compression: [{ name, data: Uint8Array }] -> Uint8Array
const CRC = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? (n >>> 1) ^ 0xedb88320 : n >>> 1; return n >>> 0; });
export function storeZip(files) {
  const parts = [], dir = [];
  let at = 0, dirSize = 0;
  for (const { name, data } of files) {
    const nm = new TextEncoder().encode(name);
    let crc = 0xffffffff;
    for (const b of data) crc = (CRC[(crc ^ b) & 255] ^ (crc >>> 8)) >>> 0;
    crc = (crc ^ 0xffffffff) >>> 0;
    const head = (size, sig, off) => {                    // the fields both headers share start at `off`
      const v = new DataView(new ArrayBuffer(size)); v.setUint32(0, sig, true);
      v.setUint16(off, 20, true); v.setUint16(off + 2, 0x800, true); v.setUint16(off + 8, 0x21, true);       // needs 2.0, names in UTF-8, stored, 1980-01-01
      v.setUint32(off + 10, crc, true); v.setUint32(off + 14, data.length, true); v.setUint32(off + 18, data.length, true); v.setUint16(off + 22, nm.length, true);
      return v;
    };
    const c = head(46, 0x02014b50, 6); c.setUint16(4, 20, true); c.setUint32(42, at, true);
    parts.push(new Uint8Array(head(30, 0x04034b50, 4).buffer), nm, data);
    dir.push(new Uint8Array(c.buffer), nm);
    at += 30 + nm.length + data.length; dirSize += 46 + nm.length;
  }
  const e = new DataView(new ArrayBuffer(22)); e.setUint32(0, 0x06054b50, true);
  e.setUint16(8, files.length, true); e.setUint16(10, files.length, true); e.setUint32(12, dirSize, true); e.setUint32(16, at, true);
  const out = new Uint8Array(at + dirSize + 22);
  let p = 0;
  for (const x of [...parts, ...dir, new Uint8Array(e.buffer)]) { out.set(x, p); p += x.length; }
  return out;
}
const repoOk = (r) => /^[A-Za-z0-9_.\-]+\/[A-Za-z0-9_.\-]+$/.test(r);
const refOk = (r) => /^[0-9a-f]{40}$/.test(r);
const branchOk = (b) => /^[A-Za-z0-9_.\-/]{1,100}$/.test(b) && !b.includes("..");

export class Dev {
  constructor(hub) {
    this.hub = hub;
    this.cache = new Map();
    this.tries = new Tries();       // sign-in attempts in time windows (old ones dropped - audit 2026-12-13 #3)
    const sql = hub.sql;
    sql.exec(`
      CREATE TABLE IF NOT EXISTS devs (name TEXT PRIMARY KEY, salt TEXT, hash TEXT, created INTEGER, last INTEGER);
      CREATE TABLE IF NOT EXISTS devrepos (repo TEXT PRIMARY KEY, name TEXT, added INTEGER);
    `);
    try { sql.exec("ALTER TABLE users ADD COLUMN dev TEXT"); } catch (e) { /* already there */ }
    if (!hub.one("SELECT COUNT(*) AS n FROM devrepos").n && !hub.one("SELECT 1 AS x FROM devrepos WHERE repo = '-'")) {
      for (const [repo, name] of DEFAULT_REPOS) sql.exec("INSERT OR IGNORE INTO devrepos (repo, name, added) VALUES (?, ?, ?)", repo, name, Date.now());
      sql.exec("INSERT OR IGNORE INTO devrepos (repo, name, added) VALUES ('-', 'seeded', ?)", Date.now());   // seed once only
    }
    const once = (key, fn) => { if (hub.one("SELECT 1 AS x FROM meta WHERE k = ?", key)) return; fn(); sql.exec("INSERT OR IGNORE INTO meta (k, v) VALUES (?, '1')", key); };
    for (const [from, to, name] of REPO_RENAMES) once("devrepo-renamed:" + from, () => {
      sql.exec("INSERT OR IGNORE INTO meta (k, v) VALUES (?, '1')", "devrepo:" + to);     // (one the owner removed stays removed)
      const old = hub.one("SELECT added FROM devrepos WHERE lower(repo) = lower(?)", from);
      if (!old) return;
      sql.exec("DELETE FROM devrepos WHERE lower(repo) = lower(?)", from);
      sql.exec("INSERT INTO devrepos (repo, name, added) VALUES (?, ?, ?) ON CONFLICT (repo) DO UPDATE SET name = excluded.name", to, name, old.added);
      sql.exec("INSERT OR IGNORE INTO meta (k, v) VALUES (?, '1')", "devrepo:" + to);
    });
    for (const [repo, name] of REPO_NAMES) once("devrepo-name:" + repo + ":" + name, () => sql.exec("UPDATE devrepos SET name = ? WHERE lower(repo) = lower(?)", name, repo));
    for (const repo of REPO_REMOVED) once("devrepo-removed:" + repo, () => sql.exec("DELETE FROM devrepos WHERE lower(repo) = lower(?)", repo));
    for (const [repo, name] of LATER_REPOS) {
      const key = "devrepo:" + repo;
      if (hub.one("SELECT 1 AS x FROM meta WHERE k = ?", key)) continue;
      if (!hub.one("SELECT 1 AS x FROM devrepos WHERE lower(repo) = lower(?)", repo)) sql.exec("INSERT INTO devrepos (repo, name, added) VALUES (?, ?, ?)", repo, name, Date.now());
      sql.exec("INSERT OR IGNORE INTO meta (k, v) VALUES (?, '1')", key);
    }
  }

  // ------------------------------------------------------------------ tester side
  devOf(u) {
    if (!u || !u.dev) return null;
    return this.hub.one("SELECT name FROM devs WHERE name = ?", u.dev) ? u.dev : null;
  }
  limited(key, max, windowMs) { return this.tries.hit(key, max, windowMs); }
  async login(request, u) {
    const b = await readJson(request, SMALL).catch(() => ({}));
    const name = cleanName(b.name);
    const password = String(b.password || "");
    if (this.limited("u:" + u.id, 8, 15 * 60000)) return json({ error: "Too many tries - wait a few minutes." }, 429);
    const d = name && this.hub.one("SELECT * FROM devs WHERE lower(name) = lower(?)", name);
    // a name that doesn't exist: no hashing, just a short wait (the server's time matters more than the timing hint)
    if (!d) { await new Promise((r) => setTimeout(r, 25)); return json({ error: "That name and password don't match." }, 403); }
    // per name first: tries at one tester's name stop at 20 an hour and never reach the shared count, so nobody can
    // lock every tester out (review R-1 N3); the shared 120 a minute only caps the hashing for real names (audit #2)
    if (this.limited("n:" + d.name.toLowerCase(), 20, 60 * 60000)) return json({ error: "Too many tries - wait a few minutes." }, 429);
    if (this.limited("all", 120, 60000)) return json({ error: "Too many tries - wait a few minutes." }, 429);
    const hash = await hashPassword(password, d.salt);
    if (!safeEqual(hash, d.hash)) return json({ error: "That name and password don't match." }, 403);
    this.hub.sql.exec("UPDATE users SET dev = ? WHERE id = ?", d.name, u.id);
    this.hub.sql.exec("UPDATE devs SET last = ? WHERE name = ?", Date.now(), d.name);
    return json({ ok: true, dev: d.name });
  }

  // how many commits a branch has up to its newest one: the "update number" testers see (#123); it only grows
  async count(name, sha) {
    const { repo, path } = PARTS[name] || { repo: name };
    const key = "count:" + name + "@" + sha;
    const hit = this.cache.get(key);
    if (hit) return hit.data;
    const token = this.hub.env.GITHUB_TOKEN;
    const go = (auth) => fetch(`https://api.github.com/repos/${repo}/commits?sha=${sha}&per_page=1${path ? "&path=" + path : ""}`, {
      headers: Object.assign({ accept: "application/vnd.github+json", "user-agent": "ForeverDB-Sync-server" }, auth ? { authorization: "Bearer " + auth } : {}),
    });
    let r = await go(token);
    if (token && (r.status === 401 || r.status === 403)) r = await go("");
    if (!r.ok) return null;
    const m = /[?&]page=(\d+)>;\s*rel="last"/.exec(r.headers.get("link") || "");
    const n = m ? Number(m[1]) : 1;
    this.cache.set(key, { at: Date.now(), data: n });           // a commit's number never changes
    return n;
  }
  async gh(path, ttl = CACHE_MS) {
    const hit = this.cache.get(path);
    if (hit && Date.now() - hit.at < ttl) return hit.data;
    const token = this.hub.env.GITHUB_TOKEN;
    const go = (auth) => fetch("https://api.github.com/" + path, {
      headers: Object.assign({ accept: "application/vnd.github+json", "user-agent": "ForeverDB-Sync-server" }, auth ? { authorization: "Bearer " + auth } : {}),
    });
    let r = await go(token);
    if (token && (r.status === 401 || r.status === 403)) r = await go("");
    if (!r.ok) {
      if (hit) return hit.data;                    // GitHub busy: the last answer is better than none
      throw new Error("GitHub answered " + r.status + " for " + path.split("?")[0]);
    }
    const data = await r.json();
    this.cache.set(path, { at: Date.now(), data });
    if (this.cache.size > 300) this.cache.delete(this.cache.keys().next().value);
    return data;
  }
  repoList() { return this.hub.rows("SELECT repo, name FROM devrepos WHERE repo <> '-' ORDER BY added"); }
  known(repo) { return repoOk(repo) && !!this.hub.one("SELECT 1 AS x FROM devrepos WHERE repo = ?", repo); }

  async repos() {
    const out = [];
    for (const { repo, name } of this.repoList()) {
      const part = PARTS[repo];
      try {
        if (part) {
          const info = await this.gh("repos/" + part.repo, 5 * 60000), main = info.default_branch;
          const [c] = await this.gh(`repos/${part.repo}/commits?sha=${encodeURIComponent(main)}&path=${part.path}&per_page=15`);
          if (!c) throw new Error("no updates of " + part.path + " found");
          out.push({ repo, name, about: about(repo), branch: main, private: !!info.private, url: `${info.html_url}/tree/${main}/${part.path}`, pushed: c.commit.committer && c.commit.committer.date,
            branches: [{ name: main, sha: c.sha }] });
          continue;
        }
        const info = await this.gh("repos/" + repo, 5 * 60000);
        const branches = await this.gh("repos/" + repo + "/branches?per_page=30");
        out.push({ repo, name, about: about(repo, info), branch: info.default_branch, private: !!info.private, url: info.html_url, pushed: info.pushed_at,
          branches: branches.map((b) => ({ name: b.name, sha: b.commit && b.commit.sha })) });
      } catch (e) {
        out.push({ repo, name, about: about(repo), error: String(e.message || e) });
      }
    }
    return out;
  }
  async commits(url) {
    const repo = url.searchParams.get("repo") || "", branch = url.searchParams.get("branch") || "";
    if (!this.known(repo) || !branchOk(branch)) return json({ error: "unknown repository or branch" }, 400);
    const part = PARTS[repo];
    const list = await this.gh(`repos/${part ? part.repo : repo}/commits?sha=${encodeURIComponent(branch)}${part ? "&path=" + part.path : ""}&per_page=15`);
    const top = list.length ? await this.count(repo, list[0].sha) : null;
    return json({ commits: list.map((c, i) => ({ sha: c.sha, number: top ? top - i : null, message: String(c.commit.message || "").split("\n")[0].slice(0, 160),
      author: (c.commit.author && c.commit.author.name) || "", at: c.commit.author && c.commit.author.date })) });
  }
  async head(url) {
    const repo = url.searchParams.get("repo") || "", branch = url.searchParams.get("branch") || "";
    if (!this.known(repo) || !branchOk(branch)) return json({ error: "unknown repository or branch" }, 400);
    const part = PARTS[repo];
    const c = part ? (await this.gh(`repos/${part.repo}/commits?sha=${encodeURIComponent(branch)}&path=${part.path}&per_page=15`))[0] : await this.gh(`repos/${repo}/commits/${encodeURIComponent(branch)}`);
    if (!c) return json({ error: "no updates found" }, 404);
    return json({ sha: c.sha, number: await this.count(repo, c.sha), message: String(c.commit.message || "").split("\n")[0].slice(0, 160), at: c.commit.author && c.commit.author.date });
  }
  // one folder of a repository at one commit, packed like GitHub's own zips (everything under one top folder)
  raw(url) { return fetch(url); }
  async partZip(part, ref) {
    const tree = await this.gh(`repos/${part.repo}/git/trees/${ref}:${part.path}?recursive=1`);
    const list = (tree.tree || []).filter((f) => f.type === "blob");
    if (tree.truncated || !list.length || list.length > 200 || list.reduce((n, f) => n + (f.size || 0), 0) > 20e6) return json({ error: "unexpected files in " + part.path }, 502);
    const files = [];
    for (let i = 0; i < list.length; i += 6) {
      files.push(...await Promise.all(list.slice(i, i + 6).map(async (f) => {
        const r = await this.raw(`https://raw.githubusercontent.com/${part.repo}/${ref}/${part.path}/${f.path.split("/").map(encodeURIComponent).join("/")}`);
        if (!r.ok) throw new Error("GitHub answered " + r.status + " for " + f.path);
        return { name: `${part.path}-${ref.slice(0, 7)}/${part.path}/${f.path}`, data: new Uint8Array(await r.arrayBuffer()) };
      })));
    }
    return new Response(storeZip(files), { headers: { "content-type": "application/zip" } });
  }
  async zip(url) {
    const repo = url.searchParams.get("repo") || "", ref = url.searchParams.get("ref") || "";
    if (!this.known(repo) || !refOk(ref)) return json({ error: "unknown repository or commit" }, 400);
    if (PARTS[repo]) return this.partZip(PARTS[repo], ref);
    const token = this.hub.env.GITHUB_TOKEN;
    const go = (auth) => fetch(`https://api.github.com/repos/${repo}/zipball/${ref}`, {
      headers: Object.assign({ "user-agent": "ForeverDB-Sync-server" }, auth ? { authorization: "Bearer " + auth } : {}), redirect: "follow",
    });
    let r = await go(token);
    if (token && (r.status === 401 || r.status === 403 || r.status === 404)) r = await go("");
    if (!r.ok) return json({ error: "GitHub answered " + r.status }, 502);
    return new Response(r.body, { headers: { "content-type": "application/zip" } });
  }

  async handle(path, request, url, u) {
    const method = request.method;
    if (path === "dev/login" && method === "POST") return this.login(request, u);
    const dev = this.devOf(u);
    if (path === "dev/me") return json({ dev });
    if (!dev) return json({ error: "locked" }, 403);
    if (path === "dev/repos") return json({ dev, repos: await this.repos() });
    if (path === "dev/commits") return this.commits(url);
    if (path === "dev/head") return this.head(url);
    if (path === "dev/zip") return this.zip(url);
    return json({ error: "not found" }, 404);
  }

  // ------------------------------------------------------------------ the owner's admin tool
  async admin(path, request) {
    const auth = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
    // shared with owner/login: wrong keys limited for everyone, the right one always gets in (audit #10, #11)
    const k = checkAdminKey(this.hub, auth);
    if (!k.ok) {
      if (k.short) return json({ error: "the server's admin key is too short (24 characters at least) - set a longer SYNC_ADMIN_KEY" }, 503, CORS);
      if (k.limited) return json({ error: "too many wrong keys - wait a minute" }, 429, CORS);
      await new Promise((r) => setTimeout(r, 400));
      return json({ error: "wrong admin key" }, 403, CORS);
    }
    const b = request.method === "POST" ? await readJson(request, SMALL).catch(() => ({})) : {};
    const sql = this.hub.sql;
    const devs = () => this.hub.rows(`SELECT d.name AS name, d.created AS created, d.last AS last,
      (SELECT COUNT(*) FROM users u WHERE u.dev = d.name) AS devices FROM devs d ORDER BY d.created`);
    const out = (data, status) => json(data, status, CORS);
    if (path === "admin/devs" && request.method === "GET") return out({ devs: devs(), repos: this.repoList() });
    if (path === "admin/devs" && request.method === "POST") {
      const name = cleanName(b.name);
      if (name.length < 2) return out({ error: "A name needs 2 to 24 letters or numbers." }, 400);
      if (this.hub.one("SELECT 1 AS x FROM devs WHERE lower(name) = lower(?)", name)) return out({ error: "That name is taken." }, 409);
      // (audit 2026-12-26 #17) not the owner's testing name: the two would share one row per test and their points
      if (this.hub.one("SELECT 1 AS x FROM meta WHERE k = 'testing_owner' AND lower(v) = lower(?)", name)) return out({ error: "That's your own testing name - pick another." }, 409);
      const password = newPassword(), salt = hex(crypto.getRandomValues(new Uint8Array(16)));
      sql.exec("INSERT INTO devs (name, salt, hash, created) VALUES (?, ?, ?, ?)", name, salt, await hashPassword(password, salt), Date.now());
      return out({ ok: true, name, password, devs: devs() });
    }
    if (path === "admin/devs/reset" && request.method === "POST") {
      const d = this.hub.one("SELECT name FROM devs WHERE name = ?", String(b.name || ""));
      if (!d) return out({ error: "No such tester." }, 404);
      const password = newPassword(), salt = hex(crypto.getRandomValues(new Uint8Array(16)));
      sql.exec("UPDATE devs SET salt = ?, hash = ? WHERE name = ?", salt, await hashPassword(password, salt), d.name);
      sql.exec("UPDATE users SET dev = NULL WHERE dev = ?", d.name);               // signed-in apps must sign in again
      return out({ ok: true, name: d.name, password, devs: devs() });
    }
    if (path === "admin/devs/remove" && request.method === "POST") {
      const name = String(b.name || "");
      sql.exec("DELETE FROM devs WHERE name = ?", name);
      sql.exec("UPDATE users SET dev = NULL WHERE dev = ?", name);
      return out({ ok: true, devs: devs() });
    }
    if (path === "admin/repos" && request.method === "POST") {
      const repo = String(b.repo || "").trim().replace(/^https:\/\/github\.com\//, "").replace(/\.git$/, "").replace(/\/+$/, "");
      if (!repoOk(repo)) return out({ error: "Write it as owner/repository, e.g. foreverfraddons/Questicus." }, 400);
      const name = cleanName(b.name) || repo.split("/")[1];
      sql.exec("INSERT INTO devrepos (repo, name, added) VALUES (?, ?, ?) ON CONFLICT (repo) DO UPDATE SET name = excluded.name", repo, name, Date.now());
      return out({ ok: true, repos: this.repoList() });
    }
    if (path === "admin/repos/remove" && request.method === "POST") {
      sql.exec("DELETE FROM devrepos WHERE repo = ? AND repo <> '-'", String(b.repo || ""));
      return out({ ok: true, repos: this.repoList() });
    }
    return out({ error: "not found" }, 404);
  }
}
export { CORS };
