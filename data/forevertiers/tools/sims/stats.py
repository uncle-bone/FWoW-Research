"""Character stats of every gear set of data/gear.json (pre-BiS, best per raid, BiS) -> data/gear-stats.json.

    python tools/sims/stats.py --web PATH/wowsimforever --cli PATH/wowsimcli --specs PATH/ui/specs --version v1.0.138

--specs is ui/specs of a WoWSims checkout that also has proto, assets/database and ui/sim/constants.

The numbers are WoWSims' own character sheet: its local web app (wowsimforever) answers /computeStats, what the stats
panel of the page asks. Nothing is calculated here but the display units. Two sheets per set, both for the race, talents
and enchants the build is simmed with:
  solo  the character alone: gear, enchants and talents, no raid buff and no consumable
  raid  with the raid, party and individual buffs and the consumables every build is simmed with (boss debuffs do not
        count: they are on the boss)
Each set keeps the list of its items: the addon only shows the stats of a set that is still the one in gear.json.
Needs grpcio-tools (pip), to read WoWSims' message definitions.
"""
import argparse
import concurrent.futures as cf
import copy
import datetime
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import gear as G  # noqa: E402
import run as R  # noqa: E402
from web import Web  # noqa: E402

OUT = os.path.join(R.ROOT, 'data', 'gear-stats.json')
BASE_DEFENSE = 300  # level 60; the sheet of WoWSims adds it to the defense rating
DEFENSE_RATING_PER_LEVEL = None  # read from WoWSims' ui/sim/constants/mechanics.ts

# Our key -> WoWSims' name. Order and groups are the ones of WoWSims' stats panel; the addon groups them in Core.lua.
STATS = {
    'hp': 'StatHealth', 'mana': 'StatMana', 'hp5': 'StatHP5',
    'str': 'StatStrength', 'agi': 'StatAgility', 'sta': 'StatStamina', 'int': 'StatIntellect', 'spi': 'StatSpirit',
    'ap': 'StatAttackPower', 'fap': 'StatFeralAttackPower', 'rap': 'StatRangedAttackPower', 'arp': 'StatArmorPenetration',
    'sp': 'StatSpellDamage', 'heal': 'StatHealingPower', 'arcane': 'StatArcaneDamage', 'fire': 'StatFireDamage',
    'frost': 'StatFrostDamage', 'holy': 'StatHolyDamage', 'nature': 'StatNatureDamage', 'shadow': 'StatShadowDamage',
    'pierce': 'StatSpellPiercing', 'mp5': 'StatMP5', 'armor': 'StatArmor',
    'rArcane': 'StatArcaneResistance', 'rFire': 'StatFireResistance', 'rFrost': 'StatFrostResistance',
    'rNature': 'StatNatureResistance', 'rShadow': 'StatShadowResistance',
}
PCT = {
    'mHit': 'PseudoStatMeleeHitPercent', 'mCrit': 'PseudoStatMeleeCritPercent', 'mHaste': 'PseudoStatMeleeHastePercent',
    'ohHit': 'PseudoStatOffHandHitPercent', 'ohCrit': 'PseudoStatOffHandCritPercent',
    'rHit': 'PseudoStatRangedHitPercent', 'rCrit': 'PseudoStatRangedCritPercent', 'rHaste': 'PseudoStatRangedHastePercent',
    'exp': 'PseudoStatExpertisePercent', 'sHit': 'PseudoStatSpellHitPercent', 'sCrit': 'PseudoStatSpellCritPercent',
    'sHaste': 'PseudoStatSpellHastePercent', 'dodge': 'PseudoStatDodgePercent', 'parry': 'PseudoStatParryPercent',
    'block': 'PseudoStatBlockPercent',
}
SCHOOLS = ('arcane', 'fire', 'frost', 'holy', 'nature', 'shadow')
MELEE = ('mHit', 'mCrit', 'mHaste', 'ohHit', 'ohCrit')
RANGED = ('rap', 'rHit', 'rCrit', 'rHaste')


def raid_request(api, b, player, env, gear, buffed):
    """The raid the build is simmed in (see run.run_one), or the character alone."""
    from google.protobuf import json_format
    p = copy.deepcopy(player)
    p['equipment'] = {'items': copy.deepcopy(gear)}
    if buffed:
        p['buffs'] = env['buffs']
    else:
        p.pop('buffs', None)
        p.pop('consumables', None)
    if 'Enchanting' not in (p.get('profession1'), p.get('profession2')):  # as the sim does: ring enchants need Enchanting
        for i in (10, 11):
            p['equipment']['items'][i].pop('enchant', None)
    party = {'players': [p]}
    raid = {'parties': [party]}
    if buffed:
        party['buffs'], raid['buffs'], raid['debuffs'] = env['partyBuffs'], env['raidBuffs'], env['debuffs']
    if b.get('role') == 'tank':
        raid['tanks'] = [{'type': 'Player'}]
    # the presets may name fields and values as SIML does: the CLI reads them into WoWSims' own JSON
    return json_format.ParseDict({'raid': raid, 'skipRotation': True}, api.ComputeStatsRequest(), ignore_unknown_fields=False)


