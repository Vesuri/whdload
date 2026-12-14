# Open work

`src/` is JOTD's 2.2 source as upstream has it, plus Enhanced framerate in progress
(`src/enhanced.i`, below): the slave header is version 17 for `ws_config`, and the rest of
JOTD's code is unchanged. The game directory unpacks, builds and boots to the title sequence
on the a500 and the a1200 ([development.md](development.md)).

Nothing is released from here. A release needs a new slave version with a dated
`$VER: <name> <version> (dd.mm.yyyy)` string (2.2's has the date only in JOTD's builds) and a
ReadMe entry above JOTD's history.

## Enhanced framerate: where it stands

Steps 1.2, 2 and 3.1 are done: the camera moves by time, a VERIFY build makes demo games
repeatable, and no 68020 or better is capped by the boot benchmark. Step 4.2 (the stack in
Fast RAM) was tried and dropped: the game reads and writes its stack area at fixed addresses.
Next is step 4.1 with step 5.3, then step 5 from 5.1. The details and figures are in [internals.md](internals.md) (the
frame loop, shots, what moves per frame, Enhanced framerate, memory, measurements).

- **Game time is already right for the balls.** A shot is simulated before it is shown, one
  physics step per record, and played back by the VBL at one record per PAL field. A frame
  shows the record of the field it starts in, so the balls move at the same speed at any frame
  rate (A500: one record a field through three demo shots, drawn at 11.7-16 fps). The correct
  simulation rate is that 50 Hz step, and since it equals the display rate there is nothing
  to interpolate: at 50 fps every record is shown.
- **The camera was per frame; with the option it is by time.** The camera moves, the camera
  icons and the TV camera's pitch advanced a fixed amount per frame drawn. With the option
  they advance at one original step every 3 fields, at any frame rate: a camera move takes 48
  fields on the a1200-040 at 36.6 fps and on the A1200 at 18.1 fps (14-28 on the 040 without
  the option, 53-65 on the A500). The mouse camera control was never per frame: it follows the
  pointer's position.
- **Frame pacing.** A boot benchmark caps the A500 at 3 fields a frame; every 68020 and up
  measured gets 1. The swap waits for lines 249-261, so rates are 50/n.
- **The bottleneck is the Chip bus.** On the a1200-040 with `CACHE` the camera route runs at
  25.0 fps: drawing takes about 1.23 fields against about 0.96 available, and 88% of the
  time is Chip-bus access (the instruction cache serves the code). The a1200-030 is also at
  25.0, the A1200 at 13-16.5 and the A500 at 8.5-12.5.
