#!/usr/bin/env python3
"""Which instructions store into the code area? From kept route traces, and statically.

  KEEP_TRACE=1 ROUTE=walk python3 tools/route_profile.py tmp/prof/walk
  python3 tools/write_audit.py tmp/prof/walk [more trace directories...]
  python3 tools/write_audit.py --static
  python3 tools/write_audit.py --window [START END] tmp/prof/walk [more...]
  python3 tools/write_audit.py --irq tmp/prof/walk [more...]

Traced: reads the chunk-*.bin traces, decodes every executed game instruction with
capstone from the trace's chip snapshot and evaluates its destination from the recorded
registers (after Mercenary 3's write_audit.py). Every store into the code area
($42000..$5D8B8, addresses.CODE) is listed by writing instruction, with the bytes it
wrote to and how often. Only executed paths are covered.

Each traced run adds its executed instruction bytes to tmp/prof/executed.json. A store into
one of those bytes is self-modifying code (what a cached 68040/060 can miss); a store into
bytes no route executed is data kept inside the code area.

--static: every instruction in the code area of the game image (tmp/img/chip.bin) whose
destination is an absolute address in the code area, executed or not, listing those that
store into executed instruction bytes. Stores through an address register are only in the
traced list.

--window: every chip store the main program (SR interrupt mask 2 or less; the handlers run at 3 and up) makes
while a pass draws, from the first instruction at START to the next at END (default the
walking path's drawing, $59670..$5979C: what a presentation frame redraws), by range and
writer. P1's restore set (src/Damocles.s, _restore_ranges) comes from it. --irq: every
store by the interrupt handlers (mask 3 and up) over the whole trace, live state the
restore set must leave alone. SKIP=ADDR,... (hex) leaves out the stores made inside
those routines, the window's logic that a presentation does not run.
"""
import collections
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _amigaxdev  # noqa: F401
from amigaxdev import barto
from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000
from capstone.m68k_const import M68K_OP_MEM

import addresses as A

ROOT = Path(__file__).resolve().parents[1]
WRITERS = set('move movem movep clr neg negx not add addi addq addx sub subi subq subx and '
              'andi or ori eor eori bchg bclr bset tas asl asr lsl lsr rol ror roxl roxr '
              'abcd sbcd nbcd'.split())
READONLY = set('cmp cmpa cmpi cmpm tst btst muls mulu divs divu chk lea pea jmp jsr'.split())
LO, HI = A.CODE
# The union of executed instruction bytes over every traced audit, for --static.
EXECUTED = ROOT / 'tmp/prof/executed.json'


def owner(decoded, b):
    """The executed instruction holding byte b."""
    return max(pc for pc, ins in decoded.items() if pc <= b < pc + ins.size)


def decoder():
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    md.detail = True
    return md


def store(ins):
    """(width, destination operand) when ins stores to memory, else None."""
    op = ins.mnemonic.split('.')[0]
    ops = ins.operands
    if not ops or ops[-1].type != M68K_OP_MEM or op in READONLY:
        return None
    if op not in WRITERS and not (op.startswith('s') and op not in ('stop', 'swap', 'suba')):
        return None
    width = {'b': 1, 'w': 2, 'l': 4}.get(ins.mnemonic[-1], 1)    # bit ops on memory: bytes
    return width, ops[-1]


def ea(op, regs, width):
    mode = op.address_mode
    if mode in (3, 4, 5):
        return (regs[op.reg - 1] - (max(width, 2) if op.reg == 16 else width) * (mode == 5)) & 0xffffffff
    if mode == 6:
        return (regs[op.mem.base_reg - 1] + op.mem.disp) & 0xffffffff
    if mode in (7, 8):
        index = regs[op.mem.index_reg - 1]
        if not op.mem.index_size:
            index = (index & 0x7fff) - (index & 0x8000)
        return (regs[op.mem.base_reg - 1] + op.mem.disp + index * (op.mem.scale or 1)) & 0xffffffff
    if mode == 16:
        return ((op.imm & 0x7fff) - (op.imm & 0x8000)) & 0xffffffff
    if mode == 17:
        return op.imm & 0xffffffff
    raise ValueError(mode)


