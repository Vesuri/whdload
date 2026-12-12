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

`slv_config`: `BW` (BUTTONWAIT) and `C3` (disable speed regulation); the `enhanced` build
`BW` and `C1` (Enhanced framerate) instead, without `C3`: unregulated, the game ran too fast.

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
| `$092e6` | 0 + `$92e6` | `PL_PS vbl_hook` (C3, `shipped` build only: `vbl_hook_no_regulation`) | the `JOY0DAT` read in the interrupt: counts fields, reads the pad |
| `$0fd7c` | 8 + `$0ba4` | `PL_L` `JSR $100.W` (`_fix_af_1`) | access fault #1: a pointer read from a table with data in its top byte (a 24-bit address habit) gets the fast memory's top nibble or-ed in |
| `$11468` | 9 + `$097c` | `PL_PSS _fix_af_2` | access fault #2, the same fix for another pointer |
| `$19737` | 20 + `$04c3` | `PL_B` 1 | protection passed flag |
| `$3a964` | 71 + `$027c` | `PL_B` 1 | protection passed flag |
| `$451c8` | 76 + `$0070` | `PL_P sound_delay` | a CPU-timed sound delay becomes a 5-line beam wait |

`pl_fast` (3.0b, `IFD ENHANCED`: a 68020 or better, CUSTOM1 on or off, applied after
`pl_main`):

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$27264` | 39 + `$0ea0` | `PL_PS text_wait` | the text routine `$271de`'s first plane pointer read: waits for the blitter first. The routine writes the characters with the CPU, and on a fast CPU it ran while the blitter still filled the strip behind them: the fill set plane 3 under the letters, which came out in colour 13 (green: HDG, KTS, the manoeuvres' names in demo 3, for a few frames at each sequence switch and after a cut to the outside view; the original's on the 030 and 040, never on the A500). Not on a 68000, where the wait slowed the credits' typing |

`pl_enhanced` (the `enhanced` build only, `IFD ENHANCED`: CUSTOM1 on a 68020 or better,
applied after `pl_fast`; open-work.md step 3):

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$08286` | 0 + `$8286` | `PL_PS tick_clock` | while flying, after `ex_redraw` when the frame reloaded terrain tiles outside ("The frames between steps", 2.), the swap waits for the step's field: a step every `tick_l` fields on the VBL's count (4 flying, 7 in the demos, set here); more than 2 steps late, or a deadline over a step ahead of the count (after menus, pause), restarts the clock at this field. Outside flight `speed_regulation`'s text pacing |
| `$092e6` | 0 + `$92e6` | `PL_PS vbl_hook` | counts fields |
| `$19942` | 20 + `$06ce` | `PL_W rts` | `$197d6`'s `bra` back into its wait: the frame time (`$3abc2`) is measured once, no wait |
| `$1996c` | 20 + `$06f8` | `PL_PS fps_guard` | `$1994e`'s `move.l #800000,d0` before `divu.w d1,d0`: d1 (ms for 8 frames) at least 13 |

