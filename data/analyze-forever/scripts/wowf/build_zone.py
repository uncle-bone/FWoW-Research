"""Build the surroundings of each Hyjal Summit room, so raids that leave the guide's room still stand
on real ground.

With a game install given (`--game`), the ground comes from the game's own terrain: a height grid with
points 4.17 yd apart and its holes, and a ground picture resampled from the in-game minimap and saved
as a new JPEG per room (`3d/<key>/zone.jpg`). Only those derived numbers and pixels are written;
no game file, file name or file ID is copied. Hyjal's map files are encrypted; they are read with the
key the local client received from the server (see casc.py), at build time only.

Without it, the ground comes from the guide's coarser grid (8.3 yd) and picture, as below.

The zone map (https://wowfguides.com/hyjal-summit/3d/map/map.json) holds the game's terrain as a
height grid (8.3 yd cells, with holes) draped with the stitched minimap, plus building meshes in two
layers: `top` (above ground) and `under` (the Undergrove and the Rootspire's lower floors).

For each room this writes `3d/<key>/context.json`:
  terrain  the height grid around the room (surface rooms only), cells inside the room left out
  parts    packed meshes of the buildings around it, of the room's own layer
and the textures they use into `3d/hyjalmap/`.

usage: python -I build_zone.py <map.json> <public/wowf dir> <rooms.ts> [--game "<WoW install>"]
"""
import array, base64, json, math, os, re, subprocess, sys, time, urllib.request

BASE = 'https://wowfguides.com/hyjal-summit/3d/map/'
map_path, out, rooms_path = sys.argv[1], sys.argv[2], sys.argv[3]
game = None
if '--game' in sys.argv:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from game_terrain import GameMap, ORIGIN, STEP
    game = GameMap(sys.argv[sys.argv.index('--game') + 1], 'wowf', '_forever_', 'Hyjal Summit')
PICTURE = 1024       # pixels a side of each room's ground picture (about 0.7 yd a pixel)
TEX_DIR = os.path.join(out, '3d', 'hyjalmap')
REACH = 360          # yards around the pin, enough for the farthest kites seen in logs
UNDER = {'gharalis', 'haunted', 'council', 'nythus'}
MAX_VERTS = 60000    # per part, for 16-bit indices


def dec(b64, code):
    a = array.array(code)
    a.frombytes(base64.b64decode(b64))
    return a


def enc(values, code):
    return base64.b64encode(array.array(code, values).tobytes()).decode()


