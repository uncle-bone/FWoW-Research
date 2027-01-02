"""Nothing smaller than what we had goes out because a source was empty, renamed or not reachable (audit 2026-12-26).

  python tools/guard.py import <new src.json> <last good src.json>    one source's import, table by table
  python tools/guard.py build  <forever.json> <manifest.json>         the finished database against the published one

Exit 1 = a table with at least SMALL entries lost more than its share. ALLOW_SHRINK=1 (the build's "force" box) lets it pass.
"""
import json, os, sys

SMALL = 50
CORE, KEEP_CORE, KEEP = ("npc", "item", "quest", "drop"), 0.9, 0.7
# what is still missing / recent things: these are meant to go down
# (qclass: a hint for quests whose class nobody knows; R-29 made 186 of 191 known, each as hinted)
MOVING = {"gaps", "todo", "qclass", "qmiss", "qnoclient", "npcgone", "seenr", "seenq", "ahsales", "ahprice", "ahhouse", "ahday", "ahmid", "resp"}


def count(v):
    return len(v) if isinstance(v, (dict, list)) else 0


def sizes(path):
    """entries per table; a source that is one table of tables (iflight, spf) is counted one level down too"""
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
    out = {}
    for k, v in (d if isinstance(d, dict) else {}).items():
        out[k] = count(v)
        if isinstance(v, dict) and len(v) < SMALL:
            out.update({"%s.%s" % (k, k2): count(v2) for k2, v2 in v.items() if isinstance(v2, (dict, list))})
    return out


def shrunk(new, old, share=lambda t: KEEP):
    return ["%s fell from %d to %d" % (t, n, new.get(t, 0)) for t, n in sorted(old.items())
            if isinstance(n, int) and n >= SMALL and new.get(t, 0) < share(t) * n]


def main():
    what, new, old = sys.argv[1:4]
    if what == "import":
        a = sizes(new)
        bad = shrunk(a, sizes(old), lambda t: KEEP_CORE) if os.path.exists(old) else [] if max(a.values(), default=0) >= 5 else ["nothing in it"]
    else:
        with open(new, encoding="utf-8") as f:
            a = json.load(f)["meta"]["counts"]
        with open(old, encoding="utf-8") as f:
            b = json.load(f).get("counts") or {}
        bad = shrunk(a, {t: n for t, n in b.items() if t not in MOVING}, lambda t: KEEP_CORE if t in CORE else KEEP)
        bad += ["%s is empty" % t for t in ("ahprice", "resp", "seenr") if b.get(t) and not a.get(t)]
    if bad and os.environ.get("ALLOW_SHRINK") == "1":
        print("::warning::%s: %s - let through (force)" % (new, "; ".join(bad)))
        bad = []
    if bad:
        print("::error::%s: %s" % (os.path.basename(new), "; ".join(bad[:12])))
        sys.exit(1)


if __name__ == "__main__":
    main()
