# Internals

## Loading

A direct slave, no Kickstart, quit key Backspace. The shipped v1.3 (`src/original/`,
variant `Damocles-original`) has a WHDLoad 10 header (`WHDLF_Disk|WHDLF_NoError`,
`ws_BaseMemSize` $80000, no ExpMem); the performance slave (`src/Damocles.s`) has a
WHDLoad 17 header with `ws_config` `C5:B:Enhanced framerate` and an optional ExpMem block
of $3D000 bytes (fast memory when fitted): the stack ($1000), the hot code ($1000), the
lookup tables ($7000), the presentations' restore buffer ($6000), the renderer's copies
($D000), the staging bitmap's slot ($18000) and the object histories ($3000). On a 1 MB
A500 a request that only just fits starves WHDLoad (its Resload overlay fails: $15000
boots, $22000 does not); one that does not fit gets no ExpMem and boots (45 frames). Both set the stack to $1800, ask for the attention
flags (and Custom1, Custom5), and load the title picture ($7d80 bytes from disk offset 0) to
$4000. They install their own level 2 handler (`_Int68`, the keyboard), copy four planes
(interleaved by word from $4080) to $48000 and 16 colours from $4004, show them through
their copper list at $800 for 128 frames or until a mouse or joystick button, then clear
chip memory from $100 to $80000 and load the game image ($6cbc0 bytes from disk offset
$9000) to $5f40. They patch the image, enable the instruction cache (`resload_SetCACR`),
and jump to $59472 at SR $2700.

**Features** (performance slave). `Custom1` bits keep Mercenary 3's numbers. The release
sets bit 15 (the fixes) with `Custom5=0` and every accepted bit (1..12, 14, 15, 17..19, 24) with
`Custom5=1`; VERIFY builds take `Custom1` as given. The delay replacement is always on.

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

The performance slave adds (B1..B4, L1, P1):

| Address | Patch | When |
|---|---|---|
| $50a36 | `jsr _Delay; nop` over the delay's `subq.l`/`bne` and its copper-list restore: 14,063 raster lines (45 PAL fields, the A500's length), then `move.l d1,$7c14.w` | always |
| $4f312, $4f338; $4f4b4, $4f4cc | `jsr _ClipRow` (`move.w a3,d7; cmp.w _cliplimit,d7`) and `jsr _ClipLast` (`cmp.w _cliplimit,d0`, on carry clear to $4f368); the writers store into `_cliplimit` | bit 15, 68040+ |
| $53cb0; $53bb8 | `jsr _Octant` over `nop; nop; move.l a4,-(sp)`: the two `exg` words come from `_octant`, which the writer at $53BB6 stores | bit 15, 68040+ |
| $511f4, $53de2; $54d2c, $54dea, $54d32, $54dd6 | `jsr _Item1`/`_Item2` over `tst.b $6faa` (the operand from `_item1`/`_item2`, which the inventory set-up stores) | bit 15, 68040+ |
| $53872; $555e4, $555f0, $555fa, $55604 | `jmp _Switch`: `rts` when `_switch` holds `rts`, else the `cmpi.w #1,$7a8e.w` and back; the key handler at $555DC toggles `_switch` | bit 15, 68040+ |
| $59486, $5949a, $594e0, $50a42 | the operands of `lea $7fffa,a0` (then `unlk a0`) point to the end of the ExpMem block | bit 2, ExpMem |
| $517ce, $51812; FMODE | the in-game copper lists' DDFSTOP $d0 to $b8, FMODE 3 | bit 1, AGA |
| $5953c | `jsr _logicgate` over `move.w $7E1A.w,d7` / `addq.w #2,d7` (run by the gate): the logic gate, with the replay pace (bit 24) | bit 3 |
| $5953c; $59a56 | `jsr _presentgate` instead; `jsr _pubcount; nop; nop` over `addq.w #1,$7AE8.w` / `move.w $5162C.l,d1` | bits 4 and 14, ExpMem |
| $59670, $5973c, $59774, $59798, $56358; $52ce4, $52b84 | the walking path's view hooks (`_nativewalk` with `bra.s $59692`, `_nativecollision`, `_rollbackcamera`, `_endwalk`, `_collisiontail`); `jmp` to the `_VIEWDRAW` wrappers at the object pass and the scene setup | bits 4 and 14, ExpMem |
| $52ce4; $53190 | `jmp _objectdraw` (entered through the view wrapper); `jmp _objectmodel` over `adda.l (a4,d0.w),a4` / `move.w (a4),d7` | bits 4, 11 and 14, ExpMem in fast memory, 68020+ |
| $4b134, $4b1c6, $4b1d8, $564a6, $564ae, $564c6, $56a3a | `jmp` to the copies of $4B134..$4B2E1 and $564A6..$56D8D in ExpMem | bit 5, ExpMem in fast memory, 68020+ |
| `_render_operands`/`_f2_operands`, `_branches`, `_entries` (renderer-relocs.i, renderer-f2.i) | the blocks copied to ExpMem; long words holding block addresses take the copies'; JMP islands for branches leaving a block; chip `jmp` entries | bits 9 and 17, ExpMem in fast memory, 68020+ |
| 58 `_stageoperands`; $59db8; $599d0 | the view writers' $42C00 loads read `_drawbase`; `jsr _stageclear` over the clear's first load; `jmp _stagepublish; nop` over `movea.l $7C18.w,a0` / `tst.w $7834.w` | bit 10, ExpMem in fast memory, 68020+ |
| `_f3_operands` (data-f3.i), `_f3_slave` | long operands of the projection state, the mask base $498B0 and the row offsets take their copies' addresses | bit 18, ExpMem in fast memory, 68020+ |
| $458cc, $458d6, $4f1d6, $4f1dc; $459b8, $459c4, $4f31a, $4f362 | the vector calls through $c0..$cc, as on the 68040 | bit 9 on a 68020/030 |
| M1's copy of $4b1d8..$4b2e1; its $4b1d3 | `log-f4.i` (`bfffo`); the `bra.s` byte to `_f4word` | bit 19, with bit 5 |
| $45adc + colour × $b6 (16) | `jsr _spanN_000`/`_spanN_020; bra.s` over the count set-up, past the word loop to its right-edge mask | bit 7; not on the 68030; 68020+ only with ExpMem in fast memory |
| 82 operands, `_table60000`, `_table64000` | `movea.l`/`lea` of $60000 and $64000 take the ExpMem copy's address | bit 6, ExpMem in fast memory, 68020+ |
| $59824, $5994e, $59900, $5991e, $599a4; $5987c; $599a0 | the vehicle and space paths' view hooks (`_nativevehicle` with `bra.s $59864`, `_nativespace` with `bra.s $5995C`, `_nativecollision`, `_endvehicle` twice); `nop; nop` over the vehicle's `bsr.w $55D9C`; the space scene's `jsr` operand to `_spacescene` | bits 4, 12 and 14, ExpMem |

