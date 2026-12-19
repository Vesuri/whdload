# Arcade frame-rate plan

The goal: on a CPU that can draw them, pictures reach the display rate, 50 a
second on PAL and 60 on NTSC. The world steps finer than the original 4.5–7.5 Hz
passes so the controls answer within a few fields, without changing the game's
speed or outcomes. Each picture is drawn for the field that shows it,
interpolated between the last two completed world steps. Frames are drawn as
fast as they go, in one mode. The 68000 keeps the native loop.
Mr.Larmer/Wanted Team's 1.3 on the stock A500 is the reference for game speed.
[Measurements and offsets](arcade-performance.md)

Work through the steps in order. The corridor (OCP Tower and Crazed Punks) is
carried to a release first, then Police Strike, Gyropack Trials and Android
versus Cyborg reuse its world clock and scheduler. Epic, another DID game of the
same period, reached 50 fps on a 50 MHz 68030 with steps S1–S4 of its
[open work](../../Epic/docs/open-work.md). Its scheduler changes are the model
for T5–T8 here.

## Where the work stands

The `VERIFY` build already has:

- field-indexed replays for all four engines (`tools/corridor_route.py`,
  `tools/arcade_route.py`) comparing world state, collisions, score and
  pixels against a control arm;
- world steps at the stock intervals, a 32-field input history, overdue steps
  that consume their own inputs, and a cadence restart when the history has
  been overwritten;
- the corridor gameplay raster in Fast RAM, read by both combat pen queries;
- interpolated previews from copied render inputs in all four engines, the
  driving road-pen row, the duel aim-pen query, paced flight crash spin and
  falling aircraft, and Fast RAM driving previews.

What stands between it and the goal:

1. **The world steps at 4.5–7.5 Hz.** The current cadences copy the stock
   A500 pass intervals. Drawing one step behind adds up to a whole step, about
   200 ms in the corridor and driving, before an input is fully shown.
2. **The corridor scheduler caps itself.** `_CorridorPresent`
   (`src/corridor-present.i`) starts only with four or more fields left before
   the next step. It targets a field at least two ahead and keeps two fields for
   the exact image. That allows about three previews per ten-field step. The
   measured rates were 15 exchanges/s on the PAL 68040 and 24.6/s on the NTSC
   68060. Epic 2.1b had the same kind of cap at 41.7 fps.
3. **The native loops show a two-field floor.** Stock 1.4b on the NTSC 68060
   exchanged every two fields in all three of driving, flight and the duel
   (79 × 2). This points to a field wait after each swap, as in Epic and F-29.
   No step has removed it.
4. **On the PAL 68040 most previews are deferred.** The 040 drew no or almost no
   extra pictures: driving 36 → 37, flight 51 vs 51, and the collision route
   deferred all 17 previews.
5. **No picture has a cost breakdown.** The results are exchange counts on the
   FS-UAE 68040/060, whose timing counts only Chip accesses and instructions.
6. **Nothing is in the release.** Nine pace modes run across four engines, the
   slave is still `ws_Version` 10 without options, and the release lacks the
   68060 Police Strike fixes that only `VERIFY` has.

## Steps

### S. Shared groundwork

