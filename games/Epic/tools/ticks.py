#!/usr/bin/env python3
"""Measure and audit stable flight ticks in a dedicated FS-UAE test instance."""

import argparse
from collections import defaultdict
from contextlib import contextmanager
import ctypes as C
import json
import os
from pathlib import Path
import re
from statistics import median
import struct
import uuid

from amigaxdev import aprof
from timing import FrameReader, FRAME_LAYOUT, OPENING, ROOT, VERSIONS

MEMORY = ((0, 0x200000), (0x800000, 0x200000))  # The documented a1200-fast profile setup.
REGISTERS = {'sr': 17, **{f'a{i}': i + 1 for i in range(7)}, 'sp': 8,
             **{f'd{i}': i + 9 for i in range(8)}, 'pc': 18}
CODE_HOOK = C.CFUNCTYPE(None, C.c_void_p, C.c_uint64, C.c_uint32, C.c_void_p)
MEMORY_HOOK = C.CFUNCTYPE(None, C.c_void_p, C.c_int, C.c_uint64,
                          C.c_int, C.c_int64, C.c_void_p)


class TickReader(FrameReader):
    def __init__(self, args):
        super().__init__(args)
        version = args.version
        mission = version == 'mission'
        hud_delta = {'v2': 0, 'hd': 0x1156, 'mission': -0x200c}[version]
        view_base, = struct.unpack('>I', self.read(self.symbol('_epic_view_base'), 4))
        self.clock_addr = self.base + OPENING[version][2]
        self.start = self.base + VERSIONS[version]['loop']
        self.exit = self.base + FRAME_LAYOUT[version][2] + 6
        cockpit = '_epic_md_cockpit' if mission else '_epic_cockpit'
        self.present = self.symbol(cockpit + '_present')
        self.phase_names = {
            self.start: 'world logic',
            self.start + 0x2a: 'instrument state and display',
            self.symbol('_epic_hud_format_score'): 'score text',
            self.symbol('_epic_hud_score_formatted'): 'gauge output',
            self.base + 0x142b6 + hud_delta: 'instrument state and display',
            self.symbol('_epic_radar_tick'): 'radar',
            self.base + 0x142bc + hud_delta: 'instrument state and display',
            self.base + 0x141dc + hud_delta: 'timer state and text',
            self.base + 0x142c0 + hud_delta: 'instrument state and display',
            self.start + 0x2e: 'viewport setup',
            view_base + 0x17892: 'target scan',
            self.symbol('_epic_effect_begin'): 'effect walker and snapshot',
            self.symbol(cockpit + '_effects_done'): 'viewport and world commit',
        }

    def gdb(self, text):
        return self.command('gdb ' + text)

    @contextmanager
    def breakpoints(self, addresses):
        ids = []
        try:
            for address in addresses:
                result = self.gdb(f'tbreak *{address:#x}')
                match = re.search(r'^Temporary breakpoint (\d+) at ', result, re.M)
                if not match:
                    raise ValueError(f'could not set a temporary breakpoint at {address:#x}: {result}')
                ids.append(match[1])
            yield
        finally:
            if ids:
                self.gdb('delete ' + ' '.join(ids))

    def advance(self):
        reply = self.gdb('continue')
        match = re.search(r'^Temporary breakpoint \d+, (0x[0-9a-f]+)', reply, re.M)
        if not match:
            raise ValueError('flight did not stop at a tick marker: ' + reply.strip())
        return int(match[1], 16)

    def clock(self):
        return struct.unpack('>I', self.read(self.clock_addr, 4))[0]

    def frame_state(self):
        state = super().frame_state()
        end, = struct.unpack('>I', self.read(self.symbol('_epic_effect_end'), 4))
        state['effect_samples'] = (end - self.symbol('_epic_effect_copies')) // 38 if end else 0
        return state

    def ram(self):
        return {base: self.read(base, size) for base, size in MEMORY}

    def snapshot(self):
        self.gdb('maintenance flush register-cache')
        regs = {name: int(value, 16) for name, value in re.findall(
            r'^(\w+)\s+0x([0-9a-f]+)', self.gdb('info registers'), re.M)}
        if 'sr' not in regs and 'ps' in regs:
            regs['sr'] = regs['ps']
        if set(REGISTERS) - regs.keys() or regs['pc'] != self.start:
            raise ValueError('could not capture the tick entry registers')
        if not (0x800000 <= self.base < 0xa00000 and 0x800000 <= self.slave < 0xa00000):
            raise ValueError('write census needs the documented a1200-fast RAM layout')
        return regs, self.ram()

    def capture_tick(self, capture_writes=False):
        with self.breakpoints((self.start, self.exit)):
            if self.advance() != self.start:
                raise ValueError('flight ended before the next world tick')
        before = self.frame_state()
        snapshot = self.snapshot() if capture_writes else None
        phases = []
        # Even if the view rebuilds and skips the detached stage, the end
        # marker still stops one tick before any presentation can begin.
        markers = [pc for pc in self.phase_names if pc != self.start]
        path = ROOT / 'tmp/timing' / (uuid.uuid4().hex + '.aprof')
        current, clock = self.start, before['clock']
        with self.breakpoints((*markers, self.present, self.exit)):
            while current != self.present:
                try:
                    self.gdb('monitor aprof start')
                    try:
                        following = self.advance()
                    finally:
                        self.gdb(f'monitor aprof stop {path}')
                    header, _, _ = aprof.parse_profile(path.read_text())
                finally:
                    path.unlink(missing_ok=True)
                if following == self.exit:
                    raise ValueError('flight ended during the world tick')
                end_clock = self.clock()
                phases.append((current, self.phase_names[current], clock, end_clock, header))
                current, clock = following, end_clock
        after = self.frame_state()
        if after['scheduled_swaps'] != before['scheduled_swaps']:
            raise ValueError('a native viewport swapped during the tick; measure a settled view')
        if (after['detached_ticks'] - before['detached_ticks']) & 0xffffffff != 1:
            raise ValueError('tick did not use the detached viewport; measure a settled view')
        # An interrupt can change RAM mid-tick. Replay only a capture that
        # stayed within one live field and verify its written bytes below.
        writes = None
        if snapshot is not None and before['clock'] == after['clock'] and not any(
                header['vsyncs'] for _, _, _, _, header in phases):
            writes = replay_tick(self, *snapshot, self.ram(), [pc for pc, *_ in phases])
        return before, after, phases, writes


