# Internals

## The slave

JOTD's 2.0 (`src/F-18InterceptorHD.s`): a kick13 slave (KickEmu with `BOOTDOS`, `HDINIT`,
`DOSASSIGN`, `SETPATCH`, `CACHE`, `IOCACHE=10000`) that runs the installed files from
`data/`. `ws_BaseMemSize` is 512 KB chip; `ws_ExpMem` is 576 KB, the 256 KB Kickstart image
and 320 KB of fast memory (`CHIP_ONLY` would give 1 MB chip and none). Quit key num `*`.

`_bootdos` reads the CUSTOM1 and CUSTOM5 tags (neither is used), detects the joypads, keeps
the expansion memory's top nibble (`_msq`, for the access-fault fixes), opens graphics and
dos, assigns `DF0:` and `F18:` to the current directory, and `LoadSeg`s `f-18 interceptor`.
It stores the address of hunk 71 + `$165` as the in-game flag (`_ingamevaraddr`, non-zero
while flying), points the trap #0 vector at an `RTE` (Unit A's crack uses it), puts a
`JSR`-able fix at `$100`, applies `pl_main` with `resload_PatchSeg` and calls the program.

`slv_config`: `BW` (BUTTONWAIT) and `C3` (disable speed regulation).

## Patches

`pl_main` offsets are `resload_PatchSeg` offsets: the hunks' declared sizes laid end to end.
Each was checked against the bytes at that place in `data/F-18 Interceptor`.

| PatchSeg offset | Hunk + offset | Patch | What |
|---|---|---|---|
| `$006b4` | 0 + `$06b4` | `PL_PS wait_pic` (BUTTONWAIT only) | wait for a mouse button before the CloseLibrary call it replaces, holding the intro picture |
| `$008e2` | 0 + `$08e2` | `PL_PS _emulate_empty_loop` | a CPU-timed empty loop (title, after "welcome") becomes a 200-line beam wait |
| `$01590` | 0 + `$1590` | `PL_PSS keyboard_test` | the key store `move.b d0,-1(a6)`: CD32 pad buttons inject key codes |
| `$01a78` | 0 + `$1a78` | `PL_NOP` 6 bytes | protection |
| `$08286` | 0 + `$8286` | `PL_PS speed_regulation` (not with C3) | the per-frame `WaitBOVP` call |
| `$092e6` | 0 + `$92e6` | `PL_PS vbl_hook` (C3: `vbl_hook_no_regulation`) | the `JOY0DAT` read in the interrupt: counts fields, reads the pad |
| `$0fd7c` | 8 + `$0ba4` | `PL_L` `JSR $100.W` (`_fix_af_1`) | access fault #1: a pointer read from a table with data in its top byte (a 24-bit address habit) gets the fast memory's top nibble or-ed in |
| `$11468` | 9 + `$097c` | `PL_PSS _fix_af_2` | access fault #2, the same fix for another pointer |
| `$19737` | 20 + `$04c3` | `PL_B` 1 | protection passed flag |
| `$3a964` | 71 + `$027c` | `PL_B` 1 | protection passed flag |
| `$451c8` | 76 + `$0070` | `PL_P sound_delay` | a CPU-timed sound delay becomes a 5-line beam wait |

## Speed regulation

paraj's fix (2.0): the VBL hook counts fields, and at the frame's `WaitBOVP` the slave waits
until at least 4 fields have passed since the last frame while flying (at most 12.5 fps),
then makes the original `WaitBOVP` call. Outside flight (the in-game flag clear, text
screens) it waits for one field every fifth frame and not at all otherwise. `CUSTOM3=1` leaves the game unregulated. Not measured here.