def traced(dirs):
    md = decoder()
    decoded, sites, counts, unsupported = {}, collections.defaultdict(set), collections.Counter(), collections.Counter()
    nfields = 0
    for d in dirs:
        chunks = sorted(p for p in Path(d).glob('chunk-*.bin'))
        if not chunks:
            raise SystemExit(f'{d}: no kept traces (KEEP_TRACE=1)')
        for path in chunks:
            t = barto.load(str(path))
            for f in t.fields:
                nfields += 1
                for pc, _, regs in t.instructions(f):
                    if pc is None or not A.IMAGE <= pc < A.IMAGE_END:
                        continue
                    ins = decoded.get(pc)
                    if ins is None:
                        ins = decoded[pc] = next(md.disasm(t.chip[pc:pc + 22], pc), None)
                        assert ins, f'undecodable executed instruction at {pc:#x}'
                    found = store(ins)
                    if not found:
                        continue
                    width, dest_op = found
                    op = ins.mnemonic.split('.')[0]
                    if op == 'movem':
                        width *= int.from_bytes(t.chip[pc + 2:pc + 4], 'big').bit_count()
                    try:
                        dest = ea(dest_op, regs, width)
                    except ValueError:
                        unsupported[(pc, ins.mnemonic)] += 1
                        continue
                    ops = ins.operands
                    if (len(ops) == 2 and ops[0].type == M68K_OP_MEM and ops[0].address_mode == 5
                            and dest_op.address_mode == 5 and ops[0].reg == dest_op.reg):
                        dest -= max(width, 2) if dest_op.reg == 16 else width
                    dest &= 0xffffff
                    span = range(dest, dest + 2 * width, 2) if op == 'movep' else range(dest, dest + width)
                    hit = [b for b in span if LO <= b < HI]
                    if hit:
                        sites[pc].update(hit)
                        counts[pc] += 1
            print(f'{path}: {len(decoded)} instructions decoded', file=sys.stderr)
    executed = {b for pc, ins in decoded.items() for b in range(pc, pc + ins.size)}
    if EXECUTED.exists():
        executed |= set(json.loads(EXECUTED.read_text()))
    EXECUTED.parent.mkdir(parents=True, exist_ok=True)
    EXECUTED.write_text(json.dumps(sorted(b for b in executed if LO <= b < HI)))
    code = {pc for pc in sites if sites[pc] & executed}
    print(f'{nfields} traced fields, {len(decoded)} distinct instructions executed.')
    print(f'Stores into executed instructions (self-modifying code) in ${LO:05X}..${HI - 1:05X}:')
    for pc in sorted(code):
        hit = sites[pc] & executed
        print(f'  ${pc:05x}  {decoded[pc].mnemonic:8} {decoded[pc].op_str:28} x{counts[pc]:<7} '
              + ' '.join(f'{a:05x}' + (f'-{b - 1:05x}' if b - a > 1 else '') for a, b in ranges(hit))
              + f'  (in ${owner(decoded, min(hit)):05x})')
    data = collections.defaultdict(set)
    for pc in set(sites) - code:
        for a, b in ranges(sites[pc]):
            data[(a, b)].add(pc)
    print(f'Stores into data inside the code area (no executed instruction there): '
          f'{len(set(sites) - code)} instructions, these ranges:')
    for a, b in ranges(set().union(*(sites[pc] for pc in set(sites) - code)) if set(sites) - code else ()):
        writers = sorted(pc for pc in set(sites) - code if sites[pc] & set(range(a, b)))
        print(f'  ${a:05x}' + (f'-${b - 1:05x}' if b - a > 1 else '') +
              f'  {len(writers)} writers: ' + ' '.join(f'${w:05x}' for w in writers[:8])
              + (' ...' if len(writers) > 8 else ''))
    if unsupported:
        print('unhandled:', ', '.join(f'{pc:05x} {m} x{n}' for (pc, m), n in unsupported.most_common(10)))


DRAW = (0x59670, 0x5979c)


SKIP = {int(x, 16) for x in os.environ.get('SKIP', '').split(',') if x}