Then `bl_init` (`src/blend.s`, step 4) resolves the PatchSeg offsets it calls and writes,
allocates its buffers (38 KB, `MEMF_PUBLIC`: hunks 71 and 73 and hunk 72 from `$43300`
saved, the panel stashes, two pose snapshots; the build asks 176 KB more fast memory,
`FASTMEMSIZE` `$7c000`, with `raster.s`'s 113 KB) and, if that worked, applies `pl_blend`:

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$01192` | 0 + `$1192` | `PL_PS bl_hook` | the frame's `jsr $f770`, between the step's simulation and its drawing: up to two in-between frames ("The frames between steps"), then on to `$f770` |
| `$082c6` | 0 + `$82c6` | `PL_PS bl_swapview` | the swap's `LoadView`, the view's lists set: first the palette into them (`bl_pal`, step 7 below) |

The `enhanced` build's `vbl_hook` also counts the fields that show a new picture (the
copper list in `GfxBase->LOFlist` changed), for `tools/f18.py shown`. Development only:
hunk 62's last 32 bytes (`$32a38` + 424; the hunk is not used) hold pointers the tools read
(`shown`'s counters; with `BLDIFF` where a blend frame starts and ends).

Then `rs_init` (`src/raster.s`, step 5) resolves its offsets, allocates the mask plane, the
fill table, a line buffer, the 3D view's shadow planes and a mirror of each buffer's
view rows (113 KB, `MEMF_PUBLIC`) and, if
that memory is Fast RAM (not
below 2 MB: on a stock A1200 the game runs in Chip RAM and the blitter is faster), applies
`pl_raster` ("Rendering and the blitter"):

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$008a2` | 0 + `$08a2` | `PL_PS rs_maskptr` | the mask plane's pointer `$3a79a`: the Fast RAM one |
| `$2514a` | 36 + `$11da` | `PL_P rs_line` | a polygon edge: the line blit by the CPU |
| `$24eb2` | 36 + `$0f42` | `PL_P rs_fill` | the fill blit by the CPU, or left to `rs_poly`/`rs_back` |
| `$24f18` | 36 + `$0fa8` | `PL_P rs_copy` | `$24eec`'s blit (`$0fca`) by the CPU |
| `$24f70` | 36 + `$1000` | `PL_P rs_comb` | `$24f46`'s combine blit by the CPU |
| `$24f92` | 36 + `$1022` | `PL_P rs_clear` | the mask's clear by the CPU |
| `$25048` | 36 + `$10d8` | `PL_P rs_dither` | `$24fda`'s patterned combine by the CPU |
| `$24a2a` | 36 + `$0aba` | `PL_P rs_poly` | the polygon: fill, combines and clear in one pass |
| `$2486c` | 36 + `$08fc` | `PL_P rs_back` | the background by the CPU, then the ground in one pass |
| `$2462e` | 36 + `$06be` | `PL_P rs_tline` | a thin line ($2455e): walked once, set or cleared per plane |
| `$23db0` | 35 + `$0654` | `PL_P rs_disc` | a disc's rows (`$23cb2`): its four one-row blits per row by the CPU |
| `$01274` | 0 + `$1274` | `PL_PSS rs_shend_1274` | the object passes done: the real planes back for the panel's instruments, the shadow kept (and the stage marker `$3ab8c` = `$c0`) |
| `$012d2` | 0 + `$12d2` | `PL_PS rs_c2548a` | the dashboard's top over the view, into the shadow |
| `$012de` | 0 + `$12de` | `PL_PS rs_c27d78` | the HUD, into the shadow |
| `$01440` | 0 + `$1440` | `PL_PS rs_c1fc58` | `$1fc58`, into the shadow |
| `$014d0` | 0 + `$14d0` | `PL_PS rs_c1fab6` | the fixed ground objects, into the shadow |
| `$0150a` | 0 + `$150a` | `PL_PS rs_c277b2` | the message text, into the shadow; then the frame's changed longs to the real planes (`rs_flush`) |
| `$25a2a` | 37 + `$0896` | `PL_P rs_ckblit` | `$2597e`'s blit per plane (only the dashboard's top uses it): into the shadow by the CPU, its image and mask read from copies in Fast RAM (made once a flight) |
| `$259dc` | 37 + `$0848` | `PL_PS rs_ckhead` | `$2597e`'s first `WaitBlit`, before it sets `BLTCON1`, the masks and the modulos (`$259e2`-`$25a0a`): when the planes are the shadow's, neither the wait nor the registers (the panel's blits before it may still run; changing their modulos garbled the panel's last plane after a view change), only D5 as they leave it, on at `$25a0e` |
| `$25a24` | 37 + `$0890` | `PL_PS rs_ckwait` | `$2597e`'s `WaitBlit` before each later plane: none when the plane is the shadow's |

## Speed regulation

