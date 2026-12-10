# Open work

No slave changes yet. `src/warhead.asm` is Wepl's 1.4 source as the install package ships
it, with two edits for vasm; the game directory only sets it up on the repository layout:
it unpacks, builds (equivalent to the shipped slave, [development.md](development.md)), and
boots to the intro on the a500 and the a1200.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 1.4 has none) and a ReadMe entry above Wepl's history.

## Candidates

Not started and not measured; each needs its own investigation first.

1. **Game time and frame rate.** Find the game's frame loop, what
   paces it, and what an A500 and faster machines reach. The playbooks' fixed-time and
   simulation/presentation docs apply.
2. **The slave's own timing.** 1.4 replaced CPU loops with beam waits "for the same speed as
   on 68000"; check whether other CPU-timed loops remain on fast machines.
