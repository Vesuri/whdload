#!/bin/bash
# tools/bench.sh SETUP [WHD_ARGS...]: boot SETUP in its own instance (bench-SETUP), drive the
# route into space (tools/warhead.py route), print the frame rate over 250 fields and save a
# screenshot to tmp/shots/bench-SETUP.png. ROUTE=station times the station close up instead; KEYS="w" taps keys first (the PACEW
# test build times at one field per frame while the weapons headup is on).
# Run options (SLAVE, BUILD, ...) come from the environment. Run at most two at once.
set -e
cd "$(dirname "$0")/.."
. ../../common/env.sh
SETUP_NAME=$1; shift
export SETUP=$SETUP_NAME WHD_ARGS="$*" INSTANCE=${INSTANCE:-bench-$(echo "$SETUP_NAME" | tr ".+" "_p")} WARP=1 WINDOW=none
# Stop where the slave starts the boot program, so the route counts its fields from the same
# point however long the host takes to send it (the emulator would run on at warp meanwhile).
export BOOT_BREAK=${BOOT_BREAK:-0x175a}
mkdir -p tmp/shots tmp/logs
log=tmp/logs/serve-$INSTANCE.log
python3 tools/warhead.py serve > "$log" 2>&1 &
for i in $(seq 90); do grep -q "serving on" "$log" && break; sleep 1; done
grep -q "serving on" "$log" || { cat "$log"; exit 1; }
T() { python3 tools/warhead.py "$@"; }
T "${ROUTE:-route}" "tmp/shots/bench-$INSTANCE.png"
if [ -n "$KEYS" ]; then T key $KEYS > /dev/null; T fields 50 > /dev/null; fi
echo "$SETUP_NAME ${WHD_ARGS:-(no args)}: $(T fps 250)"
if [ -n "$PROFILE" ]; then T profile 50 "$PROFILE" > /dev/null; fi
T shot "tmp/shots/bench-$INSTANCE-end.png" > /dev/null
T quit > /dev/null
