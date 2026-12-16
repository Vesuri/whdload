;---------------------------------------------------------------------------
; Enhanced framerate (CUSTOM1=1, on a 68020 or higher; the slave's version 2,
; SPS 2466, only): docs/internals.md, "Enhanced framerate".
;
; The balls already move in real time (one shot record a field). The camera
; advanced a fixed step per frame drawn; here it advances by the fields the
; frame took (ENH_N, counted at the swap), at one original step every
; CAMERA_FIELDS fields, so it moves at the same speed at any frame rate and
; only more smoothly where frames come faster:
;   - the camera icons (heading, pitch, distance; $adba-$b344) and their
;     speed-up ramp ($5b0a),
;   - the TV camera's pitch steps ($930e, $9568 and its modes) and its frame
;     count before the cut to the overview ($61e8),
;   - the camera moves ($bfbc): from where they start to the target in
;     (steps) x CAMERA_FIELDS fields.
; The swap takes every 68020 or better as speed class 0 (a frame may take one
; field), whatever the boot benchmark measured on its Chip-bus timing.
; Steps scaled from per frame to per field carry their remainders, so that
; nothing is lost over a move.
;
; With Fast memory (the optional expansion memory outside Chip RAM) the frame
; routine draws the 3D view into a buffer there and copies it to the Chip
; back buffer once, before the icon panel ($9c4e) draws into both screens:
; the backdrop fill and the fillers' read-modify-writes then cost no Chip
; bus. For the frame's duration the back buffer ($5f12), its line table
; ($5f16) and the back buffer's lines in the balls' line table ($56b10 or
; $570a0) point to the Fast buffer. The copy takes the lines the backdrop
; fill rewrote (from where it left a6 to $140ce) and line 199 ($3b944), the
; whole line or, in the narrow view ($5aa4), the view's 256 pixels.
;---------------------------------------------------------------------------

CAMERA_FIELDS	= 3		; fields an original camera step takes: 3 = 16.7 Hz
ENH_SWAPEND	= 300		; PAL: the swap may also go on lines 263 to this
				; (the window the copper interrupts open is 249-261)
ENH_NMAX	= 6		; a frame counts at most this many fields (a frame
				; after a pause, a shot's computation, say)

; the game's (version 2)
G_FIELD		= $59fa		; word: the VBL's field count
G_FIELDS_SWAP	= $5a44		; word: fields since the swap (the swap clears it)
G_5A14		= $5a14
G_RAMP		= $5b0a		; word: the camera icons' speed-up, 0-30 step 2
G_TVCOUNT	= $61e8		; word: the TV camera's frames with the ball still
G_HEADING	= $4f36		; word: camera heading, 23040 = 360 degrees
G_PITCH		= $4f38
G_DISTANCE	= $4f34
G_MOVE_LEFT	= $5b46		; word: the camera move's steps left (15 or 7)
G_DRAWMODE	= $5a34
G_ADD_HEADING	= $b08a		; d0: add to the heading (wraps)
G_ADD_PITCH	= $b09a		; d0: add to the pitch (clamped)
G_ADD_DISTANCE	= $b0da		; d0: add to the distance (clamped)
G_NORM_ANGLE	= $b034		; d0: wrap to 0-23039
G_FRAME		= $3b646	; the frame routine
G_FRAME4	= $63ca		; its variant for draw mode 4
G_MOVE_LAST	= $c080		; the camera move's last frame: on the target
G_BACK		= $5f12		; long: the back buffer
G_LINES		= $5f16		; long: its line table (200 line addresses)
G_BUFSEL	= $5a0e		; word: 0 or 4, the buffers' order
G_VIEWBOTTOM	= $140ce	; word: the view's last line
G_NARROW	= $5aa4		; word: the narrow view (the side panel shown)
G_BALLTAB0	= $56b10	; the balls' line tables, for the back buffer
G_BALLTAB4	= $570a0	; with G_BUFSEL 0 and 4
G_BALLTABS	= $568a0	; the first entry of G_BALLTAB0 (line -156)
G_BALLDUMMY	= $57630	; where off-view lines draw
G_BALLBUILD	= $15956	; builds both tables for the view
G_FILL		= $160e2	; the fillers' mask tables, built by G_FILLBUILD
G_FILLEND	= $169e2
G_FILLBUILD	= $159be
G_BVAR		= $1507c	; the ball drawing's variables ($1507e-$150a3)
G_BVAREND	= $150a4
G_PANEL		= $9c4e		; the icon panel, drawn into both screens
G_BACKDROP	= $3b802	; the backdrop fill (a6: the top line it filled)

ENH_LINE	= 160		; bytes a line: 4 interleaved planes of 40
ENH_FBUF	= $100		; in the expansion memory: the frame (200 lines;
				; the backdrop fill writes line -1 too)
ENH_FLINES	= ENH_FBUF+200*ENH_LINE	; its line table
ENH_FBTAB	= ENH_FLINES+200*4	; the balls' line table for it (868
					; entries as the game's, line 0 at +$270)
ENH_FFILL	= ENH_FBTAB+868*4	; the span fillers' tables ($160e2-$169e1)
ENH_FBVAR	= ENH_FFILL+G_FILLEND-G_FILL	; the ball drawing's variables
ENH_FEND	= ENH_FBVAR+G_BVAREND-G_BVAR
ENH_FCODE	= (ENH_FEND+$400+15)&-16	; the 3D view's code (after ENH_TIMING's
					; ring of 256 longs at ENH_FEND)

	MACHINE	MC68020

