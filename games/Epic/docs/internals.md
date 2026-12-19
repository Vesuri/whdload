# Internals

## The releases

The slave knows four:

- **Disk v1 and v2**, 3 disks; the boot block's long at `$6004` (disk offset 4) tells them
  apart: `$91d4e3e8` v1, `$c9804b44` v2. SPS 1819 (`tmp/game/Epic`) is v2; there is no v1
  here.
- **The mission disk**, played with the v2 disks (`CUSTOM1=1`; the file `mission`).
- **The HD-installable release** (SPS 1820), real files with the program `EPIC`. The slave
  takes this path when `EPIC` exists. `Epic1MB.slave` is built for it and runs
  with music in 512 KB of Chip RAM.

## The slave

Epic Enhanced builds on JOTD's 2.0 (`src/EpicHD.s`), a direct slave
(`ws_Version` 17, `WHDLF_EmulTrap`,
`WHDLF_NoDivZero`), current directory `data`, quit key F10, 512 KB of Chip RAM
and 512 KB of expansion memory, with the caches set by `resload_SetCPU`
(chip memory not cached).

### HD release (`EPIC`)

The slave builds a fake exec at `$1000` (only `AllocMem` and `AvailMem`, over the slave's
own chip and fast pools), loads `EPIC` into expansion memory with `resload_LoadFileDecrunch`
and `resload_Relocate`, applies `pl_prog_v3`, copies the program's sound data and a short
sound buffer to chip memory (repointing four references) and jumps to it. The program
otherwise expected its big chip section; the copper lists are moved to chip at `$1010` and
`$1800` so the code can run in fast memory.

The slave reserves ExpMem + `$30000` through `$49400` for the credits star
table. The CPU builds the table at hunk 0 `+$2a2dc` and reads it for screen
offsets and pixel masks. The native renderer writes the pixels to Chip RAM.
The fake Exec Fast pool starts after that table and ends at ExpMem + `$80000`.
Both allocation and availability use the same exclusive end.

### HD title music

`threedee.bin` is the packed title module. It decodes to 205,630 bytes, including
193,282 bytes of Paula samples. The shipped loader at `+$2d1fe` requires more
than 650,000 bytes of free Chip RAM before it loads the module. Lowering the
threshold alone let the song start but ran out of native heap during the credits
with 512 KB. Keeping the module resident after moving the star table also left
too little native heap to load CEPHEUS.

The patched loader decodes the module once into the fake Fast pool. The title
script copies it to an allocation in the native Chip heap before starting the
tracker. The tracker reads its patterns and plays its samples from that copy.
The native fade disables the tracker interrupt and all four audio DMA channels
before the slave frees the copy. A later credits or results sequence can
allocate a fresh copy. The render bitmaps and the other Paula buffers remain
in Chip RAM. The game reserves 16 KB at the end of the fake Chip pool. The
separate 8 KB above the pool contains the startup stacks.

The final 512 KB slave matched 48 title tracker rows against shipped 2.0,
including sample offsets, lengths, loop points, periods and DMA enable masks.
The A500 ran the full opening and AURIGA. A cached 68030 ran APUS, and a cached
68060 with an MMU and 32 MB of Zorro III Fast RAM ran CEPHEUS. All three
restarted the track after aborting flight and quit through WHDLoad with `OK`.
The APUS flight sample still had 84,124 bytes free in the native Chip heap.

### Disk releases

The slave clears `$800`-`$5fff` and loads the boot block (disk offset 0, `$400` bytes) to
`$6000`. v1 and v2 then call the boot block's setup (`$610c` / `$61be`), load the loader
(disk offset `$2200`, `$3000` bytes) to `$864`, patch it (`_patchmain`, `_patchmain_v2`:
runs of `bra.b` and `rts` over the loader's disk and protection code, then `pl_bsw_v1`/`v2`
and `pl_intrts`), run its setup at `$86c` and `$898`, find the last expansion memory block in
the list at `$9c78`, load `CODE` there through the loader (`$8b0`), apply `pl_prog_v1`/`v2`,
load the high scores and jump to it. The mission disk loads `mission` to `$7b8`, patches it
with `_plm1`, calls its setup at `$9c7a` and patches the secondary program it returns with
`_plm2`.

## Patch lists

Offsets: `pl_bsw_*` and `_plm1` are absolute addresses (the loader at `$864`, the mission
program at `$7b8`); `pl_intrts` is applied at 0 (v1), `$14a` (v2) and `$94` (the mission);
`pl_prog_*` and `_plm2` are offsets into the loaded program.

