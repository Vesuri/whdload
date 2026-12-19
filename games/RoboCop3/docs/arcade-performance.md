# Arcade timing and performance

The stock-speed replays used the pinned PAL and NTSC game data and
Mr.Larmer/Wanted Team's 1.3 slave. The A500+ ran at 7.09 MHz in PAL and
7.16 MHz in NTSC. The other machines were the 14.19 MHz
`a500+-020` and the FS-UAE `a1200-040` preset with `WHD_ARGS=MMU`, 32 MB
Zorro III Fast RAM and the emulated 68040 MMU active. The FS-UAE 68040 CPU
timing model limits how these numbers transfer to hardware.

## Arcade route

After the title, enter three digits at the manual prompt. The shipped slave
accepts any three digits. Let the credits finish, select English with F1 and
Arcade Action with F2, then wait for the headlines. The options are OCP Tower
(F1), Crazed Punks (F2), Police Strike (F3), Gyropack Trials (F4) and
Android versus Cyborg (F5). The game may continue a briefing or cinematic
after Return. OCP Tower, Crazed Punks, Police Strike and Gyropack Trials respond
to mouse motion. The duel displays “KEYS OPERATIVE” and also has a joystick mode.

## Clocks and rendering

| Mode | Native timing |
|---|---|
| OCP Tower and Crazed Punks | The level-3 handler in `CORRIDOR.3D` increments the field counter at `+$92c`. Mouse sampling, a combat countdown and other work run from this interrupt. Some foreground motion multiplies by the counter at `+$f19c`. The foreground loop resets the counter at `+$662`, renders and swaps the buffers at `+$fad0`. The wait at `+$61c` synchronizes with the interrupt and is called twice on the ordinary loop path. |
| Police Strike | The VBL handler increments the elapsed-field byte at `DRIVING.3D +$12464` during play. The foreground code at `+$422` reads it, computes a speed-scaled value and clears it for the next rendered pass. The buffer swap starts at `+$1f14`. |
| Gyropack Trials | `FLYING.3D +$da1c` counts fields and `+$408` reads the elapsed count. The foreground multiplies flight velocity by the elapsed count at `+$430`. Some sequences count foreground passes. For example, the input-mode label at `+$2c0` advances once per pass. |
| Android versus Cyborg | The combat interrupt increments a field byte and decrements a gated countdown. This establishes an independent clock. The combat and animation writes still need to be traced against the foreground loop. |

The original design mixes vertical-blank updates with variable-time
foreground updates. The video field is the strongest reference for intended
time. PAL supplies roughly 50 field ticks per second and NTSC roughly 60.
The A500's observed presentation rates are useful baselines for the original
feel. Establishing a canonical world cadence requires tracing how input, AI,
collisions, weapons and scripted sequences consume those fields in each mode.

In one OCP Tower check, a 50-field hold of the forward button moved the player
195 units along the corridor on the A500+ and 184 on the 68020. Both started
from the same position. The runs had different headings by the end and the
foreground consumed the input at different phases of its loop. The similar
distances are consistent with elapsed-field compensation. Exact movement
equivalence still needs a route with matched headings and input sampling.

## Short capture windows

The table records complete intervals between swaps after entering a stage and
applying mouse movement. Counts come from foreground swap calls on the 68000
and 68020, or changes in the displayed bitplane buffer on the 68040 MMU core.
The OCP Tower buffer changes and instrumented swap calls agree on the full
intervals on the 68000 and 68020. Each window covers 24 or 30 emulated fields.
These are local scene measurements rather than stage averages.

| Scene and version | CPU | Fields per picture | Approximate pictures per second |
|---|---|---:|---:|
| OCP Tower, 1.3 | 68000 | 10 | 5.0 |
| OCP Tower, 1.3 | 68020 | 7 | 7.1 |
| OCP Tower, 1.3 | 68040 MMU | 4 | 12.5 |
| Crazed Punks, 1.3 | 68020 | 13 | 3.8 |
| Police Strike, 1.3 | 68020 | 8–10 | 5.0–6.2 |
| Gyropack Trials, 1.3 | 68020 | 6 in the complete intervals | 8.3 |
| Gyropack Trials cockpit, 1.4b | 68040 MMU | 4 | 12.5 |
| Android versus Cyborg, Mediabreak fix only | 68040 MMU | 3 | 16.6 |

In the OCP Tower samples, the foreground VBL polling loop took 10% of the
68000 window and 24% of the 68020 window. The latter spent about 4% at the
identified blitter busy polls, including the three in `CODE` at `+$170`,
`+$1b0` and `+$1f0`. That is a lower bound for blitter polling because
other sites may still need attribution. The remaining samples include CPU work
in the polygon renderer, screen and HUD updates, and interrupt work. The
68040 MMU trace supplied display buffers without instruction cycle attribution.

## Corridor replay

The replay holds forward for 120 fields, moves the mouse in three
increments, and then holds fire for 20 fields. Its clock starts at a parked
vsync after reaching the verified foreground loop. It checks the selected
stage and samples gameplay and both logical buffer pointers at each field
boundary. The full route exits with Escape and confirms a second entry.
Two independent PAL Tower runs on the 68040 produced identical JSON over
all 161 sampled boundaries and at re-entry.

