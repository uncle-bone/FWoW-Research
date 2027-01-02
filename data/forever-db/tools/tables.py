"""The database as one file per table, for developers who don't write addons (Ivy #10, 2026-12-26).

  python tools/tables.py <forever.json> <tables.zip>

tables.zip: tables/<name>.json (one table each), tables/loc/<language>.json, and columns.json - what every table is, what its
key means and, for tables whose rows are lists, the name of each position. The texts are the README's own table list, so there
is one description to keep right; COLUMNS below names the positions.
"""
import json, os, re, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
# what a table's key is, and the names of the positions in its rows ("*" = the rest repeats these)
NPC, OBJ, ITEM, QUEST, SPELL, WHO = "npc id", "object id", "item id", "quest id", "spell id", "c<npc id> / o<object id>"
SPAWN = ["continent / instance map", "world x", "world y", "* world x, world y ..."]
COLUMNS = {
    "npc": (NPC, ["name", "title", "lowest level", "highest level", "rank (0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare)"]),
    "obj": (OBJ, ["name"]),
    "item": (ITEM, ["name", "quality", "required level", "item level", "class", "subclass", "inventory type", "icon file id", "class mask",
                    "required skill line", "required skill", "race mask", "faction", "standing needed"]),
    "quest": (QUEST, ["title", "level", "lowest level to take it"]),
    "qx": (QUEST, ["race mask", "class mask", "previous quests (any one)", "previous quests (all)", "exclusive with", "breadcrumb for", "next in chain",
                   "creatures to kill", "objects to use", "items to bring", "zone area id (+) / quest log heading (-)", "quest flags", "special flags",
                   "required skill [line, value]", "reputation rewards [faction, value, ...]", "exploration spots {uiMap: [x, y, ...]}", "parent quest",
                   "item given at the start", "lowest reputation needed", "breadcrumbs", "items needed besides", "more spots {uiMap: [x, y, ...]}",
                   "more targets"]),
    "qg": (QUEST, ["* c<npc> / o<object>"]), "qe": (QUEST, ["* c<npc> / o<object>"]),
    "drop": (ITEM, ["* [npc id, chance per 10000 (0 = not known)]"]), "odrop": (ITEM, ["* [object id, chance per 10000 (0 = not known)]"]),
    "idrop": (ITEM, ["* [container item id, chance per 10000 (0 = not known)]"]), "skin": (ITEM, ["* [npc id, chance per 10000]"]),
    "vend": (ITEM, ["* npc id"]), "rew": (ITEM, ["* quest id"]), "rmade": (ITEM, ["* recipe spell id"]), "start": (ITEM, None),
    "qrw": (QUEST, ["copper", "XP", "items to choose from", "items everyone gets"]),
    "qspell": (QUEST, ["* spell id"]),
    "iprice": (ITEM, ["price to buy, copper", "price it sells for, copper", "how many the buying price is for"]),
    "iinfo": (ITEM, ["bonding", "stack size", "max count", "bag slots", "weapon speed, ms", "item set", "lock", "starts quest", "bag family", "PvP rank",
                     "description", "material", "time limit"]),
    "gold": (NPC, ["average copper per looted corpse", "smallest", "largest", "corpses"]),
    "seen": ("c<npc> / o<object> / i<item>", None), "seenr": ("c<npc> / o<object> / i<item>", None), "seenq": (WHO, None),
    "cseen": (WHO, ["* [map, x, y, times seen]"]), "nhp": (NPC, ["* [level, full health, times seen, map]"]), "nsumm": (NPC, ["* [spell, creature summoned, times seen]"]), "ncast": (NPC, None), "nimm": (NPC, None), "nkick": (NPC, None),
    "narmor": (NPC, ["* [level, armor, creatures that had it, creatures looked at]"]), "nap": (NPC, ["* [level, attack power, creatures that had it, creatures looked at]"]),
    "nmelee": (NPC, ["* [level, attack power, hits, average, least, most]"]), "nswing": (NPC, ["seconds between two swings", "swings that far apart", "swings looked at", "has a second weapon"]),
    "nres": (NPC, None), "navoid": (NPC, None), "nhits": (NPC, None), "ncd": (NPC, None), "ndebuff": (NPC, None), "nbuff": (NPC, None), "nkills": (NPC, None),
    "died": ("continent / instance map", ["* [x, y, players that died there]"]), "proc": ("i<item> / e<enchant>", ["boss fights", "seconds", "melee swings that hit", "{spell: procs}"]),
    "todo": ("uiMap id (0 = no known place)", ["* [c<npc> / q<quest>, what is missing (v vendor, t trainer, r respawn, e enemy numbers, g gap), x, y, spots]"]), "rback": (NPC, ["seen alive again after so many seconds at the latest", "times"]),
    "skillup": ("r<recipe spell> / o<object> / c<npc> / f", None), "pocket": (NPC, ["pockets picked", "with coin", "copper in all", "[item, pockets that had it], ..."]), "ench": ("enchant id", ["name", "* [1 chance on hit / 3 while worn / 7 on use, spell]"]),
    "empty": (NPC, ["empty corpses", "kills looked at"]), "qclass": (QUEST, None), "inst": ("instance map id", None),
    "hotfix": ("1, 2, 3 ... by date", ["date", "what changed", "what it is about [c<npc> / i<item> / q<quest>, ...]"]),
    "spw": (WHO, ["* [continent / instance map, world x, world y, world x, world y, ...]"]),
    "spm": (WHO, None), "spz": (WHO, None), "nfac": (NPC, None), "nsvc": (NPC, None), "ind": (WHO, ["* dungeon area id"]),
    "taxi": ("flight node id", ["name", "continent", "world x", "world y", "height", "flags", "Horde mount", "Alliance mount"]),
    "area": ("area id", ["name", "continent / instance map", "parent area", "level", "side (2 Alliance, 4 Horde)", "flags"]),
    "umap": ("uiMap id", ["name", "parent uiMap", "type", "flags"]),
    "dng": ("area id", ["name", "area around it", "entrances [uiMap, x, y, ...]", "only when those are just the gates of the mountain around it: the instance map id whose portal in spf.Entrances is the real way in"]),
    "enc": ("encounter id", ["name", "instance map id"]),
    "skt": (SPELL, ["skill line", "learnable at", "yellow at", "green at", "grey at"]),
    "sla": (SPELL, ["* [skill line, lowest rank, yellow, grey, acquire method, class mask, skill-ups, supersedes]"]),
    "dloot": ("disenchant loot id", ["* [item, percent x 100, fewest, most]"]),
    "krep": (NPC, ["* [faction, value, up to standing]"]),
    "resp": (WHO, None), "kxp": (NPC, None), "recipe": (SPELL, None), "gnode": (OBJ, None), "treasure": (OBJ, None), "rarenpc": (NPC, None),
    "trainer": (NPC, None), "tspell": (SPELL, None), "spell": (SPELL, None), "smake": (SPELL, None), "qflag": (QUEST, None), "qtext": (QUEST, None),
}