`<n>` is `'0' + $55027/2 - 1`, the game's save slot. `_Keyboard` reads the CIA-A serial
register when its SP interrupt is pending, handshakes for three raster lines, stores the raw
key's code at $8 and $ff at $9; Backspace (`ws_keyexit`) and $78 (reset warning) quit, Del
nops out $51bae, $51bb2 and $51bd6 (the time trainer).

## Baseline (plan D2, the shipped slave)

Measured with `tools/` (`docs/development.md`, "The harness"); PAL, `WARP`, the walk route
(500 fields from the landing) unless stated.

**Game time.** Each pass runs its elapsed fields ($5162E) clamped to 4..8 as world ticks
(`$59612`, the count at $5953A). A tick walks 6 ground units and turns 2 heading units on
every machine, so the world runs in real time only between 4 and 8 fields a pass:

| Machine | Walk fps | Ticks a second | Walking units/s | Turning units/s |
|---|---|---|---|---|
| `a500` | 4.50 | 36 | 218 | 63 |
| `a1200` | 8.30 | 50 | 300 | 100 |
| `a1200-fast` | 8.60 | 50 | 300 | 100 |
| `a1200-030` | 10.60 | 50 | 300 | 101 |
| `a1200-040` | 18.60 | 67..100 | 400 | 140 |

The A500 runs slow (about 11 fields a pass, clamped to 8) and the 68040 fast (passes under
4 fields still run 4 ticks). The clock ($793C) runs on the level-3 interrupt at one game
second a second on all of them.

**The opening.** The intro and the replay are the same pass for pass on all five machines
(`replay_trace.py --compare`: 1,209 replayed passes, the landing pose), landing at pass
1,811. Fields from the entry:

| Machine | First loop pass | Landing | Clock at the landing | Space, fields a pass | Surface flight |
|---|---|---|---|---|---|
| `a500` | 622 | 6,896 | -11,402 | 3.28 | 5.59 |
| `a1200`, `a1200-fast` | 610 | 4,131 | -13,034 | 2.07 | 3.09 |
| `a1200-030` | 608 | 3,578 | -13,049 | 2.05 | 2.54 |
| `a1200-040` | 606 | 2,699 | -14,402 | 1.07 | 1.87 |

**Where the time goes** (`route_profile.py` on `a1200-fast`): 1.65 M cycles a pass, of
which 5,600 before the ticks, 8,200 the ticks (5.8 a pass, 1,400 each) and the rest after
them. The drawing call at `$59798` (`$52CE4`) takes 1.05 M, `$56420` 260 K, the publication
`$599D0` 136 K (mostly its VERTB wait: 7.7% of the CPU), `$52B84` 74 K, `$545EC` 68 K.
99.7% of the CPU's own cycles are in the game image in chip memory.

