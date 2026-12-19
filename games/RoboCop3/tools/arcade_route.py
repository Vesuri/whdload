"""Capture the driving, flight and duel clocks at field boundaries."""

import argparse
from bisect import bisect_right
from collections import Counter
from hashlib import sha256
from itertools import groupby, pairwise
import json
import os
from pathlib import Path
from struct import unpack
import subprocess
from uuid import uuid4

from corridor_route import (
    ROOT, breakpoint, code, fields, game_server, identity,
    monitor, open_arcade, read_state, require_harness, return_to_arcade, verify_inputs,
    select_arcade_stage,
)


PACE_OPTIONS = {'shown': 1, 'skipped': 2, 'held': 5, 'held-control': 6, 'snapshot': 7,
                'interpolated': 8, 'road-scanline': 9, 'decoupled': 8,
                'duel-scanline': 12, 'duel-query': 13}
INTERPOLATED_OPTIONS = {'flight': 8, 'drive': 10, 'duel': 11}
PACE_COUNTERS = ('field', 'deadline', 'steps', 'late', 'drawn', 'skipped', 'period', 'suppress',
                 'last_step', 'step_elapsed', 'step_speed', 'road_color', 'held',
                 'replayed', 'fallback', 'previews', 'preview_late', 'spans_reduced', 'spans_culled',
                 'preview_ready', 'preview_deferred', 'snapshot_reject', 'pen_queries', 'pen_fallback',
                 'arena_reuses', 'preview_cancelled', 'impact_starts', 'impact_ends',
                 'impact_late', 'formation_moved', 'actual_start', 'historical_inputs',
                 'input_overruns', 'step_aim', 'fast_previews')
STEP_SITES = {'drive': 0x17218, 'flight': 0x171cc, 'duel': 0x172f8}
CLOCK_SITES = {'drive': (0x29464, 0x29408), 'flight': (0x24a1c, 0x24a10),
               'duel': (0x4f0b2, 0x4f0b2)}
PLANE_BYTES = 8000
VIEWPORT_BYTES = 4 * PLANE_BYTES
DRIVE_CLIP_BOTTOM = 0x7905a


def enter_stage(gdb, mode, ntsc, paced=False, *, reentry=False):
    selection = {'drive': 0x52, 'flight': 0x53, 'duel': 0x54}[mode]
    select_arcade_stage(gdb, selection, reentry=reentry)
    if mode == 'drive' and paced:
        breakpoint(gdb, 0x1721e, '*(unsigned int *)0x1721e == 0x4eb90001')
    elif mode == 'drive':
        signature = '4eb9000219f0' if ntsc else '4eb900021a4e'
        breakpoint(gdb, 0x17218, f'*(unsigned int *)0x17218 == 0x{signature[:8]}')
        code(gdb, 0x17218, signature)
    elif mode == 'flight' and paced:
        breakpoint(gdb, 0x171d2, '*(unsigned int *)0x171d8 == 0x0c390002'
                   ' && *(unsigned char *)0x176a4 == 0', timeout=180)
    elif mode == 'flight':
        breakpoint(gdb, 0x171cc, '*(unsigned int *)0x171cc == 0x4eb90001'
                   ' && *(unsigned char *)0x176a4 == 0', timeout=180)
        signature = '4eb900018a564eb9000187c8' if ntsc else '4eb900018a624eb9000187c8'
        code(gdb, 0x171cc, signature)
    else:
        breakpoint(gdb, 0x17310, '*(unsigned int *)0x17310 == 0x4eb90004'
                   ' && *(unsigned short *)0x4f1f0 > 0')
        code(gdb, 0x17310, '4eb90004f42c')
    fields(gdb, 1)
    if paced:
        step = STEP_SITES[mode]
        code(gdb, step, '4eb9')
        call = read_state(gdb, [('destination', step + 2, 4)])['destination']
        counters = int(call, 16) - 4 * len(PACE_COUNTERS)
        code(gdb, counters - 4, b'RAP1'.hex())
        return counters


def sample_stage(gdb, ranges, pacing):
    if pacing is None:
        return read_state(gdb, ranges)
    state = read_state(gdb, ranges + (('pace', pacing, 4 * len(PACE_COUNTERS)),))
    values = unpack('>' + 'I' * len(PACE_COUNTERS), bytes.fromhex(state['pace']))
    state['pace'] = dict(zip(PACE_COUNTERS, values))
    return state


def hash_viewport(bitmap, sample):
    if 'viewport_clip_bottom' not in sample:
        return sha256(bitmap).hexdigest()
    rows = int(sample['viewport_clip_bottom'], 16) + 1
    visible_bytes = rows * 40
    if visible_bytes > PLANE_BYTES:
        raise RuntimeError(f'invalid driving viewport height {rows}')
    return sha256(b''.join(bitmap[offset:offset + visible_bytes]
                           for offset in range(0, VIEWPORT_BYTES, PLANE_BYTES))).hexdigest()