| Opening route | Machine | Complete logical buffer exchange intervals | Displacement X, Z at field 128 |
|---|---|---:|---:|
| PAL OCP Tower, 1.3 | 68000 | 9 × 9 fields, 4 × 10 fields, 2 × 11 fields | +15, +432 |
| NTSC OCP Tower, 1.3 | 68000 | 2 × 10 fields, 7 × 11 fields, 3 × 12 fields, 1 × 13 fields | +14, +469 |
| PAL OCP Tower, 1.4b | 68020 | 25 × 6 fields | +14, +460 |
| PAL OCP Tower, 1.4b | 68040 MMU, 32 MB Zorro III | 39 × 4 fields | +13, +450 |
| NTSC Crazed Punks, 1.4b | 68040 MMU, 32 MB Zorro III | 30 × 5 fields, 1 × 6 fields | +460, −57 |

The Tower positions were sampled at the same replay field and heading.
The elapsed-field multiplier keeps forward speed similar across the
foreground rates. The exact position can differ because the game samples
held movement and heading once per pass and rounds each displacement.
Enemy actions use a pass counter, and the foreground also advances the
projectile. The Tower enemy counter reached 17 on the 68000, 27 on the
68020 and 41 on the 68040 over 160 PAL fields. All three logged 20 fields of
firing input.

The 68000 Tower exchanges average 191 ms on PAL and 187 ms on NTSC across
the complete intervals, using nominal 50 and 60 Hz. This supports a
roughly 200 ms interval for pass-counted corridor events. During the early
straight hold, PAL advanced 35 Z units in nine fields and NTSC advanced
43 Z units in eleven fields, about 3.9 units per field in both releases.
The NTSC release therefore moves faster per second on that route. The
same field-indexed input spans different durations in the two standards.

```sh
. ../../common/env.sh
VARIANT=RoboCop3NTSC SETUP=a500+ FAST_KB=2048 SLAVE=original \
  python3 tools/corridor_route.py tower tmp/ntsc500-reference.json --gameplay-only
```

