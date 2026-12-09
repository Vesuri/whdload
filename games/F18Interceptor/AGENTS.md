# F/A-18 Interceptor

Intellisoft/Electronic Arts' F/A-18 Interceptor (1988) as JOTD's WHDLoad slave 2.0, brought
in unchanged; no improvement work has been done yet. The slave is by JOTD (1.0, 2001, to 2.0,
11.06.2022; 2.0's speed regulation fix is paraj's), credited in the ReadMe and the source
header. Its source is kept in JOTD's whdload_slaves (`F/F-18Interceptor/usr` at b6abf976), so
game.conf `AUTHOR` is JOTD and `UPSTREAM` that path.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, the build against the shipped slave, traps |
| `docs/internals.md` | how it loads, memory, every slave patch, speed regulation |

The slave source is `src/` (`F-18InterceptorHD.s` with `ReadJoypad.s`). There is no `tools/`
yet: `make serve` and `make server` drive the game.
