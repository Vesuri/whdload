# Internals

## Loading

A direct slave (`ws_BaseMemSize` $80000, no ExpMem, no Kickstart). It reads the title
picture (5 planes of 8000 bytes and a 32-colour palette, $9c80 bytes) to $73000 from disk
offset $2c00, or from $2800 when the long at +12 is not $f9f0fa07 there (the second
version; a mismatch at both quits with "wrong version"). It shows the picture through its
own copper list, fades it in, loads the game image ($5e000 bytes from disk offset $dc00, or
$c800 in the second version) to $500, waits 76 frames (or for a button with ButtonWait),
fades out, clears the picture, loads the high scores, patches and jumps to $500.

Addresses here are the game's runtime addresses: disk image offset = address - $500 +
$dc00 or $c800. The image is position-dependent code with absolute addresses; there is no
hunk file.

## The program

Hand-written assembly with absolute addresses. The main loop at $224a runs a state
machine: the state $73a indexes a table at $79e of 16-byte entries (update, draw, enter,
leave), and a task list at $90e runs every pass. States seen: 0 play (and the attract's
demo), $0a the title, $0b the wave select, $0e the high-score roster, $11-$13 the
scoring and text pages.

The level 3 server at $17a0 counts the frames drawn each second ($1884 into $1886, shown
when $742 is set), cycles the text colours $194 and $198, reads the mouse ($188e) or
joystick ($19e0) and calls the music player ($52690). The level 2 server at $1724 is
the keyboard.

## Game time

Every scene ends its frame in the swap at $5dc02: the hit flash ($40ac4), the frame
count, then it clears INTREQ's COPER bit and waits for the copper list ($1bc4) to set it
again at line $e0 before writing the new bitplane pointers. That is the only pacing, and
the game moves by the frame, so it ran as fast as the CPU drew. Fields a frame, measured
with `tools/esb.py frames` (100-field traces):

| Machine | Wave select | Play | Roster page |
|---|---|---|---|
| a500, original | 3 | 2-7, mostly 3-4 | 6 |
| a1200-060, original | 1 (50 frames a second) | 1 | 1 |

On the a1200-060 the attract's whole cycle took about 7 s against the a500's 40. The fix
(below) makes the swap wait until three fields have passed since the last one: at most
16.7 frames a second (PAL), as the Star Wars timing fix does. With it the a1200-060 shows
16-17 frames a second in every state; the a500 keeps its frames of three fields or more,
and the few that took two now take three.

## Slave patches

| Address | Patch |
|---|---|
| $175c | `PL_PS _Keybd` over `lea $1ac4.w,a0`: the keyboard handler's raw key in d0; F10 (`ws_keyexit` $59) quits |
| $455d6 | `PL_PS _SaveHighs` over `move.w #$800e,$73a.w`: saves the high-score table |
| $1806 | `PL_PS FixVblCount` over `jsr $52690`: counts the fields, then the music player |
| $5dc0c | `PL_PSS FixSwapWait,16` over the COPER wait: three fields a frame at least |

| $3f738, $3f748, $3f76a, $47e4e, $47e84, $47eb0, $47ed0, $47f48, $47f7e, $47fa4, $47fc4 | `PL_PSS FixBlitWaitA6,2` over `btst #6,2(a6); bne.s` | BBUSY polls read DMACONR once first |
| $43650, $4377c, $437b4, $437ec | `PL_PSS FixBlitWaitA0,2` over `btst #6,2(a0); bne.s` | the same, in the line drawer |
| $435b2 | `PL_PSS FixPlotStart,2` | the star plot waits for the blitter, then its two instructions |
| $438de | `PL_PS FixVlineStart` | the CPU vertical line waits for the blitter |
| $5c5ac, $5c5f2 | `PL_PS FixDigitStart` | the HUD digits wait for the blitter |
| $5c5a6 | `PL_P FixDigitColour` over `movem.l (sp)+,d1/a0-a4; rts` | the digit colour setter flushes the caches after its opcode copy |
| $43858 | `PL_PSS FixVlineColour,2` over the four moves | the vertical line flushes the caches after its opcode copy |
| $5394a, $53982 | `PL_PSS FixAudioD7,2` over `move.w #$100,d7; dbf d7,*` | the sound effects' DMA waits: 6 to 7 raster lines by the beam |
| $53864 | `PL_PSS FixAudioD0,2` over `move.w #$200,d0; dbf d0,*` | 11 to 12 lines |
| $3f63e, $3f690 | `PL_PSS FixFadeStep,4` over `move.w #$800,d2; subi.w #1,d2; bne` | the pause fade's steps: 86 to 87 lines |