**Chip-bus time** (`bus_audit.py`, the same trace): 27,200 CPU chip accesses a field, 38% of
the slots (bitplanes 23%, free 37%). Instruction fetches are 57.5% of them, data reads 27%
(2,500 a field are the publication's poll of the VERTB counter $516CC) and writes 15%
(display buffers $68000/$78000 2,400, the stack 940). Inside the bitplane lines the CPU gets
37% of the slots, outside 40%. No misaligned longwords. Code fetches are concentrated in
the pages at $56000 (5,600), $4E000 (3,200), $4B000 (1,900), $4F000 and $57000 (1,250..1,450).

**Stores into the code** (`write_audit.py`, the whole opening and the walk on `a1200-fast`;
`--static` for absolute stores no route ran). Self-modifying code:

| Writer | Writes | Use | Cache handling |
|---|---|---|---|
| `$458C8`, `$458D2` | the `jsr` targets at $459BA, $459C6 | renderer dispatch | the shipped 68040 fix ($C0/$C4) |
| `$4F1D4`, `$4F1DA` | the `jsr` targets at $4F31C, $4F364 | polygon fill dispatch | the shipped 68040 fix ($C8/$CC) |
| `$4F4B0`, `$4F4C8` | the immediate at $4F316 ($8AA0 / $9540) | the polygon clipper's row limit, set twice a pass | none (B2) |
| `$53BB6` | two words at $53CB0 (`nop nop`, `exg d3,d5` or `exg d4,d5`) | line drawing's octant swap, set per line | none: Mercenary 3's `$54B9C`, not fixed there either |
| `$54D2A`, `$54DE8` (static only) | the operand of `tst.b $6FAA` at $511F4 | Damocles-only | none |
| `$555EA`, `$55602` (static only) | the first word of $53872 | a routine switched on and off | none |
| `$502C0`, `$594D8` | clear $501CA..$502BF and $5947E..$594D7 | the intro and the entry clearing themselves once | not needed |

Everything else stored inside the code area is data kept there (23 ranges, such as
$42C04..$42C6D, $4F072..$4F087, the counters $5162C..$5162F and $516CA, the tick count
$5953A); data stores are coherent.

**The defects B2 and B3 address.** The missing ground does not reproduce at the spaceport
with Mercenary 3's method (after the landing, turn left 160 fields, then 600 still fields,
`a1200-040` with CACHE and with NOCACHE: no field without the grey ground), so B2 rests on
the code being Mercenary 3's. The delay loop at $50A24 (327,680 `subq`/`bne`, run when a
vehicle hits the ground, showing copper list $8F18) lasts 45 fields on `a500`, 5 on `a1200`
and `a1200-fast`, 2 on `a1200-040` and under one on `a1200-030` (a scratch slave calling it
once after the landing).

## The performance slave (plan B)

On the walk route, with the release slave, `Custom5=0` then `Custom5=1` (WHD_ARGS `CACHE`),
in frames a second:

| Machine | Off | On |
|---|---|---|
| `a500` | 4.50 | 4.50 |
| `a1200` | 8.30 | 8.90 (bit 1 alone 8.80, bit 2 alone 8.30) |
| `a1200-030` | 10.60 | 11.70 |
| `a1200-040` | 18.40 | 19.50 |

With `Custom5=0` the slave gives the shipped slave's frames (`a500` and `a1200`, the walk)
and the opening's landing at field 6,896 (`a500`); with every bit on the `a1200-040`
replay is still the same pass for pass. The delay lasts 46 fields on `a500` and 45 on
`a1200-030` and `a1200-040` (the shipped loop: 45 on `a500`). The 68040 fixes draw the
opening, the walk and a loaded game as the shipped slave does (`a1200-040`, CACHE); the
missing ground does not reproduce without them in FS-UAE, so they rest on the code. The
item sites run in the inventory set-up ($54D20) and the switch on a key ($555DC); neither
is exercised by the routes yet. FMODE 3 (`a1200`) shows the intro, the opening, the
spaceport and the delay's panel-only screen (copper list $8F18) as before.

## The logic gate (plan L1)

`_logicgate` (bit 3) starts walking passes ($7A8E = 1), and vehicle (0) and space (2)
passes while the live mode $7AAE is the same, at least four VERTBs ($516CC) after the
previous one, and stores the count in $5162E (the game still clamps it to 4..8 ticks).
The first pass, also after another mode, keeps the native count. `_replaygate` (bit 24)
paces the opening's replayed space passes instead, on a 16.16 timeline at 3 fields (the
NTSC disk, `cmpi.w #600` at $5096A: 3.6); surface flight goes through the gate at 4.

