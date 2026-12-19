# Open work

The 1.4b slave fixes fast-CPU failures in the Gyropack Trials renderer linker,
the Mediabreak abort path and the Police Strike hardware probe. The measurements
and remaining timing work are in [arcade-performance.md](arcade-performance.md).

## Remaining work

1. **Frame rate on fast CPUs.** Pictures up to the display rate, with the
   player's controls on a world step finer than the stock 5 Hz and the game's
   speed and outcomes unchanged. Step by step in the
   [frame-rate plan](presentation-plan.md). The `VERIFY` build has the replays,
   stock-interval cadences, input history and interpolated previews for all
   four engines. None of it is in the release yet.

   | Steps | Status |
   |---|---|
   | S1 Police Strike 68060 fixes in the release | next |
   | S2 header and `CUSTOM1`, S4 frame-cost profiler | pending |
   | S3 finer world step with an equivalence gate | decided; each engine passes the gate in T4, P2, G2 and A2 |
   | T1–T13 corridor | pending; previews, Fast RAM gameplay raster and overdue steps exist in `VERIFY` |
   | P1–P7 Police Strike, G1–G8 Gyropack Trials, A1–A6 duel | pending; previews and pen equivalents exist in `VERIFY` |
   | R3 accelerator hardware | needs physical hardware |

2. **Hardware gameplay and the long arcade routes** are pending beyond the
   opening replays.
