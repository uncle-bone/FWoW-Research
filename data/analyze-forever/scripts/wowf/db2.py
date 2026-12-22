"""Read WDC5 client database tables (DB2), enough for the map tables the replay tools need.

    rows = read_db2(data)   # [{'id': 1, 'f': [field values...]}, ...]

Each field value is a list (arrays have several entries). String fields come back as the raw
offset; use `string(data, row, field)` to read them. Sections encrypted with a key the client does
not have (all zeros once read through casc.py) are skipped.
"""
import struct


def _bits(rec, offset, size):
    value = int.from_bytes(rec, 'little') >> offset
    return value & ((1 << size) - 1)


def read_db2(b):
    if b[:4] != b'WDC5':
        raise ValueError('not WDC5: %r' % b[:4])
    o = 4 + 4 + 128
    (records, fields, rsize, strings, _th, _lh, _min, _max, _loc, flags, id_index, _total,
     _bpo, _lookup, fsis, common_size, pallet_size, sections) = struct.unpack_from('<9I2H7I', b, o)
    o += struct.calcsize('<9I2H7I')
    secs = []
    for _ in range(sections):
        secs.append(struct.unpack_from('<Q8I', b, o))
        o += 40
    o += 4 * fields
    info = []
    for i in range(fsis // 24):
        info.append(struct.unpack_from('<HHII3I', b, o))
        o += 24
    pallet = {}
    for i, f in enumerate(info):
        if f[3] in (3, 4):
            pallet[i] = b[o:o + f[2]]
            o += f[2]
    common = {}
    for i, f in enumerate(info):
        if f[3] == 2:
            table = {}
            for k in range(f[2] // 8):
                rid, val = struct.unpack_from('<II', b, o + 8 * k)
                table[rid] = val
            common[i] = (table, f[4])
            o += f[2]
    rows = []
    # String offsets count from the field to the text as if every section's records came first and then
    # every section's string table, in order.
    tables, g = [], 0
    for tact, off, count, sts, *_ in secs:
        tables.append((off + count * rsize, sts))
    ctx = {'tables': tables, 'all_records': records * rsize}
    g = 0
    for tact, off, count, sts, _end, idlist, _rel, _omap, copies in secs:
        if tact and not any(b[off:off + count * rsize]):
            g += count
            continue  # encrypted and unreadable
        ids = struct.unpack_from('<%dI' % (idlist // 4), b, off + count * rsize + sts) if idlist else None
        for r in range(count):
            base = off + r * rsize
            rec = b[base:base + rsize]
            vals = []
            for i, (obits, sbits, _add, comp, v1, v2, v3) in enumerate(info):
                if comp == 0:
                    words = (info[i + 1][0] - obits) // 32 if i + 1 < len(info) else (rsize * 8 - obits) // 32
                    vals.append([struct.unpack_from('<I', rec, obits // 8 + 4 * k)[0] for k in range(max(1, words))])
                elif comp in (1, 5):
                    v = _bits(rec, obits, sbits)
                    if comp == 5 and v >> (sbits - 1):
                        v -= 1 << sbits
                    vals.append([v])
                elif comp == 2:
                    table, default = common[i]
                    vals.append(['common', table, default])
                elif comp == 3:
                    k = _bits(rec, obits, sbits)
                    vals.append([struct.unpack_from('<I', pallet[i], 4 * k)[0]])
                elif comp == 4:
                    k = _bits(rec, obits, sbits)
                    vals.append(list(struct.unpack_from('<%dI' % v3, pallet[i], 4 * k * v3)))
            rid = ids[r] if ids else vals[id_index][0]
            for i, v in enumerate(vals):
                if v and v[0] == 'common':
                    vals[i] = [v[1].get(rid, v[2])]
            rows.append({'id': rid, 'f': vals, 'virtual': g * rsize, 'info': info, 'ctx': ctx})
            g += 1
    return rows


def string(b, row, field, k=0):
    """A string field: its value is the distance from the field itself to the text."""
    obits = row['info'][field][0]
    at = row['virtual'] + obits // 8 + 4 * k + row['f'][field][k] - row['ctx']['all_records']
    for start, size in row['ctx']['tables']:
        if at < size:
            at += start
            break
        at -= size
    end = b.index(b'\0', at)
    return b[at:end].decode('utf-8', 'replace')
