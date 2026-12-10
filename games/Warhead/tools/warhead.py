"""Warhead's game server: the built-in commands (common/tools/game_server.py) and input.

    python3 tools/warhead.py serve                      boot (run options from the environment)
    python3 tools/warhead.py key return [esc m f ...]   tap keys in turn, the CPU stopped meanwhile
    python3 tools/warhead.py mouse DX DY                move the mouse in steps of at most 32
    python3 tools/warhead.py click [right]              tap a mouse button
    python3 tools/warhead.py fields N                   run N fields and stay stopped

Every input command stops the CPU, sends its events with fields run between them, and
resumes the CPU unless the server was stopped when it came (`fields` leaves it stopped).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402
from amigaxdev.gdbserve import require_harness  # noqa: E402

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
    ev = 'JOY1_2ND_BUTTON' if args and args[0] == 'right' else 'JOY1_FIRE_BUTTON'
    g.cmd(f'monitor input {ev} 1')
    _fields(g, HOLD)
    g.cmd(f'monitor input {ev} 0')
    _fields(g, GAP)


def fields(server, g, rest):
    g.stop()
    _checked(g)
    _fields(g, rest or 1)
    return 'stopped'


server = game_server('warhead', commands={'key': key, 'mouse': mouse, 'click': click,
                                          'fields': fields})
if __name__ == '__main__':
    server.main(sys.argv[1:])
