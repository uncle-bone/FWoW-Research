"""What else a combat log proves about creatures, procs and deaths (2026-12-29). Used by tools/import_clog.py;
sync-app/lib/logstats.js has the same rules (tests/clog: one log, one answer).

  cstat  {"<npc>": {kind: {...}}}
         a {"level:armor": n}, p {"level:attack power": n}     creatures that showed it while nothing on them changed it ("own", below)
         m {"level:attack power": {n, s sum, lo, hi}}          melee hits before armor, its own, no crits
         w {"seconds": n}                                      time between two melee swings, its own, no cast in between
         o {"1": n}                                            it has a second weapon (then w mixes two hands)
         r {"school": {h hits, r resisted, a whole damage, f resisted in full}}   players' spells; not while something changes its resistances
         v {outcome: n}, u {outcome: n}                        players' melee swings at it / its at players:
                                                               h hit, c crit, g glancing, x crushing, m miss, d dodge, p parry, b blocked (part or all), a absorbed
         t {"spell:seconds": n}                                time between two uses of a spell by one creature
         d {"spell": n}, b {"spell": n}                        debuffs it put on players, buffs it put on itself
         k {"level": n}                                        players it killed (its own level)
  cdead  {"<map>": {"x,y": n}}                                 where players died (10 yd squares); who and when isn't kept
  cproc  {"i<item>" / "e<enchant>": {f boss fights of somebody wearing it, s seconds, h melee swings that hit, "p<spell>": procs}}

"own" (2026-12-30; before that only creatures without any aura counted, so hardly a boss did): first seen in this very reading, so every
aura on it is known, and each one that is on it leaves the number alone. logdata.json "quiet" says which auras do (tools/logdata.py: by
the game's own text, checked on logs); one it doesn't know never does. When the last one that doesn't is gone, a second later the number
is its own again. An aura that shows up without having come on (refreshed, gone, at work) = the story isn't known: never again.
more = only what the old rule left out, for logs that were read by it. A hit's own "resisted" number can be below
zero (it took more): counted as it is."""
import re

WHOLE = re.compile(r"\d{1,8}")
SIGNED = re.compile(r"-?\d{1,8}")
SPELL = re.compile(r"[1-9]\d{0,7}")
COORD = re.compile(r"-?\d+(\.\d+)?")
GEAR = re.compile(r"\((\d+),\d+,\((\d*)(?:,(\d*))?(?:,(\d*))?\),")
CLOCK = re.compile(r"\S+ (\d\d?):(\d\d):(\d\d)\.(\d{3})")
SCHOOLS = {"1", "2", "4", "8", "16", "32", "64"}
MISSES = {"MISS": "m", "DODGE": "d", "PARRY": "p", "BLOCK": "b", "ABSORB": "a"}
AURAS = ("SPELL_AURA_APPLIED", "SPELL_AURA_REFRESH", "SPELL_AURA_APPLIED_DOSE", "SPELL_AURA_REMOVED", "SPELL_AURA_REMOVED_DOSE", "SPELL_AURA_BROKEN", "SPELL_AURA_BROKEN_SPELL",
         "SPELL_PERIODIC_DAMAGE", "SPELL_PERIODIC_HEAL")          # an aura comes, goes or works: there is (or was) one
PROCS = ("SPELL_DAMAGE", "SPELL_AURA_APPLIED", "SPELL_AURA_REFRESH", "SPELL_HEAL", "SPELL_ENERGIZE", "SPELL_EXTRA_ATTACKS")
SWING_MAX, CAST_MAX, HIT_AGO, FIGHT_MIN, SETTLED = 60, 120, 10, 10, 1000      # tenths of a second, seconds, seconds, seconds
BY_PLAYER = 0x100
ARMOR, POWER, DAMAGE, SWING, RESIST = 1, 2, 4, 8, 16           # what an aura can change (the first four as in logdata.json)
DAY = 86400000


def clock(t):
    """'12/27/2026 07:18:20.861-5' -> seconds of the day in thousandths, or None"""
    m = CLOCK.match(t)
    return None if not m else ((int(m[1]) * 60 + int(m[2])) * 60 + int(m[3])) * 1000 + int(m[4])


