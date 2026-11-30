"""Map Mercenary 3 addresses to Damocles and back by aligning the two game images.

The games share one engine (docs/comparison.md). This aligns the two loaded images and maps
every address the Mercenary 3 slave sources name onto Damocles, so its patches can be
transplanted. Run from games/Damocles with the shared environment (. ../../common/env.sh):

  python3 tools/m3map.py build           # tmp/m3map/: the alignment and the M3 slave's sites
  python3 tools/m3map.py map ADDR...     # M3 chip address (d:OFFSET for an M3 Disk.1 offset)
  python3 tools/m3map.py rmap ADDR...    # Damocles chip address back to M3
  python3 tools/m3map.py list ADDR [N]   # the aligned listing around an M3 chip address
  python3 tools/m3map.py sites [LABEL]   # every address in the M3 slave sources, mapped
  python3 tools/m3map.py check           # anchors: the Damocles slave's own patch sites

Inputs (SHA-256 checked): Damocles tmp/game/Damocles/Disk.1 (make unpack), Mercenary 3's
installed Disk.1 and src/ (games/Mercenary3: make unpack there), or DAM_DISK, M3_DISK,
M3_SRC. Chip addresses throughout: M3 loads Disk.1 $9000.. to $5350 (Disk.1 = chip + $3CB0),
Damocles to $5F40 (Disk.1 = chip + $30C0).

How: 12-byte windows find identical runs (tables, data, unchanged code); a linear-sweep
disassembly of each code area is aligned instruction by instruction (difflib on mnemonics
and operand shapes); paired instructions give the absolute-operand map (variables) and the
branch-target map. A linear sweep can lose the instruction boundary after data, so confirm
a mapped site with `list` before patching it.
"""
import bisect
import difflib
import hashlib
import json
import os
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

GAME = Path(__file__).resolve().parents[1]
OUT = GAME / 'tmp/m3map'
DAM_DISK = Path(os.environ.get('DAM_DISK', GAME / 'tmp/game/Damocles/Disk.1'))
M3_GAME = GAME.parent / 'Mercenary3'
M3_DISK = Path(os.environ.get('M3_DISK', M3_GAME / 'tmp/game/Mercenary3_v1.2_0356/Mercenary3/Disk.1'))
M3_SRC = Path(os.environ.get('M3_SRC', M3_GAME / 'src'))
DAM_SHA = 'ed94c076aef560cb3267cdcf76b422262d72addefc793700cc35ad65d50e8527'
M3_SHA = '05cc9863ab102e5b9d0c09ef7b4836ac7f2e794238e2d42ecb1bcc605d7292d1'

M3BASE, M3LEN = 0x5350, 0x6D7B0
DBASE, DLEN = 0x5F40, 0x6CBC0
CODE = [(0x8000, 0x9800), (0x42000, 0x5D8B8)]   # M3 code areas (chip): line plotters, main code
WINDOW = 12

# The Damocles slave's own patch sites and the M3 slave's for the same code: check().
ANCHORS = [
    (0x458CC, 0x458CC, '68040 fix: jump target 1'),
    (0x458D6, 0x458D6, '68040 fix: jump target 2'),
    (0x4F87C, 0x4F1D6, '68040 fix: jump target 3'),
    (0x4F882, 0x4F1DC, '68040 fix: jump target 4'),
    (0x459B8, 0x459B8, '68040 fix: indirect jump 1'),
    (0x459C4, 0x459C4, '68040 fix: indirect jump 2'),
    (0x4F9C0, 0x4F31A, '68040 fix: indirect jump 3'),
    (0x4FA08, 0x4F362, '68040 fix: indirect jump 4'),
    (0x5632A, 0x553CA, 'keyboard flag pointer'),
    (0x56332, 0x553D2, 'keyboard key pointer'),
    (0x5633E, 0x553DE, 'keyboard flag pointer'),
    (0x5634C, 0x553EC, 'keyboard flag pointer'),
    (0x5A1B0, 0x5947E, 'protection call (jsr $63B00)'),
    (0x529A6, 0x5167E, 'AUD1 interrupt exit'),
    (0x529BC, 0x51694, 'AUD1 interrupt exit'),
    (0x529C6, 0x5169E, 'AUD1 interrupt exit'),
    (0x52AC0, 0x517A0, 'VERTB interrupt exit'),
    (0x52C9E, 0x51C52, 'VERTB interrupt exit'),
    (0x55E8A, 0x54F22, 'load game'),
    (0x55F26, 0x54FC6, 'save game'),
]


