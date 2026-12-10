# Open work

No changes to the released slave yet. `src/` is JOTD's 2.0 source plus the enhanced
framerate in development (`enhanced`) and measurement-only builds (`nolimit`, `render2a`,
`render2b`), all in builds of their own (development.md) that leave the release bytes
unchanged; the game directory
sets it up on the repository layout: it unpacks, builds (equivalent to the shipped slave,
[development.md](development.md)), and boots on the a500-1.5m and the a1200. `tools/`
drives the demo, maps the hunks, reads profiles and decompiles.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 2.0's has no name and, in our build, no date) and a ReadMe entry above JOTD's history.

## 1. 50 fps at the intended game speed

Goal: render as often as the machine allows (50 fps where it can) while the simulation
advances at its intended rate, on 68020 and better; the 68000 keeps the original loop.

### What is known ([internals.md](internals.md))

- **Simulation and rendering are one routine, one step per frame.** The main loop (`$7ee6`)
  calls the frame `$1124` once per frame; the frame runs input, the simulation, the
  rendering and the instruments in sequence. The simulation advances one fixed step per
  frame whatever the time taken: identical state at equal frame counters on the A500 and
  A1200. Game speed is proportional to frame rate.
- **Which code is which** (every call of the frame: internals.md, "The main loop and the
  frame"). Tick: input `$1514`, `$1748`, `$3c94`, `$41e8`, `$f54e` (with `$16af8`, 33 KB),
  the camera `$22074`/`$f45e`, `$199ac`, `$43f2`, `$19a5e`, `$3d4c` (warnings), `$4aa0`
  (sound), `$4392`, `$197d6` (limiter, one-second timers), the periodic calls, the frame
  counter, `$277b2` (message typewriter). Draw: `$f770` and `$19d28` (preparation),
  `$22e38`, `$1f19c`, `$231f6`, `$fa24`/`$fa36`, `$1c0ec`, `$1ad18`, `$72dc`, `$fbcc`,
  `$1fc58`, `$1fab6`, the swap `$827c`. Mixed: the instruments (hunk 39), whose radar is
  game logic too.
- **Drawing is repeatable but feeds the next step.** Every draw and instrument call run
  twice per frame leaves the simulation state identical to the original's over 544 demo
  frames (internals.md, "The split"). But the draw calls compute values the next step
  reads: the radar's lock and threat state and sound events, object depths, AI inputs
  from `$72dc`. Drawn from an interpolated state, they would feed the simulation values of
  that state; and the draw-owned counters (object animations, blinks) step per drawn frame.
- **The intended step is 0.139 s (7.2 Hz).** From the game's own units (HUD knots and feet,
  isotropic 3D transform): each frame is 0.139 s of flight. The A500 ran 3.5-7 fps, that is
  0.5-1x real time. The game caps itself at 15 fps with `timer.device` (2.1x real time
  there); 2.0's regulation caps flight at 12.5 fps (1.7x).
- **The simulation is cheap**, 1.3-2.2% of a frame. Rendering is everything else, and it is
  bound by the blitter: about 43,400 blitter words a frame in the outside view (31% of them
  the per-plane background), at least 1.4 fields of blitter time a frame from the DMA slots
  alone. 030 and 040 both stop at the game's 15 fps limiter today, so their rendering
  ceiling is not measured yet.
- **Memory is not the problem.** On a Fast RAM machine all code, data, BSS and the stack are
  in Fast RAM already; only bitplanes (which must be) and a cold code hunk are in chip.
- The idle blitter interrupt costs about 7% of a 68020 (WHDLoad + exec dispatch, 69 a field).

### Plan

Behind **Enhanced framerate** (CUSTOM1, 68020+), as in the other games here; bug fixes
always on; the 68000 runs the original loop with the option on or off; caches only in the
icon.

1. **Measure the rendering ceiling.** Done for the 030 and 040 (internals.md,
   "Measurements"): without the game's wait 2.1-2.6 fields a frame in the cockpit, 2.9-3.9
   outside, the same on both CPUs; with an instant blitter the 040 does 1.00 everywhere.
   The CPU fits in a field; the blitter has to give way. The a1200 still to measure.
