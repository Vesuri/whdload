# Open work

The game is on the repository layout: the slave is Graham's v1.3, reconstructed and rebuilt
byte-identically, and both variants boot into the game on the a500 and the a1200. No
improvement work yet.

1. Decide the improvement work. Candidates: the Mercenary 3 work (`games/Mercenary3`, the
   sequel's engine) on game time and an enhanced framerate; the game in fast memory; the
   data cache.
2. Find what the NTSC `Disk.1` differs in (`docs/development.md`, Inputs).
3. A first release needs a dated `$VER`, a ReadMe entry and an icon tooltype for any option.
