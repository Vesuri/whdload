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
once the log says `serving on` (a few seconds). The title picture shows for 128 frames
(or until a button). The game then starts with its opening, a recorded autopilot flight
from the Gamma system to Eris that lands at the Capital City spaceport. On the A500 the
player walks from somewhere between fields 5,800 and 7,000. `wait N` runs N seconds,
`stop` and `cont` pause and resume, `shot FILE` takes a screenshot, and `gdb 'x/1xh 0x7a0c'`
reads a word (the replay flag here; `0x7ae8` passes, `0x516cc` fields, `0x7a8e` the mode).
There is no harness yet (plan D1).

## Mercenary 3 address map

`tools/m3map.py` aligns this game's image with Mercenary 3's. Every plan step uses it to
find the Damocles counterparts of the Mercenary 3 slave's sites ([comparison](comparison.md)).
It reads both installed `Disk.1` images, checking their SHA-256: this game's, and
`games/Mercenary3`'s, which needs `make unpack` there. It also reads Mercenary 3's `src/`.

```sh
. ../../common/env.sh
python3 tools/m3map.py build          # tmp/m3map/ (a few seconds)
python3 tools/m3map.py check          # the 20 anchors: the Damocles slave's own patch sites
python3 tools/m3map.py map 5a7a8 d:5e840 7122   # M3 chip address, d: for an M3 Disk.1 offset
python3 tools/m3map.py rmap 599d0     # Damocles chip address back to M3
python3 tools/m3map.py list 5a390 10  # the paired listing around an M3 address
python3 tools/m3map.py sites _presentgate        # every address one M3 slave label names
```

`map` says how it found each address: `code` (the paired instruction, with how many of
the next six are paired and byte-identical), `branch-target` or `operand` (votes from the
paired code), or `identical-run`. Variables and data map only through operands and
identical runs. The disassembly is a linear sweep, which can lose the instruction
boundary after data (as at Mercenary 3 `$56C6C`). Confirm a site with `list` before
patching it.