paraj's fix (2.0): the VBL hook counts fields, and at the frame's `WaitBOVP` the slave waits
until at least 4 fields have passed since the last frame while flying (at most 12.5 fps),
then makes the original `WaitBOVP` call. Outside flight (the in-game flag clear, text
screens) it waits for one field every fifth frame and not at all otherwise. `CUSTOM3=1`
leaves the game unregulated (JOTD's 2.0, `BUILD=shipped`; the 3.0b release always regulates
unless `CUSTOM1=1` replaces it with the fixed tick). The game has its own limiter as well (15 fps, "Time sources"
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
marker, written between stages), every call with its role. **Tick**: game state, once per
simulation step. **Draw**: the picture, can run again on the same state (checked, "The
split" below). **Mixed**: draws, and also writes state the next step reads.

1. Tick: `$1514` input (drains the keyboard queue `$8da6`/`$daa0`, takes the mouse deltas
   the VBL server integrated); `$1748` flight-time accounting and status; `$3c94` a blink
   phase (`$3a948` counts 8 frames, `$3a946` the bits `$3d4c` reads).
2. Only while flying (`$3a84d`, the slave's in-game flag):
   - Tick: `$41e8` view changes (cockpit/outside toggle, `$3a97e`); `$1a25a`, `$1a258`
     empty; `$f54e` the simulation: `$16af8` (33 KB, 111 functions: flight model, other
     aircraft, weapons; its static call graph reaches no drawing code), the camera's tile
     (`$3aa04`/`$3aa06`) and the terrain-reload flags `$3a910`; `$22074` the view
     (`$221f0` cockpit, `$22092` outside); `$f45e` the camera position (`$3ab1a`-`$3ab3c`,
     `$3ab2a`-`$3ab30`) from the viewed object's position (`+$14`-`+$1c`) and matrix (`+$92`
     up); `$199ac` the altitude band `$3a90c`; `$43f2` terrain zone flags (`$3a923`,
     `$3a924`, `$3a83e`, `$3a982` bit 1; sets `$3a910` on a zone change); `$19a5e` the
     screen-shake sequence (`$3a878`: a table step per frame into `$3a990`, `$3aa3c`,
     `$3a9d0` = rows x 40).
   - Draw preparation: `$f770` reloads the terrain tiles around the camera tile
     (`$3aa00`/`$3aa02`) when `$3a910` asks, then `$1122c`, `$11444` and `$130b8` or
     `$130d8` by frame parity (the ground objects); `$19d28` starts the projected-object list
     (`$3aa82` = `$43368`, `$3b23a` = 0).
   - Draw: `$22e38` sky and horizon; `$1f19c` ground (the per-plane background fills,
     `$2486c`); `$231f6`; `$fa24`/`$fa36` two object passes (`$3a91d` 0/1); `$1c0ec`;
     `$1ad18` (decides whether `$72dc` or `$fbcc` draws first); `$72dc`; `$fbcc` the object
     table's objects. Each object pass takes positions relative to the camera, transforms
     them (`$1082a`; distant objects only every 4th frame by the frame counter) and draws
     through a per-type routine (`jsr (a2)` from a table), which a static call graph does
     not see; per-object counters in the pass entries (`+6`, `+7`, `$3a975`) step once per
     draw (animations).
   - Tick: `$3d4c` the warning and message state (`$3ab98`, `$3a984`, `$3a986`, from
     `$3a926`, `$3ac08` and the blink bits); `$4aa0` sound (engine, and the effects posted
     in `$3ac0c`; countdowns `$3a84f`, `$3a870`).
   - Mixed: the cockpit instruments (hunk 39: `$25238`-`$27d78`), some only on some frames
     by the frame counter (`& 3` < 2 or >= 2, `& 7` < 2, `& 15` < 2: each update lands in
     both buffers on consecutive frames), all of them while `$3a8ef` > 0 (`$eff4` sets 3:
     redraw everything). They keep per-buffer lists of what each buffer shows (`$437c8`/
     `$437f0` by `$3a724`). The radar `$25cf2` (with `$25d66`, `$25dde`) is game logic as
     well: from the projected objects (`$43368`) it sets the objects' radar and lock flags
     (`+$20` bit 6, `+1` bit 6), the threat bits `$3a925`/`$3a926`, the lock countdown
     `$3a927`, `$3aa78`, `$3ab98` and sound events in `$3ac0c`; `$27d78`'s tree (`$285f4`,
     `$28860`, `$28884`) posts `$3ac08`/`$3ac0c` and `$3a96c`; `$26db2` writes `$3a91a`,
     `$3aa7c`.
   - Tick: `$4392` resets the viewed object when it is gone; `$26a0e` empty; `$197d6` the
     frame limiter and the one-second timers; every 8th frame `$1994e` (the fps
     measurement), every 16th `$48f78` (`graphics.FreeSprite(0)`), every 32nd `$24062`
     (clears four 40-byte lists at `$3a736`-`$3a742`) or `$eff4` (redraw all instruments).
   - Draw: `$1fc58`, between `$4392` and `$197d6`, only with `$3a865` set and the outside view (`$3a83d`).
   - The frame counter `$3a992` += 1 (not while paused, `$3a866`).
3. Draw: `$1fab6` the fixed ground objects of the list at `$37ade` (its own blink counter
   `$3a93b`); with `$3a86a` a debug overlay (`$23f7c`, `$2663a`: the measured
   fps). Mixed: `$277b2` the message text, a typewriter with frame-counted delays
   (`$3a7fc`-`$3a800`), drawing as it goes.

### The split

**Running the draw calls twice changes no simulation state.** Experiment builds call a set
of `$1124`'s calls twice in a row (`render2a`: every draw and instrument call;
`render2b`: `$f770`, `$19a5e`, `$3d4c`, `$4aa0`, `$4392`, `$277b2`, `$199ac`, `$43f2`;
development.md). The demo's state (hunks 2, 71, 72: every variable, the object table, the
draw lists) at 96 frame counters from `$100` to `$320` (`tools/demo_states.sh`) against
the original's, less what differs between two runs of the original itself (35-53 bytes:
the timers, the field counter, the `timer.device` times):

| Build | Bytes differing beyond the noise | Where |
|---|---|---|
| `render2a` | 60-98 a frame, not growing | draw-owned state only: the pass entries' counters (`$3ad52` + `$80`n, `$3b23b`, `$3a975`), `$3a93b`, draw scratch (`$3a7db`-`$3a7e5`, `$3a9af`-`$3a9fd`, `$3aa11`, `$43388`-`$433c5`, `$437c8`-`$43809`), instrument flags (`$3a8b2`-`$3a8fd`) |
| `render2b` | 2-18 a frame | `$3a84f` (a sound countdown) on 2 frames; the rest timing |

