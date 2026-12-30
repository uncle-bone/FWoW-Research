#!/usr/bin/env python3
"""Writes logdata.json: what the combat log readers (tools/clog_stats.py, sync-app/lib/logstats.js) look up.

  res    spells whose aura text speaks of resistances: once one is on a creature its resistances aren't its own any more
  quiet  {"<sum of 1 armor, 2 attack power, 4 melee damage, 8 time between swings>": [auras that leave those alone]}
  procs  {"i<item>" / "e<enchant>": [spells it sets off by itself]}: chance on hit, or an aura that triggers a spell

  python tools/logdata.py dist/forever.json logdata.json"""
import json, re, sys

# What an aura leaves alone, by the client's own aura text. Checked 2026-12-30 on six logs (240 MB, about 300 aura spells, up to
# 3,000 times each; tests/clog/auras.py): every aura that moved a creature's armor or attack power names it, no other moved either.
# An aura without a text, or one nobody knows, is never quiet. These have none and moved nothing in 100+ readings each:
PROVEN = {355: 3, 6795: 3}                                               # Taunt, Growl
STATS = r"strength|agility|attributes?\b|all stats|statistics|\bform\b|transform|shapeshift|polymorph|\blevel"
ARMOR = re.compile(r"armou?r|" + STATS, re.I)
POWER = re.compile(r"attack power|speed and power|" + STATS, re.I)
AGAINST = re.compile(r"(all )?attackers gain [^.]*attack power against[^.]*|\bspell power\b|(melee )?(attacks|spells)[^.]* (made|used) against you[^.]*|chance to be (critically )?(struck|hit)[^.]*", re.I)   # (the others', not its own)
# what speaks of the damage it deals, anywhere in a sentence
DEALS = re.compile(r"\b(dealt|done|dealing|output|weak\w*|strong\w*|disarm\w*|unarmed|power\w*|empower\w*)\b|damage caused|caused by|frenz|\brage|\bfury|furious|enrag|berserk|bestial|debilitat|other [^.]*effects", re.I)
# a sentence about damage has to say that it takes it: bit by bit, after a while, or more or less of it from now on ...
TAKES = re.compile(r"^[^.]*\bdamage\b[^.]*\b(every|each|after|over|per)\b[^.]*$|^(taking|takes|target takes|suffering)\b[^.]*$|\bdamage taken\b|\bdamage (healed|repaired)\b|^heal(s|ing)\b[^.]*\bdamage\b", re.I)
CHANGE = re.compile(r"increas|reduc|decreas|lower|rais|bonus|additional|\bmore\b|\bless\b|%", re.I)
TAKEN = re.compile(r"\bdamage taken\b|^(taking|takes|target takes|suffering)\b[^.]*|^heal(s|ing)\b[^.]*\bdamage\b", re.I)
# ... healing and the like ...
CALM = re.compile(r"\bbleed|\bheal(s|ed|ing)?\b|\bhealth\b|\bmana\b|\bstealth|armou?r|resistance|chance to hit|stamina|\blore\b|\btaming\b|^marked for", re.I)
# ... or how fast it moves, swings and casts, or that it can't
SWINGS = re.compile(r"attack speed|between attacks|haste|speed|slow|movement|stun|incapacitat|fear|horri|frozen|immobil|root|taunt|sleep|charm|disorient|unable|pacif|silenc|\bcast(s|ing)?\b|"
                    r"confus|daze|gouge|invulnerab|immun|dispersed|stone|banish|block|dodge|parry", re.I)


def harmless(p):
    """a sentence that says nothing of how hard the creature hits"""
    if DEALS.search(p):
        return False
    if re.search(r"\bdamage\b", p, re.I):
        return TAKES.search(p) is not None and not (CHANGE.search(p) and re.search(r"\bdamage\b", TAKEN.sub("", p), re.I))
    return CALM.search(p) is not None or SWINGS.search(p) is not None


def quiet(text):
    """-> the sum of what this aura leaves alone, by its text"""
    t = " ".join((text or "").split())
    if not t:
        return 0
    n = 0 if ARMOR.search(t) else 1
    own = AGAINST.sub("", t)
    if not POWER.search(own):
        n |= 2
        # (a list of what is known to be harmless: a sentence that fits none may say anything)
        parts = [p.strip() for p in re.split(r"\.(?!\d)", own) if p.strip()]
        if all(harmless(p) for p in parts):
            n |= 4
            if not any(SWINGS.search(p) for p in parts):
                n |= 8
    return n


def data(db):
    spell, seff = db.get("spell") or {}, db.get("seff") or {}
    look = lambda t, k: t.get(k) if k in t else t.get(str(k)) or t.get(int(k) if str(k).isdigit() else k)
    res = sorted(int(s) for s, v in spell.items() if isinstance(v, dict) and re.search(r"resist", v.get("ad") or "", re.I))
    # an aura of the kind "sets off a spell" (42)
    sets_off = lambda s: [x[3] for x in look(seff, s) or [] if len(x) > 3 and x[1] == 6 and x[2] == 42 and x[3]]
    procs = {}
    for i, rows in (db.get("ieff") or {}).items():
        for e in rows:
            procs.setdefault("i%s" % i, []).extend([e[0]] if e[1] == 2 else sets_off(e[0]) if e[1] == 1 else [])
    for i, e in (db.get("ench") or {}).items():
        for kind, s in e[1:]:
            procs.setdefault("e%s" % i, []).extend([s] if kind == 1 else sets_off(s) if kind == 3 else [])
    calm = {}
    for s, v in spell.items():
        n = PROVEN.get(int(s)) or (quiet(v.get("ad")) if isinstance(v, dict) and v.get("dur") else 0)
        if n:
            calm.setdefault(str(n), []).append(int(s))
    return {"res": res, "quiet": {k: sorted(v) for k, v in sorted(calm.items())}, "procs": {k: sorted(set(v)) for k, v in sorted(procs.items()) if v}}


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        d = data(json.load(f))
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, separators=(",", ":"), sort_keys=True)
        f.write("\n")
    print("log data: %d resistance spells, %d quiet auras, %d items and enchants that set something off" % (len(d["res"]), sum(map(len, d["quiet"].values())), len(d["procs"])))


if __name__ == "__main__":
    main()
