import unittest

from tools.import_foreverdb import NOTICE_TEMPLATE, decode_questxp, json_safe, parse_lua, provenance


class LuaParserTests(unittest.TestCase):
    def test_arrays_dicts_and_comments(self):
        root = parse_lua(
            '-- header\nlocal _, ns = ...\nns.npcs = {[54]={"Corina Steele",1.5,-2,true},[66]={"Tharynn";"x"}}\n'
            'ns.professions = {"Alchemy","Mining",}\n'
        )
        self.assertEqual(root["npcs"]["54"], ["Corina Steele", 1.5, -2, True])
        self.assertEqual(root["npcs"]["66"], ["Tharynn", "x"])
        self.assertEqual(root["professions"], ["Alchemy", "Mining"])

    def test_string_escapes(self):
        root = parse_lua(r'''ns.x = {"a \"quoted\" line\nnext", 'single\'s', "dash -- not a comment"}''')
        self.assertEqual(root["x"][0], 'a "quoted" line\nnext')
        self.assertEqual(root["x"][1], "single's")
        self.assertEqual(root["x"][2], "dash -- not a comment")

    def test_nested_assignments_and_globals(self):
        root = parse_lua('ns.a = {}\nns.a.b["key"] = 1\nns.a.b["other"] = {c = 2}\nGLOBAL_T = {"t"}\n')
        self.assertEqual(root["a"]["b"]["key"], 1)
        self.assertEqual(root["a"]["b"]["other"]["c"], 2)
        self.assertEqual(root["GLOBAL_T"], ["t"])

    def test_locals_and_references(self):
        root = parse_lua('local T = {"first","second"}\nlocal I = {{7,8},{9}}\nns.r = {n = T[2], ids = I[1]}\n')
        self.assertEqual(root["r"], {"n": "second", "ids": [7, 8]})

    def test_or_empty_table_idiom(self):
        root = parse_lua('ns.routeMaps = ns.routeMaps or {}\nns.routeMaps[1411] = {t = 1}\n')
        self.assertEqual(json_safe(root["routeMaps"])["1411"], {"t": 1})


class NoticeTests(unittest.TestCase):
    def test_notice_has_credit_line_build_and_licence(self):
        notice = provenance("Items.lua", "1.60.1.71542", "v", "t")["notice"]
        self.assertEqual(
            notice,
            "-- Data: ForeverDB.net (https://foreverdb.net), build 1.60.1.71542. "
            "Reuse requires this credit: see NOTICE.txt (GPL-3.0 section 7(b)).",
        )
        self.assertEqual(notice, NOTICE_TEMPLATE.format(build="1.60.1.71542"))


class QuestXPTests(unittest.TestCase):
    def test_decode_packed_levels(self):
        text = (
            'ns.npcLv = {}\n'
            'do\n'
            'local packed = {\n[1]="2 3",\n[2]="a",\n}\n'
            'local lv, tonumber = ns.npcLv, tonumber\n'
            'for v, s in pairs(packed) do end\n'
            'end\n'
            'ns.other = 1\n'
        )
        stripped, decoded = decode_questxp(text, "QuestXP.lua")
        # Each base-36 word adds to a running id; every prefix id gets the level.
        self.assertEqual(decoded, {2: 1, 5: 1, 10: 2})
        root = parse_lua(stripped, "QuestXP.lua")
        self.assertEqual(root["other"], 1)


if __name__ == "__main__":
    unittest.main()
