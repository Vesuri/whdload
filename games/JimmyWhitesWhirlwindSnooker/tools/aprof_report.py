#!/usr/bin/env python3
"""Read an aprof capture of the game (tools/jws.py `route ... aprof` or `frames ... aprof`).

    python3 tools/aprof_report.py PROF [FRAMES] [CHIP]

Prints the window's totals (Chip-bus share, the zero-time instructions aprof books as gap,
the slave and WHDLoad above 16 MB as high), the call tree's routines by inclusive time with
calls, and the hottest routines by self time with their Chip time, instructions and Chip
accesses per frame. FRAMES (default: the swaps' count, from PROF's .json beside it) divides
the per-frame columns. CHIP, a dump of Chip RAM 0-$80000, adds every absolute jsr target as
a routine start for the self-time table; without it only the call tree's targets are used.

On the 68040 aprof is an instruction count plus Chip time: an access to Chip RAM or a custom
register costs about 2 colour clocks, an instruction that makes none a quarter of one.
Colour clocks: units / CYCLE_UNIT; a PAL field is 70,938.
"""
import bisect
import json
import os
import re
import struct
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, os.environ.get('AMIGA_PYLIB') or os.path.expanduser('~/.local/share/amiga/pylib'))
from amigaxdev.aprof import call_tree, parse_profile  # noqa: E402

FIELD_CC = 3546895 / 50


def main(prof, frames=None, chip=None):
    h, pcs, nodes = parse_profile(Path(prof).read_text())
    if frames is None:
        js = Path(prof).with_suffix('.json')
        frames = sum(1 for f in json.loads(js.read_text())['fields'] if f['swap']) if js.exists() else 1
    units, cu = h['units'], h['CYCLE_UNIT']
    pct = lambda u: 100 * u / units  # noqa: E731
    print(f'{h["vsyncs"]} fields, {frames} frames, cpu {h["cpu_model"]} cacr {h["cacr"]:#x}: '
          f'Chip {pct(h["chip_units"]):.1f}%, gap {pct(h["gap"]):.1f}%, high {pct(h["high"]):.2f}%; '
          f'{h["chip_accesses"] / frames:.0f} Chip accesses a frame')

    children, order, incl = call_tree(nodes)
    agg = defaultdict(lambda: [0, 0, 0])
    for n, (parent, target, kind, selfu, calls) in nodes.items():
        if n:
            a = agg[(target, kind)]
            a[0] += incl[n]
            a[1] += selfu
            a[2] += calls
    print(f'\ncall tree by inclusive time (kind 0 jsr/bsr, else exception vector)\n'
          f'{"target":>8} {"kind":>4} {"incl%":>6} {"self%":>6} {"calls":>7} {"cc/call":>8}')
    for (t, k), (inc, s, c) in sorted(agg.items(), key=lambda kv: -kv[1][0])[:30]:
        print(f'{t:8x} {k:4d} {pct(inc):6.2f} {pct(s):6.2f} {c:7d} {inc / max(c, 1) / cu:8.0f}')

    starts = {t for (t, k) in agg if k == 0 and t < 0x80000}
    if chip:
        d = Path(chip).read_bytes()
        for m in re.finditer(rb'\x4e[\xb9\xf9]\x00[\x00-\x07]..', d, re.S):
            if m.start() % 2 == 0 and 0x5ed0 <= m.start() < 0x4b000:
                starts.add(struct.unpack('>I', d[m.start() + 2:m.start() + 6])[0])
    starts = sorted(starts)
    own = defaultdict(lambda: [0, 0, 0, 0])
    for pc, (u, ex, chu, cha) in pcs.items():
        i = bisect.bisect_right(starts, pc) - 1
        r = 'high' if pc >= 0x1000000 else (f'{starts[i]:x}' if i >= 0 else f'{pc:x}')
        for j, v in enumerate((u, ex, chu, cha)):
            own[r][j] += v
    print(f'\nroutines by self time\n{"routine":>8} {"self%":>6} {"chip%":>6} {"instr/frame":>11} '
          f'{"chip acc/frame":>14} {"cc/frame":>8}')
    for r, (u, ex, chu, cha) in sorted(own.items(), key=lambda kv: -kv[1][0])[:30]:
        print(f'{r:>8} {pct(u):6.2f} {pct(chu):6.2f} {ex / frames:11.0f} {cha / frames:14.0f} '
              f'{u / cu / frames:8.0f}')


if __name__ == '__main__':
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    main(a[0], int(a[1]) if len(a) > 1 and a[1].isdigit() else None,
         next((x for x in a[1:] if not x.isdigit()), None))