Neither diverges: the object table, the camera and everything the simulation keeps are
identical at every compared frame. The demo exercises little of `render2b`'s logic (no
messages, few warnings), so that run says little about it; those calls are state machines
stepped once per call and stay with the tick.

**But the draw calls feed the next step.** Drawing twice on the same state is idempotent;
drawing on another state is not. `tools/globals.py coupled` lists what the draw calls'
call trees write that the simulation's read. Besides the drawing context (`$3a79e`-`$3a7a2`,
`$3aa0c`, `$3abd6`, set before each use), these are:

- the radar and instruments (above): lock and radar flags in the object table, threat bits,
  the lock countdown, sound events, warning state;
- the object passes: `$3aa6c`/`$3aa6e` (the current object, also the simulation's loop
  variable), `$3abfa` (the viewed object's depth, read by the engine sound `$530e`),
  `$3a91c`, `$3a973`, `$3ab70`, `$3abf4` (transform parameters `$1082a` reads);
- `$72dc`'s tree: `$3a944`/`$3a945` and `$3ad2a`-`$3ad32` (read by the AI `$178f6`),
  `$3ab04`-`$3ab08` (by `$6b0e`, `$19c0e`), `$3ab88`, the player's `+$7d`
  (`$3b2b9`, by `$11444`, `$1b5e2`, `$1d22a`);
- `$1fc58`: `$3a967` (by `$1d756`).

So a frame drawn from an interpolated state would hand the next step values computed from
that state instead of the step's own, and the draw-owned counters would step once per
drawn frame instead of once per step.

### The frames between steps

The `enhanced` build (CUSTOM1 on a 68020 or better) runs a step every `tick_l` fields:
4 while flying (12.5 steps a second on PAL, the speed 2.0 runs at on fast machines; 1.7x
the flight model's real time) and 7 in the demos (`$3a95e` 3, the rolling demo, or 2, the
manoeuvres': 7.1 a second, the flight model's real time, a step being 0.139 s). `tick_clock`
sets it at each swap. The fields after each step's own frame are in-between frames,
blended between the last step and this one. The step's exact frame is then shown a step
late, so the picture lags the simulation by one step (80 ms flying, 140 ms in the demos).
Per step, in `bl_hook` at `$1192`:

1. Snapshot the poses: for the 17 records of the object table the type (`+$62`), the tile
   words (`+$06`/`+$08` the tile, `+$0a` the quarter tile), position (`+$14`-`+$1c`,
   absolute: a quarter tile is 2^20, x `+$14`, z `+$1c`), angles (`+$66`-`+$6a`, 28800 a
   turn: the step builds both matrices from them at `$2202c`, `+$80` by `$22b52` and
   `+$92`, its transpose and what the objects' drawing turns by, by `$22bec` from the
   negated angles; in every recorded demo state `+$80` is exactly that, `+$92` within 2;
   the cockpit's camera in a look direction, `$3a85f` from the numeric keypad, turns
   `+$80` by the view's offset angles and takes angles back out of it in `$225b8`, and is
   otherwise the object's angles); the outside camera (`$3acea`-`$3acfe`: `$f1d8` builds the
   camera from `$3acea`-`$3acf2` and the viewed object) and its angles (`$3ab4c`, `$3ab4e`);
   the terrain's tile (`$3aa04`/`$3aa06`, and its and the quarter tile's index
   `$3a908`/`$3a909`, which `$f54e` sets before the step's drawing: from the viewed
   object's tile words in the cockpit, from the camera's `$3acf6`/`$3acfe` outside, tile
   in bits 22 up); and a key (`$3a83d`, `$3a86c`, `$3a85f`, `$3a869`, `$3a996`, `$3a97e`).
