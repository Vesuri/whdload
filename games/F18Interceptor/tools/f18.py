"""F/A-18 Interceptor's game server: the shared built-ins plus

  key CODE [FIELDS]     press raw key CODE (hex), run FIELDS fields (5), release, run 5
  menu [N]              from the credits screen: any key, then N at SELECT (1, the rolling
                        demo, the default; 3, the manoeuvres' demo)
  hunks                 find every hunk of `F-18 Interceptor` in memory (exec's MemList,
                        then a relocation-free signature per hunk); writes
                        tmp/hunks-<INSTANCE>.json
  frames N [OFF:LEN...] stop at the main loop's swap call ($7efe) N times; per frame print
                        the VBL's field counter ($3a82c), the frame counter ($3a992) and the
                        words at each PatchSeg offset OFF (hex), LEN words (default 1)
  toframe N             run (in 10-field steps, then frame by frame) until the frame
                        counter ($3a992) is at least N-1 (hex) at the swap call; stays stopped
                        there
  dump ADDR LEN FILE    raw memory to FILE (repo-relative or absolute)
  snap FILE             the game's state hunks (2, 71, 72; SNAP_HUNKS) to FILE, end to end
  drawn FILE            the picture the frame drew (at the swap call: $3a76e's 4 planes)
  bdrawn OFF FILE       run to PatchSeg offset OFF (hex), then as drawn
  shown FIELDS          of FIELDS fields, those that showed a new picture (the enhanced
                        build counts copper list changes in the VBL); every 10 fields
                        the slave's cost_e and cost_b (lines), read at fixed
                        offsets from its counters (blend.s's variable order)
  swaps N DIR           stop at LoadView ($48f0c, every swap's publication, the enhanced
                        build's in-between frames too) N times; each time save the buffer
                        being published as DIR/NNN.png (the palette at $3a718) and print
                        the VBL's field counter, the frame counter and the buffer index
  blenddiff N           the bldiff build: at N in-between frames, the hunks that changed
                        between the frame's start and its restore

    python3 tools/f18.py serve          (INSTANCE=, SETUP=, WHD_ARGS=, ... as for make run)
    python3 tools/f18.py hunks
"""
import collections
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


def cmd_peekb(server, g, rest):
    """peekb OFF... : the byte at each PatchSeg offset (hex), as OFF=VALUE"""
    was = g.running
    g.stop()
    out = []
    for a in rest.split():
        off = int(a, 16)
        o = g.cmd(f'x/1bx {runtime(off):#x}')
        v = re.findall(r'0x([0-9a-f]{2})\b', o.split(':', 1)[1])[0]
        out.append(f'{off:x}={v}')
    if was:
        g.cont()
    return ' '.join(out)


def cmd_toframe(server, g, rest):
    n = int(rest.split()[0], 16)                          # hex, with or without 0x
    g.stop()
    last, still = None, 0
    for _ in range(3000):
        cur = read_word(g, 0x3a992)
        if cur >= n - 4:
            break
        still = still + 1 if cur == last else 0
        if still >= 100:                                  # 1000 fields without a frame
            return f'stuck: frame counter {cur:#x}\n'
        last = cur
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
    """menu [N]: past the credits, then N at the SELECT screen (1, the demo; 3, the
    manoeuvres' demo)"""
    n = int(rest.split()[0]) if rest.split() else 1
    cmd_key(server, g, '40 5')
    g.stop()
    g.cmd('monitor fields 150', timeout=300)
    cmd_key(server, g, f'{n:02x} 5')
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


def cmd_swaps(server, g, rest):
    from PIL import Image
    n, out = rest.split(None, 1)
    out = Path(os.path.abspath(out.strip()))
    out.mkdir(parents=True, exist_ok=True)
    was = g.running
    g.stop()
    table = peek(g, runtime(0x3a718))[0]                  # the palette the swap loads
    words = []
    for v in peek(g, table, 8):
        words += [v >> 16, v & 0xffff]
    pal = []
    for w in words:
        pal += [((w >> 8) & 15) * 17, ((w >> 4) & 15) * 17, (w & 15) * 17]
    g.cmd(f'break *{runtime(0x48f0c):#x}')
    lines = []
    try:
        for i in range(int(n)):
            o = g.cmd('continue', timeout=600)
            if 'Breakpoint' not in o:
                lines.append('no stop: ' + o[-200:])
                break
            field, frame, buf = read_word(g, 0x3a82c), read_word(g, 0x3a992), read_word(g, 0x3a724)
            planes = peek(g, runtime(0x3a736 if buf else 0x3a726), 4)
            data = [dump(g, a, 8000, str(out / 'plane.bin')) for a in planes]
            im = Image.new('P', (320, 200))
            im.putpalette(pal + [0] * (768 - len(pal)))
            px = bytearray(64000)
            for b in range(4):
                d = data[b]
                for y in range(200):
                    row = int.from_bytes(d[y * 40:y * 40 + 40], 'big')
                    for x in range(320):
                        if row >> (319 - x) & 1:
                            px[y * 320 + x] |= 1 << b
            im.putdata(px)
            im.save(out / f'{i:03d}.png')
            lines.append(f'{i:03d} field {field:04x} frame {frame:04x} buffer {buf}')
    finally:
        g.cmd('delete')
        if (out / 'plane.bin').exists():
            os.remove(out / 'plane.bin')
        if was:
            g.cont()
    return '\n'.join(lines) + '\n'


