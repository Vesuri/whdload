#!/usr/bin/env python3
"""S3 and F2: where the renderer's copies in fast memory need relocating. Writes the tables.

  . ../../common/env.sh; python3 tools/relocation.py [--report]

The slave (src/Damocles.s, _hotrenderer) copies game code blocks to fast memory at their
original length (Mercenary 3's S3 and F2). This decodes the game from Disk.1 and writes
src/renderer-relocs.i (S3, Custom1 bit 9) and src/renderer-f2.i (F2, bit 17, all blocks):

- _render_ranges/_f2_ranges: each block (chip start, end) and its offset in the area.
- _render_operands/_f2_operands: every long word whose value is an address in a moved
  block: absolute operands and code-pointer immediates in reached code (inside the copies
  and out), and pointer tables in data. The slave rewrites the value through _rendermap
  at the slot's own (mapped) address.
- _render_branches/_f2_branches: word branches that leave their block: the operand, the
  target and a JMP island after the block.
- _render_entries/_f2_entries: chip entry jumps for targets that unmoved code reaches with
  a relative branch, and for the slave's own calls and jumps into a block (from the
  slave source).

It refuses what a copy at the original length cannot keep: byte branches and PC-relative
operands that leave their block, code that falls into or out of a block, an instruction
straddling a block edge, and entries that overlap. Code is found by recursive descent
from the game's entry and the code pointers it loads (after Mercenary 3's translate.py);
bytes it does not reach inside a block are copied as they are. --report lists every
operand and entry with its instruction, for review.

It also writes src/data-f3.i (F3, bit 18): every long operand addressing the renderer's
data that F3 moves: the projection state $42C04..$42C75, the line masks by their base
$498B0, and the row offsets $43080..$4318F (Mercenary 3's F3). Other operands into the
masks, and the display pointer $42C00 used as a base, are listed for review (--report).

Addresses are chip addresses (Disk.1 offset = chip + $30C0).
"""
import argparse
import os
from pathlib import Path
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _amigaxdev  # noqa: F401
from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000
from capstone.m68k_const import (M68K_OP_BR_DISP, M68K_OP_MEM, M68K_OP_IMM,
                                 M68K_AM_REGI_ADDR_DISP, M68K_AM_ABSOLUTE_DATA_SHORT,
                                 M68K_AM_ABSOLUTE_DATA_LONG, M68K_AM_PCI_DISP,
                                 M68K_AM_PCI_INDEX_8_BIT_DISP, M68K_AM_IMMEDIATE)

ROOT = Path(__file__).resolve().parents[1]
GAME = Path(os.environ.get('GAME_DRAWER', ROOT / 'tmp/game/Damocles'))
SLAVE = ROOT / 'src/Damocles.s'
IMAGE, IMAGE_END = 0x5f40, 0x5f40 + 0x6cbc0
DISK = 0x30c0
ENTRY = 0x59472

# S3: Mercenary 3's four renderer blocks, mapped (tools/m3map.py) and checked here.
S3 = [(0x4518c, 0x47324), (0x4e244, 0x4fc42), (0x52b84, 0x53d20), (0x56d8e, 0x57d66)]
# F2 adds Mercenary 3's other blocks: rooms and edges, the clear, camera, view set-up,
# distant geometry, colour lines, object drawing, the line plotters, movement helpers,
# object projection, room lookup. Mercenary 3's scrolling text ($553AE) has no
# counterpart here.
F2 = S3 + [(0x5a972, 0x5ab6c), (0x5af8a, 0x5ca50), (0x59db8, 0x59fac), (0x58ffc, 0x59430),
           (0x55d9c, 0x55f2e), (0x545ec, 0x546b6), (0x47324, 0x4948c), (0x5641e, 0x564a6),
           (0x094dc, 0x0b23c), (0x53d20, 0x53d92), (0x5a88e, 0x5a972), (0x51cb2, 0x51f38)]
# M1's blocks: copied by _hotcode, entered through its own chip jumps.
M1 = [(0x4b134, 0x4b2e2), (0x564a6, 0x56d8e)]
M1_ENTRIES = [0x4b134, 0x4b1c6, 0x4b1d8, 0x564a6, 0x564ae, 0x564c6, 0x56a3a]

