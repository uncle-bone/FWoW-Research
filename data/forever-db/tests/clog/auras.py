#!/usr/bin/env python3
"""Checks tools/logdata.py's "quiet" auras on real combat logs: did one ever move a creature's armor or attack power?

  python tests/clog/auras.py <log> ...

Every aura that comes on a creature or goes, with the armor and attack power the log states last before it and first after it, 0.4 s on;
only where no other aura could have done it. Prints what moved although it is called quiet, and auras called loud that never moved."""
import json, os, re, sys
from collections import Counter, defaultdict

QUOTED = re.compile(r'"([^"]*)"')
GOES = ("SPELL_AURA_REMOVED", "SPELL_AURA_REMOVED_DOSE")


def seconds(head):
    m = re.match(r"\S+ (\d+):(\d+):(\d+\.\d+)", head)
    return int(m[1]) * 3600 + int(m[2]) * 60 + float(m[3])


def moves(lines, seen, names):
    last = {}
    for ln in lines:
        head, _, body = ln.partition("  ")
        ev = body.split(",", 1)[0]
        if not ev.startswith(("SPELL", "SWING", "RANGE")) or "Creature-" not in body and "Vehicle-" not in body:
            continue
        f = QUOTED.sub("", body.rstrip()).split(",")[1:]
        if len(f) < 9:
            continue
        t = seconds(head)
        if ev.startswith("SPELL_AURA_") and f[4].startswith(("Creature-", "Vehicle-")) and len(f) > 11 and ev != "SPELL_AURA_REFRESH":
            last.setdefault(f[4], [None, 0, []])[2].append((f[8], -1 if ev in GOES else 1, t))
            names.setdefault(f[8], QUOTED.findall(body)[-1])
        k = 8 if ev.startswith("SWING") else 11
        if len(f) > k + 18 and f[k].startswith(("Creature-", "Vehicle-")) and f[k + 18].isdigit() and int(f[k + 18]) and f[k + 3] != "0":
            u = last.setdefault(f[k], [None, 0, []])
            if any(t - e[2] <= 0.4 for e in u[2]):
                continue                                        # (not settled yet)
            now = (int(f[k + 6]), int(f[k + 4]))
            if u[0] and 0 <= t - u[1] < 30:
                kinds = {e[:2] for e in u[2]}
                by = (now[0] - u[0][0], now[1] - u[0][1])
                if len({s for s, _ in kinds}) == 1 and len(kinds) == 1 or by == (0, 0) and len({d for _, d in kinds}) == 1:
                    for s, d in kinds:
                        seen[s][(by[0] * d, by[1] * d)] += 1
            u[0], u[1], u[2] = now, t, []


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    with open(os.path.join(root, "sync-app", "lib", "logdata.json"), encoding="utf-8") as f:
        quiet = {str(s): int(k) for k, l in json.load(f)["quiet"].items() for s in l}
    seen, names = defaultdict(Counter), {}
    for p in sys.argv[1:]:
        with open(p, encoding="utf-8", errors="replace") as f:
            moves(f, seen, names)
    bad = 0
    for s, c in sorted(seen.items(), key=lambda e: -sum(e[1].values())):
        for i, what in ((0, "armor"), (1, "attack power")):
            moved, calm = sum(n for v, n in c.items() if v[i]), sum(n for v, n in c.items() if not v[i])
            if moved and quiet.get(s, 0) >> i & 1:
                bad += 1
                print("MOVED %s: %s %s, %d of %d times: %s" % (what, s, names[s], moved, moved + calm, c.most_common(4)))
            elif not moved and calm >= 100 and not quiet.get(s, 0) >> i & 1:
                print("never moved %s in %d readings, but isn't called quiet: %s %s" % (what, calm, s, names[s]))
    print("%d auras, %d readings: %d called quiet moved something" % (len(seen), sum(sum(c.values()) for c in seen.values()), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
