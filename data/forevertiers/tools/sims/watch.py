"""Tell when WoWSims Forever starts simulating a spec the site shows without numbers ("sem sim").

    python tools/sims/watch.py --specs wowsims/ui/specs --version v1.0.50 [--out found.json]

Two signs, checked against the spec folders of a WoWSims release (ui/specs/<class>/<spec>):
  - a watched spec's spec.ts no longer says it is a gear planner only, or the folder gains a rotation (apls,
    builds or a .siml file);
  - a spec folder appears that did not exist when this file was written (a Shaman tank spec would show up so).
Writes the findings as a JSON list of {spec, title, body}; the workflow opens one issue per finding.
When a spec gets its build in tools/sims/builds.py, remove it from WATCH.
"""
import argparse
import json
import re
from pathlib import Path

WATCH = {  # site spec id -> WoWSims spec folder, for specs the site shows without sim numbers
    'druid-restoration': 'druid/restoration',
    'shaman-restoration': 'shaman/restoration',
    'paladin-holy': 'paladin/holy',
}
NAMES = {'druid-restoration': 'Restauração Druida', 'shaman-restoration': 'Restauração Xamã', 'paladin-holy': 'Sagrado Paladino'}
KNOWN = {  # spec folders in WoWSims Forever v1.0.50
    'druid': {'balance', 'feralbear', 'feralcat', 'restoration'},
    'hunter': None, 'mage': None, 'paladin': {'holy', 'protection', 'retribution'}, 'priest': None, 'rogue': None,
    'shaman': {'elemental', 'enhancement', 'restoration', 'shared'}, 'warlock': None, 'warrior': None,
}
NO_SIM = re.compile(r'gear planner only|nothing is simulated|no simulation', re.I)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--specs', required=True)
    ap.add_argument('--version', default='')
    ap.add_argument('--out', default='watch.json')
    a = ap.parse_args()
    root = Path(a.specs)
    found = []
    for spec, folder in WATCH.items():
        d = root / folder
        st = d / 'spec.ts'
        if not st.exists():
            continue
        rot = [p.name for p in d.iterdir() if p.name in ('apls', 'builds') or p.suffix == '.siml']
        if NO_SIM.search(st.read_text(encoding='utf-8')) and not rot:
            continue
        why = (f'A pasta agora tem rotação: {", ".join(rot)}.' if rot else
               '`spec.ts` não diz mais que é só planejador de equipamento.')
        found.append({'spec': spec, 'title': f'WoWSims agora simula {NAMES[spec]}',
                      'body': f'Na versão {a.version} do WoWSims Forever, `ui/specs/{folder}` mudou. {why}\n\n'
                              f'Confira se a simulação funciona e adicione a build em `tools/sims/builds.py`, com os '
                              f'talentos do guia do Wowhead (`wh`). Depois tire `{spec}` de `WATCH` em '
                              f'`tools/sims/watch.py`.'})
    for cls, known in KNOWN.items():
        if known is None or not (root / cls).is_dir():
            continue
        for d in sorted(p.name for p in (root / cls).iterdir() if p.is_dir()):
            if d not in known:
                found.append({'spec': f'{cls}/{d}', 'title': f'WoWSims tem uma spec nova: {cls}/{d}',
                              'body': f'Na versão {a.version} do WoWSims Forever apareceu `ui/specs/{cls}/{d}`. '
                                      f'Pode ser uma spec que o site mostra sem sim (como o Xamã tanque). Veja se ela '
                                      f'simula e, se for o caso, adicione a build em `tools/sims/builds.py`. Depois '
                                      f'acrescente `{d}` em `KNOWN` em `tools/sims/watch.py`.'})
    Path(a.out).write_text(json.dumps(found, ensure_ascii=False, indent=1), encoding='utf-8')
    print(f'{len(found)} finding(s)', *[f['title'] for f in found], sep='\n  ')


if __name__ == '__main__':
    main()
