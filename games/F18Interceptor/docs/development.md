# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them:

| Archive | Unpacks to | What |
|---|---|---|
| `F-18Interceptor.lha` (whdload.de) | `tmp/game/F-18InterceptorInstall` | the install package: 2.0 slave, ReadMe, icons, `source/` |
| `FA18Interceptor_v2.0_0119.lha` (Retroplay) | `tmp/game/FA18Interceptor` | the installed game: the same slave as `FA18Interceptor.slave`, files in `data/` |

Both archives carry the same slave (6576 bytes) and the same ReadMe. The game is one
executable, `data/F-18 Interceptor` (331232 bytes, 185 hunks), with its pictures in `pix/`
and texts in `text/`.

## The build against the shipped slave

The build is not byte-identical to the shipped slave: ours is 120 bytes longer (6696 bytes
with the shipped date string, 6648 without, against 6576). The difference is the
`kick13.s` from the WHDLoad 20.1 developer package, where JOTD's build used an older copy.
Everything from `slv_CurrentDir` to the end is JOTD's (his code, `pl_main`, the strings,
`ReadJoypad.s`), and there the two are identical except for three PC-relative displacements
into the KickEmu part, each 120 bytes further back. The slave header fields are equal except
the offsets of the name, copyright, info, config and Kickstart name strings, each moved by
the same 120 bytes. With the shipped date string:

```sh
printf '(11-jun-2022  21:50:54)' > tmp/datetime
make build BUILD=shipped VASM_EXTRA="-DDATETIME -Itmp"
```

Without it, `$VER` and the info text say `2.0` with no date. `-DSHIPPED` (`DEFINES_shipped`)
selects JOTD's 2.0: without it the source builds F/A-18 Interceptor Enhanced 3.0b, so the
release build and the makefiles shipped in the archive's `source` drawer (which pass no
defines) build 3.0b. `release/slaves.sha256` records the 3.0b release build; `BUILD=shipped`
gives `4dd1f29c...`, JOTD's 2.0 without the date.

Traps:

- The source includes `ReadJoyPad.s`; the file is `ReadJoypad.s`. That works only on a
  case-insensitive file system, such as macOS's default one.
- `IFD BARFLY` blocks (`OUTPUT`, `BOPT`, `DOSCMD "WDate >T:date"`) are skipped by vasm;
  `INCDIR Include:` is harmless, the build passes the include paths.

## Running

`SETUP=a500-1.5m` (the default) and `a1200` (`SETUPS`). Both reach the credits screen
("PRESS ANY KEY") within 15 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 15'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.0. `WHD_ARGS=BUTTONWAIT` holds the intro picture;
`CUSTOM3=1` disables the speed regulation in the `shipped` build only; the release (and
`enhanced`) has no such option and always regulates, with `CUSTOM1=1` replacing the
regulation by the fixed tick on a 68020 or better ([internals.md](internals.md)).

## Tools

`tools/f18.py` is the game server (`make serve`'s built-ins plus the game's commands); it
takes the run options from the environment. Always give an `INSTANCE`:

```sh
INSTANCE=a SETUP=a1200-fast WARP=1 WINDOW=none WHD_ARGS='CUSTOM3=1 CACHE' \
  python3 tools/f18.py serve > tmp/logs/serve-a.log 2>&1 &
export INSTANCE=a
python3 tools/f18.py wait 14       # to the credits screen
python3 tools/f18.py menu          # any key, then 1: the rolling demo
python3 tools/f18.py hunks         # where each hunk loaded: tmp/hunks-a.json
python3 tools/f18.py toframe 0x100 # run to the frame counter, stopped at the swap call
python3 tools/f18.py frames 4 3b23c:64   # per frame: field counter, frame counter, words
python3 tools/f18.py profile 50 tmp/prof/x.bin
python3 tools/f18.py quit
```

`key CODE [FIELDS]` presses a raw key; `dump ADDR LEN FILE` saves memory. `frames`,
`toframe` and the offsets they take are PatchSeg offsets mapped through the instance's
`hunks` file, so run `hunks` once per boot. The demo is frame-identical on every machine,
so state and timing compare between machines at equal frame counters.

