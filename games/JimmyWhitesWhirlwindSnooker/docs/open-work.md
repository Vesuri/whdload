# Open work

`src/` is JOTD's 2.2 source plus Enhanced framerate (`src/enhanced.i`, below): the slave
header is version 17 for `ws_config`, the expansion memory an optional 40 KB, and the rest of
JOTD's code is unchanged. Released as 3.0b (14.12.2026): `make dist` repacks JOTD's install
package with the slave, the ReadMe (3.0b above JOTD's history) and `release/Install`, which
writes `CUSTOM1=1` and `CACHE` into the installed icon.

## Enhanced framerate: where it stands

Steps 1.2, 2 and 3.1 are done: the camera moves by time, a VERIFY build makes demo games
repeatable, and no 68020 or better is capped by the boot benchmark. Step 4.2 (the stack in
Fast RAM) was tried and dropped: the game reads and writes its stack area at fixed addresses.
Steps 4.1 and 5.1 are done: with Fast memory the frame is drawn in a Fast buffer and its
view copied to Chip once, which takes the a1200-040's camera route from 25.0 to 37.8 fps and
a demo game from 40.8 to 44.1. Steps 5.3 (the ball and filler tables and the ball variables
in Fast RAM) and 3.3 (the swap's window to line 300) took the route to 43-45 fps. Step 6 is done and 3.0b
released; steps 5.4 and 5.5 are left for later. The details and figures are in [internals.md](internals.md) (the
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
  measured gets 1. The original swap waits for lines 249-261, so rates are 50/n; with the
  option it may also swap on lines 263-300 on PAL (below the display, before the VBL that
  loads the shown buffer), so frames just over a field are not held a whole field more.
- **The bottleneck is the Chip bus.** On the a1200-040 with `CACHE` the camera route ran at
  25.0 fps: drawing took about 1.23 fields against about 0.96 available, and 88% of the
  time was Chip-bus access (the instruction cache serves the code). The a1200-030 is also at
  25.0, the A1200 at 13-16.5 and the A500 at 8.5-12.5.
- **The frame is drawn in Fast RAM (step 5.1).** With the option and Fast memory the 3D view
  is drawn into a buffer in the expansion memory and copied to the Chip back buffer once, so
  the backdrop fill and the span fillers' read-modify-writes no longer reach the Chip bus:
  a frame makes 13-48% fewer Chip accesses (`tools/framecheck.py`, 14 frames, identical bytes).
  The rest of the game's data (the work area below `$5ed0`, the image's tables and variables)
  is still in Chip RAM: step 5.3.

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
3. Done: `tools/framecheck.py` replays a frame from a snapshot of the patched game (Chip
   RAM, the slave and its expansion memory, at the frame routine's entry) with the slave's
   drawing patches and with the original instructions put back, and compares Chip RAM
   ([development.md](development.md#driving-and-measuring)). Every drawing change in step 5
   must give identical bytes.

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
3. Done: **the swap's window reaches line 300 on PAL** (`enh_Window`). A frame that ends
   after line 261 swaps before the VBL instead of waiting for line 249 of the next field.
   It cannot give 50 fps to frames over a field (each still has one field), but it gives
   them rates between 25 and 50. Camera route on the a1200-040 with `CACHE`: 39.2 to 43.2 fps
   (VERIFY builds; the zoom phase's 59 frames in 100 fields became 79 in the release
   build); the a1200-030 from 29.8 to 36.0; the A1200 with `CACHE` from 21.2 to 21.5, its
   demo from 25.3 to 30.3 (VERIFY, the same shots); the 040's demo from 43.4 to 43.6.

### 4. Fast memory for the slave

1. Done: the slave asks for 36 KB of optional expansion memory (`ws_ExpMem` -$9000) for the
   Fast buffer. WHDLoad sets it to 0 when there is none and puts it in Chip RAM on a machine
   without Fast RAM (the A1200): below `$200000` the Fast RAM steps are skipped and the rest
   still applies. Step 5.3 grows it.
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

1. Done, in place of the planned backdrop skip: **the frame drawn in Fast RAM**
   ([internals.md](internals.md#enhanced-framerate)). The skip was void: the backdrop below
   the horizon is colour 0, the cloth's colour, so the cloth is not drawn over it, and only
   7-33% of the fill's bytes were overwritten unread in two replayed frames. Drawing the whole
   view in a Fast buffer and copying it once instead takes every screen write but the copy off
   the Chip bus. On the a1200-040 with `CACHE` the route went from 25.0 to 37.8 fps (two
   frames in three take one field) and a demo game from 40.8 to 44.1 fps (1,300 frames of
   1,323 in one field); the a1200-030 from 25.0 to 25.2 and from 36.7 to 40.2; the A1200
   (no Fast RAM) and the A500 do not change. The still camera's frame routine (`$62ee`) and
   draw mode 4's (`$63ca`) still draw in Chip.
2. Dropped: **longword spans.** The span fillers' middle words now go to the Fast buffer.
3. **Register-addressed data to Fast RAM.** Begun: the balls' line table (the slave's copy,
   replacing step 5.1's per-frame rewrite of the game's) and the span fillers' mask tables
   are in the expansion memory: about 2,000 Chip accesses a frame less (14 frames
   identical). The a1200-040 route went from 37.8 to 38.8 fps and the demo from 44.1 to
   44.5; the a1200-030 from 25.2 to 30.5 and from 40.2 to 41.0. The ball drawing's
   variables (`$1507e`-`$150a3`, absolute longs) followed: about 900 accesses less, the route
   from 38.8 to 39.2 fps on the 040, the demo the same (43.4, VERIFY builds, the same shots).
   That is as far as this step goes:
   - **The transformed vertices and the polygon and ball structures (`$400`-`$4f00`) cannot
     move.** They are linked by word pointers (`movea.w 14(a1),a2`, `movea.w (a3)+,a4`,
     `move.w a3,20(a0)`), which only reach the first 32 KB. In the full-table view they
     are about 6,300 of a frame's 17,800 Chip accesses, the largest share after the copy
     (6,840).
   - **Copying only the changed longwords does not pay.** Comparing a longword with a shadow
     copy costs about what writing it to Chip does on this CPU, and the frames that are too
     slow change most of the screen (66% while the camera turned), besides the game's
     drawing on the shown screen (`$26c70`, `$3bc6a`, `$183f4`).
   - **The data cache.** WHDLoad's `CACHE` turns on only the instruction cache (CACR
     `$8000`, also with the MMU). `DCACHE` (CACR `$80008000`) let the full-table frames
     reach their copy 13 lines sooner (257 against 270, the 040 without MMU model, where
     FS-UAE does not cache Chip RAM) but did not change the route's or the demo's rate.
   Where the time goes in the slowest view, the whole table while zooming (the timing build,
   [development.md](development.md#driving-and-measuring)): the copy starts about 257-270
   lines after the swap and takes about 63, so the frame needs about 335 lines against 313
   in a field. Turning, with part of the table in view, starts its copy at 182-192.
4. **The absolute-addressed globals**, only if still short: the transforms (`$1329a`,
   `$137d8`, `$13ee8`, `$1480e`, `$1491e`: about 0.2 field of Chip time together) reach their
   globals at `$4f00` by absolute words, which cannot point to Fast RAM. Re-host those routines
   in the slave with their globals in the expansion memory, the same arithmetic, entered from
   the originals (`PL_P`), checked by `framecheck`. In the full-table view the globals are
   about 1,900 Chip accesses a frame (about 17 lines of the 22 the frame is over); the
   structures they work on (step 5.3) stay in Chip either way. Every other routine that
   reads those globals would have to follow, so this is the largest piece of work left.
5. **Triple buffering**, if the heaviest views still take more than a field: a third screen
   (32 KB of Chip beyond `$80000`, so `ws_BaseMemSize` grows) lets drawing go on while a
   finished frame waits for its window, giving rates between 25 and 50 (5 frames in 6 fields,
   say). Only with step 3.2, so that each frame shows its own field's record. A `BaseMem`
   over 512 KB no longer runs on a 512 KB Chip machine, and step 3.3 already gives frames
   just over a field rates between 25 and 50, so the gain is smaller than it was.

Steps 5.1-5.3 and 3.3 are done. On the a1200-040 with `CACHE` the camera route runs at
43-45 fps: turning at 50, the full-table zoom at about 39 (79 frames in 100 fields), whose
frames take about 7% more than a field. Next is the user's choice between steps 5.4 and 5.5
(above) or stopping here for validation. The A1200 without Fast RAM stays well under 50;
the A500 does not change.

### 6. Validation and release

1. The minimal matrix: a500 (option off and on: the original's frames and records), a1200,
   a1200-030 and a1200-040 with `CACHE`: the route's frame rates, a demo shot's records
   (identical to the original's, one a field), camera moves and the route's end camera equal
   at 25 and 50 fps. A functional boot on the a1200-060 once the 040 works. FS-UAE's 040 is an
   instruction count, so the frame rates need the user's real hardware too.
2. A new slave version with the ReadMe entry, the icon's `CUSTOM1=1` and `CACHE`, credit to
   JOTD and Girv as now.

Done for 3.0b (14.12.2026), the release slave with `CUSTOM1=1 CACHE`: route 44.0 fps on the
a1200-040, 36.0 on the a1200-030, 21.5 on the A1200 and 10.5 on the A500, the same end camera
on all four; demo games ran on each. `release/Install`'s icon block, run under Installer 43.3
on the plain and the NewIcon icon, writes `CACHE` and `CUSTOM1=1` beside `SLAVE` and
`PRELOAD`. No 060 boot and no real hardware yet.

### 7. After 3.0b: the Chip bus on real hardware

3.0b on a real A1200 with a 68040/40 and Zorro III Fast RAM was disappointing (the user,
2026-12-15). FS-UAE's 040 is an instruction count, so the cycle-exact `a1200-030` (68030/50)
is the reference here. The route, release slave, `CACHE`: with the option the zoom draws at
25.0 fps and the turn at 47.0 (without it 25.0 and 25.0); 32 MB of Zorro III Fast RAM in
place of the preset's Zorro II (`--fast_memory=0 --zorro_iii_memory=32768`) gives the same.
An aprof capture of the zoom (100 fields, 50 frames, no MMU model) puts a frame at 142,000
colour clocks against a field's 70,938: the game's code 92,000 (81,000 of it Chip-bus time,
37,800 Chip accesses, 61,800 instructions) and the slave's fill and copy 50,000 (FS-UAE times
its Fast RAM accesses like bus accesses, Zorro III too, so this share reads high).

The game's code is in Chip RAM, so on the 68020/030 (256-byte instruction cache) every
instruction fetched outside the cache is a Chip access too. A replay of frame snapshots with
cache models (Unicorn, the frame routine `$3b646` to the swap) splits a frame's Chip
accesses:

| Frame | Instructions | Code fetches, 030 cache | Code fetches, 040 cache | Game data | The copy |
|---|---:|---:|---:|---:|---:|
| close view | 57,237 | 24,432 | 2,652 | 12,147 | 6,857 |
| zoomed out | 30,388 | 11,392 | 2,736 | 6,342 | 6,857 |

Code fetches count a 16-byte line as 4 accesses. The game data is the transform and polygon
work area at `$400`-`$4f00` (16-bit pointers and absolute words), the camera globals at
`$4f00` and the image's own tables, read and written by the routines at `$13300`-`$15400`,
`$3cc00`-`$3fe00` and `$8e00`.

In order:

1. **The 3D routines run from Fast RAM: done** (`enh_CodeFast`, `src/fastcode.i`,
   [internals.md](internals.md#enhanced-framerate)). The route on the cycle-exact
   `a1200-030`: zoom 25.0 -> 50.0 fps, turn 47.0 -> 50.0; the `a1200-040` zoom 46, turn 50.
   Four frames byte-identical to the original's (`framecheck --fastcode`), the copy in
   lockstep with the Chip RAM code over a whole frame, and a 4,000-field VERIFY demo game on
   the `a1200-030` (the copy) and the A1200 (no Fast RAM, the code in Chip) with the same shots
   and camera rests. The expansion memory is 84 KB; the ReadMe's requirement line needs that
   at the next release.
2. **The 3D work area in Fast RAM** (step 5.4, extended): the transform, polygon set-up and
   fill routines re-hosted in the slave with the transformed vertices, the polygon lists and
   the camera globals in Fast RAM, so the 3D view reads and writes only Fast RAM until the
   copy. Removes the game data's 6,000-12,000 accesses; it is the CPU-rendering rewrite.
3. The copy (6,857 longword writes) stays: it is the one Chip transfer a frame needs.

### For the next release

- The ReadMe's requirement line: 84 KB of optional expansion memory (step 7.1).
- A history line for the mouse fix: the pointer no longer jumps back when the mouse moves
  quickly right or down (the original's wrap correction, [internals.md](internals.md#second-list-_p1_pl_v)),
  fixed for the Beau Jolly release, with or without the option.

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
