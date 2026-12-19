# Epic

Ocean's Epic (1992) from JOTD's WHDLoad slave 2.0 (31.10.2022), on Graham's 1.x (1999)
as Wepl resourced it (2008), all credited in the ReadMe. The original source is kept
in JOTD's whdload_slaves (`E/Epic/usr` at b6abf976), so game.conf `AUTHOR` is JOTD and
`UPSTREAM` that path.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, variants, machines, the build against the shipped slaves |
| `docs/internals.md` | the releases, how each loads, memory, the slave's patch lists |
| `docs/timing.md` | measured scene cadences, frame-dependent motion, code offsets, timing observers and remaining cadence decisions |
| `docs/presentation-plan.md` | P1–P7 implementation, validation and release coverage |

The slave source is `src/EpicHD.s`, built twice (`Epic`, and `Epic1MB` with `HD_SLAVE`);
`src/Epic_kick_HD.s` is JOTD's kickemu debug slave for the HD release, shipped as source
only and not built. `make serve` and `make server` drive the game. `tools/timing.py` reads
native flight and opening state, counts routine entries in instruction captures and
reports authored steps in decrunched motion scripts. See `docs/timing.md`.
