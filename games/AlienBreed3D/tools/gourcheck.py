#!/usr/bin/env python3
"""Differential check of the slave's Gouraud span loop (_t_gour) against the game's.

    python3 tools/gourcheck.py [N]

Runs the game's gouraudfloor ($20fbc, from tmp/exe/abd.flat, with the stores patched to
pen bytes as the release build patched them in place before _t_gour) and _t_gour
(assembled from src/hires.s) in Unicorn's 68030 on N random spans (default 20000): 0 to
400 pixels, random steps, accumulators, brightness and condition codes, d4 = 0 (as
_t_split leaves it), a random texture and pen table. Compares the pens written (and the
bytes around them), d0-d7, a0-a6, the stack pointer, the condition codes (X included),
leftbright and brightspd. Exit status 1 on a difference.
"""
import ctypes
import os
import random
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UC_ARCH_M68K, UC_MODE_BIG_ENDIAN = 7, 1 << 30
UC_CTL_CPU_MODEL, UC_CPU_M68K_M68030 = 7, 3
REG_A0, REG_D0, REG_SR, REG_PC = 1, 9, 17, 18
GAME_ENTRY, LBRIGHT = 0x20fbc, 0x20fb4
TEX, PENS, DEST, STACK, CODE_NEW, SENTINEL = 0x200000, 0x318000, 0x400000, 0x5f0000, 0x600000, 0x7f0000
MAXPX = 400
# The release build's in-place patches of the game's loop before _t_gour: move.b
# (a1,d0.w),(a3)+ for the store and its addq, the branches retargeted, a nop past them.
OLD_PATCHES = [(0x20fe0, 0x16f10000), (0x20fe4, 0xd64cdb86), (0x20fe8, 0x55cf000a),
               (0x20fec, 0x54cfffe2), (0x20ff0, 0x60244e71), (0x21004, 0x16f10000),
               (0x21008, 0xd64cdb82), (0x2100c, 0x55cfffe6), (0x21010, 0x54cfffbe)]
OLD_PATCHW = [(0x21014, 0x4e71)]


def load_unicorn():
    lib = Path(os.environ.get('AMIGA_UNICORN', Path.home() / '.local/share/amiga/unicorn'))
    uc = ctypes.CDLL(str(lib / 'lib/libunicorn.2.dylib'))
    uc.uc_reg_write.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    uc.uc_reg_read.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    uc.uc_mem_write.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_char_p, ctypes.c_size_t]
    uc.uc_mem_read.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_void_p, ctypes.c_size_t]
    uc.uc_mem_map.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_size_t, ctypes.c_uint32]
    uc.uc_emu_start.argtypes = [ctypes.c_void_p, ctypes.c_uint64, ctypes.c_uint64,
                                ctypes.c_uint64, ctypes.c_size_t]
    uc.uc_ctl.argtypes = [ctypes.c_void_p, ctypes.c_int]
    return uc


def assemble():
    """_t_gour from src/hires.s at CODE_NEW, its game offsets pointing at LBRIGHT."""
    src = (ROOT / 'src/hires.s').read_text(encoding='latin-1')
    start = src.index('; a Gouraud floor pixel')
    end = src.index('\tENDC\n', src.index('FAIL\t_t_gour')) + len('\tENDC\n')
    text = (f'\tORG\t${CODE_NEW:x}\n\tbra.w\t_t_gour\n'
            f'HUNK\tMACRO\n\tmovea.l\t_ds_hunk0(pc),\\2\n\tadda.l\t_gofs+\\1(pc),\\2\n\tENDM\n'
            f'_ds_hunk0\tdc.l\t0\n_gofs\tdc.l\t${LBRIGHT:x}\nG_LBRIGHT\t= 0\n'
            f'{src[start:end]}\n')
    tmp = Path(tempfile.mkdtemp(dir=ROOT / 'tmp'))
    s, b = tmp / 'gour.s', tmp / 'gour.bin'
    s.write_text(text, encoding='latin-1')
    try:
        subprocess.run([os.environ.get('VASM', 'vasmm68k_mot'), '-m68030', '-Fbin', '-quiet',
                        '-o', str(b), str(s)], check=True)
        return b.read_bytes()
    finally:
        for p in tmp.iterdir():
            p.unlink()
        tmp.rmdir()


