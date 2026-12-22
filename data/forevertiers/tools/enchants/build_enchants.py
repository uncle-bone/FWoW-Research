"""Build data/enchants.json from tools/enchants/wowhead_enchants.json.

wowhead_enchants.json holds the enchant and consumable tables of the Wowhead Forever guides
(/forever/guide/classes/<class>/<spec>/enchants-consumables-pve-<role>), level 60 tables only:
  {specId: {url, updated, ench: [[group, label, best, alt]], cons: [...]}}
where best/alt are lists of [kind ('i' item / 's' spell), id, optional text written before it].

This script cleans those refs, adds Portuguese labels and fetches item/spell names and icons
(English and Portuguese) from Wowhead's tooltips into data/spells.json, the cache the site already uses.

Usage: python tools/enchants/build_enchants.py 2026-12-10
Fails if a label has no Portuguese text yet: add it to PT below.
"""
import json, os, re, sys, time, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'tools/enchants/wowhead_enchants.json'
OUT = ROOT / 'data/enchants.json'
CACHE = ROOT / 'data/spells.json'

PT = {
    # slots
    'Head': 'Cabeça', 'Neck': 'Pescoço', 'Necklace': 'Pescoço', 'Shoulders': 'Ombros', 'Back': 'Costas', 'Cloak': 'Capa',
    'Chest': 'Torso', 'Wrist': 'Pulsos', 'Wrists': 'Pulsos', 'Bracer': 'Braçadeiras', 'Bracers': 'Braçadeiras',
    'Hands': 'Mãos', 'Gloves': 'Luvas', 'Legs': 'Pernas', 'Feet': 'Pés', 'Boots': 'Botas', 'Weapon': 'Arma', 'Weapons': 'Armas',
    '1H Weapon': 'Arma de uma mão', '2H Weapon': 'Arma de duas mãos', 'Weapon (1H)': 'Arma de uma mão',
    'Weapon (2H)': 'Arma de duas mãos', 'One-handed Weapons': 'Arma de uma mão', 'Two-Handed Weapons': 'Arma de duas mãos',
    'Off Hand': 'Mão secundária', 'Off-Hand': 'Mão secundária', 'Off-hand': 'Mão secundária', 'Offhand/Shield': 'Mão secundária/Escudo',
    'Shield': 'Escudo', 'Ranged': 'À distância', 'Ammo': 'Munição', 'Head and Legs': 'Cabeça e Pernas', 'Chest and Feet': 'Torso e Pés',
    # tank enchant approach
    'Defensive': 'Defensivo', 'Offensive': 'Ofensivo', 'Offensive & Defensive': 'Ofensivo e Defensivo', 'Utility': 'Utilidade', 'AoE': 'Em área',
    # consumable kinds
    'Flask': 'Frasco', 'Flasks': 'Frascos', 'Combat Flask': 'Frasco de combate', 'Elixir': 'Elixir', 'Elixirs': 'Elixires',
    'Elixirs/Buffs': 'Elixires/Bônus', 'Elixirs / Juju': 'Elixires / Juju', 'Combat Elixir': 'Elixir de combate',
    'Fire Power Elixir': 'Elixir de Poder de Fogo', 'Nature Power Elixir': 'Elixir de Poder da Natureza',
    'Spell Power Elixir': 'Elixir de Poder Mágico', 'Spirit Elixir': 'Elixir de Espírito', 'Intellect Elixir': 'Elixir de Intelecto',
    'Food': 'Comida', 'Food Buff': 'Bônus de comida', 'Additional Food Buff': 'Bônus de comida adicional', 'AdditionalFood': 'Comida adicional',
    'Drink': 'Bebida', 'Alcohol': 'Bebida alcoólica', 'Alcohols': 'Bebidas alcoólicas',
    'Potion': 'Poção', 'Potions': 'Poções', 'Combat Potion': 'Poção de combate', 'Combat Potions': 'Poções de combate',
    'Additional Potions': 'Poções adicionais', 'Health Potion': 'Poção de vida', 'Mana Potion': 'Poção de mana',
    'Mana Potion/Consumables': 'Poção de mana/Consumíveis', 'Resource Potion': 'Poção de recurso', 'Potions / Runes': 'Poções / Runas',
    'Rune': 'Runa', 'Runes': 'Runas', 'Rune CD': 'Runa (recarga)', 'Healthstone': 'Pedra de Vida', 'Scrolls': 'Pergaminhos',
    'Weapon Buff': 'Bônus de arma', 'Weapon Buffs': 'Bônus de arma', 'Weapon Imbue': 'Imbuição de arma', 'Weapon Imbues': 'Imbuições de arma',
    'Weapon Oil': 'Óleo de arma', 'Wizard Oil': 'Óleo de Feiticeiro', 'Poisons': 'Venenos', 'Mace / Staff': 'Maça / Cajado', 'Polearm': 'Arma de haste',
    'Explosives': 'Explosivos', 'Explosive': 'Explosivo', 'Utility Potions': 'Poções utilitárias', 'Miscellaneous': 'Diversos', 'Specific Damage Consumable': 'Consumível de dano específico', 'Bombs': 'Bombas', 'Engineering': 'Engenharia', 'Engineering Items': 'Itens de Engenharia',
    'Blasted Lands': 'Barreira do Inferno', 'Blasted Lands Buffs': 'Bônus da Barreira do Inferno',
    'Unique Blasted Lands Consumable': 'Consumível único da Barreira do Inferno', 'Zanza': 'Zanza',
    'Mana Gems & Shared CD Items': 'Gemas de mana e itens de recarga compartilhada',
    'Core Raid Consumables': 'Consumíveis essenciais de raide', 'Optional Raid Consumables': 'Consumíveis opcionais de raide',
    'Special': 'Especiais', 'Resource Recovery': 'Recuperação de recurso', 'Other': 'Outros', 'Raid Zones': 'Zonas de raide',
    'Combat': 'Combate', 'Speed': 'Velocidade', 'Movement Speed': 'Velocidade de movimento', 'Stuns': 'Atordoamentos',
    'Survival': 'Sobrevivência', 'Resistance': 'Resistência', 'Magic Resistance': 'Resistência mágica', 'Magic Protection': 'Proteção mágica',
    'Target Dummy': 'Boneco de treino',
    # effects / stats
    'Agility': 'Agilidade', 'Agility/Critical Strike increase': 'Agilidade/Acerto Crítico', 'Strength': 'Força',
    'Strength Consumable': 'Consumível de Força', 'Strength Increase': 'Força', 'Stamina': 'Vigor', 'Stamina (Drink)': 'Vigor (bebida)',
    'Stamina & Expertise': 'Vigor e Especialização', 'Intellect': 'Intelecto', 'Attack Power': 'Poder de Ataque',
    'Attack Power Consumable': 'Consumível de Poder de Ataque', 'Spell Power': 'Poder Mágico', 'Holy Power': 'Dano Sagrado',
    'Nature': 'Natureza', 'Stat and Crit': 'Atributos e Crítico', 'Armor': 'Armadura', 'Health': 'Vida', 'HP': 'Vida',
    'Health/Armor': 'Vida/Armadura', 'Health Consumable': 'Consumível de vida', 'Health Recovery': 'Recuperação de vida',
    'Health Regeneration': 'Regeneração de vida', 'Healing': 'Cura', 'Mana': 'Mana', 'Mana Consumable': 'Consumível de mana',
    'Mana Recovery': 'Recuperação de mana', 'Mana Regen': 'Regeneração de mana', 'Mana Regeneration': 'Regeneração de mana', 'MP5': 'MP5',
    'Energy Recovery': 'Recuperação de energia', 'Energy Regeneration': 'Regeneração de energia', 'Rage': 'Raiva',
    'Damage': 'Dano', 'Damage/Threat': 'Dano/Ameaça', 'Physical Damage': 'Dano físico', 'Enemy Damage Taken': 'Dano recebido pelo inimigo',
    'Creature-Specific Damage': 'Dano contra tipos de criatura', 'Fire Damage Proc': 'Dano de fogo (efeito)',
    'Fire Damage Proc Amplifiers': 'Amplificadores do dano de fogo', 'AoE Burst Damage': 'Dano em área imediato',
    'AoE Damage / Disorient': 'Dano em área / Desorientar', 'Mana Burn / Silence': 'Queima de mana / Silêncio',
}
# text Wowhead writes before an item inside a cell, e.g. "Main-Hand [item]"
TAGS = {'Main-Hand': 'Mão principal', 'Off-Hand': 'Mão secundária', 'Single Target': 'Alvo único', 'AoE': 'Em área',
        'Beasts': 'Feras', 'Demons': 'Demônios', '1H': 'Uma mão', '2H': 'Duas mãos', 'Melee': 'Corpo a corpo',
        'Mage': 'Mago', 'Main hand': 'Mão principal', 'Weaving': 'Weaving'}