# tables the README's list doesn't name on their own
ABOUT = {
    "ahhouse": "auction houses seen: rule set | realm | realm id | side -> first and last scan", "ahprice": "house -> item -> [day of the last scan, lowest, middle, number on sale, ...]",
    "ahsales": "rule set | realm -> item -> [finished auctions, middle price, last day]", "avend": "NPCs that sell ammunition: a arrows, b bullets",
    "bpitem": "battle pet species -> items that teach it", "chestLock": "object -> its lock", "golock": "object -> its lock", "ctype": "creature met by a player -> [type, family]",
    "dstat": "dungeon runs of players, medians per instance map (README: Dungeon statistics)", "enc": "dungeon encounters players met", "fcost": "flight master -> where he stands and what each flight costs [copper, x, y]",
    "fish": "uiMap -> [[item, chance per 10000], ...] fished up by players", "fpath": "footpaths players recorded (EverArrow)", "froute": "farming loops set by hand (EyeKneed)", "walls": "walls drawn by hand (EverArrow)",
    "floors": "floors of a city drawn by hand (EverArrow)", "links": "ways between floors drawn by hand (EverArrow)", "gift": "items an NPC or object hands over in a conversation", "glock": "lock -> [h herb / m ore, skill]",
    "gofish": "fishing pools", "gofocus": "object -> the spell focus it is", "iflight": "InFlight's flight times, seconds, per side", "itemx": "extra item facts recorded in game",
    "kxp": "XP a kill gives a single player, by the player's level", "lockpick": "lock -> lockpicking skill", "lockup": "lock -> skill -> [lockpicks, with a skill point, colour]", "lockpicking": "object -> lockpicking skill", "lockpickingByLock": "lock -> lockpicking skill",
    "oskill": "object -> skill it asked a player for", "osummon": "objects that appear after a kill", "qinfo": "what players saw of a quest: level, lowest level offered at, objective text, XP, money",
    "qmiss": "quest -> NPC that didn't offer it -> highest level seen (not for quests that follow another one, nor where he did offer it at that level)", "rare": "rares players met: spots, sightings, shortest gap", "resp": "respawn time in seconds, measured", "sbuild": "the client build the spells come from",
    "slagone": "recipes the newest client removed", "spwz": "world spawns with height [[map, x, y, z], ...]", "spz": "every position on WoW Forever's maps {uiMap: [x, y, ...]} (0-1000)", "src": "which sources have an entry (bit k = source k, names under _names)",
    "tcost": "flight from>to: copper", "train": "class -> ability -> [copper, level] from trainers players opened", "trn": "trainers players opened: what they showed [copper, level, skill, skill needed]",
    "vendx": "vendors players opened: {item: {p price, s stack, n how many}}", "wpath": "patrol paths from the server databases", "zbordEd": "continents whose zone borders were corrected by hand",
    "zcrossDel": "zone crossings removed by hand", "zsub": "uiMap -> sub-zone -> where players entered it [x, y, ...]"}


