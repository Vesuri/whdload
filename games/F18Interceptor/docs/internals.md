# Internals

## The slave

JOTD's 2.0 (`src/F-18InterceptorHD.s`): a kick13 slave (KickEmu with `BOOTDOS`, `HDINIT`,
`DOSASSIGN`, `SETPATCH`, `CACHE`, `IOCACHE=10000`) that runs the installed files from
`data/`. `ws_BaseMemSize` is 512 KB chip; `ws_ExpMem` is 576 KB, the 256 KB Kickstart image
and 320 KB of fast memory (`CHIP_ONLY` would give 1 MB chip and none). Quit key num `*`.

`_bootdos` reads the CUSTOM1 and CUSTOM5 tags (neither is used), detects the joypads, keeps
the expansion memory's top nibble (`_msq`, for the access-fault fixes), opens graphics and
dos, assigns `DF0:` and `F18:` to the current directory, and `LoadSeg`s `f-18 interceptor`.
It stores the address of hunk 71 + `$165` as the in-game flag (`_ingamevaraddr`, non-zero
while flying), points the trap #0 vector at an `RTE` (Unit A's crack uses it), puts a
`JSR`-able fix at `$100`, applies `pl_main` with `resload_PatchSeg` and calls the program.

`slv_config`: `BW` (BUTTONWAIT) and `C3` (disable speed regulation).

## Patches

