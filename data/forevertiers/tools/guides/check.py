"""Check whether any Wowhead guide the site copies from changed after we last read it.

Each guide page carries its last edit as "dateModified" in its JSON-LD. We compare that day with the
day our data was taken from it:
  - stat priority, enchants, talent builds: the "updated" date saved per spec in data/*.json
    (the build scripts write it, so re-running them clears the warning);
  - tier lists and pre-BiS: tools/guides/synced.json, edited by hand when those are refreshed.

Writes a Markdown report to --out (empty when nothing changed) and prints a summary.
Usage: python tools/guides/check.py [--out report.md] [--json changed.json]
"""
import argparse
import json
import re
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from wowhead import get  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
KINDS = {
    'tier': 'Tier list',
    'stats': 'Prioridade de atributos',
    'enchants': 'Encantamentos e consumíveis',
    'talents': 'Talentos',
    'bis': 'Pré-BiS',
    'raids': 'Loot de raide',
}


def load(name):
    return json.loads((ROOT / name).read_text(encoding='utf-8'))


def guides():
    """(kind, spec, url, our_date) for every guide page the site uses."""
    out = []
    for kind, file in (('stats', 'data/stats.json'), ('enchants', 'data/enchants.json'),
                       ('talents', 'data/talent-builds.json')):
        for spec, d in load(file)['specs'].items():
            if d.get('url'):
                out.append((kind, spec, d['url'], d.get('updated')))
    synced = load('tools/guides/synced.json')
    meta = (ROOT / 'assets/js/specs.js').read_text(encoding='utf-8')
    for role in ('dps', 'tank', 'healer'):
        m = re.search(role + r":\s*'(https://www\.wowhead\.com/[^']+)'", meta)
        if m:
            out.append(('tier', role, m.group(1), synced['tier']))
    for spec, d in load('data/bis.json').items():
        if isinstance(d, dict) and d.get('source'):
            out.append(('bis', spec, d['source'], synced['bis'].get(spec, synced['bis']['default'])))
    raids = ROOT / 'data/raids.json'
    if raids.exists():
        for r in load('data/raids.json')['raids']:
            out.append(('raids', r['id'], r['url'], r['updated']))
    return out


def modified(url):
    try:
        html = get(url, tries=2, deadline=45)
    except Exception as e:  # noqa: BLE001
        raise RuntimeError(f'{url}: {e}') from e
    m = re.search(r'"dateModified"\s*:\s*"(\d{4}-\d\d-\d\d)', html)
    return m.group(1) if m else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out', default='guide-report.md')
    ap.add_argument('--delay', type=float, default=1.0)
    ap.add_argument('--budget', type=float, default=600, help='seconds; pages not read by then count as failed')
    ap.add_argument('--json', help='also write the changed guides here, for tools/guides/update.py')
    a = ap.parse_args()

    changed, failed, nodate, seen = [], [], [], {}
    items = guides()
    start = time.time()
    for kind, spec, url, ours in items:
        if url not in seen:
            # Give up early when Wowhead is not answering us at all: the first pages all failed, or time ran out.
            blocked = len(failed) >= 5 and len(failed) == len(seen)
            if blocked or time.time() - start > a.budget:
                seen[url] = 'ERR'
                failed.append(f'{url}: skipped, Wowhead was not answering')
                continue
            try:
                seen[url] = modified(url)
            except RuntimeError as e:
                seen[url] = 'ERR'
                failed.append(str(e))
            time.sleep(a.delay)
        theirs = seen[url]
        if theirs == 'ERR':
            continue
        if theirs is None:
            nodate.append(url)
        elif not ours or theirs > ours:
            changed.append((kind, spec, url, ours, theirs))

    lines = []
    if changed:
        # The Action replaces this report with tools/guides/update.py's when the updater runs; this one is what the
        # issue shows only if the updater itself failed.
        lines += ['Estes guias do Wowhead foram editados depois da data em que copiamos os dados, e o robô não conseguiu',
                  'atualizar sozinho (veja o log da Action). Rode o script da seção correspondente no README.', '']
        for kind in KINDS:
            rows = [c for c in changed if c[0] == kind]
            if not rows:
                continue
            lines += [f'### {KINDS[kind]}', '', '| Spec | Nossa data | Wowhead | Guia |', '|---|---|---|---|']
            lines += [f'| {s} | {o or "—"} | **{t}** | [abrir]({u}) |' for _, s, u, o, t in sorted(rows, key=lambda r: r[1])]
            lines.append('')
    if failed:
        lines += ['### Não deu para ler', ''] + [f'- {f}' for f in failed] + ['']
    if nodate:
        lines += ['### Sem data na página', ''] + [f'- {u}' for u in nodate] + ['']
    Path(a.out).write_text('\n'.join(lines) if changed else '', encoding='utf-8')
    if a.json:
        Path(a.json).write_text(json.dumps([dict(zip(('kind', 'spec', 'url', 'ours', 'theirs'), c)) for c in changed],
                                           indent=1), encoding='utf-8')

    print(f'{len(items)} guides checked ({len(seen)} pages): {len(changed)} changed, '
          f'{len(failed)} failed, {len(nodate)} without a date')
    for c in changed:
        print('  changed:', *c)
    for f in failed:
        print('  failed:', f)
    # Most pages failing means Wowhead blocked us: fail the run instead of reporting "nothing changed".
    if len(failed) > len(seen) // 2:
        sys.exit(2)


if __name__ == '__main__':
    main()
