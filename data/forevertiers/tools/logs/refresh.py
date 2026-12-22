"""Raid numbers from real logs: Warcraft Logs (forever.warcraftlogs.com) public API v2 -> data/logs.json.

    WCL_CLIENT_ID=... WCL_CLIENT_SECRET=... python tools/logs/refresh.py [--top 100] [--check]

The API needs a client (free): https://www.warcraftlogs.com/api/clients -> "Create Client", any name, redirect URL
https://forevertiers.github.io, NOT public client. Its id and secret go in the repo secrets WCL_CLIENT_ID and
WCL_CLIENT_SECRET (Settings -> Secrets and variables -> Actions); .github/workflows/update-logs.yml reads them.
The site pages of Warcraft Logs sit behind a bot check, so only the API is used.

Nothing is hard-coded about the game: the raids are the zones of the API whose names match data/raids.json (the
raids the site lists), the classes and specs come from gameData. For every boss and spec it reads the top
`--top` parses (characterRankings: DPS for DPS and tanks, HPS for healers) and keeps their median and how many
parses there were (one run reads the bosses read longest ago, until the API's points run out). A spec's number is the mean of its per-boss medians, over the bosses with at least MIN_PARSES.

It is the ceiling of skilled players in real raids, not a sim: comp, buffs and fight length vary per log.
"""
import argparse
import base64
import datetime
import json
import os
import pathlib
import re
import statistics
import sys
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'data/logs.json'
HOSTS = ['https://forever.warcraftlogs.com', 'https://www.warcraftlogs.com']
MIN_PARSES = 10

# site spec id -> (class slug, spec names WCL might use, in order of preference)
SPECS = {
    'warrior-arms': ('Warrior', ['Arms']), 'warrior-fury': ('Warrior', ['Fury']),
    'warrior-protection': ('Warrior', ['Protection']),
    'paladin-holy': ('Paladin', ['Holy']), 'paladin-protection': ('Paladin', ['Protection']),
    'paladin-retribution': ('Paladin', ['Retribution']),
    'hunter-beast-mastery': ('Hunter', ['BeastMastery', 'Beast Mastery']),
    'hunter-marksmanship': ('Hunter', ['Marksmanship']), 'hunter-survival': ('Hunter', ['Survival']),
    'rogue-assassination': ('Rogue', ['Assassination']), 'rogue-combat': ('Rogue', ['Combat']),
    'rogue-subtlety': ('Rogue', ['Subtlety']),
    'priest-discipline': ('Priest', ['Discipline']), 'priest-holy': ('Priest', ['Holy']),
    'priest-shadow': ('Priest', ['Shadow']),
    'shaman-elemental': ('Shaman', ['Elemental']), 'shaman-enhancement': ('Shaman', ['Enhancement']),
    'shaman-restoration': ('Shaman', ['Restoration']), 'shaman-tank': ('Shaman', ['Tank', 'Warden']),
    'mage-arcane': ('Mage', ['Arcane']), 'mage-fire': ('Mage', ['Fire']), 'mage-frost': ('Mage', ['Frost']),
    'warlock-affliction': ('Warlock', ['Affliction']), 'warlock-demonology': ('Warlock', ['Demonology']),
    'warlock-destruction': ('Warlock', ['Destruction']),
    'druid-balance': ('Druid', ['Balance']), 'druid-feral-dps': ('Druid', ['Feral', 'Cat']),
    'druid-feral-tank': ('Druid', ['Guardian', 'Bear']), 'druid-restoration': ('Druid', ['Restoration']),
}


def norm(s):
    return re.sub(r'[^a-z0-9]', '', s.lower())


def note(kind, msg):
    """Print, and on GitHub Actions also show it on the run's public page as an annotation."""
    print(('::%s::' % kind if os.environ.get('GITHUB_ACTIONS') else '') + msg)


def roles():
    js = (ROOT / 'assets/js/specs.js').read_text(encoding='utf-8')
    return dict(re.findall(r"\{ id: '([a-z-]+)', cls: '[a-z]+', role: '([a-z]+)'", js))


