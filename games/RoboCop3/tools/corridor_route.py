"""Run a field-indexed corridor route in a private FS-UAE instance."""

import argparse
from hashlib import sha256
from itertools import pairwise
import json
import os
from pathlib import Path
import re
from struct import unpack
import subprocess
import sys
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parents[1] / 'common/tools'))
from game_server import game_server
from amigaxdev.gdbserve import GDB_FAILURES, profile, require_harness

OVERLAY = 0x17000
TITLE = 0x147c8
MANUAL_ENTRY = 0x14978
MANUAL_DIGIT = 0x1499c
LOOP = OVERLAY + 0x5ca
LOOP_CODE = '610000244eb90002613861000060'
MEDIA_MENU = OVERLAY + 0x20d8
EXIT = OVERLAY + 0x36a
RASTER_CALLS = (OVERLAY + 0x6e6, OVERLAY + 0x6fe)
AIM_READ = OVERLAY + 0x724
RASTER_PROBE_PASS = 4
PACE_COUNTERS = ('field', 'deadline', 'updates', 'ready', 'shown', 'skipped',
                 'logical_image', 'last_step', 'late', 'period', 'interpolated',
                 'exact_ready', 'missed_draw', 'objects', 'contacts', 'hits', 'rejected_type',
                 'input_epoch', 'raster_late', 'pending_image', 'logical_due', 'fast_rasters',
                 'foreground_pen', 'interrupt_pen', 'interrupt_reads', 'frame_aim', 'fire_state',
                 'movement_input', 'scheduled', 'move_origin', 'frame_elapsed', 'input_overruns',
                 'message', 'display_score')
PACE_MODES = {'shown': 1, 'skipped': 2, 'interpolated': 3, 'captured': 4}
ROUTE_KEYS = {'tower': 0x50, 'alley': 0x51}
INPUTS = {
    8: ('input JOY1_2ND_BUTTON 1',),
    28: ('mouse 15 0',),
    36: ('mouse 15 0',),
    44: ('mouse 15 0',),
    128: ('input JOY1_2ND_BUTTON 0', 'input JOY1_FIRE_BUTTON 1'),
    148: ('input JOY1_FIRE_BUTTON 0',),
}
WALL_INPUTS = {
    140: ('input JOY1_2ND_BUTTON 1',),
    250: ('input JOY1_2ND_BUTTON 0', 'input JOY1_FIRE_BUTTON 1'),
    270: ('input JOY1_FIRE_BUTTON 0',),
}
ENCOUNTER_INPUTS = {
    8: ('input JOY1_2ND_BUTTON 1', 'mouse 0 25'),
    230: ('input JOY1_FIRE_BUTTON 1',),
    580: ('input JOY1_2ND_BUTTON 0', 'input JOY1_FIRE_BUTTON 0'),
    600: ('mouse 3 0',),
}
INTERCEPT_INPUTS = {
    8: ('input JOY1_2ND_BUTTON 1',),
    232: ('input JOY1_FIRE_BUTTON 1',),
    373: ('input JOY1_2ND_BUTTON 0',),
    504: ('input JOY1_FIRE_BUTTON 0',),
}

# Each range is read from a parked field boundary.
STATE = (
    ('score', 0x806, 4),
    ('display_and_draw_buffers', 0x171dc, 8),
    ('aim_color', 0x17814, 2),
    ('elapsed_and_render_flags', 0x1794e, 4),
    ('shots_and_flash', 0x179ac, 4),
    ('stage_timer', 0x17a2e, 2),
    ('energy', 0x25f24, 2),
    ('terminations', 0x26ff4, 2),
    ('mouse_aim_and_buttons', 0x26294, 12),
    ('player_pose', 0x26ee8, 28),
    ('active_projectile', 0x29d4c, 2),
    ('projectile_position_and_velocity', 0x29f64, 36),
    ('enemy_counter', 0x2a084, 2),
    ('rng', 0x33568, 8),
)


def monitor(gdb, command, timeout=30):
    reply = gdb.cmd(f'monitor {command}', timeout=timeout)
    if any(error in reply for error in GDB_FAILURES):
        raise RuntimeError(f'monitor {command}: {reply[-500:]}')


def fields(gdb, count):
    monitor(gdb, f'fields {count}', timeout=90)


