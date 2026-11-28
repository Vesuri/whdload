#!/usr/bin/env python3
"""Differential check of the slave's object search (_t_objsort) against the game's ObjDraw.

    python3 tools/objcheck.py [N]

Runs the game's ObjDraw from $211e0 (tmp/exe/abd.flat) with DrawtheObject ($213cc) a stub
that logs the object drawn, as it is and with the slave's PL_P at $2120a to _t_objsort
(assembled from src/hires.s), in Unicorn's 68030. N random frames (default 3000): 0-300
objects (zones -1 to 40, sometimes all in a few zones so that a list fills; now and then a
zone past the lists' range), random depths with ties and some at or below 0, then 1-40
zone draws with random zone and DOUPPER under the frame's fromPt. Compares the objects
drawn, in order, and every register after each draw. Exit status 1 on a difference.
"""
import ctypes
import os
import random
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gourcheck import load_unicorn  # noqa: E402
from wallcheck import Cpu  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OBJDRAW, PATCH, DRAWOBJ = 0x211e0, 0x2120a, 0x213cc
OBJDATA_PTR, OBJROT, CURRZONE, DOUPPER, CLIPS = 0x624e6, 0x63e36, 0x2116a, 0x6ce2, 0x19ae8
OBJECTS, LOG, LOGP, FROMPT, AREA = 0x100000, 0x200000, 0x2ffff0, 0x2ffff8, 0x300000
STACK, CODE_NEW, SENTINEL = 0x5f0000, 0x600000, 0x7f0000
OB_ZONES, OB_MAX = 1024, 2048


def vasm(text):
    tmp = Path(tempfile.mkdtemp(dir=ROOT / 'tmp'))
    s, o = tmp / 'obj.s', tmp / 'obj.bin'
    s.write_text(text, encoding='latin-1')
    try:
        subprocess.run([os.environ.get('VASM', 'vasmm68k_mot'), '-m68030', '-no-opt', '-Fbin',
                        '-quiet', '-o', str(o), str(s)], check=True)
        return o.read_bytes()
    finally:
        for p in tmp.iterdir():
            p.unlink()
        tmp.rmdir()


def assemble():
    src = (ROOT / 'src/hires.s').read_text(encoding='latin-1')
    body = src[src.index('_t_objsort\n'):src.index('_ob_key\tdc.l')]
    return vasm(f"""\tORG\t${CODE_NEW:x}
\tbra.w\t_t_objsort
OB_ZONES\t= {OB_ZONES}
OB_MAX\t= {OB_MAX}
PA_OFF\t= 0
DA_OBHEAD\t= 0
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
_expmem\tdc.l\t${AREA:x}
_ds_hunk0\tdc.l\t0
_ds_frompt\tdc.l\t${FROMPT:x}
_gofs
G_CURRZONE\t= *-_gofs
\tdc.l\t${CURRZONE:x}
G_DOUPPER\t= *-_gofs
\tdc.l\t${DOUPPER:x}
G_OBJWALK\t= *-_gofs
\tdc.l\t$21218
G_OBJSORTED\t= *-_gofs
\tdc.l\t$21272
{body}
_ob_key\tdc.l\t0
_ob_ok\tdc.b\t0
\teven
""")


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 3000
    game = bytearray((ROOT / 'tmp/exe/abd.flat').read_bytes())
    if game[PATCH:PATCH + 4] != bytes.fromhex('3e3c004f'):
        sys.exit('tmp/exe/abd.flat: not the $c4dc version at $2120a (tools/exe.py)')
    stub = vasm(f"""\tORG\t${DRAWOBJ:x}
\tmove.l\ta0,-(sp)
\tmovea.l\t${LOGP:x},a0
\tmove.w\td0,(a0)+
\tmove.l\ta0,${LOGP:x}
\tmovea.l\t(sp)+,a0
\trts
""")
    game[DRAWOBJ:DRAWOBJ + len(stub)] = stub
    orig = bytes(game[PATCH:PATCH + 6])
    jmp = bytes.fromhex('4ef9') + struct.pack('>I', CODE_NEW)
    uc = load_unicorn()
    cpu = Cpu(uc, game, assemble())
    cpu.run(CODE_NEW + 0x100000, [0] * 15)    # the first start takes the reset vectors at 0
    cpu.write(CLIPS, struct.pack('>hh', 0, 96))
    cpu.write(OBJDATA_PTR, struct.pack('>I', OBJECTS))
    rnd = random.Random(1)
    bad = draws = drawn = fallbacks = 0
    for frame in range(n):
        count = rnd.randrange(301)
        crowd = rnd.random() < .1               # few zones: lists fill
        zones = 3 if crowd else 41
        objs = bytearray()
        for i in range(count):
            e = bytearray(rnd.randbytes(64))
            pt = rnd.randrange(512 if frame % 3 else 12)   # every third frame: many ties
            z = rnd.randrange(zones) - (0 if crowd else 1)
            if rnd.random() < .002:
                z = rnd.choice([OB_ZONES, 30000])
                fallbacks += 1
            struct.pack_into('>H', e, 0, pt)
            struct.pack_into('>h', e, 26, z)
            e[63] = rnd.choice([0, 0xff])
            objs += e
        objs += struct.pack('>h', -1) + bytes(62)
        cpu.write(OBJECTS, objs)
        depths = b''.join(struct.pack('>hhhh', 0, rnd.choice([rnd.randrange(-50, 400),
                                                               rnd.randrange(-32767, 32768)]), 0, 0)
                          for _ in range(512))
        cpu.write(OBJROT, depths)
        cpu.write(FROMPT, struct.pack('>I', 0x10000 + (frame & 1) * 0x20000 + (frame % 7) * 4))
        for call in range(rnd.randrange(1, 41)):
            zone = rnd.randrange(zones) if rnd.random() < .95 else rnd.choice([-1, OB_ZONES, 2000])
            cpu.write(CURRZONE, struct.pack('>h', zone))
            cpu.write(DOUPPER, bytes([rnd.choice([0, 0xff])]))
            regs = [rnd.getrandbits(32) for _ in range(15)]
            regs[8] = 0x80000 + rnd.randrange(4) * 2      # a0: the caller's zone data
            cpu.write(regs[8], struct.pack('>H', rnd.randrange(3)))
            out = []
            for patched in (False, True):
                cpu.write(PATCH, jmp if patched else orig)
                cpu.flush()
                cpu.write(LOGP, struct.pack('>I', LOG))
                r = cpu.run(0x21198, regs)          # ObjDraw itself
                end = struct.unpack('>I', cpu.read(LOGP, 4))[0]
                out.append((r, cpu.read(LOG, end - LOG)))
            draws += 1
            drawn += len(out[0][1]) // 2
            if out[0] != out[1]:
                bad += 1
                if bad <= 5:
                    print(f'frame {frame} call {call}: zone {zone}, {count} objects')
                    for k, (r, log) in enumerate(out):
                        print('  ', 'game' if k == 0 else 'ours', r if r[0] == 'error' else '',
                              struct.unpack(f'>{len(log) // 2}h', log)[:20])
    print(f'{n} frames, {draws} zone draws, {drawn} objects drawn, {fallbacks} objects out of '
          f'the lists\' range: {bad} differ')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
