# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins three archives, all installed by `make unpack`:

| Archive | Drawer under `tmp/game/` | What |
|---|---|---|
| `Mercenary2.lha` | `Mercenary2-install` | Graham's v1.3 install package from whdload.de: the slave, the Install script (RawDIC with `Mercenary2.islave`, saved games with `Mercenary2save.islave`), the ReadMe; no source. `make dist` repacks it |
| `Damocles_v1.3_0643.lha` | `Damocles` | the Retroplay install: `Disk.1` (485376 bytes) and the same slave; variant `Damocles` |
| `Damocles_v1.3_NTSC_1192.lha` | `DamoclesNTSC` | the Retroplay NTSC install: a different `Disk.1` of the same size and the same slave; variant `DamoclesNTSC` (boots with `NTSC=1`) |

The three slaves are the same file (SHA-256
`315acd5f21d3651c812e994de1442e7df23e3826454664a559bfedc74434396e`, 1204 bytes). The two
`Disk.1` images differ in about 11600 bytes, most of them at image offsets $6d000-$71fff
(inside the game image), a few in the title picture; the slave's patches suit both, and
both boot into the game. What the differences are has not been looked at.

## The build

The v1.3 slave shipped without source. `src/Damocles.s` is a reconstruction from its
disassembly that builds it byte for byte (commit "Reconstruct the Damocles slave source"):
the labels and comments are new, the instructions are the slave's. It needs `-no-opt` (it
keeps `move.l #1,d0`); the slave has no relocations. Both variants build the same bytes
(`release/slaves.sha256`).

## Driving it

`make serve WARP=1 WINDOW=none INSTANCE=<name> &`, then `make server INSTANCE=<name> CMD=...`
once the log says `serving on` (a few seconds). `wait 20` reaches the game: the title
picture shows for 128 frames (or until a button), then the game starts on Eris with its
dashboard. No harness yet.
