"""Jimmy White's Whirlwind Snooker gdb-stub server: the shared commands and these.

    python3 tools/jws.py serve           boot with DEBUG=1 (common/run.sh options apply)
    python3 tools/jws.py title [MAX]     run to the title picture (Return there opens GAME
                                         CONTROL): a jump of its timer ($5a38) to 2300 or 1000
    python3 tools/jws.py ingame          title, Return (GAME CONTROL), Return (RETURN TO TABLE):
                                         the trick shot table, camera close behind the white
    python3 tools/jws.py demo            from in game: Esc, ENTER DEMO MODE, BEGIN DEMO GAME FROM
                                         THE START (two computer players)
    python3 tools/jws.py key RAW [HOLD [AFTER]]
                                         press raw key RAW (hex) HOLD fields (5), run AFTER (50)
    python3 tools/jws.py fields N        run N fields
    python3 tools/jws.py peek ADDR [N]   N words at ADDR (hex)
    python3 tools/jws.py route OUT.json [aprof] [DY [DX]]
                                         the camera route, from in game: right button held and
                                         the mouse DY counts down a field (8) for 100 fields
                                         (zoom out), then the left button held and DX counts
                                         right a field (8) for 100 fields (turn)
    python3 tools/jws.py frames N OUT.json [aprof]
                                         N fields with no input (a demo shot, say)

`route` and `frames` read the game's state after every field and write it to OUT.json: the
frames shown (the swap toggles $5a0e; a frame takes at least a field, so none is missed),
`took`: the fields since the previous swap when the frame's drawing ended ($5a46; the swap
then waits for its window, lines 249-261), the shot record shown ($5b78) of the records
($5b7a), and for `route` the speed class and the camera before and after. With `aprof` (FSUAE=$FSUAE_APROF,
a CPU without an MMU model: EXTRA_ARGS=--cpu=68040-NOMMU) they also take an aprof capture
of the whole window, OUT.prof. No breakpoint, so they work on every CPU.

Every command stops the CPU and leaves it stopped (then `cont`, `shot`, `quit`, ...).

Addresses are the SPS 2466 (the slave's version 2) image's, loaded at $5ed0 (file offset =
address - $5ed0); variables below $5ed0 are the game's low-memory work area.
"""
import contextlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402

TITLE_TIMER = 0x5a38   # VBL count-down; the title picture sets 2300, then 1000
SPEED_CLASS = 0x5a00   # the boot benchmark's class: 0 fast, 1, 2 slow (frame cap 1, 2, 3 fields)
BUFFER = 0x5a0e        # 0/4: the swap at $3b720 toggles it with the draw/show buffers
FRAME_FIELDS = 0x5a46  # fields since the last swap when drawing ended (the swap writes it; unread)
REPLAY = 0x5b78        # the shot record shown (the VBL advances it), then $5b7a: the records
CAMERA = 0x4f2e        # 6 words: camera x, y, z, distance, heading, pitch (23040 = 360 degrees)
KEY_RETURN, KEY_ESC, KEY_UP = 0x44, 0x45, 0x4c


def peek(g, addr, n=1):
    out = g.cmd(f'x/{n}hx {addr:#x}')
    vals = []
    for line in out.splitlines():
        if ':' in line:
            vals += [int(v, 16) for v in re.findall(r'0x([0-9a-f]+)', line.split(':', 1)[1])]
    if len(vals) < n:
        raise RuntimeError(f'peek {addr:#x}: {out!r}')
    return vals[:n]


def fields(g, n):
    out = g.cmd(f'monitor fields {int(n)}', timeout=600)
    if 'rror' in out:
        raise RuntimeError(f'monitor fields {n}: {out!r}')


def key(g, raw, hold=5, after=50):
    g.cmd(f'monitor key {raw:x} 1')
    fields(g, hold)
    g.cmd(f'monitor key {raw:x} 0')
    fields(g, after)


@contextlib.contextmanager
def aprof_capture(g, prof):
    """An aprof capture of everything run inside, into PROF (none when PROF is None)."""
    if prof:
        prof.unlink(missing_ok=True)
        r = g.cmd('monitor aprof start')
        if 'rror' in r:
            raise RuntimeError(f'monitor aprof start: {r!r}')
    try:
        yield
    finally:
        if prof:
            r = g.cmd(f'monitor aprof stop {prof}', timeout=300)
            if 'rror' in r:
                raise RuntimeError(f'monitor aprof stop: {r!r}')


class FieldLog:
    """The per-field record of `route` and `frames`."""

    def __init__(self, g):
        self.g, self.rec = g, []
        (self.buf,) = peek(g, BUFFER)

    def field(self, **extra):
        g = self.g
        fields(g, 1)
        (b,), (took,), (shown, records) = peek(g, BUFFER), peek(g, FRAME_FIELDS), peek(g, REPLAY, 2)
        cam = [v - 0x10000 if v & 0x8000 else v for v in peek(g, CAMERA, 6)]
        self.rec.append({**extra, 'swap': b != self.buf, 'took': took, 'record': shown,
                         'records': records, 'camera': cam})
        self.buf = b

    @staticmethod
    def summary(rec, name):
        swaps = [i for i, x in enumerate(rec) if x['swap']]
        spans = [b - a for a, b in zip(swaps, swaps[1:])]
        return (f'{name}{len(rec)} fields, {len(swaps)} frames, {50 * len(swaps) / len(rec):.2f} fps, '
                f'fields a frame {min(spans, default=0)}-{max(spans, default=0)}')