2. **The split.** Done (internals.md, "The main loop and the frame", "The split"): every
   call classified; the double-draw builds (`render2a`, `render2b`) checked against the
   demo; the draw-to-simulation couplings listed (`tools/globals.py coupled`). Consequence
   for steps 3 and 4: an in-between frame must save the game's state before drawing and
   restore it after, all but the per-buffer bookkeeping of what each buffer shows (the
   instruments' lists, `$437c8`/`$437f0`), and each step needs one draw of its exact
   state for the couplings: the tick lands on a field (Decisions).
3. **A fixed simulation clock.** Done, in the `enhanced` build (`CUSTOM1=1` on a 68020 or
   better; internals.md, "Patches"): while flying, the swap waits for the step's field, a
   step every 3 fields with catch-up up to 2 steps and a restart after menus and pause;
   the frame `$1124` runs unchanged; `$197d6` measures once instead of waiting; `$1994e`'s
   division is guarded. The demo's simulation state is identical to the original's at
   every compared frame counter, the remaining differences all real time (internals.md,
   "Measurements"). The 030 and 040 hold 3 fields a step in the cockpit and take 3.2-3.9
   outside, where the frame does not fit; the A1200 takes 4.4 on average and the A500 is
   unchanged. So the in-between frames of step 4 only have room once step 5 makes frames
   cheaper; until then step 4 is checked where frames fit (the cockpit on the 030/040).
4. **Frames between ticks**: interpolation, on the two fields after each tick. Save the
   game's state (hunks 2, 71, 72, less the per-buffer bookkeeping of what each buffer shows:
   the instruments' lists `$437c8`/`$437f0` and whatever else the check below shows); write
   the blended camera (`$3ab1a`-`$3ab3c` via `$f45e` from the viewed object) and objects
   (position `+$14`-`+$1c`, matrix `+$94` up, in the object table) between the previous
   tick's snapshot and this one's; run the draw calls and the instruments (which show the
   tick's values; their per-buffer lists bring the other buffer up to date); restore.
   Snap at camera cuts, view changes, spawns and teleports; positions are 32-bit with the
   tile in bits 22 up, so differences are plain subtraction; matrices blended and
   renormalised. Check: the demo still identical at every frame counter, and the
   in-between frames dumped and looked at.
5. **Raise the rendering ceiling** to reach 50 fps, each step measured
   against step 1's numbers: the idle blitter interrupt off while the game owns the
   blitter; the per-plane background by the CPU (or a cheaper method) on fast CPUs, in
   parallel with the blitter's fills; then, if still blitter-bound, the lines and fills of
   the busiest passes by the CPU. Gunship 2000's slave has both: `cl_line` (the blitter's
   line mode by the CPU, exact) and `cf_fill` (scanline spans by the CPU), the fill paying
   from the 68030 up while the 68020 kept the blitter.
6. **Validation.** The demo identical to the original at every tick (enhanced and
   plain, `demo_states.sh`); world time against wall time within 1% on every render schedule; input applied
   once per tick; in-between frames dumped and looked at (camera, objects, horizon, cockpit),
   on the minimal matrix (a500, a1200, a1200-030, a1200-040).

### Decisions (10.12.2026, the tick rate revised after the split)

- **Game speed: a tick every 3 fields**: 16.7 Hz on PAL, 20 Hz on NTSC (first 15 Hz, the
  game's own cap; changed with the split, below). The world shows one tick (60 ms on PAL)
  late.
- **Interpolation to 50 fps**, not a 1/50 s simulation step.
- **The exact draw per step: the tick lands on a field.** The original draws each step's
  exact state once, and the next step reads what that draw computed (internals.md, "The
  split"). With 3 fields a tick, the tick's first field is the exact state (blend factor
  0), drawn as the original draws it; the other two fields are blends (1/3, 2/3), drawn
  and then undone. No extra cost, and the demo stays the original's step for step. Smooth
  while a frame fits in a field; slower, the exact frame is sometimes a field late. The
  alternatives were 15 Hz plus a no-drawing pass of the exact state per step (the draw's
  CPU work twice per step) or 15 Hz with the simulation reading the last blend's values
  (not the original's sequence, different per machine).
- **As far as needed for 50 fps, within reason**: blitter work moves to the CPU on fast CPUs
  where that measures faster (sibling projects have done such conversions; reuse them).

## 2. The ReadMe's known bugs

Not started. Text disappears too quickly to read (the mission description); in demo mode
the plane on the carrier pops in and out in the outside view; the third-person view's
heading, speed and height indicators glitch (drawn to the shown display, or a missing
blitter wait). Reproduce each first. The swap (`$827c`) starts the next frame's drawing
right after `LoadView`, into the buffer still on screen until the next vertical blank; check
it against the third bug.
