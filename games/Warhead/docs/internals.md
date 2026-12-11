# Internals

## The slave

2.0b, built on Wepl's 1.4 (`src/warhead.asm`): a direct disk slave (`WHDLF_Disk`,
`WHDLF_EmulTrap`, `ws_Version` 17 for `ws_config`) with 512 KB of chip memory and no
expansion memory, no Kickstart. Quit key F10. It keeps `_resload` at `$100`. `CUSTOM1`
(Enhanced framerate, in `ws_config`) and the CPU come from `resload_Control` at start.

`_start` loads the boot program ("1000.exe", `$578a8` bytes) from disk offset `$5800` to
`$1172`, applies `.pl` with `resload_Patch` (absolute addresses) and jumps to `$175a`. The
boot program's track loader becomes `_loader`, which reads with `resload_DiskLoad`; when a
read lands at `$6bbc`, the main program, it applies `.plmain`.

The main program is one load: block `$6df` (read to `$6ba4`) holds its block count `$2bc`
and first block `$41c` (`$6bb0`, `$6bb2`), and the boot program reads those `$57800` bytes
from disk offset `$83800` to `$6bbc`. The program then moves itself up by `$ab2` and runs
at `$766e` (the header's first long). Patch lists apply at load time, so a patch for runtime
address R goes to R-`$ab2`, which is how Wepl's `.plmain` writes them.

Addresses here: boot program address A is disk offset `$5800 + A - $1172`. Main program
addresses are **runtime** addresses unless they say "program offset", which is runtime
minus `$766e` (equal to load address minus `$6bbc`); runtime address R is disk offset
`$83800 + R - $766e`. All three were checked against the image and a memory snapshot.

## Patches

`.pl`, the boot program (disk offset; program offset from `$1172`):

| Disk offset | Program offset | Patch | What |
|---|---|---|---|
| `$089a4` | `$31a4` | `PL_ORW $200` | BPLCON0 colour bit in a copper list |
| `$089fa` | `$31fa` | `PL_S $32` | keep WHDLoad's exception vectors |
| `$08a6c` | `$326c` | `PL_P _dmaon` | wait for the vertical blank before the DMACON write |
| `$092a8` | `$3aa8` | `PL_S 8` | skip an illegal `$bfed00` access |
| `$092ce` | `$3ace` | `PL_PS _keyb` | keyboard: quit and debug keys |
| `$092ec` | `$3aec` | `PL_PS _keyback` | keyboard handshake: a 3-line beam wait |
| `$0a030` | `$4830` | `PL_P _delay1` | a CPU-timed delay becomes a 211-line beam wait |
| `$0a8e6` | `$50e6` | `PL_P _loader` | the track loader |

`.plmain`, the main program (disk offset; program offset from `$6bbc`):

| Disk offset | Program offset | Patch | What |
|---|---|---|---|
| `$c0548` | `$3cd48` | `PL_PS _bw1` | blitter wait before a BLTDPT write |
| `$c07f4` | `$3cff4` | `PL_PS _bw2` | blitter wait before a BLTAMOD write |
| `$c44de` | `$40cde` | `PL_S $10` | copylock |
| `$c9aac` | `$462ac` | `PL_W $303c` | extro: `move.w $40,d0` made `move.w #$40,d0` (it hung on the Sirius-5 explosion) |
| `$d6d74` | `$53574` | `PL_ORW $200` | BPLCON0 colour bit |
| `$d6dca` | `$535ca` | `PL_S $32` | keep the exception vectors |
| `$d772e` | `$53f2e` | `PL_S 8` | skip the illegal `$bfed00` access |
| `$d776a` | `$53f6a` | `PL_PS _keyb` | keyboard |
| `$d7788` | `$53f88` | `PL_PS _keyback` | keyboard handshake |
| `$d871c` | `$54f1c` | `PL_P _delay1` | the delay |
| `$d94a2` | `$55ca2` | `PL_P _savegame` | save and load games as `save/game.<n>` files |

The source writes the `.plmain` addresses as `$xxxxx-$ab2` (runtime minus the move); the
table gives the resulting program offsets.

2.0b adds, on every CPU:

- **Sound starts** (`_aud0on`-`_aud3on`). Each channel's sound start enables the channel's
  audio interrupt, then writes the sample's pointer and length and starts its DMA. If a
  request from the channel's last sample is still pending (it arrived while the interrupt
  was off), the interrupt comes between the pointer and the length. The handler takes it
  for the new sample's start and queues the silent loop at `$5b94`, and the length written
  after that plays the program from `$5b94` as noise. On the 68020 and up this happened to
  the second title piece every time. Each `move.w #$80xx,INTENA` becomes `jsr _audNon`
  (plus a `nop`), which clears the channel's request first: in the boot program at program
  offsets `$4886`, `$48fe`, `$4976`, `$49ee` (disk `$0a086`, `$0a0fe`, `$0a176`, `$0a1ee`),
  and in the main program's driver, built the same way, at `$54fc0`, `$5504a`, `$550ac`,
  `$55136`, `$55198`, `$55222`, `$55284`, `$5530e` (disk `$d87c0`, `$d884a`, `$d88ac`,
  `$d8936`, `$d8998`, `$d8a22`, `$d8a84`, `$d8b0e`).

