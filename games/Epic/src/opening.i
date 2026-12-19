; Opening and launch scenes. Keep the source cel, sound cursor and
; actor script on their native tick. Draw intermediate poses from copies.
EPIC_OPENING_ACTORS = 10         ; native scene loader examines ten cast slots
EPIC_OPENING_POSE = 28          ; native actor pointer and six fixed-point longs
EPIC_OPENING_ACTOR = 52

EPIC_OPENING_FILE = 0
EPIC_OPENING_CAST = 4           ; count, then pointer list at count + $52
EPIC_OPENING_STEP = 8
EPIC_OPENING_RETIRE = 12
EPIC_OPENING_SWAP = 16
EPIC_OPENING_WAIT = 20
EPIC_OPENING_KEY = 24
EPIC_OPENING_COPY = 28
EPIC_OPENING_PROJECT = 32
EPIC_OPENING_QUEUE = 36
EPIC_OPENING_DRAW = 40
EPIC_OPENING_HOOK = 44
EPIC_OPENING_SIGNATURE = 48
EPIC_OPENING_PATCHES = 56
EPIC_OPENING_POLYGON_HOOK = 60
EPIC_OPENING_POLYGON_SIGNATURE = 64
EPIC_OPENING_POLYGON_CLEAR = 72
EPIC_OPENING_POLYGON_BACKGROUND = 76
EPIC_OPENING_POLYGON_COPY = 80

_epic_install_v2_opening
	movea.l	_long(pc),a1
	lea	_epic_opening_v2(pc),a2
	bra.s	_epic_install_opening
_epic_install_hd_opening
	movea.l	_expmem(pc),a1
	lea	_epic_opening_hd(pc),a2
	bra.s	_epic_install_opening
_epic_install_md_opening
	movea.l	_epic_md_base(pc),a1
	lea	_epic_opening_md(pc),a2
_epic_install_opening
	move.l	EPIC_OPENING_HOOK(a2),d0
	lea	(a1,d0.l),a0
	move.l	(a0)+,d0
	cmp.l	EPIC_OPENING_SIGNATURE(a2),d0
	bne.s	.disabled
	move.l	(a0),d0
	cmp.l	EPIC_OPENING_SIGNATURE+4(a2),d0
	bne.s	.disabled
	move.l	EPIC_OPENING_POLYGON_HOOK(a2),d0
	lea	(a1,d0.l),a0
	move.l	(a0)+,d0
	cmp.l	EPIC_OPENING_POLYGON_SIGNATURE(a2),d0
	bne.s	.disabled
	move.l	(a0),d0
	cmp.l	EPIC_OPENING_POLYGON_SIGNATURE+4(a2),d0
	bne.s	.disabled
	lea	_epic_opening_base(pc),a0
	move.l	a1,(a0)+
	move.l	a2,(a0)
	move.l	EPIC_OPENING_PATCHES(a2),d0
	lea	(a2,d0.l),a0
	bra.w	_epic_install_timing
.disabled
	rts

EPIC_OPENING_PATCH:MACRO
\1
	PL_START
	PL_PSS	\2,_epic_opening_step,2
	PL_PSS	\3,_epic_opening_step,2
	PL_END
	ENDM
	EPIC_OPENING_PATCH _epic_opening_v2_patches,$83fc,$84f0
	EPIC_OPENING_PATCH _epic_opening_hd_patches,$9384,$9488
	EPIC_OPENING_PATCH _epic_opening_md_patches,$840e,$8502

; Loaded code offsets. Queue init and drawing enter the actual routines:
; the native trampolines expect and rewrite an absolute JSR at their caller.
_epic_opening_v2
	dc.l	$89c0,$543c,$5640,$56aa,$56,$6118,$60ee,$8480,$55f8,$e222,$e252
	dc.l	$83fc,$4ebad242,$4ebad2a8,_epic_opening_v2_patches-_epic_opening_v2
	dc.l	$84f0,$4ebad14e,$4ebad1b4,$61e2,$5c20,$8056
_epic_opening_hd
	dc.l	$99a6,$631c,$6520,$658a,$d8,$7088,$705a,$9418,$64d8,$f378,$f3a8
	dc.l	$9384,$4ebad19a,$4ebad200,_epic_opening_hd_patches-_epic_opening_hd
	dc.l	$9488,$4ebad096,$4ebad0fc,$71ce,$6b0e,$8f74
