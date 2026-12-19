# Timing investigation

Epic's world and cinematic motion advance with completed rendering passes. Its mission
clock advances in the field interrupt. Faster drawing therefore changes motion relative
to mission deadlines. This is present in the original game code, rather than introduced
by an MMU fault. JOTD's 2.0 enables caches and Fast RAM and exposes it much more clearly.
The reference observations below use that original build, on Graham's original and
Wepl's resourcing. See [development.md](development.md) and the release ReadMe for
source provenance.

The code establishes the coupling, but does **not** establish one intended world frequency.
In particular, neither 25 nor 50 displayed frames per second is evidence for the intended
simulation rate. The stock-machine observations below are references for calibration,
not proof that the designers intended every expensive scene to run that slowly.

## Measured references

These use the pinned SPS 1819 disk v2, the unchanged slave, native FS-UAE, PAL,
`WARP=1 DETERMINISTIC=1 JOY0=none WINDOW=none`, and separate test instances.
The accelerated setup is `a1200-030 WHD_ARGS=DCACHE`; the reference is `a500-1.5m`.
Durations are quantized by the native field counter (not sub-field beam measurements).
Rates and seconds below use the conventional 50 fields/s; the emulator reports
49.920410 fields/s, a 0.16% difference. No host wall-clock timing is used.

| Scene / observation | A500 reference | 68030 with MMU and DCACHE |
|---|---|---|
| First combined cinematic, `A_1.ANI` + `PAULX1.IGD`, first 100 fields | 10 ship updates; intervals exactly 10 fields (5 updates/s) | 47 ship updates (23.5 updates/s) |
| `A_2.LBM`, 100-field window within the shot | 9 ship updates; complete intervals 10–12 fields, median 11 | |
| `A_3.LBM`, first 80 fields | 8 ship updates; complete intervals exactly 10 fields | |
| `A_4.LBM`, first 80 fields | 11 ship updates; complete intervals 5–9 fields, median 8 | |
| `A_5.ANI`, first 80 fields | 12 ship updates; complete intervals 7–8 fields, median 7 | |
| `A_6.LBM`, first 80 fields | 8 ship updates; complete intervals rise from 7 to 14 fields, median 11 | |
| Launch composite, `PLAU_IN.ANI` + `PAULX4.IGD`, first 100 fields | 24 ship updates; complete intervals vary from 3 to 7 fields within this one shot | Not separately counted |
| `RED_ALRT.ANI`, complete scripted moving portion | 46 updates in 137 fields (2.74 s, 16.8 updates/s) | 46 updates in 46 fields (0.92 s, 50 updates/s) |
| `PREP_LAU.ANI`, complete one-shot loop, before its final hold | 16 passes in 32 fields (0.64 s, 25 updates/s) | 16 passes in 16 fields (0.32 s, 50 updates/s) |
| Mission 1, no input, straight flight at speed 32; three consecutive 250-field windows | 25, 28, 26 movement updates (5.0, 5.6, 5.2/s) | 163, 238, 247 movement updates (32.6, 47.6, 49.4/s) |

The flight windows are different world ages and workloads, not a matched-scene renderer
performance comparison. Their purpose is to demonstrate the amount of world movement per
equal amount of mission time, including variation within one run. Every window advanced
the mission clock by exactly 250. In the A500 instruction capture, flight-loop and player
entries coincide: 10 entries in 100 fields, with complete intervals of 10 or 11 fields.

At zero angles, speed 32 produces **15 Z units per player call**, from the native signed
multiply and high-word truncation, not 32 units. The measured Z displacements were
375/420/390 on A500 and 2445/3570/3705 on 030. Angles stayed zero and speed/target speed
stayed 32. This observer counts player calls, not arbitrary rendered pictures.

`PREP_LAU` has a separate `WAIT 100` in the disk script: after the moving portion the
last image is held by the native field-wait helper, which counts inclusively (101 waits).
The table excludes that hold, loading and fades. Do not mistake the combined screen
duration for the animation rate. The subsequent `PLAU_IN.ANI` + `PAULX4.IGD` and
`PREL_OUT.ANI` + `PAULX5.IGD` use the combined animation path instead.

A functional SPS 1820 / `Epic1MB` run also reached mission 1 with `a1200-040 DCACHE`,
MMU enabled and code/globals in Zorro III memory above 1 GB. Two 100-field straight-flight
windows each advanced the mission clock by 100 and Z by 750 (50 player updates, 25/s).
That verifies the high-memory observer and this route; it is neither real-040 performance
proof nor a full high-memory/MMU audit, and is not directly comparable to disk v2.

