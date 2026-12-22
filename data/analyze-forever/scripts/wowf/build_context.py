"""Cut a per-boss surroundings mesh out of the WoWF Guides whole-raid map, fetch its
textures, and rebuild the ability-art table in the manifest.

usage: python -I build_context.py <guide.html> <public/wowf dir>
"""
import array, base64, json, math, os, re, sys, time, urllib.request

BASE = 'https://wowfguides.com/barrow-deeps/'
html_path, out = sys.argv[1], sys.argv[2]
s = open(html_path, encoding='utf-8').read()
manifest_path = os.path.join(out, 'manifest.json')
man = json.load(open(manifest_path, encoding='utf-8'))

def get(rel):
    dest = os.path.join(out, rel.replace('/', os.sep))
    if os.path.exists(dest):
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(BASE + rel, headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    open(dest, 'wb').write(data)
    print(f'{len(data):>9}  {rel}')
    time.sleep(0.1)
    return dest

def dec(b64, code):
    a = array.array(code)
    a.frombytes(base64.b64decode(b64))
    return a

def enc(values, code):
    return base64.b64encode(array.array(code, values).tobytes()).decode()

# ---- ability art: tooltip tables are JSON objects passed to LTIPS(...)
decoder = json.JSONDecoder()
art = {}
for m in re.finditer(r"LTIPS\(", s):
    try:
        table, _ = decoder.raw_decode(s, m.end())
    except ValueError:
        continue
    for img, tip in table.items():
        if tip.get('n') and img.startswith('img/'):
            art.setdefault(img.split('/')[1], {})[tip['n']] = img
man['abilityArt'] = art
for k, v in art.items():
    print(k, len(v))

# ---- surroundings: map triangles near each boss, outside the detailed slice
SLICE_R = {'chillhowl': 58, 'tangleclaw': 50, 'amethrax': 58, 'khalith': 50, 'well': 50,
           'dellynar': 62, 'ravus': 50, 'sonya': 62, 'umbrinoth': 62}
REACH, ABOVE, BELOW = 110, 14, 40
mp = json.load(open(get('3d/map/map.json'), encoding='utf-8'))
q, c0 = mp['q'], mp['centre']
chunks = []
for ch in mp['chunks']:
    p = dec(ch['p'], 'h')
    P = [p[i] * q[i % 3] + q[3 + i % 3] for i in range(len(p))]
    chunks.append((ch, P, dec(ch['u'], 'h'), dec(ch['c'], 'B')))

def coverage(key, reach):
    """Top-down cells (1 yd) that the detailed room slice draws something over."""
    arena = json.load(open(os.path.join(out, '3d', key, 'arena.json'), encoding='utf-8'))['wmo']
    p = dec(arena['p'], 'h')
    P = [p[i] * arena['q'][i % 3] + arena['q'][3 + i % 3] for i in range(len(p))]
    size = reach * 2 + 1
    cells = bytearray(size * size)
    for m in arena['m']:
        idx = dec(m['i'], 'H')
        for t in range(0, len(idx), 3):
            tri = idx[t:t + 3]
            xs = [P[v * 3] + reach for v in tri]
            zs = [P[v * 3 + 2] + reach for v in tri]
            det = (zs[1] - zs[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (zs[0] - zs[2])
            if abs(det) < 1e-9:
                continue
            for i in range(max(0, math.floor(min(xs))), min(size - 1, math.ceil(max(xs))) + 1):
                for j in range(max(0, math.floor(min(zs))), min(size - 1, math.ceil(max(zs))) + 1):
                    l1 = ((zs[1] - zs[2]) * (i - xs[2]) + (xs[2] - xs[1]) * (j - zs[2])) / det
                    l2 = ((zs[2] - zs[0]) * (i - xs[2]) + (xs[0] - xs[2]) * (j - zs[2])) / det
                    if l1 >= -.1 and l2 >= -.1 and 1 - l1 - l2 >= -.1:
                        cells[j * size + i] = 1
    return cells, size

used_tex = set()
for key, pin in man['pins'].items():
    east, north, up = pin
    covered, csize = coverage(key, REACH)
    # map local -> boss local: x = east offset, y = height over the pin, z = -(north offset)
    ox, oy, oz = c0['east'] - east, c0['up'] - up, -(c0['north'] - north)
    verts, uvs, cols, mats = [], [], [], {}
    remap = {}
    for ci, (ch, P, U, C) in enumerate(chunks):
        for m in ch['m']:
            idx = dec(m['i'], 'H')
            keep = []
            for t in range(0, len(idx), 3):
                tri = idx[t:t + 3]
                xs = [P[v * 3] + ox for v in tri]
                ys = [P[v * 3 + 1] + oy for v in tri]
                zs = [P[v * 3 + 2] + oz for v in tri]
                cx, cz = sum(xs) / 3, sum(zs) / 3
                if abs(cx) > REACH or abs(cz) > REACH:
                    continue
                if max(ys) > ABOVE or min(ys) < -BELOW:
                    continue
                # Skip what the detailed slice already draws, so the two never overlap;
                # keep the map where the slice has holes.
                ci_, cj_ = round(cx + REACH), round(cz + REACH)
                if math.hypot(cx, cz) < SLICE_R[key] - 1.5 and covered[cj_ * csize + ci_]:
                    continue
                for v in tri:
                    k = (ci, v)
                    if k not in remap:
                        remap[k] = len(verts) // 3
                        verts += [P[v * 3] + ox, P[v * 3 + 1] + oy, P[v * 3 + 2] + oz]
                        uvs += [U[v * 2] * ch['us'], U[v * 2 + 1] * ch['us']]
                        cols += [C[v * 3], C[v * 3 + 1], C[v * 3 + 2]]
                    keep.append(remap[k])
            if keep:
                mats.setdefault(m['t'], []).extend(keep)
    if not verts:
        continue
    if len(verts) // 3 > 65535:
        raise SystemExit(f'{key}: too many vertices for 16-bit indices')
    lo = [min(verts[i::3]) for i in range(3)]
    hi = [max(verts[i::3]) for i in range(3)]
    qs = [max(hi[i] - lo[i], 1e-3) / 65534 for i in range(3)]
    qo = [(hi[i] + lo[i]) / 2 for i in range(3)]
    pq = [max(-32767, min(32767, round((verts[i] - qo[i % 3]) / qs[i % 3]))) for i in range(len(verts))]
    us = max(max(abs(v) for v in uvs), 1e-3) / 32767
    out_js = {
        'q': qs + qo, 'p': enc(pq, 'h'), 'us': us,
        'u': enc([round(v / us) for v in uvs], 'h'), 'c': enc(cols, 'B'),
        'm': [{'t': t, 'i': enc(i, 'H')} for t, i in sorted(mats.items())],
    }
    used_tex.update(mats)
    path = os.path.join(out, '3d', key, 'context.json')
    open(path, 'w', encoding='utf-8').write(json.dumps(out_js, separators=(',', ':')))
    print(key, 'context', len(verts) // 3, 'verts', sum(len(i) for i in mats.values()) // 3, 'tris', os.path.getsize(path), 'bytes')

for t in sorted(used_tex):
    get('3d/map/' + t)
man['contextTextures'] = '3d/map/'
open(manifest_path, 'w', encoding='utf-8').write(json.dumps(man, indent=1))
