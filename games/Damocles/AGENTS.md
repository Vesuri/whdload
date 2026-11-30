# Damocles

Mercenary 2: Damocles (Novagen, 1990) under WHDLoad: a direct slave that loads the game from
the RawDIC image `Disk.1`, shows the title picture, keeps saved games on the hard drive, adds
a quit key and a time trainer, and fixes the game for caches on the 68040 and 68060. The
original slave is by Graham (game.conf `AUTHOR`, `UPSTREAM`). It shipped without source:
`src/original/Damocles.s` is a byte-identical reconstruction, and `src/Damocles.s` the
performance slave built from it. The game shares its engine with
Mercenary 3, and the work transplants `games/Mercenary3`'s enhanced framerate and
fast-memory changes (`docs/plan.md`).
The repository's rules and shared docs are in the root `AGENTS.md` and `docs/index.md`;
this file and `docs/` here hold only what is specific to this game.

Read `docs/open-work.md` first.

| Doc | Read it for |
|---|---|
| `docs/open-work.md` | the goal, decisions, open questions and where the work stands |
| `docs/plan.md` | the steps: what each transplants from Mercenary 3, its Damocles sites and checks |
| `docs/comparison.md` | how Damocles and Mercenary 3 compare: images, game time, slaves, key addresses |
| `docs/development.md` | what differs from the shared workflow: inputs, the build, the address map tool |
| `docs/internals.md` | how it loads, memory, every slave patch, limitations |

The slave source is `src/`; `tools/` is the development harness and never ships (routes,
frame counts, world speed and the opening replay: `docs/development.md`, "The harness").
`tools/m3map.py` maps Mercenary 3 addresses to Damocles (it reads `games/Mercenary3`'s
installed `Disk.1` and `src/`).
