#!/usr/bin/env python3
"""Differential check of the slave's bitmap column loops (_t_bm0-2) against the game's.

    python3 tools/bmcheck.py [N]

Runs the game's BitMapObj column loops ($21a08, $21a30, $21a5a to their dbf d3; from
tmp/exe/abd.flat with the release build's pen-byte and stride patches) and the same with
the slave's PL_PS to _t_bm0-2 and PL_S past the game's loop (assembled from src/hires.s), in Unicorn's 68030, on N random
columns of each packing (default 20000): 1-301 rows, random texture, start and pens, half
the steps less than a texel a pixel (the run loops _t_bmr0-2) and half 1/8 to 4 texels,
texel 0 transparent, d0 with bits 8-15 clear (the game's pen index needs it). Compares the
lines (and the bytes around them), every register and the condition codes. Exit status 1
on a difference.
"""
import random
import re
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gourcheck import load_unicorn  # noqa: E402
from wallcheck import Cpu, DS_STRIDE  # noqa: E402
from objcheck import vasm  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
LOOPS = [(0x21a08, 0x21a2a), (0x21a30, 0x21a54), (0x21a5a, 0x21a7e)]
TEX, PENS, DEST, STACK, CODE_NEW = 0x200000, 0x280000, 0x300000, 0x5f0000, 0x600000
MAXROWS = 301


def game_patches():
    out = []
    for path in ('src/AlienBreed3D.s', 'src/stride.s'):
        for m in re.finditer(r'^\tPL_([LW])\t\$([0-9a-f]+),([^\s;]+)',
                             (ROOT / path).read_text(encoding='latin-1'), re.M):
            o = int(m.group(2), 16)
            if 0x21a08 <= o < 0x21a82:
                v = m.group(3).replace('$', '0x').replace('DS_STRIDE', str(DS_STRIDE))
                out.append((o, m.group(1), eval(v)))
    return out


def assemble():
    src = (ROOT / 'src/hires.s').read_text(encoding='latin-1')
    body = src[src.index('; by (pixels - 1) % 8'):src.index('_t_wdraw\n\tblt.w')]
    return vasm(f'\tORG\t${CODE_NEW:x}\n\tbra.w\t_t_bm0\n\tbra.w\t_t_bm1\n\tbra.w\t_t_bm2\n'
                f'DS_STRIDE\t= {DS_STRIDE}\n{body}')


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20000
    game = bytearray((ROOT / 'tmp/exe/abd.flat').read_bytes())
    if game[0x21a08:0x21a0e] != bytes.fromhex('2c0522053f04'):
        sys.exit('tmp/exe/abd.flat: not the $c4dc version at $21a08 (tools/exe.py)')
    for o, size, v in game_patches():
        game[o:o + (4 if size == 'L' else 2)] = struct.pack('>I' if size == 'L' else '>H', v)
    orig = {a: bytes(game[a:b]) for a, b in LOOPS}
    uc = load_unicorn()
    cpu = Cpu(uc, game, assemble())
    cpu.run(CODE_NEW + 0x100000, [0] * 15)    # the first start takes the reset vectors at 0
    rnd = random.Random(1)
    cpu.write(TEX, rnd.randbytes(0x20000))
    bad = 0
    span = (MAXROWS + 16) * DS_STRIDE
    for t in range(n * 3):
        pack = t % 3
        start, stop = LOOPS[pack]
        rows = t // 3 % 12 if t < 36 else rnd.randrange(MAXROWS)   # d4 = rows - 1 + 1 ... 0-300
        # half of them less than a texel a pixel (the run loops, _t_bmr0-2), down to 1/4096
        step = rnd.randrange(0x10, 0x10000) if t % 2 else rnd.randrange(0x2000, 0x40000)
        d2 = ((step & 0xffff) << 16) | (step >> 16)                 # [frac:int]
        d5 = (rnd.getrandbits(16) << 16) | (rnd.randrange(0x4000) if t % 4 else rnd.randrange(0xfe00, 0x10000))
        pens = rnd.randbytes(64)
        cpu.write(PENS, pens)
        regs = [rnd.getrandbits(32) & 0xffff00ff, rnd.getrandbits(32), d2, rnd.getrandbits(32),
                rows, d5, rnd.getrandbits(32), rnd.getrandbits(32),
                TEX + rnd.randrange(0x8000) * 2, rnd.getrandbits(32), rnd.getrandbits(32),
                rnd.getrandbits(32), PENS, rnd.getrandbits(32), DEST + 8 * DS_STRIDE]
        sr = rnd.getrandbits(5)
        junk = rnd.randbytes(span)
        out = []
        for patched in (False, True):
            if patched:
                cpu.write(start, bytes.fromhex('4eb9') + struct.pack('>I', CODE_NEW + 4 * pack)
                          + struct.pack('>HH', 0x6000, stop - start - 8))   # the PL_S
            else:
                cpu.write(start, orig[start])
            cpu.flush()
            cpu.write(DEST, junk)
            for i, v in enumerate(regs):
                cpu.reg(9 + i if i < 8 else 1 + i - 8, v)
            cpu.reg(8, STACK)
            cpu.reg(17, 0x2700 | sr)
            err = uc.uc_emu_start(cpu.h, start, stop, 0, 5000000)
            r = [cpu.reg(9 + i) for i in range(8)] + [cpu.reg(1 + i) for i in range(8)]
            out.append((err, r, cpu.reg(17) & 0x1f, cpu.read(DEST, span)))
        if out[0] != out[1]:
            bad += 1
            if bad <= 5:
                print(f'column {t}: pack {pack}, d4 = {rows}')
                (e0, r0, c0, m0), (e1, r1, c1, m1) = out
                if e0 or e1:
                    print('   error', e0, e1)
                for i in range(16):
                    if r0[i] != r1[i]:
                        print(f"   {'da'[i // 8]}{i % 8} ${r0[i]:08x} ${r1[i]:08x}")
                if c0 != c1:
                    print(f'   ccr ${c0:02x} ${c1:02x}')
                if m0 != m1:
                    i = next(i for i in range(span) if m0[i] != m1[i])
                    print(f'   lines differ from byte {i - 8 * DS_STRIDE}')
    print(f'{n * 3} columns ({n} of each packing): {bad} differ')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
