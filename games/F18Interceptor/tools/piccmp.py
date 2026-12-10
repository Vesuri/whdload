"""Compare the drawn pictures of two demo_states.sh runs (PIC=1) by frame counter.

    python3 tools/piccmp.py tmp/states/A tmp/states/B [--png DIR]

Pairs X.pic files whose X.bin snapshots have the same frame counter ($3a992) and counts
the pixels that differ in the 3D view (rows 0-144) and in the panel (145-199). With --png,
writes each differing pair and a difference mask to DIR.
"""
import sys
from pathlib import Path

H71 = 0x3a6e8


def frame_of(binfile, base):
    b = binfile.read_bytes()
    o = base + 0x3a992 - H71
    return int.from_bytes(b[o:o + 2], 'big')


def pixels(data):
    # 4 planes of 8000 bytes -> 64000 colour indices
    out = bytearray(64000)
    for p in range(4):
        plane = data[p * 8000:(p + 1) * 8000]
        bit = 1 << p
        for i, byte in enumerate(plane):
            if byte:
                for k in range(8):
                    if byte & (0x80 >> k):
                        out[i * 8 + k] |= bit
    return out


def main():
    a, b = Path(sys.argv[1]), Path(sys.argv[2])
    png = Path(sys.argv[sys.argv.index('--png') + 1]) if '--png' in sys.argv else None
    # hunk 2's size: the snapshot is hunks 2, 71, 72 end to end; hunk 71 starts after hunk 2
    sys.path.insert(0, str(Path(__file__).parent))
    import json
    inst = None
    hj = sorted(Path('tmp').glob('hunks-*.json'), key=lambda p: p.stat().st_mtime)[-1]
    base = json.loads(hj.read_text())['hunks'][2]['size']
    fa = {frame_of(p, base): p for p in a.glob('*.bin')}
    fb = {frame_of(p, base): p for p in b.glob('*.bin')}
    same = total = 0
    for fr in sorted(set(fa) & set(fb)):
        pa, pb = fa[fr].with_suffix('.pic'), fb[fr].with_suffix('.pic')
        if not (pa.exists() and pb.exists()):
            continue
        da, db = pa.read_bytes(), pb.read_bytes()
        total += 1
        if da == db:
            same += 1
            continue
        xa, xb = pixels(da), pixels(db)
        view = sum(1 for i in range(145 * 320) if xa[i] != xb[i])
        panel = sum(1 for i in range(145 * 320, 64000) if xa[i] != xb[i])
        print(f'frame {fr:#x}: view {view} pixels, panel {panel}')
        if png:
            from PIL import Image
            png.mkdir(parents=True, exist_ok=True)
            for tag, x in (('a', xa), ('b', xb)):
                im = Image.frombytes('L', (320, 200), bytes(v * 17 for v in x))
                im.save(png / f'{fr:04x}{tag}.png')
            m = Image.frombytes('L', (320, 200), bytes(255 if xa[i] != xb[i] else 0 for i in range(64000)))
            m.save(png / f'{fr:04x}d.png')
    print(f'{same} of {total} pictures identical')


main()