def compare_updates(result, reference):
    for key in ('variant', 'mode', 'inputs', 'machine', 'input_by_field', 'flight_crash',
                'drive_collision', 'flight_finish', 'mission_finish', 'flight_formation',
                'reentry_mode'):
        if result.get(key) != reference.get(key):
            raise RuntimeError(f'update comparison requires matching {key}')
    if not all(replay.get('exit_verified', True) for replay in (result, reference)):
        raise RuntimeError('the replay did not reach its exit handler')
    samples = result['samples']
    baseline = reference['samples']
    if len(samples) != len(baseline):
        raise RuntimeError('update comparison requires matching replay lengths')
    for replay in (samples, baseline):
        if not replay or 'pace' not in replay[-1]:
            raise RuntimeError('update comparison requires paced replays')
        if replay[-1]['pace']['late']:
            raise RuntimeError('the replay missed an update deadline')

    first = baseline[0]['pace']
    epoch = first['field'] - first['last_step']
    period = first['period']
    test_first = samples[0]['pace']
    if (not 0 <= epoch < period or test_first['field'] - test_first['last_step'] != epoch
            or test_first['period'] != period):
        raise RuntimeError('update comparison requires matching entry phase and period')

    def gameplay(sample, anchor):
        state = {name: value for name, value in sample.items()
                 if name not in ('viewport', 'viewport_clip_bottom', 'elapsed', 'pace')}
        if 'elapsed_and_button' in state:
            state['elapsed_and_button'] = state['elapsed_and_button'][2:]
        if 'elapsed_and_cannon' in state:
            state['elapsed_and_cannon'] = state['elapsed_and_cannon'][4:]
        pace = sample['pace']
        period = pace['period']
        for name in ('step_elapsed', 'step_speed', 'road_color'):
            state[name] = pace[name]
        steps, deadline = pace['steps'], pace['deadline']
        # A debugger capture can see the start of the next update before its
        # timestamp and gameplay writes reach memory. This sample still
        # contains the completed state of the preceding update.
        if (pace['field'] == deadline - period
                and pace['last_step'] == deadline - 2 * period):
            steps -= 1
            deadline -= period
        state['steps'] = steps
        state['deadline'] = deadline - anchor['pace']['deadline']
        return state

    # The final field before the next update observes completed world
    # writes on both arms even if the foreground work took different time.
    active_end = len(samples)
    if result.get('flight_crash'):
        active_end = min(compare_flight_crash(samples, baseline))
    for field in range(period - epoch - 1, active_end, period):
        current = gameplay(samples[field], samples[0])
        expected = gameplay(baseline[field], baseline[0])
        changed = [name for name in expected if current[name] != expected[name]]
        if changed:
            raise RuntimeError(f'field {field}: update differs in {", ".join(changed)}')
    if ('collision_sound_flag' in samples[0]
            and collision_updates(samples) != collision_updates(baseline)):
        raise RuntimeError('driving collision events differ')
    if result.get('flight_finish'):
        for name in ('impact_starts', 'impact_ends', 'impact_late'):
            if samples[-1]['pace'][name] != baseline[-1]['pace'][name]:
                raise RuntimeError(f'flight impact count differs in {name}')
    if ('reentry' in result) != ('reentry' in reference):
        raise RuntimeError('update comparison requires matching re-entry coverage')
    if 'reentry' in result:
        entered, expected = result['reentry'], reference['reentry']
        if gameplay(entered, entered) != gameplay(expected, expected):
            raise RuntimeError('world state differs at re-entry')
    if result.get('flight_crash'):
        return
    if result.get('pace_mode') == 'decoupled':
        return
    current = result.get('viewport_hashes', {})
    expected = reference.get('viewport_hashes', {})
    if result.get('exact_preview'):
        compare_exact_previews(current, expected)
    if result.get('pace_mode') == 'interpolated' and expected:
        current = {field: current[field] for field in expected if field in current}
    if current != expected:
        fields = sorted(set(current) | set(expected), key=int)
        changed = [field for field in fields if current.get(field) != expected.get(field)]
        raise RuntimeError(f'viewport differs at {len(changed)} exchanges, first at field {changed[0]}')


def flight_crash_phases(samples):
    spin = next((i for i, sample in enumerate(samples) if sample['camera_mode'] == '01'), None)
    aftermath = next((i for i, sample in enumerate(samples) if sample['camera_mode'] == '03'), None)
    if spin is None or aftermath is None or spin >= aftermath:
        raise RuntimeError('flight replay did not finish the crash spin')
    return spin, aftermath


def collision_updates(samples):
    return [sample['pace']['steps'] for previous, sample in pairwise(samples)
            if previous['collision_sound_flag'] != '01' and sample['collision_sound_flag'] == '01']


def check_overdue_updates(samples, overrun):
    updates = {sample['pace']['steps']: sample['pace'] for sample in samples}
    period = updates[4]['period']
    late_steps = [step for step, pace in updates.items()
                  if pace['actual_start'] > pace['last_step']]
    final = samples[-1]['pace']
    if overrun:
        if final['input_overruns'] != 1 or final['historical_inputs'] or final['late'] != 1:
            raise RuntimeError('expected one expired input and a single cadence reset')
        if updates[5]['last_step'] != updates[4]['deadline'] + 35:
            raise RuntimeError('overrun did not restart at the actual field')
    else:
        if late_steps[:2] != [5, 6] or final['historical_inputs'] != len(late_steps):
            raise RuntimeError(f'expected consecutive historical input reads, got {late_steps}')
        if final['input_overruns'] or updates[5]['actual_start'] != updates[4]['deadline'] + period + 3:
            raise RuntimeError('late fixture did not preserve the next due input')
        if updates[5]['last_step'] != updates[4]['deadline']:
            raise RuntimeError('a late step reset its scheduled field')
    for step in range(5, max(updates)):
        current, following = updates.get(step), updates.get(step + 1)
        if current and following:
            if following['last_step'] != current['deadline'] or following['step_elapsed'] != period:
                raise RuntimeError(f'update {step + 1} changed its integration interval')
    if final['actual_start'] != final['last_step']:
        raise RuntimeError('foreground did not recover to its original cadence')


