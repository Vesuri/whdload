#!/usr/bin/env python3
"""Does each presentation frame leave the game's state as it found it? (P1, VERIFY.)

  SLAVE=tmp/build/verify/Damocles.Slave WHD_ARGS="CUSTOM5=1" AMIGA_SETUP=a1200-060 \\
      ROUTE=walk python3 tools/presentation_check.py tmp/p1/check.json

Runs the route like fps.py and stops at the VERIFY slave's markers around each
presentation (_verify_before, _verify_after: 'DMBEFORE', 'DMAFTER!'), hashing chip
$C0..$5FFFF each time (after Mercenary 3's presentation_check.py). Masked: the display
state the presentation draws (DISPLAY: pointers, copper colours, the drawing list) and what the interrupt handlers write meanwhile (IRQ,
from tools/write_audit.py --irq). Any other byte that differs is missing from the slave's
_restore_ranges; the run stops at the first (KEEP_GOING=1 to go on), MAX_RESTORES caps it.
With the renderer in fast memory (S3/F2, 'DMRENDER': its base and size in the slave) the
copies and the state they hold are hashed too; a difference there is reported by its
offset in the area ('render+OFFSET'; tools/relocation.py's tables give the block). With
F5 the translated blocks are mapped through translate-f5.i, and the moved scratch is
hashed in its fast copy too ('data+OFFSET', its chip address).
"""
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

import _amigaxdev  # noqa: F401
from amigaxdev.input import Input

import addresses as A
import relocation
import routes
from fps import prepare_route
from route_profile import slave_code
from route_runtime import deadline, delta, long, output_path, session, timeouts, word

START, END = 0xc0, 0x60000
DATA = (0x340, 0x5e40)              # F5's moved scratch (translate.MOVED's span)
DISPLAY = [(0x7c16, 0x7c1c), (0x8ed4, 0x9052), (0x42c00, 0x42c04)]
IRQ = [(0x62ea, 0x636a), (0x787a, 0x787c), (0x7886, 0x7888), (0x793c, 0x7940),
       (0x7b98, 0x7b9e), (0x7ba0, 0x7ba4), (0x7be6, 0x7be8), (0x7bf6, 0x7bfa),
       (0x7c0c, 0x7c0e), (0x7e1a, 0x7e1c), (0x4b394, 0x4b398), (0x516ca, 0x516ce),
       (0x51846, 0x51848), (0x51ba0, 0x51ba5), (0x51d18, 0x51d1e), (0x51d22, 0x51d24)]


