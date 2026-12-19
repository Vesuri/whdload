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

### Frame-cost profiles

Use a dedicated instance of the cycle-exact 50 MHz 68030 profiler. The
indirect UAE board lets it use the data cache with the directory drives.
Use `VARIANT=Epic1MB` for HD and omit `CUSTOM1=1` for the main game.

```sh
. ../../common/env.sh
make serve INSTANCE=framecost BUILD=release SETUP=a1200-fast FSUAE="$FSUAE_APROF" \
  EXTRA_ARGS='--cpu=68EC030 --uae_cpu_frequency=50000000 --uae_cpu_data_cache=true --uae_uaeboard=full+indirect' \
  WHD_ARGS='DCACHE CUSTOM1=1' DETERMINISTIC=1 WARP=1 JOY0=none WINDOW=none &
# Advance through the briefing with Backspace and stop in the front cockpit.
INSTANCE=framecost python3 tools/timing.py frames --version mission --fields 250 \
  --scanout 24 --out tmp/analysis/framecost.json --profile tmp/analysis/framecost.aprof
make server INSTANCE=framecost CMD=quit
```

`frames` locates the loaded slave through the installed patch and checks its
`WHDLOADS` header and hook against the vasm listing. Pass `--listing` for a
different build. It prints flat PC costs for an exact field window and can
save JSON and raw APROF data under `tmp/`. Milliseconds come from the emulated
colour clock. The table accounts for the whole window, including profiler
gaps, per scheduled swap. The two indirect Chip-access rows estimate the
kind of access from the instruction at each native PC. The separately reported
Chip-bus total comes directly from APROF. APROF requires a cycle-exact core
without an MMU. Its 040/060 instruction and Chip-bus measurements do not model
those CPUs' cache costs.

The swap-wait row measures the VBlank poll that protects the old front buffer
and its copper list. With a 2.1b or S1 listing it measures the poll immediately
after the swap. The swap counter records publication in the field where the
copper request is made. The visible picture begins on the next field.

`--scanout [N]` follows the APROF capture with a separate window because the
instruction tracer used to capture pixels can affect cycle-exact execution.
That window reports its swaps, the distribution of swap counts per field and
the number of changes between consecutive scanouts. Flight profiles also report
early starts in the swap gap (S3 onward), late ticks, clock rebases and dropped
keyboard releases. The opening counter covers the hooked presentation path
and excludes fallback swaps on cast changes.
Both windows leave the CPU stopped. Keep each capture inside one view or movie shot.

| Route | Capture point |
|---|---|
| Mission disk | First flight, front cockpit, then F6. Wait for the view to settle after selecting it. |
| Disk v2 | Mission 1 over terrain, front cockpit, then F6. Use `--version v2`. |
| HD CEPHEUS | Enter `CEPHEUS` as the access code and stop in the front cockpit with seven live contacts. Use `--version hd`. |
| HD AURIGA | Enter `AURIGA`, then select the external camera following the live target with F10. Boot with `QUITKEY=93` so the game receives F10. The capture should report external view 7 and a selected target. |
| Disk v2 opening and launch | Stop early in the named clip and use `--scene A_1.ANI` or `--scene PLAU_IN.ANI`. Use a shorter window for the launch tunnel so the capture ends before the next clip. |

### World tick profiles

Use the same cycle-exact 030 setup and stop in a settled flight view. Use a
current vasm listing, which includes the phase symbols. The two added symbols
assemble to the same release slave bytes.

```sh
INSTANCE=framecost python3 tools/ticks.py --version mission --samples 12 \
  --out tmp/analysis/world-tick.json
```

The observer starts at the recurring native flight-loop entry and stops at
the entry to independent presentation. Temporary breakpoints put each phase
in a separate APROF interval. The native VBlank clock and APROF vsync count
record field crossings. The tool requires one detached tick and zero screen
swaps inside each measured interval. Tick costs include any wait for swap
retirement. The deadline wait and the subsequent input and actor preparation
fall before the loop entry. Use `--listing` when profiling a different build.

`--writes` also replays one tick that stayed within a field from its live
registers and Chip and Fast RAM. Use the verification build with `CUSTOM3=3`
in a settled view so the tick can run outside the swap gap. Unicorn records
CPU stores and later phase reads on the same path. The replay checks every written non-stack RAM byte
against live RAM at the end of the tick and reports any other changed bytes
separately. It also records blitter launch instructions and their programmed
destinations. The custom chips are idle in replay, and Epic’s cache-flush trap
flushes the Unicorn translations. Timing comes from the live profile. Compare
the live Chip RAM changes to study DMA writes.

For the guided-weapon scan on CEPHEUS, stay in the front cockpit. Press keypad
Enter to replenish weapons, then press Return until the native weapon index at
A4 + `$1058` is 9. For the active-effect sample, a temporary HD diagnostic
invoked the native constructor at hunk offset `$131b4` once on field 210, with
the player position in D0–D2 and 1,500 added to Z. The seven measured ticks
began at field 216 and included the effect’s retirement.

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
