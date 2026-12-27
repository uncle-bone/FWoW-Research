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

Places leave out whatever a player controls and whatever somebody brought along or called (the log names an owner); facts leave
out what a player controls, at that moment. Nothing about players is read into the result: no names, no GUIDs, no times.

  python tools/import_clog.py <log or folder> ... --out recorded/dbc-ownerlogs-clog.DBCollectorData.json

Read all logs in one go (the same folder again is fine): "times" is the most one reading found, so at least that often."""
import argparse, glob, json, os, re, sys

QUOTED = re.compile(r'"[^"]*"')
NPC, BY_NPC, BY_PLAYER = 0x800, 0x200, 0x100          # unit flags: an NPC, controlled by the game, controlled by a player
CASTS = ("SPELL_CAST_START", "SPELL_CAST_SUCCESS")
FACTS = ("SWING", "SPELL", "RANGE", "DAMAGE_SHIELD")
FOREVER = re.compile(r"1\.[6-9]\d\.")
SPELL = re.compile(r"[1-9]\d{0,7}")
KINDS = "hcilks"


def wild(fl):
    return bool(fl & NPC and fl & BY_NPC and not fl & BY_PLAYER)


def creature(g):
    """a creature's GUID -> (map, npc) or None"""
    p = g.split("-")
    if len(p) == 7 and p[0] == "Creature" and p[3].isdigit() and p[5].isdigit() and len(p[3]) < 6 and 0 < len(p[5]) < 8 and int(p[5]):
        return int(p[3]), int(p[5])
    return None


class Reader:
    """units[GUID] = [map, npc, first flags are a wild creature's, somebody's, (x, y) or None, {facts}]"""

    def __init__(self):
        self.units, self.adv, self.ours = {}, False, False

    def unit(self, g, fl):
        u = self.units.get(g)
        if u is None:
            c = creature(g)
            if c is None:
                return None
            u = self.units[g] = [c[0], c[1], wild(fl), False, None, set()]
        return u

    def line(self, ln):
        _, _, body = ln.partition("  ")
        ev, _, rest = body.partition(",")
        if ev == "COMBAT_LOG_VERSION":
            f = rest.strip().split(",")
            self.adv = "ADVANCED_LOG_ENABLED" in f and f[f.index("ADVANCED_LOG_ENABLED") + 1:][:1] == ["1"]
            build = (f[f.index("BUILD_VERSION") + 1:] or [""])[0] if "BUILD_VERSION" in f else ""
            self.ours = bool(FOREVER.match(build))     # (only WoW Forever's own logs: 1.60 and later)
            return
        if not self.adv or not self.ours or "Creature-" not in rest or not ev.startswith(FACTS):
            return
        f = QUOTED.sub("", rest.rstrip("\r\n")).split(",")
        if len(f) < 9:
            return
        try:
            sf, df = int(f[2], 16), int(f[6], 16)
        except ValueError:
            return
        src, dst = self.unit(f[0], sf), self.unit(f[4], df)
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
        if ev == "SPELL_ABSORBED":                    # (another layout)
            return
        if u is not None and wild(sf if u is src else df) and (not f[k + 1].strip("0") or f[k + 1].startswith("Creature-")):
            # (a line without details has level 0)
            if f[k + 18].isdigit() and 1 <= int(f[k + 18]) <= 99 and f[k + 3].isdigit() and 1 <= int(f[k + 3]) <= 99999999:
                u[5].add("h%d:%d:%d" % (u[0], int(f[k + 18]), int(f[k + 3])))
        spell = "0" if k == 8 else f[8] if SPELL.fullmatch(f[8]) else None
        if spell is None:
            return
        if src is not None and wild(sf) and k == 11:
            if ev in CASTS:
                src[5].add("c" + spell)
            elif ev == "SPELL_SUMMON" and dst is not None:
                src[5].add("s%s:%d" % (spell, dst[1]))
        if dst is not None and wild(df):
            if sf & BY_PLAYER:
                if ev.endswith("_MISSED"):
                    if len(f) > (k if k == 8 else 11) and f[k] == "IMMUNE":
                        dst[5].add("i" + spell)
                elif ev.endswith("_DAMAGE") or ev in ("DAMAGE_SHIELD", "SPELL_AURA_APPLIED"):
                    dst[5].add("l" + spell)
            if sf & BY_PLAYER and ev == "SPELL_INTERRUPT" and len(f) > 11 and SPELL.fullmatch(f[11]):
                dst[5].add("k" + f[11])


def read(lines):
    r = Reader()
    for ln in lines:
        r.line(ln)
    return r.units


def tables(units):
    clog, cfact = {}, {}
    for m, npc, _, _, p, facts in units.values():
        if p:
            e = clog.setdefault(str(npc), {}).setdefault(str(m), {})
            k = "%g,%g" % (p[0] + 0.0, p[1] + 0.0)
            e[k] = e.get(k, 0) + 1
        for f in facts:
            e = cfact.setdefault(str(npc), {}).setdefault(f[0], {})
            e[f[1:]] = e.get(f[1:], 0) + 1
    for npc in list(cfact):                          # hits only matter where the creature was immune to the same spell once
        e = cfact[npc]
        e["l"] = {k: n for k, n in (e.get("l") or {}).items() if k in (e.get("i") or {})}
        cfact[npc] = {k: v for k, v in e.items() if v}
        if not cfact[npc]:
            del cfact[npc]
    return {"clog": clog, "cfact": cfact}


def when(p):
    """sorts logs by the date and time in their name (WoWCombatLog-MMDDYY_HHMMSS.txt), others after them by name"""
    m = re.search(r"(\d\d)(\d\d)(\d\d)_(\d{6})", os.path.basename(p))
    return (0, m[3] + m[1] + m[2] + m[4], os.path.basename(p)) if m else (1, "", os.path.basename(p))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="+")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    files = []
    for p in a.logs:
        files += sorted(glob.glob(os.path.join(p, "**", "*WoWCombatLog*.txt"), recursive=True)) if os.path.isdir(p) else [p]
    seen = {}
    for p in sorted(files, key=when):                # (the oldest first: a creature's first place is in there)
        with open(p, encoding="utf-8", errors="replace", newline="\n") as f:
            for g, u in read(f).items():
                o = seen.setdefault(g, u)              # (a log and its archived copy hold the same creatures)
                if o is not u:
                    o[4] = o[4] or (u[4] if not o[3] else None)
                    o[5] |= u[5]
    new = tables(seen)
    old = {}
    if os.path.exists(a.out):
        with open(a.out, encoding="utf-8") as f:
            old = json.load(f)
    for t, tbl in new.items():
        for npc, groups in tbl.items():
            for m, rows in groups.items():
                e = old.setdefault(t, {}).setdefault(npc, {}).setdefault(m, {})
                for k, n in rows.items():
                    e[k] = max(e.get(k, 0), n)        # (the same log read twice adds nothing)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(old, f, separators=(",", ":"), ensure_ascii=False, sort_keys=True)
    print("combat logs: %d files, %d creatures with a place, %d kinds; facts about %d kinds: %s" % (
        len(files), sum(1 for u in seen.values() if u[4]), len(new["clog"]), len(new["cfact"]),
        ", ".join("%s %d" % (k, sum(len(e.get(k) or {}) for e in new["cfact"].values())) for k in KINDS)))


if __name__ == "__main__":
    sys.exit(main())