;---------------------------------------------------------------------------

_enh_pl_v2	PL_START
	PL_PSS	$3b766,enh_Swap,2	; the swap: count the frame's fields
	PL_PSS	$3b7ca,enh_Swap,2	; and the swap that does not wait
	PL_L	$3b720,$74004e71	; moveq #0,d2, nop: speed class 0 whatever
					; the boot benchmark ($28446) measured
	PL_PS	$3b75a,enh_Window	; tst.w $3b71a, beq.s: the swap's window
	PL_NOP	$3b760,2
	PL_PS	$adfc,enh_IconHeading	; camera icons: the step per field
	PL_PS	$ae36,enh_IconPitch
	PL_PS	$ae5c,enh_IconPitch
	PL_PS	$b320,enh_IconDistance
	PL_PS	$b344,enh_IconDistance
	PL_PSS	$ad52,enh_Ramp,10	; and their speed-up
	PL_PS	$93d4,enh_TvPitch	; the TV camera's pitch
	PL_PS	$9634,enh_TvPitch
	PL_PS	$93a8,enh_TvCount	; its count of frames with the ball still
	PL_W	$93ae,$602a		; bra.s $93da
	PL_P	$c01e,enh_Move		; the camera moves, by time
	PL_END

_enh_fast_pl_v2	PL_START		; with Fast memory: the frame drawn there
	PL_PS	$3b646,enh_FrameIn	; clr.w $62ea, jsr $647a.w
	PL_NOP	$3b64c,2
	PL_PS	$3b69c,enh_Backdrop	; jsr $3b802
	PL_PS	$3b6b8,enh_Backdrop
	PL_PS	$3b6e8,enh_FrameOut	; jsr $9c4e
	PL_PS	$150e0,enh_BallTab0	; lea $56b10,a0
	PL_PS	$150ee,enh_BallTab4	; lea $570a0,a0
	PL_PS	$f60a,enh_BallBuild	; jsr $15956
	PL_PS	$185c2,enh_BallBuild
	PL_PS	$173a8,enh_FillBuild	; jsr $159be
	PL_P	$27772,enh_FillBuild	; jmp $159be
	PL_END			; and enh_FastInit sets enh_fillrefs' and
				; enh_bvarrefs' operands

; VERIFY builds (-DVERIFY, any CPU, the option on or off): the random number
; generator ($3c8b6) leaves out the field count ($59fa), the beam position
; (VHPOSR) and the copper interrupt count ($5a0c), and starts again from the
; same state at every rack ($8d84; the title and the menus call it in real
; time), so that a demo game plays the same shots in every run, on every
; machine and with every build.

	IFD	VERIFY