The patches from $1806 on are `src/EmpireStrikesBackFixes.s`, always on. CUSTOM2 (Unlimited
Shields, named as in the Star Wars slave) adds `_PL_Shields`: `PL_NOP $462b0,2` over the
`subq.w #1,d0` of the hit routine $46256. Every hit (the callers at $27fe, $42d56, $42e2c,
$44428, $445e8) goes through it, and it is the only write that lowers the shields $74a
(the wave start sets them to 5 at $5db74); with no shields left a hit ends the game. With CUSTOM1
on a 68020 or better (and the optional ExpMem) `_PL_Smooth` adds the enhanced
framerate's (below, `src/EmpireStrikesBackSmooth.s`):

| Address | Patch |
|---|---|
| $226c | `PL_PS SmTick` over `lea $90e.w,a0; move.w (a0)+,d0`: a tick begins (recording) |
| $5dc02 | `PL_P SmSwap` over `jsr $40ac4`: the tick's frames presented |
| $1806 | `PL_PS SmVbl` over `jsr $52690` (FixVblCount): the field count, then the queued frame shown from its field |
| $2256 | `lea $70000,sp`: `SmInit` writes the main loop's new stack top into $2258 before the patch list (4 KB at the end of ExpMem) |
| $435f2, $43832, $435a0, $43d04, $3f742 | `PL_P` the line, vertical line, plot, horizontal line and clear: recorded |
| $5c56a, $5c5ac, $5c5f2 | `PL_P` the text colour and the glyphs: recorded |
| $47de6, $47f0a, $4630a, $494aa, $5bf90, $5c008, $5b428, $2d04, $470fa, $5c1bc, $5d2c0, $1ed0, $44ccc, $49af0 | `PL_P` the sites (code that writes the screen itself): recorded with its registers |
| $40658 | `PL_PSS SmCount,2` over `move.w $40706(pc),d0; beq.w $406f8`: the countdown read by its address (it runs in the copy, below) |

After the patch list `SmFast` copies the game's code from $3f000 to $45000 (the 3D
models, the line drawer, the plots), as patched, to ExpMem, and makes the calls into it
that traces of play, the wave select, the attract and the menus saw run (123 `jsr` and
`jmp`, absolute long: `SmRelocs`) go to the copy, in the game's code and in the copy.

## Fast-CPU fixes

