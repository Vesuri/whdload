#!/usr/bin/env python3
"""Replay one frame of the 3D view twice in Unicorn, with the slave's Enhanced framerate
drawing patches and with the original code, and compare Chip RAM afterwards.

    python3 tools/framecheck.py [--fastcode] SNAP [SNAP ...]

SNAP is a prefix: SNAP-chip.bin (Chip RAM 0-$80000), SNAP-regs.txt (gdb's `info registers`)
and SNAP-hi.bin with SNAP-hi.txt (memory from the hex address in the .txt: the
slave and its expansion memory), all taken at a breakpoint on the frame routine's entry
($3b646, SPS 2466) in a run of the slave with CUSTOM1=1 and Fast memory, so that the
routine's patches jump into the slave. The original run puts the original instructions back
at the patched places (ORIGINAL below). Both runs stop at the swap ($3b720); custom chips read
as idle and no interrupt is taken (as tools/census.py).

The ball drawing's variables ($1507c-$150a3) live in the expansion memory with the patches,
so the original run starts with that copy in Chip RAM and the patched run's copy stands in for
its Chip bytes in the comparison.

With --fastcode the patched run also puts the 3D view's code in Fast RAM as the slave's
enh_CodeFast does (src/fastcode.i: the blocks copied to FC_BASE, their operands relocated, the
frame routine's entry jumping to the copy; the calls through the ball structures' pointers
translated to the copy by a hook where the stub would), and stops at the copy's swap. Take
those snapshots with a slave assembled with -DENH_NOFASTCODE: once the game runs from the copy,
Chip RAM's blocks go stale (the game rewrites operands in its code and keeps variables there),
so they cannot seed the original run.

Prints, per snapshot, the bytes of Chip RAM that differ (beyond the scratch words that hold
a buffer address, SCRATCH), the Fast buffer's bytes read before the frame wrote them, and the
Chip accesses of both runs. Exit status 1 if any snapshot differs.
"""
import ctypes as C
import struct
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import census as cs  # noqa: E402

L = cs.lib
L.uc_mem_read.argtypes = [cs.P, C.c_uint64, C.c_char_p, C.c_size_t]

# The patched places and their original bytes (src/enhanced.i, _enh_fast_pl_v2).
ORIGINAL = {
    0x3b646: bytes.fromhex('427862ea4eb8647a'),   # clr.w $62ea, jsr $647a.w
    0x3b69c: bytes.fromhex('4eb90003b802'),       # jsr $3b802
    0x3b6b8: bytes.fromhex('4eb90003b802'),
    0x3b6e8: bytes.fromhex('4eb900009c4e'),       # jsr $9c4e
    0x150e0: bytes.fromhex('41f900056b10'),       # lea $56b10,a0
    0x150ee: bytes.fromhex('41f9000570a0'),       # lea $570a0,a0
    0x0f60a: bytes.fromhex('4eb900015956'),       # jsr $15956
    0x185c2: bytes.fromhex('4eb900015956'),
    0x173a8: bytes.fromhex('4eb9000159be'),       # jsr $159be
    0x27772: bytes.fromhex('4ef9000159be'),       # jmp $159be
}
# The operands of the lea's of the fillers' tables, which the slave points to its copies.
for _a, _t in ((0x14226, 0x164e2), (0x1425e, 0x164e2), (0x1455c, 0x16762), (0x14562, 0x160e2),
               (0x14b52, 0x164e2), (0x150dc, 0x164e2), (0x15904, 0x16762), (0x1590a, 0x160e2),
               (0x1870e, 0x164e2), (0x3db36, 0x16762), (0x3db3c, 0x160e2), (0x3db42, 0x164e2)):
    ORIGINAL[_a] = _t.to_bytes(4, 'big')
