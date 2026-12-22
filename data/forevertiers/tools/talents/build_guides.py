"""Turn the Wowhead Forever talent-build guides (tools/talents/wowhead_raw.txt) into data/talent-builds.json.

wowhead_raw.txt is one build per line: page|heading|tab|talent string (spaces ignored)|guide updated.
It is read off https://www.wowhead.com/forever/guide/classes/<class>/<spec>/talent-builds-pve-<role>,
where each build is embedded as [talent=<class>/<code>]. Wowhead blocks scripted fetches, so the
file is refreshed by hand (see README). Every string is checked against data/talents.json.
"""
import json, re, sys, collections
ROOT = __file__.rsplit('tools', 1)[0]
trees = json.load(open(ROOT + 'data/talents.json', encoding='utf-8'))['classes']
PAGE = {  # wowhead page -> (spec id, role) ; feral page serves both feral specs
 'warrior/arms': 'warrior-arms', 'warrior/fury': 'warrior-fury', 'warrior/protection': 'warrior-protection',
 'paladin/holy': 'paladin-holy', 'paladin/protection': 'paladin-protection', 'paladin/retribution': 'paladin-retribution',
 'hunter/beast-mastery': 'hunter-beast-mastery', 'hunter/marksmanship': 'hunter-marksmanship', 'hunter/survival': 'hunter-survival',
 'rogue/assassination': 'rogue-assassination', 'rogue/combat': 'rogue-combat', 'rogue/subtlety': 'rogue-subtlety',
 'priest/discipline': 'priest-discipline', 'priest/holy': 'priest-holy', 'priest/shadow': 'priest-shadow',
 'shaman/elemental': 'shaman-elemental', 'shaman/enhancement': 'shaman-enhancement', 'shaman/restoration': 'shaman-restoration',
 'mage/arcane': 'mage-arcane', 'mage/fire': 'mage-fire', 'mage/frost': 'mage-frost',
 'warlock/affliction': 'warlock-affliction', 'warlock/demonology': 'warlock-demonology', 'warlock/destruction': 'warlock-destruction',
 'druid/balance': 'druid-balance', 'druid/feral': 'druid-feral-dps', 'druid/restoration': 'druid-restoration',
}
ROLE = {'healer': ['paladin/holy', 'priest/discipline', 'priest/holy', 'shaman/restoration', 'druid/restoration'],
        'tank': ['warrior/protection', 'paladin/protection']}
def role(p): return next((r for r, ps in ROLE.items() if p in ps), 'dps')

def check(cls, code):
    parts = code.split('-')
    assert len(parts) <= 3, code
    total = 0
    for tree, part in zip(trees[cls], parts):
        assert len(part) <= len(tree['talents']), (code, tree['en'])
        for t, d in zip(tree['talents'], part):
            assert int(d) <= t['max'], (code, t['en'], d)
            total += int(d)
    assert total <= 51, (code, total)
    return '-'.join(parts + [''] * (3 - len(parts))).rstrip('-') or code, total

def ctx(h):
    h = h.lower()
    if 'pvp' in h: return 'pvp'
    r, d = 'raid' in h, 'dungeon' in h
    return 'raid+dungeon' if r and d else 'raid' if r else 'dungeon' if d else 'pve'

out = collections.OrderedDict()
seen = set()
for line in open(ROOT + 'tools/talents/wowhead_raw.txt', encoding='utf-8'):
    if not line.strip(): continue
    page, head, tab, code, upd = line.rstrip('\n').split('|')
    code = code.replace(' ', '')
    low = head.lower()
    if 'leveling' in low or 'openworld' in low: continue
    spec = PAGE[page]
    if 'hybrid tank' in low: spec = 'druid-feral-tank'
    cls = page.split('/')[0]
    code, pts = check(cls, code)
    c = ctx(head)
    s0 = out.get(spec)
    dup = s0 and next((x for x in s0['builds'] if x['t'] == code and (x['mode'] == 'pvp') == (c == 'pvp')), None)
    if dup:  # same build listed for raid and dungeon (or twice): keep one, widen its context
        if {dup['ctx'], c} == {'raid', 'dungeon'}: dup['ctx'] = 'raid+dungeon'
        continue
    s = out.setdefault(spec, {'url': f'https://www.wowhead.com/forever/guide/classes/{page}/talent-builds-pve-{role(page)}',
                              'updated': upd.replace('/', '-'), 'builds': []})
    s['builds'].append({'mode': 'pvp' if c == 'pvp' else 'pve', 'ctx': c, 'name': tab, 't': code, 'pts': pts,
                        'melee': 'melee' in low or None, 'weave': 'weaving' in low or None})
for s in out.values():
    for b in s['builds']:
        for k in ('melee', 'weave'):
            if not b[k]: b.pop(k)
json.dump({'source': 'Wowhead', 'note': 'Talent builds from the Wowhead WoW: Forever class guides, PvE and PvP sections.',
           'checked': sys.argv[1] if len(sys.argv) > 1 else '', 'specs': out},
          open(ROOT + 'data/talent-builds.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(len(out), 'specs', sum(len(s['builds']) for s in out.values()), 'builds')
for k, s in out.items(): print(k, [(b['ctx'], b['name'], b['pts']) for b in s['builds']])
