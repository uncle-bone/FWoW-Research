"""Extract the reviewed client effect fields from WoWSims Forever's pinned DB2 input dump.
Pass the original gzip as the first argument for offline generation. See docs/damage-estimates.md.
"""
import argparse
import csv
import gzip
import hashlib
import json
import re
from collections import Counter, defaultdict, namedtuple
from pathlib import Path
from urllib.request import urlopen

REV = "02d9755f85d1b8a43d3654b834d8d5e54265e2fa"
URL = f"https://raw.githubusercontent.com/wowsims/forever/{REV}/assets/db_inputs/spell_store_inputs.json"
SHA256 = "8cd245017c62d742f236467a7e77752a41f09b754875690e2ca413ea7487e360"
ROOT = Path(__file__).resolve().parents[2]
# The client the rules are reviewed for, and the build the class groups in the dump came from.
# 71619 changed no field used here that the dump did not already have from the hotfix.
BUILD, SOURCE, PUSH = "1.60.1.71619", "1.60.1.71542", 115255
CLASSES = "druid hunter mage paladin priest rogue shaman warlock warrior".split()
TRAINERS = "f0af6d4f447594a19751519983d65cabe6508aec518a51d471c1f43ca6f62580"
WEAPON = (17, 31, 58, 121)
DIRECT = (2, 9)
DOT = (3, 53)
SCHOOLS = {1: 1, 2: 2, 4: 3, 8: 4, 16: 5, 32: 6, 64: 7, 20: 35}
# Measurements from the cited public logs, never extrapolated to another rank for
# a rank-specific measurement. Family fits are explicitly flagged in the audit.
FITS = {
    "Rip": ({1, 2, 3, 4, 5, 6}, .0114, "EV-0031/32/33/34/36/0210"),
    "Rake": ({1, 2, 3, 4}, .065, "EV-0031/33/34/36"),
    "Swipe": (set(range(1, 6)), .03, "Blizzard beta notes. EV-0031/33/34"),
    "Pounce": ({1, 2, 3}, .025, "EV-0033/34/36"),
    "Ferocious Bite": ({1, 2, 3, 4, 5}, .037, "EV-0032/34/36"),
    "Revenge": ({1, 2, 3, 4, 5}, .25, "EV-0048/0203"),
    "Rend": (set(range(1, 7)), .02, "EV-0019/0048/0203"),
    "Thunder Clap": (set(range(1, 7)), .07, "EV-0019/0048/0203"),
    "Garrote": ({6}, .0291 * 1.185, "EV-0086. Per tick, including Blood Splatter duration"),
    "Rupture": ({6}, .01 * 1.175, "EV-0086. Add one tick per point. AP caps at 3. Points 1 and 2 use pre-tuning slopes with measured increase"),
    "Eviscerate": ({8}, .029 * 1.113, "EV-0086"),
}
LANCE = {1: .095, 2: .113, 6: .115}
# The action itself depends on another event. Do not turn a percent of a future
# result into a percent of a character-sheet stat.
FUTURE = {
    "Bane of Havoc": "Needs future damage to other targets. No known source cast at application",
    "Death Mark": "EV-0192. Future physical hits, double bleeds. Native text already provides point caps",
    "Ignite": "Needs future Fire critical damage and rolling pool",
    "Blade Flurry": "Needs triggering melee hit and secondary target",
    "Sweeping Strikes": "Needs the triggering attack and copy rules (EV-0182/0213)",
}
# Names only select exceptional interpretations after the ID inventory exists.
# The raw effect or a reference in the same rank supplies each numeric term.
TRIGGER = {"Shadowguard", "Lightning Shield", "Touch of Weakness", "Holy Shock", "Intercept",
           "Fire Nova", "Inferno", "Frostbrand Weapon", "Seal of Fury", "Searing Totem", "Magma Totem"}
WAVES = {"Blizzard", "Hurricane", "Flamestrike", "Rain of Fire", "Volley", "Consecration",
         "Arcane Missiles", "Hellfire", "Penance"}
PET = {"Firebolt", "Lash of Pain", "Fire Shield", "Health Funnel", "Shadowfiend"}
# 108 = percent spell modifier. Misc 0 targets hits, 22 periodic damage.
# Deliberately omit conditional talents such as Decimation.
PASSIVES = {"Blood Splatter", "Serrated Blades", "Genesis", "Improved Entangling Roots", "Moon and Stars", "Feral Instinct", "Savage Fury",
            "Barrage", "Improved Stings", "Improved Cone of Cold", "Arcane Instability", "Improved Seals",
            "Sacred Arbiter", "Twin Disciplines", "Coup de Grace", "Aggression", "Opportunity",
            "Call of Flame", "Concussion", "Agonizing Flames", "Aftermath", "Shadow Mastery",
            "Improved Bane of Agony", "Improved Drains", "Improved Corruption", "Improved Rend",
            "Improved Revenge", "Dual Wield Specialization", "Trial by Fire", "Improved Lightning Shield", "Elemental Weapons",
            "Improved Shadow Word: Pain", "Nature's Splendor", "Improved Mind Flay", "Darkness", "Searing Light", "Naturalist",
            "Clever Traps"}