# The ball drawing's variables, which the slave moves to the expansion memory by pointing every
# instruction's operand to its copy: compared there (the copy found from the operand at BVAR_AT).
BVAR, BVAR_END, BVAR_AT = 0x1507c, 0x150a4, 0x3cc1e     # BVAR_AT: move.w $15080,d0
for _a, _v in (
    (0x150c8, 0x150a2), (0x150d6, 0x1509c), (0x15102, 0x150a2), (0x1510e, 0x150a2),
    (0x15116, 0x1507e), (0x1511c, 0x1509c), (0x15144, 0x15090), (0x1514c, 0x15080),
    (0x15162, 0x15082), (0x1516e, 0x15084), (0x15174, 0x15086), (0x15188, 0x15090),
    (0x151a8, 0x15094), (0x151b8, 0x15092), (0x151c0, 0x1509b), (0x151c8, 0x15098),
    (0x151da, 0x15082), (0x151ea, 0x15088), (0x151f2, 0x15080), (0x15224, 0x1509e),
    (0x15232, 0x15086), (0x1523a, 0x1508c), (0x15240, 0x1507e), (0x152de, 0x1509e),
    (0x152e4, 0x15098), (0x152ea, 0x15084), (0x152f4, 0x15092), (0x152fa, 0x15094),
    (0x1530a, 0x15088), (0x15310, 0x1508c), (0x15316, 0x15084), (0x1531c, 0x15086),
    (0x15326, 0x1507e), (0x15332, 0x15094), (0x15338, 0x15092), (0x1533e, 0x15084),
    (0x1534c, 0x1507e), (0x15362, 0x15080), (0x1536a, 0x1509a), (0x153a0, 0x15084),
    (0x153a8, 0x15098), (0x153ba, 0x1507e), (0x3cc1e, 0x15080), (0x3cd72, 0x15080),
    (0x3cec6, 0x15080), (0x3d01a, 0x15080), (0x3d16e, 0x15080), (0x3d2c2, 0x15080),
    (0x3d416, 0x15080), (0x3d56a, 0x15080), (0x3d6be, 0x15080), (0x3d808, 0x15080),
    (0x3d922, 0x15080), (0x3d9da, 0x15080), (0x3da76, 0x15080),
):
    ORIGINAL[_a] = _v.to_bytes(4, 'big')
# Scratch that holds an address into the back buffer: a polygon's last line ($14218). The
# free stack below the frame routine's entry sp (from $2f0, below the game's deepest use) is
# not compared either: interrupts write there at any moment, and so does the slave.
SCRATCH = set(range(0x14218, 0x1421c))
FREE_STACK = 0x2f0
STOP = 0x3b720
FC_BASE = 0x50000000                  # where --fastcode puts the copy


def fastcode():
    """src/fastcode.i: the blocks (start, end, offset), the operands, the calls, and copy()."""
    import re
    text = (Path(__file__).resolve().parents[1] / 'src/fastcode.i').read_text()
    def section(name):
        body = text.split(name + '\n', 1)[1].split('\tdc.l\t0\n', 1)[0]
        return [int(v, 16) for v in re.findall(r'\$([0-9a-f]+)', body)]
    b = section('fc_blocks')
    blocks = [tuple(b[k:k + 3]) for k in range(0, len(b), 3)]
    c = section('fc_calls')
    p = section('fc_patches')
    size = int(re.search(r'FC_SIZE\t+= \$([0-9a-f]+)', text).group(1), 16)
    stubs = bytes.fromhex(''.join(re.findall(r'\$([0-9a-f]{4})', text.split('fc_stubs\n', 1)[1])))
    def copy(a):
        return next((FC_BASE + o + a - x for x, y, o in blocks if x <= a < y), None)
    return blocks, section('fc_ops'), list(zip(c[::2], c[1::2])), size, copy, list(zip(p[::2], p[1::2])), stubs


def load(snap):
    chip = Path(f'{snap}-chip.bin').read_bytes()
    hi_base = int(Path(f'{snap}-hi.txt').read_text().split()[0], 16)
    hi = Path(f'{snap}-hi.bin').read_bytes()
    regs = {}
    for line in open(f'{snap}-regs.txt'):
        w = line.split()
        if len(w) >= 2 and w[0] in cs.REG and w[1].startswith('0x'):
            regs[w[0]] = int(w[1], 16)
    return chip, hi_base, hi, regs


