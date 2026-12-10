"""Compare two runs' state snapshots (tools/demo_states.sh) at equal frame counters.

    python3 tools/statecmp.py A B [NOISE] [--tally]

Per frame counter both runs have: the differing bytes, as PatchSeg offset ranges. With
NOISE (a second run of A's build), bytes where NOISE differs from A are left out: timers,
the field counter and the timer.device times differ between any two runs. --tally lists
each range with the number of frames it differs in. The hunk sizes come from
tmp/hunks-<INSTANCE>.json (any boot's).
"""
import collections
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SNAP_HUNKS = (2, 71, 72)
FRAME = 0x3a992


def layout():
    hj = sorted((ROOT / 'tmp').glob('hunks-*.json'))[0]
    h = json.loads(hj.read_text())['hunks']
    base, o = {}, 0
    for x in h:
        base[x['hunk']] = o
        o += x['size']
    segs, p = [], 0
    for i in SNAP_HUNKS:
        segs.append((p, p + h[i]['size'], base[i]))
        p += h[i]['size']
    return segs


SEGS = layout()


def off(i):
    for a, b, base in SEGS:
        if a <= i < b:
            return base + i - a


def frame_index():
    for a, b, base in SEGS:
        if base <= FRAME < base + b - a:
            return a + FRAME - base


FI = frame_index()


def frames(d):
    r = {}
    for f in os.listdir(d):
        data = (Path(d) / f).read_bytes()
        r[int.from_bytes(data[FI:FI + 2], 'big')] = data
    return r


def ranges(idx):
    rs = []
    for i in idx:
        if rs and i - rs[-1][1] <= 4:
            rs[-1][1] = i
        else:
            rs.append([i, i])
    return [(off(x), off(y)) for x, y in rs]


def main(argv):
    tally = '--tally' in argv
    args = [a for a in argv if a != '--tally']
    fa, fb = frames(args[0]), frames(args[1])
    fn = frames(args[2]) if len(args) > 2 else None
    count = collections.Counter()
    keys = sorted(set(fa) & set(fb) & (set(fn) if fn else set(fa)))
    for k in keys:
        a, b = fa[k], fb[k]
        d = [i for i in range(len(a)) if a[i] != b[i] and not (fn and fn[k][i] != a[i])]
        rs = ranges(d)
        count.update(rs)
        if not tally:
            print(f'{k:#06x}: {len(d)} bytes', ' '.join(
                f'${x:05x}' + (f'-{y:05x}' if y > x else '') for x, y in rs))
    if tally:
        print(' '.join(f'${x:05x}' + (f'-{y:05x}' if y > x else '') + f':{n}'
                       for (x, y), n in sorted(count.items())))
    print(f'({len(keys)} frames)')


if __name__ == '__main__':
    main(sys.argv[1:])