def die(msg):
    sys.exit(f'm3map: {msg}')


def image(path, sha, start, length):
    if not path.is_file():
        die(f'{path} is missing (make unpack in its game directory)')
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != sha:
        die(f'{path} is not the pinned Disk.1')
    return data[0x9000:0x9000 + length]


def disassembler():
    import capstone
    md = capstone.Cs(capstone.CS_ARCH_M68K, capstone.CS_MODE_M68K_000)
    md.skipdata = True
    return md


NUM = re.compile(r'\$[0-9a-f]+|-?\b\d+\b')
OPER = re.compile(r'(#?)\$([0-9a-f]+)(\.[wl])?')


def shape(mnemonic, ops):
    def rep(mo):
        t = mo.group(0)
        v = int(t[1:], 16) if t.startswith('$') else int(t)
        return t if abs(v) < 0x100 else 'N'
    return mnemonic + ' ' + NUM.sub(rep, ops)


def build():
    m = image(M3_DISK, M3_SHA, 0, M3LEN)
    d = image(DAM_DISK, DAM_SHA, 0, DLEN)
    OUT.mkdir(parents=True, exist_ok=True)

    # identical runs
    idx = defaultdict(list)
    for j in range(0, len(d) - WINDOW, 2):
        idx[d[j:j + WINDOW]].append(j)
    bydelta = defaultdict(list)
    for i in range(0, len(m) - WINDOW, 2):
        w = m[i:i + WINDOW]
        c = idx.get(w)
        if c and len(c) <= 8 and len(set(w)) > 2:
            for j in c:
                bydelta[j - i].append(i)
    segs = []
    for dl, offs in bydelta.items():
        s, e = offs[0], offs[0] + WINDOW
        for o in offs[1:]:
            if o <= e + 24:
                e = max(e, o + WINDOW)
            else:
                segs.append((s, e, dl))
                s, e = o, o + WINDOW
        segs.append((s, e, dl))
    taken = []
    for sg in sorted((x for x in segs if x[1] - x[0] >= 40), key=lambda x: x[0] - x[1]):
        if not any(sg[0] < t[1] and t[0] < sg[1] for t in taken):
            taken.append(sg)
    align = []
    for s, e, dl in sorted(taken):
        same = sum(1 for k in range(s, e) if 0 <= k + dl < len(d) and m[k] == d[k + dl])
        align.append(dict(m3=M3BASE + s, m3end=M3BASE + e,
                          delta=(DBASE + s + dl) - (M3BASE + s), same=round(same / (e - s), 3)))

    # instruction alignment
    md = disassembler()
    pairs = []
    for lo, hi in CODE:
        a = [(i.address, i.mnemonic, i.op_str, bytes(i.bytes))
             for i in md.disasm(m[lo - M3BASE:hi - M3BASE], lo)]
        b = [(i.address, i.mnemonic, i.op_str, bytes(i.bytes))
             for i in md.disasm(d[lo - DBASE:hi - DBASE], lo)]
        sm = difflib.SequenceMatcher(None, [shape(x[1], x[2]) for x in a],
                                     [shape(x[1], x[2]) for x in b], autojunk=False)
        for tag, i1, i2, j1, j2 in sm.get_opcodes():
            for k in range(i1, i2):
                x = a[k]
                y = b[j1 + k - i1] if tag == 'equal' else None
                pairs.append([x[0], y[0] if y else None, f'{x[1]} {x[2]}'.strip(),
                              f'{y[1]} {y[2]}'.strip() if y else None, bool(y and x[3] == y[3])])

    # operand and branch-target maps
    maps = defaultdict(Counter)
    for a, b, ta, tb, eq in pairs:
        if b is None or eq:
            continue
        mn = ta.split()[0]
        xa = OPER.findall(ta.partition(' ')[2])
        xb = OPER.findall(tb.partition(' ')[2])
        if len(xa) != len(xb):
            continue
        branch = mn.startswith(('b', 'db', 'jsr', 'jmp')) and not mn.startswith(('btst', 'bset', 'bclr', 'bchg'))
        for (ia, va, _), (ib, vb, _) in zip(xa, xb):
            va, vb = int(va, 16), int(vb, 16)
            if va < 0x100 or va == vb:
                continue
            kind = 'imm' if ia else ('br' if branch else 'abs')
            maps[(kind, va)][vb] += 1
    opmap = []
    for (kind, va), c in sorted(maps.items()):
        vb, n = c.most_common(1)[0]
        opmap.append(dict(kind=kind, m3=va, dam=vb, n=n, total=sum(c.values())))

    for name, obj in (('align', align), ('pairs', pairs), ('opmap', opmap)):
        (OUT / f'{name}.json').write_text(json.dumps(obj))
    db = Map()
    rows = db.sites()
    (OUT / 'sites.json').write_text(json.dumps(rows, indent=0))
    matched = sum(1 for p in pairs if p[1] is not None)
    cov = sum(x['m3end'] - x['m3'] for x in align)
    kinds = Counter(r['how'] for r in {r['m3']: r for r in rows}.values())
    print(f'identical runs: {len(align)}, {cov} of {M3LEN} M3 bytes')
    print(f'instructions: {matched} of {len(pairs)} M3 instructions paired '
          f'({matched / len(pairs):.1%}), {sum(1 for p in pairs if p[4])} byte-identical')
    print(f'M3 slave sources: {len(rows)} references, {len(set(r["m3"] for r in rows))} addresses; '
          + ', '.join(f'{k} {v}' for k, v in kinds.most_common()))


