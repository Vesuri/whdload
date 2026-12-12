# Open work

The release is F/A-18 Interceptor Enhanced 3.0b (12.12.2026, `make dist`): JOTD's 2.0
source with the Enhanced framerate (`IFD ENHANCED`, on unless `SHIPPED`; CUSTOM1=1 and
DCACHE in the four shipped icons). `BUILD=shipped` is JOTD's 2.0 (equivalent to the
shipped slave, [development.md](development.md)), and `nolimit`, `render2a` and
`render2b` are measurement builds on it. `tools/` drives the demo, maps the hunks, reads
profiles and decompiles.

Checked for 3.0b with the icon's tooltypes (`CUSTOM1=1 DCACHE`): the demo's simulation the
original's at its 96 frame counters on the 040 (apart from the known differences, step 6);
pictures a second at frames `$120`, `$1e0`, `$260`: 47.5, 42.5, 46.5 on the a1200-030,
41.8, 28.0, 40.5 on the a1200-040, 11.8 and 8.2 (`$120`, `$1e0`) on the stock a1200, every
one with a tick every 3 fields where the machine keeps up (before the 4- and 7-field
steps of 12.12.2026: demo 1 now 45.0, 48.5, 44.0, 47.0 on the 030 at `$20`, `$120`, `$1e0`,
`$260`, 7.14 fields a tick; free flight 4.00 then, 7.14 since flying went real time); the a500-1.5m runs the
original loop at 10.62 fields a frame. Not tested on a 68060. Demo 3 (the manoeuvres,
`f18.py menu 3`) checked on the 040 every frame from `$68` for 140 frames and every field
across its sequence switches: no green text, the aircraft in every field. Demo 1 every
frame from `$10` to `$8f` and every field across the cuts at `$4c`-`$4f`: the aircraft in
each (the original lacks it at `$4c`, `$4e`, `$4f`).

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
4. **Frames between ticks.** Done, in the `enhanced` build (internals.md, "The frames
   between steps"): at `$1192`, between a step's simulation and its drawing, two
   in-between frames blended 1/3 and 2/3 from the last step's poses (objects, the outside
   camera) to this one's, drawn into the free buffer and shown on the two fields after the
   last step's swap; the exact frame follows on the third. The picture is one step behind
   the simulation. Hunks 71-73 are saved and restored around them, the panel's rows kept
   as the exact frames drew them. They are skipped at cuts and view changes and on the two
   steps after one (the game draws the objects late after a cut); otherwise each
   step draws as many as fit before the exact frame's field (0, 1 or 2), each blended for
   the field it is shown in, with no hold-off. Checked: the demo's state the same
   as the `noblend` build's at 96 frame counters (only real-time bytes differ), and the
   frames dumped and looked at (cockpit and outside: the horizon, objects and the HUD's
   figures move each field). On the 040 with an instant blitter 44.5-47.5 pictures a
   second; with a real blitter no frame fits in a field, so nothing changes on any machine
   (030 and 040 15-17, `a1200-fast` 4.33 fields per step, the A500 10.60) until step 5.