_verify_pl_v2	PL_START
	PL_NOP	$3c8e6,4		; add.w $59fa,d0
	PL_NOP	$3c908,6		; add.w $dff006,d0
	PL_NOP	$3c90e,4		; add.w $5a0c,d0
	PL_PS	$8d84,verify_Rack	; lea $8cf6,a1
	PL_END

verify_Rack	clr.w	$5a52.w			; the call count
		move.l	#$09d8eb48,$3c8b0	; the three seeds, as loaded
		move.w	#$6c88,$3c8b4
		lea	$8cf6,a1
		rts
	ENDC

;---------------------------------------------------------------------------
; The swap's window: the original's, lines 249-261 (the copper interrupts at
; those lines set and clear $3b71a), and on PAL also lines 263-ENH_SWAPEND.
; The display ends at line 251 and the VBL loads the shown buffer ($5f0e)
; into the bitplane pointers, so a swap there shows on the same field; a
; frame just over a field then waits to the end of the field, not a field
; more. NTSC fields end at line 262.

enh_Window	tst.w	$3b71a
		bne.b	.ok
		move.l	d0,-(a7)
.w		tst.w	$3b71a
		bne.b	.ok0
		move.l	$dff004,d0
		lsr.l	#8,d0
		and.w	#$1ff,d0
		cmp.w	#263,d0
		blo.b	.w
		cmp.w	#ENH_SWAPEND,d0
		bhi.b	.w
.ok0		move.l	(a7)+,d0
.ok		rts

;---------------------------------------------------------------------------
; The swap, both kinds: the original's clr.w $5a44, clr.w $5a14, and ENH_N:
; the fields since the previous swap, at most ENH_NMAX.

enh_Swap	clr.w	G_FIELDS_SWAP.w
		clr.w	G_5A14.w
		movem.l	d0/a0,-(a7)
		lea	enh_last(pc),a0
		move.w	G_FIELD.w,d0
		sub.w	(a0),d0
		add.w	d0,(a0)			; enh_last = the field now
		cmp.w	#ENH_NMAX,d0
		bls.b	.n
		moveq	#ENH_NMAX,d0
.n		move.w	d0,enh_n-enh_last(a0)
		movem.l	(a7)+,d0/a0
		rts

;---------------------------------------------------------------------------
; IN:	d0.w = an original per-frame step, a1 = its remainder (word)
; OUT:	d0.w = the step for ENH_N fields: step x ENH_N / CAMERA_FIELDS, the
;	remainder carried to the next call

enh_Scale	move.l	d1,-(a7)
		muls.w	enh_n(pc),d0
		move.w	(a1),d1
		ext.l	d1
		add.l	d1,d0
		divs.w	#CAMERA_FIELDS,d0
		swap	d0
		move.w	d0,(a1)
		swap	d0
		move.l	(a7)+,d1
		rts

ENH_SCALED	MACRO			; \1: the game's routine, \2: the remainder
		move.l	a1,-(a7)
		lea	\2(pc),a1
		bsr.b	enh_Scale
		move.l	(a7)+,a1
		jmp	\1
		ENDM

enh_IconHeading	ENH_SCALED	G_ADD_HEADING,enh_r_head
enh_IconPitch	ENH_SCALED	G_ADD_PITCH,enh_r_pitch
enh_IconDistance ENH_SCALED	G_ADD_DISTANCE,enh_r_dist
enh_TvPitch	ENH_SCALED	G_ADD_PITCH,enh_r_tvpitch

;---------------------------------------------------------------------------
; The icons' speed-up: +2 every CAMERA_FIELDS fields up to 30 (the original:
; +2 a frame).

enh_Ramp	movem.l	d0/a0,-(a7)
		lea	enh_r_ramp(pc),a0
		bsr.b	enh_Ticks
		add.w	d0,d0
		add.w	G_RAMP.w,d0
		cmp.w	#30,d0
		ble.b	.set
		moveq	#30,d0
.set		move.w	d0,G_RAMP.w
		movem.l	(a7)+,d0/a0
		rts

; The TV camera's frames with the ball still: +1 every CAMERA_FIELDS fields.