class Map:
    def __init__(self):
        try:
            self.align = json.loads((OUT / 'align.json').read_text())
            self.pairs = json.loads((OUT / 'pairs.json').read_text())
            opmap = json.loads((OUT / 'opmap.json').read_text())
        except FileNotFoundError:
            die('run `python3 tools/m3map.py build` first')
        self.keys = [p[0] for p in self.pairs]
        self.abs = {x['m3']: x for x in opmap if x['kind'] == 'abs'}
        self.br = {x['m3']: x for x in opmap if x['kind'] == 'br'}
        self.rev = sorted((p[1], i) for i, p in enumerate(self.pairs) if p[1] is not None)

    def code(self, a):
        i = bisect.bisect_right(self.keys, a) - 1
        if i < 0 or i + 1 >= len(self.pairs):
            return None
        p = self.pairs[i]
        size = self.pairs[i + 1][0] - p[0]
        if a - p[0] >= size or size > 10:
            return None
        if p[1] is None:
            return dict(how='unpaired', ins=p[2])
        near = self.pairs[i:i + 6]
        return dict(how='code', dam=p[1] + a - p[0], ins=p[2], dins=p[3], same=p[4],
                    near=f'{sum(q[1] is not None for q in near)}/6 paired, '
                         f'{sum(q[4] for q in near)}/6 identical')

    def seg(self, a):
        for s in self.align:
            if s['m3'] <= a < s['m3end']:
                return dict(how='identical-run', dam=a + s['delta'], same=s['same'])
        return None

    def map(self, a):
        def operand(table, how):
            x = table.get(a)
            if x and x['n'] * 2 > x['total']:
                return dict(how=how, dam=x['dam'], votes=f'{x["n"]}/{x["total"]}')
            return None
        if any(lo <= a < hi for lo, hi in CODE):
            order = [lambda: self.code(a), lambda: operand(self.br, 'branch-target'),
                     lambda: operand(self.abs, 'operand'), lambda: self.seg(a)]
        else:   # variables and data: operands seen in paired code, then identical runs
            order = [lambda: operand(self.abs, 'operand'), lambda: self.seg(a)]
        unpaired = None
        for f in order:
            r = f()
            if r and r['how'] == 'unpaired':
                unpaired = r
                continue
            if r:
                return r
        return unpaired or dict(how='none')

    def rmap(self, b):
        j = bisect.bisect_right(self.rev, (b, len(self.pairs))) - 1
        if j < 0:
            return dict(how='none')
        addr, i = self.rev[j]
        p = self.pairs[i]
        if i + 1 < len(self.pairs) and self.pairs[i + 1][1] is not None:
            size = self.pairs[i + 1][1] - addr
            if b - addr < size <= 10:
                return dict(how='code', m3=p[0] + b - addr, ins=p[3], m3ins=p[2])
        for s in self.align:
            if s['m3'] + s['delta'] <= b < s['m3end'] + s['delta']:
                return dict(how='identical-run', m3=b - s['delta'])
        for x in self.abs.values():
            if x['dam'] == b:
                return dict(how='operand', m3=x['m3'])
        return dict(how='none')

    def listing(self, a, n=8):
        i = bisect.bisect_left(self.keys, a)
        out = []
        for p in self.pairs[max(0, i - n):i + n]:
            mark = '>' if p[0] == a else ' '
            dam = f'{p[1]:06x}' if p[1] is not None else '------'
            eq = '=' if p[4] else ('~' if p[1] is not None else 'x')
            out.append(f'{mark}{p[0]:06x} {dam} {eq} {p[2]:<38} | {p[3] or ""}')
        return '\n'.join(out)

    def sites(self):
        hexre = re.compile(r'\$([0-9a-fA-F]{3,6})(\s*-\s*\$3cb0)?')
        label = re.compile(r'^([A-Za-z_][\w]*)')
        files = [M3_SRC / 'Mercenary3.slave.asm'] + sorted(M3_SRC.glob('*.i')) + sorted(M3_SRC.glob('*.s'))
        rows = []
        for path in files:
            current = ''
            for n, line in enumerate(path.read_text(encoding='latin-1').splitlines(), 1):
                code = line.split(';', 1)[0]
                mo = label.match(line)
                if mo:
                    current = mo.group(1)
                for h in hexre.finditer(code):
                    v = int(h.group(1), 16) - (0x3CB0 if h.group(2) else 0)
                    if M3BASE <= v < 0x80000:
                        rows.append(dict(file=path.name, line=n, label=current, m3=v,
                                         text=code.strip()[:60], **self.map(v)))
        return rows