Native FS-UAE executable SHA-256 for these observations:
`c3aa38e0ef34a7f4ab4b83350726a6973d17b9b5e9c3ba2ddd0ff93ff4f16ec6`.
Local captures, dumps, screenshots and raw logs are under ignored `tmp/analysis/`,
`tmp/shots/` and `tmp/timing500-*.bin`. They are not release inputs.

## Code map

All addresses here are offsets into disk v2's loaded `CODE`, or the HD release's `EPIC`
code hunk. The disk loader's low-memory locations are identified explicitly.

| Purpose | Disk v2 CODE | HD EPIC |
|---|---:|---:|
| Field-clock increment | `$5f08` | `$6e82` |
| Field clock storage | `$22a5c` / A4 + `$2ef0` | `$23bb2` / A4 + `$2ef0` |
| A4 global-data base | `$1fb6c` | `$20cc2` |
| Flight-loop head | `$192b8` | `$1a40e` |
| Flight rendering routine | `$17b2c` | `$18c82` |
| Player movement routine | `$1a3fc` | `$1b552` |
| Constant-return timing-shaped helper | `$26278` | `$27b80` |
| Scripted polygon translation / rotation step | `$5640` | `$6520` |
| Bitmap delta step | `$8230` | `$9178` |

The mission disk's secondary program uses A4 at `$1dc18`, clock at `$20d04`
(A4 + `$30ec`), flight loop at `$17336`, renderer at `$15b00`, player movement
at `$1847c` and movie loops at `$7ff6`, `$83ee` and `$84e0`. Its movie clock
increments at `$5f18` and its filename is at `$8950`. Disk v1 remains unmapped.

### Flight

The loop at `$192b8` calls controls (`$164ea`), mission-specific dispatch (`$1d8ca`),
player movement and its associated work (`$16bc4`), world/object work (`$17300`), drawing
(`$17b2c`) and deadlines (`$18de4`), once each before repeating.
The mission clock is incremented independently at `$5f08`; mission 1's deadline is 12000
fields, initialized through A4 + `$2f58` / `$2fa0`, rather than 12000 rendering passes.

Player movement calls `$1a3fc` at `$16c84` with speed in D2 and position at A4 + `$511e`.
It does not multiply by elapsed fields. Acceleration/deceleration on this path also counts
passes. The corresponding rotation/control paths need their own audit before replacement.

At `$17d00` the renderer reads elapsed fields and compares against 2. The short-frame path
swaps and waits for a clock change; the long-frame path swaps immediately. This does not
supply a fixed-duration simulation step and does not enforce a two-field minimum for
all passes. It permits the measured near-50-update/s behavior.

There is a misleading partial mechanism: `$17d3a` calls `$26278`, saves the result at
A4 + `$5138` (CODE `$24ca4`), and smooths a copy at A4 + `$0a18`. The helper is literally
`move.l #1200,d0; rts`. It does not measure rendering time. Two object-motion helpers at
`$1a26c` and `$1a484` use this value, with a **minimum of 1024**. The player routine does
not use it. Merely lowering 1200 cannot implement a smaller timestep, and replacing this
one helper with a clock reader cannot repair all the other frame-counted work.
Its smoothed result also controls draw distance through A4 + `$2f18`, so it is not a safe
single-variable speed control.

The renderer resets target-selection state and builds per-frame lists. It also increments
explosion ages in `$120d6` and advances that queue's first-live pointer at `$1212c`.
Instrument state advances before radar drawing. A separate frame must preserve these
tick-owned values and the camera inputs later read by gameplay.

### Cinematics and bitmap animations

The script's `16` and `32` select color count, **not FPS**. `IGEN` attaches a polygon
motion script to the background. The polygon step at `$5640` subtracts one from translation
and rotation countdowns, adds their fixed deltas, and moves to the next 28-byte segment
when both countdowns expire. There is no seconds/Hz value in that step. Faster calls cause
faster ship travel and rotation, exactly as reported.

Disk v2 has separate combined and standalone polygon loops (`$83dc` and `$84ce`), with
different field-wait placement. Patching only flight leaves these broken. The first
combined scene uses two field waits per pass; light accelerated scenes approach 25
updates/s, while the A500 takes ten fields per pass in the measured first window.

