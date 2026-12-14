# Open work

`src/` is DJ Mike's 2.0 source as 3.0b: a real-time speed option, `CUSTOM1`, in place of
its frame delay ([internals.md](internals.md), "Enhanced framerate" and "Real-time speed on
a 68000"); without it the slave runs the game as 2.0 does. Every variant boots to the
pilot enrolment screen on the a500, and the later PAL release on the a1200.

3.0b is ready to release (`make release`): the slave carries its `$VER`, the ReadMe its
history entry, and `make dist` passes. The installer is DJ Mike's; its `Custom1=4` turns
the option on.

## Candidates

1. **Frame cost** ([internals.md](internals.md), "Enhanced frames on a 68040"). Done: on a
   68040 or 68060 the CPU clears the screen beside the blitter and plots the HUD text
   (pixel-identical), halving the blitter waits; the runway went from 17 to 25 fps, flight
   stays at 25 with about 23 ms of work a frame against the 20 ms 50 fps needs. Left: the
   fills and the panel are blitter-bound with nothing to overlap (7.9 ms of waits), and the
   rest is Chip-bound CPU work, which needs the game's code and tables in Fast memory and
   so a relocated game (no relocation table exists). A smaller step would be drawing the
   instruments only for the two frames after a step (both buffers), at the cost of a
   radar sweep updated at 16 Hz.
2. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
