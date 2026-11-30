# Open work

Goal (user, 30.11.2026, "the goal is the same" as Mercenary 3): separate the world
simulation from the drawing. The world runs at a constant rate, and the renderer draws as
many frames as it can, interpolating between the logic passes. Everything that can moves
to fast memory when it is fitted, and everything works with all caches on. The way there
is to transplant the Mercenary 3 2.0b work ([plan](plan.md)).

The slave is Graham's v1.3, reconstructed and rebuilt byte for byte. Both variants boot
into the game on the a500 and the a1200. The [comparison](comparison.md) with Mercenary 3
is done, and `tools/m3map.py` maps Mercenary 3's patch sites onto Damocles (plan D0). The
harness runs the opening and walk routes (D1), and the baseline is measured (D2, in
[internals](internals.md#baseline-plan-d2-the-shipped-slave)). Next is B1, the performance slave.

## Findings that shape the work

- **One engine.** 88% of Mercenary 3's instructions in its main code pair with Damocles'
  in the same order, and 79% are byte-identical. The rest mostly name the same variable at
  a shifted address. The numeric helpers, span fills, mask tables, renderer state and
  lookup tables are byte-identical at the same addresses. All 20 of the Damocles slave's
  own patch sites map from the Mercenary 3 slave's.
- **The same game time.** The tick loop (fields clamped to 4..8), the publication (VERTB
  wait, pass counter, elapsed fields) and the modes are Mercenary 3's, instruction for
  instruction. As there, the world runs in real time only between 6.25 and 12.5 fps and
  runs fast above it, so native 4-field passes (12.5 Hz PAL, 15 Hz NTSC) are the gate.
- **The opening is a replay.** The game starts with a 601-frame intro (its own loop at
  `$50BAE`, Damocles-only code, one frame per field at most), then a recorded autopilot
  flight to Eris and a landing at the spaceport (1,209 passes: 220 in space, 987 in
  surface flight), on the same mechanism as Mercenary 3's passenger flights. It is the
  same pass for pass on the A500 and the a1200-fast and lands at pass 1,811, but at field
  6,896 on the A500 and 4,131 on the a1200-fast, so the clock reads 1,632 game seconds
  more at the landing on the A500 (the clock runs on the interrupt at one game second a
  second, faster in space). The game ignores keys and the joystick until it lands. Mercenary 3's replay faults (pass lengths, the space scene's nearest-body
  search, the interpolation range) and its replay pacing apply here from the first logic
  step, and the replay comparison is a routine check.
- **What does not carry over**: bit 0 (Graham's Damocles slave doesn't patch the DMA
  enable or the palette copy, so there is no `_dmaon` defect) and P9 (Damocles has no
  traffic). Mercenary 3's F1, R2 and R3 were not retained there, so they are not ported.
- **What needs adapting**: the main-loop head has no `jsr` to redirect (a six-byte
  patch over two instructions instead); the render scratch has 256-entry arrays up to
  `$5F3F` (Mercenary 3: 150 entries up to `$4080`), so the restore set and F5's
  translation are regenerated, not mapped; there are four supervisor-stack setups, not
  three; and the line plotters differ, so their relocation tables are regenerated.
- **Defects in the shipped slave and the game**: the polygon clipper's self-modified limit
  (`$4F316`), which Mercenary 3 found missing the ground on a cached 68040/060, is left
  alone by the shipped slave, and so are the line octant swap `$53CB0` and two sites only
  a static sweep finds (D2). The CPU-timed delay loop at `$50A24` (45 fields on the A500, 2
  on the 68040, under one on the 030; shown when a vehicle hits the ground) is unpatched;
  Mercenary 3's shipped slave patches the same loop.
- **The 68040 runs the world fast** already with the shipped slave: its passes are shorter
  than 4 fields, so it walks 400 units a second against the native 300 (D2).

## Decisions

- Confirmed by the user (30.11.2026), inherited from Mercenary 3: native
  4-field logic passes, presentation frames on a delayed interpolation timeline, the
  speed work in fast memory, all caches supported, no triple buffering. Off keeps the
  original game's behaviour, with fixes for defects on in both settings.
- Confirmed by the user (30.11.2026). The release control follows Mercenary 3: one **Enhanced framerate** checkbox
  (`Custom5`, `C5:B:` in `ws_config`), on by default in the installed icon. This is not
  the `Custom1`-toggle-plus-tick-rate layout of the later games, because Damocles'
  logic rate is the game's own 4-field minimum.
- Work quickly (user, 30.11.2026): patches whose code is byte-identical to Mercenary 3's
  are ported together and checked together, not one by one (plan, "How to work").

## To investigate before deciding

- **Opening pacing** (L1). The user (30.11.2026): use whatever makes sense for the game.
  Measure how the opening's messages, landing and clock depend on the pace (the A500
  flies at 3.3 fields a pass in space and 5.6 in surface flight; the a1200-fast at 2.1
  and 3.1), and choose the pace from that.
- **Enclosed rooms** (P1). In Mercenary 3, while the room word (`$71CC`, here `$7B34`) is
  not negative, the slave draws no presentation frames: only the native frame of each
  logic pass is shown, so rooms drop to 12.5 fps. Skipped with it are the staging bitmap,
  object, door and player interpolation (`_presentgate`, `_present`, `_stageclear`,
  `_stagepublish`, `_objectdraw`, `_doorstage`, `_interpolateplayer`). The user
  (30.11.2026): investigate why first; if it is a bug in Mercenary 3, fix it there too.

## To investigate

- B2's missing ground did not reproduce at the spaceport on the 68040 with CACHE (D2). The
  self-modifying sites `$53CB0` (line octant swap), `$511F6` and `$53872` have no cache
  handling in the shipped slave; `$53CB0` is Mercenary 3's `$54B9C`, unhandled there too.

- The save message stays on screen ("PRESS RETURN WHEN READY" after HELP, F1, a digit and
  Return), as in Mercenary 3: seen with the shipped slave on the a1200-fast, so it is not
  the enhancements. Whether it is the game's own behaviour is open. The save file appears
  when WHDLoad quits (its write cache), as in Mercenary 3.
- What the NTSC `Disk.1`'s data differences are beyond the two timing constants
  ([comparison](comparison.md#the-frame-loop-and-game-time)).

A first release needs a dated `$VER`, a ReadMe entry and the icon tooltype (plan X1).