2. No in-between frames at a key change (a view change), a camera cut
   (an angle of the outside camera moving more than 1800 of 28800 in a step: the demo's
   cuts move it 5045 and 6960, its camera motion at most about 300; none of the key
   changes at them) or pause (`$3a866`). `CUT_HOLD` steps after a cut without
   them: 0 since `ex_redraw` (below); before, the exact frames after a cut lacked the
   aircraft and in-between frames between them showed it.
   The original drops the objects from every exact frame that reloads terrain tiles
   (`$f770` with `$3a910` set: `$1001c` loads them), and a camera jump reloads: in demo 1
   the aircraft vanished for a frame when the camera only moved (`$4c`) and for two after
   an angle cut (`$4e`, `$4f`; JOTD's ReadMe's second known bug). So in the outside view
   (not with the instruments over it, `$3a8ee`) the swap of such a frame (`tick_clock`,
   `bl_reload`) first draws the view again from the same state without the reload
   (`ex_redraw`: an in-between frame at the step's own poses, k = `tick_l`, with the panel
   untouched: no `panel_save`/`panel_fix`, no strip text), then restores the state as
   after an in-between frame. Its time counts in `cost_r`.
   Otherwise as many as the time allows, each for the field it is shown in (`bl_pick`):
   the next one goes to the first field (1 to `tick_l` - 1 after the last step's swap)
   whose `WaitBOVP` comes after its predicted end (its last measured cost, or the exact
   frame's before any) and after the last one shown, as long as the exact frame still
   makes field `tick_l`. So a step draws up to `tick_l` - 1 of them by its own timing,
   with no hold-off between steps. A step whose exact frame will reload terrain tiles
   (`$3a910` set at the hook, about one step in ten in the demo's cockpit) has in-between
   frames too. They call `$f770` with `$3a910` cleared (`bl_restore` puts it back), so the
   reload, which marks every object and loads tiles, stays the exact frame's, and they
   draw with the tiles already loaded; unless an object crosses into another quarter tile
   in the step (`bl_cross`). Such an object is drawn only from the object lists of the
   tiles loaded for it: without a reload the in-between frames past the edge drew the view
   without it (the chase view in demo 1 at `$2f8`), and with one, those on a camera jump
   with nothing crossing did (the deck at `$4c`). So those frames reload as well, its
   work buffers left for the exact frame's own reload, and an object keeps the last
   step's tile words while its blended x and z (`+$14`, `+$1c`) are still in the last
   step's quarter tile. Objects crossing used to keep this step's pose in every
   in-between frame, and a crossing viewed object meant no in-between frames at all:
   about one step in two in the fast chase view. That exact frame costs 20-120 lines more; its
   prediction is the last such frame's cost (`cost_r`, `cost_e` the others').
   The terrain's tile changing in a step (the camera crossing a tile edge: every few
   steps in the look down over sea, demo 1 `$2b0`) used to mean no in-between frames,
   so the view stopped for a step and jumped. Now each in-between frame sets the tile
   from its blended poses as `$f54e` does (`bl_tile`, before the camera code), and when
   the step reloads (its exact frame does) a frame past the edge reloads the tiles for
   its tile once (`ld_tile`: the tile the loaded ones are for, the last step's at the
   start). Outside, such a frame is drawn a second time on the state it left without the
   reload, as `ex_redraw` does the exact frame (`bl_again`; else demo 3 lost the aircraft
   for a field at `$b0`+73 fields). The camera's `$3acea` and `$3acf2` are its x and z in
   its tile, `-(x & $3fffff)` of `$3acf6`/`$3acfe` (`$1dcca`): across a tile edge they
   jump a tile, so they are taken from the blended `$3acf6`/`$3acfe` when both steps'
   snapshots hold that relation (blended straight, the camera went to the middle of the
   tile: shifted land and no aircraft).
3. Save hunk 71, hunk 72 from `$43300` (the instruments' per-buffer lists `$437c8`,
   `$437f0`) and hunk 73 (19 KB, `bl_save`). A blend frame writes only hunks 71-73
   (`blenddiff` over cockpit and outside scenes); hunk 73 holds the object passes' lists
   (`$43a4a`, `$440da`) with per-entry animation counters. The rest of hunk 72 is the
   drawing's own work buffers (`$3d43c`, `$3fe3c`, `$4043c`, `$40a3c`, `$4103c`,
   `$4163c`): only drawing code reaches them (`globals.py who`; `$3d43c` from the tile
   loader `$1001c` and the terrain drawing in hunks 8-10), so they are not restored. Since
   the 7-field demo steps, `$3d539`-`$3d5d9`, `$3d622`-`$3d669` and `$41095`-`$4109f` differ
   from the original's at every compared frame counter; the rest of the state is the
   original's (statecmp), and the drawn 3D view is identical at all 96 (piccmp).
4. For each, shown at field k (1 to `tick_l` - 1): write the poses k/`tick_l` of the way
   (objects of the same type in both snapshots that moved less than 2^20 units; angles the
   short way round; the matrices built from the blended angles by `$22032`, the step's
   own code, as element by element they are no rotation; the tile words as above), run the view's matrix code and the camera on them (`$22074` in the
   cockpit, `$22188`, the matrix part of `$22092`, outside; then `$f45e`), and draw:
   `$f770`, `$19d28`, `$22e38`, `$1f19c` (as `$11ba`), `$231f6`, the object passes and
   tables (as `$11e0`-`$1274`), the HUD in the cockpit (`$25238`, `$2548a` the dashboard's
   top over the view, `$27d78` the HUD itself; not when the viewed object is type `$30`, as
   `$12a4`) or the outside view's speed and altitude text (`$26a10`, `$26ade`, `$2697a`,
   `$26db2`, as `$13f8`), `$1fc58`, `$1fab6`. In a look direction the camera's angles
   are blended too (`lk_hook` for the `bsr $225b8` at `$22366`): each step's are taken out
   of a matrix built from its angles, and blended. Straight down `$225b8`'s pitch cosine
   is near 0 and the heading and roll come from dividing small elements, so they jitter
   between poses (the original's frames about 1.5 degrees a step in demo 1's look down);
   taken from each in-between frame's pose they turned the view 2-5 degrees back and
   forth a field. Not the simulation's `$19a5e`, not `$3d4c`,
   `$4aa0` (sound), nor the panel's instruments.
