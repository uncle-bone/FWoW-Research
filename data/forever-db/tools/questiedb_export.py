"""What players recorded in WoW Forever, on its own, for QuestieDB's maintainers (Ivy #12, 2026-12-26).

  python tools/questiedb_export.py <out.json.gz> <db forever.json> <recorded/> <combed/>

They take recorded traces rather than another database's finished rows (their PR 162), so this has only what was met in the game -
nothing from QuestieDB, a server database or a website - and how many players say so:

  npc[id]     {name, level [lo, hi], rank, players, spots {uiMap: [[x, y], ...]}}         x, y in percent of the map
  object[id]  {name, players, spots}
  quest[id]   {name, level, startedBy [[c<npc> / o<object>, players], ...], finishedBy [...]}
  item[id]    {name, drops [[c<npc> / o<object>, had it, corpses / opens, players], ...], questDrops (only counted while the quest needed it),
               soldBy [[npc, copper, stack, players], ...]}

Our own copies come back to us through QuestieDB: that is no second opinion. The merge takes one Forever source for a field, by
priority, and never counts votes between them; the checkup only counts players' own uploads.
"""
import gzip, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build, comb

FORMAT = "forever-db-recordings/1"


def who_said(path, var):
    """one person = one voice: the sync-app user, the relay's collector, else the recording's account"""
    return comb.sender_of(os.path.basename(str(path)))