def read_snapshot(memory, addr, size):
    for base, data in memory.items():
        if base <= addr and addr + size <= base + len(data):
            return data[addr - base:addr - base + size]
    raise ValueError(f'write census touched unmapped RAM at {addr:#x}')


def spans(addresses):
    bounds = []
    for addr in sorted(addresses):
        if bounds and addr == bounds[-1][1]:
            bounds[-1][1] += 1
        else:
            bounds.append([addr, addr + 1])
    return bounds


def replay_tick(reader, regs, initial, final, markers):
    lib = C.CDLL(str(Path(os.environ['AMIGA_UNICORN']) / 'lib/libunicorn.2.dylib'))
    ptr, addr, size = C.c_void_p, C.c_uint64, C.c_size_t
    for name, types in {
        'uc_open': [C.c_int, C.c_int, C.POINTER(ptr)], 'uc_close': [ptr],
        'uc_ctl': [ptr, C.c_int], 'uc_mem_map': [ptr, addr, size, C.c_uint32],
        'uc_mem_write': [ptr, addr, C.c_char_p, size], 'uc_mem_read': [ptr, addr, ptr, size],
        'uc_reg_write': [ptr, C.c_int, ptr], 'uc_reg_read': [ptr, C.c_int, ptr],
        'uc_hook_add': [ptr, C.POINTER(size), C.c_int, ptr, ptr, addr, addr],
        'uc_emu_start': [ptr, addr, addr, addr, size],
    }.items():
        getattr(lib, name).argtypes = types

    def checked(result):
        if result:
            raise ValueError(f'Unicorn rejected tick replay (error {result})')

    def long_at(location):
        return struct.unpack('>I', read_snapshot(initial, location, 4))[0]

    buffer_pointer = long_at(reader.symbol('_epic_view_buffer'))
    buffers = {long_at(buffer_pointer), long_at(buffer_pointer + 4)}
    buffers = {buffer for buffer in buffers if 0x1000 <= buffer <= 0x200000 - 32000}
    copper_starts = (0x1010, 0x1800) if reader.args.version == 'hd' else (0x3864, 0x3c64)
    writes = defaultdict(set)
    consumers = defaultdict(set)
    last_writer = {}
    blitter_pointer = {}
    blits = []
    reached = []
    current = reader.start
    phase = reader.phase_names[current]
    stack_start, stack_end = regs['sp'] - 0x1000, regs['sp'] + 0x40

    def code_hook(_uc, pc, _size, _user):
        nonlocal current, phase
        current = pc
        if pc in reader.phase_names:
            phase = reader.phase_names[pc]
            reached.append(pc)

    def memory_hook(_uc, kind, location, width, value, _user):
        if stack_start <= location < stack_end:
            return
        if kind == 17 and 0xdff054 <= location < 0xdff058:
            data = (value & ((1 << (8 * width)) - 1)).to_bytes(width, 'big')
            blitter_pointer.update(enumerate(data, location))
        if kind == 17 and location in (0xdff058, 0xdff05e):
            parts = [blitter_pointer.get(a) for a in range(0xdff054, 0xdff058)]
            dest = int.from_bytes(bytes(parts), 'big') if None not in parts else None
            blits.append({'phase': phase, 'writer': writer(current),
                          'destination': dest, 'size_register': location, 'value': value & 0xffff})
        for byte in range(location, location + width):
            if kind == 17:
                writes[phase, current].add(byte)
                last_writer[byte] = phase
            elif byte in last_writer and last_writer[byte] != phase:
                consumers[last_writer[byte], phase].add(byte)

    def region(location):
        if any(start <= location < start + 0x400 for start in copper_starts):
            return 'copper lists'
        if any(start <= location < start + 32000 for start in buffers):
            return 'screen buffers'
        if 0x800000 <= location < 0xa00000:
            return 'Fast RAM'
        if location < 0x200000:
            return 'other Chip RAM'
        if 0xdff000 <= location < 0xe00000 or 0xbf0000 <= location < 0xc00000:
            return 'custom chips'
        return 'outside snapshot'

    def writer(pc):
        if reader.base <= pc < reader.slave:
            return f'game+{pc - reader.base:#x}'
        if reader.slave <= pc < reader.slave + 0x10000:
            return f'slave+{pc - reader.slave:#x}'
        return f'{pc:#x}'

    uc = ptr()
    checked(lib.uc_open(7, 1 << 30, C.byref(uc)))  # M68K, big endian.
    try:
        checked(lib.uc_ctl(uc, 7 | 1 << 26 | 1 << 30, C.c_int(2)))  # 68020 instruction model.
        checked(lib.uc_mem_map(uc, 0, 0x1000000, 7))
        for base, data in initial.items():
            checked(lib.uc_mem_write(uc, base, data, len(data)))
        checked(lib.uc_mem_write(uc, 0xdff006, b'\xff\x00', 2))  # Beam on line 255, blitter idle.
        for name in REGISTERS:
            value = C.c_uint32(regs[name])
            checked(lib.uc_reg_write(uc, REGISTERS[name], C.byref(value)))
        code, memory = CODE_HOOK(code_hook), MEMORY_HOOK(memory_hook)
        hook = size()
        checked(lib.uc_hook_add(uc, C.byref(hook), 4, C.cast(code, ptr), None, 1, 0))
        checked(lib.uc_hook_add(uc, C.byref(hook), (1 << 10) | (1 << 11),
                                C.cast(memory, ptr), None, 1, 0))
        pc = C.c_uint32(reader.start)
        for _ in range(1024):
            error = lib.uc_emu_start(uc, pc.value, reader.present, 0, 500000)
            checked(lib.uc_reg_read(uc, REGISTERS['pc'], C.byref(pc)))
            opcode = C.create_string_buffer(2)
            if error != 21 or lib.uc_mem_read(uc, pc.value, opcode, 2) or opcode.raw != b'\x4e\x46':
                break
            # Epic's trap #6 is WHDLoad's cache flush. Retain its effect on
            # self-modifying code without replaying WHDLoad's exception stack.
            checked(lib.uc_ctl(uc, 10 | 1 << 30))  # UC_CTL_TB_FLUSH.
            pc.value += 2
        if error or pc.value != reader.present or reached != markers:
            raise ValueError(f'tick replay did not match the live phase path ({error}, PC {pc.value:#x})')
        checked_bytes = 0
        for start, stop in spans(addr for addr in last_writer if region(addr) != 'custom chips'):
            length = stop - start
            value = C.create_string_buffer(length)
            checked(lib.uc_mem_read(uc, start, value, length))
            expected = read_snapshot(final, start, length)
            if value.raw != expected:
                bad = next(i for i in range(length) if value.raw[i] != expected[i])
                raise ValueError(f'tick replay differs from live RAM at {start + bad:#x}')
            checked_bytes += length
    finally:
        lib.uc_close(uc)

    per_phase = defaultdict(lambda: defaultdict(set))
    sites = []
    for (name, pc), addresses in writes.items():
        for location in addresses:
            per_phase[name][region(location)].add(location)
        sites.append({'phase': name, 'writer': writer(pc), 'ranges': spans(addresses)})
    native_only = spans(base + i for base, data in initial.items()
                        for i, (a, b) in enumerate(zip(data, final[base]))
                        if a != b and not stack_start <= base + i < stack_end and base + i not in last_writer)
    return {'verified_ram_bytes': checked_bytes,
            'other_live_ram_changes': native_only,
            'screen_buffers': sorted(buffers),
            'blitter_starts': blits,
            'bytes_by_phase': {name: {kind: len(addrs) for kind, addrs in buckets.items()}
                               for name, buckets in per_phase.items()},
            'cross_phase_reads': [{'written_by': a, 'read_by': b, 'bytes': len(addrs)}
                                  for (a, b), addrs in consumers.items()],
            'write_sites': sites}


