# Open work

Goal (user, 30.11.2026, "the goal is the same" as Mercenary 3): separate the world
simulation from the drawing. The world runs at a constant rate, and the renderer draws as
many frames as it can, interpolating between the logic passes. Everything that can moves
to fast memory when it is fitted, and everything works with all caches on. The way there
is to transplant the Mercenary 3 2.0b work ([plan](plan.md)).

The slave is Graham's v1.3, reconstructed and rebuilt byte for byte. Both variants boot
into the game on the a500 and the a1200. The [comparison](comparison.md) with Mercenary 3
is done, and `tools/m3map.py` maps Mercenary 3's patch sites onto Damocles (plan D0).
Next is D1, the harness.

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
- **The opening is a replay.** The game starts with a recorded autopilot flight to Eris
  and a landing at the spaceport, on the same mechanism as Mercenary 3's passenger
  flights. Mercenary 3's replay faults (pass lengths, the space scene's nearest-body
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
  alone by the shipped slave. The CPU-timed delay loop at `$50A24` (0.8 s on the A500,
  milliseconds on a fast CPU) is unpatched; Mercenary 3's shipped slave patches the same
  loop.

## Decisions

- Inherited from Mercenary 3 (user, 30.11.2026: "The goal is the same"): native
  4-field logic passes, presentation frames on a delayed interpolation timeline, the
  speed work in fast memory, all caches supported, no triple buffering. Off keeps the
  original game's behaviour, with fixes for defects on in both settings.
- The release control follows Mercenary 3: one **Enhanced framerate** checkbox
  (`Custom5`, `C5:B:` in `ws_config`), on by default in the installed icon. This is not
  the `Custom1`-toggle-plus-tick-rate layout of the later games, because Damocles'
  logic rate is the game's own 4-field minimum.

## Open questions (U)

- **Opening pacing** (L1): Mercenary 3 paces replays at 8 fields a pass. Damocles' A500
  opening runs about 5.3 fields a pass in flight. Choose once D2 has measured how its
  messages, landing and clock depend on the pace.
- **Enclosed rooms** (P1): Mercenary 3 draws no presentation frames in rooms, with no
  recorded reason. Unless P1 finds one, draw them here.

## To investigate

- Whether Mercenary 3's open "save message stays on screen" (Benson's "PRESS RETURN WHEN
  READY" after saving) happens here, with the shipped slave first.
- What the NTSC `Disk.1`'s data differences are beyond the two timing constants
  ([comparison](comparison.md#the-frame-loop-and-game-time)).

A first release needs a dated `$VER`, a ReadMe entry and the icon tooltype (plan X1).
