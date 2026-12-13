;---------------------------------------------------------------------------
; Enhanced framerate (CUSTOM2, 68020 or better): the world steps every EN_TICK
; fields, and the frames between steps are drawn with the camera blended between
; the last two steps.
;
; The flight main loop (game $6c0-$aa0, one pass a frame) keeps its simulation
; calls and loses its pure drawing: the clear, horizon, own aircraft, world,
; cockpit and HUD, messages, the swap, the VBL wait and the instruments. At the
; clear's call ($7ec) _EnSnap snapshots the camera (the 18 bytes $9fb6 that $aafe
; writes: x, y, z longs and three angle words), where the original would draw
; it. At the swap ($a44) _EnFrames runs the warnings call it replaced, then draws
; frames: each one goes to the first field F it can make (after the last one
; shown, and its last cost from now), with the camera k = F-T of EN_TICK of the
; way from the previous step's to this one's (T the step's field on the fixed
; cadence). A frame for k = EN_TICK is the step's own pose, as the original drew
; it. When F lies past the step (k > EN_TICK) the next step runs first, T moving
; on by EN_TICK; more than a step behind, the time is dropped. Each frame runs the
; game's drawing calls in the original order and puts the live camera back after.
;
; Later PAL release only (game loaded at $720e). docs/internals.md, "Enhanced
; framerate".
;---------------------------------------------------------------------------

EN_TICK		equ	7			; fields a step: 7.1 Hz, the flight model's real time
EN_GAP		equ	3*EN_TICK		; a longer gap between steps restarts the blend

G		equ	GAMEADDR_PAL
G_FIELDS	equ	G+$fb90			; long, the VBL handler's field counter
G_CAM		equ	G+$9fb6			; camera: x, y, z, angles $9fc2, $9fc4, $9fc6
G_PLAYER	equ	G+$9fca			; the player's aircraft: x, y, z, angles $9fd6-$9fda
G_CAMCOPY	equ	G+$143a			; the renderer's camera copy, then its matrix at $1446
G_MATRIX	equ	G+$f30			; matrix from d0=$9fc4, d1=$9fc6, d2=$9fc2
G_CLEAR		equ	G+$87ca
G_HORIZON	equ	G+$1cef2
G_SORTN1	equ	G+$2cfc
G_SORTN2	equ	G+$2cf8
G_SORT		equ	G+$1d8f2		; objects sorted against the camera (the step reads it too)
G_PLAYERY	equ	G+$9fce
G_OWN		equ	G+$af1a			; the player's aircraft, outside views
G_WORLD		equ	G+$2d8e
G_HUD		equ	G+$e836
G_MSG		equ	G+$26dc6
G_SWAP		equ	G+$b0e
G_WARN		equ	G+$183c8
G_INSTR		equ	G+$cb4c
G_BLITMODE	equ	G+$fdae
G_VIEW		equ	G+$a0b2			; 0 the cockpit, 1-9 outside views

POSE		equ	18			; a pose: x, y, z longs, three angle words
CAM_SIZE	equ	2*POSE			; the camera's pose, then the player's
COPY_SIZE	equ	30			; $143a-$1457: camera copy and matrix

_PL_Game_PAL_Enh
		PL_START
		PL_PS	$7ec,_EnSnap			; jsr clear: snapshot the camera instead
		PL_S	$7f2,6				; horizon
		PL_S	$818,6				; own aircraft
		PL_S	$824,6				; world
		PL_S	$a04,6				; cockpit and HUD
		PL_S	$a10,6				; messages
		PL_PS	$a44,_EnFrames			; swap, warnings, VBL wait, instruments
		PL_SA	$a4a,$a62
		PL_END