The 68020 PAL raster experiment matched the sampled state before either
arm reached the renderer. With both calls executed, the foreground read
aim color 4, which selects an impact record with an effect. With both
calls omitted, the same aim point read color 1, which selects a record
without an effect. The tool sampled the game's color and independently
reconstructed it from the four planes. Three game fields elapsed during
the normal rendering path, compared with zero on the skip path. The probe
establishes a raster dependency on a stationary frame. The
[pacing experiment](#corridor-pacing-experiment) keeps the authoritative
raster for both foreground aim and the field handler's projectile query.

## Arcade opening replays

`tools/arcade_route.py` parks at the playing loop and samples 160 fields
of driving, flight or combat. It records the BPL1 pointer written into the
viewport Copper list. Police Strike also records the dashboard pointer.
The stock runs use Mr.Larmer/Wanted Team's 1.3 slave. The accelerated runs
use 1.4b, an emulated 68040 for PAL or 68060 for NTSC, MMU, and 32 MB
Zorro III RAM.

| Scene | PAL 68000 | PAL 68040 | NTSC 68000 | NTSC 68060 |
|---|---:|---:|---:|---:|
| Police Strike | 1 × 9, 8 × 10, 5 × 11 | 3 × 4, 25 × 5, 3 × 6 | 1 × 11, 5 × 12, 6 × 13 | 79 × 2 |
| Gyropack Trials cockpit | 16 × 6, 7 × 7, 1 × 8 | 39 × 4 | 7 × 7, 7 × 8, 5 × 9 | 79 × 2 |
| Android versus Cyborg | 4 × 10, 6 × 11 | 50 × 3 | 4 × 12, 4 × 13 | 79 × 2 |

The entries count complete intervals in fields. At stock speed the
exchanges average about 205 ms for driving, 130 ms for flight and 210 ms
for the duel in both standards. The first stock duel exchange
occurred later, at field 44 on PAL and field 53 on NTSC.

Police Strike reached a final speed value of 74 on all four machines. On
PAL the car's X coordinate changed by −1,052 units on the 68000 and
−1,189 on the 68040 by field 160. Gyropack motion and orientation changed
on all four machines. The duel lost exactly 160 round-timer ticks on all
four machines. The foreground advances its animation countdown separately,
so combat needs its own cadence. The accelerated duel replays exercised
movement and the attack input, with score and damage unchanged.

Police Strike also completed the PAL 68040 route through Escape and a second
entry. All three engines reached their Escape handlers on stock NTSC
and on the NTSC 68060. The dashboard BPL1 pointer stayed fixed over
both NTSC driving routes.

```sh
. ../../common/env.sh
SETUP=a500+ FAST_KB=2048 SLAVE=original \
  python3 tools/arcade_route.py drive tmp/drive-stock.json
SETUP=a1200-040 FAST_KB=0 EXTRA_ARGS='--zorro_iii_memory=32768' WHD_ARGS=MMU \
  python3 tools/arcade_route.py duel tmp/duel-040.json
```

## Memory

This is a direct disk game with a private memory layout, so there are no Exec
`MEMF_PUBLIC` allocations to reclassify. The slave requests 1 MB Chip RAM
and zero `ws_ExpMem`. The native geometry renderer, its CPU-side tables and the
active game stack all showed up in Chip RAM even with Zorro III Fast RAM.
The corridor loader's original memory probes do not discover WHDLoad's Fast
RAM. In the measured runs it placed the `CORRIDOR2` code and level data in
the upper part of Chip RAM. Copper lists, bitplanes, samples and buffers
accessed by the blitter need Chip RAM. Game code, the normal CPU stack and
CPU-only work buffers are candidates for relocation after auditing their references.

In a diagnostic A/B run, an optional 32 KB Zorro II allocation held the 68020
supervisor stack. Both arms started at the same OCP Tower movement call on a
stationary player and showed seven pictures over 42 fields. The Fast RAM arm
spent about 4.8 ms more per picture in the VBL polling loop, consistent with
extra headroom inside the same six-field presentation interval. The experiment
covers that opening scene and does not ship in 1.4b.

## Compatibility checks

On the 68040 MMU/Zorro III setup, the original PAL Gyropack run failed when the
renderer rewrote a JSR operand a second time. The repaired run reached the
cockpit and changed heading with mouse movement. The 17 live table entries
branched to the same destinations as the original linker, and the Gyropack
call site retained its original operand. Escape from OCP Tower also returned
to high scores and Arcade Action on the repaired PAL and NTSC runs.
Gyropack Trials reached the cockpit and responded to mouse movement on the
emulated 68060 with MMU and 32 MB Zorro III Fast RAM as well.
Police Strike reached the dashboard and responded to mouse steering on both
repaired editions under 68040 MMU emulation. The original NTSC probe had
faulted during stage initialization.

## Reproducing the captures

Use a private instance, with `SLAVE=original`, `WARP=1`, `DETERMINISTIC=1`,
`WINDOW=none` and `JOY0=none`. The server commands
`gdb monitor key RAW 0|1`, `gdb monitor fields N` and
`gdb monitor mouse DX DY` drive the menu and play. Raw `44` is Return,
`45` is Escape and `50`–`54` are F1–F5. Use
`gdb monitor input JOY1_FIRE_BUTTON 1` for left mouse down, then release
it with state 0. Capture 24 or 30 fields through `profile` after the
gameplay screen appears, without a breakpoint in the interval. The big-endian
long at offset `$e4` in each Barto field's custom-register block is the
first bitplane pointer. Police Strike changes bitplane pointers partway down
the display for the dashboard, so count the foreground swap there.

### Field-indexed corridor route

From the game directory, source AmigaXDev and use two fresh outputs to
check a replay. The tool boots a private instance and stores the input
schedule, video and machine settings, mounted disk and executable hashes,
player pose, input flags, AI and projectile state, RNG, score, energy and
buffer pointers in JSON under `tmp/`.

```sh
. ../../common/env.sh
SETUP=a1200-040 WHD_ARGS=MMU python3 tools/corridor_route.py tower tmp/tower-a.json
SETUP=a1200-040 WHD_ARGS=MMU python3 tools/corridor_route.py tower tmp/tower-b.json
cmp tmp/tower-a.json tmp/tower-b.json
VARIANT=RoboCop3NTSC SETUP=a1200-040 WHD_ARGS=MMU \
  python3 tools/corridor_route.py alley tmp/alley-ntsc.json
```

Run the raster probe on the quiet Tower entry with the verification slave.
Both arms stop before the first raster call when the enemy counter reaches
four. The skip arm omits the two raster calls on that pass. The probe checks
the skip count and the aim color and records the corresponding impact template.

```sh
SETUP=a500+-020 python3 tools/corridor_route.py tower tmp/raster-normal.json --probe normal
SETUP=a500+-020 python3 tools/corridor_route.py tower tmp/raster-skip.json --probe skip
```

### Corridor pacing experiment

Build and run the verification slave to play the paced OCP Tower and
Crazed Punks paths. The two logical visibility maps, HUD comparison and
render entries use about 116 KiB of the optional Fast RAM workspace.

```sh
make run BUILD=verify SETUP=a1200-040 WHD_ARGS='MMU CUSTOM4=3'
```

`CUSTOM4=1` displays every logical image. Value 2 omits every second
physical exchange while retaining the logical raster and collision pass.
Value 3 renders interpolated images, and value 4 captures the same render
entries while displaying the native images for comparison. Value 3
interpolates the camera and matched object positions and runs native
projection, clipping and sorting on the copied entries. The actor
presentation callback draws the shape and muzzle without selecting a
gameplay target. Changes from the native HUD and effects are composited as
discrete pixels. This comparison mask can miss a write that had the same
color as its original background.

The candidate step is ten PAL fields or twelve NTSC fields, about 200 ms.
The stock Tower openings average about 190 ms in both standards. The
candidate keeps the native field-scaled movement in each edition. Input,
interrupts and audio still run on their native clocks. The field handler
latches the logical image four fields after each world step, after the
interrupt's combat query. Presentation starts as soon as the native
raster and overlay are ready. It targets a field at least two fields
ahead and rebuilds the pose for that field, one world step behind.
Multiple draws share the overlay mask. The exact image is restored for
the next update boundary. View changes, large pose jumps and unsupported
render entries use the native image.

| Route through Escape | MMU CPU and Fast RAM | Completed world passes | Exchanges, control → interpolated | Gameplay comparison |
|---|---|---:|---:|---|
| PAL Tower wall, 280 fields | 68040, 32 MB Zorro III | 28 | 28 → 84 | 281 matching samples, six wall corrections |
| NTSC Alley encounter, 620 fields | 68060, 32 MB Zorro III | 52 | 52 → 254 | 621 matching samples, ten wall corrections, energy 198 → 184 |
| NTSC Alley projectile interception, 540 fields | 68060, 32 MB Zorro III | 45 | 45 → 221 | 541 matching samples, projectile removed and 50 points at field 494 |

The logical step and image times matched across each comparison. The runs
met their world and logical image deadlines. The Alley encounter saw a projectile
and recorded damage, and the Tower pair preserved its timed turn and wall
contact. The interception arm also matched the control's gameplay and
logical clocks with 22 of the 45 exchanges suppressed. All three arms
passed through Escape without missing a world or logical image deadline.
The native foreground aim read now waits for the final blit, including
when an intermediate picture cannot be built.

The PAL wall arm averaged 15 exchanges per second and the NTSC Alley arms
averaged about 24.6. The PAL run missed 21 planned presentation fields and
still met every world and logical-image deadline. The NTSC runs met every
planned presentation field. They still build the native raster once per
world step for combat visibility.

```sh
. ../../common/env.sh
SETUP=a1200-040 WHD_ARGS=MMU \
  python3 tools/corridor_route.py tower tmp/wall-control.json --pace captured --wall --gameplay-only
SETUP=a1200-040 WHD_ARGS=MMU \
  python3 tools/corridor_route.py tower tmp/wall-mid.json --pace interpolated --wall \
  --gameplay-only --same-world-as tmp/wall-control.json
VARIANT=RoboCop3NTSC SETUP=a1200-060 FAST_KB=0 EXTRA_ARGS='--zorro_iii_memory=32768' \
  WHD_ARGS=MMU python3 tools/corridor_route.py alley tmp/alley-control.json \
  --pace captured --encounter --gameplay-only
VARIANT=RoboCop3NTSC SETUP=a1200-060 FAST_KB=0 EXTRA_ARGS='--zorro_iii_memory=32768' \
  WHD_ARGS=MMU python3 tools/corridor_route.py alley tmp/alley-mid.json \
  --pace interpolated --encounter --gameplay-only --same-world-as tmp/alley-control.json
```

For the projectile interception, use the same NTSC machine settings with
`--intercept` in place of `--encounter` and new output filenames. Run another
arm with `--pace skipped` against the captured arm. The fixture aims through
the native input hook and checks the native score change and projectile
removal.

The Tower wall fixture sets the cursor at the native field poll to avoid
host mouse deltas spreading over several scanlines. Its buttons still use
the emulated mouse. The Alley route uses ordinary mouse input, holds fire
as it advances toward the Punks and records projectiles and damage.
`--gameplay-only` ends after reaching the native Escape cleanup.
Add `--midpoint-shot` to a separate interpolated run to capture a displayed
field. Profiling that field can change emulation timing.

#### Corridor world images in Fast RAM

`--fast-raster` selects `CUSTOM2=7` in the verification slave. The usual
corridor view can build its world image directly in an inactive Fast RAM
buffer. The CPU draws the window outlines and the masked cannon and impact
sprites using the game's existing clipped coordinates. The foreground aim
and the projectile interrupt record their own pens. Only the Chip RAM
viewports go to display DMA, and holding a picture avoids the Fast-to-Chip
copy.

The 280-field PAL Tower route matched all 28 completed logical images,
the displayed buffers, six wall collisions, and re-entry with the 68040 MMU
and 32 MB of Zorro III Fast RAM. The 540-field NTSC Alley route matched the
native renderer on all 45 logical images and every displayed buffer. Both
arms performed 73 interrupt pen reads, removed the projectile and awarded
50 points. The Fast RAM captured, held and interpolated arms showed 45, 23
and 221 exchanges with matching logical images and re-entry. All these runs
met their world and logical image deadlines. Each world step still builds
a full logical raster for combat.
The 620-field Alley encounter also matched all 52 logical images, the ten
wall collisions, the energy drop from 198 to 184, and re-entry. The Fast RAM
interpolated arm showed 254 exchanges against 52 in the native control,
with no missed deadlines.

The two combat reads use the same four-plane pen reader at
`CORRIDOR.3D +$fffe`. The foreground read at `+$724` uses the current
frame before the new effects and HUD. The projectile interrupt read at
`+$12e48` uses live aim and the last published image, including those
effects. Both sample at `(aim_x + 1, aim_y + 26)`. The foreground uses all
16 pens to select an impact, while the interrupt requires pen 12 and then
tests the projectile bounds at `+$13086`. A query for only the foreground
aim cannot stand in for the published image. A reduced renderer must
preserve which clipped primitive last painted the sample, including
outlines and masked sprites.

#### Overdue corridor updates

The VBL saves 32 fields of aim, fire, heading and forward input. Each world
step reads the record for its scheduled field and moves using elapsed world
fields. The projectile interrupt continues to read live field input and the
last published logical image. If a deadline's input has been overwritten, the
foreground counts the input overrun and restarts its cadence at the current
field. Pause resets the movement origin and the interpolation history.

On the PAL 68040 and NTSC 68060, `--late-step` delayed one Tower update by
three fields while the mouse moved and the forward button was released.
The late step consumed the original aim and forward input and the full
scheduled movement interval. The following step returned to the original
cadence, with no input overruns. Both runs resumed interpolation and passed
Escape and re-entry. This fixture covers an isolated corridor delay.
In the PAL Tower pause replay, the world stayed on update 8 for 23 fields.
After resume it scheduled the next step ten fields later and resumed
interpolation with zero missed world deadlines or input overruns.
The PAL `--input-overrun` fixture delayed one step by 35 fields. The
foreground recorded one overrun and restarted the ten-field cadence
from the current field. It resumed interpolation and passed re-entry.

```sh
python3 tools/corridor_route.py tower tmp/tower-late.json \
  --pace interpolated --fast-raster --late-step
python3 tools/corridor_route.py tower tmp/tower-overrun.json \
  --pace interpolated --fast-raster --input-overrun
```

### Driving, flight and duel pacing experiments

The verification build schedules foreground updates from the field handler.
The opening candidates use 10/12 PAL/NTSC fields in Police Strike, 7/8 in
Gyropack Trials and 11/13 in Android versus Cyborg. Elapsed time and the
speed used to scale movement are sampled at the update boundary. Input,
cannon fire and the duel's round countdown still use the native interrupts.
The paced comparison routes use native keyboard steering and pitch in
place of host mouse deltas, which can span different field polls.
The first update of a paced epoch uses zero elapsed fields. Overdue
updates consume their scheduled intervals from the same deadline sequence.
Normally the field handler seals the input record for the outgoing field
before advancing the clock. The foreground uses the live record on time
and the saved record when late. The 32-field history contains speed,
held keyboard controls, duel aim, and the flight or duel foreground cannon
flag. Flight text and blink state follow the same field. The native
interrupt continues to handle timers, audio and the live controls that
feed it. Raw analog inputs and native foreground reads outside these
hooks still need an audit.

The replay injects a hold of one world period plus three fields with
`--late-updates`. The PAL 68040 driving, flight and duel runs consumed
three, four and two historical records respectively. All returned to
their original cadence and passed Escape and re-entry. The 700-field
NTSC 68060 traffic replay consumed two historical records and showed
267 previews before re-entry. It finished on its original 12-field
cadence. The NTSC 68060 duel consumed two historical records and resumed
interpolating on the 13-field cadence. A 35-field hold uses
`--input-overrun` to test the separate cadence restart after the
historical record expires. NTSC flight rebased once and re-entered
flight. PAL flight rebased once and entered the duel with a fresh
11-field cadence and zero input overruns. Ordinary paired replays
still reject late world updates.

```sh
python3 tools/arcade_route.py drive tmp/drive-late.json --pace decoupled \
  --drive-traffic --fields 700 --late-updates --reenter
python3 tools/arcade_route.py flight tmp/flight-overrun.json --pace shown \
  --input-overrun --reenter
python3 tools/arcade_route.py flight tmp/flight-to-duel.json --pace shown \
  --input-overrun --reenter-mode duel
```

`--pace shown` executes all polygon calls. `--pace skipped` omits the
polygon submissions on alternate foreground passes while leaving the
simulation and scene-preparation calls in place. The PAL 68040 flight
route matched 23 completed updates with 33 of its 69 polygon submissions
omitted. The NTSC 68060 duel matched 12 completed updates with six of its
13 calls omitted. Neither arm missed an update deadline. These were
opening routes through Escape. The duel replay exercised attack input
without registering a hit.

Police Strike diverges when the polygon calls are omitted. Its road test
reads the pen at (160, 110) from the previous viewport. A pen outside the
road set can subtract speed. The held-picture trial retains every logical
raster and latches that pen before the swap or buffer reuse.
`--pace held-control` displays every picture with the same pen latch.
On the 160-field opening routes, holding eight PAL 68040 exchanges and
seven NTSC 68060 exchanges preserved gameplay at each completed update.
The PAL pair also matched after Escape and re-entry.

`--pace road-scanline` uses the native clipped spans in their original
paint order. On held updates, the five dispatches in the renderer
(`+$384a`, `+$3872`, `+$45a8`, `+$45ba`, `+$4712` in `DISK.INFO`)
send only the sampled row to the CPU span painters. The background and
other primitives still use their native paths. The opaque painters need
only the sampled pixel on that row. With this restriction, the 360-field
PAL `road-scanline` and NTSC `decoupled` replays matched the full-raster
controls at each completed update and through Escape and re-entry.

```sh
. ../../common/env.sh
export SETUP=a1200-040 FAST_KB=0 EXTRA_ARGS='--zorro_iii_memory=32768' WHD_ARGS=MMU
python3 tools/arcade_route.py flight tmp/flight-present.json --pace shown
python3 tools/arcade_route.py flight tmp/flight-skip.json --pace skipped \
  --same-world-as tmp/flight-present.json
python3 tools/arcade_route.py drive tmp/drive-present.json --pace held-control
python3 tools/arcade_route.py drive tmp/drive-hold.json --pace held \
  --same-world-as tmp/drive-present.json
python3 tools/arcade_route.py drive tmp/drive-road-control.json --pace held-control --fields 200
python3 tools/arcade_route.py drive tmp/drive-road-row.json --pace road-scanline \
  --fields 200 --same-world-as tmp/drive-road-control.json
```

Use `--road-contact` in both driving arms for the longer cornering
replay. Use `--duel-approach` in both duel arms to cover moving fighters
and an attack input over 320 fields.

The duel's `--duel-crosshair` replay enters the crosshair camera, equips
the weapon, fires, and returns to the external camera. In `--pace
duel-query`, held updates can read the first aim pen from a Fast RAM copy
of the arena. Reuse requires matching camera, clip, projected model record
and clear pattern. If another object precedes the target in draw order,
the code restores the cached arena to the back buffer so the first pen read
includes that object's pixels. Unsupported camera or effect states use the
native background draw. The second query starts with the native pen-15
mark and evaluates the clipped target spans in paint order. It handles
opaque and checkerboard fills and can return to the reduced raster path
for unsupported commands.

The paced world update latches aim before drawing. With live aim, changing
the background cost shifted two PAL pen samples by four pixels. On the
510-field `--duel-sweep` replay, both systems exercised the four aim limits.
The query used the cached arena directly 19 times on the PAL 68040 and 15
times on the NTSC 68060, with MMU and 32 MB of Zorro III Fast RAM. In both
standards the held query set the target coverage flag and the **next**
world update consumed it, scoring 40 points. Completed world updates,
Escape and re-entry matched on both standards. On PAL, the guest was still
polling the Arcade Action menu after the first re-entry keypress. The
replay resends the selection from the live menu poll in that case. The
320-field PAL crosshair replay matched through re-entry and held 12 of
29 exchanges.

```sh
python3 tools/arcade_route.py duel tmp/duel-control.json --pace shown --duel-crosshair --reenter
python3 tools/arcade_route.py duel tmp/duel-aim-query.json --pace duel-query \
  --duel-crosshair --reenter --same-world-as tmp/duel-control.json
```

### Snapshot presentation

`--pace interpolated` keeps a native picture for each logical update and
can draw an intermediate picture from copied polygon inputs. The camera
and the positions of matching objects are blended before native
projection and sorting. Preview drawing retains the native HUD pixels.
The verification build reserves 164 KiB of Fast RAM for snapshots, image
copies and the optional CPU preview canvas.

On the NTSC 68060, Police Strike showed 59 viewport exchanges instead of
30 over the 360-field cornering route. The road pens and sampled gameplay
matched through Escape and re-entry. The preview uses a dedicated Chip
bitmap and the camera arguments passed to the renderer, including cockpit
yaw and roll.

The driving preview copies only the 122 rows inside the cockpit renderer's
clip rectangle. Each plane still starts 8,000 bytes after the preceding
one. Viewport hashes cover those rows. The dashboard has its own Copper
bitplane pointers. The paired preview buffers are reserved below the
fixed music driver in the second Chip pool. A preview reserved above
that boundary overlapped the driver and aborted the stage during music
playback.

The same 360-field NTSC cornering route with `--pace decoupled` changed
the viewport pointer 143 times versus 30 in the control. The 143 captured
bitmaps contained 82 distinct viewport hashes after synchronizing the
background clear. The run omitted 87 of 93 full polygon submissions,
culled 488 span lists and met every world deadline. Road pens and sampled
gameplay matched through re-entry.
The 192-field PAL 68040 pair matched gameplay and road pens with 19
exchanges in each arm. Its decoupled arm used native drawing for all
world updates.

Driving's `--fast-preview` draws into Fast RAM using CPU fills and the
CPU line painter. It then copies the cropped viewport to an off-screen
Chip RAM bitmap for the Copper. The 360-field NTSC 68060 exact-pose
comparison matched all 29 previews and the regular viewport hashes,
and gameplay matched through re-entry. In the PAL 68040 road-contact
comparison it showed 37 exchanges against 36 with the Chip preview
path, with matching gameplay and no late updates. Scoping the
instruction cache to the preview pass and publishing a late preview
immediately each changed the sampled PAL driving pose. Both trials
were reverted. The scoped-cache trial also failed the PAL 68040 flight
preview recovery check.

The 180-field NTSC `--drive-cameras` replay selected the external view at
field 59 and the cockpit at field 107 in both arms. Decoupling showed 44
viewport pointer changes against 15 in the control and omitted 24 of 48
full polygon submissions. The external view used native drawing. The
completed updates and re-entry matched.

Police Strike starts a 24,000-byte clear at `DRIVING.3D +$6312` in NTSC
and overlaps it with scene preparation. On the off-road turn, the
native CPU painter wrote ones to the second and fourth bitplanes at the
road sample while the clear was outstanding. Both words were zero on
return from the batch. The native and replayed batches selected the same
models and produced the same CPU pixel writes and line commands in an
offline replay. The paced control and preview paths now complete the
clear before `+$268`, where the raster batches start. The synchronized
control kept its previous speed and position samples, with five road
samples changed from pen 1 to pen 11. The large exact-pose discrepancies
at the turn disappeared. Twenty of 29 exact previews matched in the
360-field replay and the remaining differences were in the first nine
previews. An additional wait at the end of the line blits left the same
nine exact-preview mismatches. Waiting at each CPU span dispatch and using
immediate blits in separate emulator trials reproduced all nine. In the
first failing frame, the second batch had the same backdrop and sorted
entries before drawing. Offline execution produced matching viewport CPU
writes and matching blitter register writes after normalizing the bitmap
addresses. The live Chip bitmaps differed after that batch.

Disabling the emulator's 68060 data cache made all ten exact previews in
the 132-field opening match the native viewport with normal blitter timing.
With immediate blits, the cached and uncached preview hashes agreed for
all ten. The nine differences were in the native bitmap with the data cache
enabled. A trial cache flush before each native line draw reduced the
differences to three with normal blitter timing. Aligning the native
buffers to 16 bytes left eight differences. The paced experiment now uses
`resload_SetCACR` to disable BaseMem data caching around the native raster
batch and restores the masked cache flags after the final blit. All ten
early exact previews matched with the 68060 data cache enabled elsewhere.
All 29 exact previews also matched over the 360-field NTSC road-contact
replay. The regular viewport hashes, road pens and completed updates
matched through Escape and re-entry, with zero missed world deadlines.
The overlay compositor reuses the destination word it reads to merge each
masked plane. The 29 exact previews matched after this change as well.

```sh
python3 tools/arcade_route.py drive tmp/drive-control.json --pace held-control \
  --road-contact --viewport-hashes --reenter
python3 tools/arcade_route.py drive tmp/drive-exact.json --pace interpolated \
  --road-contact --viewport-hashes --exact-preview --reenter --same-world-as tmp/drive-control.json
python3 tools/arcade_route.py drive tmp/drive-decoupled.json --pace decoupled \
  --road-contact --viewport-hashes --reenter --same-world-as tmp/drive-control.json
```

The PAL 68040 pause replay stops foreground updates during the pause.
The first update after resume integrates zero elapsed fields, and later
updates return to the ten-field cadence. The replay also verifies the
Escape path and a second stage entry.

```sh
python3 tools/arcade_route.py drive tmp/drive-pause.json --pace interpolated \
  --drive-pause --reenter
```

The 660-field `--drive-traffic` route holds the accelerator through the
first traffic encounter. The stock NTSC 68000 replay ran 700 fields,
triggered the collision sound at field 572 and reached Escape. With the
NTSC 68060 MMU setup, ordinary 1.4b left gameplay at sample 356.
The full-raster and decoupled paced
runs both stopped at guest field 613 with the same sampled player and
opponent poses, speed and road pen. The saved 68060 exception frame showed
an access fault at `DRIVING.3D +$b118` in the traffic contact routine.
At the fault, data reads showed the newly written instruction while the
CPU had used its stale operand. Disabling the caches around the routine
left the fault unchanged. The VERIFY fix runs the native setup away from
the instructions it writes, then branches back to the original code so
the CPU fetches the updated operands. The native contact logic still uses
its original writes and restores the instructions before the earlier
cache state is reinstated.

With pacing disabled, the corresponding fault was in the waypoint
routine at `DRIVING.3D +$fefa`. Giving that routine the same instruction
fetch boundary let the unpaced `VERIFY` run complete all 700 fields,
Escape and re-entry.

Both repaired 700-field NTSC 68060 runs hit traffic on world update 52
and matched the road pen, collision event, player and opponent state
through Escape and re-entry. Decoupling showed 284 viewport pointer
changes against 58 in the full-raster control and omitted 171 of 177
full polygon submissions. Neither arm missed a world deadline.

`--drive-collision` puts the car 500 units behind the first opponent at
stage entry. Both NTSC arms collided on update 4 and matched through
Escape. The PAL 68040 initially missed a world deadline during its first
preview attempt. Until a preview succeeds, the PAL decoupled driver now
uses the time spent in the current native pass as a lower bound when
budgeting the preview. Both PAL arms then collided on update 4 and matched
through Escape and re-entry, with 18 exchanges and zero missed world
deadlines. Decoupling deferred all 17 previews on that route.

```sh
python3 tools/arcade_route.py drive tmp/traffic-control.json --pace held-control \
  --drive-traffic --fields 700 --reenter
python3 tools/arcade_route.py drive tmp/traffic-preview.json --pace decoupled \
  --drive-traffic --fields 700 --reenter --same-world-as tmp/traffic-control.json
```

The Android versus Cyborg external view showed 48 exchanges instead of 24
over the 320-field approach route, with matching sampled gameplay and zero
late updates. The scored crosshair route added 20 exchanges to the
control's 24 and matched the 40-point hit, damage, and completed updates
through re-entry. Crosshair previews replay both native polygon batches
in the cropped viewport. The preview draws the target shape while the
authoritative update runs the pen-reading callback.

Gyropack Trials reserves preview viewports from the free end of its
native Chip pool below `DISK.INFO`. The NTSC 68060 cockpit route showed 39
exchanges instead of 20 over 160 fields, with matching sampled gameplay
through Escape and re-entry. The flight exchange waits for pending blits.
The text painter reads the message length and cursor blink state sampled at
the world boundary, so the preceding polygon work cannot shift the message
to another VBL. The native typewriter and blink counters still advance in
VBL. With this sampling, all 20 regular-pose images matched pixel for pixel.

`--pace decoupled` uses a pair of preview viewports. When presentation
keeps up, the foreground records its polygon inputs and advances the
logical buffers. Preview drawing continues while another pose fits
before the next update, allowing the Copper to retire the old bitmap
before reuse. Raster replay preserves the native distinction
between point insertion and model insertion. The NTSC 68060 replay held
the eight-field world cadence and omitted 57 of 63 native polygon
submissions, with 57 exchanges and matching gameplay. The PAL 68040
kept the seven-field cadence and the regular exchanges. A looser
deadline trial with CPU backdrop fills changed which frames fit and
completed 22 exchanges, the same as its blitter trial.
On the 240-field PAL cockpit route, applying the HUD overlay from a
list of changed pixel columns left all 34 exchanges and their pixels
identical. Trying an early logical-only update reduced the count to
three even though gameplay matched. The earlier presentation policy
and overlay loop were retained.

The 180-field `--flight-cameras` replay switched to the external camera
and returned to the cockpit in both NTSC arms. The latest paired run
showed 49 distinct viewport hashes over 49 exchanges versus 22 exchanges
with matching gameplay, including
Escape and re-entry. It omitted 39 of 69 native polygon submissions,
missed 10 preview targets and met all world deadlines. The external
view used the native presentation path.

```sh
python3 tools/arcade_route.py flight tmp/flight-control.json --pace shown \
  --viewport-hashes --reenter
python3 tools/arcade_route.py flight tmp/flight-preview.json --pace interpolated \
  --viewport-hashes --reenter --same-world-as tmp/flight-control.json
python3 tools/arcade_route.py flight tmp/flight-decoupled.json --pace decoupled \
  --viewport-hashes --reenter --same-world-as tmp/flight-control.json
```

Flight decoupling compares gameplay at the completed updates. Its
viewport hashes record the mixed poses at their actual exchanges.
With separate Chip preview buffers, the renderer checks the world deadline
between polygon batches. A cancelled draw restores the native camera,
lists and draw pointer and leaves the last published picture visible.
The NTSC 68060 160-field opening showed 20 native exchanges, 57 with ordinary
decoupling and 55 with the `--flight-late-preview` fixture. The fixture
cancelled one draw and resumed presentation. The longest gap between
ordinary decoupled exchanges was five fields. All three arms matched
completed gameplay and re-entry with zero missed world deadlines. The PAL
68040 opening kept its seven-field world cadence and made no extra pictures.
Its forced fixture cancelled one draw and did not resume interpolation.
On the PAL 68060 with MMU and 32 MB of Zorro III Fast RAM, the forced
fixture cancelled one draw and resumed. Over the 160-field opening it
showed 44 exchanges against 23 in the control. The world updates and
re-entry matched with zero missed world deadlines.

The NTSC 68060 `--flight-target` replay seeds the player's position near
the first aerial target using `CUSTOM3=3`. The native cannon and scoring
path awarded 60 points in both arms. The decoupled arm changed the
viewport 45 times against 17 in the paced control, and the measured world
state matched at completed updates and re-entry.

The 360-field `--flight-target --fields 360` replays kept the formation
active beyond the first hit. Both arms scored 60 points and matched
through re-entry on each standard, with no missed world deadlines. The
NTSC 68060 showed 129 exchanges with decoupling and 45 in the control
over 46 world updates. The PAL 68040 showed 51 exchanges in both arms
over 52 world updates.

The 320-field `--flight-formation` replay sets up a second encounter after
the first native kill. Both standards scored two separate 60-point cannon
kills and left the third aircraft active. Impact sounds started and finished
twice in both arms, with no late sound dispatches or missed world deadlines.
Completed gameplay and re-entry matched. The PAL 68040 showed 45 exchanges
in both arms. On the NTSC 68060, decoupling showed 110 exchanges against 40
and omitted 117 of 123 polygon submissions from the world pass.

`--flight-finish` starts from a fixture with that one aerial target
remaining. The original falling-aircraft routine at `FLYING.3D +$a98c`
in PAL and `+$a980` in NTSC blocked the foreground for two fields between
the impact samples. The paced routine starts the first sample and queues
the second on the native field clock. Simultaneous impacts queue behind
the active sound pair. Both standards completed two sound pairs with
no late sound dispatches during the sampled interval.

Both arms in both standards scored the final 60-point hit and ran the
native 250-field countdown and bonus before re-entry. On the NTSC 68060,
decoupled drawing showed 46 viewport exchanges against 17 in the paced
control over 140 sampled fields and omitted 48 of 54 full polygon
submissions. Both PAL 68040 arms showed 20 exchanges. All four arms met
their world deadlines. The earlier PAL pair had missed one deadline at
the aircraft impacts.

```sh
python3 tools/arcade_route.py flight tmp/flight-finish-control.json --pace shown --flight-finish --reenter
python3 tools/arcade_route.py flight tmp/flight-finish-preview.json --pace decoupled --flight-finish \
  --reenter --same-world-as tmp/flight-finish-control.json
```

The stock 68000 straight-flight replays spent 121 PAL fields and 143
NTSC fields in the crash spin. The spin advances only when the foreground
calls `FLYING.3D +$7972` in PAL or `+$7966` in NTSC. In the accelerated
NTSC replay, the same sequence took 26 fields before pacing the spin.
The VERIFY patch schedules spin steps every nine PAL or eleven NTSC
fields and keeps the original 400-field aftermath timer in the field
handler. The NTSC 68060 paced control and decoupled replays took 144 and
145 sampled fields for the spin. Both produced the same sequence of
poses, entered the aftermath on guest field 618, left it on field 1018,
and matched through re-entry. The PAL 68040 paced control and decoupled
replays took 120 and 119 fields for the spin, matched through re-entry,
and each changed the viewport 136 times. `--flight-crash` plays the
straight route and checks the native transition out of the aftermath.

```sh
python3 tools/arcade_route.py flight tmp/crash-control.json --pace shown --flight-crash --reenter
python3 tools/arcade_route.py flight tmp/crash-preview.json --pace decoupled --flight-crash \
  --reenter --same-world-as tmp/crash-control.json
```
