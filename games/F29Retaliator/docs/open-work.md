# Open work

`src/` is DJ Mike's 2.0 source as 3.0b: a real-time speed option, `CUSTOM1`, in place of
its frame delay ([internals.md](internals.md), "Enhanced framerate" and "Real-time speed on
a 68000"); without it the slave runs the game as 2.0 does. Every variant boots to the
pilot enrolment screen on the a500, and the later PAL release on the a1200.

3.0b is ready to release (`make release`): the slave carries its `$VER`, the ReadMe its
history entry, and `make dist` passes. The installer is DJ Mike's; its `Custom1=4` turns
the option on.

## Candidates

1. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
2. **Fast-memory relocation (frame cost).** Stopped at 25 fps in flight on a 68040
   ([internals.md](internals.md), "Enhanced frames on a 68040"): a frame's drawing takes
   about 19.7 ms and the instruments 3.6 ms against the 20 ms 50 fps needs. Tried and
   dropped: the instruments only once a buffer per step (0.6 draws a frame, still 2 fields
   every frame, at the cost of a 16 Hz radar sweep), and caching Chip data (blitter
   coherence untestable on real 68040s and 68060s; cache settings belong in the icon). What
   is left is Chip-bound CPU work: it needs the game's code and tables in Fast memory, and
   so a relocated game, with no relocation table to start from.
