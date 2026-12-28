#!/usr/bin/env python3
"""Writes ForeverDB_Collector/LockData.lua, the small part of the database Lockpicking.lua shows on a lock's tooltip (the
collector is always loaded, the database is not).

  python tools/lockdata.py dist/forever.json ForeverDB_Collector/LockData.lua"""
import json, sys


def data(db):
    g = lambda t: {str(k): v for k, v in (db.get(t) or {}).items()}
    need = {int(k): v for k, v in (g("lockpickingByLock") or g("lockpick")).items() if isinstance(v, int) and 0 < v <= 300}
    obj = {int(o): l for o, l in (g("chestLock") or g("golock")).items() if l in need}
    item = {int(i): v[6] for i, v in g("iinfo").items() if isinstance(v, list) and len(v) > 6 and v[6] in need}
    names, bad = {}, set()
    locks = g("chestLock") or g("golock")
    for o, row in g("obj").items():
        n = row[0] if isinstance(row, list) and row else None
        if isinstance(n, str) and n:
            l = locks.get(o)
            if l not in need or names.setdefault(n, l) != l:
                bad.add(n)                              # (another object of that name has another lock, or none)
    up = {int(l): {int(s): e[:2] for s, e in rows.items()} for l, rows in g("lockup").items()}
    return {"need": need, "obj": obj, "item": item, "name": {n: l for n, l in names.items() if n not in bad}, "up": up}


def lua(v):
    if isinstance(v, dict):
        return "{" + ",".join("[%s]=%s" % (json.dumps(k, ensure_ascii=False) if isinstance(k, str) else k, lua(e)) for k, e in sorted(v.items())) + "}"
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(lua(e) for e in v) + "}"
    return json.dumps(v)


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        d = data(json.load(f))
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as f:
        f.write("-- written by tools/lockdata.py: which lock an object or item has, the Lockpicking it needs, and what picks came to\n"
                "-- up[lock][skill] = { picks, how many gave a point }\nForeverDB_LockData = {\n")
        for k in ("need", "obj", "item", "name", "up"):
            f.write("%s=%s,\n" % (k, lua(d[k])))
        f.write("}\n")
    print("lock data: %d objects, %d items, %d names; picks with %d locks" % (len(d["obj"]), len(d["item"]), len(d["name"]), len(d["up"])))


if __name__ == "__main__":
    main()
