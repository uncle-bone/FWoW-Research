"""Read the enchant and consumable tables of Wowhead Forever guides into tools/enchants/wowhead_enchants.json.

    python tools/enchants/refresh.py [SPEC ...]     SPEC as in data/enchants.json; none = every spec

Then run tools/enchants/build_enchants.py, which adds the Portuguese and fails on a label it cannot translate yet.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'guides'))
from wowhead import guide  # noqa: E402
from parse import parse  # noqa: E402  (tools/enchants/parse.py, next to this file)

SRC = Path(__file__).with_name('wowhead_enchants.json')


def refresh(specs):
    d = json.loads(SRC.read_text(encoding='utf-8'))
    for spec in specs:
        md, date = guide(d[spec]['url'])
        p = parse(md)
        if not p['ench'] and not p['cons']:
            raise RuntimeError(f'{spec}: no enchant or consumable table found in the guide')
        d[spec].update(updated=date or d[spec]['updated'], **p)
    SRC.write_text(json.dumps(d, ensure_ascii=False, separators=(',', ':')), encoding='utf-8', newline='\n')


if __name__ == '__main__':
    refresh(sys.argv[1:] or list(json.loads(SRC.read_text(encoding='utf-8'))))