TERMINAL = ('rts', 'rte', 'rtr', 'jmp', 'bra', 'illegal')
# Code-pointer tables in data (start, longs), each read by the code noted: they are
# relocated. Other runs of longs that happen to look like block addresses are data: the
# line drawers' (mask, low word) pairs at $4A6E4/$4ABE4 ($0000 A0F4 reads as $A0F4) and
# lists in the game data ($EA74, $26158, $35xxx) that no code reads as pointers.
POINTER_TABLES = [
    (0x07e4c, 128),   # the line plotters: movea.l $7E4C(a3),a4 / jmp (a4) ($57CAC, ...)
    (0x459d4, 34),    # the colour spans, two sets of 17 (Mercenary 3's span tables)
    (0x42d1c, 2),     # their public pointers ($42D20 read at $4F1CC)
    (0x4f922, 16),    # movea.l ($4F922,pc,d2.w),a2 / jmp (a2) at $4F91C
]
# Operands that point into a block but address something after it: lea $B22E,a1 indexes
# the doorway table at $B23C, outside the plotter block (Mercenary 3's lea $97DC at its
# Disk.1 $5F1E4: relocated, they read the copy's following bytes as doorway bounds).
KEEP = {0x5a74c, 0x5a78a, 0x5a7c8, 0x5a802}
# Routines the game enters through low-word tables in data and variables (a base plus a
# word: the object and model handlers, the line drawers), which the descent cannot follow.
# Found from the traced routes' executed code (tools/route_profile.py, executed.json); none
# lies in a moved block, but their references into the blocks must be seen.
LOW_WORD_ROOTS = [0x49b34, 0x4a0fa, 0x5115e, 0x5119e, 0x511be, 0x511de, 0x512c8, 0x51334,
                  0x5134e, 0x51468, 0x5147e, 0x5151c, 0x55b9c, 0x57fde, 0x5811a, 0x58168,
                  0x58204, 0x58298, 0x582da, 0x582f6, 0x5832a, 0x58342, 0x58370, 0x58412]


def rd16(b, o):
    return struct.unpack_from('>H', b, o)[0]


class Image:
    def __init__(self):
        disk = (GAME / 'Disk.1').read_bytes()
        self.raw = bytearray(0x80000)
        self.raw[IMAGE:IMAGE_END] = disk[IMAGE + DISK:IMAGE_END + DISK]
        self.md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
        self.md.detail = True
        self.cache = {}

    def dec(self, p):
        if p not in self.cache:
            self.cache[p] = next(self.md.disasm(bytes(self.raw[p:p + 22]), p), None)
        return self.cache[p]

    def long(self, p):
        return struct.unpack_from('>I', self.raw, p)[0]


def descend(img, roots, code):
    """Recursive descent from roots into code {addr: insn}; returns undecodable stops."""
    todo, bad = list(roots), []
    while todo:
        p = todo.pop()
        while p not in code and IMAGE <= p < IMAGE_END and not p & 1:
            i = img.dec(p)
            if i is None or not i.id:
                bad.append(p)
                break
            code[p] = i
            mn = i.mnemonic.split('.')[0]
            for op in i.operands:
                if op.type == M68K_OP_BR_DISP:
                    todo.append(p + 2 + op.br_disp.disp)
            if mn in ('jmp', 'jsr'):
                op = i.operands[0]
                if op.address_mode in (M68K_AM_ABSOLUTE_DATA_LONG, M68K_AM_ABSOLUTE_DATA_SHORT):
                    todo.append(op.imm & 0xffffffff)
                elif op.address_mode == M68K_AM_PCI_DISP:
                    todo.append(p + 2 + op.mem.disp)
            if mn in ('rts', 'rte', 'rtr', 'jmp', 'bra', 'illegal', 'stop'):
                break
            p += i.size
    return bad


def pointer_loads(i):
    """Long values an instruction loads that may be code or data addresses."""
    mn = i.mnemonic.split('.')[0]
    out = []
    for k, op in enumerate(i.operands):
        if op.address_mode == M68K_AM_ABSOLUTE_DATA_LONG:
            out.append((k, op.imm & 0xffffffff, 'abs'))
        elif (op.type == M68K_OP_IMM and op.address_mode == M68K_AM_IMMEDIATE
              and i.mnemonic.endswith('.l') and mn not in ('addq', 'subq', 'moveq')):
            out.append((k, op.imm & 0xffffffff, 'imm'))
    return out