def run(chip, hi_base, hi, regs, original, fast_code=False):
    uc = cs.P()
    cs.ok(L.uc_open(7, 1 << 30, C.byref(uc)))
    cs.ok(L.uc_ctl(uc, 7 | 1 << 26 | 1 << 30, C.c_int(4)))          # 68040
    cs.ok(L.uc_mem_map(uc, 0, 0x1000000, 7))
    cs.ok(L.uc_mem_map(uc, hi_base, len(hi), 7))
    bvar = struct.unpack('>I', chip[BVAR_AT:BVAR_AT + 4])[0] - (0x15080 - BVAR)
    if original:
        chip = bytearray(chip)
        for a, b in ORIGINAL.items():
            chip[a:a + len(b)] = b
        chip[BVAR:BVAR_END] = hi[bvar - hi_base:bvar - hi_base + BVAR_END - BVAR]
        chip = bytes(chip)
    cs.ok(L.uc_mem_write(uc, 0, chip, len(chip)))
    cs.ok(L.uc_mem_write(uc, hi_base, hi, len(hi)))
    stop, entry, keep = STOP, 0x3b64c, []
    if fast_code:
        blocks, ops, calls, size, copy, patches, stubs = fastcode()
        cs.ok(L.uc_mem_map(uc, FC_BASE, (size + len(stubs) + 0xfff) & ~0xfff, 7))
        for x, y, o in blocks:
            cs.ok(L.uc_mem_write(uc, copy(x), chip[x:y], y - x))
        for a in ops:
            v = copy(struct.unpack('>I', chip[a:a + 4])[0])
            cs.ok(L.uc_mem_write(uc, copy(a), struct.pack('>I', v), 4))
        cs.ok(L.uc_mem_write(uc, FC_BASE + size, stubs, len(stubs)))
        for a, o in patches:          # jsr stub; nop; nop
            seq = b'\x4e\xb9' + struct.pack('>I', FC_BASE + size + o) + b'\x4e\x71\x4e\x71'
            cs.ok(L.uc_mem_write(uc, copy(a), seq, len(seq)))
        jmp = b'\x4e\xf9' + struct.pack('>I', copy(0x3b646))
        cs.ok(L.uc_mem_write(uc, 0x3b646, jmp, 6))
        stop, entry = copy(STOP), copy(0x3b64c)

        def call(u, addr, size, user):        # at the copy's jsr (a2): to the copy
            a2 = C.c_uint32()
            L.uc_reg_read(u, cs.REG['a2'], C.byref(a2))
            t = copy(a2.value)
            if t is not None:
                L.uc_reg_write(u, cs.REG['a2'], C.byref(C.c_uint32(t)))
        hcall = cs.CODECB(call)
        keep.append(hcall)
        for a, d in calls:
            hh = C.c_size_t()
            cs.ok(L.uc_hook_add(uc, C.byref(hh), cs.HOOK_CODE, C.cast(hcall, cs.P), None,
                                copy(a + 4), copy(a + 4)))
    for n, r in sorted(cs.REG.items(), key=lambda kv: kv[0] != 'sr'):
        if n in regs and n != 'pc':
            cs.ok(L.uc_reg_write(uc, r, C.byref(C.c_uint32(regs[n]))))
    fast = {'lo': None}
    written, stale, acc = set(), set(), Counter()

    def code(u, addr, size, user):
        if addr == stop:
            L.uc_emu_stop(u)

    def mem(u, kind, addr, size, value, user):
        if addr < 0x200000 or 0xdff000 <= addr < 0xe00000:
            acc['w' if kind == cs.WRITE else 'r'] += 1
        elif fast['lo'] is not None and fast['lo'] <= addr < fast['lo'] + 32000:
            for b in range(addr, addr + size):
                if kind == cs.WRITE:
                    written.add(b)
                elif b not in written:
                    stale.add(b)

    if not original:
        # the Fast buffer: where the slave's frame entry points the back buffer
        def entry_done(u, addr, size, user):
            if fast['lo'] is None:
                b = C.create_string_buffer(4)
                L.uc_mem_read(u, 0x5f12, b, 4)
                v = struct.unpack('>I', b.raw)[0]
                if v >= 0x200000:
                    fast['lo'] = v
        ent = cs.CODECB(entry_done)
        h0 = C.c_size_t()
        cs.ok(L.uc_hook_add(uc, C.byref(h0), cs.HOOK_CODE, C.cast(ent, cs.P), None, entry, entry))
    hc, hm = cs.CODECB(code), cs.MEMCB(mem)
    h = C.c_size_t()
    cs.ok(L.uc_hook_add(uc, C.byref(h), cs.HOOK_CODE, C.cast(hc, cs.P), None, 1, 0))
    cs.ok(L.uc_hook_add(uc, C.byref(h), cs.HOOK_READ | cs.HOOK_WRITE, C.cast(hm, cs.P), None, 1, 0))
    err = L.uc_emu_start(uc, regs['pc'], 0, 0, 50_000_000)
    pc = C.c_uint32()
    L.uc_reg_read(uc, 18, C.byref(pc))
    out = C.create_string_buffer(0x80000)
    L.uc_mem_read(uc, 0, out, 0x80000)
    moved = C.create_string_buffer(BVAR_END - BVAR)
    L.uc_mem_read(uc, bvar, moved, BVAR_END - BVAR)
    if fast_code:       # the variables the copy keeps (its reads are PC-relative): compared
        from fastcode import VARS
        out = bytearray(out.raw)
        for v in VARS:
            m = C.create_string_buffer(4)
            L.uc_mem_read(uc, copy(v), m, 4)
            out[v:v + 4] = m.raw
        out = bytes(out)
    else:
        out = out.raw
    return out, pc.value, err, stale, acc, fast['lo'], moved.raw, stop


