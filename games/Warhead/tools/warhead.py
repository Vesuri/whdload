"""Warhead's game server: the built-in commands (common/tools/game_server.py) and input.

    python3 tools/warhead.py serve                      boot (run options from the environment)
    python3 tools/warhead.py key return [esc m f ...]   tap keys in turn, the CPU stopped meanwhile
    python3 tools/warhead.py mouse DX DY                move the mouse in steps of at most 32
    python3 tools/warhead.py click [right] [FIELDS]     tap a mouse button, or hold it FIELDS
    python3 tools/warhead.py fields N                   run N fields and stay stopped
    python3 tools/warhead.py fps [N]                    frames per second over N fields (250)
    python3 tools/warhead.py route [SHOT|PREFIX-]       from boot into space, rotating
    python3 tools/warhead.py station [SHOT|PREFIX-]     from boot to the station close up
    python3 tools/warhead.py facing [SHOT|PREFIX-]      from boot to space, stopped facing the station
    python3 tools/warhead.py verify                     the VERIFY build's drawn/undrawn comparisons
    python3 tools/warhead.py loops [N]                  game-loop passes and frames in N traced fields
    python3 tools/warhead.py waits [N]                  per call site of the frame wait: calls, fields per call

Every input command stops the CPU, sends its events with fields run between them, and
resumes the CPU unless the server was stopped when it came (`fields` leaves it stopped).
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402
from amigaxdev.gdbserve import profile, require_harness  # noqa: E402

# Raw Amiga key codes.
KEYS = {'return': 0x44, 'enter': 0x43, 'esc': 0x45, 'space': 0x40, 'tab': 0x42,
        'up': 0x4c, 'down': 0x4d, 'right': 0x4e, 'left': 0x4f, 'help': 0x5f, 'del': 0x46,
        **{f'f{n}': 0x4f + n for n in range(1, 11)}}
for i, c in enumerate('1234567890'):
    KEYS[c] = 0x01 + i
for row, base in (('qwertyuiop', 0x10), ('asdfghjkl', 0x20), ('zxcvbnm', 0x31)):
    for i, c in enumerate(row):
        KEYS.setdefault(c, base + i)

HOLD = 4  # fields a key or button stays down
GAP = 6   # fields after the release


def _checked(g):
    if not getattr(g, 'harness_ok', False):
        require_harness(g, 'key', 'mouse', 'input', 'fields')
        g.harness_ok = True


def _fields(g, n):
    out = g.cmd(f'monitor fields {int(n)}', timeout=600)
    if 'rror' in out:
        raise RuntimeError(out)


def _input(fn):
    def command(server, g, rest):
        was = g.running
        g.stop()
        _checked(g)
        try:
            return fn(g, rest.split()) or 'ok'
        finally:
            if was:
                g.cont()
    command.__wrapped__ = fn
    return command


@_input
def key(g, names):
    for name in names:
        # a single letter is a key even where the name would be a longer word (f1 vs f)
        code = KEYS[name.lower()]
        g.cmd(f'monitor key {code:x} 1')
        _fields(g, HOLD)
        g.cmd(f'monitor key {code:x} 0')
        _fields(g, GAP)


@_input
def mouse(g, args):
    dx, dy = int(args[0]), int(args[1])
    while dx or dy:
        sx, sy = max(-32, min(32, dx)), max(-32, min(32, dy))
        g.cmd(f'monitor mouse {sx} {sy}')
        _fields(g, 2)
        dx, dy = dx - sx, dy - sy


@_input
def click(g, args):
    """click [right] [FIELDS]: press a button, held for FIELDS (default HOLD)."""
    ev = 'JOY1_2ND_BUTTON' if 'right' in args else 'JOY1_FIRE_BUTTON'
    held = [int(a) for a in args if a.isdigit()]
    g.cmd(f'monitor input {ev} 1')
    _fields(g, held[0] if held else HOLD)
    g.cmd(f'monitor input {ev} 0')
    _fields(g, GAP)


def fields(server, g, rest):
    g.stop()
    _checked(g)
    _fields(g, rest or 1)
    return 'stopped'


# The game's own counters: frames (incremented at the buffer swap, main offset $4e17e) and
# vertical blanks (the level-3 handler, $541ec).
FRAMES, VBLANKS = 0x74b2, 0x101c
SWAP_CALL = 0x4c158  # the flight frame's jsr to the swap


def read_long(g, addr):
    out = g.cmd(f'x/1wx {addr:#x}')
    return int(out.split(':')[1].split()[0], 16)


def fps(server, g, rest):
    """Frames per second over N fields, from the game's counters; leaves the CPU as it was.
    With the Enhanced framerate's catch-up the game's frame counter counts ticks, and the
    frames drawn come from the slave's counter, the long before the jsr target at $4c158."""
    n = int(rest or 250)
    was = g.running
    g.stop()
    _checked(g)
    try:
        target = read_long(g, SWAP_CALL + 2)
        drawn = target - 4 if read_words(g, SWAP_CALL, 1)[0] == 0x4eb9 and target != 0x5ad2a \
            else None
        f0, v0 = read_long(g, FRAMES), read_long(g, VBLANKS)
        d0 = read_long(g, drawn) if drawn else 0
        _fields(g, n)
        f1, v1 = read_long(g, FRAMES), read_long(g, VBLANKS)
        d1 = read_long(g, drawn) if drawn else 0
    finally:
        if was:
            g.cont()
    df, dv = f1 - f0, v1 - v0
    rate = 50.0 * df / dv if dv else 0.0
    if not drawn:
        return f'frames {df} vblanks {dv} fields {n} fps {rate:.2f}'
    dd = d1 - d0
    return (f'ticks {df} drawn {dd} vblanks {dv} fields {n} ticks/s {rate:.2f} '
            f'fps {50.0 * dd / dv if dv else 0.0:.2f}')


