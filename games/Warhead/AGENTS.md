# Warhead

Glyn Williams' Warhead (1989) as Wepl's WHDLoad slave 1.4, brought in unchanged; no
improvement work has been done yet. The slave is by Wepl (22.03.1997, reworked 28.07.1999,
1.4 13.09.2006), credited in the ReadMe and the source header, which names FoamBrick as the
original's supplier. Neither JOTD's nor StingRay's repository holds it; its source is the
whdload.de install package's (game.conf `AUTHOR`, `UPSTREAM`).
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, the build against the shipped slave, traps |
| `docs/internals.md` | how it loads, memory, every slave patch |

The slave source is `src/warhead.asm`. `tools/warhead.py` drives the game: the built-in
server commands plus keys, mouse and fields ([development.md](docs/development.md#running)).
