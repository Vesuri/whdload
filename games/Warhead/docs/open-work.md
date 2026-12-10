# Open work

Warhead Enhanced 2.0b is in progress, not released. `src/warhead.asm` holds Wepl's 1.4 plus
the sound-start fix and, on a 68020 or better, correct blitter waits and, with `CUSTOM1` (Enhanced framerate), a
fixed 25 Hz game tick ([internals.md](internals.md#patches)). A release needs the ReadMe
entry and the icon's tooltypes (below).

## Goal

Run smoothly on every CPU with all caches on. Everything that need not be in Chip RAM
runs from Fast RAM, and game time is a fixed simulation tick, separate from rendering, so
game speed does not depend on the frame rate. The 68000 plays exactly as the original.

## Measured

Frame rates in flight after the route (`tools/bench.sh`, 250 fields, the game's own
counters; addresses are runtime, [internals.md](internals.md#the-slave)):

| Setup | 1.4 | 2.0b | 2.0b `CUSTOM1=1` |
|---|---|---|---|
| a500 | 25.0 | 25.0 | 25.0 (68000: unchanged) |
| a1200 | 33.4 | 33.4 | 25.0 |
| a1200-030 | 33.4 | | 25.0 |
| a1200-040 | 33.4 (42.2 with `CACHE`) | 25.8 | 25.2 (25.0 with `CACHE`) |

The 2.0b a1200-040 figure without options is from a later run (10.12.26) that the slave
from before the sound fix repeats (26.0); the 33.4 in the 1.4 column was not reproduced
then, so the 040 without caches varies with where the route ends.

With all caches (`DCACHE CUSTOM1=1`) the a1200, a1200-030 and a1200-040 run the route at
25.0 and end in the same state, with no crash and no audio DMA restarts. No self-modifying
code in flight: between two A500 snapshots 400 fields apart, none of the 1366 instruction
addresses executed in flight changed.

The game advances one tick per frame, so 1.4 played a third faster on every 68020 or
better. Without caches the 68020, 68030 and 68040 all stop at 33.4: the limit is the chip
bus (the whole program runs from Chip RAM), not the CPU.

**A500 profile** in flight, rotating (150 fields, `tmp/profiles/a500-space.pkl.gz`): the
flight loop's head is `$4c0be`. Shares: 32.4% the CPU polling the blitter at `$4c11e`
straight after starting the back buffer's clear (`$443fe`: 800 lines of 20 words); 26.2%
rotating vertices at `$47172` (9 `muls` each, matrix at `$1178`); 15.1% drawing (`$58d10`,
with the bob blit `$44560`); 8.9% projecting at `$47204` (two `divs`); 7.2% waiting for
the vertical blank. Chip DMA: CPU 30%, bitplanes 23%, blitter 13%, free 32%.

**A1200 profile** in flight with `CUSTOM1=1` (100 fields,
`tmp/profiles/a1200-c1.pkl.gz`): 32% waiting in `_pace`, 31% in `_bwait` for the back
buffer's clear, about a third of the time real work (rotate 11%, drawing 11%, project 4%).
After the vertical blank the frame clears (about 0.6 field of blitter time, the bitplanes
taking their slots) and only then draws, so no CPU reaches 50 frames per second with the
clear in that place, while the chip bus itself has room (blitter 13.5% and free 28.7% of
slots at 25 frames per second). Drawing into a buffer cleared in the background (a third
screen buffer, 32000 bytes of Chip RAM, which the 512 KB layout has to find) or clearing
only what the last frame drew would take the clear off that path.

**Frames per call site on the A500** (`waits`): the menu and the docked cockpit 2 fields,
launch and flight 2.4 to 2.9. The pilot's notes and the ship title are boot-program code
and do not use the scene frame wait. The message view is a separate modal loop: the game
loop does not run while it shows.

**The game loop.** `$4c088` loops: the frame `$4c0be` (object handlers `$47e8c`; then,
unless `$74d2`, the camera matrix `$4ad40`, stars `$4ad70`, target lock `$593ca`, objects
to camera space `$47f56` and `$47ee6`, the frame wait, the clear, drawing, the HUD and
messages, the swap `$5ad2a`), then `$5a9b8` (every 8th frame), the keyboard `$484ec` and
its commands `$4851e`. Simulation and rendering are interleaved inside the frame, and
counters such as `$7510` (message time), `$11c2` and `$74ec` count frames. The VBL handler
(`$5ad9c`) accumulates the mouse into `$1054`/`$1056` every field.

**Audio.** Fixed: on the 68020 and up one channel played the program as noise through the
second title piece (the red WARHEAD logo). A stale audio interrupt request hit the sound
start between its pointer and length writes ([internals.md](internals.md#patches)).
With the fix, the A1200 and A1200-040 recordings of the title sequence play the same
pieces, in the same order, as the original disk (`tools/floppy.sh`) on an A500. The one
difference left is that the original plays its loading sound for as long as the floppy
loads, which under WHDLoad takes a moment.

## Plan

Each step ends with the routine matrix (a500, a1200, a1200-030, a1200-040) and a commit.

1. Done: instruments (`route`, `fps`, `loops`, `waits`, `bench.sh`, `floppy.sh`), blitter
   waits on a 68020 or better, the 25 Hz pace with `CUSTOM1`.
2. **Audio**: done for the title noise. Still open: 1.4's `_delay1` makes the sound
   routine's DMA wait (`$5c58a`) 211 lines long, two thirds of a field: check what the
   original loop waited and what that costs in the frame.
3. Done for flight: caches (above). Still to check with all caches: docking, combat,
   explosions, the extro, saving and loading.
4. **Fast RAM.** Find what DMA reads (traces' DMA records over the title, cockpit, flight,
   explosions and messages); the rest of the program can move. Its absolute-short
   variables stay at `$1000`-`$7fff`. With no relocation table on disk, start with the hot
   pure-CPU routines (rotate, project, the drawing helpers) copied to ExpMem with entry
   jumps, then build a relocation table for the whole program from a scan for absolute
   longs into `$766e`-`$5ee6e`, checked by running with the Chip copy filled with a trap
   pattern.
5. **Performance**: take the clear off the path after the vertical blank with a third
   screen buffer (32000 bytes of Chip RAM, which step 4 frees), so that a frame draws into
   a buffer cleared while the last one was drawn, without waiting for the blank. Tried
   and dropped: starting the clear (or the background copy from `$6e7ae`, `$443b2`) in
   `_pace` as soon as the first blank frees the buffer. It only helps at the 25 Hz pace,
   where nothing is lost anyway; with a one-field pace there is no window, and the
   a1200, a1200-030 and a1200-040 ran at the same 33.4, 33.2 and 26.0 with and without
   it. In flight the 512 KB is full up to `$80000` (`$6e7ae` holds the backgrounds that
   the docked scenes copy), so there is no room for a third buffer before step 4.
   The clear's callers include `$4acaa`, which enters at `$44402` with its own `a0`.
6. **Interpolated frames at 50 Hz** on top of the 25 Hz tick: a render-only pass between
   ticks with the camera matrix and object positions interpolated, which needs the frame
   split into simulation and presentation (the list above) and every frame-counted effect
   moved to the tick.
7. **Release** Warhead Enhanced 2.0b: ReadMe lines, `CUSTOM1=1` and the cache tooltype in
   the icon, the full matrix once.
