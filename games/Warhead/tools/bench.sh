#!/bin/bash
# tools/bench.sh SETUP [WHD_ARGS...]: boot SETUP in its own instance (bench-SETUP), drive the
# route into space (tools/warhead.py route), print the frame rate over 250 fields and save a
# screenshot to tmp/shots/bench-SETUP.png. Run options (SLAVE, BUILD, ...) come from the
# environment. Run at most two at once.
set -e
cd "$(dirname "$0")/.."
. ../../common/env.sh
SETUP_NAME=$1; shift
export SETUP=$SETUP_NAME WHD_ARGS="$*" INSTANCE=${INSTANCE:-bench-$SETUP_NAME} WARP=1 WINDOW=none
mkdir -p tmp/shots tmp/logs
log=tmp/logs/serve-$INSTANCE.log
python3 tools/warhead.py serve > "$log" 2>&1 &
for i in $(seq 90); do grep -q "serving on" "$log" && break; sleep 1; done
grep -q "serving on" "$log" || { cat "$log"; exit 1; }
T() { python3 tools/warhead.py "$@"; }
T route "tmp/shots/bench-$INSTANCE.png" > /dev/null
echo "$SETUP_NAME ${WHD_ARGS:-(no args)}: $(T fps 250)"
T quit > /dev/null
