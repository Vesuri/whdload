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

1. **Measure the rendering ceiling.** An experiment build without the game's 15 fps wait
   (`$197d6`'s loop) and without 2.0's regulation; the sweep on a1200, 030 and 040, and the
   instant-blitter control. This says how far from 50 fps the renderer is per scene.
2. **Finish the split.** Classify the remaining calls of `$1124` (decompiled C, then a
   dynamic check: an experiment build that runs the rendering calls twice per frame must
   leave the simulation state at every frame counter identical to the original's; the demo
   is the oracle). Find where the instruments draw (both buffers or one) and what the
   staggered calls do.
3. **A fixed simulation clock.** The slave's own frame routine replaces `$1124` in enhanced
   mode: the simulation part (input first) runs once per tick due (counted in the VBL,
   bounded catch-up, rebased after pause and menus), the rendering part once per frame.
   `$197d6` keeps its one-second timers and loses its wait. The tick rate is decision A.
4. **Frames between ticks** (decision B). Recommended: interpolation. Snapshot what the
   renderer reads at each tick (the camera: `$3aa04`/`$3aa06`, `$3ab1a`-`$3ab30` and its
   matrix; each active object's position and matrix in the object table), write the
   blended values before each frame's rendering and restore them after, so the simulation
   never sees them. Snap at camera cuts, view changes, spawns and teleports; positions are
   32-bit with the tile in bits 22 up, so differences are plain subtraction; matrices
   blended and renormalised. The instruments show the tick's values.
5. **Raise the rendering ceiling** to reach 50 fps (decision C), each step measured
   against step 1's numbers: the idle blitter interrupt off while the game owns the
   blitter; the per-plane background by the CPU (or a cheaper method) on fast CPUs, in
   parallel with the blitter's fills; then, if still blitter-bound, the lines and fills of
   the busiest passes by the CPU.
6. **Validation.** The demo frame-identical to the original at every tick (enhanced and
   plain); world time against wall time within 1% on every render schedule; input applied
   once per tick; in-between frames dumped and looked at (camera, objects, horizon, cockpit),
   on the minimal matrix (a500, a1200, a1200-030, a1200-040).

### Decisions for the user

- **A. Game speed (tick rate).** 7.2 Hz: the speed the game's own instruments describe (a
  knot is a knot), slower than anyone played it on a fast Amiga. 12.5 Hz: 2.0's regulated
  speed. 15 Hz: the game's own cap. Rates other than these change only the game's speed,
  not its behaviour, because every tick is the original step.
- **B. Interpolation or a 1/50 s simulation step.** Interpolation keeps the original
  simulation byte for byte (the demo stays an exact check) but shows the world one tick late
  (139 ms at 7.2 Hz; extrapolation would hide it and overshoot at sudden changes). A
  1/50 s step means rescaling every per-step quantity of a 33 KB integer flight model, AI
  and weapons (speeds, turn rates, accelerations, fuel, frame-counted timers such as the
  30-frame flares and the `& 7` staggering), with precision loss for increments that drop
  below one unit, and no exact check against the original. Recommended: interpolation.
- **C. How far to go for 50 fps.** Smooth frames at the tick rate need only steps 1-4; 50
  fps on a 68030/040 needs step 5, which replaces blitter work with CPU work on fast CPUs.

## 2. The ReadMe's known bugs

Not started. Text disappears too quickly to read (the mission description); in demo mode
the plane on the carrier pops in and out in the outside view; the third-person view's
heading, speed and height indicators glitch (drawn to the shown display, or a missing
blitter wait). Reproduce each first. The swap (`$827c`) starts the next frame's drawing
right after `LoadView`, into the buffer still on screen until the next vertical blank; check
it against the third bug.