def export(recs, db):
    """recs: [(path, var, data)] checked recordings -> the export (names only when they are the database's: another client's language
    stays out)"""
    out = {"npc": {}, "object": {}, "quest": {}, "item": {}}
    said = {}

    def seen(kind, i, *fact):
        said.setdefault((kind, i) + fact, set()).add(me)

    def name_of(t, i, n):
        row = (db.get(t) or {}).get(str(i))
        return n if isinstance(n, str) and isinstance(row, list) and row and row[0] == n else None

    def entry(kind, i):
        return out[kind].setdefault(int(i), {})

    for path, var, r in recs:
        if var == "QuesticusCollect" and "-relay-" in os.path.basename(str(path)):
            continue
        me = who_said(path, var)
        D = build.as_dict
        for i, row in D(r.get("npc")).items():
            row = row if isinstance(row, list) else build.cells(row, 5)
            if not str(i).isdigit():
                continue
            e = entry("npc", i)
            seen("npc", int(i))
            n = name_of("npc", i, row[0] if row else None)
            if n:
                e["name"] = n
            lo, hi = (row + [None] * 5)[1:3]
            if isinstance(lo, int) and isinstance(hi, int) and 0 < lo <= hi:
                old = e.get("level") or [lo, hi]
                e["level"] = [min(old[0], lo), max(old[1], hi)]
            if isinstance((row + [None] * 5)[3], int):
                e["rank"] = row[3]
        for i, row in D(r.get("obj")).items():
            if str(i).isdigit():
                n = name_of("obj", i, (row if isinstance(row, list) else build.cells(row, 1) or [None])[0])
                if n:
                    entry("object", i)["name"] = n
                    seen("object", int(i))
        for k, maps in D(r.get("sp")).items():
            m = re.fullmatch(r"([co]):?(\d+)", str(k))
            if not m:
                continue
            kind = "npc" if m.group(1) == "c" else "object"
            seen(kind, int(m.group(2)))
            spots = entry(kind, m.group(2)).setdefault("spots", {})
            for ui, pts in D(maps).items():
                pts = pts if isinstance(pts, list) else list(D(pts).values())
                lst = spots.setdefault(str(ui), [])
                for j in range(0, len(pts) - 1, 2):
                    p = [round(pts[j] / 10, 1), round(pts[j + 1] / 10, 1)]
                    if p not in lst:
                        lst.append(p)
        for i, q in D(r.get("qst")).items():
            if not str(i).isdigit():
                continue
            q, e = D(q), entry("quest", i)
            n = name_of("quest", i, q.get("n"))
            if n:
                e["name"] = n
            if isinstance(q.get("lv"), int) and q["lv"] > 0:
                e["level"] = q["lv"]
            for src, dst in (("g", "startedBy"), ("e", "finishedBy")):
                for w in q.get(src) if isinstance(q.get(src), list) else D(q.get(src)).values():
                    w = str(w).replace(":", "")
                    if re.fullmatch(r"[co]\d+", w):
                        e.setdefault(dst, {})[w] = 1
                        seen("quest", int(i), dst, w)
        for i, row in D(r.get("item")).items():
            if str(i).isdigit():
                n = name_of("item", i, (row if isinstance(row, list) else build.cells(row, 1) or [None])[0])
                if n:
                    entry("item", i)["name"] = n
        for k, e in D(r.get("loot")).items():
            m, e = re.fullmatch(r"([co]):?(\d+)", str(k)), D(e)
            if not m or not e.get("n"):
                continue
            w = m.group(1) + m.group(2)
            out.setdefault("_n", {})[w] = out.setdefault("_n", {}).get(w, 0) + int(e["n"])
            for it, c in D(e.get("i")).items():
                if str(it).isdigit() and not build.picked(k, it):
                    d = entry("item", it).setdefault("drops", {})
                    d[w] = d.get(w, 0) + int(c)
                    seen("item", int(it), "drops", w)
        for k, items in D(r.get("lootq")).items():
            w = str(k).replace(":", "")
            for it, e in D(items).items():
                e = D(e)
                if str(it).isdigit() and e.get("n"):
                    d = entry("item", it).setdefault("questDrops", {}).setdefault(w, [0, 0])
                    d[0] += int(e.get("c") or 0)
                    d[1] += int(e["n"])
                    seen("item", int(it), "questDrops", w)
        for npc, lst in D(r.get("vend")).items():
            for it, row in D(lst).items():
                row = row if isinstance(row, list) else build.cells(row, 2) if isinstance(row, dict) else None
                if str(npc).isdigit() and str(it).isdigit() and row and row[0]:
                    entry("item", it).setdefault("soldBy", {})[int(npc)] = [row[0], (row + [1])[1] or 1]
                    seen("item", int(it), "soldBy", int(npc))
    counts = out.pop("_n", {})
    for kind in ("npc", "object"):
        for i, e in out[kind].items():
            e["players"] = len(said.get((kind, i), ()))
    for i, e in out["quest"].items():
        for f in ("startedBy", "finishedBy"):
            if f in e:
                e[f] = sorted([[w, len(said[("quest", i, f, w)])] for w in e[f]], key=lambda x: (-x[1], x[0]))
    for i, e in out["item"].items():
        if "drops" in e:
            e["drops"] = sorted([[w, c, counts[w], len(said[("item", i, "drops", w)])] for w, c in e["drops"].items()], key=lambda x: (-x[1], x[0]))
        if "questDrops" in e:
            e["questDrops"] = sorted([[w, c, n, len(said[("item", i, "questDrops", w)])] for w, (c, n) in e["questDrops"].items()], key=lambda x: (-x[2], x[0]))
        if "soldBy" in e:
            e["soldBy"] = sorted([[npc, p, s, len(said[("item", i, "soldBy", npc)])] for npc, (p, s) in e["soldBy"].items()])
    for kind in out:
        out[kind] = {str(i): e for i, e in sorted(out[kind].items()) if set(e) - {"players"}}
    return out


def main():
    dest, db_path, recorded, combed = sys.argv[1:5]
    db = comb.load_db(db_path)
    recs = [r for r in build.load_combed(recorded) if r[1] in ("CommandCenterCollect", "QuesticusCollect", "DBCollectorData")]
    recs += build.usable(build.drop_relayed_uploaders(build.load_combed(combed)))
    out = export(recs, db)
    m = db.get("meta") or {}
    head = {"format": FORMAT, "from": "https://github.com/foreverfraddons/forever-db", "licence": "GPL-3.0", "client": "WoW Forever 1.60.1", "built": m.get("build"),
            "about": __doc__.strip().split("\n\n", 2)[2], "counts": {k: len(v) for k, v in out.items()}}
    with gzip.open(dest, "wt", encoding="utf-8") as f:
        json.dump(dict(head, **out), f, ensure_ascii=False, separators=(",", ":"))
    print("export for QuestieDB: %s" % head["counts"])


if __name__ == "__main__":
    main()
