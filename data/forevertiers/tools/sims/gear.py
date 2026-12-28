"""Best gear and consumables for every Forever Tiers build, chosen by the WoWSims Forever sim -> data/gear.json.

    python tools/sims/gear.py --cli PATH/wowsimcli --specs PATH/ui/specs --version v1.0.83 [--iterations 1000] [--jobs 4] [--only id,id]
                                [--web PATH/wowsimforever]

--specs is ui/specs of a WoWSims checkout that also has assets/database, proto and ui/sim/player/classes.

Every number is the build simmed by tools/sims/run.py (same raid, buffs, boss, talents and rotation), with one
random seed shared by every gear set of a build: two sets then differ by their gear alone, not by luck.

For each build:
  pool      every item of WoWSims' database the class can wear (tools/sims/itemdb.py) simmed quickly in its slot; the
            best of each slot, with the items of the Wowhead pre-BiS list and raid loot guides, are the candidates below.
  sets      every gear set WoWSims ships in the spec's folder (gear_sets/), simmed with this build. A set holding an item
            from a raid (data/raids.json) is a raid set, the others pre-raid sets.
  pre       the best pre-raid set (no raid item), then improved slot by slot with the items of the Wowhead pre-BiS list
            of the spec (data/bis.json) and the best of the pool, none dropped by a raid: every item that sims higher
            in its slot is kept.
  raids     per raid, starting from `pre`: every item of that raid the spec can use (data/raids.json) simmed in its slot;
            the ones that gain are listed per slot, best first, and the best of each slot are worn together.
  bis       the best possible: the best raid set WoWSims ships (or `pre`) improved with the items of every raid.
  alts      per set: the next best items of each slot when the rest stays. An alternative that beats the chosen item is
            worn instead and the slots are tried again.
  consumables  the consumables the build is simmed with (WoWSims presets).
A swap keeps the enchant of the slot. Items are tried in the slots they fit: rings and trinkets in both, a one-hand
weapon also in the off hand for classes that dual wield. Tanks are rated on damage taken (lower is better).
"""
import argparse
import atexit
import concurrent.futures as cf
import copy
import datetime
import glob
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(__file__))
import run as R  # noqa: E402
from itemdb import ItemDB, kind  # noqa: E402

ROOT = R.ROOT
OUT = os.path.join(ROOT, 'data', 'gear.json')
SEED = 20261220
SLOT = {'head': [0], 'neck': [1], 'shoulders': [2], 'back': [3], 'chest': [4], 'wrists': [5], 'hands': [6], 'waist': [7],
        'legs': [8], 'feet': [9], 'rings': [10, 11], 'trinkets': [12, 13], 'mainhand': [14], 'mainonly': [14], 'weapons': [14], 'dagger': [14],
        'twohand': [14], 'offhand': [15], 'shield': [15], 'ranged': [16], 'wand': [16], 'relic': [16]}
NAMES = ['head', 'neck', 'shoulders', 'back', 'chest', 'wrists', 'hands', 'waist', 'legs', 'feet', 'ring1', 'ring2',
         'trinket1', 'trinket2', 'mainhand', 'offhand', 'ranged']
DUAL = {'warrior', 'rogue', 'hunter'}
SCREEN_ITERATIONS = 200  # the quick look at the whole pool
SCREEN_KEEP = 8  # per slot kind, then simmed in full
ALTS = 6  # alternatives kept per slot
ALTS_PVP = 2  # of them from PvP ranks, which few players reach
ITEM_SRC = os.path.join(ROOT, 'data', 'item-src.json')


INPUTS = ['data/raids.json', 'data/bis.json', 'tools/sims/gear.py', 'tools/sims/itemdb.py', 'tools/sims/web.py', 'tools/sims/builds.py', 'tools/sims/run.py',
          'data/talent-builds.json']


def inputs_hash():
    """One hash of every file the gear choice depends on (with the sim version): the robot sims again when it changes."""
    import hashlib
    h = hashlib.sha1()
    for f in INPUTS:
        p = os.path.join(ROOT, f)
        if os.path.exists(p):
            h.update(open(p, 'rb').read().replace(b'\r\n', b'\n'))
    return h.hexdigest()[:16]