- **Blitter waits.** The game polls BBUSY right after writing BLTSIZE: the line drawer
  $43624 between its four planes, the shared wait $3f732 that most blits call after
  theirs, the clear $3f742, the blits at $47e40. A fast CPU can read DMACONR before Agnus
  sets the bit and then load the next blit over the running one, or draw with the CPU
  under it. Each poll now reads DMACONR once first (WHDLoad's `BLITWAIT`). The CPU
  drawing (star plot $435d6, vertical line $43908, HUD digits $5c5ac/$5c5f2) waits for
  the blitter first: with the game in Chip RAM and BLTPRI set, a 68000 could not run
  during a blit, while a CPU running from its cache can, and the line drawer returns with
  its last plane's blit running.
- **Self-modified drawing code.** The digit colour setter $5c56a copies a colour's four
  per-plane opcodes (`or.b d1` sets a plane, `and.b d2` clears it; 14 bytes a colour
  at $43a8c, the colour's bits in order) into the HUD digit plots at $5c5dc, $5c62c and
  $5c640, and the vertical line $43832 copies them into its loop at $43908 when the
  colour ($940) changes: the same pattern as Star Wars' plot. With an instruction cache
  the CPU can run the previous colour's opcodes. Both now call `resload_FlushCache`
  after the copy, so the code that runs is still the original's. FS-UAE's a1200-060
  drew the HUD digits in their colours before and after (its cache emulation does not
  show the stale opcodes); a memory dump after play showed these the only code bytes the
  game rewrites.
- **CPU-timed waits.** The sound effects player $53922 switches a channel's DMA off,
  counts 257 passes of `dbf` (the wait for Paula to stop), loads the channel and
  switches DMA on, then counts 257 more before writing the repeat pointer; $53800 counts
  513 after switching one off. A fast CPU counts them in a fraction of a line, before
  Paula has taken the new sample. The pause (Esc, the task at $24e2) fades the palette
  down to $666 and back up in nine steps of $111, each timed by 2048 passes of a
  `subi`/`bne` loop ($3f63e, $3f690), so it was instant on a fast CPU. All of them wait
  by the beam's position now (`FixLines`: elapsed lines, so an interrupt cannot shorten
  them, as it only lengthened the loops), and leave the counter as the loop did. On the
  a500 (`tools/esb.py span`, `keyspan`): the 257-pass loops took 5.7 to 6.5 lines, the
  513-pass one 11.4, a fade step 83 to 88 (traced costs); the waits take 6 to 7 (6.4 to 7.0 on the a1200-060), 11 to
  12 and 86 to 87 (87.2 to 88.7 measured with the stub's overhead). The music player
  ($52690, from the VBL server) switches DMA off and on in different fields and has no
  such wait.
- **Masks.** Unlike Star Wars, every blit that uses the A channel writes BLTAFWM and
  BLTALWM (the line drawer $ffff, the rectangle $43d04 from its tables, $47e40 as a
  long); the shape blits ($47100, $5c1c2) use B, C and D only.
- **The hit flash** ($462e0) starts colour 0 at $777 and subtracts $111 before each
  write, so it ends on black: Star Wars' grey background has no counterpart here. The slave's
`ws_Version` is 17 (Codetapper's was 10), with the header fields that version reads.

The high-score table is 378 bytes at $5b000, stored in `EmpireStrikesBack.highs` with each
byte eor'd with its count down from 378 (`_Crypt`), loaded before the game starts.

## Enhanced framerate

CUSTOM1 (the icons set it), on a 68020 or better: 50 frames a second at the game's own
speed, in every state the game has: the waves (states 0, 1, 2, $03, $08, $09, $0a, $0d
and $15) and their phases' title cards ($04 to $07: a tick or two each, shown when the
wave select timed out or after a wave's end, $75a clear), the wave select ($0b), the
name entry ($0f), the roster ($0e) and the attract's pages ($11 to $14). The
slave asks for an optional ExpMem of about 150 KB (two recordings, a work area, the
main loop's stack, the 3D code's copy and a screen in Fast RAM); without it, or on a 68000, nothing is patched.

- **Recording.** Each tick (one pass of the main loop, from $226c to the swap) still runs
  once, but the drawing routines record their calls instead of drawing (a 16-byte op:
  type, colour, a key, four coordinates, the paired op). Code that writes the screen
  directly is hooked as a site: its registers (screen-relative ones as offsets) and the
  words it reads are recorded, and at replay it runs again from the hook to its `rts`
  with them put back. A site declares its rows (or a routine that works them out from
  the registers: the shape blits), its input registers, and a fixup for what it does
  besides drawing when it is not run (the shield gauge sets the star colour $76a). The
  icons at $5c008 animate after drawing, and the scoring page's scrolling table ($1ed0,
  state $12) steps its scroll $1cae after drawing, so their sites are copies of the
  drawing loops. The roster's badges ($5d2c0) and the wave select's documents ($44ccc)
  work out their rows from a0. The HUD's JEDI letters ($49af0, from the HUD task when
  $746 is 2) record the letters won ($5cf70).
  The cannons read the crosshair ($47db6, $47db8) as it is at the replay: they follow
  it at 50 frames a second, as the crosshair (a sprite) does.
- **The ship's sprite.** Vader's ship in the TIE fighters (state 2) and the ship in the
  flight before them ($15) is sprites 0 and 1 side by side, not lines: $4704a sets their
  control words ($470ba, $470da) from its position ($47046, $47048, which the tick moves),
  $470aa clears them. Written in the tick, the ship moved once a tick and ahead of the
  frames still queued. A recording tick keeps the position (`SmSpr`); each frame queued
  carries it, an in-between frame's interpolated from the tick before's to the nearest
  line and pixel (`SmSprQ`: HSTART counts two pixels, the control word's H0 bit the one,
  which the game leaves clear, as the exact frame does), and the VBL writes it as it
  shows the frame. Clearing them cancels the one queued. Watched field by field (`watch`,
  a1200-030): the approach moves every field, the flight away 1, 2, 1 pixels a field
  (it moved every third field before, then by 2 pixels every field but one in three).
- **Pairing.** Ops are keyed by the object drawn and the place in its model's display
  list (model lines, return $3fab6/$3fb34), by the lattice cell (the ground's dots,
  $5c3ba), by the star's index (space's stars, $45a66, d7), by the object and the line's
  count in it (the fireballs, $443c6/$4457c: returns $44570, $4451e), else by the code
  address, the object (hashed) and their count for that object in the tick (the shots'
  and the game over's lines: one gone does not shift the others' keys). The object is
  $752, the record the game's object loops set, except where the game draws a model
  without setting it (then $752 is the last object set, which changes as the fireballs
  come and go): the asteroids ($2794, their record a0) and the scripted single models
  ($2f2a, $302a, $30fc, $31d6, $3f712: the ship's flights), which the slave names
  itself (`sv_obj`). A hash table pairs each op with the previous tick's op of the same
  key and type (not colour: a face's shade changes), ops of one key in order (each model
  is drawn twice). Lines that moved more than 1024 pixels, dots more than 96 (the
  ground's, space's) or 40 (others) are not interpolated. A model's lines without a pair
  (a face turned into view), and those whose ends before are more than 48 pixels from
  where the model's box puts them (the place in its list drew another edge: an
  asteroid's far side), take their ends before from the model (`SmObjOff`, `em_oprv`):
  an end at a paired line's end now (a corner the faces share) that line's end before,
  else the box of the paired lines' ends now mapped to theirs before (the move and the
  growth of a model coming near). Moving them by the paired lines' mean move instead
  left a fifth of their ends off the model's corners in the in-between frames (an
  approaching asteroid, the recorded ticks simulated: 176 of 856 ends; none by corners
  and box), and a walker passing the camera grows faster than its mean move: most of its
  lines were taken as other edges. A model whose lines mostly miss the box (vertices at
  the camera, projected thousands of pixels out) keeps its pairs. A model whose paired lines moved on average more
  than its size (the smaller of now and before) plus 8 pixels is another one in its
  slot (an asteroid replaced): drawn where it is. A new op is cleared whole: the pairing
  compares all four words, and plots and horizontal lines set fewer (their stale words
  left the ground's dots unpaired).
- **The hit flash.** $40ac4, from the swap, runs while the tick still records: at the
  game over ($73e) it draws the text ($5ca40, lines), which as drawn after the
  recording went into one of the game's screens only (flickering, and left behind in
  the bands).