For a bitmap without an IGEN companion, the common loop is `$7ff2`:

- It calls `$8230` to decode one delta, copies the current bitmap, swaps, then waits
  for a field at `$8014` through `$6118`.
- The script's numeric argument is a pass countdown, not seconds. `RED_ALRT.ANI 45`
  makes 46 passes, through the decrement/`bpl` at `$8038`–`$803a`.
- `ONESHOT` derives the count from the animation's remaining deltas. The last delta is
  protected by the one-shot limit, so repeated display passes are not necessarily new
  source images. `PREP_LAU` enters this loop with D0 = 15.
- The natural moving-loop end is `$803c`. The separate final hold follows it; key aborts
  take `$8044` instead. Measurements must distinguish those exits.

The HD version has materially different beam waits. Its bitmap path at `$8edc` calls the
raster-level wait `$707c` around the swap; that helper polls VHPOSR until it exceeds `$fe00`.
It does not itself require a new field edge. The edge-driven helper is `$7088`. Thus neither
patch locations nor all timing behavior can be transferred from disk v2 by one offset.

## What can be called intended speed

The code gives exact **update counts**, mission-clock units and synchronization points.
It does not give a trustworthy universal frequency for the CPU-bound world or movie
scripts. The timing-shaped helper's fixed 1200 cannot be converted into seconds without
an additional, independently established unit. An A500's changing workload is not that unit.

The present evidence supports this approach:

1. Preserve the existing field-driven mission deadlines, UI holds and sound service.
2. Calibrate separate movie paths. The measured references are roughly 5 updates/s for
   the first combined cinematic, 16.7 for ALERT, and 25 for PREP_LAU. The launch composite already varies between 3 and 7 fields per update on A500. Other
   shots can have different A500 costs; measure them before selecting a shared movie rate.
3. Give flight a stable world clock, with movement, controls, AI, projectiles, collision,
   resources and frame-counted animation audited together. A first fixed-rate experiment
   around 8–10 world updates/s is a **candidate for calibration**, not a recovered author
   constant. Compare lighter A500 flight, mission outcomes and applied-input durations
   before selecting it. The heavy reference here sustains only about 5 updates/s.
4. Preserve fast drawing separately if smooth 50 FPS is wanted. A global frame cap would
   throw that away, and scaling movement alone would leave ship scripts and other logic
   wrong. Interpolation requires identifying render inputs and preserving renderer side
   effects.

## Flight timing and presentation

On 68020 and later, the guarded hooks in `src/timing.i` advance flight at a default
period of six PAL fields and carry the remainder for the corresponding NTSC period.
The deadline uses Epic's own field counter, which still runs for input, music and
mission timers. The original pass evaluates the mission exit before the wait. The
independent renderer keeps late deadlines pending. The paced native renderer rebases
after a full-period overrun or a counter reset.

Movie hooks pace ALERT at three PAL fields, PREP_LAU at two and the
`PLAU_IN.ANI` launch tunnel at four. Shots `A_1` through `A_5` use the median
sampled intervals of 10, 11, 10, 8 and 7 PAL fields. Other polygon paths use a
three-field trial minimum. Scene entry resets the clock, including replay of
the same clip. The game's hold and abort branches still run.
On the cached 030 with disk v2, ALERT took 136 fields and PREP_LAU took 31,
measured between the same moving-loop boundaries as the native references (137 and
32 fields on A500). The final PREP_LAU cel shows the pilot's raised thumb. Its
separate final hold is outside both measurements.

A boundary-aligned capture confirmed 46 ALERT passes and 16 PREP_LAU passes on
both machines. In disk v2, the cue countdown at `$834e` dispatched `9, 9, 9`
for ALERT and `12` for PREP_LAU, in that order on both. The corresponding
sample playback wrote Paula period 452 at `$255da` each time. ALERT dispatched
at relative fields 4, 52 and 99 on the A500 and 1, 49 and 97 on the 030.
PREP_LAU dispatched at field 8 and 7, respectively. Its final cel held for
101 fields in both captures.

`A_6.LBM` uses 220 authored updates. The decrunched `PAULX8.IGD` has nine actors.
The native loader at `$5506` reads the 34-byte header and ten tagged slots. Each
actor has a 24-byte initial pose and 28-byte motion segments. The step at `$5640`
advances translation and rotation together, and `$56aa` removes finished actors.
Run `python3 tools/timing.py igd <decrunched-IGD>` to count their updates.