_Enhanced	dc.b	0
_EnValid	dc.b	0				; a step has been snapshot
_EnView		dc.w	-1				; the view at the last step
_EnT		dc.l	0				; field of the last step
_EnShown	dc.l	0				; field of the last frame shown
_EnCost		dc.l	2				; fields from a frame's start to its swap
_EnPrev		ds.b	CAM_SIZE			; camera at the previous step
_EnCur		ds.b	CAM_SIZE			; camera at the last step
_EnLive		ds.b	CAM_SIZE+COPY_SIZE		; live camera and copy while a frame draws
		even

		machine	68020

; At the step's drawing point: snapshot the camera.
_EnSnap		movem.l	d0-d2/a0-a2,-(sp)
		lea	_EnCur(pc),a1
		lea	_EnPrev(pc),a2
		move.l	G_FIELDS,d0
		move.w	G_VIEW,d2
		tst.b	_EnValid(pc)
		beq	.restart
		cmp.w	_EnView(pc),d2
		bne	.restart
		move.l	d0,d1
		sub.l	_EnT(pc),d1			; signed: a step runs up to a frame early
		cmp.l	#EN_GAP,d1
		bgt	.restart
		lea	G_CAM,a0			; previous = last, last = live
		bsr	.shift
		lea	G_PLAYER,a0
		bsr	.shift
		bra	.done
.shift		moveq	#POSE/2-1,d1
.copy		move.w	(a1),(a2)+
		move.w	(a0)+,(a1)+
		dbf	d1,.copy
		rts
.restart	lea	_EnT(pc),a1			; no blend: previous = last = live, the step starts now
		move.l	d0,(a1)
		lea	_EnShown(pc),a1
		move.l	d0,(a1)
		lea	_EnView(pc),a1
		move.w	d2,(a1)
		lea	_EnValid(pc),a1
		st	(a1)
		lea	_EnCur(pc),a1
		lea	G_CAM,a0
		bsr	.same
		lea	G_PLAYER,a0
		bsr	.same
		bra	.done
.same		moveq	#POSE/2-1,d1
.copy2		move.w	(a0),(a2)+
		move.w	(a0)+,(a1)+
		dbf	d1,.copy2
		rts
.done		movem.l	(sp)+,d0-d2/a0-a2
		rts

; At the swap: the warnings call it replaced, then frames until the next step is due.
_EnFrames	movem.l	d0-d7/a0-a6,-(sp)
		jsr	G_WARN
.frame		move.l	G_FIELDS,d0			; d0 = now
		move.l	_EnShown(pc),d2
		addq.l	#1,d2				; not before the field after the last frame
		move.l	d0,d3
		add.l	_EnCost(pc),d3			; nor before it can be drawn
		cmp.l	d3,d2
		bhs	.target
		move.l	d3,d2
.target		move.l	d2,d7				; d7 = target field F
		sub.l	_EnT(pc),d2			; k = F - T
		cmp.l	#EN_TICK,d2
		bhi	.step				; past this step: the next one first
.k		move.l	d2,d6				; d6 = k
		move.l	d0,d5				; d5 = start field
		move.l	d6,d0
		bsr	_EnDraw
		move.l	G_FIELDS,d0			; cost = fields to here, plus the field it shows in
		sub.l	d5,d0
		addq.l	#1,d0
		lea	_EnCost(pc),a0
		move.l	d0,(a0)
		BLITWAIT
		move.l	d7,d1				; swap in the field before F
		subq.l	#1,d1
.wait1		cmp.l	G_FIELDS,d1
		bhi	.wait1
		movem.l	d6-d7,-(sp)
		jsr	G_SWAP
		movem.l	(sp)+,d6-d7
		move.l	G_FIELDS,d1			; then wait for the VBL that shows it
.wait2		cmp.l	G_FIELDS,d1
		beq	.wait2
		move.l	G_FIELDS,d1
		lea	_EnShown(pc),a0
		move.l	d1,(a0)
		move.w	#3,G_BLITMODE			; the instruments, as at $a54-$a68
		movem.l	d1/d6-d7,-(sp)
		jsr	G_INSTR
		movem.l	(sp)+,d1/d6-d7
		move.w	#2,G_BLITMODE
		bra	.frame
