#!/bin/bash
# tools/fieldrate.sh INSTANCE SETUP BUILD 'WHD_ARGS' ['EXTRA_ARGS']
#
# Fields per frame in the demo's scenes: the VBL's field counter at the swap call at frame
# counters $10, $40, ... $280 (internals.md, "Measurements"), each interval's average and
# the whole run's. Run `make build BUILD=...` first.
set -u
I=$1 S=$2 B=$3 W=$4 X=${5:-}
cd "$(dirname "$0")/.."
. ../../common/env.sh
export INSTANCE=$I
mkdir -p tmp/logs
rm -f "tmp/run/$I/.run/f18.sock"
SETUP=$S WARP=1 WINDOW=none BUILD=$B NOBUILD=1 WHD_ARGS="$W" EXTRA_ARGS="$X" \
  python3 tools/f18.py serve > "tmp/logs/serve-$I.log" 2>&1 &
f() { python3 tools/f18.py "$@"; }
for t in $(seq 120); do [ -S "tmp/run/$I/.run/f18.sock" ] && break; sleep 1; done
f wait 2 >/dev/null; f gdb "monitor fields ${BOOTF:-700}" >/dev/null; f menu >/dev/null; f hunks >/dev/null
for n in 0x10 0x40 0x80 0xc0 0x100 0x140 0x180 0x1c0 0x200 0x240 0x280; do
  f toframe $n | grep stuck && break; f frames 1 | grep '|' | tail -1
done | python3 -c '
import sys
r = [[int(x, 16) for x in l.split("|")] for l in sys.stdin]
for (a, b), (c, d) in zip(r, r[1:]):
    print("$%03x-$%03x %.2f" % (b, d, (c - a) / (d - b)))
print("all %.2f (%.1f fps PAL)" % ((r[-1][0] - r[0][0]) / (r[-1][1] - r[0][1]),
      50 * (r[-1][1] - r[0][1]) / (r[-1][0] - r[0][0])))
'
f quit >/dev/null
