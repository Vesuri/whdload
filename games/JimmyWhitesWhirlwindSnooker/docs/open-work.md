# Open work

No slave changes yet. `src/` is JOTD's 2.2 source as upstream has it; the game directory only
sets it up on the repository layout: it unpacks, builds (byte-identical to the shipped slave
given its date string, [development.md](development.md)), and boots to the title sequence on
the a500 and the a1200.

Nothing is released from here. A release needs a new slave version with a dated
`$VER: <name> <version> (dd.mm.yyyy)` string (2.2's has the date only in JOTD's builds) and a
ReadMe entry above JOTD's history.

## Candidates

Not started and not measured; each needs its own investigation first.

1. **Frame rate.** The 3D table is drawn in filled vectors: find the frame loop, what paces
   it, and what an A500 and faster machines reach while the balls move and while the view
   turns. The playbooks' fixed-time and simulation/presentation docs apply; the ball physics
   must stay identical.
2. **Fast memory.** The slave has no expansion memory; the code and data run in chip memory.
