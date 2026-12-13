#!/usr/bin/env python3
"""Replay F-29 Retaliator's flight main loop in Unicorn from a dump and list what each call writes.

    python3 tools/census.py DUMP [PASSES]

DUMP is a prefix: DUMP.chip (Chip RAM 0-$80000), DUMP.exp (ExpMem $41ff0000-$41ff4000)
and DUMP.regs (gdb `info registers` lines "name value"), taken at a breakpoint on the pass's
first instruction (game offset $6c0, the PAL later release loaded at $720e). The custom chips
read as idle (DMACONR 0, the beam on line 255), so blitter waits and the VBL wait fall through
and the blitter does nothing. Each write is put down to the main-loop instruction last run
(the call that made it); writes into the two screens are left out. Prints, per call, the
written ranges as game offsets, and which of them later calls read.
"""
import ctypes as C
import os
import struct
import sys
from collections import defaultdict

G = 0x720e
LOOP = (G + 0x6c0, G + 0xaa4)
EXP = 0x41ff0000
SCREENS = []          # filled from the dump's screen pointers

lib = C.CDLL(os.path.join(os.environ['AMIGA_UNICORN'], 'lib', 'libunicorn.2.dylib'))
P = C.c_void_p
lib.uc_open.argtypes = [C.c_int, C.c_int, C.POINTER(P)]
lib.uc_ctl.argtypes = [P, C.c_int]
lib.uc_mem_map.argtypes = [P, C.c_uint64, C.c_size_t, C.c_uint32]
lib.uc_mem_write.argtypes = [P, C.c_uint64, C.c_char_p, C.c_size_t]
lib.uc_mem_read.argtypes = [P, C.c_uint64, C.c_void_p, C.c_size_t]
lib.uc_reg_write.argtypes = [P, C.c_int, P]
lib.uc_reg_read.argtypes = [P, C.c_int, P]
lib.uc_emu_start.argtypes = [P, C.c_uint64, C.c_uint64, C.c_uint64, C.c_size_t]
lib.uc_emu_stop.argtypes = [P]
lib.uc_hook_add.argtypes = [P, C.POINTER(C.c_size_t), C.c_int, P, P, C.c_uint64, C.c_uint64]
MEMCB = C.CFUNCTYPE(None, P, C.c_int, C.c_uint64, C.c_int, C.c_int64, P)
CODECB = C.CFUNCTYPE(None, P, C.c_uint64, C.c_uint32, P)
HOOK_CODE, HOOK_READ, HOOK_WRITE = 4, 1 << 10, 1 << 11
REG = {**{f'a{i}': 1 + i for i in range(7)}, 'sp': 8, **{f'd{i}': 9 + i for i in range(8)},
       'sr': 17, 'pc': 18}


def ok(e):
    if e:
        raise RuntimeError(f'unicorn error {e}')


class Machine:
    def __init__(self, prefix):
        self.uc = P()
        ok(lib.uc_open(7, 1 << 30, C.byref(self.uc)))            # M68K, big endian
        ok(lib.uc_ctl(self.uc, 7 | 1 << 26 | 1 << 30, C.c_int(4)))  # CPU model: 68040
        ok(lib.uc_mem_map(self.uc, 0, 0x1000000, 7))
        ok(lib.uc_mem_map(self.uc, EXP, 0x10000, 7))
        self.put(0, open(prefix + '.chip', 'rb').read())
        self.put(EXP, open(prefix + '.exp', 'rb').read())
        self.put(0xdff006, b'\xff\x00')                           # VHPOSR: line 255
        self.regs = {}
        for line in open(prefix + '.regs'):
            n, v = line.split()[:2]
            self.regs[n] = int(v, 16)
        for n, r in sorted(REG.items(), key=lambda kv: kv[0] != 'sr'):   # SR first: it picks the stack
            if n in self.regs and n != 'pc':
                self.wreg(r, self.regs[n])

    def put(self, a, b):
        ok(lib.uc_mem_write(self.uc, a, bytes(b), len(b)))

    def get(self, a, n):
        b = C.create_string_buffer(n)
        ok(lib.uc_mem_read(self.uc, a, b, n))
        return b.raw

    def long(self, a):
        return struct.unpack('>I', self.get(a, 4))[0]

    def wreg(self, r, v):
        x = C.c_uint32(v)
        ok(lib.uc_reg_write(self.uc, r, C.byref(x)))

    def rreg(self, r):
        x = C.c_uint32()
        ok(lib.uc_reg_read(self.uc, r, C.byref(x)))
        return x.value


