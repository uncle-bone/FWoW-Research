"""Build data/raids.json: the raid loot of WoW Forever, and which pieces each spec can use.

    python tools/raids/build_raids.py [--check]

Reads Wowhead's raid loot guides (RAIDS below): every [h3] boss heading followed by an Item / Type / Slot table.
For each item it reads the Wowhead tooltip (stats, item level, class restriction) and keeps it for a spec when:
  - the spec's class can wear or wield it (ARMOR, WEAPONS; "Classes:" on the tooltip wins), and
  - it has at least one stat the spec's kind of play uses (PROFILES).
This is a loot list, not a ranking: Wowhead has no raid BiS guide yet. --check prints the result without writing.
New items get their names (English and Portuguese) and icons in data/items.json, like the pre-BiS.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/guides'))
from wowhead import guide, tooltip  # noqa: E402

OUT = ROOT / 'data/raids.json'
ITEMS = ROOT / 'data/items.json'
RAIDS = [  # key, name, loot guide, heading the boss tables come after
    ('barrow', 'The Barrow Deeps', 'https://www.wowhead.com/forever/guide/raids/barrow-deeps/rewards-loot-item-levels', 'Loot by Boss'),
    ('hyjal', 'Hyjal Summit', 'https://www.wowhead.com/forever/guide/raids/hyjal-summit/rewards-loot-item-levels', 'Loot by Boss'),
    ('onyxia', "Onyxia's Lair", 'https://www.wowhead.com/forever/guide/raids/onyxias-lair-overview', 'Loot & Rewards'),
]
SLOT = {  # the guide's Slot column -> the site's slot keys
    'Head': 'head', 'Neck': 'neck', 'Shoulder': 'shoulders', 'Back': 'back', 'Chest': 'chest', 'Wrist': 'wrists',
    'Hands': 'hands', 'Waist': 'waist', 'Legs': 'legs', 'Feet': 'feet', 'Finger': 'rings', 'Trinket': 'trinkets',
    'One-Hand': 'mainhand', 'Main Hand': 'mainhand', 'Off Hand': 'offhand', 'Two-Hand': 'twohand',
    'Held In Off-hand': 'offhand', 'Shield': 'shield', 'Ranged': 'ranged', 'Thrown': 'ranged', 'Relic': 'relic',
}
ORDER = ['head', 'neck', 'shoulders', 'back', 'chest', 'wrists', 'hands', 'waist', 'legs', 'feet', 'rings',
         'trinkets', 'twohand', 'mainhand', 'offhand', 'shield', 'ranged', 'relic']
ARMOR = {'warrior': 'Plate', 'paladin': 'Plate', 'hunter': 'Mail', 'shaman': 'Mail',
         'rogue': 'Leather', 'druid': 'Leather', 'priest': 'Cloth', 'mage': 'Cloth', 'warlock': 'Cloth'}
CASTER_HAND = {'Dagger', 'Staff', 'Off-hand Frill'}
WEAPONS = {
    'warrior': {'One-Handed Axe', 'One-Handed Mace', 'One-Handed Sword', 'Two-Handed Axe', 'Two-Handed Mace',
                'Two-Handed Sword', 'Polearm', 'Staff', 'Dagger', 'Fist Weapon', 'Bow', 'Gun', 'Crossbow',
                'Thrown Weapon', 'Shield'},
    'paladin': {'One-Handed Axe', 'One-Handed Mace', 'One-Handed Sword', 'Two-Handed Axe', 'Two-Handed Mace',
                'Two-Handed Sword', 'Polearm', 'Shield', 'Libram', 'Off-hand Frill'},
    'hunter': {'One-Handed Axe', 'One-Handed Sword', 'Two-Handed Axe', 'Two-Handed Sword', 'Polearm', 'Staff',
               'Dagger', 'Fist Weapon', 'Bow', 'Gun', 'Crossbow', 'Thrown Weapon'},
    'rogue': {'Dagger', 'Fist Weapon', 'One-Handed Sword', 'One-Handed Mace', 'Bow', 'Gun', 'Crossbow',
              'Thrown Weapon'},
    'shaman': {'One-Handed Axe', 'One-Handed Mace', 'Two-Handed Axe', 'Two-Handed Mace', 'Staff', 'Dagger',
               'Fist Weapon', 'Shield', 'Totem', 'Off-hand Frill'},
    'priest': CASTER_HAND | {'One-Handed Mace', 'Wand'},
    'mage': CASTER_HAND | {'One-Handed Sword', 'Wand'},
    'warlock': CASTER_HAND | {'One-Handed Sword', 'Wand'},
    'druid': {'Dagger', 'Fist Weapon', 'One-Handed Mace', 'Two-Handed Mace', 'Staff', 'Idol', 'Off-hand Frill'},
}
ANY = {'Cloak', 'Ring', 'Amulet', 'Trinket'}
MELEE = {'str', 'agi', 'ap', 'hit', 'crit', 'haste', 'expertise', 'wskill', 'proc'}
RELICS = {'Libram', 'Totem', 'Idol'}  # class-only, their effects name spells: shown to every spec of the class
PROFILES = {  # stats that make a piece worth a look for the spec
    'melee': MELEE, 'feral': (MELEE - {'proc'}) | {'feral_ap'}, 'hunter': {'agi', 'ap', 'rap', 'hit', 'crit', 'haste', 'proc'},
    'caster': {'sd', 'spellhit', 'spellcrit'}, 'healer': {'heal', 'sd', 'mp5', 'spellcrit'},
    'tank': {'def', 'dodge', 'parry', 'block', 'threat'},
}
SPECS = {  # spec -> profile, plus spell schools whose damage counts
    'warrior-arms': 'melee', 'warrior-fury': 'melee', 'paladin-retribution': 'melee', 'shaman-enhancement': 'melee',
    'rogue-assassination': 'melee', 'rogue-combat': 'melee', 'rogue-subtlety': 'melee', 'druid-feral-dps': 'feral',
    'hunter-beast-mastery': 'hunter', 'hunter-marksmanship': 'hunter', 'hunter-survival': 'hunter',
    'mage-arcane': ('caster', 'arcane'), 'mage-fire': ('caster', 'fire'), 'mage-frost': ('caster', 'frost'),
    'warlock-affliction': ('caster', 'shadow'), 'warlock-demonology': ('caster', 'shadow', 'fire'),
    'warlock-destruction': ('caster', 'fire', 'shadow'), 'priest-shadow': ('caster', 'shadow'),
    'shaman-elemental': ('caster', 'nature'), 'druid-balance': ('caster', 'arcane', 'nature'),
    'priest-holy': 'healer', 'priest-discipline': 'healer', 'paladin-holy': 'healer', 'shaman-restoration': 'healer',
    'druid-restoration': 'healer',
    'warrior-protection': ('tank', 'str', 'hit', 'expertise', 'proc'), 'paladin-protection': ('tank', 'sd', 'str'),
    'druid-feral-tank': ('tank', 'agi', 'feral_ap'), 'shaman-tank': ('tank', 'str', 'agi', 'ap', 'proc'),
}


def stats(text):
    """The stat kinds a tooltip mentions, as PROFILES keys."""
    t = text.lower()
    k = set()
    for stat, key in (('strength', 'str'), ('agility', 'agi'), ('intellect', 'int'), ('spirit', 'spi')):
        if re.search(r'\+\s*\d+\s+' + stat, t):
            k.add(key)
    if re.search(r'attack power in cat, bear', t):
        k.add('feral_ap')
    elif re.search(r'ranged attack power', t):
        k.add('rap')
    elif re.search(r'\d+\s*attack power\.(?! against)|\d+\s*attack power\s*$|\d+ attack power\.', t):
        k.add('ap')
    if re.search(r'chance to hit with (all )?spells|spell hit', t):
        k.add('spellhit')
    elif re.search(r'chance to hit by', t):
        k.add('hit')
    if re.search(r'critical strike with (all )?spells|spell critical', t):
        k.add('spellcrit')
    elif re.search(r'chance to get a critical strike by', t):
        k.add('crit')
    if 'damage and healing done by magical spells' in t or 'spell power' in t:
        k.add('sd')
    elif re.search(r'healing done by (magical )?spells|healing done by up to', t):
        k.add('heal')
    if 'chance on hit' in t:
        k.add('proc')
    for school in ('arcane', 'fire', 'frost', 'nature', 'shadow'):
        if re.search(school + r' (spells and effects|damage done by)|damage done by ' + school, t):
            k.add('school_' + school)
    for pat, key in ((r'mana (per|every) 5', 'mp5'), (r'defense', 'def'), (r'chance to dodge', 'dodge'), (r'chance to parry', 'parry'),
                     (r'chance to block|block value|\+\s*\d+\s+block', 'block'), (r'threat', 'threat'),
                     (r'expertise|chance to be dodged', 'expertise'), (r'haste', 'haste'),
                     (r'skill \+|skill by', 'wskill')):
        if re.search(pat, t):
            k.add(key)
    return k


def wants(spec):
    p = SPECS[spec]
    p = (p,) if isinstance(p, str) else p
    w = set(PROFILES[p[0]])
    for extra in p[1:]:
        w.add('school_' + extra if extra in ('arcane', 'fire', 'frost', 'nature', 'shadow') else extra)
    return w


DUAL_WIELD = {'warrior', 'rogue', 'hunter'}
SHIELD_SPECS = {'warrior-protection', 'paladin-holy', 'paladin-protection', 'shaman-elemental', 'shaman-restoration',
                'shaman-tank'}
PHYSICAL = {'str', 'agi', 'ap', 'rap', 'feral_ap', 'def', 'dodge', 'parry', 'block'}
SPELL = {'sd', 'heal', 'int', 'mp5', 'spellhit', 'spellcrit'}


def fits(spec, x, w):
    """Whether a piece the class can use is worth listing for this spec."""
    if x['slot'] == 'offhand' and x['type'] != 'Off-hand Frill' and spec.split('-')[0] not in DUAL_WIELD:
        return False
    if x['slot'] == 'shield' and spec not in SHIELD_SPECS:
        return False
    kind = (SPECS[spec] if isinstance(SPECS[spec], str) else SPECS[spec][0])
    if x['type'] == 'Off-hand Frill' and kind not in ('caster', 'healer'):
        return False
    if x['type'] == 'Token' or x['type'] in RELICS:  # no stats: the class alone decides
        return True
    if kind in ('melee', 'feral', 'hunter', 'tank') and x['k'] & SPELL and not x['k'] & PHYSICAL and 'proc' not in x['k']:
        return False  # a caster piece with a little crit or hit on it
    return bool(x['k'] & w)


def usable(cls, typ, classes):
    if classes:
        return cls in classes
    if typ == 'Token':
        return False
    if typ in ARMOR.values():
        return ARMOR[cls] == typ
    return typ in ANY or typ in WEAPONS[cls]


def loot(md, after):
    """[(boss, item id, type, slot)] from the Item / Type / Slot tables after the `after` heading."""
    i = md.find(after)
    md = md[i:] if i >= 0 else md
    out = []
    for h in re.finditer(r'\[h3[^\]]*\]([\s\S]*?)\[/h3\]([\s\S]*?)(?=\[h[23]|$)', md):
        boss = re.sub(r'\s+Loot Table$', '', re.sub(r'\[[^\]]*\]', '', h.group(1)).strip())
        for r in re.finditer(r'\[tr\]\[td\]([\s\S]*?)\[/td\]\[td\]([^\[]*)\[/td\]\[td\]([^\[]*)\[/td\]\[/tr\]', h.group(2)):
            m = re.search(r'\[item=(\d+)', r.group(1))
            if m:
                out.append((boss, int(m.group(1)), r.group(2).strip(), r.group(3).strip()))
    return out


def main():
    check = '--check' in sys.argv
    items = json.loads(ITEMS.read_text(encoding='utf-8'))
    raids, info, spec_items = [], {}, {s: [] for s in SPECS}
    for key, name, url, after in RAIDS:
        md, date = guide(url)
        rows = loot(md, after)
        if not rows:
            raise RuntimeError(f'{name}: no loot table found in {url}')
        bosses = list(dict.fromkeys(r[0] for r in rows))
        raids.append({'id': key, 'name': name, 'url': url, 'updated': date, 'bosses': bosses})
        for boss, iid, typ, slot in rows:
            if iid in info or SLOT.get(slot) is None:
                continue
            en = tooltip('item', iid)
            text = re.sub(r'<[^>]+>', ' ', en['tooltip'])
            cm = re.search(r'Classes:([^:]{0,80})', text)
            classes = set(re.findall(r'warrior|paladin|hunter|rogue|priest|shaman|mage|warlock|druid',
                                     cm.group(1).lower())) if cm else None
            lvl = re.search(r'Item Level\s*(\d+)', text)
            info[iid] = {'raid': key, 'boss': bosses.index(boss), 'slot': SLOT[slot], 'type': typ,
                         'ilvl': int(lvl.group(1)) if lvl else None, 'k': stats(text), 'classes': classes}
            if str(iid) not in items:
                pt = tooltip('item', iid, 8)
                items[str(iid)] = {'n': en['name'], 'q': en['quality'], 'ic': en['icon'], 'pt': pt['name']}
        print(f'{name}: {len(bosses)} bosses, {len(rows)} items ({date})')

    for spec in SPECS:
        cls, w = spec.split('-')[0], wants(spec)
        for iid, x in info.items():
            if usable(cls, x['type'], x['classes']) and fits(spec, x, w):
                spec_items[spec].append(iid)
        spec_items[spec].sort(key=lambda i: (ORDER.index(info[i]['slot']), -(info[i]['ilvl'] or 0)))
    for spec, ids in spec_items.items():
        print(f'  {spec}: {len(ids)}')

    out = {'raids': raids,
           'items': {str(i): [x['raid'], x['boss'], x['slot'], x['ilvl']] for i, x in info.items()},
           'specs': spec_items}
    if check:
        return
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')), encoding='utf-8', newline='\n')
    ITEMS.write_text(json.dumps(dict(sorted(items.items(), key=lambda kv: int(kv[0]))), ensure_ascii=False,
                                separators=(',', ':')), encoding='utf-8', newline='\n')


if __name__ == '__main__':
    main()
