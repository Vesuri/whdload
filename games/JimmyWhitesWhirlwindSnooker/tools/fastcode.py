#!/usr/bin/env python3
"""Plan the 3D view's code in Fast RAM: replay frames, analyse the copied blocks, write
src/fastcode.i (the blocks and the absolute long operands the slave relocates in the copy).

    python3 tools/fastcode.py SNAP [SNAP ...]

SNAP as tools/framecheck.py's (a run with CUSTOM1=1 and Fast memory, at the frame routine's
entry): the first one's Chip RAM is the patched image analysed. The replays (Unicorn, the frame
routine to the swap) give the instructions the frame runs; a recursive descent from them inside
BLOCKS finds the rest of the copied code. In the copy the slave points at the copies:

- every absolute long operand (and long immediate) whose value is an instruction start in
  the blocks: calls, jumps, code addresses pushed;
- the entries of TABLES, code addresses the game pushes and returns through;
- the absolute long operands that address VARS: variables in the blocks that the copied code
  reads PC-relative (so it reads the copy's), whose every writer is in the blocks.

Everything else in the blocks that is data stays where it is: the copied code reaches it by
absolute addresses, which are not changed. The tool fails on what a copy would break: a
PC-relative branch out of the blocks, a PC-relative read of data a frame writes (other than
VARS), an absolute operand it cannot place, or a writer of VARS outside the blocks.
"""
import ctypes as C
import struct
import sys
from pathlib import Path

import capstone as cp
from capstone import m68k as M

sys.path.insert(0, str(Path(__file__).resolve().parent))
import census as cs  # noqa: E402
import framecheck as fc  # noqa: E402

L = cs.lib
ROOT = Path(__file__).resolve().parents[1]
IMAGE, IMAGE_END = 0x5ed0, 0x56000
ENTRY = 0x3b646                       # the frame routine: the slave jumps to its copy
# The frame routine's call tree, in whole blocks so that the tables after the code come along.
BLOCKS = [(0x8e00, 0x9f00), (0xb000, 0xba00), (0x13200, 0x15a00), (0x1a700, 0x1cda0),
          (0x3b646, 0x3c100), (0x3cc00, 0x3ff00)]
# Tables of code addresses in the blocks: start, entries, and the address the code names them by
# with an absolute long (None: read PC-relative, so the copy reads its own). Their entries are
# relocated in the copy, and so are the copy's operands that name them.
TABLES = [(0x3dc8e, 18, None), (0x3dcd6, 18, None), (0x3dda2, 18, None),   # move.l tab(pc,d1.w),-(a7); rts
          (0x138ba, 48, 0x138fa),       # lea $138fa,a4; movea.l -$40/0/$40(a4,dn.w),a5; jmp (a5)
          (0x145a4, 20, 0x145a4)]       # lea $145a4,a1; movea.l (a1,d0.w),a1; jmp (a1)
VARS = (0x143fc, 0x14494)                                 # adda.l var(pc),a3; set by move.l
NAMED = VARS + tuple(n for t, k, n in TABLES if n)        # data whose naming operands move to the copy
# Calls through routine pointers in the game's ball structures (Chip RAM data, set by the
# game): movea.l d(a2),a2; jsr (a2). The slave replaces each in the copy with a jsr to a stub
# that loads the pointer, and calls the copy when it points into the blocks.
CALLS = [(0x1532a, 0x20), (0x15350, 0x24)]
# PC-indexed reads whose tables are long: the table's bytes must be in the copy too.
INDEXED = {0x1ad94: 0x2000}           # move.w $1ad9a(pc,d0.w),d0 with d0 = (d7 & $fff) * 2: a sine table
UNCOND = {'bra', 'jmp', 'rts', 'rte', 'rtr', 'illegal'}


