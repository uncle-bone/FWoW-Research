#!/usr/bin/env python3
"""Writes logdata.json: what the combat log readers (tools/clog_stats.py, sync-app/lib/logstats.js) look up.

  res    spells whose aura text speaks of resistances: once one is on a creature its resistances aren't its own any more
  procs  {"i<item>" / "e<enchant>": [spells it sets off by itself]}: chance on hit, or an aura that triggers a spell

  python tools/logdata.py dist/forever.json logdata.json"""
import json, re, sys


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
    return {"res": res, "procs": {k: sorted(set(v)) for k, v in sorted(procs.items()) if v}}


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        d = data(json.load(f))
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, separators=(",", ":"), sort_keys=True)
        f.write("\n")
    print("log data: %d resistance spells, %d items and enchants that set something off" % (len(d["res"]), len(d["procs"])))


if __name__ == "__main__":
    main()
