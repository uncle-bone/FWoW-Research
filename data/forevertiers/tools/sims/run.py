"""Sim every Forever Tiers build with the WoWSims Forever CLI and write data/sims.json.

All builds share one raid: the same raid, party and individual buffs, the same debuffs and the same boss
(a level 63 raid target, 3 min +-5 s, single target). Tanks fight a boss that hits them and get the sim's healing
model. So the numbers compare across specs, which the spec presets alone do not: each preset brings its own buffs.

usage: python run.py --cli PATH/wowsimcli --specs PATH/ui/specs --version v1.0.36 [--iterations 25000] [--jobs 4]
"""
import argparse, concurrent.futures as cf, copy, datetime, json, os, re, statistics, subprocess, sys, tempfile, time
import urllib.request

sys.path.insert(0, os.path.dirname(__file__))
from builds import BUILDS  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'data', 'sims.json')
SPELLS = os.path.join(ROOT, 'data', 'spells.json')
GUIDES = os.path.join(ROOT, 'data', 'talent-builds.json')
TRI = {'TristateEffectMissing': 0, 'TristateEffectRegular': 1, 'TristateEffectImproved': 2}
MAX_RAID_PIECES = 2  # a pre-raid set may hold one or two items the raid loot guides also list (some Warrior sets do)
TANK_BOSS_DAMAGE = 4000  # boss swing for tanks: hard enough to matter, low enough that no pre-raid tank dies (a dead tank takes no damage and would look better)
HEALING_MODEL = {'hps': 985, 'cadenceSeconds': 0.3, 'cadenceVariation': 0.64, 'absorbFrac': 0.015,
                 'burstWindow': 6, 'inspirationUptime': 0.25}


def cli(args, inp=None):
    r = subprocess.run([A.cli] + args, capture_output=True, text=True, input=inp, encoding='utf-8')
    if r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).strip()[:800])
    return r.stdout


def parse_siml(path):
    return json.loads(cli(['siml', 'parse', '-json', path]))


def mini(sim, cons):
    """Consumable names -> ids, through the sim's own name table."""
    text = 'siml 1\nspec %s\n\nconsumables:\n%s\n' % (sim, '\n'.join('  ' + c for c in cons))
    with tempfile.NamedTemporaryFile('w', suffix='.siml', delete=False, encoding='utf-8') as f:
        f.write(text)
    try:
        return parse_siml(f.name)['player']
    finally:
        os.unlink(f.name)


def moved(path):
    """A preset WoWSims moved: gear_sets/x.gear.json may now be gear_sets/x/x_preraid.gear.json (v1.0.81 did it to
    the Rogue gear). Only the pre-raid file is taken, never a BiS one; anything else stays missing."""
    if os.path.exists(path):
        return path
    d, f = os.path.split(path)
    stem, ext = f.split('.', 1)
    for c in (os.path.join(d, stem, '%s_preraid.%s' % (stem, ext)), os.path.join(os.path.dirname(d), '%s_preraid.%s' % (stem, ext))):
        if os.path.exists(c):
            print('note: %s moved to %s' % (path, c), flush=True)
            return c
    return path


def load(path):
    path = moved(path)
    if path.endswith('.json'):
        return json.load(open(path, encoding='utf-8'))
    return parse_siml(path)


def merge_env(dst, src):
    for k, v in (src or {}).items():
        if isinstance(v, bool):
            dst[k] = dst.get(k, False) or v
        elif isinstance(v, (int, float)):
            dst[k] = max(dst.get(k, 0), v)
        elif isinstance(v, str) and v in TRI:
            dst[k] = v if TRI[v] >= TRI.get(dst.get(k), -1) else dst[k]
        else:
            dst.setdefault(k, v)


def spec_dir(b):
    return os.path.join(A.specs, b['dir'])


def guide_talents(b):
    """The Wowhead guide build a sim build maps to (builds.py `wh`), or None."""
    if not b.get('wh') or not os.path.exists(GUIDES):
        return None
    spec, i = b['wh']
    g = json.load(open(GUIDES, encoding='utf-8'))['specs'][spec]['builds'][i]
    if g['mode'] != 'pve':
        raise RuntimeError('wh %s/%d is a %s build' % (spec, i, g['mode']))
    return g['t']


