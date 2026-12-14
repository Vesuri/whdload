#!/bin/bash
# tools/demo_run.sh INSTANCE SETUP WHD_ARGS BUILD FIELDS OUT.json
# One demo game, unattended: boot (own INSTANCE, warp, no window), the title, the table,
# the demo game from the start, FIELDS fields logged by `jws.py frames` into OUT.json and the
# chip memory at the end into OUT.chip; then quit. With BUILD=verify every run plays the
# same shots (src/enhanced.i, VERIFY), so two runs compare with tools/demo_compare.py.
set -u
cd "$(dirname "$0")/.."
. ../../common/env.sh
export INSTANCE=$1 JOY0=none WARP=1 WINDOW=none
rm -f "tmp/run/$1/.run/jws.sock"
mkdir -p tmp/prof
SETUP=$2 WHD_ARGS="$3" BUILD=$4 python3 tools/jws.py serve > "tmp/prof/serve-$1.log" 2>&1 &
for i in $(seq 60); do [ -S "tmp/run/$1/.run/jws.sock" ] && break; sleep 1; done
timeout 600 python3 tools/jws.py ingame && timeout 200 python3 tools/jws.py demo && \
  timeout 1500 python3 tools/jws.py frames "$5" "$6"
python3 tools/jws.py gdb "dump binary memory $PWD/${6%.json}.chip 0 0x80000" > /dev/null
python3 tools/jws.py quit
