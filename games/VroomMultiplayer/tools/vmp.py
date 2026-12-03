#!/usr/bin/env python3
"""Vroom Multiplayer's gdb-stub server: the shared commands (docs/running.md) plus

  do <action> ...            fields, mouse, buttons, reads, waits and screenshots, CPU stopped
  race [menu] [nostart] [stay] from the boot through the title to the menu's START and a race
  hook                       what the VBL calls through $B028 (the title $ADAC, a race $AE64)
  bench [<frames>]           fps over the first frames from the next green light
  statelog <n> <file> [tick] the race state at every frame end (or pass) from the next green light
  frames <n> <file>          a hash of each drawn frame's lines, at the swap, from the next green light
  shown <n>                  frames whose shown screen changed between the swap and the VBL taking the next
  span <n> <from> <to>       the emulated time from one address to the next, n times, from the next green light

A port of games/Vroom's tools/vroom.py at the Multiplayer's (v1) addresses
(tools/addrmap.py). Each command's docstring has the details.

    python3 tools/vmp.py serve       (SETUP=, WARP=1 WINDOW=none, INSTANCE=, ... as make run)
    python3 tools/vmp.py race
"""
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402
from amigaxdev.gdbserve import profile  # noqa: E402

FIELDS = 0x98DE           # the VBL's field counter (long; Vroom's $A884)
VBL_HOOK = 0xB028         # the VBL's jsr vector (Vroom's $A56C)
TITLE_VBL, RACE_VBL = 0xADAC, 0xAE64   # what it calls in the title and in a race
TITLE_WAIT = (0x145E2, 0x14602)   # the title's idle loop, where it takes the click
UNREADABLE = 0xFFFFFFFF   # what the gdb stub reads during the slave's disk loads
CLOCK = 0xEA54            # the race clock (Vroom's $8500): +2 a field from the green light
LIGHTS = 0xE53E           # the start lights' state (word): negative once they are out
FRAME_FIELD = 0xEB36      # the field of the last swap (Vroom's $E258)
FRAME_END = 0xD37C        # the swap stores the field in $EB36 (Vroom's $D510)
TICK_END = 0xD38C         # after the swap: every pass, drawn or not
POS = 0xE588              # the first car's distance (Vroom's $DC50; player 1 in a race)
ENH_VARS = 0x1C0          # src/enhanced.i: due, ticks, frames drawn, fields dropped
# The race state: the globals, the 16 cars of 64 bytes at $E586 and the car order (Vroom's
# $DBC0-$E073 at $E504-$E9AB), the four players' blocks ($1254C, $106 bytes each), the
# ARCADE score $8B94, and the drawing state an undrawn pass keeps: the ground's top lines
# $12132/$12136 and the horizon's scroll per view ($15120).
STATE = ((0xE504, 0xE9AC), (0x1254C, 0x12964), (0x8B94, 0x8B98), (0x12130, 0x12138),
         (0x15120, 0x15140))
PENDING = 0x972E          # the buffer handed to the VBL; -1 once the VBL has taken it
SWAPPED = 0xD37C          # after `move.l $8F00,$972E`: the frame is handed to the VBL
VBL_TAKEN = 0xAEC4        # the race VBL ($AE64) has taken it: `move.l #-1,$972E`
SCREENS = 0x8EF8          # the two screens' addresses (longs)
SCREEN_BYTES = 32000      # 4 planes of 8000 bytes
BUTTONS = {'L': 'JOY1_FIRE_BUTTON', 'R': 'JOY1_2ND_BUTTON'}   # the port-0 mouse buttons


# With fast memory, Enhanced framerate runs the race block from a copy at an offset that
# src/enhanced.i keeps at $1D6 (docs/internals.md, "Fast memory"): the reads and
# breakpoints below take a block address there.
BLOCK = (0xB254, 0x1CBB0)
ENH_BLOCK = 0x1D6
ENH_BOTTOM = 0xA940       # src/enhanced.i: the copy's lowest address (the trampolines)
_block = {'off': 0, 'read': 0.0}