def summarize(phases):
    rows = {}
    for _, name, start, end, header in phases:
        ms = 1000 / (header['colorclock_hz'] * header['CYCLE_UNIT'])
        row = rows.setdefault(name, {'ms': 0, 'chip_ms': 0, 'vsyncs': 0, 'game_fields': 0})
        row['ms'] += header['units'] * ms
        row['chip_ms'] += header['chip_units'] * ms
        row['vsyncs'] += header['vsyncs']
        row['game_fields'] += (end - start) & 0xffffffff
    return rows


def measure(args):
    r = TickReader(args)
    samples = []
    census = None
    for _ in range(args.samples):
        before, after, phases, writes = r.capture_tick(args.writes and census is None)
        if writes is not None:
            census = {'clock': before['clock'], **writes}
        samples.append({'before': before, 'after': after, 'phases': summarize(phases)})
    if args.writes and census is None:
        message = 'no tick fit within one field for a matching RAM replay'
        if r.mode == 1 and '_epic_flight_early' in r.symbols:
            message += '. Use a VERIFY slave with CUSTOM3=3 to sample a tick outside the swap gap'
        raise ValueError(message)
    return {'version': args.version, 'samples': samples, 'census': census}


def print_report(result):
    samples = result['samples']
    costs = defaultdict(list)
    for sample in samples:
        for name, row in sample['phases'].items():
            costs[name].append(row['ms'])
    totals = [sum(row['ms'] for row in s['phases'].values()) for s in samples]
    print(f"{result['version']}, {len(samples)} detached ticks, "
          f"fields {samples[0]['before']['clock']}–{samples[-1]['after']['clock']}")
    print('\n| Phase | Samples | Median ms | Maximum ms |\n|---|---:|---:|---:|')
    for name, values in costs.items():
        print(f'| {name} | {len(values)} | {median(values):.3f} | {max(values):.3f} |')
    print(f'| Whole tick | {len(totals)} | {median(totals):.3f} | {max(totals):.3f} |')
    if result['census']:
        census = result['census']
        print(f"\nVerified {census['verified_ram_bytes']} written RAM bytes at field {census['clock']}.")
        for phase, regions in census['bytes_by_phase'].items():
            print(f"{phase}: " + ', '.join(f'{count} {region}' for region, count in regions.items()))
        if census['blitter_starts']:
            print(f"Blitter starts during the tick: {len(census['blitter_starts'])}.")
        if census['other_live_ram_changes']:
            print(f"Other live RAM changes outside the replay: {len(census['other_live_ram_changes'])} ranges.")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--version', choices=VERSIONS, default='v2')
    p.add_argument('--listing', type=Path, help='vasm listing for the loaded slave')
    p.add_argument('--samples', type=int, default=12)
    p.add_argument('--writes', action='store_true', help='replay one tick and verify its RAM writes')
    p.add_argument('--out', type=Path, help='save JSON under tmp/')
    args = p.parse_args()
    args.scene = None
    if not 1 <= args.samples <= 100:
        p.error('--samples must be 1..100')
    if args.out and not args.out.resolve().is_relative_to(ROOT / 'tmp'):
        p.error('--out must be inside this game’s ignored tmp/')
    try:
        result = measure(args)
    except (ValueError, RuntimeError, OSError) as error:
        p.error(str(error))
    print_report(result)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(result, indent=2) + '\n')


if __name__ == '__main__':
    main()
