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
`Disk.3` (registered WHDLoad users only), so a run changes `tmp/game/`.

## Variants

One slave, two variants that build the same bytes: `RoboCop3` (the default) and
`RoboCop3NTSC` (`NTSC=1`). The slave aborts with "needs PAL" or "needs NTSC" when the video
mode does not match the release it finds.

## The reconstruction

No source was published: not in JOTD's or StingRay's repository, not in the install package.
`src/RoboCop3.s` is reconstructed from the shipped slave and rebuilds it byte for byte with
`-no-opt` (`VASM_FLAGS`). What keeps it identical: absolute addresses written `.w` or `.l`
as shipped, `cmpi`/`andi`/`subi`/`addi` where Devpac encoded the immediate forms, and a
final `dc.w 0` where vasm would pad the hunk with a `nop`. The labels and comments are the
reconstruction's, not Mr.Larmer's. `make check` compares the build with
`release/slaves.sha256`, which is the shipped slave's SHA-256.

## The machine

`ws_BaseMemSize` is 1 MB of chip memory, and WHDLoad needs memory besides it. The `a500+`
preset (1 MB chip, nothing else) stops with "not enough memory available" loading the slave,
and so does 512 KB of fast memory (the ReadMe's "0.5 MB OtherMem"); 1 MB of fast memory
boots. `SETUP=custom` is therefore an A500+ (68000, ECS) with 1 MB chip and 1 MB fast;
`a1200` is the other tested machine (`SETUPS`).

## Running

Both variants on the custom machine, and `RoboCop3` on the `a1200`, reach the title ("Please
press a key") within 25 s under `WARP=1`:

```sh
make serve INSTANCE=x WARP=1 WINDOW=none &
make server INSTANCE=x CMD='wait 25'; make server INSTANCE=x CMD='shot tmp/shots/x.png'
make server INSTANCE=x CMD=quit
```

`SLAVE=original` boots the shipped 1.3.