_epic_opening_md
	dc.l	$8950,$5438,$563c,$56a6,$52,$6114,$60ea,$8492,$55f4,$c1f2,$c222
	dc.l	$840e,$4ebad22c,$4ebad292,_epic_opening_md_patches-_epic_opening_md
	dc.l	$8502,$4ebad138,$4ebad19e,$61de,$5c20,$8068

; A0 receives the native entry or data pointer. Keep the caller's A5/A6
; available for the original cel copy and the renderer's working registers.
EPIC_OPENING_ADDRESS:MACRO
	movea.l	_epic_opening_layout(pc),a0
	movea.l	\1(a0),a0
	adda.l	_epic_opening_base(pc),a0
	ENDM

; Native $55f8 has just queued the poses for this tick's first picture.
; Save those inputs before the step changes them or removes an actor.
_epic_opening_step
	lea	_epic_opening_count(pc),a1
	clr.w	(a1)
	EPIC_OPENING_ADDRESS EPIC_OPENING_FILE
	move.l	(a0),d0
	cmpi.l	#'PLAU',d0
	beq.s	.cast
	move.l	d0,d1
	andi.l	#$ffff00ff,d1
	cmpi.l	#$415f002e,d1
	bne.s	.step
	lsr.w	#8,d0
	subi.w	#'1',d0
	cmpi.w	#5,d0
	bhi.s	.step
.cast
	EPIC_OPENING_ADDRESS EPIC_OPENING_CAST
	moveq	#0,d0
	move.w	(a0),d0
	beq.s	.step
	cmpi.w	#EPIC_OPENING_ACTORS,d0
	bhi.s	.step
	move.w	d0,(a1)
	movem.l	d3-d6/a3,-(sp)
	adda.w	#$52,a0
	lea	_epic_opening_before(pc),a1
	subq.w	#1,d0
.actor
	movea.l	(a0)+,a3
	move.l	a3,(a1)+
	movem.l	24(a3),d1-d6
	movem.l	d1-d6,(a1)
	adda.w	#24,a1
	dbra	d0,.actor
	movem.l	(sp)+,d3-d6/a3
.step
	EPIC_OPENING_ADDRESS EPIC_OPENING_STEP
	jsr	(a0)
	EPIC_OPENING_ADDRESS EPIC_OPENING_RETIRE
	jmp	(a0)

; A1 points to the live field counter, D1 is the period and D2 is the
; background type (1 = decoded cel, 2 = static polygon backdrop).
; The ordinary pacing hook has reached
; this script tick's display deadline. If the cast is unchanged, publish
; the native picture and use the available fields for extra pictures.
_epic_opening_present
	moveq	#0,d0
	move.w	_epic_opening_count(pc),d0
	beq.w	.leave
	movem.l	d3-d7/a3-a6,-(sp)
	movea.l	a1,a6
	move.l	d1,d6
	lea	_epic_opening_kind(pc),a0
	move.w	d2,(a0)
	EPIC_OPENING_ADDRESS EPIC_OPENING_CAST
	cmp.w	(a0),d0
	bne.w	.native
	adda.w	#$52,a0
	lea	_epic_opening_before(pc),a1
	move.w	d0,d7
	subq.w	#1,d7
.identity
	move.l	(a0)+,d1
	cmp.l	(a1),d1
	bne.w	.native
	adda.w	#EPIC_OPENING_POSE,a1
	dbra	d7,.identity
	move.w	d0,d7
	move.l	_epic_movie_clock(pc),d5
.publish
	bsr.w	_epic_wait_publish
	move.w	d0,-(sp)
	EPIC_OPENING_ADDRESS EPIC_OPENING_SWAP
	jsr	(a0)
	lea	_epic_opening_swaps(pc),a0
	addq.l	#1,(a0)
	move.w	(sp)+,sr
	EPIC_OPENING_ADDRESS EPIC_OPENING_WAIT
	jsr	(a0)
	move.l	(a6),d0
	sub.l	d5,d0
	move.l	d6,d1
	subq.w	#4,d1                 ; reserve the native decode and two waits
	move.w	_epic_opening_kind(pc),d2
	cmpi.w	#2,d2
	bne.s	.budget
	addq.w	#1,d1                 ; static backdrop needs no decode
