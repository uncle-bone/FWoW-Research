"""Download the WoWF Guides 3D rooms, models, textures and ability art of one raid page
(used with the author's permission) into the project's public/wowf folder. Bosses from
other pages already in the manifest are kept.

usage: python -I fetch_wowf.py <guide.html> <out dir> [page, default barrow-deeps]
"""
import json, os, re, sys, time, urllib.error, urllib.request

html_path, out = sys.argv[1], sys.argv[2]
PAGE = sys.argv[3] if len(sys.argv) > 3 else 'barrow-deeps'
BASE = f'https://wowfguides.com/{PAGE}/'
s = open(html_path, encoding='utf-8').read()

def get(rel):
    dest = os.path.join(out, rel.replace('/', os.sep))
    if os.path.exists(dest):
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(BASE + rel, headers={'User-Agent': 'Mozilla/5.0'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
    except urllib.error.HTTPError as e:
        print('missing', e.code, rel)
        return None
    open(dest, 'wb').write(data)
    print(f'{len(data):>9}  {rel}')
    time.sleep(0.15)
    return dest

def textures(js, d):
    names = set()
    for m in js.get('m', []):
        for k in ('t', 't2'):
            if m.get(k):
                names.add(m[k])
    for n in names:
        if js.get('tx') and n in js['tx']:
            continue
        get(d + n)

bosses = {}
for m in re.finditer(r"const BOSS=\{", s):
    block = s[m.start():s.find('actors:', m.start())]
    name = re.search(r"name:(['\"])(.+?)\1", block).group(2)
    d = re.search(r"dir:'([^']+)'", block).group(1)
    # Some Hyjal rooms write the origin as an expression (W(32,0)); the app does not use it.
    om = re.search(r"origin:\[([^\]]+)\]", block)
    origin = [float(v) for v in om.group(1).split(',')] if om else None
    files = sorted(set(re.findall(r"file:'([^']+\.json)'", block)))
    boss_file = re.search(r"boss:\{file:'([^']+)'", block).group(1)
    bosses[d.split('/')[1]] = {'name': name, 'dir': d, 'origin': origin, 'boss': boss_file, 'files': files}
    bosses[d.split('/')[1]]['block'] = block

props = set()
for key, b in bosses.items():
    arena = json.load(open(get(b['dir'] + 'arena.json'), encoding='utf-8'))
    for part in ('wmo', 'platform'):
        if arena.get(part):
            # Hyjal rooms embed their textures in the arena file's top-level tx table.
            textures({**arena[part], 'tx': arena[part].get('tx') or arena.get('tx')}, b['dir'])
    if arena.get('terrain', {}).get('tex'):
        get(b['dir'] + arena['terrain']['tex'])
    props.update(p['k'] for p in arena.get('props', []))
    for f in b['files']:
        textures(json.load(open(get(b['dir'] + f), encoding='utf-8')), b['dir'])
    # Retextured copies of a model (tex:{'a.jpg':'b.jpg'}) and covers name their own textures.
    for t in sorted(set(re.findall(r"'(t_\d+\.(?:jpg|png))'", b['block'])) | set(re.findall(r"tex:'([^']+\.(?:jpg|png))'", b['block']))):
        get(b['dir'] + t)

for k in sorted(props):
    textures(json.load(open(get('3d/props/' + k + '.json'), encoding='utf-8')), '3d/props/')

imgs = set(re.findall(r"['\"](img/[a-z\-]+(?:/[a-z\-]+)?\.(?:jpg|png))['\"]", s))
for kind in ('tank', 'healer', 'melee', 'ranged'):
    imgs.add(f'img/role-{kind}.png')
for rel in sorted(imgs):
    get(rel)

# ability name -> picture, from the tooltip tables
tips = {}
decoder = json.JSONDecoder()
for m in re.finditer(r"LTIPS\(", s):
    try:
        table, _ = decoder.raw_decode(s, m.end())
    except ValueError:
        continue
    for img, tip in table.items():
        if tip.get('n') and img.startswith('img/'):
            tips.setdefault(img.split('/')[1], {})[tip['n']] = img

# Pages with a single boss have no raid map; their room centre is in src/replay/rooms.ts.
raid_map = re.search(r"const MAP=(\{.*?\});", s)
pins = json.loads(raid_map.group(1))['pins'] if raid_map else []
manifest = os.path.join(out, 'manifest.json')
meta = json.load(open(manifest, encoding='utf-8')) if os.path.exists(manifest) else {}
meta['source'] = 'https://wowfguides.com/'
for b in bosses.values():
    b['page'] = PAGE
    del b['block']
meta.setdefault('bosses', {}).update(bosses)
meta.setdefault('pins', {}).update({p['id']: p['at'] for p in pins})
meta.setdefault('abilityArt', {}).update(tips)
open(manifest, 'w', encoding='utf-8', newline='\n').write(json.dumps(meta, indent=1))
print('bosses', list(bosses), 'props', sorted(props))