def block_off(g):
    """The race block's offset (0: in chip memory). A valid one puts the copy's bottom
    (ENH_BOTTOM) at the start of a fast ExpMem, a multiple of $1000, above chip memory; once
    found it is kept (it is set before the program starts). On a 68000 nothing writes $1D6."""
    if _block['off'] or time.time() - _block['read'] < 2:
        return _block['off']
    out = g.cmd(f'x/1xw {ENH_BLOCK:#x}')
    _block['read'] = time.time()
    try:
        v = int(out.rsplit(':', 1)[1].split()[0], 16)
    except (IndexError, ValueError):
        return 0
    if (v + ENH_BOTTOM) % 0x1000 == 0 and 0x200000 <= v < 0xFF000000:
        _block['off'] = v
    return _block['off']


def A(g, addr):
    """Where the program's address addr is now: in the race block's copy, or itself."""
    return addr + block_off(g) if BLOCK[0] <= addr < BLOCK[1] else addr


def unmoved_words(g, data):
    """data with each long at any even offset that points into the race block's copy as
    the program's own address (the race state keeps pointers at word boundaries)."""
    off = block_off(g)
    if not off:
        return data
    out, i = bytearray(data), 0
    while i + 4 <= len(out):
        v = int.from_bytes(out[i:i + 4], 'big')
        if BLOCK[0] + off <= v < BLOCK[1] + off:
            out[i:i + 4] = (v - off).to_bytes(4, 'big')
            i += 4
        else:
            i += 2
    return bytes(out)


def longs(g, addr, n):
    out = g.cmd(f'x/{n}xw {A(g, addr):#x}')
    vals = []
    for line in out.splitlines():
        if ':' in line:
            try:
                vals += [int(v, 16) for v in line.split(':', 1)[1].split()]
            except ValueError:
                break
    return (vals + [UNREADABLE] * n)[:n]


def pc(g):
    g.cmd('maintenance flush register-cache')
    return int(g.cmd('info registers pc').split()[1], 16)


def shot(server, g, path):
    out, trace = profile(g, 1, os.path.join(server.run_dir, 'shot.bin'))
    Path(path).write_bytes(trace.fields[-1].shot)


def vbl_hook(g):
    """What the VBL calls through $B028. On a 68020 or higher src/smc.i has made $B026 a
    `jsr smc_VblA`, which is `jmp ([_smc_vecA,pc])`: the hook is then the slave's variable."""
    v, = longs(g, VBL_HOOK, 1)
    if v < 0x80000 or v == UNREADABLE:
        return v
    op, = longs(g, v, 1)                  # 4EFB, then the extension word
    if op >> 16 != 0x4EFB:
        return v
    ext = op & 0xFFFF
    if (ext >> 4) & 3 == 3:
        bd, = longs(g, v + 4, 1)
    else:
        bd = longs(g, v + 4, 1)[0] >> 16
        bd -= 0x10000 if bd & 0x8000 else 0
    return longs(g, (v + 2 + bd) & 0xFFFFFFFF, 1)[0]


def hook(server, g, rest):
    g.stop()
    try:
        return f'{vbl_hook(g):#x} field {longs(g, FIELDS, 1)[0]:#x}'
    finally:
        g.cont()


