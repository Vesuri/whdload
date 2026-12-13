# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins both archives in `tmp/archives/`; `make unpack` installs them. The
Retroplay archive is user-supplied (the root `try/`), not downloaded.

| Archive | Unpacks to | What |
|---|---|---|
| `JimmyWhitesWhirlwindSnooke.lha` (whdload.de) | `tmp/game/JimmyWhiteSnookerInstall` | the install package: slave, imagers, ReadMe, icons, `source/` |
| `JimmyWhitesWhirlwindSnooker_v2.2_2466.lha` | `tmp/game/JimmyWhitesSnooker` | the installed game (SPS 2466, the slave's version 2, Beau Jolly): `data/Main` (RNC-packed) |

Both carry the same slave (4116 bytes) and ReadMe. Saved games and scores go to
`data/SaveDat.6CA` and `data/SaveDat.6B4`.

## The SaveDat files

The slave includes `SaveDat.6CA.RNC` and `SaveDat.6B4.RNC`: the game's initial saved-game and
score tracks (disk tracks 156 and 158), RNC-packed, which it writes when there is no save
file yet or the player re-initialises one. They are game bytes, so they are not tracked.
`game.sh`'s `game_build` copies them from the unpacked install package
(`tmp/game/JimmyWhiteSnookerInstall/source/`) into the ignored `tmp/include` (`INCLUDES`),
each checked against the SHA-256 in `game.sh`; `make unpack` must have run first.
`release.json` keeps them in the release's source drawer as shipped.

## The build against the shipped slave

With the shipped date string the build is byte-identical to the shipped slave. Without it,
`$VER` and the info text say `2.2` with no date, 48 bytes shorter (`release/slaves.sha256`
records ours):

```sh
printf '(26-jun-2022  16:51:42)' > tmp/datetime
make build BUILD=shipped VASM_EXTRA="-DDATETIME -Itmp"
cmp tmp/build/shipped/JimmyWhitesSnooker.Slave tmp/game/JimmyWhitesSnooker/JimmyWhitesSnooker.slave
```

## Running

`SETUP=a500` (the default) and `a1200` (`SETUPS`). Both reach the title sequence (Jimmy
White's signature, then demonstration shots on the 3D table) within 15 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 15'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 2.2.
