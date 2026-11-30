#!/usr/bin/env python3
"""Count a route's published frames without tracing.

  AMIGA_SETUP=a500 ROUTE=walk python3 tools/fps.py tmp/fps/a500-walk.json
  PER_FRAME=1 ... python3 tools/fps.py OUT.json     also each frame's fields (breakpoints)

Boots with route_runtime (AMIGA_SETUP default a1200-fast, SLAVE default the shipped slave),
brings the game to the route's start (after the opening, or a saved game from SAVES,
default tmp/saves) and runs its segments
(tools/routes.py). The frame counter is the game's publication counter $7AE8; the rate is
frames per route field at the nominal field rate (50 PAL, 60 NTSC). PER_FRAME stops at
every publication ($59A56) and reports the fields between them. Existing outputs are kept.
"""
import argparse
import json
import os
from pathlib import Path
import sys

import _amigaxdev  # noqa: F401
from amigaxdev.input import Input

import addresses as A
import routes
from route_runtime import (at_breakpoint, deadline, delta, output_path, session, snapshot,
                           timeouts)


def run_route(g, segments, inputs, per_frame, run_timeout, sample=None):
    """Run segments; return (fields, segment records, per-frame cadence)."""
    controls = Input(g, log=inputs.append)
    field, records, cadence = 0, [], []
    for requested, held in segments:
        for event in held:
            controls.button(event, True)
        before = snapshot(g)
        if per_frame:
            g.cmd(f'break *{A.FRAME:#x}')
            last = before['vertb']
            while True:
                at_breakpoint(g, A.FRAME, run_timeout)
                now = snapshot(g)
                cadence.append(dict(field=field + delta(now['vertb'], before['vertb']),
                                    fields=delta(now['vertb'], last)))
                last = now['vertb']
                if sample:
                    sample(g, field + delta(now['vertb'], before['vertb']), held)
                if delta(now['vertb'], before['vertb']) >= requested:
                    break
            g.cmd('delete')
            elapsed = delta(now['vertb'], before['vertb'])
        else:
            left, step = requested, int(os.environ.get('STEP', '6000'))
            while left:
                n = min(left, step, 6000)
                controls.fields(n)
                left -= n
                if sample:
                    sample(g, field + requested - left, held)
            now, elapsed = snapshot(g), requested
        field += elapsed
        records.append(dict(requested_fields=requested, fields=elapsed, held=held,
                            frames=delta(now['frames'], before['frames'])))
        for event in held:
            controls.button(event, False)
    return field, records, cadence


def prepare_route():
    name, after, load, segments = routes.selected()
    if load is not None:
        os.environ.setdefault('SAVES', 'tmp/saves')
    return name, after, load, segments


def run(per_frame):
    name, after, load, segments = prepare_route()
    boot_timeout, run_timeout = timeouts()
    inputs = []
    with session(boot_timeout) as (g, meta):
        with deadline(run_timeout, 'route'):
            lead = routes.start(g, Input(g, log=inputs.append), after, load)
            start = snapshot(g)
            fields, records, cadence = run_route(g, segments, inputs, per_frame, run_timeout)
            end = snapshot(g)
    frames = delta(end['frames'], start['frames'])
    if frames == 0:
        raise RuntimeError('the route published no frames')
    return dict(meta, route=name, after_opening=after, lead_fields=lead, load=load,
                segments=segments, per_frame=per_frame,
                run_timeout=run_timeout, fields=fields, frames=frames,
                fps=frames * meta['field_rate'] / fields, start=start, end=end,
                segment_records=records, cadence=cadence, input=inputs)


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    output = output_path(args.output)
    result = run(os.environ.get('PER_FRAME') == '1')
    with output.open('x') as f:
        json.dump(result, f, indent=1)
        f.write('\n')
    print(f'{result["setup"]} {result["route"]}: {result["frames"]} frames / '
          f'{result["fields"]} fields, {result["fps"]:.2f} fps; segments '
          + ' '.join(str(s['frames']) for s in result['segment_records']))
    if result['cadence']:
        c = [s['fields'] for s in result['cadence'][1:]]
        print(f'{len(c)} intervals: {min(c)}..{max(c)} fields/frame, mean {sum(c) / len(c):.3f}')
    print('wrote', output)


if __name__ == '__main__':
    try:
        main()
    except (TimeoutError, RuntimeError, ValueError) as error:
        sys.exit(f'fps: {error}')
