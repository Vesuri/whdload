#!/usr/bin/env python3
"""Drive Damocles in FS-UAE through the Barto gdb stub (common/tools/game_server.py).

  python3 tools/damocles.py serve          boot (common/run.sh DEBUG=1), attach gdb, run; listen
  python3 tools/damocles.py <command...>   send one command to the running server, print the reply

`serve` takes common/run.sh's options from the environment (`make serve` passes them): it
builds and boots the release slave, SLAVE=original boots the shipped one, SLAVE=path any
other, SAVES=dir puts saved games on the game drive (game.sh). Always give INSTANCE=.
Commands are the shared server's (AmigaXDev amigaxdev.gdbserve): stop, cont, gdb <text>,
shot <png>, profile <fields> <bin>, wait <s>, until <addr>, quit. With the native FS-UAE,
`gdb monitor key|input|fields ...` presses keys, holds joystick events and runs fields.
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'common/tools'))
from game_server import game_server  # noqa: E402

server = game_server('damocles',
                     profile_window=not os.environ.get('FSUAE', '').endswith('fs-uae-arm/fs-uae'))

if __name__ == '__main__':
    server.main(sys.argv[1:])