def do(server, g, rest):
    """do <action> ...: run actions with the CPU stopped, then let it run again. Actions:
    f<N> run N fields; L1/L0, R1/R0 press/release the left/right mouse button; m<dx>,<dy>
    move the mouse; x<addr>[,<n>] read n longs (hex); u<addr>=<hex>,<max> (or !=) run fields
    until the long at addr compares so, at most max; h=<hex>,<max> run fields until the VBL
    hook is hex; b<addr> run to a breakpoint; r<reg>[,<reg>...] registers; pc;
    shot=<png> screenshot of the next field; d<addr>,<len>=<file> dump memory. A last
    `stay` leaves the CPU stopped."""
    g.stop()
    lines, actions = [], rest.split()
    stay = actions[-1:] == ['stay']
    try:
        for a in actions[:len(actions) - stay]:
            if a[0] == 'f':
                g.cmd(f'monitor fields {int(a[1:])}', timeout=600)
            elif a[0] in BUTTONS and a[1:] in ('0', '1'):
                g.cmd(f'monitor input {BUTTONS[a[0]]} {a[1]}')
            elif a[0] == 'm':
                dx, dy = a[1:].split(',')
                g.cmd(f'monitor mouse {int(dx)} {int(dy)}')
            elif a[0] == 'x':
                addr, _, n = a[1:].partition(',')
                vals = longs(g, int(addr, 16), int(n or 1))
                lines.append(f'{addr} ' + ' '.join(f'{v:08x}' for v in vals))
            elif a[0] in 'uh' and (a[0] == 'u' or a[1] == '='):
                if a[0] == 'h':
                    val, _, most = a[2:].partition(',')
                    val, get, test = int(val, 16), (lambda: vbl_hook(g)), None
                    test = val.__eq__
                else:
                    cond, _, most = a[1:].partition(',')
                    op = '!=' if '!=' in cond else '='
                    addr, val = (int(v, 16) for v in cond.split(op))
                    get = (lambda addr=addr: longs(g, addr, 1)[0])
                    test = val.__ne__ if op == '!=' else val.__eq__
                waited = 0
                while not test(get()):
                    if waited >= int(most):
                        raise TimeoutError(f'{a}: not after {waited} fields')
                    g.cmd('monitor fields 5')
                    waited += 5
                lines.append(f'{a} after {waited} fields')
            elif a[0] == 'b':
                g.cmd(f'break *{A(g, int(a[1:], 16)):#x}')
                try:
                    g.cmd('continue', timeout=600)
                finally:
                    g.cmd('delete')
            elif a[0] == 'r':
                g.cmd('maintenance flush register-cache')
                out = g.cmd(f'info registers {" ".join(a[1:].split(","))}')
                lines.append(' '.join(f'{w[0]}={int(w[1], 16):08x}' for w in
                                      (l.split() for l in out.splitlines()) if len(w) > 1))
            elif a == 'pc':
                lines.append(f'{pc(g):#x}')
            elif a[0] == 'd' and '=' in a:
                where, _, path = a[1:].partition('=')
                lo, n = (int(v, 16) for v in where.split(','))
                g.cmd(f'dump binary memory {os.path.abspath(path)} {lo:#x} {lo + n:#x}',
                      timeout=600)
            elif a.startswith('shot='):
                shot(server, g, os.path.abspath(a[5:]))
            else:
                raise ValueError(f'unknown action {a}')
    except Exception as e:      # keep what was read before the failing action
        lines.append(f'ERROR {type(e).__name__}: {e}'.splitlines()[0])
    finally:
        if not stay:
            g.cont()
    return '\n'.join(lines) or 'ok'


def fields_until(g, test, most, step=5):
    for waited in range(0, most + 1, step):
        if test():
            return waited
        g.cmd(f'monitor fields {step}')
    return None


def green_light(g, most=20000):
    """Run fields one at a time until the race clock leaves 0 after the start lights (their
    state $E53E negative: the race clock can tick at a race's setup, before the lights); stops
    at the first field with it running. False after `most` fields without one. A field may
    stop inside a frame between ticks, which holds the tick before's state (the lights not yet
    out): the lights are read again over the next fields, the race clock still small."""
    prev = longs(g, CLOCK, 1)[0]
    for _ in range(most):
        g.cmd('monitor fields 1')
        c = longs(g, CLOCK, 1)[0]
        if prev == 0 and 0 < c <= 4:
            for _ in range(4):
                if longs(g, LIGHTS, 1)[0] >> 16 & 0x8000:
                    return True
                g.cmd('monitor fields 1')
        prev = c
    return False