def load_json(p):
    return json.load(open(os.path.join(ROOT, p), encoding='utf-8'))


def norm(gear):
    g = [dict(x) for x in (gear or [])][:17]
    while len(g) < 17:
        g.append({})
    return g


def gear_of(path):
    g = R.load(path)
    g = g.get('equipment', g)
    return norm(g.get('items', []))


class Build:
    def __init__(self, b, env, enc, iters, db, web=None):
        self.db, self.web = db, web
        self.b, self.env, self.enc, self.iters = b, env, enc, iters
        self.tank = b.get('role') == 'tank'
        self.cls = b['dir'].split('/')[0]
        self.cache = {}
        self.sims = 0

    def key(self, g):
        return json.dumps([(x.get('id'), x.get('enchant')) for x in g])

    def value(self, g, iters=None):
        k = (self.key(g), iters or self.iters)
        if k not in self.cache:
            try:
                self.cache[k] = self.sim(g, iters or self.iters)
            except RuntimeError:
                self.cache[k] = None  # the sim refused the set (an item it cannot equip)
            self.sims += 1
        return self.cache[k]

    def sim(self, g, iters):
        if not self.web:
            return R.run_one(self.b, self.env, self.enc, gear=g, iterations=iters, seed=SEED, brief=True)[0]
        m = self.web.raid_sim(R.setup_of(self.b, self.env, self.enc, g, iters, SEED), iters, SEED)
        return round(getattr(m, {'dps': 'dps', 'healer': 'hps', 'tank': 'dtps'}[self.b.get('role', 'dps')]).avg, 2)

    def better(self, a, b):
        """Is value a better than b?"""
        if a is None:
            return False
        if b is None:
            return True
        return a < b if self.tank else a > b

    def gain(self, v, base):
        return round((base - v) if self.tank else (v - base), 2)

    def swaps(self, g, item, slot):
        """The gear sets that put item in the slots of this slot kind."""
        out = []
        idx = list(SLOT.get(slot, []))
        x = self.db.items.get(item) or {}
        if slot in ('offhand', 'shield') and (self.db.items.get(g[14].get('id')) or {}).get('handType') == 4:
            return []  # the main hand holds a two-hand weapon
        if slot in ('mainhand', 'dagger', 'weapons') and self.cls in DUAL and g[15].get('id'):
            idx.append(15)
        for i in idx:
            other = {10: 11, 11: 10, 12: 13, 13: 12, **({14: 15, 15: 14} if x.get('unique') else {})}.get(i)
            worn = [self.db.same(g[k].get('id')) for k in (i, other) if k is not None]
            if self.db.same(item) in worn:
                continue  # already worn, or unique in the other ring/trinket slot
            n = [dict(x) for x in g]
            n[i] = {'id': item, **({'enchant': g[i]['enchant']} if g[i].get('enchant') else {})}
            if slot == 'twohand':
                n[15] = {}
            out.append((i, n))
        return out

    def improve(self, start, cands, pool, passes=3):
        """Up to `passes` rounds of improve_once, each from the last one's gear and with only the items that gained
        before (a swap changes what the others are worth, e.g. the hit cap). The listed gains are the first round's,
        against `start`."""
        g, v, first = self.improve_once(start, cands, pool)
        for _ in range(passes - 1):
            keep = {c['id'] for ups in first.values() for c in ups}
            c2 = [(i, s) for i, s in cands if i in keep]
            g2, v2, _ = self.improve_once(g, c2, pool)
            if not self.better(v2, v):
                break
            g, v = g2, v2
        return g, v, first

    def improve_once(self, start, cands, pool):
        """Sim every candidate in its slots against `start`; wear the best of each slot together.
        Returns (gear, value, per-slot gains)."""
        base = self.value(start)
        tries = [(item, slot, i, g) for item, slot in cands for i, g in self.swaps(start, item, slot)]
        vals = list(pool.map(lambda t: self.value(t[3]), tries))
        found = {}
        for (item, slot, i, g), v in zip(tries, vals):
            if v is None:
                continue
            gn = self.gain(v, base)
            if gn > 0:
                found.setdefault(i, []).append({'id': item, 'gain': gn})
        for i in found:
            found[i].sort(key=lambda x: -x['gain'])
            # one of each pair of faction twins
            found[i] = list({self.db.same(c['id']): c for c in reversed(found[i])}.values())[::-1]
        # wear the best of each slot; rings and trinkets: the two best distinct items across the pair
        g = [dict(x) for x in start]
        used = set()
        for i in sorted(found, key=lambda i: -found[i][0]['gain']):
            pair = {10: 11, 11: 10, 12: 13, 13: 12}.get(i)
            for c in found[i]:
                if c['id'] in used or (pair is not None and self.db.same(g[pair].get('id')) == self.db.same(c['id'])):
                    continue
                g[i] = {'id': c['id'], **({'enchant': start[i]['enchant']} if start[i].get('enchant') else {})}
                if slot_kind(c['id'], cands) == 'twohand':
                    g[15] = {}
                used.add(c['id'])
                break
        v = self.value(g)
        if not self.better(v, base) and v != base:
            # the picks clash (a two-hand with an off-hand, set bonuses): keep the single best swap
            best = max(((i, c) for i in found for c in found[i][:1]), key=lambda t: t[1]['gain'], default=None)
            if best:
                g = [dict(x) for x in start]
                for (item, slot, i, gg) in tries:
                    if item == best[1]['id'] and i == best[0]:
                        g = gg
                        break
                v = self.value(g)
            else:
                g, v = start, base
        return g, v, {NAMES[i]: found[i][:5] for i in sorted(found)}

    def screen(self, g, items, pool):
        """A quick sim of every (item, slot kind, raid) in its slots against g: the SCREEN_KEEP best of each slot kind,
        apart for the pre-raid items and each raid. Only picks what is worth a full sim; its numbers are not kept."""
        tries = [(item, slot, raid, s) for item, slot, raid in items for _, s in self.swaps(g, item, slot)]
        best = {}
        for (item, slot, raid, _), v in zip(tries, pool.map(lambda t: self.value(t[3], SCREEN_ITERATIONS), tries)):
            if v is not None and (item not in best or self.better(v, best[item][0])):
                best[item] = (v, slot, raid)
        groups = {}
        for item, (v, slot, raid) in best.items():
            groups.setdefault((raid, slot), []).append((v, item))
        out = {}
        for (raid, slot), lst in groups.items():
            lst.sort(reverse=not self.tank)
            out.setdefault(raid, []).extend((item, slot) for _, item in lst[:SCREEN_KEEP])
        return out

    def around(self, g, cands, pool, worn):
        """Every other item in its slot of g, best first: [(gain, slot index, item, gear)]. `worn`: other gear sets,
        whose items are tried in the slot they are in."""
        base = self.value(g)
        tries = [(item, i, s) for item, slot in cands for i, s in self.swaps(g, item, slot)]
        for w in worn:
            for i in range(17):
                item = w[i].get('id')
                if i not in (14, 15) and item and all(self.db.same(x.get('id')) != self.db.same(item) for x in g):  # weapons clash (two-hand, off-hand)
                    tries.append((item, i, [{'id': item, **({'enchant': g[i]['enchant']} if g[i].get('enchant') else {})}
                                            if k == i else dict(x) for k, x in enumerate(g)]))
        tries = list({(t[0], t[1]): t for t in tries}.values())
        vals = pool.map(lambda t: self.value(t[2]), tries)
        return sorted(((self.gain(v, base), i, item, s) for (item, i, s), v in zip(tries, vals) if v is not None), key=lambda t: -t[0])

    def settle(self, g, cands, pool, worn=(), rounds=10):
        """Wear what still beats an item of g, one at a time, until nothing does (or `rounds` are over).
        Returns (gear, value, {slot: [{id, gain}]}): the next best items of each slot, a gain below zero being what is
        lost by wearing it instead."""
        for n in range(rounds):
            near = self.around(g, cands, pool, worn)
            if n == rounds - 1 or not near or near[0][0] <= 0:
                break
            done, put = set(), set()
            for gain, i, item, s in near:
                if gain <= 0 or i in done or self.db.same(item) in put:
                    continue
                # the same swap on the gear as it is by now
                new = self.put(g, i, item, s)
                if self.better(self.value(new), self.value(g)):
                    g = new
                    done.add(i)
                    put.add(self.db.same(item))
            if not done:
                break
        out, had = {}, {}
        for gain, i, item, _ in near:
            if not g[i].get('id') or len(out.setdefault(i, [])) >= ALTS:
                continue
            # one of each: the weaker versions of a vendor's item (by level or reputation) share its name and source
            what = had.setdefault(i, [self.what(g[i]['id'])])
            w = self.what(item)
            if w in what or (w[1] == 'pvp' and sum(x[1] == 'pvp' for x in what[1:]) >= ALTS_PVP):
                continue
            what.append(w)
            out[i].append({'id': item, 'gain': gain})
        return g, self.value(g), {NAMES[i]: out[i] for i in sorted(out)}

    def what(self, item):
        item = self.db.same(item)  # the other faction's version often has its own name
        s = self.db.source(item) or {}
        return (self.db.items.get(item, {}).get('name', item), s.get('t'), s.get('raid'))

    def put(self, g, i, item, like):
        """g with item in slot i; the off hand empties when `like`, the tried set, had it empty (a two-hand)."""
        n = [dict(x) for x in g]
        n[i] = {'id': item, **({'enchant': g[i]['enchant']} if g[i].get('enchant') else {})}
        if i == 14 and not like[15].get('id'):
            n[15] = {}
        return n


