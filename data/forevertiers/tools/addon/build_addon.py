"""Builds the Forever Tiers in-game addon from the site's data -> dist/ForeverTiers/ and dist/ForeverTiers.zip.

    python tools/addon/build_addon.py [--out dist]

The addon code lives in addon/ForeverTiers/ (Core.lua, Locale.lua, ForeverTiers.toc). This script copies it and writes
Data.lua from data/gear.json (sim gear per build), data/raids.json (where raid items drop), data/bis.json (where the
pre-BiS items come from) and data/item-info.json (where NPCs stand, quest levels) and
data/gear-stats.json (the character sheet of each gear set, tools/sims/stats.py), and stamps the version (the date of the gear data) in the .toc. The site's deploy runs it,
so https://forevertiers.github.io/ForeverTiers.zip always holds the numbers the site shows.
"""
import argparse
import json
import os
import shutil
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'tools', 'sims'))
from gear import boss_items  # noqa: E402
from item_info import usable  # noqa: E402
SRC = os.path.join(ROOT, 'addon', 'ForeverTiers')
CONS = ['flaskId', 'elixirIds', 'foodId', 'resourcePotId', 'offensivePotId', 'defensivePotId', 'conjuredId',
        'mhImbueId', 'mhWeaponImbueId', 'ohImbueId', 'ohWeaponImbueId', 'swapMhImbueId', 'explosiveId', 'extraIds']


# Raid doors: raid id -> game map id, x, y. The Barrow Deeps' is the one in Winterspring. Checked against the entrances
# in two other addons (QuestieDB and Forever Dungeon Journal); a new raid without a line here only shows its name.
DOORS = {'hyjal': [2482, 89.6, 32.7], 'barrow': [1452, 49.9, 47.3], 'onyxia': [1445, 52.6, 76.8]}


def load(p):
    return json.load(open(os.path.join(ROOT, p), encoding='utf-8'))


def lua(v, ind=''):
    """Python value -> Lua literal (dicts with int keys become [n]= entries)."""
    if v is None:
        return 'nil'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(round(v, 2)) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return '"' + v.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'
    if isinstance(v, (list, tuple)):
        return '{' + ','.join(lua(x, ind) for x in v) + '}'
    if isinstance(v, dict):
        parts = []
        for k, x in v.items():
            key = f'[{k}]' if isinstance(k, int) else (k if str(k).isidentifier() else f'[{lua(str(k))}]')
            parts.append(f'{key}={lua(x, ind)}')
        return '{' + ','.join(parts) + '}'
    raise TypeError(type(v))


