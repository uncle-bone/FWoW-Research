"""Checkup / cleanup of the data that comes in from other players (DBCollector and in-game relays).

  python tools/comb.py --incoming incoming --db forever.json.gz --fixes fixes.json --out combed --report COMB.md

How it fits in (user, 2026-12-06): nothing DBCollector sends goes into a release before it has been combed.
  - build.py keeps every DBCollectorData recording and every relayed sender in incoming/ (never in recorded/)
    and leaves them out of the database.
  - Every 30 minutes (comb.yml) this tool checks everything in incoming/ against the published database and writes what
    survived to combed/. Only combed/ goes into the build.
  - incoming/ is never edited, so nothing is lost: an entry that's held is checked again every time
    (with everything that came in since), and a wrongly removed entry comes back once fixes.json says so.

Three outcomes per entry:
  ok       goes to combed/ (and from there into the next release)
  held     looks unusual - waits until CONFIRM different senders report the same thing (or a trusted sender). A copy
           another player carried (relay) never confirms anything: whoever carries it could have written it. Another
           name for something the database knows is only taken from a trusted sender, whoever confirms it
  removed  impossible / fake (bad numbers, links or spam in names, never-in-game items, out-of-map spots ...)
A sender with JUNK_MIN or more removed entries making up JUNK_SHARE of everything it sent is blocked whole (never a trusted one), and it confirms nothing.
fixes.json: "combtrust" = senders whose held entries pass (the user's own accounts), "combblock" = senders
always blocked. A sender is the account hash of a dbc-<hash>-e<n> file, or the relay hash of a relayed player.
"""
import argparse, gzip, hashlib, json, os, re, sys, glob, datetime, time
from collections import defaultdict

CONFIRM = 2            # different senders that must report an unusual entry before it's kept
JUNK_MIN = 10          # removed entries before a sender can be blocked whole ...
JUNK_SHARE = 0.3       # ... when they're at least this share of what it sent
MAX_ID = 9999999
FOREIGN = re.compile(r"[\u0370-\u1fff\u2e80-\ud7ff\uf900-\uffef]")
MAX_LEVEL = 63
MAX_KILLS = 50000      # corpses in one recording
LOOTW_WEEKS = 5        # (v8) weekly loot tallies kept (the collector keeps 5)
MAX_PER_CORPSE = 20    # one item per corpse (stacks included)
MAX_PRICE = 100000000  # 10,000 gold
MAX_STACK = 1000
MAX_GOLD_AVG = 500000  # 50 gold per kill
PRICE_GAP = 100       # vendor price this many times above / below the item's own price is unusual
ILVL_GAP = 15          # item level this far above the creature's level is unusual for a drop
SPOT_MAX = 400
HZ_N = 20              # one player's word for a standing spot counts at most this many times
LEVEL_GAP = 3          # a level this far outside what the database has for a creature is unusual
PICKS_MAX, PICK_UPS = 1000, 10   # lockpicks at one skill: tries with one lock, points one player can have got (one a character)
CFACT_KEYS, CFACT_ALL = 400, 30000   # combat log facts: of one kind about one creature, and of all, from one recording
CSTAT_KEYS, CSTAT_ALL, CSTAT_N = 600, 60000, 200000   # combat log numbers: of one kind about one creature, of all, the highest count
DEATHS_SPOT, DEATHS_ALL = 20, 5000    # players' deaths: on one spot, and spots, from one recording
CLOG_SPOTS, CLOG_ALL = 400, 20000    # combat log: places of one creature on one map, and of all of them, from one recording
HZ_FAR = 60            # yd: a player standing this far from every known spawn of what they talked to is unusual
DG_INST, DG_ROOMS, DG_KEYS, DG_GO = 200, 120, 200, 400   # dungeon rooms (nav.dg): instances, rooms, landmarks a room, joins
TABLES = ("loot", "skinl", "gold", "vend", "svc", "qst", "npc", "obj", "item", "sp", "de",
          "ftime", "zcross", "walls", "fpath", "zbord", "zcrossDel", "floors", "links", "resp",   # EverArrow's ("nav")
          "drun", "kxp",                                                                          # dungeon runs, XP per kill
          "gift",                                                                                 # gossip hand-overs (v7)
          "lootw",                                                                                # weekly loot tallies (v8)
          "lootq",                                                                                # quest items: only corpses looted while needed
          "skup",                                                                                 # crafts, nodes, skinned creatures, catches: tries and skill points
          "trn", "rback",                                                                         # trainers opened, rares seen again after a kill
          "pick",                                                                                 # picked pockets
          "cstat", "cdead", "cproc",                                                              # combat log: armor, damage, timings ...; deaths; procs
          "lpick",                                                                                # lockpicks and how many gave a skill point
          "corpse",                                                                               # own kills, how many corpses were empty
          "clog",                                                                                 # where creatures were, from the game's combat log
          "cfact",                                                                                # their level, health, spells, immunities ... from there
          "hz",                                                                                   # where players stood to interact (EverArrow r62)
          "dg",                                                                                   # dungeon rooms: landmarks, doors, joins (EverArrow r83)
          "froute",                                                                               # farming loops set by hand (EyeKneed r70)
          "ship",                                                                                 # boat / zeppelin rides timed (EverArrow r92)
          "npcok", "npcmiss", "nspawn")                                                           # NPCs seen / not there / at a new spot (EverArrow r95)
NAV = ("walls", "fpath", "zbord", "zcross", "zcrossDel", "ftime", "floors", "links", "resp", "hz", "dg", "froute", "ship",
       "npcok", "npcmiss", "nspawn")   # what EverArrow's nav
                                                                       # shares (avoid / pathk / trail are personal)
OWN_ONLY = ("walls", "fpath", "zbord", "zcrossDel", "floors", "links", "froute")   # bend roads: only from the user's accounts
RELAY_Q = ("resp", "nspawn", "zcross", "osummon")       # Questicus relays

TEST_NPC = re.compile(r"(^World .*Trainer$)|\[(UNUSED|PH)\]|\bUNUSED\b|Placeholder|\btest\b|\bDEBUG\b|\bDebug\b"
                      r"|Only GM can see it|\bDNT\b", re.I)
SPAM = re.compile(r"https?:|www\.|\.(com|net|org|gg|io|ru|cn|xyz)\b|\bdiscord\b|twitch\.tv|\|[cHTKrA]|[<>{}\\]|"
                  r"\b(gold|wts|wtb|buy|sell|cheap|boost)\b.*\b(gold|www|com|site|cheap|fast)\b", re.I)


def load_db(path):
    op = gzip.open if path.endswith(".gz") else open
    with op(path, "rt", encoding="utf-8") as f:
        return json.load(f)


def forever_client(data):
    """was it recorded on a WoW Forever client (1.60 and up)? The collector writes the game's version with every upload; one
    player's word is enough for a new drop, vendor or name - but only from the right game (Jeffrey, 2026-12-26)"""
    b = data.get("build") if isinstance(data, dict) else None
    return isinstance(b, str) and re.match(r"1\.[6-9]\d(\.|-|$)", b) is not None


def as_dict(v):
    if isinstance(v, list):
        return {str(i + 1): x for i, x in enumerate(v)}
    return v if isinstance(v, dict) else {}


def as_list(v):
    if isinstance(v, dict):
        return [v[k] for k in sorted(v, key=lambda k: int(k) if str(k).isdigit() else 0)]
    return v if isinstance(v, list) else []


def num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


DG_TEXT = re.compile(r"[^\x00-\x1f\x7f|]{1,64}")


def dg_text(v):
    """a room name / landmark name the game could show (nav.dg): 1-64 characters, no control characters or "|" escapes"""
    return isinstance(v, str) and v == v.strip() and bool(DG_TEXT.fullmatch(v))


def dg_key(k):
    """a nav.dg landmark: c<npc id> / o<object id> (looted), n:<name> (boss fight / NPC talked to), q:<objective>"""
    k = str(k)
    if re.fullmatch(r"[co][1-9]\d{0,6}", k):
        return True
    return k[:2] in ("n:", "q:") and dg_text(k[2:])


def dg_n(n):
    return num(n) and 1 <= n <= 100000 and n == int(n)      # (range first: inf / NaN never reach int())


SHIP_ROUTES, SHIP_RIDES = 60, 2000     # nav.ship: routes, rides a route of one player (incoming/ adds up their last 20s)
SHIP_FROM, SHIP_WEEK = 1793000000, 7 * 86400     # a ride: from shortly before Forever's launch on; "at" to "s" at most a week


NPC_SPOTS, MISS_CODES = 400, 60        # npcok / npcmiss / nspawn: spots an NPC (added up over uploads); characters of one sender


def world_spot(i, x, y):
    return num(i) and 0 <= i < 100000 and i == int(i) and num(x) and num(y) and abs(x) < 40000 and abs(y) < 40000


def realm_code(v):
    """a realm in nav.ship -> "#" + 8 hex digits: only "the same realm or not" is needed, so no text of a player's ships"""
    v = str(v)
    return v if re.fullmatch(r"#[0-9a-f]{8}", v) else "#" + hashlib.sha256(v.encode("utf-8", "replace")).hexdigest()[:8]


def ship_ride(e, now=None):
    """one timed ride (nav.ship, R-12) -> [s, w, m, realm, at], None when it can't be one. s = server time in ms a round
    started, w = give or take ms, m = marks passed, at = when it was written down (s)"""
    e = as_dict(e)
    s, w, m, at, realm = e.get("s"), e.get("w"), e.get("m"), e.get("at"), e.get("realm")
    now = time.time() if now is None else now
    if not (num(s) and SHIP_FROM * 1000 <= s <= (now + 2 * 86400) * 1000 and num(w) and 0 <= w <= 60000
            and num(m) and 2 <= m <= 1000 and num(at) and SHIP_FROM <= at <= now + 2 * 86400 and abs(at - s / 1000) <= SHIP_WEEK):
        return None
    if not (dg_text(realm) and ";" not in realm):
        return None
    return [int(s), int(w), int(m), realm_code(realm), int(at)]


def good_id(v):
    try:
        v = int(str(v))
    except ValueError:
        return None
    return v if 0 < v <= MAX_ID else None


def good_key(k):
    """c:123 / o:123 / c123 -> ('c', 123)"""
    m = re.fullmatch(r"([cogi]):?(\d+)", str(k))
    return (m.group(1), int(m.group(2))) if m and 0 < int(m.group(2)) <= MAX_ID else None


def good_text(s, n=80):
    return isinstance(s, str) and 0 < len(s.strip()) <= n and not any(ord(c) < 32 for c in s) and not SPAM.search(s)


def shown(v):
    """a text a player sent, for the public report: only the plain ones. Colour codes, links and control characters
    are left out - a tooltip addon's coloured line has a character's name in it (audit 2026-12-26)"""
    return repr(v) if v is None or num(v) or good_text(v, 120) else "(not shown)"