def compare_flight_crash(samples, baseline):
    def spin_poses(replay, start, end):
        # The flight pass can change position and enter mode 1 in either
        # order within a sampled field. Camera 4 marks the first spin step.
        poses = (sample['player_xyz_and_angles'] for sample in replay[start:end + 1]
                 if sample['camera_selection'] == '0004')
        return [pose for pose, _ in groupby(poses)]

    start, end = flight_crash_phases(samples)
    baseline_start, baseline_end = flight_crash_phases(baseline)
    if abs(start - baseline_start) > 1 or abs(end - baseline_end) > 1:
        raise RuntimeError('flight crash transition shifted by more than one field')
    poses = spin_poses(samples, start, end)
    if not poses or poses != spin_poses(baseline, baseline_start, baseline_end):
        raise RuntimeError('flight crash spin poses differ')
    return start, baseline_start


def compare_exact_previews(current, expected):
    if not expected:
        raise RuntimeError('exact preview comparison requires reference viewport hashes')
    regular_fields = sorted(map(int, expected))
    comparisons = 0
    differences = []
    for field, pixels in current.items():
        if field in expected:
            continue
        next_regular = bisect_right(regular_fields, int(field))
        if next_regular == len(regular_fields):
            continue
        comparisons += 1
        regular = regular_fields[next_regular]
        if pixels != expected[str(regular)]:
            differences.append((field, regular))
    if not comparisons:
        raise RuntimeError('no exact previews compared')
    if differences:
        field, regular = differences[0]
        raise RuntimeError(f'{len(differences)} of {comparisons} exact previews differ, '
                           f'first at field {field} versus regular field {regular}')


def stage_ranges(mode, ntsc):
    if mode == 'drive':
        # The top-of-viewport BPL1PT moves in COP1 precede the dashboard reload.
        return (
            ('viewport', 0x1a026 + 2 * ntsc, 6),
            ('dashboard', 0x1abfa + 2 * ntsc, 6),
            ('elapsed_and_button', 0x294d2 - 0x5c * ntsc, 2),
            ('player_pose', 0x20c9c - 0x5e * ntsc, 30),
            ('drive_speed', 0x20c92 - 0x5e * ntsc, 2),
            ('camera_selection', 0x2a9f2 - 0x6c * ntsc, 2),
        )
    if mode == 'flight':
        return (
            ('viewport', 0x18a82 - 0xc * ntsc, 6),
            ('camera_mode', 0x176a4, 1),
            ('camera_selection', 0x1c2ee - 0xc * ntsc, 2),
            ('field_timer', 0x24ae0 - 0xc * ntsc, 2),
            ('elapsed_and_cannon', 0x24ae3 - 0xc * ntsc, 5),
            ('velocity_step', 0x1ce94 - 0xc * ntsc, 2),
            ('player_xyz_and_angles', 0x1cff8 - 0xc * ntsc, 18),
        )
    return (
        ('viewport', 0x1927e, 6),
        ('external_view', 0x1d4e6, 1),
        ('round_timer', 0x4f1f0, 2),
        ('elapsed', 0x4f1f5, 1),
        ('aim', 0x211a0, 4),
        ('aim_probe', 0x2110e, 8),
        ('aim_pen_before_shape', 0x176ea, 2),
        ('effect_and_attack_state', 0x21a24, 16),
        ('action', 0x1d560, 2),
        ('animation_countdown', 0x1f6e4, 2),
        ('fighter_pose', 0x1ff04, 22),
        ('opponent_xyz', 0x21136, 12),
        ('opponent_angles', 0x2114e, 6),
        ('damage', 0x2006e, 2),
    )


