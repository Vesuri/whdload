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

Not started and not measured; each needs its own investigation first.

1. **Game time and frame rate.** The physics run once a frame, so faster machines play
   faster and `CUSTOM1` only caps it ([internals.md](internals.md), "Frame delay"). Find
   the frame loop and what a frame's simulation step depends on; the playbooks'
   fixed-time and simulation/presentation docs apply.
2. **Terrain flicker.** DJ Mike reports terrain flickering in and out with position and
   camera angle, on an A500 too, and suspects the 3D calculations. Reproduce it first.
