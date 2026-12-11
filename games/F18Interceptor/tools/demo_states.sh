#!/bin/bash
# [WHD='...'] tools/demo_states.sh INSTANCE BUILD [NAME]
#
# The demo's state snapshots (f18.py snap: hunks 2, 71, 72) at the main loop's swap call:
# every frame from $100 to $11f, then two consecutive frames every 16 to about $320, so two
# runs always share a frame counter. On the a1200-040 with an instant blitter and the game's
# limiter in place, so every build runs the same frames at the same times. Output:
# tmp/states/NAME (default BUILD). Compare with tools/statecmp.py. Run `make build
# BUILD=...` first. WHD replaces the WHDLoad arguments (default CUSTOM3=1 CACHE:
# JOTD's 2.0, BUILD=shipped, unregulated; the 3.0b builds have no CUSTOM3 and always regulate). PIC=1 also
# saves each drawn picture (f18.py drawn) as NAME.pic beside it; compare with tools/piccmp.py.
set -u
I=$1 B=$2 N=${3:-$2}
cd "$(dirname "$0")/.."
. ../../common/env.sh
export INSTANCE=$I
D=tmp/states/$N
rm -rf "$D"; mkdir -p "$D" tmp/logs
rm -f "tmp/run/$I/.run/f18.sock"
SETUP=a1200-040 WARP=1 WINDOW=none BUILD=$B NOBUILD=1 WHD_ARGS="${WHD:-CUSTOM3=1 CACHE}" \
  EXTRA_ARGS='--uae_immediate_blits=true --uae_waiting_blits=disabled' \
  python3 tools/f18.py serve > "tmp/logs/serve-$I.log" 2>&1 &
f() { python3 tools/f18.py "$@"; }
for t in $(seq 120); do [ -S "tmp/run/$I/.run/f18.sock" ] && break; sleep 1; done
f wait 2 >/dev/null; f gdb "monitor fields ${BOOTF:-700}" >/dev/null; f menu >/dev/null; f hunks >/dev/null
f toframe 0x100 | grep stuck && { f quit >/dev/null; exit 1; }; f frames 1 >/dev/null
s() { f snap "$1.bin" >/dev/null; [ -n "${PIC:-}" ] && f drawn "$1.pic" >/dev/null; return 0; }
for n in $(seq 32); do s "$D/a$(printf %03d "$n")"; f frames 1 >/dev/null; done
for n in $(seq 32); do
  f frames 15 >/dev/null; s "$D/b$(printf %03d "$n")"
  f frames 1 >/dev/null; s "$D/c$(printf %03d "$n")"
done
f quit >/dev/null
echo "$N: $(ls "$D" | grep -c bin | tr -d ' ') snapshots in $D"
