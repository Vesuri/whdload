# Epic

Ocean's Epic (1992) as JOTD's WHDLoad slave 2.0, brought in unchanged; no improvement work
has been done yet. The slave is JOTD's 2.0 (31.10.2022), on Graham's 1.x (1999) as Wepl
resourced it (2008), all credited in the ReadMe and the source header. Its source is kept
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

The slave source is `src/EpicHD.s`, built twice (`Epic`, and `Epic1MB` with `ONEMEG_CHIP`);
`src/Epic_kick_HD.s` is JOTD's kickemu debug slave for the HD release, shipped as source
only and not built. There is no `tools/` yet: `make serve` and `make server` drive the game.
