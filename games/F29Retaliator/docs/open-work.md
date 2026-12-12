# Open work

No slave changes yet. `src/` is DJ Mike's 2.0 source as the install package ships it; the
game directory only sets it up on the repository layout: it unpacks, builds (byte-identical
to the shipped slave given its date string, [development.md](development.md)), and boots
every variant to the pilot enrolment screen on the a500, and the later PAL release on the
a1200.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 2.0 has none) and a ReadMe entry above the 2.0 history.

## Candidates

1. **Game time and frame rate.** Measured ([internals.md](internals.md), "Frame loop and game
   time"): the world takes one fixed step per main-loop pass, and the field counter the loop
   resets (`$fb8a`) is never read. A step is 0.143 s of flight (7.0 Hz real time); the A500
   draws 8.8 to 21.5 frames a second (1.25× to 3× real time), the 68040 25 to 37 (3.6× to
   5.3×). The simulation outside the drawing is about 1 ms of a 27–40 ms 68040 frame.
   Plan: a fixed tick that lands on a field, the original pass on the tick's first field and
   interpolated frames after it, state saved and restored around them (the shared
   simulation-and-presentation playbook). To decide: the tick (7 fields, 7.1 Hz, real time,
   or a faster pace nearer the A500's), and what the 68000 keeps. To find before building:
   the simulation writes inside the drawing calls (`$e836`, `$cb4c`, `$2d8e`), the other
   pass-counted loops (crash, landing, mission end), and the snapshot of what the frames draw
   (camera, objects, HUD values).
2. **Frame cost.** Interpolated frames cost what a frame costs now, so the 68040 would stay at
   25–37 fps until drawing gets cheaper. In order of the measured prize: blitter waits
   (14–16 ms a frame: the clears wait for the previous frame's blits, and every blit is
   waited for before the next is set up, so the CPU never works under a blit); the HUD text
   plot (82 blitter characters a frame, 5.7 ms on the 68040, 16 ms on the A500); then the
   Chip-bound CPU work (86–96% of it is Chip-bus time on the 68040), which needs the code and
   tables in Fast memory and so a relocated game (no relocation table exists).
3. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