The disk v2 A500 reached the natural exit at `$852e` after 1,635 fields in one
capture and 1,671 fields in a second capture instrumented at the retirement
boundaries. The second capture supplied the relative boundary fields below.

| Authored update | Actors remaining | PAL fields since first update |
|---:|---:|---:|
| 1 | 9 | 0 |
| 74 | 8 | 840 |
| 75 | 7 | 851 |
| 80 | 6 | 899 |
| 120 | 5 | 1,220 |
| 140 | 4 | 1,322 |
| 200 | 1 | 1,623 |
| 220 | 0 | 1,670 |

The paced shot starts immediately. It uses the seven intervals from the short
instruction capture (7, 9, 10, 11, 13, 14 and 14 fields), then distributes each
remaining phase's measured span over its authored intervals. This approximates
the native cost between sampled boundaries. A constant 11-field cadence would
space the 219 intervals over 2,409 fields. The movie clock carries the NTSC
conversion remainder across phase changes and gives the interpolator the
upcoming interval. The assembled scheduler reproduced every interval and
restarted the sequence on scene re-entry on PAL and NTSC.
The normal cached 030/MMU disk v2 run reached the natural exit in 1,671 PAL
fields with all nine actors retired, matching the instrumented A500 span.
The independent opening path counted 673 swaps during the shot. Its counter
does not include the native fallback swaps on cast changes.

The cached 030/MMU disk v2 and mission disk, and the HD 040/MMU/Zorro III,
advanced 300 Z units per 120-field straight-flight window at speed 32 and zero angles,
equivalent to 20 player updates per window. The mission disk reached flight after
the startup relocation cache flush, and F10 returned to the emulator's Kickstart
code. The mission flight observations preceded the mission-disk movie hooks.
The HD pause test held the mission clock at field 360 and resumed from there.
The post-relocation signatures also installed on an HD 060/MMU with 32 MB Zorro III
Fast RAM and the game code above 1 GB. In the disk v2 opening on a 030 with the
NTSC monitor active, the eight ship translation countdowns advanced eleven times
over the first 120 fields, including the immediate opening pass. The six actors
that stayed in the same script segment advanced ten times in the following 120 fields.
The release build reached the native disk v2 opening on the 512 KB Chip /
1.5 MB slow A500 and the HD credits on the 1 MB Chip / 1 MB Fast A500+.
The flight deadline and actor-step instructions were unchanged in both runs.

The independent path skips the 3D viewport on eligible flight ticks on disk v2,
HD and the mission disk. It interpolates the committed camera orientation and origin
for cockpit and external views, including the target camera. The external drawing path
also interpolates the player craft. An eligible new view, camera cut or target change
seeds both camera samples with the new pose. Native rebuilds and unverified callbacks
take the native pass. The renderer retains native projection, clipping, sorting and
planar drawing. The tick formats score and timer text and computes radar contacts and
range. The next frame paints the pending glyphs and radar pixels on the persistent
instrument textures. The status panel keeps its eight-tick refresh countdown and
paints when a frame needs it. The gear state machine commits its deadline, position,
blink state and stroke cursor using the scheduled flight field. The next frame paints
ordered gear strokes and the latest text. If the stroke queue fills before a frame,
it drains on the current gear texture before accepting more strokes. The queue is a
1,280-byte CPU-only buffer in the slave's workspace.

The disk v2 cockpit update at `$142a2` still calls the copper gauge writer at `$13f6e`
and the message state machine at `$136e8` on the tick. The message routine advances
the mode and cursor at A4 + `$514a` and `$514c`, saves and restores instrument pixels,
and uses the cockpit callback at A4 + `$0e48` for a transition. The existing view
rebuild at `$17b3c` also owns the texture and callback changes. These native operations
run once on the tick. The independent draw consumes the resulting textures and
committed view without repeating those routines.

The panel pass at disk v2 `$179dc` clears and rebuilds the dirty rectangle list
on every picture. The front and two side cockpit callbacks name fixed regions
below the viewport. At `$17a60`, independent drawing can skip their rectangle
blits when the current back bitmap has already received the current tick's
texture. Both bitmap stamps reset at flight start and on the next world pass.
The native full panel refresh still runs on cockpit changes. The overlay draws
on every picture, with the preceding blitter work fenced even on a cache hit.

