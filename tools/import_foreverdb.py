#!/usr/bin/env python3
"""Download, verify and convert the free ForeverDB addon data (GPL-3.0) into repo JSONL.

Uses only the free addon zip published by ForeverDB.net, never the paid API.
Stdlib only.

Usage:
  python tools/import_foreverdb.py
  python tools/import_foreverdb.py --zip ForeverDB.zip --manifest manifest.json
  python tools/import_foreverdb.py --parse-only ForeverDB/Data/Items.lua
"""
import argparse
import hashlib
import io
import json
import re
import sys
import urllib.request
import urllib.parse
import zipfile
from datetime import datetime, timezone
from pathlib import Path

try:
    from tools.import_records import normalize
except ImportError:  # running as "python tools/import_foreverdb.py"
    from import_records import normalize

MANIFEST_URL = "https://foreverdb.net/downloads/addon-manifest.json"
SITE_URL = "https://foreverdb.net/"
USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0 Safari/537.36 FWoW-Research-Importer/1.0"
)
ATTRIBUTION = "Data from ForeverDB.net (https://foreverdb.net)"
LICENSE = (
    "GPL-3.0 with ForeverDB.net attribution term; embedded third-party data "
    "keeps its own licence (see data/foreverdb/NOTICE.txt)"
)
CREDIT_RE = re.compile(r"^-- Data: ForeverDB\.net \(https://foreverdb\.net\), build (\d+\.\d+\.\d+\.\d+)", re.M)
NOTICE_TEMPLATE = (
    "-- Data: ForeverDB.net (https://foreverdb.net), build {build}. "
    "Reuse requires this credit: see NOTICE.txt (GPL-3.0 section 7(b))."
)
NOTICE_FILES = ("ForeverDB/LICENSE.txt", "ForeverDB/NOTICE.txt", "ForeverDB/COPYING.txt")
NOTICE_OUT = {"ForeverDB/LICENSE.txt": "LICENSE.txt", "ForeverDB/NOTICE.txt": "NOTICE.txt", "ForeverDB/COPYING.txt": "COPYING.txt"}

# ---------------------------------------------------------------------------
# Small Lua table parser (only the data-literal subset the addon uses)
# ---------------------------------------------------------------------------

class LuaParseError(ValueError):
    pass


_IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
_NUMBER = re.compile(r"-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.\d*|\.\d+|\d+)(?:[eE][+-]?\d+)?)")
_LONG_OPEN = re.compile(r"\[(=*)\[")


