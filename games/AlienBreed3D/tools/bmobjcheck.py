#!/usr/bin/env python3
"""Differential check of the slave's loop over a bitmap object's columns (_t_bmobj) against
the game's.

    python3 tools/bmobjcheck.py [N]

Runs the game's BitMapObj column loop ($219d8 to objbehind $21a82, from tmp/exe/abd.flat
with the release build's pen-byte and stride patches) and the same with the slave's PL_P to
_t_bmobj (assembled from src/hires.s: the column loops _t_bm0-2 and _t_bmobj with its run
fills), in Unicorn's 68030, on N random objects (default 3000): 1-120 columns, 1-301 rows,
strips blank, of each packing or with a negative packing byte, the strips' step less and
more than a strip a column, the rows' step less and more than a texel a pixel, and now and
then an x table that is not consecutive. Compares the lines and the bytes around them
(objbehind's GETREGS restores every register, so the registers do not matter). Exit status
1 on a difference.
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
START, STOP = 0x219d8, 0x21a82
TOPPT, MIDOBJ, WADPTR = 0x21a90, 0x21a9a, 0x21aa4
WAD, STRIPS, XTAB, PENS, DEST, STACK, CODE_NEW = (0x200000, 0x2c0000, 0x2d0000, 0x2e0000,
                                                  0x300000, 0x5f0000, 0x600000)
MAXROWS, MAXCOLS = 301, 120


def game_patches():
    out = []
    for path in ('src/AlienBreed3D.s', 'src/stride.s'):
        for m in re.finditer(r'^\tPL_([LW])\t\$([0-9a-f]+),([^\s;]+)',
                             (ROOT / path).read_text(encoding='latin-1'), re.M):
            o = int(m.group(2), 16)
            if START <= o < STOP:
                v = m.group(3).replace('$', '0x').replace('DS_STRIDE', str(DS_STRIDE))
                out.append((o, m.group(1), eval(v)))
    return out


def assemble():
    src = (ROOT / 'src/hires.s').read_text(encoding='latin-1')
    loops = src[src.index('; by (pixels - 1) % 8'):src.index('_t_wdraw\n\tblt.w')]
    obj = src[src.index('; PL_P at $219d8'):src.index('_t_bmwend')]
    return vasm(f"""\tORG\t${CODE_NEW:x}
\tbra.w\t_t_bmobj
DS_STRIDE\t= {DS_STRIDE}
HUNK\tMACRO
\tmovea.l\t_ds_hunk0(pc),\\2
\tadda.l\t_gofs+\\1(pc),\\2
\tENDM
JMPG\tMACRO
\tsubq.l\t#4,sp
\tmove.l\ta0,-(sp)
\tmovea.l\t_ds_hunk0(pc),a0
\tadda.l\t_gofs+\\1(pc),a0
\tmove.l\ta0,4(sp)
\tmovea.l\t(sp)+,a0
\trts
\tENDM
_ds_hunk0\tdc.l\t0
_gofs
G_TOPPT\t= *-_gofs
\tdc.l\t${TOPPT:x}
G_MIDOBJ\t= *-_gofs
\tdc.l\t${MIDOBJ:x}
G_WADPTR\t= *-_gofs
\tdc.l\t${WADPTR:x}
G_OBJBEHIND\t= *-_gofs
\tdc.l\t${STOP:x}
{loops}
{obj}""")


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 3000
    game = bytearray((ROOT / 'tmp/exe/abd.flat').read_bytes())
    if game[START:START + 4] != bytes.fromhex('48472a7a'):
        sys.exit('tmp/exe/abd.flat: not the $c4dc version at $219d8 (tools/exe.py)')
    for o, size, v in game_patches():
        game[o:o + (4 if size == 'L' else 2)] = struct.pack('>I' if size == 'L' else '>H', v)
    orig = bytes(game[START:START + 6])
    jmp = bytes.fromhex('4ef9') + struct.pack('>I', CODE_NEW)
    uc = load_unicorn()
    cpu = Cpu(uc, game, assemble())
    cpu.run(CODE_NEW + 0x100000, [0] * 15)    # the first start takes the reset vectors at 0
    rnd = random.Random(1)
    cpu.write(WAD, rnd.randbytes(0x40000))
    bad = wide = 0
    for t in range(n):
        cols = rnd.randrange(1, MAXCOLS + 1)
        rows = rnd.randrange(MAXROWS) if t >= 12 else t                # d4 = rows - 1
        hstep = int(2 ** rnd.uniform(10, 17.6))                       # 1/64 to 3 strips a column
        vstep = rnd.randrange(0x10, 0x10000) if t % 3 else rnd.randrange(0x2000, 0x40000)
        d2 = ((vstep & 0xffff) << 16) | (vstep >> 16)                  # [frac:int]
        d5 = (rnd.getrandbits(16) << 16) | rnd.randrange(0x3000)
        nstrips = (cols * hstep >> 16) + 2
        strips = b''.join(
            struct.pack('>I', 0 if rnd.random() < .1 else
                        (rnd.choice([0, 1, 2, 2, 0x81]) << 24) | (rnd.randrange(0x18000) & ~1))
            for _ in range(nstrips))
        cpu.write(STRIPS, strips)
        x0 = rnd.randrange(8)
        xs = list(range(x0, x0 + cols))
        if rnd.random() < .1:                                           # not consecutive
            xs = [x + (i // 5) for i, x in enumerate(xs)]
        cpu.write(XTAB, b''.join(struct.pack('>H', x) for x in xs))
        pens = rnd.randbytes(64)
        cpu.write(PENS, pens)
        cpu.write(TOPPT, struct.pack('>I', DEST + 4 * DS_STRIDE))
        cpu.write(MIDOBJ, struct.pack('>I', STRIPS))
        cpu.write(WADPTR, struct.pack('>I', WAD))
        span = (MAXROWS + 16) * DS_STRIDE
        junk = rnd.randbytes(span)
        regs = [rnd.getrandbits(32) & 0xffff00ff, rnd.getrandbits(32), d2, cols - 1, rows, d5, rnd.getrandbits(32), 0,
                rnd.getrandbits(32), XTAB, hstep, rnd.getrandbits(32), PENS, rnd.getrandbits(32),
                rnd.getrandbits(32)]
        wide += hstep < 0x10000 and vstep < 0x10000 and rows > 0
        out = []
        for patched in (False, True):
            cpu.write(START, jmp if patched else orig)
            cpu.flush()
            cpu.write(DEST, junk)
            for i, v in enumerate(regs):
                cpu.reg(9 + i if i < 8 else 1 + i - 8, v)
            cpu.reg(8, STACK)
            cpu.reg(17, 0x2700)
            err = uc.uc_emu_start(cpu.h, START, STOP, 0, 20000000)
            out.append((err, cpu.reg(8), cpu.read(DEST, span)))
        if out[0] != out[1]:
            bad += 1
            if bad <= 5:
                (e0, s0, m0), (e1, s1, m1) = out
                print(f'object {t}: {cols} columns, d4 = {rows}, strip step ${hstep:x}, '
                      f'row step ${vstep:x}')
                if e0 or e1:
                    print('   error', e0, e1)
                if s0 != s1:
                    print(f'   sp ${s0:08x} ${s1:08x}')
                if m0 != m1:
                    i = next(i for i in range(span) if m0[i] != m1[i])
                    print(f'   lines differ from byte {i - 4 * DS_STRIDE} '
                          f'(line {(i - 4 * DS_STRIDE) // DS_STRIDE}, x {(i - 4 * DS_STRIDE) % DS_STRIDE})')
    print(f'{n} objects ({wide} with runs filled): {bad} differ')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
