#!/usr/bin/env python3
"""Replay one frame of the game's 3D view in Unicorn from a dump and count each routine's
memory accesses by region: what stays in Chip RAM and what could live in Fast RAM.

    python3 tools/census.py CHIP REGS [STOP] [--blocks]

CHIP is Chip RAM 0-$80000 and REGS gdb's `info registers` lines, both taken at a breakpoint
on the frame routine's entry ($3b646, SPS 2466 addresses; tools/jws.py `until 0x3b646`, then
`gdb info registers` and `gdb dump binary memory CHIP 0 0x80000`). The run stops at STOP
(default $3b720, the swap, whose first loop waits for the VBL). The custom chips read as idle
(DMACONR 0, so blitter waits fall through) and no interrupt is taken, so the VBL, copper and
audio handlers are not counted. An access is one CPU bus access of 1, 2 or 4 bytes: a 68040
reads or writes a longword in one Chip-bus access.

--blocks also lists the hottest 256-byte blocks outside the screens, with how the
instructions that touch them address memory: absolute (the address is in the instruction,
so moving the data means patching that instruction) or through a register.

Regions: stack (0-$400, the supervisor stack the game sets at $3f0), low variables
($400-$5ed0: the ball, camera and game state the code reaches with absolute word addresses),
image (the loaded Main from $5ed0: code and its tables), the two screens ($6fe00-$7fe00),
other Chip buffers, custom registers.
"""
import bisect
import ctypes as C
import os
import re
import struct
import sys
from collections import defaultdict

IMAGE = 0x5ed0
lib = C.CDLL(os.path.join(os.environ.get('AMIGA_UNICORN', os.path.expanduser('~/.local/share/amiga/unicorn')),
                          'lib', 'libunicorn.2.dylib'))
P = C.c_void_p
lib.uc_open.argtypes = [C.c_int, C.c_int, C.POINTER(P)]
lib.uc_ctl.argtypes = [P, C.c_int]
lib.uc_mem_map.argtypes = [P, C.c_uint64, C.c_size_t, C.c_uint32]
lib.uc_mem_write.argtypes = [P, C.c_uint64, C.c_char_p, C.c_size_t]
lib.uc_reg_write.argtypes = [P, C.c_int, P]
lib.uc_reg_read.argtypes = [P, C.c_int, P]
lib.uc_emu_start.argtypes = [P, C.c_uint64, C.c_uint64, C.c_uint64, C.c_size_t]
lib.uc_emu_stop.argtypes = [P]
lib.uc_hook_add.argtypes = [P, C.POINTER(C.c_size_t), C.c_int, P, P, C.c_uint64, C.c_uint64]
MEMCB = C.CFUNCTYPE(None, P, C.c_int, C.c_uint64, C.c_int, C.c_int64, P)
CODECB = C.CFUNCTYPE(None, P, C.c_uint64, C.c_uint32, P)
HOOK_CODE, HOOK_READ, HOOK_WRITE = 4, 1 << 10, 1 << 11
WRITE = 17
REG = {**{f'a{i}': 1 + i for i in range(7)}, 'sp': 8, **{f'd{i}': 9 + i for i in range(8)},
       'sr': 17, 'pc': 18}


def ok(e):
    if e:
        raise RuntimeError(f'unicorn error {e}')


def region(a, screens):
    if a >= 0xdff000:
        return 'custom'
    if a < 0x400:
        return 'stack'
    if a < IMAGE:
        return 'low vars'
    if any(s <= a < s + 0x8000 for s in screens):
        return 'screens'
    if a < 0x4b000:
        return 'image'
    return 'chip buffers'


def routine_starts(chip):
    """Function starts: the targets of every absolute jsr/jmp in the image."""
    s = set()
    for m in re.finditer(rb'\x4e[\xb9\xf9]\x00[\x00-\x07]..', chip, re.S):
        if m.start() % 2 == 0 and IMAGE <= m.start() < 0x4b000:
            t = struct.unpack('>I', chip[m.start() + 2:m.start() + 6])[0]
            if IMAGE <= t < 0x80000:
                s.add(t)
    return sorted(s)