def jump_tables(img, code):
    """Roots of computed jumps: a table of bra.w right after jmp (d8,pc,Dn)."""
    roots = []
    for p, i in list(code.items()):
        if i.mnemonic == 'jmp' and i.operands[0].address_mode == M68K_AM_PCI_INDEX_8_BIT_DISP:
            t = p + 2 + i.operands[0].mem.disp
            if t == p + i.size:
                while rd16(img.raw, t) == 0x6000:
                    roots.append(t)
                    t += 4
    return roots


def slave_targets():
    """Absolute game addresses in the slave source, by how it uses them."""
    text = SLAVE.read_text(encoding='latin1')
    out = []
    for n, line in enumerate(text.splitlines(), 1):
        code = line.split(';', 1)[0]
        m = re.match(r'\s*(?:\S+\s+)?(jsr|jmp|pea|lea|move\.l|movea\.l)\s+#?\$([0-9a-fA-F]{4,5})\b', code)
        if m:
            out.append((n, m.group(1), int(m.group(2), 16), line.strip()))
    return out


CODE_AREAS = [(0x42000, 0x5d8b8), (0x094dc, 0x0b23c)]


def pointer_tables(img, code):
    """Runs of four or more longs, outside decoded code, that all point into a code area."""
    covered = set()
    for p, i in code.items():
        covered.update(range(p, p + i.size))
    ok = lambda a: (a not in covered and a + 2 not in covered and not img.long(a) & 1
                    and any(lo <= img.long(a) < hi for lo, hi in CODE_AREAS))
    tables, a = [], IMAGE
    while a < IMAGE_END - 3:
        n = 0
        while ok(a + 4 * n):
            n += 1
        if n >= 4:
            tables.append((a, n))
            a += 4 * n
        else:
            a += 2
    return tables


def whole_program(img, extra_roots, tables_out=None):
    code = {}
    descend(img, [ENTRY] + LOW_WORD_ROOTS + list(extra_roots), code)
    for _ in range(8):
        more = set(jump_tables(img, code))
        for p, i in list(code.items()):
            mn = i.mnemonic.split('.')[0]
            for k, v, kind in pointer_loads(i):
                if ((kind == 'imm' and mn in ('move', 'movea')) or
                        (kind == 'abs' and mn in ('lea', 'pea'))) and IMAGE <= v < IMAGE_END and not v & 1:
                    if v not in code:
                        more.add(v)
        for a, n in pointer_tables(img, code):
            vals = [img.long(a + 4 * k) for k in range(n)]
            trial = dict(code)
            if not descend(img, vals, trial):
                more.update(vals)
                if tables_out is not None:
                    tables_out[a] = n
        ok = []
        for t in more - set(code):
            trial = dict(code)
            if not descend(img, [t], trial):
                ok.append(t)
        if not ok:
            break
        descend(img, ok, code)
    return code


def operand_offset(i, k):
    """Byte offset of operand k's extension in the instruction (long operands only)."""
    raw = bytes(i.bytes)
    v = i.operands[k].imm & 0xffffffff
    hits = [o for o in range(2, len(raw) - 3, 2) if struct.unpack_from('>I', raw, o)[0] == v]
    if len(hits) == 1:
        return hits[0]
    # two equal long operands, or none: by order of the extension words
    if len(hits) == 2:
        return hits[k] if k < 2 else None
    return None


