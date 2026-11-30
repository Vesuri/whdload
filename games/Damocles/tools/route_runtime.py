"""Bounded route boot, entry anchor, counters and run identity, shared by the route tools.

A session boots one emulator of its own (INSTANCE, default `route`, never `default`), stops
at the game's entry ($59472, before its first instruction), and stops only that emulator
when it ends. The environment chooses the run: AMIGA_SETUP (default a1200-fast), SLAVE
(default: the shipped slave; a path runs another build), WHD_ARGS, SAVES (saved games on
the game drive, game.sh), VARIANT, BOOT_TIMEOUT and RUN_TIMEOUT (host seconds).
"""
from contextlib import contextmanager
import hashlib
import os
from pathlib import Path
import re
import signal
import subprocess
import sys

import _amigaxdev  # noqa: F401
from amigaxdev import gdbserve
import addresses as A

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parents[1] / 'common/tools'))
from game_server import game_server  # noqa: E402

VARIANTS = {'Damocles': ('Damocles', 'Damocles.slave', 'pal'),
            'DamoclesNTSC': ('DamoclesNTSC', 'DamoclesNTSC.slave', 'ntsc')}


def variant():
    name = os.environ.get('VARIANT', 'Damocles')
    if name not in VARIANTS:
        raise ValueError(f'VARIANT must be one of {", ".join(VARIANTS)}')
    return name


def shipped_slave():
    drawer, file, _ = VARIANTS[variant()]
    return ROOT / 'tmp/game' / drawer / file


def slave_path():
    """The slave a session runs; sets SLAVE for common/run.sh."""
    if os.environ.get('SLAVE') in (None, '', 'original'):
        os.environ['SLAVE'] = 'original'
        return shipped_slave()
    path = Path(os.environ['SLAVE']).resolve()
    os.environ['SLAVE'] = str(path)
    return path


def delta(end, start):
    return (end - start) & 0xffff


def signed16(v):
    return v - 0x10000 if v & 0x8000 else v


def signed32(v):
    return v - 0x100000000 if v & 0x80000000 else v


@contextmanager
def deadline(seconds, stage):
    def expired(signum, frame):
        raise TimeoutError(f'{stage} exceeded {seconds:g} host seconds')
    old = signal.signal(signal.SIGALRM, expired)
    signal.setitimer(signal.ITIMER_REAL, seconds)
    try:
        yield
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
        signal.signal(signal.SIGALRM, old)


def values(g, address, count, size='h'):
    """count words (size h), longs (w) or bytes (b) from address; fails closed."""
    reply = g.cmd(f'x/{count}x{size} {address:#x}')
    found = [int(v, 16) for line in reply.splitlines() if ':' in line
             for v in re.findall(r'0x[0-9a-f]+', line.split(':', 1)[1], re.I)]
    if len(found) != count:
        raise RuntimeError(f'cannot read {address:#x}: {reply}')
    return found


def word(g, address):
    return values(g, address, 1)[0]


def long(g, address):
    return values(g, address, 1, 'w')[0]


def frames(g):
    """Published frames: VERIFY's publication counter with presentations (P1), else the
    pass counter $7AE8, which then counts logic passes only."""
    return word(g, getattr(g, 'publication_counter', A.PASSES))


def find_publication_counter(g):
    """P1's publication hook at $59A56 (jsr _pubcount) has 'DMPUB001' and the VERIFY
    counter just before _inpresent; never guess from the CPU type."""
    if word(g, A.FRAME) != 0x4eb9:
        return
    target = long(g, A.FRAME + 2)
    if word(g, target) != 0x2f08 or word(g, target + 2) != 0x41fa:
        raise RuntimeError('unrecognized publication hook')
    signature = b''.join(word(g, target - 12 + i).to_bytes(2, 'big') for i in range(0, 8, 2))
    if signature == b'DMPUB001':
        g.publication_counter = target - 4


def snapshot(g):
    return dict(frames=frames(g), vertb=word(g, A.VERTB),
                stamp=word(g, A.STAMP), dt=word(g, A.ELAPSED))


def pc(g):
    reply = g.cmd('info registers pc')
    match = re.search(r'^pc\s+0x([0-9a-f]+)', reply, re.M | re.I)
    if not match:
        raise RuntimeError(f'cannot read pc: {reply}')
    return int(match[1], 16)


def at_breakpoint(g, address, timeout):
    reply = g.cmd('continue', timeout=timeout)
    if pc(g) != address or 'Breakpoint' not in reply:
        raise RuntimeError(f'expected breakpoint {address:#x} was not reached: {reply}')


def machine_settings(run_dir):
    """The effective timing and memory settings, without machine-local file paths."""
    keys = {'cpu_model', 'mmu_model', 'fpu_model', 'cpu_frequency', 'cpu_speed',
            'cpu_compatible', 'cpu_cycle_exact', 'cpu_memory_cycle_exact',
            'cpu_data_cache', 'blitter_cycle_exact', 'chipmem_size', 'fastmem_size',
            'bogomem_size', 'chipset', 'ntsc', 'cachesize'}
    settings = {}
    config = Path(run_dir) / 'fsuae/Cache/Logs/debug.uae'
    for line in config.read_text().splitlines():
        key, sep, value = line.partition('=')
        if sep and key in keys:
            settings[key] = value
    return settings


