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
import re
import struct
import sys
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server
from amigaxdev import aprof, barto
from amigaxdev.gdbserve import GDB_FAILURES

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

# Native offsets in the loaded mission program / disk v2 CODE / HD EPIC hunk.
# Include the full-screen clear as well as the partial clear. Signature-mapped
# routines have identical loop bodies across the three releases.
FRAME_LAYOUT = {
    'mission': ('_epic_md_base', '_epic_md_flight_end', 0x17370,
                (0x25434, 0x25502), (0x25c8a, 0x2616c), 0x6114),
    'v2': ('_long', '_epic_v2_flight_end', 0x192f2,
           (0x2711c, 0x271ea), (0x27786, 0x27c68), 0x6118),
    'hd': ('_expmem', '_epic_hd_flight_end', 0x1a448,
           (0x28a8c, 0x28b5a), (0x29152, 0x29636), 0x7088),
}
FRAME_ROWS = {
    'swap_wait': 'Wait after swapping buffers',
    'tick_wait': 'Wait for the next world or script tick',
    'publish_wait': 'Wait before publishing a buffer',
    'panel_copy': 'Panel rectangle copies and waits',
    'clear': 'Screen clear',
    'chip_data_estimate': 'Other indirect Chip accesses (estimated)',
    'chip_rmw_estimate': 'Chip read-modify-write (estimated)',
    'other': 'Remaining PC time',
    'unattributed': 'Profiler gap, high addresses and stop tail',
}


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
        self.base = self.program_base()
        player = self.base + VERSIONS[args.version]['player']
        if self.read(player, 6) != bytes.fromhex('48e71f007604'):
            raise ValueError('--base/version does not identify the supported player routine')

    def program_base(self):
        return self.args.base

    def command(self, command):
        reply = self.server.request(command)
        if any(s in reply for s in (*GDB_FAILURES, 'ERROR', 'Cannot access memory')):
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
        a4 = self.base + VERSIONS[self.args.version]['a4']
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
            frames, ticks = struct.unpack('>II', self.read(self.args.presentation_stats, 8))
            state.update(scheduled_swaps=frames, ticks_without_viewport=ticks)
        if self.args.input_stats is not None:
            produced, consumed, paused, key, *counts = struct.unpack(
                '>BBBBIII', self.read(self.args.input_stats, 16))
            state.update(queued_key_releases=(produced - consumed) % 16,
                         paused=bool(paused), key_release=key)
            state.update(zip(INPUT_COUNTERS, counts))
        return state

    def fields(self, count=None):
        reply = self.command(f'gdb monitor fields {self.args.fields if count is None else count}')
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
        file, cast, clock = (self.base + offset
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


class FrameReader(Reader):
    def __init__(self, args):
        variant = 'Epic1MB' if args.version == 'hd' else 'Epic'
        listing = args.listing or ROOT / f'tmp/build/release/{variant}.lst'
        self.symbols = {name: int(offset, 16) for offset, name in re.findall(
            r'^([0-9A-Fa-f]{8}) (\w+)$', listing.read_text(encoding='latin1'), re.M)}
        super().__init__(args)
        self.mode = self.read(self.symbol('_epic_presentation_mode'), 1)[0]
        if self.mode not in (1, 2, 3):
            raise ValueError('independent presentation must be enabled for this profile')

    def offset(self, name):
        try:
            return self.symbols[name]
        except KeyError:
            raise ValueError(f'matching vasm listing must include {name}') from None

    def symbol(self, name):
        return self.slave + self.offset(name)

    def jump_target(self, address):
        opcode, target = struct.unpack('>HI', self.read(address, 6))
        if opcode != 0x4ef9:
            raise ValueError('program is not loaded with the expected Epic timing hooks')
        return target

    def program_base(self):
        pointer, hook, offset, *_ = FRAME_LAYOUT[self.args.version]
        if self.args.version == 'hd':
            # The HD startup installs the fake AllocMem entry in low memory.
            self.slave = self.jump_target(0xf3a) - self.offset('fake_allocmem')
        else:
            # Both disk loaders publish the program pointer in their memory list.
            loader_base, = struct.unpack('>I', self.read(0x9c78, 4))
            self.slave = self.jump_target(loader_base + offset) - self.offset(hook)
        header = self.read(self.slave, 26)
        entry, = struct.unpack_from('>H', header, 24)
        if header[:12] != b'\x70\xff\x4e\x75WHDLOADS' or self.slave + entry != self.symbol('_start'):
            raise ValueError('WHDLoad slave header and vasm listing do not match')
        base, = struct.unpack('>I', self.read(self.symbol(pointer), 4))
        if self.jump_target(base + offset) != self.symbol(hook):
            raise ValueError('loaded flight hook and vasm listing do not match')
        return base

    def frame_state(self):
        filename, _, clock_offset = OPENING[self.args.version]
        clock, = struct.unpack('>I', self.read(self.base + clock_offset, 4))
        state = {'clock': clock}
        if self.args.scene:
            name = self.read(self.base + filename, 12).split(b'\0', 1)[0]
            if name != self.args.scene.encode():
                raise ValueError(f'expected {self.args.scene}, found {name!r}')
            state['scheduled_swaps'], = struct.unpack('>I', self.read(self.symbol('_epic_opening_swaps'), 4))
        else:
            source, = struct.unpack('>I', self.read(self.symbol('_epic_input_source'), 4))
            if source != self.base + clock_offset:
                raise ValueError('stop in active flight before measuring')
            swaps, ticks = struct.unpack('>II', self.read(self.symbol('_epic_cockpit_frames'), 8))
            state.update(scheduled_swaps=swaps, detached_ticks=ticks)
            counts = struct.unpack('>III', self.read(self.symbol('_epic_input_dropped'), 12))
            state.update(zip(INPUT_COUNTERS, counts))
            a4 = self.base + VERSIONS[self.args.version]['a4']
            world = 0x1fc if self.args.version == 'mission' else 0
            controls = 0x34 if world else 0
            state['view'], = struct.unpack('>h', self.read(a4 + 0x2f1c + world, 2))
            state['external_view'], = struct.unpack('>h', self.read(a4 + 0x101e + controls, 2))
            state['mission_deadline'], = struct.unpack('>I', self.read(a4 + 0x2fa0 + world, 4))
            state['live_contacts'], = struct.unpack('>H', self.read(a4 + 0x503e + world, 2))
            state['target_selected'] = self.read(a4 + 0x5130 + world, 4) != bytes(4)
            backdrop, = struct.unpack('>I', self.read(a4 + 0x2440 + (0x1f8 if world else 0), 4))
            state['backdrop_offset'] = backdrop - self.base if backdrop else None
        return state

    def cost_ranges(self):
        _, _, _, panel, clear, movie_wait = FRAME_LAYOUT[self.args.version]
        buckets = [('panel_copy', *(self.base + offset for offset in panel)),
                   ('clear', *(self.base + offset for offset in clear))]

        def routine(row, start, end):
            if start in self.symbols and end in self.symbols:
                buckets.append((row, self.symbol(start), self.symbol(end)))

        routine('clear', '_epic_cpu_terrain_clear', '_epic_native_terrain_clear')
        routine('publish_wait', '_epic_wait_publish', '_epic_cockpit_mode')
        if self.args.scene:
            # Native field wait shared by the swap and the movie player.
            wait = self.base + movie_wait
            buckets.append(('swap_wait', wait, wait + 0x0e))
            routine('tick_wait', '_epic_wait_deadline', '_epic_opening_periods')
        else:
            cockpit = '_epic_md_cockpit' if self.args.version == 'mission' else '_epic_cockpit'
            routine('panel_copy', cockpit + '_panel', cockpit + '_panel_end')
            if cockpit + '_retire_poll' in self.symbols:
                routine('swap_wait', cockpit + '_retire_poll', cockpit + '_retire_polled')
            else:
                # The 2.1b and S1 builds polled immediately after swapping.
                start = self.symbol(cockpit + '_draw')
                end = self.symbol('_epic_view_cut' if self.args.version == 'mission'
                                  else '_epic_md_cockpit_origin')
                code = self.read(start, end - start)
                hit = re.search(rb'\xbc\xac(?:\x2e\xf0|\x30\xec)\x67\xfa', code)
                if hit:
                    buckets.append(('swap_wait', start + hit.start(), start + hit.end()))
            routine('tick_wait', '_epic_wait_flight', '_epic_input_enabled')
        return buckets


def frame_costs(header, pcs, ranges, code, base, swaps):
    from capstone import CS_ARCH_M68K, CS_MODE_M68K_030, Cs

    decode = Cs(CS_ARCH_M68K, CS_MODE_M68K_030)
    units = dict.fromkeys(FRAME_ROWS, 0)
    for pc, (time, _, chip, _) in pcs.items():
        for row, first, end in ranges:
            if first <= pc < end:
                units[row] += time
                break
        else:
            offset = pc - base
            if chip and 0 <= offset < len(code):
                op = next(decode.disasm(code[offset:offset + 16], pc, count=1), None)
                if op and '(' in op.op_str and '$dff' not in op.op_str:
                    mnemonic = op.mnemonic.partition('.')[0]
                    dest = op.op_str.rsplit(', ', 1)[-1]
                    rmw = mnemonic in ('or', 'and', 'eor', 'not', 'bset', 'bclr', 'bchg')
                    row = 'chip_rmw_estimate' if rmw and '(' in dest else 'chip_data_estimate'
                    charged = min(time, chip)
                    units[row] += charged
                    time -= charged
            units['other'] += time
    units['unattributed'] = header['gap'] + header.get('high', 0) + header['tail']
    if sum(units.values()) != header['units']:
        raise ValueError('frame cost buckets do not account for the profile window')
    ms_per_unit = 1000 / (header['colorclock_hz'] * header['CYCLE_UNIT'])
    return {row: {'units': time, 'window_ms': time * ms_per_unit,
                  'ms_per_swap': time * ms_per_unit / swaps if swaps else None}
            for row, time in units.items()}


def frames(args):
    r = FrameReader(args)
    if 'exact-fields' not in r.command('gdb monitor harness').split():
        raise ValueError('frames needs native FS-UAE with exact field stops and aprof')
    ranges = r.cost_ranges()
    _, _, _, _, (_, code_end), _ = FRAME_LAYOUT[args.version]
    code = r.read(r.base, code_end)
    r.fields(1)  # Align even when the caller left the CPU at an entry breakpoint.
    before = r.frame_state()
    path = ROOT / 'tmp/timing' / (uuid.uuid4().hex + '.aprof')
    try:
        r.command('gdb monitor aprof start')
        try:
            r.fields()
        finally:
            r.command(f'gdb monitor aprof stop {path}')
        after = r.frame_state()
        elapsed_fields(before, after, args.fields)
        header, pcs, _ = aprof.parse_profile(path.read_text())
        if header['vsyncs'] != args.fields or not pcs:
            raise ValueError('APROF did not capture the full field window')
        if args.profile:
            args.profile.parent.mkdir(parents=True, exist_ok=True)
            path.replace(args.profile)
    finally:
        path.unlink(missing_ok=True)

    counts = {key: (after[key] - before[key]) & 0xffffffff
              for key in ('scheduled_swaps', 'detached_ticks', *INPUT_COUNTERS) if key in before}
    if args.scene:
        counts['script_updates'] = pcs.get(r.base + VERSIONS[args.version]['ship_step'], (0, 0))[1]
    else:
        counts['player_updates'] = pcs.get(r.base + VERSIONS[args.version]['player'], (0, 0))[1]
        if '_epic_flight_early' in r.symbols:
            counts['early_ticks'] = pcs.get(r.symbol('_epic_flight_early'), (0, 0))[1]
    swaps = counts['scheduled_swaps']
    costs = frame_costs(header, pcs, ranges, code, r.base, swaps)
    total_ms = sum(cost['window_ms'] for cost in costs.values())
    result = {'version': args.version, 'scene': args.scene, 'mode': r.mode,
              'fields': args.fields, 'before': before, 'after': after, **counts,
              'scheduled_swaps_per_second': swaps * 1000 / total_ms,
              'window_ms': total_ms, 'chip_bus_ms': total_ms * header['chip_units'] / header['units'],
              'aprof': header, 'costs': costs}
    if args.scanout:
        # Barto scanout tracing can alter cycle-exact execution. Follow the
        # raw cost window with a separate window that compares pixels and swaps.
        r.picture_digest()  # Repark after aprof stop before counting scanout fields.
        start = r.frame_state()
        swap_count = start['scheduled_swaps']
        swap_address = r.symbol('_epic_opening_swaps' if args.scene else '_epic_cockpit_frames')
        swaps_per_field = Counter()
        picture = None
        changes = 0
        for _ in range(args.scanout):
            following = r.picture_digest()
            if picture is not None:
                changes += picture != following
            picture = following
            count, = struct.unpack('>I', r.read(swap_address, 4))
            swaps_per_field[(count - swap_count) & 0xffffffff] += 1
            swap_count = count
        end = r.frame_state()
        elapsed_fields(start, end, args.scanout)
        # Each screenshot shows the scanout ending at the start boundary of
        # its trace. Read counters at the end boundary before this last trace.
        changes += picture != r.picture_digest()
        result['scanout'] = {'fields': args.scanout, 'before': start, 'after': end,
                             'scheduled_swaps': (end['scheduled_swaps'] - start['scheduled_swaps']) & 0xffffffff,
                             'swaps_per_field': dict(sorted(swaps_per_field.items())),
                             'displayed_picture_changes': changes,
                             'displayed_picture_changes_per_second': changes * args.fields * 1000
                             / (args.scanout * total_ms)}
    return result


def print_frame_report(result):
    scene = result['scene'] or f"flight (view {result['before']['view']}/{result['before']['external_view']})"
    print(f"{result['version']} {scene}, {result['fields']} fields, {result['window_ms']:.1f} ms")
    print(f"{result['scheduled_swaps']} scheduled swaps ({result['scheduled_swaps_per_second']:.2f}/s)")
    if 'scanout' in result:
        scan = result['scanout']
        print(f"Scanout over the following {scan['fields']} fields: {scan['displayed_picture_changes']} "
              f"picture changes ({scan['displayed_picture_changes_per_second']:.2f}/s), "
              f"{scan['scheduled_swaps']} scheduled swaps, {max(scan['swaps_per_field'])} max per field")
    if 'detached_ticks' in result:
        print(f"{result['player_updates']} player updates, {result['detached_ticks']} detached ticks, "
              f"{result['late_ticks']} late ticks, {result['clock_rebases']} clock rebases")
        if 'early_ticks' in result:
            print(f"{result['early_ticks']} ticks started in the swap gap")
    else:
        print(f"{result['script_updates']} actor script updates")
    print('\n| Flat PC cost | Window ms | ms per scheduled swap |\n|---|---:|---:|')
    for row, title in FRAME_ROWS.items():
        cost = result['costs'][row]
        mean = '–' if cost['ms_per_swap'] is None else f"{cost['ms_per_swap']:.2f}"
        if row == 'swap_wait' and result['scene']:
            title = 'Native movie field wait'
        print(f"| {title} | {cost['window_ms']:.2f} | {mean} |")
    swaps = result['scheduled_swaps']
    if swaps:
        print(f"| Total | {result['window_ms']:.2f} | {result['window_ms'] / swaps:.2f} |")
    print(f"\nChip-bus time across all rows: {result['chip_bus_ms']:.2f} ms")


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
        for counter in ('scheduled_swaps', 'ticks_without_viewport', *INPUT_COUNTERS):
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
    q = sub.add_parser('frames', help='profile flat PC costs and count published and displayed pictures')
    q.add_argument('--version', choices=VERSIONS, default='v2')
    q.add_argument('--listing', type=Path, help='vasm listing for the loaded slave (default: release build)')
    q.add_argument('--scene', choices=SCENES, help='profile this cinematic instead of active flight')
    q.add_argument('--fields', type=int, default=250)
    q.add_argument('--scanout', type=int, nargs='?', const=30,
                   help='follow the profile with N one-field pixel captures (default: 30)')
    q.add_argument('--out', type=Path, help='save JSON under tmp/')
    q.add_argument('--profile', type=Path, help='save the raw APROF capture under tmp/')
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
    if args.command in ('flight', 'opening', 'frames') and not 1 <= args.fields <= 6000:
        p.error('fields must be 1..6000')
    if args.command in ('flight', 'opening') and not 1 <= args.windows <= 20:
        p.error('windows must be 1..20')
    if args.command == 'frames' and args.scanout is not None and not 1 <= args.scanout <= 6000:
        p.error('scanout fields must be 1..6000')
    for name in ('out', 'profile'):
        path = getattr(args, name, None)
        if path is not None:
            path = path.resolve()
            if not path.is_relative_to(ROOT / 'tmp'):
                p.error(f'--{name} must be inside this game’s ignored tmp/')
            setattr(args, name, path)
    if args.out is not None and args.out == getattr(args, 'profile', None):
        p.error('--out and --profile need different paths')
    try:
        result = globals()[args.command](args)
    except (ValueError, RuntimeError, OSError) as error:
        p.error(str(error))
    text = json.dumps(result, indent=2) + '\n'
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(text)
    if args.command == 'frames':
        print_frame_report(result)
    else:
        print(text, end='')


if __name__ == '__main__':
    main()
