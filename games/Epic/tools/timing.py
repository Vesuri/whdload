#!/usr/bin/env python3
"""Read-only Epic timing observations through the common game server.

Run from the game directory, with common/env.sh sourced and INSTANCE naming your
own `make serve` run. Addresses passed as --base are the loaded CODE/EPIC base,
not A4. All game-specific addresses below are program offsets. See docs/timing.md.
"""
import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import struct
import sys
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server
from amigaxdev import barto

ROOT = Path(__file__).resolve().parents[1]
VERSIONS = {
    'v2': {'a4': 0x1fb6c, 'player': 0x1a3fc, 'loop': 0x192b8,
           'draw': 0x17b2c, 'ship_step': 0x5640, 'bitmap_step': 0x8230},
    'hd': {'a4': 0x20cc2, 'player': 0x1b552, 'loop': 0x1a40e,
           'draw': 0x18c82, 'ship_step': 0x6520, 'bitmap_step': 0x9178},
    'mission': {'a4': 0x1dc18, 'player': 0x1847c, 'loop': 0x17336,
                'draw': 0x15b00, 'ship_step': 0x563c, 'bitmap_step': 0x8242},
}
# File name, actor count, and native field clock in the loaded program.
OPENING = {
    'v2': (0x89c0, 0x543c, 0x22a5c),
    'hd': (0x99a6, 0x631c, 0x23bb2),
    'mission': (0x8950, 0x5438, 0x20d04),
}
SCENES = ('A_1.ANI', 'A_2.LBM', 'A_3.LBM', 'A_4.LBM', 'A_5.ANI', 'A_6.LBM', 'PLAU_IN.ANI')
INPUT_COUNTERS = ('dropped_key_releases', 'late_ticks', 'clock_rebases')


def igd(args):
    data = args.script.read_bytes()

    def word(offset):
        return struct.unpack_from('>H', data, offset)[0]

    actors = []
    try:
        if word(0) != 0x1020:
            raise ValueError('expected a decrunched IGEN motion script')
        offset = 34  # header and sixteen palette words
        for slot in range(10):
            tag = word(offset)
            offset += 2
            if tag == 0x5678:
                continue
            if tag != 0x1234:
                raise ValueError(f'unexpected actor tag at byte {offset - 2:#x}')
            offset += 2 + word(offset) + 24  # model payload and initial pose
            segments = []
            while True:
                translation = word(offset)
                rotation = word(offset + 14)
                offset += 28
                if offset > len(data):
                    raise ValueError('truncated motion segment')
                if not (translation or rotation):
                    break
                segments.append({'translation': translation, 'rotation': rotation})
            ticks = max(1, sum(max(s['translation'], s['rotation']) for s in segments))
            actors.append({'slot': slot, 'segments': segments, 'retirement_tick': ticks})
        if word(offset) not in (0x9abc, 0x9abd):
            raise ValueError('missing IGEN motion-script terminator')
        if word(offset) == 0x9abd:
            word(offset + 2)  # optional picture centre override
    except struct.error as error:
        raise ValueError('truncated IGEN motion script') from error
    return {'actors': actors, 'scene_ticks': max((a['retirement_tick'] for a in actors), default=0)}


def trace(args):
    t = barto.load(args.trace)
    targets = {args.base + off: name for name, off in VERSIONS[args.version].items()
               if name != 'a4'}
    hits = {name: [] for name in targets.values()}
    records = 0
    for f in t.fields:
        for pc, cost, regs in t.instructions(f):
            records += 1
            if pc in targets:
                hits[targets[pc]].append(f.index)
    if not records:
        raise ValueError('no instruction records; an MMU capture cannot count calls')
    return {'trace_sha256': hashlib.sha256(Path(args.trace).read_bytes()).hexdigest(),
            'fields': len(t.fields), 'cycles': sum(f.cycles for f in t.fields),
            'entries_by_field': hits,
            'intervals_in_fields': {
                name: dict(sorted(Counter(b - a for a, b in zip(v, v[1:])).items()))
                for name, v in hits.items()}}


