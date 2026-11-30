# Plan

Goal, as for Mercenary 3: separate the world simulation from the drawing. Logic passes run
at a constant native rate, and the renderer draws as many frames as the machine allows (up
to one a field, 50 fps PAL), interpolating between the last two passes. Everything that can
leave chip memory goes to fast memory when it is fitted, and everything works with all
caches on. The work transplants Mercenary 3's 2.0b slave (`games/Mercenary3`, source at
commit `ea2262b2`), which shares Damocles' engine ([comparison](comparison.md)). Take the
first step that is not done and whose dependencies are met. Decisions and status:
[open work](open-work.md).

## How to work

- **Be quick.** Where Damocles' code is byte-identical to Mercenary 3's (the same bytes,
  at the same or a mapped address), port all such patches of a step, or of several steps,
  in one go and check them together; split only to find the patch behind a failure.
  Measure and check what differs.
- **Transplant, don't redesign.** Each step names the Mercenary 3 features it brings over
  (the `Custom1` bits and the slave labels in `games/Mercenary3/src/Mercenary3.slave.asm`)
  and their write-ups in `games/Mercenary3/docs/internals.md`. Bring over Mercenary 3's
  final code for a feature, with its later corrections, rather than replaying its history.
  For example, the walking presentation comes over with P4's interpolation and S1/S2's
  restore buffer, not with P1's extrapolation.
- **Addresses come from `tools/m3map.py`.** `sites LABEL` lists every address a label names,
  with its Damocles address and how it was found. Confirm each with `list` before patching,
  and correct constants that the tool read as addresses. Where Mercenary 3 checks bytes
  before patching, take the expected bytes from Damocles' image. Regenerate tables made
  from the game image with the ported tools instead of mapping them: S3's
  `renderer-relocs.i`, F2's `renderer-f2.i`, F3's `data-f3.i`, F5's `translate-f5.i`, and
  M2's list of table-base loads.
- **Bits.** Feature bits keep Mercenary 3's `Custom1` numbers, so transplanted code keeps its
  bit tests and the Mercenary 3 write-ups apply. Bit 0 (`_dmaon`) and bit 25 (traffic) have
  nothing to fix here and stay unused. New Damocles-only behaviour takes bit 26 and up.
  The release has one **Enhanced framerate** checkbox (`Custom5=1` in the icon) that
  selects every accepted bit. Off keeps the original game's behaviour, with the fixes for
  defects (B2, B3) on in both settings. VERIFY accepts `Custom1` with `Custom5=0`.
- **Memory**: one optional `ws_ExpMem` block (a negative size), fast memory when fitted, as in
  Mercenary 3 (288 KB there). Every feature that needs it falls back to the native path
  when it is missing. No `ds` buffers in the slave.
- **Build** with `make slave verify original check` before each commit.
- **Measure** with `tools/fps.py`: the same VERIFY build with the bit off and on, in one
  session. The routine machines are `a500`, `a1200`, `a1200-030` (the reference fast
  machine, as Mercenary 3's S0) and `a1200-040`, plus `a1200-fast` for steps whose gain
  depends on fast memory on a 68020. Run at most two emulators at a time, each with its own
  `INSTANCE`. With the data cache on, the emulated 030 runs about 15 fields a second: count
  fields, not wall-clock time. Keep a change only if it gains somewhere and loses nowhere.
  Make no performance claim without a measurement.
- **Check the game still works** with four tests:
  1. **Options off**: release `Custom5=0` gives the same `a500` frame count as VERIFY with
     only the always-on fixes, in the same session.
  2. **World speed**: `tools/sim_speed.py` shows the native walking and turning rates per
     field on the fast machines.
  3. **Opening replay**: `tools/replay_trace.py --compare` against the native-drawing
     reference, with the same passes, the same poses and the landing at the same field.
     Every player sees this flight first.
  4. **Play**: the route, and the screens the step touches, judged from screenshots.

  From P1 on, VERIFY's presentation restore hash (`tools/presentation_check.py`) also has
  to hold. Build heavier checks only to chase a fault these show.
- **Done** means the step's checks pass, the result is a short entry in `internals.md`, and
  the box below is ticked. Commit each step on its own.
- **(U)** marks a decision for the user: ask, and record the answer in `open-work.md`.

## Steps

### D. Foundations

**D0. ✓ The address map.** `tools/m3map.py` aligns the two images and maps the Mercenary 3
slave's 1,626 addresses. Its 20 anchors (the Damocles slave's own patch sites) all map
([comparison](comparison.md)).