The dispatch supports the `$177c2` terrain and `$17854` space backdrops. The measured
mission-1 route used `$177c2`.

The native candidate scan runs on the tick at the committed pose. Independent frames
reuse that selection. The native explosion walker ages and retires entries on the tick.
Each frame projects effect copies at the selected snapshot's native drawing ages,
including the final frame of a retired entry. The projection hook restores the native
records' transformed coordinates after each independent frame because target tracking
reads them on the next tick. It saves up to 512 projections and records overflow in the
verification build. After the final blit, the swap can start at lines 8–303 on PAL and
8–253 on NTSC. This leaves eight complete lines for the copper request before the field
ends. The handoff masks interrupts from the final beam check through the publication
field stamp, then restores them and returns to the scheduler.
Camera setup and instrument texture painting can begin while the old front buffer is
still visible. The next backdrop waits for VBlank before clearing that buffer. The
scheduler can start the next tick in the field preceding its deadline when the pending
swap already owns the deadline scanout. It waits before the native instrument pass,
which writes both copper lists and can start blits, and before dispatching a pause
or queuing a VBlank flash. Any subsequent viewport rebuild or fallback draw runs
after that fence. This permits at most one swap per field.
The scheduler uses `(target field − scheduled tick field) / period` as the blend fraction.
The target is the next live field, or the one after it if a swap has already queued the
next scanout.
The deadline field gets alpha 1 from the finished pose pair. Once that picture has
been queued, or the deadline field starts, the next tick takes precedence. Its
first possible picture is for the following field. The scheduled deadline advances
by the full period and the native VBlank mission clock remains live. A draw that
outlasts its intended field keeps the blend sampled when it started.
In `VERIFY`, `CUSTOM3=2` suppresses independent pictures and `CUSTOM3=3` permits at most one
per detached tick for matched-state checks.

With independent drawing enabled, keyboard releases enter a bounded FIFO at the native
keyboard interrupt, with the live mission field attached. A tick consumes up to
one eligible release, the number its native dispatch handles. The native latch
and held-key state keep serving modal input. Pause clears the buffered commands
and resets the schedule on resume. In normal flight, late ticks keep their
deadlines and skip independent drawing while behind. Verification counters
record late ticks, rebases and dropped releases. The VBlank hook records the
last 32 fields of native pointer axes and button levels. The flight poll uses the
axes at the scheduled field, or the preceding field when the tick starts in the
swap gap. It retains button presses since the previous sample. The same cutoff
applies to queued key releases. A release arriving on the deadline of an early
tick is eligible at the next tick. Epic's VBlank routine still integrates the relative
mouse movement and handles the hardware counter wrap. The flight poll uses the
live values when the selected field is outside the saved history. Keyboard
modifiers and held keys still use the native table.

In a mission-disk 030 flight test, two view releases received within a single
period changed the view on successive ticks. Pause held the mission clock in
its native loop. A view key released during pause left the resumed view
unchanged and the rebase counter advanced once. The same checks passed on the
disk v2 030. The HD Zorro III 060 also applied both queued releases and recorded
one rebase on resuming. F10 on disk v2, HD and the mission disk returned through WHDLoad.
A mission-disk run with the pointer hooks passed a one-field secondary-button
tap to one world tick. After a mouse reversal the sampled axes matched the
native accumulated position. A throttle, turn and fire route on the mission disk
matched player pose, sampled controls, score, timer, view and active projectile counts
at all six checkpoints through 324 fields, with 0, 50 and 200 independent swaps.

In the 030/MMU mission-disk cockpit route, the native VBlank mouse axis changed at
field 559. S2 first changed committed yaw at field 564 and the viewport at 566.
S3 first changed yaw at 563 and the viewport at 565. The sampled input-to-picture
delay fell from seven PAL fields to six (about 140 ms to 120 ms) on this route.

For ordinary polygon models in the moving-object grid, the unlink hook records the pose
before the native movement paths at `$16aaa`, `$16ac4`, `$16ae6` and `$1b5b4` on disk v2.
This uses the actor's active lifetime. A non-movement unlink invalidates the sample.
The grid projector feeds native sorting a private record with the mixed pose, and the
grid traversal continues through the native record. Four ten-entry projectile lists
sample their poses before controls and motion. Insertion captures the muzzle pose
for new and reused slots. The native projector culls and draws from the same mixed
record. Removal keeps a private previous pose until the impact boundary, where the
effect snapshot also advances. The retirement path retains the native total projectile
candidate limit of 40.

