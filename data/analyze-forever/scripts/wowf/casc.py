"""Read files from a local World of Warcraft install (CASC storage), with the standard library only.

    from casc import Casc
    c = Casc(r'B:/World of Warcraft', 'wowf')
    data = c.read_fdid(1349477)        # a file by its FileDataID

Covers what the replay tools need: the local indexes, BLTE (plain and zlib blocks), the encoding
table and the root manifest. Encrypted blocks (BLTE 'E', Salsa20) are decoded with the keys the
client itself received from the server and keeps in its hotfix cache (`Casc.load_client_keys`); blocks
without a known key come back as zeros.
"""
import os, struct, zlib


KEYS = {}  # key name (8 bytes, as stored in BLTE) -> 16-byte key


class Casc:
    def __init__(self, install, product):
        self.install = install
        self.data = os.path.join(install, 'Data', 'data')
        build = self._build_info(install, product)
        cfg = self._config(os.path.join(install, 'Data', 'config'), build)
        self._index()
        enc_ekey = bytes.fromhex(cfg['encoding'].split()[1])
        self._encoding(self._read_ekey(enc_ekey))
        self._root(self.read_ckey(bytes.fromhex(cfg['root'].split()[0])))

    # ---- configuration
    @staticmethod
    def _build_info(install, product):
        lines = open(os.path.join(install, '.build.info'), encoding='utf-8').read().splitlines()
        head = [h.split('!')[0] for h in lines[0].split('|')]
        for line in lines[1:]:
            row = dict(zip(head, line.split('|')))
            if row.get('Product') == product:
                return row['Build Key']
        raise KeyError(product)

    @staticmethod
    def _config(folder, key):
        out = {}
        for line in open(os.path.join(folder, key[:2], key[2:4], key), encoding='utf-8'):
            if ' = ' in line:
                k, v = line.strip().split(' = ', 1)
                out[k] = v
        return out

    # ---- local indexes: first 9 bytes of an encoded key -> (archive, offset, size)
    def _index(self):
        newest = {}
        for name in os.listdir(self.data):
            if name.endswith('.idx') and len(name) == 14:
                bucket = name[:2]
                if name > newest.get(bucket, ''):
                    newest[bucket] = name
        self.idx = {}
        for name in newest.values():
            b = open(os.path.join(self.data, name), 'rb').read()
            head_len = struct.unpack_from('<I', b, 0)[0]
            pos = (8 + head_len + 15) & ~15
            size = struct.unpack_from('<I', b, pos)[0]
            pos += 8
            end = pos + size
            while pos + 18 <= end:
                key = b[pos:pos + 9]
                packed = int.from_bytes(b[pos + 9:pos + 14], 'big')
                archive, offset = packed >> 30, packed & 0x3FFFFFFF
                length = struct.unpack_from('<I', b, pos + 14)[0]
                self.idx.setdefault(key, (archive, offset, length))
                pos += 18

    def _read_ekey(self, ekey):
        archive, offset, length = self.idx[ekey[:9]]
        with open(os.path.join(self.data, 'data.%03d' % archive), 'rb') as f:
            f.seek(offset)
            raw = f.read(length)
        return blte(raw[30:])  # 30-byte local header: key, size, flags, checksums

    # ---- encoding: content key -> encoded key
    def _encoding(self, b):
        ckey_size, ekey_size = b[3], b[4]   # 'EN', version, key sizes
        cpage_kb = struct.unpack_from('>H', b, 5)[0]
        ccount = struct.unpack_from('>I', b, 9)[0]
        espec_size = struct.unpack_from('>I', b, 18)[0]
        pos = 22 + espec_size + ccount * 32
        self.enc = {}
        page = cpage_kb * 1024
        for p in range(ccount):
            q = pos + p * page
            end = q + page
            while q + 6 + ckey_size <= end:
                n = b[q]
                if n == 0:
                    break
                ckey = b[q + 6:q + 6 + ckey_size]
                self.enc[ckey] = b[q + 6 + ckey_size:q + 6 + ckey_size + ekey_size]
                q += 6 + ckey_size + n * ekey_size

    def read_ckey(self, ckey):
        return self._read_ekey(self.enc[ckey])

    # ---- root manifest: FileDataID -> content key (enUS / all locales, newest record wins)
    def _root(self, b):
        self.fdid = {}
        pos = 0
        new = b[:4] == b'TSFM'
        if new:
            header, version = struct.unpack_from('<II', b, 4)
            if header == 24:   # header size, version, total, named
                pos = 24
            else:              # old layout: total, named
                pos, version = 12, 0
        else:
            version = 0
        while pos < len(b):
            if version >= 2:
                count, locale, f1, f2, f3 = struct.unpack_from('<IIIIB', b, pos)
                content = f1 | f2 | (f3 << 17)
                pos += 17
            else:
                count, content, locale = struct.unpack_from('<III', b, pos)
                pos += 12
            ids = struct.unpack_from('<%di' % count, b, pos)
            pos += 4 * count
            fdids, cur = [], -1
            for d in ids:
                cur += d + 1
                fdids.append(cur)
            keys = [b[pos + 16 * i:pos + 16 * i + 16] for i in range(count)]
            pos += 16 * count
            if not new or not (content & 0x10000000):
                pos += 8 * count  # name hashes
            if locale & 0x2 and not content & 0x80:  # enUS, not the low-violence copies
                for f, k in zip(fdids, keys):
                    self.fdid[f] = k

    def read_fdid(self, fdid):
        return self.read_ckey(self.fdid[fdid])

    def load_client_keys(self, client_dir):
        """Keys the server sent this client: TactKey hotfixes in the client's DBCache.bin, named through
        TactKeyLookup.db2. Returns how many were loaded."""
        from db2 import read_db2
        names = {}
        for row in read_db2(self.read_fdid(1302851)):  # TactKeyLookup.db2
            names[row['id']] = b''.join(struct.pack('<I', v) for v in row['f'][0])[:8]
        cache = open(os.path.join(self.install, client_dir, 'Cache', 'ADB', 'enUS', 'DBCache.bin'), 'rb').read()
        pos, count = 44, 0
        while True:
            pos = cache.find(b'XFTH', pos)
            if pos < 0:
                break
            table, rid, size = struct.unpack_from('<III', cache, pos + 16)
            if table == 0xDF2F53CF and size == 16 and cache[pos + 28] == 1 and rid in names:  # TactKey, valid
                KEYS[names[rid]] = cache[pos + 32:pos + 48]
                count += 1
            pos += 4
        return count

    def has(self, fdid):
        return fdid in self.fdid and self.fdid[fdid] in self.enc and self.enc[self.fdid[fdid]][:9] in self.idx