def raid_pieces(items):
    """How many of these equipped items drop in a raid (data/raids.json)."""
    raid = json.load(open(os.path.join(ROOT, 'data', 'raids.json'), encoding='utf-8'))['items']
    return sum(str(x.get('id')) in raid for x in items)


def player_of(b):
    p, setup = preset_player(b)
    if b.get('pre'):  # the preset now wears raid gear: use WoWSims' own pre-raid set of the spec
        g = load(os.path.join(spec_dir(b), b['pre']))
        p['equipment'] = g.get('equipment', g)
    # Every build is compared in pre-raid gear. WoWSims sometimes swaps a preset to raid gear; that must not slip in.
    n = raid_pieces(p.get('equipment', {}).get('items', []))
    if n > MAX_RAID_PIECES:
        raise RuntimeError('the preset wears %d raid items: point `pre` in builds.py at its pre-raid set' % n)
    t = guide_talents(b)
    if t:
        p['talentsString'] = t
    return p, setup


def preset_player(b):
    d = spec_dir(b)
    if b['src'] == 'siml':
        setup = parse_siml(os.path.join(d, 'defaults.siml'))
        p = setup['player']
        if b.get('build'):
            p.update(parse_siml(os.path.join(d, b['build']))['player'])
        if b.get('apl'):
            apl = load(os.path.join(d, b['apl']))
            p['rotation'] = dict(apl.get('rotation', apl), type='TypeAPL')
        if p.get('rotation', {}).get('type') != 'TypeAPL':
            raise RuntimeError('rotation is %s, not an APL: the CLI would sim no rotation' % p.get('rotation', {}).get('type'))
        return p, setup
    if b['src'] == 'buildjson':
        j = json.load(open(os.path.join(d, b['file']), encoding='utf-8'))
        if b.get('gear') and not j['player'].get('equipment', {}).get('items'):
            g = load(os.path.join(d, b['gear']))
            j['player']['equipment'] = g.get('equipment', g)
        if b.get('talents') and not j['player'].get('talentsString'):
            j['player']['talentsString'] = b['talents']
        return j['player'], j
    base = mini(b['sim'], b['cons'])
    field = next(k for k, v in base.items() if isinstance(v, dict) and k != 'consumables')
    p = {'class': base['class'], 'consumables': base['consumables'], field: {'options': b['opts']},
         'talentsString': b['talents']}
    gear = load(os.path.join(d, b['gear']))
    p['equipment'] = gear.get('equipment', gear) if 'items' not in gear else gear
    if b.get('apl'):
        apl = load(os.path.join(d, b['apl']))
        p['rotation'] = dict(apl.get('rotation', apl), type='TypeAPL')
        for v in p['rotation'].get('valueVariables', []):
            if v['name'] in b.get('aplvars', {}):
                v['value'] = {'const': {'val': b['aplvars'][v['name']]}}
    else:
        p['rotation'] = {'type': 'TypeSimple', 'simple': {'specRotationJson': json.dumps(b['simple'])}}
    p.update(b['player'])
    return p, {}


def environment(sources):
    env = {'raidBuffs': {}, 'partyBuffs': {}, 'debuffs': {}, 'buffs': {}}
    for s in sources:
        for k in ('raidBuffs', 'partyBuffs', 'debuffs'):
            merge_env(env[k], s.get(k))
        merge_env(env['buffs'], (s.get('player') or {}).get('buffs'))
    return env


def setup_of(b, env, encounter, gear=None, iterations=None, seed=None):
    """Everything one build is simmed with, as WoWSims' IndividualSimSettings."""
    p, _ = player_of(b)
    p = copy.deepcopy(p)
    if gear is not None:
        p['equipment'] = {'items': copy.deepcopy(gear)}
    p['buffs'] = env['buffs']
    role = b.get('role', 'dps')
    enc = copy.deepcopy(encounter)
    settings = {'iterations': iterations or A.iterations}
    if seed:
        settings['fixedRngSeed'] = str(seed)
    setup = {'settings': settings, 'raidBuffs': env['raidBuffs'], 'partyBuffs': env['partyBuffs'],
             'debuffs': env['debuffs'], 'player': p, 'encounter': enc}
    if role == 'tank':
        setup['tanks'] = [{'type': 'Player'}]
        enc['targets'][0]['minBaseDamage'] = TANK_BOSS_DAMAGE
        p['healingModel'] = HEALING_MODEL
        p['inFrontOfTarget'] = True
    if role == 'healer':
        setup['targetDummies'] = 10  # the raid it heals: the sim's RaidHealing10 case
    return setup