def window(dirs, start, end, irq=False):
    md = decoder()
    decoded, sites, unsupported = {}, collections.defaultdict(set), collections.Counter()
    nfields = windows = 0
    for d in dirs:
        chunks = sorted(p for p in Path(d).glob('chunk-*.bin'))
        if not chunks:
            raise SystemExit(f'{d}: no kept traces (KEEP_TRACE=1)')
        inside, skip = False, None
        for path in chunks:
            t = barto.load(str(path))
            for f in t.fields:
                nfields += 1
                for pc, _, regs in t.instructions(f):
                    if pc == start:
                        inside, windows = True, windows + 1
                    elif pc == end:
                        inside = False
                    if pc is None or pc == 0x7fffffff:
                        continue
                    if skip is not None and regs[15] > skip:
                        skip = None
                    if inside and skip is None and pc in SKIP:
                        skip = regs[15]
                    if skip is not None:
                        continue
                    if irq != ((regs[16] >> 8) & 7 > 2) or not (inside or irq):
                        continue
                    if not A.IMAGE <= pc < A.IMAGE_END:
                        continue
                    ins = decoded.get(pc)
                    if ins is None:
                        ins = decoded[pc] = next(md.disasm(t.chip[pc:pc + 22], pc), None)
                        assert ins, f'undecodable executed instruction at {pc:#x}'
                    found = store(ins)
                    if not found:
                        continue
                    width, dest_op = found
                    op = ins.mnemonic.split('.')[0]
                    if op == 'movem':
                        width *= int.from_bytes(t.chip[pc + 2:pc + 4], 'big').bit_count()
                    try:
                        dest = ea(dest_op, regs, width)
                    except ValueError:
                        unsupported[(pc, ins.mnemonic)] += 1
                        continue
                    ops = ins.operands
                    if (len(ops) == 2 and ops[0].type == M68K_OP_MEM and ops[0].address_mode == 5
                            and dest_op.address_mode == 5 and ops[0].reg == dest_op.reg):
                        dest -= max(width, 2) if dest_op.reg == 16 else width
                    dest &= 0xffffff
                    span = range(dest, dest + 2 * width, 2) if op == 'movep' else range(dest, dest + width)
                    sites[pc].update(b for b in span if b < 0x200000)
            print(f'{path}: {len(decoded)} instructions decoded', file=sys.stderr)
    print(f'{nfields} traced fields, ' + ('interrupt handlers (mask 3 and up), every field.' if irq
          else f'{windows} drawing windows ${start:05X}..${end:05X}.'))
    allb = set().union(*sites.values()) if sites else set()
    for a, b in ranges(allb):
        writers = sorted(pc for pc in sites if sites[pc] & set(range(a, b)))
        print(f'  ${a:05x}-${b - 1:05x} {b - a:6} bytes  {len(writers)} writers: '
              + ' '.join(f'${w:05x}' for w in writers[:6]) + (' ...' if len(writers) > 6 else ''))
    if unsupported:
        print('unhandled:', ', '.join(f'{pc:05x} {m} x{n}' for (pc, m), n in unsupported.most_common(10)))


def static():
    chip = (ROOT / 'tmp/img/chip.bin').read_bytes()
    md = decoder()
    pc, found = LO, []
    while pc < HI:
        ins = next(md.disasm(chip[pc:pc + 22], pc), None)
        if ins is None or ins.id == 0:
            pc += 2
            continue
        hit = store(ins)
        if hit and hit[1].address_mode in (16, 17):
            dest = ea(hit[1], [0] * 16, hit[0]) & 0xffffff
            if LO <= dest < HI:
                found.append((pc, ins, dest))
        pc += ins.size
    executed = set(json.loads(EXECUTED.read_text())) if EXECUTED.exists() else set()
    print(f'Absolute stores into the code area ${LO:05X}..${HI - 1:05X} (a linear sweep, so '
          'data decoded as code can add false sites), into bytes some traced route executed '
          f'as an instruction ({EXECUTED.relative_to(ROOT)}); the rest store into data:')
    for pc, ins, dest in found:
        width = {'b': 1, 'w': 2, 'l': 4}.get(ins.mnemonic[-1], 1)
        if executed & set(range(dest, dest + width)):
            print(f'  ${pc:05x}  {ins.mnemonic:8} {ins.op_str:28} -> ${dest:05x}')
    print(f'{len(found)} absolute stores in all.')


def ranges(addrs):
    out, start, prev = [], None, None
    for a in sorted(addrs):
        if start is None:
            start = prev = a
        elif a == prev + 1:
            prev = a
        else:
            out.append((start, prev + 1))
            start = prev = a
    if start is not None:
        out.append((start, prev + 1))
    return out


if __name__ == '__main__':
    if sys.argv[1:] == ['--static']:
        static()
    elif sys.argv[1:2] == ['--irq']:
        window(sys.argv[2:], *DRAW, irq=True)
    elif sys.argv[1:2] == ['--window']:
        args = sys.argv[2:]
        bounds = DRAW
        if len(args) > 2 and args[0].startswith('0x'):
            bounds, args = (int(args[0], 16), int(args[1], 16)), args[2:]
        window(args, *bounds)
    elif sys.argv[1:]:
        traced(sys.argv[1:])
    else:
        sys.exit(__doc__)