class API:
    def __init__(self, cid, secret):
        self.cid, self.secret, self.host, self.token, self.calls = cid, secret, None, None, 0

    def login(self):
        auth = base64.b64encode(('%s:%s' % (self.cid, self.secret)).encode()).decode()
        last = None
        for h in HOSTS:
            try:
                req = urllib.request.Request(h + '/oauth/token', data=b'grant_type=client_credentials',
                                             headers={'Authorization': 'Basic ' + auth, 'User-Agent': 'forever-tiers'})
                self.token = json.load(urllib.request.urlopen(req, timeout=30))['access_token']
                self.host = h
                if self.q('{ rateLimitData { limitPerHour pointsSpentThisHour } }'):
                    return
            except Exception as e:  # noqa: BLE001
                last = e
        raise RuntimeError('Warcraft Logs login failed on %s: %s' % (', '.join(HOSTS), last))

    def raw(self, query, tries=3):
        """The whole answer, errors included (a rankings query can come back with data and errors)."""
        body = json.dumps({'query': query}).encode()
        for i in range(tries):
            try:
                req = urllib.request.Request(self.host + '/api/v2/client', data=body, headers={
                    'Authorization': 'Bearer ' + self.token, 'Content-Type': 'application/json', 'User-Agent': 'forever-tiers'})
                out = json.load(urllib.request.urlopen(req, timeout=60))
                self.calls += 1
                return out
            except Exception:  # noqa: BLE001
                if i == tries - 1:
                    raise
                time.sleep(5 * (i + 1))

    def q(self, query, tries=3):
        body = json.dumps({'query': query}).encode()
        for i in range(tries):
            try:
                req = urllib.request.Request(self.host + '/api/v2/client', data=body, headers={
                    'Authorization': 'Bearer ' + self.token, 'Content-Type': 'application/json', 'User-Agent': 'forever-tiers'})
                out = json.load(urllib.request.urlopen(req, timeout=60))
                self.calls += 1
                if out.get('errors') and not out.get('data'):
                    raise RuntimeError(json.dumps(out['errors'])[:500])
                return out['data']
            except Exception:  # noqa: BLE001
                if i == tries - 1:
                    raise
                time.sleep(5 * (i + 1))


def zones(api, want):
    """The raid zones the API lists by default (worldData.zones: the current ruleset; the expansion also holds
    copies with other encounter ids and "Complete Raid" speed-run zones) whose names match the site's raids."""
    d = api.q('{ worldData { zones { id name frozen encounters { id name } } } }')
    found = []
    for z in d['worldData']['zones'] or []:
        n = norm(z['name'])
        if 'complete' not in n and z['encounters'] and any(w in n or n in w for w in want):
            found.append(z)
    return found


def spec_map(api):
    d = api.q('{ gameData { classes { id name slug specs { id name slug } } } }')
    cls = {norm(c['slug'] or c['name']): c for c in d['gameData']['classes'] or []}
    out, missing = {}, []
    for sid, (c, names) in SPECS.items():
        k = cls.get(norm(c))
        sp = k and next((s for n in names for s in k['specs'] if norm(s['slug'] or s['name']) == norm(n)), None)
        if sp:
            out[sid] = (k['slug'] or k['name'], sp['slug'] or sp['name'])
        else:
            missing.append(sid)
    return out, missing