- **Presenting.** At the swap the recording is drawn at 1/3 and 2/3 of the way from the
  previous one, then exactly. The exact frame goes into the game's back screen
  ($70000/$78000), as the game would have drawn it, and the game's screens are left as
  its swap leaves them. The in-between frames go into two more screens in free Chip RAM,
  $60000 and $67d00: the image ends at $5e500 and the stack sat below $70000, and the
  line drawer adds its offset to the screen's low word, so each screen lies in one 64 KB
  bank. The main loop's stack moves to the end of ExpMem (4 KB; it used 326 bytes in
  every state reached): in Chip RAM, with no data cache, every call and `movem` of the
  replay waited for the chip bus. Each frame is drawn for the first field it can make (by the last frame's
  drawing time) and queued, one at most, while the next is drawn; the VBL server ($1806)
  shows it from its field, writing BPL1PT-BPL4PT before the display starts (the copper
  list at $1bc4 loaded the old pointers at line 0) and the copper list's words. So the
  swap returns once the exact frame is queued, and the next tick's logic overlaps the
  frames still to be shown. An in-between frame is drawn only if the exact frame still
  makes its field after it, and only for a recording that starts with the clear. A tick
  that draws directly (a state not presented, or direct mode) first waits until no frame
  is queued. When more than half of about the last 16 ticks are late, ticks run as the
  default runs them (direct) until a direct tick's work plus a frame fits again, or the
  state changes: direct mode is the scene's (the logo's flight, $14, is late at first;
  the roster after it, smooth, would otherwise have stayed direct: its direct ticks,
  with the game's own glyphs, take about 680 lines).