def analyse(img, ranges, prog, targets=()):
    """targets: further copied ranges (M1's) whose addresses operands may take, not copied here."""
    def blk(p):
        return next(((lo, hi) for lo, hi in ranges if lo <= p < hi), None)
    moved = lambda a: blk(a) is not None or any(lo <= a < hi for lo, hi in targets)
    problems, branches, entries, operands, notes = [], [], {}, {}, []
    starts = set(prog)

    for lo, hi in ranges:
        inside = [p for p in prog if lo <= p < hi]
        for p in inside:
            i = prog[p]
            if p + i.size > hi:
                problems.append(f'{p:05x}: {i.mnemonic} {i.op_str} straddles the end {hi:05x}')
        before = [p for p in prog if p < lo and p + prog[p].size == lo]
        for p in before:
            if prog[p].mnemonic.split('.')[0] not in TERMINAL and blk(p) != (lo, hi):
                if blk(p) is None or True:
                    problems.append(f'{p:05x}: {prog[p].mnemonic} falls into the block {lo:05x}')
        last = [p for p in inside if p + prog[p].size == hi]
        for p in last:
            if prog[p].mnemonic.split('.')[0] not in TERMINAL:
                problems.append(f'{p:05x}: {prog[p].mnemonic} falls off the block end {hi:05x}')

    for p, i in sorted(prog.items()):
        b = blk(p)
        mn = i.mnemonic.split('.')[0]
        for k, op in enumerate(i.operands):
            if op.type == M68K_OP_BR_DISP:
                t = p + 2 + op.br_disp.disp
                tb = blk(t)
                if b and tb != b:
                    if op.br_disp.disp_size == 1:
                        problems.append(f'{p:05x}: byte branch {i.mnemonic} {t:05x} leaves its block')
                    else:
                        branches.append((p + 2, t, b))
                elif not b and tb:
                    entries.setdefault(t, []).append(f'{p:05x} {i.mnemonic}')
            elif op.type == M68K_OP_MEM and op.address_mode in (M68K_AM_PCI_DISP, M68K_AM_PCI_INDEX_8_BIT_DISP):
                t = p + 2 + op.mem.disp
                if b and blk(t) != b:
                    problems.append(f'{p:05x}: {i.mnemonic} {i.op_str} reads outside its block ({t:05x})')
                elif not b and blk(t):
                    problems.append(f'{p:05x}: {i.mnemonic} {i.op_str} reads into a block ({t:05x})')
        for k, v, kind in pointer_loads(i):
            if not moved(v):
                continue
            off = operand_offset(i, k)
            if off is None:
                problems.append(f'{p:05x}: cannot place the operand of {i.mnemonic} {i.op_str}')
                continue
            slot = p + off
            if slot in KEEP:
                notes.append(f'{slot:05x}: {p:05x} {i.mnemonic} {i.op_str} (kept: addresses past the block)')
                continue
            if kind == 'imm' and mn not in ('move', 'movea', 'pea', 'cmpa', 'adda', 'suba', 'lea'):
                notes.append(f'{slot:05x}: {p:05x} {i.mnemonic} {i.op_str} (immediate, not loaded as a pointer)')
                continue
            if kind == 'imm' and mn == 'move' and i.op_str.split(',')[-1].strip().startswith('d'):
                # move.l #addr,Dn: an address only if it points at reached code or block data
                if v not in starts:
                    notes.append(f'{slot:05x}: {p:05x} {i.mnemonic} {i.op_str} (data register, not code)')
                    continue
            operands[slot] = f'{p:05x} {i.mnemonic} {i.op_str}'

    # Pointer tables in data: longs outside reached code whose value is reached code in a block.
    covered = set()
    for p, i in prog.items():
        covered.update(range(p, p + i.size))
    tables = []
    for a in range(IMAGE, IMAGE_END - 3, 2):
        if a in covered or a + 2 in covered:
            continue
        v = img.long(a)
        if moved(v) and v in starts:
            tables.append(a)
    listed = set()
    for a, n in POINTER_TABLES:
        for k in range(n):
            slot = a + 4 * k
            listed.add(slot)
            v = img.long(slot)
            if v not in starts:
                problems.append(f'pointer table {a:05x} entry {k}: {v:05x} is not decoded code')
            elif moved(v):
                operands[slot] = f'pointer table {a:05x} -> {v:05x}'
    for a in sorted(set(tables) - listed):
        notes.append(f'{a:05x}: data long -> {img.long(a):05x} (not a listed table: not relocated)')
    return problems, branches, entries, operands, notes


def layout(ranges, branches):
    """Block offsets in the area (4-aligned) with each block's islands after it."""
    offsets, islands, q = {}, {}, 0
    per = {}
    for loc, t, b in branches:
        per.setdefault(b, []).append((loc, t))
    for lo, hi in ranges:
        q = (q + 3) & ~3
        q += (lo - q) & 2            # keep the original alignment mod 4
        offsets[(lo, hi)] = q
        q += hi - lo
        q = (q + 1) & ~1
        for loc, t in sorted(per.get((lo, hi), ())):
            islands[loc] = (t, q)
            q += 6
    return offsets, islands, q


