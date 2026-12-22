"""Read the slot tables of a Wowhead Forever "BiS gear" guide: slot -> [(rank, item id, alt ids, source cell)]."""
import re

SLOTS = {  # h3 toc -> data/bis.json slot
    'head': 'head', 'shoulders': 'shoulders', 'back': 'back', 'chest': 'chest', 'wrists': 'wrists', 'hands': 'hands',
    'waist': 'waist', 'legs': 'legs', 'feet': 'feet', 'neck': 'neck', 'rings': 'rings', 'trinkets': 'trinkets',
    '2h weapons': 'twohand', '1h weapons': 'mainhand', 'offhands': 'offhand', 'off hands': 'offhand',
    'idols': 'relic', 'librams': 'relic', 'libram': 'relic', 'totems': 'relic', 'relics': 'relic',
    'wands': 'wand', 'ranged': 'ranged', 'ranged weapon': 'ranged', 'weapons': 'weapons',
    '1h slow weapons': 'mainhand', '1h dagger weapons': 'dagger', 'shields': 'shield', 'shield': 'shield',
}
MAX = 5  # the site shows the top 5 of each slot
TAG = re.compile(r'\[[^\]]*\]')


def rank(cell):
    """The label must start with BiS, Great or Good, written as Wowhead writes them. Anything else, such as
    "Offensive BiS" or "BIS vs Undead" (side picks), is shown as an option."""
    t = re.sub(r'\s+', ' ', TAG.sub(' ', cell)).strip()
    for word, r in (('BiS', 'bis'), ('Great', 'great'), ('Good', 'good')):
        if t.startswith(word):
            return r
    return 'option'


def parse(md):
    out = {}
    heads = [(m.start(), m.group(1).strip().lower()) for m in re.finditer(r'\[h3 toc="([^"]*)"', md)]
    # some tables are never closed: they end at [/center], the next heading or the end
    for m in re.finditer(r'\[table[^\]]*\]([\s\S]*?)(?:\[/table\]|\[/center\]|(?=\[h[23])|$)', md):
        before = [h for p, h in heads if p < m.start()]
        slot = SLOTS.get(before[-1]) if before else None
        if not slot:
            continue
        rows = [re.findall(r'\[td[^\]]*\]([\s\S]*?)\[/td\]', r) for r in re.findall(r'\[tr[^\]]*\]([\s\S]*?)\[/tr\]', m.group(1))]
        if not rows:
            continue
        head = [TAG.sub('', c).strip().lower() for c in rows[0]]
        ri = head.index('rank') if 'rank' in head else None
        ii = head.index('item') if 'item' in head else (head.index('name') if 'name' in head else None)
        si = head.index('source') if 'source' in head else None
        if ii is None:
            continue
        for r in rows[1:]:
            if len(r) <= ii:
                continue
            ids = [int(x) for x in re.findall(r'\[item=(\d+)', r[ii])]
            if not ids:
                continue
            rk = rank(r[ri]) if ri is not None and ri < len(r) else 'option'
            out.setdefault(slot, []).append((rk, ids[0], ids[1:], r[si] if si is not None and si < len(r) else ''))
    return {k: v[:MAX] for k, v in out.items()}


SKILLS = {164: 'Blacksmithing', 165: 'Leatherworking', 171: 'Alchemy', 197: 'Tailoring', 202: 'Engineering',
          333: 'Enchanting', 755: 'Jewelcrafting', 186: 'Mining', 356: 'Fishing', 185: 'Cooking'}


def source(cell, name):
    """The source cell as the site stores it: (src or None, zone name or None).
    name(kind, id) returns the English name of an npc, quest, zone, faction or item."""
    tags = [(k, int(v)) for k, v in re.findall(r'\[(npc|quest|skill|faction|zone|item|spell|object)=(\d+)', cell)]
    zone = next((name('zone', v) for k, v in tags if k == 'zone'), None)
    kinds = [k for k, _ in tags]
    first = lambda k: next(v for kk, v in tags if kk == k)
    if 'skill' in kinds:
        sk = first('skill')
        src = {'t': 'craft', 'n': SKILLS[sk] if sk in SKILLS else name('skill', sk)}
    elif kinds and kinds[0] == 'npc':
        src = {'t': 'npc', 'n': name('npc', first('npc')), 'id': first('npc')}
    elif kinds and kinds[0] == 'quest':
        src = {'t': 'quest', 'n': name('quest', first('quest')), 'id': first('quest')}
    elif 'faction' in kinds:
        src = {'t': 'rep', 'n': name('faction', first('faction'))}
    elif kinds and kinds[0] == 'item':
        src = {'t': 'item', 'n': name('item', first('item')), 'id': first('item')}
    elif kinds:  # a spell, object or zone alone
        src = None
    else:
        text = re.sub(r'\s+', ' ', TAG.sub('', cell)).strip()
        src = {'t': 'text', 'n': text} if text and '=' not in text and ']' not in text else None
    return src, zone