def cands(lst):
    """(item, slot kind) pairs, each item once; any one-hand weapon kind is 'mainhand'."""
    out, seen = [], set()
    for i, s in lst:
        s = 'mainhand' if s in ('weapons', 'dagger') else 'ranged' if s == 'wand' else s
        if i not in seen:
            seen.add(i)
            out.append((i, s))
    return out


def slot_kind(item, cands):
    return next((s for it, s in cands if it == item), None)


def unpack(p):
    return [({'id': i, **({'enchant': e} if e else {})} if i else {}) for i, e in p]


def packed(g):
    return [[x.get('id') or 0, x.get('enchant') or 0] for x in g]


def boss_items(raids, bis, extra=None):
    """Every raid item: [raid, boss index, slot kind, ilvl] from the raid loot guides (data/raids.json), plus the items
    the Wowhead pre-BiS lists (data/bis.json) say a raid boss drops that the loot guides leave out (quest rewards from a
    boss's head, tokens) and the ones WoWSims' database says a raid drops (extra: data/item-src.json). Those count as
    items of that raid: never pre-raid, and tried in that raid's tab."""
    items = {int(k): v for k, v in raids['items'].items()}
    boss = {}
    for r in raids['raids']:
        for i, n in enumerate(r['bosses']):
            if n != 'Trash Drops':
                boss.setdefault(n, (r['id'], i))
    for spec in bis.values():
        for sl in spec['slots']:
            for x in sl['items']:
                src = x.get('src') or {}
                if x['id'] not in items and src.get('t') == 'npc' and src.get('n') in boss:
                    items[x['id']] = [boss[src['n']][0], boss[src['n']][1], sl['slot'], None]
    for i, x in (extra or {}).items():
        if x['t'] == 'raid' and x.get('slot'):
            items.setdefault(int(i), [x['raid'], x['boss'], x['slot'], x['ilvl'], x.get('n', '')])
    zone = {r['name']: r['id'] for r in raids['raids']}
    for spec in bis.values():  # the lists name some raid drops by the raid alone
        for sl in spec['slots']:
            for x in sl['items']:
                if x.get('zone') in zone:
                    items.setdefault(x['id'], [zone[x['zone']], -1, sl['slot'], None, ''])
    return items


