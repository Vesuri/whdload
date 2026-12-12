# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins the three archives in `tmp/archives/`; `make unpack` installs them. The
two Retroplay archives are user-supplied (the root `try/`), not downloaded.

| Archive | Unpacks to | Release |
|---|---|---|
| `Epic.lha` (whdload.de) | `tmp/game/EpicInstall` | the install package: both slaves, README, manual, solution, the DIC install scripts, `source/` |
| `Epic_v2.0_1819.lha` | `tmp/game/Epic` | the 3-disk release (SPS 1819): `data/Disk.1`-`3`, and the mission disk as the file `data/mission` |
| `Epic_v2.0_1MB_1820.lha` | `tmp/game/Epic1MB` | the HD-installable release (SPS 1820): the game's files in `data/`, `EPIC` the program |

Each Retroplay archive carries the matching slave of the install package (`Epic.slave`,
`Epic_1MB.slave`) under its drawer's name, and the same README. High scores are saved as
`data/Epic.hi`.

## Variants and machines

| Variant | Slave | Memory | `SETUP` | `SETUPS` |
|---|---|---|---|---|
| `Epic` | `Epic.Slave` | 512 KB chip, 512 KB ExpMem | `a500-1.5m` | `a500-1.5m a1200` |
| `Epic1MB` | `Epic1MB.Slave` (`ONEMEG_CHIP`) | 768 KB chip, 512 KB ExpMem | `custom`: an A500+ (68000, ECS) with 1 MB chip and 1 MB fast | `custom a1200` |

`Epic` plays the mission disk with `CUSTOM1=1` (`ws_config`: "select mission disk").

## The build against the shipped slaves

With the shipped date string both builds are byte-identical to the shipped slaves. Without
it, the info text says `Version 2.0` with no date, 24 bytes shorter (`release/slaves.sha256`
records ours):

```sh
printf '(31-oct-2022  18:18:32)' > tmp/datetime
make build BUILD=shipped VASM_EXTRA="-DDATETIME -Itmp"
cmp tmp/build/shipped/Epic.Slave tmp/game/Epic/Epic.Slave
cmp tmp/build/shipped/Epic1MB.Slave tmp/game/Epic1MB/Epic1MB.Slave
```

## Running

`Epic` on `a500-1.5m` and the `a1200`, and `Epic1MB` on its custom A500+, reach the login
console ("Federation data console T-7": name, callsign, entry code) within 40 s under
`WARP=1`, after the intro. `Epic` with `CUSTOM1=1` (the mission disk) is in a flight scene
by then.

```sh
make serve VARIANT=Epic1MB INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 40'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.0. The entry codes are in the slave's info text and
the install package's `Solution`.