On both the cached 030 and the HD 040/MMU/Zorro III run, each of three consecutive
120-field straight-flight windows logged 20 player updates, 20 ticks that skipped
the viewport, and 80 scheduled swaps. The disk v2 run with pacing alone also moved
exactly 300 Z units per window. A disk v2 capture of A4-relative data before and after
one independent frame showed only changes to the interrupt field clock and the
display timestamp. That comparison covers the sampled globals. The swap counter
measures publication and field retirement. A separate disk v2 capture after a mouse turn
recorded 20 picture changes across 30 consecutive fields and 20 scheduled swaps in
the same window. The captured rate describes this route and scene.
With target and effect ownership separated, two further 120-field samples on the
cached 030, the mission disk and the HD 040 each logged 20 player updates, 20 ticks
that skipped the viewport, and 80 swaps. The HD moving-actor build also recorded
80 mixed object projections in a 120-field front cockpit window. After selecting
the left cockpit view it continued publishing and projecting mixed actors.
The HD 060 with MMU, DCACHE and 32 MB of Zorro III Fast RAM recorded 20 detached
ticks and 100 scheduled swaps in 120 fields on the same flight route. The
autoconfig map placed the program and the viewport hooks in that Fast RAM.
The normal disk v2 build with `WHD_ARGS=DCACHE` on the 030/MMU reproduced 20
world updates and 80 swaps over 120 fields at speed 32, with no omitted viewports.

The same mission-disk 030/MMU control route ran with five, six and ten fields per
tick. Each run started at the flight-loop entry and ended 360 PAL fields later.

| PAL fields per tick | First 60 fields, no input | Detached ticks | Independent swaps |
|---:|---:|---:|---:|
| 5 | 180 Z units | 69 | 204 |
| 6 | 150 Z units | 57 | 224 |
| 10 | 90 Z units | 33 | 256 |

The six-field run reached the same six sampled states after separating radar pixel
edits and adding projectile retirement. The final screenshots matched pixel for pixel.
A subsequent 30-field capture with the camera turned showed 16 displayed picture
changes, 20 independent swaps and five detached ticks. Six fields is the default.
It falls between the two trial runs in both travel and swaps, while keeping the world
moving faster than the heavy A500 reference.

The HD AURIGA route on the PAL 060/MMU with Zorro III Fast RAM also compared
the five-, six- and ten-field cadences through its deadline. Each run applied
the same throttle, turn and fire inputs at the same fields. All three entered
`AMR_9.LBM` with zero score and damage after the 7,100-field deadline. The last
live mission clocks were 7,105, 7,104 and 7,110. They recorded 5,672, 5,905 and
6,372 independent swaps, with zero late ticks or omissions in all three runs.
The player covered different distances at the three cadences.

On the NTSC 030/MMU mission disk, a steady 360-field window at speed 32 advanced
750 Z units in 50 world ticks. This matches 300 PAL fields at the six-field cadence.
The NTSC window logged 260 independent swaps and zero omissions.
Disk v2 and HD on the NTSC 060/MMU with 32 MB Zorro III Fast RAM advanced the same
distance in 50 ticks and published 284 and 287 independent swaps, respectively,
with zero omissions. On the PAL A500+ with 1 MB Chip and 1 MB Fast, the release
build reached native HD flight and advanced 660 Z units over 360 fields at speed
32. The mission disk on the PAL A500 with 512 KB Chip and 1.5 MB slow RAM advanced
810 Z units in a native 360-field window at speed 32. Both minimum-memory runs
retained the original flight deadline branch.

The HD AURIGA route exercised the `$17854` space backdrop and the external camera
following a live target, with 32 MB of Zorro III Fast RAM and an enabled 060 MMU.
The program, slave and four relocated radar buffers were above 1 GB. An uninterrupted
120-field cockpit window logged 20 detached ticks and 100 independent swaps. A
120-field window tracking the target logged 20 detached ticks and 40 independent
swaps. Both recorded zero omissions and zero projection-save overflows. The first
mission and AURIGA samples reached the same fake allocation cursors. After the
deadline at field 7100, the native mission-done word was set and the game entered
the end sequence. The configured quit key returned control through WHDLoad.

