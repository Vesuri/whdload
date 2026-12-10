# Internals

## The slave

Wepl's 1.4 (`src/warhead.asm`): a direct disk slave (`WHDLF_Disk`, `WHDLF_EmulTrap`,
`ws_Version` 10) with 512 KB of chip memory and no expansion memory, no Kickstart. Quit
key F10. It keeps `_resload` at `$100`.

`_start` loads the boot program ("1000.exe", `$578a8` bytes) from disk offset `$5800` to
`$1172`, applies `.pl` with `resload_Patch` (absolute addresses) and jumps to `$175a`. The
boot program's track loader becomes `_loader`, which reads with `resload_DiskLoad`; when a
read lands at `$6bbc`, the main program, it applies `.plmain`.

Addresses on the running machine map to `Disk.1` offsets as follows: boot program address
A is disk offset `$5800 + A - $1172`; main program address A is disk offset `$83800 + A -
$6bbc` (block `$41c`). Both were checked against the original instructions on the image.

## Patches

`.pl`, the boot program (disk offset; program offset from `$1172`):

| Disk offset | Program offset | Patch | What |
|---|---|---|---|
| `$089a4` | `$31a4` | `PL_ORW $200` | BPLCON0 colour bit in a copper list |
| `$089fa` | `$31fa` | `PL_S $32` | keep WHDLoad's exception vectors |
| `$08a6c` | `$326c` | `PL_P _dmaon` | wait for the vertical blank before the DMACON write |
| `$092a8` | `$3aa8` | `PL_S 8` | skip an illegal `$bfed00` access |
| `$092ce` | `$3ace` | `PL_PS _keyb` | keyboard: quit and debug keys |
| `$092ec` | `$3aec` | `PL_PS _keyback` | keyboard handshake: a 3-line beam wait |
| `$0a030` | `$4830` | `PL_P _delay1` | a CPU-timed delay becomes a 211-line beam wait |
| `$0a8e6` | `$50e6` | `PL_P _loader` | the track loader |

`.plmain`, the main program (disk offset; program offset from `$6bbc`):

| Disk offset | Program offset | Patch | What |
|---|---|---|---|
| `$c0548` | `$3cd48` | `PL_PS _bw1` | blitter wait before a BLTDPT write |
| `$c07f4` | `$3cff4` | `PL_PS _bw2` | blitter wait before a BLTAMOD write |
| `$c44de` | `$40cde` | `PL_S $10` | copylock |
| `$c9aac` | `$462ac` | `PL_W $303c` | extro: `move.w $40,d0` made `move.w #$40,d0` (it hung on the Sirius-5 explosion) |
| `$d6d74` | `$53574` | `PL_ORW $200` | BPLCON0 colour bit |
| `$d6dca` | `$535ca` | `PL_S $32` | keep the exception vectors |
| `$d772e` | `$53f2e` | `PL_S 8` | skip the illegal `$bfed00` access |
| `$d776a` | `$53f6a` | `PL_PS _keyb` | keyboard |
| `$d7788` | `$53f88` | `PL_PS _keyback` | keyboard handshake |
| `$d871c` | `$54f1c` | `PL_P _delay1` | the delay |
| `$d94a2` | `$55ca2` | `PL_P _savegame` | save and load games as `save/game.<n>` files |

The source writes the `.plmain` addresses as `$xxxxx-$ab2`; the table gives the results.