.step		move.l	_EnT(pc),d0			; the next step's time, on the fixed cadence
		addq.l	#EN_TICK,d0
		move.l	d7,d1				; more than a step behind: drop the time
		sub.l	d0,d1
		cmp.l	#EN_TICK,d1
		bls	.next
		move.l	d7,d0
		subq.l	#EN_TICK,d0
.next		lea	_EnT(pc),a0
		move.l	d0,(a0)
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; Draw a frame with the camera k/EN_TICK of the way from the previous step's.
; d0 = k
_EnDraw		movem.l	d0-d7/a0-a6,-(sp)
		move.l	d0,d7
		lea	_EnLive(pc),a1			; keep the live poses and camera copy
		lea	G_CAM,a0
		moveq	#POSE/2-1,d1
.save1		move.w	(a0)+,(a1)+
		dbf	d1,.save1
		lea	G_PLAYER,a0
		moveq	#POSE/2-1,d1
.save3		move.w	(a0)+,(a1)+
		dbf	d1,.save3
		lea	G_CAMCOPY,a0
		moveq	#COPY_SIZE/2-1,d1
.save2		move.w	(a0)+,(a1)+
		dbf	d1,.save2
		lea	_EnPrev(pc),a0			; blend into the live poses
		lea	_EnCur(pc),a1
		lea	G_CAM,a2
		bsr	_EnBlend
		lea	G_PLAYER,a2
		bsr	_EnBlend

		; the main loop's camera setup ($70e-$744)
		lea	G_CAM,a0
		lea	G_CAMCOPY,a1
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.w	G_CAM+14,d0
		move.w	G_CAM+16,d1
		move.w	G_CAM+12,d2
		jsr	G_MATRIX
		; the drawing calls of $7ec-$830 and $a04-$a10
		jsr	G_CLEAR
		jsr	G_HORIZON
		clr.l	G_SORTN1
		clr.l	G_SORTN2
		jsr	G_SORT
		tst.w	G_PLAYERY
		bpl	.noown
		jsr	G_OWN
.noown		jsr	G_WORLD
		jsr	G_HUD
		jsr	G_MSG
		lea	_EnLive(pc),a0			; the live poses and camera copy back
		lea	G_CAM,a1
		moveq	#POSE/2-1,d1
.rest1		move.w	(a0)+,(a1)+
		dbf	d1,.rest1
		lea	G_PLAYER,a1
		moveq	#POSE/2-1,d1
.rest3		move.w	(a0)+,(a1)+
		dbf	d1,.rest3
		lea	G_CAMCOPY,a1
		moveq	#COPY_SIZE/2-1,d1
.rest2		move.w	(a0)+,(a1)+
		dbf	d1,.rest2
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; Blend a pose k/EN_TICK of the way from (a0)+ to (a1)+ into (a2)+.
; d7 = k
_EnBlend	moveq	#3-1,d5
.pos		move.l	(a0)+,d0			; prev + (cur - prev) * k / EN_TICK
		move.l	(a1)+,d1
		sub.l	d0,d1
		divsl.l	#EN_TICK,d2:d1			; d1 = q, d2 = r (sign of the dividend)
		muls.l	d7,d1
		muls.w	d7,d2
		divs.w	#EN_TICK,d2
		ext.l	d2
		add.l	d2,d1
		add.l	d1,d0
		move.l	d0,(a2)+
		dbf	d5,.pos
		moveq	#3-1,d5
.ang		move.w	(a0)+,d0			; angles: 4096 a turn in steps of 4, the short way
		move.w	(a1)+,d1
		sub.w	d0,d1
		add.w	#2048,d1
		and.w	#4095,d1
		sub.w	#2048,d1
		muls.w	d7,d1
		divs.w	#EN_TICK,d1
		add.w	d1,d0
		addq.w	#2,d0
		and.w	#4092,d0
		move.w	d0,(a2)+
		dbf	d5,.ang
		rts

		machine	68000
