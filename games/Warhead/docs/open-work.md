# Open work

No slave changes yet. `src/warhead.asm` is Wepl's 1.4 source as the install package ships
it, with two edits for vasm; the game directory only sets it up on the repository layout:
it unpacks, builds (equivalent to the shipped slave, [development.md](development.md)), and
plays in space on the a500, the a1200 and the a1200-040 (`CACHE`), driven by
`tools/warhead.py` ([development.md](development.md#running)).

Nothing is released from here. A release needs a new slave version with a
`$VER: <name> <version> (dd.mm.yyyy)` string (the packager reads the version and date from
it; 1.4 has none) and a ReadMe entry above Wepl's history.

## Goal

Run smoothly on every CPU with all caches on. Everything that need not be in Chip RAM
runs from Fast RAM, and game time is a fixed simulation tick, separate from rendering, so
game speed does not depend on the frame rate. The 68000 must still play exactly as the
original does.

## What is known

Main-program offsets (runtime address minus `$6bbc`; disk offset is `$83800` plus the
offset, [internals.md](internals.md)).

**The frame loop** starts at `$45502`. In order: sim and setup calls; the 3D transform
(`$45534` calls rotate `$405b6` and project `$40648`); `$543aa` waits for the vertical
blank (polls `$102e` until the level-3 handler at `$54206` clears it); `$3d842` starts a
blitter clear of the back buffer (`BLTSIZE $c814`: 800 lines of 20 words, 320×200×4);
`$45562` busy-waits on `DMACONR` bit 14 straight after that; then drawing (`$4556e`, ...)
and the next frame. The VBL handler also accumulates the mouse (`JOY0DAT` deltas into
`$1054`/`$1056`), so input is gathered per field, not per frame. Variables live at
absolute-short addresses `$1000`–`$7fff`.

**A500 profile**: in space, rotating, 150 fields after launch (`SETUP=a500`, `WARP=1`,
Barto trace, reductions in `tmp/profiles/a500-space.pkl.gz`). The loop ran 75 times in 150
fields: **25 frames/s, two fields per frame**. Game time advances once per frame. Shares of
the 21.3 M traced cycles:

| Where | Share | What |
|---|---|---|
| `$45562` | 32.4% | CPU idles on the blitter clear it has just started |
| `$405b6` | 26.2% | rotate: 9 `muls` per vertex, matrix at `$1178`, three outputs |
| `$52154` tree | 15.1% | drawing (with `$3d9a4`, 6.7%) |
| `$40648` | 8.9% | project: two `divs` per vertex |
| `$543aa` | 7.2% | waiting for the vertical blank |

Chip bus DMA: CPU 30%, bitplanes 23%, blitter 13%, free 32%.

**Fast-CPU hazards seen so far**:

- `$45562` reads `DMACONR` immediately after `BLTSIZE` with no dummy read first. Agnus
  sets BBUSY a few cycles after the write, so a fast CPU can see "not busy" and draw while
  the clear still runs. There are 44 `BLTSIZE`/`DMACON` write sites in the main program.
  The slave patches only two waits (`_bw1`, `_bw2`).
- The game paces itself by "wait for VBL, then the frame". Wherever a frame fits in one
  field (68020 and up), the game will run at up to 50 frames/s and play twice as fast. Not
  yet measured.
- The slave sets no cache mode (`ws_flags` has no cache flags, no `resload_SetCPU`), has no
  `ws_ExpMem`, and declares 512 KB of Chip RAM. The whole program (about 340 KB of code
  and data, `$1172`–`$5c...`) runs from Chip RAM.
- The user reports audio problems on the first title screen. Not reproduced yet (the
  harness runs without sound).

## Plan

Each step finishes with the routine matrix (a500, a1200, a1200-030, a1200-040; 060 once
the 040 works) and a commit.

1. **Instruments.**
   1. `tools/warhead.py route`: the boot-to-space route above, gated on screens (a
      screenshot hash or a PC in the cockpit loop), not on time, under
      `WARP=1 DETERMINISTIC=1 JOY0=none`.
   2. A frame counter: in a probe build, the slave patches the loop head (`$45502`) to
      increment a longword in the slave's memory; `tools/warhead.py fps` reads it with the
      VBL count over N fields. Instruction traces work only on the 68000, 68020 and 68030
      (no records on the 040), so this counter is the cross-CPU baseline.
   3. A sim-tick counter and state hash (ship position, orientation, game clock) to show
      game speed and, later, equivalence.
   4. Baseline table: frames/s and sim ticks/s on the matrix, original slave, caches off
      and on.
2. **Audio on the title screen.** Record audio (`RECORD`) on a500 and a1200-040 and
   compare. Look for writes to `AUDxLEN`/`AUDxPER`/`DMACON` that rely on 68000 timing
   (DMA off and back on without a wait of a few lines; CPU delay loops in the replay).
   Patch with beam waits, as 1.4 did for `_delay1`.
3. **Correctness on fast CPUs, caches on.**
   1. Replace every blitter wait with a correct one (dummy `DMACONR` read, then poll), via
      the patch list. Find every `BLTSIZE` write that has CPU chip accesses after it with no
      wait, using a write watch on the clear's target while the blitter runs.
   2. Find the remaining CPU-timed loops (`dbf` delays, `$bfe001` polling counts, the
      keyboard handshake already done) by static scan and patch them with beam/CIA waits.
   3. Self-modifying code: run with the instruction cache on (`resload_SetCPU`) on the 040
      and 060. Statically scan for writes into the code range and check them with a write
      watch over the code. Patch any found, or flush with `resload_FlushCache` at those
      points.
   4. Enable the caches in the slave: `resload_SetCPU` with IC (plus DC and the copyback
      mode where Chip RAM is uncached, as WHDLoad's MMU setup provides). Check that the
      game plays and the screens match the 68000's in each matrix setup.
4. **Fixed simulation tick, separate from rendering** (the playbooks
   `fixed-time-simulation.md` and `simulation-and-presentation.md`).
   1. Split the frame loop into the simulation (input, physics, AI, messages, game clock)
      and the presentation (transform, clear, draw, swap), with a call graph from Ghidra
      and the trace. List everything the sim reads from the renderer (visibility, the
      transformed vertices in hit tests) and break those dependencies.
   2. The tick is 25 Hz, the 68000's rate, so game speed matches the original. The VBL
      handler counts ticks. The loop runs as many sim steps as have come due (capped, so
      a slow scene slows down rather than spiralling), then renders once.
   3. On the 68000 the original loop stays as it is: one step per frame, two fields. The
      new loop runs on the 68020 and up only, under a `CUSTOM1` option, following the
      repository's enhanced frame-rate pattern.
   4. Optional: interpolate the orientation and position between ticks, so the view moves
      smoothly at 50 frames/s.
   5. Prove it with the state hash: on the 68000, the same input gives the same hash per
      tick as the original slave. On the 68020 and up, the game clock advances 25 ticks per
      second whatever the frame rate.
5. **Fast RAM.**
   1. Find what must stay in Chip RAM: every address that bitplane, copper, sprite, audio
      and blitter DMA touches, from the DMA records of traces covering the title, cockpit,
      space, explosions and messages. Everything else is a candidate. Keep the
      absolute-short variables (`$1000`–`$7fff`) in place: absolute-short can only address
      them there.
   2. `ws_ExpMem` (WHDLoad allocates it, so no buffers in the slave), and reduce
      `ws_BaseMemSize` if it still fits.
   3. Stage A, hot code: copy the pure-CPU routines (rotate, project, the `$52154`
      drawing helpers that only compute) to ExpMem on a 68020+ with Fast RAM, and redirect
      them with entry jumps. Relocate their internal absolute-long references and fix their
      PC-relative ones (the Damocles M1 pattern).
   4. Stage B, the whole program: build a relocation table for the main program (absolute
      longs into `$6bbc`–end in the code, pointer tables in the data) from Ghidra plus a
      scan. Check it by loading the program into Fast RAM, filling the old Chip copy with
      a trap pattern, and running the route. Leave in Chip RAM the graphics, samples, copper
      lists and screens from 5.1.
   5. Move the large tables the hot loops read (vertex lists at `$10fa`..., the matrix
      buffers) to Fast RAM by redirecting their pointers.
6. **Performance** (after 3–5, measured with step 1's counter).
   1. Overlap the blitter clear with CPU work. Start the clear before the transform and
      the sim steps, which touch no chip, and wait just before drawing. That reclaims most
      of the 32% on every CPU, including the 68000 if the frame order allows it there.
   2. Re-profile on the 68020 and 68030 and take the next item from the measurements.
      Expect rotate and project, with 32-bit multiplies and `divs.l`, then drawing.
7. **Release** 1.5: `$VER`, ReadMe lines, the CUSTOM1 tooltype in the icon, the full
   matrix once.