# h3 headings that are page sections, not consumable groups
NOT_GROUPS = re.compile(r'Breaking down|How Consumables Stack|Raiding Consumables')


def clean(refs):
    """[[kind, id, pre?]] -> [[kind, id, tag?]]. 'pre' is the text before the ref in its cell line:
    a tag like 'Main-Hand', a '(Mage) |' note that belongs to the ref before it, or 'doesn't stack with' (then the
    ref is not a pick, just a mention)."""
    out = []
    for r in refs:
        kind, rid, pre = r[0], r[1], (r[2] if len(r) > 2 else '')
        if re.search(r'stack', pre, re.I):
            continue
        m = re.match(r'^\((?:\s*any other.*|([^)]+))\)\s*\|?$', pre)
        if m:  # note that closes the previous ref: "[item] (Mage) | [item]"
            if out and m.group(1) and m.group(1).strip() in TAGS:
                out[-1] = out[-1][:2] + [m.group(1).strip()]
            pre = ''
        pre = re.sub(r'\s*-$', '', pre.strip())
        item = [ {'i': 'item', 's': 'spell'}[kind], rid ]
        if pre:
            if pre not in TAGS:
                raise SystemExit(f'unknown tag {pre!r}')
            item.append(pre)
        if item[:2] not in [o[:2] for o in out]:
            out.append(item)
    return out


