"""Builds src/analysis/itemIds.ts: which item casts a logged consumable spell.

Looks up each consumable by name in Wowhead's WoW: Forever search, then reads the spell its
tooltip says it uses. Run by hand when a consumable is missing:
    python scripts/build-item-ids.py

Wowhead refuses the search (HTTP 403) after several runs in a row. The output is only written at the end,
so a refused run changes nothing; wait before trying again.
"""
import json, pathlib, re, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

root = pathlib.Path(__file__).resolve().parent.parent
source = (root / 'src/analysis/preparation.ts').read_text(encoding='utf-8')
names = [eval(m) for m in re.findall(r"^  I\('[^']+', ('[^']*'|\"[^\"]*\")", source, re.M)]
names += re.findall(r"^  \d+: '([^']+)',", source, re.M)
names += [m[0] or m[1] for m in re.findall(r"^  \d+: \{ name: (?:'([^']+)'|\"([^\"]+)\")", source, re.M)]
names += [f'{tier} {kind}' for tier in ('Rough', 'Coarse', 'Heavy', 'Solid', 'Dense') for kind in ('Sharpening Stone', 'Weightstone')]
names += """Minor Healing Potion|Lesser Healing Potion|Minor Mana Potion|Lesser Mana Potion|Rage Potion|Discolored Healing Potion
Superior Healing Draught|Major Healing Draught|Superior Mana Draught|Major Mana Draught|Whipper Root Tuber
Minor Healthstone|Lesser Healthstone|Healthstone|Greater Healthstone|Major Healthstone
Free Action Potion|Living Action Potion|Lesser Stoneshield Potion|Greater Stoneshield Potion|Limited Invulnerability Potion
Spellblasting Potion|Greater Spellblasting Potion|Superior Spellblasting Potion|Major Spellblasting Potion|Swiftness Potion|Restorative Potion|Purification Potion
Greater Fire Protection Potion|Greater Frost Protection Potion|Greater Nature Protection Potion|Greater Shadow Protection Potion|Greater Arcane Protection Potion
Fire Protection Potion|Frost Protection Potion|Nature Protection Potion|Shadow Protection Potion|Holy Protection Potion|Magic Resistance Potion
Potion of Demon Slaying|Potion of Undead Slaying|Potion of Beast Slaying|Potion of Dragonkin Slaying|Potion of Elemental Slaying|Potion of Giant Slaying|Potion of Humanoid Slaying
Potion of Demon Purging|Potion of Undead Purging|Potion of Beast Purging|Potion of Dragonkin Purging|Potion of Elemental Purging|Potion of Giant Purging|Potion of Humanoid Purging|Potion of
Thistle Tea|Goblin Sapper Charge|Thorium Grenade|Iron Grenade|Dense Dynamite|Dark Iron Bomb|Stratholme Holy Water|Hi-Explosive Bomb
Spirit of Zanza|Swiftness of Zanza|Sheen of Zanza|Arcane Elixir|Elixir of Agility|Elixir of Lesser Agility|Elixir of Firepower|Elixir of Intellect
Elixir of Greater Strength|Elixir of Fire Power|Elixir of Holy Power|Elixir of Lesser Fortitude
Elixir of Defense|Elixir of Greater Defense|Lesser Mageblood Elixir|Greater Mageblood Elixir|Cleric's Elixir|Lesser Cleric's Elixir
Weak Troll's Blood Elixir|Strong Troll's Blood Elixir|Mighty Troll's Blood Elixir|Major Troll's Blood Elixir
Weak Troll's Blood Potion|Strong Troll's Blood Potion|Mighty Troll's Blood Potion|Major Troll's Blood Potion
Scroll of Strength|Scroll of Agility|Scroll of Intellect|Scroll of Spirit|Scroll of Stamina|Scroll of Protection
Elixir of Minor Strength|Minor Rejuvenation Potion|Elixir of Minor Fortitude|Elixir of Wisdom|Lesser Troll's Blood Elixir|Minor Discolored Healing Potion
Elixir of Minor Defense|Elixir of Giant Growth|Oil of Immolation|Wildvine Potion|Dreamless Sleep Potion|Elixir of Brute Force
Major Rejuvenation Potion|Greater Dreamless Sleep Potion|Mageblood Elixir|Rumsey Rum Dark|Minor Arcane Elixir|Elixir of Minor Force
Potion of Predatory Senses|Elixir of Cunning|Elixir of the Phalanx|Minor Cleric's Elixir|Greater Cleric's Elixir|Elixir of Fortitude
Elixir of Greater Fortitude|Elixir of Wicked Regeneration|Elixir of the Owl|Elixir of Sages|Minor Mageblood Elixir|Lesser Arcane Elixir
Elixir of Nature Power|Elixir of Minor Spirit|Elixir of Lesser Spirit|Elixir of Spirit|Elixir of Greater Spirit|Elixir of the Whale
Elixir of Strength|Elixir of Ferocity|Elixir of the Grizzly|Elixir of Lesser Intellect|Minor Spellblasting Potion|Lesser Spellblasting Potion
Minor Frenzy Potion|Lesser Frenzy Potion|Frenzy Potion|Greater Frenzy Potion|Superior Frenzy Potion|Major Frenzy Potion
Minor Mender's Potion|Lesser Mender's Potion|Mender's Potion|Greater Mender's Potion|Superior Mender's Potion|Major Mender's Potion
Potion of Venomous Blood|Caustic Smog Potion|Disorienting Smog Potion|Dragonfire Potion|Flask of Natural Accuracy|Flask of Natural Aggression
Flask of Natural Precision|Flask of Natural Swiftness|Elixir of the Sages|Ez-Thro Dynamite|Arcane Bomb|SAF-T Clever Dynamite
EZ-Thro Thorium Grenade|EZ-Thro Dark Bomb|EZ-Thro Mana Bomb|Scroll of Greater Cryoblast|Major Discolored Healing Potion
Night Dragon's Breath|Tea with Sugar|Greater Holy Protection Potion|Bogling Root|Soaring Pamplona|Clam Linguine""".replace('\n', '|').split('|')
names = list(dict.fromkeys(names))

