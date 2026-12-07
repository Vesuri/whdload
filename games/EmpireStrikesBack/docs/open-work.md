# Open work

The game is on the repository layout: the slave is Codetapper's v1.2, reconstructed and
rebuilt byte-identically (`release/slaves.sha256` no longer records that build). On top of
it: the timing fix (`internals.md`, "Game time"), the blitter waits, the cache
flushes after the self-modified drawing code, and beam waits for the sound effects' DMA
and the pause fade (`internals.md`, "Fast-CPU fixes").

The enhanced framerate (CUSTOM1, `internals.md`) is in, for every state; release 2.0b has
the dated `$VER`, the ReadMe entry and the icons' `CUSTOM1=1` (it had the waves only).

Work is on the a1200-030 only until the game is correct and at 50 frames a second there.

1. Correctness of what is shown. The checks prove the exact frames and the band-drawn
   ones, not the in-between frames' pairing; that is judged from `opseq` recordings
   and `film` (`development.md`). Fixed: the ground's dots (stale words), models drawn
   twice, the shots' lines (counted by object), faces turning into view, the space
   stars (by index), the game over's text (recorded), an asteroid's lines drawing other
   edges, the probots and walkers not turning with the camera (the copy's self-modified
   calls, `internals.md`, "The game's code in ExpMem"), the asteroids and the scripted
   flights keyed by their own object, the fireballs' lines by their fireball, and a
   model replaced in its slot (`internals.md`, "Pairing"), and the ship's sprite at the
   TIE fighters and the flight before them, moved by each frame ("The ship's sprite").
   Still to look at in play: near TIE fighters, faces turning out of view (gone two
   frames early), the TIE fighters' fireballs wobbling, the walkers' scene showing a
   frame three times, the JEDI letter I's flight (its bars come apart for three frames
   as it starts, its path wobbles and misses the small I).
2. Frame rate on the a1200-030. The 50.0 frames a second measured before were with the
   objects drawn by the wrong scene's routines; with them right and the pairing above,
   43.1 to 50.0 over twelve 100-field windows of wave play (46.7 on average). Single heavy ticks draw two frames.
   The 3D scene is now drawn by the CPU in Fast RAM (`internals.md`, "Drawing in Fast
   RAM"): at wave 6 45.7 to 49.7. Heavy ticks (about 460 ops) still draw one or two
   frames: the logic takes 400 to 440 lines, a frame 360 to 410 (the run's band copies
   to Chip RAM, 3.3 lines a band, the sites, SmPrep). Next levers: copy only the planes
   with pixels in either screen, a profile of the logic (the recording's hooks, the
   game's code still in Chip RAM: $45000-$4a000, $5b000-$5e000, their PC-relative
   references and self-modified code checked as in `internals.md`).
3. The stock a1200 (no Fast RAM: the glyph queue and the shared clear off) is not yet
   measured against the build before in the same phase of play (`internals.md`,
   "Bands"; the ungated build was slower there). After the a1200-030.
4. Late ticks and direct mode: on the stock a1200 the first window after a wave pick
   can still go direct; after it none did (`internals.md`, "Measurements").