On the same high-memory setup, a later HD CORVUS route with throttle, camera changes,
an approach and sustained fire matched at 14 scheduled tick checkpoints with 0 and
2,223 independent swaps. The compared fields were craft pose and controls, deadline,
score, damage, view, target identity and the positions of the live entries before the
native projectile list terminators. The samples refer to the scheduled tick. The
live field clock at the breakpoint differed by up to four fields. Neither run recorded
a late tick or an omitted viewport. A separate 30-field capture near the target showed
16 displayed picture changes. The normal build enabled independent drawing with
`DCACHE` and its default presentation settings.

The same HD 060 setup reached CEPHEUS with seven live contacts. Target cycling
selected seven distinct objects. Approaching one contact exercised the native
collision response, with player speed falling from 800 to 19. In a follow-up
forward cockpit run, the test replenished weapons through the native keypad
command, selected Laser 1 and fired. The impact entered the detached effect
snapshot by mission field 7966. The next scanout showed the explosion beside a
terrain structure. Score and player damage were both zero at the sample.

A matched HD CEPHEUS run on the 060 compared ten completed ticks with zero and
525 independent swaps. It included both native object grids with 576 static
and 23 moving objects, active projectile identities and poses, the effect ring,
controls, targeting, score, damage and the abort state. A verification probe
read gear position, cursor and deadlines into CPU registers at the end of each
sampled tick to capture values from the 060's copyback cache. Both runs cycled
targets, changed view and gear, and fired before aborting at scheduled field 702
into `STAT_CLS.LBM`. The settled results screen matched pixel for pixel. Neither
run recorded a late tick or omitted viewport.

The same option enables actor interpolation for `A_1`–`A_6` and `PLAU_IN.ANI`
where those clips use the guarded player. The native script decodes each cel, services
sound cues, advances actors and retires them at its scripted cadence. Independent
pictures use the last decoded cel or the static backdrop and a temporary copy of
each actor record. The native actor list is restored before rasterization. A change
in the cast takes the original swap path for that tick. On the cached 030 with disk v2
and the HD 040/MMU/Zorro III run, the opening boundary window included its immediate
first step and 12 further steps in 120 fields. The following 120 fields advanced each
unchanged translation segment by 12 steps. Both windows logged 48 scheduled swaps on
each setup. A separate 30-field disk v2 capture logged 12 picture changes.
The HD run reached `A_2.LBM` through the native scene exit. Escape on disk v2 exited
with all eight actors still live and stopped the opening swaps. On both releases,
three consecutive `A_1.ANI` step entries and the scene exit had identical stack depth.