def key(gdb, raw, duration=8):
    monitor(gdb, f'key {raw:02x} 1')
    fields(gdb, duration)
    monitor(gdb, f'key {raw:02x} 0')
    fields(gdb, 4)


def breakpoint(gdb, address, condition=None, timeout=90):
    gdb.cmd(f'break *{address:#x}')
    if condition:
        reply = gdb.cmd(f'condition $bpnum {condition}')
        if reply:
            raise RuntimeError(f'breakpoint condition: {reply}')
    try:
        reply = gdb.cmd('continue', timeout=timeout)
    except TimeoutError:
        raise RuntimeError(f'breakpoint {address:#x} did not arrive within {timeout} seconds') from None
    if not re.search(rf'Breakpoint \d+, 0x0*{address:x}\b', reply):
        raise RuntimeError(f'expected breakpoint {address:#x}: {reply[-500:]}')
    gdb.cmd('delete')


def read_state(gdb, ranges):
    reply = gdb.cmd('\n'.join(f'x/{length}bx {address:#x}'
                              for _, address, length in ranges))
    data = {}
    for line in reply.splitlines():
        match = re.fullmatch(r'0x([0-9a-f]+)(?: <[^>]*>)?:\s+(.*)', line)
        if match:
            address = int(match[1], 16)
            for offset, value in enumerate(match[2].split()):
                data[address + offset] = int(value, 16)
    return {name: bytes(data[address + offset] for offset in range(length)).hex()
            for name, address, length in ranges}