On a 68020 or better:

- **Blitter waits.** `_fixbw` scans the boot program's code (`$1172`-`$6bbc`) at start and
  the main program at its load for the poll `move.w $dff002,d0 / btst #14,d0 / bne.s` (131
  in the main program) and turns each `move.w` into `jsr _bwait`, which reads `DMACONR`
  once before polling (Agnus sets BBUSY a little after the `BLTSIZE` write).
- **The frame pace** (with `CUSTOM1`, `_plfast`). Every scene frame (flight, launch,
  docking, the menu, the sequences: 30 call sites) swaps by `COP1LC` and sets `$102e`, then
  calls `$5af66` (program offset `$538f8`), which waits for the vertical blank to clear it.
  `PL_P` there goes to `_pace`, which also waits until two fields have passed since the
  last frame began (at most one field of credit for a late frame). `$5af5a`, which sets the
  flag and falls into that loop for a one-field delay, goes to `_vbl1`, unchanged in effect.
- **Three screens in flight** (with `CUSTOM1`). The flight loop (`$4c0be`, program offset
  `$44a50`) computed, waited for the vertical blank, cleared its back buffer with the
  blitter (`$443fe`, 800 lines of 20 words, most of a field) and waited for that, then drew
  and swapped (`$5ad2a`). Its swap call (`$4c158`) goes to `_swap3`, which queues the frame
  just drawn and at once starts clearing the third screen, which nothing shows; the clear
  then runs while the next frame computes. Its wait (`$4c102`) goes to `_wait3`, which
  keeps the pace and waits for the clear; the clear after it (`$4c118`-`$4c129`) is skipped.
  The third screen is `$6e7ae`, where the docked scenes, messages, charts and sequences
  build the background they copy each frame, with the game's copper list for it at
  `$5ad06`. Flight never touches it (no access in traces), and every scene that uses it is
  entered through the dispatcher (`$48c80`) and builds it in its set-up. When the frame did
  not draw into the buffer `_swap3` gave it, or came more than 8 fields after the last
  swap, the swap does as the game's (the other of the two screens, cleared after the
  vertical blank). The flight loop's end (in `_floop`, below) waits for the clear and gives
  the next scene the game's two screens again: the tactical scene unpacks into `$1014` and
  copies to `$6e7ae` straight away, and on the 040 that raced the clear.
  The blits that set up without waiting first (copy `$443b6`, clear `$44402`, fill
  `$44442` and `$44476`, bob `$44662` and `$44710`) and the CPU screen copy (`$44a2e`) wait
  for the blitter first. They also note that the frame drew while computing (`$4ced8`
  clears and draws a panel there), and then `_wait3` clears again after the wait, as the
  game did.