def run_one(b, env, encounter, gear=None, iterations=None, seed=None, brief=False):
    """Sim one build. gear replaces its equipment (a list of {id, enchant}); seed fixes the random numbers, so two
    gear sets simmed with one seed differ by the gear alone; brief returns just the role's number."""
    setup = setup_of(b, env, encounter, gear, iterations, seed)
    p, role = setup['player'], b.get('role', 'dps')
    tmp = tempfile.mkdtemp()
    sj, ss, so = (os.path.join(tmp, n) for n in ('setup.json', 'setup.siml', 'out.json'))
    json.dump(setup, open(sj, 'w', encoding='utf-8'))
    open(ss, 'w', encoding='utf-8').write(cli(['siml', 'print', '-kind', 'siml', '-spec', b['sim'], sj]))
    t0 = time.time()
    cli(['sim', '--infile', ss, '--outfile', so])
    out = json.load(open(so, encoding='utf-8'))
    if out.get('error'):
        raise RuntimeError(str(out['error'])[:4000])
    pm = out['raidMetrics']['parties'][0]['players'][0]
    if brief:
        k = {'dps': 'dps', 'healer': 'hps', 'tank': 'dtps'}[role]
        return round(pm.get(k, {}).get('avg', 0) or 0, 2), round(pm.get(k, {}).get('stdev', 0) or 0, 2)
    avg = lambda k: round(pm.get(k, {}).get('avg', 0) or 0, 1)  # noqa: E731
    total = 0
    acts = {}
    for a in pm.get('actions', []):
        dmg = sum(t.get('damage', 0) for t in a.get('targets', []))
        heal = sum(t.get('healing', 0) + t.get('shielding', 0) for t in a.get('targets', []))
        v = heal if role == 'healer' else dmg
        if v <= 0:
            continue
        i = a['id']
        key = ('spell', i['spellId']) if i.get('spellId') else ('item', i['itemId']) if i.get('itemId') else ('other', i.get('otherId'))
        acts[key] = acts.get(key, 0) + v
        total += v
    for pet in pm.get('pets', []):
        dmg = sum(sum(t.get('damage', 0) for t in a.get('targets', [])) for a in pet.get('actions', []))
        if dmg > 0 and role != 'healer':
            acts[('pet', pet.get('name', 'Pet'))] = acts.get(('pet', pet.get('name', 'Pet')), 0) + dmg
            total += dmg
    heal_total = sum(t.get('healing', 0) for a in pm.get('actions', []) for t in a.get('targets', []))
    shield_total = sum(t.get('shielding', 0) for a in pm.get('actions', []) for t in a.get('targets', []))
    top = sorted(acts.items(), key=lambda kv: -kv[1])[:8]
    breakdown = [{'t': k[0], 'id': k[1], 'pct': round(100 * v / total, 1)} for k, v in top] if total else []
    res = {
        'id': b['id'], 'spec': b['spec'], 'name': b['name'], 'role': role, 'exp': bool(b.get('exp')),
        'testing': bool(b.get('testing')), 'dps': avg('dps'), 'dpsSd': round(pm['dps']['stdev'], 1),
        'tps': avg('threat'), 'dtps': avg('dtps'), 'hps': avg('hps'), 'tmi': avg('tmi'),
        'death': round(100 * (pm.get('chanceOfDeath') or 0), 1), 'oom': round(pm.get('secondsOomAvg') or 0, 1),
        'talents': p.get('talentsString'), 'wh': list(b['wh']) if guide_talents(b) else None, 'race': p.get('race'), 'gear': [x.get('id') for x in p.get('equipment', {}).get('items', [])],
        'breakdown': breakdown,
        'absorbPct': round(100 * shield_total / (heal_total + shield_total), 1) if heal_total + shield_total else 0,
        'hpsActions': heal_total + shield_total, 'seconds': round(time.time() - t0, 1),
    }
    return res