| Tool | What |
|---|---|
| `tools/image.py build \| dis START END \| where OFF \| rt2off ADDR` | the executable relocated with each hunk at `$400000` + its PatchSeg offset (`tmp/image.bin`); objdump by PatchSeg offset |
| `tools/prof.py TRACE HUNKS.json [--count OFF,...] [--sites A:B,...]` | a trace's cycles per function, per Kickstart routine (KickEmu's image), per call site of the frame routine; executions per field of given offsets (`$7efe` counts frames) |
| `tools/decompile.py import`, `export START END` | Ghidra project of `tmp/image.bin` seeded with the function starts and named library stubs; decompiled C to `tmp/ghidra/` (AmigaXDev's `ExportDecompiled.java`). A reading aid: the listing and traces are the evidence |
| `tools/globals.py who ROOTS OFF... \| coupled SIM DRAW` | readers and writers of globals in the decompiled C; the draw-to-simulation couplings |
| `tools/callgraph.py [OFF...]` | for each call of a routine (default the frame `$1124`): its static subtree's size, whether it reaches the drawing primitives, the globals it writes. Blind to `jsr (an)` |
| `tools/fieldrate.sh INSTANCE SETUP BUILD 'WHD_ARGS' ['EXTRA_ARGS']` | the fields-per-frame sweep below in one boot: each scene's average and the run's |
| `tools/shown.sh INSTANCE SETUP BUILD 'WHD_ARGS' 'EXTRA_ARGS' FRAME...` | pictures shown in 200 fields (`FIELDS`) from each frame counter (hex), and the ticks against one per 3 fields (`f18.py shown`; the enhanced build counts copper list changes in the VBL). `CMD=sect` with the `sect` build prints lines per section of the frame instead (`f18.py sect`), `CMD=ftrace` a line per field (a new picture or not, which frame was published, the scheduler's costs and times, the buffer and the palette fade's level, target and reload count; `f18.py ftrace`); `BOOTF` the boot wait in fields (700; the stock A1200 needs about 2000, a loaded host 1500) |
| `f18.py peekb OFF...` | the byte at each PatchSeg offset (hex), e.g. the view bytes `3a83d 3a86c 3a85f` |
| `f18.py swaps N DIR` | each publication (the in-between frames too) as a PNG with its field, frame counter and buffer: for looking at the in-between frames |
| `f18.py blenddiff N` | the `bldiff` build: which hunks an in-between frame changes, before its restore |

The measurements in [internals.md](internals.md): the fields-per-frame sweep
(`tools/fieldrate.sh`) is `toframe N` then `frames 1` at N = `$10`, `$40`, `$80` ... `$280` on each machine; the
profiles are `toframe` then `profile` (the outside view right after `menu` plus 10 s, the
cockpit-over-sea section at `$150`), read with `prof.py`. The instant-blitter ceiling run
adds `EXTRA_ARGS='--uae_immediate_blits=true --uae_waiting_blits=disabled'`.

`make build BUILD=enhanced` (`DEFINES_enhanced`, `-DENHANCED`) is the release under the name
the tools and docs use: `CUSTOM1=1` on a 68020 or better applies `pl_enhanced` (internals.md,
"Patches"). Its variants (`noblend`, `norast`, ...) add their defines to it.

```sh
tools/fieldrate.sh e1 a1200-040 enhanced 'CUSTOM1=1 CACHE DCACHE'   # fields per frame per scene
WHD='CUSTOM1=1 CACHE' tools/demo_states.sh e1 enhanced                # then statecmp.py as below
```

`norast` (`-DENHANCED -DNORASTER`) is the enhanced build with the polygons on the blitter,
`nbnr` the same without in-between frames, and `blforce` (`-DBLFORCE`) draws the
in-between frames every step whether they fit or not (to measure and look at them).
`noshadow` (`-DNOSHADOW`) draws the 3D view into Chip RAM directly (the shadow's A/B).
`sect` (`-DSECT`) sums the raster lines of each part of the frame (restore, in-between
frame, save, background, polygon pass, panel, exact frame, blitter waits, discs, the
shadow copy, an in-between's panel, the swap to the hook) for `f18.py sect`:

```sh
CMD=sect tools/shown.sh r1 a1200-030 sect 'CUSTOM1=1 CACHE DCACHE' '' 120 1e0 260
```
`demo_states.sh` with `PIC=1` also saves each drawn picture (`f18.py drawn`: at the swap
call, `$3a76e`'s planes); `tools/piccmp.py A B` compares two runs' pictures by frame counter
(the 3D view and the panel apart). `f18.py bdrawn OFF FILE` saves them at a code offset.

```sh
PIC=1 WHD='CUSTOM1=1 CACHE' tools/demo_states.sh r1 norast
PIC=1 WHD='CUSTOM1=1 CACHE' tools/demo_states.sh r2 enhanced
python3 tools/piccmp.py tmp/states/norast tmp/states/enhanced
```

`noblend` (`-DENHANCED -DNOBLEND`) is the enhanced build that never draws in-between
frames, with the same allocations, so the state check of step 4 compares like with like:
`demo_states.sh` of `enhanced` and `noblend`, then `statecmp.py`. `bldiff` (`-DBLDIFF`)
leaves `bl_frame` and `bl_restore`'s addresses for `f18.py blenddiff`. The in-between
frames only run where a frame fits in a field, so look at them on the 040 with the instant
blitter:

```sh
tools/shown.sh e1 a1200-040 enhanced 'CUSTOM1=1 CACHE DCACHE' \
  '--uae_immediate_blits=true --uae_waiting_blits=disabled' 120 1e0 260
```

`make build BUILD=nolimit` (game.conf `DEFINES_nolimit`, `-DNOLIMIT` in the source) is a
measurement build: the game's 15 fps wait and its fps measurement return at once. Run it
with `BUILD=nolimit NOBUILD=1` and `CUSTOM3=1`. It is JOTD's 2.0 with the define
(`-DSHIPPED`), as are `render2a` and `render2b`.

`render2a` and `render2b` (`DEFINES_render2a`/`_render2b`, `-DRENDER2 -DR2A`/`-DR2B`) are
experiment builds: the listed `jsr` sites of the frame `$1124` go to `dbl`, which calls
the target twice (`PL_GA` fills its table of sites and targets). `R2A` lists every draw
and instrument call, `R2B` the tick calls that might draw. The split check
(internals.md, "The split"), two emulators at a time:

```sh
make build BUILD=shipped; make build BUILD=render2a
tools/demo_states.sh s1 shipped release & tools/demo_states.sh s2 shipped release2 & wait
tools/demo_states.sh s1 render2a
python3 tools/statecmp.py tmp/states/release tmp/states/render2a tmp/states/release2 --tally
```

`demo_states.sh` boots the a1200-040 with an instant blitter and the game's limiter, so
every build runs each frame at the same time; it snapshots hunks 2, 71 and 72 (`f18.py
snap`) at 96 frame counters. `statecmp.py` pairs two runs by frame counter and, given a
second run of the first build, leaves out what differs between two runs of the same build.
`tools/globals.py who|coupled` reads the decompiled C for who writes and reads which
global, and which globals the draw calls write that the simulation reads.