def sheet(ps, C, cls, tank):
    """The stats worth a row for this character, in the units of the sheet; zeros are left out."""
    f = ps.final_stats
    st = {k: f.stats[C.Stat.Value(v)] for k, v in STATS.items()}
    pc = {k: f.pseudo_stats[C.PseudoStat.Value(v)] for k, v in PCT.items()}
    pseudo = lambda n: f.pseudo_stats[C.PseudoStat.Value(n)]  # noqa: E731
    for s in SCHOOLS:  # a school's row is the whole power of that school; it only shows when the gear favours it
        st[s] = st[s] + st['sp'] if st[s] else 0
    out = {k: int(round(v)) for k, v in st.items()}
    out.update({k: round(v, 2) for k, v in pc.items()})
    out['def'] = int(BASE_DEFENSE + f.stats[C.Stat.Value('StatDefenseRating')] / DEFENSE_RATING_PER_LEVEL + 0.5)
    bv = f.stats[C.Stat.Value('StatBlockValue')]
    if out['block']:
        bv = bv * (pseudo('PseudoStatBlockValueMultiplier') or 1) if bv > 0 else bv
        out['blockValue'] = int(bv + max(0, st['str'] * pseudo('PseudoStatBlockValuePerStrength') - 1))
    return {k: v for k, v in out.items() if v}


def parts(b):
    yield 'pre', b['pre']
    for k, v in b['raids'].items():
        yield k, v
    yield 'bis', b['bis']


def main():
    global DEFENSE_RATING_PER_LEVEL
    ap = argparse.ArgumentParser()
    for a in ('web', 'cli', 'specs', 'version'):
        ap.add_argument('--' + a, required=True)
    ap.add_argument('--mechanics', help="ui/sim/constants/mechanics.ts (default: beside --specs)")
    ap.add_argument('--only')
    ap.add_argument('--out', default=OUT)
    A = ap.parse_args()
    R.A = argparse.Namespace(cli=A.cli, specs=A.specs)
    import re
    text = open(A.mechanics or os.path.join(A.specs, '..', 'sim', 'constants', 'mechanics.ts'), encoding='utf-8').read()
    DEFENSE_RATING_PER_LEVEL = float(re.search(r'DEFENSE_RATING_PER_DEFENSE_LEVEL\s*=\s*([\d.]+)', text).group(1))
    gear = G.load_json('data/gear.json')
    todo = [b for b in R.BUILDS if b['id'] in gear['builds'] and (not A.only or b['id'] in A.only.split(','))]
    shared = [b for b in R.BUILDS if b['src'] == 'siml' and not b.get('build') or b['src'] == 'buildjson']
    # each preset is read once: every read starts the CLI
    need = {b['id']: b for b in shared + todo}
    presets, errors = {}, {}
    with cf.ThreadPoolExecutor(os.cpu_count() or 4) as pool:
        futs = {k: pool.submit(R.player_of, b) for k, b in need.items()}
        for k, f in futs.items():
            try:
                presets[k] = f.result()
            except Exception as e:  # noqa: BLE001
                errors[k] = 'preset not read: %s' % str(e)[:300]
                print('%-20s %s' % (k, errors[k]), flush=True)
    env = R.environment([presets[b['id']][1] for b in shared if b['id'] in presets])
    todo = [b for b in todo if b['id'] in presets]

    def one(b):
        res = {}
        for name, part in parts(gear['builds'][b['id']]):
            g = G.unpack(part['gear'])
            res[name] = {'gear': [x[0] for x in part['gear']]}
            for mode in ('solo', 'raid'):
                answer = server.post('computeStats', raid_request(api, b, presets[b['id']][0], env, g, mode == 'raid'), api.ComputeStatsResult)
                if answer.error_result:
                    raise RuntimeError(answer.error_result[:500])
                ps = answer.raid_stats.parties[0].players[0]
                res[name][mode] = sheet(ps, C, b['dir'].split('/')[0], b.get('role') == 'tank')
        return res

    server = Web(A.web, os.path.join(A.specs, '..', '..'), presets[todo[0]['id']][0])
    api, C = server.api, server.common
    builds = {}
    try:
        with cf.ThreadPoolExecutor(6) as pool:
            futs = {b['id']: pool.submit(one, b) for b in todo}
            for bid, f in futs.items():
                try:
                    builds[bid] = {'race': presets[bid][0].get('race'), 'sets': f.result()}
                except Exception as e:  # noqa: BLE001
                    errors[bid] = repr(e)[:500]
                    print('%-20s FAILED %s' % (bid, errors[bid]), flush=True)
    finally:
        server.close()
    data = {'source': 'WoWSims Forever', 'sim': A.version, 'gear': gear['generated'],
            'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'builds': builds, 'errors': errors}
    json.dump(data, open(A.out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('wrote', A.out, len(builds), 'builds,', len(errors), 'errors')
    return 1 if errors and not builds else 0


if __name__ == '__main__':
    sys.exit(main())
