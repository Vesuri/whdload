# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them:

| Archive | Unpacks to | What |
|---|---|---|
| `Warhead.lha` (whdload.de) | `tmp/game/Warhead Install` | the install package: the 1.4 slave, its source in `src/`, ReadMe, docs, icons; its `Install` images the disk with DIC |
| `Warhead_v1.4_1340.lha` (Retroplay) | `tmp/game/Warhead` | the installed game: the same slave and ReadMe, and the disk image `Disk.1` (901120 bytes) |

## The build against the shipped slave

The build is not byte-identical to the shipped slave: ours is 692 bytes against 672. It is
equivalent. The slave header (up to `_start`, `$74`) and the strings match; both patch lists
decode to the same entries (`python3 -m amigaxdev.patchlist SLAVE OFFSET`, at `$9e` and
`$120` in ours, `$a0` and `$124` in the shipped one), only the routine offsets moved; and the
code differs only in:

- `BLITWAIT` (`_bw`): WHDLoad 20.1's `whdmacros.i` has the 03.09.07 version, which skips the
  loop when the blitter is already done and reads the CIA four times per poll rather than
  twice: 22 bytes longer.
- `lea 0,a1` is assembled `suba.l a1,a1` (2 bytes shorter, twice), and `cmp.w`/`sub.w` with
  an immediate keep their encoding where Barfly used `cmpi.w`/`subi.w`;
- a trailing `nop` pads the hunk (2 bytes); 22 + 2 - 4 is the 20-byte difference.

Edits for vasm, each commented in place in `src/warhead.asm`: Barfly's `DOSCMD "WDate
>T:date"` is under `IFD BARFLY`, and the version string's `INCBIN "T:date"` is under `IFD
BARFLY` with a `datetime` file under `IFD DATETIME` beside it. Without either, `slv_info`
says `Version 1.4 ` with no date (`release/slaves.sha256` records that build). With the
shipped date:

```sh
printf '(14.09.2006)' > tmp/datetime
make build BUILD=shipped VASM_EXTRA="-DDATETIME -Itmp"
```

Traps:

- The source references its own labels absolutely (`lea .pl,a0`, `cmp.b (_keydebug),d0`),
  which Barfly's optimiser made PC-relative. vasm does the same only with its optimisations
  on, so `VASM_FLAGS` has no `-devpac`; `-devpac` with `-pic` fails with "relocation not
  allowed", and Devpac's `OPT a+` gives a 752-byte slave.
- The slave has no `$VER`; `ws_Version` is 10.

## Running

`SETUP=a500` (the default) and `a1200` (`SETUPS`). Both reach the intro, "Project Warhead
Pilot's Notes", within 15 s under `WARP=1`:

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

Keys go out with gaps of a few fields. The screens advance at different speeds on
different machines, so check with a `shot` before relying on a step.

`SLAVE=original` boots the shipped 1.4. Saved games go to `save/game.<n>` in the game
directory.
