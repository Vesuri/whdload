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
   of 193 ops: two of about 350 lines). The glyphs are now drawn during the lines'
   blits and the band clear is shared with the blitter (with Fast RAM only). A frame's
   largest costs left: the line blits, the clear (about 40-50 lines; a recorded frame's
   pixels leave almost no band empty, so clearing by columns would save under 5%), the
   sites (the cannons are four blits the CPU waits for). Next levers: the line drawer's
   zero planes by pixels (0.85 a line against the columns' 1.2, simulated), and more of
   the game's code in ExpMem ($45000-$4a000, $5b000-$5e000: their PC-relative
   references checked as in `internals.md`, "The game's code in ExpMem").
2. The stock a1200 (no Fast RAM: the glyph queue and the shared clear off) is not yet
   measured against the build before in the same phase of play: the last pair landed in
   different phases (`internals.md`, "Bands"; the ungated build was slower there).
3. Late ticks and direct mode: on the stock a1200 the first window after a wave pick
   can still go direct; after it none did (`internals.md`, "Measurements").