def bench(server, g, rest):
    """bench [<frames>] [now]: the fields a race takes for its first <frames> frames (default
    300) from the green light (with `now`, from here), one field at a time (read-only). In the first demo race, left alone
    after the boot, that is the same simulation on every machine, so the fps compare between
    machines and builds. Also the distance driven at the last frame's end (a breakpoint at
    $D37C) and the fields-per-frame histogram; with Enhanced framerate the ticks (race loop
    passes), the passes left undrawn and the fields dropped."""
    args = rest.split()
    n = int(args[0]) if args and args[0].isdigit() else 300
    g.stop()
    try:
        if 'now' not in args and not green_light(g):
            return 'no race start within 20000 fields'
        last, p0 = longs(g, FRAME_FIELD, 1)[0], longs(g, POS, 1)[0]
        e0 = longs(g, ENH_VARS, 4)
        frames, fields, since, gaps = 0, 0, 0, {}
        while frames < n - 1:
            g.cmd('monitor fields 1')
            fields += 1
            since += 1
            b = longs(g, FRAME_FIELD, 1)[0]
            if b != last:
                frames, last = frames + 1, b
                gaps[since] = gaps.get(since, 0) + 1
                since = 0
            if fields > 50 * n:
                return f'only {frames} frames in {fields} fields'
        at = longs(g, FIELDS, 1)[0]
        g.cmd(f'break *{A(g, FRAME_END):#x}')
        try:
            g.cmd('continue', timeout=600)
        finally:
            g.cmd('delete')
        p, now = longs(g, POS, 1)[0], longs(g, FIELDS, 1)[0]
        gaps[since + now - at] = gaps.get(since + now - at, 0) + 1
        fields += now - at
        e1 = longs(g, ENH_VARS, 4)
    finally:
        g.cont()
    enh = ''
    if e1[1] != e0[1] and UNREADABLE not in e0 + e1:
        ticks, drawn = e1[1] - e0[1], e1[2] - e0[2]
        enh = (f' ticks {ticks} ' + (f'undrawn {ticks - drawn}' if drawn <= ticks else
                                     f'frames/tick {drawn / ticks:.2f}') +
               f' dropped {e1[3] - e0[3]}')
    return (f'bench {n} frames {fields} fields fps {50.0 * n / fields:.2f} distance {p - p0} '
            f'fields/frame {dict(sorted(gaps.items()))}{enh}')


