# Open work

`src/` is DJ Mike's 2.0 source as 3.0b: a real-time speed option, `CUSTOM1`, in place of
its frame delay ([internals.md](internals.md), "Enhanced framerate" and "Real-time speed on
a 68000"); without it the slave runs the game as 2.0 does. Every variant boots to the
pilot enrolment screen on the a500, and the later PAL release on the a1200.

3.0b is ready to release (`make release`): the slave carries its `$VER`, the ReadMe its
history entry, and `make dist` passes. The installer is DJ Mike's; its `Custom1=4` turns
the option on.

## Candidates

Enemy aircraft in enhanced mode are unchecked: scripted flights did not find the war zone.
Fly into a fight on `a1200-040` with `CUSTOM1=1` and look for objects jumping or sliding.

1. **Frame cost.** Interpolated frames cost what a frame costs now, so the 68040 would stay at
   25–37 fps until drawing gets cheaper. In order of the measured prize: blitter waits
   (14–16 ms a frame: the clears wait for the previous frame's blits, and every blit is
   waited for before the next is set up, so the CPU never works under a blit); the HUD text
   plot (82 blitter characters a frame, 5.7 ms on the 68040, 16 ms on the A500); then the
   Chip-bound CPU work (86–96% of it is Chip-bus time on the 68040), which needs the code and
   tables in Fast memory and so a relocated game (no relocation table exists).
2. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
