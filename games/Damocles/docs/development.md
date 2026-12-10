# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins three archives, all installed by `make unpack`:

| Archive | Drawer under `tmp/game/` | What |
|---|---|---|
| `Mercenary2.lha` | `Mercenary2-install` | Graham's v1.3 install package from whdload.de: the slave, the Install script (RawDIC with `Mercenary2.islave`, saved games with `Mercenary2save.islave`), the ReadMe; no source. `make dist` repacks it |
| `Damocles_v1.3_0643.lha` | `Damocles` | the Retroplay install: `Disk.1` (485376 bytes) and the same slave; variant `Damocles` |
| `Damocles_v1.3_NTSC_1192.lha` | `DamoclesNTSC` | the Retroplay NTSC install: a different `Disk.1` of the same size and the same slave; variant `DamoclesNTSC` (boots with `NTSC=1`) |

The three slaves are the same file (SHA-256
`315acd5f21d3651c812e994de1442e7df23e3826454664a559bfedc74434396e`, 1204 bytes). The two
`Disk.1` images differ in about 11600 bytes, most of them at image offsets $6d000-$71fff
(inside the game image), a few in the title picture; the slave's patches suit both, and
both boot into the game. What the differences are has not been looked at.

## The build

The v1.3 slave shipped without source. `src/original/Damocles.s` is a reconstruction from
its disassembly that builds it byte for byte (commit "Reconstruct the Damocles slave
source"): the labels and comments are new, the instructions are the slave's. It needs
`-no-opt` (it keeps `move.l #1,d0`). It is the `Damocles-original` variant, and
`make original` (part of `make check`) compares it with the installed slave.
`src/Damocles.s` is the performance slave built from it; `Damocles` and `DamoclesNTSC`
build the same bytes (`release/slaves.sha256`). Slaves can have no relocations: the slave
stores its own addresses into the game with `lea label(pc)` first, never an absolute label.
`make slave verify original check` before each commit.

## Driving it

`make serve WARP=1 WINDOW=none INSTANCE=<name> FSUAE="$FSUAE_ARM" &` (or
`python3 tools/damocles.py serve` with the same variables), then
`python3 tools/damocles.py <command>` with the same `INSTANCE` once the log says
`serving on`. `stop` and `cont` pause and resume, `gdb 'monitor fields N'` runs N fields
while stopped, `gdb 'monitor key 5f 1'` presses a raw key (`0` releases it),
`gdb 'monitor input JOY2_UP 1'` holds a joystick direction, `shot FILE` takes a
screenshot, and `gdb 'x/1xh 0x7a0c'` reads a word (`tools/addresses.py` names them).

What the game does from the slave's entry (`$59472`): a 601-frame intro (stars, "Good
morning"), then the opening replay, an autopilot flight from the Gamma system to Eris
that lands at the Capital City spaceport. The game takes no keys and no joystick until it
lands (field 6,896 on the A500, 4,131 on the a1200-fast). In play, HELP opens the menu (F1
save, F2 load, F10 quit), a digit picks the slot and Return confirms. WHDLoad writes saved
games (`Mercenary2.save0..9` on the run's game drive) when it quits (its write cache), so
quit with Backspace before copying one out of `tmp/run/<instance>/.run/dh1/`. B at the
start says the ship is not refitted: vehicles and space flight in play need progress.

## The harness

`tools/` drives routes on its own emulator: each tool boots with `INSTANCE=route` unless
`INSTANCE` is given (never `default`), stops at the entry, runs, and stops only that
emulator. `AMIGA_SETUP` (default `a1200-fast`), `SLAVE` (default the shipped slave; a path
runs another build), `WHD_ARGS`, `VARIANT` and `SAVES` (a directory of saved games for the
game drive, default `tmp/saves` when a route loads one) choose the run. `ROUTE` picks a
route from `tools/routes.py`:

| Route | What |
|---|---|
| `opening` | the entry to the landing and 40 passes on: the intro, 220 space passes, 987 surface-flight passes |
| `walk` | from the landing: stand, walk forward, turn right, stand (500 fields) |

`ROUTE='100:,150:JOY2_UP'` runs custom segments after the landing, and `LOAD=n` loads a
saved game there first.

```sh
AMIGA_SETUP=a500 ROUTE=walk python3 tools/fps.py tmp/fps/a500-walk.json
AMIGA_SETUP=a500 ROUTE=walk python3 tools/sim_speed.py tmp/sim/a500-walk.json
python3 tools/sim_speed.py --compare tmp/sim/a500-walk.json tmp/sim/a1200-fast-walk.json
AMIGA_SETUP=a500 python3 tools/replay_trace.py tmp/replay/a500.json
python3 tools/replay_trace.py --compare tmp/replay/a500.json tmp/replay/other.json
```

On the shipped slave: the walk route publishes 45 frames on the A500 (4.50 fps) on every
run, and the opening replay is identical pass for pass on the A500 and the a1200-fast. A
route that starts at the landing takes about 35 s of host time on the A500 (the opening is
most of it). `make check` runs the offline tests (`tools/test_*.py`).

Profiles and audits (68000 and 68020 machines only; a kept trace is about 6 MB a field, so
trace a piece at a time and delete the chunks after the audit):

```sh
KEEP_TRACE=1 ROUTE=walk python3 tools/route_profile.py tmp/prof/walk       # report.txt
KEEP_TRACE=1 OPENING=1000-1500 python3 tools/route_profile.py tmp/prof/o1  # opening fields
python3 tools/bus_audit.py tmp/prof/walk           # where the CPU's chip-bus time goes
python3 tools/write_audit.py tmp/prof/walk         # stores into the code area
python3 tools/write_audit.py --static              # absolute stores no traced route ran
python3 tools/write_audit.py --window tmp/prof/walk  # what the walking path's drawing stores
python3 tools/write_audit.py --irq tmp/prof/walk     # what the interrupt handlers store
SKIP=57f60,546c6,4feea python3 tools/write_audit.py --window 0x59824 0x5991e tmp/prof/o2
                     # the vehicle path's drawing, without the logic it calls (P4)
```

With presentations (VERIFY, `Custom1` bits 4 and 14, P4 adds bit 12: 16830744), `fps.py` and `sim_speed.py` count
publications through VERIFY's counter (found at the entry behind the `jsr` at `$59A56`;
`frame_counter` in the result says which), as `$7AE8` then counts logic passes only.
`presentation_check.py` hashes chip memory before and after every presentation of a route
and fails on any byte the restore set missed:

```sh
SLAVE=tmp/build/verify/Damocles.Slave WHD_ARGS="CUSTOM5=0 CUSTOM1=16826648 CACHE" \
  AMIGA_SETUP=a1200-060 ROUTE=walk python3 tools/presentation_check.py tmp/p1/check.json
```

`ROUTE=opening` checks the flight (space and surface). For walking, the `a1200-060` is the
only emulated machine with spare fields before the speed steps; in the opening's flight
the 68040 has them too.

The renderer's relocation tables (S3, F2, F3) are generated from the game image; run it
after changing a block, a pointer table or the slave's calls into game code:

```sh
python3 tools/relocation.py            # src/renderer-relocs.i, renderer-f2.i, data-f3.i
python3 tools/relocation.py --report   # every operand, entry and note, for review
```

It decodes the program from the entry, the code pointers it loads, the listed pointer
tables and the routines entered through low-word tables, and refuses what a copy at the
original length cannot keep. With S3/F2, `presentation_check.py` also hashes the render
area (its interrupt and display masks follow the tables).

F4's log conversion is checked against the original for every input, under Unicorn
(about 2.5 minutes on all cores; `--quick` tests 1 in 257):

```sh
python3 tools/log_harness.py
```

The traced write audits add their executed instruction bytes to `tmp/prof/executed.json`,
which `--static` uses to tell code from data.

## Mercenary 3 address map

`tools/m3map.py` aligns this game's image with Mercenary 3's. Every plan step uses it to
find the Damocles counterparts of the Mercenary 3 slave's sites ([comparison](comparison.md)).
It reads both installed `Disk.1` images, checking their SHA-256: this game's, and
`games/Mercenary3`'s, which needs `make unpack` there. It also reads Mercenary 3's `src/`.

```sh
. ../../common/env.sh
python3 tools/m3map.py build          # tmp/m3map/ (a few seconds)
python3 tools/m3map.py check          # the 20 anchors: the Damocles slave's own patch sites
python3 tools/m3map.py map 5a7a8 d:5e840 7122   # M3 chip address, d: for an M3 Disk.1 offset
python3 tools/m3map.py rmap 599d0     # Damocles chip address back to M3
python3 tools/m3map.py list 5a390 10  # the paired listing around an M3 address
python3 tools/m3map.py sites _presentgate        # every address one M3 slave label names
```

`map` says how it found each address: `code` (the paired instruction, with how many of
the next six are paired and byte-identical), `branch-target` or `operand` (votes from the
paired code), or `identical-run`. Variables and data map only through operands and
identical runs. The disassembly is a linear sweep, which can lose the instruction
boundary after data (as at Mercenary 3 `$56C6C`). Confirm a site with `list` before
patching it.