- **S1. Ship the Police Strike 68060 fixes.** Move `_PatchDriveContactCache`
  and `_PatchDriveWaypointCache` (`src/drive-road.i`) out of `IFD VERIFY` so
  the release applies them on every CPU. Ordinary 1.4b left gameplay at sample
  356 of the NTSC 68060 traffic route. Then check whether the native raster's
  68060 data-cache differences
  ([snapshot presentation](arcade-performance.md#snapshot-presentation)) also
  appear in the 1.4b release with `DCACHE`. If they do, fix them here too.
  **Done when** the unpaced release completes `--drive-traffic --fields 700
  --reenter` on the NTSC 68060 and the PAL 68040, the stock A500 replays match
  1.4b, and `make check` passes for both variants.
- **S2. Header and option.** Raise `ws_Version` to 17, the minimum for
  `ws_config`. Offer `CUSTOM1=1` "Enhanced frame rate" (68020 and up). The
  68000 always runs the native loop. Make `ws_ExpMem` optional (negative),
  sized for snapshots, the input history and the Fast RAM buffers. With the
  option off or the memory missing, run the 1.4b path. Leave cache settings
  to the icon's tooltypes. Move the `VERIFY` knobs to CUSTOM2–5.
  **Done when** `CUSTOM1=0` replays match 1.4b + S1 on the A500 and the 68040,
  and a run without expansion memory falls back.
- **S3. The finer world step and its gate.** Decided: 5 Hz is too slow. Every
  engine gets a finer step if, and only if, it passes the gate below. It need
  not be 50 Hz.

  The split:

  - **Fine step: the player's own response.** Movement, turning, steering,
    aim and fire reach the world every *q* fields. Field-scaled movement
    carries its remainder so a run of steps moves exactly as far as the
    native multiply would.
  - **Stock pulse: everything counted in passes.** Enemy actions,
    projectiles, animation countdowns, text, histories and per-pass penalties
    keep their stock interval on a clock counted in world fields. A pulse
    fires at the first step boundary at or after its due field and carries
    the overshoot. The random-number sequence that these events consume is
    then unchanged.

  The stock intervals, which set the pulse clocks and the reference arm:

  | Engine | PAL fields | NTSC fields | Rate |
  |---|---:|---:|---:|
  | Corridor | 10 | 12 | 5 Hz |
  | Police Strike | 10 | 12 | 5 Hz |
  | Gyropack Trials | 7 | 8 | 7.1 / 7.5 Hz |
  | Android versus Cyborg | 11 | 13 | 4.5 / 4.6 Hz |

  Candidate steps are field-aligned: 1, 2 or 5 PAL fields and 1, 2, 3, 4 or
  6 NTSC fields. Pick the finest step whose world-only cost (S4) the
  68020/030 can sustain with drawing still running. A step can be finer than
  the pictures drawn.

  **The gate**, for each engine:

  1. **Coarse-aligned input.** Replays whose input changes only on stock step
     boundaries match the stock-cadence `VERIFY` arm. Enemy actions, random
     numbers, shots, hits, damage, score, timers and stage events must be the
     same and in the same order, at the same pulse fields. Position and
     heading must match at each stock boundary, exactly on constant-input
     segments. At walls and road edges the same contact must occur, with the
     stopping point at most one stock step apart.
  2. **Free input.** Movement per second, enemy actions per second and
     projectile speed match stock 1.3 on the A500 within the A500's own
     variation.
  3. **Latency.** The delay from input to the first picture showing it falls
     to about *q* + 2 fields.

  An engine that fails the gate keeps the stock step. Its camera and
  crosshair are then predicted for display only, from live input, as in the
  shared playbook's "Predict from the native update order", and gameplay
  stays on the stock step.
- **S4. Frame-cost profiler.** Profile each engine's opening route in the
  current interpolated path, as Epic's M1 did. Use Epic's cycle-exact 50 MHz
  68030 setup with `$FSUAE_APROF`. Split each picture into world step,
  gameplay raster, snapshot copy and mix, projection and sort, fills and
  lines, clear, HUD and overlay composite, Chip copy, blitter waits, field
  waits and idle. Report the world pass without drawing on its own, for
  pricing *q*, on the 50 MHz 030 and the 14 MHz 020. Use the FS-UAE 68040
  and 68060 only for swap and Chip-access counts. **Done when** cost tables
  exist for Tower wall, Alley encounter, driving road contact, flight opening
  and the duel approach.

### T. Corridor: OCP Tower and Crazed Punks

Judge these steps on the PAL 68040 and the S4 profile. Run the 68060 and NTSC
once each step is finished.

- **T1. Classify the corridor pass.** Record every write and read in one
  foreground pass and its field handler, with a write census like F-29's
  `tools/census.py`. Classify each entry in the
  [dependency table](#corridor-update-and-draw-dependencies) and anything else
  the census finds. The classes are field-scaled (fine step), player input
  (fine step), counted per pass (stock pulse), drawing only, or pen read
  (T2). Check the player's fire rate and weapon cooldowns in particular, so
  a finer step does not fire faster. **Done when** every world write has a
  class, recorded in `internals.md`.
- **T2. Pen reads without a raster.** One gameplay raster per fine step would
  cost too much, so this is the old O1b1, now required. Answer both pen
  reads from the render list in paint order, including outlines and masked
  sprites, as the duel's query does. The foreground impact pen is read at
  `+$724`. The projectile interrupt's pen-12 test at `+$12e48` reads the
  last published step. **Done when** the query and the raster agree on every
  read in the Tower wall, Alley encounter and Alley interception replays,
  with both logged side by side.
- **T3. Step the corridor finely.** Run the world pass without its raster
  calls (`+$6e6`, `+$6fe`) every *q* fields. Put each pass-counted writer
  from T1 on its stock pulse: the enemy counter at `+$12146` and its attacks,
  projectile advance at `+$12d90`, and timers. Carry the movement remainder
  through `+$f19c`. Price each candidate *q* with S4, both for world-only
  catch-up and with drawing. **Done when** the corridor runs at each
  candidate *q* on the 68040 with zero missed steps.
- **T4. Pass the gate.** Run S3's gate on the Tower wall, Alley encounter,
  Alley interception, pause, `--late-step` and `--input-overrun` routes,
  with coarse-aligned variants of each. Choose *q* and record the evidence in
  `arcade-performance.md`. **Done when** the chosen *q* passes all three
  checks, or the corridor falls back as S3 describes.
- **T5. Draw for the next free field.** Replace `_CorridorPresent`'s rules
  with Epic's S1 rule. Target the field after the latest queued swap, or the
  next live field. Compute alpha for that field, one step behind. At the field
  where the next step is due, draw the newest step at alpha 1. Run due steps
  before any draw. Budget a draw from its measured cost, not from reserved
  fields. Write the scheduler as an engine-neutral include so P4, G3 and A3
  reuse it. **Done when** T4's routes still pass, swaps per window rise, and
  a 30-field scanout shows at most one swap per field.
- **T6. Return from the swap at once.** At the swap (`CORRIDOR.3D +$fad0`)
  record the publication field and return. Fence reuse of the old buffer
  until the display has retired it. Take out the surplus field wait at `+$61c`
  (called twice a pass) once its interrupt duties are covered. The crosshair's
  saved rows (`+$8d4`, `+$7f0`) belong to the buffer on display. **Done when**
  the T5 checks still hold and S4 shows the field-wait share falling.
- **T7. Overlap the step with a pending swap.** Start a due step while a swap
  waits to retire. Fence only the display, Copper and HUD writes the T1
  census found in the step. **Done when** the T5 checks hold and steps start
  before retirement.
- **T8. Mid-field publication.** Allow a swap partway through a field behind
  a beam guard, as Epic's S4 does. Do this only if S4 still shows publication
  waits after T7. **Done when** the T5 checks hold and no picture tears in a
  scanout sequence.
- **T9. One presentation path.** Fold `CUSTOM4` 1–4 and `--fast-raster` into
  the path the release will use: fine steps, query-based pen reads, and every
  picture shown drawn by presentation. Remove the superseded pace modes and
  route options. Keep four knobs: the stock-cadence reference arm, alpha 0,
  n pictures per step, and skipped draws. **Done when** the alpha-0 build
  repeats the exact pose pixel for pixel, and the world matches with 0, 1
  and n pictures per step on T4's routes.
- **T10. Cut the picture cost, largest first.** Use S4 to pick the order.
  Measure each candidate on its own, with the 030 profile and 040 swap counts.
  - **T10a.** Draw the HUD and effects from state instead of compositing an
    overlay mask into every picture. That also fixes writes the mask misses
    when they match the background colour.
  - **T10b.** Compare presenting into Fast RAM and copying the viewport to
    Chip with drawing in Chip, for each CPU.
  - **T10c.** Compare the CPU and the blitter for clears and short copies,
    for each CPU. F-29 found the CPU faster only on the 68040 and 68060.
    Remove blitter waits that have nothing left to wait for.
  - **T10d.** Move the supervisor stack (4.8 ms of slack per picture on the
    020) and CPU-only tables to Fast RAM. First inventory the DMA readers and
    the paths that use A7 as a graphics pointer.
  - **T10e.** Check whether the transform rewrites its multiply immediates
    and flushes the caches for each object, as Epic's does (its R4). If it
    does, give the 68040 and 68060 a matrix in memory instead.

  **Done when** each kept candidate has a measured gain, alpha-0 pixels
  identical and matching world state. Stop when Tower wall publishes one
  picture per field on the 68040, or S4 shows no candidate left.
- **T11. Find what still steps.** Look at consecutive scanout pictures, not
  counters (the Empire Strikes Back lesson). Anything on the stock pulse
  moves at 5 Hz unless it is interpolated. Check the enemies and their
  animation frames, the enemy projectile, muzzle flashes and impacts, doors
  and the HUD. The crosshair should follow the newest sampled aim at the
  display rate, while shots keep using the aim their step consumes. Give a
  spawned projectile its own presentation interval. **Done when** 30-field
  sequences of a turn, fire and an encounter show nothing stepping at the
  pulse rate.
- **T12. Crazed Punks and stage changes.** Run T4's gate, T9's checks and
  T11's review on the Alley routes. Cover entry, death, Escape, re-entry,
  Tower to Alley, and pause. **Done when** all of them pass and play
  correctly on the minimal matrix.
- **T13. Release the corridor.** Move the corridor path out of `VERIFY` under
  `CUSTOM1`. The other engines keep 1.4b behaviour. Package as in R4.

### P. Police Strike

- **P1. Classify the driving pass,** as in T1. Look first at speed scaled by
  the elapsed byte (`DRIVING.3D +$422`), the speed penalty applied per pass
  from the road pen at (160, 110), steering, the position writer (PAL
  `+$926e`, NTSC `+$9270`), traffic and waypoint logic, and traffic contact.
- **P2. Step the driving finely and pass the gate.** The road pen comes from
  the one-row `road-scanline` raster at each fine step. Put the per-pass road
  penalty and traffic on the stock pulse unless P1 shows they scale with
  time. **Done when** the chosen *q* passes S3's gate on the road contact,
  traffic, collision and pause routes.
- **P3. Adopt the scheduler.** Hook the exchange at `+$1f14` and the viewport
  pointer write at `+$1ee6`. The dashboard keeps its own Copper pointers.
  Remove the two-field floor and the `held`, `held-control` and `skipped`
  modes. **Done when** P2's routes and `--drive-cameras` still pass with more
  swaps.
- **P4. Picture cost on the 68040.** This takes over the driving part of the
  old O1c1. Fix the budget that defers every PAL 68040 preview. Use the S4
  profile to price the 24,000-byte clear at `+$6312`, the Fast RAM preview
  against Chip, and the data-cache toggle around the native raster batch.
  Replace the toggle with targeted flushes if that is cheaper. **Done when**
  the PAL 68040 road contact route draws extra pictures with gameplay
  matching.
- **P5. Cameras and dashboard.** Interpolate the external view, which still
  uses native drawing. Draw the speed and other gauges at the display rate
  if they step. **Done when** a scanout review shows nothing stepping at the
  pulse rate.
- **P6. Inputs under load.** This takes over the driving part of the old
  O1c2. Move the remaining raw analog and native foreground reads into the
  input history. Compare consecutive late steps under heavy drawing against a
  matched input reference. **Done when** a long traffic route with repeated
  late steps matches its reference.
- **P7. Release** driving under `CUSTOM1`.

### G. Gyropack Trials

- **G1. Classify the flight pass,** as in T1. Look first at speed scaled by
  elapsed fields (`FLYING.3D +$430`, applied at PAL `+$5d72`) and the
  eight-entry movement history advanced once per pass (`+$5db2`). That
  history spans about 56 fields and must keep that span. Also look at the
  input-mode label at `+$2c0`, the crash spin, and the cannon and scripted
  timer in the VBL (`+$da4c`).
- **G2. Step the flight finely and pass the gate.** **Done when** the chosen
  *q* passes S3's gate on the opening, `--flight-target`,
  `--flight-formation`, `--flight-finish` and `--flight-crash` routes.
- **G3. Adopt the scheduler**, for the cockpit and the external camera. The
  flight exchange waits for pending blits. **Done when** G2's routes and
  `--flight-cameras` still pass with more swaps.
- **G4. Recover from a late preview on the 68040.** This takes over the
  flight part of the old O1c1. A cancelled draw must not stop
  interpolation: the PAL 68040 fixture cancels one draw and never resumes.
  Then cut the costs S4 shows. **Done when** `--flight-late-preview` resumes
  on the PAL 68040 and the opening draws extra pictures there.
- **G5. Paced sequences in the release path.** Bring the crash spin (every
  9/11 fields), the falling-aircraft sound queue and the text and blink
  sampling into the release path. **Done when** `--flight-crash` and
  `--flight-finish` match their controls through re-entry.
- **G6. Find what still steps**: the horizon, text, cannon fire and
  explosions, using scanout review as in T11.
- **G7. Inputs and transitions.** Cover the flight part of the old O1c2,
  sustained late steps, and the transition from flight to the duel.
- **G8. Release** flight under `CUSTOM1`.

### A. Android versus Cyborg

- **A1. Classify the duel pass,** as in T1. Look first at the animation
  countdown at `+$833c` (once per pass), the animation and scored-hit calls
  at `+$336` and `+$348`, the aim pen reads in the draw callback at
  `+$a040`, and the attack input and round timer in the combat VBL.
- **A2. Step the duel finely and pass the gate**, with the `duel-query` pen
  reads at each fine step. **Done when** the chosen *q* passes S3's gate on
  the approach, crosshair and sweep routes, in keyboard and joystick modes.
- **A3. Adopt the scheduler.** The exchange at `+$162e` also snapshots the
  crosshair row; keep that row with the published buffer. Remove the
  alternative pen paths. **Done when** A2's routes still pass with more
  swaps.
- **A4. Find what still steps.** Interpolate the external view and review the
  scanout as in T11.
- **A5. Inputs under load**, with sustained late steps.
- **A6. Release** the duel under `CUSTOM1`.

### R. Validation and release

- **R1. Checks for every step:**
  - S3's gate wherever the step touches the world;
  - world equality with 0, 1 and n pictures per step;
  - an alpha-0 build repeating the step's exact picture pixel for pixel;
  - late-step, rebase and input-overrun counters;
  - swaps per field in a 30-field scanout;
  - delay from input to the first picture that shows it, against stock 1.3
    on the A500 and the stock-cadence arm;
  - review of consecutive pictures.
- **R2. Machines.** After each finished step, run the minimal matrix: a500
  (1 MB Chip and 1 MB Fast), a1200, a1200-030 and a1200-040 with MMU and
  Zorro III. Run NTSC and the 68060 once per engine. Before a release, also
  run without expansion memory and with `CUSTOM1=0`.
- **R3. Accelerator hardware** (old O1c3). Make no claim about hardware frame
  rates until a physical 68040 or 68060 has run the release. This needs your
  hardware.
- **R4. Packaging.** Bump the version, write about five changelog lines in the
  ReadMe, update `release/slaves.sha256` and the installer, and run
  `make check` for both variants.

## Reference: what the world reads from drawing

Confirm PAL and NTSC sites against their own loaded code before patching.

| Engine | Clocks, swaps and writers |
|---|---|
| OCP Tower and Crazed Punks | `CORRIDOR.3D +$92c` VBL field clock, `+$f19c` elapsed-field movement, `+$662` counter reset, `+$fad0` swap. The wait at `+$61c` is called twice a pass. |
| Police Strike | `DRIVING.3D +$422` scales speed by the elapsed byte and `+$468` resets it. PAL and NTSC field increments are at `+$12464` and `+$12408`. The exchange at `+$1f14` changes the viewport pointer written at `+$1ee6`. Position writers are at PAL `+$926e` and NTSC `+$9270`. The road test reads the pen at (160, 110) in the previous viewport. |
| Gyropack Trials | `FLYING.3D +$430` scales speed by elapsed fields. On PAL `+$5d72` applies it and `+$5db2` advances an eight-entry history once a pass. VBL at `+$da4c` decrements the scripted timer and handles cannon fire and ammunition. |
| Android versus Cyborg | The PAL overlay calls animation at `+$336` and scored hits at `+$348`. The countdown at `+$833c` advances once a pass. The exchange at `+$162e` snapshots the crosshair row. The draw callback at `+$a040` samples the aim pen before and after painting the target. |

### Corridor update and draw dependencies

Offsets are into the unpacked `CORRIDOR.3D`.

| Call site or writer | State that must be preserved |
|---|---|
| `+$5ce`, `+$662` | Movement saves the previous X/Z, samples the forward flag and heading, and scales displacement by the elapsed-field word. The foreground clears that word before preparing the new view. |
| `+$6be`, `+$110e8`, `+$1111a` | Scene preparation walks the tile's contact records. A wall can restore either coordinate from the pre-move position. |
| `+$6ca`, `+$12146`, `+$12242` | Enemy actions advance a counter once a pass. One attack path tests it against 25. Another can sample the RNG, play a sound and deduct energy. |
| `+$6d0`, `+$12d90`, `+$12da0` | The foreground advances the enemy projectile and inserts it in the render list. A field handler can hit it between these advances. |
| `+$6dc`, `+$6e6`, `+$6fe`, `+$724`, `+$12b02` | Two renderer submissions fill the back buffer. The aim read decodes a four-plane colour there to select an impact record. The impact position comes from the aim sampled before rendering, the colour from the aim sampled after it. |
| `+$124aa`, `+$12646` | The actor draw callback marks the aim pixel and records a selected actor, checked against the finished raster. A presentation pass can draw shape and muzzle without the selection callback. |
| `+$12e48`, `+$12e54` | The field handler samples the aim in the last published image. Colour 12 lets it test the projectile, which can add 50 points, clear the projectile and play its hit sound. |
| `+$77c`, `+$782` | The HUD calls include death handling and score clamping. Keep those writes when removing the text draw. |
| `+$8d4`, `+$7f0` | One crosshair mode saves and restores rows in the displayed bitmap. The exchange updates the draw pointer and resets that saved-row state. |
