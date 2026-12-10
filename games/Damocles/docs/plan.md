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

**B1. ✓ Performance slave.** `src/original/Damocles.s` is the reconstruction
(`Damocles-original`; `make original`, in `make check`, compares it with the shipped
slave). `src/Damocles.s` has Mercenary 3's scaffold: a WHDLoad 17 header, `ws_config`
`C5:B:Enhanced framerate`, an optional `ws_ExpMem` ($1000 now; later steps add to it), and
the `Custom1`/`Custom5` handling (the release sets `FIXES`, or `ACCEPTED` with `Custom5`).
Mercenary 3's fast-memory test comes with M1, its first user.
- Checked: with every bit off, `a500` 45 frames on the walk (the shipped slave's) and the
  opening identical pass for pass, landing at field 6,896.

**B2. ✓ Cache-safe self-modifying code** (bit 15, 68040/060, both settings; Mercenary
3's R5). Each self-modified instruction becomes a call that reads its value from slave
data, and its writers store there: the clipper limit `$4F316` (`_ClipRow` at `$4F312`,
`_ClipLast` at `$4F338`), the octant swap `$53CB0` (`_Octant`), the item tests `$511F4`
and `$53DE2` (`_Item1`, `_Item2`; written by the inventory set-up `$54D20`) and the switched
routine `$53872` (`_Switch`; toggled by the key handler `$555DC`). The relocated paths
come with S3/F2. Mercenary 3's `$54B9C` (its octant swap) is still unfixed there.
- Checked on `a1200-040` with CACHE: the opening replay the same pass for pass, the
  opening, the walk and a loaded game drawn as with the shipped slave. The missing ground
  does not reproduce without the fix in FS-UAE, and the routes do not reach the item and
  switch sites.

**B3. ✓ The CPU-timed delay** (always on). `jsr _Delay` at `$50A36` waits 14,063 raster
lines (45 PAL fields) and restores the copper list.
- Checked: 46 fields on `a500`, 45 on `a1200-030` and `a1200-040` (the shipped loop: 45,
  0 and 2).

**B4. ✓ Existing options** (Mercenary 3's O1): bit 1, 64-bit bitplane fetch on AGA
(DDFSTOP `$517CE`, `$51812`; no other copper list sets the fetch window); bit 2, the
supervisor stack at the end of the ExpMem block (operands `$59486`, `$5949A`, `$594E0`,
`$50A42`).
- Checked: the intro, the opening, the spaceport and the delay's screen under FMODE 3 on
  `a1200`; walk fps off/on `a500` 4.50/4.50, `a1200` 8.30/8.90, `a1200-030`
  10.60/11.70, `a1200-040` 18.40/19.50 ([internals](internals.md#the-performance-slave-plan-b)).

### L. Native world speed

**L1. Logic gate** ✓ (bits 3 and 24, Mercenary 3's L1 and P3's replay pacing:
`_logicgate`, `_replaygate`). A six-byte `jsr _logicgate` replaces the head `$5953C`
(`move.w $7E1A.w,d7` / `addq.w #2,d7`), and the gate runs those two instructions itself.
In walking mode, and in vehicles and space while the live mode matches, passes start at
least four fields apart, with the true count in `$5162E`. Replayed space passes are paced
at the A500's 3 fields (3.6 on the NTSC disk), because the clock warps about 6 game seconds
a field there; the rest of the opening goes through the gate at 4. Measured
([internals](internals.md#the-logic-gate-plan-l1)): the 68040 walks and turns at the native
rate, the opening is the same pass for pass, and it lands with the A500's clock to 280 game
seconds (the shipped slave: 3,000). Options off are unchanged.

### P. Presentation frames

**P1. Walking presentation frames with interpolation** ✓ (bits 4, 8 and 14; Mercenary 3's
P1 with P4, S1 and S2: `_presentgate`, `_present`, `_interpolateplayer`, `_pubcount`,
`_publishedview`, `_viewcamera`, `_rememberview`, `_restore_ranges`). Walking logic passes
stay native; in the spare fields the slave draws and publishes presentation frames from
the saved state (the admission rule, the sights, the collision routine's buildings, the
publication counter split), on one delayed camera timeline with the native frames, and
restores 24,264 bytes from ExpMem. Adapted: Mercenary 3's `_endwalk` hooks a `jsr $509F2`
Damocles doesn't have, so it takes over `$59798`; replays and the other modes go to the
L1 gate; and native frames are staged only when presentations ran in the pass's wait
(staging alone cost the 030 a frame in 106). New tools: `write_audit.py --window` and
`--irq` (the restore set), `presentation_check.py`; `fps.py` counts VERIFY's publications.
Measured ([internals](internals.md#presentation-frames-plan-p1)): `a1200-060` 12.5 → 50 fps,
no change on the routine machines (no spare field yet; the 68040's passes leave one), 374
restores pass, world speed and the opening are unchanged.
- Enclosed rooms (`$7B34` not negative) keep the native path: Mercenary 3's `_present` has
  no room drawing (the room renderer `$5A974`) and its interpolation skips the room-local
  camera, so the reason is a missing feature, not a bug. Moved to P2.

**P2. Room-local camera and doors** (bits 16 and 21, Mercenary 3's P5 and P6). The room
renderer is `$5A988` and its local XYZ are `$79A8`/`$79AC`/`$79B0`. Also presentation
frames in enclosed rooms (from P1: `_present` through the room path, `$596AC..$596CE` and
`$5A974`, with the restore hash passing there). A building route is needed first: walking
ahead from the landing stops at the spaceport tower's wall; a room is entered at `$5A604`. The door tick is
`$5AC74`. Its vertex arrays have 256 entries here (X from `$1640`, Z from `$1A40`), so
Mercenary 3's `DOORBYTES` (`$1640..$1AEF`) becomes about `$1640..$1E3F`. Confirm the
layout first.
- Check: walls and doors in per-field captures off and on, and restore hashes.

**P3. Objects** ✓ (bit 11, Mercenary 3's P2 with P11's depth order: `_objectinit`,
`_objectdraw`, `_objectmodel`, `_objectsortstage`, `_objectsortrestore`). The object pass
`$52CE4` records the visible objects' poses (list `$7D19`, count `$7B4E`; tables `$63A8`,
`$67A8`, `$6BA8`, `$6FA8`, `$73A8`, headings `$77A8`) and every frame draws them between
their last two; the model hook is `$53190` (`adda.l (a4,d0.w),a4` / `move.w (a4),d7`, the
place of Mercenary 3's unpaired `$53F86`). Adapted: the player's stand-in is slot 29
(Mercenary 3: 10), the projectiles are slots 8..15 with their tables `$20` apart (50..63,
`$38`; moved by `$504D4`), headings stop at slot 22 (`$7804` is a variable), the rooms
test is the walking path's only, and a native frame that shows the committed pose (P1's
unstaged frames) draws its objects at their current pose. 12 KB more ExpMem
(`OBJECTMEM`); 68020 and up with ExpMem in fast memory, as Mercenary 3.
- Checked: restore hashes on the walk (374) and the opening (5,041), the opening replay
  pass for pass, no frame lost on the routine machines. Not exercised: no route has a
  moving object. Damocles has no traffic, fire on foot spawns nothing, and vehicles and
  weapons need progress in play (a saved game).

**P4. Vehicles, flight and space** ✓ (bit 12, Mercenary 3's P3 with P10 and P11:
`_presenttransport`, `_nativevehicle`, `_nativespace`, `_endvehicle`, `_spacescene`,
`_spacenearest`, `_deriveview`, `_scalelong`). Vehicle and space passes in their own mode
go through `_presentgate`; the opening's replayed space passes wait on the replay timeline
(`_replaystamp`), and a replayed pass a presentation made late is charged exactly its
length. `_presenttransport` is the vehicle path's drawing ($59824..$5991D) and the space
path's ($5994E..$599A3) without their logic. The space scene `$52708` is game logic too
(distance `$791C`, pointer `$7924` → `$7920`, countdown `$7B0A`, arrival flag `$7A28`):
a logic pass draws it with the view's navigation pose, then `_spacescene` puts the
committed pose back, rebuilds the committed rotation and repeats the search. Adapted:
Damocles measures the distance in view coordinates (`$564C6` through the matrix
`$42C20`), so the search needs the committed rotation, not only the pose; the room word
`$7B34` is the walking path's alone (0 in space), so the gate and the interpolation test
it only when walking; the space camera is `$59008` (P1 had `$59010`). The restore set
grows to 24,488 bytes (`write_audit.py --window` over the opening's flight, with `SKIP=`
for the logic the vehicle path calls). Measured ([internals](internals.md#vehicles-flight-and-space-plan-p4)):
the opening replay is the same pass for pass with the same landing and clock; 5,041
presentations over the opening restore exactly; the opening runs at 22.8 fps on the
`a1200-040` (P1 15.9).
- Not covered by a route: vehicles inside buildings (the interior branch, `$4FD84` and
  `$59A8C`) and flight under the player's control; the opening only flies outside on
  autopilot. Lifts were not found.

**P5. Camera-attached models** (bits 22 and 23, Mercenary 3's P7 and P8: `_cockpitsites`,
`_angle7152..7156`, `_camvertexexact`). The model code's angle sites are `$532B8`
(`$7ABE`), `$532EC` and `$53328`. Damocles has the path: the player's own stand-in (slot
29) sets the model's mode byte to 1 at `$530EC`, which turns it with the camera angles at
`$532B8` (Mercenary 3's own-vehicle cockpit). Neither the opening nor the walk runs it
(a breakpoint probe), so this waits, like P2, for a route: in a vehicle whose model is
drawn with the camera, which needs progress in play.

Mercenary 3's P9 (traffic at the A500's speed, bit 25) has no counterpart: Damocles has
no traffic.

### M, S, F. Speed: code and data in fast memory (68020 and up, fast memory)

In Mercenary 3 the reference 030/50 drew the walk at 11.6 fps with presentation frames
before these steps, and at 48 fps after them.
The order follows their dependencies. Each is measured off and on, on the routine machines
and `a1200-fast`, and checked with options off, world speed, the replay, restore hashes,
and identical still-scene screenshots off and on.

**M1. Hot code** ✓ (bit 5, `_hotcode`, `_hotentries`, `_fastexp`). The numeric helpers `$4B134..$4B2E2`
are byte-identical at the same address. The projection kernels are `$564A6..$56D8E`,
with entries mapped from Mercenary 3's `$4B134`, `$4B1C6`, `$4B1D8`, `$57380`, `$57388`,
`$573A0` and `$57914`. Measured ([internals](internals.md#hot-code-plan-m1)): the
`a1200-fast` walks at 100 frames (84 without), the `a1200-030` reaches the gate's 125
(106), and nothing loses.

**M2. Lookup tables** ✓ (bit 6, `_hotdata`, `_table60000`, `_table64000`). `$60000..$66104` is identical at the same address. Make a
new list of the table-base loads by scanning Damocles' code. Six of Mercenary 3's 77
loads are in Mercenary 3-only code. Measured ([internals](internals.md#lookup-tables-plan-m2)): 82 loads; the
`a1200-fast` walks at 105 frames (100 without), the `a1200-040` at 136 (125, its first
presentation frames on foot), and nothing loses.

**R1. Span interiors** ✓ (bit 7, `_patchspans`, `_SPAN`). The fill variants at `$45ADC` + colour × `$B6` are
byte-identical, so Mercenary 3's code applies as it is, on the 68000 too. This is the one
speed step that also helps the A500 (4.00 → 4.10 fps in Mercenary 3). Measured ([internals](internals.md#span-interiors-plan-r1)): the A500 walks at 46
frames (45), the `a1200-040` at 141 (136); the 68030 keeps the native loop, which its
opening drew faster.

**F4. Log conversion with `bfffo`** ✓ (bit 19, `log-f4.i`). The conversion at `$4B1D4` is
byte-identical, so `log-f4.i` applies as it is. Port `log_harness.py` and rerun its
check for every input. Measured ([internals](internals.md#log-conversion-with-bfffo-plan-f4)): the
`a1200-040` walks at 154 frames (141), the `a1200-fast` at 105 (100).

**S3 and F2. The renderer in fast memory** ✓ (bits 9 and 17, `_hotrenderer`, `_rendermap`,
`tools/relocation.py`). Port `relocation.py`. Map the
ranges with `tools/m3map.py` and confirm each block's ends, for example `$4E244..$4FC42`
(`$170` longer than Mercenary 3's), `$52B84..$53D20`, `$56D8E..$57D66`, the room path
`$5A972..$5AB6C`, the clear `$59DB8..$59FAC`, camera `$58FFC..$59430` (`$1A2` shorter)
and the line plotters `$94DC..$B23C`. Leave out Mercenary 3's movement helpers
(traffic). On the 68020 and 68030 the copies use the 68040 indirect-call form at the
self-modified sites. Regenerate `renderer-relocs.i` and `renderer-f2.i`. Measured
([internals](internals.md#the-renderer-in-fast-memory-plan-s3-and-f2)): the `a1200-030`'s opening
3,321 → 4,664 frames, the `a1200-040`'s 3,594 → 4,138; the walk reaches the gate's 125 on
the `a1200-fast`. Damocles has no counterpart of Mercenary 3's scrolling text, and four
`lea $B22E` stay in chip as Mercenary 3's `lea $97DC` did.

**F3. Renderer data** ✓ (bit 18, `_f3data`). The projection state `$42C04..$42C75`, the masks
`$49880..$49B33` and the rows `$43080..$4318F` sit at the same addresses. Regenerate the
operand list (`data-f3.i`). Measured ([internals](internals.md#the-renderers-data-in-fast-memory-plan-f3)):
194 operands; the `a1200-030`'s opening 4,664 → 4,832 frames, the `a1200-040`'s walk
184 → 198.

**S4. Staging bitmap** ✓ (bit 10, `_stageinit`, `_stageclear`, `_stagepublish`). Draw the 3D view into fast memory and copy its 136 rows
to the chip back buffer before publishing: back-buffer pointer `$42C00`, clear `$59DB8`.
Measured ([internals](internals.md#the-view-staged-in-fast-memory-plan-s4)): the
`a1200-030`'s opening 4,832 → 5,454 frames, the `a1200-040`'s walk 198 → 248.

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
- [x] B1 [x] B2 [x] B3 [x] B4
- [x] L1
- [x] P1 [ ] P2 [x] P3 [x] P4 [ ] P5
- [x] M1 [x] M2 [x] R1 [x] F4 [x] S3/F2 [x] F3 [x] S4 [ ] F5 [ ] R4 [ ] F6
- [ ] X1
