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
| `Epic1MB` | `Epic1MB.Slave` (`HD_SLAVE`) | 512 KB chip, 512 KB ExpMem | `a500-1.5m` | `a500-1.5m a1200` |

`Epic` plays the mission disk with `CUSTOM1=1` (`ws_config`: "select mission disk").
The HD variant keeps the install's `Epic1MB` name and plays the credits music
with 512 KB Chip RAM. The shipped HD slave still requires 768 KB of Chip RAM.

## The shipped slaves

The initial source import builds byte-identically to the shipped slaves with
`DATETIME` set to `(31-oct-2022  18:18:32)`. Use `SLAVE=original` to boot the shipped
copy. `release/slaves.sha256` pins the current Epic Enhanced builds.

## Running

Both current builds run on `a500-1.5m` and `a1200`. The standard game opens
the Federation Data Console T-7 after the intro. Enter a name, callsign and
entry code there. With `CUSTOM1=1`, the mission disk starts in a flight scene.
Use `VARIANT=Epic1MB SLAVE=original` for the shipped HD slave. It defaults to
an A500+ with 1 MB Chip RAM and 1 MB Fast RAM.

```sh
make serve VARIANT=Epic1MB INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 40'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.0. The entry codes are in the slave's info text and
the install package's `Solution`.

## Timing observers

[Timing investigation](timing.md) gives the measured scene windows and code map.
`tools/timing.py flight` and `opening` read the native state through your own
`make serve INSTANCE=...` run. They require an uninterrupted field-clock window and
refuse `default`. `trace` counts routine entries in bounded A500 instruction captures
and rejects empty MMU traces. The observers leave game memory intact.

```sh
make run SETUP=a1200-030 WHD_ARGS=DCACHE
make serve INSTANCE=cockpit SETUP=a1200-030 WHD_ARGS=DCACHE
```

On 68030 and later, disk v2, HD and the mission disk use interpolated cockpit and
cinematic drawing with sampled flight input by default. `CUSTOM2=1` selects native
timing. `CUSTOM3=4` keeps the field pacing and selects native drawing. `CUSTOM3=1`
explicitly enables interpolation on a 68020. In a `VERIFY` build, `CUSTOM3=2`
suppresses independent cockpit pictures and `CUSTOM3=3` allows up to one per
detached tick for matched-state tests.
Read the loaded base for each run, since changes in slave size and startup options
can move it. The verification build can change the PAL flight period with, for
example, `make verify DEFINES_verify='-DVERIFY=1 -DEPIC_FLIGHT_FIELDS=5'`.
Use `flight --scanout` with a short field window to capture successive displayed
pictures. Pair it with `--presentation-stats` to compare pixel changes and swaps.

## Release checks

The 2.1b play-test boots used the slaves extracted from
`EpicEnhanced-2.1b-20261219.lha`, with data from the pinned inputs above.

| FS-UAE setup | Disk v2 | HD |
|---|---|---|
| A500, 512 KB Chip | Native opening skip, first mission flight and F10 exit | Full opening with title music, AURIGA, title music on return and F10 exit |
| Stock A1200 | Paced first mission flight and F10 exit | APUS, title music on return and F10 exit |
| 68030/MMU, DCACHE | Mission disk briefing and paced flight, F10 exit | APUS with WHDLoad `SNOOPAGA`, F10 exit |
| 68040/MMU, DCACHE, 32 MB Zorro III | | CORVUS and F10 exit |
| 68060/MMU, DCACHE, 32 MB Zorro III | | CEPHEUS target selection and fire, 18,000-field deadline, results sequence and WHDLoad exit |

`make verify` and `make check` cover both variants. The installer archive retains the
original install scripts, icons, manual and solution. It contains both updated
slaves, the new ReadMe and the build sources. `make dist` tested and re-extracted
the archive to check its contents. Rebuilding from the archived source reproduced
both slaves byte for byte, using the original Windows makefile's `ONEMEG_CHIP`
define for the HD slave.