# The game loop's head (main offset $45502): one pass is one game tick in the original.
LOOP_HEAD = 0x4c0be


def loops(server, g, rest):
    """Game-loop passes and frames over N traced fields (68000 to 68030 only: the trace has
    no instructions on the 040 and 060)."""
    n = int(rest or 50)
    target = os.path.join(server.run_dir, 'loops.bin')
    was = g.running
    g.stop()
    try:
        f0 = read_long(g, FRAMES)
        out, t = profile(g, n, target)
        f1 = read_long(g, FRAMES)
    finally:
        if was:
            g.cont()
    passes = sum(1 for f in t.fields for pc, _, _ in t.instructions(f) if pc == LOOP_HEAD)
    os.unlink(target)
    return f'fields {n} passes {passes} frames {f1 - f0} passes/s {50.0 * passes / n:.2f}'


# The scene frames' wait after the swap (main offset $543aa).
FRAME_WAIT = 0x5af66


def waits(server, g, rest):
    """For each call site of the frame wait (or of PC) over N traced fields: the calls and
    the fields between them (68000 to 68030 only)."""
    args = rest.split()
    n = int(args[0]) if args else 50
    at = int(args[1], 0) if len(args) > 1 else FRAME_WAIT
    target = os.path.join(server.run_dir, 'waits.bin')
    was = g.running
    g.stop()
    try:
        out, t = profile(g, n, target)
    finally:
        if was:
            g.cont()
    calls = {}
    prev = None
    for f in t.fields:
        for pc, _, _ in t.instructions(f):
            if pc == at and prev is not None:
                calls.setdefault(prev, []).append(f.index)
            prev = pc
    os.unlink(target)
    rows = []
    for site, fl in sorted(calls.items()):
        gaps = [b - a for a, b in zip(fl, fl[1:])]
        mean = sum(gaps) / len(gaps) if gaps else 0
        rows.append(f'{site:#x} (main {site - 0x6bbc:#x}): {len(fl)} calls, fields per call {mean:.2f}')
    return '\n'.join(rows) or 'no calls'