- **Bands.** A frame is drawn only where it differs from what its screen shows: each of
  25 bands of 8 rows of each of the four screens has a signature (the ops drawn in it,
  as drawn), and only bands whose signature changed are cleared and drawn again, with
  every band of any op drawn. The clear is shared: the CPU clears from the first run of
  bands on, 32 bytes at a time, and whenever the blitter is idle it gets the next 512
  bytes from the last run back (as the game's clear: D only, zeros), until they meet;
  the CPU clears the last block, so the last blit has started before the wait for it.
  This and the glyph queue below run only with ExpMem in Fast RAM: on the stock a1200
  (ExpMem in Chip RAM) the CPU's accesses during the blits slowed them (37 to 42 frames a
  second against 41 to 43), so there the CPU clears alone and the glyphs are drawn
  where they come. Anything else that draws into the game's screens (a direct tick, the
  attract's frames, a draw outside the tick's screen) invalidates their signatures.
- **Planes.** Each screen also keeps, by plane and band, the columns of 10 pixels its
  last frame can have set pixels in (in ExpMem, 400 bytes a screen); the clear clears a
  plane's band only if it has some. The replay's lines are clipped and blitted by the
  slave (as $4397c and $43624, from Fast RAM, with the clip window read once a frame):
  a line blits the planes its colour sets, and the others (zeros) only where a column it
  can set pixels in (in each band it crosses, by its ends, a pixel more each side) has
  pixels in that plane. By bands alone a line blitted 3.9 planes in play; a recorded
  play frame (96 lines, simulated): 2.00 zero planes a line by bands, 1.2 by these
  columns, 0.85 by pixels. Vertical and horizontal lines go to the game's routines.
