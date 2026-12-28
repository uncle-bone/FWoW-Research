"""Where things are, for the in-game addon: data/item-info.json, read from the Wowhead tooltips.

    python tools/addon/item_info.py

  npcs    id -> [area id, x, y]: a spawn point of every NPC the pre-BiS lists name (vendors, drops)
  quests  id -> level of every quest they name
Only what is missing is asked, so a normal run makes a few requests or none. The gear bot runs it after each gear run.
Players with the Polestar addon get its own guides instead; this is what the addon falls back on.
"""
import json
import os
import re
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
for d in ('sims', 'guides'):
    sys.path.insert(0, os.path.join(ROOT, 'tools', d))
from gear import boss_items, item_ids  # noqa: E402
from wowhead import tooltip  # noqa: E402
OUT = os.path.join(ROOT, 'data', 'item-info.json')


def load(p):
    return json.load(open(os.path.join(ROOT, 'data', p), encoding='utf-8'))


def usable(src):
    """A source worth showing: not a bare number, which is the cost of a vendor item the guide does not name."""
    return bool(src) and not re.fullmatch(r'\d*x?', src.get('n') or '')


def middle(coords):
    """The spawn point nearest to the middle of them all: a place the NPC really stands on."""
    pts = [p for floor in coords.values() for p in floor]
    mx, my = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    return min(pts, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2)


def npc(i):
    m = tooltip('npc', i).get('map') or {}
    c = m.get('coords')
    if isinstance(c, list):
        c = {str(k): v for k, v in enumerate(c)}
    if not (m.get('zone') and c and any(c.values())):
        return []
    x, y = middle(c)[:2]
    return [m['zone'], x, y] if x or y else []  # 0,0: inside a dungeon


def quest(i):
    m = re.search(r'Level (\d+)', re.sub(r'<[^>]+>', '', tooltip('quest', i).get('tooltip') or ''))
    return int(m.group(1)) if m else 0


def main():
    gear, raids, bis = load('gear.json'), load('raids.json'), load('bis.json')
    extra = load('item-src.json') if os.path.exists(os.path.join(ROOT, 'data', 'item-src.json')) else {}
    raid = boss_items(raids, bis, extra)
    src = {}
    for spec in bis.values():
        for s in spec['slots']:
            for x in s['items']:
                if usable(x.get('src')):
                    src.setdefault(x['id'], x['src'])
    for k, x in extra.items():  # items the lists do not name: WoWSims' database
        if x['t'] in ('npc', 'quest'):
            src.setdefault(int(k), x)
    ids = [i for i in item_ids(gear) | {x['twin'] for x in extra.values() if 'twin' in x} if i not in raid]
    want = {
        'npcs': {src[i]['id'] for i in ids if i in src and src[i]['t'] == 'npc' and src[i].get('id')},
        'quests': {src[i]['id'] for i in ids if i in src and src[i]['t'] == 'quest' and src[i].get('id')},
    }
    info = load('item-info.json') if os.path.exists(OUT) else {}
    with ThreadPoolExecutor(6) as ex:
        for kind, f in (('npcs', npc), ('quests', quest)):
            have = info.setdefault(kind, {})
            new = sorted(i for i in want[kind] if str(i) not in have)

            def ask(i, f=f):
                try:
                    return i, f(i)
                except Exception as e:  # noqa: BLE001  (asked again next time)
                    print('no answer for %s %s: %s' % (kind, i, str(e)[:80]))
                    return i, None
            for i, v in ex.map(ask, new):
                if v is not None:
                    have[str(i)] = v
            info[kind] = {k: have[k] for k in sorted(have, key=int)}
            print('%s: %d, %d new, %d empty' % (kind, len(have), len(new), sum(not v for v in have.values())))
    json.dump(info, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


if __name__ == '__main__':
    main()