5. **Raise the rendering ceiling.** Done for the 030, in the `enhanced` build with Fast RAM
   (internals.md, "Rendering and the blitter"): the polygons (edges, fill, combines,
   clear in one pass, the mask in Fast RAM), the background with the ground, the thin
   lines and the discs by the CPU, the view (the 3D view, the HUD, the dashboard's top,
   the ground objects and the message text) drawn into shadow planes in Fast RAM and only
   its changed longs written to Chip RAM once a frame; the 3D view's pixels the
   blitter's. Exact frame
   drawing, lines median (200 fields from `$78`, straight on, and from `$104`: what
   `tools/shown.sh 120 1e0 260` measured before `toframe` read its argument as hex):

   | Setup | blitter (`norast`) | CPU |
   |---|---|---|
   | a1200-030 | 1010, 1001, 539 | 188, 105, 94 |
   | a1200-040 | 1104, 973, 572 | 413, 231, 220 |
   | a1200-fast | 1642, 1696, 818 | 1445, 1590, 691 |
   | a1200 (no Fast RAM) | 2418, 2395 | the blitter kept |

   Pictures a second, the in-between frames drawn as they fit (`tools/shown.sh`, 200
   fields from the frame counter; exact and in-between frame lines median):

   | Setup | `$120` cockpit | `$1e0` outside | `$260` outside |
   |---|---|---|---|
   | a1200-030 | 49.5 (97, 154) | 46.8 (161, 206) | 48.5 (111, 164) |
   | a1200-040 | 43.2 (235, 277) | 29.5 (352, 404) | 42.0 (235, 269) |
   | a1200-fast | 17.0 (746) | 12.0 (1155) | 15.0 (833) |
   | a1200 (no Fast RAM) | 11.8 (1094) | 8.2 (1752) | 9.0 (1578) |

   The A500 (`a500-1.5m`) 10.62 fields a frame, unchanged. The 030's last
   step from 46-47: the steps whose exact frame reloads terrain tiles drew no in-between
   frames (internals.md, "The frames between steps"); now they do. Where the 030's
   cockpit frame goes (`sect` build, lines): the polygon passes about 70 (3.5 each, about
   20 a frame), the shadow copy 17, the background 16; an in-between frame also restores
   the state (12) and copies the exact frame's panel (16, Chip to Chip). The simulation
   before the hook is 7. Three frames a step need each under a field (313).

   Tried and measured, no gain: the background and the ground fused into one pass; the
   combines limited to each row's filled words; the polygon pass as a scan of the mask into
   runs and single words applied per plane (5.7 lines a pass against 4.5: the cockpit's
   polygons are small, about 375 box words over 40 rows, so the per-row list costs more
   than the runs save). The combines in longs stay (a little faster).

   Also tried: copying only the changed longs while the HUD drew into Chip RAM after the
   copy needed to know every spot the HUD touched; drawing the HUD into the shadow as well
   (above) made that unnecessary.

   The 030's remaining misses in the demo (6, 6 and 2 of 200 fields from `$78`, after it
   and `$104`; `f18.py ftrace`,
   with a scratch record of `bl_run`'s reason) are steps with no in-between frames at a
   cut: outside to cockpit (`$3a83d`), a change of `$3a869` (0 to 6; probably the look
   direction, as in the scene with the HUD to one side), the camera's tile and a taller panel; one more is a
   334-line in-between frame just after a cut. A cut has no earlier pose to blend from,
   so its exact frame shows for the step.

   Next, if the slowest frames need it: the CPU side of the object passes (the
   largest part of an in-between frame that is not drawing: projection, sorting, the
   per-object routines), the polygons (about 70 lines a frame), the panel copies (an
   in-between frame copies the exact frame's panel, 16-31 lines; with two a step also a
   stash and its restore). Showing the exact frame's panel through the copper instead (a
   copper list per buffer that switches the plane pointers at the panel's first row)
   would remove them for the first in-between frame of a step, but the outside view's
   in-between frames always draw into their panel rows (the speed and altitude strip)
   and cockpit ones in 2-8 of about 80 (checked: a sum of the panel rows before and
   after the HUD calls), so those keep the copy. Then the blitter's idle interrupt. The
   emulated 040 is slower than the 030 here (FS-UAE's 040 is not hardware's timing); the
   030's Fast RAM is emulated as Zorro II memory.
6. **Validation.** Done (internals.md, "Validation"), for the `enhanced` build as it
   stands:
   - The demo's state against two runs of the original at 96 frame counters
     (`demo_states.sh`, `statecmp.py`), `CUSTOM1=1` and `CUSTOM1=0`: the simulation (the
     object table, the camera, the passes' lists) identical at every one. What differs
     is allocation pointers, real time (`timer.device`, the fps, flight time, the
     one-second timers, the instrument text showing them), which buffer a frame lands
     in and the drawing's own work buffers in hunk 72.
   - World time against wall time: 500 ticks in 1500 fields (exactly one per 3 fields)
     on the 030 with and without in-between frames, and on the 040. Machines whose exact
     frame takes more than 3 fields (`a1200-fast` outside, the stock A1200) step once a
     frame, as the original does on any machine.
   - Input once per tick: `$1514` (the keyboard queue, the mouse, the pad's keys) has
     one caller, the frame's start; a 030 profile counts it once per frame and never in
     the fields of the in-between frames.
   - In-between frames dumped (`f18.py swaps`) on the 030 and 040 in the cockpit and
     outside: the horizon, the aircraft, the HUD's figures and the outside strip move
     between the exact frames, the panel stays the exact frame's. The stock A1200 draws
     none in these scenes; the A500 runs the original loop. The outside strip's text in
     colour 13 for three frames after a cut to the outside view (`$1de`-`$1e0`) is the
     original's (JOTD's 2.0 on the 030 shows the same): the ReadMe's third bug, below.
   - Those dumps missed two faults a player's recording showed (11.12.2026): they were of
     two scenes, after the demo's cuts, and of memory rather than the display. The panel
     came out garbled after every view change to the cockpit (the dashboard's top changed
     the blitter's modulos while the panel's redraw still ran; `rs_ckhead`), and after a
     camera cut in-between frames showed the aircraft between exact frames without it.
     Since then the check is also display shots (`f18.py shot`) every 40 fields through
     the demo and every frame across its first cuts, against JOTD's 2.0.

   Released as 3.0b; the 060 is still untested.

### Decisions (10.12.2026, the tick rate revised after the split)

- **Game speed (revised 12.12.2026): a tick every 7 fields**, 7.1 Hz, the flight
  model's real time, flying and in the demos. Before: 4 fields flying (12.5 Hz, 2.0's
  speed on fast machines) and 7 in the demos, and before that every 3 fields everywhere,
  16.7 Hz (first 15 Hz, the game's own cap; changed with the split, below). The world shows one
  tick late.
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