# The route from boot into space: (action, argument, fields to run afterwards). In fields, not
# seconds, so it does not depend on warp or host speed.
ROUTE = [
    ('run', None, 600),          # intro: "Project Warhead Pilot's Notes"
    ('key', 'return', 100),      # the next page
    ('key', 'esc', 200),         # the ship title
    ('key', 'return', 200),      # GAME CONTROL; the pointer starts below [Proceed with game]
    ('mouse', (-5, -13), 10),
    ('click', None, 200),        # the cockpit, docked
    ('key', 'm', 100), ('key', 'f', 100), ('key', 'l', 200),
    ('key', 'm', 100), ('key', 'f', 100), ('key', 'l', 500),   # launched: out in space
    ('key', 'm', 100), ('key', 'f', 100),
    ('mouse', (40, 10), 100),    # rotating
]


# The route to the station close up, the heaviest flight view seen: after the launch, autopilot
# 5 stops the ship facing the station (object 1); station() then clicks thrust (the ship moves
# about 64 units a tick while the button is down, so a click of HOLD fields 2 or 3 ticks' worth)
# until the station is within NEAR units and stops again with 5.
STATION = ROUTE[:6] + [
    ('key', 'm', 100), ('key', 'm', 100), ('key', 'f', 100),
    ('key', 'l', 240),           # launched: out in space
    ('key', '5', 100),           # stop, facing the station
    ('key', 'm', 100), ('key', 'f', 100),
]
NEAR = 500


def route(server, g, rest, steps=ROUTE):
    """Boot to rotating in space; with a prefix, a screenshot after each step's fields."""
    g.stop()
    _checked(g)
    for i, (op, arg, n) in enumerate(steps):
        if op == 'key':
            key.__wrapped__(g, [arg])
        elif op == 'mouse':
            mouse.__wrapped__(g, [str(arg[0]), str(arg[1])])
        elif op == 'click':
            click.__wrapped__(g, [])
        _fields(g, n)
        if rest.endswith('-'):          # a prefix: a screenshot after every step
            server.handle(g, f'shot {rest}{i:02d}.png')
    if rest and not rest.endswith('-'):
        server.handle(g, f'shot {rest}')
    return 'stopped in space'


def verify(server, g, rest):
    """The VERIFY test build's comparisons of a drawn and an undrawn tick: counts and the
    first differing longs (below the frame counter before the jsr target at $4c158)."""
    was = g.running
    g.stop()
    try:
        t = read_long(g, SWAP_CALL + 2)
        tests, bad, diffs = (read_long(g, t - o) for o in (16, 12, 8))
        nr = min(read_long(g, t - 16 - 512 - 4), 64)
        log = [read_long(g, t - 16 - 512 + 4 * i) for i in range(2 * nr)]
        sp, copy = read_long(g, t - 16 - 512 - 12), read_long(g, t - 16 - 512 - 8)
        pix = read_long(g, t - 16 - 512 - 16)
        rpix, rdiffs, rnr = (read_long(g, t - 16 - 512 - 16 - o) for o in (4, 8, 12))
        rlog = [read_long(g, t - 16 - 512 - 28 - 512 + 4 * i) for i in range(2 * min(rnr, 64))]
    finally:
        if was:
            g.cont()
    ranges = sorted(zip(log[::2], log[1::2]))
    return (f'comparisons {tests} with differences {bad} longs {diffs}, picture longs {pix} '
            f'different from the game\'s renderer (its code and clipping) (sp {sp:#x}, '
            f'copy {copy:#x})\n' + ' '.join(f'{a:#x}-{b + 3:#x}' for a, b in ranges)
            + f'\nrender pass: picture longs {rpix} different from the drawn frame, state longs '
            f'{rdiffs} changed\n'
            + ' '.join(f'{a:#x}-{b + 3:#x}' for a, b in sorted(zip(rlog[::2], rlog[1::2]))))


# Object positions: longs per object index in three arrays (x, y, z); $11de the highest index,
# $11dc the player's.
POS_X, POS_Y, POS_Z, LAST_OBJ, PLAYER = 0x649a, 0x6532, 0x65ca, 0x11de, 0x11dc