def cmd_title(server, g, rest):
    """Poll the title timer every 10 fields. The title picture shows under two count-downs,
    2300 fields ($26d42) and then 1000 with "PRESS KEYS OR MOUSE BUTTONS TO CONTINUE"
    ($6872); a demonstration sequence follows, where Return does nothing. Either start is a
    jump up into 900-2300: a count-down only falls, and the other screens' counts are
    outside that range. During WHDLoad loads the stub reads $ffff."""
    limit = int(rest or 15000)
    g.stop()
    prev, n, seen = None, 0, []
    while n < limit:
        fields(g, 10)
        n += 10
        (t,) = peek(g, TITLE_TIMER)
        seen = (seen + [t])[-8:]
        if t == 0xffff:
            prev = None
            continue
        if 900 < t <= 2300 and (prev is None or t > prev):
            return f'title after {n} fields (timer {t})\n'
        prev = t
    raise RuntimeError(f'no title screen in {n} fields (timer {" ".join(map(str, seen))})')


def cmd_ingame(server, g, rest):
    out = cmd_title(server, g, '')
    fields(g, 100)
    key(g, KEY_RETURN, 5, 150)       # GAME CONTROL, RETURN TO TABLE selected
    key(g, KEY_RETURN, 5, 150)       # RETURN TO TABLE
    return out + 'in game\n'


def cmd_demo(server, g, rest):
    g.stop()
    key(g, KEY_ESC, 5, 150)          # GAME CONTROL, RETURN TO TABLE selected
    for _ in range(3):
        key(g, KEY_UP, 4, 20)        # ENTER DEMO MODE
    key(g, KEY_RETURN, 5, 100)       # DEMONSTRATION GAME, CANCEL selected
    for _ in range(2):
        key(g, KEY_UP, 4, 20)        # BEGIN DEMO GAME FROM THE START
    key(g, KEY_RETURN, 5, 100)
    return 'demo\n'


def cmd_key(server, g, rest):
    w = rest.split()
    g.stop()
    key(g, int(w[0], 16), *(int(v) for v in w[1:3]))
    return 'ok\n'


def cmd_fields(server, g, rest):
    g.stop()
    fields(g, int(rest))
    return 'ok\n'


def cmd_peek(server, g, rest):
    w = rest.split()
    g.stop()
    return ' '.join(f'{v:04x}' for v in peek(g, int(w[0], 16), int(w[1]) if len(w) > 1 else 1)) + '\n'


def cmd_route(server, g, rest):
    w = rest.split()
    out = Path(w[0]).resolve()
    rest = w[1:]
    prof = out.with_suffix('.prof') if rest[:1] == ['aprof'] else None
    rest = rest[1:] if prof else rest
    dy = int(rest[0]) if rest else 8
    dx = int(rest[1]) if len(rest) > 1 else 8
    g.stop()
    log = FieldLog(g)
    cam0, (cls,) = peek(g, CAMERA, 6), peek(g, SPEED_CLASS)
    phases = (('zoom', 'JOY1_2ND_BUTTON', 0, dy), ('turn', 'JOY1_FIRE_BUTTON', dx, 0))
    with aprof_capture(g, prof):
        for name, button, mx, my in phases:
            g.cmd(f'monitor input {button} 1')
            try:
                for i in range(100):
                    g.cmd(f'monitor mouse {mx} {my}')
                    log.field(phase=name)
            finally:
                g.cmd(f'monitor input {button} 0')
    cam1 = peek(g, CAMERA, 6)
    out.write_text(json.dumps({'dy': dy, 'dx': dx, 'class': cls, 'camera': [cam0, cam1],
                               'fields': log.rec}, indent=0))
    lines = [f'speed class {cls}; camera {" ".join(map(str, cam0))} -> {" ".join(map(str, cam1))}']
    for name, *_ in phases:
        lines.append(FieldLog.summary([x for x in log.rec if x['phase'] == name], f'{name}: '))
    return '\n'.join(lines) + (f'\naprof: {prof}' if prof else '') + '\n'


def cmd_frames(server, g, rest):
    w = rest.split()
    n, out = int(w[0]), Path(w[1]).resolve()
    prof = out.with_suffix('.prof') if w[2:3] == ['aprof'] else None
    g.stop()
    log = FieldLog(g)
    with aprof_capture(g, prof):
        for i in range(n):
            log.field()
    rec = log.rec
    out.write_text(json.dumps({'fields': rec}, indent=0))
    # Playback: the record shown moves on by one a field. While a shot is computed (and
    # while the computer player tries shots) the simulator counts records with it, faster.
    played = sum(1 for a, b in zip(rec, rec[1:]) if b['record'] - a['record'] == 1)
    return (f'{FieldLog.summary(rec, "")}\n{played} fields played a record on; '
            f'last record {rec[-1]["record"]} of {rec[-1]["records"]}'
            + (f'\naprof: {prof}' if prof else '') + '\n')


server = game_server('jws', commands={'title': cmd_title, 'ingame': cmd_ingame, 'demo': cmd_demo,
                                      'key': cmd_key, 'fields': cmd_fields, 'peek': cmd_peek,
                                      'route': cmd_route, 'frames': cmd_frames})

if __name__ == '__main__':
    server.main(sys.argv[1:])