- **A fixed 25 Hz tick in flight** (with `CUSTOM1`). The flight loop (`$4c088`-`$4c0bc`)
  goes to `_floop`, which runs the same passes (the frame `$4c0be`, `$5a9b8`, the keyboard
  `$484ec`/`$4851e`, the tests whether to go on) and keeps the field each tick is due in
  (`_tnext`, two fields apart; `_wait3` waits for it). When the tick after the coming one is
  due as well, the coming one runs undrawn, up to 3 in a row; further behind (more than 8
  fields, a sequence in between) time starts again from now. An undrawn pass runs the
  frame's game part before its wait as usual; `_wait3` then goes to `_sktail`, which leaves
  out the stars (`$4ad5c`, `$4cec2`), the objects (`$48142`) and the weapons headup
  (`$5939e`), pure drawing without random numbers or sound, and runs the rest with the
  drawing primitives returning at once (`_skip`: bob `$44560`, character `$5ba8e`, string
  `$5ba56`, HUD lines and points `$46b50`, `$46b78`, `$46912`, `$46964`, target box
  `$4ced8`, fill `$44476`): the flashes (`$4c166`, random numbers and a sound), the HUD
  (`$5923c`), the countdown (`$4c23a`, a counter and a sound), the message line's timer
  (`$4c7e6`), the annunciators (`$4fe80`, counters and sounds by the frame counter) and
  docking (`$5a9d2`). The docking and game over sequences (`$4f02a`, `$4eefe`) draw their own
  frames and end the undrawn mode. The pass counts the frame (`$74b2`, the clock of the
  every-8th and every-64th work), so `$74b2` counts ticks; the slave counts frames drawn in
  the long before `_swap3`. The `VERIFY` test build checks the split: every 16th drawn tick
  it runs the drawn and the undrawn variant from the same saved Chip RAM and compares. It also
  draws the frame a second time through the game's own clipping and compares the pictures.
- **The HUD line no longer changes its own code** (68020 or better). `$46b78` (program offset
  `$3f50a`) picks a line's case by writing a branch displacement at `$46bbc` from the table
  at `$46d3e` and then taking that branch (`$46bba`); with the caches on the branch can run
  stale. `_hline` keeps the displacement, `_hline2` (at `$46bb2`) puts the target into `a0`
  (unused by the cases), computed from its own return address, and `$46bba` is `jmp (a0)`.
- **The text's colour is flushed to the caches** (68020 or better). The text routine
  (`$5ba56`, program offset `$54e9a`) and the colour setter `$5b90c` write the colour's
  branch displacements into `$5bb08` and `$5bb3a` and the character code takes them; with
  the instruction cache on, text could draw in an earlier string's colour (GAME CONTROL's
  menu red with yellow flecks). `_txtc` (at `$5ba72`, `$5b926`) writes the second word and
  flushes the caches when the colour changed; the render pass flushes when restoring the
  two words changed them.
- **The renderer's code runs from Fast RAM** (with `CUSTOM1`, when WHDLoad grants the
  optional 68 KB of ExpMem, `ws_ExpMem` = `-$11000`; the rest of it holds the scenes' lists
  and the launch's nose and picture below). `_reloc`, at load time ($ab2 below the
  run addresses), copies `$45f18`-`$47e44` (program offsets `$3e8aa`-`$407d6`: span fill,
  clipper, lines, rotation, projection, object drawing) after the patches, points its calls
  out (ten to the bob blit `$44560`, one to `$459a0`) at jumps after the copy and puts a jump
  to the copy at its 24 entries from outside. A linear scan of the block found every branch
  out, pc-relative reference and write into it: the jump tables of the span fill stay inside;
  `$46d5e`, `$46d60` and `$47694` are data read and written by absolute address (shared); the
  seed `$47bbc`, read pc-relative, belongs to `$47bbe`, which is not an entry and runs in
  Chip RAM. The `VERIFY` build draws its reference picture with the entries' own code back
  in place (and the game's clipping): identical in 46 frames on the route, tactical view and
  by the station.
- **Frames from the ticks' poses** (with `CUSTOM1` and ExpMem). In flight every tick runs
  undrawn when it is due (`_floop`), and frames draw as fast as they can in between, each
  for the field it will be shown in: the next field, or the one after the last frame's
  (one frame queued ahead at most). The ticks due before that field run first; after 3
  ticks without a frame a frame comes first. A tick due at field D is shown halfway at
  D+1 and with its own poses at D+2 (`_frame`). An undrawn tick leaves out the stars to camera space
  (`$4ad70` at `$4c0f0`, `_t4ad70`: read only by the stars' and second point set's drawing,
  which the render pass redoes). The poses (`_posecopy`, `_uninterp`) and the render pass's
  saves (`_rsave`, `_rrest`) move longs; the pose buffers lie 2 above a long, as the arrays
  do.
- **The flight back buffer cleared from what was drawn** (with `CUSTOM1` and ExpMem). A
  render frame records into its buffer's list (`FLIST` in ExpMem, in the launch's `NOSE`:
  three lists, one per buffer, `_frecst` to `_frecend`) the stars' bobs and points, each
  polygon's box (`_rpoly` at the span fill `$46458`: its clipped corners) and each disc's
  (`_rdisc` at `$46d62`: centre and radius); anything else drawn (text, HUD lines, fills)
  marks the list whole. A list not whole and covering at most `FAREA` words of a plane
  (a quarter of the screen) is cleared by the CPU at that buffer's next frame (`_fclr`
  from `_rclr`), and `_swap3` does not start the blitter's clear for it. The lists are
  dropped when the flight loop starts and when a pass is the game's own (`.classic`).
  Test builds: `FSCAN` counts the words left set after each partial clear (`tmp/fscan.sh`),
  `FLOG` logs each frame's field, start and end fields.
