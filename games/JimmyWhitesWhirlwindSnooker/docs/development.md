# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them. The
Retroplay archive is user-supplied (the root `try/`), not downloaded.

| Archive | Unpacks to | What |
|---|---|---|
| `JimmyWhitesWhirlwindSnooke.lha` (whdload.de) | `tmp/game/JimmyWhiteSnookerInstall` | the install package: slave, imagers, ReadMe, icons, `source/` |
| `JimmyWhitesWhirlwindSnooker_v2.2_2466.lha` | `tmp/game/JimmyWhitesSnooker` | the installed game (SPS 2466, the slave's version 2, Beau Jolly): `data/Main` (RNC-packed) |

Both carry the same slave (4116 bytes) and ReadMe. Saved games and scores go to
`data/SaveDat.6CA` and `data/SaveDat.6B4`.

## The SaveDat files

The slave includes `SaveDat.6CA.RNC` and `SaveDat.6B4.RNC`: the game's initial saved-game and
score tracks (disk tracks 156 and 158), RNC-packed, which it writes when there is no save
file yet or the player re-initialises one. They are game bytes, so they are not tracked.
`game.sh`'s `game_build` copies them from the unpacked install package
(`tmp/game/JimmyWhiteSnookerInstall/source/`) into the ignored `tmp/include` (`INCLUDES`),
each checked against the SHA-256 in `game.sh`; `make unpack` must have run first.
`release.json` keeps them in the release's source drawer as shipped.

## The build against the shipped slave

The imported source (commit 00bbea6c) builds byte-identical to the shipped 2.2 with the
shipped date string; 3.0b's `DECL_VERSION` no longer has JOTD's `DATETIME` switch, so check
it from that commit:

```sh
. ../../common/env.sh; make build      # make build copies the SaveDat files to tmp/include
mkdir -p tmp/shipped && git show 00bbea6c:./src/JimmyWhiteSnookerHD.s > tmp/shipped/JimmyWhiteSnookerHD.s
printf '(26-jun-2022  16:51:42)' > tmp/datetime
vasmm68k_mot -m68000 -pic -x -devpac -Fhunkexe -nosym -DDATETIME -Itmp -Itmp/include \
  -I$AMIGA_INCLUDE -I$WHDLOAD/Include -I$WHDLOAD/Src/sources -I$NDK \
  -o tmp/shipped/JimmyWhitesSnooker.Slave tmp/shipped/JimmyWhiteSnookerHD.s
cmp tmp/shipped/JimmyWhitesSnooker.Slave tmp/game/JimmyWhitesSnooker/JimmyWhitesSnooker.slave
```

## Running

`SETUP=a500` (the default) and `a1200` (`SETUPS`). Both reach the title sequence (Jimmy
White's signature, then demonstration shots on the 3D table) within 15 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 15'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.2.

## Driving and measuring

`tools/jws.py` is the shared server with the game's commands (its docstring lists them). Each
command stops the CPU and leaves it stopped. To the trick shot table and the camera route, on
the user's setup (keep `JOY0=none`: the host mouse would move the pointer):

```sh
export INSTANCE=jw JOY0=none WARP=1 WINDOW=back
SETUP=a1200-040 WHD_ARGS=CACHE python3 tools/jws.py serve > tmp/serve.log 2>&1 &
python3 tools/jws.py ingame          # the title picture, Return, Return: about 15 s
python3 tools/jws.py route tmp/route.json
python3 tools/jws.py demo            # then: frames 1500 tmp/demo.json
python3 tools/jws.py quit
```

The title picture comes about 5,000-10,000 fields after the boot on the 040 and in about 600
on the A500; the demonstration sequence after it ignores Return, so `ingame` waits for the
picture's count-down to start.

**Per routine.** The 040 MMU core records no instructions; aprof's FS-UAE does, on the same
preset without the MMU model, and the game behaves the same there (25.0 fps on the route):

```sh
SETUP=a1200-040 EXTRA_ARGS=--cpu=68040-NOMMU FSUAE=$FSUAE_APROF WHD_ARGS=CACHE \
  python3 tools/jws.py serve > tmp/serve.log 2>&1 &
python3 tools/jws.py ingame; python3 tools/jws.py route tmp/route.json aprof
python3 tools/jws.py gdb "dump binary memory $PWD/tmp/chip.bin 0 0x80000"
python3 tools/aprof_report.py tmp/route.prof tmp/chip.bin
```

**Drawing changes.** `tools/framecheck.py` replays a frame twice from a snapshot of a run
with the patched slave (`CUSTOM1=1`, Fast memory), once with the original instructions put
back at the slave's drawing patches, and compares Chip RAM; it also reports the Fast buffer's
bytes read before the frame wrote them and both runs' Chip accesses. A snapshot at the frame
routine's entry, the slave's memory found from its jump at `$3b648`:

```sh
python3 tools/jws.py until 0x3b646
python3 tools/jws.py gdb "info registers" > tmp/s-regs.txt
python3 tools/jws.py gdb "dump binary memory $PWD/tmp/s-chip.bin 0 0x80000"
python3 tools/jws.py gdb "x/1xw 0x3b648"           # the slave: dump the 1 MB around it
printf '%x\n' $BASE > tmp/s-hi.txt                   # BASE: that address & ~0xfffff
python3 tools/jws.py gdb "dump binary memory $PWD/tmp/s-hi.bin $BASE $((BASE+0x100000))"
python3 tools/framecheck.py tmp/s
```

With the 3D view's code in Fast RAM, take the snapshots with a slave assembled with
`-DENH_NOFASTCODE` (by hand, as `common/build.sh` does, adding the define; `SLAVE=` boots it)
and check with `--fastcode`, which builds the copy from `src/fastcode.i` as the slave would.
After a change to the copied code's patches or `BLOCKS`, regenerate the include from such
snapshots (moving, zoomed out, turning and a demo frame) and check again:

```sh
python3 tools/fastcode.py tmp/s0 tmp/s1 tmp/s2 tmp/s3
python3 tools/framecheck.py --fastcode tmp/s0 tmp/s1 tmp/s2 tmp/s3
```

**Per region.** `tools/census.py` replays one frame in Unicorn from a dump at the frame
routine's entry and counts every access by region and routine (`--blocks`: the hottest
256-byte blocks, and whether their instructions address them absolutely). For a moving
camera, hold a button and move the mouse for a few fields first:

```sh
python3 tools/jws.py gdb 'monitor input JOY1_2ND_BUTTON 1'
python3 tools/jws.py gdb 'monitor mouse 0 8'; python3 tools/jws.py fields 1    # a few times
python3 tools/jws.py until 0x3b646
python3 tools/jws.py gdb 'info registers' > tmp/regs.txt
python3 tools/jws.py gdb "dump binary memory $PWD/tmp/chip.bin 0 0x80000"
python3 tools/jws.py gdb 'monitor input JOY1_2ND_BUTTON 0'
python3 tools/census.py tmp/chip.bin tmp/regs.txt --blocks
```

**When a frame's drawing ends.** Assembling the slave with `-DENH_TIMING` (by hand, as
`common/build.sh` does, adding the define) makes the Fast-buffer frame record, at its copy's
start, the fields since the swap (`$5a44`) and the beam's line in a ring of 256 longwords after
`ENH_FEND` in the expansion memory, `enh_tix` the next entry, and CACR in `enh_tcacr`; read them
from a dump of the expansion memory with the listing's offsets. Lines after the swap are
fields x 313 + line - 255; a frame shows on the next field if its copy (about 63 lines) and
the panel end by line 300.

**Demo games compared.** A VERIFY build plays the same demo game on every machine
([internals.md](internals.md#enhanced-framerate)). `tools/demo_run.sh` runs one unattended
on its own instance and logs every field (the frames, the shot records, the camera);
`tools/demo_compare.py` lists the shots and the fields between the camera's resting views.
Two at a time at most:

```sh
tools/demo_run.sh jwa a1200-040 "CACHE CUSTOM1=1" verify 4000 tmp/prof/v040.json &
tools/demo_run.sh jwb a1200 "CUSTOM1=1" verify 4000 tmp/prof/v1200.json &
wait; python3 tools/demo_compare.py tmp/prof/v040.json tmp/prof/v1200.json
```