- **Drawing in Fast RAM.** With ExpMem in Fast RAM, a frame drawn by bands draws its
  runs of lines, plots, vertical and horizontal lines and glyphs (the HUD's text after
  the shield gauge, the text and the 3D scene after the scanner: runs of up to about
  400 ops between the game's calls) into a screen in ExpMem by the CPU, and copies each
  run's bands to the frame's screen (`SmFPre`, `SmFRun`; up to `SM_FRN`, 4, runs a
  frame). A run is taken when four times its ops outweigh 9 a band copied and 15 more a
  band read first (`SM_FRB`, `SM_FRP`): its bands that an op before it drew (the gauge,
  the scanner, a run before it) are read from the screen first, the others are cleared
  in Fast RAM and left out of the screen's clear. The glyphs drawn in Chip RAM took a
  read and a write a byte in each plane, about 25 raster lines a frame of the HUD's
  text on the a1200-030; a glyph at an address outside the screen (`OPF_ABS`) ends a run.
  This is per plane: a band's plane is read only if it has pixels in the screen (the
  columns kept for the clears), and copied back only if the run drew in it (the colours'
  planes, `sv_fpl`) or it had pixels there; a plane neither drew in nor read is then
  marked empty. The bands are the clip window's; a line wholly beyond one of its edges
  counts for none (the game's own clip draws nothing of it).
  The lines step as the blitter's line mode does: the octant, the error term and its
  sign, with the first step's sign the error term's (the game's `BLTCON1` sets SIGN by
  the octant alone; the blitter's lines, the game's and the slave's, take the first step
  by the error term, as a recorded line in the `check` build showed: SIGN's would put
  that step in another column). A pixel sets the colour's planes and clears the others.
  The horizontal lines are $43d04's (the clip, both ends in); the plots and vertical
  lines are the game's own routines, by $936. Measured on the a1200-030 (the `bench`
  build): 16000 bytes from Fast to Chip RAM 41 raster lines, 2000 pixels of lines in
  four planes 16 in Fast RAM (142 into Chip RAM by the CPU); a heavy frame's line blits
  took about 0.7 raster lines a plane. With the glyphs in runs and more runs than one
  (the `timing6` build, ten windows of 700 fields each way, frames by their recording's
  ops): 100-150 ops 88 raster lines a frame (before, 122), 200-250 ops 217 (247),
  300-350 ops 261 (290). The stock a1200 (no Fast RAM) draws as before.
- **The game's code in ExpMem.** The 3D code ($3f000-$45000) runs from its copy
  (above): from Chip RAM each instruction fetch waited for the chip bus. The copy
  reads and writes the game's data by the game's absolute addresses, so variables in
  that range ($3f66c, $3fdba, ...) stay the game's; its PC-relative references stay in
  it. Of those in the range (a linear disassembly), all but four read tables in the
  data; $43852 and $438fc are the vertical line's opcode copy into itself (it runs only
  in the copy: the slave's hooks go on into the copy, `SmJF`), $44888 a string, and
  $40658 a countdown the game writes by its address, now read by it ($40658 above).
  The ops' keys take the game's addresses (`SmUnF`: the model lines' returns $3fab6,
  $3fb34). The game also rewrites three calls in the range by the scene (`move.l
  #routine` into the operand: the jsr at $41672, $3f7b6 or $34f0; the jsr at $4411c,
  $44380 or $443c6; the jmp at $443ba, $4457c or $443c6; from $2948-$295c, $324e,
  $326e and $4921a-$4922e): those eight writes also write the copy, relocated, and
  flush the caches (`SmW`). Before, the copy kept the routines of the scene it was
  copied in, and the probots and walkers did not turn with the camera: over turning
  ticks their move was a median 0.06 of the ground's dots nearby, with the copy left
  out 0.74, now 1.17 (`tools/esb.py opseq` recordings: each object's lines against the
  ground's dots within 60 pixels, in ticks where the dots moved 5 or more; 22 to 157
  samples). A scan of every
  absolute write into executed code in the range found only these.
- **Glyphs.** The HUD's glyphs are replayed by the slave's own routine: the font at
  $5c658, each plane set or cleared by the colour's bit, as the opcodes $5c56a copies
  from $43a8c do, without copying them or flushing the caches. After the exact frame the
  game's setter runs once with the tick's last text colour, as the tick would leave it.
  The half-byte glyphs ($5c5f2) clear their second byte, in the planes the colour lacks,
  by the previous row's first byte (`not.b d2` complements only the low byte, and the
  swaps bring the old one back; row 0 by the caller's d2 bits 16-23, recorded): stars
  next to text are cleared as the game clears them. The glyphs of a string (same
  routine and colour, the next byte) are drawn together, up to the four bytes from the
  first's even address, by longs: in each plane every glyph of a colour only sets or
  only clears, so their masks combine. A frame's glyph runs are queued, not drawn where
  they come, and drawn while a later line's planes are blitted (the CPU otherwise waits
  for the blitter): from its second plane on, and after its last, as long as the blitter
  is busy. An op that draws in a queued run's bands (or anywhere: a site of unknown
  rows, the clear) first has the queue drawn, and the frame's end draws what is left, so
  each pixel ends as drawn in order; a run drawn during a line's blit is in none of the
  line's bands and does not wait for the blitter.

