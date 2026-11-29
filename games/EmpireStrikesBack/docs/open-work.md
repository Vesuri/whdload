# Open work

The game is on the repository layout: the slave is Codetapper's v1.2, reconstructed and
rebuilt byte-identically (`release/slaves.sha256` no longer records that build). On top of
it: the timing fix (`internals.md`, "Game time"), the blitter waits, the cache
flushes after the self-modified drawing code, and beam waits for the sound effects' DMA
and the pause fade (`internals.md`, "Fast-CPU fixes").

The enhanced framerate (CUSTOM1, `internals.md`) is in, for states 0, 1, 2 and $0a, the
wave select ($0b), the roster ($0e), the attract's pages ($11-$14) and the waves' later
phases ($03, $08, $09, $0d, $15); release 2.0b has
the dated `$VER`, the ReadMe entry and the icons' `CUSTOM1=1` (it had the waves only).

1. The dying and game-over states ($04 to $07) and the name entry ($0f) are not
   presented: check them (`check` build; the sweep reaches $04-$07 only a few frames).
2. Frames cost about 250 lines on the 030 (heavy scenes far more; the roster about 330,
   most of it glyphs, each a few chip-RAM writes per plane and row): the line drawer
   blits all four planes of every line (zeros into the planes its colour lacks), which
   in-between frames could skip with a line routine of their own; and the data cache
   for ExpMem (CACHE leaves it off; Chip RAM must stay uncached, the blitter writes it).
3. Late ticks in heavy scenes still put the game into direct mode for 50 ticks.