.budget
	tst.w	d1
	ble.s	.finished
	cmp.l	d1,d0
	bcc.s	.finished
	EPIC_OPENING_ADDRESS EPIC_OPENING_KEY
	cmpi.b	#$c0,(a0)
	beq.s	.finished
	cmpi.b	#$c5,(a0)
	beq.s	.finished
	cmpi.b	#$d9,(a0)
	beq.s	.finished
	btst	#6,$bfe001
	beq.s	.finished
	addq.l	#1,d0                 ; sample the next field's picture
	bsr	_epic_opening_draw
	bra.w	.publish
.finished
	moveq	#1,d0
	bra.s	.restore
.native
	moveq	#0,d0
.restore
	movem.l	(sp)+,d3-d7/a3-a6
.leave
	rts

; Replace only the render list with copies for the duration of $55f8.
; Its projection queue then points to those copies until $e252 completes.
_epic_opening_draw
	movem.l	d5-d7/a4-a6,-(sp)
	move.l	d0,d2
	move.w	d6,d1
	EPIC_OPENING_ADDRESS EPIC_OPENING_CAST
	lea	$52(a0),a6
	lea	_epic_opening_before(pc),a0
	lea	_epic_opening_mixed(pc),a2
	move.w	d7,d5
	subq.w	#1,d5
.actor
	movea.l	(a0)+,a1
	move.l	a2,(a6)+
	move.w	#12,d0
.copy
	move.l	(a1)+,(a2)+
	dbra	d0,.copy
	lea	-EPIC_OPENING_ACTOR+24(a2),a3
	moveq	#5,d0
.mix
	move.l	(a3),d3
	sub.l	(a0),d3
	; Split the delta into quotient and remainder before multiplying.
	; This keeps the full signed range on a 68060 with 32-bit operands.
	dc.w	$4c41,$3804           ; divsl.l d1,d4:d3 (32-bit dividend)
	dc.w	$4c02,$3803           ; muls.l d2,d3 (32-bit result)
	muls.w	d2,d4
	divs.w	d1,d4
	ext.l	d4
	add.l	d4,d3
	add.l	(a0)+,d3
	move.l	d3,(a3)+
	dbra	d0,.mix
	dbra	d5,.actor

	move.l	a4,usp
	move.w	_epic_opening_kind(pc),d0
	cmpi.w	#2,d0
	beq.s	.static
	EPIC_OPENING_ADDRESS EPIC_OPENING_COPY
	jsr	(a0)
	bra.s	.background
.static
	EPIC_OPENING_ADDRESS EPIC_OPENING_POLYGON_CLEAR
	jsr	(a0)
	EPIC_OPENING_ADDRESS EPIC_OPENING_POLYGON_BACKGROUND
	movea.l	(a0),a5
	movea.l	$c0.w,a6
	EPIC_OPENING_ADDRESS EPIC_OPENING_POLYGON_COPY
	jsr	(a0)
.background
	move.l	usp,a4
	EPIC_OPENING_ADDRESS EPIC_OPENING_QUEUE
	jsr	(a0)
	EPIC_OPENING_ADDRESS EPIC_OPENING_PROJECT
	jsr	(a0)
	lea	_epic_opening_before(pc),a0
	movea.l	_epic_opening_layout(pc),a1
	movea.l	EPIC_OPENING_CAST(a1),a1
	adda.l	_epic_opening_base(pc),a1
	adda.w	#$52,a1
	move.w	_epic_opening_count(pc),d0
	subq.w	#1,d0
.restore
	move.l	(a0),(a1)+
	adda.w	#EPIC_OPENING_POSE,a0
	dbra	d0,.restore
	EPIC_OPENING_ADDRESS EPIC_OPENING_DRAW
	jsr	(a0)
	movem.l	(sp)+,d5-d7/a4-a6
	rts

_epic_opening_base
	dc.l	0
_epic_opening_layout
	dc.l	0
_epic_opening_count
	dc.w	0
_epic_opening_swaps
	dc.l	0
_epic_opening_before
	dcb.b	EPIC_OPENING_ACTORS*EPIC_OPENING_POSE,0
_epic_opening_mixed
	dcb.b	EPIC_OPENING_ACTORS*EPIC_OPENING_ACTOR,0
_epic_opening_kind
	dc.w	0