- **The faces' sort** (`$47628`, from `$47af4`): a stable merge sort in ExpMem (`_fsort`,
  in the launch's `PIC`, free in flight), the same order as the game's bubble sort, which
  never swaps equal depths (more than 512 faces: an insertion sort in place). The
  `SORTCHK` build runs the bubble sort on a copy and compares.
- **The faces' culling** (`$47494`, from `$47838`): `_cull`, its temporaries in registers
  instead of `$10b6`-`$10d0`, without the copy of each visible face to `$1ab0` (nothing
  reads it). The `CULLCHK` build runs the game's culling first and compares the list.
- **The vertices to camera space** (`$47172`): `_rot` copies the matrix and offsets
  (`$1166`-`$1189`) to the slave once a call and reads them there.
- **Bobs** (`$44560`, through `_sk44560`): `_cbob` draws one the game would blit unclipped,
  1 or 2 words wide, with the CPU (32-bit reads and writes of the screen), after waiting
  for the blitter and noting the blit in `_drawn` as `_bwg2` does; the rest go to the
  game's four blits. The `BOBCHK` build draws each by the CPU, keeps the result, puts the
  area back, lets the game blit it and compares.
- **What a frame records** for the next one's partial clear or restore: points (also the
  dust's two-row ones), bobs, polygon and disc boxes, characters (`_recch`), horizontal
  lines (`_rechl`, the row) and vertical ones (`_recvl`, the word column); a fill, the
  target box or too many entries give it up (`_recall`). The `RSCAN` build compares each
  buffer `_rput` restored with the picture.
- **A sound restart's wait** (`$5c58a`): `_delay8`, 8 lines instead of 1.4's 211.
- **The tactical and long-range views** (`$4c2f6`, `$4c340`: `_tloop`, `_mloop`, one
  `_vloop`): ticks undrawn when due (the pass to its frame wait, `_wait3t`, `_wait3m`, then
  its game parts; the long-range `$4c6a8` runs in them, as it counts `$11d2` for the target
  lock), frames by `_tframe` (`_trframe`, `_mrframe`: the pass's presentation and drawing in
  a render pass, the picture put back by `_rput`, the swap `$5ad3e`); the long-range camera
  `$7b60` halfway in a halfway frame.
- **A render frame** (`_rframe`) is the render
  pass `_rbody` (the frame's presentation and drawing, the variables they write saved and
  restored, sound starts outside interrupts skipped), then `_swap3` without counting a
  tick (`_nofc`). The poses are the object table `$682a`, the positions `$649a`, `$6532`,
  `$65ca` and the orientations `$6b6e` (9 words) of the 38 objects, kept before each tick
  (`_snap`); an object that changed or moved more than 2048 units in the tick is drawn
  where it is. Without ExpMem the ticks draw (the drawn tick with catch-up).
