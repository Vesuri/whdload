# Development

Only what differs from the repository's `docs/running.md` and `docs/building.md`.

## Inputs

`inputs.sha256` pins the three archives in `tmp/archives/`; `make unpack` installs them. The
two Retroplay archives are user-supplied (the root `try/`), not downloaded.

| Archive | Unpacks to | What |
|---|---|---|
| `RoboCop3.lha` (whdload.de) | `tmp/game/RoboCop3 Install` | the install package: slave, README, icons, the DIC install script; no source |
| `RoboCop3_v1.3_0979.lha` | `tmp/game/RoboCop3` | the PAL release: `Disk.1` to `Disk.3` |
| `RoboCop3_v1.3_NTSC_0978.lha` | `tmp/game/RoboCop3NTSC` | the NTSC release: `Disk.1` to `Disk.3` |

All three carry the same slave (1068 bytes) and ReadMe. The high scores are written into
`Disk.3` (registered WHDLoad users only). The launcher gives each run its own copy of the disks.

## Variants

One slave, two variants that build the same bytes: `RoboCop3` (the default) and
`RoboCop3NTSC` (`NTSC=1`). The slave aborts with "needs PAL" or "needs NTSC" when the video
mode does not match the release it finds.

## The reconstruction

No source was published: not in JOTD's or StingRay's repository, not in the install package.
`src/RoboCop3.s` began as a byte-identical reconstruction of the shipped slave. Its
absolute operand sizes, immediate encodings and final padding are preserved where
the original code is unchanged. `make check` compares the current builds with
`release/slaves.sha256`.

## The machine

`ws_BaseMemSize` is 1 MB of chip memory, and WHDLoad needs memory besides it. The `a500+`
preset (1 MB chip, nothing else) stops with "not enough memory available" loading the slave,
and so does 512 KB of fast memory (the ReadMe's "0.5 MB OtherMem"); 1 MB of fast memory
boots. `SETUP=custom` is therefore an A500+ (68000, ECS) with 1 MB chip and 1 MB fast.
The arcade investigation also used the A500+ with 2 MB Fast RAM, `a500+-020`
and `a1200-040 WHD_ARGS=MMU`.

## Running

Both variants on the custom machine, and `RoboCop3` on the `a1200`, reach the title ("Please
press a key") within 25 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 25'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 1.3.
