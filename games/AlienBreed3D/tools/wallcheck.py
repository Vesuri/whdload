#!/usr/bin/env python3
"""Differential check of the slave's wall strip loops (_t_wdraw, _t_wsimple) against the game's.

    python3 tools/wallcheck.py [N]

Runs the game's strip loops ($1cbd4 a texel or more a pixel, $1caf4 less; from
tmp/exe/abd.flat, with the release build's pen-byte and stride patches) and ours (assembled
from src/hires.s with _t_wallpal and _t_unwalls) in Unicorn's 68030 on N random strips of
each kind (default 20000): random wall files (unpacked by _t_unwalls), packing, column,
texture height (32-128 rows), row, step and length (0-240 pixels). Each strip is drawn from
the unpacked planes and, with the wall's planes cleared, from the packed texture. Compares
the lines written (and the bytes around them), d1-d4, d6, d7, a0-a4, a6 and the stack
pointer (d0, d5 and a5 are free in the loops; the condition codes are not read after a
strip). Exit status 1 on a difference.
"""
import collections
import ctypes
import os
import random
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gourcheck import load_unicorn, UC_ARCH_M68K, UC_MODE_BIG_ENDIAN, UC_CTL_CPU_MODEL, \
    UC_CPU_M68K_M68030, REG_A0, REG_D0, REG_SR, REG_PC  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
DS_STRIDE = 288
WDRAW, WSIMPLE = 0x1cbd4, 0x1caf4
CHUNK, TILES, WALLPAL = 0xc0000, 0xc1000, 0xc2000      # G_WALLCHUNK, G_WALLTILES, G_WALLPAL
WALLS, AREA, PENS, DEST = 0x100000, 0x300000, 0x380000, 0x400000
STACK, CODE_NEW, SENTINEL = 0x5f0000, 0x600000, 0x7f0000
AREA_SIZE, UWTAB, UWALLS = 0x50000, 0x1000, 0x1100
MAXPX = 240
CCR = {0: 0x08, 1: 0x04, 2: 0x00}   # cmpi.b #1,pack: lt (N), eq (Z), gt


def game_patches():
    """The release patch list's PL_L/PL_W within the game's strip loops ($1ca80-$1cb88)."""
    out = []
    for path in ('src/AlienBreed3D.s', 'src/stride.s'):
        for m in re.finditer(r'^\tPL_([LW])\t\$([0-9a-f]+),([^\s;]+)',
                             (ROOT / path).read_text(encoding='latin-1'), re.M):
            o = int(m.group(2), 16)
            if 0x1ca80 <= o < 0x1cbe0:
                v = m.group(3).replace('$', '0x').replace('DS_STRIDE', str(DS_STRIDE))
                out.append((o, m.group(1), eval(v)))
    return out