def write(path, label, title, ranges, offsets, islands, operands, entries):
    L = [title, f'{label}_ranges']
    for lo, hi in ranges:
        L.append(f'\tdc.l\t${lo:05x},${hi:05x},${offsets[(lo, hi)]:x}')
    L += ['\tdc.l\t0', '; Long words holding an address in a moved block (operands, pointer tables).',
          f'{label}_operands']
    for a in sorted(operands):
        L.append(f'\tdc.l\t${a:05x}')
    L += ['\tdc.l\t0', '; Word branches leaving their block: operand, target, JMP island offset.',
          f'{label}_branches']
    for loc in sorted(islands):
        t, q = islands[loc]
        L.append(f'\tdc.l\t${loc:05x},${t:05x},${q:x}')
    L += ['\tdc.l\t0', '; Chip entry jumps: relative branches from unmoved code, the slave\'s calls.',
          f'{label}_entries']
    for e in sorted(entries):
        L.append(f'\tdc.l\t${e:05x}')
    L.append('\tdc.l\t0')
    path.write_text('\n'.join(L) + '\n')


F3_STATE, F3_MASKS, F3_MASK_BASE, F3_ROWS = (0x42c04, 0x42c76), (0x49880, 0x49b34), 0x498b0, (0x43080, 0x43190)


def f3_operands(img, prog):
    """Slots of long operands that F3 redirects, and notes on near misses."""
    slots, notes = {}, []
    for p, i in sorted(prog.items()):
        for k, v, kind in pointer_loads(i):
            hit = (F3_STATE[0] <= v < F3_STATE[1] or v == F3_MASK_BASE or F3_ROWS[0] <= v < F3_ROWS[1])
            near = (F3_MASKS[0] <= v < F3_MASKS[1] and v != F3_MASK_BASE) or v == 0x42c00 and kind == 'imm'
            if not (hit or near):
                continue
            off = operand_offset(i, k)
            if hit and off is not None:
                slots[p + off] = f'{p:05x} {i.mnemonic} {i.op_str}'
            else:
                notes.append(f'{p:05x} {i.mnemonic} {i.op_str} (not redirected)')
    return slots, notes


def write_f3(slots):
    L = ['; F3 operands, generated by tools/relocation.py (chip addresses, no game bytes): the',
         '; long words addressing the projection state $42C04..$42C75, the mask base $498B0 and',
         '; the row offsets $43080..$4318F.', '_f3_operands']
    L += [f'\tdc.l\t${a:05x}' for a in sorted(slots)]
    L.append('\tdc.l\t0')
    (ROOT / 'src/data-f3.i').write_text('\n'.join(L) + '\n')


def f5_layout():
    """[(chip start, end, 'hot'|'render', offset, [(block offset, growth)])] from translate-f5.i."""
    text = (ROOT / 'src/translate-f5.i').read_text()
    out = []
    for lo, hi, dest, off, label in re.findall(
            r'dc\.l\t\$(\w+),\$(\w+),(F5\w+)\+\$(\w+),_f5_r\d+-_f5_blocks,(_f5_t\d+)-', text):
        body = text.split('\n' + label + '\n', 1)[1]
        words = []
        for line in body.split('\n'):
            if not line.startswith('\tdc.w'):
                break
            words += line.split('dc.w', 1)[1].strip().split(',')
        words = words[:words.index('$ffff')]
        th = [(int(words[i][1:], 16), int(words[i + 1])) for i in range(0, len(words), 2)]
        out.append((int(lo, 16), int(hi, 16), 'hot' if dest == 'F5HOT' else 'render', int(off, 16), th))
    return out


def f5_render_offset(layout, a):
    """The render-area offset of chip address a under F5, or None (not in a render block)."""
    for lo, hi, dest, off, th in layout:
        if dest == 'render' and lo <= a < hi:
            g = 0
            for t, n in th:
                if t > a - lo:
                    break
                g = n
            return off + a - lo + g
    return None


