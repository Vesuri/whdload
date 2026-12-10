"""Static call graph of the relocated image from the Ghidra export's function bodies.

  python3 tools/callgraph.py [DEC.c] [ROOT ...]   for each direct callee of ROOT (PatchSeg
      offset, hex; default the frame routine $1124): its subtree's size, whether it reaches
      the drawing primitives (hunk 36, asm) or blitter/graphics calls, and the globals
      ($3a6e8-$3d43c, hunk 71) its subtree writes, by absolute addressing.
"""
import bisect
import re
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import image  # noqa: E402
from f18 import ROOT  # noqa: E402

B = image.BASE


def functions(dec):
    fs = {}
    for m in re.finditer(r'/\* FUNC (\S+) ([0-9a-f]{8}) - ([0-9a-f]{8}) \*/', Path(dec).read_text()):
        fs[int(m.group(2), 16) - B] = (m.group(1), int(m.group(3), 16) - B)
    return fs


def scan(img, lo, hi):
    """The static call targets (jsr abs.l, bsr) in [lo, hi]."""
    calls = set()
    for i in range(lo, hi, 2):
        w = img[i] << 8 | img[i + 1]
        if w == 0x4eb9 and i + 6 <= len(img):
            calls.add(struct.unpack_from('>I', img, i + 2)[0] - B)
        elif w == 0x6100:
            calls.add(i + 2 + struct.unpack_from('>h', img, i + 2)[0])
        elif (w & 0xff00) == 0x6100 and (w & 0xff) not in (0, 0xff):
            d = w & 0xff
            calls.add(i + 2 + (d - 256 if d > 127 else d))
    return calls


LINES = OFFS = None


def dest_abs_writes(img, lo, hi):
    """Globals written by `move.x src,abs.l`, `clr/addq/subq/not/neg/tst?.x abs.l`,
    `move.x #imm,abs.l`, `bset/bclr #n,abs.l`, `add/sub/or/and Dn,abs.l` in [lo, hi], by a
    linear sweep (objdump), which is what the compiler emits for C globals."""
    global LINES, OFFS
    if LINES is None:
        LINES = list(image.dis_lines(0, len(img)))
        OFFS = [o for o, _ in LINES]
    offs = OFFS
    out = set()
    a, b = bisect.bisect_left(offs, lo), bisect.bisect_right(offs, hi + 1)
    for off, text in LINES[a:b]:
        m = re.match(r'(move|clr|addq|subq|addi|subi|ori|andi|eori|not|neg|bset|bclr|bchg|st|sf|'
                     r's[a-z]{2}|add|sub|or|and|eor)(\.[bwl])?\s+(.*)$', text)
        if not m:
            continue
        ops = m.group(3)
        dst = ops.split(',')[-1].strip()
        if re.fullmatch(r'0x43[a-d][0-9a-f]{3}', dst):
            out.add(int(dst, 16) - B)
    return out


def main(argv):
    dec = argv[0] if argv and argv[0].endswith('.c') else str(ROOT / 'tmp/ghidra/dec_00000_48fec.c')
    roots = [int(a, 16) for a in argv if not a.endswith('.c')] or [0x1124]
    fs = functions(dec)
    img = image.IMAGE.read_bytes()
    graph = {a: scan(img, a, last) for a, (n, last) in fs.items()}
    cache = {}

    def closure(a):
        seen, todo = set(), [a]
        while todo:
            x = todo.pop()
            if x in seen or x not in fs:
                continue
            seen.add(x)
            todo.extend(graph.get(x, ()))
        return seen

    def writes(a):
        if a not in cache:
            cache[a] = dest_abs_writes(img, a, fs[a][1])
        return cache[a]
    for r in roots:
        for c in sorted(graph[r], key=lambda c: c):
            if c not in fs:
                continue
            cl = closure(c)
            size = sum(fs[x][1] - x + 2 for x in cl)
            h36 = sum(1 for x in cl if 0x23f70 <= x < 0x25fa0)
            gfx = sorted(fs[x][0] for x in cl if fs[x][0].startswith('graphics_'))
            w = set().union(*(writes(x) for x in cl))
            objw = sum(1 for x in w if 0x3b23c <= x < 0x3d23c)
            print(f'${c:05x} {fs[c][0]:<22} fns {len(cl):3} bytes {size:6} asm36 {h36:2} '
                  f'gfx {",".join(g[9:] for g in gfx) or "-":<14} writes {len(w):3} '
                  f'(objtab {objw}) {" ".join(f"{x:05x}" for x in sorted(w)[:10])}')


if __name__ == '__main__':
    main(sys.argv[1:])
