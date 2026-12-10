"""Globals in the decompiled C (tools/decompile.py export 0 48fec): who reads and writes them.

    python3 tools/globals.py who ROOTS OFF...       readers (r) and writers (w) of each global,
                                                   with the ROOTS whose call trees reach them
    python3 tools/globals.py coupled SIM DRAW       per DRAW root: the globals written in its
                                                   call tree (outside SIM's) that SIM's reads

ROOTS, SIM and DRAW are comma-separated PatchSeg offsets (hex). A reading aid, not proof:
it sees direct globals (`DAT_00xxxxxx`, `*(type *)(&DAT_... + i) = ...`) and direct calls;
not pointers held in registers, `jsr (an)` or read-before-write order.
"""
import collections
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'tmp/ghidra/dec_00000_48fec.c'
BASE = 0x400000


def load():
    parts = re.split(r'(?m)^(?=/\* FUNC )', SRC.read_text())
    body, names = {}, {}
    for p in parts:
        m = re.match(r'/\* FUNC (\S+) ([0-9a-f]{8})', p)
        if m:
            a = int(m.group(2), 16) - BASE
            body[a], names[m.group(1)] = p, a
    calls = {}
    for a, p in body.items():
        calls[a] = {int(x, 16) - BASE for x in re.findall(r'FUN_00([0-9a-f]{6})\(', p)}
        calls[a] |= {names[n] for n in re.findall(r'\b([a-z_][a-z_0-9]*)\(', p) if n in names}
    return body, calls


BODY, CALLS = load()


def reach(root):
    seen, todo = set(), [root]
    while todo:
        x = todo.pop()
        if x not in seen:
            seen.add(x)
            todo += CALLS.get(x, ())
    return seen


def access(p):
    r, w = set(), set()
    for m in re.finditer(r'_?DAT_00([0-9a-f]{6})\b(\)?\[[^\]]*\])?(\s*[-+|&^]?=(?!=))?', p):
        a = int(m.group(1), 16) - BASE
        if m.group(3):
            w.add(a)
            if m.group(3).strip() != '=':
                r.add(a)
        else:
            r.add(a)
    for m in re.finditer(r'\*\([^=;]*?&_?DAT_00([0-9a-f]{6})[^=;]*?\)\s*[-+|&^]?=(?!=)', p):
        w.add(int(m.group(1), 16) - BASE)
    return r, w


ACC = {f: access(p) for f, p in BODY.items()}


def roots(s):
    return {x: reach(int(x, 16)) for x in s.split(',')}


def who(rs, offs):
    trees = roots(rs)
    for t in offs:
        a = int(t, 16)
        out = []
        for f in sorted(BODY):
            r, w = ACC[f]
            if a in r or a in w:
                tag = 'w' if a in w else 'r'
                out.append(f'{f:05x}{tag}[{",".join(k for k, s in trees.items() if f in s)}]')
        print(f'${a:05x}:', ' '.join(out))


def coupled(sim, draw):
    s = set().union(*roots(sim).values())
    readers = collections.defaultdict(set)
    for f in s:
        for a in ACC[f][0]:
            readers[a].add(f)
    for g, fs in roots(draw).items():
        hits = collections.defaultdict(set)
        for f in fs - s:
            for a in ACC[f][1]:
                if a in readers:
                    hits[a].add(f)
        for a, v in sorted(hits.items()):
            print(f'{g}: ${a:05x} written by {",".join(f"{x:05x}" for x in sorted(v))}, '
                  f'read by {",".join(f"{x:05x}" for x in sorted(readers[a]))}')


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'who':
        who(sys.argv[2], sys.argv[3:])
    elif cmd == 'coupled':
        coupled(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
