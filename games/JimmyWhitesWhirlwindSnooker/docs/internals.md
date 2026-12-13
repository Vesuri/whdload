# Internals

## The releases

The slave knows four, by the CRC16 of the first `$1400` bytes of the unpacked `Main`:

| Version | Release | CRC16 |
|---|---|---|
| 1 | the original (SPS 513) | `$f5d9` |
| 2 | Beau Jolly | `$fa92` |
| 3 | Hit Squad | `$8886` |
| 4 | Virgin | `$e147` |

SPS 2466 (`tmp/game/JimmyWhitesSnooker`) is version 2: its patch values are in memory at
version 2's addresses (checked in a run).

## The slave

JOTD's 2.2 (`src/JimmyWhiteSnookerHD.s`): a direct slave (`ws_Version` 16, `WHDLF_EmulTrap`),
current directory `data`, 512 KB of chip memory, no expansion memory, no Kickstart. Quit key
F10, debug key F9.

`_initialise` loads `Main` to `$5ed0` with `resload_LoadFileDecrunch`, takes the CRC16 and
sets the version's patch lists and addresses (else `TDREASON_WRONGVER`). `_start` reloads
`Main` only if the version's load address differs (version 3: `$5ed2`), applies the first
patch list (`_p0_pl_v1`-`v4`) and runs the game. The game's own code then reaches the
protection, where `_p1` applies the second list (`_p1_pl_v1`-`v4`), puts the copylock's
checksum in `d0` and returns to the game after the protection.

## Patches

All offsets are absolute addresses (the lists are applied at 0). Versions 1, 2, 3, 4:

### First list (`_p0_pl_v*`)

| What | v1 | v2 | v3 | v4 |
|---|---|---|---|---|
| `PL_P _p1`: just before the protection | `$27996` | `$279de` | `$27bfc` | `$279ea` |
| `PL_NOP` 8: an ExecBase access | `$278ea` | `$27932` | `$27b4a` | `$2793e` |
| `PL_NOP` 8: an uneven COP2LC write (anti Action Replay) | `$28454` | `$2849c` | `$28666` | `$284a8` |
| `PL_P _lev3_int`: level 3 interrupt, each source acknowledged and dispatched | `$285d8` | `$28620` | `$287f2` | `$2862c` |
| `PL_PS _lev4_int` + `PL_W`: level 4 interrupt reads INTREQR | `$284fc` | `$28544` | `$2870e` | `$28550` |
| `PL_PS`: sound DMA writes followed by a 6-line wait | `$404ea $4046a $404f6` | `$40506 $40486 $40512` | `$4073e $406be $4074a` | `$4053e $404be $4054a` |
| `PL_P soundtracker_loop`: a CPU loop made a 6-line wait | `$405da` | `$405f6` | `$4082e` | `$4062e` |
| `PL_PSS`: audio channels 0-3 off, then the wait | `$402be $40324 $4038c $403f4` | `$402da $40340 $403a8 $40410` | `$40512 $40578 $405e0 $40648` | `$40312 $40378 $403e0 $40448` |
| keyboard: the game's handler killed, the slave's level 2 interrupt (quit key on a 68000) feeds its key code and flag | `$39728 $39730 $3967a $3968a $2860e $283ec` | `$39770 $39778 $396c2 $396d2 $28656 $28434` | `$3993a $39942 $3987e $3988e $28828 $285fe` | `$3977c $39784 $396ce $396de $28662 $28440` |

### Second list (`_p1_pl_v*`)

| What | v1 | v2 | v3 | v4 |
|---|---|---|---|---|
| `PL_L $60`, `PL_W $3e8`: the copylock's results | `$60 $3e8` | same | same | same |
| `PL_L`: checksum 2 | `$3b3da` | `$3b422` | `$3b636` | `$3b42e` |
| `PL_P _csum3`: checksum 3 writes its expected values | `$40a12` | `$40a2e` | `$40c66` | `$40a66` |
| `PL_NOP` 12: the manual protection | `$11ed6` | `$17340` | `$17524` | `$11ef6` |
| `PL_L move.w d1,$4a(a0)` | `$1203c` | `$174da` | `$176be` | `$12090` |
| `PL_P _diskaccess`: the save routine | `$4a37e` | `$4a39e` | `$4a5de` | `$4a3de` |

## Saves

`_diskaccess` takes the game's start sector (`$6b4` scores, else the saved game) and command
(load, save, initialise). Load reads `SaveDat.6CA` or `SaveDat.6B4` (5632 bytes each), or
decrunches the slave's initial copy when the file is missing; save writes the file;
initialise decrunches the initial copy and saves it.
