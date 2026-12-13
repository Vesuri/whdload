# Open work

`src/` is DJ Mike's 2.0 source with a real-time speed option, `CUSTOM1`, in place of its
frame delay (item 1); without it the slave runs the game as 2.0 does. Every variant boots to the
pilot enrolment screen on the a500, and the later PAL release on the a1200.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 2.0 has none) and a ReadMe entry above the 2.0 history.

## Candidates

1. **Real-time speed** ([internals.md](internals.md), "Enhanced framerate" and "Real-time
   speed on a 68000"). Decided (13.12.2026): one option, `CUSTOM1`, replacing 2.0's frame
   delay: a real-time step with blended frames on a 68020 or better, the original loop capped
   at real time on a 68000. The step is the flight model's 1/8 s (6.25 fields at 50 Hz, 7.5
   at 60 Hz, from the measured field rate). Done: the step, frames with the camera, the
   player's aircraft and the objects blended (checked with cannon shells), cockpit and
   outside views, all three releases, the 68000 cap; the matrix (a500, a1200, a1200-030,
   a1200-040) on the runway. Next: check enemy aircraft, missiles and explosions in a combat
   scene; the other pass-counted loops (crash, ejection, landing, mission end) and pause;
   the radar sweep's rate; then a version, the ReadMe line (and DJ Mike's frame-delay
   paragraph and the installer's `CUSTOM1=4` default) and the matrix in flight. ExpMem grew
   from 16 to 32 KB for the object tables, on the 68000 too (a direct slave has no
   allocator).
2. **Frame cost.** Interpolated frames cost what a frame costs now, so the 68040 would stay at
   25–37 fps until drawing gets cheaper. In order of the measured prize: blitter waits
   (14–16 ms a frame: the clears wait for the previous frame's blits, and every blit is
   waited for before the next is set up, so the CPU never works under a blit); the HUD text
   plot (82 blitter characters a frame, 5.7 ms on the 68040, 16 ms on the A500); then the
   Chip-bound CPU work (86–96% of it is Chip-bus time on the 68040), which needs the code and
   tables in Fast memory and so a relocated game (no relocation table exists).
3. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
