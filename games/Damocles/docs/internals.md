# Internals

## Loading

A direct slave (WHDLoad 10, `WHDLF_Disk|WHDLF_NoError`, `ws_BaseMemSize` $80000, no ExpMem,
no Kickstart; quit key Backspace). It sets the stack to $1800, asks for the attention flags,
and loads the title picture ($7d80 bytes from disk offset 0) to $4000. It installs its own
level 2 handler (`_Int68`, the keyboard), copies four planes (interleaved by word from $4080)
to $48000 and 16 colours from $4004, shows them through its copper list at $800 for 128
frames or until a mouse or joystick button, then clears chip memory from $100 to $80000
and loads the game image ($6cbc0 bytes from disk offset $9000) to $5f40. It patches the
image, enables the instruction cache (`resload_SetCACR`), and jumps to $59472 at SR $2700.

Addresses here are the game's runtime addresses: disk image offset = address - $5f40 +
$9000. The image is position-dependent code with absolute addresses; there is no hunk file.

## Slave patches

| Address | Patch |
|---|---|
| $63b00 | `rts` |
| $517a0, $51c52 | `jsr _Rts`: the 6 bytes there do nothing |
| $517a6, $51c58 | `nop; jsr _AckVertb`: polls the keyboard, clears INTREQ VERTB twice |
| $5167e, $51694, $5169e | `nop; jsr _AckAud1`: polls the keyboard, clears INTREQ AUD1 twice |
| $54f22 | `jmp _Load`: the saved game from `Mercenary2.save<n>` ($1cd8 bytes) to the game's buffer (a0), cleared first when the file is missing or the wrong size; stops audio channel 2's DMA and zeroes the four volumes; returns d0 = 0 |
| $54fc6 | `jmp _Save`: $1cd8 bytes from $6140 to `Mercenary2.save<n>`, then `jmp $54f54` |
| $55300 + 210, 202, 222, 236 | the game's keyboard reads point at the slave's key ($8) and flag ($9) |
| 68040 and up: $458cc, $458d6, $4f1d6, $4f1dc; $459b8, $459c4, $4f31a, $4f362 | the longs at the first four set to $c0, $c4, $c8 and $cc, and the code at the other four replaced by `movea.l ($c0+4n).w,a0; jsr (a0)`: the ReadMe's 68040/68060 cache fix (the game's side not yet read) |

`<n>` is `'0' + $55027/2 - 1`, the game's save slot. `_Keyboard` reads the CIA-A serial
register when its SP interrupt is pending, handshakes for three raster lines, stores the raw
key's code at $8 and $ff at $9; Backspace (`ws_keyexit`) and $78 (reset warning) quit, Del
nops out $51bae, $51bb2 and $51bd6 (the time trainer).

## Limitations

The game runs from chip memory as the original; only the instruction cache is enabled.