def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'item-id-builder'}), timeout=20) as r:
        return json.load(r)

def find(name):
    """Items whose name starts with this one: ranked items share a stem ("Scroll of Strength IV")."""
    results = get('https://www.wowhead.com/forever/search/suggestions-template?q=' + urllib.parse.quote(name))['results']
    return [r['id'] for r in results if r['type'] == 3 and r['name'].lower().startswith(name.lower())]

def tooltip(item):
    return get(f'https://nether.wowhead.com/forever/tooltip/item/{item}')

by_name, by_spell, icons = {}, {}, {}
# A few requests at a time: quick, without leaning on Wowhead. map keeps the order, so reruns agree.
with ThreadPoolExecutor(2) as pool:
    found = list(pool.map(find, names))
    for name, items in zip(names, found):
        if not items:
            print('not found:', name)
    ids = list(dict.fromkeys(item for items in found for item in items))
    for item, tip in zip(ids, pool.map(tooltip, ids)):
        by_name.setdefault(tip['name'], item)
        icons[item] = tip['icon']
        for spell in re.findall(r'Use: (?:<!--.*?-->)*<a href="/forever/spell=(\d+)', tip['tooltip']):
            by_spell.setdefault(int(spell), item)

out = ["// Generated by scripts/build-item-ids.py from Wowhead's WoW: Forever database.", '',
       '/** Spell a consumable casts (the logged cast or buff) -> the item. */', 'export const ITEM_BY_SPELL: Record<number, number> = {']
label = {v: k for k, v in by_name.items()}
out += [f'  {spell}: {item}, // {label.get(item, "")}' for spell, item in sorted(by_spell.items())]
out += ['};', '', '/** Item name -> item. */', 'export const ITEM_BY_NAME: Record<string, number> = {']
out += [f'  {json.dumps(name)}: {item},' for name, item in sorted(by_name.items())]
out += ['};', '', '/** Item -> icon file name. */', 'export const ITEM_ICON: Record<number, string> = {']
out += [f'  {item}: {json.dumps(icon)},' for item, icon in sorted(icons.items())]
out += ['};', '', 'const names = new Map(Object.entries(ITEM_BY_NAME).map(([name, item]) => [item, name]));', '',
        '/** Name of the consumable that casts this spell, if it is a known one. */',
        'export const itemName = (spell: number): string | undefined => names.get(ITEM_BY_SPELL[spell]);', '']
(root / 'src/analysis/itemIds.ts').write_text('\n'.join(out), encoding='utf-8')
print(len(names), 'names,', len(by_name), 'items,', len(by_spell), 'spells')