5. The panel's rows (after the view's `$3aa3c` rows: 145-199 in the cockpit, 168-199
   outside, the speed and altitude strip; no in-between frames with a taller panel than
   145 rows' stash; each stash keeps its own rows): the HUD calls draw there too,
   and the panel's instruments keep per-buffer records of what each buffer shows. So the
   first time a buffer gets an in-between frame its own panel rows are stashed, and after
   drawing the panel rows of the last exact frame are put in (from the buffer on screen,
   or from the stash when this is that buffer). The stash goes back before that buffer's
   next exact frame. Each buffer's panel is then always the one its exact frames drew.
6. Restore hunks 71-73 from `bl_save`, less what the VBL server (`$3a82c`-`$3a831`,
   `$3a958`-`$3a95d`) and the swap (`$3a724`) write meanwhile.
7. Publish at field (last step's swap) + k, never twice in a field: `WaitBOVP`, the
   view's copper lists by `$3a724`, the palette into them (`bl_pal`), `LoadView`, flip
   `$3a724` (the swap `$827c` less its palette work). Each buffer has its own copper
   lists, and the VBL server's fade (`$9440`: level `$3a958` toward `$3a959`, a step every
   2 fields out, 3 in) loads each step only into the list on screen; the swap reloads the
   final palette after a fade (`$3a95c`). With a new buffer every field, every step of a
   fade-out landed on one buffer and the other stayed unfaded: the picture flickered
   between faded and not (Esc in flight). So `bl_pal` loads, into each list as it is
   published, the fade's level from `$19fa4` while fading, or `*$3a718` while a reload is
   pending, and the game's own swap does the same at its `LoadView` (`bl_swapview`).

The carrier's radar is not blended: its model has 16 orientations, picked by the frame
counter (`$3a992` & 15 at `$13604`/`$13612`), one a step, so it turns at the step rate
(12.5 a second flying, 7.1 in the demos). Advancing it in the in-between frames as well
would turn it 4 to 7 times as fast; the original's speed follows its frame rate.