enh_TvCount	movem.l	d0/a0,-(a7)
		lea	enh_r_tvcount(pc),a0
		bsr.b	enh_Ticks
		add.w	d0,G_TVCOUNT.w
		movem.l	(a7)+,d0/a0
		rts

; IN:	a0 = a remainder (word)
; OUT:	d0.w = the original steps due in ENH_N fields, the rest carried

enh_Ticks	moveq	#0,d0
		move.w	enh_n(pc),d0
		add.w	(a0),d0
		divu.w	#CAMERA_FIELDS,d0
		swap	d0
		move.w	d0,(a0)
		clr.w	d0
		swap	d0
		rts

;---------------------------------------------------------------------------
; The camera move, replacing its loop ($c01e-$c07e): $bfbc has set the steps
; (heading $5b2e, pitch $5b30 and distance $5b32 per step, x and z $5b34 and
; $5b38 in 16.16), the camera's x and z ($5b3c, $5b40 in 16.16) and the steps
; left ($5b46: 15 or 7). The original draws a frame per step and the target
; after the last; here the frame shows the camera k/CAMERA_FIELDS steps on,
; k the fields from the move's start to the next field (the soonest the
; frame can be shown), and the target once that reaches the last step.

enh_Move	movem.l	d0-d7/a0,-(a7)
		lea	enh_mv(pc),a0
		move.w	G_FIELD.w,(a0)+		; start
		move.w	G_MOVE_LEFT.w,d0
		addq.w	#1,d0
		mulu.w	#CAMERA_FIELDS,d0
		move.w	d0,(a0)+		; the fields to the target
		move.w	G_HEADING.w,(a0)+
		move.w	G_PITCH.w,(a0)+
		move.w	G_DISTANCE.w,(a0)+
		move.l	$5b3c.w,(a0)+		; x, z
		move.l	$5b40.w,(a0)+
.frame		lea	enh_mv(pc),a0
		move.w	G_FIELD.w,d7
		sub.w	(a0),d7
		addq.w	#1,d7			; the next field
		cmp.w	2(a0),d7
		bhs.w	.last
		ext.l	d7			; k
		move.l	$5b34.w,d0		; x: x0 + step x k / fields
		muls.l	d7,d0
		divs.l	#CAMERA_FIELDS,d0
		add.l	10(a0),d0
		move.l	d0,$5b3c.w
		swap	d0
		move.w	d0,$4f2e.w
		move.l	$5b38.w,d0		; z
		muls.l	d7,d0
		divs.l	#CAMERA_FIELDS,d0
		add.l	14(a0),d0
		move.l	d0,$5b40.w
		swap	d0
		move.w	d0,$4f32.w
		move.w	$5b32.w,d0		; distance: d0 - step x k / fields
		muls.w	d7,d0
		divs.w	#CAMERA_FIELDS,d0
		neg.w	d0
		add.w	8(a0),d0
		move.w	d0,G_DISTANCE.w
		move.w	$5b2e.w,d0		; heading: h0 + step x k / fields
		muls.w	d7,d0
		divs.w	#CAMERA_FIELDS,d0
		add.w	4(a0),d0
		jsr	G_NORM_ANGLE
		move.w	d0,G_HEADING.w
		move.w	$5b30.w,d0		; pitch: p0 - step x k / fields,
		muls.w	d7,d0			; through the game's clamp
		divs.w	#CAMERA_FIELDS,d0
		neg.w	d0
		add.w	6(a0),d0
		sub.w	G_PITCH.w,d0
		jsr	G_ADD_PITCH
		movem.l	(a7),d0-d7/a0
		cmp.w	#4,G_DRAWMODE.w
		bne.b	.f
		jsr	G_FRAME4
		bra.w	.frame
.f		jsr	G_FRAME
		bra.w	.frame
.last		clr.w	G_MOVE_LEFT.w		; the original's last frame, on
		movem.l	(a7)+,d0-d7/a0		; the target: it counts $5b46
		jmp	G_MOVE_LAST		; to -1 and ends the move