def check(snap, fast_code=False):
    chip, hi_base, hi, regs = load(snap)
    if regs.get('pc') != 0x3b646:
        print(f'{snap}: not at the frame routine (pc {regs.get("pc", 0):#x})')
        return False
    if chip[0x3b646:0x3b648] == b'\x4e\xf9':
        print(f'{snap}: taken with the code in Fast RAM (use an -DENH_NOFASTCODE slave)')
        return False
    a, pca, erra, _, acca, _, _, _ = run(chip, hi_base, hi, regs, True)
    b, pcb, errb, stale, accb, fast, moved, stopb = run(chip, hi_base, hi, regs, False, fast_code)
    patched = {x for p, o in ORIGINAL.items() for x in range(p, p + len(o))}
    free = set(range(FREE_STACK, regs['sp']))
    b = b[:BVAR] + moved + b[BVAR_END:]
    diff = [i for i in range(0x80000) if a[i] != b[i] and i not in SCRATCH | patched | free]
    view = struct.unpack('>hh', chip[0x140cc:0x140d0])
    print(f'{snap}: view {view[0]}-{view[1]} narrow {struct.unpack(">h", chip[0x5aa4:0x5aa6])[0]}, '
          f'stops {pca:#x}/{pcb:#x} (errors {erra}/{errb}), fast buffer {fast and hex(fast)}; '
          f'Chip accesses original {sum(acca.values())}, patched {sum(accb.values())}; '
          f'{len(diff)} bytes differ, {len(stale)} Fast bytes read unwritten')
    if diff:
        print('  first', ' '.join(f'{x:#x}' for x in diff[:12]), 'last', hex(diff[-1]))
    return not diff and not stale and pca == STOP and pcb == stopb and fast


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if a != '--fastcode']
    if not args:
        sys.exit(__doc__)
    sys.exit(0 if all([check(s, '--fastcode' in sys.argv) for s in args]) else 1)
