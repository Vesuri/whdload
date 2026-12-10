"""Profile reader for F/A-18 Interceptor traces (Barto `monitor profile` files).

  python3 tools/prof.py TRACE HUNKS.json [--top N] [--count OFF,...] [--fields A:B]
                        [--sites START:END,...]

PCs are mapped through HUNKS.json (`tools/f18.py hunks` of the same boot) to PatchSeg offsets
and attributed to the nearest preceding function start: every `link a6` in a code hunk plus
every static `jsr abs.l`/`bsr` target in the relocated image (tools/image.py).

Prints the cycle share per function (self), per hunk, ROM/other, gaps (interrupt entry and
other untraced CPU time) and STOP. --count: executions per field of the instructions at the
given PatchSeg offsets (hex), e.g. the main loop's swap call $7efe (one per frame).
--sites: inclusive time per call site of the routines whose bodies are given (hex PatchSeg
ranges): every cycle is charged to the last instruction executed inside any of the bodies,
so a call's subtree (and interrupts taken during it) lands on its call site. Default: the
main loop ($7ee6-$7f04) and the frame routine ($1124-$1514).
"""
import argparse
import bisect
import collections
import json
import os
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import image  # noqa: E402
from f18 import ROOT  # noqa: E402

sys.path.insert(0, os.environ.get('AMIGA_PYLIB') or os.path.expanduser('~/.local/share/amiga/pylib'))
from amigaxdev import barto  # noqa: E402

GAP = 0x7fffffff


def function_starts():
    hunks, offs, total = image.layout()
    if not image.IMAGE.exists():
        image.build()
    img = image.IMAGE.read_bytes()
    starts = set()
    code = []
    for (size, data, _), off in zip(hunks, offs):
        if data is None:
            continue
        code.append((off, off + size))
        for i in range(0, len(data) - 1, 2):
            if data[i] == 0x4e and data[i + 1] == 0x56:      # link a6,#
                starts.add(off + i)
    for lo, hi in code:
        for i in range(lo, hi - 5, 2):
            w = img[i] << 8 | img[i + 1]
            if w == 0x4eb9:                                  # jsr abs.l
                t = struct.unpack_from('>I', img, i + 2)[0] - image.BASE
                if 0 <= t < total:
                    starts.add(t)
            elif w == 0x6100:                                # bsr.w
                starts.add(i + 2 + struct.unpack_from('>h', img, i + 2)[0])
            elif (w & 0xff00) == 0x6100 and (w & 0xff) not in (0, 0xff):
                d = w & 0xff
                starts.add(i + 2 + (d - 256 if d > 127 else d))
    return sorted(s for s in starts if 0 <= s < total)


class Mapper:
    def __init__(self, hunks_json):
        d = json.loads(Path(hunks_json).read_text())
        _, offs, _ = image.layout()
        rows = sorted((h['addr'], h['size'], offs[h['hunk']], h['hunk']) for h in d['hunks'])
        self.lo = [r[0] for r in rows]
        self.rows = rows
        # KickEmu's Kickstart image: the 256 KB below the exec pool in ExpMem.
        exp = max(r[0] for r in d['regions'])
        self.kick = (exp - 0x40000, exp)

    def rom(self, pc):
        """The Kickstart 1.3 ROM address of a PC in KickEmu's image, else None."""
        if self.kick[0] <= pc < self.kick[1]:
            return 0xfc0000 + pc - self.kick[0]
        return None

    def off(self, pc):
        i = bisect.bisect_right(self.lo, pc) - 1
        if i >= 0:
            a, size, off, h = self.rows[i]
            if pc < a + size:
                return off + pc - a
        return None


def load(trace, fields=''):
    """(pcs, costs, field index) arrays over the selected fields."""
    t = barto.load(trace)
    sel = t.fields
    if fields:
        s, e = fields.split(':')
        sel = sel[int(s or 0):int(e) if e else None]
    pcs, costs, fidx = [], [], []
    for f in sel:
        a = np.frombuffer(t.data[f.insn_off:f.insn_end], dtype='<u4')
        if len(a) % 19:
            raise SystemExit(f'field {f.index}: records are not 19 words (call-stack words?)')
        r = a.reshape(-1, 19)
        if not (r[:, 1] >= 0xffff0000).all():
            raise SystemExit(f'field {f.index}: unexpected record layout')
        pcs.append(r[:, 0].astype(np.int64))
        costs.append(0xffffffff - r[:, 1].astype(np.int64))
        fidx.append(np.full(len(r), f.index, dtype=np.int32))
    return np.concatenate(pcs), np.concatenate(costs), np.concatenate(fidx), len(sel)