;---------------------------------------------------------------------------
; The Fast buffer. enh_FastInit (from _p1, d0 = the expansion memory) builds
; its line table.

enh_FastInit	movem.l	d0-d1/a0-a1,-(a7)
		lea	enh_fast(pc),a0
		add.l	#ENH_FBUF,d0
		move.l	d0,(a0)
		move.l	d0,a0
		add.l	#ENH_FLINES-ENH_FBUF,a0
		move.w	#200-1,d1
.l		move.l	d0,(a0)+
		add.l	#ENH_LINE,d0
		dbf	d1,.l
		bsr.w	enh_BallFast
		bsr.w	enh_FillFast
		lea	enh_fillrefs(pc),a0	; the fillers' lea operands to the
		move.l	enh_fast(pc),d1		; copies
		add.l	#ENH_FFILL-ENH_FBUF-G_FILL,d1
		bsr.w	enh_Relocate
		lea	G_BVAR,a0		; the ball variables: copied, and
		move.l	enh_fast(pc),a1		; every reference to the copy
		add.l	#ENH_FBVAR-ENH_FBUF,a1
		move.l	a1,d1
		sub.l	a0,d1
		moveq	#(G_BVAREND-G_BVAR)/4-1,d0
.v		move.l	(a0)+,(a1)+
		dbf	d0,.v
		lea	enh_bvarrefs(pc),a0
		bsr.w	enh_Relocate
		movem.l	(a7)+,d0-d1/a0-a1
		rts

; The 3D view's code in Fast RAM. After every patch list, enh_CodeFast copies
; the frame routine's call tree (src/fastcode.i, from tools/fastcode.py) to
; ENH_FCODE, points the copy's operands that name copied code (and the data
; the copy must keep: two variables and two tables of code addresses) at the
; copies, replaces the copy's calls through the ball structures' routine
; pointers with calls to stubs that go to the copy, replaces the copy's two
; PC-indexed reads of the view's limits ($140a4, which the game writes in Chip
; RAM) with calls to stubs that read the Chip RAM table, points the slave's own calls
; of the panel and the backdrop fill at their copies, and makes the frame
; routine's entry jump to its copy. The rest of the game's data stays where it
; is. -DENH_NOFASTCODE leaves the code in Chip RAM (for tools/framecheck.py's
; snapshots).

enh_CodeFast
	IFND	ENH_NOFASTCODE
		movem.l	d0-d3/a0-a2,-(a7)
		move.l	enh_fast(pc),d0
		add.l	#ENH_FCODE-ENH_FBUF,d0
		lea	enh_fcbase(pc),a0
		move.l	d0,(a0)
		lea	fc_blocks(pc),a2
.block		movem.l	(a2)+,d0-d2		; start, end, offset
		tst.l	d0
		beq.b	.ops
		move.l	d0,a0
		move.l	enh_fcbase(pc),a1
		add.l	d2,a1
		sub.l	d0,d1
		lsr.l	#1,d1
		subq.l	#1,d1
.copy		move.w	(a0)+,(a1)+
		dbf	d1,.copy
		bra.b	.block
.ops		lea	fc_ops(pc),a2
.op		move.l	(a2)+,d0
		beq.b	.calls
		bsr.w	enh_ToCopy
		move.l	d0,a0
		move.l	(a0),d0
		bsr.w	enh_ToCopy
		move.l	d0,(a0)
		bra.b	.op
.calls		lea	fc_calls(pc),a2
.call		movem.l	(a2)+,d0-d1		; address, displacement
		tst.l	d0
		beq.b	.slave
		bsr.w	enh_ToCopy
		move.l	d0,a0
		lea	enh_Call20(pc),a1
		cmp.w	#$20,d1
		beq.b	.stub
		lea	enh_Call24(pc),a1
.stub		move.w	#$4eb9,(a0)+		; jsr stub
		move.l	a1,(a0)
		bra.b	.call
.slave		lea	fc_stubs(pc),a0		; the stubs after the blocks, and
		move.l	enh_fcbase(pc),a1	; jsr stub; nop; nop at the
		add.l	#FC_SIZE,a1		; sequences they replace
		moveq	#FC_STUBS/2-1,d0