Why 3 in space: the replay's course doesn't depend on the pass lengths (the same poses
pass for pass on every machine), but the clock at the landing does, because in space it
runs about 6 game seconds a field. The A500 flies 184 of its 220 space passes in 3 fields
(its slower passes are the drawing near Eris) and gains 4,275 game seconds there; in
surface flight its 3..10 fields a pass follow the drawing load, and the clock runs at one
game second a second there. The intro's own loop ($50BAE) is already field-locked
(first loop pass at field 605..622 everywhere).

Same session, VERIFY, the walk route (`sim_speed.py PER_FRAME=1`, CACHE), `Custom1`
$8000 then $8008:

| Machine | fps | Walking units/s | Turning units/s | Ticks/s |
|---|---|---|---|---|
| `a1200-030` | 10.0 → 10.0 | 300 → 300 | 101 → 100 | 50 → 50 |
| `a1200-040` | 16.7 → 12.5 | 400 → 300 | 136 → 100 | 67 → 50 |

The opening, release `Custom5=1` (CACHE), against the shipped slave's on the A500 (landing
at field 6,896, clock −11,402), identical pass for pass with the same landing pose:

| Machine | Space, fields a pass | Surface flight | Landing | Clock at the landing |
|---|---|---|---|---|
| `a500` | 3.30 | 5.72 | 7,012 | −11,394 |
| `a1200-040` | 3.00 | 4.00 | 5,219 | −11,680 (shipped: −14,402) |
| `a1200-040`, NTSC | 3.59 | 4.00 | 5,351 | −11,942 (the clock starts 240 earlier) |

With `Custom5=0` the A500 walk gives 45 frames, as VERIFY with only the fixes. The view
40 passes after the landing is the same on the `a1200-040` as on the A500.

## Presentation frames (plan P1)

`_presentgate` (bits 4 and 14, with the ExpMem block) replaces the logic gate for walking
passes outside enclosed rooms that are not replayed: while it waits for the pass's four
fields it draws a presentation frame when one fits (with one field left, only if the last
one fitted a field), from the state saved by `_savepresent` (bit 8: in 32-byte `movem`
groups) and restored after it. `_present` is the walking path's drawing ($59670..$5979B
without its logic). Every frame shows the player interpolated between the last two passes
at the fields since the pass began (`_viewtime`, sampled after the publication's field
wait, `_pubcount`): the display runs one pass behind. The view hooks give the drawing the
presented pose and the logic the committed one (the collision routine decides with the
committed camera and draws its buildings with the presented one). A native frame is
staged only when presentations ran in its pass's wait; without them it shows the committed
pose, as before.

The restore set (`_restore_ranges`, 24 ranges, 24,256 bytes, and the 68040 fixes' words
in slave data) is what the walking path's drawing stores (`write_audit.py --window`
over the walk route on `a1200-fast`), with the scratch $340..$5F3F whole and the pose
blocks the interpolation stages ($7AAE..$7ACD, $799A..$79A5, $79A8..$79B1). Live, and not
restored: the display pointers $42C00 and $7C16..$7C1B, the copper lists' colours
$8ED4..$8F97 (the palette writes through $7C18), the bitmaps, the stack, and what the
interrupt handlers write (`write_audit.py --irq`: $62EA..$6369, $787A, $7886, the clock
$793C, $7B98..$7BA3, $7BE6, $7BF6, the field counter $516CA, sound state in $51846..$51D23,
the panel digits in the bitmaps).

Same session, VERIFY, the walk route, `Custom1` $1008008 (L1) then $100C118 (with bits 4,
8 and 14), CACHE, in frames:

| Machine | L1 | P1 |
|---|---|---|
| `a500` | 45 | 45 |
| `a1200` | 83 | 83 |
| `a1200-030` | 106 | 106 |
| `a1200-040` | 125 | 125 |
| `a1200-060` | 125 | 500 |

Only the `a1200-060` has spare fields at this drawing speed. The 68040's passes take about
2.7 fields, so its gate finds one field left, and its presentations would take more
than one (drawing is most of a pass). The `a1200-060`: 374 presentations on the walk
route, every one restoring the hashed state exactly (`presentation_check.py`); the logic
walks 304 and turns 98.7 units a second (300 and 100, sampled every 5 fields); every field
shows a new view while walking and turning, and the same view for 12 fields after stopping.
The opening replay (release `Custom5=1`) is the same pass for pass and lands at field 5,214
with the clock at −11,680, as with L1. Release `Custom5=0`: 45 frames on the A500.

Enclosed rooms keep the native path; Mercenary 3 skips them for the same reason: its
`_present` has no room drawing ($5A974 here) and its interpolation leaves the room-local
camera alone. P2 adds them.

## Vehicles, flight and space (plan P4)