- **Nothing of the game is in Fast RAM.** The slave has no expansion memory. In a
  moving-camera frame 61.5% of the accesses are to the screens and must stay in Chip; the
  other 38.5% (the work area below `$5ed0`, the image's tables and variables, the stack) could
  be in Fast RAM.

## Enhanced framerate: the plan

The repository's pattern: one option, `CUSTOM1` **Enhanced framerate**, applies on a 68020 or
better; the 68000 keeps the original loop with the option on or off; the installed icon sets
`CUSTOM1=1` and `CACHE`, and the slave does not set caches. Bug fixes stay always on. The
target: 50 fps with the balls and the camera at the right speed on the a1200-040 (and the
a1200-030 if it gets there), measured on the camera route and a demo game.

### 1. Harness (no slave change)

1. `tools/jws.py` (route, demo, frames, aprof), `tools/aprof_report.py` and `tools/census.py`
   exist ([development.md](development.md#driving-and-measuring)).
2. Done: a VERIFY build (`make verify`) takes the time out of the random number generator
   and resets it at every rack, so a demo game plays the same shots in every run, machine and
   build (`tools/demo_run.sh`, `tools/demo_compare.py`). The same shots on the A500 and on
   the 040 with the option off and on show that nothing touched the physics.
3. A frame differential, `tools/framecheck.py`, on `census.py`'s replay: run the frame
   routine from the same snapshot with the original code and with the patched code (the
   slave's routines assembled and placed as the slave places them) and compare the screens and
   the work area. Every drawing change in step 5 must give identical bytes.

### 2. Game time (enhanced only)

Done ([internals.md](internals.md#enhanced-framerate)). The per-frame camera state was found
by reading the code (the camera moves, the icons and their speed-up, the TV camera's pitch
steps and its frame count). The TV camera's height turned out to follow positions, not halve
per frame. Each now advances by the fields the frame took, at one original step every
`CAMERA_FIELDS` fields (3), with remainders carried; a camera move shows the camera for the
field after the frame's start. Checked with VERIFY demo games: the same shots and resting
views on the 040 with the option off and on, the A1200 and the A500; with the option, moves
and follows take the same fields at 36.6 and 18.1 fps (within a frame); the camera route ends
at the same camera as before. Left to watch for: per-frame state outside the camera (menus,
the cue) that the demo game does not reach.

### 3. Frame pacing (enhanced only)

1. Done: with the option the swap takes speed class 0 (`$3b720`, its only reader), so no
   68020 or better is capped at 2 or 3 fields by the benchmark; real Chip timing can differ
   from FS-UAE's.
2. Optional, if the balls look a field late at 50 fps or uneven when frames alternate between
   1 and 2 fields: take the record of the field the frame will be shown in (`$5b78` + the
   fields until the swap, clamped to `$5b7a`) instead of the field it starts in. The records
   are all computed before the playback, so no prediction is involved.

### 4. Fast memory for the slave

1. Ask for optional expansion memory (a negative `ws_ExpMem`, 64 KB to begin with) when step
   5.3 needs it. WHDLoad sets it to 0 when there is none: then the Fast RAM steps are skipped
   and the rest still applies (`ws_Version` 17 and `ws_config` are in already).
2. Dropped: the supervisor stack stays at `$3f0`
   ([internals.md](internals.md#memory)). Moving it to Fast RAM took the route's drawing
   from 1.24 to 1.15 fields a frame on the 040 (aprof), but the game reaches its stack area
   at fixed addresses through pointers that are 0 or small plus an offset, so with the stack
   moved those see stale words: the demo game crashed (the collision sound's balanced exit
   depends on the word at `$3d6` being 0) and, with that read redirected, drew its frames in
   2-3 fields where the original takes 1. Five more sites in one minute of a demo game, so
   redirecting them one by one is not safe.

### 5. Less Chip work per frame (enhanced only, in this order)

Each step: build, `framecheck` identical, aprof of the route on the 040 without MMU model,
frame rates on the a1200-040 and a1200-030 with `CACHE`. Stop when the route and the demo
draw every frame in about 0.9 field or less. The prizes are from the 040 profile and census
(about 2 colour clocks a Chip access, 70,938 a field).

1. **The backdrop fill under the cloth.** With a moving camera every view line is filled
   with the backdrop (`$3b802`, `$3b8fa`: 6,840 longword writes, 22% of the frame's accesses,
   about 0.2 field) and the cloth's polygon then overwrites most of it with opaque spans
   (all four planes). Fill only the whole words outside the cloth's span on each line (its
   edges from the transformed corners) and keep the fill elsewhere. A blitter fill instead is
   no shortcut: a D-only blit writes a word every two memory cycles, half the rate of the
   040's `movem.l`, and pays only where it overlaps CPU work that leaves the Chip bus free
   (after step 3 below). The same applies to the still camera's background restore (`$3b9d8`,
   a CPU copy: 10% of a demo game's time).
2. **Longword spans.** The span fillers write a word to each plane per 16 pixels; write the
   whole longwords in a span's middle as longs (a plane's row is 40 bytes, a long is 32
   pixels). Prize: up to half of the middle writes, about 2,000-3,000 accesses (0.07 field).
3. **Register-addressed data to Fast RAM.** Extend `census.py` to record which instruction
   set each address register (its provenance), giving the base-address loads of the hot
   arrays: the transformed vertices `$600`-`$2e00`, the polygon and ball structures
   `$4a00`-`$4e00`, the fillers' tables `$16100`-`$16700` and `$1f600`, the ball data at
   `$56c00`. Patch those loads to copies in the expansion memory (tables copied at start; keep
   anything the blitter or the display reads in Chip). Prize: up to about 7,000 accesses a
   frame, 0.2 field.
4. **The absolute-addressed globals**, only if still short: the transforms (`$1329a`,
   `$137d8`, `$13ee8`, `$1480e`, `$1491e`: about 0.2 field of Chip time together) reach their
   globals at `$4f00` by absolute words, which cannot point to Fast RAM. Re-host those routines
   in the slave with their globals in the expansion memory, the same arithmetic, entered from
   the originals (`PL_P`), checked by `framecheck`.
5. **Triple buffering**, if the heaviest views still take more than a field: a third screen
   (32 KB of Chip beyond `$80000`, so `ws_BaseMemSize` grows) lets drawing go on while a
   finished frame waits for its window, giving rates between 25 and 50 (5 frames in 6 fields,
   say). Only with step 3.2, so that each frame shows its own field's record.

Estimate, to be measured: steps 5.1-5.3 take the route's drawing from about 1.23 to
about 0.8 field on the a1200-040. The A1200 without Fast RAM gains only 5.1-5.2 and stays well
under 50; the A500 does not change.

### 6. Validation and release

1. The minimal matrix: a500 (option off and on: the original's frames and records), a1200,
   a1200-030 and a1200-040 with `CACHE`: the route's frame rates, a demo shot's records
   (identical to the original's, one a field), camera moves and the route's end camera equal
   at 25 and 50 fps. A functional boot on the a1200-060 once the 040 works. FS-UAE's 040 is an
   instruction count, so the frame rates need the user's real hardware too.
2. A new slave version with the ReadMe entry, the icon's `CUSTOM1=1` and `CACHE`, credit to
   JOTD and Girv as now.

### Decisions

1. **The camera's rate** (decided 2026-12-14): time-based, the same speed at any frame rate
   and smoother up to the display rate (step 2), at one original step per `CAMERA_FIELDS`
   fields: a constant in `src/enhanced.i`, 3 to begin with (16.7 Hz, about the A500's speed).
2. **How far to go** (2026-12-14): steps 1-5.3 first; whether the re-hosted transforms (5.4)
   and triple buffering (5.5) are needed is decided after those are measured.
3. **Shot computation.** No frame is drawn while a shot is computed and while the computer
   player tries shots: up to 75 fields in a demo game on the a1200-040, 255 on the A500. The
   physics works on the same Chip data; moving its state (`$5484`) to Fast RAM would shorten
   those pauses. Not part of the frame rate; worth doing while step 5.3 is open.

## Other candidates

1. **NTSC.** The playback is per field, so at 60 Hz a shot runs 20% fast, as in the original.