def run(path):
    output = output_path(path)
    code = slave_code(os.environ['SLAVE'])
    markers = [code.find(x) - 4 for x in (b'DMBEFORE', b'DMAFTER!')]
    if min(markers) < 0:
        raise ValueError('needs the VERIFY slave (presentation markers)')
    count_offset = code.index(b'DMPUB001') + 8
    render_offset = code.find(b'DMRENDER')
    name, after, load, segments = prepare_route()
    boot_timeout, run_timeout = timeouts()
    mask = bytearray(b'\1') * (END - START)
    for a, b in DISPLAY + IRQ:
        mask[a - START:b - START] = bytes(b - a)

    def where(i):
        if i < END - START:
            return f'{START + i:#x}'
        i -= END - START
        if i < render[1]:
            return f'render+{i:#x}'
        return f'data+{i - render[1] + DATA[0]:#x}'

    def digest(data):
        return hashlib.sha256(bytes(x if m else 0 for x, m in zip(data, mask))).hexdigest()

    records, inputs = [], []
    with session(boot_timeout) as (g, meta), deadline(run_timeout, 'presentation check'):
        if not hasattr(g, 'publication_counter'):
            raise ValueError('presentations (Custom1 bits 4 and 14) are not enabled')
        base = g.publication_counter - count_offset
        render, data = (0, 0), None
        custom1 = relocation.effective_custom1()
        if render_offset >= 0:
            at = base + render_offset + 8
            render = (long(g, at), long(g, at + 4))
            if render[0] and custom1 & 1 << 20:
                import translate                    # F5's layout
                hot, f5render, f5data = translate.areas()
                data = render[0] - f5render + f5data
        before, after_mark = [base + x for x in markers]
        controls = Input(g, log=inputs.append)
        routes.start(g, controls, after, load)
        origin = word(g, A.VERTB)
        bounds, total = [], 0
        for fields, held in segments:
            total += fields
            bounds.append((total, held))
        with tempfile.TemporaryDirectory(prefix='presentation-', dir='tmp') as temp:
            dump = Path(temp) / 'image.bin'

            data_base = data

            def read():
                dump.unlink(missing_ok=True)
                g.cmd(f'dump binary memory {os.path.relpath(dump)} {START:#x} {END:#x}')
                data = dump.read_bytes()
                if len(data) != END - START:
                    raise RuntimeError('short dump')
                if render[0]:
                    dump.unlink(missing_ok=True)
                    g.cmd(f'dump binary memory {os.path.relpath(dump)} {render[0]:#x} '
                          f'{render[0] + render[1]:#x}')
                    extra = dump.read_bytes()
                    if len(extra) != render[1]:
                        raise RuntimeError('short render dump')
                    data += extra
                if data_base is not None:
                    dump.unlink(missing_ok=True)
                    g.cmd(f'dump binary memory {os.path.relpath(dump)} {data_base + DATA[0]:#x} '
                          f'{data_base + DATA[1]:#x}')
                    extra = dump.read_bytes()
                    if len(extra) != DATA[1] - DATA[0]:
                        raise RuntimeError('short data dump')
                    data += extra
                return data

            g.cmd(f'break *{before:#x}')
            g.cmd(f'break *{after_mark:#x}')
            g.cmd(f'break *{A.LOOP:#x}')
            saved, held, field = None, [], 0
            while True:
                reply = g.cmd('continue', timeout=run_timeout)
                if 'Breakpoint' not in reply:
                    raise RuntimeError(reply)
                pc = int(g.cmd('info registers pc').split()[1], 16)
                field = delta(word(g, A.VERTB), origin)
                if pc == before:
                    saved = read()
                elif pc == after_mark and saved is None and not records:
                    pass            # the route started inside a presentation: not seen whole
                elif pc == after_mark:
                    if saved is None:
                        raise RuntimeError('an after marker without a before marker')
                    restored = read()
                    if len(mask) < len(saved):
                        mask.extend(b'\1' * (len(saved) - len(mask)))
                        # the masked ranges that moved with the copies
                        if custom1 & 1 << 20:
                            layout = relocation.f5_layout()
                            for a, b in DISPLAY + IRQ:
                                for x in range(a, b):
                                    off = relocation.f5_render_offset(layout, x)
                                    if off is not None:
                                        mask[END - START + off] = 0
                        else:
                            for lo, hi, off in relocation.area_blocks(custom1):
                                for a, b in DISPLAY + IRQ:
                                    a, b = max(a, lo), min(b, hi)
                                    if a < b:
                                        at = END - START + off + a - lo
                                        mask[at:at + b - a] = bytes(b - a)
                    changed = [where(i) for i, (a, b, m) in
                               enumerate(zip(saved, restored, mask)) if m and a != b]
                    records.append(dict(field=field, before_sha256=digest(saved),
                                        after_sha256=digest(restored), changed=changed[:64]))
                    saved = None
                    if changed and not os.environ.get('KEEP_GOING'):
                        break
                    if len(records) >= int(os.environ.get('MAX_RESTORES', '1000000')):
                        break
                elif pc != A.LOOP:
                    raise RuntimeError(f'unexpected stop at {pc:#x}')
                if saved is None:
                    if field >= total:
                        break
                    wanted = next(h for end, h in bounds if field < end)
                    for event in held:
                        if event not in wanted:
                            controls.button(event, False)
                    for event in wanted:
                        if event not in held:
                            controls.button(event, True)
                    held = list(wanted)
            g.cmd('delete')
    passed = bool(records) and field >= total and all(not r['changed'] for r in records)
    output.write_text(json.dumps(dict(meta, route=name, segments=segments, input=inputs,
                                      fields=field, image_range=[START, END],
                                      display_exclusions=DISPLAY, interrupt_exclusions=IRQ,
                                      records=records, passed=passed), indent=1) + '\n')
    print(f'{len(records)} presentation restores, passed={passed}')
    if records and records[-1]['changed']:
        print('changed:', ' '.join(records[-1]['changed']))
    if not passed:
        raise SystemExit('presentation_check: a restore differs, or no presentation ran')


if __name__ == '__main__':
    run(sys.argv[1])