def data():
    gear, raids, bis = load('data/gear.json'), load('data/raids.json'), load('data/bis.json')
    info = load('data/item-info.json')
    sheets = load('data/gear-stats.json')['builds'] if os.path.exists(os.path.join(ROOT, 'data', 'gear-stats.json')) else {}
    stat_keys = sorted({k for b in sheets.values() for s in b['sets'].values() for m in ('solo', 'raid') for k in s[m]})
    slots = gear['slots']
    raid_list = [{'id': r['id'], 'name': r['name'], 'bosses': r['bosses']} for r in raids['raids']]
    # raid items, with the boss drops only the pre-BiS lists name (same rule as the gear sim); Lua is 1-based
    extra = load('data/item-src.json') if os.path.exists(os.path.join(ROOT, 'data', 'item-src.json')) else {}
    raid_item = {k: [v[0], v[1] + 1] + ([v[4]] if v[1] < 0 and len(v) > 4 and v[4] else []) for k, v in boss_items(raids, bis, extra).items()}

    # where each pre-BiS item comes from (the first spec list that names a source wins)
    src = {}
    for spec in bis.values():
        for s in spec['slots']:
            for it in s['items']:
                if it['id'] in src or it['id'] in raid_item:
                    continue
                x = it.get('src')
                if usable(x):
                    src[it['id']] = [x['t'], x.get('n', ''), it.get('zone', ''), x.get('id') or 0]
                elif it.get('zone'):
                    src[it['id']] = ['zone', '', it['zone']]

    # and what WoWSims' database says of the items no list names
    for k, x in extra.items():
        if int(k) not in src and int(k) not in raid_item:
            src[int(k)] = [x['t'], x.get('n', ''), x.get('z', ''), x.get('id') or 0]

    def sheet(bid, name, p):
        """The stats of a set, one number per stat_keys; None when they were worked out for other items."""
        s = (sheets.get(bid) or {}).get('sets', {}).get(name)
        if not s or s['gear'] != [g[0] for g in p['gear']]:
            missing.append('%s/%s' % (bid, name))
            return None
        return {m: [s[m].get(k, 0) for k in stat_keys] for m in ('solo', 'raid')}

    missing = []

    def part(bid, set_name, p):
        out = {'value': p['value'], 'gear': [g[0] for g in p['gear']]}
        if 'base' in p:
            out['base'] = p['base']
        ups = {}
        for name, lst in (p.get('upgrades') or {}).items():
            ups[slots.index(name) + 1] = [[c['id'], c['gain']] for c in lst]
        if ups:
            out['up'] = ups
        alts = {slots.index(name) + 1: [[c['id'], c['gain']] for c in lst] for name, lst in (p.get('alts') or {}).items()}
        if alts:
            out['alts'] = alts
        stats = sheet(bid, set_name, p)
        if stats:
            out['stats'] = stats
        return out

    builds, order = {}, []
    for bid, b in gear['builds'].items():
        c = b.get('consumables') or {}
        cons = []
        for k in CONS:
            v = c.get(k)
            if v:
                cons.append([k, v if isinstance(v, list) else [v]])
        builds[bid] = {
            'cls': b['spec'].split('-')[0].upper(), 'spec': b['spec'], 'name': b['name'], 'role': b['role'],
            'lower': bool(b.get('lowerBetter')), 'pre': part(bid, 'pre', b['pre']),
            'raids': {r: part(bid, r, v) for r, v in b['raids'].items()}, 'bis': part(bid, 'bis', b['bis']), 'cons': cons,
        }
        race = (sheets.get(bid) or {}).get('race')
        if race:
            builds[bid]['race'] = race.removeprefix('Race')
        order.append(bid)
    if missing:
        print('no stats for %d sets (tools/sims/stats.py has not run on this gear): %s' % (len(missing), ', '.join(missing[:6])))
    return {
        'statKeys': stat_keys,
        'sim': gear['sim'], 'generated': gear['generated'], 'iterations': gear['iterations'],
        'raids': raid_list, 'doors': {r['id']: DOORS[r['id']] for r in raid_list if r['id'] in DOORS}, 'raidItem': raid_item, 'src': src, 'order': order, 'builds': builds,
        # items only one faction can get (1 Alliance, 2 Horde), and the same item of the other faction
        'faction': {int(k): x['f'] for k, x in extra.items() if 'f' in x},
        'twin': {int(k): x['twin'] for k, x in extra.items() if 'twin' in x},
        # where to walk without the Polestar addon: NPC id -> {area id, x, y}; quest id -> quest level
        'npc': {int(k): v for k, v in info['npcs'].items() if v and (v[1] or v[2])},
        'quest': {int(k): v for k, v in info['quests'].items() if v},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default=os.path.join(ROOT, 'dist'))
    A = ap.parse_args()
    d = data()
    dest = os.path.join(A.out, 'ForeverTiers')
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    version = d['generated'][:10].replace('-', '.')
    for f in os.listdir(SRC):
        if not f.endswith(('.lua', '.toc')):
            shutil.copy(os.path.join(SRC, f), os.path.join(dest, f))  # the icon
            continue
        text = open(os.path.join(SRC, f), encoding='utf-8').read()
        if f.endswith('.toc'):
            text = text.replace('@VERSION@', version)
        open(os.path.join(dest, f), 'w', encoding='utf-8', newline='\n').write(text)
    body = ('-- Generated by tools/addon/build_addon.py from the Forever Tiers site data. Do not edit.\n'
            'local _, ns = ...\n'
            'ns.data = ' + lua(d) + '\n')
    open(os.path.join(dest, 'Data.lua'), 'w', encoding='utf-8', newline='\n').write(body)
    zpath = os.path.join(A.out, 'ForeverTiers.zip')
    with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED) as z:
        for f in sorted(os.listdir(dest)):
            z.write(os.path.join(dest, f), 'ForeverTiers/' + f)
    print('built', zpath, version, len(d['builds']), 'builds,', os.path.getsize(zpath) // 1024, 'KB')


if __name__ == '__main__':
    main()
