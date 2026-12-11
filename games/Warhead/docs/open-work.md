# Open work

Warhead Enhanced 2.0b is in progress, not released. `src/warhead.asm` holds Wepl's 1.4 plus
the sound-start fix and, on a 68020 or better, correct blitter waits and, with `CUSTOM1` (Enhanced framerate), a
fixed 25 Hz game tick (in flight held when frames are slow) and three screens in flight ([internals.md](internals.md#patches)). A release needs the ReadMe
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
slots at 25 frames per second).

**Three screens** (10.12.26) take the clear off that path: the swap starts clearing the
third screen (`$6e7ae`, the scenes' background buffer, unused in flight) while the next
frame computes. With a one-field pace (a test build, `VASM_EXTRA=-DPACE=1`) the route's
flight view ran at 50.0 frames per second on the a1200, the a1200-030 and the a1200-040
(`DCACHE CUSTOM1=1`), against 33.4, 33.2 and 26.0 with two screens. The 25 Hz build stays
at 25.0 on all four setups, the a500 unchanged. Checked with `tmp`-only scripts: the
route plus the weapons overlay, tactical view from other objects, tank screen, both
charts and messages, screenshots clean on the a1200, 030 and 040 with all caches; in
traces (a1200, 030) no blitter register write while a background clear ran. Not yet seen:
combat, explosions, docking, a busy scene's frame rate. Raising Chip RAM to `$88000` for
a separate third screen was tried first and dropped: a 512 KB Chip RAM A500 can no longer
start it (WHDLoad: "you need chipmem up to $88000").

**The station close up** is the heaviest flight view found so far (10.12.26). `tools/bench.sh`
with `ROUTE=station` launches, stops facing the station with autopilot 5, clicks thrust until
it is within 500 units (object 1, read from the position arrays; a click is a step whose
length depends on the frame rate) and stops again. `KEYS=w` with the `PACEW` test build
(`VASM_EXTRA=-DPACEW`: one field per frame while the weapons headup is on, two otherwise)
lets the approach run at the game's speed and times at one field per frame. Frames per
second over 250 fields, the station rotating through the view:

| Setup | fps |
|---|---|
| a500, release build, no options (the original loop) | 7.6 |
| a1200 `CUSTOM1=1` | 12.2 |
| a1200 `DCACHE CUSTOM1=1` | 20.8 |
| a1200-030 `CUSTOM1=1` | 15.4 |
| a1200-030 `DCACHE CUSTOM1=1` | 24.0, 27.2 |
| a1200-040 `DCACHE CUSTOM1=1` | 31.8 |

So there no setup but the 040 holds the 25 Hz tick, and with one tick per frame the game
slows down with the frame rate. WHDLoad leaves the caches off without an option on a machine
without an MMU (the A1200's 68020); `DCACHE` turns both on. The a1200 profile with
`DCACHE` (`tmp/profiles/stn20c.pkl.gz`, 50 fields): 56% the object renderer (`$48142` →
`$473e0` → `$47838`: `$47af4` 42% with the polygon clipper `$465e6` and the span fill
`$46458`, which writes every word of a span into all four planes with the CPU; `$47494`
8%; rotation `$47172` 4%), 13% `_wait3` waiting for the background clear (here the work
before the frame's wait is shorter than the clear), 8.6% bobs (`$58d10`), 8.3% stars
(`$4ad70`), 7.3% `$5939e` (bobs). The docked view is its own loop (`$4acf6`): it copies the
32000-byte background (`$6e7ae`) into the back buffer after the vertical blank and waits for
the copy (47% of the time), 25 frames per second at any pace on the a1200. The 030 and 040
traces hold no instructions, so profiles come from the a1200.

**The tick held when frames are slow** (10.12.26): in flight a tick that is due while the
frame before it is still drawing runs undrawn ([internals.md](internals.md#patches)).
`fps` now reports ticks (the game's frame counter) and frames drawn (the slave's):

| Setup, `CUSTOM1=1` | station: ticks/s, fps | route: ticks/s, fps |
|---|---|---|
| a500 (no options; 68000, unchanged) | | 25.0 |
| a1200 | 25.2, 11.2 | |
| a1200 `DCACHE` | 25.2, 22.6 | 25.0, 25.0 |
| a1200-030 `DCACHE` | 25.0, 25.0 | 25.0, 25.0 |
| a1200-040 `DCACHE` | 25.0, 25.2 | 25.0, 24.8 |

The `VERIFY` test build ran the drawn and the undrawn variant of every 16th drawn tick from
the same saved Chip RAM (a1200-030, `CUSTOM1=1`): 8 comparisons on the route, 19 by the
station with the HUD and weapons headup on. Every difference is renderer state that the next
tick rewrites before anything reads it: the camera matrix copy (`$1178`, from `$11d8` at
`$4ad40`) and its offsets (`$116c`, `$1170`, zeroed in the frame), the renderer's variables
(`$1070`, `$10ac`-`$1107`) and vertex arrays (`$1458`-`$17b3`, pointed to at `$477ba`), its
lists (`$1ab0`, `$2058`, at `$474b2`), the visible-object tables (`$34f6`, `$352e`, built by
`$47ee6`, read only by `$48142`), the clipper's and span fill's buffers (`$60fa`-`$6499`) and
its data inside the code (`$47674`-`$4768f`). The stress screens (route, weapons overlay,
tactical, tank, charts, messages, launch) are clean on the a1200 and 040 with `DCACHE`.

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
2. Done: **audio**, the title noise, and a sound restart's wait (`$5c58a`: 2000 rounds of
   a CPU loop, 13 ms on the A500, 211 lines in 1.4, after stopping the channel's DMA and
   setting the period to 124) 8 lines with `CUSTOM1` on a 68020 or better (`_delay8`): the
   stop needs at most about 4. It ran twice in 100 fields on the title (1.3% of the time),
   each holding a frame two thirds of a field. A recording from boot through the title on
   the a1200 sounds as before (the same pieces, the envelope correlated 0.72 with the
   earlier one, boot timing apart).
3. Done: caches. With `CUSTOM1=1 CACHE` on the a1200-040: the flight, a crash into the
   station (explosion, GAME OVER, a key back to the ship title, as 1.4 on the a500), saving
   and loading at GAME CONTROL (also on the a1200; both come back to GAME CONTROL as 1.4
   does). WHDLoad holds a saved position in its write cache until the game quits where
   there is memory for it (the 040 setup): `save/game.n` appears then, at once with
   `NOWRITECACHE`. Not reached by the routes, so untested with caches: docking, combat
   and the extro.
4. Done: **the 25 Hz tick held when frames are slow**, in flight (above), docked, the
   launch and the tactical (`T`) and long-range (`T` again) views. Those two ran a tick a
   frame at the 25 Hz pace and slower on the stock a1200 (20 ticks a second); now as the
   flight (`_tloop`, `_mloop`): ticks undrawn when due, frames as fast as they draw, halfway
   or the tick's own, each putting back from the headup's picture only what it drew
   (`_rput`; the dust's two-row points now recorded instead of copying the picture
   whole). Facing the station, `CUSTOM1=1 CACHE`, frames a second at 25.0 ticks: tactical
   a1200 25.0 (16.8 with the whole copy), a1200-fast 27.8, 030 and 040 50.0; long-range
   a1200 18.5, 040 37.5. The game state at the same tick equals the slave before in the
   tactical view; in the long-range view without input tick for tick (an input can land a
   tick later, read right after the undrawn tick, as in flight). With two screens only
   (the picture is in the third) a frame of just over a field waits for the next.
5. **Renderer speed**, done. Done: polygons with every corner on the screen skip the
   clipper's four passes (`_clip`): by the station at one field per frame (`PACEW` builds,
   `KEYS=w`, the same route to 493 units) the a1200 with `DCACHE` draws 22.6 frames a second
   against 20.4, and the `VERIFY` build's pictures (21 frames by the station, HUD and weapons
   headup on) are identical to the game's clipping. The renderer's code runs from Fast RAM
   (`_reloc`): by the station at one field per frame, `DCACHE CUSTOM1=1`, the a1200-030 draws
   34.6 frames a second against 28.8, a1200-fast 27.6 against 26.0, the a1200-040 33.4
   against 33.0, the a1200 (no Fast RAM) 22.6 as before. Closed after
   the profile facing the station (below): the span fill (`$46458`) is 6.6% of the time
   spread over its spans (no address above 0.33%), the clipper and edge set-up 1.4%, the
   work an undrawn tick does only for frames about 3%; none worth a rewrite.
6. **Interpolated frames at 50 Hz**, done for flight: ticks undrawn when due, frames as
   fast as they draw, each halfway or the tick's own by the field it is shown in
   ([internals.md](internals.md#patches)). Route's empty space, `DCACHE`: a1200 and
   a1200-030 50.0 frames a second at 25.0 ticks. By the station: 040 `DCACHE` 35.6,
   a1200 `DCACHE` 23.0, stock a1200 10.0 (ticks 24.8-25.2). Against drawn ticks the
   station loses about 10% on the a1200 (22.6 and 11.2 there): the undrawn tick still
   runs the presentation it no longer uses, and the render pass runs it again. The stars
   to camera space (`$4ad70`, 10% of the a1200's time) are now left out of undrawn ticks;
   the target lock and the objects to camera space still run there. The tactical loop
   draws at 25.
   **The turn by the station** (`tmp/rotprof.sh`: after the launch 5, M, F, the mouse 80
   up, one full turn in 300 fields; frames a second, `CUSTOM1=1 CACHE`): a1200 44.2 (42.5
   before the stars left the tick and the poses and render-pass saves moved in longs),
   a1200-fast 45.2 (44.3), 030 47.0 (47.0), 040 46.2 (46.0); the poses at the same tick
   are identical to before. On a1200-fast 35% of the time is waiting for the blitter: the
   back buffer's clear (32 KB), which every frame's drawing waits for, and the star bobs
   behind it; the star rotation (`$47172`, about 100 stars a frame, 9 `muls` each) 16.5%.
   With no clear at all (a test build) a1200-fast draws 48.0 and the a1200 46.7.
   **Now** each flight frame records what it draws into its buffer and the CPU clears only
   that next time (the whole buffer by the blitter when anything else was drawn or it
   covers more than a quarter of the screen), and the faces' bubble sort is a stable merge
   sort. Facing the station (still, after 5, M, F; `tmp/faceprof.sh`, 200 fields), frames a
   second against the commit before: 030 50.0 (37.5), 040 46.5 (34.5), a1200-fast 34.8
   (30.8), a1200 29.3 (28.8). The turn: 030 49.8, 040 48.8, a1200-fast 46.2, a1200 44.8;
   a500 25.0. Checked: no word left set after any partial clear (the `FSCAN` build, scanning
   the buffer after each: 0 in 223 clears over the turn, 179 by the station, 183 with the
   weapons headup, 448 through the HUD, tactical views, tank and charts); the merge sort's
   order equal to the bubble sort's on every list (the `SORTCHK` build: 148 sorts by the
   station, 55 over the turn); the poses at the same tick as before. The frame log (`FLOG`
   build: per frame its field, start and end) shows the turn's misses are all in the views
   with the station: there a frame takes over a field, half of it the station's objects
   (`$481da`): rotating its vertices (`$47172`, 9 `muls` each), culling its faces (`$47494`,
   9 `muls` a face, its temporaries in Chip RAM), and on a1200-fast the stars' bobs (four
   blits each, the CPU waiting on every one). Tried without gain: the stars to camera space
   once a tick (a halfway frame averaging two ticks'; about 2%), running the next tick
   while a finished frame waits for its queue slot (none: the waits are in the light
   views, where the frames already make 50). The face culling (`$47494`) now keeps its
   temporaries in registers and no longer copies each visible face to `$1ab0` (read
   nowhere): facing the station a1200 30.3 (29.3), a1200-fast 37.0 (34.8); the `CULLCHK`
   build, running the game's culling beside it, found its list equal on all 181 calls of
   the turn. The rotation (`$47172`) reads its matrix and offsets from a copy in the slave
   instead of Chip RAM: about 1% (the turn a1200 45.3 against 45.2, a1200-fast 46.8
   against 46.7; facing the station a1200 30.5, a1200-fast 37.3). Unclipped bobs 1 or 2 words wide
   (the stars, the headup's marks) are drawn by the CPU instead of four blits each:
   facing the station a1200 31.3 (30.5), a1200-fast 39.5 (37.8), the 040 50.0 both; the
   turn unchanged (a1200 45.5, a1200-fast 47.2). The `BOBCHK` build found the CPU's
   picture equal to the blitter's for all of about 25000 bobs (the turn, the HUD, weapons,
   tactical views, tank, charts, docked). Left by the profile facing the station on
   a1200-fast: the rotation 16%, the culling 9%, the span fill 7%, the clipper 1.4%. Docked 50 on the a1200,
   030 and 040; the ship title and GAME CONTROL 50. The launch's falling gantry draws
   50 on a1200-fast, 030 and 040 with `CACHE` (about 19 before, bound by the platform's
   blit); on the stock a1200 25 while the gantry fills the screen, then 50: its frame
   reads and writes 32 KB of Chip RAM by the CPU (the profile: that pass 0.7 of a field).
   Letting the blitter copy the rows above the platform while the CPU draws it could lift
   the stock a1200 (not tried: on AGA the CPU's 32-bit moves need half the blitter's chip
   slots for a copy, and everything there is in Chip RAM). Characters, horizontal lines
   (their row) and vertical lines (their word column) are recorded too, so a headup's text
   and boxes no longer make the next frame copy or clear the whole buffer: the `RSCAN`
   build (each restored buffer against the picture) found no word different in the docked
   view with its headups and the tactical views, the `FSCAN` build none left in flight
   with the weapons headup and HUD. Docked with the headup the a1200 draws 50.0 as before;
   flight with the weapons headup 27.0 (26.8).
   **The other screens** (frames a second, `CUSTOM1=1 DCACHE`): the tank screen (T twice)
   a1200 25.0 (21.0), 040 50.0 (37.5), its target drawn in the bottom-left circle again;
   the solar system chart (S) a1200 25 (22); the HUD (H) facing the station a1200 24.5
   (23.0), turning 35.7 (32.0); the catalog (D) 50 (25); the tech sheet's
   still object a1200 25 (17), 030 45 (25), 040 27 (25: there its frame takes 1.1-1.3
   fields), its opening at the old pace with halfway frames where they fit. The `RSCAN`
   build found every restore of the tech sheet equal to its picture on the a1200 and 030.
   **Leftover stars after L** (reported, fixed): the docked view's restore lists (`RLIST`)
   lay inside the launch's nose copy (`NOSE`, ExpMem `$4000`-`$7778`). The launch builds the
   nose before it gives the lists up, so its first frames put back from nose bytes taken for
   list entries and left the docked view's stars in both buffers, flickering while the dock
   scrolled away; the lists recorded in the launch also wrote into the nose's rows 51-70
   (green and blue dashes in the platform's girders). `RLIST` now lies after the picture
   copy (`$10000`, ExpMem 68 KB): the `RSCAN` build finds all 57 restores of the launch's
   first part equal to the picture after M, M, F, L on the 040 (before: 60 of 60 different).
7. **Fast RAM**, begun: the renderer's code (above). By the station on a1200-fast with
   `DCACHE` (`tmp/profiles/stnf.pkl.gz`) 89% of the time is then in Fast RAM (the copy and
   the slave), the code left in Chip RAM 11%: moving more code gains little. 30% is waiting
   for the blitter: 17% for the background clear (the work before the frame wait is shorter
   than it there), 12.5% for bobs (the weapons headup, on in that test, and the stars). The
   renderer's data cannot follow: its buffers lie in the absolute-short area (`$1000`-
   `$7fff`, reached as `$xxxx.w`), which only Chip RAM can hold. The clear in parts
   (the CPU taking what the blitter has not reached by the frame wait) is closed: with the
   partial clear (step 5) the frame wait is no longer in the profile's top (its hottest
   address 1.7% against 7.3%).
8. **Release** Warhead Enhanced 2.0b: the ReadMe's 2.0b lines and options, `CUSTOM1=1`
   and `DCACHE` in both shipped icons (`release/release.json`), `make dist` builds
   `WarheadEnhanced-2.0b-20261211.lha`. The full matrix once
   (`CUSTOM1=1 DCACHE`, the icon's; frames a second at 25.0 ticks, the route's space and
   the station close up): a500 and a500-1.5m 25.0 (the original loop); a500+ the same
   screens step by step with and without the tooltypes (the timed route's launch key
   missed there with them, twice); a500-020 50.0 and 25.0, a500+-020 50.0 and 25.0, a3000
   50.0 and 44.4, a1200 50.0 and 21.8, a1200-fast 50.0 and 26.6, a1200-030 50.0 and
   45.6, a1200-040 50.0 and 42.8, a1200-060 50.0 and 50.0; the game at 24.8-25.0 ticks a
   second on all. Left to the user: publishing the release.