Checked with the `check` and `verify` builds (`development.md`): the exact replay
compared with what the tick drew, and each frame drawn by bands (the extra screens'
included) with the same frame drawn whole. In state 0 on the a1200-030 all 530 exact
frames matched; on the a1200-040 (`verify`, wave 1 picked, then its later phases) all
783, in states 0, 1, 2 and $0a, and all 1289 frames drawn by bands. With the stack in
ExpMem and the glyph runs, on the a1200-030 all 1247 exact frames from the boot
through the wave select into wave 1 and $0a, and all of the attract's 1394 ($0e, $11,
$12, $13, $14); the a1200-040 (`verify`) all 259, in states 0, 1, 2, $0a, $0b, $0e, $12
and $13. Through three waves (40 sweeps of 250 fields from the wave select), the `check`
build matched every exact frame on the a1200-030 (6734, the later phases $03, $08, $09,
$0d and $15 included) and the a1200-040; the `verify` build on the a1200-040 every
frame drawn by bands. Through four waves after a timed-out wave select, the `check`
build on the a1200-030 all 11237 (the title cards $04 to $07 four each); the `verify`
build all 1907 on the a1200-030 and 2363 on the a1200-040, cards included. The name
entry (the `name` build boots into it): all 894 exact frames (`check`) and 171
(`verify`) on the a1200-030. With the slave's line drawer, the planes kept by band
and the shield gauge's rows 0-23: four waves, the `check` build on the a1200-030 all
16319 (every state but $10), the `verify` build on the a1200-040 all 3717 and all 6150
frames drawn by bands. (One `verify` run of the plane masks before the line drawer, of
four on the a1200-040, had one frame drawn by bands differ from it drawn whole; none
since.)