The pose records and copies live in the slave's CPU-side memory. The four contact
radar coordinate and saved-pixel buffers likewise use the slave's workspace. They
contain 2,588 bytes and are only accessed by CPU code. Display bitmaps remain in Chip
RAM. The HD program's startup `AllocMem` calls at `$2a412`, `$2a446` and `$2a496`
allocate two Chip buffers and then the native Chip heap. The current layout
puts the CPU star table and inactive copy of the title module in expansion RAM
and reserves 16 KB at the end of the fake Chip pool. See
[HD title music](internals.md#hd-title-music) for the module's allocation lifetime.
Render records live in the slave's own workspace. The opening
mix divides the signed delta into quotient and remainder before multiplying, so it uses
only operand forms that the 68060 implements. See the
[remaining work](open-work.md).

The 030/MMU/DCACHE mission-disk external view compared 12 paired full-screen clears
in alternating order on the same Chip back buffer. Each arm started with 32,000
nonzero bytes and cleared every byte. The native CPU/blitter clear used 336,252
encoded beam units including blitter completion, and the CPU loop used 218,073,
about 35% less clear time in this test. `clear.i` uses the CPU loop for the full-screen
terrain call on a 68030 in disk v2 and the mission disk. The test prices the clear
itself. A normal mission-disk launch entered the CPU clear during an independent
external-view frame and continued drawing afterward.

A second paired 030 mission-disk run toggled only the installed clear hook.
Three consecutive 120-field windows in the external view published 83, 97 and
100 swaps with the CPU clear, and 80 in each window with the hybrid clear.
Both executed 20 detached world ticks per window with zero omissions. Sampled
pose, controls, score, timer and schedule matched at all three checkpoints.
The same 20 displayed pixels differed across eight subsequent scanout fields at five
doubled background points. Raw 030 bitplane captures at matched world and camera poses
isolated the difference to plane two. The hybrid clear starts the plane-two blit before
clearing plane three with the CPU. Native point plotting could write plane two before
that blit reached the same pixels. Independent terrain frames now wait for the blitter
at the point plotting call, after native projection. The wait also covers the partial
viewport clear and is installed on disk v2, HD and the mission disk.

The synchronized CPU and hybrid 030 mission-disk runs published at most one
independent frame per tick for the comparison. All six sampled world states
matched. At fields 180, 840, 1,260 and 1,680, where the camera samples were
identical, all 32,000 bytes of the displayed bitplanes and the full scanouts
matched. Those samples included both a near polygon clipped at the viewport edge and
the sparse chase view. Field 420 had different camera samples and identical
pixels. Field 300 had different camera samples and different geometry at the
left edge, where the silhouette crossed the viewport boundary.

## Validation coverage

| Input | PAL validation | NTSC validation |
|---|---|---|
| Disk v2 (SPS 1819) | Flight on 030/MMU and native flight on the 512 KB Chip A500 | Opening cadence on 030/MMU and flight on 060/MMU with Zorro III |
| HD (SPS 1820) | Native flight on the 512 KB Chip A500 and 1 MB Chip A500+, flight on 040/060 MMU with Zorro III, missions 1, 2, 3 and 10, and AURIGA deadline and quit | Flight on 060/MMU with Zorro III at the same world rate as PAL |
| Mission disk | Native flight on the 512 KB Chip A500 and flight, external rendering A/B and quit on 030/MMU | Flight on 030/MMU at the same world rate as PAL |
| Disk v1 | Unavailable | Unavailable |

See [release checks](development.md#release-checks) for play-tests using the packaged
slaves.

## Reproducing the observers

Run inside `games/Epic`, source `../../common/env.sh`, and always use your own `INSTANCE`.
Use the common server to boot and drive native input; the tool never uses the user's
`default` instance and never writes game memory.

```sh
make serve INSTANCE=timing SETUP=a1200-030 WHD_ARGS=DCACHE WARP=1 WINDOW=none &
# Drive login/briefing through make server. Read the loaded CODE base from the
# disk loader's memory list at $9c78; do not assume a previous run's address.
INSTANCE=timing python3 tools/timing.py flight --version v2 --base <CODE_BASE> \
    --fields 250 --windows 3 --out tmp/analysis/flight.json
make server INSTANCE=timing CMD=quit
```

`flight` validates the player-routine signature, samples native clock, position, angles,
speed, target speed and view, and requires the clock to advance by precisely the requested
field count. The update-count conversion is valid only for the documented no-input,
zero-angle, speed-32 route. Endpoints alone do not rule out transient input/collisions.
It leaves the CPU stopped. `--version hd` uses the EPIC hunk base and HD offsets.
`--version mission` uses the mission disk's secondary program and its flight globals.
`--presentation-stats` takes the loaded address of `_epic_cockpit_frames`. Use the
installed hook address and the listing from the loaded build
to derive the slave's loaded addresses.

During `A_1.ANI`, run `tools/timing.py opening` with the same base and version options.
It reads each actor's pose and motion segment, and reports countdown changes for actors
that remain in the same segment. `--swap-count` takes the loaded address of
`_epic_opening_swaps`; the total includes the native picture each time the independent
presentation path handles its swap.

For A500 instruction captures, take a bounded `profile` with the common server and run:

```sh
python3 tools/timing.py trace --version v2 --base <CODE_BASE> tmp/capture.bin \
    --out tmp/analysis/calls.json
```

This counts routine entries by field and reports complete inter-entry intervals, keeping
partial first/last calls visible. It rejects empty instruction captures: the 030 MMU
profiler produces no instructions, so a field capture there cannot establish call counts.
Use native state observations there instead. Breakpoints belong only at capture boundaries;
remove the entry breakpoint before timing the body, and refresh gdb's register cache after
`monitor fields` when inspecting registers.

For the bitmap-duration experiment, break at CODE `$7ff2` when the filename at `$89c0`
identifies the clip, read the field clock, delete that breakpoint, and continue to `$803c`.
Verify the natural exit and unchanged filename, then subtract the field clocks. Use no
skip input during the interval. This includes actual decode/copy/swap and wait costs,
without a per-frame breakpoint. The complete clips measured here were ALERT and PREP_LAU;
the first cinematic and launch windows were checked through native motion countdowns as well as
an independent A500 instruction trace.
