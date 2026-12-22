"""Apply the Wowhead guide edits that tools/guides/check.py found, section by section.

    python tools/guides/update.py changed.json [--out pr.md]

changed.json is check.py --json. For each section with changed guides it re-reads those guides and rebuilds the
data file the site uses:
  stats     tools/stats/refresh.py + build_stats.py
  enchants  tools/enchants/refresh.py + build_enchants.py
  talents   tools/talents/refresh.py + build_guides.py
  bis       tools/bis/build_bis.py
  raids     tools/raids/build_raids.py (loot of every raid, filtered per spec)
A section that fails (a guide changed shape, or a new phrase has no Portuguese yet) is put back as it was and
listed in the report for a person to do. Tier lists are always left to a person: moving a spec is a judgment call.
Before keeping a section it checks that no changed spec lost more than half of its data (a guide that changed
shape can read as almost empty): such a section also goes back to a person.

Writes --commit, a commit message listing what was re-read, and --manual, the part a person still has to do
(empty when nothing): the guide check Action publishes the first and puts the second in its issue.
"""
import argparse
import datetime
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PY = sys.executable
SECTIONS = {  # kind: (title, files it writes)
    'stats': ('Prioridade de atributos', ['tools/stats/wowhead_stats.json', 'data/stats.json']),
    'enchants': ('Encantamentos e consumíveis', ['tools/enchants/wowhead_enchants.json', 'data/enchants.json',
                                                 'data/spells.json']),
    'talents': ('Talentos', ['tools/talents/wowhead_raw.txt', 'data/talent-builds.json']),
    'bis': ('Pré-BiS', ['data/bis.json', 'data/items.json', 'tools/guides/synced.json', 'tools/bis/names.json']),
    'raids': ('Loot de raide', ['data/raids.json', 'data/items.json']),
}


def run(*args):
    r = subprocess.run([PY, *args], cwd=ROOT, capture_output=True, text=True, encoding='utf-8',
                       env={**__import__('os').environ, 'PYTHONUTF8': '1'})
    if r.returncode:
        raise RuntimeError('\n'.join((r.stdout + r.stderr).strip().split('\n')[-6:]))
    return r.stdout


def restore(files):
    subprocess.run(['git', 'checkout', '--', *files], cwd=ROOT, capture_output=True)


def pages(specs):
    builds = json.loads((ROOT / 'data/talent-builds.json').read_text(encoding='utf-8'))['specs']
    return sorted({re.search(r'/classes/([a-z-]+/[a-z-]+)/', builds[s]['url']).group(1) for s in specs})


def size(kind, specs):
    """How much data each changed spec holds now: list items, table rows, builds or pre-BiS items."""
    def load(f):
        return json.loads((ROOT / f).read_text(encoding='utf-8'))
    if kind == 'stats':
        d = load('tools/stats/wowhead_stats.json')
        return {s: sum(len(l['items']) for l in d[s]['lists']) for s in specs if s in d}
    if kind == 'enchants':
        d = load('tools/enchants/wowhead_enchants.json')
        return {s: len(d[s]['ench']) + len(d[s]['cons']) for s in specs if s in d}
    if kind == 'talents':
        lines = (ROOT / 'tools/talents/wowhead_raw.txt').read_text(encoding='utf-8').split('\n')
        return {p: sum(l.startswith(p + '|') for l in lines) for p in pages(specs)}
    if kind == 'bis':
        d = load('data/bis.json')
        return {s: sum(len(x['items']) for x in d[s]['slots']) for s in specs if isinstance(d.get(s), dict)}
    if kind == 'raids':  # specs here are raid ids: count each raid's items
        d = load('data/raids.json')['items'].values()
        return {s: sum(1 for x in d if x[0] == s) for s in specs}
    return {}


def apply(kind, specs, today):
    before = size(kind, specs)
    if kind == 'stats':
        run('tools/stats/refresh.py', *specs)
        log = run('tools/stats/build_stats.py', today)
    elif kind == 'enchants':
        run('tools/enchants/refresh.py', *specs)
        log = run('tools/enchants/build_enchants.py', today)
    elif kind == 'talents':
        run('tools/talents/refresh.py', *pages(specs))
        log = run('tools/talents/build_guides.py', today)
    elif kind == 'bis':
        log = run('tools/bis/build_bis.py', *specs)
    elif kind == 'raids':
        log = run('tools/raids/build_raids.py')
    else:
        raise ValueError(kind)
    after = size(kind, specs)
    shrunk = [f'{k}: {before[k]} -> {after.get(k, 0)}' for k in before if after.get(k, 0) * 2 < before[k]]
    if shrunk:
        raise RuntimeError('o guia rendeu menos da metade dos dados de antes, pode ter mudado de formato: '
                           + ', '.join(shrunk))
    return log


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('changed')
    ap.add_argument('--commit', default='commit.txt')
    ap.add_argument('--manual', default='manual.md')
    a = ap.parse_args()
    changed = json.loads(Path(a.changed).read_text(encoding='utf-8'))
    today = datetime.date.today().isoformat()

    done, manual = [], []
    for kind, (title, files) in SECTIONS.items():
        rows = [c for c in changed if c['kind'] == kind]
        if not rows:
            continue
        specs = sorted({c['spec'] for c in rows})
        try:
            log = apply(kind, specs, today)
            done.append((title, specs, log))
            print(f'{kind}: updated {", ".join(specs)}')
        except Exception as e:  # noqa: BLE001
            restore(files)
            manual.append((title, rows, str(e)))
            print(f'{kind}: FAILED, left for a person\n{e}', file=sys.stderr)
    tier = [c for c in changed if c['kind'] == 'tier']
    if tier:
        manual.append(('Tier list', tier, 'Mudar uma spec de tier é decisão sua: abra o guia e compare com '
                                          'assets/js/specs.js.'))

    msg = ['Guides: re-read the Wowhead guides edited since the last sync', '']
    for title, specs, log in done:
        msg.append(f'- {title}: {", ".join(specs)}')
        if title == 'Pré-BiS' and log.strip():
            msg += ['', log.strip()[-4000:], '']
    Path(a.commit).write_text('\n'.join(msg) + '\n', encoding='utf-8')

    lines = []
    if manual:
        lines = ['O robô já publicou sozinho o que conseguiu reler dos guias do Wowhead. Isto aqui ficou para você:', '']
        for title, rows, why in manual:
            lines += [f'### {title}', '', '| Spec | Nossa data | Wowhead | Guia |', '|---|---|---|---|']
            lines += [f'| {c["spec"]} | {c["ours"] or "—"} | {c["theirs"]} | [abrir]({c["url"]}) |'
                      for c in sorted(rows, key=lambda c: c['spec'])]
            lines += ['', '```', why, '```', '']
    Path(a.manual).write_text('\n'.join(lines), encoding='utf-8')
    print(f'{len(done)} section(s) updated, {len(manual)} left for a person')


if __name__ == '__main__':
    main()