class LuaParser:
    def __init__(self, text, name="<lua>"):
        self.s = text
        self.i = 0
        self.n = len(text)
        self.name = name
        self.root = {}
        self.locals = {}

    def error(self, msg):
        line = self.s.count("\n", 0, self.i) + 1
        raise LuaParseError(f"{self.name}:{line}: {msg}")

    def skip(self):
        s, n = self.s, self.n
        while self.i < n:
            c = s[self.i]
            if c in " \t\r\n\ufeff":
                self.i += 1
            elif c == "-" and self.i + 1 < n and s[self.i + 1] == "-":
                j = s.find("\n", self.i)
                self.i = n if j < 0 else j + 1
            else:
                break

    def skip_inline(self):
        s, n = self.s, self.n
        while self.i < n and s[self.i] in " \t":
            self.i += 1

    def expect(self, ch):
        self.skip()
        if self.i >= self.n or self.s[self.i] != ch:
            self.error(f"expected {ch!r}, got {self.peek()!r}")
        self.i += 1

    def peek(self, k=24):
        return self.s[self.i:self.i + k]

    def parse_program(self):
        self.root = {}
        while True:
            self.skip()
            if self.i >= self.n:
                break
            if self.peek(6) == "local " or self.peek(6).startswith("local\t"):
                # special import line: local _, ns = ...
                if re.match(r"local\s+_,\s*ns\s*=\s*\.\.\.", self.peek(40)):
                    j = self.s.find("\n", self.i)
                    self.i = self.n if j < 0 else j + 1
                    continue
                m = re.match(r"local\s+([A-Za-z_][A-Za-z0-9_]*)\s*=", self.s[self.i:self.i + 80])
                if m:
                    self.i += m.end()
                    self.locals[m.group(1)] = self.parse_value()
                    continue
                self.error(f"unsupported local: {self.peek(60)!r}")
            m = _IDENT.match(self.s, self.i)
            if m and m.group(0) == "ns":
                self.i = m.end()
                path = self.parse_path()
                self.expect("=")
                value = self.parse_value()
                self.skip_inline()
                if self.peek(3) == "or " and not value:
                    self.i += 2
                    value = self.parse_value()
                elif self.peek(3) == "or " and isinstance(value, (dict, list)):
                    self.i += 2
                    self.parse_value()  # keep the existing truthy table
                self.assign(path, value)
                continue
            if m:  # global table assignment such as ForeverDB_Rotations = {...}
                save = self.i
                self.i = m.end()
                self.skip()
                if self.i < self.n and self.s[self.i] == "=":
                    self.i += 1
                    self.root[m.group(0)] = self.parse_value()
                    continue
                self.i = save
            self.error(f"unexpected input {self.peek(40)!r}")
        return self.root

    def parse_path(self):
        keys = []
        while True:
            save = self.i
            self.skip_inline()
            if self.i >= self.n:
                self.i = save
                break
            c = self.s[self.i]
            if c == ".":
                self.i += 1
                m = _IDENT.match(self.s, self.i)
                if not m:
                    self.error("expected name after '.'")
                keys.append(m.group(0))
                self.i = m.end()
            elif c == "[":
                self.i += 1
                self.skip()
                c2 = self.s[self.i]
                if c2 in "\"'":
                    key = self.parse_string()
                else:
                    m = _NUMBER.match(self.s, self.i)
                    if not m:
                        self.error("expected string or number key")
                    key = self.number(m.group(0))
                    self.i = m.end()
                self.skip()
                self.expect("]")
                keys.append(key)
            else:
                self.i = save
                break
        if not keys:
            self.error("expected path after ns")
        return keys

    def assign(self, path, value):
        target = self.root
        for k in path[:-1]:
            if not isinstance(target.get(k), dict):
                target[k] = {}
            target = target[k]
        target[path[-1]] = value

    def parse_value(self):
        self.skip()
        if self.i >= self.n:
            self.error("expected value, got end of file")
        c = self.s[self.i]
        if c == "{":
            return self.parse_table()
        if c in "\"'":
            return self.parse_string()
        if c == "[":
            m = _LONG_OPEN.match(self.s, self.i)
            if m:
                return self.parse_long_string(m.group(1))
        if c.isdigit() or c == "-" or (c == "." and self.i + 1 < self.n and self.s[self.i + 1].isdigit()):
            m = _NUMBER.match(self.s, self.i)
            if not m:
                self.error("bad number")
            self.i = m.end()
            return self.number(m.group(0))
        m = _IDENT.match(self.s, self.i)
        if m:
            word = m.group(0)
            if word == "true":
                self.i = m.end(); return True
            if word == "false":
                self.i = m.end(); return False
            if word == "nil":
                self.i = m.end(); return None
            # reference such as ns.foo.bar, T[123], I[4].field
            self.i = m.end()
            if word == "ns":
                val = self.root
            elif word in self.locals:
                val = self.locals[word]
            else:
                val = None
            while True:
                save = self.i
                self.skip_inline()
                if self.i >= self.n:
                    self.i = save
                    break
                if self.s[self.i] == ".":
                    self.i += 1
                    mm = _IDENT.match(self.s, self.i)
                    if not mm:
                        self.error("expected field name")
                    key = mm.group(0)
                    self.i = mm.end()
                elif self.s[self.i] == "[":
                    self.i += 1
                    self.skip()
                    if self.s[self.i] in "\"'":
                        key = self.parse_string()
                    else:
                        mm = _NUMBER.match(self.s, self.i)
                        if not mm:
                            self.error("expected key in reference")
                        key = self.number(mm.group(0))
                        self.i = mm.end()
                    self.skip()
                    self.expect("]")
                else:
                    self.i = save
                    break
                if isinstance(val, dict):
                    val = val.get(str(key), val.get(key))
                elif isinstance(val, list) and isinstance(key, int) and 1 <= key <= len(val):
                    val = val[key - 1]
                else:
                    val = None
            return val
        self.error(f"unsupported value {self.peek(40)!r}")

    def number(self, text):
        if text.lower().lstrip("-").startswith("0x"):
            return int(text, 16)
        if any(ch in text for ch in ".eE"):
            return float(text)
        return int(text)

    def parse_string(self):
        s, n = self.s, self.n
        quote = s[self.i]
        self.i += 1
        out = []
        while self.i < n:
            c = s[self.i]
            if c == quote:
                self.i += 1
                return "".join(out)
            if c == "\\":
                self.i += 1
                if self.i >= n:
                    break
                e = s[self.i]
                self.i += 1
                simple = {"a": "\a", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v",
                          "\\": "\\", "\"": "\"", "'": "'", "\n": "\n"}
                if e in simple:
                    out.append(simple[e])
                elif e == "x" and self.i + 2 <= n:
                    out.append(chr(int(s[self.i:self.i + 2], 16)))
                    self.i += 2
                elif e == "z":
                    while self.i < n and s[self.i] in " \t\r\n":
                        self.i += 1
                elif e == "u" and self.i < n and s[self.i] == "{":
                    j = s.find("}", self.i)
                    if j < 0:
                        self.error("unterminated \\u{} escape")
                    out.append(chr(int(s[self.i + 1:j], 16)))
                    self.i = j + 1
                elif e.isdigit():
                    digits = e
                    while len(digits) < 3 and self.i < n and s[self.i].isdigit():
                        digits += s[self.i]
                        self.i += 1
                    out.append(chr(int(digits)))
                else:
                    out.append(e)
            else:
                out.append(c)
                self.i += 1
        self.error("unterminated string")

    def parse_long_string(self, eq):
        close = "]" + eq + "]"
        start = self.i + len(eq) + 2
        j = self.s.find(close, start)
        if j < 0:
            self.error("unterminated long string")
        text = self.s[start:j]
        self.i = j + len(close)
        if text.startswith("\n"):
            text = text[1:]
        return text

    def parse_table(self):
        self.expect("{")
        arr = []
        d = {}
        while True:
            self.skip()
            if self.i >= self.n:
                self.error("unterminated table")
            if self.s[self.i] == "}":
                self.i += 1
                break
            if self.s[self.i] == "[" and not _LONG_OPEN.match(self.s, self.i):
                self.i += 1
                self.skip()
                c2 = self.s[self.i]
                if c2 in "\"'":
                    key = self.parse_string()
                else:
                    m = _NUMBER.match(self.s, self.i)
                    if not m:
                        self.error("expected key in [ ]")
                    key = self.number(m.group(0))
                    self.i = m.end()
                self.skip()
                self.expect("]")
                self.expect("=")
                d[key] = self.parse_value()
            else:
                # keyed field "name = value" or an array value
                m = _IDENT.match(self.s, self.i)
                keyed = False
                if m:
                    save = self.i
                    self.i = m.end()
                    self.skip()
                    if self.i < self.n and self.s[self.i] == "=":
                        keyed = True
                        key = m.group(0)
                        self.i += 1
                        d[key] = self.parse_value()
                    else:
                        self.i = save
                if not keyed:
                    arr.append(self.parse_value())
            self.skip()
            if self.i < self.n and self.s[self.i] in ",;":
                self.i += 1
        combined = {i + 1: v for i, v in enumerate(arr)}
        combined.update(d)
        if not combined:
            return []
        if all(isinstance(k, int) for k in combined) and sorted(combined) == list(range(1, len(combined) + 1)):
            return [combined[i] for i in range(1, len(combined) + 1)]
        return {str(k): v for k, v in combined.items()}