class Reader:
    def __init__(self, args):
        if (os.environ.get('INSTANCE') or 'default') == 'default':
            raise ValueError('set INSTANCE to your own test run, not default')
        self.args = args
        self.server = game_server('game')
        self.command('stop')
        player = args.base + VERSIONS[args.version]['player']
        if self.read(player, 6) != bytes.fromhex('48e71f007604'):
            raise ValueError('--base/version does not identify the supported player routine')

    def command(self, command):
        reply = self.server.request(command)
        if any(s in reply for s in ('ERROR', 'Cannot execute', 'Protocol error',
                                    'Cannot access memory', 'not being run')):
            raise RuntimeError(reply)
        return reply

    def read(self, address, size):
        # A relative, space-free name works with gdb's dump parser even when the
        # checkout itself has spaces. The server runs from the game directory.
        rel = Path('tmp/timing') / (uuid.uuid4().hex + '.bin')
        path = ROOT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            self.command(f'gdb dump binary memory {rel} {address:#x} {address + size:#x}')
            data = path.read_bytes()
            if len(data) != size:
                raise ValueError('incomplete memory read')
            return data
        finally:
            path.unlink(missing_ok=True)

    def state(self):
        a4 = self.args.base + VERSIONS[self.args.version]['a4']
        mission = self.args.version == 'mission'
        world = 0x1fc if mission else 0
        controls = 0x34 if mission else 0
        b = self.read(a4, 0x5146 + world)
        state = {'clock': struct.unpack_from('>I', b, 0x2ef0 + world)[0],
                 'xyz': struct.unpack_from('>iii', b, 0x511e + world),
                 'angles': struct.unpack_from('>hhh', b, 0x512a + world),
                 'speed': struct.unpack_from('>h', b, 0x1020 + controls)[0],
                 'target_speed': struct.unpack_from('>h', b, 0x1022 + controls)[0],
                 'view': struct.unpack_from('>h', b, 0x2f1c + world)[0],
                 'external_view': struct.unpack_from('>h', b, 0x101e + controls)[0],
                 'deadline_field': struct.unpack_from('>I', b, 0x2fa0 + world)[0],
                 'score': struct.unpack_from('>I', b, 0x5142 + world)[0],
                 'projectile_counts': [struct.unpack_from('>H', b, 0x506e + world + 8*i)[0]
                                       for i in range(4)],
                 'motion_scale': struct.unpack_from('>H', b, 0x5138 + world)[0]}
        if self.args.presentation_stats is not None:
            frames, ticks, omitted = struct.unpack('>III', self.read(self.args.presentation_stats, 12))
            state.update(scheduled_swaps=frames, ticks_without_viewport=ticks, omitted_viewports=omitted)
        if self.args.input_stats is not None:
            produced, consumed, paused, key, *counts = struct.unpack(
                '>BBBBIII', self.read(self.args.input_stats, 16))
            state.update(queued_key_releases=(produced - consumed) % 16,
                         paused=bool(paused), key_release=key)
            state.update(zip(INPUT_COUNTERS, counts))
        return state

    def fields(self):
        reply = self.command(f'gdb monitor fields {self.args.fields}')
        if 'Breakpoint' in reply or 'signal' in reply:
            raise ValueError('breakpoint/signal interrupted the field window')

    def picture_digest(self):
        # The server captures the next emulated field and leaves the CPU stopped.
        from PIL import Image

        rel = Path('tmp/timing') / (uuid.uuid4().hex + '.png')
        path = ROOT / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        try:
            self.command(f'shot {rel}')
            with Image.open(path) as picture:
                return hashlib.sha256(picture.convert('RGBA').tobytes()).digest()
        finally:
            path.unlink(missing_ok=True)

    def opening(self):
        file, cast, clock = (self.args.base + offset
                             for offset in OPENING[self.args.version])
        name = self.read(file, 12).split(b'\0', 1)[0]
        if name != self.args.scene.encode():
            raise ValueError(f'expected {self.args.scene}, found {name!r}')
        count, = struct.unpack('>H', self.read(cast, 2))
        if not 1 <= count <= 10:
            raise ValueError(f'unexpected opening cast size {count}')
        actors = struct.unpack(f'>{count}I', self.read(cast + 0x52, 4 * count))
        steps = []
        for actor in actors:
            *pose, segment = struct.unpack('>6iI', self.read(actor + 24, 28))
            translation, rotation = struct.unpack('>H12xH', self.read(segment, 16))
            steps.append({'actor': actor, 'segment': segment, 'pose': pose,
                          'translation': translation, 'rotation': rotation})
        state = {'clock': struct.unpack('>I', self.read(clock, 4))[0], 'actors': steps}
        if self.args.swap_count is not None:
            state['scheduled_swaps'], = struct.unpack('>I', self.read(self.args.swap_count, 4))
        return state


def elapsed_fields(before, after, expected):
    elapsed = (after['clock'] - before['clock']) & 0xffffffff
    if elapsed != expected:
        raise ValueError(f'game clock advanced {elapsed}, expected {expected}; '
                         'loading, pause, reset or an interrupted window')
    return elapsed