def blte(b):
    if b[:4] != b'BLTE':
        raise ValueError('not BLTE')
    head = struct.unpack_from('>I', b, 4)[0]
    if head == 0:
        return _block(b[8:])
    count = int.from_bytes(b[9:12], 'big')
    pos, out = head, []
    for i in range(count):
        csize, dsize = struct.unpack_from('>II', b, 12 + i * 24)
        block = b[pos:pos + csize]
        try:
            out.append(_block(block, i))
        except PermissionError:
            # No key for it (DB2 sections of unreleased content): zero-filled, which DB2 readers expect.
            out.append(bytes(dsize))
        pos += csize
    return b''.join(out)


def _block(b, index=0):
    kind = b[:1]
    if kind == b'N':
        return b[1:]
    if kind == b'Z':
        return zlib.decompress(b[1:])
    if kind == b'E':
        n = b[1]
        name = b[2:2 + n]
        iv_len = b[2 + n]
        iv = bytearray(b[3 + n:3 + n + iv_len])
        mode = b[3 + n + iv_len:4 + n + iv_len]
        if name not in KEYS or mode != b'S':
            raise PermissionError('encrypted block, key %s' % name[::-1].hex().upper())
        for k in range(4):
            iv[k] ^= (index >> (8 * k)) & 0xFF
        plain = salsa20(KEYS[name], bytes(iv).ljust(8, b'\0'), b[4 + n + iv_len:])
        return _block(plain, index)
    raise ValueError('block type %r' % kind)


def salsa20(key, nonce, data):
    """Salsa20/20 with a 16-byte key, as BLTE uses it."""
    const = b'expand 16-byte k'
    k = struct.unpack('<4I', key)
    c = struct.unpack('<4I', const)
    n = struct.unpack('<2I', nonce)
    out = bytearray(len(data))
    M = 0xFFFFFFFF

    def rotl(v, r):
        return ((v << r) & M) | (v >> (32 - r))
    for block in range((len(data) + 63) // 64):
        x = [c[0], k[0], k[1], k[2], k[3], c[1], n[0], n[1],
             block & M, block >> 32, c[2], k[0], k[1], k[2], k[3], c[3]]
        z = x[:]
        for _ in range(10):
            for a, b_, cc, d in ((0, 4, 8, 12), (5, 9, 13, 1), (10, 14, 2, 6), (15, 3, 7, 11)):
                z[b_] ^= rotl((z[a] + z[d]) & M, 7)
                z[cc] ^= rotl((z[b_] + z[a]) & M, 9)
                z[d] ^= rotl((z[cc] + z[b_]) & M, 13)
                z[a] ^= rotl((z[d] + z[cc]) & M, 18)
            for a, b_, cc, d in ((0, 1, 2, 3), (5, 6, 7, 4), (10, 11, 8, 9), (15, 12, 13, 14)):
                z[b_] ^= rotl((z[a] + z[d]) & M, 7)
                z[cc] ^= rotl((z[b_] + z[a]) & M, 9)
                z[d] ^= rotl((z[cc] + z[b_]) & M, 13)
                z[a] ^= rotl((z[d] + z[cc]) & M, 18)
        stream = struct.pack('<16I', *[(z[i] + x[i]) & M for i in range(16)])
        o = block * 64
        chunk = data[o:o + 64]
        out[o:o + len(chunk)] = bytes(p ^ q for p, q in zip(chunk, stream))
    return bytes(out)