def tr(s, bad):
    parts = s.split(' · ')
    pt = []
    for p in parts:
        if p not in PT:
            bad.add(p)
        pt.append(PT.get(p, p))
    return {'en': s, 'pt': ' · '.join(pt)}


def names(keys):
    cache = json.load(open(CACHE, encoding='utf-8')) if CACHE.exists() else {}
    for key in sorted(keys):
        if key in cache and cache[key].get('pt'):
            continue
        kind, sid = key.split(':')
        entry = {}
        for loc, lid in (('en', 0), ('pt', 8)):
            url = 'https://nether.wowhead.com/forever/%stooltip/%s/%s?dataEnv=16&locale=%d' % ('pt/' if loc == 'pt' else '', kind, sid, lid)
            try:
                req = urllib.request.Request(url, headers={'User-Agent': 'forever-tiers'})
                j = json.load(urllib.request.urlopen(req, timeout=20))
                entry[loc] = j.get('name')
                entry['ic'] = j.get('icon') or entry.get('ic')
                if loc == 'en':
                    entry['q'] = j.get('quality')
            except Exception:  # noqa: BLE001
                pass
            time.sleep(0.15)
        if entry.get('en'):
            cache[key] = entry
        else:
            print('no name for', key)
    json.dump(cache, open(CACHE, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    return cache


def main():
    checked = sys.argv[1] if len(sys.argv) > 1 else None
    src = json.loads(SRC.read_text(encoding='utf-8'))
    specs, bad, keys = {}, set(), set()
    for sid, v in src.items():
        spec = {'url': v['url'], 'updated': v['updated']}
        for part in ('ench', 'cons'):
            rows = []
            for g, l, best, alt in v[part]:
                if g and NOT_GROUPS.search(g):
                    g = None
                b, a = clean(best), clean(alt)
                if not b:
                    continue
                keys.update('%s:%s' % (x[0], x[1]) for x in b + a)
                rows.append({'g': tr(g, bad) if g else None, 'l': tr(l, bad), 'b': b, 'a': a})
            spec[part] = rows
        specs[sid] = spec
    if bad:
        sys.exit('No Portuguese text for: ' + ', '.join(sorted(bad)))
    cache = names(keys)
    missing = sorted(k for k in keys if k not in cache)
    out = {'source': 'Wowhead', 'checked': checked, 'specs': specs}
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    print(f'{len(specs)} specs, {len(keys)} items/spells, {len(missing)} without a name -> {OUT}')


if __name__ == '__main__':
    main()
