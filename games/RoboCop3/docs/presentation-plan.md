# Arcade simulation and rendering plan

Start with OCP Tower and carry the same hooks into Crazed Punks. They share
`CORRIDOR.3D`, so the opening room gives a controlled baseline and the alley
tests the same code with a heavier scene. Bring up Police Strike, Gyropack Trials
and the duel separately as their update paths are understood. Use the three
1.4b compatibility fixes in every implementation arm. Use Mr.Larmer/Wanted
Team's 1.3 on the stock-speed machine as the historical reference.
[Baseline measurements and overlay offsets](arcade-performance.md)

## 1. Record an arcade baseline we can replay

- The corridor and other arcade engines have
  [field-indexed opening replays](arcade-performance.md#arcade-opening-replays).
  Extend them to capture heavier scenes and transitions. Keep dumps and
  traces under `tmp/`.
- Record field-indexed input for quiet and busy scenes. Start with a forward hold,
  mouse turn, wall contact, gunfire and Escape in OCP Tower. Add an encounter in
  the alley, steering, acceleration and a collision in Police Strike, pitch and
  roll plus a shot in Gyropack Trials, and a move, attack and hit in the duel.
  Include a stage exit and a second entry for each engine.
- In `VERIFY`, record the field number, input sampled and applied, completed
  updates, authoritative position and orientation, actors, collision results,
  weapon and stage timers, RNG, score and sound events. Record render begin,
  render end and actual display exchange separately. For Police Strike, track
  the rendered viewport independently of the dashboard bitplanes.
- Capture PAL and NTSC on the stock-speed reference, an instrumentable
  68020/030, and 68040/060 with MMU and Zorro III Fast RAM. Use the 68020/030
  instruction trace for attribution and calibrated field or beam counters on
  the MMU runs. Use repeated, field-bounded routes without debugger stops in
  the measurement window. Price hardware performance on real accelerators.

**Check.** The quiet PAL Tower route already reproduces the field samples
and logical buffer cadence on the 68040. Repeat the comparison on contact
and combat routes, logging the order of input consumption, gameplay events
and display DMA exchanges. When comparing speeds, align the initial state
and the input actually consumed, including heading and time spent moving.

## 2. Identify what advances the world

Seed a writer map from the observed loops. List each candidate routine's
inputs, writes, clock, side effects and what reads its outputs. Confirm the
PAL and NTSC sites against their own loaded code before patching.

| Engine | First places to trace |
|---|---|
| OCP Tower and Crazed Punks | Follow `CORRIDOR.3D +$92c` for the VBL clock, `+$f19c` for elapsed-field movement, `+$662` for the counter reset and `+$fad0` for the swap. Trace both callers of the wait at `+$61c` and identify which needs a display or DMA boundary. |
| Police Strike | `DRIVING.3D +$422` scales speed using the elapsed byte for the next foreground pass. It resets the byte at `+$468`. The PAL and NTSC field increments are at `+$12464` and `+$12408`. The exchange at `+$1f14` changes the main viewport pointer written at `+$1ee6`. The dashboard has its own Copper bitplane pointer. Separate the position writer at PAL `+$926e` and NTSC `+$9270`, keeping the road/contact queries it needs before any extra draw. |
| Gyropack Trials | `FLYING.3D +$430` stages the speed scaled by elapsed fields. On PAL, `+$5d72` applies it and `+$5db2` advances an eight-entry movement history once per pass. At `+$da4c` VBL decrements the scripted timer. The cannon's fields and ammunition consumption are handled in the same interrupt. Keep those clocks and preserve the time horizon of the history if the step changes. Trace the camera transitions and crash before replacing the cockpit presentation. |
| Android versus Cyborg | The PAL main overlay calls the animation routine at `+$336` and a scored hit path at `+$348`. The animation countdown at `+$833c` advances once per pass. The viewport exchange at `+$162e` also snapshots the crosshair row. The combat VBL increments an elapsed byte, decrements the gated round timer and processes attack input. In the crosshair view, the draw callback at `+$a040` samples the aim pen before and after painting the target and sets the hit flag. The external view uses the shape-only branch. Preserve the two reads and their order before skipping the crosshair view's native raster. |

### Corridor update and draw dependencies

These offsets are into the unpacked `CORRIDOR.3D`. The foreground can only
omit a draw after both the prepared state and the combat inputs have an
independent owner.

| Call site or writer | State that must be preserved |
|---|---|
| `+$5ce`, `+$662` | Movement saves the previous X/Z, samples the forward flag and heading, and scales displacement by the elapsed-field word. The foreground clears that word before it prepares the new view. |
| `+$6be`, `+$110e8`, `+$1111a` | Scene preparation also walks the tile's contact records. A wall can restore either coordinate from the pre-move position. Preserve this pass before substituting a presentation pose. |
| `+$6ca`, `+$12146`, `+$12242` | Enemy actions advance a counter once per foreground pass. One attack path tests it against 25, and another can sample RNG, play sound and deduct energy during scene preparation. |
| `+$6d0`, `+$12d90`, `+$12da0` | The foreground advances the enemy projectile and inserts it into the render list. A field handler can hit it between these advances. |
| `+$6dc`, `+$6e6`, `+$6fe`, `+$724`, `+$12b02` | Two renderer submissions fill the back buffer. The next aim read decodes a four-plane color there, and the shot effect uses that color to select an impact record. The impact position comes from the aim sampled before rendering, while the color lookup uses the aim sampled after it. |
| `+$124aa`, `+$12646` | The actor draw callback also marks the aim pixel and records a selected actor. The foreground checks the selected actor against the finished raster. A separate presentation pass can call the shape and muzzle drawing without running the selection callback. |
| `+$12e48`, `+$12e54` | The field handler samples the aim coordinates in the displayed buffer. Color 12 lets it test the projectile and potentially add 50 points, clear the projectile and play its hit sound. |
| `+$77c`, `+$782` | The HUD calls include death handling and score clamping. Keep those writes when removing the text draw. |
| `+$8d4`, `+$7f0` | One crosshair mode saves and restores rows directly in the displayed bitmap. The foreground exchange updates the draw pointer and resets that saved-row state. |

Before interpolation, separate collision and actor advancement from command
generation. Keep the native aim raster at the authoritative pose until both
color consumers have a verified equivalent. The foreground query needs the
current pass. The interrupt can sample a different aim point on the last
published authoritative pass, so it needs a retained visibility buffer or
an equivalent query over that pass. Give the interpolated viewport its own
publication pointer and crosshair state.

The corridor verification build now keeps the two most recent logical
rasters in Fast RAM and points the VBL projectile query at the completed
logical image. The foreground still builds and uses its native raster,
waiting for the final blit before reading the aim color.
Presentation can hold the current picture or rebuild it from copies of the
render entries at an interpolated pose. The exchange and crosshair retain
the native Chip buffers. [Running the corridor experiment](arcade-performance.md#corridor-pacing-experiment)

Run ordinary drawing, delayed drawing, and rendering skipped on selected
passes in the verification build. For each case, check whether the same
applied inputs and elapsed fields produce the same motion and outcomes.
If the interrupt already owns an update, keep its native cadence and
snapshot its results. If a foreground update already uses an independent
clock correctly, preserve that calculation as it moves out of the drawing
path. Move frame-counted gameplay work onto an explicit clock.

The other arcade engines now have a
[fixed-cadence verification path](arcade-performance.md#driving-flight-and-duel-pacing-experiments).
Its flight and duel probes can omit alternate polygon draws on the opening
routes. Police Strike applies a speed penalty from the pen at (160, 110)
in the previous viewport. Its held-picture probe caches that pen from the
completed logical image before reusing the back buffer. Its scanline probe
keeps the native clipping and span order and sends only the sampled row
to the CPU span painters on held updates.

The driving, flight and duel verification paths capture the world-space
inputs to polygon submission. The preview renderer projects and sorts
copies using a mixed camera and the positions of matching objects. It
keeps the native world raster available for the regular exchange.
Flight and driving exercise pairs of display-only buffers. Flight
suppresses polygon output during successful preview intervals, and
driving keeps the road scanline that feeds the next update. The
duel replay checks scored hits in the crosshair camera, including a
path that holds the display, retains the background aim rows and computes
the target pen from the clipped spans.
Broader camera and transition coverage remains in [open work](open-work.md).

## 3. Extract drawing at the original cadence

1. In `CORRIDOR.3D`, keep the original order and elapsed-field operands while
   giving world advance, rendering and display exchange distinct entry points.
   Keep interrupts, input and audio running through the usual paths.
2. Find simulation hidden in drawing by comparing the world after a normal
   pass and after a pass with pixel output suppressed. Keep needed visibility
   lists, road or terrain contacts, RNG consumption, sound triggers, spawns
   and damage in the update path. If physics consumes projection results,
   extract the calculation it needs before making the remaining renderer optional.
3. Feed the renderer a view of the completed state. Copy only the fields it
   actually reads. If an interrupt can update that view during the copy, take
   the smallest coherent snapshot under a short interrupt mask and restore
   the saved interrupt state before projection. Keep draw scratch and
   hardware-facing state outside the authoritative world.

**Check.** Replay the same recorded inputs and elapsed-field operands with one
draw, extra draws and skipped draws. Compare authoritative state and gameplay
events at each completed update. Drawing the original pose reproduces the
native picture. Include palette and sprite updates so the split also works
on hit flashes and scene transitions.

## 4. Fix the cadence where rendering still drives the world

- Use a wide, monotonic field count. Keep input history indexed by field,
  capturing signed mouse deltas with counter wrap, button edges and held
  state at the native sampling point. Preserve keyboard and joystick
  semantics in the duel. Each update consumes its own inputs once, including
  during catch-up. Reset the active epoch and input history at native
  boundaries such as loading, stage entry and pause/resume where applicable.
- Keep the independent VBL writers at their measured rates. For a loop that
  needs a new fixed step, measure the worst-case cost of world-only updates
  and test one-, two-, three- and four-field quanta. Pick the finest sustainable
  quantum that preserves movement, collisions, AI, cooldowns and stage time
  on the supported accelerated target. Use per-field units or fractional
  remainders where smaller steps would otherwise truncate motion. Keep PAL and
  NTSC timing policies separate until matched routes establish which quantities
  the original releases compensate between standards.
- Preserve the stock intervals of pass-counted events while testing smaller
  world quanta. Start with ten PAL or twelve NTSC fields for corridor enemy
  passes and the driving opening, six to seven PAL or seven to eight NTSC
  fields for cockpit motion, and ten to eleven PAL or twelve to thirteen
  NTSC fields for the duel's foreground animation. Keep the duel round
  countdown on its field clock.
  Check the rest of each stage before adopting any opening value as a
  stage-wide cadence.
- Service updates due by the current field before offering a new draw. Bound
  catch-up batches so interrupts, input and sound remain responsive. If busy,
  repeat the last completed picture or skip starting a draw while the world
  catches up. Count time still owed and expose input-history overflows. Treat
  recurring debt or any lost time on the reference routes as a failed cadence
  candidate. Inspect whether long render calls need safe yield points before
  relying on the scheduler to bound input latency.

**Check.** At equal completed steps, change render cost deliberately and get
the same state and gameplay events. At equal elapsed fields, verify the
expected step count and report pending time. Compare motion and events
against the stock reference over equal applied input durations. Choose the
quantum from those checks and world-only cost, independently of stock FPS.

## 5. Move CPU-only memory to Fast RAM and price each move

RoboCop 3 uses private WHDLoad memory rather than Exec public allocations.
Use optional WHDLoad expansion memory after checking its size and verifying
it landed in real Fast RAM, including 32-bit Zorro III addresses. Retain
the existing 1 MB Chip layout as the fallback.

1. Inventory CPU and DMA users by range in each engine. Pair instruction and
   operand traces with copper, bitplane, sprite, Paula and blitter pointer
   traces. Chip remains the home of DMA-visible data.
2. Start with the demonstrated 32 KB stack experiment. Audit stack setup,
   ISR and overlay handoffs, and paths that temporarily use A7 as a graphics
   pointer. Re-run the Chip/Fast pair with identical scene state and measure
   work per picture as well as swaps. The first 68020 test gained 4.8 ms of
   VBL slack per picture inside the same six-field interval.
3. Move the new input history, snapshots, CPU object records and hot
   transform, clip and sort scratch as separate candidates. Move read-only
   geometry and lookup tables once all CPU and DMA readers are known. Measure
   which relocation removes the most Chip-bus traffic on the target.
4. Relocate hot code in `DISK.INFO` or `CORRIDOR2` if the profiles still
   justify it. Inventory entry points, embedded absolute and PC-relative
   references, tables, overlay reloads, 24-bit address assumptions and
   self-modifying sites. Keep the 1.4b cache-safe renderer dispatch and
   publish any executable copy with a cache flush. Where page boundaries
   permit, protect the old CPU-only copy in a developer build to catch
   missed references with MMU enabled.

**Check.** Match world state after normalizing relocated pointers and match
pixels at the native pose. Exercise PAL and NTSC, stage reloads and exits,
and configurations with Fast RAM absent or unavailable. Keep candidates
that save repeatable work or reduce stalls on matched scenes.

## 6. Improve the renderer and its display handoff

1. Attribute whole-frame time to transform, clipping and sorting, line and
   polygon work, clears, HUD or dashboard, Chip copies, blitter waits and
   field waits. Measure blitter busy duration and CPU wait duration separately.
   Start with the biggest measured cost. The identified OCP Tower blitter
   polls account for about 4% of its short 68020 trace.
2. Keep one verified display exchange per completed picture. Remove each
   surplus field wait individually after proving its input, interrupt and DMA
   duties are covered. Track buffers as being drawn, ready or on display.
   Switch the allowed copper or bitplane pointers on a safe field boundary
   after relevant blits finish. Reuse the old buffer when the display DMA
   has retired it. Begin CPU-only geometry as soon as there is work to do
   and before a buffer becomes writable when the native pipeline permits it.
3. Compare native blits, CPU work overlapped with blits, and CPU replacements
   on the same commands and pixels. Try small clears or copies and short
   spans on the CPU first if the measured setup or polling cost is large.
   Evaluate a Fast RAM work buffer with dirty-row copies or a full copy to
   the off-screen Chip bitmap only if the whole frame gets cheaper after
   including the transfer and any lost overlap. Preserve minterms, masks,
   plane order, clipping and alignment in differential fixtures.
4. Start drawing when there is a writable buffer and the scheduler has
   serviced due work. Aim first for a new picture every two fields on agreed
   reference scenes, about 25 fps PAL or 30 fps NTSC. That gives the due
   updates, drawing and publication about 40 ms PAL or 33 ms NTSC between
   exchanges. Pursue one picture per field where the measured CPU and
   Chip-bus budgets permit it. The display still shows the latest completed
   picture when a deadline is missed.

**Check.** Compare on the same CPU and scene. Report time per picture
excluding idle field waits, median and tail cost, fields between actual
swaps and counts over the field budgets. Verify the viewport, HUD and audio
on hardware before claiming an accelerator frame rate.

## 7. Interpolate completed world states

1. Store previous and current completed snapshots with their logical times
   and the identity of each visible object. Start with the camera and player,
   then visible actors and moving scenery. Use full fixed-point positions
   through projection and shortest-arc interpolation for wrapped angles.
   Recompute clipping, visibility and sort order from the mixed pose.
2. Aim each draw at the field when it can be displayed. For a fixed world
   interval `q`, sample presentation time one interval behind that field.
   Compute `alpha = clamp((sample_time - previous_time) / (current_time - previous_time), 0, 1)`
   and draw `previous + (current - previous) * alpha`. When there is only
   one valid snapshot, draw its exact pose. If a draw finishes late,
   count the missed field and recompute the target for the next draw.
3. Use discrete state for weapon results, HUD counters, spawns, deaths and
   cuts. Pair objects by stable ID and generation. Reset history on a
   teleport, respawn, camera cut or stage change. Decide when a projectile
   first appears from the native spawn and update order. Keep the visible
   crosshair consistent with the sampled aim used for shooting.
4. Measure the delay from an input arriving to the first displayed image
   that contains it. One-step interpolation adds deliberate delay. Keep it
   initially and consider a shorter stable quantum or a display-only camera
   estimate if the measured controls need it. Verify prediction against
   the next completed pose and guard contacts before using it.

**Check.** Alpha endpoints match exact snapshot renders. Matched completed
ticks agree with interpolation off, on and with extra renders. Intermediate
frames advance in the intended direction through camera turns and angle
wraps. Sweep near clip planes, corners and occlusion changes for flicker,
invalid depth ordering and arithmetic overflow. Verify that aim, collisions
and hit results agree with the authoritative state.

## 8. Extend and release

Use the proven corridor pipeline on Crazed Punks first. Then carry the
scheduler and renderer interfaces into Police Strike, Gyropack Trials and
Android versus Cyborg. Repeat the writer audit and cadence checks for each
engine. Let each mode use its current path until its replacement passes
those checks, including any cinematic or scripted sequence that shares its
renderer.

Keep the improvement behind a WHDLoad custom option whose off path matches
the fixed 1.4b behavior. Use the lowest slave header version needed for the
option and the chosen memory interface. Keep timing instruments in
`VERIFY`. Validate both releases on the stock fallback, the 68020/030
reference and a 68040/060 with MMU and real Fast RAM. Include entry, play,
death or completion, Escape, return to headlines and a second mode. Run
`make check` for both variants before publishing results.