def census(prefix, passes=2):
    m = Machine(prefix)
    screens = sorted({m.long(0x107d6), m.long(0x107da)})
    skip = [(s, s + 32000) for s in screens] + [(0xdff000, 0xe00000), (0xbf0000, 0xc00000), (EXP + 0x3e00, EXP + 0x4000)]
    state = {'phase': None, 'pass': 0}
    writes = defaultdict(set)          # (pass, phase) -> byte addresses
    reads = defaultdict(set)
    blits = defaultdict(int)           # BLTSIZE writes
    scr = defaultdict(int)             # CPU bytes written into the screens
    order = []

    def code(uc, addr, size, user):
        if addr == G + 0x6c0:
            state['pass'] += 1
            if state['pass'] > passes:
                lib.uc_emu_stop(uc)
                return
        state['phase'] = addr - G
        key = (state['pass'], addr - G)
        if key not in order:
            order.append(key)

    def mem(uc, kind, addr, size, value, user):
        key = (state['pass'], state['phase'])
        if any(lo <= addr < hi for lo, hi in skip):
            if kind == 17:
                if 0xdff040 <= addr < 0xdff076:
                    blits[key] += addr == 0xdff058
                elif addr < 0x80000:
                    scr[key] += size
            return
        (writes if kind == 17 else reads)[key].update(range(addr, addr + size))

    hc, hm = CODECB(code), MEMCB(mem)
    h = C.c_size_t()
    ok(lib.uc_hook_add(m.uc, C.byref(h), HOOK_CODE, C.cast(hc, P), None, *LOOP))
    ok(lib.uc_hook_add(m.uc, C.byref(h), HOOK_READ | HOOK_WRITE, C.cast(hm, P), None, 1, 0))
    err = lib.uc_emu_start(m.uc, G + 0x6c0, 0, 0, 200_000_000)
    pc = m.rreg(18)
    return m, order, writes, reads, err, pc, screens, blits, scr


def ranges(addrs, gap=4):
    out = []
    for a in sorted(addrs):
        if out and a - out[-1][1] <= gap:
            out[-1][1] = a + 1
        else:
            out.append([a, a + 1])
    return out


def fmt(a):
    if G <= a < 0x80000:
        return f'g+{a - G:x}'
    return f'{a:x}'


if __name__ == '__main__':
    prefix = sys.argv[1]
    passes = int(sys.argv[2]) if len(sys.argv) > 2 else 2
    m, order, writes, reads, err, pc, screens, blits, scr = census(prefix, passes)
    print(f'stopped at {fmt(pc)} err {err}; screens {[hex(s) for s in screens]}')
    for key in order:
        w = writes.get(key, ())
        if not w and not blits[key] and not scr[key]:
            continue
        later = set()
        for k2 in order:
            if k2 > key or (k2[0] > key[0]):
                later |= reads.get(k2, set())
        rs = ranges(w)
        txt = ' '.join(f'{fmt(a)}-{b - a:x}{"*" if any(x in later for x in range(a, b)) else ""}' for a, b in rs[:60])
        more = f' (+{len(rs) - 60} ranges)' if len(rs) > 60 else ''
        print(f'pass {key[0]} {key[1]:x}: blits {blits[key]} screen bytes {scr[key]}; {len(w)} bytes: {txt}{more}')
