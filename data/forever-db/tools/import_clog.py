#!/usr/bin/env python3
"""What the game's own combat log says about creatures (WoWCombatLog*.txt with Advanced Combat Logging on).

WoW Forever tells addons no position inside dungeons, but its combat log has the x, y of whoever a line is about, creatures
too, in the world's own coordinates (checked 2026-12-27: Ragefire Chasm, half of 180 creatures within 4 yd of a known spawn).
sync-app/lib/combatlog.js reads the same things out of players' logs, by the same rules (tests/clog: one log, one answer).

  clog   {"<npc>": {"<map>": {"x,y": times}}}   the first place the log has each creature at. That is where it was seen, not where it
         spawns: a pulled one can stand some yards off, one that walks is wherever it was met. The log has no height, so there is none.
  cfact  {"<npc>": {...}}, only what a line says outright, each counted once per creature:
         h {"map:level:health": n}  its level and full health on that map
         c {"spell": n}             spells it cast (SPELL_CAST_START / _SUCCESS only: an aura or damage can be somebody else's)
         i {"spell": n}             players' spells it was immune to (0 = melee)
         l {"spell": n}             of those, the ones that were logged hitting it as well (0 = melee): immune for a moment, or to a part of the spell
         k {"spell": n}             spells of its that players interrupted
         s {"spell:npc": n}         creatures it summoned, with which spell

  npc    {"<npc>": ["Name"]}     the name the log gives a wild creature (as an English client writes it). Not one with a player's name in it, none
         the game marks as a test's, none where one kind goes by two names

  cstat, cdead, cproc: armor, damage, swings, resistances, timings, deaths, procs - see tools/clog_stats.py

Places leave out whatever a player controls and whatever somebody brought along or called (the log names an owner); facts leave
out what a player controls, at that moment. Nothing about players is read into the result: no names of theirs, no GUIDs, no times.

  python tools/import_clog.py <log or folder> ... --out recorded/dbc-ownerlogs-clog.DBCollectorData.json

Read all logs in one go (the same folder again is fine): "times" is the most one reading found, so at least that often."""
import argparse, glob, hashlib, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clog_stats

QUOTED = re.compile(r'"[^"]*"')
TWO = re.compile(r'[^,"]*,(?:("[^"]*")|[^,"]*),[^,"]*,[^,"]*,[^,"]*,(?:("[^"]*")|[^,"]*),')       # who did it, to whom: id, name, flags, flags
NPC, BY_NPC, BY_PLAYER = 0x800, 0x200, 0x100          # unit flags: an NPC, controlled by the game, controlled by a player
CASTS = ("SPELL_CAST_START", "SPELL_CAST_SUCCESS")
FACTS = ("SWING", "SPELL", "RANGE", "DAMAGE_SHIELD")
FOREVER = re.compile(r"1\.[6-9]\d\.")
SPELL = re.compile(r"[1-9]\d{0,7}")
KINDS = "hcilks"
TABLES = ("clog", "cfact", "cstat", "cdead", "cproc")
NOT_A_NAME = re.compile(r"\b(DNT|UNUSED|PH|test|debug|placeholder|unknown|trigger|bunny|visual|dummy|invisible)\b|unknown|[\[\](){}<>|\\/\d_:@#*]|^\s*$", re.I)
LOGDATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sync-app", "lib", "logdata.json")


def plus(a, b):
    """two tables of numbers together: they add up, lo / hi are the least / the most"""
    for k, v in b.items():
        a[k] = v if k not in a else min(a[k], v) if k == "lo" else max(a[k], v) if k == "hi" else a[k] + v
    return a


def add(tables, table, key, kind, what, v):
    """one new thing into the tables"""
    t = tables[table]
    way = [str(k) for k in (key, kind, what) if k is not None]
    for k in way[:-1]:
        t = t.setdefault(k, {})
    k = way[-1]
    if isinstance(v, dict):
        plus(t.setdefault(k, {}), v)
    else:
        t[k] = t.get(k, 0) + v


def wild(fl):
    return bool(fl & NPC and fl & BY_NPC and not fl & BY_PLAYER)


def creature(g):
    """a creature's GUID -> (map, npc) or None. (Some bosses are vehicles to the game: Vehicle-0-...)"""
    p = g.split("-")
    if len(p) == 7 and p[0] in ("Creature", "Vehicle") and p[3].isdigit() and p[5].isdigit() and len(p[3]) < 6 and 0 < len(p[5]) < 8 and int(p[5]):
        return int(p[3]), int(p[5])
    return None


