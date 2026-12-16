# Internals

## The releases

The slave knows four, by the CRC16 of the first `$1400` bytes of the unpacked `Main`:

| Version | Release | CRC16 |
|---|---|---|
| 1 | the original (SPS 513) | `$f5d9` |
| 2 | Beau Jolly | `$fa92` |
| 3 | Hit Squad | `$8886` |
| 4 | Virgin | `$e147` |

SPS 2466 (`tmp/game/JimmyWhitesSnooker`) is version 2: its patch values are in memory at
version 2's addresses (checked in a run).

## The slave

JOTD's 2.2 (`src/JimmyWhiteSnookerHD.s`): a direct slave (`ws_Version` 16, `WHDLF_EmulTrap`),
current directory `data`, 512 KB of chip memory, no expansion memory, no Kickstart. 3.0b
makes it `ws_Version` 17 (`ws_config`) with optional expansion memory for Enhanced
framerate. Quit key
F10, debug key F9.

`_initialise` loads `Main` to `$5ed0` with `resload_LoadFileDecrunch`, takes the CRC16 and
sets the version's patch lists and addresses (else `TDREASON_WRONGVER`). `_start` reloads
`Main` only if the version's load address differs (version 3: `$5ed2`), applies the first
patch list (`_p0_pl_v1`-`v4`) and runs the game. The game's own code then reaches the
protection, where `_p1` applies the second list (`_p1_pl_v1`-`v4`), puts the copylock's
checksum in `d0` and returns to the game after the protection.

## Patches

All offsets are absolute addresses (the lists are applied at 0). Versions 1, 2, 3, 4:

### First list (`_p0_pl_v*`)

| What | v1 | v2 | v3 | v4 |
|---|---|---|---|---|
| `PL_P _p1`: just before the protection | `$27996` | `$279de` | `$27bfc` | `$279ea` |
| `PL_NOP` 8: an ExecBase access | `$278ea` | `$27932` | `$27b4a` | `$2793e` |
| `PL_NOP` 8: an uneven COP2LC write (anti Action Replay) | `$28454` | `$2849c` | `$28666` | `$284a8` |
| `PL_P _lev3_int`: level 3 interrupt, each source acknowledged and dispatched | `$285d8` | `$28620` | `$287f2` | `$2862c` |
| `PL_PS _lev4_int` + `PL_W`: level 4 interrupt reads INTREQR | `$284fc` | `$28544` | `$2870e` | `$28550` |
| `PL_PS`: sound DMA writes followed by a 6-line wait | `$404ea $4046a $404f6` | `$40506 $40486 $40512` | `$4073e $406be $4074a` | `$4053e $404be $4054a` |
| `PL_P soundtracker_loop`: a CPU loop made a 6-line wait | `$405da` | `$405f6` | `$4082e` | `$4062e` |
| `PL_PSS`: audio channels 0-3 off, then the wait | `$402be $40324 $4038c $403f4` | `$402da $40340 $403a8 $40410` | `$40512 $40578 $405e0 $40648` | `$40312 $40378 $403e0 $40448` |
| keyboard: the game's handler killed, the slave's level 2 interrupt (quit key on a 68000) feeds its key code and flag | `$39728 $39730 $3967a $3968a $2860e $283ec` | `$39770 $39778 $396c2 $396d2 $28656 $28434` | `$3993a $39942 $3987e $3988e $28828 $285fe` | `$3977c $39784 $396ce $396de $28662 $28440` |

### Second list (`_p1_pl_v*`)

| What | v1 | v2 | v3 | v4 |
|---|---|---|---|---|
| `PL_L $60`, `PL_W $3e8`: the copylock's results | `$60 $3e8` | same | same | same |
| `PL_L`: checksum 2 | `$3b3da` | `$3b422` | `$3b636` | `$3b42e` |
| `PL_P _csum3`: checksum 3 writes its expected values | `$40a12` | `$40a2e` | `$40c66` | `$40a66` |
| `PL_NOP` 12: the manual protection | `$11ed6` | `$17340` | `$17524` | `$11ef6` |
| `PL_L move.w d1,$4a(a0)` | `$1203c` | `$174da` | `$176be` | `$12090` |
| `PL_P _diskaccess`: the save routine | `$4a37e` | `$4a39e` | `$4a5de` | `$4a3de` |
| `PL_L`/`PL_W` `ext.w d2`/`d3`, `bra.w`: the mouse's step is the low byte of old - new as a signed byte (3.0b of 15.12.2026 and later; below) | - | `$3991a`, `$39966` | - | - |