def amounts(r):
    """characterRankings JSON -> list of numbers, and the parse count the API reports."""
    if isinstance(r, str):
        r = json.loads(r)
    rows = (r or {}).get('rankings') or []
    vals = [float(x.get('amount', x.get('total', 0)) or 0) for x in rows]
    return [v for v in vals if v > 0], int((r or {}).get('count') or len(vals))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--top', type=int, default=100, help='parses read per boss and spec (one API page)')
    ap.add_argument('--check', action='store_true', help='print, write nothing')
    a = ap.parse_args()
    cid, sec = os.environ.get('WCL_CLIENT_ID'), os.environ.get('WCL_CLIENT_SECRET')
    if not cid or not sec:
        note('warning', 'WCL_CLIENT_ID / WCL_CLIENT_SECRET not set: nothing to do')
        return 0
    api = API(cid, sec)
    try:
        api.login()
    except Exception as e:  # noqa: BLE001
        note('error', 'Warcraft Logs login failed: check the secrets WCL_CLIENT_ID (the full id, with dashes) and WCL_CLIENT_SECRET. %s' % str(e)[:200])
        return 1
    raids = json.load(open(ROOT / 'data/raids.json', encoding='utf-8'))['raids']
    want = {norm(re.sub(r'^the ', '', r['name'], flags=re.I)) for r in raids}
    zs = zones(api, want)
    if not zs:
        raise RuntimeError('no Warcraft Logs zone matches %s' % sorted(want))
    smap, missing = spec_map(api)
    role = roles()
    # The API also caps "database points" for rankings, far below the hourly limit: one run reads as many bosses as
    # it can, the ones read longest ago first, and keeps the rest from the last data/logs.json.
    prev = json.load(open(OUT, encoding='utf-8')) if OUT.exists() else {}
    read = dict(prev.get('read') or {})
    per = {sid: dict((prev.get('specs') or {}).get(sid, {}).get('bosses') or {}) for sid in smap}
    todo = sorted(((z, e) for z in zs for e in z['encounters']), key=lambda ze: read.get(str(ze[1]['id']), ''))
    now = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    done = 0
    for z, e in todo:
        fields = []
        for sid, (c, sp) in smap.items():
            metric = 'hps' if role.get(sid) == 'healer' else 'dps'
            fields.append('s_%s: characterRankings(className: "%s", specName: "%s", metric: %s, page: 1)'
                          % (sid.replace('-', '_'), c, sp, metric))
        out = api.raw('{ worldData { encounter(id: %d) { %s } } }' % (e['id'], ' '.join(fields)))
        errs = out.get('errors') or []
        if any('points' in (x.get('message') or '') for x in errs):
            note('notice', 'Logged in. API points used up after %d bosses: the rest keep their last numbers' % done)
            break
        if errs:
            raise RuntimeError('%s: %s' % (e['name'], json.dumps(errs)[:500]))
        enc = ((out.get('data') or {}).get('worldData') or {}).get('encounter') or {}
        eid = str(e['id'])
        for sid in smap:
            vals, count = amounts(enc.get('s_' + sid.replace('-', '_')))
            vals = sorted(vals, reverse=True)[:a.top]
            if vals:
                per[sid][eid] = [round(statistics.median(vals), 1), count]
            else:
                per[sid].pop(eid, None)
        read[eid] = now
        done += 1
        print('%-28s %-30s %d specs with parses' % (z['name'], e['name'], sum(1 for s in per if eid in per[s])))
    if not done:
        note('notice', 'Logged in, but no boss read (API points used up): data/logs.json left as it is')
        return 0
    specs = {}
    for sid, bosses in per.items():
        ok = [v[0] for v in bosses.values() if v[1] >= MIN_PARSES]
        if ok:
            specs[sid] = {'metric': 'hps' if role.get(sid) == 'healer' else 'dps', 'value': round(statistics.mean(ok), 1),
                          'bosses': bosses, 'parses': sum(v[1] for v in bosses.values()), 'n': len(ok)}
    data = {
        'source': 'Warcraft Logs', 'url': api.host, 'top': a.top, 'minParses': MIN_PARSES,
        'generated': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'zones': [{'id': z['id'], 'name': z['name'], 'encounters': [{'id': e['id'], 'name': e['name']} for e in z['encounters']]} for z in zs],
        'specs': specs, 'unmapped': missing, 'read': read,
    }
    print('%d zones, %d specs with numbers, %d not found in gameData %s, %d API calls'
          % (len(zs), len(specs), len(missing), missing, api.calls))
    if a.check:
        print(json.dumps(data, indent=1)[:3000])
        return 0
    if not specs:
        print('no spec has enough parses yet: data/logs.json left as it is')
        return 0
    json.dump(data, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    note('notice', 'Logged in: %d bosses read, %d specs with numbers' % (done, len(specs)))
    print('wrote', OUT)
    return 0


if __name__ == '__main__':
    sys.exit(main())