def code(gdb, address, expected):
    actual = read_state(gdb, [('code', address, len(expected) // 2)])['code']
    if actual != expected:
        raise RuntimeError(f'unrecognized code at {address:#x}: {actual}')


def select_arcade_stage(gdb, selection, *, reentry=False):
    if reentry:
        code(gdb, MEDIA_MENU, '4eb90001cdfeb03c00ff67f4')
        monitor(gdb, f'key {selection:02x} 1')
        entry = 4 * (selection - 0x50)
        breakpoint(gdb, MEDIA_MENU + 12, f'($d0 & 0xffff) == {entry}')
        monitor(gdb, f'key {selection:02x} 0')
    else:
        fields(gdb, 4)
        key(gdb, selection)


def enter_corridor(gdb, mode, paced, *, reentry=False):
    select_arcade_stage(gdb, ROUTE_KEYS[mode], reentry=reentry)
    pacing_state = None
    if paced:
        condition = f'*(unsigned int *){LOOP + 10:#x} == 0x61000060'
        breakpoint(gdb, LOOP, condition)
        code(gdb, LOOP, '4eb9')
        code(gdb, LOOP + 6, '4e714e71')
        target = int(read_state(gdb, [('target', LOOP + 2, 4)])['target'], 16)
        pacing_state = target - 4 * len(PACE_COUNTERS)
        code(gdb, pacing_state - 4, b'RCP1'.hex())
    else:
        breakpoint(gdb, LOOP, f'*(unsigned int *){LOOP:#x} == 0x61000024'
                   f' && *(unsigned int *){LOOP + 4:#x} == 0x4eb90002')
        code(gdb, LOOP, LOOP_CODE)
    stage = int(read_state(gdb, [('stage', 0x802, 2)])['stage'], 16)
    if stage != ROUTE_KEYS[mode] - 0x50:
        raise RuntimeError(f'{mode}: selected arcade stage {stage}')
    # Finish the partial entry field and settle at a vsync before field zero.
    fields(gdb, 1)
    return pacing_state


def open_arcade(gdb, ntsc):
    breakpoint(gdb, TITLE)
    fields(gdb, 16)
    monitor(gdb, 'key 44 1')
    breakpoint(gdb, MANUAL_ENTRY)
    code(gdb, MANUAL_ENTRY, '0c3900ff00011d62')
    monitor(gdb, 'key 44 0')
    fields(gdb, 4)
    for digit in range(3):
        monitor(gdb, 'key 01 1')
        breakpoint(gdb, MANUAL_DIGIT)
        monitor(gdb, 'key 01 0')
        if digit < 2:
            breakpoint(gdb, MANUAL_ENTRY)
        fields(gdb, 4)
    wait_for_menu(gdb, '$d4 == 3', timeout=180)
    fields(gdb, 32)
    key(gdb, 0x50, duration=12)
    wait_for_menu(gdb, '$d4 == 2')
    fields(gdb, 32)
    key(gdb, 0x51, duration=12)
    fields(gdb, 1900 if ntsc else 1550)
    wait_for_menu(gdb, '$d4 == 5')


def wait_for_menu(gdb, condition, timeout=90):
    breakpoint(gdb, MEDIA_MENU, f'({condition})'
               f' && *(unsigned int *){MEDIA_MENU:#x} == 0x4eb90001', timeout)
    code(gdb, MEDIA_MENU, '4eb90001cdfeb03c00ff67f4')


def route_state(gdb, pacing_state):
    ranges = STATE
    if pacing_state is not None:
        ranges += (('pacing', pacing_state, 4 * len(PACE_COUNTERS)),)
    sample = read_state(gdb, ranges)
    if pacing_state is not None:
        data = bytes.fromhex(sample['pacing'])
        sample['pacing'] = dict(zip(PACE_COUNTERS, unpack('>' + 'I' * len(PACE_COUNTERS), data)))
    return sample


def capture_bitmap(gdb, start, scratch):
    end = start + 32000
    error = gdb.cmd(f'dump binary memory {scratch.relative_to(ROOT)} {start:#x} {end:#x}')
    if error:
        raise RuntimeError(f'could not read corridor bitmap: {error}')
    return sha256(scratch.read_bytes()).hexdigest()


def replay(gdb, pacing_state, schedule, length, preview=None, viewport_capture=None,
           visibility_capture=None):
    samples = []
    previous_viewport = None
    previous_ready = 0
    for field in range(length + 1):
        sample = route_state(gdb, pacing_state)
        samples.append(sample)
        if viewport_capture:
            pointer = sample['display_and_draw_buffers'][:8]
            if pointer != previous_viewport:
                hashes, scratch = viewport_capture
                start = int(pointer, 16)
                if not 0 < start <= 0x100000 - 32000:
                    raise RuntimeError(f'corridor display is outside Chip RAM at field {field}')
                hashes[field] = capture_bitmap(gdb, start, scratch)
                previous_viewport = pointer
        if visibility_capture:
            pace = sample['pacing']
            ready = pace['ready']
            if ready != previous_ready:
                hashes, scratch = visibility_capture
                if ready != previous_ready + 1 or not pace['logical_image']:
                    raise RuntimeError(f'missing corridor visibility image at field {field}')
                hashes[ready] = capture_bitmap(gdb, pace['logical_image'], scratch)
                previous_ready = ready
        if field == length:
            break
        for event in schedule.get(field, ()):
            monitor(gdb, event)
        if (preview and field >= 32 and
                samples[-1]['pacing']['interpolated'] > samples[-2]['pacing']['interpolated']):
            target, trace_path = preview
            _, trace = profile(gdb, 1, trace_path)
            if not trace.fields[0].shot:
                raise RuntimeError('the midpoint field has no screenshot')
            with target.open('xb') as output:
                output.write(trace.fields[0].shot)
            preview = None
        else:
            fields(gdb, 1)
    if preview:
        raise RuntimeError('there was no midpoint to photograph')
    positions = {sample['player_pose'][8:32] for sample in samples}
    aims = {sample['mouse_aim_and_buttons'][:8] for sample in samples}
    fire_counts = {sample['shots_and_flash'][:4] for sample in samples}
    if min(len(positions), len(aims), len(fire_counts)) < 2:
        raise RuntimeError('route failed to exercise movement, aim or firing')
    return samples


def compare_world(result, reference):
    """Compare gameplay and logical clocks while allowing different publications."""
    for key in ('variant', 'mode', 'machine', 'inputs', 'input_by_field', 'cursor_by_field'):
        if result.get(key) != reference.get(key):
            raise RuntimeError(f'world comparison requires matching {key}')

    different_rasters = bool(result.get('fast_raster')) != bool(reference.get('fast_raster'))

    def world(sample):
        values = {key: value for key, value in sample.items()
                  if key not in ('display_and_draw_buffers', 'pacing')}
        pace = sample['pacing']
        values.update({key: pace[key] for key in
                       ('field', 'deadline', 'updates', 'ready', 'last_step',
                        'late', 'period', 'contacts', 'hits', 'input_epoch', 'raster_late',
                        'interrupt_pen', 'interrupt_reads', 'frame_aim', 'fire_state',
                        'movement_input', 'scheduled', 'move_origin', 'frame_elapsed',
                        'input_overruns', 'message', 'display_score')})
        # The faster raster can finish its foreground read earlier. The
        # field handler's pen and read count still match on every field.
        if pace['updates'] == pace['ready'] or not different_rasters:
            values['foreground_pen'] = pace['foreground_pen']
        return values

    for field, (current, control) in enumerate(zip(result['samples'], reference['samples'], strict=True)):
        current, control = world(current), world(control)
        changes = [key for key in current if current[key] != control[key]]
        if changes:
            raise RuntimeError(f'field {field}: world state differs in {", ".join(changes)}')
    if ('reentry' in result) != ('reentry' in reference):
        raise RuntimeError('world comparison requires matching re-entry coverage')
    if 'reentry' in result and world(result['reentry']) != world(reference['reentry']):
        raise RuntimeError('world state differs at re-entry')
    for key, unit in (('viewport_hashes', 'field'), ('visibility_hashes', 'update')):
        a, b = result.get(key, {}), reference.get(key, {})
        if a != b:
            first = min(int(index) for index in a.keys() | b.keys() if a.get(index) != b.get(index))
            raise RuntimeError(f'corridor {key} differ at {unit} {first}')


def check_intercept(samples):
    hits = [(before, after) for before, after in pairwise(samples)
            if before['pacing']['hits'] < after['pacing']['hits']]
    if len(hits) != 1:
        raise RuntimeError(f'Alley route expected one interception, recorded {len(hits)}')
    before, after = hits[0]
    if (int(after['score'], 16) - int(before['score'], 16) != 50
            or int(before['active_projectile'], 16) == 0
            or int(after['active_projectile'], 16) != 0
            or after['pacing']['interrupt_pen'] != 12):
        raise RuntimeError('interception did not remove the projectile and award 50 points')


def check_late_step(samples):
    executed = [sample for before, sample in pairwise(samples)
                if sample['pacing']['updates'] != before['pacing']['updates']]
    delayed = [sample for sample in executed
               if sample['pacing']['last_step'] != sample['pacing']['scheduled']]
    if len(delayed) != 1:
        raise RuntimeError(f'expected one overdue corridor step, recorded {len(delayed)}')
    sample = delayed[0]
    pace = sample['pacing']
    scheduled = next(s for s in samples if s['pacing']['field'] == pace['scheduled'])
    aim, _, _, forward, _ = unpack('>I4H', bytes.fromhex(scheduled['mouse_aim_and_buttons']))
    live_aim = int(sample['mouse_aim_and_buttons'][:8], 16)
    following = executed[executed.index(sample) + 1]['pacing']
    if (pace['last_step'] - pace['scheduled'] != 3 or pace['input_overruns']
            or pace['frame_aim'] != aim or live_aim == aim
            or pace['movement_input'] & 0xffff != forward
            or int(sample['mouse_aim_and_buttons'][16:20], 16) == forward
            or pace['frame_elapsed'] != pace['period']
            or following['scheduled'] != pace['deadline']
            or following['last_step'] != following['scheduled']):
        raise RuntimeError('overdue corridor step lost its scheduled input, movement interval or cadence')


def check_input_overrun(samples):
    overrun = next((sample['pacing'] for sample in samples if sample['pacing']['input_overruns']), None)
    final = samples[-1]['pacing']
    if (overrun is None or final['input_overruns'] != 1 or final['late'] != 1
            or overrun['scheduled'] != overrun['last_step']
            or overrun['frame_elapsed'] != overrun['period']
            or overrun['deadline'] != overrun['scheduled'] + overrun['period']
            or final['updates'] <= overrun['updates']):
        raise RuntimeError('the corridor did not rebase and recover after losing a historical input')


def leave_corridor(gdb, *, reenter, dismiss):
    code(gdb, EXIT, '2e79000174dc')
    monitor(gdb, 'key 45 1')
    breakpoint(gdb, EXIT)
    monitor(gdb, 'key 45 0')
    if reenter:
        return_to_arcade(gdb, dismiss=dismiss)


def return_to_arcade(gdb, *, dismiss):
    if dismiss:
        for _ in range(2):
            fields(gdb, 250)
            key(gdb, 0x44)
    wait_for_menu(gdb, '$d4 == 2 || $d4 == 5', timeout=180)
    gdb.cmd('maintenance flush register-cache')
    reply = gdb.cmd('info registers d4')
    if re.match(r'd4\s+0x2\b', reply):
        key(gdb, 0x51)
        wait_for_menu(gdb, '$d4 == 5')
    elif not re.match(r'd4\s+0x5\b', reply):
        raise RuntimeError(f'unexpected menu after Escape: {reply}')


def probe_raster(gdb, skip):
    """Measure the aim read after both normal or both omitted raster submissions."""
    code(gdb, AIM_READ, '4eb900026ffe33c000017814')
    targets = []
    for site in RASTER_CALLS:
        code(gdb, site, '4eb9')
        targets.append(int(read_state(gdb, [('target', site + 2, 4)])['target'], 16))
    target, second = targets
    if target != second:
        raise RuntimeError('corridor raster calls use different targets')
    code(gdb, target - 6, b'RCR1'.hex())
    breakpoint(gdb, RASTER_CALLS[0], f'*(unsigned short *)0x2a084 == {RASTER_PROBE_PASS}')
    before = read_state(gdb, STATE)
    breakpoint(gdb, AIM_READ)
    aim = read_state(gdb, STATE)
    x, y = unpack('>HH', bytes.fromhex(aim['mouse_aim_and_buttons'][:8]))
    draw_buffer = int(aim['display_and_draw_buffers'][8:], 16)
    offset = 40 * (y + 26) + (x + 1) // 8
    bit = 7 - (x + 1) % 8
    planes = read_state(gdb, [(plane, draw_buffer + offset + 8000 * plane, 1)
                              for plane in range(4)])
    pixel = sum(((int(value, 16) >> bit) & 1) << plane for plane, value in planes.items())
    breakpoint(gdb, AIM_READ + 12)
    after = read_state(gdb, STATE)
    if pixel != int(after['aim_color'], 16):
        raise RuntimeError('aim result differs from the four sampled bitplanes')
    calls_skipped = int(read_state(gdb, [('skips', target - 2, 2)])['skips'], 16)
    if calls_skipped != (2 if skip else 0):
        raise RuntimeError(f'expected {"two" if skip else "zero"} skipped calls, got {calls_skipped}')
    impact = read_state(gdb, [('entry', 0x29b5e + 8 * pixel, 8)])['entry']
    return dict(calls_skipped=calls_skipped, before=before, aim=aim, after=after,
                pixel=pixel, impact_record_template=impact)


def identity(server, variant):
    run_dir = Path(server.run_dir)
    drives = run_dir / 'dh1'
    names = [drives / f'Disk.{index}' for index in range(1, 4)]
    names.extend(drives / name for name in (f'{variant}.slave', 'WHDLoad'))
    hashes = {path.name: sha256(path.read_bytes()).hexdigest() for path in names}
    emulator = Path(os.environ.get('FSUAE') or os.environ['FSUAE_ARM'])
    hashes['FS-UAE'] = sha256(emulator.read_bytes()).hexdigest()
    config = (run_dir / 'fsuae/Cache/Logs/debug.uae').read_text()
    keys = {'cpu_model', 'mmu_model', 'cpu_frequency', 'cpu_speed', 'ntsc',
            'chipmem_size', 'fastmem_size', 'z3mem_size', 'cpu_cycle_exact',
            'cpu_memory_cycle_exact', 'cpu_data_cache', 'blitter_cycle_exact',
            'immediate_blits'}
    settings = {}
    for line in config.splitlines():
        name, _, value = line.partition('=')
        if name in keys:
            settings[name] = value
    return hashes, settings


def verify_inputs():
    for line in (ROOT / 'inputs.sha256').read_text().splitlines():
        digest, name = line.split()
        if sha256((ROOT / 'tmp/archives' / name).read_bytes()).hexdigest() != digest:
            raise RuntimeError(f'input checksum mismatch: {name}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=ROUTE_KEYS)
    parser.add_argument('output', type=Path, help='new JSON file under tmp/')
    experiment = parser.add_mutually_exclusive_group()
    experiment.add_argument('--probe', choices=('normal', 'skip'), help='single-frame raster probe')
    experiment.add_argument('--pace', choices=PACE_MODES, help='fixed cadence comparison')
    parser.add_argument('--fast-raster', action='store_true', help='draw the logical image in Fast RAM')
    parser.add_argument('--viewport-hashes', action='store_true', help='hash each displayed bitmap')
    parser.add_argument('--visibility-hashes', action='store_true', help='hash each completed logical image')
    parser.add_argument('--same-world-as', type=Path, help='compare with a paced control capture')
    parser.add_argument('--midpoint-shot', action='store_true', help='save an interpolated field as PNG')
    parser.add_argument('--gameplay-only', action='store_true', help='finish at Escape without re-entry')
    scenario = parser.add_mutually_exclusive_group()
    scenario.add_argument('--wall', action='store_true', help='turn and walk into the Tower lobby wall')
    scenario.add_argument('--encounter', action='store_true', help='advance and fire along the alley')
    scenario.add_argument('--intercept', action='store_true', help='shoot down an Alley projectile')
    scenario.add_argument('--late-step', action='store_true', help='delay one paced world update')
    scenario.add_argument('--input-overrun', action='store_true',
                          help='delay a corridor step beyond its input history')
    args = parser.parse_args()
    if args.wall and (args.mode != 'tower' or not args.pace):
        parser.error('--wall requires the Tower route and --pace')
    if (args.late_step or args.input_overrun) and (args.mode != 'tower' or not args.pace or args.same_world_as):
        parser.error('the delay fixtures require a paced Tower replay without a direct world comparison')
    if args.encounter and args.mode != 'alley':
        parser.error('--encounter requires the alley route')
    if args.same_world_as and not args.pace:
        parser.error('--same-world-as requires --pace')
    if args.fast_raster and not args.pace:
        parser.error('--fast-raster requires --pace')
    if args.visibility_hashes and not args.pace:
        parser.error('--visibility-hashes requires --pace')
    if args.viewport_hashes and args.probe:
        parser.error('--viewport-hashes requires a field replay')
    if args.midpoint_shot and (args.pace != 'interpolated' or args.same_world_as):
        parser.error('--midpoint-shot needs an interpolated run without a comparison')
    os.chdir(ROOT)
    target = args.output.resolve()
    if not target.is_relative_to(ROOT / 'tmp') or target.exists():
        parser.error('output must be a new file inside tmp/')
    variant = os.environ.get('VARIANT') or 'RoboCop3'
    if variant not in ('RoboCop3', 'RoboCop3NTSC'):
        parser.error('VARIANT must be RoboCop3 or RoboCop3NTSC')
    if args.intercept and (variant != 'RoboCop3NTSC' or args.mode != 'alley' or not args.pace):
        parser.error('--intercept requires the NTSC Alley route and --pace')
    verify_inputs()
    setup = os.environ.get('SETUP', 'a500+-020')
    instance = 'corridor-' + uuid4().hex[:12]
    os.environ.update(GAME=ROOT.name, SETUP=setup, VARIANT=variant, INSTANCE=instance, WARP='1',
                      DETERMINISTIC='1', WINDOW='none', JOY0='none', COREDUMP='0')
    if args.probe:
        os.environ['BUILD'] = 'verify'
        selection = RASTER_PROBE_PASS if args.probe == 'skip' else 0
        os.environ['WHD_ARGS'] = f'{os.environ.get("WHD_ARGS", "")} CUSTOM5={selection}'.strip()
    if args.pace:
        os.environ['BUILD'] = 'verify'
        selection = PACE_MODES[args.pace]
        os.environ['WHD_ARGS'] = f'{os.environ.get("WHD_ARGS", "")} CUSTOM4={selection}'.strip()
    if args.fast_raster:
        os.environ['WHD_ARGS'] += ' CUSTOM2=7'
    if args.wall:
        os.environ['WHD_ARGS'] += ' CUSTOM3=1'
    if args.intercept:
        os.environ['WHD_ARGS'] += ' CUSTOM3=2'
    if args.late_step:
        os.environ['WHD_ARGS'] += ' CUSTOM3=8'
    if args.input_overrun:
        os.environ['WHD_ARGS'] += ' CUSTOM3=9'
    server = game_server('corridor', profile_window=False)
    try:
        gdb = server.boot()
        require_harness(gdb, 'key', 'fields', 'mouse', 'input', 'exact-fields')
        hashes, settings = identity(server, variant)
        result = dict(variant=variant, setup=setup, mode=args.mode,
                      inputs=hashes, machine=settings, whd_args=os.environ.get('WHD_ARGS', ''),
                      fast_raster=args.fast_raster)
        ntsc = variant == 'RoboCop3NTSC'
        if (settings.get('ntsc') == 'true') != ntsc:
            raise RuntimeError(f'{variant}: unexpected video standard {settings.get("ntsc")}')
        open_arcade(gdb, ntsc)
        print(f'Headlines reached, entering {args.mode}', flush=True)
        pacing_state = enter_corridor(gdb, args.mode, args.pace)
        route_error = None
        if args.probe:
            result['raster_probe'] = probe_raster(gdb, args.probe == 'skip')
        else:
            schedule, length = INPUTS, 160
            if args.wall:
                schedule, length = WALL_INPUTS, 280
                result['cursor_by_field'] = {8: 213, 14: 266, 20: 319, 121: 266, 127: 213, 133: 160}
            if args.encounter:
                schedule, length = ENCOUNTER_INPUTS, 620
            if args.intercept:
                schedule, length = INTERCEPT_INPUTS, 540
                result['cursor_by_field'] = {8: (160, 75), 374: (0, 75),
                                             411: (160, 75), 492: (153, 67)}
            if args.late_step:
                due = 48 if ntsc else 40
                schedule = {**INPUTS,
                            due: ('mouse 21 0', 'input JOY1_2ND_BUTTON 0'),
                            due + 6: ('input JOY1_2ND_BUTTON 1',)}
            preview = None
            if args.midpoint_shot:
                target.parent.mkdir(parents=True, exist_ok=True)
                preview = (target.with_suffix('.png'), Path(server.run_dir) / 'midpoint.bin')
            viewport_capture = None
            visibility_capture = None
            if args.viewport_hashes:
                viewport_capture = ({}, Path(server.run_dir) / 'visible.bin')
                result['viewport_hashes'] = viewport_capture[0]
            if args.visibility_hashes:
                visibility_capture = ({}, Path(server.run_dir) / 'visibility.bin')
                result['visibility_hashes'] = visibility_capture[0]
            samples = replay(gdb, pacing_state, schedule, length, preview, viewport_capture, visibility_capture)
            if args.fast_raster and not samples[-1]['pacing']['fast_rasters']:
                raise RuntimeError('the corridor replay did not draw a Fast RAM logical image')
            if args.wall and samples[-1]['pacing']['contacts'] == 0:
                raise RuntimeError('Tower wall route recorded no collision')
            if args.intercept:
                check_intercept(samples)
            result.update(input_by_field=schedule, samples=samples)
            print('Replay complete, checking Escape', flush=True)
            try:
                leave_corridor(gdb, reenter=not args.gameplay_only, dismiss=bool(args.pace))
                if not args.gameplay_only:
                    pacing_state = enter_corridor(gdb, args.mode, args.pace, reentry=True)
                    result['reentry'] = route_state(gdb, pacing_state)
            except RuntimeError as exc:
                result['exit_or_reentry_error'] = str(exc)
                route_error = exc
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open('x') as output:
            json.dump(result, output, indent=2)
            output.write('\n')
        if route_error:
            raise route_error
        if args.late_step:
            check_late_step(samples)
        if args.input_overrun:
            check_input_overrun(samples)
        if args.same_world_as:
            compare_world(json.loads(target.read_text()),
                          json.loads(args.same_world_as.read_text()))
            print('Matched gameplay and logical clocks', flush=True)
    finally:
        if server.g is not None:
            server.g.p.kill()
            server.g.p.wait(timeout=5)
        subprocess.run(['/bin/bash', server.run_script, 'stop'], check=True, timeout=10)


if __name__ == '__main__':
    main()