def analyse(trace, hunks, top=40, count='', fields='', sites='', out=print):
    pcs, costs, fidx, nfields = load(trace, fields)
    total = int(costs.sum())
    m = Mapper(hunks)
    starts = function_starts()
    upcs, inv = np.unique(pcs, return_inverse=True)
    def classify(p):
        p = int(p)
        if p == GAP:
            return -1
        if 0xf80000 <= p < 0x1000000 or m.rom(p) is not None:
            return -2
        o = m.off(p)
        return -3 if o is None else o
    off = np.array([classify(p) for p in upcs])
    poff = off[inv]
    out(f'{nfields} fields, {total} cycles ({total / nfields:.0f}/field)')
    for name, v in (('game', poff >= 0), ('gap', poff == -1), ('ROM', poff == -2),
                    ('other', poff == -3)):
        out(f'  {name:6} {100 * costs[v].sum() / total:6.2f}%')
    w = np.bincount(inv, weights=costs, minlength=len(upcs))
    buckets = collections.Counter()
    for p, o, c in zip(upcs, off, w):
        if o == -2:
            buckets[('ROM', (m.rom(int(p)) or int(p)) & ~0x3f)] += c
        elif o == -3:
            buckets[('other', int(p) & ~0x3f)] += c
    out('ROM and other, by 64 bytes: ' + ', '.join(
        f'{k[0]} ${k[1]:06x} {100 * v / total:.2f}%' for k, v in buckets.most_common(12)))
    # Self time per function.
    fstart = np.array([starts[bisect.bisect_right(starts, o) - 1] if o >= 0 else o for o in off])
    selfc = collections.Counter()
    for fs, c in zip(fstart, np.bincount(inv, weights=costs, minlength=len(upcs))):
        selfc[int(fs)] += c
    out('functions (self):')
    names = {-1: 'gap', -2: 'ROM', -3: 'other'}
    for k, v in selfc.most_common(top):
        if k < 0:
            out(f'  {100 * v / total:6.2f}%  {names[k]}')
        else:
            h, ho = image.where(k)
            out(f'  {100 * v / total:6.2f}%  ${k:05x} (hunk {h} + ${ho:04x})')
    for c in [int(x, 16) for x in count.split(',') if x]:
        per = np.bincount(fidx[poff == c] - fidx.min(), minlength=nfields)
        out(f'${c:05x}: {per.sum()} in {nfields} fields ({per.sum() / nfields:.3f}/field); '
            f'per field: {"".join(str(min(int(x), 9)) for x in per)}')
    ranges = [tuple(int(x, 16) for x in s.split(':')) for s in
              (sites or '7ee6:7f04,1124:1514').split(',')]
    inside = np.zeros(len(poff), dtype=bool)
    for lo, hi in ranges:
        inside |= (poff >= lo) & (poff < hi)
    idx = np.where(inside, np.arange(len(poff)), -1)
    idx = np.maximum.accumulate(idx)
    site = np.where(idx >= 0, poff[np.maximum(idx, 0)], -1)
    sc = collections.Counter()
    us, sinv = np.unique(site, return_inverse=True)
    for s, c in zip(us, np.bincount(sinv, weights=costs)):
        sc[int(s)] += c
    out('call sites (inclusive, charged to the last instruction inside ' +
        ', '.join(f'${a:x}-${b:x}' for a, b in ranges) + '):')
    for k, v in sorted(sc.items()):
        if v / total >= 0.002:
            out(f'  ${k:05x}  {100 * v / total:6.2f}%')
    return locals()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('trace')
    ap.add_argument('hunks')
    ap.add_argument('--top', type=int, default=40)
    ap.add_argument('--count', default='7efe')
    ap.add_argument('--fields', default='')
    ap.add_argument('--sites', default='')
    a = ap.parse_args()
    analyse(a.trace, a.hunks, a.top, a.count, a.fields, a.sites)


if __name__ == '__main__':
    main()
