"""The executable laid out as resload_PatchSeg sees it, relocated, for static analysis.

  python3 tools/image.py build              tmp/image.bin: every hunk at BASE + its PatchSeg
                                            offset (declared sizes end to end), relocated
  python3 tools/image.py where ADDR...      PatchSeg offset or image address -> hunk + offset
  python3 tools/image.py dis START END      objdump of the image, by PatchSeg offset (hex)
  python3 tools/image.py rt2off ADDR...     runtime address -> PatchSeg offset, through
                                            tmp/hunks-<INSTANCE>.json (tools/f18.py hunks)

Offsets are what pl_main uses and what docs/ quote as `$xxxxx` (PatchSeg offset).
"""
import bisect
import json
import struct
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from f18 import load_hunks, ROOT  # noqa: E402

sys.path.insert(0, os.environ.get('AMIGA_PYLIB') or os.path.expanduser('~/.local/share/amiga/pylib'))
from amigaxdev.env import tool  # noqa: E402

BASE = 0x400000
IMAGE = ROOT / 'tmp/image.bin'


def layout():
    hunks = load_hunks()
    offs, o = [], 0
    for size, _, _ in hunks:
        offs.append(o)
        o += size
    return hunks, offs, o


def build():
    hunks, offs, total = layout()
    img = bytearray(total)
    for (size, data, _), off in zip(hunks, offs):
        if data:
            img[off:off + len(data)] = data
    # Relocate: reloc32 entries point at longs holding an offset into the target hunk.
    raw = (ROOT / 'tmp/game/FA18Interceptor/data/F-18 Interceptor').read_bytes()
    o = 0

    def L():
        nonlocal o
        v = struct.unpack_from('>I', raw, o)[0]
        o += 4
        return v
    L(); L(); L(); first = L(); last = L()
    for _ in range(last - first + 1):
        L()
    h = -1
    while o < len(raw):
        t = L() & 0x3fffffff
        if t in (0x3e9, 0x3ea):
            h += 1
            o += L() * 4
        elif t == 0x3eb:
            h += 1
            L()
        elif t == 0x3ec:
            while (c := L()):
                target = L()
                for _ in range(c):
                    at = offs[h] + L()
                    v = struct.unpack_from('>I', img, at)[0]
                    struct.pack_into('>I', img, at, (v + BASE + offs[target]) & 0xffffffff)
        elif t == 0x3f0:
            while (c := L()):
                o += c * 4 + 4
        elif t == 0x3f1:
            o += L() * 4
    IMAGE.write_bytes(bytes(img))
    return total


def where(off):
    hunks, offs, total = layout()
    i = bisect.bisect_right(offs, off) - 1
    return i, off - offs[i]


def rt2off(addr):
    from f18 import hunks_json
    d = json.loads(hunks_json().read_text())
    _, offs, _ = layout()
    for h in d['hunks']:
        if h['addr'] is not None and h['addr'] <= addr < h['addr'] + h['size']:
            return offs[h['hunk']] + addr - h['addr']
    return None


def dis_lines(start, end, cpu='68020'):
    """(PatchSeg offset, instruction text) of objdump's sweep over [start, end)."""
    if not IMAGE.exists():
        build()
    out = subprocess.run([tool('objdump'), '-D', '-b', 'binary', '-m', f'm68k:{cpu}',
                          f'--adjust-vma={BASE:#x}', f'--start-address={BASE + start:#x}',
                          f'--stop-address={BASE + end:#x}', str(IMAGE)],
                         capture_output=True, text=True, check=True).stdout
    for line in out.split('\n'):
        if ':\t' in line and line.strip()[:1] in tuple('0123456789abcdef'):
            a, rest = line.split(':', 1)
            parts = rest.split('\t')
            if len(parts) > 2:
                yield int(a, 16) - BASE, ' '.join(parts[2:]).strip()


def dis(start, end, cpu='68020'):
    if not IMAGE.exists():
        build()
    out = subprocess.run([tool('objdump'), '-D', '-b', 'binary', '-m', f'm68k:{cpu}',
                          f'--adjust-vma={BASE:#x}', f'--start-address={BASE + start:#x}',
                          f'--stop-address={BASE + end:#x}', str(IMAGE)],
                         capture_output=True, text=True, check=True).stdout
    for line in out.split('\n'):
        if ':\t' in line and line.strip()[:1] in tuple('0123456789abcdef'):
            a, rest = line.split(':', 1)
            off = int(a, 16) - BASE
            h, ho = where(off)
            parts = rest.split('\t')
            print(f'{off:05x} {h:3}+{ho:04x}  {parts[1]:<22} {" ".join(parts[2:])}')


def main(argv):
    cmd, args = argv[0], argv[1:]
    if cmd == 'build':
        print(f'{IMAGE}: {build():#x} bytes at {BASE:#x}')
    elif cmd == 'where':
        for a in args:
            v = int(a, 16)
            if v >= BASE:
                v -= BASE
            h, ho = where(v)
            print(f'${v:05x} = hunk {h} + ${ho:04x}')
    elif cmd == 'rt2off':
        for a in args:
            off = rt2off(int(a, 16))
            print(a, 'not in a hunk' if off is None else
                  f'${off:05x} = hunk {where(off)[0]} + ${where(off)[1]:04x}')
    elif cmd == 'dis':
        dis(int(args[0], 16), int(args[1], 16), *args[2:])
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