class Cpu:
    def __init__(self, uc, game, new):
        self.uc = uc
        h = ctypes.c_void_p()
        if uc.uc_open(UC_ARCH_M68K, UC_MODE_BIG_ENDIAN, ctypes.byref(h)):
            sys.exit('uc_open failed')
        self.h = h
        uc.uc_ctl(h, (1 << 30) | (1 << 26) | UC_CTL_CPU_MODEL, ctypes.c_int(UC_CPU_M68K_M68030))
        uc.uc_mem_map(h, 0, 0x800000, 7)
        self.write(0, game)
        self.write(CODE_NEW, new)

    def write(self, a, b):
        self.uc.uc_mem_write(self.h, a, bytes(b), len(b))

    def read(self, a, n):
        buf = ctypes.create_string_buffer(n)
        self.uc.uc_mem_read(self.h, a, buf, n)
        return buf.raw

    def reg(self, r, v=None):
        x = ctypes.c_uint32(v & 0xffffffff if v is not None else 0)
        (self.uc.uc_reg_write if v is not None else self.uc.uc_reg_read)(self.h, r, ctypes.byref(x))
        return x.value

    def run(self, entry, regs, sr, mem):
        for a, b in mem:
            self.write(a, b)
        for i, v in enumerate(regs):          # d0-d7, a0-a6
            self.reg(REG_D0 + i if i < 8 else REG_A0 + i - 8, v)
        self.write(STACK - 4, struct.pack('>I', SENTINEL))
        self.reg(REG_A0 + 7, STACK - 4)
        self.reg(REG_SR, 0x2700 | sr)
        err = self.uc.uc_emu_start(self.h, entry, SENTINEL, 0, 200000)
        if err:
            return ('error', err, hex(self.reg(REG_PC)))
        out = [self.reg(REG_D0 + i) for i in range(8)] + [self.reg(REG_A0 + i) for i in range(8)]
        return (out, self.reg(REG_SR) & 0x1f, self.read(DEST - 16, MAXPX + 32),
                self.read(LBRIGHT, 8))


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
    game = bytearray((ROOT / 'tmp/exe/abd.flat').read_bytes())
    if game[GAME_ENTRY:GAME_ENTRY + 6] != bytes.fromhex('203900020fb4'):
        sys.exit('tmp/exe/abd.flat: not the $c4dc version at $20fbc (tools/exe.py)')
    for o, v in OLD_PATCHES:
        game[o:o + 4] = struct.pack('>I', v)
    for o, v in OLD_PATCHW:
        game[o:o + 2] = struct.pack('>H', v)
    uc = load_unicorn()
    cpu = Cpu(uc, game, assemble())
    rnd = random.Random(1)
    cpu.write(TEX, rnd.randbytes(0x10000))
    cpu.write(PENS - 0x8000, rnd.randbytes(0x10000))
    # the first start after the map takes the reset vectors at 0 (the game's code): run once
    cpu.run(CODE_NEW, [0] * 7 + [0, TEX, PENS, 0, DEST, 0, 0, 0], 0, [])
    bad = 0
    for t in range(n):
        px = t % 10 if t < 100 else rnd.randrange(MAXPX + 1)
        r = lambda: rnd.getrandbits(32)
        regs = [r(), r(), r(), r(), 0, r(), r(), px,          # d0-d7: d4 = 0, d7 the pixels
                TEX, PENS, r(), DEST, r() & 0xffff, r(), r()]   # a0-a6
        mem = [(DEST - 16, rnd.randbytes(MAXPX + 32)), (LBRIGHT, rnd.randbytes(8))]
        sr = rnd.getrandbits(5)
        ref = cpu.run(GAME_ENTRY, regs, sr, mem)
        new = cpu.run(CODE_NEW, regs, sr, mem)
        if ref != new:
            bad += 1
            if bad <= 5:
                print(f'span {t}: {px} pixels differ')
                if ref[0] == 'error' or new[0] == 'error':
                    print('  ', ref[:3] if ref[0] == 'error' else 'ref ok', new[:3] if new[0] == 'error' else 'new ok')
                    continue
                names = [f'd{i}' for i in range(8)] + [f'a{i}' for i in range(8)]
                for nm, a, b in zip(names, ref[0], new[0]):
                    if a != b:
                        print(f'   {nm} ${a:08x} ${b:08x}')
                if ref[1] != new[1]:
                    print(f'   ccr ${ref[1]:02x} ${new[1]:02x}')
                if ref[2] != new[2]:
                    i = next(i for i in range(len(ref[2])) if ref[2][i] != new[2][i])
                    print(f'   pens differ from byte {i - 16}')
                if ref[3] != new[3]:
                    print(f'   leftbright/brightspd {ref[3].hex()} {new[3].hex()}')
    print(f'{n} spans, {bad} differ')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