def replay(snap, seen, writes):
    chip, hi_base, hi, regs = fc.load(snap)
    uc = cs.P()
    cs.ok(L.uc_open(7, 1 << 30, C.byref(uc)))
    cs.ok(L.uc_ctl(uc, 7 | 1 << 26 | 1 << 30, C.c_int(4)))
    cs.ok(L.uc_mem_map(uc, 0, 0x1000000, 7))
    cs.ok(L.uc_mem_map(uc, hi_base, len(hi), 7))
    cs.ok(L.uc_mem_write(uc, 0, chip, len(chip)))
    cs.ok(L.uc_mem_write(uc, hi_base, hi, len(hi)))
    for n, r in sorted(cs.REG.items(), key=lambda kv: kv[0] != 'sr'):
        if n in regs and n != 'pc':
            cs.ok(L.uc_reg_write(uc, r, C.byref(C.c_uint32(regs[n]))))

    def code(u, a, size, user):
        if a == fc.STOP:
            L.uc_emu_stop(u)
        elif a < 0x80000:
            seen.add(a)

    def mem(u, kind, a, size, v, user):
        if IMAGE <= a < IMAGE_END:
            writes.update(range(a, a + size))
    hc, hm = cs.CODECB(code), cs.MEMCB(mem)
    h = C.c_size_t()
    cs.ok(L.uc_hook_add(uc, C.byref(h), cs.HOOK_CODE, C.cast(hc, cs.P), None, 1, 0))
    cs.ok(L.uc_hook_add(uc, C.byref(h), cs.HOOK_WRITE, C.cast(hm, cs.P), None, 1, 0))
    err = L.uc_emu_start(uc, regs['pc'], 0, 0, 50_000_000)
    if err:
        sys.exit(f'{snap}: replay error {err}')
    return chip


def inblocks(a):
    return any(x <= a < y for x, y in BLOCKS)


