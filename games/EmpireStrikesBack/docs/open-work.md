# Open work

The game is on the repository layout: the slave is Codetapper's v1.2, reconstructed and
rebuilt byte-identically (`release/slaves.sha256` no longer records that build). On top of
it: the timing fix (`internals.md`, "Game time"), the blitter waits, the cache
flushes after the self-modified drawing code, and beam waits for the sound effects' DMA
and the pause fade (`internals.md`, "Fast-CPU fixes").

The enhanced framerate (CUSTOM1, `internals.md`) is in, for every state; release 2.0b has
the dated `$VER`, the ReadMe entry and the icons' `CUSTOM1=1` (it had the waves only).

1. On the a1200-030 wave play shows 50 frames a second in every window measured
   (`internals.md`, "Measurements"), but single heavy ticks still draw two frames (one
   of 193 ops: two of about 350 lines). The next levers: the HUD glyphs drawn during the
   lines' blits (they come before the lines and rarely share their bands), the line
   drawer's zero planes by pixels (0.85 a line against the columns' 1.2, simulated), and
   more of the game's code in ExpMem ($45000-$4a000, $5b000-$5e000: their PC-relative
   references checked as in `internals.md`, "The game's code in ExpMem").
2. Late ticks and direct mode: on the stock a1200 the first window after a wave pick
   can still go direct; after it none did (`internals.md`, "Measurements").
