# F-29 Retaliator

Ocean's F-29 Retaliator (1989) as DJ Mike's WHDLoad slave 2.0 with a real-time speed
option added (the enhanced framerate on a 68020 or better, a cap on the 68000). The slave is by DJ Mike (2.0, 20.11.2025, a rewrite)
and Dark Angel (1.0 and 1.1, 1999), credited in the ReadMe and the source header. Neither
JOTD's nor StingRay's repository holds it; its source is the whdload.de install package's
(game.conf `AUTHOR`, `UPSTREAM`).
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | where the work stands and the ordered next items |
| `docs/development.md` | what differs from the shared workflow: inputs, variants, the build against the shipped slave, traps |
| `docs/internals.md` | the releases, how it loads, memory, every slave patch, the real-time speed |

The slave source is `src/F29Retaliator.asm`; `src/F29Retaliator.islave.asm` is the RawDIC
imager, not assembled here (it includes the package's `drawfix*.bin`, which are not in git).
`make serve` and `make server` drive the game; `tools/census.py` replays the flight main loop
in Unicorn from a dump and lists what each call writes ([internals.md](docs/internals.md)).