class Stats:
    """found(table, key1, key2, key3, value): value 1, or a table of numbers to add up (lo / hi: the least / the most)"""

    def __init__(self, data, found, more=False):
        self.res = {str(s) for s in data.get("res") or ()}
        self.procs = data.get("procs") or {}
        self.quiet = {str(s): int(k) for k, l in (data.get("quiet") or {}).items() for s in l}
        self.found, self.more = found, more
        self.reset()

    def reset(self):
        self.st, self.pl, self.map, self.fight = {}, {}, None, None

    # what this reading knows of a creature: bare / res = the old rule's; on = its auras {spell: whose}, loud = for each number the
    # auras that change it now, since = when the last one went, never = numbers whose story isn't known; last swing, last use of each spell
    def of(self, u, fresh):
        s = self.st.get(id(u))
        if s is None:
            s = self.st[id(u)] = {"bare": fresh, "res": fresh, "on": {}, "loud": {}, "since": {}, "never": 0 if fresh else 31, "sw": None, "c": {}, "u": u}
        return s

    def left(self, u, old=True):
        """to be counted? more = only what the old rule left out: that, and creatures the game calls vehicles, which it didn't see at all"""
        return not self.more or not old or u[7]

    def num(self, u, kind, key, v=1, old=True):
        if self.left(u, old):
            self.found("cstat", u[1], kind, key, v)

    def changes(self, spell):
        """what this aura may change"""
        return (15 & ~self.quiet.get(spell, 0)) | (RESIST if spell in self.res else 0)

    def aura(self, x, t, ev, spell, who):
        """an aura came on this creature, went, or did something"""
        by, on = self.changes(spell), x["on"].get(spell)
        if by & SWING:
            x["sw"] = None                              # (also one that comes and goes between two swings)
        if ev == "SPELL_AURA_APPLIED":
            x["on"].setdefault(spell, set()).add(who)
            for b in (1, 2, 4, 8, 16):
                if by & b:
                    x["loud"].setdefault(b, set()).add((spell, who))
        elif ev == "SPELL_AURA_REMOVED":
            if on and who in on:
                on.discard(who)
                if not on:
                    del x["on"][spell]
                for b in (1, 2, 4, 8, 16):
                    l = x["loud"].get(b)
                    if l and (spell, who) in l:
                        l.discard((spell, who))
                        if not l:
                            x["since"][b] = t
                            x["never"] |= b if t is None else 0
            elif not on:
                x["never"] |= 15 | by
        elif ev in ("SPELL_PERIODIC_DAMAGE", "SPELL_PERIODIC_HEAL"):
            if not on:
                x["never"] |= by                        # (fire on the ground isn't an aura: one that changes nothing says nothing)
        elif not on:
            x["never"] |= 15 | by

    def own(self, x, bits, t):
        """are these numbers of the creature its own now?"""
        if x["never"] & bits:
            return False
        for b in (1, 2, 4, 8, 16):
            if bits & b:
                if x["loud"].get(b):
                    return False
                since = x["since"].get(b)
                if since is not None and (t is None or (t - since) % DAY < SETTLED):
                    return False
        return True

    # lines that aren't about a creature
    def other(self, t, ev, rest):
        if ev == "ZONE_CHANGE":
            m = rest.split(",", 1)[0]
            self.map = m if WHOLE.fullmatch(m) else None
            self.pl.clear()
        elif ev == "ENCOUNTER_START":
            self.fight = {"at": t, "who": {}}
        elif ev == "ENCOUNTER_END":
            self.end(t)
        elif ev == "COMBATANT_INFO" and self.fight is not None:
            g = rest.split(",", 1)[0]
            worn = {}
            for m in GEAR.finditer(rest):
                for k in ["i" + m[1]] + ["e" + e for e in m.groups()[1:] if e and e != "0"]:
                    if self.procs.get(k):
                        worn[k] = None if k in worn else self.procs[k]           # (worn twice: nobody knows which one)
            by = {}
            for k, spells in worn.items():
                for x in self.procs[k]:
                    by[str(x)] = None if str(x) in by or spells is None else k   # (two things that set off the same)
            self.fight["who"][g] = {"worn": [k for k, spells in worn.items() if spells], "by": by, "hits": 0, "n": {}, "last": {}}

    def end(self, t):
        f, self.fight = self.fight, None
        if f is None or t is None or f["at"] is None:
            return
        sec = (t - f["at"]) % 86400000 // 1000
        if not FIGHT_MIN <= sec <= 3600:
            return
        for w in f["who"].values():
            for k in w["worn"]:
                mine = [x for x, o in w["by"].items() if o == k]
                if mine and not self.more:
                    self.found("cproc", k, None, None, dict([("f", 1), ("s", sec), ("h", w["hits"])] + [("p" + x, w["n"].get(x, 0)) for x in mine]))

    def died(self, t, f):
        """UNIT_DIED of a player: where he stood last, and what hit him last"""
        if len(f) < 9 or not f[4].startswith("Player-") or f[8] != "0":          # (1 = only looks dead: Feign Death)
            return
        p = self.pl.pop(f[4], None)
        if not p or t is None or p.get("t") is None or not 0 <= t - p["t"] <= HIT_AGO * 1000:
            return
        u = p.get("hit") if p.get("hat") is not None and 0 <= t - p["hat"] <= HIT_AGO * 1000 else None
        if u == "player":
            return
        m = str(u[0]) if u else self.map
        if m is not None and not self.more:
            self.found("cdead", m, None, "%d,%d" % (p["x"], p["y"]), 1)          # (a creature's map is the log's own)
        if u and p.get("lv"):
            self.num(u, "k", p["lv"])

    # a fall, fire, water: whoever hit him before didn't kill him
    def nature(self, t, f):
        if f[4].startswith("Player-"):
            self.player(t, "ENVIRONMENTAL_DAMAGE", f, 8)
            p = self.pl.setdefault(f[4], {})
            p["hat"], p["hit"], p["lv"] = t, None, None

    # a line of a player or a creature: f fields, k where the unit's details begin, src / dst creatures (or None), ws / wd wild,
    # u whose details they are, sf / df flags, fresh(unit) first seen in this reading, fact(unit, key) once per creature
    def line(self, t, ev, f, k, src, dst, ws, wd, u, sf, df, fresh, fact):
        swing = k == 8
        spell = None if swing else f[8]
        s = self.of(src, fresh(src)) if src is not None and ws else None
        d = self.of(dst, fresh(dst)) if dst is not None and wd else None
        details = u is not None and re.fullmatch(r"\d{1,3}", f[k + 18]) and 1 <= int(f[k + 18]) <= 99 and all(WHOLE.fullmatch(f[k + i]) for i in (3, 4, 6))
        lv = str(int(f[k + 18])) if details else None
        # an aura counts before anything else of its line does
        if dst is not None and ev in AURAS:
            x = d or self.of(dst, False)
            self.aura(x, t, ev, spell, f[0])
            x["bare"] = False
            if spell in self.res:
                x["res"] = False
        if details:
            x = s if u is src else d
            if x and int(f[k + 3]) > 0:
                for b, key in ((ARMOR, "a%s:%d" % (lv, int(f[k + 6]))), (POWER, "p%s:%d" % (lv, int(f[k + 4])))):
                    if x["bare"] and not self.left(u):
                        u[5].add(key)                  # (the old rule had it)
                    elif self.own(x, b, t):
                        fact(u, key)
        dmg = f[k + 19:k + 29] if ev in ("SWING_DAMAGE", "SPELL_DAMAGE") and len(f) >= k + 29 else None
        if dmg and not (SIGNED.fullmatch(dmg[0]) and SIGNED.fullmatch(dmg[1]) and SIGNED.fullmatch(dmg[4]) and SIGNED.fullmatch(dmg[5]) and SIGNED.fullmatch(dmg[6])):
            dmg = None
        missed = f[8] if ev == "SWING_MISSED" and len(f) > 8 else None
        # its swings
        if s is not None and swing and (dmg or missed) and f[4].startswith("Player-"):
            c = MISSES.get(missed) if missed else self.outcome(dmg)
            if c:
                self.num(src, "u", c)
            if missed and f[9:10] == ["1"] and self.left(src):
                fact(src, "o1")
            if dmg and self.own(s, POWER | DAMAGE, t) and u is src and lv and dmg[7] == "nil" and dmg[8] == "nil" and dmg[9] == "nil" and int(dmg[1]) > 0:
                r = int(dmg[1])
                self.num(src, "m", "%s:%d" % (lv, int(f[k + 4])), {"n": 1, "s": r, "lo": r, "hi": r}, s["bare"])
        if s is not None and swing and (dmg or missed):
            mine = self.own(s, SWING, t)
            if mine and s["sw"] is not None and t is not None:
                g = (t - s["sw"] + 50) // 100
                if 3 <= g <= SWING_MAX:
                    self.num(src, "w", "%d.%d" % (g // 10, g % 10), old=s["bare"])
            s["sw"] = t if mine else None                 # (both swings have to be its own)
        if s is not None and not swing:
            if ev in ("SPELL_CAST_START", "SPELL_CAST_SUCCESS"):
                s["sw"] = None
            if ev == "SPELL_CAST_SUCCESS" and SPELL.fullmatch(spell):
                was = s["c"].get(spell)
                if was is not None and t is not None:
                    g = (t - was + 500) // 1000
                    if 1 <= g <= CAST_MAX:
                        self.num(src, "t", "%s:%d" % (spell, g))
                s["c"][spell] = t
            if ev == "SPELL_AURA_APPLIED" and SPELL.fullmatch(spell) and len(f) > 11 and self.left(src):
                if f[11] == "DEBUFF" and f[4].startswith("Player-"):
                    fact(src, "d" + spell)
                elif f[11] == "BUFF" and dst is src:
                    fact(src, "b" + spell)
        # players at it
        if d is not None and sf & BY_PLAYER and f[0].startswith("Player-"):
            if swing and (dmg or missed):
                c = MISSES.get(missed) if missed else self.outcome(dmg)
                if c:
                    self.num(dst, "v", c)
            elif not swing and dmg and self.own(d, RESIST, t) and dmg[3] in SCHOOLS and dmg[3] != "1":
                a, r = int(dmg[0]), int(dmg[4])
                if a + r > 0 and int(dmg[6]) == 0:                # (what a shield took isn't resisted and isn't in the number)
                    self.num(dst, "r", dmg[3], {"h": 1, "r": r, "a": a + r, "f": 0}, d["res"])
            elif ev == "SPELL_MISSED" and self.own(d, RESIST, t) and len(f) > 11 and f[11] == "RESIST" and re.fullmatch(r"0x[0-9a-f]+", f[10]) and str(int(f[10], 16)) in SCHOOLS and f[10] != "0x1":
                self.num(dst, "r", str(int(f[10], 16)), {"h": 0, "r": 0, "a": 0, "f": 1}, d["res"])
        # who hit a player last, and where he is
        if f[4].startswith("Player-") and ev.endswith("_DAMAGE"):
            p = self.pl.setdefault(f[4], {})
            was = p.get("hit")
            p["hat"], p["hit"] = t, "player" if sf & BY_PLAYER else src if s is not None else None
            p["lv"] = lv if u is not None and u is src and lv else p.get("lv") if src is not None and was is src else None

    def outcome(self, dmg):
        return "x" if dmg[9] != "nil" else "c" if dmg[7] != "nil" else "g" if dmg[8] != "nil" else "b" if int(dmg[5]) > 0 else "h"

    # any line with a player's details, or one of his hits: his place, his procs
    def player(self, t, ev, f, k):
        if len(f) > k + 18 and f[k].startswith("Player-") and f[k] in (f[0], f[4]):
            ok = COORD.fullmatch(f[k + 14]) and COORD.fullmatch(f[k + 15])
            x, y = (float(f[k + 14]), float(f[k + 15])) if ok else (0, 0)
            if (x or y) and abs(x) < 17100 and abs(y) < 17100:
                p = self.pl.setdefault(f[k], {})
                p["x"], p["y"], p["t"] = int(x // 10) * 10, int(y // 10) * 10, t
        w = self.fight["who"].get(f[0]) if self.fight else None
        if w:
            if ev == "SWING_DAMAGE":
                w["hits"] += 1
            elif k == 11 and ev in PROCS and w["by"].get(f[8]):
                # (one proc can hit several and give an aura as well: one within a tenth of a second)
                last = w["last"].get(f[8])
                if last is None or t is None or not 0 <= t - last <= 100:
                    w["n"][f[8]] = w["n"].get(f[8], 0) + 1
                w["last"][f[8]] = t