def parse_lua(text, name="<lua>"):
    return LuaParser(text, name).parse_program()


def decode_questxp(text, name):
    """QuestXP.lua packs npc levels as base-36 words in a do-block; decode and strip the block."""
    m = re.search(r'\bdo\s*\nlocal packed = (\{.*?\n\})\s*\nlocal lv, tonumber = ns\.npcLv', text, re.S)
    if not m:
        return text, None
    packed = parse_lua("ns.__packed = " + m.group(1), name).get("__packed", {})
    if isinstance(packed, list):
        packed = {i + 1: v for i, v in enumerate(packed)}
    decoded = {}
    for v, s in packed.items():
        total = 0
        for tok in str(s).split():
            total += int(tok, 36)
            decoded[total] = v
    end = text.find("\nend", m.end())
    if end < 0:
        raise LuaParseError(f"{name}: QuestXP packed block has no end")
    text = text[:m.start()] + text[end + len("\nend"):]
    return text, decoded


def json_safe(value):
    """Convert parsed Lua values (int dict keys, tuples) to JSON-ready values."""
    if isinstance(value, dict):
        return {str(k): json_safe(v) for k, v in value.items()}
    if isinstance(value, list):
        return [json_safe(v) for v in value]
    return value


# ---------------------------------------------------------------------------
# Download / verify
# ---------------------------------------------------------------------------