def effective_custom1(whd_args=None):
    """Custom1 as the slave takes it: as given with Custom5=0 (VERIFY), else the release's
    FIXES or ACCEPTED (Custom5=1), from src/Damocles.s."""
    text = os.environ.get('WHD_ARGS', '') if whd_args is None else whd_args
    args = dict(a.split('=', 1) for a in text.split() if '=' in a)
    if args.get('CUSTOM5', '0') == '0' and 'CUSTOM1' in args:
        return int(args['CUSTOM1'], 0)
    src = SLAVE.read_text(encoding='latin1')
    name = 'ACCEPTED' if args.get('CUSTOM5', '0') != '0' else 'FIXES'
    bits = re.search(r'^' + name + r'\s*=\s*(.*)$', src, re.M).group(1).split(';')[0]
    return eval(bits.replace('<<', '<<'), {})


def area_blocks(custom1):
    """[(chip start, end, offset in the render area)] the slave copies for this Custom1
    (bit 9: S3's tables, with bit 17 F2's), or [] without bit 9."""
    if not custom1 & 1 << 9:
        return []
    name, label = (('renderer-f2.i', '_f2_ranges') if custom1 & 1 << 17 else
                   ('renderer-relocs.i', '_render_ranges'))
    text = (ROOT / 'src' / name).read_text().split(label, 1)[1].split('dc.l\t0', 1)[0]
    return [(int(a, 16), int(b, 16), int(c, 16))
            for a, b, c in re.findall(r'dc\.l\t\$(\w+),\$(\w+),\$(\w+)', text)]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--report', action='store_true')
    args = ap.parse_args()
    img = Image()
    targets = slave_targets()
    roots = [a for n, kind, a, line in targets if kind in ('jsr', 'jmp') and IMAGE <= a < IMAGE_END]
    prog = whole_program(img, roots)
    failed = False
    for name, ranges, mapped, path, label, title in (
            ('S3', S3, (), ROOT / 'src/renderer-relocs.i', '_render',
             '; S3 relocation tables, generated by tools/relocation.py (chip addresses, no game bytes).'),
            ('F2', sorted(F2), M1, ROOT / 'src/renderer-f2.i', '_f2',
             '; F2 relocation tables (S3\'s blocks and the rest), generated by tools/relocation.py.\n'
             '; Operands into M1\'s blocks are included: _rendermap sends them to M1\'s copies.')):
        problems, branches, entries, operands, notes = analyse(img, ranges, prog, mapped)
        blk = lambda p: any(lo <= p < hi for lo, hi in ranges)
        # The slave's calls, jumps and pointers into a block: chip entries (code) or problems.
        for n, kind, a, line in targets:
            if not blk(a):
                continue
            if kind in ('jsr', 'jmp') and a in prog:
                entries.setdefault(a, []).append(f'slave line {n}: {line}')
            elif kind in ('jsr', 'jmp'):
                problems.append(f'slave line {n} jumps into a block mid-instruction: {line}')
            else:
                notes.append(f'slave line {n} addresses {a:05x} in a block: {line}')
        keys = sorted(entries)
        for x, y in zip(keys, keys[1:]):
            if y < x + 6:
                problems.append(f'entries overlap: {x:05x} {y:05x}')
        for e in keys:
            if e not in prog:
                problems.append(f'entry {e:05x} is not a decoded instruction')
        offsets, islands, size = layout(ranges, branches)
        print(f'{name}: {len(ranges)} blocks, {sum(h - l for l, h in ranges)} bytes, area {size:#x}; '
              f'{len(operands)} operands, {len(islands)} islands, {len(entries)} entries, '
              f'{len(problems)} problems')
        for p in problems:
            print('  problem:', p)
        if args.report:
            for a in sorted(operands):
                print(f'  operand {a:05x}: {operands[a]}')
            for e in keys:
                print(f'  entry {e:05x}: {"; ".join(entries[e][:3])}')
            for n in notes:
                print('  note:', n)
        failed |= bool(problems)
        if not problems:
            write(path, label, title, ranges, offsets, islands, operands, entries)
    slots, notes = f3_operands(img, prog)
    print(f'F3: {len(slots)} operands, {len(notes)} not redirected')
    if args.report:
        for a in sorted(slots):
            print(f'  f3 operand {a:05x}: {slots[a]}')
        for n in notes:
            print('  f3 note:', n)
    write_f3(slots)
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
