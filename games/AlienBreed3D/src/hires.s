;----------------------------------------------------------------------
; The 1x1 renderer (resolution plan steps 5 and 6): the game's own writers draw the small
; view at 192x160 and full screen at 288x240, S = 2 and 3 times the original's 96x80 in
; both directions. Most of the geometry is in _ds_sites (sites.s: each view's value of an
; immediate); what a constant cannot express is here, patched at the game offsets given
; (AlienBreed3D.s): the writers' row and column addressing for any width, every height
; above or below the eye and every x times S before its divide, the texture steps divided
; by S, and S x S writers of our own for the gun, the sky and the pause screen's letters,
; which draw from fixed-size images, and the water tint.

; the area, past DA_INFO: tables for 288 columns and 241 lines, both views
DA_SLOT		= DA_INFO+DI_SIZE	;288 words: a pixel's offset in its line, 4x + 4(x / 32)
DA_YTAB		= DA_SLOT+2*FULL_W	;241 longs: (y + 1) lines
DA_ACROSS	= DA_YTAB+4*(FULL_H+1)	;doacrossline for 288: move.w d0,n(a3) each, then rts
DA_EDGES	= (DA_ACROSS+4*FULL_W+2+3)&-4	;the polygons' edges, top then bottom,
					;8 bytes a column, EDGE_STRIDE apart
