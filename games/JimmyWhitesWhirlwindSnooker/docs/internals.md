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
current directory `data`, 512 KB of chip memory, no expansion memory, no Kickstart. Quit key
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
it waits a whole field more. Frame rates are 50/n.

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

These advance a fixed amount per frame drawn, so they run faster at higher frame rates:

- The camera moves (`$bfbc`): from the current camera to a target in 2^`$5b44` frames (16),
  one frame drawn per step.
- The TV camera that follows the ball in a shot (`$930e`, from `$92e4`): its angles turn by
  fixed steps (`$b09a` with -192, -64, -16) and its height closes half the gap each frame.
- The mouse camera control (right button zoom, left button turn; `$14e84` → `$b626`): the
  camera route below ends with the same heading on every machine (`$4f36`, +16583) but a
  different distance (`$4f34`, from −600: −3160 on the A500, −3384 on the A1200, −3512 on the
  a1200-030 and a1200-040).

## Memory

Nothing of the game is in Fast RAM. The slave has no expansion memory, so the image (code,
tables), the work area below `$5ed0`, the stack at `$3f0`, the shot records at `$60760` and the
screens are all in Chip RAM; only the slave and WHDLoad run from Fast RAM (0.6% of the 040's
time). With `CACHE` the 040's instruction cache serves the code, but every data access goes
over the Chip bus.

A census of one moving-camera frame (`tools/census.py`, 49,834 instructions, 30,562 accesses,
interrupts not counted):

| Region | Accesses | |
|---|---:|---|
| the screens | 61.5% | 15,139 writes, 3,659 reads (span edges): must stay in Chip |
| work area below `$5ed0` | 23.6% | the camera and transform globals at `$4f00` by absolute words (134 instructions), the transformed vertices at `$600`-`$2e00` and the polygon and ball structures at `$4a00`-`$4e00` through registers |
| the image | 10.0% | its variables at `$15000` by absolute longs (54 instructions), the fillers' tables at `$16100`-`$16700` and `$1f600` through registers |
| the stack | 3.8% | |
| other Chip buffers | 1.0% | ball data at `$56c00` |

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