def state_log(server, g, rest):
    """statelog <n> <file> [tick]: from the next green light, stop at every frame end ($D37C),
    or with `tick` at every race loop pass ($D38C, after the swap or the pass that left it
    out), for <n> stops, and write one line per stop: number, field counter, race clock, then
    the long words of STATE in hex. With Enhanced framerate a `tick` stop is logged only when
    the ticks (ENH_VARS+4) have moved on: frames between ticks pass $D38C as well. tools/statecmp.py compares two logs (Vroom's)."""
    args = rest.split()
    n, path = int(args[0]), args[1]
    at = TICK_END if args[2:3] == ['tick'] else FRAME_END
    g.stop()
    rows = []
    try:
        if not green_light(g):
            return 'no race start within 20000 fields'
        g.cmd(f'break *{A(g, at):#x}')
        enh = at == TICK_END and longs(g, ENH_VARS + 16, 1)[0] >> 16 == 3
        ticks = longs(g, ENH_VARS + 4, 1)[0]
        frame = 0
        while frame < n:
            out = g.cmd('continue', timeout=120)
            if 'Breakpoint' not in out:
                return f'no stop after {frame}: {out.strip().splitlines()[-1]}'
            if enh:                         # a frame between ticks passes $D38C too,
                t = longs(g, ENH_VARS + 4, 1)[0]    # with the tick before's state
                if t == ticks:
                    continue
                ticks = t
            f, c = longs(g, FIELDS, 1)[0], longs(g, CLOCK, 1)[0]
            block = ''.join(unmoved_words(g, b''.join(v.to_bytes(4, 'big') for v in
                                                       longs(g, lo, (hi - lo) // 4))).hex()
                            for lo, hi in STATE)
            rows.append(f'{frame} {f} {c} {block}')
            frame += 1
    finally:
        g.cmd('delete')
        g.cont()
        ranges = ' '.join(f'${lo:X}-${hi - 1:X}' for lo, hi in STATE)
        Path(path).write_text(f'# frame field clock state {ranges} (at ${at:X})\n'
                              + '\n'.join(rows) + '\n')
    return f'{len(rows)} stops, fields {rows[0].split()[1]}..{rows[-1].split()[1]}' if rows else 'none'


def screen_diff(a, b):
    """Where two screen reads differ: plane, first and last line."""
    rows = sorted({(i * 4 // 8000, i * 4 % 8000 // 40) for i in range(len(a)) if a[i] != b[i]})
    planes = sorted({p for p, _ in rows})
    return f'planes {planes} lines {min(r for _, r in rows)}-{max(r for _, r in rows)}'


def frames(server, g, rest):
    """frames <n> <file>: from the next green light, at each swap ($D37C) for <n> frames, one
    line: the frame number, the tick (Enhanced framerate's pass count, else 0), then a short
    hash of each of the 800 plane lines of the frame just handed to the VBL. Two builds that
    draw the same ticks compare line for line (games/Vroom's tools/framecmp.py)."""
    import hashlib
    n, path = int(rest.split()[0]), rest.split()[1]
    g.stop()
    rows = []
    try:
        if not green_light(g):
            return 'no race start within 20000 fields'
        g.cmd(f'break *{A(g, SWAPPED):#x}')
        for i in range(n):
            out = g.cmd('continue', timeout=120)
            if 'Breakpoint' not in out:
                return f'no swap after {i}'
            tick = longs(g, ENH_VARS + 4, 1)[0]
            words = longs(g, longs(g, PENDING, 1)[0], SCREEN_BYTES // 4)
            raw = b''.join(w.to_bytes(4, 'big') for w in words)
            lines = [hashlib.sha1(raw[k:k + 40]).hexdigest()[:6] for k in range(0, SCREEN_BYTES, 40)]
            rows.append(f'{i} {0 if tick == 0xCCCCCCCC else tick} ' + ' '.join(lines))
    finally:
        g.cmd('delete')
        g.cont()
        Path(path).write_text('\n'.join(rows) + '\n')
    return f'{len(rows)} frames'


def shown(server, g, rest):
    """shown <n>: from the next green light, for <n> frames: at each swap ($D37C) read the
    screen still on display (the one not handed to the VBL), and again when the VBL takes the
    new one ($AEC4). A difference means the game drew into the screen on display (flicker)."""
    n = int(rest.split()[0]) if rest.split() else 40
    g.stop()
    changed, bad = 0, []
    try:
        if not green_light(g):
            return 'no race start within 20000 fields'
        for i in range(n):
            g.cmd(f'break *{A(g, SWAPPED):#x}')
            out = g.cmd('continue', timeout=120)
            g.cmd('delete')
            if 'Breakpoint' not in out:
                return f'no swap after {i}'
            new = longs(g, PENDING, 1)[0]
            a, b = longs(g, SCREENS, 2)
            old = b if new == a else a
            before = longs(g, old, SCREEN_BYTES // 4)
            g.cmd(f'break *{A(g, VBL_TAKEN):#x}')
            out = g.cmd('continue', timeout=120)
            g.cmd('delete')
            if 'Breakpoint' not in out:
                return f'no VBL after {i}'
            after = longs(g, old, SCREEN_BYTES // 4)
            if after != before:
                changed += 1
                bad.append(f'{i}: {screen_diff(before, after)}')
    finally:
        g.cmd('delete')
        g.cont()
    return f'{n} frames, {changed} with the shown screen changed' + ''.join(f'\n  {b}' for b in bad[:20])


def beam(g):
    """The beam's position in raster lines since the VBL counter's field 0 (PAL: 313 a field,
    the long frames' extra line left out)."""
    v = longs(g, 0xDFF004, 1)[0]
    return longs(g, FIELDS, 1)[0] * 313 + (((v >> 16) & 1) << 8 | (v >> 8) & 0xFF)


def span(server, g, rest):
    """span <n> <from> <to>: from the next green light, n times: run to <from>, then to <to>
    (hex addresses), and measure the emulated time between them in raster lines (breakpoints
    stop the emulation, so the measure is exact). For the work of a race loop pass, $B992 (after
    Enhanced framerate's wait for the tick) to $D348 (the frame's end). Reports the mean, the
    minimum and maximum, in fields."""
    a = rest.split()
    n, lo, hi = int(a[0]), int(a[1], 16), int(a[2], 16)
    g.stop()
    spans = []
    try:
        if not green_light(g):
            return 'no race start within 20000 fields'
        for _ in range(n):
            for addr in (lo, hi):
                g.cmd(f'break *{A(g, addr):#x}')
                out = g.cmd('continue', timeout=120)
                g.cmd('delete')
                if 'Breakpoint' not in out:
                    return f'no stop at {addr:#x} after {len(spans)}'
                if addr == lo:
                    t0 = beam(g)
            spans.append(beam(g) - t0)
    finally:
        g.cmd('delete')
        g.cont()
    f = [x / 313 for x in spans]
    return f'{n} spans: mean {sum(f) / n:.3f} fields, min {min(f):.3f}, max {max(f):.3f}'


def start(g, log):
    """In the menu: the left button held on START until a race's VBL hook runs."""
    g.cmd('monitor input JOY1_FIRE_BUTTON 1')
    held = fields_until(g, lambda: vbl_hook(g) == RACE_VBL, 3000, 10)
    g.cmd('monitor input JOY1_FIRE_BUTTON 0')
    if held is None:
        raise TimeoutError('START did not start a race')
    log.append(f'race after {held} fields held, field {longs(g, FIELDS, 1)[0]:#x}')
    return '\n'.join(log)


def to_race(server, g, rest):
    """race [menu] [stay]: from the boot, through the title (right button in its idle loop, again
    until the title no longer idles there: the menu shares its VBL hook) to the menu, then the
    left button held until a race's VBL hook runs: the menu's first highlight, START, with its
    settings as they are. Run it in a fresh boot, or with `menu` in the menu (after a race's
    scores and the right button). With `nostart` it stops in the menu; with `stay` the CPU
    stays stopped."""
    stay = rest.split()[-1:] == ['stay']
    g.stop()
    log = []
    idle = lambda: A(g, TITLE_WAIT[0]) <= pc(g) < A(g, TITLE_WAIT[1])
    try:
        if 'menu' in rest.split():        # already in the menu (after a race's scores)
            return start(g, log)
        w = fields_until(g, lambda: vbl_hook(g) == TITLE_VBL, 8000)
        if w is None:
            raise TimeoutError('no title')
        log.append(f'title after {w}')
        if fields_until(g, idle, 4000, 10) is None:
            raise TimeoutError('the title does not wait for a click')
        for click in range(40):
            g.cmd('monitor input JOY1_2ND_BUTTON 1')
            g.cmd('monitor fields 20')
            g.cmd('monitor input JOY1_2ND_BUTTON 0')
            if fields_until(g, idle, 200, 10) is None:
                break
        else:
            raise TimeoutError('no menu after 40 clicks')
        log.append(f'menu after {click + 1} clicks, field {longs(g, FIELDS, 1)[0]:#x}')
        g.cmd('monitor fields 400')         # the menu's wipe and load
        if 'nostart' not in rest.split():
            start(g, log)
    finally:
        if not stay:
            g.cont()
    return '\n'.join(log)


def reg(g, r):
    return int(g.cmd(f'info registers {r}').split()[1], 16)


def loads(server, g, rest):
    """loads <n> [<fields>]: the next <n> unpacks (the loader's $1F0E4, $1EEB0 and $1F094):
    the entry, the source a0, the destination a1, and at the return the destination's end
    ($1F25A + the length $3623A for $1F0E4). Gives up after <fields> (default 30000)."""
    args = rest.split()
    n = int(args[0])
    g.stop()
    rows = []
    try:
        g.cmd('maintenance flush register-cache')
        for _ in range(n):
            for a in (0x1F0E4, 0x1EEB0, 0x1F094):
                g.cmd(f'break *{A(g, a):#x}')
            out = g.cmd('continue', timeout=900)
            g.cmd('delete')
            if 'Breakpoint' not in out:
                break
            g.cmd('maintenance flush register-cache')
            at, a0, a1, sp = pc(g), reg(g, 'a0'), reg(g, 'a1'), reg(g, 'sp')
            ret = longs(g, sp, 1)[0]
            g.cmd(f'break *{A(g, ret):#x}')
            g.cmd('continue', timeout=900)
            g.cmd('delete')
            g.cmd('maintenance flush register-cache')
            dest, length = longs(g, 0x1F25A, 1)[0], longs(g, 0x3623A, 1)[0]
            rows.append(f'{at:05x} a0 {a0:06x} a1 {a1:06x} -> {reg(g, "a1"):06x} '
                        f'$1F25A {dest:06x} len {length:06x} field {longs(g, FIELDS, 1)[0]}')
    finally:
        g.cmd('delete')
        g.cont()
    return '\n'.join(rows)


def sword(v):
    return v - 0x10000 if v & 0x8000 else v


def drive(server, g, rest):
    """drive <fields> [<gain>]: games/Vroom's test driver, for player 1 of a race with the
    menu's MOUSE and MANUAL settings. Full throttle (the mouse's y, $8A6A+2, at -94), shift up
    (right button) out of neutral and when the step has stopped rising, steer (the mouse's x,
    $8A6A) against the car's lateral position (+8 of the car, $E586 + the word at $E566) times
    gain (default 2). Player 1's block: the long at $E568 (step +4, gear +$DE). A step every
    2 fields."""
    args = rest.split()
    n = int(args[0])
    gain = float(args[1]) if len(args) > 1 else 2.0
    g.stop()
    best, flat, field, row = 0, 0, 0, ''
    try:
        while field < n:
            xy = longs(g, 0x8A6A, 1)[0]
            x, y = sword(xy >> 16), sword(xy & 0xFFFF)
            car = 0xE586 + (longs(g, 0xE566, 1)[0] >> 16)
            block = longs(g, 0xE568, 1)[0]
            lat = sword(longs(g, car + 8, 1)[0] >> 16)
            speed = longs(g, block + 4, 1)[0] >> 16
            gear = longs(g, block + 0xDE, 1)[0] >> 16
            want = max(-271, min(271, int(-gain * lat)))
            dx = max(-64, min(64, 2 * (want - x)))
            dy = max(-64, min(64, 2 * (-94 - y)))
            g.cmd(f'monitor mouse {dx} {dy}')
            if speed > best:
                best, flat = speed, 0
            else:
                flat += 1
            if gear == 0 or (flat >= 6 and gear < 6 and speed > 40):
                g.cmd('monitor input JOY1_2ND_BUTTON 1')
                g.cmd('monitor fields 4')
                g.cmd('monitor input JOY1_2ND_BUTTON 0')
                g.cmd('monitor fields 4')
                best, flat, field = 0, 0, field + 8
            g.cmd('monitor fields 2')
            row = f'field {field} gear {gear} step {speed} lateral {lat} x {x} y {y}'
            field += 2
    finally:
        g.cont()
    return row


server = game_server('vmp', commands={'loads': loads, 'drive': drive, 'do': do, 'race': to_race, 'hook': hook,
                                     'bench': bench, 'statelog': state_log,
                                     'frames': frames, 'shown': shown, 'span': span})
if __name__ == '__main__':
    server.main(sys.argv[1:])
