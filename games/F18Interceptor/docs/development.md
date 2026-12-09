# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them:

| Archive | Unpacks to | What |
|---|---|---|
| `F-18Interceptor.lha` (whdload.de) | `tmp/game/F-18InterceptorInstall` | the install package: 2.0 slave, ReadMe, icons, `source/` |
| `FA18Interceptor_v2.0_0119.lha` (Retroplay) | `tmp/game/FA18Interceptor` | the installed game: the same slave as `FA18Interceptor.slave`, files in `data/` |

Both archives carry the same slave (6576 bytes) and the same ReadMe. The game is one
executable, `data/F-18 Interceptor` (331232 bytes, 185 hunks), with its pictures in `pix/`
and texts in `text/`.

## The build against the shipped slave

The build is not byte-identical to the shipped slave: ours is 120 bytes longer (6696 bytes
with the shipped date string, 6648 without, against 6576). The difference is the
`kick13.s` from the WHDLoad 20.1 developer package, where JOTD's build used an older copy.
Everything from `slv_CurrentDir` to the end is JOTD's (his code, `pl_main`, the strings,
`ReadJoypad.s`), and there the two are identical except for three PC-relative displacements
into the KickEmu part, each 120 bytes further back. The slave header fields are equal except
the offsets of the name, copyright, info, config and Kickstart name strings, each moved by
the same 120 bytes. With the shipped date string:

```sh
printf '(11-jun-2022  21:50:54)' > tmp/datetime
make build BUILD=shipped VASM_EXTRA="-DDATETIME -Itmp"
```

Without it, `$VER` and the info text say `2.0` with no date (`release/slaves.sha256` records
that build).

Traps:

- The source includes `ReadJoyPad.s`; the file is `ReadJoypad.s`. That works only on a
  case-insensitive file system, such as macOS's default one.
- `IFD BARFLY` blocks (`OUTPUT`, `BOPT`, `DOSCMD "WDate >T:date"`) are skipped by vasm;
  `INCDIR Include:` is harmless, the build passes the include paths.

## Running

`SETUP=a500-1.5m` (the default) and `a1200` (`SETUPS`). Both reach the credits screen
("PRESS ANY KEY") within 15 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 15'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.0. `WHD_ARGS=BUTTONWAIT` holds the intro picture;
`CUSTOM3=1` disables the speed regulation ([internals.md](internals.md)).
