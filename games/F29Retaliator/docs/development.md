# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins the four archives in `tmp/archives/`; `make unpack` installs them. The
three Retroplay archives are user-supplied (the root `try/`), not downloaded.

| Archive | Unpacks to | Release |
|---|---|---|
| `F29Retaliator.lha` (whdload.de) | `tmp/game/F29RetaliatorHD` | the install package: slave, imager, ReadMe, manual, icon, `src/` |
| `F29Retaliator_v2.0_0022.lha` | `tmp/game/F29Retaliator` | the later PAL 2-disk release (SPS 22, "Final master v2.4") |
| `F29Retaliator_v2.0_Early2Disk.lha` | `tmp/game/F29RetaliatorEarly` | the early PAL 2-disk release with the intro and credits ("CBM Demo version 2") |
| `F29Retaliator_v2.0_NTSC.lha` | `tmp/game/F29RetaliatorNTSC` | the US 1-disk release ("Final master v4.0") |

All four carry the same slave (2908 bytes) and ReadMe. The installed files are the imager's
output, RNC-packed: `loader` and `game` (`loader_us`, `game_us` in the US drawer), the data
files `gdata_<hash>`, and the saves `pilot.save` and `highs.save`. A run writes the saves
into `tmp/game/`.

The package's `src/drawfix1.bin` and `drawfix2.bin` are the early release's draw code XOR-ed
against a later release's, which the imager applies. They are game bytes: they stay in the
package (`release.json` keeps them as shipped) and never in `src/`.

## Variants

One slave, three variants that build the same bytes and boot different drawers:
`F29Retaliator` (the default), `F29RetaliatorEarly` and `F29RetaliatorNTSC` (`NTSC=1`). The
slave picks its patch lists from the files it finds ([internals.md](internals.md)).

## The build against the shipped slave

The imported source (the import commit in `git log`) builds byte-identical to the shipped
slave given its date string; 3.0b has changed `src/` since. Without the date the version
string says `(xx.xx.2025)` where the shipped one says `(19-Nov-2025)`: same length, 12 bytes
differ. `release/slaves.sha256` records the current build. vasm cannot open Barfly's
`INCBIN "T:date"` (`-DTDATE`), so check the imported source with a copy:

```sh
mkdir -p tmp/shipped-src
git show 28ca4ef4:./src/F29Retaliator.asm |
  sed 's/"(xx\.xx\.2025)"/"(19-Nov-2025)"/' > tmp/shipped-src/F29Retaliator.asm
. ../../common/env.sh
vasmm68k_mot -m68000 -pic -x -devpac -Fhunkexe -nosym -quiet -I$AMIGA_INCLUDE \
  -I$WHDLOAD/Include -I$WHDLOAD/Src/sources -I$NDK \
  -o tmp/shipped-src/F29Retaliator.slave tmp/shipped-src/F29Retaliator.asm
cmp tmp/shipped-src/F29Retaliator.slave tmp/game/F29Retaliator/F29Retaliator.slave
```

## Running

`SETUP=a500` (the default) and `a1200` (`SETUPS`). Every variant reaches the pilot
enrolment screen ("USAF Enrolment Databank") within 30 s under `WARP=1`, the Ocean and title
pictures passing on their own after 3 s each:

```sh
make serve VARIANT=F29RetaliatorEarly INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 30'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.0. `WHD_ARGS='CUSTOM1=1'` is the real-time speed: the
enhanced framerate on a 68020 or better, a cap on the 68000 ([internals.md](internals.md);
2.0's installer sets `CUSTOM1=4`, its frame delay, which now turns it on).

## Flying and profiling

From the enrolment screen: Return, 1 (theatre), 7 (Mission Control), 4 and 1 (mission 1),
5 (accept) puts the default plane on the runway; `=` (raw `0c`) raises the throttle, and at
full throttle it lifts off unaided. Hold each key longer than a frame: 14 fields covers the
A500's 5–6. The early PAL and US releases play an intro first: send the keys after 3000 and
3600 fields from boot. The early release then asks for the aircraft (click a name panel
with the mouse, `monitor mouse` in steps) and has no mission set: at Mission Control, 3 and
1 choose mission 1, 5 accepts.

Return, 1 (American desert), 6 (Zulu Alert) from the enrolment screen starts in the air,
diving, with an enemy aircraft below to the right: turn right at once and it is at about
heading 330.

The `a1200-040` setup's MMU core records no instructions in `monitor profile`. Profile the
same 68040 with `EXTRA_ARGS='--cpu=68040-NOMMU' FSUAE=$FSUAE_APROF` and
`monitor aprof start`/`stop`: with `CACHE` (instruction cache only) the two match.
Code in ExpMem (the relocated draw code) lies outside aprof's 24-bit window and shows only
in the header's `high` total. Frames are the executions of game offset `$a8c`, once a pass.