| List | For | What it patches |
|---|---|---|
| `pl_bsw_v1`, `pl_bsw_v2` | the loader | expansion memory setup (`_setexp`), track load (`_loadnum`), the copylock that reads data (`_copydata`), a disk check, high-score save, a snoop/blitter bug (a skip and `_blitwait_1`); v2 also a checksum |
| `pl_intrts` | the interrupt acknowledges (13, offsets `$2486`-`$258e`) | each INTREQ write done twice (`_intrts*`), so the request is cleared before `rte` on fast CPUs |
| `_plm1` | the mission program | copylock, expansion memory, decrunch, disk check, disk and motor routines, track load, high-score save, CIA accesses, CPU detection |
| `_plm2` | the mission's secondary program | keyboard, `_patch_num`, an SSP snoop, three blitter waits, a sound wait, the cache trap as a flush, and a cache flush after startup relocation |
| `pl_prog_v1`, `pl_prog_v2` | `CODE` (disk v1, v2) | keyboard, `_patch_num`, the cache trap as a flush, the self-modifying text plot (flush after it), the relocation loop (flush after it) and four DMA sound waits. V1 also fixes INTENA/INTREQ values and sound. V2 repairs the CEPHEUS patrol link. |
| `pl_prog_v3` | `EPIC` (HD release) | DMA and DMACON handling, the sound buffer, copper lists to chip, the manual protection, `Disable`/`Enable`, CPU detection (68000 assumed), quit to WHDLoad, DOS file open/read/write and the other OS calls, keyboard, the relocation loop, cache flushes after self-modifying code and after loading `THREEDEE.BIN`, the text plot, four DMA sound waits, a sound fix and the CEPHEUS patrol link |

The sound waits are 5 raster lines (`_sound_wait`) and 3 (`_sound_wait_2`) where the game
looped on the CPU. Every patch is in `src/EpicHD.s` with JOTD's and Wepl's comments.

## CEPHEUS patrol

Disk v2 mission 3 can enter flight and then crash. A cached 68060 with an MMU
and 32 MB of Zorro III Fast RAM reproduced the fault in shipped 2.0 and in the
field-paced build. The fault occurred in the waypoint steering routine at
`CODE+$1a7b6`, reading outside the game's 512 KB Chip RAM. It occurred at mission
field 1,383 in shipped 2.0 and field 8,268 with pacing.
The shipped 2.0 slave reached the mission timeout on the A500 test setup.

Both disk v2 and HD ship a 100-entry waypoint table for `STATILCA`. Entry 91
has successor 28,352, which the loader converts into a pointer. The preceding five
ground patrol routes loop back to their own starting entries. Entries 77–91
form the sixth route. The loader substitutes 77 for the malformed successor before
relocating it. The patch checks the count, record index, coordinates and original
successor at `CODE+$14c86` and HD hunk 0 `+$15ddc`. Disk v1 was unavailable.

With the repair, both releases ran past the full 18,000-field mission deadline
into `PREL_OUT.ANI` and quit through WHDLoad with `OK` on the same 68060 setup.
The cached 68030 disk v2 run confirmed the loaded 100-entry table differed only
at the repaired link. It also exercised target cycling, view changes and firing.
At field 10,559 the affected actor was navigating toward waypoint 80 after
wrapping back through waypoint 77.

## Game time

[Timing investigation](timing.md) maps the native field clock, frame-counted flight and
cinematic paths, and the constant-return timing helper. `src/timing.i` installs the
68020+ flight and clip clocks after each program's internal relocation, which changes
some original call operands even after the HD hunk has been relocated by WHDLoad.
`src/cockpit.i` maps the viewport hooks across disk v2, HD and the mission disk.
`actors.i`, `projectiles.i`, `effects.i` and `projection.i` hold render
copies and save the native projection scratch around each independent frame. A camera
cut seeds both samples from the committed view. `hud.i` defers score, timer, status
text, gear strokes and text, and radar pixel edits. Four radar buffers and the gear
stroke queue use CPU-only storage in `workspace.i`. The radar's native bitmap and
the video and audio DMA buffers stay
in Chip RAM. `input.i` and
`pointer.i` sample key releases, mouse axes and button levels for the flight
tick. `opening.i` interpolates opening and launch actors in the combined and
static-backdrop players. The final opening shot's clock follows the actor retirement
phases measured on A500. `clear.i` replaces the full terrain back-buffer clear on the
measured 68030 path and waits for the blitter before independent terrain point
writes. The mission disk starts from its own intro script.
