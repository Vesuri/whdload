# RoboCop 3

Ocean's RoboCop 3 (1992) as Mr.Larmer/Wanted Team's WHDLoad slave 1.3, brought in unchanged;
no improvement work has been done yet. The slave is Mr.Larmer's (1.3, 14.07.1999), credited
in the ReadMe; no source was published, so `src/RoboCop3.s` is a reconstruction that
rebuilds it byte for byte (game.conf `AUTHOR`, `UPSTREAM="none"`).
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, variants, the machine, the reconstruction |
| `docs/internals.md` | how it loads, memory, every slave patch |

The slave source is `src/RoboCop3.s`. There is no `tools/` yet: `make serve` and
`make server` drive the game.
