"""What changed since the last release (Ivy #3, 2026-12-26): rows added, removed and changed per table, with examples.

  python tools/changes.py <old forever.json(.gz)> <new forever.json(.gz)> <CHANGES.md> [<short.md>]

CHANGES.md has every table; short.md the lines for the release notes. A release never waits for it: no old file = a note that says so.
"""
import gzip, json, os, sys

# tables that move by themselves with every build (prices, weekly tallies, reports) or repeat another one
QUIET = {"meta", "loc", "src", "ahhouse", "ahprice", "ahsales", "ahday", "ahmid", "seenr", "shipobs", "report"}
WORDS = {"npc": "NPCs", "obj": "objects", "item": "items", "quest": "quests", "qg": "quest givers", "qe": "quest enders", "drop": "creature drops",
         "odrop": "object drops", "idrop": "container drops", "vend": "vendor goods", "vp": "vendor price lists", "spw": "spawns (world)",
         "spm": "spawns (map)", "gold": "coin per corpse", "skin": "skinning", "recipe": "recipes", "trainer": "trainers", "qrw": "quest rewards",
         "seen": "recorded loot", "seenq": "quest item rates", "empty": "empty corpses", "inst": "dungeons", "gnode": "gathering nodes", "rarenpc": "rares",
         "treasure": "treasures", "gaps": "known gaps", "nfac": "sides of NPCs", "iprice": "item prices", "resp": "respawn times"}
NAMED = {"npc": "npc", "obj": "obj", "item": "item", "quest": "quest", "qg": "quest", "qe": "quest", "drop": "item", "odrop": "item", "idrop": "item",
         "vend": "item", "vp": "npc", "gold": "npc", "skin": "item", "trainer": "npc", "qrw": "quest", "rarenpc": "npc", "treasure": "obj", "gnode": "obj",
         "nfac": "npc", "iprice": "item", "rew": "item", "start": "item", "qx": "quest", "qflag": "quest", "qtext": "quest", "iinfo": "item", "empty": "npc",
         "qclass": "quest", "nsvc": "npc"}
EXAMPLES = 5


def load(path):
    with (gzip.open if path.endswith(".gz") else open)(path, "rt", encoding="utf-8") as f:
        return json.load(f)


def name(db, t, k):
    kind, key = NAMED.get(t), str(k)
    if not kind and key[:1] in "coq" and key[1:].isdigit():
        kind, key = {"c": "npc", "o": "obj", "q": "quest"}[key[0]], key[1:]
    row = (db.get(kind) or {}).get(key) if kind else None
    n = row[0] if isinstance(row, list) and row else None
    return "%s (%s)" % (str(n).replace("|", "/"), k) if n else str(k).replace("|", "/")


def compare(old, new):
    """-> [(table, had, has, [added], [removed], [changed])] for every table that differs"""
    out = []
    for t in sorted(set(old) | set(new)):
        a, b = old.get(t), new.get(t)
        if t in QUIET or not isinstance(a if a is not None else b, dict):
            continue
        a, b = a if isinstance(a, dict) else {}, b if isinstance(b, dict) else {}
        add = [k for k in b if k not in a]
        gone = [k for k in a if k not in b]
        diff = [k for k in b if k in a and a[k] != b[k]]
        if add or gone or diff:
            out.append((t, len(a), len(b), add, gone, diff))
    return out


def examples(db, t, keys):
    keys = sorted(keys, key=lambda k: (not str(k).lstrip("-").isdigit(), int(k) if str(k).lstrip("-").isdigit() else 0, str(k)))
    return ", ".join(name(db, t, k) for k in keys[-EXAMPLES:]) + (", ..." if len(keys) > EXAMPLES else "")


def main():
    old_p, new_p, out_p = sys.argv[1:4]
    short_p = sys.argv[4] if len(sys.argv) > 4 else None
    new = load(new_p)
    fixes = ["- %s: %s" % (h[0], h[1]) for _, h in sorted((new.get("hotfix") or {}).items(), key=lambda kv: int(kv[0]))]
    try:
        old = load(old_p)
    except (OSError, EOFError, ValueError) as e:
        lines, short = ["The last release could not be read, so there is nothing to compare with (%s)." % type(e).__name__], []
    else:
        rows = compare(old, new)
        om, nm = old.get("meta") or {}, new.get("meta") or {}
        lines = ["Compared with the release built on %s (data %s)." % (om.get("build", "?"), om.get("hash", "?")), "",
                 "| Table | Rows | Added | Removed | Changed |", "| --- | --- | --- | --- | --- |"]
        lines += ["| `%s`%s | %d | %d | %d | %d |" % (t, " " + WORDS[t] if t in WORDS else "", has, len(add), len(gone), len(diff))
                  for t, had, has, add, gone, diff in rows]
        for t, had, has, add, gone, diff in rows:
            if t not in WORDS or t in ("spw", "spm", "gaps"):
                continue
            lines += ["", "**%s**" % (WORDS[t][0].upper() + WORDS[t][1:]), ""]
            for word, keys, db in (("Added", add, new), ("Removed", gone, old), ("Changed", diff, new)):
                if keys:
                    lines.append("- %s %d: %s" % (word, len(keys), examples(db, t, keys)))
        short = []
        for t in WORDS:
            r = next((r for r in rows if r[0] == t), None)
            if r and t not in ("gaps", "seen", "spw", "spm") and (r[3] or r[4] or r[5]):
                parts = ["%d %s" % (len(k), w) for w, k in (("new", r[3]), ("removed", r[4]), ("changed", r[5])) if k]
                short.append("- %s: %s" % (WORDS[t][0].upper() + WORDS[t][1:], ", ".join(parts)))
        short = short[:20] or ["- No table changed (only prices or this week's tallies)"]
    with open(out_p, "w", encoding="utf-8") as f:
        f.write("\n".join(["# What changed (ForeverDB %s)" % (new.get("meta") or {}).get("build", "?"), ""] + lines
                          + (["", "## Blizzard's hotfixes that change what recordings show", "",
                              "Drop rates and spawn times recorded before these dates can be out of date.", ""] + fixes if fixes else [])) + "\n")
    if short_p:
        with open(short_p, "w", encoding="utf-8") as f:
            f.write("\n".join(["**What changed**", ""] + short + ["", "Everything, with examples: CHANGES.md"] if short else []) + "\n")
    print("changes: %s" % ("; ".join(x[2:] for x in short[:6]) or "nothing to compare with"))


if __name__ == "__main__":
    main()