With bit 12, `_presentgate` also takes vehicle (mode 0) and space (2) passes whose live
mode is the drawn one. Surface passes start four fields apart as walking ones do; the
opening's replayed space passes wait on the replay timeline (`_replaygate`'s
`_replaystamp`, 3 fields, NTSC 3.6) and interpolate over their own length (1..8 fields).
A replayed pass that a presentation made late is charged exactly its length (surface) or
its place on the timeline (space), so the replay keeps its clock. `_presenttransport` is
the vehicle path's drawing ($59824..$5991D) without the animation step $57F60, the ground
and sky state ($546C6, $4FEEA) and the collision's own result, and the space path's
($5994E..$599A3). The room word $7B34 is set only while walking (it is 0 in space), so the
gate and the interpolation test it only for walking.

The space scene $52708 also finds the nearest body (distance $791C, read by space
movement at $5897E; pointer $7924, copied to the arrival $7920 unless the countdown $7B0A
runs; the arrival flag $7A28). Damocles measures the distance in view coordinates
($564C6 rotates through the matrix $42C20), so a logic pass that draws the scene with the
view's navigation pose (`_publishedview`) then puts the committed pose back, rebuilds the
committed view (`_deriveview`) and repeats the search (`_spacenearest`, $52710..$528C1
without the drawing list), restoring the flag the view's pose set.

The restore set adds the scene's outputs and drawing counter ($791C..$7927, $7C12), the
ground drawing's cache ($C4C0..$C503, $53636), a palette table ($500C4..$50101), the
publication's two stepped counters ($5203C..$5203F) and a clipped polygon's full point
list ($C988..$CA07): 29 ranges, 24,488 bytes. Live, besides P1's: the drawing list
$8F98..$9051 and the interrupts' $7C0C, $7E1A and $4B394.

VERIFY, `Custom1` $100C118 (P1) and $100D118 (with bit 12), CACHE: the opening (7,400
fields) on the `a1200-040` 15.9 → 22.8 fps, on the `a1200-060` 27.1 → 50.0; the walk route
is unchanged on the routine machines (45, 84, 106, 125 frames). On the `a1200-060`, 5,041
presentations over the opening restore exactly and every field shows a new view in space
and in surface flight. The opening replay (release `Custom5=1`, `a1200-060`) is the same
pass for pass as the A500's and lands at field 5,211 with the clock at −11,680, as with
L1. Release `Custom5=0`: 45 frames on the A500's walk.

Not covered by a route: vehicles inside buildings (the interior branch, $4FD84 and
$59A8C) and flight under the player's control.

## Objects (plan P3)

