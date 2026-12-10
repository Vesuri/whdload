# Open work

No changes to the released slave yet. `src/` is JOTD's 2.0 source plus measurement-only
builds (`nolimit`, `render2a`, `render2b`: development.md) that leave the release bytes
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
   state for the couplings. How to get that exact draw with a 15 Hz tick is open
   (Decisions).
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
- **Open: the exact draw per step.** The original draws each step's exact state once, and
  the next step reads what that draw computed. With interpolation the frames show blends,
  so one of: (a) a tick on a field (16.7 Hz, 3 fields, or 12.5 Hz, 4 fields on PAL): the
  tick's first field is the exact state (blend factor 0), drawn as the original does;
  the other fields are blends, drawn and then undone. No extra cost, the demo stays exact;
  smooth only while a frame fits in a field (below that the exact frame is sometimes late
  by a field). (b) 15 Hz plus a draw of the exact state with the drawing switched off at
  each step: exact and smooth at any frame rate, but it costs the draw's CPU work once
  more per step (the object passes are 17-35% of a frame on the A1200). (c) 15 Hz and
  let the simulation read what the last blend drew: no cost, smooth, but no longer the
  original's state sequence, it differs by machine, and each coupled value needs a rule.
- **As far as needed for 50 fps, within reason**: blitter work moves to the CPU on fast CPUs
  where that measures faster (sibling projects have done such conversions; reuse them).

## 2. The ReadMe's known bugs

Not started. Text disappears too quickly to read (the mission description); in demo mode
the plane on the carrier pops in and out in the outside view; the third-person view's
heading, speed and height indicators glitch (drawn to the shown display, or a missing
blitter wait). Reproduce each first. The swap (`$827c`) starts the next frame's drawing
right after `LoadView`, into the buffer still on screen until the next vertical blank; check
it against the third bug.
