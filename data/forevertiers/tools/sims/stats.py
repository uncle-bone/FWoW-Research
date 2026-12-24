"""Character stats of every gear set of data/gear.json (pre-BiS, best per raid, BiS) -> data/gear-stats.json.

    python tools/sims/stats.py --web PATH/wowsimforever --cli PATH/wowsimcli --specs PATH/ui/specs --protos PATH/proto
                                --database PATH/assets/database --version v1.0.138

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
import glob
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(__file__))
import gear as G  # noqa: E402
import run as R  # noqa: E402

OUT = os.path.join(R.ROOT, 'data', 'gear-stats.json')
PORT = 3387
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


def messages(protos):
    """WoWSims' protobuf messages, compiled from its .proto files at this version."""
    import grpc_tools
    from grpc_tools import protoc
    out = tempfile.mkdtemp()
    files = [os.path.basename(f) for f in glob.glob(os.path.join(protos, '*.proto'))]
    wkt = os.path.join(os.path.dirname(grpc_tools.__file__), '_proto')
    if protoc.main(['protoc', '-I' + protos, '-I' + wkt, '--python_out=' + out] + files):
        raise RuntimeError('the .proto files did not compile')
    sys.path.insert(0, out)
    import api_pb2
    import common_pb2
    import db_pb2
    import ui_pb2
    return api_pb2, common_pb2, db_pb2, ui_pb2


def database(D, U, folder):
    """Every item, enchant and consumable the sim knows, as the CLI builds it (sim/core/database_load.go). The web app
    has none of its own: the page sends the ones it needs, and the app keeps what it was sent."""
    ui = U.UIDatabase()
    for f in ('db.bin', 'leftover_db.bin'):
        p = os.path.join(folder, f)
        if os.path.exists(p):
            ui.MergeFromString(open(p, 'rb').read())
    db = D.SimDatabase()
    for name in ('item_effect_rand_prop_points', 'random_suffixes', 'consumables', 'spell_effects'):
        getattr(db, name).extend(getattr(ui, name))
    for src, dst in ((ui.items, db.items), (ui.enchants, db.enchants)):
        for x in src:
            y = dst.add()
            for fd in y.DESCRIPTOR.fields:  # the sim's item is the page's item without its icon, sources and so on
                if fd.name not in x.DESCRIPTOR.fields_by_name:
                    raise RuntimeError('the database has no field %s' % fd.name)
                v = getattr(x, fd.name)
                if fd.is_repeated or fd.message_type:
                    if fd.is_repeated and fd.message_type and fd.message_type.GetOptions().map_entry:
                        for k in v:
                            getattr(y, fd.name)[k].CopyFrom(v[k])
                    elif fd.is_repeated:
                        getattr(y, fd.name).extend(v)
                    elif x.HasField(fd.name):
                        getattr(y, fd.name).CopyFrom(v)
                else:
                    setattr(y, fd.name, v)
    return db


def ask(api, req):
    r = urllib.request.Request('http://127.0.0.1:%d/computeStats' % PORT, data=req.SerializeToString(),
                               headers={'Content-Type': 'application/x-protobuf'})
    res = api.ComputeStatsResult()
    res.ParseFromString(urllib.request.urlopen(r, timeout=60).read())
    if res.error_result:
        raise RuntimeError(res.error_result[:500])
    return res.raid_stats.parties[0].players[0]


def raid_request(api, b, player, env, gear, buffed, db=None):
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
    req = json_format.ParseDict({'raid': raid, 'skipRotation': True}, api.ComputeStatsRequest(), ignore_unknown_fields=False)
    if db:
        req.raid.parties[0].players[0].database.CopyFrom(db)
    return req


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


def start(web):
    env = dict(os.environ, DO_NOT_TRACK='1')  # no error reports from this robot
    p = subprocess.Popen([web, '-launch=false', '-nvc', '-host', '127.0.0.1:%d' % PORT], env=env,
                         stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(100):
        if p.poll() is not None:
            raise RuntimeError('wowsimforever stopped (%s)' % p.returncode)
        try:
            urllib.request.urlopen('http://127.0.0.1:%d/version' % PORT, timeout=2).read()
            return p
        except (urllib.error.URLError, OSError):
            time.sleep(0.2)
    p.kill()
    raise RuntimeError('wowsimforever did not answer')


def main():
    global DEFENSE_RATING_PER_LEVEL
    ap = argparse.ArgumentParser()
    for a in ('web', 'cli', 'specs', 'protos', 'version'):
        ap.add_argument('--' + a, required=True)
    ap.add_argument('--mechanics', help="ui/sim/constants/mechanics.ts (default: beside --specs)")
    ap.add_argument('--database', required=True, help='assets/database of the WoWSims checkout')
    ap.add_argument('--only')
    ap.add_argument('--out', default=OUT)
    A = ap.parse_args()
    R.A = argparse.Namespace(cli=A.cli, specs=A.specs)
    import re
    text = open(A.mechanics or os.path.join(A.specs, '..', 'sim', 'constants', 'mechanics.ts'), encoding='utf-8').read()
    DEFENSE_RATING_PER_LEVEL = float(re.search(r'DEFENSE_RATING_PER_DEFENSE_LEVEL\s*=\s*([\d.]+)', text).group(1))
    api, C, D, U = messages(os.path.abspath(A.protos))
    db = database(D, U, A.database)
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
                ps = ask(api, raid_request(api, b, presets[b['id']][0], env, g, mode == 'raid'))
                res[name][mode] = sheet(ps, C, b['dir'].split('/')[0], b.get('role') == 'tank')
        return res

    server = start(A.web)
    builds = {}
    try:
        first = todo[0]
        ask(api, raid_request(api, first, presets[first['id']][0], env, [{} for _ in range(17)], False, db))
        with cf.ThreadPoolExecutor(6) as pool:
            futs = {b['id']: pool.submit(one, b) for b in todo}
            for bid, f in futs.items():
                try:
                    builds[bid] = {'race': presets[bid][0].get('race'), 'sets': f.result()}
                except Exception as e:  # noqa: BLE001
                    errors[bid] = repr(e)[:500]
                    print('%-20s FAILED %s' % (bid, errors[bid]), flush=True)
    finally:
        server.kill()
    data = {'source': 'WoWSims Forever', 'sim': A.version, 'gear': gear['generated'],
            'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'builds': builds, 'errors': errors}
    json.dump(data, open(A.out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('wrote', A.out, len(builds), 'builds,', len(errors), 'errors')
    return 1 if errors and not builds else 0


if __name__ == '__main__':
    sys.exit(main())