def get(name):
    dest = os.path.join(TEX_DIR, name)
    if os.path.exists(dest):
        return
    os.makedirs(TEX_DIR, exist_ok=True)
    req = urllib.request.Request(BASE + name, headers={'User-Agent': 'Mozilla/5.0'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
    except Exception as e:  # noqa: BLE001 - a missing texture leaves that material untextured
        print('missing', name, e)
        return
    open(dest, 'wb').write(data)
    print(f'{len(data):>9}  {name}')
    time.sleep(0.1)


# Room pins and sizes from rooms.ts (the pins there are the ones checked against logs).
src = open(rooms_path, encoding='utf-8').read()
rooms = {}
for m in re.finditer(r"key:'(\w+)'[^\n]*?pin:\[([-\d.]+),([-\d.]+),([-\d.]+)\], radius:(\d+)", src):
    if "HYJAL" in src[m.start():m.start() + 400]:
        rooms[m.group(1)] = ([float(m.group(i)) for i in (2, 3, 4)], int(m.group(5)))

mp = json.load(open(map_path, encoding='utf-8'))
q, c0, tr = mp['q'], mp['centre'], mp['terrain']
chunks = []
for ch in mp['chunks']:
    p = dec(ch['p'], 'h')
    P = [p[i] * q[i % 3] + q[3 + i % 3] for i in range(len(p))]
    chunks.append((ch, P, dec(ch['u'], 'h'), dec(ch['c'], 'B')))
NR, NC, S = tr['nr'], tr['nc'], tr['s']
H = dec(tr['h'], 'h')
HOLE = dec(tr['hole'], 'B')
height = [H[k] * tr['hq'][0] + tr['hq'][1] for k in range(NR * NC)]


def in_hole(x, z):
    fj, fi = (x - tr['x0']) / S, (z - tr['z0']) / S
    if not (0 <= fj < NC - 1 and 0 <= fi < NR - 1):
        return False
    g = int(fi) * (NC - 1) + int(fj)
    return bool(HOLE[g >> 3] & (128 >> (g & 7)))


def ground(x, z):
    """Terrain height at map-local x, z (bilinear), or None off the grid."""
    fj, fi = (x - tr['x0']) / S, (z - tr['z0']) / S
    if not (0 <= fj < NC - 1 and 0 <= fi < NR - 1):
        return None
    j, i = int(fj), int(fi)
    g = i * (NC - 1) + j
    if HOLE[g >> 3] & (128 >> (g & 7)):
        return None  # heights under a hole are not the ground; a building fills it
    u, v = fj - j, fi - i
    k = i * NC + j
    return (height[k] * (1 - u) + height[k + 1] * u) * (1 - v) + (height[k + NC] * (1 - u) + height[k + NC + 1] * u) * v


def game_ground(key, east, north, up, R):
    """The game's terrain around a room as a height grid in room coordinates, and its ground picture."""
    game.load_around(north, east, REACH + 20)
    n = math.ceil(REACH / STEP)
    ci, cj = round((ORIGIN - north) / STEP), round((ORIGIN + east) / STEP)
    i0, j0, nr, nc = ci - n, cj - n, 2 * n + 1, 2 * n + 1
    # grid point (i, j): world X = ORIGIN - (i0 + i) * STEP (north), Y = ORIGIN - (j0 + j) * STEP (west)
    x0 = (j0 * STEP - ORIGIN) - east
    z0 = (i0 * STEP - ORIGIN) + north
    raw = [game.heights.get((i0 + i, j0 + j)) for i in range(nr) for j in range(nc)]
    known = [h for h in raw if h is not None]
    floor = min(known) if known else up
    hs = [(floor if h is None else h) - up for h in raw]
    lo, hi = min(hs), max(hs)
    hq = [max(hi - lo, 1e-3) / 65534, (hi + lo) / 2]
    holes = bytearray((nr - 1) * (nc - 1))
    for i in range(nr - 1):
        for j in range(nc - 1):
            corners = [(x0 + (j + dj) * STEP, z0 + (i + di) * STEP) for di in (0, 1) for dj in (0, 1)]
            missing = any(raw[(i + di) * nc + j + dj] is None for di in (0, 1) for dj in (0, 1))
            inside = all(math.hypot(x, z) < R - 1 for x, z in corners)
            if missing or inside or (i0 + i, j0 + j) in game.holes:
                holes[i * (nc - 1) + j] = 1
    # Ground picture: the minimap resampled over the grid's square, north at the top.
    size = (nc - 1) * STEP
    rows = []
    for py in range(PICTURE):
        z = z0 + (py + .5) / PICTURE * size
        row = bytearray()
        for px_ in range(PICTURE):
            x = x0 + (px_ + .5) / PICTURE * size
            row += bytes(game.pixel(north - z, -(x + east)) or (16, 20, 18))
        rows.append(row)
    write_jpeg(os.path.join(out, '3d', key, 'zone.jpg'), PICTURE, PICTURE, rows)
    return {
        'x0': x0, 'z0': z0, 's': STEP, 'nr': nr, 'nc': nc,
        'hq': hq, 'h': enc([round((h - hq[1]) / hq[0]) for h in hs], 'h'),
        'hole': enc(holes, 'B'), 'uv': [0, 0, 1, 1], 'dir': '3d/%s/' % key, 'tex': 'zone.jpg',
    }


def write_jpeg(path, w, h, rows):
    """Save RGB rows as a plain JPEG (no metadata) through Windows' own encoder."""
    bmp = path[:-4] + '.bmp'
    pad = (4 - w * 3 % 4) % 4
    with open(bmp, 'wb') as f:
        f.write(b'BM' + (54 + (w * 3 + pad) * h).to_bytes(4, 'little') + bytes(4) + (54).to_bytes(4, 'little'))
        f.write((40).to_bytes(4, 'little') + w.to_bytes(4, 'little') + h.to_bytes(4, 'little') + (1).to_bytes(2, 'little')
                + (24).to_bytes(2, 'little') + bytes(24))
        for row in reversed(rows):
            bgr = bytearray(row)
            bgr[0::3], bgr[2::3] = row[2::3], row[0::3]
            f.write(bytes(bgr) + bytes(pad))
    script = ("Add-Type -AssemblyName System.Drawing; $b=[System.Drawing.Bitmap]::new($env:BMP); "
              "$c=[System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders()|?{$_.MimeType -eq 'image/jpeg'}; "
              "$p=[System.Drawing.Imaging.EncoderParameters]::new(1); "
              "$p.Param[0]=[System.Drawing.Imaging.EncoderParameter]::new([System.Drawing.Imaging.Encoder]::Quality,[long]82); "
              "$b.Save($env:JPG,$c,$p); $b.Dispose()")
    subprocess.run(['powershell', '-NoProfile', '-Command', script], check=True, env={**os.environ, 'BMP': bmp, 'JPG': path})
    os.remove(bmp)


used, results = set(), {}
for key, ((east, north, up), radius) in sorted(rooms.items()):
    arena = json.load(open(os.path.join(out, '3d', key, 'arena.json'), encoding='utf-8'))
    R = (arena.get('terrain') or {}).get('R', radius)
    # map-local = (east - c0.east, up - c0.up, -(north - c0.north)); room-local = map-local - pin-local
    px, py, pz = east - c0['east'], up - c0['up'], -(north - c0['north'])
    if key in UNDER or not arena.get('terrain'):
        # Underground rooms, and The Wild King's platform up a tree, have no ground of their own to extend.
        # The underground caves fall apart into floating pieces once cut; raids stay in all of these rooms.
        stale = os.path.join(out, '3d', key, 'context.json')
        if os.path.exists(stale):
            os.remove(stale)
        continue
    result = {'tex': '3d/hyjalmap/'}

    if game:
        result['terrain'] = game_ground(key, east, north, up, R)
    # ---- terrain: grid cells within reach, leaving out those the room's own disc covers
    j0 = max(0, math.floor((px - REACH - tr['x0']) / S)); j1 = min(NC - 1, math.ceil((px + REACH - tr['x0']) / S))
    i0 = max(0, math.floor((pz - REACH - tr['z0']) / S)); i1 = min(NR - 1, math.ceil((pz + REACH - tr['z0']) / S))
    if not game and j1 - j0 >= 2 and i1 - i0 >= 2:
        nr, nc = i1 - i0 + 1, j1 - j0 + 1
        hs = [height[(i0 + i) * NC + j0 + j] - py for i in range(nr) for j in range(nc)]
        lo, hi = min(hs), max(hs)
        hq = [max(hi - lo, 1e-3) / 65534, (hi + lo) / 2]
        holes = bytearray((nr - 1) * (nc - 1))
        for i in range(nr - 1):
            for j in range(nc - 1):
                g = (i0 + i) * (NC - 1) + j0 + j
                corners = [(tr['x0'] + (j0 + j + dj) * S - px, tr['z0'] + (i0 + i + di) * S - pz) for di in (0, 1) for dj in (0, 1)]
                inside = all(math.hypot(x, z) < R - 1 for x, z in corners)
                if HOLE[g >> 3] & (128 >> (g & 7)) or inside:
                    holes[i * (nc - 1) + j] = 1
        result['terrain'] = {
            'x0': tr['x0'] + j0 * S - px, 'z0': tr['z0'] + i0 * S - pz, 's': S, 'nr': nr, 'nc': nc,
            'hq': hq, 'h': enc([round((h - hq[1]) / hq[0]) for h in hs], 'h'),
            'hole': enc(holes, 'B'),
            # where this crop sits on the whole-zone ground picture
            'uv': [j0 / (NC - 1), i0 / (NR - 1), (nc - 1) / (NC - 1), (nr - 1) / (NR - 1)],
            'tex': 'ground.jpg',
        }

    # ---- buildings of the room's layer, outside its disc, not towering over the raid
    parts, verts, uvs, cols, mats, remap = [], [], [], [], {}, {}

    def flush():
        global verts, uvs, cols, mats, remap
        if not verts:
            return
        lo = [min(verts[i::3]) for i in range(3)]
        hi = [max(verts[i::3]) for i in range(3)]
        qs = [max(hi[i] - lo[i], 1e-3) / 65534 for i in range(3)]
        qo = [(hi[i] + lo[i]) / 2 for i in range(3)]
        us = max(max((abs(v) for v in uvs), default=0), 1e-3) / 32767
        parts.append({
            'q': qs + qo, 'p': enc([max(-32767, min(32767, round((verts[i] - qo[i % 3]) / qs[i % 3]))) for i in range(len(verts))], 'h'),
            'us': us, 'u': enc([round(v / us) for v in uvs], 'h'), 'c': enc(cols, 'B'),
            'm': [{'t': t, 'i': enc(i, 'H')} for t, i in sorted(mats.items())],
        })
        used.update(mats)
        verts, uvs, cols, mats, remap = [], [], [], {}, {}

    for ci, (ch, P, U, C) in enumerate(chunks):
        # The underground layer is taken only where the terrain has a hole (cave mouths), so it is not a void.
        below = ch.get('layer') == 'under'
        for m in ch['m']:
            idx = dec(m['i'], 'H')
            for t in range(0, len(idx), 3):
                tri = idx[t:t + 3]
                xs = [P[v * 3] - px for v in tri]
                ys = [P[v * 3 + 1] - py for v in tri]
                zs = [P[v * 3 + 2] - pz for v in tri]
                cx, cz = sum(xs) / 3, sum(zs) / 3
                if abs(cx) > REACH or abs(cz) > REACH or math.hypot(cx, cz) < R - 1.5:
                    continue
                if below:
                    if not in_hole(cx + px, cz + pz):
                        continue
                else:
                    g = ground(cx + px, cz + pz)
                    # Canopies and roofs far above the ground would hide the raid from above.
                    if g is not None and min(ys) > g - py + 30:
                        continue
                if len(verts) // 3 + 3 > MAX_VERTS:
                    flush()
                keep = []
                for v in tri:
                    k = (ci, v)
                    if k not in remap:
                        remap[k] = len(verts) // 3
                        verts += [P[v * 3] - px, P[v * 3 + 1] - py, P[v * 3 + 2] - pz]
                        uvs += [U[v * 2] * ch['us'], U[v * 2 + 1] * ch['us']]
                        cols += [C[v * 3], C[v * 3 + 1], C[v * 3 + 2]]
                    keep.append(remap[k])
                mats.setdefault(m['t'], []).extend(keep)
    flush()
    result['parts'] = parts
    if not parts and 'terrain' not in result:
        print(key, 'nothing on the zone map here')
        continue
    results[key] = result

# Building textures get plain numbered names, so nothing in the shipped files points back at a game file.
names = {t: 'w%03d.jpg' % i for i, t in enumerate(sorted(used))}
for key, result in results.items():
    for part in result['parts']:
        for m in part['m']:
            m['t'] = names[m['t']]
    path = os.path.join(out, '3d', key, 'context.json')
    open(path, 'w', encoding='utf-8').write(json.dumps(result, separators=(',', ':')))
    print(key, 'terrain' if 'terrain' in result else 'no terrain', len(result['parts']), 'parts', os.path.getsize(path), 'bytes')

for t in sorted(used):
    get(t)
    if os.path.exists(os.path.join(TEX_DIR, t)):
        os.replace(os.path.join(TEX_DIR, t), os.path.join(TEX_DIR, names[t]))
keep = set(names.values()) | (set() if game else {tr['tex']})
if not game:
    get(tr['tex'])
for name in os.listdir(TEX_DIR):
    if name not in keep:
        os.remove(os.path.join(TEX_DIR, name))