def fetch(url, timeout=120):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def load_manifest(source):
    if str(source).startswith("http://") or str(source).startswith("https://"):
        return json.loads(fetch(source).decode("utf-8")), source
    text = Path(source).read_text(encoding="utf-8")
    return json.loads(text), MANIFEST_URL


def get_zip(path, manifest, manifest_url):
    addon = manifest["addon"]
    if path:
        data = Path(path).read_bytes()
    else:
        url = addon["url"]
        if not url.startswith("http"):
            # Manifest URLs are site-root relative (e.g. downloads/ForeverDB.zip).
            url = urllib.parse.urljoin(manifest_url, "/" + url.lstrip("/"))
        data = fetch(url)
    digest = hashlib.sha256(data).hexdigest()
    if digest != addon["sha256"]:
        raise SystemExit(f"zip sha256 mismatch: expected {addon['sha256']}, got {digest}")
    if len(data) != addon["bytes"]:
        raise SystemExit(f"zip size mismatch: expected {addon['bytes']}, got {len(data)}")
    return data, digest


# ---------------------------------------------------------------------------
# Records
# ---------------------------------------------------------------------------

def provenance(file_name, build, data_version, collected_at):
    return {
        "source_url": SITE_URL,
        "source_file": "ForeverDB/Data/" + file_name,
        "observed_build": build,
        "method": f"ForeverDB free addon data export ({file_name})",
        "license": LICENSE,
        "attribution": ATTRIBUTION,
        "notice": NOTICE_TEMPLATE.format(build=build),
        "data_version": data_version,
        "confidence": "client-extracted",
        "collected_at": collected_at,
    }


def make_record(kind, rid, file_name, build, data_version, collected_at, **fields):
    rec = {"id": str(rid)}
    rec.update(fields)
    rec.update(provenance(file_name, build, data_version, collected_at))
    return normalize(rec, kind)


def entries_of(root):
    """Yield (table, key, value) for every entry in every top-level table."""
    for table, value in root.items():
        if isinstance(value, list):
            for idx, v in enumerate(value, 1):
                yield table, idx, v
        elif isinstance(value, dict):
            for k, v in value.items():
                yield table, k, v
        else:
            yield table, "", value


def raw_rows_for_file(stem, root, build, data_version, collected_at):
    rows = []
    for table, key, value in entries_of(root):
        rid = f"{table}:{key}"
        rec = {
            "id": rid,
            "table": table,
            "key": str(key),
            "value": json_safe(value),
        }
        rec.update(provenance(stem + ".lua", build, data_version, collected_at))
        rows.append(normalize(rec, "api"))
    return rows


def write_jsonl(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False, sort_keys=True) + "\n")


def merge_category(path, rows):
    """Keep non-ForeverDB rows (e.g. the Everloot seed) and replace ForeverDB rows."""
    existing = []
    if path.exists():
        with path.open(encoding="utf-8") as f:
            for line in f:
                if line.strip():
                    row = json.loads(line)
                    if row.get("source_url") != SITE_URL:
                        existing.append(row)
    merged = existing + rows
    seen = {}
    for row in merged:
        seen[row.get("record_key") or row.get("id")] = row
    write_jsonl(path, list(seen.values()))
    return len(seen)


def parse_pair(text):
    if not text:
        return None, None
    if "," in text:
        a, b = text.split(",", 1)
        return a or None, b or None
    return text or None, None