def cmd_blenddiff(server, g, rest):
    """blenddiff N: bytes of every hunk an in-between frame writes (enhanced BLDIFF build:
    hunk 62's last 8 bytes hold bl_frame and bl_restore), N frames, as PatchSeg ranges"""
    n = int(rest.split()[0])
    hunks = json.loads(hunks_json().read_text())['hunks']
    g.stop()
    h62 = runtime(0x32a38 + 456 - 32)
    start, end = peek(g, h62 + 16, 2)

    def image():
        return [dump(g, h['addr'], h['size'], str(ROOT / 'tmp/bd.part')) if h['size'] else b''
                for h in hunks]
    out = collections.Counter()
    try:
        for _ in range(n):
            g.cmd(f'break *{start:#x}')
            g.cmd('continue', timeout=600)
            g.cmd('delete')
            a = image()
            g.cmd(f'break *{end:#x}')
            g.cmd('continue', timeout=600)
            g.cmd('delete')
            b = image()
            o = 0
            for h, x, y in zip(hunks, a, b):
                i = 0
                while i < len(x):
                    if x[i] != y[i]:
                        j = i
                        while j < len(x) and x[j] != y[j]:
                            j += 1
                        out[(h['hunk'], o + i, o + j - 1)] += 1
                        i = j
                    else:
                        i += 1
                o += h['size']
    finally:
        g.cmd('delete')
        os.path.exists(ROOT / 'tmp/bd.part') and os.remove(ROOT / 'tmp/bd.part')
    return ''.join(f'hunk {h} ${a:05x}-{b:05x}: {c}\n' for (h, a, b), c in sorted(out.items()))


