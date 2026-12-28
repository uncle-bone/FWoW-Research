"""The items of WoWSims' own database (assets/database/db.json of its repository): who can wear them, where they come
from, and which are the same item sold to the other faction. gear.py takes its candidates from here.

An item counts when the game has it now (phase 1), it is rare or better, item level 45 or more, with a known source and
fixed stats (no random "of the ..." suffix). One a raid drops is a raid item of that raid, never pre-raid.
"""
import json
import os
import re

MIN_ILVL = 45
RAID_ZONES = {16871: 'barrow', 16597: 'hyjal', 2159: 'onyxia'}  # AreaTable id -> raid id of data/raids.json
RAID = 2  # InstanceType
CLASS = {'warrior': 1, 'paladin': 2, 'hunter': 3, 'rogue': 4, 'priest': 5, 'shaman': 7, 'mage': 8, 'warlock': 9, 'druid': 11}
SLOTS = {1: 'head', 2: 'neck', 3: 'shoulders', 4: 'back', 5: 'chest', 6: 'wrists', 7: 'hands', 8: 'waist', 9: 'legs',
         10: 'feet', 11: 'rings', 12: 'trinkets', 14: 'ranged'}
MAIN, ONE, OFF, TWO = 1, 2, 3, 4  # HandType
PROF = {1: 'Alchemy', 2: 'Blacksmithing', 3: 'Enchanting', 4: 'Engineering', 5: 'Herbalism', 6: 'Inscription',
        8: 'Leatherworking', 9: 'Mining', 10: 'Skinning', 11: 'Tailoring'}
REP = {5: 'Friendly', 6: 'Honored', 7: 'Revered', 8: 'Exalted'}


def kind(x):
    """The slot kind gear.py swaps the item in."""
    if x.get('type') != 13:
        return SLOTS.get(x.get('type'))
    if x.get('weaponType') == 7:
        return 'shield'
    return {MAIN: 'mainonly', ONE: 'mainhand', OFF: 'offhand', TWO: 'twohand'}.get(x.get('handType'))