def upload_ids(files):
    """collectors that upload themselves: the id in the file, when it is the one the file was sent under"""
    out = set()
    for name, var, d in files:
        i = str(d.get("id") or "") if var == "DBCollectorData" and isinstance(d, dict) else ""
        m = re.match(r"dbc-[uv][0-9a-f]{12,20}x([0-9a-z]+)-e\d+", os.path.basename(str(name)))
        if i and (not m or i.startswith(m.group(1))):
            out.add(i)
    return out


def sender_of(name):
    """file stem -> sender: relay hash, else the account hash of dbc-<hash>-e<n> / rec-<hash> / qrec-<hash>.
    A sync-app upload dbc-u<user>x<collector>-e<n> is its user: one person is one sender, however many
    collector ids (accounts, PCs) they upload from (audit 2026-12-13)."""
    stem = os.path.basename(name).rsplit(".", 1)[0]
    if "-relay-" in stem:
        return "relay-" + stem.split("-relay-", 1)[1].split(".", 1)[0]
    m = re.match(r"dbc-([uv][0-9a-f]{12,20})x[0-9a-z]+-e\d+", stem)
    if m:
        return m.group(1)
    m = re.match(r"(?:dbc|q?rec)-([0-9a-zA-Z]+)", stem)
    return m.group(1) if m else stem


