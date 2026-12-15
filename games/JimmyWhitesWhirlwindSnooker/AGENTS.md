# Jimmy White's Whirlwind Snooker

Archer Maclean's Jimmy White's Whirlwind Snooker (1991, Virgin) as JOTD's WHDLoad slave 2.2
with Enhanced framerate (`src/enhanced.i`), released here as 3.0b. The slave is JOTD's 2.1 and 2.2
(2022) on John Girvin's (Girv, Halibut Software) 1.x (1998) and 2.00 (2004), all credited in
the ReadMe. Its source is kept in JOTD's whdload_slaves (`J/JimmyWhiteSnooker/usr` at
b6abf976), so game.conf `AUTHOR` is JOTD and `UPSTREAM` that path.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, the SaveDat files, the build against the shipped slave |
| `docs/internals.md` | the releases, how it loads, every slave patch, the saves |

The slave source is `src/JimmyWhiteSnookerHD.s` with `src/enhanced.i` and `src/fastcode.i`; `src/JimmyWhiteSnooker.islave.s` and
`src/SaveGame.s` are Girv's RawDIC imagers for the game and its saves, not built.
`game.sh` copies the two `SaveDat` files the slave includes from the install package
([development.md](docs/development.md)). `tools/jws.py` drives the game (to the table, the
camera route, a demo game, aprof captures), `tools/aprof_report.py` reads its captures,
`tools/census.py` counts one frame's memory accesses by region, `tools/framecheck.py`
compares a frame drawn with the slave's drawing patches against the original's, `tools/fastcode.py`
generates `src/fastcode.i` (the 3D view's code copied to Fast RAM), and `tools/demo_run.sh` and
`tools/demo_compare.py` run and compare demo games
([development.md](docs/development.md#driving-and-measuring)).