EDGE_STRIDE	= 8*300			;(the game's are $28b46 and $29146, 1536 apart: at
					;192 columns its writes of column 192, past the
					;right clip, land on the bottom's column 0 and on
					;the objects' graphics table at $2974a)
DA_SIDES	= DA_EDGES+2*EDGE_STRIDE	;the floors' leftsidetab, rightsidetab,
SIDE_STRIDE	= 2*256			;leftbrighttab, rightbrighttab: a word a line, each
					;(the game's at $1db5a, 180 lines, 360 bytes apart)
DA_END		= DA_SIDES+4*SIDE_STRIDE
	IFGT	DA_END-DA_LISTS
	FAIL	the 1x1 tables overlap the copper lists
	ENDC

; the game offsets read here: port.s (G_)

; \1 (a data register, long) times S: 2 in the small view, 3 in full screen. Flags not kept.
TIMESS	MACRO
	tst.b	_ds_gview(pc)
	bne.s	.\@f
	add.l	\1,\1
	bra.s	.\@e
.\@f	move.l	\1,-(sp)
	add.l	\1,\1
	add.l	(sp)+,\1
.\@e
	ENDM

; \1 (a data register, long, signed) divided by S. Flags not kept.
BYS	MACRO
	tst.b	_ds_gview(pc)
	bne.s	.\@f
	asr.l	#1,\1
	bra.s	.\@e
.\@f	divs.l	#3,\1
.\@e
	ENDM

; Jump to a game offset (a G_ name), every register and the flags kept.
JMPG	MACRO
	subq.l	#4,sp
	move.l	a0,-(sp)
	movea.l	_ds_hunk0(pc),a0
	adda.l	_gofs+\1(pc),a0
	move.l	a0,4(sp)
	movea.l	(sp)+,a0
	rts
	ENDM

; Game address of a game offset (a G_ name) into an address register.
HUNK	MACRO
	movea.l	_ds_hunk0(pc),\2
	adda.l	_gofs+\1(pc),\2
	ENDM

; a pixel: a colour word, or with PENS a pen byte (display.s); PX1 the next pixel's offset in
; a bank
	IFD	PENS
PX	MACRO
	move.b	\1,\2
	ENDM
PX1		= 1
	ELSE
PX	MACRO
	move.w	\1,\2
	ENDM
PX1		= 4
	ENDC

; From _ds_stride (a5 = hunk 0, a4 = the area), at each level's load: the tables (the
; palette build's scratch has overwritten them), and the game's absolute pointers to its
; own 96-wide ones pointed at them.
_ds_tables
	lea	_ds_frompt(pc),a0
	GLEA	G_FROMPT,a1
	move.l	a1,(a0)
	IFD	PENS
	lea	_ob_key(pc),a0		;the objects' zone lists: built afresh
	clr.l	(a0)
	ENDC
	lea	_ds_eye(pc),a0
	GLEA	G_EYE,a1
	move.l	a1,(a0)
	lea	_ds_slot(pc),a0
	PALEA	DA_SLOT,a1
	move.l	a1,(a0)
	PALEA	DA_SLOT,a0
	moveq	#0,d0
.slot	move.w	d0,d1
	IFND	PENS
	lsr.w	#5,d1
	add.w	d0,d1
	add.w	d1,d1
	add.w	d1,d1
	ENDC
	move.w	d1,(a0)+
	addq.w	#1,d0
	cmp.w	#FULL_W,d0
	blo.s	.slot
	PALEA	DA_YTAB,a0
	move.l	#DS_STRIDE,d0
	move.w	#FULL_H,d1
.ytab	move.l	d0,(a0)+
	addi.l	#DS_STRIDE,d0
	dbf	d1,.ytab
	PALEA	DA_ACROSS,a0
	PALEA	DA_SLOT,a1
	move.w	#FULL_W-1,d1
	IFND	PENS
.across	move.w	#$3740,(a0)+		;move.w d0,n(a3)
	ELSE
.across	move.w	#$1740,(a0)+		;move.b d0,n(a3)
	ENDC
	move.w	(a1)+,(a0)+
	dbf	d1,.across
	move.w	#$4e75,(a0)		;rts
	lea	_t_ptrs(pc),a1
.ptr	move.l	(a1)+,d0		;the operand's game offset; 0 ends
	beq.s	.done
	move.l	(a1)+,d1		;the table's area offset
	add.l	a4,d1
	move.l	d1,(a5,d0.l)
	bra.s	.ptr
.done
	IFD	PENS
	bra.w	_t_pens
	ENDC
	rts				;(_ds_stride flushes the caches)
_t_ptrs					;(port.s: game offsets)
	dc.l	$1f3e8,DA_ACROSS	;SimpleFloorLine: movea.l #doacrossline,a1
	dc.l	$8af2,DA_SLOT		;light beams: movea.l #the slot table ($21b74),a1
	dc.l	$2159e,DA_SLOT		;glass
	dc.l	$219aa,DA_SLOT		;bitmaps
	dc.l	$2207e,DA_SLOT		;textured polygons (a2)
	dc.l	$21536,DA_YTAB		;glass: movea.l #the rows ($22214),a6
	dc.l	$21954,DA_YTAB		;bitmaps
	dc.l	$228fc,DA_EDGES		;polygons' edges: movea.l #the top ($28b46),a4
	dc.l	$22b7c,DA_EDGES
	dc.l	$2203e,DA_EDGES+EDGE_STRIDE	;and #the bottom ($29146), the drawers'
	dc.l	$22a24,DA_EDGES+EDGE_STRIDE	;(which read the top at -EDGE_STRIDE: the
	dc.l	$22cc6,DA_EDGES+EDGE_STRIDE	;displacements are AlienBreed3D.s's)
	dc.l	$1d676,DA_SIDES		;floors' edges: movea.l #leftsidetab ($1db5a),a3
	dc.l	$1d8da,DA_SIDES
	dc.l	$1f0b2,DA_SIDES		;(a4)
	dc.l	$1d660,DA_SIDES+SIDE_STRIDE	;#rightsidetab ($1dcc2); the displacements
	dc.l	$1d8c0,DA_SIDES+SIDE_STRIDE	;to the others are AlienBreed3D.s's
	dc.l	0

; PL_PS at $1a616 and $1a3ac (walls, see-through walls), over movea.l fromPt,a3 and adda.w
; (XTOCOPX,pc,d0.w*2),a3: column d0's slot (d1 is loaded next)
_t_column
	movea.l	_ds_frompt(pc),a3
	movea.l	(a3),a3
	IFD	PENS
	adda.w	d0,a3
	ELSE
	move.w	d0,d1
	lsr.w	#5,d1
	add.w	d0,d1
	add.w	d1,d1
	add.w	d1,d1
	adda.w	d1,a3
	ENDC
	rts

; PL_PS at $1cb8a and $1cf18 (a wall strip), over adda.l (timeslarge,pc,d5.w*4),a3, move.w
; d5,d4 and the two consttab reads: line d5 + 1, and the texture step (16.16) divided by S
; for S times the lines; the start is the same.
; A solid strip (the PL_PS at $1cb8a) is S - 1 lines longer at both ends, within the
; zone's clip lines (d5 = the line above the first, d6 the lines): the game rounds a
; strip's ends and the edges of the floors and ceilings that meet them apart, by less than
; its 96x80 line, so at S times its lines a strip could end up to S - 1 lines short of the
; floor or ceiling, and the lines between were drawn by neither (along a step's edge; the
; original's one line less). The texture continues: its row is the line's.
_t_stripw
	movem.l	d0/a0,-(sp)
	moveq	#1,d0			;S - 1
	tst.b	_ds_gview(pc)
	beq.s	.s2
	moveq	#2,d0
.s2	move.w	d5,d4
	add.w	d6,d4			;the last line
	add.w	d0,d4
	HUNK	G_BOTCLIP,a0
	cmp.w	(a0),d4
	ble.s	.b
	move.w	(a0),d4
.b	sub.w	d0,d5
	HUNK	G_TOPCLIP,a0
	cmp.w	(a0),d5
	bge.s	.t
	move.w	(a0),d5
.t	move.w	d4,d6
	sub.w	d5,d6
	movem.l	(sp)+,d0/a0
_t_strip
	move.w	d5,d4
	addq.w	#1,d4
	mulu.w	#DS_STRIDE,d4
	adda.l	d4,a3
	move.w	d5,d4
	move.l	4(a1,d2.w*8),d0
	move.l	(a1,d2.w*8),d2
	BYS	d2
	rts

	IFD	PENS
; Our wall strip loops (PL_P at $1cbd4 and $1caf4, after the game's cmpi.b #1,pack: its
; flags choose the packing: lt the low 5 bits of a texel word, eq the middle, gt the high).
; d6 pixels from a3 down, d4 the texel row (16.16 with d3/d2 or d2), d7 its mask, a5 the
; texture column, a2 the wall's pens for the column's brightness, d1 = 0. Eight pixels a
; pass at displacements k * DS_STRIDE, so no adda or dbf a pixel, entered at the pixel
; that leaves a whole number of passes (a3 moved back to match); each pass is less than
; the 020/030's 256-byte instruction cache. d0 and d5 are free (the game sets them for the
; loops it replaces); d6 ends -1 and a3 a line past the strip, as the game's.

; the entry: d0 = (d6 - 1) % 8, d6 = (d6 - 1) / 8, a3 back (7 - d0) lines, d5 = 7 - d0
WENTRY	MACRO
	move.w	d6,d0
	subq.w	#1,d0
	move.w	d0,d6			;(-1 without pixels, as the game's)
	bmi.w	\1
	lsr.w	#3,d6
	andi.w	#7,d0
	moveq	#7,d5
	sub.w	d0,d5
	move.w	d5,d0
	mulu.w	#DS_STRIDE,d0
	suba.l	d0,a3
	ENDM

; a texel's row d4 into d1: \1 the packing
WTEXEL	MACRO
	IFEQ	\1
	move.b	1(a5,d4.w*2),d1
	andi.b	#31,d1
	ENDC
	IFEQ	\1-1
	move.w	0(a5,d4.w*2),d1
	lsr.w	#5,d1
	andi.w	#31,d1
	ENDC
	IFEQ	\1-2
	move.b	0(a5,d4.w*2),d1
	lsr.b	#2,d1
	ENDC
	ENDM

; at least a texel a pixel (drawwallPACK0-2): \1 the packing, \2 the bytes a pixel
WDRAW	MACRO
	WENTRY	.x\@
	mulu.w	#\2,d5
	jmp	.l\@(pc,d5.w)
.l\@
K	SET	0
	REPT	8
	and.w	d7,d4
	WTEXEL	\1
	add.l	d3,d4
	move.b	(a2,d1.w),K*DS_STRIDE(a3)
	addx.w	d2,d4
K	SET	K+1
	ENDR
.e\@	lea	8*DS_STRIDE(a3),a3
	dbf	d6,.l\@
.x\@	rts
	IFNE	.e\@-.l\@-8*\2
	FAIL	WDRAW: not \2 bytes a pixel
	ENDC
	ENDM

; less than a texel a pixel (simplewallPACK0-2): the pen stays in d3 until the row's
; fraction (d2) carries; \1 the packing, \2 the bytes a pixel, \3 those of the reload
WSIMPLE	MACRO
	WENTRY	.x\@
	WTEXEL	\1			;the first texel (after the entry: none without pixels)
	andi.b	#31,d1			;(as the game's: masked even at the high byte)
	move.b	(a2,d1.w),d3
	mulu.w	#\2,d5
	jmp	.l\@(pc,d5.w)
.l\@
K	SET	0
	REPT	8
	move.b	d3,K*DS_STRIDE(a3)
	add.l	d2,d4
	bcc.s	*+2+\3
	addq.w	#1,d4
	and.w	d7,d4
	WTEXEL	\1
	move.b	(a2,d1.w),d3
K	SET	K+1
	ENDR
.e\@	lea	8*DS_STRIDE(a3),a3
	dbf	d6,.l\@
.x\@	rts
	IFNE	.e\@-.l\@-8*\2
	FAIL	WSIMPLE: not \2 bytes a pixel
	ENDC
	ENDM

; The same from the unpacked planes (_t_unwalls), when the wall has them: d0 = the
; packing's offset (_uw_k), a5 to the plane's column, a texel a byte, so one loop for the
; three packings, with no shift or mask a pixel. The entry's jump and line come from tables.
UCONV	MACRO
	move.l	a5,d5
	lsr.l	#1,d5
	add.l	d0,d5
	movea.l	d5,a5
	ENDM
UENTRY	MACRO
	move.w	d6,d0
	subq.w	#1,d0
	move.w	d0,d6
	bmi.w	\1
	lsr.w	#3,d6
	andi.w	#7,d0
	suba.w	_t_wback(pc,d0.w*2),a3
	move.w	\2(pc,d0.w*2),d5
	ENDM

UDRAW	MACRO
	UCONV
	UENTRY	.x\@,_t_wjd
	jmp	.l\@(pc,d5.w)
.l\@
K	SET	0
	REPT	8
	and.w	d7,d4
	move.b	(a5,d4.w),d1
	add.l	d3,d4
	move.b	(a2,d1.w),K*DS_STRIDE(a3)
	addx.w	d2,d4
K	SET	K+1
	ENDR
.e\@	lea	8*DS_STRIDE(a3),a3
	dbf	d6,.l\@
.x\@	rts
	IFNE	.e\@-.l\@-8*16
	FAIL	UDRAW: not 16 bytes a pixel
	ENDC
	ENDM

USIMPLE	MACRO
	UCONV
	UENTRY	.x\@,_t_wjs
	move.b	(a5,d4.w),d1
	andi.b	#31,d1			;the first texel masked, as the game's
	move.b	(a2,d1.w),d3
	jmp	.l\@(pc,d5.w)
.l\@
K	SET	0
	REPT	8
	move.b	d3,K*DS_STRIDE(a3)
	add.l	d2,d4
	bcc.s	*+2+12
	addq.w	#1,d4
	and.w	d7,d4
	move.b	(a5,d4.w),d1
	move.b	(a2,d1.w),d3
K	SET	K+1
	ENDR
.e\@	lea	8*DS_STRIDE(a3),a3
	dbf	d6,.l\@
.x\@	rts
	IFNE	.e\@-.l\@-8*20
	FAIL	USIMPLE: not 20 bytes a pixel
	ENDC
	ENDM

; by (pixels - 1) % 8: the lines back and the jump into the pass
_t_wback
K	SET	7
	REPT	8
	dc.w	K*DS_STRIDE
K	SET	K-1
	ENDR
_t_wjd
K	SET	7
	REPT	8
	dc.w	K*16
K	SET	K-1
	ENDR
_t_wjs
K	SET	7
	REPT	8
	dc.w	K*20
K	SET	K-1
	ENDR

_t_wjb
K	SET	7
	REPT	8
	dc.w	K*22
K	SET	K-1
	ENDR

; PL_PS at $21a08, $21a30, $21a5a (BitMapObj: a column's rows, over its move.l d5,d6,
; move.l d5,d1 and move.w d4,-(sp); the game's loops for the three packings follow): the
; same rows, eight a pass at displacements k * DS_STRIDE, entered as the walls' (no adda
; or dbf a pixel). d4 + 1 rows (d4 kept), from a6 down; a0 the texture column, d1 its row
; (16.16 with d6 and the step d2), a4 the pens, texel 0 not drawn. Back past the game's
; loop (a PL_S from after the jsr to its dbf d3: a normal return, so that a profile's call
; tree pairs it), the loop's addx last and d4 restored by move: the flags as the game's.
; Bits 8-15 of d0 end 0, which the game's pen index needs.
BMCOL	MACRO
	tst.w	d2			;less than a texel a pixel, two rows or more:
	bne.s	.n\@			;the run loop (BMRUN)
	tst.w	d4
	bgt.w	_t_bmr\1
.n\@	move.l	d5,d6
	move.l	d5,d1
	move.w	d4,-(sp)
	move.w	d4,d0
	andi.w	#7,d0
	lsr.w	#3,d4
	suba.w	_t_wback(pc,d0.w*2),a6
	move.w	\2(pc,d0.w*2),d0
	jmp	.l\@(pc,d0.w)
.l\@
K	SET	0
	REPT	8
	IFEQ	\1
	move.b	1(a0,d1.w*2),d0
	andi.b	#31,d0
	ENDC
	IFEQ	\1-1
	move.w	0(a0,d1.w*2),d0
	lsr.w	#5,d0
	andi.w	#31,d0
	ENDC
	IFEQ	\1-2
	move.b	0(a0,d1.w*2),d0
	lsr.b	#2,d0
	andi.b	#31,d0
	ENDC
	beq.s	*+2+6
	move.b	(a4,d0.w),K*DS_STRIDE(a6)
	add.l	d2,d6
	addx.w	d2,d1
K	SET	K+1
	ENDR
.e\@	lea	8*DS_STRIDE(a6),a6
	dbf	d4,.l\@
	move.w	(sp)+,d4
	rts
	IFNE	.e\@-.l\@-8*\3
	FAIL	BMCOL: not \3 bytes a pixel
	ENDC
	ENDM

_t_bm0	BMCOL	0,_t_wjs,20
_t_bm1	BMCOL	1,_t_wjb,22
_t_bm2	BMCOL	2,_t_wjb,22

; BMCOL's columns of less than a texel a pixel (d2's integer word 0), two rows or more:
; the texel's pen stays in d7 until the row's fraction (d6) carries, so a pixel is a store,
; an add and an untaken branch; a texel's rows are fetched, unpacked and looked up once.
; Two copies of the pass, opaque (O: the store) and transparent (T: texel 0, no store),
; each eight pixels at displacements k * DS_STRIDE, entered as BMCOL's; a carry leaves for
; slot k's stub, which reads the next row and returns to slot k + 1 of the copy its texel
; needs. The last row by the game's own steps, so that the rows read, d0, d1, d6, the
; lines, a6 and the flags are the game's (tools/bmcheck.py); d7 and a1 saved.
BMTEX	MACRO				;d0 = the texel at row d1, eq if 0 (\1 the packing)
	IFEQ	\1
	move.b	1(a0,d1.w*2),d0
	andi.b	#31,d0
	ENDC
	IFEQ	\1-1
	move.w	0(a0,d1.w*2),d0
	lsr.w	#5,d0
	andi.w	#31,d0
	ENDC
	IFEQ	\1-2
	move.b	0(a0,d1.w*2),d0
	lsr.b	#2,d0
	andi.b	#31,d0
	ENDC
	ENDM

BMRUN	MACRO				;\1 the packing, \2 a stub's bytes
_t_bmr\1
	move.w	d4,-(sp)
	movem.l	d7/a1,-(sp)
	move.l	d5,d6
	move.l	d5,d1
	move.w	d4,d0			;d4 - 1 pixels in the passes, then the last
	subq.w	#1,d0
	move.w	d0,d4
	lsr.w	#3,d4
	andi.w	#7,d0
	suba.w	_t_wback(pc,d0.w*2),a6
	add.w	d0,d0
	move.w	d0,d7
	BMTEX	\1
	beq.s	.t
	lea	_t_bmoj\1(pc),a1
	move.w	(a1,d7.w),d7
	lea	_t_bmo\1(pc),a1
	adda.w	d7,a1
	move.b	(a4,d0.w),d7
	jmp	(a1)
.t	lea	_t_bmtj\1(pc),a1
	move.w	(a1,d7.w),d7
	lea	_t_bmt\1(pc),a1
	adda.w	d7,a1
	jmp	(a1)
_t_bmo\1
K	SET	0
	REPT	8
	move.b	d7,K*DS_STRIDE(a6)
	add.l	d2,d6
	bcs.w	_t_bmos\1+K*\2
K	SET	K+1
	ENDR
	lea	8*DS_STRIDE(a6),a6
	dbf	d4,_t_bmo\1
	move.b	d7,(a6)			;the last row
	bra.s	_t_bmf\1
_t_bmt\1
K	SET	0
	REPT	8
	add.l	d2,d6
	bcs.w	_t_bmos\1+K*\2
K	SET	K+1
	ENDR
	lea	8*DS_STRIDE(a6),a6
	dbf	d4,_t_bmt\1
_t_bmf\1
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6			;the game's last step
	addx.w	d2,d1
	movem.l	(sp)+,d7/a1
	move.w	(sp)+,d4
	rts
_t_bmos\1				;the stubs (both copies'): the next row's texel, to slot k + 1
K	SET	0
	REPT	8
	addq.w	#1,d1
	BMTEX	\1
	beq.w	_t_bmt\1+(K+1)*6
	move.b	(a4,d0.w),d7
	bra.w	_t_bmo\1+(K+1)*10
K	SET	K+1
	ENDR
.e
	IFNE	_t_bmt\1-_t_bmo\1-8*10-12
	FAIL	BMRUN: not 10 bytes an opaque slot
	ENDC
	IFNE	_t_bmf\1-_t_bmt\1-8*6-8
	FAIL	BMRUN: not 6 bytes a transparent slot
	ENDC
	IFNE	.e-_t_bmos\1-8*\2
	FAIL	BMRUN: not \2 bytes a stub
	ENDC
_t_bmoj\1				;by (pixels - 1) % 8: the entry slot's offset
K	SET	7
	REPT	8
	dc.w	K*10
K	SET	K-1
	ENDR
_t_bmtj\1
K	SET	7
	REPT	8
	dc.w	K*6
K	SET	K-1
	ENDR
	ENDM

	BMRUN	0,22
	BMRUN	1,24
	BMRUN	2,24

_t_wdraw
	blt.w	.p0
	beq.w	.p1
	move.l	_uw_k+8(pc),d0
	bne.w	.u
	WDRAW	2,18
.p0	move.l	_uw_k(pc),d0
	bne.w	.u
	WDRAW	0,20
.p1	move.l	_uw_k+4(pc),d0
	bne.w	.u
	WDRAW	1,22
.u	UDRAW

_t_wsimple
	blt.w	.p0
	beq.w	.p1
	move.l	_uw_k+8(pc),d0
	bne.w	.u
	WSIMPLE	2,22,14
.p0	move.l	_uw_k(pc),d0
	bne.w	.u
	WSIMPLE	0,24,16
.p1	move.l	_uw_k+4(pc),d0
	bne.w	.u
	WSIMPLE	1,26,18
.u	USIMPLE

; a Gouraud floor pixel: \1 the texel step (d6 after a carry, d2 without), \2 the branch
; to the other track's next pixel (\3) when the carry says the other step
GPIX	MACRO
	and.w	d4,d5			;(d4 = $3f3f)
	move.b	(a0,d5.w*4),d0
	add.l	d1,d0			;the brightness: a carry out of the fraction
	bcc.s	.n\@
	addi.w	#256,d0
.n\@	move.b	(a1,d0.w),(a3)+
	add.w	a4,d3
	addx.l	\1,d5
	b\2.s	\3
	ENDM

; PL_P at $20fbc (gouraudfloor; on from FloorLine's fills): the Gouraud floor span, as the
; game's backbeforegour/acrossscrngour with the same stepping, two tracks of four pixels:
; one branch a pixel (the game's dbcs/dbcc pair) and the mask in a register. In: d7 the
; pixels, d4 = 0 (_t_split: one bank), leftbright and brightspd. Out, as the game's: d7.w
; = 0 (-1 without pixels), leftbright = d0 when the last step carried, the flags as the
; game's (tools/gourcheck.py). The loop and its exits are 226 bytes, inside the
; 68030's 256-byte instruction cache.
_t_gour
	move.l	a2,-(sp)
	HUNK	G_LBRIGHT,a2
	move.l	(a2)+,d0
	move.l	(a2),d1
	dbf	d7,.go			;as the game's dbra: no pixels, the flags of the move
	movea.l	(sp)+,a2
	rts
.go	moveq	#3,d4			;the first pass: (pixels - 1) & 3 + 1, from across
	and.w	d7,d4
	lsr.w	#2,d7
	move.w	.in(pc,d4.w*2),d4
	lea	.b0(pc,d4.w),a2
	move.w	#$3f3f,d4
	jmp	(a2)
.in	dc.w	.b3-.b0,.b2-.b0,.b1-.b0,0
.a0	GPIX	d6,cc,.b1		;backbeforegour: after a carry
.a1	GPIX	d6,cc,.b2
.a2	GPIX	d6,cc,.b3
.a3	GPIX	d6,cc,.bend
.aend	dbf	d7,.a0
	clr.w	d7
	moveq	#0,d4
	HUNK	G_LBRIGHT,a2		;the last step carried
	move.l	d0,(a2)			;(the flags of this store, as the game's)
	movea.l	(sp)+,a2
	rts
.b0	GPIX	d2,cs,.a1		;acrossscrngour
.b1	GPIX	d2,cs,.a2
.b2	GPIX	d2,cs,.a3
.b3	GPIX	d2,cs,.aend
.bend	dbf	d7,.b0
	clr.w	d7
	moveq	#0,d4
	movea.l	(sp)+,a2
	rts
.end
	IFNE	.end-.a0-226
	FAIL	_t_gour: the loop is not 226 bytes
	ENDC
	ENDC

; PL_PS at $1d13a, $1b3b0 (sub.l d6,top) and $1d146, $1b3b6 (sub.l d6,bottom): a wall's
; top and bottom less the eye (d6), times S
_t_walltop
	move.l	a0,-(sp)
	HUNK	G_WALLTOP,a0
	bra.s	_t_wallh
_t_wallbot
	move.l	a0,-(sp)
	HUNK	G_WALLBOT,a0
_t_wallh
	sub.l	d6,(a0)
	move.l	d6,-(sp)
	move.l	(a0),d6
	TIMESS	d6
	move.l	d6,(a0)
	move.l	(sp)+,d6
	movea.l	(sp)+,a0
	rts

; PL_PS over sub.l eye,d6 (glass and bitmaps' zone clips, $2142e $21452 $21770 $21794) and
; sub.l eye,d2 (their height, $2147a $21864; a polygon's, $21e28): times S
_t_eye6
	move.l	a0,-(sp)
	movea.l	_ds_eye(pc),a0
	sub.l	(a0),d6
	movea.l	(sp)+,a0
	TIMESS	d6
	rts
_t_eye2
	move.l	a0,-(sp)
	movea.l	_ds_eye(pc),a0
	sub.l	(a0),d2
	movea.l	(sp)+,a0
	TIMESS	d2
	rts

; PL_PS at $2149a and $21884 (glass, bitmaps; over asl.w #7,d3, asl.w #7,d4 and their
; divs.w d1 by the distance): the half sizes, times S after the divide (an 8-bit size
; shifted 8 would be negative in the word). The game doubles them into the width and
; height, a word: an object so close that they do not fit (the original's at under 1/S
; of our distance) is dropped, a half width of -$1000 putting its
; left edge past the right clip, which the game's next check skips. Else the width wraps,
; the column loop runs on for thousands of columns and its writes land anywhere in memory
; (a corpse walked over overwrote its own graphics).
_t_size
	asl.w	#7,d3
	asl.w	#7,d4
	divs.w	d1,d3
	divs.w	d1,d4
	tst.b	_ds_gview(pc)
	bne.s	.full
	cmp.w	#$3fff/2,d3		;(unsigned: a negative one is dropped too)
	bhi.s	.drop
	cmp.w	#$3fff/2,d4
	bhi.s	.drop
	add.w	d3,d3
	add.w	d4,d4
	rts
.full	cmp.w	#$3fff/3,d3
	bhi.s	.drop
	cmp.w	#$3fff/3,d4
	bhi.s	.drop
	move.w	d3,-(sp)
	add.w	d3,d3
	add.w	(sp)+,d3
	move.w	d4,-(sp)
	add.w	d4,d4
	add.w	(sp)+,d4
	rts
.drop	move.w	#-$1000,d3
	rts

; PL_PS at $84aa and $8a76 (the level's and the objects' points, over asl.l #7,d2 and
; add.l $5d8c,d2): x * 128 * S, then the eye's x shift as the game's.
_t_x128
	asl.l	#7,d2
	TIMESS	d2
	move.l	a0,-(sp)
	HUNK	G_XSHIFT,a0
	add.l	(a0),d2
	movea.l	(sp)+,a0
	rts

; PL_PS at $1fb96 (FloorLine, over muls.l d6,d3:d1, asr.l #6,d1, add.l d1,d4 and the same
; for d2 and d5; PL_S past them): the span's start at its left edge d6, the steps (the
; change over 96 pixels / 64) divided by S for S times the pixels.
_t_fstep
	muls.l	d6,d3:d1
	asr.l	#6,d1
	BYS	d1
	add.l	d1,d4
	muls.l	d6,d3:d2
	asr.l	#6,d2
	BYS	d2
	add.l	d2,d5
	rts

; PL_PS at $1fbc4 (over asr.l #6,d1, asr.l #6,d2 and movea.w d1,a4): the steps a pixel
_t_fstep2
	asr.l	#6,d1
	asr.l	#6,d2
	BYS	d1
	BYS	d2
	movea.w	d1,a4
	rts

; PL_PS at $214dc $214f6 (glass) and $218f8 $21914 (bitmaps), over swap d7, clr.w d7, swap
; d7 after the divide: the index into the step table (consttab, linear: step ~ (index + 1)
; / 256) divided by S, for S times the size.
_t_index
	andi.l	#$ffff,d7
	divu.w	_ds_scale(pc),d7
	andi.l	#$ffff,d7
	rts

; PL_PS at $21dd6 (a polygon object's vertices, over asr.l #8,d2, move.l d2,(a4)+ and ext.l
; d3; PL_S past asl.l #7,d3 and move.l d3,(a4)+): x / 256 and y * 128, each times S.
_t_pvert
	asr.l	#7,d2			;(x / 256) * 2
	tst.b	_ds_gview(pc)
	beq.s	.x
	move.l	d2,-(sp)		;* 3/2
	asr.l	#1,d2
	add.l	(sp)+,d2
.x	move.l	d2,(a4)+
	ext.l	d3
	asl.l	#7,d3
	TIMESS	d3
	move.l	d3,(a4)+
	rts

; PL_PS at $221c6 and $2271c (dopoly, dopolyh; over adda.l (rows,pc,d1.w*4),a3 and move.w
; #$3f3f,d1) and $22466 (dopolyg; and move.w -1530(a4),d1, the top edge's): line d1 (+ 1)
_t_poly
	addq.w	#1,d1
_t_polyh
	mulu.w	#DS_STRIDE,d1
	adda.l	d1,a3
	move.w	#$3f3f,d1
	rts
_t_polyg
	addq.w	#1,d1
	mulu.w	#DS_STRIDE,d1
	adda.l	d1,a3
	move.w	-EDGE_STRIDE+6(a4),d1
	rts

; PL_P at $1fbf6 (FloorLine, where its split of the span at the bank boundaries begins,
; unrolled for 3 banks): the same for any number. In: a2 = the span's left edge, the right
; at G_RIGHT. Out, as the game's: a3 at the left edge's slot, a2 = the left edge within
; its bank, d7 = the pixels to the end of that bank or of the span, d4 = those after it;
; on at $1fcb0, whose fills take the rest a bank at a time.
_t_split
	move.l	a2,-(sp)
	HUNK	G_RIGHT,a2
	move.w	(a2),d3
	movea.l	(sp)+,a2
	move.w	a2,d7
	IFD	PENS
	movea.w	d7,a2
	lea	(a3,d7.w),a3		;one bank: the whole span
	moveq	#0,d4
	sub.w	d7,d3
	move.w	d3,d7
	JMPG	G_FILLS
	ENDC
.bank	cmp.w	#31,d7
	ble.s	.in
	subi.w	#32,d7
	subi.w	#32,d3
	lea	132(a3),a3
	bra.s	.bank
.in	movea.w	d7,a2
	lea	(a3,d7.w*4),a3
	moveq	#0,d4
	cmp.w	#32,d3
	ble.s	.last
	move.w	d3,d4
	subi.w	#32,d4
	moveq	#32,d3
.last	sub.w	d7,d3
	move.w	d3,d7
	JMPG	G_FILLS

; _t_gun's rows of a column, PENS: \1 the packing (0 the low 5 bits, 1 the middle, 2 the
; high), \2 = S
GUNROWS	MACRO
.r\@
	IFEQ	\1
	move.w	(a1)+,d1
	ENDC
	IFEQ	\1-1
	move.w	(a1)+,d1
	lsr.w	#5,d1
	ENDC
	IFEQ	\1-2
	move.b	(a1),d1
	addq.w	#2,a1
	lsr.b	#2,d1
	ENDC
	andi.w	#31,d1
	beq.s	.s\@
	move.b	(a4,d1.w),d1		;(the objects' pens, _t_pens)
	move.w	(a2,d1.w*2),d5
	move.w	d5,(a3)
	move.w	d5,DS_STRIDE(a3)
	IFEQ	\2-3
	move.b	d5,2(a3)
	move.b	d5,DS_STRIDE+2(a3)
	move.w	d5,2*DS_STRIDE(a3)
	move.b	d5,2*DS_STRIDE+2(a3)
	ENDC
.s\@	lea	\2*DS_STRIDE(a3),a3
	dbf	d3,.r\@
	bra.w	.next
	ENDM

; Our gun and sky draw from images of a fixed size, 96 texels across, stored a column at a
; time: each texel goes S x S into the list, at the slots of its S pixels (DA_SLOT; at S = 3
; a texel may span a bank boundary).

; PL_PS at $5826 (DrawInGun, over move.w d7,d6 and muls.w #416,d6; d7 = its top row). The
; game's draws 96 columns of rows d7-78 from a fixed-size image, ours S x S from line
; S * d7. From there a0 = the image, a2 and a5 its frame's columns (d0 the frame, d5 its
; offset), a4 the colours, a6 = fromPt.
_t_gun
	addq.l	#4,sp			;not back: this draws the gun and returns for it
	move.l	d4,-(sp)		;(the game's keeps d4)
	asl.w	#2,d0
	add.w	d5,d0
	move.w	(a2,d0.w*4),d1
	lea	(a5,d1.w),a5
	move.w	d7,d6
	mulu.w	_ds_scale(pc),d6
	mulu.w	#DS_STRIDE,d6
	adda.l	d6,a6			;line S * top
	IFD	PENS
	; a texel's S pens at once: a word from DA_SKYTAB (and a byte at S = 3; not a long,
	; whose 4th byte might be a transparent texel's), in one of 6 loops: packing x view
	movea.l	_expmem(pc),a2
	adda.l	#PA_OFF+DA_SKYTAB,a2
	move.w	_ds_scale(pc),d6
	moveq	#0,d4			;the column's x
	moveq	#96-1,d0		;the columns left
.col	move.b	(a5),d2			;how its texels are packed
	move.l	(a5)+,d1		;0: an empty column
	beq.w	.next
	andi.l	#$ffffff,d1
	lea	(a0,d1.l),a1
	lea	(a6,d4.w),a3
	moveq	#78,d3
	sub.w	d7,d3
	tst.b	_ds_gview(pc)
	bne.w	.three
	cmp.b	#1,d2
	bgt.w	.a2
	beq.s	.a1
	GUNROWS	0,2
.a1	GUNROWS	1,2
.a2	GUNROWS	2,2
.three	cmp.b	#1,d2
	bgt.w	.b2
	beq.s	.b1
	GUNROWS	0,3
.b1	GUNROWS	1,3
.b2	GUNROWS	2,3
.next	add.w	d6,d4
	dbf	d0,.col
	move.l	(sp)+,d4
	rts
	ELSE
	movea.l	_ds_slot(pc),a2
	moveq	#96-1,d0		;the columns left
.col	move.w	(a2)+,d4		;its pixels' slots
	move.w	(a2)+,d5
	moveq	#0,d6
	tst.b	_ds_gview(pc)
	beq.s	.two
	move.w	(a2)+,d6
.two	move.b	(a5),d2			;how its texels are packed
	move.l	(a5)+,d1		;0: an empty column
	beq.w	.next
	andi.l	#$ffffff,d1
	lea	(a0,d1.l),a1
	movea.l	a6,a3
	moveq	#78,d3
	sub.w	d7,d3
.row	cmp.b	#1,d2
	bgt.s	.m2
	beq.s	.m1
	move.w	(a1)+,d1		;the low 5 bits
	bra.s	.got
.m1	move.w	(a1)+,d1		;the middle 5
	lsr.w	#5,d1
	bra.s	.got
.m2	move.b	(a1),d1			;the high 5
	addq.w	#2,a1
	lsr.b	#2,d1
.got	andi.w	#31,d1
	beq.s	.skip
	IFD	PENS
	move.b	(a4,d1.w),d1		;(the objects' pens, _t_pens)
	ELSE
	move.w	(a4,d1.w*2),d1
	ENDC
	PX	d1,(a3,d4.w)
	PX	d1,(a3,d5.w)
	PX	d1,DS_STRIDE(a3,d4.w)
	PX	d1,DS_STRIDE(a3,d5.w)
	tst.b	_ds_gview(pc)
	beq.s	.skip2
	PX	d1,(a3,d6.w)
	PX	d1,DS_STRIDE(a3,d6.w)
	PX	d1,2*DS_STRIDE(a3,d4.w)
	PX	d1,2*DS_STRIDE(a3,d5.w)
	PX	d1,2*DS_STRIDE(a3,d6.w)
.skip	tst.b	_ds_gview(pc)
	beq.s	.skip2
	lea	DS_STRIDE(a3),a3
.skip2	lea	2*DS_STRIDE(a3),a3
	dbf	d3,.row
.next	dbf	d0,.col
	move.l	(sp)+,d4
	rts
	ENDC

; PL_P at $1933e (the sky, over move.l a0,-(sp) and the angle's read). The game's draws 96
; columns of 38 words from lines 1 on (y + 1, as the walls), one sky column each; ours
; S x S from line 1.
_t_sky
	movem.l	d0-d7/a0-a6,-(sp)
	HUNK	G_ANGLE,a0
	move.w	(a0),d5
	andi.w	#8191,d5
	muls.w	#432,d5
	divs.w	#8192,d5
	IFD	PENS
	; a line a texel row: each texel its S pens at once from DA_SKYTAB (a word of 2, or a
	; long of 3 whose 4th byte the next texel or the line's copy overwrites), the 96
	; columns in two runs split where the 432 wrap; then the line copied S - 1 times
	move.w	#432,d6
	sub.w	d5,d6			;columns before the wrap
	cmp.w	#96,d6
	ble.s	.run
	moveq	#96,d6
.run	moveq	#96,d7
	sub.w	d6,d7			;columns after it
	subq.w	#1,d6
	subq.w	#1,d7
	movea.l	_expmem(pc),a2
	adda.l	#PA_OFF,a2
	lea	DA_SKYTAB(a2),a4
	lea	PA_SKY(a2),a2		;the sky's pens (palette.s), 38 a column
	muls.w	#38,d5
	lea	(a2,d5.l),a1		;row 0 of the first column
	movea.l	a2,a3			;row 0 of column 0
	movea.l	_ds_frompt(pc),a0
	movea.l	(a0),a0
	lea	DS_STRIDE(a0),a0	;line 1
	moveq	#0,d1
	moveq	#38-1,d3
	tst.b	_ds_gview(pc)
	bne.s	.row3
.row2	movea.l	a0,a6
	movea.l	a1,a5
	move.w	d6,d4
.a2	move.b	(a5),d1
	move.w	(a4,d1.w*2),(a6)+
	lea	38(a5),a5
	dbf	d4,.a2
	movea.l	a3,a5
	move.w	d7,d4
	bmi.s	.c2
.b2	move.b	(a5),d1
	move.w	(a4,d1.w*2),(a6)+
	lea	38(a5),a5
	dbf	d4,.b2
.c2	movea.l	a0,a5
	lea	DS_STRIDE(a0),a6
	moveq	#SMALL_W/16-1,d4
.k2	move.l	(a5)+,(a6)+
	move.l	(a5)+,(a6)+
	move.l	(a5)+,(a6)+
	move.l	(a5)+,(a6)+
	dbf	d4,.k2
	lea	2*DS_STRIDE(a0),a0
	addq.l	#1,a1
	addq.l	#1,a3
	dbf	d3,.row2
	bra.s	.done
.row3	movea.l	a0,a6
	movea.l	a1,a5
	move.w	d6,d4
.a3	move.b	(a5),d1
	move.l	512(a4,d1.w*4),(a6)
	addq.l	#3,a6
	lea	38(a5),a5
	dbf	d4,.a3
	movea.l	a3,a5
	move.w	d7,d4
	bmi.s	.c3
.b3	move.b	(a5),d1
	move.l	512(a4,d1.w*4),(a6)
	addq.l	#3,a6
	lea	38(a5),a5
	dbf	d4,.b3
.c3	movea.l	a0,a5
	lea	DS_STRIDE(a0),a6
	lea	2*DS_STRIDE(a0),a2
	moveq	#FULL_W/16-1,d4
.k3	REPT	4
	move.l	(a5)+,d0
	move.l	d0,(a6)+
	move.l	d0,(a2)+
	ENDR
	dbf	d4,.k3
	lea	3*DS_STRIDE(a0),a0
	addq.l	#1,a1
	addq.l	#1,a3
	dbf	d3,.row3
.done	movem.l	(sp)+,d0-d7/a0-a6
	rts
	ELSE
	muls.w	#76,d5
	HUNK	G_SKY,a2		;the first column
	HUNK	G_DRAWPT,a3		;(the sky's end)
	lea	(a2,d5.l),a1
	movea.l	_ds_frompt(pc),a0
	movea.l	(a0),a0
	lea	DS_STRIDE(a0),a0	;line 1
	movea.l	_ds_slot(pc),a4
	moveq	#96-1,d0		;the columns left
	tst.b	_ds_gview(pc)
	bne.s	.col3
.col2	move.w	(a4)+,d4		;S = 2: the two pixels are in one bank
	addq.w	#2,a4
	lea	(a0,d4.w),a6
	movea.l	a1,a5
	moveq	#38-1,d3
.row2	PX	(a5)+,d1
	PX	d1,(a6)
	PX	d1,PX1(a6)
	PX	d1,DS_STRIDE(a6)
	PX	d1,DS_STRIDE+PX1(a6)
	lea	2*DS_STRIDE(a6),a6
	dbf	d3,.row2
	bsr.s	.step
	dbf	d0,.col2
	bra.s	.done
.col3	move.w	(a4)+,d4		;S = 3
	move.w	(a4)+,d5
	move.w	(a4)+,d6
	movea.l	a0,a6
	movea.l	a1,a5
	moveq	#38-1,d3
.row3	PX	(a5)+,d1
	PX	d1,(a6,d4.w)
	PX	d1,(a6,d5.w)
	PX	d1,(a6,d6.w)
	PX	d1,DS_STRIDE(a6,d4.w)
	PX	d1,DS_STRIDE(a6,d5.w)
	PX	d1,DS_STRIDE(a6,d6.w)
	PX	d1,2*DS_STRIDE(a6,d4.w)
	PX	d1,2*DS_STRIDE(a6,d5.w)
	PX	d1,2*DS_STRIDE(a6,d6.w)
	lea	3*DS_STRIDE(a6),a6
	dbf	d3,.row3
	bsr.s	.step
	dbf	d0,.col3
.done	movem.l	(sp)+,d0-d7/a0-a6
	rts
.step	lea	76(a1),a1		;the next sky column, wrapping
	cmpa.l	a3,a1
	blt.s	.in
	movea.l	a2,a1
.in	rts
	ENDC

; PL_P at $6900 (the water tint, over movea.l #brightentab,a2): the game's clears the red of
; lines 0-79 (d5 = 3) or 40-79 (d5 = 1) of 96 pixels; ours of S times the lines, of the
; view's width.
_t_water
	movem.l	d0-d4/d6/a0-a1,-(sp)
	movea.l	_ds_frompt(pc),a0
	movea.l	(a0),a0
	move.w	_ds_scale(pc),d6
	moveq	#3,d0
	sub.w	d5,d0
	mulu.w	#20,d0
	mulu.w	d6,d0			;the first line
	mulu.w	#DS_STRIDE,d0
	adda.l	d0,a0
	move.w	d5,d2
	addq.w	#1,d2
	mulu.w	#20,d2
	mulu.w	d6,d2
	subq.w	#1,d2			;the lines - 1
	IFD	PENS
	movea.l	_expmem(pc),a1		;pen to pen, red removed (palette.s)
	adda.l	#PA_OFF+PA_TINT,a1
	move.w	#SMALL_W-1,d1
	tst.b	_ds_gview(pc)
	beq.s	.tline
	move.w	#FULL_W-1,d1
.tline	move.w	d1,d3
	moveq	#0,d0
.tpx	move.b	(a0,d3.w),d0
	move.b	(a1,d0.w),(a0,d3.w)
	dbf	d3,.tpx
	lea	DS_STRIDE(a0),a0
	dbf	d2,.tline
	bra.s	.tdone
	ENDC
	moveq	#SMALL_W/32-1,d0
	tst.b	_ds_gview(pc)
	beq.s	.bank
	moveq	#FULL_W/32-1,d0
.bank	moveq	#32-1,d1
.col	movea.l	a0,a1
	move.w	d2,d3
.line	andi.w	#$ff,(a1)
	lea	DS_STRIDE(a1),a1
	dbf	d3,.line
	addq.w	#4,a0
	dbf	d1,.col
	addq.w	#4,a0
	dbf	d0,.bank
.tdone	movem.l	(sp)+,d0-d4/d6/a0-a1
	HUNK	G_BRIGHTEN,a2
	moveq	#0,d2
	rts

; PL_P at $41b2 (DRAWPAUSESCRN, over movea.l #font,a0). The game's draws a grid of 12x10
; blocks of 8x8 over 96x80, each a letter of the option text (its font's colour words, 0
; see-through) or the frame shown (G_PAUSESRC) at half brightness, into the other list
; (G_PAUSEDST); ours the letters S x S, the frame at 1x1.
_t_pause
	movem.l	d0-d7/a0-a6,-(sp)
	HUNK	G_FONT,a0
	HUNK	G_PAUSETEXT,a1
	HUNK	G_PAUSEDST,a2
	movea.l	(a2),a2
	HUNK	G_PAUSESRC,a3
	movea.l	(a3),a3
	movea.l	_ds_slot(pc),a4
	move.w	#SMALL_W,a5		;the view's width and height
	move.w	#SMALL_H,d7
	tst.b	_ds_gview(pc)
	beq.s	.go
	move.w	#FULL_W,a5
	move.w	#FULL_H,d7
.go	subq.w	#1,d7			;the lines left
	moveq	#0,d5			;the texel row
	move.w	_ds_scale(pc),a6
	subq.w	#1,a6			;its lines left
	moveq	#0,d4			;the line's offset
.y	moveq	#0,d6			;x
	moveq	#0,d3			;the texel column
	move.w	_ds_scale(pc),d2
	subq.w	#1,d2
	swap	d2			;(high: the pixels left in it)
.x	move.w	d5,d0			;its block's letter
	lsr.w	#3,d0
	mulu.w	#12,d0
	move.w	d3,d1
	lsr.w	#3,d1
	add.w	d1,d0
	move.b	(a1,d0.w),d1
	move.w	(a4,d6.w*2),d0		;the pixel's offset
	ext.l	d0
	add.l	d4,d0
	subi.b	#65,d1			;as the game's: below A, none
	blt.s	.dim
	andi.w	#$ff,d1
	lsl.w	#7,d1			;128 bytes a letter
	move.w	d5,d2
	andi.w	#7,d2
	lsl.w	#4,d2			;16 a row
	add.w	d2,d1
	move.w	d3,d2
	andi.w	#7,d2
	add.w	d2,d2
	add.w	d2,d1
	move.w	(a0,d1.w),d1
	IFD	PENS
	beq.s	.dim
	andi.w	#$fff,d1		;the letter's pen
	move.l	a0,-(sp)
	movea.l	_expmem(pc),a0
	move.b	PA_OFF+PA_MAP(a0,d1.w),d1
	movea.l	(sp)+,a0
	bra.s	.put
.dim	moveq	#0,d1			;the frame's pen at half brightness
	move.b	(a3,d0.l),d1
	move.l	a0,-(sp)
	movea.l	_expmem(pc),a0
	adda.l	#PA_OFF+PA_PAUSE,a0
	move.b	(a0,d1.w),d1
	movea.l	(sp)+,a0
.put	move.b	d1,(a2,d0.l)
	ELSE
	bne.s	.put
.dim	move.w	(a3,d0.l),d1
	andi.w	#$0eee,d1
	lsr.w	#1,d1
.put	move.w	d1,(a2,d0.l)
	ENDC
	swap	d2
	subq.w	#1,d2
	bpl.s	.same
	move.w	_ds_scale(pc),d2
	subq.w	#1,d2
	addq.w	#1,d3
.same	swap	d2
	addq.w	#1,d6
	cmp.w	a5,d6
	blo.w	.x
	addi.l	#DS_STRIDE,d4
	subq.w	#1,a6
	move.w	a6,d0
	bpl.s	.ysame
	move.w	_ds_scale(pc),a6
	subq.w	#1,a6
	addq.w	#1,d5
.ysame	dbf	d7,.y
	movem.l	(sp)+,d0-d7/a0-a6
	rts


_ds_frompt	dc.l	0	;game addresses of G_FROMPT and G_EYE
_ds_eye		dc.l	0
_ds_slot	dc.l	0	;DA_SLOT's address
_ds_scale	dc.w	2	;S: 2 in the small view, 3 in full screen (_ds_geom)

	IFD	PENS
;----------------------------------------------------------------------
; Pens (resolution plan step 7): the writers write pen bytes from the palette build's pen
; tables (palette.s) instead of colour words.

DA_WATER	= DA_CHUNKY		;the water's pens (the chunky buffer is unused):
					;22 rows of 256, by the pen reflected
DA_FLOOR	= DA_WATER+22*256	;the floors' and textured polygons' pens: their 15
DA_POLY		= DA_FLOOR+XROWS*256	;rows, then what follows the game's table, as a
XROWS		= 24			;Gouraud row past 14 reads it (zeros: black)
DA_SKYTAB	= DA_POLY+XROWS*256	;256 words: pen p twice, then 256 longs: 3 times (_t_sky)

; From _ds_tables (a5 = hunk 0, a4 = the area), once: the game's tables for pens. Its
; colour tables' pointers to the pen tables; the row offsets into them halved (a row of
; pens is half a row of words); each object's palette pointer to its pens (DrawInGun's
; too); SimpleFloorLine's colours as pens (the word's low byte, which doacrossline
; writes); the water's table.
_t_pens
	lea	_t_pensdone(pc),a0
	bset	#0,(a0)
	bne.w	.done
	lea	_t_penptrs(pc),a1
.ptr	move.l	(a1)+,d0		;the operand's game offset; 0 ends
	beq.s	.half
	move.l	(a1)+,d1		;the table's area offset
	add.l	a4,d1
	move.l	d1,(a5,d0.l)
	bra.s	.ptr
.half	lea	_t_halve(pc),a1
.hn	move.l	(a1)+,d0		;game offset; 0 ends
	beq.s	.objs
	lea	(a5,d0.l),a0
	move.w	(a1)+,d1		;words
	subq.w	#1,d1
.hw	lsr.w	(a0)+
	dbf	d1,.hw
	bra.s	.hn
.objs	GLEA	G_OBJECTS,a0
	lea	12(a0),a0
	lea	PA_OBJS(a4),a1
	moveq	#N_OBJECTS-1,d0
.obj	move.l	a1,(a0)
	lea	16(a0),a0
	lea	480(a1),a1
	dbf	d0,.obj
	GLEA	G_SIMPLECOLS,a0
	move.w	#16*32-1,d0
	moveq	#0,d1
.simple	move.w	(a0),d1
	andi.w	#$fff,d1
	move.b	PA_MAP(a4,d1.w),d1
	move.w	d1,(a0)+
	dbf	d0,.simple
	GLEA	G_SIMPLEBLACK,a0
	move.b	PA_MAP(a4),(a0)
	GLEA	G_FLOORPAL,a0
	lea	DA_FLOOR(a4),a1
	bsr.w	.rows
	GLEA	G_TEXPAL,a0
	lea	DA_POLY(a4),a1
	bsr.w	.rows
	; the water: row k, pen p: the pen of brightentab's colour k * 256 + p's colour's low
	; byte, which texturedwater's reflection read takes from the colour word
	lea	DA_SKYTAB(a4),a0	;the sky's pens, 2 and 3 at once
	lea	512(a0),a1
	moveq	#0,d1
.sky	move.l	d1,d0
	lsl.w	#8,d0
	move.b	d1,d0
	move.w	d0,(a0)+
	swap	d0
	move.w	d1,d0
	lsl.w	#8,d0
	move.b	d1,d0
	move.l	d0,(a1)+
	addq.b	#1,d1
	bne.s	.sky
	GLEA	G_BRIGHTEN,a0
	lea	DA_WATER(a4),a1
	moveq	#22-1,d2
.wrow	moveq	#0,d3			;p
.wpen	moveq	#0,d1
	cmp.w	#PEN0,d3
	blo.s	.wcol
	move.w	d3,d1
	add.w	d1,d1
	move.w	PA_PALETTE-2*PEN0(a4,d1.w),d1
	andi.w	#$ff,d1
.wcol	move.w	(a0,d1.w*2),d1
	andi.w	#$fff,d1
	move.b	PA_MAP(a4,d1.w),(a1)+
	addq.w	#1,d3
	cmp.w	#256,d3
	blo.s	.wpen
	lea	512(a0),a0
	dbf	d2,.wrow
.done	rts
.rows	move.w	#XROWS*256-1,d0		;a0 = the game's table, a1 = ours
	moveq	#0,d1
.rw	move.w	(a0)+,d1
	andi.w	#$fff,d1
	move.b	PA_MAP(a4,d1.w),(a1)+
	dbf	d0,.rw
	rts
_t_penptrs				;(port.s: game offsets)
	dc.l	$1fa2e,DA_FLOOR		;FloorLine: lea floorScaleCols,a1
	dc.l	$1f154,DA_FLOOR		;dofloor (FloorLine's overwrites it)
	dc.l	$1f2ea,DA_FLOOR		;dofloorGOUR
	dc.l	$1f39a,DA_FLOOR
	dc.l	$220cc,DA_POLY		;dopoly: movea.l #TexturePal,a1
	dc.l	$2238c,DA_POLY		;dopolyg
	dc.l	$22672,DA_POLY		;dopolyh
	dc.l	$21086,DA_WATER		;texturedwater: movea.l #brightentab,a1
	dc.l	0
_t_halve				;(port.s: game offsets)
	dc.l	$1a4f0			;see-through walls' brightness rows (words)
	dc.w	33
	dc.l	$1a772			;walls'
	dc.w	65
	dc.l	$1faae			;FloorLine's rows (29 longs)
	dc.w	58
	dc.l	$217ca			;bitmaps' rows, dopoly's too (x 8)
	dc.w	74
	dc.l	0
_t_pensdone	dc.b	0
	EVEN

; PL_PS at $8aea (LightDraw, over movea.l #brightentab,a4): pen to pen, brighter; d7 is
; read a byte at a time
_t_light
	movea.l	_expmem(pc),a4
	adda.l	#PA_OFF+PA_LIGHT,a4
	moveq	#0,d7
	rts

; PL_PS at $1d0e8 (itsawalldraw, over move.l a3,G_WALLPAL; d1 = the wall's number): the
; wall's pen table instead, 32 rows of 32 pens
_t_wallpal
	movem.l	d0-d2/a0-a1,-(sp)
	movea.l	_expmem(pc),a0
	adda.l	#PA_OFF+PA_WALLS,a0
	andi.l	#$ffff,d1
	move.l	d1,d0
	lsl.l	#8,d0
	lsl.l	#2,d0
	adda.l	d0,a0
	move.l	a0,d0
	HUNK	G_WALLPAL,a0
	move.l	d0,(a0)
	; the unpacked planes (_t_unwalls): for each packing, plane - the texture / 2, so that
	; a column's address / 2 + that is its column in the plane; 0 when not unpacked
	moveq	#0,d0
	moveq	#0,d2
	cmpi.w	#N_WALLS,d1
	bhs.s	.k
	movea.l	_expmem(pc),a0
	adda.l	#PA_OFF+DA_UWTAB,a0
	move.l	(a0,d1.l*8),d0
	beq.s	.k
	move.l	4(a0,d1.l*8),d2
	move.l	a3,d1			;the file; its texture from 2048 on
	addi.l	#2048,d1
	lsr.l	#1,d1
	sub.l	d1,d0
.k	lea	_uw_k(pc),a1
	move.l	d0,(a1)+
	add.l	d2,d0
	move.l	d0,(a1)+
	add.l	d2,d0
	move.l	d0,(a1)
	movem.l	(sp)+,d0-d2/a0-a1
	rts

_uw_k	dc.l	0,0,0			;the walls' loops' plane offsets, by packing

; PL_P at $2120a (ObjDraw, at its clear of the 80-entry depth list; the game's movem has
; saved d0-d7/a1-a6, a0 is the caller's): a1 = ObjectData (64-byte entries to one with a
; negative first word), a2 = ObjRotated, a3 = the list. The game walks every object for
; each zone drawn (32 a frame), keeping those whose GraphicRoom is the zone and whose
; objInTop is DOUPPER, and inserts each by depth before the first entry at or below it.
; Ours puts the objects in zone lists, in their order, once a frame (when fromPt is not
; the last list's: the game sets the rooms in its logic, not while it draws), and inserts
; the zone's the same way, shifting only the entries in use, then ends them with the
; game's empty entry ($8001 deep). Out of range (a zone of OB_ZONES or more, OB_MAX
; objects or more): the game's clear and walk. On to its draw ($21272).
_t_objsort
	movea.l	_ds_frompt(pc),a5
	move.l	(a5),d0
	lea	_ob_key(pc),a5
	cmp.l	(a5),d0
	beq.s	.cached
	move.l	d0,(a5)
	bsr.w	.build
.cached	tst.b	_ob_ok(pc)
	beq.w	.game
	HUNK	G_CURRZONE,a5
	move.w	(a5),d2
	cmpi.w	#OB_ZONES,d2
	bhs.w	.game			;(negative too)
	HUNK	G_DOUPPER,a5
	move.b	(a5),d4
	movea.l	_expmem(pc),a5
	adda.l	#PA_OFF+DA_OBHEAD,a5	;heads, then the links at +2 * OB_ZONES
	moveq	#0,d5			;entries in use
	move.w	(a5,d2.w*2),d0
	bmi.s	.end
.obj	move.w	d0,d1
	lsl.w	#6,d1
	lea	(a1,d1.w),a6
	move.b	63(a6),d3		;objInTop
	eor.b	d4,d3
	bne.s	.next
	move.w	(a6),d1
	move.w	2(a2,d1.w*8),d1		;its depth
	movea.l	a3,a4			;the first entry at or below it
	move.w	d5,d6
	bra.s	.find
.deeper	cmp.w	(a4),d1
	bge.s	.at
	addq.l	#4,a4
.find	dbf	d6,.deeper
.at	move.w	d5,d6			;shift those from it up, the 80th dropped
	cmpi.w	#80,d6
	blo.s	.room
	moveq	#79,d6
.room	lea	(a3,d6.w*4),a6
	bra.s	.shift
.up	move.l	-(a6),4(a6)
.shift	cmpa.l	a4,a6
	bhi.s	.up
	move.w	d1,(a4)
	move.w	d0,2(a4)
	cmpi.w	#80,d5
	beq.s	.next
	addq.w	#1,d5
.next	move.w	2*OB_ZONES(a5,d0.w*2),d0
	bpl.s	.obj
.end	cmpi.w	#80,d5
	beq.s	.draw
	move.l	#$80010000,(a3,d5.w*4)
.draw	JMPG	G_OBJSORTED
.game	moveq	#79,d7			;the game's clear, then its walk
.clr	move.l	#$80010000,(a3)+
	dbf	d7,.clr
	JMPG	G_OBJWALK

; the zone lists: heads all -1, then the objects from the last up, each pushed onto its
; zone's list; _ob_ok clear when out of range
.build	movea.l	_expmem(pc),a5
	adda.l	#PA_OFF+DA_OBHEAD,a5
	lea	_ob_ok(pc),a6
	clr.b	(a6)
	movea.l	a5,a4
	move.w	#OB_ZONES/2-1,d7
	moveq	#-1,d0
.hd	move.l	d0,(a4)+
	dbf	d7,.hd
	movea.l	a1,a4			;count them
	moveq	#0,d1
.count	tst.w	(a4)
	bmi.s	.counted
	lea	64(a4),a4
	addq.w	#1,d1
	cmpi.w	#OB_MAX,d1
	blo.s	.count
	rts
.counted
	subq.w	#1,d1
	bmi.s	.built
.push	lea	-64(a4),a4
	move.w	26(a4),d2		;GraphicRoom
	bmi.s	.none			;(-1: in no zone)
	cmpi.w	#OB_ZONES,d2
	bhs.s	.out
	move.w	(a5,d2.w*2),2*OB_ZONES(a5,d1.w*2)
	move.w	d1,(a5,d2.w*2)
.none	dbf	d1,.push
.built	st	(a6)
.out	rts

_ob_key	dc.l	0			;fromPt when the lists were built (0: not built)
_ob_ok	dc.b	0			;the lists are valid
	even

; PL_P at $219d8 (BitMapObj's loop over the object's columns, to objbehind $21a82, whose
; GETREGS restores every register): d3 + 1 columns, d7 the strips' index (16.16, step a2),
; a1 each column's x (objintocop), topPt, midobj and WAD_PTR the game's; every column the
; same rows: d4 + 1 from line topPt, start d5, step d2 (frac:int), pens a4. A strip (a long:
; the packing in its top byte, as the game's signed tests read it; 0 none) is a column of
; texels; at a distance its texels span several columns, which read the same strip.
; Neighbouring columns with the same strip (and consecutive x) are one run, up to BMW_MAX
; wide: with less than a texel a pixel and two rows or more, each texel's rows filled across
; the run (_t_bmw0-2), else each column by _t_bm0-2. The lines are the game's
; (tools/bmobjcheck.py).
BMW_MAX	= 32
_t_bmobj
	HUNK	G_WADPTR,a0
	move.l	(a0),-(sp)		;4(sp) the wad
	HUNK	G_TOPPT,a0
	move.l	(a0),-(sp)		;(sp) the object's top line
	HUNK	G_MIDOBJ,a0
	movea.l	(a0),a3			;the strips
.col	move.l	d7,d0
	swap	d0
	lea	(a3,d0.w*4),a5		;the column's strip
	add.l	a2,d7
	move.w	(a1)+,d6		;its x
	moveq	#1,d1			;the run's columns
.grp	tst.w	d3			;the next column: in the run when it reads the
	beq.s	.run			;same strip at the next x
	cmpi.w	#BMW_MAX,d1
	beq.s	.run
	move.l	d7,d0
	swap	d0
	lea	(a3,d0.w*4),a0
	cmpa.l	a0,a5
	bne.s	.run
	move.w	(a1),d0
	sub.w	d6,d0
	cmp.w	d1,d0
	bne.s	.run
	add.l	a2,d7
	addq.l	#2,a1
	subq.w	#1,d3
	addq.w	#1,d1
	bra.s	.grp
.run	move.l	(a5),d0
	beq.w	.next			;no strip
	movea.l	4(sp),a0
	andi.l	#$ffffff,d0
	adda.l	d0,a0
	movea.l	(sp),a6
	adda.w	d6,a6
	cmpi.w	#1,d1
	beq.s	.cols
	tst.w	d2			;a texel a pixel or more: by columns
	bne.s	.cols
	tst.w	d4			;one row: by columns
	beq.s	.cols
	move.w	d1,d6			;the width
	cmpi.b	#1,(a5)
	bgt.s	.w2
	beq.s	.w1
	bsr.w	_t_bmw0
	bra.s	.next
.w1	bsr.w	_t_bmw1
	bra.s	.next
.w2	bsr.w	_t_bmw2
	bra.s	.next
.cols	move.w	d1,-(sp)		;the columns left in the run,
	move.l	a6,-(sp)		;the next one's top
.c	movea.l	(sp),a6
	cmpi.b	#1,(a5)
	bgt.s	.c2
	beq.s	.c1
	bsr.w	_t_bm0
	bra.s	.cn
.c1	bsr.w	_t_bm1
	bra.s	.cn
.c2	bsr.w	_t_bm2
.cn	addq.l	#1,(sp)
	subq.w	#1,4(sp)
	bne.s	.c
	addq.l	#6,sp
.next	dbf	d3,.col
	addq.l	#8,sp
	JMPG	G_OBJBEHIND

; a run of d6 columns (2 to BMW_MAX) from a6, less than a texel a pixel, d4 + 1 rows (two or
; more), strip a0: each texel's pen in the four bytes of d7, its rows filled d6 wide by the
; width's row loop (a5) until the row's fraction (d6) carries; a transparent texel's rows
; skipped. The next row's texel is read only when there is a row for it, as the game reads
; only the rows it draws. d3, d7, a1, a3 and a5 saved.
BMWIDE	MACRO				;\1 the packing
_t_bmw\1
	movem.l	d3/d7/a1/a3/a5,-(sp)
	lea	_t_bmwx\1(pc),a3
	lea	_t_bmwt(pc),a5
	add.w	d6,d6
	adda.w	-2(a5,d6.w),a5
	move.l	d5,d6
	move.l	d5,d1
	move.w	d4,d3
	moveq	#0,d0			;(bits 8-15 clear for the pen's index)
_t_bmwx\1
	BMTEX	\1
	beq.w	_t_bmwtr
	move.b	(a4,d0.w),d7
	move.b	d7,d0
	lsl.w	#8,d7
	move.b	d0,d7
	move.w	d7,d0
	swap	d7
	move.w	d0,d7
	moveq	#0,d0
	jmp	(a5)
	ENDM

	BMWIDE	0
	BMWIDE	1
	BMWIDE	2

_t_bmwtr				;a transparent texel's rows
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwtr
_t_bmwc	bcc.s	.done			;the rows done, or the fraction carried:
	subq.w	#1,d3			;the next texel's when a row is left for it
	bmi.s	.done
	addq.w	#1,d1
	jmp	(a3)
.done	movem.l	(sp)+,d3/d7/a1/a3/a5
	rts

_t_bmwf1
	move.b	d7,0(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf1
	bra.w	_t_bmwc
_t_bmwf2
	move.w	d7,0(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf2
	bra.w	_t_bmwc
_t_bmwf3
	move.w	d7,0(a6)
	move.b	d7,2(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf3
	bra.w	_t_bmwc
_t_bmwf4
	move.l	d7,0(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf4
	bra.w	_t_bmwc
_t_bmwf5
	move.l	d7,0(a6)
	move.b	d7,4(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf5
	bra.w	_t_bmwc
_t_bmwf6
	move.l	d7,0(a6)
	move.w	d7,4(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf6
	bra.w	_t_bmwc
_t_bmwf7
	move.l	d7,0(a6)
	move.w	d7,4(a6)
	move.b	d7,6(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf7
	bra.w	_t_bmwc
_t_bmwf8
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf8
	bra.w	_t_bmwc
_t_bmwf9
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.b	d7,8(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf9
	bra.w	_t_bmwc
_t_bmwf10
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.w	d7,8(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf10
	bra.w	_t_bmwc
_t_bmwf11
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.w	d7,8(a6)
	move.b	d7,10(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf11
	bra.w	_t_bmwc
_t_bmwf12
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf12
	bra.w	_t_bmwc
_t_bmwf13
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.b	d7,12(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf13
	bra.w	_t_bmwc
_t_bmwf14
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.w	d7,12(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf14
	bra.w	_t_bmwc
_t_bmwf15
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.w	d7,12(a6)
	move.b	d7,14(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf15
	bra.w	_t_bmwc
_t_bmwf16
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf16
	bra.w	_t_bmwc
_t_bmwf17
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.b	d7,16(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf17
	bra.w	_t_bmwc
_t_bmwf18
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.w	d7,16(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf18
	bra.w	_t_bmwc
_t_bmwf19
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.w	d7,16(a6)
	move.b	d7,18(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf19
	bra.w	_t_bmwc
_t_bmwf20
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf20
	bra.w	_t_bmwc
_t_bmwf21
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.b	d7,20(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf21
	bra.w	_t_bmwc
_t_bmwf22
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.w	d7,20(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf22
	bra.w	_t_bmwc
_t_bmwf23
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.w	d7,20(a6)
	move.b	d7,22(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf23
	bra.w	_t_bmwc
_t_bmwf24
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf24
	bra.w	_t_bmwc
_t_bmwf25
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.b	d7,24(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf25
	bra.w	_t_bmwc
_t_bmwf26
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.w	d7,24(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf26
	bra.w	_t_bmwc
_t_bmwf27
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.w	d7,24(a6)
	move.b	d7,26(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf27
	bra.w	_t_bmwc
_t_bmwf28
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.l	d7,24(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf28
	bra.w	_t_bmwc
_t_bmwf29
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.l	d7,24(a6)
	move.b	d7,28(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf29
	bra.w	_t_bmwc
_t_bmwf30
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.l	d7,24(a6)
	move.w	d7,28(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf30
	bra.w	_t_bmwc
_t_bmwf31
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.l	d7,24(a6)
	move.w	d7,28(a6)
	move.b	d7,30(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf31
	bra.w	_t_bmwc
_t_bmwf32
	move.l	d7,0(a6)
	move.l	d7,4(a6)
	move.l	d7,8(a6)
	move.l	d7,12(a6)
	move.l	d7,16(a6)
	move.l	d7,20(a6)
	move.l	d7,24(a6)
	move.l	d7,28(a6)
	lea	DS_STRIDE(a6),a6
	add.l	d2,d6
	dbcs	d3,_t_bmwf32
	bra.w	_t_bmwc
_t_bmwt				;by width - 1: its row loop
	dc.w	_t_bmwf1-_t_bmwt
	dc.w	_t_bmwf2-_t_bmwt
	dc.w	_t_bmwf3-_t_bmwt
	dc.w	_t_bmwf4-_t_bmwt
	dc.w	_t_bmwf5-_t_bmwt
	dc.w	_t_bmwf6-_t_bmwt
	dc.w	_t_bmwf7-_t_bmwt
	dc.w	_t_bmwf8-_t_bmwt
	dc.w	_t_bmwf9-_t_bmwt
	dc.w	_t_bmwf10-_t_bmwt
	dc.w	_t_bmwf11-_t_bmwt
	dc.w	_t_bmwf12-_t_bmwt
	dc.w	_t_bmwf13-_t_bmwt
	dc.w	_t_bmwf14-_t_bmwt
	dc.w	_t_bmwf15-_t_bmwt
	dc.w	_t_bmwf16-_t_bmwt
	dc.w	_t_bmwf17-_t_bmwt
	dc.w	_t_bmwf18-_t_bmwt
	dc.w	_t_bmwf19-_t_bmwt
	dc.w	_t_bmwf20-_t_bmwt
	dc.w	_t_bmwf21-_t_bmwt
	dc.w	_t_bmwf22-_t_bmwt
	dc.w	_t_bmwf23-_t_bmwt
	dc.w	_t_bmwf24-_t_bmwt
	dc.w	_t_bmwf25-_t_bmwt
	dc.w	_t_bmwf26-_t_bmwt
	dc.w	_t_bmwf27-_t_bmwt
	dc.w	_t_bmwf28-_t_bmwt
	dc.w	_t_bmwf29-_t_bmwt
	dc.w	_t_bmwf30-_t_bmwt
	dc.w	_t_bmwf31-_t_bmwt
	dc.w	_t_bmwf32-_t_bmwt
_t_bmwend

; From _p_loaded, at each level's load (a4 = the area, a5 = hunk 0): each wall file's
; texture unpacked into three planes of a byte a texel, one for each packing (lt: the low
; 5 bits of a word, eq: bits 5-9, gt: the high byte / 4, as the game's loops read them),
; a word's texels at the same index in each. DA_UWTAB gets each wall's plane 0 and plane
; size; a wall past the area's end stays 0 and is drawn from its packed texture.
_t_unwalls
	movea.l	a4,a1
	adda.l	#DA_UWTAB,a1
	moveq	#N_WALLS*2-1,d0
.clr	clr.l	(a1)+
	dbf	d0,.clr
	movea.l	a4,a1
	adda.l	#DA_UWTAB,a1
	movea.l	a4,a2
	adda.l	#DA_UWALLS,a2
	move.l	a4,d6
	addi.l	#PA_SIZE,d6		;the area's end
	GLEA	G_WALLCHUNK,a6
	addq.l	#4,a6
	GLEA	G_WALLTILES,a3
	moveq	#N_WALLS-1,d7
.wall	move.l	(a6),d0
	beq.s	.done
	subi.l	#2048,d0
	lsr.l	#1,d0			;the texture's words: each plane's bytes
	move.l	d0,d1
	add.l	d1,d1
	add.l	d0,d1
	add.l	a2,d1
	cmp.l	d6,d1
	bhi.s	.done
	movea.l	(a3)+,a0
	lea	2048(a0),a0
	move.l	a2,(a1)+
	move.l	d0,(a1)+
	move.w	d0,d3
	subq.w	#1,d3
.texel	move.w	(a0)+,d4
	move.b	d4,d5
	andi.b	#31,d5
	move.b	d5,(a2)
	move.w	d4,d5
	lsr.w	#5,d5
	andi.b	#31,d5
	move.b	d5,(a2,d0.l)
	lsr.w	#8,d4
	lsr.b	#2,d4
	move.b	d4,(a2,d0.l*2)
	addq.l	#1,a2
	dbf	d3,.texel
	adda.l	d0,a2
	adda.l	d0,a2
	move.l	a2,d1			;the next wall on a word
	addq.l	#1,d1
	andi.b	#$fe,d1
	movea.l	d1,a2
	adda.w	_gwall(pc),a6
	dbf	d7,.wall
.done	rts
	ENDC