class ItemDB:
    def __init__(self, root, raids):
        """root: a WoWSims checkout with assets/database, proto and ui/sim/player/classes."""
        w = json.load(open(os.path.join(root, 'assets', 'database', 'db.json'), encoding='utf-8'))
        self.items = {x['id']: x for x in w['items']}
        self.zones = {z['id']: z['name'] for z in w['zones']}
        self.npcs = {n['id']: n['name'] for n in w['npcs']}
        self.factions = {f['id']: f['name'] for f in w['factions']}
        self.raid_zones = {z['id'] for z in w['zones'] if z.get('instanceType') == RAID} | set(RAID_ZONES)
        self.bosses = {r['id']: r['bosses'] for r in raids['raids']}
        self._rules(root)
        # the same item for the other faction: equal in everything but the name
        same = {}
        for x in w['items']:
            f = self.faction(x)
            if f and self.eligible(x):
                same.setdefault(self.key(x), {}).setdefault(f, x['id'])
        self.twin = {}
        for v in same.values():
            if len(v) == 2:
                self.twin[v[1]], self.twin[v[2]] = v[2], v[1]

    def same(self, i):
        """One id for an item and its other-faction twin."""
        return min(i, self.twin.get(i, i)) if i else i

    def _rules(self, root):
        """What each class can equip, from the tables WoWSims generates off the game files."""
        enums = open(os.path.join(root, 'proto', 'common.proto'), encoding='utf-8').read()
        num = {k: int(v) for k, v in re.findall(r'^\s*(\w+)\s*=\s*(\d+);', enums, re.M)}
        ts = open(os.path.join(root, 'ui', 'sim', 'player', 'classes', 'capabilities_auto_gen.ts'), encoding='utf-8').read()

        def table(name):
            body = re.search(r'export const %s\b.*?= \{\n(.*?)\n\};' % name, ts, re.S).group(1)
            return {num[c]: v for c, v in re.findall(r'\[Class\.(\w+)\]: \[(.*)\],', body)}
        self.armor = {c: {num[t] for t in re.findall(r'ArmorType\.(\w+)', v)} for c, v in table('CLASS_ARMOR_TYPES').items()}
        self.ranged = {c: {num[t] for t in re.findall(r'RangedWeaponType\.(\w+)', v)} for c, v in table('CLASS_RANGED_WEAPON_TYPES').items()}
        self.weapon = {c: {num[t]: two == 'true' for t, two in re.findall(r'WeaponType\.(\w+), canUseTwoHand: (\w+)', v)}
                       for c, v in table('CLASS_WEAPON_TYPES').items()}

    @staticmethod
    def ilvl(x):
        return max((o.get('ilvl', 0) for o in x.get('scalingOptions', {}).values()), default=0)

    @staticmethod
    def key(x):
        return json.dumps([x.get(k) for k in ('type', 'armorType', 'weaponType', 'handType', 'rangedWeaponType', 'weaponSpeed',
                                              'classAllowlist', 'scalingOptions', 'itemEffects', 'reqLvl', 'quality')], sort_keys=True)

    def eligible(self, x):
        return bool(kind(x) and x.get('phase') == 1 and x.get('quality', 0) >= 3 and x.get('sources')
                    and not x.get('randomSuffixOptions') and self.ilvl(x) >= MIN_ILVL)

    @staticmethod
    def faction(x):
        """1 Alliance, 2 Horde, 0 both: the only side that can get the item."""
        if x.get('factionRestriction'):
            return x['factionRestriction']
        f = {(list(s.values())[0] or {}).get('faction') or (list(s.values())[0] or {}).get('factionId') or 0
             for s in x.get('sources', []) if s != {'pvp': {}}}  # an empty pvp only marks what a vendor sells for honor
        return f.pop() if len(f) == 1 else 0

    def usable(self, x, cls):
        """Can the class wear it?"""
        c = CLASS[cls]
        if x.get('classAllowlist') and c not in x['classAllowlist']:
            return False
        if x['type'] == 13:
            two = self.weapon[c].get(x.get('weaponType'))
            return two is not None and (two or x.get('handType') != TWO)
        if x['type'] == 14:
            return x.get('rangedWeaponType') in self.ranged[c]
        return x['type'] == 4 or not x.get('armorType') or x['armorType'] in self.armor[c]

    def raid(self, i):
        """[raid id, boss index or -1, slot kind, item level, who drops it] when a raid drops the item. The raid id is
        None for a raid the site does not cover."""
        x = self.items.get(i)
        for s in (x or {}).get('sources', []):
            d = s.get('drop') or {}
            if d.get('zoneId') in self.raid_zones:
                r = RAID_ZONES.get(d['zoneId'])
                who = self.npcs.get(d.get('npcId')) or d.get('otherName') or ''
                b = self.bosses.get(r, [])
                at = next((n for n, name in enumerate(b) if who and (name == who or name.startswith(who + ' '))), -1)
                return [r, at, kind(x), self.ilvl(x), b[at] if at >= 0 else who]
        return None

    def candidates(self, cls):
        """(id, slot kind, raid id or '') of every item the class can wear; one of each pair of faction twins and one of
        each group of identical items. Items of a raid the site does not cover are left out."""
        out, seen = [], set()
        for i in sorted(self.items):
            x = self.items[i]
            if not self.eligible(x) or not self.usable(x, cls):
                continue
            r = self.raid(i)
            if r and not r[0]:
                continue
            k = (self.key(x), r and r[0])
            if k in seen or (self.faction(x) == 2 and i in self.twin):
                continue
            seen.add(k)
            out.append((i, kind(x), r[0] if r else ''))
        return out

    def source(self, i):
        """Where to get it, for the addon: {t, n, id, z}, with `f` for one faction only and `twin` for the other's."""
        x = self.items.get(i)
        if not x:
            return None
        out = {}
        r = self.raid(i)
        by = {}
        for s in x.get('sources', []):
            for k, v in s.items():
                by.setdefault(k, []).append(v)
        zone = lambda z: self.zones.get(z or 0, '')  # noqa: E731
        if r and r[0]:
            out = {'t': 'raid', 'raid': r[0], 'boss': r[1], 'slot': r[2], 'ilvl': r[3], 'n': r[4]}
        elif 'quest' in by:
            q = by['quest'][0]
            out = {'t': 'quest', 'n': q.get('name', ''), 'id': q['id'], 'z': zone(q.get('zoneId'))}
        elif 'crafted' in by:
            out = {'t': 'craft', 'n': PROF.get(by['crafted'][0].get('profession'), '')}
        elif 'rep' in by:
            p = by['rep'][0]
            n = self.factions.get(p.get('repFactionId'), '')
            out = {'t': 'rep', 'n': n + (' (%s)' % REP[p['repLevel']] if p.get('repLevel') in REP else '')}
        elif any(d.get('npcId') for d in by.get('drop', [])):
            d = next(d for d in by['drop'] if d.get('npcId'))
            out = {'t': 'npc', 'n': self.npcs.get(d['npcId'], ''), 'id': d['npcId'], 'z': zone(d.get('zoneId'))}
        elif 'soldBy' in by:
            d = by['soldBy'][0]
            out = {'t': 'npc', 'n': d.get('npcName', ''), 'id': d['npcId'], 'z': zone(d.get('zoneId'))}
        elif 'pvp' in by:
            out = {'t': 'pvp', 'n': ''}
        elif 'drop' in by:
            d = by['drop'][0]
            out = {'t': 'text', 'n': d.get('otherName', ''), 'z': zone(d.get('zoneId'))}
        f = self.faction(x)
        if f:
            out['f'] = f
            if i in self.twin:
                out['twin'] = self.twin[i]
        return {k: v for k, v in out.items() if v not in ('', None)}