def assemble():
    src = (ROOT / 'src/hires.s').read_text(encoding='latin-1')
    a = src[src.index('; the entry: d0 = (d6 - 1) % 8'):src.index('; a Gouraud floor pixel')]
    b = src[src.index('_t_wallpal\n'):src.index('.done\trts\n', src.index('_t_unwalls\n')) + 10]
    text = f"""\tORG\t${CODE_NEW:x}
\tbra.w\t_t_wdraw
\tbra.w\t_t_wsimple
\tbra.w\t_t_wallpal
\tbra.w\t_t_unwalls
DS_STRIDE\t= {DS_STRIDE}
N_WALLS\t= 14
PA_OFF\t= 0
PA_WALLS\t= 0
PA_SIZE\t= ${AREA_SIZE:x}
DA_UWTAB\t= ${UWTAB:x}
DA_UWALLS\t= ${UWALLS:x}
HUNK\tMACRO
\tmovea.l\t_ds_hunk0(pc),\\2
\tadda.l\t_gofs+\\1(pc),\\2
\tENDM
GLEA\tMACRO
\tmovea.l\ta5,\\2
\tadda.l\t_gofs+\\1(pc),\\2
\tENDM
_expmem\tdc.l\t${AREA:x}
_ds_hunk0\tdc.l\t0
_gofs
G_WALLPAL\t= *-_gofs
\tdc.l\t${WALLPAL:x}
G_WALLCHUNK\t= *-_gofs
\tdc.l\t${CHUNK:x}
G_WALLTILES\t= *-_gofs
\tdc.l\t${TILES:x}
_gwall\tdc.w\t8
{a}
{b}
"""
    tmp = Path(tempfile.mkdtemp(dir=ROOT / 'tmp'))
    s, o = tmp / 'wall.s', tmp / 'wall.bin'
    s.write_text(text, encoding='latin-1')
    try:
        subprocess.run([os.environ.get('VASM', 'vasmm68k_mot'), '-m68030', '-no-opt', '-Fbin', '-quiet',
                        '-o', str(o), str(s)], check=True)
        return o.read_bytes()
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

    def flush(self):
        """Drop translated code (after code in memory changes)."""
        self.uc.uc_ctl(self.h, (1 << 30) | 10)    # UC_CTL_WRITE(UC_CTL_TB_FLUSH, 0)

    def read(self, a, n):
        buf = ctypes.create_string_buffer(n)
        self.uc.uc_mem_read(self.h, a, buf, n)
        return buf.raw

    def reg(self, r, v=None):
        x = ctypes.c_uint32(v & 0xffffffff if v is not None else 0)
        (self.uc.uc_reg_write if v is not None else self.uc.uc_reg_read)(self.h, r, ctypes.byref(x))
        return x.value

    def run(self, entry, regs, sr=0):
        for i, v in enumerate(regs):          # d0-d7, a0-a6
            self.reg(REG_D0 + i if i < 8 else REG_A0 + i - 8, v)
        self.write(STACK - 4, struct.pack('>I', SENTINEL))
        self.reg(REG_A0 + 7, STACK - 4)
        self.reg(REG_SR, 0x2700 | sr)
        err = self.uc.uc_emu_start(self.h, entry, SENTINEL, 0, 2000000)
        if err:
            return ('error', err, hex(self.reg(REG_PC)))
        return [self.reg(REG_D0 + i) for i in range(8)] + [self.reg(REG_A0 + i) for i in range(8)]


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
    game = bytearray((ROOT / 'tmp/exe/abd.flat').read_bytes())
    if game[0x1cbd4:0x1cbd8] != bytes.fromhex('5ccefeaa'):
        sys.exit('tmp/exe/abd.flat: not the $c4dc version (tools/exe.py)')
    for o, size, v in game_patches():
        game[o:o + (4 if size == 'L' else 2)] = struct.pack('>I' if size == 'L' else '>H', v)
    uc = load_unicorn()
    cpu = Cpu(uc, game, assemble())
    rnd = random.Random(1)
    cpu.run(CODE_NEW, [0] * 15)               # the first start takes the reset vectors at 0
    # wall files: 2048 bytes of colours, then columns of 128 words (any height reads within)
    walls, a = [], WALLS
    for w in range(5):
        cols = rnd.randrange(8, 40)
        size = 2048 + cols * 256
        cpu.write(a, rnd.randbytes(size))
        walls.append((a, cols))
        a += size + 4
    chunk = b''.join(struct.pack('>II', 0, 2048 + c * 256) for _, c in walls) + bytes(8)
    cpu.write(CHUNK, chunk)
    cpu.write(TILES, b''.join(struct.pack('>I', b) for b, _ in walls))
    cpu.write(PENS, rnd.randbytes(64))
    r = cpu.run(CODE_NEW + 12, [0] * 4 + [0] * 4 + [0] * 4 + [AREA, 0, 0])   # a4, a5 = 0
    if r[0] == 'error':
        sys.exit(f'_t_unwalls: {r}')
    bad = 0
    kinds = collections.Counter()
    names = [f'd{i}' for i in range(8)] + [f'a{i}' for i in range(8)]
    keep = [1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 14, 15]
    for t in range(n * 2):
        simple = t & 1
        w = rnd.randrange(len(walls))
        base, cols = walls[w]
        pack = rnd.randrange(3)
        height = 1 << rnd.randrange(5, 8)
        col = rnd.randrange(cols * 128 // height)
        a5 = base + 2048 + col * height * 2
        px = t // 2 % 10 if t < 40 else rnd.randrange(MAXPX + 1) if rnd.random() < .5 else \
            rnd.randrange(height)             # often within the texture: the unmasked loop
        if simple:
            step = rnd.randrange(0x10000) & 0xffff if rnd.random() < .5 else rnd.randrange(0xb001)
            d2 = step << 16                   # [frac:0]
        else:
            step = rnd.randrange(0x8000, 0x60000)
            d2 = ((step & 0xffff) << 16) | (step >> 16)        # [frac:int]
        d4 = (rnd.getrandbits(16) << 16) | rnd.randrange(height)
        dest = DEST + 8 * DS_STRIDE
        regs = [DS_STRIDE, 0, d2, d2 & 0xffff0000, d4, d2 & 0xffff0000, px, height - 1,
                rnd.getrandbits(32), rnd.getrandbits(32), PENS, dest, rnd.getrandbits(32), a5,
                rnd.getrandbits(32)]
        span = (MAXPX + 16) * DS_STRIDE
        junk = rnd.randbytes(span)
        cpu.write(DEST, junk)
        ref = cpu.run(WSIMPLE if simple else WDRAW, regs, CCR[pack])
        refm = cpu.read(DEST, span)
        for planes in (True, False):
            if not planes:                    # this wall drawn from its packed texture
                tab = cpu.read(AREA + UWTAB + w * 8, 8)
                cpu.write(AREA + UWTAB + w * 8, bytes(8))
            cpu.run(CODE_NEW + 8, [0, w] + [0] * 9 + [base, 0, 0, 0])   # _t_wallpal: d1, a3
            cpu.write(DEST, junk)
            new = cpu.run(CODE_NEW + (4 if simple else 0), regs, CCR[pack])
            newm = cpu.read(DEST, span)
            if not planes:
                cpu.write(AREA + UWTAB + w * 8, tab)
            if new[0] == 'error' or ref[0] == 'error' or newm != refm or \
                    any(ref[i] != new[i] for i in keep):
                bad += 1
                kinds[(('simple' if simple else 'draw'), pack, 'planes' if planes else 'packed',
                       'empty' if px == 0 else 'pixels', 'lines' if newm != refm else 'registers')] += 1
                if bad <= 5:
                    print(f"strip {t}: {'simple' if simple else 'draw'} pack {pack} height {height}"
                          f" {px} px, {'planes' if planes else 'packed'}")
                    if new[0] == 'error' or ref[0] == 'error':
                        print('  ', ref if ref[0] == 'error' else 'ref ok', new if new[0] == 'error' else 'new ok')
                        continue
                    for i in keep:
                        if ref[i] != new[i]:
                            print(f'   {names[i]} ${ref[i]:08x} ${new[i]:08x}')
                    if newm != refm:
                        i = next(i for i in range(span) if newm[i] != refm[i])
                        print(f'   lines differ from byte {i - 8 * DS_STRIDE}')
    for k, v in sorted(kinds.items()):
        print('  ', *k, v)
    print(f'{n * 2} strips ({n} of each loop), each from the planes and packed: {bad} differ')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