def opening(args):
    r = Reader(args)
    before = r.opening()
    samples, windows = [before], []
    for _ in range(args.windows):
        r.fields()
        after = r.opening()
        window = {'fields': elapsed_fields(before, after, args.fields)}
        previous = {s['actor']: s for s in before['actors']}
        countdowns = []
        for actor in after['actors']:
            prior = previous.get(actor['actor'])
            if prior is not None and prior['segment'] == actor['segment']:
                countdowns.append({'actor': actor['actor'],
                                   'translation': prior['translation'] - actor['translation'],
                                   'rotation': prior['rotation'] - actor['rotation']})
        window['countdown_decrements'] = countdowns
        if 'scheduled_swaps' in after:
            window['scheduled_swaps'] = (after['scheduled_swaps'] - before['scheduled_swaps']) & 0xffffffff
        samples.append(after)
        windows.append(window)
        before = after
    return {'version': args.version, 'scene': args.scene, 'samples': samples, 'windows': windows}


def flight(args):
    r = Reader(args)
    picture = r.picture_digest() if args.scanout else None
    before = r.state()
    samples, windows = [before], []
    for _ in range(args.windows):
        picture_changes = 0
        if args.scanout:
            for _ in range(args.fields):
                following = r.picture_digest()
                picture_changes += following != picture
                picture = following
        else:
            r.fields()
        after = r.state()
        elapsed = elapsed_fields(before, after, args.fields)
        window = {'fields': elapsed,
                  'displacement': [b - a for a, b in zip(before['xyz'], after['xyz'])]}
        if args.scanout:
            window['displayed_picture_changes'] = picture_changes
        for counter in ('scheduled_swaps', 'ticks_without_viewport', 'omitted_viewports', *INPUT_COUNTERS):
            if counter in after:
                window[counter] = (after[counter] - before[counter]) & 0xffffffff
        # Native zero-angle motion at speed 32 adds floor(32767 * 32 / 65536)
        # = 15 to Z per player call. This is a narrow observer, not an FPS meter
        # for arbitrary flight. The caller must leave controls untouched.
        steady = all(s['speed'] == s['target_speed'] == 32 and s['view'] == 0
                     and s['angles'] == (0, 0, 0) for s in (before, after))
        dx, dy, dz = window['displacement']
        if steady and dx == dy == 0 and dz >= 0 and dz % 15 == 0:
            window['player_updates'] = dz // 15
            window['updates_per_50_fields'] = (dz // 15) * 50 / elapsed
        samples.append(after)
        windows.append(window)
        before = after
    return {'version': args.version, 'fields_per_second_convention': 50,
            'samples': samples, 'windows': windows,
            'limits': 'No-input, zero-angle, speed-32 straight flight only. '
                      'Endpoints do not exclude transient input/collisions; '
                      'compare matching routes separately. CPU left stopped.'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest='command', required=True)
    q = sub.add_parser('igd', help='count authored steps in a decrunched .IGD')
    q.add_argument('script', type=Path)
    q.add_argument('--out', type=Path)
    for name in ('flight', 'opening', 'trace'):
        q = sub.add_parser(name)
        q.add_argument('--base', type=lambda s: int(s, 0), required=True)
        q.add_argument('--version', choices=OPENING if name == 'opening' else VERSIONS, default='v2')
        q.add_argument('--out', type=Path)
        if name != 'trace':
            q.add_argument('--fields', type=int, default=250 if name == 'flight' else 120)
            q.add_argument('--windows', type=int, default=3)
        if name == 'flight':
            q.add_argument('--presentation-stats', type=lambda s: int(s, 0),
                           help='loaded address of _epic_cockpit_frames in a VERIFY build')
            q.add_argument('--input-stats', type=lambda s: int(s, 0),
                           help='loaded address of _epic_input_produced in a VERIFY build')
            q.add_argument('--scanout', action='store_true',
                           help='count displayed pixel changes by capturing each field')
        elif name == 'opening':
            q.add_argument('--scene', choices=SCENES, default='A_1.ANI')
            q.add_argument('--swap-count', type=lambda s: int(s, 0),
                           help='loaded address of _epic_opening_swaps in a VERIFY build')
        else:
            q.add_argument('trace')
    args = p.parse_args()
    if args.command in ('flight', 'opening') and not (1 <= args.fields <= 6000 and 1 <= args.windows <= 20):
        p.error('fields must be 1..6000 and windows 1..20')
    try:
        result = globals()[args.command](args)
    except (ValueError, RuntimeError, OSError) as error:
        p.error(str(error))
    text = json.dumps(result, indent=2) + '\n'
    if args.out:
        out = args.out.resolve()
        if not out.is_relative_to(ROOT / 'tmp'):
            p.error('--out must be inside this game’s ignored tmp/')
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text)
    print(text, end='')


if __name__ == '__main__':
    main()
