# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them:

| Archive | Unpacks to | What |
|---|---|---|
| `Warhead.lha` (whdload.de) | `tmp/game/Warhead Install` | the install package: the 1.4 slave, its source in `src/`, ReadMe, docs, icons; its `Install` images the disk with DIC |
| `Warhead_v1.4_1340.lha` (Retroplay) | `tmp/game/Warhead` | the installed game: the same slave and ReadMe, and the disk image `Disk.1` (901120 bytes) |

## The build

`src/warhead.asm` is the 2.0b slave (Warhead Enhanced). It started as Wepl's 1.4 source,
built equivalent to the shipped 1.4 slave with two edits for vasm (the import commits in git
show that build and the comparison); `SLAVE=original` still boots the shipped 1.4.
`release/slaves.sha256` records the 2.0b build (`make check`, `make record`).

Traps:

- The source references its own labels absolutely (`lea .pl,a0`, `cmp.b (_keydebug),d0`),
  which Barfly's optimiser made PC-relative. vasm does the same only with its optimisations
  on, so `VASM_FLAGS` has no `-devpac`; `-devpac` with `-pic` fails with "relocation not
  allowed", and Devpac's `OPT a+` gives a 752-byte slave.
- The slave has no `$VER`; `ws_Version` is 10.

## Running

`SETUP=a500` (the default), `a1200`, `a1200-030` and `a1200-040` (`SETUPS`). All reach the
intro, "Project Warhead Pilot's Notes", within 15 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 15'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`tools/warhead.py` adds input to the built-in commands: `key NAME...` (tapped one after another),
`mouse DX DY`, `click [right]` and `fields N`. Each stops the CPU, runs fields between the
events and resumes. The route into space:

```sh
T() { INSTANCE=x python3 tools/warhead.py "$@"; }
INSTANCE=x WARP=1 WINDOW=none python3 tools/warhead.py serve &
T wait 12                     # intro: "Project Warhead Pilot's Notes"
T key return; T key esc       # next page, leave the notes for the ship title
T key return                  # GAME CONTROL; the pointer starts below [Proceed with game]
T mouse -5 -13; T click
T key m f l                   # cockpit: messages, forward view, launch (docked)
T key m f l; T wait 10        # read the orders, launch again; out in space, no gantry
T key m f; T mouse 40 10      # read the message, look forward, start rotating
T profile 50 tmp/profiles/a.bin   # at most 100 fields per capture
```

`route [SHOT|PREFIX-]` runs those steps in fields, not seconds, and ends stopped in space
(with `PREFIX-`, a screenshot after every step). `tools/bench.sh SETUP [WHD_ARGS...]` boots one
setup in its own instance, runs the route and prints `fps` over 250 fields; run at most two
at once, and build first (two boots that both build collide). Frame rates come from the
game's own counters: frames at `$74b2` (the buffer swap) and vertical blanks at `$101c` (the
level-3 handler). On the 68000 to 68030, `loops N` counts game-loop passes in a trace and
`waits N` reports each call site of the frame wait with the fields its frames take.

`tools/floppy.sh` boots `Disk.1` without WHDLoad on an A500 with Kickstart 1.3, the
reference for what the slave changes; `tools/floppy.py` serves it with the same commands.

`station` boots to the station close up, the heaviest flight view found (the station route
in [open-work.md](open-work.md#measured)); `dist` lists each object's offset from the player.
`tools/bench.sh` takes `ROUTE=station`, `KEYS=...` (tapped before timing) and `PROFILE=FILE`.
It boots with `BOOT_BREAK=0x175a` (where the slave starts the boot program): without it the
emulator runs on at warp until the route's first command, and the route lands on other
screens when the host is busy. `verify` reads the `VERIFY` test build's comparisons of a
drawn and an undrawn tick (run it on the a1200-030: it needs 1 MB of Fast RAM for ExpMem).

Keys go out with gaps of a few fields. The screens advance at different speeds on
different machines, so check with a `shot` before relying on a step.

`SLAVE=original` boots the shipped 1.4. Saved games go to `save/game.<n>` in the game
directory.
