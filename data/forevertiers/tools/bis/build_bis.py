"""Refresh data/bis.json from the Wowhead Forever "BiS gear" guides.

    python tools/bis/build_bis.py SPEC [SPEC ...]      refresh those specs (ids as in data/bis.json)
    python tools/bis/build_bis.py --check SPEC ...     only print what would change

Each guide is read from its page (the "source" URL in data/bis.json): the top 5 items of every slot table, with their
rank and source (tools/bis/parse.py). An item already in the file keeps its source as stored, so refreshing a
guide changes only what Wowhead changed. The guide's edit date is saved in tools/guides/synced.json. Names of npcs, quests and zones come from Wowhead tooltips; faction pages
cannot be fetched, so faction names are kept in tools/bis/names.json (add a new one there when the script asks).
New items also get their name, icon and quality in data/items.json.
"""
import json
import re
import sys
import time
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from parse import parse, source  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
BIS = ROOT / 'data/bis.json'
ITEMS = ROOT / 'data/items.json'
NAMES = ROOT / 'tools/bis/names.json'
SYNCED = ROOT / 'tools/guides/synced.json'
UA = {'User-Agent': 'Mozilla/5.0 (compatible; forever-tiers; +https://forevertiers.github.io)'}


def get(url):
    for i in range(3):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30).read().decode('utf-8')
        except Exception:  # noqa: BLE001
            if i == 2:
                raise
            time.sleep(3 * (i + 1))


def markup(url):
    html = get(url)
    m = re.search(r'WH\.markup\.printHtml\(("(?:[^"\\]|\\.)*")', html)
    d = re.search(r'"dateModified"\s*:\s*"(\d{4}-\d\d-\d\d)', html)
    return json.loads(m.group(1)), d.group(1) if d else None


def tooltip(kind, id_, locale=0):
    pt = 'pt/' if locale else ''
    return json.loads(get(f'https://nether.wowhead.com/forever/{pt}tooltip/{kind}/{id_}?dataEnv=16&locale={locale}'))


class Names:
    def __init__(self):
        self.d = json.loads(NAMES.read_text(encoding='utf-8')) if NAMES.exists() else {}
        self.missing = []

    def __call__(self, kind, id_):
        k = f'{kind}:{id_}'
        if k not in self.d:
            if kind == 'faction':
                self.missing.append(k)
                return f'faction {id_}'
            try:
                self.d[k] = tooltip(kind, id_)['name']
            except Exception:  # noqa: BLE001
                self.missing.append(k)
                return f'{kind} {id_}'
        return self.d[k]

    def save(self):
        NAMES.write_text(json.dumps(dict(sorted(self.d.items())), ensure_ascii=False, indent=0) + '\n', encoding='utf-8')


def main():
    args = sys.argv[1:]
    check = '--check' in args
    specs = [a for a in args if not a.startswith('--')]
    bis = json.loads(BIS.read_text(encoding='utf-8'))
    synced = json.loads(SYNCED.read_text(encoding='utf-8'))
    items = json.loads(ITEMS.read_text(encoding='utf-8'))
    name = Names()
    known = {}  # item id -> stored entry fields (src, zone), from every spec
    for v in bis.values():
        for s in v['slots']:
            for it in s['items']:
                known.setdefault(it['id'], {k: it[k] for k in ('src', 'zone') if k in it})

    for spec in specs:
        md, date = markup(bis[spec]['source'])
        old = {s['slot']: s['items'] for s in bis[spec]['slots']}
        new_slots = []
        for slot, rows in parse(md).items():
            prev = {it['id']: it for it in old.get(slot, [])}
            out = []
            for rank, iid, alt, cell in rows:
                if iid in prev or iid in known:
                    base = prev.get(iid) or known[iid]
                    it = {'id': iid, 'rank': rank, **{k: base[k] for k in ('src', 'zone') if k in base}}
                else:
                    src, zone = source(cell, name)
                    it = {'id': iid, 'rank': rank}
                    if src:
                        it['src'] = src
                    if zone:
                        it['zone'] = zone
                if alt:
                    it['alt'] = alt
                out.append(it)
            new_slots.append({'slot': slot, 'items': out})
            was = [(i['id'], i['rank']) for i in old.get(slot, [])]
            now = [(i['id'], i['rank']) for i in out]
            if was != now:
                print(f'{spec} {slot}:')
                for i in out:
                    tag = '' if (i['id'], i['rank']) in was else ('  (rank)' if i['id'] in dict(was) else '  (new)')
                    print(f"    {i['rank']:6} {i['id']:>7} {items.get(str(i['id']), {}).get('n', '?')}{tag}")
                for iid, r in was:
                    if iid not in dict(now):
                        print(f"    gone   {iid:>7} {items.get(str(iid), {}).get('n', '?')}")
        gone = set(old) - {s['slot'] for s in new_slots}
        if gone:
            print(f'{spec}: slots no longer in the guide: {sorted(gone)}')
        bis[spec]['slots'] = new_slots
        print(f'{spec}: guide edited {date}')
        if date:
            synced['bis'][spec] = date

        for s in new_slots:
            for it in s['items']:
                for iid in [it['id']] + it.get('alt', []):
                    if str(iid) not in items:
                        en, pt = tooltip('item', iid), tooltip('item', iid, 8)
                        items[str(iid)] = {'n': en['name'], 'q': en['quality'], 'ic': en['icon'], 'pt': pt['name']}

    if name.missing:
        print('No name for:', ', '.join(sorted(set(name.missing))), '- add them to tools/bis/names.json')
    if check:
        return
    name.save()
    SYNCED.write_text(json.dumps(synced, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    BIS.write_text(json.dumps(bis, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    ITEMS.write_text(json.dumps(dict(sorted(items.items(), key=lambda kv: int(kv[0]))), ensure_ascii=False,
                                separators=(',', ':')), encoding='utf-8')


if __name__ == '__main__':
    main()