def int_or_none(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return None


def split_pipe(text):
    return text.split("|") if isinstance(text, str) else []


# ---------------------------------------------------------------------------
# Category conversions
# ---------------------------------------------------------------------------

def convert_items(trees, build, data_version, collected_at):
    items = trees.get("Items", {}).get("items", {})
    names = trees.get("SearchNames", {}).get("searchItemNames", {})
    rows = []
    ids = set(items) | set(names)
    for iid in sorted(ids, key=lambda x: int(x) if str(x).isdigit() else str(x)):
        row = {
            "id": str(iid),
            "name": names.get(iid),
            "name_source": "SearchNames.lua" if iid in names else None,
            "facts": items.get(iid),
        }
        rows.append(make_record("items", iid, "Items.lua", build, data_version, collected_at,
                                name=row["name"], name_source=row["name_source"],
                                facts=row["facts"]))
    return rows


def convert_spells(trees, build, data_version, collected_at):
    class_spells = trees.get("Spells", {}).get("classSpells", {})
    rows = []
    for cls, spells in class_spells.items():
        if not isinstance(spells, list):
            continue
        used = set()
        for idx, sp in enumerate(spells, 1):
            if not isinstance(sp, list) or len(sp) < 4:
                continue
            level, name, rank, spell_id = sp[0], sp[1], sp[2], sp[3]
            rid = f"{cls}:{spell_id}"
            if rid in used:
                rid = f"{cls}:{spell_id}:{idx}"
            used.add(rid)
            rows.append(make_record(
                "spells", rid, "Spells.lua", build, data_version, collected_at,
                class_name=cls, level=level, name=name, rank=rank, spell_id=spell_id,
                races=sp[4] if len(sp) > 4 else None,
                faction=sp[5] if len(sp) > 5 else None,
                quest_title=sp[6] if len(sp) > 6 else None,
                quest_id=sp[7] if len(sp) > 7 else None,
                classic_quest=sp[8] if len(sp) > 8 else None,
            ))
    return rows


def convert_quests(trees, build, data_version, collected_at):
    new_quests = trees.get("Quests", {}).get("newQuests", [])
    rows = []
    for q in new_quests:
        if not isinstance(q, list) or len(q) < 8:
            continue
        qid, title, level, zone, map_id, x, y, giver = q[:8]
        rows.append(make_record("quests", qid, "Quests.lua", build, data_version, collected_at,
                                quest_id=qid, title=title, name=title, level=level, zone=zone,
                                map_id=map_id, x=x, y=y, giver=giver))
    return rows


def convert_creatures(trees, build, data_version, collected_at):
    npcs = trees.get("NPCs", {}).get("npcs", {})
    rows = []
    for npc_id, v in npcs.items():
        if not isinstance(v, list) or len(v) < 7:
            continue
        rows.append(make_record("creatures", npc_id, "NPCs.lua", build, data_version, collected_at,
                                npc_id=npc_id, name=v[0], title=v[1], map_id=v[2], x=v[3], y=v[4],
                                side=v[5], seen_in_forever=bool(v[6])))
    return rows


def convert_zones(trees, build, data_version, collected_at):
    zone_data = trees.get("Zones", {}).get("zoneData", {})
    rows = []
    for map_id, text in zone_data.items():
        parts = split_pipe(text)
        def at(i):
            return parts[i] if i < len(parts) else None
        a, h = parse_pair(at(4))
        qa, qh = parse_pair(at(6))
        hubs = [x for x in (at(10) or "").split(";") if x]
        subzones = [x for x in (at(11) or "").split(";") if x]
        dungeons = [x for x in (at(8) or "").split(";") if x]
        rows.append(make_record("zones", map_id, "Zones.lua", build, data_version, collected_at,
                                ui_map_id=int_or_none(map_id),
                                continent_id=int_or_none(at(0)), side=at(1), level_source=at(2),
                                level_range=at(3), level_range_alliance=a, level_range_horde=h,
                                new_quests=int_or_none(at(5)), quests_alliance=int_or_none(qa),
                                quests_horde=int_or_none(qh), flight_nodes=int_or_none(at(7)),
                                dungeon_count=len(dungeons), hub_count=len(hubs),
                                subzone_count=len(subzones), raw=text))
    return rows


def convert_recipes(trees, build, data_version, collected_at):
    recipes = trees.get("Recipes", {}).get("recipes", {})
    rows = []
    for profession, items in recipes.items():
        if not isinstance(items, list):
            continue
        for row in items:
            if not isinstance(row, list) or len(row) < 2:
                continue
            spell_id, name = row[0], row[1]
            rows.append(make_record(
                "recipes", f"{profession}:{spell_id}", "Recipes.lua", build, data_version, collected_at,
                profession=profession, spell_id=spell_id, name=name,
                skill_needed=row[2] if len(row) > 2 else None,
                yellow=row[3] if len(row) > 3 else None,
                green=row[4] if len(row) > 4 else None,
                gray=row[5] if len(row) > 5 else None,
                makes_item_id=row[6] if len(row) > 6 else None,
                makes_count=row[7] if len(row) > 7 else None,
                reagents=row[8] if len(row) > 8 else None,
                learned_from=row[9] if len(row) > 9 else None,
                camp_tier=row[10] if len(row) > 10 else None,
                new_in_forever=row[11] if len(row) > 11 else None,
                extra=row[12:] if len(row) > 12 else None,
            ))
    return rows


def convert_talents(trees, build, data_version, collected_at):
    trees_data = trees.get("Talents", {}).get("talentTrees", {})
    layout = trees.get("Talents", {}).get("talentLayout", {})
    rows = []
    for cls, sections in trees_data.items():
        rows.append(make_record("talents", cls, "Talents.lua", build, data_version, collected_at,
                                class_name=cls, trees=sections, layout_key=layout.get(cls)))
    return rows


def convert_api(trees, build, data_version, collected_at):
    rows = []
    if "Meta" in trees:
        for k, v in trees["Meta"].items():
            rows.append(make_record("api", f"meta:{k}", "Meta.lua", build, data_version, collected_at,
                                    section="meta", key=k, value=v))
    if "DataSources" in trees:
        for k, v in trees["DataSources"].items():
            rows.append(make_record("api", f"dataSources:{k}", "DataSources.lua", build, data_version,
                                    collected_at, section="dataSources", key=k, value=v))
    return rows


CATEGORY_BUILDERS = {
    "items": convert_items,
    "spells": convert_spells,
    "quests": convert_quests,
    "creatures": convert_creatures,
    "zones": convert_zones,
    "recipes": convert_recipes,
    "talents": convert_talents,
    "api": convert_api,
}


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main(argv=None):
    ap = argparse.ArgumentParser(description="Import ForeverDB free addon data (GPL-3.0) into repo JSONL.")
    ap.add_argument("--manifest", default=MANIFEST_URL, help="manifest file or URL")
    ap.add_argument("--zip", type=Path, help="local ForeverDB.zip (skips download; hash still checked)")
    ap.add_argument("--repo-root", type=Path, default=Path(__file__).resolve().parent.parent)
    ap.add_argument("--parse-only", type=Path, help="parse one Lua file and print a short summary")
    args = ap.parse_args(argv)

    if args.parse_only:
        text = args.parse_only.read_text(encoding="utf-8")
        root = parse_lua(text, args.parse_only.name)
        for k, v in root.items():
            size = len(v) if isinstance(v, (list, dict)) else 1
            print(f"{k}: {type(v).__name__} entries={size}")
        return 0

    manifest, manifest_url = load_manifest(args.manifest)
    zip_bytes, digest = get_zip(args.zip, manifest, manifest_url)

    data_version = manifest["data"]["version"]
    addon_version = manifest["addon"]["version"]
    root = args.repo_root
    raw_dir = root / "data" / "foreverdb"
    raw_dir.mkdir(parents=True, exist_ok=True)

    trees = {}
    raw_counts = {}
    skipped = []
    zf = zipfile.ZipFile(io.BytesIO(zip_bytes))
    names = sorted(n for n in zf.namelist() if n.startswith("ForeverDB/Data/") and n.endswith(".lua") and n.count("/") == 2)
    meta_build = None
    collected_epoch = None
    if "ForeverDB/Data/Meta.lua" in names:
        meta_root = parse_lua(zf.read("ForeverDB/Data/Meta.lua").decode("utf-8"), "Meta.lua")
        meta = meta_root.get("meta", {})
        meta_build = meta.get("build")
        collected_epoch = meta.get("built")
        trees["Meta"] = meta_root

    if isinstance(collected_epoch, (int, float)):
        collected_at = datetime.fromtimestamp(collected_epoch, timezone.utc).isoformat()
    else:
        collected_at = datetime.now(timezone.utc).isoformat()

    for name in names:
        stem = name.rsplit("/", 1)[1][:-4]
        text = zf.read(name).decode("utf-8")
        m = CREDIT_RE.search(text)
        if not m:
            skipped.append(stem + ".lua")
            continue
        build = m.group(1)
        decoded_npc_lv = None
        if stem == "QuestXP":
            text, decoded_npc_lv = decode_questxp(text, stem + ".lua")
        parsed = parse_lua(text, stem + ".lua")
        if decoded_npc_lv:
            existing = parsed.get("npcLv")
            merged = dict(existing) if isinstance(existing, dict) else {}
            merged.update({str(k): v for k, v in decoded_npc_lv.items()})
            parsed["npcLv"] = merged
        rows = raw_rows_for_file(stem, parsed, build, data_version, collected_at)
        write_jsonl(raw_dir / f"{stem}.jsonl", rows)
        raw_counts[stem] = len(rows)
        if stem in ("Items", "SearchNames", "Spells", "Quests", "NPCs", "Zones", "Recipes", "Talents", "DataSources"):
            trees[stem] = parsed

    # Remove raw tables from older addon versions so stale files do not remain.
    expected_files = {f"{stem}.jsonl" for stem in raw_counts}
    removed_stale = []
    for old in sorted(raw_dir.glob("*.jsonl")):
        if old.name not in expected_files:
            old.unlink()
            removed_stale.append(old.name)

    # Licence and notice files, byte for byte from the addon zip.
    for src, dst in NOTICE_OUT.items():
        (raw_dir / dst).write_bytes(zf.read(src))

    build_for_categories = meta_build or (CREDIT_RE.search(zf.read(names[0]).decode("utf-8")).group(1) if names else "unrecorded")
    category_counts = {}
    for kind, builder in CATEGORY_BUILDERS.items():
        rows = builder(trees, build_for_categories, data_version, collected_at)
        merged = merge_category(root / "data" / f"{kind}.jsonl", rows)
        category_counts[kind] = {"foreverdb_rows": len(rows), "merged_total_rows": merged}

    manifest_out = {
        "credit": ATTRIBUTION,
        "license": "GPL-3.0 with ForeverDB.net attribution term (see LICENSE.txt, NOTICE.txt, COPYING.txt)",
        "addon_version": addon_version,
        "data_version": data_version,
        "client_build": meta_build,
        "zip_sha256": digest,
        "zip_url": manifest["addon"]["url"],
        "manifest_url": manifest_url,
        "collected_at": collected_at,
        "raw_files": raw_counts,
        "category_files": category_counts,
        "skipped_files": skipped,
        "removed_stale_files": removed_stale,
        "note": "Raw tables are in data/foreverdb/<File>.jsonl (kind=api). Category files data/<kind>.jsonl hold normalized views; non-ForeverDB rows are kept.",
    }
    (raw_dir / "_manifest.json").write_text(json.dumps(manifest_out, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")

    credit = (
        "# ForeverDB data\n\n"
        f"{ATTRIBUTION}\n\n"
        f"Source: the free ForeverDB addon, version {addon_version}, data version {data_version}, client build {meta_build}.\n"
        "Downloaded from https://foreverdb.net/downloads/addon-manifest.json (zip SHA-256 checked).\n\n"
        "Licence: GPL-3.0 with ForeverDB.net's attribution term. See `LICENSE.txt`, `NOTICE.txt` and `COPYING.txt` in this folder.\n"
        "Third-party parts keep their own licences, listed in `NOTICE.txt`.\n\n"
        "`<File>.jsonl` holds the converted tables of `ForeverDB/Data/<File>.lua`, one record per table entry.\n"
        "Normalized category views are in `../items.jsonl`, `../spells.jsonl`, `../quests.jsonl`, `../creatures.jsonl`,\n"
        "`../zones.jsonl`, `../recipes.jsonl`, `../talents.jsonl` and `../api.jsonl`.\n"
        "Regenerate with `python tools/import_foreverdb.py`.\n"
    )
    (raw_dir / "README.md").write_text(credit, encoding="utf-8")

    print(f"Verified ForeverDB addon {addon_version} (data {data_version}, build {meta_build}, sha256 {digest[:12]}...)")
    print(f"Converted {len(raw_counts)} Lua data files -> {raw_dir} ({sum(raw_counts.values())} raw rows)")
    for kind, info in category_counts.items():
        print(f"  data/{kind}.jsonl: +{info['foreverdb_rows']} ForeverDB rows, {info['merged_total_rows']} total")
    if skipped:
        print("Skipped runtime files without ForeverDB data credit:", ", ".join(skipped))
    if removed_stale:
        print("Removed stale raw files:", ", ".join(removed_stale))
    return 0


if __name__ == "__main__":
    sys.exit(main())