.stubs		move.w	(a0)+,(a1)+
		dbf	d0,.stubs
		lea	fc_patches(pc),a2
.patch		movem.l	(a2)+,d0-d1		; address, stub's offset
		tst.l	d0
		beq.b	.panel
		bsr.w	enh_ToCopy
		move.l	d0,a0
		add.l	enh_fcbase(pc),d1
		add.l	#FC_SIZE,d1
		move.w	#$4eb9,(a0)+
		move.l	d1,(a0)+
		move.l	#$4e714e71,(a0)
		bra.b	.patch
.panel		move.l	#G_PANEL,d0
		bsr.w	enh_ToCopy
		lea	enh_panel+2(pc),a0
		move.l	d0,(a0)
		move.l	#G_BACKDROP,d0
		bsr.w	enh_ToCopy
		lea	enh_backdrop+2(pc),a0
		move.l	d0,(a0)
		move.l	#FC_ENTRY,d0
		bsr.w	enh_ToCopy
		move.w	#$4ef9,FC_ENTRY		; jmp to the copy
		move.l	d0,FC_ENTRY+2
		movem.l	(a7)+,d0-d3/a0-a2
	ENDC
		rts

; d0 = an address: in a block, its copy's; else unchanged.

enh_ToCopy	movem.l	d1-d3/a1,-(a7)
		lea	fc_blocks(pc),a1
.find		movem.l	(a1)+,d1-d3
		tst.l	d1
		beq.b	.out
		cmp.l	d1,d0
		blo.b	.find
		cmp.l	d2,d0
		bhs.b	.find
		sub.l	d1,d0
		add.l	d3,d0
		add.l	enh_fcbase(pc),d0
.out		movem.l	(a7)+,d1-d3/a1
		rts

; The copy's movea.l $20/$24(a2),a2; jsr (a2): the ball routine's copy when it
; has one. Registers as the original's (a2 = the routine called), flags kept.

enh_Call20	movea.l	$20(a2),a2
		bra.b	enh_CallA2
enh_Call24	movea.l	$24(a2),a2
enh_CallA2	move.w	ccr,-(a7)
		move.l	d0,-(a7)
		move.l	a2,d0
		bsr.w	enh_ToCopy
		move.l	d0,a2
		move.l	(a7)+,d0
		move.w	(a7)+,ccr
		jmp	(a2)

; The slave's calls of the game's panel and backdrop fill (enh_CodeFast points
; them at the copies).

enh_panel	jmp	G_PANEL
enh_backdrop	jmp	G_BACKDROP
enh_fcbase	dc.l	0

	INCLUDE	fastcode.i
	IFGT	ENH_FCODE+FC_SIZE+FC_STUBS+EXPMEM_SIZE
	FAIL	"EXPMEM_SIZE too small"
	ENDC

; IN:	a0 = a list of addresses of absolute long operands (0 ends it),
;	d1 = what to add to each

enh_Relocate	move.l	(a0)+,d0
		beq.b	.done
		move.l	d0,a1
		add.l	d1,(a1)
		bra.b	enh_Relocate
.done		rts

