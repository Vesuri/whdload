#!/usr/bin/env python3
"""Profile a route on a cycle-exact 68000 or 68020 machine.

  python3 tools/route_profile.py tmp/prof/a1200-fast-walk
  KEEP_TRACE=1 ROUTE=walk python3 tools/route_profile.py tmp/prof/audit

Boots like the other route tools (AMIGA_SETUP, default a1200-fast; SLAVE, WHD_ARGS, ROUTE,
LOAD), brings the game to the route's start untraced (routes.start: through the opening
for routes after it), then traces the route's segments with `monitor profile` in chunks of
at most CHUNK (50) fields. Each chunk is reduced with amigaxdev.callprofile, and deleted
unless KEEP_TRACE=1 (bus_audit.py and write_audit.py read the kept chunks). OPENING=F1-F2
traces fields F1..F2 of the opening instead of a route (from the entry, field 0 = entry).
OUT gets profile.pkl.gz, report.txt, route.json and a screenshot of each chunk's last field.
"""
import bisect
import collections
import json
import os
import sys
from pathlib import Path

import _amigaxdev  # noqa: F401
from amigaxdev.callprofile import Reduction
from amigaxdev.input import Input

import addresses as A
import routes
from route_runtime import deadline, output_path, session, shipped_slave, timeouts, word

IMAGE, IMAGE_END = A.IMAGE, A.IMAGE_END
MARKS = {'frame': A.FRAME, 'loop': A.LOOP, 'tick': A.TICK_LOOP, 'ticks_done': A.TICKS_DONE}
# The main loop's call sites after the ticks (walking, vehicle and space paths) and their
# callees; the report times each site to the next mark. The first call, $5963C, is the
# TICKS_DONE mark.
CALLS = {0x5965e: 0x543a8, 0x5966c: 0x518b8, 0x59686: 0x58ffc,
         0x5968a: 0x59106, 0x5968e: 0x55d9c, 0x59692: 0x511ee, 0x59698: 0x599d0,
         0x5969c: 0x59db8, 0x596a0: 0x4feea, 0x596d2: 0x42d14, 0x596d8: 0x42d18,
         0x59706: 0x4ff40, 0x5970c: 0x52b84, 0x59732: 0x4ff40, 0x59738: 0x52b84,
         0x5973c: 0x55f2e, 0x59774: 0x58ffc, 0x59778: 0x59106, 0x59786: 0x546c6,
         0x5978a: 0x4feea, 0x59790: 0x545ec, 0x59794: 0x56420, 0x59798: 0x52ce4,
         0x597a0: 0x5a974, 0x597a8: 0x525f4, 0x5985c: 0x58ffc, 0x59860: 0x57f60,
         0x59864: 0x511ee, 0x5986a: 0x599d0, 0x5986e: 0x59db8, 0x59872: 0x546c6,
         0x59876: 0x4feea, 0x5987c: 0x55d9c, 0x59880: 0x42d14, 0x59886: 0x42d18,
         0x598ba: 0x4ff40, 0x598c0: 0x52b84, 0x598f2: 0x4fd84, 0x598f8: 0x52b84,
         0x598fc: 0x59a8c, 0x59900: 0x55f2e, 0x5990c: 0x545ec, 0x59916: 0x56420,
         0x5991a: 0x52ce4, 0x5991e: 0x505a8, 0x59924: 0x504d4, 0x5992a: 0x5078c,
         0x59934: 0x525f4, 0x59944: 0x57d66, 0x59948: 0x518b8, 0x5994e: 0x59008,
         0x59952: 0x55d9c, 0x59956: 0x42d14, 0x5995c: 0x511ee, 0x59962: 0x599d0,
         0x59982: 0x59db8, 0x59998: 0x50006, 0x5999e: 0x52708, 0x599a4: 0x505a8,
         0x599aa: 0x504d4}
MARKS.update({f'site{a:05x}': a for a in CALLS})
CHUNK = int(os.environ.get('CHUNK', '50'))


def label(pc):
    if isinstance(pc, str):
        return pc
    if IMAGE <= pc < IMAGE_END:
        return f'${pc:05x}'
    if pc < 0x200000:
        return f'chip:{pc:06x}'
    if pc >= 0xf80000:
        return f'rom:{pc:06x}'
    return f'fast:{pc:06x}'


