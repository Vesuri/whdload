# Open work

No slave changes yet. `src/` is JOTD's 2.0 source as upstream has it; the game directory only
sets it up on the repository layout: it unpacks, builds (byte-identical to the shipped
slaves given their date string, [development.md](development.md)), and boots `Epic` to the
login console on the a500-1.5m and the a1200 (and the mission disk to a flight scene), and
`Epic1MB` to the login console on its custom A500+.

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 2.0 has none) and a ReadMe entry above JOTD's history.

## Candidates

Not started and not measured; each needs its own investigation first.

1. **Game time and frame rate.** A filled-polygon space combat game: find its frame loop,
   what paces it, and what an A500 and faster machines reach in flight, in both slaves.
   The playbooks' fixed-time and simulation/presentation docs apply.
2. **The CEPHEUS crash.** The mission 3 code crashes the disk versions (ReadMe), not the
   HD release. Reproduce it with `Epic` first.
3. **The HD release's chip use.** `pl_prog_v3` already runs the code in fast memory; what
   remains in chip, and whether the 768 KB slave can drop to 512 KB with the music.
