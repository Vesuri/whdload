# Open work

No slave changes yet. `src/` is JOTD's 2.0 source as upstream has it; the game directory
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
- **Which code is which.** Simulation: input `$1514`, `$1748`, `$41e8`, `$f54e` (with
  `$16af8`, 33 KB), the camera `$22074`/`$f45e`, the frame counter `$3a992`, the one-second
  timers in `$197d6`. Rendering: `$22e38`, `$1f19c`, `$fa24`/`$fa36`, `$1c0ec`, `$72dc`,
  `$fbcc`, the instruments (hunk 39), the swap `$827c`. Not classified yet: `$3c94`,
  `$199ac`, `$43f2`, `$f770`, `$19a5e`, `$19d28`, `$231f6`, `$1ad18`, `$3d4c`, `$4aa0`,
  `$4392`, `$1fc58`, `$1fab6`, `$277b2` and the periodic calls.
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
2. **Finish the split.** Classify the remaining calls of `$1124` (decompiled C, then a
   dynamic check: an experiment build that runs the rendering calls twice per frame must
   leave the simulation state at every frame counter identical to the original's; the demo
   is the oracle). Find where the instruments draw (both buffers or one) and what the
   staggered calls do.
3. **A fixed simulation clock.** The slave's own frame routine replaces `$1124` in enhanced
   mode: the simulation part (input first) runs once per tick due (counted in the VBL,
   bounded catch-up, rebased after pause and menus), the rendering part once per frame.
   `$197d6` keeps its one-second timers and loses its wait; `$1994e`'s fps division needs a
   guard then (it divides by zero without the wait). The tick is 15 Hz.
4. **Frames between ticks**: interpolation. Snapshot what the
   renderer reads at each tick (the camera: `$3aa04`/`$3aa06`, `$3ab1a`-`$3ab30` and its
   matrix; each active object's position and matrix in the object table), write the
   blended values before each frame's rendering and restore them after, so the simulation
   never sees them. Snap at camera cuts, view changes, spawns and teleports; positions are
   32-bit with the tile in bits 22 up, so differences are plain subtraction; matrices
   blended and renormalised. The instruments show the tick's values.
5. **Raise the rendering ceiling** to reach 50 fps, each step measured
   against step 1's numbers: the idle blitter interrupt off while the game owns the
   blitter; the per-plane background by the CPU (or a cheaper method) on fast CPUs, in
   parallel with the blitter's fills; then, if still blitter-bound, the lines and fills of
   the busiest passes by the CPU. Gunship 2000's slave has both: `cl_line` (the blitter's
   line mode by the CPU, exact) and `cf_fill` (scanline spans by the CPU), the fill paying
   from the 68030 up while the 68020 kept the blitter.
6. **Validation.** The demo frame-identical to the original at every tick (enhanced and
   plain); world time against wall time within 1% on every render schedule; input applied
   once per tick; in-between frames dumped and looked at (camera, objects, horizon, cockpit),
   on the minimal matrix (a500, a1200, a1200-030, a1200-040).

### Decisions (10.12.2026)

- **Game speed: 15 Hz**, the game's own cap. With interpolation the tick need not divide
  the field rate: the clock counts thirds of a field (a tick is 10, a field adds 3), so the
  blend factors repeat every 10 fields (3 ticks) without drift; NTSC is 4 fields a tick.
  What is not interpolated (instrument digits, messages, events) changes on a 3/3/4-field
  cadence, as the original's frames did. The world shows one tick (67 ms) late.
- **Interpolation to 50 fps**, not a 1/50 s simulation step.
- **As far as needed for 50 fps, within reason**: blitter work moves to the CPU on fast CPUs
  where that measures faster (sibling projects have done such conversions; reuse them).

## 2. The ReadMe's known bugs

Not started. Text disappears too quickly to read (the mission description); in demo mode
the plane on the carrier pops in and out in the outside view; the third-person view's
heading, speed and height indicators glitch (drawn to the shown display, or a missing
blitter wait). Reproduce each first. The swap (`$827c`) starts the next frame's drawing
right after `LoadView`, into the buffer still on screen until the next vertical blank; check
it against the third bug.