def spell_names(ids):
    """Spell names and icons for the breakdown, from Wowhead's Forever tooltips (cached in data/spells.json)."""
    cache = json.load(open(SPELLS, encoding='utf-8')) if os.path.exists(SPELLS) else {}
    for kind, sid in ids:
        key = '%s:%s' % (kind, sid)
        if key in cache or kind not in ('spell', 'item'):
            continue
        entry = {}
        for loc, lid in (('en', 0), ('pt', 8)):
            url = 'https://nether.wowhead.com/forever/%stooltip/%s/%s?dataEnv=16&locale=%d' % ('pt/' if loc == 'pt' else '', kind, sid, lid)
            try:
                req = urllib.request.Request(url, headers={'User-Agent': 'forever-tiers-sims'})
                j = json.load(urllib.request.urlopen(req, timeout=20))
                entry[loc] = j.get('name')
                entry['ic'] = j.get('icon') or entry.get('ic')
            except Exception:  # noqa: BLE001
                pass
            time.sleep(0.2)
        if entry.get('en'):
            cache[key] = entry
    json.dump(cache, open(SPELLS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)


def main():
    global A
    ap = argparse.ArgumentParser()
    ap.add_argument('--cli', required=True)
    ap.add_argument('--specs', required=True, help='ui/specs of the WoWSims Forever checkout at --version')
    ap.add_argument('--version', required=True)
    ap.add_argument('--iterations', type=int, default=25000)
    ap.add_argument('--jobs', type=int, default=os.cpu_count() or 2)
    ap.add_argument('--only', help='comma list of build ids')
    A = ap.parse_args()

    sources = []
    encounter = None
    for b in BUILDS:
        if b['src'] == 'siml' and not b.get('build') or b['src'] == 'buildjson':
            try:
                _, s = player_of(b)
            except Exception as e:  # noqa: BLE001  (run_one fails on it too and records the error)
                print('%-20s preset not read: %s' % (b['id'], e), flush=True)
                continue
            sources.append(s)
            if encounter is None and s.get('encounter') and b.get('role', 'dps') == 'dps':
                encounter = s['encounter']
    env = environment(sources)
    builds = [b for b in BUILDS if not A.only or b['id'] in A.only.split(',')]
    results, errors = [], {}
    with cf.ThreadPoolExecutor(max(1, A.jobs // 2)) as ex:
        futs = {ex.submit(run_one, b, env, encounter): b for b in builds}
        for f in cf.as_completed(futs):
            b = futs[f]
            try:
                r = f.result()
                results.append(r)
                print('%-20s dps %7.1f  hps %6.1f  dtps %6.1f  tps %7.1f  (%ss)' % (r['id'], r['dps'], r['hps'], r['dtps'], r['tps'], r['seconds']), flush=True)
            except Exception as e:  # noqa: BLE001
                errors[b['id']] = str(e)
                print('%-20s FAILED %s' % (b['id'], e), flush=True)
    results.sort(key=lambda r: [x['id'] for x in BUILDS].index(r['id']))
    spell_names({(x['t'], x['id']) for r in results for x in r['breakdown']})
    data = {
        'source': 'WoWSims Forever', 'sim': A.version, 'repo': 'https://github.com/wowsims/forever',
        'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'iterations': A.iterations,
        'scenario': {'duration': encounter['duration'], 'variation': encounter['durationVariation'],
                     'targetLevel': encounter['targets'][0]['level'], 'targets': 1, 'tankBossDamage': TANK_BOSS_DAMAGE,
                     'tankHealingHps': HEALING_MODEL['hps'], 'gear': 'Phase 1 pre-raid (WoWSims presets)',
                     'raidBuffs': sorted(env['raidBuffs']), 'debuffs': sorted(env['debuffs']),
                     'partyBuffs': sorted(env['partyBuffs']), 'buffs': sorted(env['buffs'])},
        'builds': results, 'errors': errors,
    }
    if os.path.exists(OUT):
        # a partial run keeps the other builds; a build that failed keeps its last numbers, marked stale
        old = json.load(open(OUT, encoding='utf-8'))
        done = {x['id'] for x in results}
        ids = [x['id'] for x in BUILDS]
        keep = [dict(r, stale=r['id'] in errors or r.get('stale', False)) for r in old.get('builds', [])
                if r['id'] not in done and r['id'] in ids and (A.only or r['id'] in errors)]
        data['builds'] = sorted(keep + results, key=lambda r: ids.index(r['id']))
    json.dump(data, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print('wrote', OUT, len(data['builds']), 'builds,', len(errors), 'errors')
    return 1 if len(errors) == len(builds) else 0


if __name__ == '__main__':
    sys.exit(main())
