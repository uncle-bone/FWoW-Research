"""Talent trees for the site, from WoWSims Forever's tree files plus Wowhead's Forever tooltips.

Usage: python talents.py --trees PATH/ui/sim/talents/trees --version vX

Writes data/talents.json: per class, three trees in the game's order, each talent with its grid
place, max rank, prerequisite, spell id, icon and EN/PT name. The talents string of a build has one
digit per talent of a tree, in the order the tree file lists them, trees joined by '-'
(WoWSims ui/sim/talents/talents_string.ts), so the site reads it against this file.
"""
import argparse, concurrent.futures as cf, datetime, json, os, threading, time, urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'data', 'talents.json')
CACHE = os.path.join(ROOT, 'data', 'spells.json')  # shared with run.py: 'spell:<id>' -> {en, pt, ic}

CLASSES = ['warrior', 'paladin', 'hunter', 'rogue', 'priest', 'shaman', 'mage', 'warlock', 'druid']
TREE_PT = {
    'Arms': 'Armas', 'Fury': 'Fúria', 'Protection': 'Proteção', 'Holy': 'Sagrado', 'Retribution': 'Retribuição',
    'Beast Mastery': 'Domínio das Feras', 'Marksmanship': 'Precisão', 'Survival': 'Sobrevivência',
    'Assassination': 'Assassinato', 'Combat': 'Combate', 'Subtlety': 'Subterfúgio',
    'Discipline': 'Disciplina', 'Shadow': 'Sombra', 'Elemental': 'Elemental', 'Enhancement': 'Aperfeiçoamento',
    'Restoration': 'Restauração', 'Arcane': 'Arcano', 'Fire': 'Fogo', 'Frost': 'Gélido',
    'Affliction': 'Suplício', 'Demonology': 'Demonologia', 'Destruction': 'Destruição',
    'Balance': 'Equilíbrio', 'Feral Combat': 'Combate Feral',
}
lock = threading.Lock()


def tooltip(sid, loc):
    url = 'https://nether.wowhead.com/forever/%stooltip/spell/%s?dataEnv=16&locale=%d' % ('pt/' if loc == 'pt' else '', sid, 8 if loc == 'pt' else 0)
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': 'forever-tiers-sims'})
            return json.load(urllib.request.urlopen(req, timeout=20))
        except Exception:  # noqa: BLE001
            time.sleep(1 + attempt)
    return {}


def fetch(sid, cache):
    key = 'spell:%s' % sid
    if key in cache and cache[key].get('pt') and cache[key].get('ic'):
        return
    entry = dict(cache.get(key, {}))
    for loc in ('en', 'pt'):
        j = tooltip(sid, loc)
        if j.get('name'):
            entry[loc] = j['name']
        entry['ic'] = j.get('icon') or entry.get('ic')
    if entry.get('en'):
        with lock:
            cache[key] = entry


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--trees', required=True, help='ui/sim/talents/trees of the WoWSims Forever checkout')
    ap.add_argument('--version', required=True)
    ap.add_argument('--jobs', type=int, default=6)
    a = ap.parse_args()

    trees = {c: json.load(open(os.path.join(a.trees, c + '.json'), encoding='utf-8')) for c in CLASSES}
    cache = json.load(open(CACHE, encoding='utf-8')) if os.path.exists(CACHE) else {}
    ids = sorted({t['spellId'] for c in trees.values() for tr in c for t in tr['talents']})
    with cf.ThreadPoolExecutor(a.jobs) as ex:
        list(ex.map(lambda s: fetch(s, cache), ids))
    json.dump(cache, open(CACHE, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)

    out = {'source': 'WoWSims Forever talent trees + Wowhead Forever tooltips', 'sim': a.version,
           'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'), 'classes': {}}
    missing = 0
    for c, cls in trees.items():
        out['classes'][c] = []
        for tr in cls:
            tl = []
            for t in tr['talents']:
                e = cache.get('spell:%s' % t['spellId'], {})
                missing += not e
                x = {'r': t['location']['rowIdx'], 'c': t['location']['colIdx'], 'max': t['maxPoints'], 'id': t['spellId'],
                     'en': e.get('en') or t['fancyName'], 'pt': e.get('pt') or e.get('en') or t['fancyName'], 'ic': e.get('ic')}
                if t.get('prereqLocation'):
                    x['pre'] = [t['prereqLocation']['rowIdx'], t['prereqLocation']['colIdx']]
                tl.append(x)
            out['classes'][c].append({'en': tr['name'], 'pt': TREE_PT.get(tr['name'], tr['name']), 'bg': tr.get('backgroundUrl'), 'talents': tl})
    json.dump(out, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('wrote %s: %d talents, %d without a Wowhead tooltip' % (OUT, len(ids), missing))


if __name__ == '__main__':
    main()
