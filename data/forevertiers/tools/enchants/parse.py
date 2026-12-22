"""Read the tables of a Wowhead Forever "Enchants & Consumables" guide.

parse(markup) -> {'ench': [[group, label, best, alt]], 'cons': [...]}, the raw rows stored in
tools/enchants/wowhead_enchants.json. best and alt are lists of ['i'|'s', id] or ['i'|'s', id, text before it].
build_enchants.py then cleans and translates them.
"""
import re

TAG = re.compile(r'\[[^\]]*\]')
BEST = re.compile(r'^(best|enchants?|items?|consumables?|pick)\b')
ALT = re.compile(r'^(alternatives?|cheaper)')


def strip(s):
    s = re.sub(r'\[(item|spell|skill)=\d+[^\]]*\]', ' ', s)
    s = re.sub(r'\[small\][\s\S]*?\[/small\]', '', s)
    s = re.sub(r'\[br\][\s\S]*', '', s, count=1)
    s = TAG.sub('', s)
    return re.sub(r'\s+', ' ', s).strip()


def refs(s):
    out = []
    for line in s.replace('[br]', '\n').split('\n'):
        last = 0
        for m in re.finditer(r'\[(item|spell)=(\d+)[^\]]*\]', line):
            pre = TAG.sub('', line[last:m.start()])
            pre = re.sub(r'[*,/:]|\band\b|\bor\b', ' ', pre).strip()
            out.append([m.group(1)[0], int(m.group(2)), pre] if pre and re.search('[A-Za-z]', pre)
                       else [m.group(1)[0], int(m.group(2))])
            last = m.end()
    return out


def tables(body):
    out = []
    for t in re.finditer(r'\[table[^\]]*\]([\s\S]*?)\[/table\]', body):
        before = body[:t.start()]
        tabs = list(re.finditer(r'\[tab name="([^"]*)"\]|\[/tab\]', before))
        if tabs and tabs[-1].group(1) and re.search('level', tabs[-1].group(1), re.I) \
                and '60' not in tabs[-1].group(1):
            continue  # a leveling tab
        hs = list(re.finditer(r'\[(h3|minor-heading)[^\]]*\]([\s\S]*?)\[/\1\]', before))
        out.append({'h': strip(hs[-1].group(2)) if hs else None, 'src': t.group(1)})
    return out


def grid(src):
    """Table rows as cells, with rowspans copied down into the rows they cover (marked carried)."""
    rows = [[{'a': c.group(1), 'v': c.group(2)} for c in re.finditer(r'\[td([^\]]*)\]([\s\S]*?)\[/td\]', r.group(1))]
            for r in re.finditer(r'\[tr[^\]]*\]([\s\S]*?)\[/tr\]', src)]
    pend, pv, out = {}, {}, []
    for r in rows:
        full, k, col = [], 0, 0
        while k < len(r) or pend.get(col, 0) > 0:
            if pend.get(col, 0) > 0:
                pend[col] -= 1
                full.append({'v': pv[col], 'carried': True})
            else:
                c = r[k]
                k += 1
                m = re.search(r'rowspan=(\d+)', c['a'])
                rs = int(m.group(1)) if m else 1
                if rs > 1:
                    pend[col], pv[col] = rs - 1, c['v']
                full.append(c)
            col += 1
        if full:
            out.append(full)
    return out


def parse(md):
    idx = [(m.start(), strip(m.group(2)), m.end()) for m in re.finditer(r'\[h2([^\]]*)\]([\s\S]*?)\[/h2\]', md)]
    secs = [{'title': t, 'body': md[e:idx[i + 1][0] if i + 1 < len(idx) else len(md)]} for i, (_, t, e) in enumerate(idx)]
    lev = lambda s: re.search('level', s['title'], re.I) and not re.search('level 60', s['title'], re.I)  # noqa: E731
    if any(not lev(s) and re.search('enchant|consum', s['title'], re.I) for s in secs):
        secs = [s for s in secs if not lev(s)]
    res = {'ench': [], 'cons': []}
    for sec in secs:
        kind = 'ench' if re.search('enchant', sec['title'], re.I) else 'cons' if re.search('consum', sec['title'], re.I) else None
        if not kind:
            continue
        for tb in tables(sec['body']):
            g = grid(tb['src'])
            if not g:
                continue
            head = [strip(c['v']).lower() for c in g[0]]
            is_cat = head[0] == 'category'
            best_i = next((i for i, h in enumerate(head) if BEST.search(h)), -1)
            if best_i < 0:
                continue
            alt_i = [i for i, h in enumerate(head) if ALT.search(h)]
            prev = None
            for r in g[1:]:
                best = refs(r[best_i]['v']) if best_i < len(r) else []
                if not best:
                    continue
                cat = strip(r[0]['v']) if is_cat else None
                lcols = r[1 if is_cat else 0:best_i]
                parts = [x for x in (strip(c['v']) for c in lcols) if x]
                fresh = any(not c.get('carried') and strip(c['v']) for c in lcols)
                alt = [x for i in alt_i if i < len(r) for x in refs(r[i]['v'])]
                grp = cat if is_cat else (tb['h'] if kind == 'cons' else None)
                label = ' · '.join(parts)
                if not label:
                    if prev and prev['grp'] == grp:
                        prev['b'] += best
                        prev['a'] += alt
                        continue
                    label = grp or ''
                if prev and prev['grp'] == grp and (prev['l'] == label or not fresh):
                    prev['b'] += best
                    prev['a'] += alt
                    continue
                prev = {'grp': grp, 'g': None if label == grp else grp, 'l': label, 'b': best, 'a': alt}
                res[kind].append(prev)
    return {k: [[x['g'], x['l'], x['b'], x['a']] for x in v] for k, v in res.items()}