INPUTS = {
    'drive': {
        8: ('input JOY1_FIRE_BUTTON 1',),
        22: ('mouse 28 0',),
        72: ('mouse -28 0',),
        144: ('input JOY1_FIRE_BUTTON 0',),
    },
    'flight': {
        8: ('mouse 18 -16',),
        42: ('input JOY1_FIRE_BUTTON 1',),
        68: ('input JOY1_FIRE_BUTTON 0', 'mouse -18 16'),
    },
    'duel': {
        8: ('key 4e 1',),
        42: ('key 40 1',),
        64: ('key 4e 0',),
        90: ('key 40 0', 'key 4f 1'),
        120: ('key 4f 0',),
    },
}
# The native keyboard path avoids host mouse deltas being split across
# different field polls when the two arms spend different time drawing.
PACED_INPUTS = {
    'drive': {
        8: ('input JOY1_FIRE_BUTTON 1',),
        22: ('key 4e 1',),
        32: ('key 4e 0',),
        72: ('key 4f 1',),
        82: ('key 4f 0',),
        144: ('input JOY1_FIRE_BUTTON 0',),
    },
    'flight': {
        8: ('key 4e 1', 'key 4c 1'),
        26: ('key 4e 0', 'key 4c 0'),
        42: ('input JOY1_FIRE_BUTTON 1',),
        68: ('input JOY1_FIRE_BUTTON 0', 'key 4f 1', 'key 4d 1'),
        84: ('key 4f 0', 'key 4d 0'),
    },
    'duel': INPUTS['duel'],
}
ROAD_CONTACT_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    24: ('key 4e 1',),
    84: ('key 4e 0',),
    160: ('key 4f 1',),
    190: ('key 4f 0',),
    300: ('input JOY1_FIRE_BUTTON 0',),
}
DRIVE_TRAFFIC_INPUTS = {8: ('input JOY1_FIRE_BUTTON 1',)}
DRIVE_PAUSE_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    36: ('input JOY1_FIRE_BUTTON 0',),
    44: ('key 19 1',),
    52: ('key 19 0',),
    120: ('key 19 1',),
    128: ('key 19 0',),
}
DRIVE_CAMERA_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    48: ('key 54 1',),
    64: ('key 54 0',),
    106: ('key 50 1',),
    122: ('key 50 0',),
    144: ('input JOY1_FIRE_BUTTON 0',),
}
DUEL_APPROACH_INPUTS = {
    8: ('key 4c 1',),
    206: ('key 40 1',),
    240: ('key 4c 0',),
    295: ('key 40 0',),
}
DUEL_CROSSHAIR_INPUTS = {
    8: ('key 50 1',),
    24: ('key 50 0',),
    33: ('key 44 1',),
    48: ('key 44 0',),
    56: ('key 40 1',),
    74: ('key 4e 1',),
    88: ('key 4e 0',),
    132: ('key 4f 1',),
    160: ('key 4f 0',),
    260: ('key 40 0',),
    272: ('key 51 1',),
    288: ('key 51 0',),
}
DUEL_SWEEP_INPUTS = {
    **{field: events for field, events in DUEL_CROSSHAIR_INPUTS.items() if field < 272},
    192: ('key 4c 1',),
    224: ('key 4c 0',),
    230: ('key 4d 1',),
    276: ('key 4d 0',),
    282: ('key 4e 1',),
    340: ('key 4e 0',),
    350: ('key 4f 1',),
    435: ('key 4f 0',),
    450: ('key 51 1',),
    466: ('key 51 0',),
}
FLIGHT_CAMERA_INPUTS = {
    8: ('key 4e 1', 'key 4c 1'),
    26: ('key 4e 0', 'key 4c 0'),
    48: ('key 51 1',),
    64: ('key 51 0',),
    100: ('key 50 1',),
    116: ('key 50 0',),
}
FLIGHT_TARGET_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    80: ('input JOY1_FIRE_BUTTON 0',),
}
FLIGHT_FORMATION_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    24: ('input JOY1_FIRE_BUTTON 0',),
    40: ('input JOY1_FIRE_BUTTON 1',),
    76: ('input JOY1_FIRE_BUTTON 0',),
}
FLIGHT_CRASH_INPUTS = {
    8: ('input JOY1_FIRE_BUTTON 1',),
    420: ('input JOY1_FIRE_BUTTON 0',),
}
EXITS = {
    'drive': (0x18e36, '4eb808a44a780800'),
    'flight': (0x25014, '4eb90001d24a'),
    'duel': (0x4fa24, '4a390004fc8a'),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=INPUTS)
    parser.add_argument('output', type=Path, help='new JSON file under tmp/')
    parser.add_argument('--reenter', action='store_true', help='return to headlines and re-enter')
    parser.add_argument('--reenter-mode', choices=INPUTS,
                        help='return to headlines and enter another arcade mode with shown pacing')
    parser.add_argument('--fields', type=int, help='number of fields to replay')
    parser.add_argument('--pace', choices=PACE_OPTIONS, help='run with fixed foreground pacing')
    parser.add_argument('--same-world-as', type=Path, help='compare with another paced replay')
    parser.add_argument('--viewport-hashes', action='store_true',
                        help='hash the four viewport planes at each driving or flight exchange')
    parser.add_argument('--exact-preview', action='store_true',
                        help='draw the latest completed driving pose to check replayed viewport pixels')
    parser.add_argument('--fast-preview', action='store_true',
                        help='draw driving previews in Fast RAM using the CPU')
    delay = parser.add_mutually_exclusive_group()
    delay.add_argument('--late-updates', action='store_true',
                       help='hold one update until its successor is also overdue')
    delay.add_argument('--input-overrun', action='store_true',
                       help='hold one update past the input history')
    scenario = parser.add_mutually_exclusive_group()
    scenario.add_argument('--road-contact', action='store_true',
                          help='hold a turn until the driving road probe reads an off-road pen')
    scenario.add_argument('--drive-pause', action='store_true',
                          help='stop driving world updates during pause and start a new interval')
    scenario.add_argument('--drive-cameras', action='store_true',
                          help='leave the driving cockpit and return')
    scenario.add_argument('--drive-traffic', action='store_true',
                          help='drive straight through the first traffic encounter')
    scenario.add_argument('--drive-collision', action='store_true',
                          help='start at speed near the first car and exercise a traffic collision')
    scenario.add_argument('--duel-approach', action='store_true',
                          help='move towards the opponent and attack')
    scenario.add_argument('--duel-crosshair', action='store_true',
                          help='switch to the crosshair camera, fire and return to the external view')
    scenario.add_argument('--duel-sweep', action='store_true',
                          help='sweep the aim to each edge after the scored crosshair shot')
    scenario.add_argument('--flight-cameras', action='store_true',
                          help='leave the cockpit for an external view and return')
    scenario.add_argument('--flight-target', action='store_true',
                          help='start near the first aerial target and exercise cannon scoring')
    scenario.add_argument('--flight-formation', action='store_true',
                          help='test successive cannon kills against two approaching aircraft')
    scenario.add_argument('--flight-finish', action='store_true',
                          help='start with one aerial target left and finish the mission')
    scenario.add_argument('--flight-late-preview', action='store_true',
                          help='use the remaining render budget during one cockpit preview')
    scenario.add_argument('--flight-crash', action='store_true',
                          help='fly straight to exercise the crash spin and aftermath timer')
    args = parser.parse_args()
    if args.reenter_mode and args.pace != 'shown':
        parser.error('--reenter-mode requires --pace shown so both modes are paced')
    if (args.late_updates or args.input_overrun) and (not args.pace or args.same_world_as):
        parser.error('overdue fixtures require pacing and their own cadence check')
    if args.same_world_as and not args.pace:
        parser.error('--same-world-as requires --pace')
    if args.pace in ('held', 'held-control', 'road-scanline') and args.mode != 'drive':
        parser.error('held and road scanline modes require drive')
    if args.pace == 'snapshot' and args.mode != 'flight':
        parser.error('snapshot replay requires flight')
    if args.pace == 'decoupled' and args.mode == 'duel':
        parser.error('decoupled rendering requires driving or flight')
    if args.pace in ('duel-scanline', 'duel-query') and not (args.duel_crosshair or args.duel_sweep):
        parser.error('duel visibility rendering requires --duel-crosshair or --duel-sweep')
    if args.viewport_hashes and args.mode == 'duel':
        parser.error('viewport hashes require drive or flight')
    if args.exact_preview and (args.mode != 'drive' or args.pace != 'interpolated'
                               or not args.viewport_hashes):
        parser.error('--exact-preview requires drive --pace interpolated --viewport-hashes')
    if args.fast_preview and (args.mode != 'drive' or args.pace not in ('decoupled', 'interpolated')):
        parser.error('--fast-preview requires drive with interpolated or decoupled pacing')
    if args.road_contact and args.mode != 'drive':
        parser.error('--road-contact requires drive')
    if args.drive_pause and (args.mode != 'drive'
                             or args.pace not in ('held-control', 'interpolated')):
        parser.error('--drive-pause requires drive with held-control or interpolated pacing')
    if args.drive_cameras and args.mode != 'drive':
        parser.error('--drive-cameras requires drive')
    if args.drive_traffic and args.mode != 'drive':
        parser.error('--drive-traffic requires drive')
    if args.drive_collision and (args.mode != 'drive'
                                 or args.pace not in ('held-control', 'decoupled', 'road-scanline')):
        parser.error('--drive-collision requires paced drive with held-control, decoupled or road-scanline')
    if args.duel_approach and args.mode != 'duel':
        parser.error('--duel-approach requires duel')
    if (args.duel_crosshair or args.duel_sweep) and args.mode != 'duel':
        parser.error('crosshair replays require duel')
    if args.flight_cameras and args.mode != 'flight':
        parser.error('--flight-cameras requires flight')
    if (args.flight_target or args.flight_finish or args.flight_formation) and (
            args.mode != 'flight' or args.pace not in ('shown', 'decoupled')):
        parser.error('flight combat replays require flight with shown or decoupled pacing')
    if args.flight_crash and args.mode != 'flight':
        parser.error('--flight-crash requires flight')
    if args.flight_late_preview and (args.mode != 'flight' or args.pace != 'decoupled'):
        parser.error('--flight-late-preview requires flight with decoupled pacing')
    if args.fields is not None and args.fields < 1:
        parser.error('--fields must be positive')
    schedule = (PACED_INPUTS if args.pace else INPUTS)[args.mode]
    duration = 160
    if args.road_contact:
        schedule, duration = ROAD_CONTACT_INPUTS, 360
    if args.drive_pause:
        schedule, duration = DRIVE_PAUSE_INPUTS, 180
    if args.drive_cameras:
        schedule, duration = DRIVE_CAMERA_INPUTS, 180
    if args.drive_traffic:
        schedule, duration = DRIVE_TRAFFIC_INPUTS, 660
    if args.drive_collision:
        schedule, duration = DRIVE_TRAFFIC_INPUTS, 180
    if args.duel_approach:
        schedule, duration = DUEL_APPROACH_INPUTS, 320
    if args.duel_crosshair:
        schedule, duration = DUEL_CROSSHAIR_INPUTS, 320
    if args.duel_sweep:
        schedule, duration = DUEL_SWEEP_INPUTS, 510
    if args.flight_cameras:
        schedule, duration = FLIGHT_CAMERA_INPUTS, 180
    if args.flight_target or args.flight_finish:
        schedule, duration = FLIGHT_TARGET_INPUTS, 140
    if args.flight_formation:
        schedule, duration = FLIGHT_FORMATION_INPUTS, 320
    if args.flight_crash:
        schedule, duration = FLIGHT_CRASH_INPUTS, 680
    if args.fields is not None:
        duration = args.fields
    os.chdir(ROOT)
    output = args.output.resolve()
    if not output.is_relative_to(ROOT / 'tmp') or output.exists():
        parser.error('output must be a new file inside tmp/')
    variant = os.environ.get('VARIANT') or 'RoboCop3'
    if variant not in ('RoboCop3', 'RoboCop3NTSC'):
        parser.error('VARIANT must be RoboCop3 or RoboCop3NTSC')
    ntsc = variant == 'RoboCop3NTSC'
    verify_inputs()
    os.environ.update(GAME=ROOT.name, VARIANT=variant, INSTANCE='arcade-' + uuid4().hex[:12],
                      WARP='1', DETERMINISTIC='1', WINDOW='none', JOY0='none')
    os.environ.setdefault('COREDUMP', '0')
    if args.pace:
        os.environ['BUILD'] = 'verify'
        options = os.environ.get('WHD_ARGS', '')
        selection = (INTERPOLATED_OPTIONS[args.mode] if args.pace in ('interpolated', 'decoupled')
                     else PACE_OPTIONS[args.pace])
        if args.pace == 'decoupled':
            options = f'{options} CUSTOM2={5 if args.mode == "drive" else 3}'
        if args.exact_preview:
            options = f'{options} CUSTOM2=4'
        if args.flight_target:
            options = f'{options} CUSTOM3=3'
        if args.flight_finish:
            options = f'{options} CUSTOM3=5'
        if args.flight_formation:
            options = f'{options} CUSTOM3=7'
        if args.flight_late_preview:
            options = f'{options} CUSTOM3=6'
        if args.drive_collision:
            options = f'{options} CUSTOM3=4'
        if args.late_updates or args.input_overrun:
            if 'CUSTOM3=' in options:
                parser.error('overdue fixtures require their own CUSTOM3 value')
            options = f'{options} CUSTOM3={9 if args.input_overrun else 8}'
        if args.fast_preview:
            if 'CUSTOM3=' in options:
                parser.error('the Fast RAM preview requires its own CUSTOM3 value')
            options = f'{options} CUSTOM3=10'
        os.environ['WHD_ARGS'] = f'{options} CUSTOM4={selection}'.strip()
    server = game_server('arcade', profile_window=False)
    try:
        gdb = server.boot()
        require_harness(gdb, 'key', 'fields', 'mouse', 'input', 'exact-fields')
        hashes, settings = identity(server, variant)
        if (settings.get('ntsc') == 'true') != ntsc:
            raise RuntimeError(f'{variant}: unexpected video standard {settings.get("ntsc")}')
        open_arcade(gdb, ntsc)
        print(f'Headlines reached, entering {args.mode}', flush=True)
        pacing = enter_stage(gdb, args.mode, ntsc, args.pace)
        print(f'{args.mode} loop reached', flush=True)
        ranges = stage_ranges(args.mode, ntsc) + (('score', 0x806, 4),)
        if args.flight_finish:
            offset = 12 * (not ntsc)
            ranges += (('mission_phase', 0x214e2 + offset, 1),
                       ('aerial_targets', 0x219a4 + offset, 2),
                       ('mission_result', 0x800, 2),
                       ('flight_energy', 0x1c7e0 + offset, 2))
        if args.flight_formation:
            ranges += (('aerial_formation', 0x219a4 + 12 * (not ntsc), 5),)
        if args.drive_traffic or args.drive_collision:
            ranges += (('collision_flag', 0x17855, 1),
                       ('collision_sound_flag', 0x19f8e + 2 * ntsc, 1),
                       ('opponent_pose', 0x39d76 + 34 - 0x6c * ntsc, 12),
                       ('opponent_speed', 0x25868 - 0x5e * ntsc, 2))
        if args.viewport_hashes and args.mode == 'drive':
            ranges += (('viewport_clip_bottom', DRIVE_CLIP_BOTTOM, 2),)
        for name, address, _ in ranges:
            if name in ('viewport', 'dashboard'):
                code(gdb, address - 2, '00e0')
                code(gdb, address + 2, '00e2')
        samples = []
        viewport_hashes = {}
        stalled = None
        # A copyback cache can keep the field counter dirty until the next
        # renderer cache flush. Include the injected wait when checking stalls.
        stall_window = 64 if args.late_updates or args.input_overrun else 24
        for field in range(duration + 1):
            samples.append(sample_stage(gdb, ranges, pacing))
            if pacing is not None and field >= stall_window:
                guest_field = samples[-1]['pace']['field']
                if samples[-1 - stall_window]['pace']['field'] == guest_field:
                    gdb.cmd('maintenance flush register-cache')
                    stalled = dict(field=field, guest_field=guest_field,
                                   registers=gdb.cmd('info registers pc sp sr'),
                                   interrupt=read_state(gdb, (
                                       ('address_error', 0xc, 4), ('level3', 0x6c, 4),
                                       ('field_hook', CLOCK_SITES[args.mode][ntsc], 6))))
                    break
            current = samples[-1]['viewport']
            if args.viewport_hashes and field and current != samples[-2]['viewport']:
                start = int(current[:4] + current[-4:], 16)
                if not 0 < start <= 0x100000 - VIEWPORT_BYTES:
                    raise RuntimeError(f'{args.mode} viewport out of Chip RAM at field {field}')
                bitmap = Path(server.run_dir) / f'viewport-{field:04d}.bin'
                error = gdb.cmd(f'dump binary memory {bitmap.relative_to(ROOT)} '
                                f'{start:#x} {start + VIEWPORT_BYTES:#x}')
                if error:
                    raise RuntimeError(f'could not read the {args.mode} viewport: {error}')
                viewport_hashes[field] = hash_viewport(bitmap.read_bytes(), samples[-1])
            for event in schedule.get(field, ()):
                monitor(gdb, event)
            if field < duration:
                fields(gdb, 1)
        exchanges = [i for i in range(1, len(samples))
                     if samples[i]['viewport'] != samples[i - 1]['viewport']]
        intervals = Counter(b - a for a, b in pairwise(exchanges))
        print(f'Viewport intervals {dict(sorted(intervals.items()))}', flush=True)
        if pacing is not None:
            print(f"Pacing counters {samples[-1]['pace']}", flush=True)
        result = dict(variant=variant, mode=args.mode, inputs=hashes, machine=settings,
                      input_by_field=schedule, exchanges=exchanges, samples=samples,
                      pace_mode=args.pace)
        if args.viewport_hashes:
            result['viewport_hashes'] = viewport_hashes
        if args.exact_preview:
            result['exact_preview'] = True
        if args.fast_preview:
            result['fast_preview'] = True
        if args.late_updates or args.input_overrun:
            result['delay_fixture'] = 'overrun' if args.input_overrun else 'overdue'
        if args.flight_crash:
            result['flight_crash'] = True
        if args.flight_finish:
            result['flight_finish'] = True
        if args.flight_formation:
            result['flight_formation'] = True
        if args.drive_collision:
            result['drive_collision'] = True
        if args.pace == 'snapshot' and samples[-1]['pace']['replayed'] == 0:
            raise RuntimeError('no snapshot batches replayed')
        if args.pace == 'road-scanline' and samples[-1]['pace']['spans_culled'] == 0:
            raise RuntimeError('no road spans culled')
        if args.fast_preview and not samples[-1]['pace']['fast_previews']:
            raise RuntimeError('no driving previews drawn in Fast RAM')
        exit_pc, signature = EXITS[args.mode]
        if ntsc and args.mode == 'flight':
            exit_pc, signature = (0x25008, '4eb90001d23e')
        result['exit_verified'] = False
        try:
            if stalled:
                result['stalled'] = stalled
                raise RuntimeError(f'guest field counter stopped at {stalled}')
            if len(exchanges) < 2:
                raise RuntimeError('no complete viewport exchange interval')
            if args.late_updates or args.input_overrun:
                check_overdue_updates(samples, args.input_overrun)
            if args.flight_late_preview:
                first_cancel = next((s['pace'] for s in samples if s['pace']['preview_cancelled']), None)
                final_pace = samples[-1]['pace']
                if (first_cancel is None or final_pace['previews'] <= first_cancel['previews']
                        or final_pace['late']):
                    raise RuntimeError('flight did not cancel a preview and resume presentation')
            if args.flight_crash:
                flight_crash_phases(samples)
                code(gdb, 0x1759a, '33fc00000001')
                breakpoint(gdb, 0x1759a, '*(unsigned char *)0x176a4 == 2')
                result['crash_exit'] = sample_stage(gdb, ranges, pacing)
            elif args.flight_finish:
                completed = next((s for s in samples if s['mission_phase'] == '02'), None)
                if (completed is None or completed['aerial_targets'] != '0000'
                        or completed['mission_result'] != '0000' or completed['score'] != '0000003c'):
                    raise RuntimeError('the last cannon hit did not complete the flight mission')
                if not 248 <= int(completed['field_timer'], 16) <= 250:
                    raise RuntimeError('the flight mission did not start its completion countdown')
                impact = samples[-1]['pace']
                if not 0 < impact['impact_starts'] == impact['impact_ends'] or impact['impact_late']:
                    raise RuntimeError('flight impact sounds did not complete on their due fields')
                code(gdb, 0x186e6, '4a7808006600002c')
                breakpoint(gdb, 0x186e6)
                end = read_state(gdb, ranges)
                if end['field_timer'] != '0000':
                    raise RuntimeError('the flight mission left before its countdown expired')
                code(gdb, 0x18718, '4e444eb808a4')
                breakpoint(gdb, 0x18718)
                finished = read_state(gdb, (('score', 0x806, 4), ('result', 0x800, 2)))
                tens, ones = bytes.fromhex(end['flight_energy'])
                expected_score = int(end['score'], 16) + 400 + (10 * tens + ones) * 14
                if finished['result'] != '0000' or int(finished['score'], 16) != expected_score:
                    raise RuntimeError('the flight mission did not award its completion bonus')
                result['mission_finish'] = finished
            else:
                code(gdb, exit_pc, signature)
                monitor(gdb, 'key 45 1')
                breakpoint(gdb, exit_pc)
                monitor(gdb, 'key 45 0')
            result['exit_verified'] = True
            if args.reenter or args.reenter_mode:
                return_to_arcade(gdb, dismiss=True)
                target_mode = args.reenter_mode or args.mode
                pacing = enter_stage(gdb, target_mode, ntsc, args.pace, reentry=True)
                reentry_ranges = ranges
                if target_mode != args.mode:
                    result['reentry_mode'] = target_mode
                    reentry_ranges = stage_ranges(target_mode, ntsc) + (('score', 0x806, 4),)
                result['reentry'] = sample_stage(gdb, reentry_ranges, pacing)
                if (args.late_updates or args.input_overrun) and (
                        result['reentry']['pace']['late'] or result['reentry']['pace']['historical_inputs']
                        or result['reentry']['pace']['input_overruns']):
                    raise RuntimeError('re-entry retained the previous stage input history')
        finally:
            output.parent.mkdir(parents=True, exist_ok=True)
            with output.open('x') as file:
                json.dump(result, file, indent=2)
                file.write('\n')
        if args.duel_crosshair or args.duel_sweep:
            views = {sample['external_view'] for sample in samples}
            if views != {'00', '01'} or samples[-1]['external_view'] != '01':
                raise RuntimeError('duel replay did not enter and leave the crosshair view')
            if int(samples[-1]['score'], 16) <= int(samples[0]['score'], 16):
                raise RuntimeError('duel replay did not score a crosshair hit')
        if args.duel_sweep:
            for field, axis, limit in ((229, 1, 0), (281, 1, 139), (349, 0, 309), (449, 0, 0)):
                if field >= len(samples) or samples[field]['external_view'] != '00':
                    raise RuntimeError(f'duel crosshair view missing at field {field}')
                aim = unpack('>2H', bytes.fromhex(samples[field]['aim_probe'][:8]))
                if aim[axis] != limit:
                    raise RuntimeError(f'duel aim did not reach {limit} by field {field}')
        if args.pace == 'duel-scanline':
            stats = samples[-1]['pace']
            if not stats['held'] or not (stats['spans_reduced'] or stats['spans_culled']):
                raise RuntimeError('duel did not hold a picture or reduce any spans')
        if args.pace == 'duel-query':
            # The score routine consumes the coverage flag on the next pass.
            previous = samples[0]
            queried_hit = False
            for _, update in groupby(samples, key=lambda sample: sample['pace']['steps']):
                last = list(update)[-1]
                if queried_hit and int(last['score'], 16) > int(previous['score'], 16):
                    break
                queried_hit = (last['aim_probe'][-2:] == '01'
                               and last['pace']['pen_queries'] > previous['pace']['pen_queries']
                               and last['pace']['arena_reuses'] > previous['pace']['arena_reuses']
                               and last['pace']['pen_fallback'] == previous['pace']['pen_fallback'])
                previous = last
            else:
                raise RuntimeError('duel did not score using both the arena and target pen queries')
        if args.flight_cameras:
            cameras = [sample['camera_selection'] for sample in samples]
            if (cameras[0] != '0000' or '0001' not in cameras or cameras[-1] != '0000'):
                raise RuntimeError('flight replay did not leave and return to the cockpit')
        if args.flight_target and max(int(sample['score'], 16) for sample in samples) <= int(samples[0]['score'], 16):
            raise RuntimeError('flight replay did not score a cannon hit')
        if args.flight_formation:
            kills = [s['pace']['steps'] for prev, s in pairwise(samples)
                     if int(s['score'], 16) - int(prev['score'], 16) == 60]
            remaining, first, second, third = unpack('>HBBB', bytes.fromhex(samples[-1]['aerial_formation']))
            if (len(set(kills)) != 2 or remaining != 1 or not first or not second or third
                    or samples[-1]['pace']['formation_moved'] != 1):
                raise RuntimeError(f'expected two separate aerial kills, recorded updates {kills}')
        if args.drive_collision and not collision_updates(samples):
            raise RuntimeError('driving replay did not trigger a collision')
        if args.flight_crash:
            start, aftermath = flight_crash_phases(samples)
            remaining = int(samples[aftermath]['field_timer'], 16)
            if not 399 <= remaining <= 400 or result['crash_exit']['field_timer'] != '0000':
                raise RuntimeError('the flight aftermath did not run on its native field timer')
            spin = aftermath - start
            stock_spin, step = (143, 11) if ntsc else (121, 9)
            if args.pace and abs(spin - stock_spin) > step:
                raise RuntimeError(f'crash spin took {spin} fields, stock took {stock_spin}')
            print(f'Crash spin {spin} fields, aftermath timer {remaining} fields', flush=True)
        if args.drive_cameras:
            cameras = [sample['camera_selection'] for sample in samples]
            if (cameras[0] != '0003' or '0005' not in cameras or cameras[-1] != '0003'):
                raise RuntimeError('driving replay did not leave and return to the cockpit')
        if args.drive_pause:
            paused = {sample['pace']['steps'] for sample in samples[60:120]}
            if len(paused) != 1:
                raise RuntimeError('driving foreground advanced while paused')
            paused_step = paused.pop()
            resumed = next((sample['pace'] for sample in samples[120:]
                            if sample['pace']['steps'] > paused_step), None)
            if resumed is None or resumed['step_elapsed']:
                raise RuntimeError('driving resumed without a new update interval')
        if args.same_world_as:
            compare_updates(json.loads(output.read_text()), json.loads(args.same_world_as.read_text()))
            print('Matched gameplay at completed updates', flush=True)
    finally:
        if server.g is not None:
            server.g.p.kill()
            server.g.p.wait(timeout=5)
        subprocess.run(['/bin/bash', server.run_script, 'stop'], check=True, timeout=10)


if __name__ == '__main__':
    main()