**The pointer's jump back** (the original's, every release presumably; fixed for v2). The VBL's
mouse routine `$3989e` takes `old - new` of each 8-bit counter and corrects a wrap past 127:
for a negative difference below -127 it adds 255 (moving left across 0 to 255: right but for
the off-by-one), for a positive one above 127 it takes `255 - old + new` (`$3993e`, `$3998a`),
positive where moving right or down across 255 to 0 needs it negative. So once every 256
counts moving right or down the pointer stepped the wrong way by half the step, which a fast
mouse made visible several times a second. The patch replaces the corrections with `ext.w`.

## Saves

`_diskaccess` takes the game's start sector (`$6b4` scores, else the saved game) and command
(load, save, initialise). Load reads `SaveDat.6CA` or `SaveDat.6B4` (5632 bytes each), or
decrunches the slave's initial copy when the file is missing; save writes the file;
initialise decrunches the initial copy and saves it.

## The frame loop

Addresses here are absolute too (SPS 2466; the image loads at `$5ed0`, so the file offset is
the address − `$5ed0`; below `$5ed0` is the game's own work area). The game runs in supervisor
mode on the stack at `$3f0`.

**Frames.** The 3D view's frame routine `$3b646` (called from about thirty places: the play
loop `$ba8e`, the menus, the camera moves) draws a whole frame into the back buffer and ends
in the swap `$3b720`. With a moving camera it fills the view's lines with the backdrop
(`$3b802`, `$3b8fa`: `movem.l` of 10 longs), transforms, clips and fills the table's polygons
on the CPU (`$14220` and below; the span fillers `$3f2a0`, `$3fab6`, `$3fb70`, `$3fe44`, `$3f942`,
`$3f9fc` write a word to each of the four interleaved planes, 160 bytes a line), then the
balls (`$150a4`, `$152dc`). With a still camera the alternate routine `$62ee` saves the drawn
table once (`$3b9e6`) and afterwards restores it by a CPU copy (`$3b9d8`) and draws only the
balls. The blitter is hardly used in the view (0.1% of the 040's time on custom registers).

**The swap** (`$3b720`) waits until more fields than the speed class allows have passed since
the last swap (`$5a44`, which the VBL counts), writes that count to `$5a46` (nothing reads
it), then waits for the copper window: copper interrupts at lines 48, 118, 142, 249 and 261
run `$39d30`'s table, the fourth sets `$3b71a` and the fifth clears it, so the swap happens on
lines 249-261, below the view. It toggles `$5a0e`, exchanges the draw and show buffers
(`$5f12`, `$5f0e`: `$6fe00` and `$77e00`) and counts the frame (`$5a56`, totalled each second
into `$5a5a`); the VBL loads the new bitplane pointers. A frame is shown on the next field only if
its drawing, interrupts included, ends within about 323 lines of the previous swap; otherwise
it waits a whole field more. Frame rates are 50/n. The display ends at line 251 (DIWSTOP
`$fcc1`), and the VBL's `$39c40` loads `$5f0e` into the bitplane pointers, so the window could
reach the end of the field.

**The speed class.** At boot `$28446` counts a loop between raster lines 75 and 175
(`$3b71c`): under 600 is class 2, under 750 class 1, else 0, in `$5a00`. The swap's minimum
fields come from the table at `$3b6fe` indexed by the class (+ `$5a06`, always 0): 1, 2, 3
fields, or from `$3b708` (1, 2, 2) on a still camera (`$62ec`). Measured: the A500 is class 2,
the A1200, a1200-030 and a1200-040 class 0.

**The VBL** (`$39526`) counts fields (`$59fa`, `$5a44`, `$5a3e`), runs the count-downs (`$5a38`
and others), loads the bitplane pointers (`$39c2c`), reads the keyboard through the slave
(`$396c2`) and from there the mouse (`$3989e`: the pointer moves by half the counts, clamped to
0-316 and 0-195, `$5cea`), the shot playback (`$c958`, below) and the clocks.

## Shots: simulation and playback

A shot is simulated before it is shown. `$cad2` (called for the shot played, and by the
computer player `$74da` for each shot it tries) repeats `$d342`, one step of the ball physics
for all 22 balls (their state at `$5484`, 24 bytes each), and `$d07a`, which writes a record
of the 22 positions (92 bytes: a long with a bit per ball on the table, then 22 × x, y) at
`$60760` + 92 × `$5b78`,
until every ball has stopped or 630 records. No frame is drawn meanwhile: up to 75 fields
in a demo game on the a1200-040, 255 on the A500, the computer player's tries included.

The playback is in real time: while `$5b70` is set the VBL (`$c958`) advances the record
shown, `$5b78`, by one a field up to `$5b7a`, and starts each sound event from a list
(`$5bbe`) on its field. The frame routine's first call (`$8eaa` → `$c9ae`) copies the
record for the current field into the ball structures (`$446c`, 52 bytes each). So the ball
simulation is a fixed 50 Hz step (a shot lasts at most 12.6 s), and a frame shows the
positions of the field it starts in: one record a frame at 50 fps, two at 25, three to six on
the A500 (measured: one record a field through three demo shots of 528, 337 and 265 records,
drawn at 16.0, 11.7 and 14.2 fps).

## What moves per frame

These advance a fixed amount per frame drawn, so in the original they run faster at higher
frame rates:

- The camera moves (`$bfbc`, loop `$c01e`-`$c07e`): from the current camera to a target in
  2^`$5b44` steps (16, or 8 for a small turn), one frame drawn per step, then the target.
  A demo game's moves take 14-28 fields on the a1200-040 and 53-65 on the A500.
- The camera icons (heading `$adba`-`$adfa`, pitch `$ae22`-`$ae5a`, distance
  `$b30a`-`$b344`; one handler per mouse button, in the table at `$a9f0`-`$aaea`): while
  held, the dispatcher (`$abce`, called after every swap from `$642a`) runs the handler
  once a frame. Each adds a fixed step through `$b08a` (heading, wraps), `$b09a` (pitch,
  clamped) or `$b0da` (distance, clamped to -7466..-355); the heading's step comes from the
  table at `$ad9a`, indexed by a speed-up (`$5b0a`) that grows by 2 a frame up to 30
  (`$ad52`).
- The TV camera that follows the ball in a shot (`$92e4` after each frame in the play loops;
  its modes `$930e`, `$9548`, `$9550` from `$c5e6`, and `$9568`): x, z and the heading follow
  the shot record and the balls, the distance moves by half the change of a ball distance
  (all by position), but the pitch steps by -192, -64 or -16 a frame (`$93d4`, `$9634`), and
  `$61e8` counts the frames with the ball still: at 40, with more than 100 records left, the
  camera cuts to an overview by a camera move (`$948e`).

The mouse camera control is not per frame. With the right button the distance moves by
32 x the pointer's vertical movement since the previous frame (`$c2cc`), with the left the
heading follows the pointer's angle around a centre (`$9028`): both by position, so the
total does not depend on the frame rate. The camera route ends with the same heading on
every machine (`$4f36`, +16583); the distance (`$4f34`, from -600: -3160 on the A500, -3384
on the A1200, -3512 on the a1200-030 and a1200-040) differs only by the pointer movement
before the mode takes its first position on a slow machine.

The random number generator (`$3c8b6`) mixes the field count (`$59fa`), VHPOSR and the
copper interrupt count (`$5a0c`) into its result, and the title and the menus call it in
real time, so no two demo games are the same.

## Enhanced framerate

`CUSTOM1=1` on a 68020 or better, version 2 only (`src/enhanced.i`, `_enh_pl_v2`, applied
after the second list); the 68000 and the other versions keep the original. The camera
advances by time, at one original step every `CAMERA_FIELDS` fields (3: 16.7 Hz, about the
A500's speed), so it moves at the same speed at any frame rate and only more smoothly where
frames come faster:

| Patch | What |
|---|---|
| `PL_PSS $3b766`, `$3b7ca` | both swaps: also count the fields since the previous swap (`enh_n`, at most 6) |
| `PL_L $3b720` | the swap takes speed class 0 (`moveq #0,d2`), whatever the boot benchmark measured; `$5a00` keeps its result |
| `PL_PS $3b75a`, `PL_NOP $3b760` | the swap's window: the original's (`$3b71a` set) or, on PAL, lines 263-`ENH_SWAPEND` (300): below the display and before the VBL, so the frame shows on the same field; a frame just over a field waits to the end of the field rather than a field more. NTSC fields end at line 262, so there nothing changes |
| `PL_PS $adfc $ae36 $ae5c $b320 $b344` | the camera icons' steps x `enh_n` / `CAMERA_FIELDS`, the remainder carried |
| `PL_PSS $ad52` | their speed-up: +2 every `CAMERA_FIELDS` fields |
| `PL_PS $93d4 $9634` | the TV camera's pitch steps, scaled the same way |
| `PL_PS $93a8`, `PL_W $93ae` | its count of frames with the ball still: +1 every `CAMERA_FIELDS` fields |
| `PL_P $c01e` | the camera move's loop: each frame shows the camera (fields from the move's start + 1) / `CAMERA_FIELDS` steps on, then the original's last frame on the target (`$c080`) |

**The frame in Fast RAM** (`_enh_fast_pl_v2`, applied when the expansion memory is at
`$200000` or above, so not on a machine without Fast RAM). The frame routine `$3b646` draws
the 3D view into a buffer in the expansion memory and copies it to the Chip back buffer once:

| Patch | What |
|---|---|
| `PL_PS $3b646`, `PL_NOP $3b64c` | the frame's start: the back buffer (`$5f12`) and its line table (`$5f16`) point to the Fast buffer and its own line table; then the original's `clr.w $62ea`, `jsr $647a.w` |
| `PL_PS $3b69c`, `$3b6b8` | the backdrop fill `$3b802`: note its top line from where it leaves a6 |
| `PL_PS $3b6e8` | before the icon panel `$9c4e`: copy the lines the backdrop rewrote (to `$140ce`) and line 199 (`$3b944`), whole lines or, in the narrow view (`$5aa4`), bytes 8-39 of each plane's row; put the pointers back |
| `PL_PS $150e0`, `$150ee` | the balls' line table (`$56b10` with `$5a0e` 0, `$570a0` with 4: 868 line addresses from line -156, `$57630` for lines outside the view): in a frame drawn in the Fast buffer, the slave's copy with the back buffer's lines in the Fast buffer |
| `PL_PS $f60a`, `$185c2` | after `$15956` builds the balls' tables for the view: rebuild the slave's copy from `$56b10` |
| `PL_PS $173a8`, `PL_P $27772` | after `$159be` builds the span fillers' mask tables (`$160e2`-`$169e1`, read only after): copy them to the expansion memory |
| operands of 12 `lea`s (`enh_fillrefs`: `$14224` to `$3db40`) | the fillers' tables' copies, for every caller (the same bytes); set when the patches go in |
| operands of 55 instructions (`enh_bvarrefs`: the ball drawing `$150a4`-`$153bc` and its 13 fillers' reads of `$15080`) | the ball drawing's variables `$1507e`-`$150a3` (only these instructions use them): a copy in the expansion memory, for every caller; set when the patches go in |

The copy goes before `$9c4e` because the panel writes its icons into both screens at fixed
addresses (`$3be5c`, `$3bf1c`, `$14aca` through the line tables `$15aa2` and `$15dc2`); in
the original the backdrop fill and the still camera's restore rewrite the same view region
every frame, so nothing drawn there earlier survives either way, and the frame never reads
the buffer before writing it. With the view from line 0 and the horizon in it the backdrop
fill writes line -1, the gap before the back buffer: the Fast buffer has 256 bytes before it
and the copy takes that line too. The interrupts read only the shown buffer (`$5f0e`). The
blitter routines that take `$5f12` (`$39ec0`) run only with `$62ea` set, which the frame
routine clears.

**The 3D view's code in Fast RAM** (`enh_CodeFast`, after every patch list, with the frame in
Fast RAM). The frame routine's call tree runs from a copy in the expansion memory, so on a
68020/030 its instruction fetches no longer go over the Chip bus. `tools/fastcode.py`
generates `src/fastcode.i` from frame replays and a recursive descent through the copied
blocks (`$8e00`-`$9eff`, `$b000`-`$b9ff`, `$13200`-`$159ff`, `$1a700`-`$1cd9f`,
`$3b646`-`$3c0ff`, `$3cc00`-`$3feff`, 42,848 bytes). In the copy:

| What | |
|---|---|
| absolute long operands naming copied code (calls, jumps, addresses pushed) | point at the copies |
| the code-address tables `$3dc8e`, `$3dcd6`, `$3dda2` (18 entries, read `(pc,d1.w)`, then `rts`), `$138ba` (48, through `lea $138fa,a4`) and `$145a4` (20, through `lea $145a4,a1`) | their entries and the two `lea`s point at the copies |
| the variables `$143fc` and `$14494` (read `adda.l var(pc),a3`, set by four `move.l`s at `$142d4`-`$14304`, the only instructions that name them) | the four writers' operands point at the copy's, so the copy keeps them |
| `movea.l $20(a2),a2; jsr (a2)` at `$1532a`, `$24` at `$15350` (routine pointers in the ball structures, Chip data) | `jsr enh_Call20`/`enh_Call24`: the stub loads the pointer and jumps to its copy when it points into a block, registers and flags as the original's |
| `move.w d6,d1; add.w d1,d1` (x2); `lea $140a4(pc,d1.w),a2` at `$1407e`, and the same with `d0` and `$140b4` at `$14096` (the view's limits, which `$185b2`/`$185ba` set in Chip RAM when the view changes) | `jsr` to a stub after the blocks that does the same with the table's absolute address (`lea (bd.l,dn.w)`), then `nop`s: the copy reads the live table. A copy reading its own stale table drew the view with the wide view's limits in the narrow one (7,000 writes more in a replay) |
| the slave's own calls of `$9c4e` and `$3b802` | the copies |
| `$3b646` in Chip RAM | `jmp` to the copy |

The rest of the blocks' data stays where it is: the copied code reaches it by absolute
addresses. `tools/fastcode.py` lists every PC-indexed read with its table's extent
(`INDEXED`) and fails when anything in the image names such a table by an absolute address,
unless the read is patched or the reference only reads (`READERS`). The game also rewrites operands inside its code (`$1431c`, the polygon's last line
address), which happens in the copy now, so Chip RAM's blocks go stale and a snapshot of a run
with the copy cannot seed `tools/framecheck.py`'s original run: its `--fastcode` builds the copy
from `src/fastcode.i` on a snapshot of an `-DENH_NOFASTCODE` build. The PC-indexed sine table
at `$1ad9a` (`(d7 & $fff) * 2`, to `$1cd99`) is why that block reaches `$1cda0`. Calls into the
blocks from the rest of the game (the game loop, the VBL) still run the Chip RAM code, which is
the same code reading the same data.

A VERIFY build (`make verify`, either setting of the option) takes the time out of the
random number generator (`PL_NOP $3c8e6 $3c908 $3c90e`) and resets its state at every rack
(`$8d84`), so a demo game from the start plays the same shots on every machine and build.

## Memory

The game itself is all in Chip RAM: the image (code, tables), the work area below `$5ed0`,
the stack at `$3f0`, the shot records at `$60760` and the screens. The slave and WHDLoad run
from Fast RAM, and with Enhanced framerate the slave's optional expansion memory
holds the Fast buffer the frame is drawn in, the balls' line table for it, the fillers'
mask tables, the ball drawing's variables and the copy of the 3D view's code (84 KB in all).

**Caches.** WHDLoad's `CACHE` enables the instruction cache and disables the data cache;
`DCACHE` enables both, and with the MMU marks Chip RAM cacheable write-through (the Amiga's
hardware refuses data caching there, so Chip data is never cached, and its writes are not the
copyback writes a 68040/060 cancels and restarts). With Enhanced framerate the code copy, the
Fast buffer and the tables are in the expansion memory, so only `DCACHE` caches their data; the
installed icon sets it. Nothing writes into the copied code after `enh_CodeFast` and its
`resload_FlushCache` (a run through the table, the route and 1,500 fields of a demo game on the
`a1200-030` left the copy byte for byte as it was), so neither cache can hold stale code there;
the game's own operand writes in Chip RAM code (`$aaaaaaaa` placeholders, `$3b454`..., `$da2e`)
are cached for instructions under `CACHE` as much as under `DCACHE`. A VERIFY demo game with
`DCACHE` on the `a1200-040` (MMU and both caches emulated) played the A1200's shots and camera
rests, and the route stayed at 50 fps on the `a1200-030` and `a1200-040`.

A census of one moving-camera frame of the original (`tools/census.py`, 49,834 instructions, 30,562 accesses,
interrupts not counted):

| Region | Accesses | |
|---|---:|---|
| the screens | 61.5% | 15,139 writes, 3,659 reads (span edges): must stay in Chip |
| work area below `$5ed0` | 23.6% | the camera and transform globals at `$4f00` by absolute words (134 instructions), the transformed vertices at `$600`-`$2e00` and the polygon and ball structures at `$4a00`-`$4e00` through registers |
| the image | 10.0% | its variables at `$15000` by absolute longs (54 instructions), the fillers' tables at `$16100`-`$16700` and `$1f600` through registers |
| the stack | 3.8% | must stay at `$3f0`, below |
| other Chip buffers | 1.0% | ball data at `$56c00` |

**The stack stays at `$3f0`.** The boot code sets it once (`$278ec`), and nothing else loads
the stack pointer, but the game reaches the stack area at fixed addresses through pointers
that are 0 or small plus an offset, so what it reads there is whatever the live stack holds:

| Code | Access |
|---|---|
| `$39ae2` (collision sound) | `movea.w $3a0a4,a0` (the first palette word, 0), then `$3a2`+52(a0): the word at `$3d6`, the high word of a return address. Non-zero takes `$39b02`, which pops 24 bytes more than `$39aac` pushed |
| `$3bfe0` | `$388`+78(a4): `$3d6` again |
| `$c618` | `$5b6c`+64+(`$3a8`−`$5b6c`): `$3e8` |
| `$ca9a` | −16464(a2) |
| `$3bffe`-`$3c03e` | `movem.w d0-d3` through a2 into `$3xx`: writes |

Found by a gdb access watchpoint on `$300`-`$3f0` with the stack moved (one minute of a demo
game, so there may be more). With the stack in Fast RAM (4 KB of expansion memory, the
deepest use 253 bytes) the route drew in 1.15 fields a frame instead of 1.24 on the 040, but
the demo game crashed at its first collision sound, and with that read redirected drew its
frames in 2-3 fields where the original takes 1, on the 040 and on the A1200 alike.

## Measurements

The camera route (`tools/jws.py route`, [development.md](development.md)): from the trick shot
table, 100 fields zooming out (right button, mouse down 8 counts a field), then 100 turning
(left button, mouse right 8 counts a field).

| Machine | Speed class | Zoom | Turn |
|---|---|---|---|
| a500 | 2 | 8.5 fps (4-6 fields a frame) | 12.5 fps (4-5) |
| a1200 | 0 | 13.0 fps (3-4) | 16.5 fps (3) |
| a1200-030, `CACHE` | 0 | 25.0 fps (2) | 25.0 fps (2) |
| a1200-040, `CACHE` | 0 | 25.0 fps (2) | 25.0 fps (2) |

A demo game (`tools/jws.py demo`, `frames 1500`) on the a1200-040 with `CACHE`: 40.4 fps, the
far views of shot playback near 50.

aprof of the route on the a1200-040 with `CACHE` and no MMU model (`--cpu=68040-NOMMU`, the
same 25.0 fps; CACR `$8000`, the instruction cache), per frame of two fields:

- 88.3% of the time is Chip-bus access; the instructions that make none cost 9.0%.
- The swap's wait for the window is 30% of the time (`$3b75a`): the drawing takes about 1.23
  fields (87,000 colour clocks), more than the field available, so every frame waits for the
  next window.
- The work makes about 40,000 Chip accesses: the backdrop fill 6,600 (`$3b802`: 9.4% of the
  time), the span fillers about 14,000 with their table reads (20%), the transforms, clipping
  and ball setup on the work area and the image's tables about 16,000 (24%), the stack 3,000
  (4%).

On the 040 FS-UAE times Chip accesses and charges almost nothing for other instructions
(about 14 million a second at any clock): the figures are a model, and a real 040 also
spends a few ms on the 50,000 instructions of a frame.

A VERIFY demo game from the start, 4000 fields (`tools/demo_run.sh`, `tools/demo_compare.py`):
every run plays the same shots (499, 451, 419, 475, ...). The camera's moves and the TV
camera following a shot, in fields:

| Machine | Option | fps | Moves (16 steps) | Moves (8) | Following a shot |
|---|---|---|---|---|---|
| a500 | on (a 68000: the original) | 10.2 | 53-65 | 27-52 | 351 |
| a1200-040, `CACHE` | off | 37.4 | 14-28 | 8-15 | 87-194 |
| a1200-040, `CACHE` | on | 36.6 | 48-49 | 24-25 | 198-289 |
| a1200 | on | 18.1 | 48-50 | 24-26 | 201-292 |
