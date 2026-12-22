"""Terrain heights, holes and the minimap picture of one map, read from a local game install.

Only derived numbers and pixels leave this module: a height grid, a hole mask and an RGB raster.
Nothing about the game's own files (names, IDs) is passed on, so nothing identifiable ends up in
what the replay ships.

Coordinates: world X is north, world Y is west. A map tile is 533.33 yd; terrain chunks are
16 x 16 per tile, each with 9 x 9 outer height points 4.17 yd apart.
"""
import struct

from casc import Casc
from db2 import read_db2

TILE = 1600 / 3
STEP = TILE / 128          # outer height points are this far apart
ORIGIN = 32 * TILE         # world X or Y of tile 0's corner


def _chunks(b, start=0, end=None):
    o, end = start, len(b) if end is None else end
    while o + 8 <= end:
        tag = b[o:o + 4][::-1]
        n = struct.unpack_from('<I', b, o + 4)[0]
        yield tag, o + 8, n
        o += 8 + n


class GameMap:
    def __init__(self, install, product, client_dir, map_name):
        self.c = Casc(install, product)
        self.c.load_client_keys(client_dir)
        maps = self.c.read_fdid(1349477)  # Map.db2
        from db2 import string
        wdt = None
        for row in read_db2(maps):
            if string(maps, row, 1) == map_name:
                wdt = row['f'][21][0]
        if not wdt:
            raise KeyError(map_name)
        w = self.c.read_fdid(wdt)
        maid = next(w[o:o + n] for tag, o, n in _chunks(w) if tag == b'MAID')
        ids = struct.unpack('<%dI' % (4096 * 8), maid)
        self.tiles = {(i % 64, i // 64): ids[i * 8:i * 8 + 8] for i in range(4096) if ids[i * 8]}
        self.heights = {}   # (gi, gj) -> height; gi counts south from ORIGIN along X, gj east along Y
        self.holes = set()  # (gi, gj) of the cell whose north-west corner that point is
        self.loaded = set()
        self.minimaps = {}

    # ---- terrain
    def load_tile(self, tx, ty):
        if (tx, ty) in self.loaded or (tx, ty) not in self.tiles:
            return
        self.loaded.add((tx, ty))
        b = self.c.read_fdid(self.tiles[(tx, ty)][0])
        for tag, o, n in _chunks(b):
            if tag != b'MCNK':
                continue
            flags = struct.unpack_from('<I', b, o)[0]
            px, py, pz = struct.unpack_from('<3f', b, o + 0x68)
            gi0, gj0 = round((ORIGIN - px) / STEP), round((ORIGIN - py) / STEP)
            if flags & 0x10000:
                hi = b[o + 0x14:o + 0x1C]
                hole = lambda r, c: hi[r] >> c & 1
            else:
                lo = struct.unpack_from('<H', b, o + 0x3C)[0]
                hole = lambda r, c: lo >> ((r // 2) * 4 + c // 2) & 1
            for sub, so, sn in _chunks(b, o + 0x80, o + n):
                if sub != b'MCVT':
                    continue
                v = struct.unpack_from('<145f', b, so)
                for r in range(9):
                    for col in range(9):
                        self.heights[(gi0 + r, gj0 + col)] = pz + v[r * 17 + col]
            for r in range(8):
                for col in range(8):
                    if hole(r, col):
                        self.holes.add((gi0 + r, gj0 + col))

    def load_around(self, north, east, reach):
        """Tiles covering a square of `reach` yards around a point (east/north as the logs give them)."""
        X, Y = north, -east
        for tx in range(int((ORIGIN - (Y + reach)) // TILE), int((ORIGIN - (Y - reach)) // TILE) + 1):
            for ty in range(int((ORIGIN - (X + reach)) // TILE), int((ORIGIN - (X - reach)) // TILE) + 1):
                self.load_tile(tx, ty)

    # ---- minimap: RGB pixels, 512 per tile, row 0 north, column 0 west
    def minimap(self, tx, ty):
        if (tx, ty) not in self.minimaps:
            ids = self.tiles.get((tx, ty))
            self.minimaps[(tx, ty)] = decode_blp(self.c.read_fdid(ids[7])) if ids and ids[7] else None
        return self.minimaps[(tx, ty)]

    def pixel(self, X, Y):
        """Minimap colour at world X (north), Y (west), or None off the map."""
        fx, fy = (ORIGIN - Y) / TILE, (ORIGIN - X) / TILE
        tx, ty = int(fx), int(fy)
        img = self.minimap(tx, ty)
        if not img:
            return None
        w, h, px = img
        u, v = min(w - 1, int((fx - tx) * w)), min(h - 1, int((fy - ty) * h))
        k = (v * w + u) * 3
        return px[k], px[k + 1], px[k + 2]


def decode_blp(b):
    """BLP2 with DXT1/3/5 or uncompressed BGRA, top mip only, to (width, height, RGB bytes)."""
    if b[:4] != b'BLP2':
        raise ValueError('not BLP2')
    _ver, comp, alpha_depth, alpha_type, _mips, w, h = struct.unpack_from('<IBBBBII', b, 4)
    offset = struct.unpack_from('<I', b, 20)[0]
    size = struct.unpack_from('<I', b, 20 + 64)[0]
    data = b[offset:offset + size]
    out = bytearray(w * h * 3)
    if comp == 3:
        for i in range(w * h):
            out[i * 3:i * 3 + 3] = bytes((data[i * 4 + 2], data[i * 4 + 1], data[i * 4]))
        return w, h, bytes(out)
    if comp != 2:
        raise ValueError('BLP compression %d' % comp)
    block = 8 if alpha_depth <= 1 else 16
    colour_at = 0 if block == 8 else 8
    k = 0
    for by in range(0, h, 4):
        for bx in range(0, w, 4):
            c0, c1, bits = struct.unpack_from('<HHI', data, k + colour_at)
            k += block
            p = [_rgb565(c0), _rgb565(c1)]
            if c0 > c1 or block == 16:
                p.append(tuple((2 * a + b_) // 3 for a, b_ in zip(p[0], p[1])))
                p.append(tuple((a + 2 * b_) // 3 for a, b_ in zip(p[0], p[1])))
            else:
                p.append(tuple((a + b_) // 2 for a, b_ in zip(p[0], p[1])))
                p.append((0, 0, 0))
            for y in range(4):
                row = (by + y) * w
                for x in range(4):
                    i = (row + bx + x) * 3
                    out[i:i + 3] = bytes(p[bits >> (2 * (y * 4 + x)) & 3])
    return w, h, bytes(out)


def _rgb565(c):
    r, g, b = c >> 11 & 31, c >> 5 & 63, c & 31
    return (r << 3 | r >> 2, g << 2 | g >> 4, b << 3 | b >> 2)