; The operands of the lea's of G_FILL's tables (not the builder's): the
; copies are the same tables, so every caller reads them.

enh_fillrefs	dc.l	$14226,$1425e,$1455c,$14562,$14b52,$150dc,$15904
		dc.l	$1590a,$1870e,$3db36,$3db3c,$3db42,0

; The operands of every instruction that reads or writes G_BVAR's variables:
; the ball drawing ($150a4-$153bc) and its 13 fillers' per-line reads of
; $15080.

enh_bvarrefs
		dc.l	$150c8,$150d6,$15102,$1510e,$15116,$1511c,$15144,$1514c
		dc.l	$15162,$1516e,$15174,$15188,$151a8,$151b8,$151c0,$151c8
		dc.l	$151da,$151ea,$151f2,$15224,$15232,$1523a,$15240,$152de
		dc.l	$152e4,$152ea,$152f4,$152fa,$1530a,$15310,$15316,$1531c
		dc.l	$15326,$15332,$15338,$1533e,$1534c,$15362,$1536a,$153a0
		dc.l	$153a8,$153ba,$3cc1e,$3cd72,$3cec6,$3d01a,$3d16e,$3d2c2
		dc.l	$3d416,$3d56a,$3d6be,$3d808,$3d922,$3d9da,$3da76
		dc.l	0

; The balls' tables: after the game builds them, the Fast table from
; G_BALLTAB0, its back buffer's lines moved to the Fast buffer (the same
; lines as G_BALLTAB4's in the other buffer).

enh_BallBuild	jsr	G_BALLBUILD
enh_BallFast	movem.l	d0-d2/a0-a1,-(a7)
		lea	G_BALLTABS,a0
		move.l	enh_fast(pc),a1
		move.l	a1,d2
		sub.l	#$77e00,d2		; Fast - Chip
		add.l	#ENH_FBTAB-ENH_FBUF,a1
		move.w	#868-1,d1
.b		move.l	(a0)+,d0
		cmp.l	#$77e00,d0
		blo.b	.s
		cmp.l	#$77e00+200*ENH_LINE,d0
		bhs.b	.s
		add.l	d2,d0
.s		move.l	d0,(a1)+
		dbf	d1,.b
		movem.l	(a7)+,d0-d2/a0-a1
		rts

; The fillers' tables: after the game builds them, their copy.

enh_FillBuild	jsr	G_FILLBUILD
enh_FillFast	movem.l	d0/a0-a1,-(a7)
		lea	G_FILL,a0
		move.l	enh_fast(pc),a1
		add.l	#ENH_FFILL-ENH_FBUF,a1
		move.w	#(G_FILLEND-G_FILL)/4-1,d0
.c		move.l	(a0)+,(a1)+
		dbf	d0,.c
		movem.l	(a7)+,d0/a0-a1
		rts

; The balls' line table ($150e0, $150ee): the Fast one in a frame drawn in
; the Fast buffer, else the game's.

enh_BallTab0	lea	G_BALLTAB0,a0
		bra.b	enh_BallTab
enh_BallTab4	lea	G_BALLTAB4,a0
enh_BallTab	cmp.l	#$200000,G_BACK.w
		blo.b	.chip
		move.l	enh_fast(pc),a0
		lea	ENH_FBTAB-ENH_FBUF+156*4(a0),a0
.chip		rts

; The frame routine's start: the original's clr.w $62ea, then the back
; buffer and its line table moved to the Fast buffer, then the original's
; jsr $647a.w (returning to the nop after us).

enh_FrameIn	clr.w	$62ea.w
		movem.l	d0-d1/a0-a2,-(a7)
		move.l	enh_fast(pc),a0
		lea	enh_sv(pc),a1
		move.l	G_BACK.w,d1
		move.l	d1,(a1)+		; the back buffer
		move.l	G_LINES.w,(a1)+		; its line table
		move.l	a0,G_BACK.w
		lea	ENH_FLINES-ENH_FBUF(a0),a2
		move.l	a2,G_LINES.w
		move.w	G_VIEWBOTTOM,d0		; until the backdrop says: no lines
		addq.w	#1,d0
		move.w	d0,enh_top-enh_sv-8(a1)
		movem.l	(a7)+,d0-d1/a0-a2
		jmp	$647a.w

; The backdrop fill, both calls: note the top line it filled (-1 with the
; view from line 0 and the horizon in it: the original fills the line above
; the back buffer, in the gap before it).

enh_Backdrop	jsr	enh_backdrop(pc)
		move.l	d0,-(a7)
		move.l	a6,d0
		sub.l	enh_fast(pc),d0
		divs.w	#ENH_LINE,d0
		move.l	a0,-(a7)
		lea	enh_top(pc),a0
		move.w	d0,(a0)
		move.l	(a7)+,a0
		move.l	(a7)+,d0
		rts

; Before the icon panel: the Fast buffer's view to the Chip back buffer, the
; pointers back, then the original's jsr $9c4e.

enh_FrameOut	movem.l	d0-d7/a0-a6,-(a7)
	IFD	ENH_TIMING		; -DENH_TIMING: the fields since the swap
		move.l	enh_fast(pc),a0		; and the beam's line at the copy's
		add.l	#ENH_FEND-ENH_FBUF,a0	; start, a ring of 256 after ENH_FEND
					; (enh_tix: the next entry), and CACR
		lea	enh_tix(pc),a1
		move.w	(a1),d0
		addq.b	#1,1(a1)
		and.w	#$ff,d0
		add.w	d0,d0
		add.w	d0,d0
		move.w	G_FIELDS_SWAP.w,(a0,d0.w)
		move.l	$dff004,d1
		lsr.l	#8,d1
		and.w	#$1ff,d1
		move.w	d1,2(a0,d0.w)
		dc.l	$4e7a0002		; movec cacr,d0
		move.l	d0,enh_tcacr-enh_tix(a1)
	ENDC
		lea	enh_sv(pc),a0
		move.l	(a0)+,d6		; the back buffer
		move.l	d6,G_BACK.w
		move.l	(a0)+,G_LINES.w
		move.w	enh_top(pc),d5
		move.w	G_VIEWBOTTOM,d7
		sub.w	d5,d7			; lines - 1
		bmi.b	.199
		bsr.b	enh_CopyLines
.199		cmp.w	#199,G_VIEWBOTTOM
		bhs.b	.done
		move.w	#199,d5
		moveq	#0,d7
		bsr.b	enh_CopyLines
.done		movem.l	(a7)+,d0-d7/a0-a6
		jmp	enh_panel(pc)

; IN:	d5.w = the first line (-1 or more), d7.w = lines - 1, d6 = the Chip back
;	buffer

enh_CopyLines	muls.w	#ENH_LINE,d5
		move.l	enh_fast(pc),a0
		add.l	d5,a0
		move.l	d6,a1
		add.l	d5,a1
		tst.w	G_NARROW.w
		bne.b	.narrow
.wide		movem.l	(a0)+,d0-d5/a2-a5
		movem.l	d0-d5/a2-a5,(a1)
		movem.l	(a0)+,d0-d5/a2-a5
		movem.l	d0-d5/a2-a5,40(a1)
		movem.l	(a0)+,d0-d5/a2-a5
		movem.l	d0-d5/a2-a5,80(a1)
		movem.l	(a0)+,d0-d5/a2-a5
		movem.l	d0-d5/a2-a5,120(a1)
		lea	ENH_LINE(a1),a1
		dbf	d7,.wide
		rts
.narrow		addq.l	#8,a0			; bytes 8-39 of each plane's row
		addq.l	#8,a1
.n		movem.l	(a0),d0-d5/a2-a3
		movem.l	d0-d5/a2-a3,(a1)
		movem.l	40(a0),d0-d5/a2-a3
		movem.l	d0-d5/a2-a3,40(a1)
		movem.l	80(a0),d0-d5/a2-a3
		movem.l	d0-d5/a2-a3,80(a1)
		movem.l	120(a0),d0-d5/a2-a3
		movem.l	d0-d5/a2-a3,120(a1)
		lea	ENH_LINE(a0),a0
		lea	ENH_LINE(a1),a1
		dbf	d7,.n
		rts

enh_fast	dc.l	0		; the Fast buffer's line 0
enh_sv		dc.l	0,0		; the back buffer and its line table
enh_top		dc.w	0		; the backdrop's top line
	IFD	ENH_TIMING
enh_tix		dc.w	0
enh_tcacr	dc.l	0
	ENDC
		even

;---------------------------------------------------------------------------

enh_last	dc.w	0		; the field of the last swap
enh_n		dc.w	1		; the fields the last frame took
enh_r_head	dc.w	0		; remainders
enh_r_pitch	dc.w	0
enh_r_dist	dc.w	0
enh_r_tvpitch	dc.w	0
enh_r_ramp	dc.w	0
enh_r_tvcount	dc.w	0
enh_mv		ds.w	5		; the move: start, fields, heading, pitch, distance
		ds.l	2		; x, z

	MACHINE	MC68000