def main(snaps):
    seen, writes = set(), set()
    chip = None
    for s in snaps:
        c = replay(s, seen, writes)
        chip = chip or c
    md = cp.Cs(cp.CS_ARCH_M68K, cp.CS_MODE_M68K_040)
    md.detail = True
    problems = []
    tabent = [(t + 4 * k, struct.unpack('>I', chip[t + 4 * k:t + 4 * k + 4])[0])
              for t, n, _ in TABLES for k in range(n)]
    for a, d in CALLS:
        if chip[a:a + 6] != bytes.fromhex('246a') + d.to_bytes(2, 'big') + bytes.fromhex('4e92'):
            problems.append(f'{a:x}: not movea.l ${d:x}(a2),a2; jsr (a2)')
    for a, v in tabent:
        if not inblocks(v):
            problems.append(f'table entry {a:x} -> {v:x} outside the blocks')
    code, todo = {}, [a for a in seen if inblocks(a)] + [v for a, v in tabent]
    while todo:
        a = todo.pop()
        while inblocks(a) and a not in code:
            i = next(md.disasm(chip[a:a + 16], a), None)
            if i is None or i.id == 0 or i.mnemonic.startswith('dc'):
                if a in seen:
                    problems.append(f'{a:x}: executed but not decodable')
                break                     # fell through into data
            code[a] = i
            for o in i.operands:
                t = None
                if o.address_mode == M.M68K_AM_BRANCH_DISPLACEMENT:
                    t = (a + 2 + o.br_disp.disp) & 0xffffffff
                elif o.address_mode == M.M68K_AM_PCI_DISP and i.mnemonic in ('jmp', 'jsr'):
                    t = (a + 2 + o.mem.disp) & 0xffffffff
                elif o.address_mode == M.M68K_AM_ABSOLUTE_DATA_LONG and i.mnemonic in ('jmp', 'jsr'):
                    t = o.imm if inblocks(o.imm) else None
                    if t is None:
                        continue
                if t is None:
                    continue
                if inblocks(t):
                    todo.append(t)
                else:
                    problems.append(f'{a:x}: {i.mnemonic} {i.op_str}: PC-relative out of the blocks')
            if i.mnemonic in UNCOND:
                break
            a += i.size
    ops = []
    for a, i in sorted(code.items()):
        for o in i.operands:
            if o.address_mode in (M.M68K_AM_ABSOLUTE_DATA_LONG, M.M68K_AM_IMMEDIATE):
                v = o.imm & 0xffffffff
                if not inblocks(v) or (o.address_mode == M.M68K_AM_IMMEDIATE and i.size < 6):
                    continue
                if v not in code and v not in NAMED:
                    continue              # data in the blocks: stays where it is
                raw, vb = bytes(i.bytes), struct.pack('>I', v)
                at = [k for k in range(2, len(raw) - 3) if raw[k:k + 4] == vb]
                if len(at) != 1:
                    problems.append(f'{a:x}: {i.mnemonic} {i.op_str}: operand at {at}')
                    continue
                ops.append(a + at[0])
            elif o.address_mode in (M.M68K_AM_PCI_DISP, M.M68K_AM_PCI_INDEX_8_BIT_DISP,
                                    M.M68K_AM_PCI_INDEX_BASE_DISP) and i.mnemonic not in ('jmp', 'jsr'):
                t = (a + 2 + o.mem.disp) & 0xffffffff
                if not inblocks(t) or (a in INDEXED and not inblocks(t + INDEXED[a] - 1)):
                    problems.append(f'{a:x}: {i.mnemonic} {i.op_str}: PC-relative out of the blocks')
                elif t not in VARS and o.address_mode == M.M68K_AM_PCI_DISP and t in writes:
                    problems.append(f'{a:x}: {i.mnemonic} {i.op_str}: reads data a frame writes')
    # every absolute long naming a NAMED address anywhere in the image must be one we relocate
    for v in NAMED:
        vb = struct.pack('>I', v)
        for k in range(IMAGE, IMAGE_END - 3):
            if chip[k:k + 4] == vb and k not in ops:
                problems.append(f'{v:x} named at {k:x}, not relocated')
    ops += [a for a, v in tabent]
    if problems:
        sys.exit('\n'.join(problems))
    offs, size = [], 0
    for x, y in BLOCKS:
        offs.append(size)
        size += (y - x + 15) & ~15
    out = ROOT / 'src/fastcode.i'
    with open(out, 'w') as f:
        f.write('; The 3D view\'s code in Fast RAM (src/enhanced.i, enh_CodeFast): generated by\n'
                f'; tools/fastcode.py from {len(snaps)} frames ({len(seen)} instructions run, '
                f'{len(code)} found in the blocks).\n\n')
        f.write(f'FC_ENTRY\t= ${ENTRY:x}\nFC_SIZE\t\t= ${size:x}\n\n')
        f.write('; The blocks: start, end, offset in the copy.\nfc_blocks\n')
        for (x, y), o in zip(BLOCKS, offs):
            f.write(f'\tdc.l\t${x:x},${y:x},${o:x}\n')
        f.write('\tdc.l\t0\n\n; The absolute long operands in the blocks that name copied code or VARS\n'
                f'; ({len(ops) - len(tabent)}) and the jump tables\' entries ({len(tabent)}).\nfc_ops\n')
        ops = sorted(set(ops))
        for k in range(0, len(ops), 6):
            f.write('\tdc.l\t' + ','.join(f'${a:x}' for a in ops[k:k + 6]) + '\n')
        f.write('\tdc.l\t0\n\n; The calls through ball structures\' pointers: address, displacement.\nfc_calls\n')
        for a, d in CALLS:
            f.write(f'\tdc.l\t${a:x},${d:x}\n')
        f.write('\tdc.l\t0\n')
    print(f'{out.relative_to(ROOT)}: {len(BLOCKS)} blocks, {size} bytes, {len(ops)} operands; '
          f'{len(seen)} instructions run, {len(code)} in the blocks')


if __name__ == '__main__':
    main(sys.argv[1:])