def parse(s):
    s = s.lower()
    if s.startswith('d:'):
        return int(s[2:].lstrip('$').replace('0x', ''), 16) - 0x3CB0
    return int(s.lstrip('$').replace('0x', ''), 16)


def show(r):
    dam = f'${r["dam"]:05X}' if 'dam' in r else '-'
    extra = ' '.join(f'{k}={r[k]}' for k in ('ins', 'dins', 'near', 'votes', 'same') if k in r)
    return f'{dam:>7} {r["how"]:<13} {extra}'


def main(argv):
    if not argv or argv[0] in ('-h', '--help'):
        print(__doc__)
        return
    cmd, args = argv[0], argv[1:]
    if cmd == 'build':
        build()
        return
    db = Map()
    if cmd == 'map':
        for s in args:
            a = parse(s)
            print(f'M3 ${a:05X} (Disk.1 ${a + 0x3CB0:05X}) -> {show(db.map(a))}')
    elif cmd == 'rmap':
        for s in args:
            b = parse(s)
            r = db.rmap(b)
            m3 = f'${r["m3"]:05X} (Disk.1 ${r["m3"] + 0x3CB0:05X})' if 'm3' in r else '-'
            print(f'Damocles ${b:05X} -> M3 {m3} {r["how"]} {r.get("ins", "")}')
    elif cmd == 'list':
        print(db.listing(parse(args[0]), int(args[1]) if len(args) > 1 else 8))
    elif cmd == 'sites':
        rows = json.loads((OUT / 'sites.json').read_text())
        for r in rows:
            if args and r['label'] != args[0]:
                continue
            print(f'{r["file"]}:{r["line"]:<5} {r["label"][:22]:<22} ${r["m3"]:05X} {show(r)}')
    elif cmd == 'check':
        bad = 0
        for m3, dam, what in ANCHORS:
            r = db.map(m3)
            ok = r.get('dam') == dam
            bad += not ok
            print(f'{"ok " if ok else "BAD"} M3 ${m3:05X} -> ${dam:05X} {what}: {show(r)}')
        print(f'{len(ANCHORS) - bad} of {len(ANCHORS)} anchors map to the Damocles slave\'s sites')
        sys.exit(1 if bad else 0)
    else:
        die(f'unknown command {cmd} (see --help)')


if __name__ == '__main__':
    main(sys.argv[1:])