- **The ship title and GAME CONTROL at 50 frames a second** (with `CUSTOM1` and ExpMem).
  Both copied their whole picture (`$6e7ae`, 32000 bytes, `$443b2`) into the back buffer
  each frame, about a field of blitter time, to draw a little on it: the title its stars
  (pixels where the picture is black, `$476c2`), GAME CONTROL the pointer (`$493e8`, 19
  rows). Each buffer now keeps what was drawn into it (`TLIST` in ExpMem, `_gy`) and gets
  only that back from the picture (`_ttclr`, `_gcclr`); its first frame, or one after more
  than 4 fields, copies the whole picture. Their frame waits (`$4ec10`, `$49108`) wait a
  field (`_vwait`), not the 25 Hz pace, and the title's stars step 10 a field gone by
  (`_ttstep`), not 20 a frame.
- **The docked view and the launch on a fixed tick** (with `CUSTOM1` and ExpMem). Both
  ran their logic (`$4acbc`) once a frame and copied the whole dock picture each frame
  with the blitter (about a field), at 25 frames a second docked (the 25 Hz pace), 25 then
  17 in the launch (13 on the A500). `_dock` (at `$4aa26`) and `_launch` (at `$4aa72`)
  run that logic as a tick every 2 fields (91 in the launch, as before; `$74b2` counted
  once each) and draw two frames a tick: halfway (the stars' orientation halved, the
  launch's gantry and platform half a step) as a render pass, then the tick's own. What
  a frame draws through the hooked primitives is recorded per buffer (`_recbob`,
  `_recpt`; anything else means the whole picture next time) and the next frame into that
  buffer gets only that back from the picture (`_rput`). In the launch's falling gantry
  the CPU writes each row above the nose's bottom once (`_p2put`, `_p2rows`): the gantry
  from a copy of the dock picture in ExpMem (`PIC`), the platform bob `$322f6` (320 by 71,
  a third of a field by the blitter) from a copy shifted a pixel as the clipped blit draws
  it (`NOSE`, built by `_nbuild` at the launch's start), over the gantry or over black;
  below, only what was drawn there is cleared. The blit leaves the screen's last 16
  columns undrawn but on the bob's bottom row (its next row's first write puts back the
  word it read before the row's last write landed); `NLAST` keeps that word for the
  bottom row. The buffers before the stars matched the blitter's byte for byte at every
  frame from h 7 to 58 on the 040.
- **The chart, the catalog and the tech sheet** (with `CUSTOM1` and ExpMem) copied their
  whole picture each frame too. The solar system chart (`_chent`, `_chput`, `_chswap`,
  `_chsel`) and the tech sheet (`_tsset`, `$4be72` and `$4bef6` to `_chput`, `$4bee2` and
  `$4bf3c` to `_chswap`) use the docked view's lists (`_rput`), restoring the box around
  all of a list's areas in longs when that is smaller than their sum (`_runion`: a large
  object's faces overlap); text and bobs drawn into the picture (`$100c` = `$6e7ae`) are
  added to both buffers' lists (`_pinch`, `_pinbob`). The tech sheet turns its object 4
  degrees a frame (`$4700e` on `$1178`) and its opening steps 32 times towards the last
  pose; `_tshalf` (from `$4be6c` and `$4bef0`) draws a frame halfway (2 degrees, on a copy
  of the matrix; the opening's angles half a step back) only when the last frame's time,
  read from the beam (`_tnow`), says it is shown before the next is due. The catalog
  (`_dcent`, `_gcclr`, `_dcdraw`) is GAME CONTROL's shape, a frame a field; an item's tech
  sheet then waits for the opening click to end (`_tsent`, `_tsbtn`). The tests for ExpMem
  in these patched routines keep d0 (`EXPT`): the game's code after them divides d0 by a
  word (the catalog's click, `$4b78e`), which overflowed with ExpMem's address above.
- **Polygons on the screen are not clipped** (with `CUSTOM1`). The clipper (`$465e6`,
  program offset `$3ef78`) clips against the four screen edges in four passes, each copying
  the corners that are inside, then fills (`$46458`) from the last copy. `_clip` fills a
  polygon whose corners are all on the screen (0-319, 0-199) straight from its corners: the
  passes would copy it unchanged.