# Percent damage done talents that need something: a two-handed weapon in hand (h), no pet (l), or a
# living one (c). Forever's text says all damage of those schools, and WoWSims gives it to all spells.
WHILE = {"Two-Handed Weapon Specialization": "h", "Lone Wolf": "l", "Focused Fire": "c"}
# Buffs that stack, by class: the aura, and the talent and effect of it with the percent for each stack.
STACKS = {"paladin": (20050, "Vengeance", 0), "shaman": (408505, "Maelstrom Weapon", 4)}
# Bonuses from gear to one attack (auras 107 and 108): the spell, how many pieces it takes, and the
# items of build 71619 that count (ItemXItemEffect, ItemSet, and ItemSetSpell). Sets with none are left out.
GEAR = {
    24486: (3, (19605, 19848, 19849, 19957, 20033)),  # Demoniac's Threads
    26110: (5, (21329, 21330, 21331, 21332, 21333)),  # Conqueror's Battlegear
    26113: (5, (21359, 21360, 21361, 21362, 21364)),  # Deathdealer's Embrace
    26116: (3, (21334, 21335, 21336, 21337, 21338)),  # Doomcaller's Attire
    26172: (3, (21410, 21411, 21412)),  # Finery of Infinite Wisdom
    28829: (4, (22504, 22505, 22506, 22507, 22508, 22509, 22510, 22511, 23063)),  # Plagueheart Raiment
    28844: (2, (22416, 22417, 22418, 22419, 22420, 22421, 22422, 22423, 23059)),  # Dreadnaught's Battlegear
    # The PvP chain gloves
    28539: (1, (16463, 16571, 22862, 23279, 272495, 272536, 272715, 272772)),
    1291086: (1, (272435,)),  # Libram of Law
    1309422: (1, (280604,)),  # Rage of the Storm
}
# Buffs from items and the world that raise a whole school's damage. The physical sheet has them.
BUFFS = (430352, 23574, 23576, 1327737, 23734)
# Buffs that raise a whole school's damage (aura 79), by class: the talent whose rank sets the amount
# and the effect of it that does, or none for an amount of the buff's own. The physical sheet has
# them already.
SCHOOL_BUFFS = {
    "warlock": [(18789, None, 0), (18791, None, 0), (25228, None, 0),  # Demonic Sacrifice, Soul Link
                (1293816, "Shadow and Flame", 2), (426311, "Shadow and Flame", 3),
                (23759, "Master Demonologist", 0), (23761, "Master Demonologist", 2)],
}
# Moonkin Form, and the passive with its Arcane and Nature damage.
MOONKIN = (24858, 24905)
COLUMNS = ("Build Push Class ID Name Rank Part Source Effect Model School Base Spread Gain Start Cap "
           "SP AP RAP Count Percent Dagger Weapons Form Combo Extra Check Bonus Tag Mods").split()
Component = namedtuple("Component", COLUMNS)


# The native numeric direct or periodic value can be useful already. Report those
# enhancements separately from formulas or implicit weapon/resource amounts.
FORMULAS = {"Mana Burn", "Feedback", "Retaliation", "Reckoning", "Hack and Slash", "Weaponmaster",
            "Windfury Weapon", "Windfury Totem", "Flametongue Weapon", "Flametongue Totem",
            "Seal of Righteousness", "Touch of the Grave", "Mutilate", "Bloodthirst", "Shield Slam",
            "Death Mark", "Bane of Havoc", "Ignite", "Eye for an Eye", "Deep Wounds", "Blade Flurry",
            "Sweeping Strikes", "Rip", "Rupture", "Eviscerate", "Ferocious Bite", "Garrote",
            "Ice Lance", "Incinerate", "Arcane Wrath", "Lacerate", "Seal of Command"}


def read_inputs(path):
    raw = path.read_bytes() if path else urlopen(URL, timeout=45).read()
    if hashlib.sha256(raw).hexdigest() != SHA256:
        raise ValueError("Unreviewed client snapshot")
    db = json.loads(gzip.decompress(raw))
    for c in CLASSES:
        assert (db["Builds"][c], db["Hotfixes"][c]) == (SOURCE, PUSH)
    return db


def inventory():
    # Freeze the project's independent SkillLineAbility extraction as a cross-check.
    raw = (ROOT / "ForeverPlusPlus/Lib/Generated/ClassSpells.lua").read_bytes()
    # Windows checkouts can have CRLF even when the pinned git blob uses LF.
    assert hashlib.sha256(raw.replace(b"\r\n", b"\n")).hexdigest() == TRAINERS, "Review the trainer input"
    trainers = defaultdict(dict)
    for line in raw.decode().splitlines():
        if match := re.match(r"    ([A-Z]+) = {", line):
            c = match[1].lower()
        if match := re.match(r"        { (\d+), (.*) }, -- (.+)", line):
            rank = re.search(r"rank = (\d+)", match[2])
            trainers[c][int(match[1])] = (match[3], int(rank[1]) if rank else 0)
    assert set(trainers) == set(CLASSES)
    for key, label in sorted(db["Subtexts"].items()):
        if label.startswith("Racial"):
            yield "racial", int(key), get("Names", key), 0, "racial", 0
    for c in CLASSES:
        roots = set(db["SpellDataGroupRoots"][c])
        talents = {t["SpellID"]: t for t in db["TraitNodes"] if t["Class"] == c}
        for i in sorted(roots | trainers[c].keys() | talents.keys()):
            fallback, rank = trainers[c].get(i, ("", 0))
            n = get("Names", i, fallback)
            if match := re.fullmatch(r"Rank (\d+)", get("Subtexts", i, "")):
                rank = int(match[1])
            where = "+".join(k for k, v in (("root", roots), ("skill", trainers[c]), ("trait", talents)) if i in v)
            yield c, i, n, rank, where, talents.get(i, {}).get("MaxRanks", 0)


