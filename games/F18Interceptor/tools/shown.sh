#!/bin/bash
# tools/shown.sh INSTANCE SETUP BUILD 'WHD_ARGS' 'EXTRA_ARGS' FRAME...
#
# Pictures shown per field in the demo's scenes: at each frame counter FRAME (hex), of the
# next 200 fields (FIELDS), those that showed a new picture (f18.py shown: the enhanced build counts
# copper list changes in the VBL; the in-between frames count, a frame shown twice does
# not), and the ticks with the fields per tick (7). MENU=N picks the SELECT screen's key (1 default; 2 free flight, 3 the manoeuvres' demo). CMD=sect instead prints the sect build's lines per section of the frame (f18.py
# sect). Run `make build BUILD=...` first.
set -u
I=$1 S=$2 B=$3 W=$4 X=$5; shift 5
cd "$(dirname "$0")/.."
. ../../common/env.sh
export INSTANCE=$I
mkdir -p tmp/logs
rm -f "tmp/run/$I/.run/f18.sock"
SETUP=$S WARP=1 WINDOW=none BUILD=$B NOBUILD=1 WHD_ARGS="$W" EXTRA_ARGS="$X" \
  python3 tools/f18.py serve > "tmp/logs/serve-$I.log" 2>&1 &
f() { python3 tools/f18.py "$@"; }
for t in $(seq 120); do [ -S "tmp/run/$I/.run/f18.sock" ] && break; sleep 1; done
f wait 2 >/dev/null; f gdb "monitor fields ${BOOTF:-700}" >/dev/null; f menu ${MENU:-1} >/dev/null; f hunks >/dev/null
for fr in "$@"; do f toframe "$fr" | grep stuck && break; echo "$fr $(f ${CMD:-shown} ${FIELDS:-200})"; done
f quit >/dev/null