def slave_code(path):
    """The code hunk of a single-hunk slave file."""
    d = Path(path).read_bytes()
    return d[0x20:0x20 + 4 * int.from_bytes(d[0x1c:0x20], 'big')]


def loop_split(red):
    """Cycles per main-loop pass: before the ticks, the ticks, after them."""
    passes, cur = [], None
    for name, pos, _ in red.events:
        if name == 'loop':
            if cur and {'tick', 'ticks_done'} <= set(cur):
                passes.append(cur)
            cur = {'loop': pos, 'ticks': 0}
        elif cur is not None and name != 'frame':
            if name == 'tick':
                cur['ticks'] += 1
                cur.setdefault('tick', pos)
            elif name not in cur:
                cur[name] = pos
    for a, b in zip(passes, passes[1:]):
        a['end'] = b['loop']
    passes = [p for p in passes if 'end' in p]
    if not passes:
        return []
    n, nt = len(passes), sum(p['ticks'] for p in passes)
    pre = sum(p['tick'] - p['loop'] for p in passes) / n
    ticks = sum(p['ticks_done'] - p['tick'] for p in passes)
    post = sum(p['end'] - p['ticks_done'] for p in passes) / n
    seq = [(nm, p) for nm, p, _ in red.events if nm.startswith('site') or nm == 'loop']
    cost, cnt = collections.Counter(), collections.Counter()
    for (a, pa), (_, pb) in zip(seq, seq[1:]):
        if a.startswith('site'):
            cost[a] += pb - pa
            cnt[a] += 1
    lines = ['', f'Main-loop passes {n}, cycles per pass (interrupts included):',
             f'  before the ticks  {pre:12,.0f}',
             f'  world ticks       {ticks / n:12,.0f}  ({nt / n:.2f} ticks a pass, '
             f'{ticks / max(nt, 1):,.0f} a tick)',
             f'  after the ticks   {post:12,.0f}  (publication, drawing, panel)',
             'Costliest call sites after the ticks (to the next marked site):']
    for name, c in cost.most_common(10):
        site = int(name[4:], 16)
        lines.append(f'  {label(site):8} call {label(CALLS[site]):8} {c / n:12,.0f} a pass '
                     f'({cnt[name]} times)')
    return lines


def report(red, meta):
    tot = red.total() or 1
    pct = lambda c: f'{c / tot * 100:6.2f}%'
    nf = len(red.fields)
    lines = [f'Damocles route profile: {meta["setup"]}, route {meta["route"]}, {nf} fields',
             f'slave {meta["slave"]} ({meta["slave_sha256"][:12]}), WHDLoad options '
             f'"{meta["whd_args"]}"',
             f'traced cycles {tot:,} ({tot // max(nf, 1):,} a field)', '',
             f'CPU stopped (STOP) {pct(sum(f["nopc"] for f in red.fields))}',
             f'exception entry/exit {pct(sum(f["gap"] for f in red.fields))}', '',
             'Chip-bus DMA slots:']
    lines += [f'  {k:10} {v * 100:6.2f}%' for k, v in red.dma_shares().items()]
    frames = [pos for name, pos, _ in red.events if name == 'frame']
    if len(frames) > 1:
        span = (frames[-1] - frames[0]) / (tot / nf)
        lines += ['', f'frames published: {len(frames)}; {span / (len(frames) - 1):.2f} fields '
                  f'a frame, {(len(frames) - 1) / span * meta["field_rate"]:.2f} fps']
    lines += loop_split(red)
    lines += ['', 'Waits (self cycles):',
              f'  the publication\'s VERTB wait (${A.FRAME_WAIT[0]:05x}) '
              f'{pct(sum(red.self[pc] for pc in A.FRAME_WAIT))}']
    regions = collections.Counter()
    for pc, c in red.self.items():
        regions['game image (chip)' if IMAGE <= pc < IMAGE_END else
                'other chip' if pc < 0x200000 else 'Kickstart ROM' if pc >= 0xf80000 else
                'slave and WHDLoad'] += c
    lines += ['', 'Self cycles by region:'] + [f'  {k:20} {pct(c)}' for k, c in regions.most_common()]
    starts = sorted({fr if isinstance(fr, int) else fr[1]
                     for st in red.stacks for fr in st if not isinstance(fr, str)})
    funcs = collections.Counter()
    for pc, c in red.self.items():
        i = bisect.bisect_right(starts, pc) - 1
        funcs[starts[i] if i >= 0 else pc] += c
    incl = red.inclusive()
    lines += ['', 'Top functions by self cycles (function = nearest preceding call target):']
    lines += [f'  {label(f):14} self {pct(c)}  incl {pct(incl.get(f, 0))}'
              for f, c in funcs.most_common(25)]
    lines += ['', 'Inclusive call tree (children under 1% hidden):', red.tree(label, 0.01, 8)]
    return '\n'.join(lines) + '\n'