Measured on the a1200-030 in wave play (`tools/esb.py sm` per 250 fields), with the
queue: 2.3 to 2.9 frames a tick in most rounds (before it, with only the game's two
screens, 1.78 over 2008 ticks: half the CPU's time waited for a screen to be free).
A frame costs about 250 raster lines (the `timing` build: lines 50-90, the clear 42,
glyphs 52-67, most of them the blitter's line time, SmPrep 20); heavy scenes (large
models across the screen) still fall to the exact frame only. The a1200-040: 1.75 to
2.3. The stock a1200 presents some in-between frames in light scenes. The game's speed
is the default's: fields a tick against the `direct` build, 3.11/3.08 on the 030,
3.14/3.21 on the a1200 (the same route, different play).

The attract on the a1200-030 (`tools/esb.py sm`, release build): the pages $11 to $14
2.93 to 3.0 frames a tick, the roster 2.69 to 2.73 over three visits (before, as the
default: 1, every third field; with the stack in Chip RAM and each glyph drawn alone,
1.2 to 1.7). A roster frame (the `timing` build) costs about 330 lines, 200 to 220 of
them glyphs: 1.1 lines a glyph alone, 1.54 a run of about two; before, 390 lines, with
SmPrep twice as long. In wave play: 2.42 to 2.82 frames a tick. The stock a1200 falls
to direct mode in many scenes, as before (the build before, the same route: 0.5 to 2.1
frames a smooth tick). The name entry (the `name` build's release twin, 3 s): 3.00
frames a tick, none late or dropped (before, not presented: every third field).

Frame cost in wave play on the a1200-030 (`timing` build, 200-field windows): a line
3.3 raster lines in the game's drawer, 1.7 to 2.0 in the slave's; the shield gauge
declared at rows 0 to 55 had the HUD's top bands (0-3) drawn in 57-100% of frames,
at rows 0 to 23 in 0-39%. A heavy window (97 lines a frame): 344 lines a frame, the
tick's logic 214; before, 56 lines took 323 lines. The release build over twenty
150-field windows of wave play: 37.8 to 50.0 frames a second, 46 on average (before,
ten windows: 36.6 to 50.0, 46). The stock a1200 over four windows: 22.9 to 38.6 (before
15.6 to 34.5).

With the columns and the 3D code in ExpMem (the release build, 150-field windows of
wave play from the same wave pick, the build before alongside; the play differs
between runs): on the a1200-030 twenty windows all 50.0 frames a second (the build
before 38.5 to 50.0, 46.7 on average), twelve more from another pick 49.2 to 50.0; on
the stock a1200 eight windows 22.1 to 45.7, seven of them 40.7 or more and none direct
after the first, at 3.00 fields a tick (before 15.5 to 36.3, up to 90% of ticks direct,
2.96 to 3.57 fields a tick). The `timing` build's ticks of more than 120 ops on the
a1200-030: the logic 0.50 raster lines an op, a frame 0.91 (the slow ticks before,
about 230 to 330 ops: about 0.95 and 1.4, a frame 300 to 630 lines); ticks of about 210
ops now draw three frames of 225 to 290 lines. With them the `check` build on the
a1200-030 matched all 8757 exact frames (states 0, 5, $0a, $0b, $0e, $12, $13), the
`verify` build on the a1200-040 all 2619 exact and all 4216 frames drawn by bands.
With the glyph queue and the shared clear: the `check` build on the a1200-030 all 21960
exact frames, the `verify` build on the a1200-040 all 4037 exact and 6418 drawn by
bands; the release build on the a1200-030 49.1 to 50.0 frames a second over eight
windows. A `timing` window there of about 40 lines a frame: the clear 51 lines, a
glyph 0.23 (queued; drawn during the blits), a frame 174 lines.

Those measurements since the 3D code moved to ExpMem had the objects drawn by the copy's
stale routines (`SmW`, above). With the copy's calls kept and the pairing's fixes, the
release build on the a1200-030 over twelve 100-field windows of wave play: 43.1 to 50.0
frames a second (46.7 on average), 2.94 to 3.08 fields a tick, none direct. The `check`
build on the a1200-030 matched all 14871 exact frames over two runs, the `verify` build
there all 2098 exact frames and all 3490 drawn by bands (a site's replay now holds the
interrupts too, `development.md`: one frame by bands had differed at the cannons before).

With the 3D scene drawn in Fast RAM, at wave 6 (the `timing6` build, eight 250-field
windows of play, CUSTOM2): ticks of about 460 ops draw a frame in 360 to 410 raster
lines (before, about 400 ops took 610 to 700); 45.7 to 49.7 frames a second (before
41.5 to 48.8), the tick's logic now the most (400 to 440 lines in those ticks). The
release build at wave 6 against the build before (`wave6`, twelve 150-field windows
each, the play differing): in states 0 and 1 42.7 to 50.0 (46.9 on average) against
39.0 to 49.7 (45.1). The `check` build on the a1200-030 matched all 1881 exact frames,
the `verify` build all 361 exact frames and all 596 drawn by bands.

Direct mode on the stock a1200 (six windows of 150 fields of wave play each, release
build, `fields` and `sv_all` from `sm`): the game takes 3.26 fields a tick and shows 23.5
frames a second; never going direct (SM_LATE out of reach) 3.41 and 25.2; every tick
direct (`direct`) 3.22 and 15.6: the original itself runs slow there in heavy scenes. On
the a1200-030, in wave play and $0a: 2.5 to 3.0 frames a tick, a late tick in a few
windows, none direct.

## Limitations

The game runs from chip memory as the original; with the enhanced framerate its 3D code
runs from a copy in ExpMem. The game is capped at 16.7 frames a
second; scenes the A500 drew slower stay slower there. The enhanced framerate covers every
state; direct mode (after late ticks) runs a scene as without it.