def about(readme):
    """{table: text} from the README's "| `table` | text |" rows (a row can name several tables)"""
    out = {}
    part = readme.split("\nTables:\n", 1)[-1].split("\n## ", 1)[0]
    for m in re.finditer(r"^\| (`[^|]+?) \| (.+) \|$", part, re.M):
        for name in re.findall(r"`(\w+)(?:\[lang\])?`", m.group(1)):
            out.setdefault(name, m.group(2))
    return out


def width(cols):
    """how many positions a row may have at most (None: any number)"""
    return None if not cols or any(c.startswith("*") for c in cols) else len(cols)


def columns(db, readme):
    texts, out = about(readme), {}
    for t in sorted(db):
        if t == "meta" or not isinstance(db[t], dict):
            continue
        key, cols = COLUMNS.get(t, (None, None))
        row = next(iter(db[t].values()), None)
        e = {"rows": len(db[t]), "about": texts.get(t) or ABOUT.get(t), "key": key, "row": type(row).__name__.replace("dict", "object").replace("str", "text")
             .replace("int", "number").replace("float", "number").replace("NoneType", "empty")}
        if cols:
            e["columns" if width(cols) else "list of"] = [c[1:].strip() for c in cols] if not width(cols) else cols
        out[t] = {k: v for k, v in e.items() if v is not None}
    return out


def wrong(db):
    """tables whose rows are longer than their named positions: the names are out of date"""
    return ["%s: %d positions, %d named" % (t, n, width(c)) for t, (_, c) in COLUMNS.items() if width(c)
            for n in [max((len(r) for r in (db.get(t) or {}).values() if isinstance(r, list)), default=0)] if n > width(c)]


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        db = json.load(f)
    with open(os.path.join(HERE, "..", "README.md"), encoding="utf-8") as f:
        cols = columns(db, f.read())
    for w in wrong(db):
        print("::warning::tools/tables.py COLUMNS: %s" % w)
    dump = lambda v: json.dumps(v, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    with zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        m = db.get("meta") or {}
        z.writestr("columns.json", json.dumps({"build": m.get("build"), "hash": m.get("hash"), "schema": m.get("schema"),
                                               "licence": "GPL-3.0, see LICENSE-DATA.txt", "tables": cols}, ensure_ascii=False, indent=1))
        lic = os.path.join(HERE, "..", "LICENSE-DATA.txt")
        if os.path.exists(lic):
            z.write(lic, "LICENSE-DATA.txt")
        for t, rows in db.items():
            if t == "loc":
                for lang, v in rows.items():
                    z.writestr("tables/loc/%s.json" % lang, dump(v))
            elif t != "meta":
                z.writestr("tables/%s.json" % t, dump(rows))
    print("tables: %d, %.1f MB, %d without a description" % (len(cols), os.path.getsize(sys.argv[2]) / 1e6, sum(1 for c in cols.values() if "about" not in c)))


if __name__ == "__main__":
    main()
