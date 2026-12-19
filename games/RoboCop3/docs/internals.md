# Internals

## The slave

The reconstruction of Mr.Larmer's 1.3 (`src/RoboCop3.s`) is a direct disk slave (`WHDLF_Disk`, `WHDLF_EmulTrap`,
`WHDLF_NoDivZero`, `ws_Version` 10) with 1 MB of chip memory and no expansion memory, no
Kickstart. Quit key F10. It turns the instruction cache on and reads two tags:
`WHDLTAG_Private3` (non-zero for registered WHDLoad users) and `WHDLTAG_MONITOR_GET`.

`_Start` reads from `Disk.1`, with `resload_DiskLoad`:

| What | Disk offset | Size | To |
|---|---|---|---|
| boot block | `$0` | `$400` | `$864` |
| loader | `$3800` | `$2000` | `$864` |
| directory (name hash, disk offset, size per file) | `$2c00` | `$800` | `$3078` |

Between the first two it turns on copper and master DMA and calls the boot block's setup:
at boot block offset `$122` when its long at offset 4 is `$ebfb2b61`, at `$d6` when it is
`$bda4850b`, else `TDREASON_WRONGVER`. It patches the loader, calls it at `$86c`, loads the
main program (the file `CODE`) to `$8cb8`, patches it, checks the release byte at `$10e54`
(`'l'` PAL, `'o'` NTSC, else `TDREASON_WRONGVER`) against the monitor
(`TDREASON_MUSTPAL`/`MUSTNTSC`) and jumps to `$8cb8`.

## Patches

### Loader

Loader address A is loader offset A − `$864`, `Disk.1` offset A − `$864` + `$3800`.

| Address | Disk.1 | Patch | What |
|---|---|---|---|
| `$abc`, `$ac8` | `$3a58`, `$3a64` | `rts` | two loader routines return at once |
| `$8ba` | `$3856` | `jmp _LoadTrack` | read a track: `resload_DiskLoad`, `$1600` bytes a track, current disk |
| `$ad4` | `$3a70` | `jmp _SaveTrack` | write a track: into `Disk.3` with `resload_SaveFileOffset`, registered users only (the high scores) |
| `$b42` | `$3ade` | `jmp _LoadFile` | load a file by name ([below](#loading-a-file)) |
| `$11a2` | `$413e` | `jmp _DiskChange` | the disk number from the name's sixth byte minus `'@'`; reloads that disk's directory, calls `$f44` |
| `$1228` | `$41c4` | `jmp _LoadSector` | read the sector at the offset in `$1066` to `$8a78` |
| `$1b84` | `$4b20` | `bra.b` +4 | skips 4 bytes |
| `$1dd6` | `$4d72` | three `jmp`s | the cache handlers ([below](#cache-handlers)) |

### Main program

`CODE` is crunched on the disk; offsets are into the unpacked program (address − `$8cb8`).

| Address | CODE offset | Patch | What |
|---|---|---|---|
| `$149c6` | `$bd0e` | `bra.b` +2 | skips 2 bytes |
| `$152e0` | `$c628` | `nop`, `jsr _Fix152e0` | does `sub.l d0,($30,a0)` and `sub.l d0,($40,a0)` |

### Loading a file

`_LoadFile` hashes the name, finds it in the
directory at `$3078`, reads the file's first sector and calls the loader's decruncher at
`$de8`, which reads the rest through `_LoadSector`. It then patches what it loaded:

- a `move.w d0,$b00e00` at `$4f250` is skipped (`bra.b`);
- anywhere in the file: a `move.l #$12345678,$c00000` (a slow memory probe) and a
  `lea $7f00000,a0` (another memory probe) are branched over, the latter storing `$bfe001`
  where its code would have stored an address; at cache code (`move.l d0,-(sp); move.l
  #$1919,d0; movec d0,cacr`) the three cache handlers are redirected.

### Fast-CPU fixes

- The renderer 1.15 entry table at `DISK.INFO +$8` used to rewrite each
  caller's absolute JSR operand by adding a displacement. On the 68040 the
  cached old operand could enter the linker twice. In the flight initializer at
  `FLYING.3D +$4a12`, the second addition jumped into a branch extension word.
  The slave verifies the renderer entry table after load and branches directly
  from each entry to its original implementation. It flushes after publishing
  the table.
- The Mediabreak early-abort path calls the palette fades outside the script
  interpreter. Their shared tails at `MEDIABRK +$19ea` and `+$1a38` used to
  resume the interpreter with an unrelated pointer. The text wrapper could
  overwrite the raster wait at `+$1c06`, which then faulted on the 68040 MMU.
  The slave returns directly for the two early-abort calls. Normal script
  fades still resume at `+$2280`.
- Police Strike's hardware probe at `DRIVING.3D +$b930` (PAL) or
  `+$b8d2` (NTSC) decrypts two I/O operands immediately before executing
  them. Its original unconditional branch discards the result and the
  successful probe restores the operands and port state. The slave returns
  at entry to avoid executing stale instruction bytes with the cache and MMU on.
- In `VERIFY`, Police Strike runs the setup of two self-modifying traffic
  routines separately from the code they update. The 68060 faulted while
  fetching an old operand even with `NoCache`. The staged setup branches
  to the original body to restart instruction fetch. The native routines
  restore their instructions before the slave restores cache settings.
  The NTSC contact and waypoint reads are at `DRIVING.3D +$b118` and
  `+$fefa`. The PAL counterparts are at `+$b176` and `+$ff58`.

### Cache handlers

The game's three exception handlers that set the caches, at +0, +`$10` and +`$1c`, jump to
the slave's: both caches on, both off (`resload_SetCACR`), and a cache flush
(`resload_FlushCache`).
