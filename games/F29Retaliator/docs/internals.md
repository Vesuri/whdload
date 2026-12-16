# Internals

## The releases

DJ Mike's ReadMe lists four: the early PAL 2-disk release with the intro and scrolling
credits ("CBM Demo version 2", buggy; he recommends the others), the later PAL 2-disk release
("Final master v2.4", SPS 22), the Polish 2-disk release (the later one with a packed exe and
the copylock disabled) and the US 1-disk release ("Final master v4.0"). The imager decrypts
and unpacks every file, so the installed `loader` and `game` are plain code once
`resload_LoadFileDecrunch` has unpacked them. There is no Polish installation here.

## The slave

DJ Mike's 2.0 (`src/F29Retaliator.asm`): a direct slave (`ws_Version` 19, `WHDLF_ClearMem`,
`WHDLF_EmulDivZero`) with 512 KB of chip memory and an optional 32 KB of expansion memory
(`ws_ExpMem` `-$8000`; 2.0 asked for 16 KB). Quit key num `*`. `ws_config`: `C1` real-time
speed (2.0's frame delay, Off or 1 to 10, before; any old value turns it on).

`_Start` reads CUSTOM1 and the CPU, measures the display's field rate (`_EnMeasure`: the
lines past 255 in a field, 57 at 50 Hz and 7 at 60 Hz), clears the palette and, with expansion memory, moves the stack to
its top. It loads `loader_us` and `game_us` if `loader_us` exists (US: loader at `$1608`,
game at `$7a10`), else `loader` and `game` (PAL: `$e08` and `$720e`). It checks the code
(US: game offset `$28`; PAL: loader offset `$28`, `$12024ef9` the early release,
`$30390000` the later ones; anything else is `TDREASON_WRONGVER`) and applies that release's
loader and game patch lists with `resload_Patch`. With expansion memory it copies `$34fe`
bytes of draw code to expansion memory + `$400` and puts a `JMP` there at the original. It
builds the 32 text-plot routines ([SMC](#text-plot-self-modifying-code)), calls the
loader's setup at loader offset 8 and jumps to the game.

The game asks the loader for files by name; `_LoadFile` hashes the name to `gdata_<8 hex>`
and loads that file.

## Patches

Offsets are into the unpacked files (each patch list is applied at the file's load address).

### Loader

| What | Later PAL | Early PAL | US |
|---|---|---|---|
| `PL_W 1`: drive DF0: available | `$3e0` | `$3f8` | `$4b6` |
| `PL_L moveq #1,d0; rts`: pass the disk 1/2 check | `$3f0` | `$408` | `$4c4` |
| `PL_P _LoadFile`: the file load | `$a2` | `$ba` | `$be` |
| `PL_R`: drive access | `$5a4 $5b4 $5d2 $5ee` | `$586 $596 $5ae $5ca` | `$642 $652 $66a $686` |
| `PL_S`: drive access | `$ef0`-`$f08` | `$ec4`-`$edc` | `$f56`-`$f6e` |
| `PL_L moveq #0,d0; rts`: track load | `$714` | `$6f0` | `$7ac` |
| `PL_R`: track save | `$996` | `$972` | `$a22` |
| `PL_PS _KeybCheckLdr`: quit key | `$1092` | `$1066` | `$10f8` |

### Game

| What | Later PAL | Early PAL | US |
|---|---|---|---|
| `PL_S`: the trap setup at the start | `$0`-`$14` | `$0`-`$14` | `$0`-`$12` |
| `PL_PS _CRCCheck`: the code CRC's result (US value not right, never called there) | `$121aa` | | `$124aa` |
| `PL_R`: the expansion memory check (file cache) | `$26c82` | | `$27074` |
| `PL_R`: the cache check; `PL_NOPS`: cache traps | | | `$27682`; `$62 $6f6 $adc $100a8` |
| `PL_S`: the anti-NTSC check | `$620`-`$62a` | `$5e0`-`$5ea` | |
| `PL_R`: drive access | | `$f20c` | |
| `PL_PS _KeybCheckGame`: quit key | `$fbfe` | `$fc1e` | `$fd8e` |
| `PL_PS _FixMemOffset`: buffers placed below the SSP, assumed at the end of chip memory | `$f350` | `$f2f0` | |
| `PL_PS`: missing blitter waits (BLTAFWM/BLTALWM) | `$db10 $db56` | `$dade $db1c` | `$d872 $d8b8` |
| `PL_PS _DoFrameDelay` (C1), `PL_GA` the frame counter | `$a8c`, `$fb90` | `$9ba`, `$fbb0` | `$abe`, `$fd20` |
| `PL_S`/`PL_P`: pilot load | `$12c78`-`$12ca2`, `$12ca8` | `$12834`-`$1285e`, `$12864` | `$12f22`-`$12f58`, `$12f5e` |
| `PL_S`/`PL_P`: pilot save (once, not three times) | `$12cca`-`$12cd8`, `$12cde` | `$12870`-`$1287e`, `$12884` | `$12f6a`-`$12f70`, `$12f76` |
| `PL_S`/`PL_P`: high-score load | `$12dce`-`$12df8`, `$12dfe` | `$12898`-`$128c2`, `$128c8` | `$13056`-`$1308c`, `$13092` |
| `PL_S`/`PL_P`: high-score save | `$12e0a`-`$12e18`, `$12e1e` | `$128d4`-`$128e2`, `$128e8` | `$1309e`-`$130b0`, `$130b6` |
| `PL_PSS`: empty DBF loops in the sound player, 9 and 2 raster lines | `$23a1c $23aa4` | `$22e06 $22e7e` | `$23dfa $23e82` |
| `PL_PS`+`PL_S`: copylock passed | `$13f72`-`$148c8` | `$13dbc`-`$14712` | `$14258`-`$14b72` |
| `PL_B $60`: protection field checks pass | `$6b6 $958` | `$87e` | `$6ac $990` |
| timed button waits (3 s or fire): Ocean, title | `$11a $140` | `$11c $148` | `$142 $170` |
| timed button waits: credits and intro | | `$174b2 $174f8 $1752e $17578` | `$17cde $17d2a $17d60 $17daa` |
| timed button wait: mission | `$13f00` | `$13d4c` | `$141d8` |
| TRAPV made BVS (fails above a 68000) | `$244a`-`$248c` | `$23b8`-`$23fa` | done by the original |
| `PL_PSSA _PolygonFacing`: use the full face for the winding test | `$2b34 $2b5e` | `$2aa2 $2acc` | `$2b90 $2bba` |
| text plot SMC fix | `$114ea`-`$11576` | `$1143a`-`$114c6` | `$117f8`-`$11886` |
| `PL_GA`: text plot code, its jump slot, the draw code to relocate | `$11590 $11576 $31fa` | `$114e0 $114c6 $41a4` | `$118a0 $11886 $3272` |

### Text plot self-modifying code

The game's character plot copies one of 32 OR/AND combinations of `$14` bytes of code into
its loop before each character. The slave builds all 32 as complete routines at `$400` (in
expansion memory when there is some), and the patched plot calls the one for the character
through a jump slot (`move.l (4,pc),-(sp); rts`).

### Terrain polygon winding

In the later PAL release, Zulu Alert in the American desert flies toward sector 4E
without control input. Near heading 179, 250 kt and 11,450 ft, a strip of river disappears
on the shipped 2.0 slave and in enhanced mode. The projected five-vertex face at the start
of the gap reaches `$2abc` in both frames. Between the two original-slave frames, the
signed cross product of its first three projected vertices changes from +30 to -9 as
the coordinates round to pixels. The signed double area of the full face stays positive
(323 and 337). The original test therefore rejects a front-facing polygon.
`_PolygonFacing` uses the signed area of the entire projected outline. The 68000 routine
uses a 64-bit sum because the same test also runs before viewport clipping.

## Frame loop and game time

The flight main loop runs from game offset `$6c0` to the branch back at `$aa0`, one pass a
frame (later PAL release; the early PAL loop is at `$5ea`-`$9d0` and the US one at
`$6f8`-`$ad2`, mapped in "Enhanced framerate"). A pass reads the controls
(`$b764`), steps the flight model and the objects (`$107fc`, `$aafe`, `$f30`, `$17bfe` to
`$17af0`), clears the back buffer (`$87ca`: three D-only blitter clears of 8000-byte planes),
draws the horizon (`$1cef2`), the world (`$2d8e`, polygons through `$100c`) and the cockpit
and HUD (`$e836`), swaps (`$b0e`: the screen pointers at `$107d6`/`$107da`, 32000 bytes
each, and the copper lists at `$c0`/`$c4`), waits for the vertical blank (`$fcc6`: until the
VBL handler clears `$fcc4` or the beam passes line `$e6`), then draws the instruments
(`$cb4c`). Screens were at `$2e2ea` and `$35fea` in the profiled run.

The level-3 handler at `$fb38` counts fields in `$fb90` (long, free-running), in `$fb8a`
(reset to 1 at the top of each pass) and toggles `$fb8c` every 11 fields (blinking). **Nothing
reads `$fb8a`**: only `$6ce` and the handler reference it. `$fb90` feeds only one- and
two-second timers (`$dc98`/`$dd2c`/`$dec8`, `$1a646`). Everything else steps once a pass.

MEASURED (68040 run, climbing at a HUD speed of 894): the player position (three longs at
`$9fca`) moved 3.07 M units every frame, whether the frame took one field (52 frames) or two
(27). The A500 run moved 3.07 M too.

**The step is 1/8 s, and the HUD speed is knots.** The flight model (`$b764`, state at `$b724`;
`$b7d8`-`$b81c` convert it to the drawing's coordinates) moves the aircraft each step by
speed (`$b75c`, a long; the HUD shows its low word `$b75e`) x 864 / 512 = speed x 1.6875
(`$c61c`-`$c628`), the feet a second in a knot, in its own units, which `$c676` shifts
left 11 into world units. The world has 16384 units a foot (the HUD's altitude against the y
component), so a flight-model unit is 1/8 ft and a step moves speed x 1.6875 / 8 ft: 1/8 s
of flight at that many knots. At 894 kt that is 3.09 M units, against the 3.07 M measured.
**8 steps a second in real time, 6.25 fields a step.** (The manual's speeds are in mph, but
its gear and flap limits, 240/320 and 260/360, are the numbers `$183c8` compares the knots
with.) G (`$b744`, x10) is a modelled value from speed and stick (`$c142`), slewed by at most
0.8 a step, not derived from the trajectory.

| Machine, scene | Fields a frame | Frames/s | Game speed against real time |
|---|---|---|---|
| A500, runway at mission start | 5–6 (mean 5.7) | 8.8 | 1.1× |
| A500, climbing (sky only) | 1–3 (mean 2.3) | 21.5 | 2.7× |
| 68040, runway | 2 | 25.0 | 3.1× |
| 68040, climbing | 1–2 (mean 1.3) | 37.3 | 4.7× |

The 68040 rows are `a1200-040` with WHDLoad's `CACHE` (instruction cache only); the
profile itself ran on its core without the MMU model (below).

### Real-time speed on a 68000

`CUSTOM1` on a 68000: `_RealTimeCap` (once a frame, at `$a8c`; early PAL `$9ba`, US `$abe`,
where 2.0's frame delay sat) holds each frame to a step after the last, in quarter fields:
25 at 50 Hz, 30 at 60 Hz, so frames land 6, 6, 6 and 7 fields apart at 50 Hz. Late, it does
not catch up. It caps the speed but cannot raise it; frames slower than a step stay slow as
in the original. 2.0's frame delay waited a whole number of fields, and none of them is
real time.

MEASURED (`WARP=1`, runway): the A500 at 6.22 fields a frame (6, 6, 6, 7; 5.63 without
`CUSTOM1`), the US release on an NTSC A500 at 7.49.

## Enhanced framerate

`CUSTOM1` on a 68020 or better (`src/F29RetaliatorEnhanced.s`), all three releases. The
world steps every 1/8 s (8 Hz, the flight model's real time: 6.25 fields at 50 Hz, 7.5 at
60 Hz; step time is counted in quarter fields, so at 50 Hz steps land on fields 6, 6, 6 and
7 apart), and frames are drawn between steps with the camera, the player's aircraft and the
other objects blended. Offsets below are the later PAL release's.

**Releases.** `_EnA` holds the game addresses the code uses, the later PAL release's as
assembled; `_EnSetup` copies the early PAL or US release's table over it and applies that
release's patch list. The code reaches the addresses through 68020 memory-indirect modes.
The three main loops line up call for call with two exceptions: the early release's swap
`$a3c` does not build the copper list (the main loop calls `$f470` after it, and frames do
the same), and it has no warnings call. The US release's object records are shorter: the
type at +78 and 90-byte debris records. Its flight code scales speed by 864/512 like the
PAL releases' (`$c392`; early `$c834`), so its step is 1/8 s too.

**What a step keeps.** A write census (`tools/census.py`: the main loop replayed in Unicorn
from a dump taken at `$6c0`, each write put down to the main-loop call that made it) on the
runway and in low flight. Pure drawing, left out of the step: the clear `$87ca` (call site
`$7ec`), horizon `$1cef2` (`$7f2`), own aircraft `$af1a` (`$818`), world `$2d8e` (`$824`),
cockpit and HUD `$e836` (`$a04`), view overlays `$b232` (`$a3e`), the swap `$b0e`, the VBL
wait `$fcc6` and the instruments `$cb4c`. The simulation reads nothing they write but
`$fdae` (the blit mode, set before use;
a static crawl of each and its callees, `tmp/`-only, agrees). The messages `$26dc6` (`$a10`)
look like drawing on the runway but decide a touchdown: on the ground (the high word of the
height `$9fce` at ground level) they set end state 2 unless the gear `$a0c2` is down and
whole (1 to 3; above 320 kt down, `$183c8` sets `$ff` in its high byte), the speed is below
320 kt and pitch and roll are near level, and stopped on one of the theatre's runways they
show "PRESS Q KEY TO QUIT MISSION" and take Q (end state 20, "You landed ok"). They stay in
the step; frames draw them again with the end state kept. Kept in the step although they sit among the drawing calls:
the object sort `$1d8f2` (`$804`; it sorts against the camera into the object records, and
`$1f764` at `$8ac` and the collision test `$1d8cc` at `$8dc` read the result), the object
scripts `$1d978` (`$80a`), `$1d1de` (`$81e`, per-pass counters), the collision passes
`$17d70` and `$18892` (`$82a`, `$830`), sound `$23970` and the warnings `$183c8`.

**View overlays.** F2 draws the pilot's head over the rear cockpit after the messages,
through the same pass that draws the outside views' markings. The early PAL and US entry
points are `$b4d0` and `$af92`. The enhanced frame runs this pass in the original draw
order. F3 and F4 draw their side windows through the background pass and need no overlay.

**What the drawing reads from the step.** The camera (18 bytes at `$9fb6`: x, y, z longs,
angles `$9fc2`, `$9fc4`, `$9fc6`, written by `$aafe`), which `$70e`-`$744` copy to
`$143a`-`$1445` and turn into the matrix at `$1446` (`$f30`); the player's pose (`$9fca`:
x, y, z, angles `$9fd6`-`$9fda`), which the outside views' aircraft `$af1a` and the HUD
read; the object lists; and HUD values. Angles are byte offsets into the sine table at
`$689a`: 4096 a turn, in steps of 4.

**Objects.** Every object the drawing sees goes through `$fc8` (into camera space at record
+26, then the draw-list insert `$2d00`): from the sort's k-d tree query (children at +94/+98,
split on x and z), the debris ring of `$1d1de` (104-byte records; base, end, start and limit
pointers at `$1d0b8`) and the outside views' own aircraft. Records keep the position at +14
(x, y, z), angles at +38/+40/+42, the matrix built from them at +58 (`$1178`) and the type
at +92. `_EnObj` replaces `$fc8`'s first two instructions: in the step it records each
object (address, type, position, angles; 128 a step), in a frame an object recorded in both
of the last two steps, of the same type and not moved more than `$10000000`, gets its
blended position and angles and a rebuilt matrix if it turned; `_EnRestore` puts the records
back after the frame. Frames draw the debris with a copy of `$1d1de`'s loop without its
counters. The tables are in ExpMem past the stack (`EXPMEM_SIZE` is `$8000`, the stack stays
at `$4000`).

**Fine pitch.** The flight model keeps pitch in 1/64 degree (a word at `$ba52`, early PAL
`$bc66`, US `$b7c4`: 180 x 64 is level, 90-270 degrees in level flight), and `$b810`-`$b820`
give the drawing whole degrees (x 4096 / 360, in steps of 4); roll is whole degrees in the
model itself, yaw 1/64. Held back, the stick pitches 1.875 degrees a step, so the drawn pitch
moved 1 or 2 degrees a step and a slow pull none on some steps: blended frames then turned
in bursts. `_EnFine` gives the recorded poses the fine pitch (x 4096 / (360 x 64), steps of
4, 0.35 degree) where the whole degrees, converted as the game does, match the pose, and
the camera's too where it had the player's pitch (the cockpit). The game's own state keeps
its whole degrees. MEASURED (68040, stick held back): the frames' pitch moves 4 or 8 units a
frame, against steps of 8 to 24 units before.

**HUD pitch ladder.** The original ladder (later PAL `$eec8`, early PAL `$ee7a`, US
`$ec90`) already read the blended camera. Its positioning interval did not divide a full
turn evenly, so the ladder shifted as pitch wrapped through level. The later PAL and US
releases also used different intervals for rung selection and placement. The two-digit text
routine rounded X down to a multiple of four pixels. With the enhanced framerate on,
`_EnFine` records a separate HUD pitch at 32768 units per turn. `_EnLadder` blends it on the
same frame cadence as the camera and projects the three nearest rungs at consistent
10-degree, 57-pixel intervals. It uses the game's clipped line routine and font, and rounds
the endpoints and their labels to individual pixels. The early PAL release labels every
20 degrees.

**The loop.** `_EnSnap` replaces the clear's call: it keeps the last two steps' camera and
player poses. It starts again without a blend after a gap of more than 3 steps (a pause)
or a camera cut: a change of the outside view `$a0b2`, the cockpit's look `$a0b8` (front,
rear, left, right; early PAL `$a46c`, US `$9e3e`) or, in view 8, the object it follows
`$186a6` (early `$18012`, US `$18950`), so nothing slides from one view into the next. Zoom
(`$b228`, `$b22e`, 20 or 100 units a key) blends like any camera move. `_EnFrames`
replaces the swap: it runs `$183c8`, then draws frames. Each goes to the first field F it can
make (after the last one shown, and its last cost from now) with both poses k = 4F - T
twenty-fifths of the way from the previous step's to the last one's (T the step's time in
quarter fields on the 25-quarter cadence), runs the main loop's camera setup and the drawing
calls in the original order, puts the live poses back, swaps in the field before F, and
draws the instruments after the VBL. When F lies past the step, the next step runs first (T
+= 25; more than a step behind, the time is dropped), up to a frame early. The picture lags
the simulation by a step.

MEASURED (`WARP=1`, in flight after take-off, fields a step and a frame, 3.0b): A500
(cap) 6.24 a frame, A1200 6.24 and 3.0, A1200-030 and 68040 (`CACHE`) 6.29 and 2.0; early
PAL on the 68040 6.29 and 2.0, US on the 68040 7.50 and 2.0. The four machines were at the
same altitude and speed at the same time after take-off.

MEASURED (`WARP=1`, runway, fields a step and a frame): later PAL on the 68040 (`CACHE`)
6.25 and 2.4, on the A1200 6.26 and 4.0, on the A1200-030 (`CACHE`) 6.24 and 3.0; early PAL
on the 68040 6.26 and 2.9; the US release on the 68040 at 60 Hz 7.50 and 3.0. In flight the
later PAL aircraft covered 4835 ft in 200 fields (1209 ft/s) at a HUD speed of 714 kt (1205
ft/s). The camera the world drawing sees moves the same amount every frame across steps;
the outside view follows the aircraft smoothly in all three releases.

The throttle keys count once a step instead of once a pass, so holding `=` raises it at the
same rate on every machine. The instruments `$cb4c` run once a frame. Two of their counters
went by frames: the radar sweep `$da18` (`$d73c` subtracts `$40` a frame, `$7fc` a turn: 32
frames) and the warning beep's `$d1fc` (`$d178`, sound 5 every 21 frames while it holds;
the early release has none). `_EnSweep` turns the sweep `$40` a step, by the quarter fields
since the last frame with the remainder carried (a turn in 4 s), and `_EnBeep` counts the
beep in steps (early PAL sweep `$d782`/`$da28`; US `$d4b4`/`$d77a` and `$cef0`/`$cf74`). The
attitude ball differs between the two buffers in the original as well.

**The end of a flight.** No other loop draws the flight: the main loop is the only caller
of the HUD and the instruments, and leaves at `$a9a` when the end state `$a1e4` is set (3
crashed, 4 landed, 5 and 1 after ejecting, 20 quit; `$232d8` runs the debrief). Crashing,
ejecting and landing are states of the main loop counted in passes, now steps: ejecting
shows the outside view (4) while `$a0bc` counts down from 14, the same passes as the
original. Pause holds the simulation in the main loop; the blend starts again after it.

Before the messages went back into the step, frames tested "on the ground" against the
blended height, which a descent never reaches exactly between steps, so a bad touchdown
could go unnoticed.

MEASURED (68040, `CACHE`, enhanced): pause held the position over 200 fields and the
aircraft went on at its real-time rate after it; ejecting at 300 ft ended in the debrief
after 22 passes (137 fields); diving in went to "You crashed" and Q on the runway to "You
landed ok"; switching to the left view drew the new view in the next frame; a Sidewinder
fired at 20000 ft closed on the centre frame by frame; the sweep turned 63.9 units a step;
a scripted take-off and touchdown (lift-off below 320 kt with the gear down, idle, hold
1-2 ft, brake, Q) ended in "You landed ok". In a flown recording of Zulu Alert (enrolment:
Return, 1 for the American desert, 6 for Zulu Alert: in the air, diving, an enemy below to
the right; seen at heading 20, 4300 ft) the enemy aircraft moved and turned a little every
frame while the HUD speed changed every two or three, so it blends between steps.

## Performance

MEASURED with aprof on `a1200-040` with `--cpu=68040-NOMMU` and `CACHE`, 250 fields each
(FS-UAE's 040 charges only Chip-bus and multiply/divide time, so the CPU rows are
instruction-count estimates; blitter and Chip figures are the emulated bus):

| ms a frame | Runway (25 fps) | Climbing (36.4 fps) |
|---|---|---|
| WaitBlit `$fe4c` (423 and 317 calls) | 16.3 | 14.0 |
| VBL wait `$fcc6` | 0.2 | 5.5 |
| Other CPU work in Chip | 16.7 (86% Chip-bus time) | 7.5 (96%) |
| Relocated draw code in ExpMem | 4.8 | 0.0 |
| Frame | 40.0 | 27.5 |

By caller, the blitter waits are the screen clear `$87ca` (7.1 ms on the runway: waiting for
the previous frame's blits, then each plane), the HUD text plot `$11940` (82 characters, 328
waits, 5.7 ms in all on the runway), `$3056`, `$1cef2` and `$fcf0`/`$fcf6`/`$fdb6`. The
simulation outside the drawing is about 1 ms. Inclusive: world `$2d8e` 13.3 ms (runway only),
cockpit and HUD `$e836` 8.2–8.9 ms, instruments `$cb4c` 3.6–4.0 ms.

The A500 (68000, runway, 125 ms a frame) is CPU-bound: polygon setup `$2de2`, `$13aa`,
`$2abc`, `$2340` and `$12f6` take 47%, the text plot 13% (16 ms), blitter waits 10%, the
VBL wait 4%.

**Enhanced frames on a 68040.** The enhanced loop draws a frame and then waits for its field,
so a frame's cost decides whole fields: under 20 ms is 50 fps, under 40 ms 25 fps. MEASURED
(aprof as above, `CUSTOM1=1`, frames counted at the swap `$b0e`):

| ms a frame | Flight, before | Flight, now | Runway, before | Runway, now |
|---|---|---|---|---|
| Blitter waits `$fe4c` | 15.6 | 7.9 | 16.5 | 7.4 |
| Clear `$87ca` | 8.0 | 5.3 (CPU 3.6) | 7.6 | 5.0 |
| Text plot `$11940` | 3.9 | 2.8 | 6.8 | 5.4 |
| A frame's drawing (`_EnDraw`) | 22.7 | 19.6 | 34.0 | 31.4 |
| Instruments `$cb4c` | 3.6 | 3.6 | 3.6 | 3.6 |
| Frames | 25 fps | 25 fps | 17 fps | 25 fps |

On a 68040 or 68060 (`_PL_Game_*_Fast`) the CPU does two blitter jobs. `_EnClear` fills the
first plane and clears the third while the blitter clears the fourth, the clear's last blit,
leaving the registers, a0 and d1 as the original. `_EnChar` plots text as the four blits did
(each row shifted by `x & 15` with the row before carried in, the colour bit's 1s or 0s under
the glyph). While a frame draws, four characters share a screen word, so it gathers their
masks in ExpMem (the end of the object tables) and writes each word once, when a character
needs another word, when a blit waits (`$fe4c`, `_EnWaitBlit`) or when the frame ends;
elsewhere it writes straight through. The runway scene and the enrolment screens are
pixel-identical to the blitter's (only the ALT light's blink and the sweep, by time, differ).
The 68020 and 68030 keep the blitter: on the A1200 the CPU clear and text made flight frames
4 fields instead of 3, and the A1200-030 stayed at 2.

Flight still takes about 23 ms a frame. What is left is blitter-bound (the fills of `$2f92`
and `$3056`, the panel's `$fdb6`/`$fcf0`/`$fcf6`, the horizon and the clear's ground: 7.9 ms
of waits with no CPU work to overlap) and Chip-bound CPU work.

**Memory.** It is a 512 KB BaseMem slave: the game (`$720e` on), its data files, both screens,
the copper lists and every table are in Chip memory. Only ExpMem (32 KB) is elsewhere: the
stack, the text-plot routines, the `$34fe` bytes of draw code from `$31fa` and the enhanced
framerate's tables. The hot
routines above are all in Chip. Moving more needs the game relocated: it is a plain binary
with absolute addresses everywhere and no relocation table.