def one(b, env, enc, A, raids, bis, pool, db, web=None):
    t0 = time.time()
    B = Build(b, env, enc, A.iterations, db, web)
    p, _ = R.player_of(b)
    preset = norm(p.get('equipment', {}).get('items'))
    raid_items = boss_items(raids, bis, {i: s for i in db.items for s in [db.source(i)] if db.raid(i) and s})
    other_raid = {i for i in db.items if db.raid(i) and not db.raid(i)[0]}  # a raid the site does not cover
    from_raid = lambda x: x.get('id') in raid_items or x.get('id') in other_raid  # noqa: E731
    # weapons: the hand the game says, whatever list the item is on
    hand = lambda i, slot: kind(db.items[i]) if i in db.items and db.items[i].get('type') == 13 and kind(db.items[i]) else slot  # noqa: E731
    files = sorted(set(glob.glob(os.path.join(R.spec_dir(b), 'gear_sets', '**', '*.gear.*'), recursive=True)))
    sets = []
    for f in files:
        try:
            g = gear_of(f)
        except Exception:  # noqa: BLE001
            continue
        name = os.path.basename(f).split('.')[0]
        sets.append({'name': name, 'raid': any(from_raid(x) for x in g), 'gear': g})
    if not any(B.key(s['gear']) == B.key(preset) for s in sets):
        sets.append({'name': 'preset', 'raid': any(from_raid(x) for x in preset), 'gear': preset})
    if all(s['raid'] for s in sets):  # no clean pre-raid set: the ones with a raid piece or two, without those pieces
        for s in [s for s in sets if sum(from_raid(x) for x in s['gear']) <= R.MAX_RAID_PIECES]:
            sets.append({'name': s['name'], 'raid': False, 'gear': [{} if from_raid(x) else x for x in s['gear']]})
    vals = list(pool.map(lambda s: B.value(s['gear']), sets))
    for s, v in zip(sets, vals):
        s['value'] = v
    ok = [s for s in sets if s['value'] is not None]
    pick = lambda xs: (min if B.tank else max)(xs, key=lambda s: s['value']) if xs else None  # noqa: E731
    pre_set = pick([s for s in ok if not s['raid']]) or pick(ok)
    raid_set = pick([s for s in ok if s['raid']])

    spec = b['spec']
    found = B.screen(pre_set['gear'], db.candidates(B.cls), pool)
    # pre-raid: only items no raid drops (Wowhead's pre-BiS list already holds a few raid pieces)
    pre_c = cands([(x['id'], hand(x['id'], s['slot'])) for s in (bis.get(spec) or {}).get('slots', []) for x in s['items']
                   if not from_raid(x)] + found.get('', []))
    pre_g, pre_v, pre_up = B.improve(pre_set['gear'], pre_c, pool)
    pre_g, pre_v, pre_alts = B.settle(pre_g, pre_c, pool, [s['gear'] for s in ok if not s['raid']])
    # beside the raid items, the pre-raid pieces worth wearing: the chosen ones and the best alternatives of each slot
    near = {c['id'] for lst in pre_alts.values() for c in lst[:3]} | {x.get('id') for x in pre_g}
    near_c = [(i, s) for i, s in pre_c if i in near]

    # the raid items this spec can use, plus the items its own Wowhead pre-BiS list says a raid boss drops
    mine = set(raids['specs'].get(spec, [])) | {x['id'] for sl in (bis.get(spec) or {}).get('slots', []) for x in sl['items']
                                                if x['id'] in raid_items and str(x['id']) not in raids['items']}
    per = {}
    all_c = []
    for r in raids['raids']:
        c = cands([(i, hand(i, raid_items[i][2])) for i in sorted(mine) if raid_items.get(i) and raid_items[i][0] == r['id']]
                  + found.get(r['id'], []))
        all_c += c
        if not c:
            continue
        g, v, up = B.improve(pre_g, c, pool)
        g, v, alts = B.settle(g, cands(c + near_c), pool, [pre_g])
        per[r['id']] = {'base': pre_v, 'value': v, 'upgrades': up, 'alts': alts, 'gear': packed(g)}
    # BiS starts from the best gear found so far: the best WoWSims raid set, the pre-BiS or the gear of one raid
    starts = [('pre', pre_g, pre_v)] + [(k, unpack(v['gear']), v['value']) for k, v in per.items()]
    if raid_set:
        starts.append((raid_set['name'], raid_set['gear'], raid_set['value']))
    from_, start, _ = starts[0]
    for n, g, v in starts[1:]:
        if B.better(v, B.value(start)):
            from_, start = n, g
    bis_g, bis_v, bis_up = B.improve(start, cands(all_c + near_c), pool)
    bis_g, bis_v, bis_alts = B.settle(bis_g, cands(all_c + near_c), pool, [pre_g] + [unpack(v['gear']) for v in per.values()])
    cons = p.get('consumables') or {}
    res = {
        'id': b['id'], 'spec': spec, 'name': b['name'], 'role': b.get('role', 'dps'), 'lowerBetter': B.tank,
        'sets': [{'name': s['name'], 'raid': s['raid'], 'value': s['value']} for s in sets],
        'pre': {'from': pre_set['name'], 'base': pre_set['value'], 'value': pre_v, 'upgrades': pre_up, 'alts': pre_alts, 'gear': packed(pre_g)},
        'raids': per,
        'bis': {'from': from_, 'base': B.value(start),
                'value': bis_v, 'upgrades': bis_up, 'alts': bis_alts, 'gear': packed(bis_g)},
        'consumables': cons, 'sims': B.sims, 'seconds': round(time.time() - t0, 1),
    }
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--cli')
    ap.add_argument('--specs')
    ap.add_argument('--version')
    ap.add_argument('--web', help='wowsimforever: the same sims, answered by one running process (several times faster; needs grpcio-tools)')
    ap.add_argument('--iterations', type=int, default=1000)
    ap.add_argument('--jobs', type=int, default=os.cpu_count() or 2)
    ap.add_argument('--only')
    ap.add_argument('--shard', help='i/n: this run does builds i, i+n, i+2n... (GitHub runs n shards at once)')
    ap.add_argument('--out', default=OUT)
    ap.add_argument('--merge', nargs='+', help='merge the --out files of the shards into data/gear.json')
    ap.add_argument('--needed', action='store_true', help='print true when the sim version or an input changed, else false')
    A = ap.parse_args()
    if A.needed:
        old = json.load(open(OUT, encoding='utf-8')) if os.path.exists(OUT) else {}
        print('true' if old.get('sim') != A.version or old.get('inputs') != inputs_hash() else 'false')
        return 0
    if A.merge:
        return merge(A.merge)
    if not A.version or (not A.needed and not (A.cli and A.specs)):
        ap.error('--version is needed, and --cli and --specs to sim')
    R.A = argparse.Namespace(cli=A.cli, specs=A.specs, iterations=A.iterations, jobs=A.jobs, only=None, version=A.version)
    sources, enc = [], None
    for b in R.BUILDS:
        if b['src'] == 'siml' and not b.get('build') or b['src'] == 'buildjson':
            try:
                _, s = R.player_of(b)
            except Exception as e:  # noqa: BLE001  (that build fails on its own below; the others go on)
                print('%-20s preset not read: %s' % (b['id'], e), flush=True)
                continue
            sources.append(s)
            if enc is None and s.get('encounter') and b.get('role', 'dps') == 'dps':
                enc = s['encounter']
    env = R.environment(sources)
    raids, bis = load_json('data/raids.json'), load_json('data/bis.json')
    db = ItemDB(os.path.abspath(os.path.join(A.specs, '..', '..')), raids)
    # a preset is read through the CLI: once per build, not once per sim
    read, kept = R.player_of, {}
    R.player_of = lambda b: kept[b['id']] if b['id'] in kept else kept.setdefault(b['id'], read(b))
    builds = [b for b in R.BUILDS if not A.only or b['id'] in A.only.split(',')]
    if A.shard:
        i, n = map(int, A.shard.split('/'))
        builds = builds[i::n]
    web = None
    if A.web:
        from web import Web
        web = Web(A.web, os.path.join(A.specs, '..', '..'), R.player_of(builds[0])[0])
        atexit.register(web.close)
    old = json.load(open(OUT, encoding='utf-8')) if os.path.exists(OUT) and not A.shard else {}
    out, errors = dict(old.get('builds') or {}) if A.only else {}, {}
    with cf.ThreadPoolExecutor(max(1, A.jobs)) as pool:
        for b in builds:
            try:
                r = one(b, env, enc, A, raids, bis, pool, db, web)
                out[b['id']] = r
                print('%-20s pre %s -> %s  bis %s  raids %s  (%d sims, %ss)' % (
                    b['id'], r['pre']['base'], r['pre']['value'], r['bis']['value'],
                    {k: v['value'] for k, v in r['raids'].items()}, r['sims'], r['seconds']), flush=True)
            except Exception as e:  # noqa: BLE001
                errors[b['id']] = str(e)[:500]
                print('%-20s FAILED %s' % (b['id'], e), flush=True)
    ids = [b['id'] for b in R.BUILDS]
    data = {'source': 'WoWSims Forever', 'sim': A.version, 'iterations': A.iterations, 'seed': SEED,
            'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'), 'inputs': inputs_hash(),
            'slots': NAMES, 'builds': {k: out[k] for k in sorted(out, key=lambda k: ids.index(k) if k in ids else 999)},
            'errors': errors}
    src = {str(i): x for i in sorted(item_ids(data)) for x in [db.source(i)] if x}
    for i in [x['twin'] for x in src.values() if 'twin' in x]:
        src[str(i)] = db.source(i)
    if A.shard:
        data['src'] = src
    else:
        write_src(src)
    json.dump(data, open(A.out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    if not A.shard:
        names(data)
    print('wrote', A.out, len(data['builds']), 'builds,', len(errors), 'errors')
    return 1 if errors and len(errors) == len(builds) else 0


def write_src(src):
    json.dump({k: src[k] for k in sorted(src, key=int)}, open(ITEM_SRC, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


def item_ids(data):
    ids = set()
    for b in data['builds'].values():
        for part in [b['pre'], b['bis']] + list(b['raids'].values()):
            ids.update(x[0] for x in part['gear'] if x[0])
            ids.update(c['id'] for k in ('upgrades', 'alts') for ups in (part.get(k) or {}).values() for c in ups)
        c = b.get('consumables') or {}
        for k, v in c.items():
            ids.update(v if isinstance(v, list) else [v] if isinstance(v, int) else [])
    return ids


def names(data):
    """Names (English and Portuguese), quality and icon of every item gear.json shows, from the Wowhead tooltips, into
    data/items.json. An id Wowhead has no item for is left out (the site then shows its number)."""
    sys.path.insert(0, os.path.join(ROOT, 'tools', 'guides'))
    from wowhead import tooltip  # noqa: E402
    path = os.path.join(ROOT, 'data', 'items.json')
    items = json.load(open(path, encoding='utf-8'))
    new = 0
    src = json.load(open(ITEM_SRC, encoding='utf-8')) if os.path.exists(ITEM_SRC) else {}
    for i in sorted(item_ids(data) | {x['twin'] for x in src.values() if 'twin' in x}):
        if str(i) in items:
            continue
        try:
            en = tooltip('item', i)
            if not en.get('name'):
                continue
            pt = tooltip('item', i, 8)
            items[str(i)] = {'n': en['name'], 'q': en['quality'], 'ic': en['icon'], 'pt': pt.get('name') or en['name']}
            new += 1
        except Exception as e:  # noqa: BLE001
            print('no Wowhead item %s: %s' % (i, str(e)[:80]))
    items = {k: items[k] for k in sorted(items, key=int)}
    json.dump(items, open(path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('items.json: %d new items' % new)


def merge(files):
    """Join the shards; a build that failed in its shard keeps its numbers from the last data/gear.json."""
    parts = [json.load(open(f, encoding='utf-8')) for f in files]
    old = json.load(open(OUT, encoding='utf-8')) if os.path.exists(OUT) else {}
    builds, errors = {}, {}
    for p in parts:
        builds.update(p['builds'])
        errors.update(p['errors'])
    for k in errors:
        if k in (old.get('builds') or {}) and k not in builds:
            builds[k] = dict(old['builds'][k], stale=True)
    ids = [b['id'] for b in R.BUILDS]
    src = json.load(open(ITEM_SRC, encoding='utf-8')) if os.path.exists(ITEM_SRC) else {}
    for p in parts:
        src.update(p.pop('src', {}))
    data = dict(parts[0], builds={k: builds[k] for k in sorted(builds, key=lambda k: ids.index(k) if k in ids else 999)},
                errors=errors)
    json.dump(data, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    ids = item_ids(data)
    ids |= {x['twin'] for k, x in src.items() if int(k) in ids and 'twin' in x}
    write_src({k: v for k, v in src.items() if int(k) in ids})
    print('merged', len(files), 'shards:', len(builds), 'builds,', len(errors), 'errors')
    names(data)
    return 1 if not builds else 0


if __name__ == '__main__':
    sys.exit(main())
