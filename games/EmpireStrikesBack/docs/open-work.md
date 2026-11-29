# Open work

The game is on the repository layout: the slave is Codetapper's v1.2, reconstructed and
rebuilt byte-identically (`release/slaves.sha256` no longer records that build). On top of
it: the timing fix (`internals.md`, "Game time"), the blitter waits, the cache
flushes after the self-modified drawing code, and beam waits for the sound effects' DMA
and the pause fade (`internals.md`, "Fast-CPU fixes").

The enhanced framerate (CUSTOM1, `internals.md`) is in, for every state; release 2.0b has
the dated `$VER`, the ReadMe entry and the icons' `CUSTOM1=1` (it had the waves only).

1. Frames cost about 250 lines on the 030 (heavy scenes far more; the roster about 330,
   most of it glyphs, each a few chip-RAM writes per plane and row): the line drawer
   blits all four planes of every line (zeros into the planes its colour lacks), which
   in-between frames could skip with a line routine of their own; and the data cache
   for ExpMem (CACHE leaves it off; Chip RAM must stay uncached, the blitter writes it).
2. Late ticks put a scene into direct mode for 50 ticks. On the a1200-030 there are none
   left in play or $0a; on the stock a1200 the policy is not the limit (`internals.md`,
   "Measurements": never going direct shows 2 frames a second more but slows the game
   5%), the frame cost (1) is.