With bit 11 (68020 and up, ExpMem in fast memory) the object pass ($52CE4) keeps a pose
history for every visible object: `_objectdraw` records, after each logic pass, the pose
of each entry in the visible list ($7D19, $7B4E entries) from the object tables (X, Y, Z
$63A8/$67A8/$6BA8, location and flags $6FA8/$73A8, heading byte $77A8 for slots 0..22),
40 bytes an object in 12 KB of ExpMem after the restore buffer. `_objectmodel` (at the
model's pose, $53190, after its distance and selection test) draws a moving object between
its last two poses at the view's alpha; static ones stay native. In vehicles and flight
`_objectsortstage` also writes the drawn positions into the live tables for the pass's
depth sort and restores them after it. New and moved poses, location and scene changes,
and large jumps snap; a projectile (slots 8..15, life $612A, velocities $614A, $616A and
$618A) starts one velocity step back so its first presentations move too, and one
spawned since the last recording is drawn empty in presentations. The player's stand-in,
slot 29, follows the camera instead. A native frame that shows the committed pose (no
presentations in its pass's wait, P1) draws its objects at their current pose.

VERIFY `Custom1` $100D918 (P4 and bit 11), CACHE, `a1200-060`: 374 restores on the walk and
5,041 over the opening pass, and the opening replay is the same pass for pass; frames on
the walk are unchanged (500; `a1200` 84, `a1200-030` 106, `a1200-040` 125). No route has
a moving object yet (no traffic; fire on foot spawns nothing; vehicles and weapons need
progress), so the interpolation of moving objects is not exercised.

## Hot code (plan M1)

With bit 5 (68020 and up, ExpMem in fast memory: Zorro II or 32-bit memory, `_fastexp`)
the slave copies 2,710 bytes at boot into the second 4 KB of ExpMem: the numeric helpers
$4B134..$4B2E1 and the projection kernels $564A6..$56D8D, the two blocks Mercenary 3's M1
moves (the same bytes, the kernels at Mercenary 3's $57380 less $EDA). Their branches stay
inside each block, they have no PC-relative operands and no stores reach them, and the
rest of the code enters them only at seven entries ($4B134, $4B1C6, $4B1D8, $564A6,
$564AE, $564C6, $56A3A), which become `jmp`s to the copies after the copy. The long-input
entry $4B1D4 (`asl.l #4,d1` / `asr.l #4,d1`) stays in chip and falls through the $4B1D8
entry. The SetCACR at boot flushes both.

VERIFY, `Custom1` $100D918 (P3) then $100D938 (with bit 5), CACHE, the walk route, in
frames:

| Machine | P3 | M1 |
|---|---|---|
| `a500` | 45 | 45 |
| `a1200` | 83 | 84 |
| `a1200-fast` | 84 | 100 |
| `a1200-030` | 106 | 125 |
| `a1200-040` | 125 | 125 |

The `a500` and the `a1200` (no fast memory) run the same code either way (83 and 84 are
its usual spread). The `a1200-030` now reaches the gate's 125 and the `a1200-040` was
already there; the 68040's opening goes from 22.7 to 23.1 fps (7,400 fields).
The opening replay is the same pass for pass with bit 5 (VERIFY on the `a1200-fast`, and
the release with `Custom5=1`), and the landing scene draws the same off and on (only the
clock digits differ, because the run without bit 5 lands later). On the `a1200-030` the
logic walks 300 and turns 100 units a second (6 and 2 a tick). On the `a1200-060` all
374 presentations on the walk restore exactly. Release `Custom5=0`: 45 frames on the
A500's walk.

## Lookup tables (plan M2)

With bit 6 (68020 and up, ExpMem in fast memory) the slave copies $60000..$66103 at boot
into ExpMem after the hot code: the numeric and trigonometric tables, byte-identical to
Mercenary 3's, with the angle lookup from $66002 that indexing from $64000 reaches. The 82
explicit table-base loads (`movea.l #$60000`/`#$64000`, `lea $64000`, from a sweep of the
code; Mercenary 3 has 77) take the copy's address; none is in M1's blocks, and the copy
comes first anyway. Other readers (the slave's `_spacenearest`, `lea $66100` at $58F6E,
indexed absolute reads) keep the chip original. Nothing writes the region: after the
opening and the walk it still equals the image, except the slave's `rts` at $63B00. The
constants `#$61100` and `#$610C0` ($56962, $59B3E, ...) are numbers, not table addresses.
The intro's four loads ($50CCE, $50CD4, $50DC2, $50DC8) stay on the chip tables: its star
loop feeds each result back as the next index, down to −$8000 from $64000, reading the
code below $60000 (the `a1200-060`'s MMU stopped the S3 build there). The copy lies $8000
into ExpMem, after the restore buffer, so no signed word index from either base leaves the
block.

VERIFY, `Custom1` $100D938 (M1) then $100D978 (with bit 6), CACHE, in frames:

| Machine | M1 | M2 |
|---|---|---|
| `a500`, walk | 45 | 45 |
| `a1200`, walk | 84 | 84 |
| `a1200-fast`, walk | 100 | 105 |
| `a1200-030`, walk | 125 | 125 |
| `a1200-040`, walk | 125 | 136 |
| `a1200-030`, opening (7,400 fields) | 3,270 | 3,324 |
| `a1200-040`, opening | 3,421 | 3,580 |

The 68040's walking passes now leave room for presentation frames: 16 on the walk, each
restoring exactly (`presentation_check.py`), as do the `a1200-060`'s 374; it walks 300 and
turns 98 units a second (`sim_speed.py`). The opening replay (release `Custom5=1`,
`a1200-fast`) is the same pass for pass, and VERIFY's landing scene on the `a1200-fast` draws the same
with bit 6 off and on. Release `Custom5=0`: 45 frames on the
A500's walk.

## Span interiors (plan R1)

With bit 7 the sixteen colour span variants ($45ADC + colour × $B6, byte-identical to
Mercenary 3's) call the slave for their full-word interiors (Mercenary 3's R1, `_SPAN`):
the count set-up becomes `jsr`, then `bra.s` over the old word loop to its unchanged
right-edge mask. The 68000 writes pairs of words with long stores; the 68020 and up align
the destination first, and only with fast memory (without it Mercenary 3's chip-only 020
lost). The 68030 keeps the native loop: its opening lost with either variant.

VERIFY, `Custom1` $100D978 (M2) then $100D9F8 (with bit 7), CACHE, in frames:

| Machine | M2 | R1 |
|---|---|---|
| `a500`, walk | 45 | 46 |
| `a500`, opening (7,400 fields) | 1,845 | 1,846 |
| `a1200`, walk | 83 | 83 |
| `a1200-fast`, walk | 105 | 105 |
| `a1200-fast`, opening | 2,812 | 2,815 |
| `a1200-030`, opening | 3,324 | 3,324 (3,320 with either variant) |
| `a1200-040`, walk | 136 | 141 |
| `a1200-040`, opening | 3,576 | 3,584 |

On the 68040 the 68020 variant beats the 68000's (walk 141 against 137). The opening replay
(release `Custom5=1`, `a500`) is the same pass for pass, and the A500's landing scene draws
the same off and on (only the clock differs: it lands 7 fields sooner). The `a1200-040`'s
19 presentations on the walk and the `a1200-060`'s 374 restore exactly; the 68040 walks 300
and turns 100 units a second. Release `Custom5=0`: 45 frames on the A500's walk.

## Log conversion with BFFFO (plan F4)

With bit 19 (and M1's copy) `_hotcode` replaces the log conversion's leading-bit search
in the copy ($4B1D8..$4B2E1) with `bfffo` (`src/log-f4.i`, Mercenary 3's: its Disk.1
$4EE88.. are the same bytes) and retargets the $4B1C6 word entry's `bra.s` ($4B1D2); the
$4B1D4 long entry still falls into it. `tools/log_harness.py` runs the original bytes and
the patched copy side by side (Unicorn, 68020): d1, d6, d7 and every flag are identical for
all 2^32 $4B1D8 inputs, all 2^28 $4B1D4 inputs and every $4B1C6 word with varied high words.

The span routines are aligned to 16 bytes (`cnop`): adding F4's code before them had
moved their loops and changed counts with every bit the same (`a1200-fast` walk 105 →
100, `a1200-030` opening 3,324 → 3,322). VERIFY, `Custom1` $100DDF8 (R1) then $108DDF8
(with bit 19), CACHE, the aligned build, in frames:

| Machine | R1 | F4 |
|---|---|---|
| `a500`, walk | 46 | 46 |
| `a1200-fast`, walk | 100 | 105 |
| `a1200-fast`, opening (7,400 fields) | 2,815 | 2,831 |
| `a1200-030`, opening | 3,320 | 3,321 |
| `a1200-040`, walk | 141 | 154 |
| `a1200-040`, opening | 3,584 | 3,596 |

The opening replay (release `Custom5=1`, `a1200-fast`) is the same pass for pass, and the
landing scene draws the same off and on. The `a1200-040`'s 31 presentations on the walk and
the `a1200-060`'s 374 restore exactly; the 68040 walks 300 and turns 98 units a second.
Release `Custom5=0`: 45 frames on the A500's walk.

## The renderer in fast memory (plan S3 and F2)

With bit 9 (68020 and up, ExpMem in fast memory) `_hotrenderer` copies Mercenary 3's four
renderer blocks at their length ($4518C..$47323, $4E244..$4FC41, $52B84..$53D1F,
$56D8E..$57D65: 23,818 bytes); bit 17 adds its F2 blocks (rooms and edges, the clear,
camera, view set-up, colour lines, object drawing, the line plotters $94DC..$B23B,
movement helpers, object projection, room lookup: 16 blocks, 50,554 bytes, area $C70A).
Mercenary 3's scrolling text has no counterpart. `tools/relocation.py` writes the tables
from the game image:

- 218 (F2: 514) long words holding a block address take the copy's: absolute operands
  and code-pointer immediates in the copies and in unmoved code, and four pointer tables
  (the 128 line plotters at $7E4C, the 34 colour spans at $459D4 and their two public
  pointers at $42D1C, the jump table at $4F922). Under F2 they include operands into M1's
  blocks, which go to M1's copies.
- 19 (63) word branches that leave their block go through JMP islands after it; no byte
  branch or PC-relative operand leaves one.
- 24 (38) chip `jmp` entries: unmoved code's relative branches into a block, and the
  slave's own calls and returns (the presentation drawing, the view wrappers, B2's
  returns at $4F368 and $53878).
- The restore set's ranges in the blocks follow the copies.

The four `lea $B22E,a1` ($5A74A, ...) stay in chip: they index the doorway table at
$B23C, after the plotter block (Mercenary 3's `lea $97DC`). The four self-written call
operands use the 68040's vector form on every 68020+ with the copies, as the cache misses
the writes in fast memory too. The decoder finds the code from the entry, the code
pointers it loads, the pointer tables and the routines entered through low-word tables
(object and model handlers, line drawers), checked against the traced routes' executed
code; the other indirect jumps go through tables in unmoved code.

VERIFY, `Custom1` $108DDF8 (F4), $108DFF8 (with bit 9), $10ADFF8 (and 17), CACHE, in
frames:

| Machine | F4 | S3 | F2 |
|---|---|---|---|
| `a1200-fast`, walk | 105 | 125 | 125 |
| `a1200-fast`, opening (7,400 fields) | 2,830 | 3,133 | 3,172 |
| `a1200-030`, opening | 3,321 | 4,448 | 4,664 |
| `a1200-040`, walk | 149 | 183 | 184 |
| `a1200-040`, opening | 3,597 | 4,061 | 4,139 |

The `a500` (46) and the `a1200` without fast memory (84) are unchanged. The walk is now at
the logic gate's 125 on the `a1200-fast`; the `a1200-030` presents on foot (25 fps walking).
`presentation_check.py` now also hashes the render area: the `a1200-040`'s 79 restores on
the walk and the `a1200-060`'s 374 (S3 alone and with F2) and 5,041 over the opening pass.
The opening replay (release `Custom5=1`, `a1200-030` and `a1200-060`) is the same pass for
pass; the landing scene draws the same off and on (only
the clock differs); the 030 walks 300 and turns 101 units a second. Release `Custom5=0`:
45 frames on the A500's walk.

## The renderer's data in fast memory (plan F3)

With bit 18 (68020 and up, ExpMem in fast memory) `_f3data` copies the projection state
$42C04..$42C75, the line masks $49880..$49B33 (their base $498B0) and the row offsets
$43080..$4318F into the tail of M2's table slot (+$6200, +$62D0, +$6600), all byte-identical
to Mercenary 3's and at the same addresses. The 194 long operands that address them
(`data-f3.i`, from `tools/relocation.py`; Mercenary 3 has 193) and the slave's six (the
horizon writers of $42C6C and $42C70, `_spacenearest`'s matrix $42C20) take the copies'
addresses before any code is copied, so the copies inherit them; the restore set's
projection range follows the copy. The display pointer $42C00 stays in chip, and the
low-word jump base `move.l #$42C00,d2` ($59CC0) is left alone. The presentation check
hashes chip memory and the render area, not the table slot; the projection state is one
restore range, copied whole.

VERIFY, `Custom1` $10ADFF8 (F2) then $10EDFF8 (with bit 18), CACHE, in frames:

| Machine | F2 | F3 |
|---|---|---|
| `a1200-fast`, walk | 125 | 125 |
| `a1200-fast`, opening (7,400 fields) | 3,171 | 3,181 |
| `a1200-030`, opening | 4,664 | 4,832 |
| `a1200-040`, walk | 184 | 198 |
| `a1200-040`, opening | 4,137 | 4,362 |

The `a1200-040`'s 77 restores on the walk, the `a1200-060`'s 374 and its 5,041 over the
opening pass. The opening replay (release `Custom5=1`, `a1200-030`) is the same pass for
pass, and the landing scene draws the same off and on (only the clock differs). Sampled
every 5 fields, the 030 walks 296 and the `a1200-fast` 304 units a second with the clock at
1.00 game seconds a second, with bit 18 off and on (sampled at each publication, 3-second
segments show 2 or 3 whole clock seconds). Release `Custom5=0`: 45 frames on the A500's
walk.

## The view staged in fast memory (plan S4)

With bit 10 (68020 and up, ExpMem in fast memory) the 3D view is drawn into a bitmap in
fast memory and copied to the chip back buffer before it is published (Mercenary 3's S4):
the view writers' 58 loads of the back-buffer pointer $42C00 (Mercenary 3's, mapped by
`tools/m3map.py`) read `_drawbase` instead, which the clear ($59DB8, `_stageclear`) points
at the staging bitmap while the room word $7B34 is negative, else at the chip buffer. The
publication ($599D0, `_stagepublish`) first copies the view's 136 rows of four planes
(5,440 bytes each, 8,000 apart) with `movem`. The panel, the interrupts' text, the menus
and full-screen copies keep the chip pointer, as do the intro's loads ($50BD6, $50FD0) and
three menu loads only Damocles has. The drawing adds row offsets to the pointer's low word,
so the bitmap's low word is $8000 like the chip buffers' ($68000, $78000): a 96 KB slot
holds it at any ExpMem alignment. Space ($7B34 is 0 there) and enclosed rooms draw in chip,
as Mercenary 3's special screens and rooms do.

VERIFY, `Custom1` $10EDFF8 (F3) then $10EE3F8 (with bit 10), CACHE, in frames:

| Machine | F3 | S4 |
|---|---|---|
| `a1200-fast`, walk | 125 | 125 |
| `a1200-fast`, opening (7,400 fields) | 3,181 | 3,193 |
| `a1200-030`, opening | 4,832 | 5,454 |
| `a1200-040`, walk | 198 | 248 |
| `a1200-040`, opening | 4,358 | 5,169 |

The landing scene is pixel-identical with bit 10 off and on (`a1200-030`), and the opening
replay (release `Custom5=1`) the same pass for pass. The `a1200-040`'s 124 restores on the
walk and the `a1200-060`'s 374 pass; the 030 walks 296 and turns 101 units a second with the
clock at 1.00. Release `Custom5=0`: 45 frames on the A500's walk.

## Limitations

The game runs from chip memory as the original, except M1's hot code and M2's tables in
fast memory;
only the instruction cache is enabled.
