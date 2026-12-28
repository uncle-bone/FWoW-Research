"""WoWSims' local web app (wowsimforever) as a calculator: one process that loads the item database once and answers
many requests, where the CLI starts and loads it for every sim. Needs grpcio-tools (pip) for WoWSims' messages.

    w = Web('PATH/wowsimforever', 'PATH/wowsims checkout', player)   # with proto/ and assets/database/
    w.post('computeStats', request, w.api.ComputeStatsResult)
    w.close()
"""
import glob
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request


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


class Web:
    def __init__(self, binary, root, player, port=3387):
        """player: the preset of any build (run.player_of), to load the items with."""
        self.api, self.common, D, U = messages(os.path.abspath(os.path.join(root, 'proto')))
        db = database(D, U, os.path.join(root, 'assets', 'database'))
        self.url = 'http://127.0.0.1:%d/' % port  # not "localhost": Windows tries IPv6 first and waits 2 s
        env = dict(os.environ, DO_NOT_TRACK='1')  # no error reports from this robot
        self.p = subprocess.Popen([binary, '-launch=false', '-nvc', '-host', '127.0.0.1:%d' % port], env=env,
                                  stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            self._wait()
            # the app keeps every item it was ever sent: send them all once, with any valid character
            from google.protobuf import json_format
            first = json_format.ParseDict({'raid': {'parties': [{'players': [dict(player, equipment={'items': []})]}]},
                                           'skipRotation': True}, self.api.ComputeStatsRequest())
            first.raid.parties[0].players[0].database.CopyFrom(db)
            err = self.post('computeStats', first, self.api.ComputeStatsResult).error_result
            if err:
                raise RuntimeError(err[:500])
        except BaseException:
            self.close()
            raise

    def _wait(self):
        for _ in range(100):
            if self.p.poll() is not None:
                raise RuntimeError('wowsimforever stopped (%s)' % self.p.returncode)
            try:
                urllib.request.urlopen(self.url + 'version', timeout=2).read()
                return
            except (urllib.error.URLError, OSError):
                time.sleep(0.2)
        raise RuntimeError('wowsimforever did not answer')

    def post(self, path, req, result):
        r = urllib.request.Request(self.url + path, data=req.SerializeToString(), headers={'Content-Type': 'application/x-protobuf'})
        res = result()
        res.ParseFromString(urllib.request.urlopen(r, timeout=300).read())
        return res

    def raid_sim(self, setup, iterations, seed):
        """Sim a setup of run.setup_of, as the CLI does (individualSimRequest in cmd/wowsimcli). Returns the player's
        metrics; an error of the sim raises."""
        from google.protobuf import json_format
        req = self.api.RaidSimRequest()
        json_format.ParseDict({
            'raid': {'parties': [{'players': [setup['player']], 'buffs': setup['partyBuffs']}] + [{} for _ in range(4)],
                     'buffs': setup['raidBuffs'], 'debuffs': setup['debuffs'], 'tanks': setup.get('tanks', []),
                     'targetDummies': setup.get('targetDummies', 0)},
            'encounter': setup['encounter'], 'simOptions': {'iterations': iterations, 'randomSeed': str(seed)},
            'type': 'SimTypeIndividual'}, req)
        p = req.raid.parties[0].players[0]
        if 3 not in (p.profession1, p.profession2):  # ring enchants need Enchanting
            for i in (10, 11):
                if i < len(p.equipment.items):
                    p.equipment.items[i].enchant = 0
        res = self.post('raidSim', req, self.api.RaidSimResult)
        if res.HasField('error') and res.error.message:
            raise RuntimeError(res.error.message[:4000])
        return res.raid_metrics.parties[0].players[0]

    def close(self):
        self.p.kill()
