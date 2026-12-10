#!/bin/bash
# tools/floppy.sh: boot the original game from a copy of Disk.1 on an A500 (Kickstart 1.3,
# 512 KB chip, 512 KB slow), without WHDLoad: the reference for what the slave changes.
# INSTANCE (default floppy) names the run directory; DEBUG, WARP, WINDOW, SOUND and the other
# launcher options apply. tools/floppy.py serve drives it like tools/warhead.py.
set -e
GAME_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$GAME_ROOT/../../common/env.sh"
RUN_ROOT="$GAME_ROOT/tmp/run/${INSTANCE:-floppy}"
mkdir -p "$RUN_ROOT"
cd "$RUN_ROOT"
cp "$GAME_ROOT/tmp/game/Warhead/Disk.1" disk.adf
chmod u+w disk.adf
FSUAE_RUN=.run
. "$FSUAE_COMMON"
fsuae_prepare
AMIGA_MODEL=A500 CPU=68000 CHIP_KB=512 FAST_KB=0 SLOW_KB=512 KICKSTART="$KICK13"
export FSUAE_TITLE="Warhead floppy${INSTANCE:+ ($INSTANCE)} · port $DEBUG_PORT"
fsuae_options
fsuae_launch --floppy_drive_0="$PWD/disk.adf" --state_dir="$FSUAE_RUN/state"