def read_words(g, addr, n):
    out = g.cmd(f'x/{n}hx {addr:#x}')
    return [int(w, 16) for line in out.splitlines() for w in line.split(':')[1].split()]


def positions(g):
    last, player = read_words(g, LAST_OBJ, 1)[0], read_words(g, PLAYER, 1)[0]
    def longs(a):
        out = g.cmd(f'x/{last + 1}wx {a:#x}')
        v = [int(w, 16) for line in out.splitlines() for w in line.split(':')[1].split()]
        return [x - (1 << 32) if x & 0x80000000 else x for x in v]
    return player, list(zip(longs(POS_X), longs(POS_Y), longs(POS_Z)))


def dist(server, g, rest):
    """Each object's offset from the player and its distance."""
    was = g.running
    g.stop()
    try:
        player, pos = positions(g)
    finally:
        if was:
            g.cont()
    px, py, pz = pos[player]
    rows = []
    for i, (x, y, z) in enumerate(pos):
        d = ((x - px) ** 2 + (y - py) ** 2 + (z - pz) ** 2) ** 0.5
        rows.append(f'{i:2d} {x - px:9d} {y - py:9d} {z - pz:9d} {d:10.0f}' + (' player' if i == player else ''))
    return '\n'.join(rows)


def station(server, g, rest):
    """Boot to the station close up; screenshots as with route."""
    route(server, g, rest if rest.endswith('-') else '', STATION)
    clicks = 0
    for n in range(600):         # a click every 30 fields, the distance every 5
        player, pos = positions(g)
        d = sum((a - b) ** 2 for a, b in zip(pos[1], pos[player])) ** 0.5
        if d < NEAR:
            break
        if n % 6 == 0:
            click.__wrapped__(g, [])
            clicks += 1
        _fields(g, 5)
    else:
        raise RuntimeError(f'the station is still {d:.0f} away')
    key.__wrapped__(g, ['5'])
    _fields(g, 100)
    if rest and not rest.endswith('-'):
        server.handle(g, f'shot {rest}')
    return f'stopped by the station: {clicks} clicks, {d:.0f} away'


# The launch sequence's patch (main offset $43eb6): a jmp to _launch, with its frame count
# in the long before it.
LAUNCH = 0x4aa72


def lfps(server, g, rest):
    """Launch frames per second over N fields (CUSTOM1 with ExpMem)."""
    n = int(rest or 50)
    at = read_long(g, LAUNCH + 2) - 4
    f0, v0 = read_long(g, at), read_long(g, VBLANKS)
    _fields(g, n)
    f1, v1 = read_long(g, at), read_long(g, VBLANKS)
    dv = v1 - v0
    return f'frames {f1 - f0} vblanks {dv} fps {50.0 * (f1 - f0) / dv if dv else 0.0:.2f}'


def title(server, g, rest):
    """Boot to the ship title."""
    route(server, g, rest, ROUTE[:3])
    return 'at the ship title'


def control(server, g, rest):
    """Boot to GAME CONTROL."""
    route(server, g, rest, ROUTE[:4])
    return 'at GAME CONTROL'


def facing(server, g, rest):
    """Boot to space, stopped facing the station (5, then M and F): the start of the rotation
    profile."""
    route(server, g, rest, STATION)
    return 'facing the station'


def docked(server, g, rest):
    """Boot to the cockpit, docked."""
    route(server, g, rest, ROUTE[:6])
    return 'docked'


server = game_server('warhead', commands={'lfps': lfps, 'title': title, 'control': control, 'docked': docked, 'facing': facing,
                                          'key': key, 'mouse': mouse, 'click': click,
                                          'fields': fields, 'fps': fps,
                                          'route': route, 'station': station, 'dist': dist, 'verify': verify, 'loops': loops,
                                          'waits': waits})
if __name__ == '__main__':
    server.main(sys.argv[1:])