Then the exact drawing runs on the state the original's runs on. With one in-between frame
it goes to the buffer of the last exact frame, so a buffer can miss exact frames for a
while. Its stash (5.) then misses what the game drew meanwhile on frames it believes
alternate between the buffers: instrument updates drawn on two frames in a row, and the
full panel redraw after a view change (`$3a8ef`; without this the cockpit's instruments
came back under the outside view). So once two exact frames in a row go to one buffer,
the other one's next exact frame (`panel_exact`) starts from the panel rows and the radar
list (`$437c8` + 40 x buffer, the game's only per-buffer panel record, read by `$25cf2`)
of the buffer with the last exact frame, not from its stash.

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

With `pl_raster` (step 5, enhanced, Fast RAM) the polygons, the background and the thin
lines are the CPU's, on the blitter's registers and pixels (the 3D view of the demo's
pictures identical, `piccmp.py`; the state the blitter build's):
- `$24a2a`, a polygon: `$24cd6` draws its edges into the mask (`$3a79a`, now in Fast
  RAM) as one-pixel-a-row XOR lines (`rs_line`: the blitter's line mode with SING, its
  octants, error terms and sign; the start is a byte address, its bit 0 ignored as by the
  blitter) and leaves the fill (`$24ec0`: descending, inclusive, `BLTCON1` `$000a`) to
  `rs_poly`, which picks the planes and kinds as `$24a2a` (bit k of `$3a79f` the plane at
  12 - 4k; xor by `$3a7a2`, or/and-not by `$3a7a0`, or `$3aa0e` without a pattern, D4
  kept as the game's) and then per row fills the mask into a row buffer (a byte table,
  carry from bit 0 up), clears it and applies each plane's kind where filled. The copy
  kind (`$3a7a4`) and the patterned `$24fda` stay separate blits by the CPU.
- `$2486c`, the background: rows 1 to `$3aa3c` of each plane by the CPU (40-byte
  `movem`), then the ground (`$249be`-`$249ec`): its edges into the mask instead of plane
  3, one pass writing plane 3 with the filled words and clearing plane 2 under them with
  `$3a953` (rows from 1 were just cleared; row 0 is never drawn).
- `$2455e`, a thin line in the colour's planes: the line (no SING) walked once into word
  offsets and pixels, then set or cleared in each plane.
- `$23cb2`, a disc (from the object routines in hunks 10, 13, 15 and `$1fc1c`): a span
  table, then per row one blit per plane (`BLTCON0` `$3fa` or `$30a` by the colour
  `$3aa0c`'s bit, A the constant `$ffff` under the first and last word masks from the
  game's tables at `$23e2e`/`$23e76`). `rs_disc` writes the same words.
- The view in Fast RAM: from the background (`rs_back`, at the start of `$22e38`'s
  drawing) to the end of the frame the view's rows are drawn into shadow planes in Fast
  RAM laid out as the real ones (each plane's offset from the first kept: the disc code
  steps 8000 bytes a plane). The drawing list `$3a76e` points at them from the
  background to the end of the object passes (`$1274`), and again around each later
  routine that draws into the view: the dashboard's top (`$2548a`; its one blit, D = B |
  C & ~A, by the CPU), the HUD (`$27d78`), `$1fc58`, the fixed ground objects (`$1fab6`)
  and the message text (`$277b2`); `bl_frame` the same. The panel's instruments (blits)
  and the outside view's speed and altitude text draw into the real planes in between.
  Everything that draws into the shadow is the CPU's: the only blits left are the panel's
  instruments (`$25238` and the rest of hunk 37's tree, all into the panel's rows) and
  the debug overlay (`$24b1a`).
- At the end of the frame (`$150a` after the message text; `bl_frame` before it
  publishes) rows 1 to `$3aa3c` go to the real planes. Each buffer has a mirror in Fast
  RAM of what those rows of its planes hold (the frame last copied there), so only the
  longs that differ from it are written, and the mirror with them. Of about 6900 longs a
  frame 6% differ in the cockpit, 13-18% outside; comparing two Fast RAM copies costs
  about 12 lines on the 030. A frame published without going through the shadow (no
  `rs_flush` before `tick_clock` or `bl_frame`'s publication), a change of `$3aa3c` or of
  the buffer's planes, and leaving flight make the mirrors invalid; the next frame into
  that buffer is copied whole. The check was a comparison, at each frame's start, of the
  front buffer's view rows with the shadow: after the change only the frames around a
  view change differ, and the HUD, the dashboard's top and the ground objects no longer
  do (before, they were drawn into Chip RAM after the copy). On the 030 the copy went
  from 78 to 17 lines and the HUD's drawing off the Chip bus: cockpit exact frame 258 to
  188 lines, outside 209/201 to 110/98.

The panel's instruments still use the blitter; the CPU waits for it before it writes a
plane.

Before (the blitter build, `norast`):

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

The `enhanced` build (`CUSTOM1=1`, a step every 3 fields; `tools/fieldrate.sh`):

| Frames | a500-1.5m | a1200-fast | a1200-030 | a1200-040 |
|---|---:|---:|---:|---:|
| `$010`-`$040` | 14.21 | 6.06 | 3.90 | 3.90 |
| `$040`-`$080` | 12.47 | 5.42 | 3.70 | 3.69 |
| `$080`-`$0c0` | 13.33 | 5.89 | 3.81 | 3.81 |
| `$0c0`-`$100` | 9.39 | 3.72 | 3.17 | 3.19 |
| `$100`-`$140` | 7.34 | 3.08 | 3.02 | 3.02 |
| `$140`-`$180` | 7.45 | 3.25 | 2.98 | 2.98 |
| `$180`-`$1c0` | 7.84 | 3.12 | 3.00 | 3.00 |
| `$1c0`-`$200` | 9.98 | 4.06 | 3.12 | 3.12 |
| `$200`-`$240` | 12.88 | 5.03 | 3.30 | 3.30 |
| `$240`-`$280` | 11.98 | 4.61 | 2.91 | 2.91 |
| all | 10.60 | 4.38 | 3.28 | 3.28 (15.3 steps/s) |

The 030 and 040 hold 3 fields where a frame fits (the cockpit; under 3 is catch-up after a
late step) and are blitter-bound outside; the A1200 is renderer-bound everywhere; the A500
keeps the original loop (10.58 before). The demo's state against the original's at 63 frame
counters (`demo_states.sh` with `WHD='CUSTOM1=1 CACHE'`, `statecmp.py` less a second
original run): 14-31 bytes a frame, not growing, all real time: `timer.device`'s time
(hunk 2 + `$299e`, `$3abaa`-`$3abce`), the field counter, the fps (`$3a998`, `$3ab9e`-
`$3aba1`), flight time (`$3a9cc`), the one-second timers (`$3a93c`, `$3a93e`) and the
instrument state that shows them (`$3a8cf`-`$3a8d8`, `$3a8f4`, `$3aa7d`, `$3abd8`-`$3abdd`,
`$3a93b`). The object table, the camera and the rest of the simulation are identical at
every compared frame.

With the frames between steps (step 4), the same build. The demo's state against the
`noblend` build's (the same allocations, never blending; `demo_states.sh` on the 040 with
an instant blitter, where in-between frames are drawn): at 96 frame counters at most 34
bytes differ, all real time: `timer.device`'s time, the field counter, the fps, flight
time, the one-second timers and the instruments showing them. The object table, the
camera, the passes' lists, the instruments' records and every pointer are identical.
Against the original the bytes are the same plus pointers (the larger fast memory moves
the game's allocations).

Pictures shown (`tools/shown.sh 120 1e0 260`, of 200 fields, before `toframe` read hex: from `$78`, straight on, and from `$104`):

| Setup | from `$78` | straight on | from `$104` |
|---|---:|---:|---:|
| a1200-040, instant blitter | 47.0 fps | 44.5 fps | 47.5 fps |
| a1200-040 | 16.8 | 15.4 | 16.9 |
| a1200-030 | 16.8 | 15.0 | 17.0 |

Fields per step (`fieldrate.sh`) are unchanged: `a1200-fast` 4.33 (`noblend` 4.32), the
030 3.28, the A500 10.60. With a real blitter a frame takes more than a field on every
machine, so the hold keeps the in-between frames off; they wait for step 5. An in-between
frame costs 160-240 lines on the 040 with an instant blitter (the exact frame from the
hook 110-180), the copies included.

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

## Validation

The `enhanced` build after step 5 (step 6 of open-work.md).

- **The demo's state.** `demo_states.sh` (the 040 with an instant blitter, where
  in-between frames are drawn) of JOTD's 2.0 (then the release build, now `shipped`) twice, of `enhanced` with `CUSTOM1=1 CACHE`
  and with `CACHE` (the original loop, regulated), compared by `statecmp.py` against the
  original less what its second run differs in. At all 96 frame counters the object
  table, the camera, the passes' lists and the rest of the simulation are the original's.
  Both differ in the allocation pointers (hunk 2 around `$0a6b9`-`$0d0b3`, the plane
  lists `$3a712`-`$3a79d`, `$3aa18` the drawing's plane, `$42849`), real time
  (`timer.device`'s time `$3abad`-`$3abd5`, the field counter, flight time, the
  one-second timers `$3a93c`-`$3a949` and the instrument text showing them,
  `$3a8cf`-`$3a8d8`, `$3a8f4`, `$3aa7d`-`$3aa89`). `CUSTOM1=1` adds the fps (`$3a998`,
  `$3ab9e`-`$3aba1`), which buffer a frame lands in (`$3a725` and the radar lists
  `$437c8`/`$437f0`), the drawing's own work buffers in hunk 72 (`$3d766`-`$3d77d`, which
  the blitter's polygons used, `$4046a`-`$404f3`, `$40a77`-`$40aa1`; only drawing code
  reads them) and, at `$27f`-`$280` after the demo's cut to the cockpit, the text and
  cache of two outside-view instruments (`$3a8b6`-`$3a8ba`, `$3a9ae`-`$3a9b1`). Those
  follow when the cut lands, which follows real time: `noblend` differs from the original
  there too, and an earlier `enhanced` run did not.
- **World time against wall time.** `FIELDS=1500 shown.sh` from `$6e` (the ticks are the
  frame counter's steps): the 030 500 ticks in 1500 fields with in-between frames (48.6
  pictures a second) and without (`noblend`, 16.7); the 040 500 (38.2). The stock A1200
  300: its exact frame takes 5 fields, and a frame-stepped game then steps once a frame
  (the original on any machine does).
- **Input.** `$1514` drains the keyboard queue (`$8da6`, `$daa0`), takes the mouse (`$5e84`)
  and through `keyboard_test` the CD32 pad's keys; its only caller is `$1130` at the
  frame's start, and nothing the in-between frames call reaches it. A 50-field 030 profile
  (`prof.py --count`): `$1514` and `$8da6` 16 times against 17 swap calls (`$7efe`; the
  window cuts one), none in the fields of the in-between frames. Hunk 39's `$2667a` reads
  the mouse deltas for a display only.
- **The in-between frames.** `f18.py swaps 9` at `$120` (cockpit), `$1e0` and `$260`
  (outside) on the 030 and the 040: the horizon, the aircraft, the HUD's altitude and
  speed (2745, 2750, ... in 5 ft steps) and the outside strip's figures move between the
  exact frames; the panel's instruments keep the exact frame's values. The stock A1200
  draws none there (4-6 fields a frame). After the cut to the outside view the strip's text
  is in colour 13 (plane 3 not cleared) at `$1de`-`$1e0` and right from `$1e1`; the
  2.0 on the 030 shows the same frames the same (the ReadMe's third bug).