def get(field, i, default=None):
    return db[field].get(str(i), default)


def effects(i):
    return get("Effects", i, [])


def matches(i, a, e):
    flags = get("ClassOptions", i)
    return flags and get("ClassOptions", a, {}).get("Family") == flags["Family"] and any(
        x & y for x, y in zip(flags["Mask"], e["ClassFlags"]["Mask"]))


def mods(c, i, target, periodic, school, period, model):
    out = []
    if model == "wound":
        definition = trait_by_name["Deep Wounds"]["DefinitionID"]
        curve = get("TraitPoints", definition)["0"]
        assert curve == {"1": 20, "2": 40, "3": 60}
        return "p" + "/".join(map(str, [definition, curve["1"], curve["2"], curve["3"]]))
    # 0 is a hit's damage, 22 a periodic effect's, and 8 every number of the spell.
    percent = (8, 22 if periodic else 0)
    for t in traits.get(c, ()):
        a, definition = t["SpellID"], t["DefinitionID"]
        name = get("Names", a)
        if school != 1 and (name in WHILE or name == "Ranged Weapon Specialization"):
            # Focused Fire's percent is a dummy effect, for the client's code to use.
            e = effects(a)[0]
            assert e["Aura"] == 79 or name == "Focused Fire"
            if (name != "Focused Fire" and not e["Misc"] & school) or (
                    name not in WHILE and get("Equipped", i) != get("Equipped", a)):
                continue
            points = get("TraitPoints", definition, {}).get("0", {})
            curve = [points[str(k)] if points else e["BasePoints"] for k in range(1, t["MaxRanks"] + 1)]
            out.append(WHILE.get(name, "t") + "/".join(map(str, [definition] + curve)))
            continue
        if name not in PASSIVES:
            continue
        for e in effects(a):
            kind = "t"
            if name == "Improved Mind Flay" and get("Names", i) == "Mind Flay":
                kind = "r"
            elif name == "Elemental Weapons" and get("Names", i) == "Windfury Weapon" and e["Index"] == 2:
                kind = "w"
            elif name == "Dual Wield Specialization" and model in ("offnorm", "optional") and e["Aura"] == 122:
                kind = "o"
            elif periodic and e["Aura"] == 107 and e["Misc"] == 1 and matches(target, a, e):
                kind = "d"
            elif e["Aura"] == 108 and e["Misc"] in percent:
                if not matches(target, a, e) and not (name == "Improved Seals" and
                        get("Names", i) in ("Seal of Righteousness", "Seal of Command")):
                    continue
            elif e["Aura"] == 79 and school != 1 and name in ("Searing Light", "Darkness", "Naturalist") and (
                    e["Misc"] & school):
                pass
            else:
                continue
            points = get("TraitPoints", definition, {}).get(str(e["Index"]), {})
            curve = [points[str(k)] if points else e["BasePoints"] for k in range(1, t["MaxRanks"] + 1)]
            assert points or len(curve) == 1
            if kind == "d":
                assert period and all(k % period == 0 for k in curve)
                curve = [k // period for k in curve]
            out.append(kind + "/".join(map(str, [definition] + curve)))
    if get("Names", i) == "Magma Totem":
        t = trait_by_name["Trial by Fire"]
        curve = get("TraitPoints", t["DefinitionID"])["2"]
        interval = next(e["PeriodMs"] for j in references(i) for e in effects(j) if e["PeriodMs"])
        assert all(v % interval == 0 for v in curve.values())
        out.append("d" + "/".join(map(str, [t["DefinitionID"]] +
                   [curve[str(k)] // interval for k in range(1, t["MaxRanks"] + 1)])))
    if get("Names", i) in ("Holy Strike", "Seal of Command"):
        out.extend(f"a{j}/0" for j in sorted(db["SpellDataGroupRoots"]["paladin"])
                   if get("Names", j) == "Seal of the Crusader")
    if school != 1 and model != "wind":
        # Percent damage done by school. The physical sheet already includes such effects.
        for a in (10060, 15473, 642, 1020):
            for e in effects(a):
                # Power Infusion repeats its effects for the priest and the target. One aura, one bonus.
                if f"a{a}/{e['BasePoints']}" in out:
                    continue
                if e["Aura"] == 79 and e["Misc"] & school and (a != 15473 or c == "priest") and (
                        a not in (642, 1020) or c == "paladin"):
                    out.append(f"a{a}/{e['BasePoints']}")
        for a, name, index in SCHOOL_BUFFS.get(c, ()):
            e, = [e for e in effects(a) if e["Aura"] == 79]
            if e["Misc"] & school and name:
                t = trait_by_name[name]
                curve = get("TraitPoints", t["DefinitionID"])[str(index)]
                out.append("/".join(map(str, [f"b{a}", t["DefinitionID"]] +
                           [curve[str(k)] for k in range(1, t["MaxRanks"] + 1)])))
            elif e["Misc"] & school:
                out.append(f"a{a}/{e['BasePoints']}")
        if c == "paladin" and school == 2:
            out.append(stacks(c))
        if c == "druid":
            form, = [e["Misc"] for e in effects(MOONKIN[0]) if e["Aura"] == 36]
            bonus, = [e for e in effects(MOONKIN[1]) if e["Aura"] == 79]
            if bonus["Misc"] & school:
                out.append(f"f{form}/{bonus['BasePoints']}")
    if c == "shaman" and any(e["Aura"] == 108 and e["Misc"] in percent and matches(target, STACKS[c][0], e)
                             for e in effects(STACKS[c][0])):
        out.append(stacks(c))
    for a, (pieces, items) in GEAR.items():
        for e in effects(a):
            flat = e["Aura"] == 107 and e["Misc"] == 0 and not periodic
            if (flat or e["Aura"] == 108 and e["Misc"] in percent) and matches(target, a, e):
                out.append(("g" if flat else "i") + "/".join(map(str, (e["BasePoints"], pieces) + items)))
    for a in auras[c]:
        for e in effects(a):
            if e["Aura"] == 108 and e["Misc"] in percent and matches(target, a, e):
                if a == 415407:
                    t = trait_by_name["Rapid Killing"]
                    curve = get("TraitPoints", t["DefinitionID"])["1"]
                    out.append(f"b{a}/{t['DefinitionID']}/{curve['1']}/{curve['2']}")
                else:
                    out.append(f"a{a}/{e['BasePoints']}")
    return "|".join(out)


# A buff with a percent for each of its stacks, by its talent's rank.
def stacks(c):
    a, name, index = STACKS[c]
    assert get("AuraOptions", a)["MaxStack"] == 5
    t = trait_by_name[name]
    curve = get("TraitPoints", t["DefinitionID"])[str(index)]
    return "/".join(map(str, [f"s{a}", t["DefinitionID"]] + [curve[str(k)] for k in range(1, t["MaxRanks"] + 1)]))


def ticks(i, e):
    duration = get("Misc", i)["DurationMs"]
    period = e["PeriodMs"]
    assert period > 0 and duration > 0 and duration % period == 0, (i, duration, period)
    return duration // period


def references(i):
    return list(dict.fromkeys(map(int, re.findall(r"\$(\d+)[a-zA-Z]", get("Descriptions", i, "")))))


def classify(c, i, n, rank, where):
    rows = []
    text = get("Descriptions", i, "")
    fx = effects(i)
    refs = references(i)
    hits = [e for e in fx if e["Type"] in DIRECT]
    dots = [e for e in fx if e["Aura"] in DOT]
    weapons = [e for e in fx if e["Type"] in WEAPON]
    note = "Client effect"
    tag = ""
    check = bonus = 0
    typ = "hybrid" if (hits and dots) or n in ("Flamestrike", "Explosive Trap") else (
        "periodic" if dots or n in WAVES or n == "Pounce" else "direct")

    def result(status, reason, kind=None):
        return status, kind or typ, reason, rows

    def outside(reason):
        return result("out", reason, "-")

    def unresolved(reason):
        return result("unsupported", reason)

    def first(j, condition):
        return next(e for e in effects(j) if condition(e))

    def ref_hit():
        return next(e for j in refs for e in effects(j) if e["Type"] in DIRECT)

    def part(e, model="spell", count=1, percent=100, dagger=0,
             ap=0, rap=0, sp=None, combo=0, extra=0, periodic=False, base=None):
        j = e["SpellID"]
        level = get("Levels", j, {})
        school = get("Misc", j)["School"]
        is_weapon = e["Type"] in WEAPON
        if sp is None:
            sp = e["SPCoef"] if school != 1 and not is_weapon else 0
        if base is None:
            base = 0 if e["Type"] == 31 else e["BasePoints"]
        assert not e["APCoef"] and not (e["PointsPerResource"] and not combo), (i, e["Index"])
        form = get("Shapeshift", i, {}).get("Mask", 0) if c == "druid" and school == 1 else 0
        mask = get("Equipped", i, {}).get("Subclass", 0) if is_weapon else 0
        rows.append(Component(BUILD, PUSH, c, i, n, rank, len(rows)+1, j, e["Index"]+1, model,
                     SCHOOLS[school], base, e["Variance"]/2, e["PPL"], level.get("BaseLevel", 0),
                     level.get("MaxLevel", 0), sp, ap, rap, count, percent, dagger, mask, form,
                     combo, extra, check, bonus, tag, mods(c, i, j, periodic, school, e["PeriodMs"], model)))

    if not text:
        if "Poison" in n and "skill" in where:
            return outside("Poison crafting or item effect. No independent player damage cast in source")
        return outside("Internal effect or no player description" if fx else "No client effect in dump. See skill-line name")
    if n in PET or any(e["Type"] == 36 for e in fx):
        return outside("Pet action, pet training or self cost")
    if n in ("Penance", "Holy Shock") and fx[0]["Type"] == 10:
        return outside("Heal payload")
    if n in ("Hellfire Effect", "Felfire") or (n in TRIGGER | {"Penance", "Immolation Trap"} and (hits or dots)):
        return outside("Payload, not the player cast")
    if n == "Raptor Strike" and not get("Levels", i, {}).get("BaseLevel"):
        return outside("Secondary payload or alternate rank without a player learn path")
    if n in ("Lightning Bolt", "Chain Lightning") and not get("Powers", i):
        return outside("Overload payload included under the matching player cast")
    if "skill" not in where and "trait" not in where and rank and any(
            k != i and "skill" in w for k, w in by_rank[c, n, rank]):
        return outside("Alternate/internal copy of a skill rank. No independent player learn path")
    if "Poison" in n and (dots or hits):
        return outside("Poison item payload, not the recipe")
    if n in ("Lightning Overload", "Lacerating Strikes"):
        return result("attached", "Separate proc estimate on each eligible source ability when talented", "proc")
    if n in FUTURE:
        typ = "finisher" if n == "Death Mark" else "proc"
        return unresolved(FUTURE[n])
    if n == "Sniper Shot":
        return unresolved("EV-0068 and Hunter Wiki. No observed normalization, ammo or bonus across speeds")
    if n == "Immolation Trap":
        typ = "periodic"
        j = refs[0]
        e = first(j, lambda e: e["Aura"] in DOT)
        assert not e["APCoef"] and ticks(j, e) == 5
        return unresolved(f"Payload {j}, 5 x {e['BasePoints']}. Hunter Wiki and MythicSim disagree on AP source and share")
    if n == "Revenge" and rank == 6:
        assert "$<APRatio>*$apm" in text
        return unresolved("Native AP range. EV-0203/0204 lack measured rank 6 slope for stance and talent adjustment")
    if (n == "Lacerate" and c == "hunter") or n == "Black Arrow":
        return result("unconfirmed", "No trait or verified acquisition. TrainerSpells excludes sale. Need book and cast proof")
    if n == "Hammer of the Righteous":
        return result("unconfirmed", "Rune record without Forever acquisition. Need book, cast and weapon DPS evidence")
    if n == "Deep Wounds":
        typ = "proc"
        note = "EV-0139. One fresh proc per crit from raw weapon mean, bounds across hands. No rolling pool"
        part(fx[0], "wound", sp=0)
    elif n == "Eye for an Eye":
        typ, tag = "proc", "limit"
        note = "Native 50% max health ceiling only. Actual reflection needs the incoming critical hit"
        cap = int(re.search(r"will not exceed (\d+)%", text)[1])
        assert cap == 50
        part(fx[0], "reflect", base=0, sp=0, extra=cap/100)
    elif n == "Touch of the Grave":
        typ, tag = "proc", "limit"
        note = "EV-0022. Maximum drain based on player health. Healing excluded"
        part(fx[0], "health", extra=fx[0]["BasePoints"]/100)
    elif n in ("Hack and Slash", "Weaponmaster"):
        typ = "proc"
        note = "Extra main-hand swing when a qualifying sword or axe triggers"
        part(fx[0], "axe" if n == "Hack and Slash" else "sword", base=0, sp=0)
    elif n in ("Mana Burn", "Feedback"):
        typ, tag = ("proc" if n == "Feedback" else "conditional"), "limit"
        note = "Full drain. Effect 62 times Amplitude. Requires sufficient enemy mana"
        drain = first(refs[0] if n == "Feedback" else i, lambda e: e["Type"] == 62)
        part(drain, "drain", extra=drain["Amplitude"])
    elif n == "Judgement":
        typ = "conditional"
        note = "Active damaging seal by aura ID. Command includes incapacitated alternative"
        for seal in sorted(db["SpellDataGroupRoots"][c]):
            if get("Names", seal) not in ("Seal of Command", "Seal of Fury", "Seal of Righteousness"):
                continue
            desc = get("Descriptions", seal, "")
            if "Unleashing" not in desc:
                continue
            judge = int(re.search(r"\$(?:/2;)?(\d+)s1", desc.split("Unleashing")[1])[1])
            part(first(judge, lambda e: e["Type"] in DIRECT),
                 "command" if get("Names", seal) == "Seal of Command" else "judge", extra=seal)
        assert len(rows) == 20, len(rows)
    elif n in FITS:
        ranks, share, note = FITS[n]
        if n in ("Ferocious Bite", "Rip", "Eviscerate", "Rupture"):
            typ = "finisher"
        if rank not in ranks:
            return unresolved(f"Need measured rank {rank} AP share. Evidence covers other ranks only ({note})")
        if typ == "finisher":
            e = fx[0]
            part(e, {"Ferocious Bite": "bite", "Rip": "rip", "Eviscerate": "finish", "Rupture": "rupture"}[n],
                 ticks(i, e) if dots else 1, ap=share, combo=e["PointsPerResource"],
                 extra=fx[1]["BasePoints"]/100 if n == "Ferocious Bite" else 0, periodic=bool(dots))
        else:
            if n == "Pounce":
                dots = [first(refs[0], lambda e: e["Aura"] in DOT)]
            for e in hits + dots:
                part(e, "floor" if n in ("Revenge", "Thunder Clap") else "spell",
                     ticks(e["SpellID"], e) if e in dots else 1, ap=share, periodic=e in dots)
    elif n == "Shield Slam":
        if rank != 1:
            return unresolved("Block value multiplier measured only at rank 1 (EV-0004). Need higher-rank logs")
        note = "EV-0004. Twice current block value"
        part(hits[0], "shield", extra=2)
    elif n == "Execute":
        note = "ChainAmp times ten per extra rage. EV-0272"
        typ = "finisher"
        part(fx[0], "rage", extra=round(fx[0]["ChainAmp"] * 10, 5))
    elif n == "Bloodthirst":
        note = "Blizzard beta notes and rank description. Flat plus percent melee AP"
        check = fx[1]["BasePoints"]
        part(hits[0], "ap", ap=check / 100)
    elif n == "Lacerate":
        typ, tag = "hybrid", "first"
        check = fx[1]["BasePoints"]
        note = "EV-0033/0040. First application including hit and full bleed"
        part(fx[1], "form", percent=check, base=0)
        part(dots[0], count=ticks(i, dots[0]), periodic=True)
    elif n == "Mutilate":
        note = "Linked hand strikes and poisoned alternative. EV-0223"
        typ, tag = "conditional", "poison"
        bonus = fx[3]["BasePoints"]
        for index, hand in ((1, "norm"), (2, "offnorm")):
            j = fx[index]["TriggerID"]
            flat, pct = effects(j)[:2]
            assert flat["Type"] == 121 and pct["Type"] == 31
            check = pct["BasePoints"]
            part(flat, hand, percent=check)
    elif n == "Seal of Command":
        typ = "proc"
        e = first(refs[0], lambda e: e["Type"] == 31)
        check = e["BasePoints"]
        part(e, "holy", percent=check, sp=e["SPCoef"])
        note = "EV-0061. One proc. Native judgement remains separate"
    elif n == "Seal of Righteousness":
        typ = "proc"
        if rank > 6:
            return unresolved("EV-0059 identifies ranks 1-6. Need hand and SP tests, especially absent rank 8 seal SP")
        assert abs(fx[0]["SPCoef"] - .1) < .00001
        note = "EV-0059. Hand and SP fit. Ranks 5-6 have fast one-hand observations only"
        part(fx[0], "seal", sp=fx[0]["SPCoef"])
    elif n in ("Windfury Weapon", "Windfury Totem", "Flametongue Weapon", "Flametongue Totem"):
        typ = "proc"
        if "Windfury" in n:
            ref = effects(refs[0])
            imbue = n == "Windfury Weapon"
            note = "EV-0012. Extra main-hand swings on player"
            part(fx[0], "wind", base=0, count=ref[1]["BasePoints"] if imbue else 1,
                 extra=ref[0 if imbue else 1]["BasePoints"])
        else:
            note = "Weapon speed times linked dummy over 100 plus linked proc"
            per_speed = effects(refs[-1 if n.endswith("Totem") else 0])[0]
            if n.endswith("Totem"):
                note = "EV-0013 and sim/core/buffs/drivers.go. Own main-hand proc"
                part(per_speed, "fire", base=0, extra=per_speed["BasePoints"]/100)
            else:
                part(ref_hit(), "fire", extra=per_speed["BasePoints"]/100)
    elif n in ("Retaliation", "Reckoning"):
        typ = "proc"
        part(effects(20240)[0] if n == "Retaliation" else fx[0], "main", base=0)
        note = "One main-hand counter or stored swing"
    elif weapons:
        note = "Weapon roll by effect type and hand. See docs/damage-estimates.md"
        pct = next((e["BasePoints"] for e in weapons if e["Type"] == 31), 100)
        flat = next((e for e in weapons if e["Type"] != 31), weapons[0])
        hand = "norm" if flat["Type"] == 121 else "main"
        if c == "druid":
            hand = "form"
        if n in ("Auto Shot", "Scatter Shot"):
            hand = "ranged"
        if n in ("Aimed Shot", "Multi-Shot"):
            assert flat["Type"] == 121 and not flat["APCoef"]
            hand, tag = "shot", "base"
            note = "Hunter Wiki ca7c415. Normalized RAP and client flat only. EV-0068 residual excluded"
        if n == "Shank":
            hand = "off"
        if n == "Holy Strike":
            hand = "holynorm"
        if n == "Spearing Strike":
            typ, tag, bonus = "conditional", "special", fx[2]["BasePoints"] * 100
        if any(e["Type"] == 31 for e in weapons):
            check = pct
        dagger = fx[3 if n == "Ghostly Strike" else 4]["BasePoints"] if n in ("Ghostly Strike", "Hemorrhage") else 0
        part(flat, hand, percent=pct, dagger=dagger, sp=flat["SPCoef"] if hand == "holynorm" else 0)
        if n == "Whirlwind":
            part(flat, "optional")
    elif n in WAVES:
        note = "Linked damage effect and channel or area period"
        wave = ref_hit()
        channel = next(j for j in refs if any(e["Aura"] == 23 for e in effects(j))) if n == "Penance" else i
        timer = first(channel, lambda e: e["Aura"] in (23, 226))
        count = ticks(channel, timer) + int(n == "Penance")
        if n == "Flamestrike":
            part(hits[0])
        if n == "Consecration":
            tag = "first"
        part(wave, count=count, rap=fx[0]["SPCoef"] if n == "Volley" else 0)
        if n == "Consecration":
            part(effects(wave["SpellID"])[1], count=count)
    elif n == "Explosive Trap":
        note = "EV-0068 family fit. Initial hit plus full burn"
        part(ref_hit(), "trap", rap=.1, sp=0)
        e = next(e for j in refs for e in effects(j) if e["Aura"] in DOT)
        part(e, count=ticks(e["SpellID"], e), sp=0, periodic=True)
    elif n == "Magma Totem":
        typ = "periodic"
        note = "EV-0181. All pulses including expiry"
        timer = next(e for j in refs for e in effects(j) if e["PeriodMs"])
        part(ref_hit(), count=ticks(i, timer))
    elif n in TRIGGER:
        note = "Description links to the triggered damage effect"
        if n not in ("Holy Shock", "Intercept", "Fire Nova", "Inferno"):
            typ = "proc"
        part(ref_hit())
    elif n in ("Thorns", "Retribution Aura"):
        typ, note = "proc", "Blizzard beta notes. Six percent SP, EV-0141 cross-check"
        part(fx[0], "floor", sp=.06)
    elif n == "Holy Shield":
        typ = "proc"
        part(first(i, lambda e: e["Aura"] == 43))
    elif n in ("Victory Rush", "Summon Hawk"):
        return result("native-scaled", "Description already evaluates AP directly")
    elif n in ("Serpent Sting", "Arcane Shot"):
        note = "EV-0068 family fit. RAP, no SP" if hits else "Blizzard beta notes and EV-0068. RAP per tick"
        e = (dots or hits)[0]
        part(e, count=ticks(i, e) if dots else 1, rap=.05 if dots else .105, sp=0, periodic=bool(dots))
    elif hits or dots:
        if n in ("Ice Lance", "Incinerate"):
            typ, tag = "conditional", "frozen" if n == "Ice Lance" else "immolate"
            check = bonus = fx[1]["BasePoints"]
            if n == "Ice Lance":
                note = "EV-0171/0237. SP added after spread"
                if rank not in LANCE:
                    assert not hits[0]["SPCoef"]
                    note = "Only at zero Frost SP. Frozen bonus from client. EV-0171/0237 lack this rank's SP slope"
        if n == "Arcane Wrath":
            check = fx[1]["BasePoints"]
        for e in hits + dots:
            periodic = e in dots
            part(e, {"Ice Lance": "ice" if rank in LANCE else "icezero", "Arcane Wrath": "mana"}.get(n, "spell"),
                 ticks(i, e) if periodic else 1, sp=LANCE.get(rank, 0) if n == "Ice Lance" else None,
                 extra=check/100 if n == "Arcane Wrath" else 0, periodic=periodic)
        if n == "Wrack":
            note = "Channel only. Extra ticks of existing effects need their remaining states"
        if n == "Bane of Agony":
            note = "Full duration only. Uneven tick weights total the base tick count"
    else:
        return outside("No player damage component identified")
    if n in ("Chain Lightning", "Lightning Bolt"):
        triggered = [j for j, _ in by_rank[c, n, rank] if not get("Powers", j)]
        assert len(triggered) == 1 and not get("Powers", triggered[0])
        part(effects(triggered[0])[0], "overload", extra=trait_by_name["Lightning Overload"]["DefinitionID"])
        note = "EV-0137. First target with separate triggered hit when talented"
    if n == "Mongoose Bite":
        t = trait_by_name["Lacerating Strikes"]
        part(flat, "bleed", percent=effects(t["SpellID"])[0]["BasePoints"], extra=t["DefinitionID"])
        note = "Separate potential full bleed from this noncritical bite when talented"
    if typ == "proc" and not tag:
        tag = "proc"
    if (typ in ("hybrid", "periodic") or any(r.Count > 1 for r in rows)) and not tag:
        tag = "total"
    rows = [row._replace(Tag=tag) for row in rows]
    first_part = rows[0]
    if (len(rows) == 1 and first_part.Model == "spell" and first_part.Count == 1
            and not (first_part.SP or first_part.AP or first_part.RAP)
            and not any(m.startswith("t") for m in first_part.Mods.split("|"))):
        rows.clear()
        return result("native-fixed", "Numeric damage already shown. No verified extra term")
    return result("estimate", note)


def single_cast_candidates(audit):
    # Review entire families, including formula ranks which must veto a mixed pull.
    # Restrict to one direct hostile target effect and no periodic or triggered payload.
    families = {"Sniper Shot": "ranged", "Shield Slam": "block", "Eviscerate": "combo", "Ice Lance": "frost"}
    incoming = {e["TriggerID"] for group in db["Effects"].values() for e in group}
    result = []
    for row in audit:
        i, name, rank, status, scope = row[3], row[4], row[5], row[11], row[-1]
        if name not in families or status not in ("unsupported", "estimate"):
            continue
        fx = effects(i)
        assert rank > 0 and i not in incoming
        assert not any(e["TriggerID"] or e["PeriodMs"] or e["Aura"] in DOT for e in fx)
        assert all(e["Type"] in (2, 3, 6, 38, 121) for e in fx)
        hit, = [e for e in fx if e["Type"] in (2, 121)]
        assert hit["Target"] == [6, 0] and not (hit["ChainTargets"] or hit["RadiusMax"] or hit["RadiusMin"])
        result.append([BUILD, PUSH, i, name, rank, families[name], int(scope in ("measure", "zero-SP"))])
    assert len(result) == 22 and sum(r[-1] for r in result) == 17
    return sorted(result, key=lambda r: r[2])


def write_csv(path, header, rows):
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(header)
        for row in rows:
            assert len(row) == len(header)
            writer.writerow([format(x, ".9g") if isinstance(x, float) else x for x in row])


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run without -O to keep the extraction checks enabled")
    TERMS = set("Base Spread Gain SP AP RAP Percent Dagger Combo Extra Bonus".split())
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path, nargs="?")
    parser.add_argument("--audit", type=Path)
    parser.add_argument("--output", type=Path, default=Path(__file__).with_name("damage.csv"))
    args = parser.parse_args()
    db = read_inputs(args.snapshot)
    source = list(inventory())
    by_rank = defaultdict(list)
    traits = {c: [t for t in db["TraitNodes"] if t["Class"] == c] for c in CLASSES}
    trait_by_name = {get("Names", t["SpellID"]): t for t in db["TraitNodes"]}
    auras = defaultdict(list, rogue=[1259812], warrior=[1259813], hunter=[415407],
                         priest=[1259823], warlock=[1259821, 18288],
                         mage=[12042, 1259817, 1326891] + [i for i in sorted(db["SpellDataGroupRoots"]["mage"]) if get("Names", i) == "Ice Barrier"])
    for c, i, n, rank, where, _ in source:
        by_rank[c, n, rank].append((i, where))
    audit, data, counts = [], [], defaultdict(Counter)
    for c, i, n, rank, where, max_rank in source:
        try:
            status, kind, reason, rows = classify(c, i, n, rank, where)
        except Exception as error:
            raise ValueError((c, i, n, rank)) from error
        assert bool(rows) == (status == "estimate")
        counts[c][status] += 1
        shape = " ".join(f"{e['Index']+1}={e['Type']}/{e['Aura']}" for e in effects(i))
        separator = " or " if n == "Judgement" else " + "
        models = separator.join(f"{r.Model}({r.Source}.{r.Effect}) x{r.Count}" for r in rows)
        inputs = separator.join(" ".join(f"{key}={value:.7g}" for key, value in r._asdict().items()
                                  if key in TERMS and value and not (key == "Percent" and value == 100))
                                or "sheet" for r in rows)
        display = "-"
        if status in ("estimate", "unsupported"):
            display = "numeric-base"
            if (any(e["Type"] in WEAPON for e in effects(i)) or any(r.Check for r in rows)
                    or kind in ("conditional", "finisher") or n in FORMULAS):
                display = "formula"
        scope = status
        if status == "estimate":
            scope = {"shot": "base-only", "icezero": "zero-SP", "reflect": "cap-only",
                     "wound": "fresh-proc"}.get(rows[0].Model, "standard")
        elif status == "unsupported":
            scope = "future" if n in FUTURE else "measure"
        audit.append([BUILD, PUSH, c, i, n, rank, max_rank, where, shape, kind, display, status,
                      models, inputs, reason, scope])
        data.extend(rows)
    assert len(source) == len(set((c, i) for c, i, *_ in source))
    assert len({r.ID for r in data}) == sum(t["estimate"] for t in counts.values())
    assert {(r.Class, r.ID, r.Rank) for r in data} == {
        (row[2], row[3], row[5]) for row in audit if row[11] == "estimate"}
    assert {r.Class for r in data} == set(CLASSES + ["racial"])
    # Freeze the audit as a test oracle for this pin. Review deltas when refreshing.
    for c, size, covered in zip(CLASSES + ["racial"],
                                (285, 450, 257, 262, 332, 219, 264, 325, 193, 7),
                                (97, 49, 103, 58, 93, 35, 76, 81, 59, 2)):
        assert (sum(counts[c].values()), counts[c]["estimate"]) == (size, covered), c
    assert Counter(row[-1] for row in audit if row[11] in ("estimate", "unsupported", "unconfirmed")) == {
        "standard": 641, "base-only": 7, "zero-SP": 3, "fresh-proc": 1, "cap-only": 1,
        "measure": 34, "future": 8, "unconfirmed": 7,
    }
    buffs = []
    for a in sorted(BUFFS):
        e, = [e for e in effects(a) if e["Aura"] == 79]
        buffs.append([BUILD, PUSH, a, get("Names", a), e["Misc"], e["BasePoints"]])
    write_csv(args.output.with_name(args.output.stem + "-buffs.csv"),
              "Build Push ID Name Schools Percent".split(), buffs)
    singles = single_cast_candidates(audit)
    write_csv(args.output.with_name(args.output.stem + "-singles.csv"),
              "Build Push ID Name Rank Kind Eligible".split(), singles)
    write_csv(args.output, COLUMNS, sorted(data, key=lambda r: (r.ID, r.Part)))
    if args.audit:
        write_csv(args.audit, ("Build Push Class ID Name Rank TraitMax Origin Effects Kind Display Status Components Terms Evidence Scope").split(), audit)
    for c in CLASSES + ["racial"]:
        print(c, sum(counts[c].values()), dict(counts[c]))