def cmd_shown(server, g, rest):
    """shown FIELDS: of FIELDS fields, those that showed a new picture (the enhanced build's
    VBL counters, found through hunk 62's last bytes), and the ticks (frame counter steps)
    with the fields per tick (4 flying, 7 in the demos)"""
    n = int(rest.split()[0])
    was = g.running
    g.stop()
    a = peek(g, runtime(0x32a38 + 456 - 32) + 24)[0]
    f0, s0, _, tag = peek(g, a, 4)
    if tag != 0x5348574e:
        return 'no counters (an enhanced build?)\n'
    k0 = read_word(g, 0x3a992)
    costs, bcosts = [], []                                # shown + 48 cost_b, + 52 cost_e
    for _ in range(max(1, n // 10)):
        g.cmd('monitor fields 10', timeout=600)
        cb, ce = peek(g, a + 48, 2)
        costs.append(ce)
        if cb:
            bcosts.append(cb)
    f1, s1 = peek(g, a, 2)
    k1 = read_word(g, 0x3a992)
    if was:
        g.cont()
    costs.sort()
    bcosts.sort()
    b = f', in-between {bcosts[len(bcosts) // 2]} median' if bcosts else ''
    return (f'{s1 - s0} of {f1 - f0} fields showed a new picture ({50 * (s1 - s0) / (f1 - f0):.1f} fps PAL);'
            f' exact frame drawing {costs[len(costs) // 2]} lines median, {costs[-1]} max{b};'
            f' {k1 - k0} ticks, {(f1 - f0) / max(1, k1 - k0):.2f} fields a tick\n')


def cmd_sect(server, g, rest):
    """sect FIELDS: the sect build's lines per section of the frame over FIELDS fields:
    per call and per field"""
    n = int(rest.split()[0])
    was = g.running
    g.stop()
    a = peek(g, runtime(0x32a38 + 456 - 32) + 24)[0]
    raw = b''.join(w.to_bytes(4, 'big') for w in peek(g, a, 64))
    if b'SECT' not in raw:
        return 'no section timers (the sect build?)\n'
    t = a + raw.index(b'SECT') + 4
    f0 = peek(g, a, 1)[0]
    acc0, cnt0 = peek(g, t, 12), peek(g, t + 48, 12)
    g.cmd(f'monitor fields {n}', timeout=6000)
    acc = [(x - y) & 0xffffffff for x, y in zip(peek(g, t, 12), acc0)]
    cnt = [(x - y) & 0xffffffff for x, y in zip(peek(g, t + 48, 12), cnt0)]
    f1 = peek(g, a, 1)[0]
    if was:
        g.cont()
    names = ('restore', 'in-between frame', 'save', 'background', 'polygon pass', 'panel',
             'exact frame', 'blitter waits', 'discs', 'shadow copy',
             'in-between panel', 'swap to hook')
    fields = max(1, f1 - f0)
    out = [f'{fields} fields']
    for i, name in enumerate(names):
        c = cnt[i]
        v = acc[i] if acc[i] < 1 << 31 else acc[i] - (1 << 32)
        out.append(f'  {name:18s} {c:5d} calls, {v / c if c else 0:7.1f} lines a call,'
                   f' {v / fields:6.1f} a field')
    return '\n'.join(out) + '\n'


SNAP_HUNKS = (2, 71, 72)


def cmd_bdrawn(server, g, rest):
    # bdrawn OFF FILE: run to the code at PatchSeg offset OFF, then as drawn
    off, target = rest.split(None, 1)
    g.stop()
    g.cmd(f'break *{runtime(int(off, 16)):#x}')
    try:
        o = g.cmd('continue', timeout=600)
    finally:
        g.cmd('delete')
    if 'Breakpoint' not in o:
        return 'no stop: ' + o[-200:] + '\n'
    return cmd_drawn(server, g, target)


def cmd_drawn(server, g, rest):
    # the picture the frame drew: at the swap call ($7efe) the 4 planes of $3a76e's list
    target = Path(os.path.abspath(rest.strip()))
    was = g.running
    g.stop()
    try:
        planes = peek(g, peek(g, runtime(0x3a76e))[0], 4)
        data = b''.join(dump(g, a, 8000, str(target) + '.part') for a in planes)
    finally:
        if was:
            g.cont()
    os.remove(str(target) + '.part')
    target.write_bytes(data)
    return f'{len(data)} bytes\n'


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


def cmd_ftrace(server, g, rest):
    """ftrace FIELDS: one line per field: S when it showed a new picture (the VBL's count),
    the last publication's field less the last step's (0 the exact frame, 1 and 2 the
    in-between frames), the in-between frame drawn (bl_k), the last in-between and exact
    frame costs in lines (cost_b, cost_e), and when the last in-between frame started and
    the hook ended, lines since the step's field (t_start, t_hook), the buffer to draw next
    ($3a724) and the palette fade's level, target and reload count ($3a958, $3a959,
    $3a95c). A step without in-between frames shows as a hook near line 250 and two fields
    without a picture"""
    n = int(rest.split()[0])
    was = g.running
    g.stop()
    a = peek(g, runtime(0x32a38 + 456 - 32) + 24)[0]   # shown; + 48 cost_b ... + 68 pub_field, tick_last
    out = []
    f0, s0 = peek(g, a, 2)
    fade = runtime(0x3a958)
    buf = runtime(0x3a724)
    for _ in range(n):
        g.cmd('monitor fields 1', timeout=600)
        f, sh = peek(g, a, 2)
        cb, ce, ts, th, k, pt = peek(g, a + 48, 6)
        fd, rl = peek(g, fade, 2)
        bf = peek(g, buf)[0] >> 16
        out.append(f'{f - f0:4d} {"S" if sh != s0 else "-"} pub {((pt >> 16) - (pt & 0xffff)) & 0xffff:5d}'
                   f' k {k} cost_b {cb:5d} cost_e {ce:5d} t_start {ts:5d} t_hook {th:5d}'
                   f' buf {bf} fade {fd >> 24} {(fd >> 16) & 0xff} {(rl >> 24) & 0xff}')
        s0 = sh
    if was:
        g.cont()
    return '\n'.join(out) + '\n'


server = game_server('f18', commands={'hunks': cmd_hunks, 'frames': cmd_frames, 'toframe': cmd_toframe, 'key': cmd_key, 'peekb': cmd_peekb, 'menu': cmd_menu,
                                      'dump': cmd_dump, 'snap': cmd_snap, 'drawn': cmd_drawn, 'bdrawn': cmd_bdrawn,
                                      'swaps': cmd_swaps, 'blenddiff': cmd_blenddiff,
                                      'shown': cmd_shown, 'sect': cmd_sect, 'ftrace': cmd_ftrace})

if __name__ == '__main__':
    server.main(sys.argv[1:])