def locate_slave(g, out):
    """The live slave's base in fast RAM (its loader code matches the file; WHDLoad fills
    in data elsewhere), or None on a machine without fast RAM."""
    code = slave_code(shipped_slave() if os.environ['SLAVE'] == 'original'
                      else os.environ['SLAVE'])
    for lo, hi in ((0x200000, 0xa00000), (0xc00000, 0xd80000), (0x80000, 0x200000)):
        dump = out / 'mem.bin'
        g.cmd(f'dump binary memory {dump} {lo:#x} {hi:#x}', timeout=300)
        mem = dump.read_bytes() if dump.exists() else b''
        dump.unlink(missing_ok=True)
        probe = code[0x30:0x80]
        i = mem.find(probe)
        if i >= 0:
            return lo + i - 0x30, code
    return None, code


def main():
    out = output_path(sys.argv[1] if len(sys.argv) > 1 else 'tmp/prof/route')
    out.mkdir()
    if CHUNK <= 0:
        raise ValueError('CHUNK must be positive')
    opening = os.environ.get('OPENING')
    if opening:
        first, last = (int(v) for v in opening.split('-'))
        name, after, load, segments = f'opening {first}-{last}', False, None, [(last - first, [])]
    else:
        name, after, load, segments = routes.selected()
    boot_timeout, run_timeout = timeouts()
    log = []
    with session(boot_timeout) as (g, meta), deadline(run_timeout, 'profile route'):
        if meta['machine'].get('cpu_model') not in ('68000', '68010', '68020'):
            raise RuntimeError('instruction recording is validated on the 68000 and 68020 only')
        base, code = locate_slave(g, out)
        controls = Input(g, log=log.append)
        lead = routes.start(g, controls, after, load)
        if opening and first:
            controls.fields(first)
            lead = first
        red, field = Reduction(marks=MARKS), 0
        for fields, held in segments:
            for event in held:
                controls.button(event, True)
            left = fields
            while left:
                n = min(CHUNK, left)
                path = out / f'chunk-{field:05d}.bin'
                reply = g.cmd(f'monitor profile {n} "" "{path}"', timeout=1800)
                if not path.exists():
                    raise RuntimeError(f'no trace at field {field}: {reply}')
                t = red.feed(str(path))
                field += n
                left -= n
                (out / f'field-{field:05d}.png').write_bytes(t.fields[-1].shot)
                if os.environ.get('KEEP_TRACE') != '1':
                    path.unlink()
                print(f'field {field}: {sum(f["total"] for f in red.fields[-n:]) // n:,} '
                      f'cycles a field', flush=True)
            for event in held:
                controls.button(event, False)
        meta = dict(meta, route=name, lead_fields=lead, load=load, segments=segments,
                    chunk=CHUNK, input=log, passes_end=word(g, A.PASSES),
                    slave_base=None if base is None else f'{base:#x}', slave_size=len(code))
    red.save(str(out / 'profile.pkl.gz'))
    (out / 'route.json').write_text(json.dumps(meta, indent=1))
    (out / 'report.txt').write_text(report(red, meta))
    print('wrote', out)


if __name__ == '__main__':
    try:
        main()
    except (TimeoutError, RuntimeError, ValueError) as error:
        raise SystemExit(f'route_profile: {error}')