class Comb:
    foreign = False
    db, _names, _codes, _qitems, blocked, vote_pass, trust = {}, None, None, None, frozenset(), True, frozenset()

    def __init__(self, db, fixes):
        self.db = db
        self.trust = set(map(str, fixes.get("combtrust") or []))
        self.block = set(map(str, fixes.get("combblock") or []))
        self.nyi = set((db.get("nyi") or {}).keys())
        self.umap = set((db.get("umap") or {}).keys())
        self.npc_names = {(r[0] or "").lower() for r in (db.get("npc") or {}).values() if isinstance(r, list) and r}
        self.votes = defaultdict(set)     # what each unusual entry is: senders that reported it
        self.back = {}                   # rare -> {sender: seconds}
        self._real = None
        self.maps, self.found = None, defaultdict(set)      # nspawn: map rows; (npc, continent) -> {(x, y, sender)}
        self.inc_items, self.inc_npcs = set(), set()
        self.log = []                     # (outcome, sender, table, key, reason)
        self.blocked, self.vote_pass, self._names, self._codes, self._qitems = set(), True, None, None, None

    def trusted(self, s):
        """a combtrust entry is a sender id or the start of one (a sync-app user "u<user hash>" covers every
        collector id that user's PC uploads). Relayed copies are never trusted: a relay key comes from whoever
        carried it (audit 2026-12-13)."""
        if s.startswith("relay-"):
            return False
        return any(s == t or (len(t) >= 8 and s.startswith(t)) for t in self.trust)

    # ---- what the database says
    def dbrow(self, t, k):
        return (self.db.get(t) or {}).get(str(k))

    def npc_level(self, nid, files):
        r = self.dbrow("npc", nid)
        if isinstance(r, list) and len(r) > 3 and num(r[3]):
            return r[3]
        for _, _, data in files:
            r = as_dict(data.get("npc")).get(str(nid))
            r = as_list(r)
            if len(r) > 2 and num(r[2]):
                return r[2]
        return None

    # ---- pass 1: who reports which unusual entry (votes), pass 2: decide
    def unusual(self, t, k, sig, sender):
        """an entry that needs CONFIRM senders; returns True while it's still waiting"""
        key = (t, str(k), json.dumps(sig, sort_keys=True))
        if sender not in self.blocked:
            self.votes[key].add(sender)
        return key

    def ok_vote(self, key, sender):
        """trusted, or CONFIRM different senders that uploaded it themselves. A relayed copy confirms nothing: an upload
        can carry any made-up relay, so one player could agree with himself (audit 2026-12-26)."""
        return self.trusted(sender) or sum(1 for x in self.votes[key] if not x.startswith("relay-")) >= CONFIRM

    def known_text(self, s):
        """a name the game itself has, in any language (NPCs, objects, areas, dungeon maps)"""
        if self._names is None:
            from features import known_names
            self._names = set(known_names(self.db))
            for lc in [self.db] + list((self.db.get("loc") or {}).values()):
                for t in ("map", "uimap", "umap"):
                    for n in as_dict((lc or {}).get(t)).values():
                        n = n[0] if isinstance(n, list) and n else n
                        if isinstance(n, str):
                            self._names.add(n)
            self._names |= {e.get("n") for e in as_dict(self.db.get("dstat")).values() if isinstance(e, dict)}
        return isinstance(s, str) and s in self._names

    def dg_known(self, k):
        """an "n:<name>" / "n:#<number>" dungeon landmark -> with the name the game has, None when it has none (R-23)"""
        from features import dg_name, name_codes
        self.known_text("")
        if self._codes is None:
            self._codes = name_codes({n for n in self._names if isinstance(n, str)}) if k[2:3] == "#" else None
        k = dg_name(k, self._codes or {})
        return k if k and self.known_text(k[2:]) else None

    def ok_rename(self, key, sender):
        """a name / title that differs from the database's: only the owner's own recordings change it. Others'
        clients may run in another language (2026-12-13: two German collectors made Silk Cloth "Seidenstoff")"""
        return self.trusted(sender)

    def run(self, files):
        """files: [(name, var, data)] -> {name: combed data}, per-sender stats"""
        # (a relayed copy has no version of its own: guild chat only reaches players in the same game)
        other_game = {n for n, v, d in files if v == "DBCollectorData" and not sender_of(n).startswith("relay-") and not forever_client(d)}
        wrong = [f for f in files if f[0] in other_game]
        files = [f for f in files if f[0] not in other_game]
        for _, _, data in files:
            self.inc_items |= {str(k) for k in as_dict(data.get("item"))}
            self.inc_npcs |= {str(k) for k in as_dict(data.get("npc"))}
        # a collector's relayed copy (dbc-relay-<id>) is left out when that collector's own upload is here: the
        # same findings would count twice (audit 2026-12-13)
        own = upload_ids(files)
        dup = {n for n, v, d in files if re.match(r"dbc-relay-(\w+)", os.path.basename(n))
               and re.match(r"dbc-relay-(\w+)", os.path.basename(n)).group(1) in own}
        files = [f for f in files if f[0] not in dup]
        out, stats = {}, defaultdict(lambda: {"ok": 0, "held": 0, "removed": 0})
        for n in dup:
            out[n] = None
        self.blocked = set(self.block)
        for vote_pass in (True, False):
            self.log = []
            stats.clear()
            for name, var, data in files:
                s = sender_of(name)
                self.vote_pass = vote_pass
                out[name] = self.file(name, var, data, s, stats[s])
            # blocked senders: everything they sent goes, and their held / removed lines say why. Known before the second
            # pass decides, so nothing passes on their word
            for s, st in stats.items():
                if not self.trusted(s) and st["removed"] >= JUNK_MIN and st["removed"] >= JUNK_SHARE * sum(st.values()):
                    self.blocked.add(s)
            for v in self.votes.values():
                v -= self.blocked
            for b in self.back.values():
                for s in self.blocked & set(b):
                    del b[s]
            for f in self.found.values():
                f -= {p for p in f if p[2] in self.blocked}
        for name, _, data in wrong:
            s = sender_of(name)
            b = data.get("build") if isinstance(data, dict) else None
            self.note("held", s, "build", b[:20] if isinstance(b, str) else "?", "not recorded on a WoW Forever client (1.60 and up)", stats[s])
            out[name] = None
        blocked = {s for s in stats if s in self.blocked}
        for name in list(out):
            if sender_of(name) in blocked:
                out[name] = None
        return out, stats, blocked

    def note(self, outcome, s, t, k, why, st):
        st[outcome] += 1
        if outcome != "ok" and not self.vote_pass:
            self.log.append((outcome, s, t, str(k), why))

    def file(self, name, var, data, s, st):
        keep = {}
        self.foreign = isinstance(data.get("loc"), str) and not data["loc"].startswith("en")
        relay_q = var == "QuesticusCollect"
        for t, v in data.items():
            if t in ("recent", "pend", "rpend", "rkill", "relay", "relayAck", "sink", "ahseen", "runCur", "cleared", "peers",
                     "installSaid", "installAt", "clogOn", "clogSaid") or t == "clog" and v is False:   # the collector's own state
                continue
            if t in ("ah", "ahsold", "ahscan"):         # auction house: checked and archived by tools/economy.py
                continue
            if t == "loc":
                if isinstance(v, str) and re.fullmatch(r"[a-z]{2}[A-Z]{2}", v):
                    keep[t] = v
                continue
            if t in ("v", "id", "epoch", "saved", "build", "t", "on", "asked", "hub"):
                keep[t] = v
                continue
            if relay_q:
                if t in RELAY_Q:
                    try:
                        keep[t] = self.relay_table(t, v, s, st)
                    except Exception as e:
                        self.note("removed", s, t, "*", "couldn't be checked (%s)" % type(e).__name__, st)
                continue
            fn = getattr(self, "t_" + t, None)
            if t not in TABLES or fn is None:
                self.note("removed", s, t, "*", "not a DBCollector table", st)
                continue
            try:
                res = fn(as_dict(v), s, st)
            except Exception as e:        # one odd table never stops the checkup for everyone (review, R-7)
                self.note("removed", s, t, "*", "couldn't be checked (%s)" % type(e).__name__, st)
                continue
            if res is not None:
                keep[t] = res
        return keep

    # ---- EverArrow's pathing (nav)
    def own(self, t, tbl, s, st):
        """walls, flight paths, zone borders, removed crossings: only from the user's own accounts (combtrust) -
        a stranger's wall could close a road for everyone. Others' wait (held) and are never used."""
        if self.trusted(s):
            self.note("ok", s, t, "*", "", st)
            return tbl
        self.note("held", s, t, "*", "%d entries - %s only from your own accounts (fixes.json combtrust)" % (len(tbl), t), st)
        return None

    def t_walls(self, tbl, s, st):
        return self.own("walls", tbl, s, st)

    def t_fpath(self, tbl, s, st):
        return self.own("fpath", tbl, s, st)

    def t_froute(self, tbl, s, st):
        return self.own("froute", tbl, s, st)

    def t_zbord(self, tbl, s, st):
        return self.own("zbord", tbl, s, st)

    def t_zcrossDel(self, tbl, s, st):
        return self.own("zcrossDel", tbl, s, st)

    def t_floors(self, tbl, s, st):
        return self.own("floors", tbl, s, st)

    def t_links(self, tbl, s, st):
        return self.own("links", tbl, s, st)

    def t_hz(self, tbl, s, st):
        """where the player stood (and how high) to talk to / loot / use an NPC or object (EverArrow r62, R-4):
        {"c123" / "o45": [{i, x, y, z, s, m, sub, ind, n, t}, ...]} - from anyone, checked: real keys, world yards in
        range, heights a world can have, at most 16 spots a key. A spot far from every known spawn of an NPC / object
        the database places on that continent is held until a second player reports it (a moved or new spawn)."""
        out = {}
        spw = self.db.get("spw") or {}
        for k, lst in tbl.items():
            k = str(k)
            if not re.fullmatch(r"[co]\d+", k):
                self.note("removed", s, "hz", k, "not an npc / object key", st)
                continue
            keep = []
            for e in as_list(lst)[:16]:
                e = as_dict(e)
                i, x, y, z = e.get("i"), e.get("x"), e.get("y"), e.get("z")
                n = e.get("n") if num(e.get("n")) else 1
                if not (num(i) and 0 <= i < 100000 and num(x) and num(y) and num(z) and abs(x) < 40000 and abs(y) < 40000
                        and -3000 < z < 3000 and 1 <= n <= 100000):
                    self.note("removed", s, "hz", k, "impossible spot", st)
                    continue
                spots = [r for r in as_list(spw.get(k)) if isinstance(r, list) and len(r) >= 3 and r[0] == int(i)]
                if spots:
                    far = min(((x - r[j]) ** 2 + (y - r[j + 1]) ** 2) ** 0.5
                              for r in spots for j in range(1, len(r) - 1, 2)) > HZ_FAR
                    if far and not self.trusted(s):
                        vk = self.unusual("hz", "%s@%d,%d,%d" % (k, i, round(x / 10), round(y / 10)), 1, s)
                        if not self.ok_vote(vk, s):
                            self.note("held", s, "hz", k, "stood %d yd from every known spawn (needs %d players)" % (HZ_FAR, CONFIRM), st)
                            continue
                n = n if self.trusted(s) else min(n, HZ_N)
                row = {"i": int(i), "x": round(float(x), 1), "y": round(float(y), 1), "z": round(float(z), 1), "n": int(n)}
                for a, ok in (("s", lambda v: v in ("floor", "lift")), ("m", lambda v: num(v) and 0 < v < 100000),
                              ("ind", lambda v: v is True), ("t", num)):
                    if ok(e.get(a)):
                        row[a] = e[a]
                if isinstance(e.get("sub"), str) and 0 < len(e["sub"]) <= 64:
                    row["sub"] = e["sub"]
                keep.append(row)
            if keep:
                out[k] = keep
                self.note("ok", s, "hz", k, "", st)
        return out or None

    def real_maps(self):
        """continents and instance maps the database knows"""
        if self._real is None:
            self._real = {0, 1} | {int(m) for t in ("inst", "dstat") for m in self.db.get(t) or {} if str(m).isdigit()}
            self._real |= {r[0] for v in (self.db.get("spw") or {}).values() for r in as_list(v) if isinstance(r, list) and r and num(r[0])}
        return self._real

    # ---- what the combat log says about creatures (tools/import_clog.py)
    def t_cfact(self, tbl, s, st):
        """{npc: {h: {"map:level:health": n}, c / i / l / k: {"spell": n}, s: {"spell:npc": n}}} - every single fact waits for a
        second player who saw the same (a spell the server databases list for that creature doesn't). Spells and creatures have to
        be the game's. l (it was hit by the spell too) only goes with an i, its own or a published one."""
        out, total = {}, 0
        spells, npcs, nspell = self.db.get("spell") or {}, self.db.get("npc") or {}, self.db.get("nspell") or {}
        spell = lambda v: re.fullmatch(r"[1-9]\d{0,7}", v) is not None and (not spells or v in spells)
        def good(kind, k):
            if kind == "h":
                p = re.fullmatch(r"(\d{1,5}):([1-9]\d?):([1-9]\d{0,7})", k)
                return p is not None and int(p[1]) in self.real_maps()
            if kind == "s":
                p = re.fullmatch(r"(\d+):([1-9]\d{0,6})", k)
                return p is not None and spell(p[1]) and (not npcs or p[2] in npcs)
            return spell(k) or (kind in "il" and k == "0")
        for npc, kinds in tbl.items():
            if not self.npc_known("c%s" % npc, "cfact", s, st):
                continue
            npc, kinds = str(int(npc)), as_dict(kinds)
            row, bad, wait = {}, 0, 0
            for kind in "hcikls":                      # (i before l)
                keep = {}
                for k, n in list(as_dict(kinds.get(kind)).items())[:CFACT_KEYS]:
                    k = str(k)
                    if not good(kind, k) or not num(n) or not 1 <= n <= 1000000 or n != int(n):
                        bad += 1
                        continue
                    if total >= CFACT_ALL:
                        break
                    total += 1
                    if kind == "l":
                        if k not in row.get("i", {}) and k not in as_dict(as_dict(self.db.get("nimm")).get(npc)):
                            continue
                    elif not (kind == "c" and k in as_dict(nspell.get(npc))) and not self.ok_vote(self.unusual("cfact", npc, [kind, k], s), s):
                        wait += 1
                        continue
                    keep[k] = int(n) if self.trusted(s) else min(int(n), HZ_N)
                if keep:
                    row[kind] = keep
            if bad:
                self.note("removed", s, "cfact", npc, "%d impossible facts" % bad, st)
            if wait:
                self.note("held", s, "cfact", npc, "%d facts nobody else saw yet (needs %d players)" % (wait, CONFIRM), st)
            if row:
                out[npc] = row
                self.note("ok", s, "cfact", npc, "", st)
        return out or None

    # ---- the numbers out of the combat log (tools/clog_stats.py, 2026-12-29)
    def t_cstat(self, tbl, s, st):
        """{npc: {kind: {key: n or numbers}}} - checked, and nothing of another player counts before a second one saw the same:
        the very value (armor, attack power, damage at an attack power, auras), or for tallies the same creature and kind
        (and school, and spell) at all."""
        out, total, spells = {}, 0, self.db.get("spell") or {}
        whole = lambda v, lo=0, hi=CSTAT_N: num(v) and v == v and abs(v) < 1e15 and v == int(v) and lo <= v <= hi
        lv, spell = r"[1-9]\d?", lambda v: re.fullmatch(r"[1-9]\d{0,7}", v) is not None and (not spells or v in spells)
        keys = {"a": lv + r":\d{1,5}", "p": lv + r":\d{1,6}", "m": lv + r":\d{1,6}", "w": r"[0-6]\.\d", "o": "1", "r": "2|4|8|16|32|64",
                "v": "[hcgxmdpba]", "u": "[hcgxmdpba]", "t": r"[1-9]\d{0,7}:([1-9]\d?|1[01]\d|120)", "d": r"\d+", "b": r"\d+", "k": lv}
        def good(kind, k, v):
            if not re.fullmatch(keys[kind], k) or kind in "db" and not spell(k) or kind == "t" and not spell(k.split(":")[0]):
                return None
            if kind == "m":
                v = {a: v.get(a) for a in ("n", "s", "lo", "hi")} if isinstance(v, dict) else {}
                ok = v and whole(v["n"], 1) and all(whole(v[a], 1, 1e11) for a in ("s", "lo", "hi")) and v["lo"] <= v["hi"] <= 1e6 and v["lo"] * v["n"] <= v["s"] <= v["hi"] * v["n"]
                return {a: int(x) for a, x in v.items()} if ok else None
            if kind == "r":
                v = {a: v.get(a) for a in ("h", "r", "a", "f")} if isinstance(v, dict) else {}
                ok = v and whole(v["h"]) and whole(v["f"]) and v["h"] + v["f"] > 0 and whole(v["a"], 0, 1e11) and whole(v["r"], -1e11, 1e11) and v["r"] <= v["a"] and (v["a"] > 0) == (v["h"] > 0) and (v["h"] or not v["r"])
                return {a: int(x) for a, x in v.items()} if ok else None
            return int(v) if whole(v, 1) else None
        for npc, kinds in tbl.items():
            if not self.npc_known("c%s" % npc, "cstat", s, st):
                continue
            npc, row, bad, wait = str(int(npc)), {}, 0, 0
            for kind, rows in as_dict(kinds).items():
                if kind not in keys:
                    bad += 1
                    continue
                keep = {}
                for k, v in list(as_dict(rows).items())[:CSTAT_KEYS]:
                    k, v = str(k), good(kind, str(k), v)
                    if v is None:
                        bad += 1
                        continue
                    if total >= CSTAT_ALL:
                        break
                    total += 1
                    sig = [kind, k] if kind in "apmdb" else [kind, k.split(":")[0]] if kind in "rt" else [kind]
                    if not self.ok_vote(self.unusual("cstat", npc, sig, s), s):
                        wait += 1
                        continue
                    keep[k] = v
                if keep:
                    row[kind] = keep
            if bad:
                self.note("removed", s, "cstat", npc, "%d impossible numbers" % bad, st)
            if wait:
                self.note("held", s, "cstat", npc, "%d numbers nobody else saw yet (needs %d players)" % (wait, CONFIRM), st)
            if row:
                out[npc] = row
                self.note("ok", s, "cstat", npc, "", st)
        return out or None

    def t_cdead(self, tbl, s, st):
        """{map: {"x,y": players that died there}} - from anyone: real maps, 10 yd squares, few a spot"""
        out, total = {}, 0
        for m, spots in tbl.items():
            if re.fullmatch(r"\d{1,5}", str(m)) and int(m) not in self.real_maps():
                continue                                  # (one the database doesn't know yet: no junk of the sender's)
            if not re.fullmatch(r"\d{1,5}", str(m)):
                self.note("removed", s, "cdead", m, "no map", st)
                continue
            keep = {}
            for xy, n in as_dict(spots).items():
                p = re.fullmatch(r"(0|-?[1-9]\d{0,3}0),(0|-?[1-9]\d{0,3}0)", str(xy))
                if p and max(abs(int(p[1])), abs(int(p[2]))) <= 17100 and num(n) and 1 <= n <= 1000000 and n == int(n) and total < DEATHS_ALL:
                    keep[str(xy)] = int(n) if self.trusted(s) else min(int(n), DEATHS_SPOT)
                    total += 1
            if keep:
                out[str(int(m))] = keep
                self.note("ok", s, "cdead", m, "", st)
            else:
                self.note("removed", s, "cdead", m, "no real spot", st)
        return out or None

    def t_cproc(self, tbl, s, st):
        """{"i<item>" / "e<enchant>": {f fights, s seconds, h melee hits, "p<spell>": procs}} - waits for a second player who wore it"""
        out, spells = {}, self.db.get("spell") or {}
        for k, e in tbl.items():
            m, e = re.fullmatch(r"([ie])([1-9]\d{0,8})", str(k)), as_dict(e)
            if m and m[2] not in (self.db.get("item" if m[1] == "i" else "ench") or {}):
                continue                                  # (one the database doesn't know yet)
            ok = m and all(num(e.get(a)) and 0 <= e[a] <= 1e8 and e[a] == int(e[a]) for a in "fsh") and e["f"] >= 1 and 10 * e["f"] <= e["s"] <= 3600 * e["f"] and e["h"] <= 40 * e["s"]
            procs = {a: int(v) for a, v in e.items() if re.fullmatch(r"p[1-9]\d{0,7}", str(a)) and str(a)[1:] in spells and num(v) and 0 <= v <= 40 * e["s"] and v == int(v)} if ok else {}
            if not procs:
                self.note("removed", s, "cproc", k, "impossible count", st)
            elif not self.ok_vote(self.unusual("cproc", k, ["worn"], s), s):
                self.note("held", s, "cproc", k, "nobody else wore that yet (needs %d players)" % CONFIRM, st)
            else:
                out[str(k)] = dict({a: int(e[a]) for a in "fsh"}, **procs)
                self.note("ok", s, "cproc", k, "", st)
        return out or None

    # ---- where creatures were, out of the game's own combat log (tools/import_clog.py, 2026-12-27)
    def t_clog(self, tbl, s, st):
        """{npc: {map: {"x,y": times}}} - from anyone, checked: an NPC of the database, a real map and place. A place far from
        every spot of the server databases (spwz: spw has players' earlier ones in it, so a creature could be walked anywhere),
        or on a map they have none for it, waits for a second player who saw it within 30 yd."""
        out, total = {}, 0
        spwz, real = self.db.get("spwz") or {}, self.real_maps() if tbl else set()
        for k, maps in tbl.items():
            if not self.npc_known("c%s" % k, "clog", s, st):
                continue
            row, bad = {}, 0
            for m, spots in as_dict(maps).items():
                wait = 0
                if not re.fullmatch(r"[0-9]{1,5}", str(m)) or int(m) not in real:
                    bad += 1
                    continue
                known = [r for r in as_list(spwz.get("c%s" % k)) if isinstance(r, list) and len(r) >= 4 and r[0] == int(m)]
                keep = {}
                for xy, n in list(as_dict(spots).items())[:CLOG_SPOTS]:
                    p = re.fullmatch(r"(-?\d{1,5}(?:\.\d{1,2})?),(-?\d{1,5}(?:\.\d{1,2})?)", str(xy))
                    if not p or not num(n) or not 1 <= n <= 100000 or n != int(n):
                        bad += 1
                        continue
                    x, y = round(float(p[1]), 1) + 0.0, round(float(p[2]), 1) + 0.0
                    if abs(x) > 17100 or abs(y) > 17100 or not (x or y):
                        bad += 1
                        continue
                    if total >= CLOG_ALL:
                        break
                    if not self.trusted(s) and not any((x - r[j]) ** 2 + (y - r[j + 1]) ** 2 <= HZ_FAR ** 2
                                                       for r in known for j in range(1, len(r) - 2, 3)):
                        found = self.found[("clog%s" % k, int(m))]
                        if s not in self.blocked:
                            found.add((x, y, s))
                        if len({q[2] for q in found if not q[2].startswith("relay-") and (q[0] - x) ** 2 + (q[1] - y) ** 2 <= 900}) < CONFIRM:
                            wait += 1
                            total += 1
                            continue
                    keep["%g,%g" % (x, y)] = int(n) if self.trusted(s) else min(int(n), HZ_N)
                    total += 1
                if wait:
                    self.note("held", s, "clog", k, "%d places on map %d over %d yd from every known spawn (needs %d players)" % (wait, int(m), HZ_FAR, CONFIRM), st)
                if keep:
                    row[str(int(m))] = keep
            if bad:
                self.note("removed", s, "clog", k, "%d impossible places" % bad, st)
            if row:
                out[str(int(k))] = row
                self.note("ok", s, "clog", k, "", st)
        return out or None

    # ---- who is really there (EverArrow r95, R-14)
    def npc_known(self, k, t, s, st):
        """is it an NPC of the database? One it doesn't have (yet) is left out quietly: that's no junk of the sender's"""
        k = str(k)
        npcs = self.db.get("npc") or {}
        if not re.fullmatch(r"c[1-9]\d{0,6}", k):
            self.note("removed", s, t, k, "not an NPC", st)
            return False
        return not npcs or k[1:] in npcs or int(k[1:]) in npcs

    def t_npcok(self, tbl, s, st):
        """NPCs a player saw: {"c123": [[i, x, y, near], ...]} (near: stood by him, else seen from up to ~80 yd) - from
        anyone: it only ever keeps a spot (npcgone), it never makes one."""
        out = {}
        for k, lst in tbl.items():
            if not self.npc_known(k, "npcok", s, st):
                continue
            rows = []
            for e in as_list(lst)[:NPC_SPOTS]:
                e = as_dict(e)
                i, x, y = e.get("1"), e.get("2"), e.get("3")
                if world_spot(i, x, y):
                    rows.append([int(i), int(round(x)), int(round(y))] + ([1] if e.get("4") else []))
            if rows:
                out[str(k)] = rows
                self.note("ok", s, "npcok", k, "", st)
            else:
                self.note("removed", s, "npcok", k, "no real spot", st)
        return out or None

    def t_npcmiss(self, tbl, s, st):
        """NPCs a player didn't find: {"c123" / "f<flight node>": {"i:x:y": {character code: time}}} - from anyone, checked.
        The build only believes MISS_CHARS different characters of MISS_SENDERS senders, and any sighting beats them."""
        out, codes = {}, set()
        nodes = self.db.get("taxi") or {}
        now = time.time()
        for k, spots in tbl.items():
            k = str(k)
            if re.fullmatch(r"f[1-9]\d{0,4}", k):
                if nodes and k[1:] not in nodes:
                    continue
            elif not self.npc_known(k, "npcmiss", s, st):
                continue
            row = {}
            for sp, marks in list(as_dict(spots).items())[:NPC_SPOTS]:
                m = re.fullmatch(r"(\d{1,5}):(-?\d{1,5}):(-?\d{1,5})", str(sp))
                if not (m and world_spot(*map(int, m.groups()))):
                    continue
                keep = {}
                for c, t in as_dict(marks).items():
                    if re.fullmatch(r"[0-9a-f]{6,16}", str(c)) and num(t) and SHIP_FROM <= t <= now + 2 * 86400 \
                            and (c in codes or len(codes) < MISS_CODES):
                        codes.add(c)
                        keep[str(c)] = int(t)
                if keep:
                    row[str(sp)] = keep
            if row:
                out[k] = row
                self.note("ok", s, "npcmiss", k, "", st)
            else:
                self.note("removed", s, "npcmiss", k, "no real spot / mark", st)
        return out or None

    def t_nspawn(self, tbl, s, st):
        """NPCs talked to more than 30 yd from every known spot: {"c123": [{i, x, y, t, m, mx, my}, ...]}. One that isn't
        near a spot of the server databases (spwz, HZ_FAR - not spw, which has players' earlier spots in it: one player
        could walk an NPC anywhere) waits for a second player who found it within 30 yd, unless the sender is trusted."""
        from features import map_rows, map_world
        out = {}
        spwz = self.db.get("spwz") or {}
        if self.maps is None:
            self.maps = map_rows(self.db)
        for k, lst in tbl.items():
            if not self.npc_known(k, "nspawn", s, st):
                continue
            keep = []
            for e in as_list(lst)[:NPC_SPOTS]:
                e = as_dict(e)
                i, x, y = e.get("i"), e.get("x"), e.get("y")
                if not world_spot(i, x, y):
                    self.note("removed", s, "nspawn", k, "impossible spot", st)
                    continue
                known = any((x - r[j]) ** 2 + (y - r[j + 1]) ** 2 <= HZ_FAR ** 2 for r in as_list(spwz.get(str(k)))
                            if isinstance(r, list) and r and r[0] == int(i) for j in range(1, len(r) - 2, 3))
                if not known and not self.trusted(s):
                    found = self.found[(str(k), int(i))]
                    if s not in self.blocked:
                        found.add((x, y, s))
                    if len({p[2] for p in found if not p[2].startswith("relay-") and (p[0] - x) ** 2 + (p[1] - y) ** 2 <= 900}) < CONFIRM:
                        self.note("held", s, "nspawn", k, "stood %d yd from every known spawn (needs %d players)" % (HZ_FAR, CONFIRM), st)
                        continue
                row = {"i": int(i), "x": int(round(x)), "y": int(round(y))}
                if num(e.get("t")) and 0 < e["t"] < 1e11:
                    row["t"] = int(e["t"])
                if num(e.get("m")) and 0 < e["m"] < 100000 and (not self.umap or str(int(e["m"])) in self.umap) \
                        and all(num(e.get(c)) and 0 <= e[c] <= 1000 for c in ("mx", "my")):
                    w = map_world(self.maps, int(e["m"]), e["mx"], e["my"])       # (the same spot, or it's left out)
                    if w and w[0] == int(i) and (w[1] - x) ** 2 + (w[2] - y) ** 2 <= 20 ** 2:
                        row.update(m=int(e["m"]), mx=int(e["mx"]), my=int(e["my"]))
                keep.append(row)
            if keep:
                out[str(k)] = keep
                self.note("ok", s, "nspawn", k, "", st)
        return out or None

    def t_ship(self, tbl, s, st):
        """boat / zeppelin rides timed by EverArrow (r92, R-12): {"<spf.Routes id>": [{s, w, m, realm, at}, ...]} - from
        anyone, checked: a route the database has, times since launch and not ahead, at most SHIP_RIDES a route."""
        routes = ((self.db.get("spf") or {}).get("Routes")) or {}
        out = {}
        for k, lst in list(tbl.items())[:SHIP_ROUTES]:
            if not re.fullmatch(r"\d{1,6}", str(k)) or (routes and str(k) not in routes):
                self.note("removed", s, "ship", k, "not a boat / zeppelin route", st)
                continue
            rides = [ship_ride(e) for e in as_list(lst)]
            if not all(rides):
                self.note("removed", s, "ship", k, "%d rides with impossible times" % rides.count(None), st)
            keep = sorted({(r[3], r[0]): r for r in rides if r}.values(), key=lambda r: (r[0], r[3]))[-SHIP_RIDES:]
            if keep:
                out[str(k)] = [dict(zip(("s", "w", "m", "realm", "at"), r)) for r in keep]
                self.note("ok", s, "ship", k, "", st)
        return out or None

    def t_dg(self, tbl, s, st):
        """dungeon rooms (EverArrow r83, R-7): {"<instance map id>": {at = {[room] = {[landmark] = n}}, go = {["A>B"] = n},
        door = {[room] = n}}} - from anyone, checked: a real map id, room names the game could show (1-64 characters,
        no control characters or "|" escapes), landmark keys c<npc> / o<object> / n:<name> (only a name the game
        has: a quest shared inside brought players' names, R-23) / q:<objective>, counts
        1-100000, at most DG_INST instances, DG_ROOMS rooms, DG_KEYS landmarks a room, DG_GO joins. What ships is
        decided by the build (2+ players, or 3+ times when every text in it is a name the game has)."""
        out = {}
        for inst, e in list(tbl.items())[:DG_INST]:
            if not (re.fullmatch(r"\d{1,5}", str(inst)) and 0 < int(inst) < 100000):
                self.note("removed", s, "dg", inst, "not a map id", st)
                continue
            e = as_dict(e)
            row, bad, others = {}, 0, 0
            at = {}
            for room, keys in list(as_dict(e.get("at")).items())[:DG_ROOMS]:
                if not dg_text(room):
                    bad += 1
                    continue
                ks = {}
                for k, n in list(as_dict(keys).items())[:DG_KEYS]:
                    if str(k)[:2] == "n:" and dg_n(n) and (str(k)[2:3] == "#" or dg_key(k)):
                        k = self.dg_known(str(k))
                        if not k:
                            others += 1
                            continue
                        ks[k] = max(ks.get(k, 0), int(n))
                    elif dg_key(k) and dg_n(n):
                        ks[str(k)] = int(n)
                    else:
                        bad += 1
                if ks:
                    at[str(room)] = ks
            go = {}
            for k, n in list(as_dict(e.get("go")).items())[:DG_GO]:
                a, sep, b = str(k).partition(">")
                if sep and dg_text(a) and dg_text(b) and a != b and ">" not in b and dg_n(n):
                    go[str(k)] = int(n)
                else:
                    bad += 1
            door = {}
            for room, n in list(as_dict(e.get("door")).items())[:DG_ROOMS]:
                if dg_text(room) and dg_n(n):
                    door[str(room)] = int(n)
                else:
                    bad += 1
            for t, v in (("at", at), ("go", go), ("door", door)):
                if v:
                    row[t] = v
            if bad:
                self.note("removed", s, "dg", inst, "%d entries that aren't room names / landmarks / counts" % bad, st)
            if others:                 # (no junk of the sender's; the names themselves are never written down)
                self.note("held", s, "dg", inst, "%d names the game doesn't have (may be players)" % others, st)
            if row:
                out[str(int(inst))] = row
                self.note("ok", s, "dg", inst, "", st)
        return out or None

    def t_resp(self, tbl, s, st):
        """respawn times {"c123" / "o456": {s = sum of seconds, n = measurements, t}} - from anyone: 10-3600 s on
        average; a stranger's needs 3+ measurements, or to be within 50% of the database's, or a second player.
        lo = still gone after, hi = back by then (both 0-3600 s): kept beside a timing that fits them; on their own
        (n = 0) they're no junk, but wait for a second player who has them for the same creature"""
        out = {}
        known = self.db.get("resp") or {}
        for k, e in tbl.items():
            e = as_dict(e)
            n, tot = e.get("n"), e.get("s")
            lo, hi = (int(v) if num(v) and 0 < v <= 3600 else None for v in (e.get("lo"), e.get("hi")))
            k = str(k).replace(":", "")
            if re.fullmatch(r"[co]\d+", k) and n == 0 and not isinstance(n, bool):
                if lo and hi and lo >= hi:
                    lo = hi = None                        # (back before it was still gone: two different ones)
                if lo or hi:
                    vk = self.unusual("resp", k, "seen", s)
                    if not self.ok_vote(vk, s):
                        self.note("held", s, "resp", k, "only seen gone / back, not timed (needs %d players)" % CONFIRM, st)
                        continue
                    out[k] = dict({"s": 0.0, "n": 0}, **{a: v for a, v in (("lo", lo), ("hi", hi)) if v})
                    self.note("ok", s, "resp", k, "", st)
                continue
            if not re.fullmatch(r"[co]\d+", str(k)) or not num(n) or not num(tot) or not 1 <= n <= 1000 \
                    or not 10 <= tot / n <= 3600:
                self.note("removed", s, "resp", k, "impossible respawn", st)
                continue
            avg = tot / n
            ref = known.get(str(k))
            if not self.trusted(s) and n < 3 and not (num(ref) and abs(avg - ref) <= 0.5 * ref):
                vk = self.unusual("resp", k, int(round(avg / 30.0)), s)          # ~30 s buckets
                if not self.ok_vote(vk, s):
                    self.note("held", s, "resp", k, "%d s from %d timing(s) (needs 3, or %d players)" % (avg, n, CONFIRM), st)
                    continue
            out[str(k)] = {"s": float(tot), "n": int(n)}
            if lo and lo <= avg * 2.5:
                out[str(k)]["lo"] = lo
            if hi and hi >= avg:
                out[str(k)]["hi"] = hi
            self.note("ok", s, "resp", k, "", st)
        return out

    def t_zcross(self, tbl, s, st):
        """zone crossings {continent: {"lo-hi": [x, y, ...]}} - world yards, from anyone"""
        out = {}
        for cont, prs in tbl.items():
            keep = {}
            for pk, pts in as_dict(prs).items():
                pts = as_list(pts)
                if not pts:                              # an emptied crossing: nothing to add
                    continue
                if not re.fullmatch(r"\d+-\d+", str(pk)) or len(pts) % 2 or \
                        not all(num(v) and abs(v) <= 20000 for v in pts):
                    self.note("removed", s, "zcross", "%s/%s" % (cont, pk), "impossible crossing", st)
                    continue
                keep[str(pk)] = pts
                self.note("ok", s, "zcross", pk, "", st)
            if keep and (str(cont) == "0" or good_id(cont) is not None):
                out[str(cont)] = keep
        return out

    def t_ftime(self, tbl, s, st):
        """flight times {"from>to": {s, at}} - from anyone: 5-1800 s; a stranger's time must be within 25% of what
        the database has for the trip (ftime / ftimeEst) or be confirmed by a second player within 10% (unless the
        database's is a timed one)"""
        out = {}
        sure = self.db.get("ftime") or {}
        known = dict(self.db.get("ftimeEst") or {})
        known.update(sure)
        for k, e in tbl.items():
            e = as_dict(e)
            sec = e.get("s")
            if not re.fullmatch(r"\d+>\d+", str(k)) or not num(sec) or not 5 <= sec <= 1800:
                self.note("removed", s, "ftime", k, "impossible flight time", st)
                continue
            ref = known.get(str(k))
            if not self.trusted(s):
                if ref:
                    vk = self.unusual("ftime", k, int(round(sec / 10.0)), s)
                    if abs(sec - ref) > 0.25 * ref and (str(k) in sure or not self.ok_vote(vk, s)):    # (an estimate gives way)
                        self.note("held", s, "ftime", k, "%d s, the database says %d s" % (sec, ref), st)
                        continue
                else:
                    vk = self.unusual("ftime", k, int(round(sec / 10.0)), s)      # ~10 s buckets
                    if not self.ok_vote(vk, s):
                        self.note("held", s, "ftime", k, "%d s, a new trip (needs %d players)" % (sec, CONFIRM), st)
                        continue
            out[str(k)] = {"s": int(sec), "at": e.get("at") if num(e.get("at")) else None}
            self.note("ok", s, "ftime", k, "", st)
        return out

    # ---- the tables
    def t_lootw(self, tbl, s, st):
        """(v8) {week: loot table}: the same checks as loot, per week; only weeks from the last LOOTW_WEEKS (+1 for
        clocks a little ahead) are kept"""
        out = {}
        cur = int(time.time() // 604800)
        for wk, t in tbl.items():
            w = good_id(wk) if not isinstance(wk, int) else wk
            if not w:
                self.note("removed", s, "lootw", wk, "not a week number", st)
                continue
            if not cur - LOOTW_WEEKS <= w <= cur + 1:
                continue        # an old (or clock-ahead) week: left out quietly - its age isn't the sender's fault
            res = self.t_loot(as_dict(t), s, st, what="lootw")
            if res:
                out[w] = res
        return out or None

    def t_loot(self, tbl, s, st, skin=False, what=None):
        out = {}
        what = what or ("skinl" if skin else "loot")
        for k, e in tbl.items():
            e = as_dict(e)
            src = good_key(k) if not skin else (("c", good_id(k)) if good_id(k) else None)
            n = e.get("n")
            if not src or not num(n) or not 0 < n <= MAX_KILLS:
                self.note("removed", s, what, k, "bad creature/object or corpse count", st)
                continue
            lvl = self.npc_level(src[1], self.files) if src[0] == "c" and not skin else None
            have = {str(p[0]) for p in (self.dbrow("drop", src[1]) or []) if isinstance(p, list)} if src[0] == "c" else set()
            items = {}
            for it, c in as_dict(e.get("i")).items():
                iid = good_id(it)
                if not iid or not num(c) or not 0 < c <= n * MAX_PER_CORPSE:
                    self.note("removed", s, what, "%s/%s" % (k, it), "bad item or count", st)
                    continue
                if "i%d" % iid in self.nyi:
                    self.note("removed", s, what, "%s/%s" % (k, it), "item was never in the game", st)
                    continue
                row = self.dbrow("item", iid)
                if row is None and str(iid) not in self.inc_items:
                    vk = self.unusual(what, "%s/%s" % (k, iid), 1, s)
                    if not self.ok_vote(vk, s):
                        self.note("held", s, what, "%s/%s" % (k, it), "item unknown to the database", st)
                        continue
                ilvl = row[3] if isinstance(row, list) and len(row) > 3 and num(row[3]) else None
                if lvl and ilvl and ilvl > lvl + ILVL_GAP and str(iid) not in have:
                    vk = self.unusual(what, "%s/%s" % (k, iid), 2, s)
                    if not self.ok_vote(vk, s):
                        self.note("held", s, what, "%s/%s" % (k, it),
                                  "item level %d from a level %d creature (needs %d players)" % (ilvl, lvl, CONFIRM), st)
                        continue
                items[str(iid)] = int(c)
                self.note("ok", s, what, k, "", st)
            out["%s:%d" % src if not skin else str(src[1])] = {"n": int(n), "i": items}
        return out

    def t_lootq(self, tbl, s, st):
        """{key: {item: {n, c}}}: corpses / objects looted while the quest item was needed, and how many had it. Only items a
        quest asks for; one the database's quests don't list is left out quietly"""
        if self._qitems is None:
            self._qitems = {str(i) for x in as_dict(self.db.get("qx")).values() if isinstance(x, list) and len(x) > 9
                            for i in as_list(x[9])}
        out = {}
        for k, items in tbl.items():
            src = good_key(k)
            if not src or src[0] not in "co":
                self.note("removed", s, "lootq", k, "bad creature / object", st)
                continue
            keep = {}
            for it, e in as_dict(items).items():
                e = as_dict(e)
                n, c = e.get("n"), e.get("c")
                if n == 0 and c == 0:
                    continue                    # (a source just found: its count starts with the next corpse)
                if not good_id(it) or not num(n) or not num(c) or not 0 < n <= MAX_KILLS or not 0 <= c <= n:
                    self.note("removed", s, "lootq", "%s/%s" % (k, it), "impossible count", st)
                    continue
                if str(good_id(it)) not in self._qitems or "i%d" % good_id(it) in self.nyi:
                    continue
                keep[str(good_id(it))] = {"n": int(n), "c": int(c)}
                self.note("ok", s, "lootq", k, "", st)
            if keep:
                out["%s:%d" % src] = keep
        return out or None

    def t_corpse(self, tbl, s, st):
        """{npc: {n, e}}: the player's own kills while alone, and how many corpses were empty"""
        out = {}
        for k, e in tbl.items():
            e = as_dict(e)
            n, c = e.get("n"), e.get("e")
            if not good_id(k) or not num(n) or not num(c) or not 0 < n <= MAX_KILLS or not 0 <= c <= n:
                self.note("removed", s, "corpse", k, "impossible count", st)
                continue
            out[str(good_id(k))] = {"n": int(n), "e": int(c)}
            self.note("ok", s, "corpse", k, "", st)
        return out or None

    def t_lpick(self, tbl, s, st):
        """{"o<object>" / "i<item>": {skill: {n picks, p with a point, o / y / g / x the lock's colour}}}: only locks Lockpicking
        opens; a lock's picks wait for a second player who picked the same one"""
        db, out, ups = self.db, {}, defaultdict(int)
        need = db.get("lockpickingByLock") or db.get("lockpick") or {}
        locks, info = db.get("chestLock") or db.get("golock") or {}, db.get("iinfo") or {}
        for k, rows in tbl.items():
            m = re.fullmatch(r"([oi])([1-9]\d{0,8})", str(k))
            lock = None
            if m:
                row = locks.get(m[2]) if m[1] == "o" else (as_list(info.get(m[2])) + [None] * 7)[6]
                lock = row if num(row) and str(row) in need else None
            if lock is None:
                self.note("removed", s, "lpick", k, "not a lock Lockpicking opens", st)
                continue
            keep, bad = {}, 0
            whole = lambda v: num(v) and abs(v) < 1e9 and v == int(v)
            for sk, e in as_dict(rows).items():
                e, sk = as_dict(e), str(sk)
                n, p = e.get("n"), e.get("p")
                # (a character gets the point from one skill to the next once, whatever the lock)
                if not re.fullmatch(r"[1-9]\d{0,2}", sk) or int(sk) > 300 or not whole(n) or not whole(p) \
                        or not 1 <= n <= PICKS_MAX or not 0 <= p <= n or ups[sk] + p > PICK_UPS:
                    bad += 1
                    continue
                ups[sk] += int(p)
                keep[sk] = {"n": int(n), "p": int(p)}
                keep[sk].update({c: int(e[c]) for c in "oygx" if whole(e.get(c)) and 1 <= e[c] <= n})
            if bad:
                self.note("removed", s, "lpick", k, "%d impossible rows" % bad, st)
            if not keep:
                continue
            if not self.ok_vote(self.unusual("lpick", str(lock), ["picked"], s), s):
                self.note("held", s, "lpick", k, "nobody else picked that lock yet (needs %d players)" % CONFIRM, st)
                continue
            out[m[1] + str(int(m[2]))] = keep
            self.note("ok", s, "lpick", k, "", st)
        return out or None

    def t_skup(self, tbl, s, st):
        """{"r<recipe spell>" / "o<herb, ore>" / "c<skinned npc>" / "f" (fishing): {skill: {n tries, p with a point}}}: a thing the
        database knows; each waits for a second player who did the same"""
        db, out, ups = self.db, {}, defaultdict(int)
        whole = lambda v: num(v) and abs(v) < 1e9 and v == int(v)
        for k, rows in tbl.items():
            k = str(k)
            t = {"r": "recipe", "o": "obj", "c": "npc"}.get(k[:1])
            if k != "f" and not (t and re.fullmatch(r"[1-9]\d{0,8}", k[1:])):
                self.note("removed", s, "skup", k, "nothing that trains a skill", st)
                continue
            if t and k[1:] not in (db.get(t) or {}):
                continue                                  # (one the database doesn't know yet)
            line = str((db["recipe"].get(k[1:]) or {}).get("s")) if t == "recipe" else k[:1]
            keep, bad = {}, 0
            for sk, e in as_dict(rows).items():
                e, sk = as_dict(e), str(sk)
                n, p = e.get("n"), e.get("p")
                # (a character gets the point from one skill to the next once, whatever it did; "o" is two professions)
                if not re.fullmatch(r"[1-9]\d{0,2}", sk) or int(sk) > 375 or not whole(n) or not whole(p) \
                        or not 1 <= n <= PICKS_MAX or not 0 <= p <= n or ups[line, sk] + p > PICK_UPS * (2 if line == "o" else 1):
                    bad += 1
                    continue
                ups[line, sk] += int(p)
                keep[sk] = {"n": int(n), "p": int(p)}
            if bad:
                self.note("removed", s, "skup", k, "%d impossible rows" % bad, st)
            if not keep:
                continue
            if not self.ok_vote(self.unusual("skup", k, ["tried"], s), s):
                self.note("held", s, "skup", k, "nobody else did that yet (needs %d players)" % CONFIRM, st)
                continue
            out[k] = keep
            self.note("ok", s, "skup", k, "", st)
        return out or None

    def t_trn(self, tbl, s, st):
        """trainers opened {npc: {t, w, r, s {"Name (Rank 2)": [copper, level, skill, skill needed, spell]}}}: each line waits for a second
        player who read the same (a price can be lower with a standing), unless it is what the database has already"""
        out, has = {}, self.db.get("trn") or {}
        whole = lambda v, hi: num(v) and 0 <= v <= hi and v == int(v)
        for npc, e in tbl.items():
            if self.foreign or not self.npc_known("c%s" % npc, "trn", s, st):
                continue
            npc, e = str(int(npc)), as_dict(e)
            rows, bad, wait, said = {}, 0, 0, []
            for name, r in list(as_dict(e.get("s")).items())[:400]:
                sp = (as_list(r) + [None] * 5)[4]
                r = (as_list(r) + [None] * 4)[:4]
                r = [None if v is False else v for v in r]
                if not good_text(name, 80) or not whole(r[0], MAX_PRICE) or r[1] is not None and not whole(r[1], 60) \
                        or r[2] is not None and not good_text(r[2], 40) or r[3] is not None and not whole(r[3], 375) \
                        or sp not in (None, False) and not (whole(sp, 1e7) and sp > 0):
                    bad += 1
                    continue
                r = [int(r[0]), int(r[1]) if r[1] is not None else None, r[2], int(r[3]) if r[3] is not None else None] + ([int(sp)] if sp else [])
                h = as_list(as_dict(has.get(npc)).get(name))
                said.append(name)
                # (level 0: the game doesn't tell it to somebody who knows the spell already. That contradicts nobody)
                same = h[:1] + h[2:4] == r[:1] + r[2:4] and (not sp or h[4:5] == r[4:]) and (not r[1] or h[1:2] == r[1:2])
                line = self.ok_vote(self.unusual("trn", npc, [name, r[0]] + r[2:], s), s)
                level = not r[1] or self.ok_vote(self.unusual("trn", npc, [name, "level", r[1]], s), s)
                if not same and not (line and level):
                    wait += 1
                    continue
                rows[name] = r
            all_ = e.get("w") == 1 and not bad and len(as_dict(e.get("s"))) <= 400 and self.ok_vote(self.unusual("trn", npc, ["whole"] + sorted(said), s), s)
            if bad:
                self.note("removed", s, "trn", npc, "%d impossible lines" % bad, st)
            if wait:
                self.note("held", s, "trn", npc, "%d lines nobody else read yet (needs %d players)" % (wait, CONFIRM), st)
            if rows:
                t = e.get("t")
                out[npc] = {"t": int(t) if num(t) and 0 < t <= time.time() + 2 * 86400 else 0, "s": rows}
                # every line of the window, all of them believed - and that nothing is missing from it, two players must say too
                if all_ and not wait:
                    out[npc]["w"] = 1
                if num(e.get("r")) and 1 <= e["r"] <= 8 and e["r"] == int(e["r"]):
                    out[npc]["r"] = int(e["r"])
                    if isinstance(e.get("p"), dict) and any(n in e["p"] for n in rows):       # (build's high_water: plain prices)
                        out[npc]["p"] = {n: 1 for n in rows if n in e["p"]}
                self.note("ok", s, "trn", npc, "", st)
        return out or None

    def t_rback(self, tbl, s, st):
        """rares seen alive again after a kill {npc: {hi seconds at the latest, n}} - waits for a second player who saw it too"""
        out = {}
        for npc, e in tbl.items():
            e = as_dict(e)
            hi, n = e.get("hi"), e.get("n")
            if not self.npc_known("c%s" % npc, "rback", s, st):
                continue
            npc = str(int(npc))
            if not (num(hi) and 60 <= hi <= 86400 and num(n) and 1 <= n <= 10000 and n == int(n)):
                self.note("removed", s, "rback", npc, "impossible time", st)
                continue
            if npc not in (self.db.get("rarenpc") or {}):
                continue
            # the time itself needs two players as well: the second shortest one, or a trusted player's own (a made-up 60 s
            # could never be corrected upwards)
            key = self.unusual("rback", npc, ["seen"], s)
            if s in self.votes[key] and not s.startswith("relay-"):
                b = self.back.setdefault(npc, {})
                b[s] = min(int(hi), b.get(s, 86400))
            if not self.ok_vote(key, s):
                self.note("held", s, "rback", npc, "nobody else saw it again yet (needs %d players)" % CONFIRM, st)
            else:
                times = self.back.get(npc) or {}
                sure = sorted(times.values())[1:2] + [v for k, v in times.items() if self.trusted(k)]
                out[npc] = {"hi": max([int(hi)] + ([min(sure)] if sure and not self.trusted(s) else [])), "n": int(n)}
                self.note("ok", s, "rback", npc, "", st)
        return out or None

    def t_pick(self, tbl, s, st):
        """picked pockets {npc: {n pockets, m with coin, c copper, i {item: pockets that had it}}}: an item waits for a second
        player who found it on the same creature"""
        out, items = {}, self.db.get("item") or {}
        whole = lambda v, hi: num(v) and 0 <= v <= hi and v == int(v)
        for npc, e in tbl.items():
            if not self.npc_known("c%s" % npc, "pick", s, st):
                continue
            npc, e = str(int(npc)), as_dict(e)
            n, m, c = e.get("n"), e.get("m") or 0, e.get("c") or 0
            if not (whole(n, MAX_KILLS) and n >= 1 and whole(m, n) and whole(c, 1000000 * n) and (c > 0) == (m > 0)):
                self.note("removed", s, "pick", npc, "impossible count", st)
                continue
            row, wait = {"n": int(n), "m": int(m), "c": int(c), "i": {}}, 0
            if not self.ok_vote(self.unusual("pick", npc, ["picked"], s), s):
                self.note("held", s, "pick", npc, "nobody else picked that pocket yet (needs %d players)" % CONFIRM, st)
                continue
            for it, x in as_dict(e.get("i")).items():
                if re.fullmatch(r"[1-9]\d{0,8}", str(it)) and str(it) not in items:
                    continue
                if str(it) not in items or not whole(x, n) or x < 1:
                    self.note("removed", s, "pick", npc, "no such item", st)
                elif not self.ok_vote(self.unusual("pick", npc, ["i", str(it)], s), s):
                    wait += 1
                else:
                    row["i"][str(it)] = int(x)
            if wait:
                self.note("held", s, "pick", npc, "%d items nobody else found there yet (needs %d players)" % (wait, CONFIRM), st)
            out[npc] = row
            self.note("ok", s, "pick", npc, "", st)
        return out or None

    def t_skinl(self, tbl, s, st):
        return self.t_loot(tbl, s, st, skin=True)

    def t_de(self, tbl, s, st):
        """disenchanting: { [item] = { n, i = {result: times}, q = {result: amount} } } - keyed by the item, checked
        like skinning loot; the amounts (q) stay with the results that passed, at most 10 per disenchant"""
        out = self.t_loot({k: {"n": as_dict(v).get("n"), "i": as_dict(v).get("i")} for k, v in tbl.items()}, s, st, skin=True, what="de")
        for k, e in out.items():
            q = as_dict(as_dict(tbl.get(k, tbl.get(int(k)))).get("q"))
            e["q"] = {i: int(c) for i, c in q.items() if str(i) in e["i"] and num(c) and 0 < c <= e["n"] * 10}
        return out

    # ---- dungeon / raid runs and XP per kill (collector v6)
    def t_drun(self, tbl, s, st):
        """one run each: bounded numbers only (who ran it is never sent); the build takes medians, so one odd run
        can't move the published figures"""
        out = {}
        for k, r in tbl.items():
            r = as_dict(r)
            m, act, t0 = r.get("m"), r.get("act"), r.get("t0")
            bad = None
            if not (num(m) and 0 <= m < 100000) or not num(t0):
                bad = "no instance / start"
            elif not num(act) or not 60 <= act <= 12 * 3600:
                bad = "time inside"
            else:
                for f, hi in (("k", 5000), ("xp", 5000000), ("rb", 5000000), ("qxp", 1000000), ("qc", 10000000),
                              ("cp", 20000000), ("dd", 500), ("g", 40), ("lv0", 100), ("lv1", 100), ("d", 1000)):
                    v = r.get(f)
                    if v is not None and not (num(v) and 0 <= v <= hi):
                        bad = f
                        break
            if not bad and num(r.get("lv0")) and num(r.get("lv1")) and r["lv1"] < r["lv0"]:
                bad = "level went down"
            if bad:
                self.note("removed", s, "drun", k, "impossible run: " + bad, st)
                continue
            keep = {f: r[f] for f in ("m", "n", "d", "t0", "t1", "act", "lv0", "lv1", "g", "rk", "k", "xp", "rb",
                                      "qxp", "qc", "cp", "dd", "last") if r.get(f) is not None}
            if not self.known_text(keep.get("n")):          # (texts that ship: only names the game has)
                keep.pop("n", None)
            if not self.boss(keep.get("last")):
                keep.pop("last", None)
            items = {}
            for it, c in as_dict(r.get("it")).items():
                if good_id(it) and num(c) and 0 < c <= 1000:
                    items[str(good_id(it))] = c
            if items:
                keep["it"] = items
            bosses = {}
            for b, t in as_dict(r.get("b")).items():
                if num(t) and 0 <= t <= 12 * 3600 and self.boss(b):
                    bosses[str(b)] = t
            if bosses:
                keep["b"] = bosses
            qs = [q for q in as_list(r.get("q")) if good_id(q)]
            if qs:
                keep["q"] = qs[:50]
            out[str(k)] = keep
            self.note("ok", s, "drun", k, "", st)
        return out

    def boss(self, b):
        """a boss in a run: an encounter / creature id, or n:<a name the game has>"""
        return bool(good_id(b)) or (isinstance(b, str) and b.startswith("n:") and self.known_text(b[2:]))

    def t_gift(self, tbl, s, st):
        # gift["c123" / "o456"] = {item: times}: an item handed over right after a gossip pick
        out = {}
        for k, e in tbl.items():
            m = re.match(r"^([co])(\d+)$", str(k))
            if not m or not good_id(m.group(2)):
                self.note("removed", s, "gift", k, "not a creature / object key", st)
                continue
            keep = {}
            for it, n in as_dict(e).items():
                if good_id(it) and num(n) and 0 < n <= 1000:
                    keep[str(good_id(it))] = int(n)
                else:
                    self.note("removed", s, "gift", k, "bad item", st)
            if keep and len(keep) <= 20:
                out[m.group(1) + str(good_id(m.group(2)))] = keep
                self.note("ok", s, "gift", k, "", st)
            elif keep:
                self.note("removed", s, "gift", k, "too many items for one hand-over (%d)" % len(keep), st)
        return out

    def t_kxp(self, tbl, s, st):
        out = {}
        for k, e in tbl.items():
            nid = good_id(k)
            if not nid:
                self.note("removed", s, "kxp", k, "not a creature", st)
                continue
            keep = {}
            for lg, o in as_dict(e).items():
                o = as_dict(o)
                try:
                    lvl, g = (int(x) for x in str(lg).split(":"))
                except ValueError:
                    continue
                n, xp, r = o.get("n"), o.get("s"), o.get("r", 0)
                if not (1 <= lvl <= 100 and 1 <= g <= 40 and num(n) and 0 < n <= MAX_KILLS and num(xp) and 0 < xp
                        and xp / n <= 20000 and num(r) and 0 <= r <= xp):
                    self.note("removed", s, "kxp", k, "impossible XP", st)
                    continue
                keep[str(lg)] = {"n": n, "s": xp, **({"r": r} if r else {})}
            if keep:
                out[str(nid)] = keep
                self.note("ok", s, "kxp", k, "", st)
        return out

    def t_gold(self, tbl, s, st):
        out = {}
        for k, e in tbl.items():
            e = as_dict(e)
            nid, n, c = good_id(k), e.get("n"), e.get("c")
            lo, hi = e.get("lo"), e.get("hi")
            if not nid or not num(n) or not 0 < n <= MAX_KILLS or not num(c) or c < 0 or c / n > MAX_GOLD_AVG \
                    or (num(lo) and num(hi) and lo > hi) or any(x is not None and not (num(x) and 0 <= x <= MAX_GOLD_AVG) for x in (lo, hi)):
                self.note("removed", s, "gold", k, "impossible money", st)
                continue
            lvl = self.npc_level(nid, self.files)
            if lvl and c / n > 200 * lvl * lvl + 5000:
                vk = self.unusual("gold", nid, round(c / n, -2), s)
                if not self.ok_vote(vk, s):
                    self.note("held", s, "gold", k, "%d copper a kill from a level %d creature" % (c / n, lvl), st)
                    continue
            out[str(nid)] = {a: v for a, v in (("n", n), ("c", c), ("lo", lo), ("hi", hi)) if v is not None}
            self.note("ok", s, "gold", k, "", st)
        return out

    def t_vend(self, tbl, s, st):
        out = {}
        for k, lst in tbl.items():
            nid = good_id(k)
            lst = as_dict(lst)
            if not nid:
                self.note("removed", s, "vend", k, "bad vendor id", st)
                continue
            if self.dbrow("npc", nid) is None and str(nid) not in self.inc_npcs:
                vk = self.unusual("vend", nid, 1, s)
                if not self.ok_vote(vk, s):
                    self.note("held", s, "vend", k, "vendor unknown to the database", st)
                    continue
            # (a visit from the future would win over every later one for good)
            rows = {"t": lst["t"]} if num(lst.get("t")) and 0 < lst["t"] <= time.time() + 2 * 86400 else {}
            for it, row in lst.items():
                if it == "t":
                    continue
                iid, row = good_id(it), as_list(row)
                price = row[0] if row else None
                stack = row[1] if len(row) > 1 else 1
                if not iid or not num(price) or not 0 <= price <= MAX_PRICE or not num(stack) or not 1 <= stack <= MAX_STACK:
                    self.note("removed", s, "vend", "%s/%s" % (k, it), "bad item, price or stack", st)
                    continue
                if "i%d" % iid in self.nyi:
                    self.note("removed", s, "vend", "%s/%s" % (k, it), "item was never in the game", st)
                    continue
                buy = (self.dbrow("iprice", iid) or [None])[0]
                if num(buy) and buy > 0 and price > 0 and not buy / PRICE_GAP <= price <= buy * PRICE_GAP:
                    vk = self.unusual("vend", "%s/%s" % (nid, iid), price, s)
                    if not self.ok_vote(vk, s):
                        self.note("held", s, "vend", "%s/%s" % (k, it), "price %d, the item's own price is %d" % (price, buy), st)
                        continue
                lim = row[2] if len(row) > 2 and num(row[2]) and 0 <= row[2] <= 100000 else None
                rows[str(iid)] = [price, stack] + ([lim] if lim is not None else [])
                self.note("ok", s, "vend", k, "", st)
            if len(rows) > ("t" in rows):
                out[str(nid)] = rows
        return out

    def t_svc(self, tbl, s, st):
        out = {}
        for k, v in tbl.items():
            nid = good_id(k)
            letters = "".join(c for c in v if c in "vritbasf") if isinstance(v, str) else ""
            if not nid or not letters or len(v) > 8:
                self.note("removed", s, "svc", k, "bad services", st)
                continue
            out[str(nid)] = letters
            self.note("ok", s, "svc", k, "", st)
        return out

    def t_qst(self, tbl, s, st):
        out = {}
        for k, e in tbl.items():
            qid, e = good_id(k), as_dict(e)
            if not qid or "q%d" % qid in self.nyi:
                self.note("removed", s, "qst", k, "bad or never-in-game quest", st)
                continue
            q = {}
            if "n" in e:
                if not good_text(e["n"], 120):
                    self.note("removed", s, "qst", k, "bad quest title %s" % shown(e["n"]), st)
                    continue
                row = self.dbrow("quest", qid)
                # (Cyrillic, Korean, Chinese ...: also when the published title is that very one - it came in this way)
                if (FOREIGN.search(e["n"]) and not self.trusted(s)) or (self.foreign and not (isinstance(row, list) and row and row[0] == e["n"])):
                    self.note("held", s, "qst", k, "a title from a client in another language", st)
                elif isinstance(row, list) and row and row[0] and row[0] != e["n"]:
                    vk = self.unusual("qst", qid, e["n"], s)
                    if not self.ok_rename(vk, s):
                        self.note("held", s, "qst", k, "title %s, the database says %r" % (shown(e["n"]), row[0]), st)
                    else:
                        q["n"] = e["n"]
                else:
                    q["n"] = e["n"]
            if "lv" in e:
                if num(e["lv"]) and -1 <= e["lv"] <= MAX_LEVEL:
                    q["lv"] = e["lv"]
                else:
                    self.note("removed", s, "qst", k, "bad quest level", st)
            for f in ("g", "e"):
                good = [x for x in as_list(e.get(f)) if good_key(x) and good_key(x)[0] in "co"]
                if len(good) < len(as_list(e.get(f))):
                    self.note("removed", s, "qst", k, "bad quest giver / ender", st)
                if good:
                    q[f] = good
            for f in ("r", "c"):
                good = [x for x in as_list(e.get(f)) if good_id(x) and "i%s" % x not in self.nyi]
                if len(good) < len(as_list(e.get(f))):
                    self.note("removed", s, "qst", k, "bad or never-in-game reward", st)
                if good:
                    q[f] = good
            # the spells it teaches: believed when the database says so too, else from a second player
            sp = [int(x) for x in as_list(e.get("s"))[:5] if good_id(x) and x == int(x)]
            if len(sp) < len(as_list(e.get("s"))):
                self.note("removed", s, "qst", k, "bad spell", st)
            elif sp:
                if sorted(sp) == sorted(as_list(self.dbrow("qspell", qid))) or self.ok_vote(self.unusual("qst", qid, ["spells"] + sorted(sp), s), s):
                    q["s"] = sp
                else:
                    self.note("held", s, "qst", k, "spells %s: no second player yet" % shown(sp), st)
            if q:
                out[str(qid)] = q
                self.note("ok", s, "qst", k, "", st)
        return out

    def named(self, t, k, name, s, st, n=80):
        """a name for an npc / object / item: removed when it's spam or a test name, held when the
        database has another name for the same id"""
        if not good_text(name, n) or TEST_NPC.search(name):
            self.note("removed", s, t, k, "bad or test name %s" % shown(name), st)
            return False
        row = self.dbrow(t, k)
        # (letters no English name has - Cyrillic, Korean, Chinese - say the same as the client's language, sent since 2026-12-26)
        if (self.foreign and not (isinstance(row, list) and row and row[0] == name)) or (FOREIGN.search(name) and not self.trusted(s)):
            self.note("held", s, t, k, "a name from a client in another language", st)
            return False
        if isinstance(row, list) and row and row[0] and row[0] not in ("Unknown", "UNKNOWN") and row[0] != name:
            vk = self.unusual(t, k, name, s)
            if not self.ok_rename(vk, s):
                self.note("held", s, t, k, "%s, the database says %r" % ("another name" if t == "obj" else "name " + shown(name), row[0]), st)
                return False
        return True

    def t_npc(self, tbl, s, st):
        out = {}
        for k, r in tbl.items():
            nid, r = good_id(k), as_list(r)
            if not nid or not r:
                self.note("removed", s, "npc", k, "bad creature id", st)
                continue
            lo, hi = (r + [None] * 5)[1:3]
            rank = (r + [None] * 5)[3]
            if not all(x is None or (num(x) and -1 <= x <= MAX_LEVEL) for x in (lo, hi)) \
                    or (num(lo) and num(hi) and lo > 0 and hi > 0 and lo > hi) or not (rank is None or (num(rank) and 0 <= rank <= 6)):
                self.note("removed", s, "npc", k, "impossible level / rank", st)
                continue
            if self.named("npc", nid, r[0], s, st):
                out[str(nid)] = self.levels(nid, (r + [None] * 5)[:5], s, st)
                self.note("ok", s, "npc", k, "", st)
        return out

    def levels(self, nid, r, s, st):
        """a creature the database knows: one player can't move its level by more than LEVEL_GAP or change its rank"""
        row = self.dbrow("npc", nid)
        if not isinstance(row, list) or len(row) < 5 or self.trusted(s):
            return r
        lo, hi, rank = r[1:4]
        if num(row[2]) and num(row[3]) and row[2] > 0 and ((num(lo) and 0 < lo < row[2] - LEVEL_GAP) or (num(hi) and hi > row[3] + LEVEL_GAP)):
            if not self.ok_vote(self.unusual("npc", nid, ["level", round((hi if num(hi) else 0) / LEVEL_GAP)], s), s):
                self.note("held", s, "npc", nid, "level far from the database's (needs %d players)" % CONFIRM, st)
                r[1] = r[2] = None
        if num(rank) and num(row[4]) and rank != row[4]:
            if not self.ok_vote(self.unusual("npc", nid, ["rank", rank], s), s):
                self.note("held", s, "npc", nid, "another rank than the database's (needs %d players)" % CONFIRM, st)
                r[3] = None
        return r

    def t_obj(self, tbl, s, st):
        out = {}
        for k, r in tbl.items():
            oid, r = good_id(k), as_list(r)
            if not oid or not r:
                self.note("removed", s, "obj", k, "bad object id", st)
                continue
            if not self.named("obj", oid, r[0], s, st):
                continue
            if self.dbrow("obj", oid) is None and str(r[0]).lower() in self.npc_names:
                vk = self.unusual("obj", oid, r[0], s)
                if not self.ok_vote(vk, s):
                    self.note("held", s, "obj", k, "object named like a creature", st)
                    continue
            out[str(oid)] = r
            self.note("ok", s, "obj", k, "", st)
        return out

    def t_item(self, tbl, s, st):
        out = {}
        for k, r in tbl.items():
            iid, r = good_id(k), as_list(r)
            if not iid or not r or "i%d" % iid in self.nyi:
                self.note("removed", s, "item", k, "bad or never-in-game item", st)
                continue
            q = r[1] if len(r) > 1 else None
            if not (q is None or (num(q) and 0 <= q <= 7)):
                self.note("removed", s, "item", k, "bad quality", st)
                continue
            if self.named("item", iid, r[0], s, st, 120):
                out[str(iid)] = r
                self.note("ok", s, "item", k, "", st)
        return out

    def t_sp(self, tbl, s, st):
        out = {}
        for k, maps in tbl.items():
            if not good_key(k):
                self.note("removed", s, "sp", k, "bad creature / object", st)
                continue
            keep = {}
            for m, pts in as_dict(maps).items():
                pts = as_list(pts)
                if self.umap and str(m) not in self.umap:
                    self.note("removed", s, "sp", "%s/%s" % (k, m), "no such map", st)
                    continue
                good = []
                for i in range(0, len(pts) - 1, 2):
                    x, y = pts[i], pts[i + 1]
                    if num(x) and num(y) and 0 <= x <= 1000 and 0 <= y <= 1000:
                        good += [int(x), int(y)]
                if len(good) < len(pts) - len(pts) % 2 or len(pts) % 2:
                    self.note("removed", s, "sp", "%s/%s" % (k, m), "spot off the map", st)
                if good:
                    keep[str(m)] = good[:SPOT_MAX * 2]
                    self.note("ok", s, "sp", k, "", st)
            if keep:
                out["%s:%d" % good_key(k)] = keep
        return out

    def relay_table(self, t, v, s, st):
        """Questicus relays: respawn times, new spawns, zone crossings are checked like anybody's; summoned objects here"""
        v = as_dict(v)
        if t == "resp":
            return self.t_resp(v, s, st)
        if t == "nspawn":
            return self.t_nspawn({str(k).replace(":", ""): e for k, e in v.items()}, s, st)
        if t == "zcross":
            return self.t_zcross(v, s, st)
        out = {}
        for k, e in as_dict(v).items():
            if not good_key(k) or not (num(e) and 0 <= e <= 1000 or isinstance(e, bool)):
                self.note("removed", s, t, k, "impossible value", st)
            else:
                out[str(k)] = min(1, int(e))                  # (one player counts once; the build wants two)
                self.note("ok", s, t, k, "", st)
        return out


def lift_nav(data):
    """DBCollectorData.nav (EverArrow) -> its shareable tables at the top, like QuesticusCollect's; a top-level table
    of the same name (DBCollector:Flight's ftime) keeps its entries and gets nav's missing ones."""
    nav = data.pop("nav", None) if isinstance(data, dict) else None
    if isinstance(nav, dict):
        for t in NAV:
            v = nav.get(t)
            if isinstance(v, dict) and v:
                cur = data.get(t)
                if isinstance(cur, dict):
                    for k, e in v.items():
                        cur.setdefault(k, e)
                else:
                    data[t] = v
    return data


def load_incoming(folder):
    files = []
    for path in sorted(glob.glob(os.path.join(folder, "*.json"))):
        name = os.path.basename(path)[:-5]
        var = name.rsplit(".", 1)[-1]
        with open(path, encoding="utf-8") as f:
            files.append((name, var, lift_nav(json.load(f)) if var == "DBCollectorData" else json.load(f)))
    return files


def report(path, files, stats, blocked, log, db_meta):
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    tot = {o: sum(st[o] for st in stats.values()) for o in ("ok", "held", "removed")}
    L = ["# Checkup of other players' data (DBCollector + relays)", "",
         "Checked %s against the published database (%s). Only what passed goes into the next release; "
         "held entries are checked again every 30 minutes, nothing in incoming/ is ever deleted." % (now, db_meta), "",
         "| | entries |", "|---|---|",
         "| kept | %d |" % tot["ok"], "| held (unusual ones wait for %d players; other names and hand-drawn things are only taken from the maintainer) | %d |" % (CONFIRM, tot["held"]),
         "| removed (junk / fake) | %d |" % tot["removed"], "| recordings checked | %d |" % len(files), "",
         "## Senders", "", "| sender | kept | held | removed | |", "|---|---|---|---|---|"]
    for s, st in sorted(stats.items()):
        L.append("| %s | %d | %d | %d | %s |" % (s, st["ok"], st["held"], st["removed"], "**blocked**" if s in blocked else ""))
    for outcome, title in (("removed", "Removed"), ("held", "Held")):
        rows = [r for r in log if r[0] == outcome]
        L += ["", "## %s (%d)" % (title, len(rows)), ""]
        L += ["- `%s` %s %s - %s" % (r[1], r[2], r[3], r[4]) for r in rows[:300]]
        if len(rows) > 300:
            L.append("- ... and %d more (comb.json has them all)" % (len(rows) - 300))
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--incoming", required=True)
    ap.add_argument("--db", required=True, help="the published master database (forever.json or .json.gz)")
    ap.add_argument("--fixes", default="fixes.json")
    ap.add_argument("--out", required=True, help="combed/ folder (rewritten)")
    ap.add_argument("--report", default="COMB.md")
    ap.add_argument("--json", default="comb.json")
    a = ap.parse_args()
    db = load_db(a.db)
    fixes = json.load(open(a.fixes, encoding="utf-8")) if os.path.exists(a.fixes) else {}
    files = load_incoming(a.incoming) if os.path.isdir(a.incoming) else []
    c = Comb(db, fixes)
    c.files = files
    out, stats, blocked = c.run(files)
    os.makedirs(a.out, exist_ok=True)
    for old in glob.glob(os.path.join(a.out, "*.json")):
        os.remove(old)
    kept = 0
    for name, data in sorted(out.items()):
        if data and any(k not in ("v", "id", "epoch", "saved", "build", "t", "on", "asked", "hub", "loc") and v for k, v in data.items()):
            with open(os.path.join(a.out, name + ".json"), "w", encoding="utf-8") as f:
                json.dump(data, f, separators=(",", ":"), ensure_ascii=False, sort_keys=True)
            kept += 1
    meta = (db.get("meta") or {}).get("hash", "?")
    report(a.report, files, stats, blocked, c.log, "data %s" % meta)
    with open(a.json, "w", encoding="utf-8") as f:
        json.dump({"checked": len(files), "combed": kept, "blocked": sorted(blocked), "stats": stats,
                   "log": [list(r) for r in c.log]}, f, indent=1, sort_keys=True)
    print("combed: %d of %d recordings kept, %d senders blocked, %d held, %d removed" % (
        kept, len(files), len(blocked), sum(1 for r in c.log if r[0] == "held"), sum(1 for r in c.log if r[0] == "removed")))


if __name__ == "__main__":
    main()