def main(chip_path, regs_path, stop=0x3b720, blocks=False):
    chip = open(chip_path, 'rb').read()
    regs = {}
    for line in open(regs_path):
        w = line.split()
        if len(w) >= 2 and w[0] in REG and w[1].startswith('0x'):
            regs[w[0]] = int(w[1], 16)
    screens = sorted({struct.unpack('>I', chip[a:a + 4])[0] for a in (0x5f0e, 0x5f12)})
    uc = P()
    ok(lib.uc_open(7, 1 << 30, C.byref(uc)))                  # M68K, big endian
    ok(lib.uc_ctl(uc, 7 | 1 << 26 | 1 << 30, C.c_int(4)))      # CPU model: 68040
    ok(lib.uc_mem_map(uc, 0, 0x1000000, 7))
    ok(lib.uc_mem_write(uc, 0, chip, len(chip)))
    for n, r in sorted(REG.items(), key=lambda kv: kv[0] != 'sr'):   # SR first: it picks the stack
        if n in regs and n != 'pc':
            ok(lib.uc_reg_write(uc, r, C.byref(C.c_uint32(regs[n]))))
    starts = routine_starts(chip)
    st = {'pc': regs['pc'], 'n': 0}
    acc = defaultdict(lambda: defaultdict(int))     # pc -> (region, rw) -> accesses
    blk = defaultdict(lambda: defaultdict(int))     # 256-byte block -> pc -> accesses
    execs = defaultdict(int)

    def code(u, addr, size, user):
        if addr == stop:
            lib.uc_emu_stop(u)
            return
        st['pc'] = addr
        st['n'] += 1
        execs[addr] += 1

    def mem(u, kind, addr, size, value, user):
        reg = region(addr, screens)
        acc[st['pc']][(reg, 'w' if kind == WRITE else 'r')] += 1
        if reg not in ('screens', 'custom'):
            blk[addr & ~0xff][st['pc']] += 1

    hc, hm = CODECB(code), MEMCB(mem)
    h = C.c_size_t()
    ok(lib.uc_hook_add(uc, C.byref(h), HOOK_CODE, C.cast(hc, P), None, 1, 0))
    ok(lib.uc_hook_add(uc, C.byref(h), HOOK_READ | HOOK_WRITE, C.cast(hm, P), None, 1, 0))
    err = lib.uc_emu_start(uc, regs['pc'], 0, 0, 50_000_000)
    pc = C.c_uint32()
    lib.uc_reg_read(uc, 18, C.byref(pc))
    print(f'stopped at {pc.value:#x} (error {err}) after {st["n"]} instructions; '
          f'screens {" ".join(f"{s:#x}" for s in screens)}')

    by_region = defaultdict(int)
    by_routine = defaultdict(lambda: defaultdict(int))
    rexec = defaultdict(int)
    for p, d in acc.items():
        i = bisect.bisect_right(starts, p) - 1
        r = starts[i] if i >= 0 else p
        for k, v in d.items():
            by_region[k] += v
            by_routine[r][k[0]] += v
    for p, n in execs.items():
        i = bisect.bisect_right(starts, p) - 1
        rexec[starts[i] if i >= 0 else p] += n
    total = sum(by_region.values())
    print(f'\n{total} accesses, {st["n"]} instructions')
    names = ['stack', 'low vars', 'image', 'chip buffers', 'screens', 'custom']
    for name in names:
        r, w = by_region[(name, 'r')], by_region[(name, 'w')]
        if r + w:
            print(f'  {name:13s} {r + w:7d} ({100 * (r + w) / total:5.1f}%)  reads {r:6d} writes {w:6d}')
    print(f'\n{"routine":>8} {"instr":>7} ' + ' '.join(f'{n:>12}' for n in names))
    for r, d in sorted(by_routine.items(), key=lambda kv: -sum(kv[1].values()))[:30]:
        print(f'{r:8x} {rexec[r]:7d} ' + ' '.join(f'{d[n]:12d}' for n in names))


    if blocks:
        print_blocks(chip, blk, starts)


def absolute_operands(chip, pc):
    """The absolute addresses (abs.w, abs.l) among the first instruction's extension words,
    roughly: any extension word or long that holds an address the instruction could name."""
    op = struct.unpack('>H', chip[pc:pc + 2])[0]
    modes = [(op >> 3) & 7, op & 7, (op >> 6) & 7, (op >> 9) & 7]
    return (modes[0] == 7 and modes[1] in (0, 1)) or (modes[2] == 7 and modes[3] in (0, 1))


def print_blocks(chip, blk, starts):
    total = sum(sum(d.values()) for d in blk.values())
    print(f'\nhottest 256-byte blocks outside the screens ({total} accesses)')
    for b, d in sorted(blk.items(), key=lambda kv: -sum(kv[1].values()))[:40]:
        n = sum(d.values())
        ab = sum(v for p, v in d.items() if absolute_operands(chip, p))
        rs = sorted({starts[bisect.bisect_right(starts, p) - 1] for p in d if bisect.bisect_right(starts, p)})
        print(f'  {b:06x} {n:6d} ({100 * n / total:4.1f}%) absolute {100 * ab / n:3.0f}%  '
              f'{len(d):3d} instructions in {" ".join(f"{r:x}" for r in rs[:8])}{" ..." if len(rs) > 8 else ""}')


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a != '--blocks']
    if len(args) < 2:
        sys.exit(__doc__)
    main(args[0], args[1], int(args[2], 16) if len(args) > 2 else 0x3b720, '--blocks' in sys.argv)
