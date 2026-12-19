# RoboCop 3

Ocean's RoboCop 3 (1992), based on Mr.Larmer/Wanted Team's WHDLoad slave 1.3
(14.07.1999), credited in the ReadMe. The source was reconstructed from the
published slave and now includes fast-CPU compatibility fixes.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, variants, the machine, the reconstruction |
| `docs/internals.md` | how it loads, memory, every slave patch |
| `docs/arcade-performance.md` | arcade clocks, display cadence, blitter waits and Fast RAM |
| `docs/presentation-plan.md` | implementation order and checks for independent game time and smoother rendering |

The slave source is `src/RoboCop3.s`. Use `tools/corridor_route.py` for
OCP Tower and Crazed Punks, and `tools/arcade_route.py` for the driving,
flight and duel opening replays. Use `make serve` and `make server` for manual control.
