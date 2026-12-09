# Open work

No slave changes yet. `src/` is JOTD's 2.0 source as upstream has it; the game directory
only sets it up on the repository layout: it unpacks, builds (equivalent to the shipped slave,
[development.md](development.md)), and boots to the credits screen on the a500-1.5m and the
a1200.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 2.0's has no name and, in our build, no date) and a ReadMe entry above JOTD's history.

## Candidates

Not started and not measured; each needs its own investigation first.

1. **Game time and frame rate.** The flight is capped at one frame per 4 fields
   ([internals.md](internals.md), "Speed regulation"). Measure what an A500 and faster
   machines reach uncapped (`CUSTOM3=1`) and how the simulation's speed depends on the frame
   rate. The playbooks' fixed-time and simulation/presentation docs apply.
2. **The ReadMe's known bugs.** Text disappears too quickly to read (the mission
   description); in demo mode the plane on the carrier pops in and out in the outside view;
   the third-person view's heading, speed and height indicators glitch (drawn to the shown
   display, or a missing blitter wait). Reproduce each first.
