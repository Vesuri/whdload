"""F/A-18 Interceptor's game server: the shared built-ins plus

  key CODE [FIELDS]     press raw key CODE (hex), run FIELDS fields (5), release, run 5
  menu demo             from the credits screen: any key, then 1 (the rolling demo)
  hunks                 find every hunk of `F-18 Interceptor` in memory (exec's MemList,
                        then a relocation-free signature per hunk); writes
                        tmp/hunks-<INSTANCE>.json
  frames N [OFF:LEN...] stop at the main loop's swap call ($7efe) N times; per frame print
                        the VBL's field counter ($3a82c), the frame counter ($3a992) and the
                        words at each PatchSeg offset OFF (hex), LEN words (default 1)
  toframe N             run (in 10-field steps, then frame by frame) until the frame
                        counter ($3a992) is at least N-1 at the swap call; stays stopped
                        there
  dump ADDR LEN FILE    raw memory to FILE (repo-relative or absolute)
  snap FILE             the game's state hunks (2, 71, 72; SNAP_HUNKS) to FILE, end to end

    python3 tools/f18.py serve          (INSTANCE=, SETUP=, WHD_ARGS=, ... as for make run)
    python3 tools/f18.py hunks
"""
import json
import os
import re
import struct
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / 'tmp/game/FA18Interceptor/data/F-18 Interceptor'


def load_hunks(path=EXE):
    """[(size, data or None for BSS, set of reloc offsets)] in file order."""
    b = path.read_bytes()
    o = 0

    def L():
        nonlocal o
        v = struct.unpack_from('>I', b, o)[0]
        o += 4
        return v
    L(); L(); L(); first = L(); last = L()
    sizes = [(L() & 0x3fffffff) * 4 for _ in range(last - first + 1)]
    hunks = []
    while o < len(b):
        t = L() & 0x3fffffff
        if t in (0x3e9, 0x3ea):
            n = L() * 4
            hunks.append([sizes[len(hunks)], b[o:o + n], set()])
            o += n
        elif t == 0x3eb:
            L()
            hunks.append([sizes[len(hunks)], None, set()])
        elif t == 0x3ec:
            while (c := L()):
                L()
                for _ in range(c):
                    hunks[-1][2].add(L())
        elif t == 0x3f0:
            while (c := L()):
                o += c * 4 + 4
        elif t == 0x3f1:
            o += L() * 4
    return hunks


def peek(g, addr, n=1):
    out = g.cmd(f'x/{n}wx {addr:#x}')
    return [int(v, 16) for v in re.findall(r'0x[0-9a-f]{8}(?!:)', out.split(':', 1)[1])][:n] \
        if ':' in out else []


