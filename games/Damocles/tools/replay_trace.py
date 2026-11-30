#!/usr/bin/env python3
"""Record the opening replay pass by pass, and compare two recordings.

The opening is recorded input replayed against the logic-pass counter ($7AE8), so the
flight is a function of the pass number alone: two builds that keep the logic native must
give the same pose at every pass, whatever they draw in between.

  AMIGA_SETUP=a500 python3 tools/replay_trace.py tmp/replay/a500.json
  python3 tools/replay_trace.py --compare A.json B.json

From the entry the run stops at every main-loop head ($5953C) and records the pass counter,
the replay flag $7A0C and list pointer $7A08, the pose $7AAE..$7ACD, the mode, the clock
$793C and the VERTB count. It ends PASSES_AFTER (40) passes after the replay flag clears
(the landing), or after MAX_FIELDS (9000) fields, and saves a screenshot of the last field
(OUT stem + .png). LOAD=slot starts from a saved game instead (a replay that starts later).
AMIGA_SETUP, SLAVE, WHD_ARGS, SAVES and VARIANT work as in the other route tools.
"""
import argparse
import io
import json
import os
from pathlib import Path

import _amigaxdev  # noqa: F401
from amigaxdev import barto
from amigaxdev.input import Input
from PIL import Image

import addresses as A
from route_runtime import (at_breakpoint, deadline, delta, long, output_path, session,
                           signed32, timeouts, values, word)
from routes import load_game


def record(g, field):
    pointer = long(g, A.REPLAY_LIST)
    return dict(field=field, passes=word(g, A.PASSES), replay=word(g, A.REPLAY),
                pointer=pointer, mode=word(g, A.MODE), pose=values(g, A.POSE, A.POSE_WORDS),
                clock=signed32(long(g, A.CLOCK)), room=word(g, A.ROOM))


def shot(g, output, timeout):
    path = output.with_suffix('.bin')
    g.cmd(f'monitor profile 1 "" "{path}"', timeout=timeout)
    fields = barto.load(str(path)).fields
    path.unlink()
    Image.open(io.BytesIO(fields[-1].shot)).convert('RGB').save(output.with_suffix('.png'))


def run(output):
    output = output_path(output)
    after = int(os.environ.get('PASSES_AFTER', '40'))
    limit = int(os.environ.get('MAX_FIELDS', '9000'))
    load = int(os.environ['LOAD']) if os.environ.get('LOAD') else None
    boot_timeout, run_timeout = timeouts()
    records = []
    with session(boot_timeout) as (g, meta), deadline(run_timeout, 'replay'):
        if load is not None:
            load_game(Input(g), load)
        g.cmd(f'break *{A.LOOP:#x}')
        start = previous = word(g, A.VERTB)
        field, seen, landed = 0, False, None
        while True:
            at_breakpoint(g, A.LOOP, run_timeout)
            vertb = word(g, A.VERTB)
            field += delta(vertb, previous)
            previous = vertb
            records.append(record(g, field))
            replay = records[-1]['replay']
            seen = seen or bool(replay)
            if seen and not replay and landed is None:
                landed = len(records) - 1
            if landed is not None and len(records) - 1 - landed >= after or field >= limit:
                break
        g.cmd('delete')
        shot(g, output, run_timeout)
    if not seen:
        raise RuntimeError('the replay flag $7A0C never set')
    result = dict(meta, schema=1, load=load, loop=f'{A.LOOP:#x}', start_vertb=start,
                  landed_record=landed, records=records)
    with output.open('x') as f:
        json.dump(result, f)
        f.write('\n')
    replayed = [r for r in records if r['replay']]
    end = records[landed] if landed is not None else None
    print(f'{len(records)} passes, {len(replayed)} replayed'
          + (f', landed at pass {end["passes"]}, field {end["field"]}' if end else ', not landed')
          + f'; wrote {output}')


def compare(a, b):
    """Compare replayed passes by pass counter; return a difference or None."""
    def by_pass(trace):
        return {r['passes']: r for r in trace['records'] if r['replay']}
    pa, pb = by_pass(a), by_pass(b)
    common = sorted(set(pa) & set(pb))
    if not common:
        return 'no common replayed passes'
    for n in common:
        ra, rb = pa[n], pb[n]
        if ra['pose'] != rb['pose'] or ra['pointer'] != rb['pointer']:
            return (f'first differing pass {n} (fields {ra["field"]}, {rb["field"]}):\n'
                    f'  pose {" ".join(f"{v:04x}" for v in ra["pose"])} list {ra["pointer"]:#x}\n'
                    f'  pose {" ".join(f"{v:04x}" for v in rb["pose"])} list {rb["pointer"]:#x}')
    if set(pa) != set(pb):
        return (f'replayed passes differ: {len(pa)} and {len(pb)} '
                f'({min(pa)}..{max(pa)}, {min(pb)}..{max(pb)})')
    last = [t['records'][t['landed_record']]['pose'] if t['landed_record'] is not None else None
            for t in (a, b)]
    if last[0] != last[1]:
        return 'replays equal, landing poses differ'
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('output', nargs='?', type=Path)
    parser.add_argument('--compare', nargs=2, type=Path, metavar=('A', 'B'))
    args = parser.parse_args()
    if args.compare:
        a, b = [json.loads(p.read_text()) for p in args.compare]
        difference = compare(a, b)
        n = len([r for r in a['records'] if r['replay']])
        print(difference or f'identical: {n} replayed passes and the landing pose')
        return int(difference is not None)
    if not args.output:
        parser.error('output or --compare is required')
    try:
        run(args.output)
    except (TimeoutError, RuntimeError, ValueError) as error:
        raise SystemExit(f'replay_trace: {error}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
