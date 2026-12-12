# Internals

## The releases

The slave knows four:

- **Disk v1 and v2**, 3 disks; the boot block's long at `$6004` (disk offset 4) tells them
  apart: `$91d4e3e8` v1, `$c9804b44` v2. SPS 1819 (`tmp/game/Epic`) is v2; there is no v1
  here.
- **The mission disk**, played with the v2 disks (`CUSTOM1=1`; the file `mission`).
- **The HD-installable release** (SPS 1820), real files with the program `EPIC`. The slave
  takes this path when `EPIC` exists; `Epic1MB.slave` is built for it, with 768 KB of chip
  memory so the intro music plays.

## The slave

JOTD's 2.0 (`src/EpicHD.s`): a direct slave (`ws_Version` 17, `WHDLF_EmulTrap`,
`WHDLF_NoDivZero`), current directory `data`, quit key F10, 512 KB of chip memory (768 KB
with `ONEMEG_CHIP`) and 512 KB of expansion memory, with the caches set by `resload_SetCPU`
(chip memory not cached).

### HD release (`EPIC`)

The slave builds a fake exec at `$1000` (only `AllocMem` and `AvailMem`, over the slave's
own chip and fast pools), loads `EPIC` into expansion memory with `resload_LoadFileDecrunch`
and `resload_Relocate`, applies `pl_prog_v3`, copies the program's sound data and a short
sound buffer to chip memory (repointing four references) and jumps to it. The program
otherwise expected its big chip section; the copper lists are moved to chip at `$1010` and
`$1800` so the code can run in fast memory.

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
| `_plm2` | the mission's secondary program | keyboard, `_patch_num`, an SSP snoop, three blitter waits, a sound wait, the cache trap as a flush |
| `pl_prog_v1`, `pl_prog_v2` | `CODE` (disk v1, v2) | keyboard, `_patch_num`, the cache trap as a flush, the self-modifying text plot (flush after it), the relocation loop (flush after it), four DMA sound waits; v1 also INTENA/INTREQ values and a sound fix |
| `pl_prog_v3` | `EPIC` (HD release) | DMA and DMACON handling, the sound buffer, copper lists to chip, the manual protection, `Disable`/`Enable`, CPU detection (68000 assumed), quit to WHDLoad, DOS file open/read/write and the other OS calls, keyboard, the relocation loop, cache flushes after self-modifying code and after loading `THREEDEE.BIN`, the text plot, four DMA sound waits, a sound fix |

The sound waits are 5 raster lines (`_sound_wait`) and 3 (`_sound_wait_2`) where the game
looped on the CPU. Every patch is in `src/EpicHD.s` with JOTD's and Wepl's comments.
