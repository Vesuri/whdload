# Damocles

Mercenary 2: Damocles (Novagen, 1990) under WHDLoad: a direct slave that loads the game from
the RawDIC image `Disk.1`, shows the title picture, keeps saved games on the hard drive, adds
a quit key and a time trainer, and fixes the game for caches on the 68040 and 68060. The
original slave is by Graham (game.conf `AUTHOR`, `UPSTREAM`). It shipped without source:
`src/Damocles.s` is a byte-identical reconstruction. `games/Mercenary3` holds the work on
the sequel.
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, the build, traps |
| `docs/internals.md` | how it loads, memory, every slave patch, limitations |

The slave source is `src/`; `tools/` is the development harness and never ships.