class Reader:
    """units[GUID] = [map, npc, first flags are a wild creature's, somebody's, (x, y) or None, {facts}, number of the reading, a vehicle, looked for
    its name]"""

    def __init__(self, data=None, more=False):
        self.names, self.players = {}, set()
        self.units, self.adv, self.ours, self.reading = {}, False, False, 0
        self.tables = {t: {} for t in TABLES}
        self.stats = clog_stats.Stats(data or {}, lambda *a: add(self.tables, *a), more)

    def begin(self):
        """another log (or another piece of one): what went on before isn't known"""
        self.reading += 1
        self.adv = self.ours = False
        self.stats.reset()

    def unit(self, g, fl):
        u = self.units.get(g)
        if u is None:
            c = creature(g)
            if c is None:
                return None
            u = self.units[g] = [c[0], c[1], wild(fl), False, None, set(), self.reading, g[0] == "V", False]
        return u

    def fact(self, u, k):
        if k not in u[5]:
            u[5].add(k)
            add(self.tables, "cstat" if k[0] in "apdbo" else "cfact", u[1], k[0], k[1:], 1)

    def name(self, rest, f, src, dst):
        # the two quoted names of a line: who did it, to whom
        m = None
        for i, g, u in ((1, f[0], src), (2, f[4], dst)):
            if g.startswith("Player-") and g not in self.players or u is not None and u[2] and not u[3] and not u[8]:
                m = m or TWO.match(rest)
                n = m[i][1:-1] if m and m[i] else ""          # (nil without quotes: nobody, or not known: the next line then)
                if not n:
                    continue
                if u is None:
                    self.players.add(g)
                    self.players.add(n.split("-", 1)[0].lower())
                else:
                    u[8] = True                       # (looked at once a creature)
                    self.names.setdefault(u[1], {}).setdefault(n, []).append(u)

    def line(self, ln):
        head, _, body = ln.partition("  ")
        ev, _, rest = body.partition(",")
        if ev == "COMBAT_LOG_VERSION":
            f = rest.strip().split(",")
            self.adv = "ADVANCED_LOG_ENABLED" in f and f[f.index("ADVANCED_LOG_ENABLED") + 1:][:1] == ["1"]
            build = (f[f.index("BUILD_VERSION") + 1:] or [""])[0] if "BUILD_VERSION" in f else ""
            self.ours = bool(FOREVER.match(build))     # (only WoW Forever's own logs: 1.60 and later)
            return
        if not self.adv or not self.ours:
            return
        if ev in ("ZONE_CHANGE", "ENCOUNTER_START", "ENCOUNTER_END", "COMBATANT_INFO"):
            self.stats.other(clog_stats.clock(head), ev, QUOTED.sub("", rest.rstrip("\r\n")))
            return
        if ev not in ("UNIT_DIED", "ENVIRONMENTAL_DAMAGE") and (not ev.startswith(FACTS) or "Creature-" not in rest and "Vehicle-" not in rest and "Player-" not in rest):
            return
        rest = rest.rstrip("\r\n")
        f = QUOTED.sub("", rest).split(",")
        if len(f) < 9:
            return
        t = clog_stats.clock(head)
        if ev == "UNIT_DIED":
            self.stats.died(t, f)
            return
        if ev == "ENVIRONMENTAL_DAMAGE":
            self.stats.nature(t, f)
            return
        try:
            sf, df = int(f[2], 16), int(f[6], 16)
        except ValueError:
            return
        src, dst = self.unit(f[0], sf), self.unit(f[4], df)
        self.name(rest, f, src, dst)
        k = 8 if ev.startswith("SWING") else 11       # who did it, to whom (4 each), the spell (3), then the unit's details
        g = f[k] if len(f) > k + 18 else ""
        u = src if g == f[0] else dst if g == f[4] else None
        if u is not None:
            if f[k + 1].strip("0"):                   # somebody's: a pet, a totem, called in the fight
                u[3] = True
            elif u[4] is None and u[2] and not u[3] and not ev.startswith("DAMAGE"):
                try:
                    x, y = round(float(f[k + 14]), 1), round(float(f[k + 15]), 1)
                except ValueError:
                    x = y = 0
                if (x or y) and abs(x) < 17100 and abs(y) < 17100:
                    u[4] = (x, y)
                    add(self.tables, "clog", u[1], u[0], "%g,%g" % (x + 0.0, y + 0.0), 1)
        if ev == "SPELL_ABSORBED":                    # (another layout)
            return
        self.stats.player(t, ev, f, k)
        if u is not None and wild(sf if u is src else df) and (not f[k + 1].strip("0") or f[k + 1].startswith(("Creature-", "Vehicle-"))):
            # (a line without details has level 0)
            if f[k + 18].isdigit() and 1 <= int(f[k + 18]) <= 99 and f[k + 3].isdigit() and 1 <= int(f[k + 3]) <= 99999999:
                self.fact(u, "h%d:%d:%d" % (u[0], int(f[k + 18]), int(f[k + 3])))
        ws, wd = wild(sf), wild(df)
        if src is not None or dst is not None or u is None:
            self.stats.line(t, ev, f, k, src, dst, ws, wd, u if u is not None and (not f[k + 1].strip("0") or f[k + 1].startswith(("Creature-", "Vehicle-"))) else None,
                            sf, df, lambda x: x[6] == self.reading, self.fact)
        spell = "0" if k == 8 else f[8] if SPELL.fullmatch(f[8]) else None
        if spell is None:
            return
        if src is not None and wild(sf) and k == 11:
            if ev in CASTS:
                self.fact(src, "c" + spell)
            elif ev == "SPELL_SUMMON" and dst is not None:
                self.fact(src, "s%s:%d" % (spell, dst[1]))
        if dst is not None and wild(df):
            if sf & BY_PLAYER:
                if ev.endswith("_MISSED"):
                    if len(f) > (k if k == 8 else 11) and f[k] == "IMMUNE":
                        self.fact(dst, "i" + spell)
                elif ev.endswith("_DAMAGE") or ev in ("DAMAGE_SHIELD", "SPELL_AURA_APPLIED"):
                    self.fact(dst, "l" + spell)
            if sf & BY_PLAYER and ev == "SPELL_INTERRUPT" and len(f) > 11 and SPELL.fullmatch(f[11]):
                self.fact(dst, "k" + f[11])


