"""Read the talent builds of Wowhead Forever "Talent Builds" guides into tools/talents/wowhead_raw.txt.

    python tools/talents/refresh.py [PAGE ...]     PAGE like warrior/arms; none = every page already in wowhead_raw.txt

Each [talent=<class>/<code>] in the guide becomes one line: page|h2 heading above it|tab it sits in|code|edit date.
Then run tools/talents/build_guides.py to turn the file into data/talent-builds.json.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'guides'))
from wowhead import guide  # noqa: E402

RAW = Path(__file__).with_name('wowhead_raw.txt')
TAG = re.compile(r'\[[^\]]*\]')
HEALER = ['paladin/holy', 'priest/discipline', 'priest/holy', 'shaman/restoration', 'druid/restoration']
TANK = ['warrior/protection', 'paladin/protection']


def url(page):
    role = 'healer' if page in HEALER else 'tank' if page in TANK else 'dps'
    return f'https://www.wowhead.com/forever/guide/classes/{page}/talent-builds-pve-{role}'


def clean(s):
    return re.sub(r'\s+', ' ', TAG.sub('', s)).strip()


def code(s):
    """The tree points of a Wowhead talent link: v<prefix><points>_<extra>, the prefix being '2' or letters."""
    m = re.match(r'v(?:[a-z]+|2)?([0-9-]*)_', s)
    return m.group(1) if m else None


def parse(md):
    """[(h2 heading, tab name, code)] in page order."""
    out = []
    for m in re.finditer(r'\[talent=[a-z]+/([^\] ]+)', md):
        before = md[:m.start()]
        h2 = re.findall(r'\[h2[^\]]*\]([\s\S]*?)\[/h2\]', before)
        tabs = list(re.finditer(r'\[tab name=("[^"]*"|\'[^\']*\'|[^\]\s]*)[^\]]*\]|\[/tab\]|\[/tabs\]', before))
        tab = tabs[-1].group(1).strip('"\'') if tabs and tabs[-1].group(1) else ''
        c = code(m.group(1))
        if c is not None:
            out.append((clean(h2[-1]) if h2 else '', re.sub(r'^Best ', '', clean(tab)), c))  # "Best Solo Build" -> "Solo Build"
    return out


def refresh(pages):
    lines = [l for l in RAW.read_text(encoding='utf-8').split('\n') if l.strip()]
    order = list(dict.fromkeys(l.split('|')[0] for l in lines))
    keep = {p: [l for l in lines if l.split('|')[0] == p] for p in order}
    for page in pages:
        md, date = guide(url(page))
        rows = parse(md)
        if not rows:
            raise RuntimeError(f'{page}: no talent builds found in the guide')
        keep[page] = [f'{page}|{h}|{t}|{c}|{(date or "").replace("-", "/")}' for h, t, c in rows]
        if page not in order:
            order.append(page)
    RAW.write_text('\n'.join(l for p in order for l in keep[p]) + '\n', encoding='utf-8', newline='\n')


def pages():
    return list(dict.fromkeys(l.split('|')[0] for l in RAW.read_text(encoding='utf-8').split('\n') if l.strip()))


if __name__ == '__main__':
    refresh(sys.argv[1:] or pages())
