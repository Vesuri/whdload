"""Ghidra project and decompiled C for the relocated image (tools/image.py, at $400000).

  python3 tools/decompile.py import             tmp/ghidra/f18.gpr: raw 68020 import of
                                                tmp/image.bin, seeded with every function start
                                                (tools/prof.py) and named library stubs, analysed
  python3 tools/decompile.py export START END   tmp/ghidra/dec_<START>_<END>.c for the functions
                                                whose entry (PatchSeg offset, hex) is in [START, END]

Ghidra addresses are $400000 + PatchSeg offset. GHIDRA_HOME overrides the newest
~/.local/share/ghidra/ghidra_*_PUBLIC; JAVA_HOME defaults to Homebrew's openjdk@21. Decompiled C is a hypothesis; the listing and
traces are the evidence.
"""
import glob
import os
import struct
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import image  # noqa: E402
import prof  # noqa: E402
from f18 import ROOT  # noqa: E402

GH = ROOT / 'tmp/ghidra'
LIBS = {0x0a378: 'exec', 0x0a37c: 'dos', 0x0a77a: 'graphics', 0x0a6b8: 'intuition'}
NAMES = {0x7dd0: 'main', 0x7ee6: 'main_loop', 0x1124: 'frame', 0x827c: 'frame_swap',
         0x24038: 'select_back_buffer', 0x92de: 'vbl_server', 0x8e54: 'get_systime',
         0xfbcc: 'draw_objects', 0x1f19c: 'draw_ground'}


def fd_names(lib):
    share = os.environ.get('AMIGA_SHARE') or os.path.expanduser('~/.local/share/amiga')
    fd = glob.glob(f'{share}/ndk/FD/{lib}_lib.fd')[0]
    names, off = {}, -30
    for line in open(fd, errors='replace'):
        line = line.strip()
        if line.startswith('##bias'):
            off = -int(line.split()[1])
        elif line.startswith('##') or not line or line.startswith('*'):
            continue
        elif '(' in line:
            names[off] = line.split('(')[0]
            off -= 6
    return names


def seed():
    img = image.IMAGE.read_bytes() if image.IMAGE.exists() else (image.build(), image.IMAGE.read_bytes())[1]
    lvo = {lib: fd_names(lib) for lib in set(LIBS.values())}
    names = dict(NAMES)
    for i in range(0, len(img) - 16, 2):
        # move.l a6,-(sp); movea.l BASE.l,a6; ... jsr LVO(a6) within 12 bytes
        if img[i:i + 4] == b'\x2f\x0e\x2c\x79':
            base = struct.unpack_from('>I', img, i + 4)[0] - image.BASE
            for k in range(i + 8, i + 20, 2):
                if img[k:k + 2] == b'\x4e\xae' and base in LIBS:
                    n = lvo[LIBS[base]].get(struct.unpack_from('>h', img, k + 2)[0])
                    if n:
                        names.setdefault(i, f'{LIBS[base]}_{n}')
                    break
    GH.mkdir(parents=True, exist_ok=True)
    with open(GH / 'functions.txt', 'w') as f:
        for s in prof.function_starts():
            f.write(f'{image.BASE + s:x}' + (f' {names[s]}' if s in names else '') + '\n')
        for s, n in names.items():
            f.write(f'{image.BASE + s:x} {n}\n')
    return len(names)


def headless(*args):
    home = os.environ.get('GHIDRA_HOME') or sorted(
        glob.glob(os.path.expanduser('~/.local/share/ghidra/ghidra_*_PUBLIC')))[-1]
    env = dict(os.environ)
    if not env.get('JAVA_HOME'):
        # analyzeHeadless needs a JDK; macOS's /usr/bin/java is only a stub.
        r = subprocess.run(['brew', '--prefix', 'openjdk@21'], capture_output=True, text=True)
        jdk = Path(r.stdout.strip()) / 'libexec/openjdk.jdk/Contents/Home'
        if r.returncode == 0 and jdk.is_dir():
            env['JAVA_HOME'] = str(jdk)
    scripts = f"{ROOT / 'tools/ghidra'};{env.get('AMIGA_GHIDRA_SCRIPTS', '')}"
    cmd = [f'{home}/support/analyzeHeadless', str(GH), 'f18', *args, '-scriptPath', scripts]
    r = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True)
    log = GH / 'headless.log'
    log.write_text(r.stdout + r.stderr)
    tail = [l for l in (r.stdout + r.stderr).split('\n') if 'F18Seed' in l or 'decompiled' in l
            or 'ERROR' in l or 'Exception' in l]
    print('\n'.join(tail[-15:]))
    if r.returncode:
        sys.exit(f'analyzeHeadless failed ({r.returncode}); see {log}')


def main(argv):
    if argv[:1] == ['import']:
        print(f'{seed()} named functions')
        headless('-import', str(image.IMAGE), '-overwrite', '-loader', 'BinaryLoader',
                 '-loader-baseAddr', hex(image.BASE), '-processor', '68000:BE:32:MC68020',
                 '-preScript', 'F18Seed.java', str(GH / 'functions.txt'))
    elif argv[:1] == ['export']:
        lo, hi = (int(a, 16) for a in argv[1:3])
        out = GH / f'dec_{lo:05x}_{hi:05x}.c'
        headless('-process', 'image.bin', '-noanalysis', '-postScript', 'ExportDecompiled.java',
                 str(out), hex(image.BASE + lo), hex(image.BASE + hi), '60')
        print(out)
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
