"""Build data/stats.json from tools/stats/wowhead_stats.json.

wowhead_stats.json holds the stat priority lists copied from the Wowhead
Forever guides (/forever/guide/classes/<class>/<spec>/stat-priority-pve-<role>),
in English, as Wowhead wrote them. This script adds the Portuguese text.

Usage: python tools/stats/build_stats.py 2026-12-10
Fails if a Portuguese line still holds an English stat word, so a new
phrase from Wowhead has to be added to PT below first.
"""
import json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'tools/stats/wowhead_stats.json'
OUT = ROOT / 'data/stats.json'

# Longest phrases first; applied in order.
PT = [
    ('(17% from gear, minus 1% per point in Suppression)', '(17% de equipamento, menos 1% por ponto em Supressão)'),
    ('(up to 12% from gear with 5/5 Suppression)', '(até 12% de equipamento com 5/5 em Supressão)'),
    ('Expertise (Reduced Chance to be Dodged/Parried)', 'Especialização (reduz a chance de Esquiva/Aparo do alvo)'),
    ('1% Reduced Dodge/Parry Chance', '1% a menos de Esquiva/Aparo do alvo'),
    ("(you'll get 5-6 from talents)", '(5-6% vêm dos talentos)'),
    ('(matching your build)', '(conforme a sua build)'),
    ('(Still need to survive)', '(ainda precisa sobreviver)'),
    ('(Still need some threat)', '(ainda precisa de ameaça)'),
    ('(Only while leveling)', '(só ao subir de nível)'),
    ('(Ability cap)', '(limite das habilidades)'),
    ('(Poison cap)', '(limite dos venenos)'),
    ('— Soft Cap', '— limite inicial'),
    ('— Hard Cap', '— limite máximo'),
    ('— Melee Cap', '— limite corpo a corpo'),
    ('— Spell Cap', '— limite de feitiços'),
    ('Defense (Otherwise)', 'Defesa (restante)'),
    ('Frost and Arcane Damage', 'Dano de Gelo e Arcano'),
    ('Spell Critical Strike Chance', 'Chance de Crítico com Feitiços'),
    ('Critical Strike Chance', 'Chance de Acerto Crítico'),
    ('Critical Strike', 'Acerto Crítico'),
    ('Crit Chance', 'Chance de Crítico'),
    ('Mana per 5 seconds', 'Mana a cada 5 segundos'),
    ('(Ranged) Attack Power', 'Poder de Ataque (à distância)'),
    ('Attack Power', 'Poder de Ataque'),
    ('Feral Combat Skill', 'Perícia em Combate Feral'),
    ('Weapon Skill', 'Perícia com Arma'),
    ('Weapon skill', 'Perícia com Arma'),
    ('Weapon DPS', 'DPS da Arma'),
    ('Haste Rating', 'Aceleração'),
    ('Spell Haste', 'Aceleração de Feitiços'),
    ('Cast Speed', 'Velocidade de Lançamento'),
    ('Healing Power', 'Poder de Cura'),
    ('Spell Healing', 'Cura com Feitiços'),
    ('Spell Damage', 'Dano Mágico'),
    ('Spell Power', 'Poder Mágico'),
    ('Spell Penetration', 'Penetração Mágica'),
    ('Spell Piercing', 'Penetração Mágica'),
    ('Spell Pierce', 'Penetração Mágica'),
    ('Fire Damage', 'Dano de Fogo'),
    ('Shadow Damage', 'Dano de Sombra'),
    ('Arcane Damage', 'Dano Arcano'),
    ('Nature Damage', 'Dano de Natureza'),
    ('Block Value', 'Valor de Bloqueio'),
    ('Block Chance', 'Chance de Bloqueio'),
    ('Hit Chance', 'Chance de Acerto'),
    ('Thick Hide', 'Couro Grosso'),
    ('Avoidance', 'Evasão'),
    ('Expertise', 'Especialização'),
    ('Strength', 'Força'),
    ('Agility', 'Agilidade'),
    ('Stamina', 'Vigor'),
    ('Intellect', 'Intelecto'),
    ('Spirit', 'Espírito'),
    ('Defense', 'Defesa'),
    ('Armor', 'Armadura'),
    ('Parry', 'Aparar'),
    ('Dodge', 'Esquiva'),
    ('Haste', 'Aceleração'),
    ('Crit', 'Crítico'),
    ('Hit', 'Acerto'),
    (' sp per 1% of hit', ' PM por 1% de Acerto'),
    (' sp per 1% of ', ' PM por 1% de '),
    (' sp per int', ' PM por ponto de Intelecto'),
    (' sp per ', ' PM por '),
    ('(8% cap)', '(limite de 8%)'),
    ('(6.5% cap)', '(limite de 6.5%)'),
    ('to minimum', 'até no mínimo'),
    (' until ', ' até '),
    (' after ', ' acima de '),
    (' before ', ' antes de '),
    (' to ', ' até '),
    (' or ', ' ou '),
]
HEADS = {
    'Defensive Priority': ('Prioridade defensiva', 'Defensive priority'),
    'Balanced Priority': ('Prioridade equilibrada', 'Balanced priority'),
    'Offensive Priority': ('Prioridade ofensiva', 'Offensive priority'),
}
# Which stat list goes with which Wowhead talent build (index in data/talent-builds.json), for specs whose
# stat guide has several lists. Based on how the Wowhead talent guide describes each build; builds not listed
# (and builds only in the simulator) use 'default', the list the stat guide says to start with.
BY_BUILD = {
    # lists: 0 defensive, 1 balanced, 2 offensive
    # Standard, Impale: "balances defensiveness and threat"; Fury-prot, Dual Wield: offensive; dungeon builds: default
    'warrior-protection': {'default': 1, 'builds': {0: 1, 1: 1, 2: 2, 3: 2}},
    # Standard: go-to; Shockprot: "more offensively skewed"; Retprot: between the two; Offensive Off-Tank: offensive
    'paladin-protection': {'default': 1, 'builds': {0: 1, 1: 2, 2: 1, 3: 2}},
}
ENGLISH = re.compile(r'\b(Hit|Crit|Strike|Spell|Power|Damage|Strength|Agility|Stamina|Intellect|Spirit|Haste|'
                     r'Expertise|Armor|Parry|Dodge|Block|Defense|Weapon|until|after|before|from|with|per|Only|cap|Cap)\b')


