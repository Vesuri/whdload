"""The original disk without WHDLoad (tools/floppy.sh), served like tools/warhead.py.

    INSTANCE=floppy python3 tools/floppy.py serve
    python3 tools/floppy.py shot tmp/shots/f.png
"""
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import warhead  # noqa: E402
from amigaxdev.gdbserve import Server  # noqa: E402

instance = os.environ.get('INSTANCE') or 'floppy'
root = HERE.parent
server = Server('floppy', root=str(root), run_script=str(HERE / 'floppy.sh'),
                run_dir=f'tmp/run/{instance}/.run', commands=warhead.server.commands)
if __name__ == '__main__':
    server.main(sys.argv[1:])
