# Open work

Psygore's slave 1.3, reconstructed (both slaves byte for byte with `BUILD=original`). The
AlienBreed3D variant boots on the a1200-030 into the first level with both the Aminet
8-channel ($c4dc, AGA drawer) and the CD32 ($fd78) version; in the first, mouse control
(M) turns and moves. Enhanced resolution (CUSTOM5, both versions) builds the 1x1 palette and the
pen tables before the menu and shows the game on 8-plane screens through a c2p. Both views
are drawn at 1x1 by the game's own writers: the small view at 192x160, full screen at
288x240.

## Goal

Enhanced resolution (CUSTOM5): both views at 1x1 pixels on bitplane screens fed by a
Kalms c2p, as fast as we can make them. The design, the steps and the open decisions are
in [resolution-plan.md](resolution-plan.md); how the original draws is in
[internals](internals.md#display).

## Next

1. Play-test both 1x1 views by hand: level 1 (full screen not yet played), level 2 (walk,
   fight, pause, a death, its end). Steps 0-6 are done
   ([internals](internals.md#the-1x1-renderer)); the costs are in
   [performance](performance.md).
2. Speed on the 68030: the dark room fight (`ab3d.py` SCRIPTS `door`, `turn720`;
   [performance](performance.md#where-the-time-can-still-go)), largest first. Each
   step's estimate is a count of the clocks removed, not a measurement.
   1. **The measure** (done): `tools/frametime.py --loops A.json B.json` prints each
      capture's pixels a frame, clocks a pixel and ms a frame for each pixel loop (its
      `LOOPS`), and the c2p's ms and clocks a Chip store. Compare builds on those, since
      the frame totals drift between runs. A loop moved into the slave gets a slave part
      in `LOOPS` beside the game's.
   2. **Gouraud floor spans** (done, `_t_gour`): 28.2 to 24.9 clocks a pixel, 13.4 to
      12.0 ms a frame (MEASURED, [performance](performance.md#where-the-time-can-still-go)).
      The loop is now about 22 clocks a pixel (texel load 5, pen load and store 8, the
      two branches 4.4, the mask 2); the span's entry adds 1.1 for 14000 spans of about
      90 pixels. Four pixels a track, not eight, so the loop fits the instruction cache.
      `tools/gourcheck.py`: the same pens, registers and flags as the game's loop.
      The flat spans ($20f4c) and the water's ($2110a, $2112e) have the same loop but
      draw nothing in this scene.
   3. **Wall strips** (done): the walls unpacked at each level's load into the area's
      free room (221520 bytes, no more ExpMem), one loop for the three packings, the
      entry from tables: 21.5 to 17.8 clocks a pixel, 21.1 to 18.1 ms a frame
      (MEASURED). `tools/wallcheck.py`: the same pixels and registers as the game's
      loops. A variant without the wrap mask was slower (17.8 to 18.3): only 0.2% of
      the pixels are in strips that do not wrap.
   4. **The object search** (done, `_t_objsort`): the objects in zone lists once a frame,
      only the depth list's entries in use shifted and ended: 3.0 to 0.5 ms a frame
      (MEASURED). `tools/objcheck.py`: the same objects drawn in the same order as the
      game's ObjDraw.
   5. **Bitmap columns** (done, `_t_bm0`-`_t_bm2`): eight rows a pass at displacements,
      no `adda` or `dbf` a pixel: 25.8 to 19.9 clocks a pixel visited (MEASURED), 1.5 to
      2 ms a frame here at 8500-16000 pixels a frame (the count follows the fight).
      `tools/bmcheck.py`: the same lines, registers and flags as the game's loops.
      Magnified columns (less than a texel a pixel, the explosions close by) take a run
      loop (`_t_bmr0`-`_t_bmr2`, 15.12.2026): 22 to 13-17 clocks a pixel visited
      ([performance](performance.md#the-robots-explosions)). Neighbouring columns that
      read the same strip are filled as one run, each texel's rows across it with long and
      word stores (`_t_bmobj`, 16.12.2026; `tools/bmobjcheck.py`): the grenade fight's
      bitmaps 58 to 8 ms a frame in the small view, 164 to 17 in full screen. What is left
      there is the robot itself, a polygon object (the game's `drawpol`, `nocr`, `drawpol2`).
   6. **The c2p at FMODE 3 below the 68040** (tried, not kept): Kalms' loop with a check
      in each pass that adds 4 to the destination at each row's end, so that one call
      writes 36 of each 40-byte row, on every CPU. The 68030 gained 2% (458 to 448
      clocks a 32-pixel group, 0.4 ms a frame), but the 68020 lost 3% and the 68040 5%
      in full screen, and the small view, which still runs the check, 6% on the 68020
      (MEASURED, [performance](performance.md#where-the-time-can-still-go)). Only a
      second copy of the c2p for the 68030 would keep the gain. Anything more needs fewer
      bytes to Chip, such as 7 planes and 128 colours, which changes the picture.
   7. **The set-up code** (looked into): the game's walls 8.4 ms and floors 7.0 ms a frame
      outside the pixel loops, with no routine above 2.5 ms
      ([performance](performance.md#where-the-time-can-still-go)). The wall columns lose
      about half their clocks to data-cache misses, and the floor lines to two `divs.w`
      and a `movem` pair. Not done: the wall restructure (a wall's column parameters all
      computed before its strips are drawn, so that they stay in the data cache) would
      give at most about 1 ms, less than one field, and is not worth its risk; the floor
      lines' divides from tables with the same quotients would give 0.3 ms.
   8. **The zone loop's exec calls** (done, `_p_exec6`): no SuperState/UserState calls
      (our exec's are RTS) and ExecBase from the slave, not $4 in Chip: 0.32 to 0.22 ms
      a frame (MEASURED, 57 zones a frame).

   Steps 2-5 together, each measured on its own: 8.4-8.9 ms a frame on the 68030
   (1.4, 3.0, 2.5 and 1.5-2).
   A barrel shot point-blank is not yet scripted.
3. Plan step 8 is done ([resolution-plan](resolution-plan.md#steps)): the machines, both
   variants, the two-player link and CUSTOM5 off are checked, and the option applies on
   every CPU with the ReadMe's suggestions (27.11.2026). Step 9 is done for the CD32
   version (the floppy one needs the original disks); next step 10, the release. Open is
   whether the installer should ask for the option.

## Releases

2.0b (29.11.2026), `make dist`: both slaves with Enhanced resolution and `$VER`; the
ReadMe's entry above Psygore's; the five game icons add CUSTOM5=1 (`release.json`
`tooltypes`); the source drawer holds `src/` in place of the encrypted
`AlienBreed3DHD_src.lzx`. Both variants boot with CUSTOM5=1 into level 1 in both views on
the a1200-fast, a1200-030 and a1200-040. Published, replacing the 27.11.2026 build. The next
version: the `$VER` and `_info` strings in `src/AlienBreed3D.s` and a new ReadMe entry.
