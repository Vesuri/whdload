# Damocles and Mercenary 3

Mercenary 3 (1991) is Damocles' engine (1990), extended. Both games run the same frame loop,
renderer and game logic, mostly in the same order, so the Mercenary 3 work
(`games/Mercenary3`) can be transplanted ([plan](plan.md)). Addresses are chip addresses.
Mercenary 3 loads `Disk.1` `$9000..` to `$5350` (its docs use `Disk.1` offsets: chip + `$3CB0`).
Damocles loads `Disk.1` `$9000..` to `$5F40`.

`tools/m3map.py` produced everything here, and every plan step uses it to find its
Damocles sites ([development](development.md#mercenary-3-address-map)).

## The images

| | Mercenary 3 | Damocles |
|---|---|---|
| Image | `$6D7B0` bytes at `$5350` | `$6CBC0` bytes at `$5F40` |
| End of the image | `$72B00` | `$72B00` |
| Memory | 512 KB chip, nothing else | the same |
| Entry from the slave | `$4B100` | `$59472` |

- **Code** (`$42000..$5D8B8` in both): 33,465 of Mercenary 3's 37,862 instructions pair
  with a Damocles instruction in order (88%), and 30,000 of them are byte-identical (79%).
  The pairs that differ mostly name the same variable at a shifted address.
- **The same bytes at the same addresses**: `$45182..$4B31A` (the colour-span fill
  variants, the mask and offset tables at `$49880`, the numeric helpers `$4B134..$4B2E2`
  with the log conversion at `$4B1D4`), the renderer state at `$42C00..` (back-buffer
  pointer `$42C00`, buffer toggle `$42C01`, projection state `$42C04..$42C75`, view sines
  `$42C08..`, rotation matrix `$42C20..$42C67`) with its users, and the trigonometric and log
  tables `$5D8B8..$66104` (the `$60000` and `$64000` bases).
- **Shifted code**: from `$4BD00` on, Damocles' routines run `$480..$1630` bytes below
  Mercenary 3's. Mercenary 3 added about 11 KB of code: the road traffic and passenger
  vehicles (`$50D70..$51D9A`, with the traffic routine `$5125E`), the main-loop head's
  calls `$5A298` and `$50F3A`, a ROM access (`$51E30`), more sound code (`$4B786..$4BCF4`)
  and more. Damocles has about 8.5 KB that Mercenary 3 dropped (`$42000..$42B88`,
  `$50C22..$511EC`, `$584D4..$5886E` and smaller pieces). None of Mercenary 3's patch sites are in it.
- **Variables**: Mercenary 3's block `$6E40..$72E4` is Damocles' `$7804..$7C48`, at offsets
  that grow in steps: `+$9C4` at its start, `+$950` (`$6EE0..$6F9E`), `+$96E`/`+$970`
  (`$6FA2..$704A`), `+$96C` (`$704E..$7176`, with the pose and its render copy), `+$968`
  (`$717E..$71F5`), `+$966`/`+$964` (`$71F8..$72E4`). The object tables below it move by
  `+$B8C` (`$581C` → `$63A8`), the projectile tables by `+$C98` (`$5492` → `$612A`).
- **Render scratch**: the same arrays, but with more entries. Mercenary 3's vertex and edge
  arrays have 150 four-byte entries (`$1898`, `$1AF0`, `$1D48`, …, stride `$258`, up to
  `$4080`). Damocles' have 256 (`$1A40`, `$1E40`, `$2240`, …, stride `$400`), up to just
  below the image (`$5F3F`). A few buffers that Mercenary 3 keeps below its image
  (`$4170..$5330`) are inside Damocles' image (`$83DC..$B21C`).
- **Line plotters**: Mercenary 3's computed-jump plotters (`$80EA..$97EA`) are
  `$94DC..$B23C` in Damocles, `$660` bytes longer. They pair poorly (17%), so the
  relocation tables are regenerated from Damocles' image rather than mapped.

## The frame loop and game time

Damocles has the same frame loop as Mercenary 3 (`games/Mercenary3/docs/internals.md`,
"Frame loop and game time"), instruction for instruction:

- **Frame publication** (`$599D0`): it writes `COP1LC` with one of two copper lists
  (`$517FC`, `$517B0`), waits for the VERTB counter `$516CC` to change, counts the frame in
  `$7AE8`, and stores the fields since the previous frame in `$5162E` (stamp `$5162C`). It
  then copies the frame's 34 palette bytes from `$8EB2`. Graham's slave does not patch this
  copy. Mercenary 3's `_dmaon` defect (its Custom1 bit 0) therefore does not exist here,
  and the game enables its own DMA (`$501F6`, `move.w #$8380,dmacon`).
- **Main loop**: the head is `$5953C` (`move.w $7E1A.w,d7` / `addq.w #2,d7`, six bytes).
  Mercenary 3's head calls two routines first, and its L1 hook replaced the first call.
  Damocles needs a six-byte `jsr` over these two instructions instead.
- **World ticks** (`$595F8`): the fields since the previous frame, clamped to 4..8, go
  into the code word `$5953A`. The loop `$59618..$5963A` runs that many ticks (`$5590E`,
  `$57D66`, the door tick `$5AC74`, `$5A88E`). Mercenary 3 calls its traffic routine
  after the loop. Damocles has no traffic.
- **Modes**: the render copy of the mode `$7A8E` (Mercenary 3 `$7122`) is 1 for walking
  (the tick loop), 0 for vehicles and surface flight (`$597B8`) and 2 for space
  (`$59944`), as in Mercenary 3. The pose block `$7AAE..$7ACD` (mode, X `$7AB2`, Y
  `$7AB6`, Z `$7ABA`, angles `$7ABE..$7AC2`) is Mercenary 3's `$7142..$7161` plus
  `$96C`. Its render copy is `$7A8E..$7AAD`.
- **Drawing**: camera derivation `$58FFC`, view setup `$55D9C`, palette allocation
  `$4FF40`, scene setup `$52B84`, `$545EC`, `$56420`, objects `$52CE4`, room renderer
  `$5A988`, back-buffer clear `$59DB8`, sights `$511EE`, space scene `$52708`, collision
  `$55F2E` (flag `$78A6`, called at `$5973C`).
- **Replays**: the recorded-input mechanism Mercenary 3 uses for passenger flights exists
  here (flag `$7A0C`, input list `$7A08`, keyed to the pass counter `$7AE8`; the readers
  pair with Mercenary 3's). Damocles uses it for its opening: the slave's entry `$59472`
  sets `$599CE`, and the first main-loop pass starts a replay (`$50A4E`, list `$6FD80`). It
  flies the player from the Gamma system to Eris under automatic pilot and lands at the
  Capital City spaceport ("You are disembarked"). On the A500 (shipped slave) it was
  in space at field 680, in surface flight from about field 1,900 (5.3 fields per pass),
  still replaying at field 5,779, and over (walking) by field 7,061.
- **NTSC**: the NTSC `Disk.1` has the same code. Two constants differ (`$5096A`
  `cmpi.w #500` against `#600`, and the clock rate written to `$793C` at `$50A7C` and
  `$59432`), plus data and a few title-picture bytes. One slave serves both, and the
  patch sites are the same.

## The slaves

Graham's Damocles v1.3 slave is the base of the shipped Mercenary 3 slave (Harry, Graham
and Wepl). The boot, the title picture, the keyboard handler, the interrupt exits, the
keyboard pointers, the 68040 indirect calls, the protection call (`jsr $63B00`) and
save/load all correspond, and `tools/m3map.py check` maps the Mercenary 3 slave's sites
onto the Damocles slave's (20 of 20). Mercenary 3's slave adds:

- the DMA enable after a vertical blank (`PL_W $716`, `_dmaon`, with its defect);
- a skipped ROM access (Mercenary 3 only);
- `_subd0`: Mercenary 3's empty delay loop (`move.l #$50000,d0` / `subq.l` / `bne`)
  replaced with raster-line waits. **Damocles has the same CPU-timed loop at `$50A24`,
  unpatched.** It holds an alternative copper list (`$7C14` = `$8F18`) for 327,680
  iterations, about 0.8 s on the A500 and a few milliseconds on a fast 68030. Its callers
  are `$57DEA` and `$57DF8`.

The Damocles slave adds the time trainer (Del). Both slaves leave the polygon clipper's
self-modified limit (`cmpi.w #$9540,d7`, immediate at `$4F316`, written at `$4F4B4` and
`$4F4CC`) alone. That caused Mercenary 3's missing ground on a cached 68040 and 68060 (its
R5), so Damocles probably has the same fault.

## Key addresses

Mercenary 3 chip (its `Disk.1` offset) → Damocles chip. `tools/m3map.py map` gives the
rest.

| What | Mercenary 3 | Damocles |
|---|---|---|
| Main-loop head (L1 hook) | `$5A2E2` (`$5DF92`) | `$5953C` |
| Tick count word, tick loop | `$5A296`, `$5A390` (`$5E040`) | `$5953A`, `$595F8` |
| Frame publication | `$5A7A8` (`$5E458`) | `$599D0` |
| Publication counter, fields, stamp | `$7180`, `$52954`, `$52952` | `$7AE8`, `$5162E`, `$5162C` |
| VERTB counter | `$529F4` | `$516CC` |
| Mode, pose, render copy | `$7122`, `$7142..$7161`, `$7122..$7141` | `$7A8E`, `$7AAE..$7ACD`, `$7A8E..$7AAD` |
| Room-local XYZ | `$7038`, `$703C`, `$7040` | `$79A8`, `$79AC`, `$79B0` |
| Navigation pose (space) | `$702A..$7035` | `$799A..$79A5` |
| Enclosed-room word | `$71CC` | `$7B34` |
| Collision flag, call | `$6F56`, `$5A4D6` | `$78A6`, `$5973C` |
| Vehicle/flight path, space path | `$5A564`, `$5A71A` | `$597B8`, `$59944` |
| Camera derivation | `$59B94` (`$5D844`) | `$58FFC` |
| View setup | `$56C6E` (`$5A91E`) | `$55D9C` |
| Drawing calls | `$5045E`, `$539AE`, `$556F6`, `$572FA`, `$53B0E` | `$4FF40`, `$52B84`, `$545EC`, `$56420`, `$52CE4` |
| Back-buffer clear | `$5AB90` (`$5E840`) | `$59DB8` |
| Collision drawing tail | `$5722A` (`$5AEDA`) | `$56352` |
| Sights | `$5213E` (`$55DEE`) | `$511EE` |
| Space scene; nearest body, pointer | `$536C4` (`$57374`); `$6FAE`, `$6FB6` | `$52708`; `$791C`, `$7924` |
| Door tick | `$5BA74` (`$5F724`) | `$5AC74` |
| Object X, Y, Z, headings | `$581C`, `$5C1C`, `$601C`, `$6C1C` | `$63A8`, `$67A8`, `$6BA8`, `$77A8` |
| Projectile life, velocities | `$5492`, `$54CA`/`$5502`/`$553A` | `$612A`, `$614A`/`$616A`/`$618A` |
| Nearest object | `$71DA`, `$71DE` | `$7B42`, `$7B46` |
| Camera-attached model angles | `$540EE`, `$54122` (`$57D9E`, `$57DD2`) | `$532B8`, `$532EC` |
| Numeric helpers, log conversion | `$4B134..$4B2E2`, `$4B1D4` | the same |
| Projection kernels | `$57380..$57C68` (`$5B030..$5B918`) | `$564A6..$56D8E` |
| Polygon clip limit (R5) | `$4F9BC` (`$5366C`) | `$4F316` |
| Supervisor stack setups | `$5A1B8`, `$5A1DA`, `$5A23C` | `$59486`, `$5949A`, `$594E0`, and `$50A42` (Damocles only) |
| In-game copper lists' DDFSTOP | `$52AEE`, `$52B32` | `$517CE`, `$51812` |
| CPU delay loop | `$52048` (patched) | `$50A24` (unpatched) |
