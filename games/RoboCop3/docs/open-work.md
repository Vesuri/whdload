# Open work

The 1.4b slave fixes fast-CPU failures in the Gyropack Trials renderer linker,
the Mediabreak abort path and the Police Strike hardware probe. The measurements
and remaining timing work are in [arcade-performance.md](arcade-performance.md).

## Remaining work

1. **Frame rate on fast CPUs.** Pictures up to the display rate over the
   original world pace, step by step in the [frame-rate plan](presentation-plan.md).
   The `VERIFY` build has the replays, fixed cadences, input history and
   interpolated previews for all four engines. None of it is in the release yet.

   | Steps | Status |
   |---|---|
   | S1 Police Strike 68060 fixes in the release | next |
   | S2 header and `CUSTOM1`, S3 cadence, S4 frame-cost profiler | pending |
   | T1–T9 corridor | pending; previews, Fast RAM gameplay raster and overdue steps exist in `VERIFY` |
   | P1–P6 Police Strike, G1–G6 Gyropack Trials, A1–A5 duel | pending; previews and pen equivalents exist in `VERIFY` |
   | R3 accelerator hardware | needs physical hardware |

2. **Hardware gameplay and the long arcade routes** are pending beyond the
   opening replays.