def dump(g, addr, length, target):
    target = Path(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    rel = os.path.relpath(target, ROOT)
    out = g.cmd(f'dump binary memory {rel} {addr:#x} {addr + length:#x}', timeout=300)
    if not target.exists():
        raise RuntimeError(f'dump failed: {out}')
    return target.read_bytes()


def regions(g):
    """[(lower, upper)] of exec's MemList."""
    execbase = peek(g, 4)[0]
    node = peek(g, execbase + 322)[0]          # MemList.lh_Head
    out = []
    while True:
        nxt = peek(g, node)[0]
        if nxt == 0:
            break
        lower, upper = peek(g, node + 20, 2)
        out.append((lower & ~0xfff, upper))
        node = nxt
    return out


def signature(data, relocs, length=24):
    """An offset and bytes of DATA with no relocated long inside, preferring varied bytes."""
    bad = set()
    for r in relocs:
        bad.update(range(r, r + 4))
    best = None
    for off in range(0, max(0, len(data) - length), 2):
        if any(i in bad for i in range(off, off + length)):
            continue
        chunk = data[off:off + length]
        score = len(set(chunk))
        if best is None or score > best[0]:
            best = (score, off)
            if score >= length - 2:
                break
    return None if best is None else (best[1], data[best[1]:best[1] + length])


def cmd_hunks(server, g, rest):
    was = g.running
    g.stop()
    try:
        regs = regions(g)
        mem = {}
        with tempfile.TemporaryDirectory(dir=ROOT / 'tmp') as d:
            for lo, hi in regs:
                mem[lo] = dump(g, lo, hi - lo, Path(d) / f'{lo:x}.bin')
    finally:
        if was:
            g.cont()
    found = []
    for i, (size, data, relocs) in enumerate(load_hunks()):
        addr = None
        if data and len(data) >= 32:
            sig = signature(data, relocs)
            if sig:
                off, chunk = sig
                hits = [lo + m.start() - off for lo, blob in mem.items()
                        for m in re.finditer(re.escape(chunk), blob)]
                # A hunk is preceded by its size long (AllocMem'd size + 8) and next pointer.
                hits = [h for h in hits if h % 4 == 0]
                if len(hits) == 1:
                    addr = hits[0]
        found.append({'hunk': i, 'size': size, 'addr': addr, 'bss': data is None})
    # BSS and unmatched hunks: the seglist links from the previous hunk (BPTR at addr-4).
    def long_at(a):
        for lo, blob in mem.items():
            if lo <= a < lo + len(blob) - 3:
                return struct.unpack_from('>I', blob, a - lo)[0]
    for i in range(len(found) - 1):
        if found[i]['addr'] is not None and found[i + 1]['addr'] is None:
            nxt = long_at(found[i]['addr'] - 4)
            if nxt:
                found[i + 1]['addr'] = nxt * 4 + 4
    hunks_json().write_text(json.dumps({'regions': regs, 'hunks': found}, indent=1))
    miss = [h['hunk'] for h in found if h['addr'] is None]
    chip = sum(h['size'] for h in found if h['addr'] is not None and h['addr'] < 0x200000)
    return (f'regions {[(hex(a), hex(b)) for a, b in regs]}\n'
            f'{len(found) - len(miss)} of {len(found)} hunks placed, missing {miss}; '
            f'{chip} bytes of hunks below $200000\n')


def hunks_json():
    return ROOT / f"tmp/hunks-{os.environ.get('INSTANCE') or 'default'}.json"


def runtime(off):
    """The runtime address of PatchSeg offset OFF in this instance's boot."""
    d = json.loads(hunks_json().read_text())
    o = 0
    for h in d['hunks']:
        if o <= off < o + h['size']:
            return h['addr'] + off - o
        o += h['size']
    raise ValueError(f'{off:#x} is not in a hunk')


def cmd_frames(server, g, rest):
    args = rest.split()
    n = int(args[0])
    reads = [(int(a.split(':')[0], 16), int(a.split(':')[1]) if ':' in a else 1)
             for a in args[1:]]
    reads = [(0x3a82c, 1), (0x3a992, 1)] + reads
    was = g.running
    g.stop()
    g.cmd(f'break *{runtime(0x7efe):#x}')
    lines = []
    try:
        for _ in range(n):
            out = g.cmd('continue', timeout=600)
            if 'Breakpoint' not in out:
                lines.append('no stop: ' + out[-200:])
                break
            row = []
            for off, length in reads:
                a = runtime(off)
                o = g.cmd(f'x/{length}hx {a:#x}')
                row.append(' '.join(v[2:] for v in re.findall(r'0x[0-9a-f]{4}\b', o.split(':', 1)[1])))
            lines.append(' | '.join(row))
    finally:
        g.cmd('delete')
        if was:
            g.cont()
    return '\n'.join(lines) + '\n'


def read_word(g, off):
    o = g.cmd(f'x/1hx {runtime(off):#x}')
    return int(re.findall(r'0x([0-9a-f]{4})\b', o.split(':', 1)[1])[0], 16)


def cmd_toframe(server, g, rest):
    n = int(rest.split()[0], 0)
    g.stop()
    for _ in range(3000):
        if read_word(g, 0x3a992) >= n - 4:
            break
        g.cmd('monitor fields 10', timeout=300)
    # always end on the breakpoint: the 10-field steps stop anywhere in a frame
    g.cmd(f'break *{runtime(0x7efe):#x}')
    try:
        for _ in range(50):
            g.cmd('continue', timeout=600)
            if read_word(g, 0x3a992) >= n - 1:
                break
    finally:
        g.cmd('delete')
    return f'frame counter {read_word(g, 0x3a992):#x}\n'


def cmd_key(server, g, rest):
    args = rest.split()
    code, fields = args[0], int(args[1]) if len(args) > 1 else 5
    was = g.running
    g.stop()
    g.cmd(f'monitor key {code} 1')
    g.cmd(f'monitor fields {fields}', timeout=120)
    g.cmd(f'monitor key {code} 0')
    g.cmd('monitor fields 5', timeout=120)
    if was:
        g.cont()
    return 'ok'


def cmd_menu(server, g, rest):
    cmd_key(server, g, '40 5')
    g.stop()
    g.cmd('monitor fields 150', timeout=300)
    cmd_key(server, g, '01 5')
    return 'ok'


def cmd_dump(server, g, rest):
    addr, length, target = rest.split(None, 2)
    was = g.running
    g.stop()
    try:
        data = dump(g, int(addr, 0), int(length, 0), os.path.abspath(target))
    finally:
        if was:
            g.cont()
    return f'{len(data)} bytes\n'


SNAP_HUNKS = (2, 71, 72)


def cmd_snap(server, g, rest):
    target = Path(os.path.abspath(rest.strip()))
    hunks = json.loads(hunks_json().read_text())['hunks']
    was = g.running
    g.stop()
    try:
        parts = []
        for i in SNAP_HUNKS:
            h = hunks[i]
            parts.append(dump(g, h['addr'], h['size'], str(target) + '.part'))
    finally:
        if was:
            g.cont()
    os.remove(str(target) + '.part')
    target.write_bytes(b''.join(parts))
    return f'{sum(map(len, parts))} bytes\n'


server = game_server('f18', commands={'hunks': cmd_hunks, 'frames': cmd_frames, 'toframe': cmd_toframe, 'key': cmd_key, 'menu': cmd_menu,
                                      'dump': cmd_dump, 'snap': cmd_snap})

if __name__ == '__main__':
    server.main(sys.argv[1:])
