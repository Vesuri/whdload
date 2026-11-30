#!/usr/bin/env python3
"""Does game time depend on the frame rate? Run a route and sample the world state.

  AMIGA_SETUP=a500 ROUTE=walk python3 tools/sim_speed.py tmp/sim/a500-walk.json
  python3 tools/sim_speed.py --compare A.json B.json ...

Runs the route like fps.py and reads, every STEP fields (default 5), the pose ($7AB2,
$7AB6, $7ABA: X, Y, Z longs; heading $7AC2), the clock $793C (signed game seconds), the
pass counter $7AE8 and the VERTB counter $516CC. PER_FRAME=1 samples at each publication
instead, with the fields its ticks were based on ($5162E). The same input on the same
fields on every machine: equal state at equal fields means game time does not depend on
the frame rate. --compare prints each segment's rates per emulated second; with PER_FRAME=1
also the world ticks a second (each pass's fields, $5162E, clamped to 4..8) and the units a
tick.
"""
import json
import os
import sys

import _amigaxdev  # noqa: F401
from amigaxdev.input import Input

import addresses as A
import routes
from fps import prepare_route, run_route
from route_runtime import (deadline, delta, frames, long, output_path, session, signed32,
                           timeouts, word)


def read(g):
    return dict(x=signed32(long(g, A.X)), y=signed32(long(g, A.Y)), z=signed32(long(g, A.Z)),
                heading=word(g, A.ANGLES[2]), clock=signed32(long(g, A.CLOCK)),
                frames=frames(g), passes=word(g, A.PASSES), vertb=word(g, A.VERTB), mode=word(g, A.MODE),
                dt=word(g, A.ELAPSED))


def run(path):
    path = output_path(path)
    name, after, load, segments = prepare_route()
    os.environ.setdefault('STEP', '5')
    boot_timeout, run_timeout = timeouts()
    inputs, samples = [], []
    per_frame = os.environ.get('PER_FRAME') == '1'
    with session(boot_timeout) as (g, meta), deadline(run_timeout, 'state route'):
        lead = routes.start(g, Input(g, log=inputs.append), after, load)
        samples.append(dict(field=0, held=[], **read(g)))
        fields, records, _ = run_route(
            g, segments, inputs, per_frame, run_timeout,
            sample=lambda g, field, held: samples.append(dict(field=field, held=held, **read(g))))
    with path.open('x') as f:
        json.dump(dict(meta, route=name, after_opening=after, lead_fields=lead, load=load,
                       segments=segments, step=int(os.environ['STEP']), per_frame=per_frame,
                       fields=fields, segment_records=records, input=inputs,
                       samples=samples), f, indent=1)
    print('wrote', path)


def compare(paths):
    runs = [json.load(open(p)) for p in paths]
    rate = runs[0]['field_rate']
    by = [{s['field']: s for s in r['samples']} for r in runs]
    edges, f = [0], 0
    for n, _ in runs[0]['segments']:
        f += n
        edges.append(f)
    for k, (a, e) in enumerate(zip(edges, edges[1:])):
        held = '+'.join(runs[0]['segments'][k][1]) or 'no input'
        print(f'fields {a}-{e} ({held}), per second:')
        for r, b in zip(runs, by):
            inside = sorted(f for f in b if a <= f <= e)
            if not inside or inside[-1] == inside[0]:
                print(f'  {r["setup"]:12} (no samples in the segment)')
                continue
            # The samples nearest the edges (PER_FRAME runs sample at publications).
            s0, s1 = b[inside[0]], b[inside[-1]]
            sec = (inside[-1] - inside[0]) / rate
            dist = ((s1['x'] - s0['x']) ** 2 + (s1['z'] - s0['z']) ** 2) ** 0.5
            turn = (s1['heading'] - s0['heading']) & 0xffff
            line = (f'  {r["setup"]:12} {delta(s1["frames"], s0["frames"]) / sec:6.2f} fps  '
                    f'ground {dist / sec:8.1f}  heading {turn / sec:7.1f}  '
                    f'clock {(s1["clock"] - s0["clock"]) / sec:5.2f} s/s')
            if r['per_frame']:
                # Each publication's ticks: its fields ($5162E) clamped to 4..8.
                ticks = sum(min(max(s['dt'], 4), 8) for s in r['samples']
                            if inside[0] < s['field'] <= inside[-1])
                if ticks:
                    line += (f'  {ticks / sec:5.1f} ticks/s: {dist / ticks:5.2f} ground, '
                             f'{turn / ticks:5.2f} heading a tick')
            print(line)


if __name__ == '__main__':
    if sys.argv[1:2] == ['--compare']:
        compare(sys.argv[2:])
    elif len(sys.argv) == 2:
        try:
            run(os.path.abspath(sys.argv[1]))
        except (TimeoutError, RuntimeError, ValueError) as error:
            sys.exit(f'sim_speed: {error}')
    else:
        sys.exit(__doc__)
