"""Compare demo games logged by `jws.py frames` (tools/demo_run.sh).

    python3 tools/demo_compare.py A.json [B.json ...]

For each log: the frame rate, the shots (the record count each time it changes: the shots
played, and the computer player's tries while it computes them), and the camera's resting
views (unchanged for 8 fields or more) with the fields from leaving one to reaching the
next: a camera move, the TV camera following a shot. Two VERIFY runs play the same shots,
so the rests line up; with Enhanced framerate the fields between them are the same at any
frame rate.
"""
import json
import sys


def load(path):
    rec = json.load(open(path))['fields']
    shots = [b['records'] for a, b in zip(rec, rec[1:]) if b['records'] != a['records'] and b['records']]
    rests, i = [], 0
    while i < len(rec):
        j = i
        while j + 1 < len(rec) and rec[j + 1]['camera'] == rec[i]['camera']:
            j += 1
        if j - i >= 8:
            rests.append((i, j, tuple(rec[i]['camera'])))
        i = j + 1
    return shots, rests, 50 * sum(x['swap'] for x in rec) / len(rec)


def main(paths):
    for path in paths:
        shots, rests, fps = load(path)
        print(f'{path}: {fps:.1f} fps; shot records {" ".join(map(str, shots))}')
        for (_, a1, c0), (b0, _, c1) in zip(rests, rests[1:]):
            print(f'  rest {" ".join(map(str, c0))} until {a1}: {b0 - a1} fields to {" ".join(map(str, c1))}')


if __name__ == '__main__':
    main(sys.argv[1:])
