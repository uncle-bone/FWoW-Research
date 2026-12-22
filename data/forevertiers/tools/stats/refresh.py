"""Read the stat priority lists of Wowhead Forever "Stat Priority" guides into tools/stats/wowhead_stats.json.

    python tools/stats/refresh.py [SPEC ...]     SPEC as in data/stats.json; none = every spec

The lists are the numbered lists of the guide's first section (from its first h2 to the next). With several lists
(tank guides: Defensive, Balanced, Offensive), each takes the h3 above it as its heading. A list of conversions
("1% Hit = 71.4 AP") is left out. A spell or talent named in an item ([spell=...]) becomes its name.
"speculative" is set when the section says the list is unproven (the beta stopped at level 30).
Then run tools/stats/build_stats.py, which adds the Portuguese and fails on a phrase it cannot translate yet.
"""
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'guides'))
from wowhead import guide, tooltip  # noqa: E402

SRC = Path(__file__).with_name('wowhead_stats.json')
TAG = re.compile(r'\[[^\]]*\]')
SPECULATIVE = re.compile(r'level[- ]locked|speculat|level 30', re.I)
_names = {}


def spell(id_):
    if id_ not in _names:
        _names[id_] = tooltip('spell', id_)['name']
    return _names[id_]


def item(s):
    s = re.sub(r'\[(?:spell|talent)=(\d+)[^\]]*\]', lambda m: spell(int(m.group(1))), s)
    s = re.sub(r'\[$', '', TAG.sub('', s).strip())  # a stray "[" left before [/li]
    s = re.sub(r'\s+', ' ', s).strip()
    return re.sub(r'\s+\)', ')', s)


def parse(md):
    """({'h': heading or None, 'items': [...]} lists, speculative)."""
    h2 = [m.start() for m in re.finditer(r'\[h2[^\]]*\]', md)]
    if not h2:
        return [], False
    sec = md[h2[0]:h2[1] if len(h2) > 1 else len(md)]
    blocks = [(m.start(), m.group(1)) for m in re.finditer(r'\[ol[^\]]*\]([\s\S]*?)\[/ol\]', sec)]
    if not blocks:  # a list whose [ol] was left out: the [li] items up to [/ol]
        m = re.search(r'((?:\s*\[li\][\s\S]*?\[/li\])+)\s*\[/ol\]', sec)
        blocks = [(m.start(), m.group(1))] if m else []
    lists = []
    for pos, body in blocks:
        items = [item(x) for x in re.findall(r'\[li\]([\s\S]*?)\[/li\]', body)]
        items = [x for x in items if x]
        if not items or all('=' in x for x in items):
            continue
        hs = re.findall(r'\[h3[^\]]*\]([\s\S]*?)\[/h3\]', sec[:pos])
        lists.append({'h': re.sub(r'\s+', ' ', TAG.sub('', hs[-1])).strip() if hs else None, 'items': items})
    if len(lists) == 1:
        lists[0]['h'] = None
    return lists, bool(SPECULATIVE.search(TAG.sub('', sec)))


def refresh(specs):
    d = json.loads(SRC.read_text(encoding='utf-8'))
    for spec in specs:
        md, date = guide(d[spec]['url'])
        lists, spec_flag = parse(md)
        if not lists:
            raise RuntimeError(f'{spec}: no stat priority list found in the guide')
        d[spec].update(updated=date or d[spec]['updated'], speculative=spec_flag, lists=lists)
    SRC.write_text('{' + ',\n'.join(json.dumps(k) + ':' + json.dumps(v, ensure_ascii=False, separators=(',', ':'))
                                    for k, v in d.items()) + '}', encoding='utf-8', newline='\n')


if __name__ == '__main__':
    refresh(sys.argv[1:] or list(json.loads(SRC.read_text(encoding='utf-8'))))