**D1. ✓ Harness.** `tools/addresses.py` (every game address), `damocles.py` (the server),
`route_runtime.py` (the entry anchor `$59472`, own `INSTANCE`), `routes.py`, `fps.py`,
`sim_speed.py`, `replay_trace.py` and `test_harness.py` (`make check`); usage in
[development](development.md#the-harness). Later steps port `bus_audit.py`,
`write_audit.py`, `route_profile.py`, `render_profile.py` and `beam_profile.py` (D2),
`state_trace.py` and `presentation_check.py` (P1), and `relocation.py`, `translate.py` and
`log_harness.py` (M and F), each when the step needs it.
- Routes: **opening** (entry to landing; its 220 space passes and 987 surface-flight
  passes are also the space and flight routes) and **walk** (from the landing). The game
  takes no input during the replay, so every route starts at or after the landing, and a
  saved game can only be loaded there. Vehicle, building and lift situations need play to
  reach (the ship is not refitted at the start): make their saves when P1 to P4 need
  them, and record how in `development.md`.
- Found: the clock (`$793C`, game seconds, interrupt-driven). The opening cannot be
  skipped: its intro (601 frames) and its replay (1,209 passes) ignore the keyboard.
- Checked: both routes run from the shipped slave, and repeated runs give the same counts
  (walk 45 frames, opening identical pass for pass).

**D2. ✓ Baseline** on the shipped slave ([internals](internals.md#baseline-plan-d2-the-shipped-slave)).
New tools: `route_profile.py` (cycle profile of a route or of opening fields, 68000/68020),
`bus_audit.py` and `write_audit.py` (both read its kept traces; `write_audit.py --static`).
- Game time: a tick walks 6 and turns 2 units everywhere; the A500 runs 36 ticks a second,
  the 020 and 030 50, the 68040 67..100 (the world runs fast there). The clock is real time.
- Walk fps: `a500` 4.50, `a1200` 8.30, `a1200-fast` 8.60, `a1200-030` 10.60, `a1200-040` 18.60.
- The opening is identical pass for pass on all five machines; it lands at field 6,896
  (A500) down to 2,699 (68040).
- Chip bus on `a1200-fast`: 38% of the slots are the CPU's, 57% of that instruction fetches.
- Self-modifying code: the shipped 68040 fix's four `jsr` targets, the clipper limit
  `$4F316`, the line octant swap `$53CB0`, the `tst.b` operand `$511F6` and the switched
  routine `$53872` (the last two only in a static sweep), and two one-time self-clears.
- B2's missing ground does not reproduce at the spaceport (`a1200-040`, CACHE). The delay
  loop lasts 45 fields on the A500.

### B. The slave and the fixes

**B1. Performance slave.** Keep the reconstruction as `src/original/Damocles.s`
(`Damocles-original`, `make original` compares it byte for byte with the shipped slave).
Make `src/Damocles.s` the performance slave, using Mercenary 3's scaffold: a WHDLoad 17
header, `ws_config` `C5:B:Enhanced framerate`, the optional `ws_ExpMem`, the
`Custom1`/`Custom5` handling, and the fast-memory test. game.conf: `Damocles` and
`DamoclesNTSC` run it, and `Damocles-original` rebuilds the shipped slave.
- Check: with every bit off, the `a500` frame count equals the shipped slave's on the
  walk route, and the opening lands at the same field.

**B2. Cache-safe polygon clipping** (bit 15, Mercenary 3's R5: `_clipinit`, `_cliplimit`).
The limit is the immediate at `$4F316`, its writers are `$4F4B4`/`$4F4CC`, and the second
reader is `$4F338` (`cmp.w $4F316(pc),d0`). It applies on a 68040/060 only, in the chip
and the relocated paths, and in both settings.
- Check: D2 did not reproduce the missing ground at the spaceport (turn and stop, 600 still
  fields, `a1200-040` CACHE), so check bit off and on on a route that draws the clipped
  polygons (flight, or a building when its save exists), the same build. Fix D2's other
  self-modifying sites in the same way, a data form or the indirect call through `$C0..$CC`
  that the shipped 68040 fix uses: `$53CB0` (written per line by `$53BB6`; Mercenary 3's
  `$54B9C`, fix it there too if it shows), `$511F6` and `$53872` (find first when they run).

**B3. The CPU-timed delay** (always on, like Mercenary 3's shipped `_subd0`). Replace the
loop at `$50A24` with a wait as long as it takes on the A500: 45 fields (D2). Mercenary 3's
`_subd0` waits 40,960 raster lines (2.6 s), not the A500's duration, so don't copy its
count. It runs when a vehicle hits the ground (`$57D96`, callers `$57DEA`, `$57DF8`) and shows
copper list `$8F18` meanwhile.
- Check: the same duration in fields on `a500`, `a1200-030` and `a1200-040`.

**B4. Existing options** (Mercenary 3's O1):
- bit 1, 64-bit bitplane fetch on AGA: `DDFSTOP` `$517CE` and `$51812` in the two in-game
  copper lists, plus every other copper list the routes show (the opening, the title);
- bit 2, the supervisor stack in ExpMem: the four `lea $7FFFA,a0` / `unlk a0` setups,
  with operands at `$59486`, `$5949A`, `$594E0`, and `$50A42` (the replay start, which
  Mercenary 3 lacks).
- Check: options off, play, and the screens with their own copper lists under FMODE 3.

### L. Native world speed

**L1. Logic gate** (bits 3 and 24, Mercenary 3's L1 and P3's replay pacing: `_logicgate`,
`_replaygate`). Damocles' head `$5953C` has no `jsr` to redirect. A six-byte
`jsr _logicgate` replaces `move.w $7E1A.w,d7` / `addq.w #2,d7`, and the gate runs those two
instructions itself. In walking mode (`$7A8E` = 1), and in vehicle and space modes (P3's
part), it waits for four fields since the previous pass and stores the true count in
`$5162E`. The opening replay's course is the same pass for pass on the A500 and the
a1200-fast (D1), whatever the pass lengths; what the pace changes is how long the flight
takes and so the clock at the landing.
- The opening's pacing (user: whatever makes sense for the game). Mercenary 3 paces
  replays at 8 fields a pass, the top of the clamp. Damocles' A500 flies at 3.3 fields a
  pass in space and 5.6 in surface flight. Measure what the pace changes (messages,
  sound, the clock at the landing, the intro's own frame loop) and choose from that.
- Check: world speed on `a1200-030` and `a1200-040`, the opening replay (the landing as on
  the A500), and options off.

### P. Presentation frames

**P1. Walking presentation frames with interpolation** (bits 4, 8 and 14; Mercenary 3's
P1 with P4, S1 and S2: `_presentgate`, `_present`, `_interpolateplayer`, `_pubcount`,
`_publishedview`, `_rememberview`, `_restore_ranges`, `_restore_projection`). Logic passes
stay native. Between them the slave draws and publishes presentation frames from the
saved state, with one alpha after the publication wait and the display one pass behind,
and the restore buffer in ExpMem, copied in bulk. It also brings over:
- the admission rule: with one field left, redraw only if the last presentation fitted a
  field;
- the sights (`$511EE`) drawn before every publication, and the collision routine's
  drawing tail (`$56352`, hook `$56358`) drawn without its decisions;
- the publication counter split (`$59A56`: `addq.w #1,$7AE8.w` / `move.w $5162C.l,d1`).

The restore set comes from a ported `write_audit.py` over Damocles' routes, not from
Mercenary 3's list. The scratch runs to `$5F3F` and the in-image buffers sit at
`$83DC..$B21C`, so the set is larger than Mercenary 3's 17,912 bytes. Exclude display
state and live interrupt updates (the clock digits and sound state; find Damocles' own).
- Enclosed rooms (`$7B34`): Mercenary 3 skips presentations there and draws them at
  12.5 fps, with no recorded reason (its open-work "To investigate"). Find the reason
  here first (user: if it is a bug in Mercenary 3, fix it there too). Without one, draw
  presentation frames in rooms too, with the restore hash passing there.
- Check: restore hashes over the walk and building routes, world speed, the opening replay
  (still drawn natively until P3), options off, and play: smooth turning and stops in
  per-field screenshots. Measure on the routine machines.

**P2. Room-local camera and doors** (bits 16 and 21, Mercenary 3's P5 and P6). The room
renderer is `$5A988` and its local XYZ are `$79A8`/`$79AC`/`$79B0`. The door tick is
`$5AC74`. Its vertex arrays have 256 entries here (X from `$1640`, Z from `$1A40`), so
Mercenary 3's `DOORBYTES` (`$1640..$1AEF`) becomes about `$1640..$1E3F`. Confirm the
layout first.
- Check: walls and doors in per-field captures off and on, and restore hashes.

**P3. Objects** (bit 11, Mercenary 3's P2 with P11's depth order: `_objectinit`,
`_objectdraw`, `_objectmodel`, `_objectsortstage`, `_objectsortrestore`). The object
arrays are `$63A8`/`$67A8`/`$6BA8` (headings `$77A8`), the projectiles `$612A`, `$614A`,
`$616A` and `$618A`, the nearest object `$7B42`/`$7B46`, and the object pass `$52CE4`.
Mercenary 3's staging site (`$53F86`) has no paired instruction, so place it in the
corresponding Damocles code (about `$53190`). The moved-object and spawn routines need
the same check (Mercenary 3's `$509F2`, `$50B62` → `$505A8`, `$504D4`).
- Check: restore hashes near moving objects and shots, and per-field captures showing no
  rewinds.

**P4. Vehicles, flight and space** (bit 12, Mercenary 3's P3 with P10 and P11:
`_presenttransport`, `_nativevehicle`, `_endvehicle`, `_spacescene`, `_spacenearest`,
`_deriveview`, `_scalelong`). The vehicle and surface-flight path is `$597B8`, the space
path `$59944`, the navigation pose `$799A..$79A5`. The space scene is `$52708`. Its
nearest-body search is game logic (distance `$791C`, pointer `$7924` → `$7920`, countdown
`$7B0E`, arrival flag `$7A28`), so logic passes repeat it with the committed pose. The
rotation matrix (`$42C20..`, built through `$42D14`) is rebuilt with every staged view.
Displacements interpolate in 32 bits up to 2^24−1. Replays draw on the presentation
timeline with exact pass lengths (`_replaystamp`). Lifts, if D1 finds any, stay native
and snap.
- Check: the opening replay draws presentation frames and matches the native-drawing
  reference pass for pass with the same landing. Also flight, space and planet arrival
  in play, and restore hashes in each mode.

**P5. Camera-attached models** (bits 22 and 23, Mercenary 3's P7 and P8: `_cockpitsites`,
`_angle7152..7156`, `_camvertexexact`). The model code's angle sites are `$532B8` and
`$532EC`, and a third near `$53328`. First find whether any Damocles model is drawn
attached to the camera (Mercenary 3's was the passenger ship's cockpit). If none is, this
step closes with nothing to port.

Mercenary 3's P9 (traffic at the A500's speed, bit 25) has no counterpart: Damocles has
no traffic.

### M, S, F. Speed: code and data in fast memory (68020 and up, fast memory)

In Mercenary 3 the reference 030/50 drew the walk at 11.6 fps with presentation frames
before these steps, and at 48 fps after them.
The order follows their dependencies. Each is measured off and on, on the routine machines
and `a1200-fast`, and checked with options off, world speed, the replay, restore hashes,
and identical still-scene screenshots off and on.

**M1. Hot code** (bit 5, `_hotcode`, `_hotentries`). The numeric helpers `$4B134..$4B2E2`
are byte-identical at the same address. The projection kernels are `$564A6..$56D8E`,
with entries mapped from Mercenary 3's `$4B134`, `$4B1C6`, `$4B1D8`, `$57380`, `$57388`,
`$573A0` and `$57914`.

**M2. Lookup tables** (bit 6). `$60000..$66104` is identical at the same address. Make a
new list of the table-base loads by scanning Damocles' code. Six of Mercenary 3's 77
loads are in Mercenary 3-only code.

**R1. Span interiors** (bit 7). The fill variants at `$45ADC` + colour × `$B6` are
byte-identical, so Mercenary 3's code applies as it is, on the 68000 too. This is the one
speed step that also helps the A500 (4.00 → 4.10 fps in Mercenary 3).

**F4. Log conversion with `bfffo`** (bit 19, `log-f4.i`). The conversion at `$4B1D4` is
byte-identical, so `log-f4.i` applies as it is. Port `log_harness.py` and rerun its
check for every input.

**S3 and F2. The renderer in fast memory** (bits 9 and 17). Port `relocation.py`. Map the
ranges with `tools/m3map.py` and confirm each block's ends, for example `$4E244..$4FC42`
(`$170` longer than Mercenary 3's), `$52B84..$53D20`, `$56D8E..$57D66`, the room path
`$5A972..$5AB6C`, the clear `$59DB8..$59FAC`, camera `$58FFC..$59430` (`$1A2` shorter)
and the line plotters `$94DC..$B23C`. Leave out Mercenary 3's movement helpers
(traffic). On the 68020 and 68030 the copies use the 68040 indirect-call form at the
self-modified sites. Regenerate `renderer-relocs.i` and `renderer-f2.i`.

**F3. Renderer data** (bit 18). The projection state `$42C04..$42C75`, the masks
`$49880..$49B33` and the rows `$43080..$4318F` sit at the same addresses. Regenerate the
operand list (`data-f3.i`).

**S4. Staging bitmap** (bit 10). Draw the 3D view into fast memory and copy its 136 rows
to the chip back buffer before publishing: back-buffer pointer `$42C00`, clear `$59DB8`.

**F5. Render scratch in fast memory** (bit 20). Port `translate.py` and regenerate
`translate-f5.i` for Damocles' layout. The scratch is up to `$5F3F` with 256-entry
arrays, about 23 KB against Mercenary 3's 15.6 KB, plus the in-image buffers. Check the
two faults Mercenary 3 corrected: the edge byte array was translated where it should not
be, and a doorway table outside the copy was relocated.

**R4. Data cache** (bit 13). Request it through WHDLoad as Mercenary 3 does.

Not ported: Mercenary 3's F1 (deferred restore) and R2 (blitter clear), both measured and
not retained, and R3 (triple buffering), which the user rejected.

**F6. Checkpoint.** The matrix with every bit, the cadence on the 030 (one field a frame is
the target), the frame budget, and what limits each machine next.

### X. Release

**X1. Release.** The installer archive (`Mercenary2.lha`) with the slave and ReadMe
replaced and `CUSTOM5=1` in the game icon (`Mercenary2.inf`). A ReadMe entry of about five
player-facing lines. Check the matrix, play on every CPU class (the opening, walking,
buildings, vehicles, space, save and load), the comet clock, and the NTSC variant.
Real-hardware cache behaviour and 040/060 speed remain unverified without hardware.

## Status

- [x] D0 [x] D1 [x] D2
- [ ] B1 [ ] B2 [ ] B3 [ ] B4
- [ ] L1
- [ ] P1 [ ] P2 [ ] P3 [ ] P4 [ ] P5
- [ ] M1 [ ] M2 [ ] R1 [ ] F4 [ ] S3/F2 [ ] F3 [ ] S4 [ ] F5 [ ] R4 [ ] F6
- [ ] X1