def to_pt(s):
    for a, b in PT:
        s = s.replace(a, b)
    s = re.sub(r'(\d)\.(\d)', r'\1,\2', s)  # 6.5% -> 6,5%
    return s


def main():
    checked = sys.argv[1] if len(sys.argv) > 1 else None
    src = json.loads(SRC.read_text(encoding='utf-8'))
    specs, bad = {}, []
    for sid, v in src.items():
        lists = []
        for l in v['lists']:
            pt = [to_pt(i) for i in l['items']]
            bad += [f'{sid}: {i!r} -> {p!r}' for i, p in zip(l['items'], pt) if ENGLISH.search(p)]
            h = HEADS.get(l['h']) if l['h'] else None
            if l['h'] and not h:
                bad.append(f'{sid}: heading {l["h"]!r}')
            lists.append({'h': {'pt': h[0], 'en': h[1]} if h else None, 'pt': pt, 'en': l['items']})
        specs[sid] = {'url': v['url'], 'updated': v['updated'], 'speculative': v['speculative'], 'lists': lists}
        if sid in BY_BUILD:
            specs[sid]['default'] = BY_BUILD[sid]['default']
            specs[sid]['byBuild'] = {'w%d' % i: l for i, l in BY_BUILD[sid]['builds'].items()}
    if bad:
        sys.exit('Untranslated:\n' + '\n'.join(bad))
    out = {'source': 'Wowhead', 'checked': checked, 'specs': specs}
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    print(f'{len(specs)} specs, {sum(len(s["lists"]) for s in specs.values())} lists -> {OUT}')


if __name__ == '__main__':
    main()