`pl_main` offsets are `resload_PatchSeg` offsets: the hunks' declared sizes laid end to end.
Each was checked against the bytes at that place in `data/F-18 Interceptor`.

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$006b4` | 0 + `$06b4` | `PL_PS wait_pic` (BUTTONWAIT only) | wait for a mouse button before the CloseLibrary call it replaces, holding the intro picture |
| `$008e2` | 0 + `$08e2` | `PL_PS _emulate_empty_loop` | a CPU-timed empty loop (title, after "welcome") becomes a 200-line beam wait |
| `$01590` | 0 + `$1590` | `PL_PSS keyboard_test` | the key store `move.b d0,-1(a6)`: CD32 pad buttons inject key codes |
| `$01a78` | 0 + `$1a78` | `PL_NOP` 6 bytes | protection |
| `$08286` | 0 + `$8286` | `PL_PS speed_regulation` (not with C3) | the per-frame `WaitBOVP` call |
| `$092e6` | 0 + `$92e6` | `PL_PS vbl_hook` (C3: `vbl_hook_no_regulation`) | the `JOY0DAT` read in the interrupt: counts fields, reads the pad |
| `$0fd7c` | 8 + `$0ba4` | `PL_L` `JSR $100.W` (`_fix_af_1`) | access fault #1: a pointer read from a table with data in its top byte (a 24-bit address habit) gets the fast memory's top nibble or-ed in |
| `$11468` | 9 + `$097c` | `PL_PSS _fix_af_2` | access fault #2, the same fix for another pointer |
| `$19737` | 20 + `$04c3` | `PL_B` 1 | protection passed flag |
| `$3a964` | 71 + `$027c` | `PL_B` 1 | protection passed flag |
| `$451c8` | 76 + `$0070` | `PL_P sound_delay` | a CPU-timed sound delay becomes a 5-line beam wait |

## Speed regulation

paraj's fix (2.0): the VBL hook counts fields, and at the frame's `WaitBOVP` the slave waits
until at least 4 fields have passed since the last frame while flying (at most 12.5 fps),
then makes the original `WaitBOVP` call. Outside flight (the in-game flag clear, text
screens) it waits for one field every fifth frame and not at all otherwise. `CUSTOM3=1`
leaves the game unregulated. The game has its own limiter as well (15 fps, "Time sources"
below), so the slave's cap only changes anything below the game's own.

## The executable

Compiled C (`link a6` prologues, absolute addressing of globals) plus hand-written
assembler for the drawing primitives (hunk 36, 37, 35). 185 hunks, 298,988 bytes declared:
184 are MEMF_ANY, one (hunk 62, 456 bytes) MEMF_CHIP. Addresses below are PatchSeg offsets
(hunk + offset where it helps). The globals are in hunk 71 (`$3a6e8`-`$3d43c`), the object
table at `$3b23c` (512-byte records; record 0 is the player's aircraft).

### Memory placement

Measured with `tools/f18.py hunks` on `a1200-fast`: 182 hunks load into ExpMem (Fast RAM on
a machine with Fast RAM), hunk 62 (MEMF_CHIP), 72 (25 KB of code) and 181 (library stubs)
into BaseMem, because ExpMem's 320 KB is full. The task's stack is in ExpMem too. Of the
traced cycles on `a1200-fast`, none execute from chip RAM (hunk 72 is cold, 181 is 0.02%).
Runtime allocations are almost all `MEMF_CHIP|MEMF_CLEAR` 8000-byte bitplanes (320x200),
which must be chip; the `MEMF_PUBLIC` ones are small. So on a Fast RAM machine everything
the CPU works on except the bitplanes is already in Fast RAM; the CPU's chip-bus slots
(9.8% of all slots on `a1200-fast`) are mostly custom-register polls in blitter waits.

## The main loop and the frame

`$7ee6` (hunk 0), one pass per frame, nothing else:

| Call | What |
|---|---|
| `$24038` | pick the back buffer's plane pointers by the buffer index `$3a724` |
| `$48f8c` | `graphics.OwnBlitter` |
| `$1124` | the frame: input, simulation, rendering, instruments (below) |
| `$48f9c` | `graphics.DisownBlitter` |
| `$827c` | the swap: `WaitBOVP` (the slave's regulation hooks this call at `$8286`), point the view at the new copper lists, `LoadView`, flip `$3a724`. The next frame starts drawing at once into the buffer just replaced, which the display shows until the next vertical blank (the beam is below the viewport by then) |

The frame `$1124` (decompiled: `tools/decompile.py`; `$3ab8c` is the game's own progress
marker, written between stages):

1. `$1514` input: drains the keyboard queue (`$8da6`/`$daa0`), takes the mouse deltas the
   VBL server integrated; `$1748` flight-time accounting and status; `$3c94`.
2. Only while flying (`$3a84d`, the slave's in-game flag):
   - `$41e8` state and flags; `$f54e` the simulation: `$16af8` (33 KB, 111 functions: flight
     model, other aircraft, weapons; its static call graph reaches no drawing code), the camera's tile (`$3aa04`/`$3aa06`)
     and the terrain-redraw flags; `$22074`, `$f45e` the view camera (`$3ab1a`-`$3ab30`);
     `$199ac`, `$43f2`, `$f770`, `$19a5e`, `$19d28` (not classified yet).
   - Rendering: `$22e38` sky and horizon; `$1f19c` ground (the per-plane background fills,
     `$2486c`); `$231f6`; `$fa24`/`$fa36` two object passes (`$3a91d` 0/1); `$1c0ec`; `$1ad18`,
     `$72dc`; `$fbcc` the object table's objects. Each object pass takes positions relative
     to the camera, transforms them (`$1082a`) and draws through a per-type routine
     (`jsr (a2)` from a table), which a static call graph does not see.
   - `$3d4c`, `$4aa0`; the cockpit instruments (hunk 39: `$25238`-`$27d78`, some only every
     2nd, 4th, 8th or 16th frame by the frame counter, e.g. `$26a10` airspeed, `$26ade`
     altitude).
   - `$4392`, `$26a0e`, `$1fc58`; `$197d6` the frame limiter and the one-second timers;
     every 8th frame `$1994e` (the fps measurement), every 16th `$48f78`, every 32nd
     `$24062` or `$eff4`.
   - The frame counter `$3a992` += 1 (not while paused, `$3a866`).
3. `$1fab6`; with `$3a86a` a debug overlay (`$23f7c`, `$2663a`: the measured fps); `$277b2`.

## Time sources

- **The simulation is frame-stepped.** One pass of the main loop advances it one step,
  whatever the elapsed time: the state at a given frame counter is identical on an A500
  (12 fields a frame there) and an A1200 (5), checked word for word on the player's position,
  attitude and the camera at frames `$200`-`$20b` of the demo. Nothing reads the VBL's
  field counter (`$3a82c`, written only by the VBL server), the beam or the CIA timers.
- **A 15 fps limiter.** `$197d6`, at the end of every frame, polls `timer.device`
  (`$8e54`, `TR_GETSYSTIME`) until the average time per frame since a reference taken every
  8 frames (`$1994e`, `$3abb2`) reaches `1000/i` ms from the table at `$194f2`, with `i`
  (`$3a976`) set to 15 once: frames are at least 66.7 ms. It is the floor of a fast machine
  ("Measurements").
  `$1994e` computes the fps as 800000 / (ms for the last 8 frames) with a `divu`: without
  the wait, 8 idle frames (loading, menus) within one timer tick divide by zero (seen on
  the 040). Anything that removes the wait must guard or skip it.
- **One-second timers.** `$197d6` also decrements `$3a93c`, `$3a93d`, `$3a93e`, `$3a949`,
  `$3a942` (and ramps `$3a941`) whenever `timer.device`'s seconds change, and sets bit 6 of
  `$3a986` every 10 s. These are game state advanced by real time, not by frames.
- **Flight time** for the log (`ACCUM. FLIGHT TIME`) is `timer.device` seconds from mission
  start, minus paused time, capped at 18000 s (`$1748`, `$2ea4`, `$3bd6`).
- **The VBL server** (`$92de`, `AddIntServer` VERTB) integrates the mouse into `$3a82e`/
  `$3a830`, counts fields into `$3a82c` and runs palette fades.
- Frame-counted timers: e.g. flares and chaff active 30 frames (`$3a906`/`$3a907`),
  instruments and AI staggered by `$3a992 & 3/7/15/31`.

### Units and the intended step

From the game's own conversions: the airspeed shown is `|speed|/12` knots (`$26a10`, speed
the word at record `+$6e`); altitude is `(y >> 10) * 5` feet (`$26ade`, y the long at
`+$18`), so one unit is 5/1024 ft. Horizontal positions (`+$14`, `+$1c`: tile in bits 22 up,
mirrored in `+$06`/`+$0a`) have the same unit: `$fbcc` feeds x, y and z into the 3D
transform with the same shift. Each frame the player moves 4.01 x speed units along a
velocity that follows the nose (angle of attack 0.1-1.6 degrees, rising with the g pulled;
9 frames at three moments of the demo). So a frame is 4 x 12 x 5/1024 ft per knot, against
1.688 ft/s per knot: **0.139 s, 7.2 steps per second**. The A500's best (cockpit over sea)
is 6.8 fps; with terrain or the outside view 3.5-4 fps. At the game's own 15 fps cap the
simulation runs at 2.1x real time, at the slave's 12.5 fps cap 1.7x.

## Rendering and the blitter

Polygons are blitter lines (line mode, `$2518e`) plus area fill (`$24fd4`, `$24ee4`), over a
background of one blit per bitplane across the view (`$248d0`-`$249ba`: `BLTCON0` `$0100`
clears a plane, `$03fa` with A = `$ffff` sets it, giving the sky colour). In the demo's
outside view on `a1200-fast` that is about 43,400 blitter words a frame: fill 16,600 in 136
blits, lines 9,100 in 110, background 13,400 (31%), per-plane bands 4,000. The blitter took
20.4% of all DMA slots there (70,000 a frame), the CPU spends about 22% of its time in
blitter waits (`$24f70`, `$24fa6`, `$2514a`, `$248e2`...; the game keeps its own wait
statistics in `$3a9d4`-`$3a9dc`).

The blitter's done interrupt stays enabled while the game blits directly: every blit raises
a level-3 interrupt that WHDLoad and exec dispatch to graphics.library's QBlit handler,
which finds its queue empty. 29 a field on the A500, 69 on `a1200-fast` (about 7% of that
CPU in WHDLoad's interrupt entry and exec's dispatcher together).

## Measurements

The demo (`tools/f18.py menu`), `CUSTOM3=1`, fields per frame between the same frame
counters on every machine (the demo is frame-identical across machines); `a1200-fast` with
`CACHE`, `a1200-030`/`-040` with `CACHE DCACHE`. Commands in [development.md](development.md).

| Frames | Scene | a500-1.5m | a1200-fast | a1200-030 | a1200-040 |
|---|---|---:|---:|---:|---:|
| `$010`-`$040` | outside, carrier | 14.21 | 6.06 | 3.94 | 3.89 |
| `$040`-`$080` | cockpit, take-off | 12.45 | 5.48 | 3.84 | 3.80 |
| `$080`-`$0c0` | outside, chase | 13.27 | 5.92 | 3.86 | 3.83 |
| `$0c0`-`$100` | cockpit | 9.34 | 3.94 | 3.58 | 3.53 |
| `$100`-`$140` | cockpit, sea | 7.36 | 3.36 | 3.38 | 3.40 |
| `$140`-`$180` | cockpit, sea | 7.41 | 3.48 | 3.38 | 3.35 |
| `$180`-`$1c0` | cockpit, coast | 7.80 | 3.39 | 3.38 | 3.38 |
| `$1c0`-`$200` | cockpit, ground | 9.97 | 4.16 | 3.41 | 3.42 |
| `$200`-`$240` | outside | 12.91 | 5.06 | 3.52 | 3.52 |
| `$240`-`$280` | outside | 12.05 | 4.61 | 3.38 | 3.35 |
| all | | 10.58 (4.7 fps) | 4.51 (11.1 fps) | 3.55 (14.1 fps) | 3.54 (14.1 fps) |

The 030 and 040 sit on the 15 fps limiter. Without it (`BUILD=nolimit`, development.md)
both take 2.1-2.6 fields a frame in the cockpit and 2.9-3.9 outside (17.4 fps on average,
the 030 and 040 alike), so the renderer is not CPU-bound there. The same build on the 040
with an instant blitter takes 1.00 field a frame in every scene (49.9 fps): the CPU's share
of a frame fits in a field, the blitter is the limit. (FS-UAE's 040 runs at about a fixed
instruction rate, so this shows fit, not a hardware frame rate.)

| Frames | 030 | 030, no limiter | 040 | 040, no limiter | 040, no limiter, instant blitter |
|---|---:|---:|---:|---:|---:|
| `$010`-`$040` | 3.94 | 3.90 | 3.89 | 3.85 | 1.02 |
| `$040`-`$080` | 3.84 | 3.62 | 3.80 | 3.66 | 1.00 |
| `$080`-`$0c0` | 3.86 | 3.70 | 3.83 | 3.71 | 1.00 |
| `$0c0`-`$100` | 3.58 | 2.44 | 3.53 | 2.42 | 1.00 |
| `$100`-`$140` | 3.38 | 2.06 | 3.40 | 2.11 | 0.98 |
| `$140`-`$180` | 3.38 | 2.38 | 3.35 | 2.38 | 1.02 |
| `$180`-`$1c0` | 3.38 | 2.12 | 3.38 | 2.14 | 1.00 |
| `$1c0`-`$200` | 3.41 | 2.56 | 3.42 | 2.61 | 1.01 |
| `$200`-`$240` | 3.52 | 3.30 | 3.52 | 3.33 | 0.98 |
| `$240`-`$280` | 3.38 | 2.88 | 3.35 | 2.88 | 1.00 |

Without the limiter the outside view's speed and altitude digits come out garbled (the
ReadMe's third bug, item 2 of open-work.md).

Earlier, with the limiter in place: With an instant blitter (FS-UAE
`--uae_immediate_blits=true --uae_waiting_blits=disabled`) the 040 takes 3.25 fields in
every scene and `a1200-fast` still 3.57 in the sea scene, where its profile then shows 39%
of the time in `$197d6`'s wait and 20% in the swap's `WaitBOVP`.

Where the time goes (cycle shares, 100 fields of the outside view; the stage's inclusive
time is charged to its call in `$1124`):

| | a500-1.5m | a1200-fast |
|---|---:|---:|
| simulation (`$f54e`) | 2.2% | 1.3% |
| sky and horizon (`$22e38`) | 5.2% | 13.1% |
| ground (`$1f19c`) | 18.8% | 21.2% |
| object passes (`$fa24`, `$fa36`) | 29.2% | 17.0% |
| object table (`$fbcc`) | 25.7% | 35.1% |
| swap wait (`$827c`) | 2.1% | 6.8% |
| Kickstart (interrupt dispatch, `WaitBOVP`, timer.device) | 15.3% | 13.8% |

The cockpit-over-sea section on `a1200-fast` (50 fields): ground 39.6%, sky and horizon
17.0%, instruments `$27d78` 13.2%, swap wait 8.6%, simulation 3.0%. No machine ever
idles (no `STOP`).