def require_timing(settings):
    expected = 'true' if VARIANTS[variant()][2] == 'ntsc' else 'false'
    if settings.get('ntsc') != expected:
        raise RuntimeError(f'the {variant()} variant needs ntsc={expected}; '
                           f'the machine has ntsc={settings.get("ntsc")}')


def field_rate():
    return 60 if VARIANTS[variant()][2] == 'ntsc' else 50


def configure():
    if os.environ.get('RECORD') or '--deterministic' in os.environ.get('EXTRA_ARGS', ''):
        raise ValueError('use DETERMINISTIC=0|1 directly; RECORD and deterministic '
                         'EXTRA_ARGS are not supported by route runs')
    instance = os.environ.setdefault('INSTANCE', 'route')
    if instance == 'default':
        raise ValueError('INSTANCE=default is the user\'s make run; choose another')
    setup = os.environ.get('AMIGA_SETUP', 'a1200-fast')
    # Deterministic directory I/O deadlocks with the 030 preset's indirect UAE board.
    deterministic = os.environ.get('DETERMINISTIC', '0' if setup == 'a1200-030' else '1')
    if deterministic not in ('0', '1'):
        raise ValueError('DETERMINISTIC must be 0 or 1')
    os.environ.update(AMIGA_SETUP=setup, DETERMINISTIC=deterministic,
                      FSUAE=os.environ.get('FSUAE') or os.environ['FSUAE_ARM'],
                      WARP='1', JOY0='none', WINDOW=os.environ.get('WINDOW', 'none'),
                      VARIANT=variant())
    if variant() == 'DamoclesNTSC':
        os.environ['NTSC'] = '1'
    print(f'route boot: {setup}, {variant()}, INSTANCE={instance}, '
          f'DETERMINISTIC={deterministic}', flush=True)


def timeouts():
    found = tuple(float(os.environ.get(key, default)) for key, default in
                  (('BOOT_TIMEOUT', '120'), ('RUN_TIMEOUT', '180')))
    if not all(0 < n < 86400 for n in found):
        raise ValueError('deadlines must be positive and less than one day')
    return found


def output_path(path):
    path = Path(path).resolve()
    if not path.is_relative_to(ROOT / 'tmp'):
        raise ValueError('results go under tmp/')
    if path.exists():
        raise ValueError(f'{path} exists; choose a new name')
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


@contextmanager
def session(boot_timeout):
    """Boot, stop at the entry, yield (gdb, metadata); always stop the emulator."""
    os.chdir(ROOT)
    configure()
    slave = slave_path()
    server = game_server('damocles', profile_window=False)
    original_gdb, owned = gdbserve.Gdb, []

    def tracked_gdb(*args, **kwargs):
        g = original_gdb.__new__(original_gdb)
        owned.append(g)
        original_gdb.__init__(g, *args, **kwargs)
        return g

    try:
        with deadline(boot_timeout, 'boot and entry anchor'):
            gdbserve.Gdb = tracked_gdb
            try:
                g = server.boot()
                settings = machine_settings(server.run_dir)
                require_timing(settings)
            finally:
                gdbserve.Gdb = original_gdb
            g.cmd(f'break *{A.ENTRY:#x}')
            at_breakpoint(g, A.ENTRY, boot_timeout)
            g.cmd('delete')
            find_publication_counter(g)
            anchor_state = snapshot(g)
        print(f'anchored at the entry ${A.ENTRY:X}', flush=True)
        run_dir = Path(server.run_dir)
        meta = dict(setup=os.environ['AMIGA_SETUP'], variant=variant(),
                    whd_args=os.environ.get('WHD_ARGS', ''),
                    launch_command=(run_dir / 'dh0/s/startup-sequence').read_text().splitlines()[-1],
                    extra_args=os.environ.get('EXTRA_ARGS', ''),
                    deterministic=os.environ['DETERMINISTIC'],
                    saves=os.environ.get('SAVES', ''),
                    slave=os.path.relpath(slave, ROOT), slave_sha256=sha256(slave),
                    emulator_sha256=sha256(os.environ['FSUAE']),
                    whdload_sha256=sha256(os.environ['WHDLOAD_BINARY']),
                    machine=settings, anchor=f'{A.ENTRY:#x}', anchor_state=anchor_state,
                    field_rate=field_rate(), boot_timeout=boot_timeout,
                    frame_counter=('publications (VERIFY)' if hasattr(g, 'publication_counter')
                                   else 'logic passes ($7AE8)'))
        g.run_dir = run_dir
        yield g, meta
    finally:
        for g in owned:
            if hasattr(g, 'p'):
                g.p.kill()
                g.p.wait(timeout=5)
        subprocess.run(['/bin/bash', '-c', '. "$FSUAE_COMMON"; fsuae_stop_previous'],
                       cwd=os.path.dirname(server.run_dir), check=True, timeout=10)