def read(lines, data=None):
    r = Reader(data)
    r.begin()
    for ln in lines:
        r.line(ln)
    return r


def tables(r):
    out = json.loads(json.dumps(r.tables))
    out["npc"] = {}
    for npc, names in r.names.items():
        names = [n for n, us in names.items() if any(not u[3] for u in us)]       # (somebody's after all: a pet's name)
        if len(names) == 1 and len(names[0]) <= 60 and not NOT_A_NAME.search(names[0]) and not r.players & set(re.split(r"[^\w]+", names[0].lower())):
            out["npc"][str(npc)] = [names[0]]
    cfact = out["cfact"]
    for npc in list(cfact):                          # hits only matter where the creature was immune to the same spell once
        e = cfact[npc]
        e["l"] = {k: n for k, n in (e.get("l") or {}).items() if k in (e.get("i") or {})}
        cfact[npc] = {k: v for k, v in e.items() if v}
        if not cfact[npc]:
            del cfact[npc]
    return out


def when(p):
    """sorts logs by the date and time in their name (WoWCombatLog-MMDDYY_HHMMSS.txt), others after them by name"""
    m = re.search(r"(\d\d)(\d\d)(\d\d)_(\d{6})", os.path.basename(p))
    return (0, m[3] + m[1] + m[2] + m[4], os.path.basename(p)) if m else (1, "", os.path.basename(p))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--out", required=True)
    ap.add_argument("--all", action="store_true", help="everything these logs say, in place of what the file held")
    a = ap.parse_args()
    files = []
    for p in a.logs:
        files += sorted(glob.glob(os.path.join(p, "**", "*WoWCombatLog*.txt"), recursive=True)) if os.path.isdir(p) else [p]
    data = {}
    if os.path.exists(LOGDATA):
        with open(LOGDATA, encoding="utf-8") as f:
            data = json.load(f)
    r, heads = Reader(data), set()
    for p in sorted(files, key=when):                # (the oldest first: a creature's first place is in there)
        with open(p, "rb") as f:
            head = hashlib.sha1(f.read(2048)).digest()
        if head in heads:                            # (a log and its archived copy)
            continue
        heads.add(head)
        r.begin()
        with open(p, encoding="utf-8", errors="replace", newline="\n") as f:
            for ln in f:
                r.line(ln)
    new = tables(r)
    # recorded/ holds places and facts only: what adds up (cstat ...) comes from the app alone, or his logs would count twice
    old = new if a.all else {}
    if not a.all and os.path.exists(a.out):
        with open(a.out, encoding="utf-8") as f:
            old = json.load(f)
    for t in () if a.all else ("clog", "cfact"):
        for npc, groups in new[t].items():
            for m, rows in groups.items():
                e = old.setdefault(t, {}).setdefault(npc, {}).setdefault(m, {})
                for k, n in rows.items():
                    e[k] = max(e.get(k, 0), n)        # (the same log read twice adds nothing)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(old, f, separators=(",", ":"), ensure_ascii=False, sort_keys=True)
    print("combat logs: %d files, %d creatures with a place, %d kinds; facts about %d kinds: %s" % (
        len(heads), sum(1 for u in r.units.values() if u[4]), len(new["clog"]), len(new["cfact"]),
        ", ".join("%s %d" % (k, sum(len(e.get(k) or {}) for e in new["cfact"].values())) for k in KINDS)))


if __name__ == "__main__":
    sys.exit(main())
