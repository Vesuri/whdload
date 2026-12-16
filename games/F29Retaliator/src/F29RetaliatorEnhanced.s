;---------------------------------------------------------------------------
; Enhanced framerate (CUSTOM1 on a 68020 or better): the world steps every 1/8 s
; (_EnTick quarter fields: 25 at 50 Hz, 6, 6, 6, 7 fields apart; 30 at 60 Hz), and
; the frames between steps are drawn with the camera, the player's aircraft and
; the objects blended between the last two steps.
;
; The flight main loop (game $6c0-$aa0, one pass a frame) keeps its simulation
; calls and loses its pure drawing: the clear, horizon, own aircraft, world,
; cockpit, HUD and view overlays, the swap, the VBL wait and the instruments. The messages
; ($26dc6) stay, as they decide how a touchdown ends, and frames draw them again
; with the end state kept. At the
; clear's call ($7ec) _EnSnap snapshots the camera (the 18 bytes $9fb6 that $aafe
; writes: x, y, z longs and three angle words), where the original would draw
; it. At the swap ($a44) _EnFrames runs the warnings call it replaced, then draws
; frames: each one goes to the first field F it can make (after the last one
; shown, and its last cost from now), with the poses k = F-T quarter fields of
; EN_TICK of the way from the previous step's to this one's (T the step's time on
; the fixed cadence). A frame for k = EN_TICK is the step's own pose, as the original drew
; it. When F lies past the step (k > EN_TICK) the next step runs first, T moving
; on by EN_TICK; more than a step behind, the time is dropped. Each frame runs the
; game's drawing calls in the original order and puts the live camera back after.
;
; All three releases: _EnA holds the game addresses, the later PAL release's
; as assembled, and _EnSetup copies the early PAL or US release's over it. The
; code reaches them through 68020 memory-indirect modes. docs/internals.md,
; "Enhanced framerate".
;---------------------------------------------------------------------------

EN_Q		equ	4			; step time counts quarter fields
EN_TICK		equ	25			; a step at 50 Hz: 6.25 fields, the flight model's 1/8 s
EN_TICK60	equ	30			; at 60 Hz: 7.5 fields (_EnTick holds the one measured)
EN_GAP		equ	3*EN_TICK60		; a longer gap between steps restarts the blend

; object records
O_POS		equ	14			; x, y, z longs
O_ANG		equ	38			; three angle words
O_MAT		equ	58			; 9 words from O_ANG
O_LIMIT		equ	$10000000		; a step moving an object farther is not blended

; the object tables, in ExpMem past EXPMEM_STACK
OBJ_N		equ	128			; objects recorded a step
OE_ADDR		equ	0
OE_TYPE		equ	4
OE_POSE		equ	6			; position and angles as in a pose
OE_SIZE		equ	6+POSE
RE_SIZE		equ	4+12+6+18		; restore: address, position, angles, matrix
TX_SIZE		equ	4*5*4			; text: set and clear masks, 4 planes by 5 rows
REST_N		equ	(EXPMEM_SIZE-EXPMEM_STACK-2*OBJ_N*OE_SIZE-TX_SIZE)/RE_SIZE
TX_OFF		equ	2*OBJ_N*OE_SIZE+REST_N*RE_SIZE	; the text masks in the tables

POSE		equ	18			; a pose: x, y, z longs, three angle words
CAM_SIZE	equ	2*POSE			; the camera's pose, then the player's
COPY_SIZE	equ	30			; $143a-$1457: camera copy and matrix

; the game addresses, one long each (game code offsets in the comments)
		rsreset
EA_FIELDS	rs.l	1			; long, the VBL handler's field counter
EA_CAM		rs.l	1			; camera: x, y, z, three angle words
EA_PLAYER	rs.l	1			; the player's aircraft, the same
EA_CAMCOPY	rs.l	1			; the renderer's camera copy, its matrix at +12
EA_MATRIX	rs.l	1			; matrix from d0 = camera +14, d1 = +16, d2 = +12
EA_CLEAR	rs.l	1
EA_HORIZON	rs.l	1
EA_SORTN1	rs.l	1			; the sort's counters, cleared before it
EA_SORTN2	rs.l	1
EA_SORT		rs.l	1			; objects sorted against the camera (the step reads it too)
EA_OWN		rs.l	1			; the player's aircraft, outside views
EA_WORLD	rs.l	1
EA_HUD		rs.l	1			; cockpit and HUD
EA_MSG		rs.l	1			; messages
EA_OVERLAY	rs.l	1			; pilot's head and outside-view overlays
EA_SWAP		rs.l	1
EA_COPPER	rs.l	1			; the copper list after a swap, 0 where the swap builds it
EA_WARN		rs.l	1			; warnings, 0 where there are none
EA_INSTR	rs.l	1			; instruments
EA_BLITMODE	rs.l	1			; word, 3 for the instruments, else 2
EA_VIEW		rs.l	1			; word, 0 the cockpit, 1-9 outside views
EA_OBJXFORM	rs.l	1			; an object into camera space, then jmp (a5)
EA_DRAWLIST	rs.l	1			; the draw-list insert the debris passes in a5
EA_OBJMATRIX	rs.l	1			; an object's matrix (+58) from its angles (+38)
EA_DEBRIS	rs.l	1			; debris ring: base, end, start, limit longs
EA_OTYPE	rs.l	1			; offset of an object record's type word
EA_DEBRISLEN	rs.l	1			; length of a debris record
EA_LOOK		rs.l	1			; word, the cockpit's look: front, rear, left, right
EA_TRACK	rs.l	1			; long, the object view 8 follows
EA_SWEEP	rs.l	1			; word, the radar sweep's angle
EA_BEEP		rs.l	1			; word, frames between warning beeps (none early)
EA_STATE	rs.l	1			; word, the flight's end state (the main loop leaves on it)
EA_CLRWIN	rs.l	1			; long, the 3D window in the back buffer (the clear's)
EA_CLRH		rs.l	1			; word, its height in lines
EA_CLRMOD	rs.l	1			; word, its modulo in bytes, then its width in words
EA_TXPOS	rs.l	1			; words: text x, y, colour (one bit a plane)
EA_FONT		rs.l	1			; the text glyphs, 5 rows of a word each
EA_FINEP	rs.l	1			; word, the flight model's pitch in 1/64 degree
EA_LADSIN	rs.l	1			; sine and cosine pairs used by the pitch ladder
EA_LADLINE	rs.l	1			; clipped line, d1/d2 endpoints as packed x:y
EA_LADNUM	rs.l	1			; the ladder's BCD numbers for a full turn
EA_LADMASK	rs.l	1			; skip odd-numbered rungs in the early release
EA_BACKBUF	rs.l	1			; long, the screen being drawn
EA_SIZE		rs.b	0

; Later PAL release, game at GAMEADDR_PAL. The table _EnSetup copies the others over.
G		equ	GAMEADDR_PAL
_EnA		dc.l	G+$fb90,G+$9fb6,G+$9fca,G+$143a,G+$f30,G+$87ca,G+$1cef2
		dc.l	G+$2cfc,G+$2cf8,G+$1d8f2,G+$af1a,G+$2d8e,G+$e836,G+$26dc6,G+$b232
		dc.l	G+$b0e,0,G+$183c8,G+$cb4c,G+$fdae,G+$a0b2,G+$fc8,G+$2d00
		dc.l	G+$1178,G+$1d0b8,92,104,G+$a0b8,G+$186a6,G+$da18,G+$d1fc,G+$a1e4
		dc.l	G+$9fa0,G+$9fa4,G+$8f9c,G+$118f2,G+$11ef6,G+$ba52
		dc.l	G+$689a,G+$8fbe,G+$f1b4,0,G+$95c8
; Early PAL release ("Demo 2"), game at GAMEADDR_PAL
_EnA_Demo	dc.l	G+$fbb0,G+$a36e,G+$a382,G+$13a4,G+$e9a,G+$8b88,G+$1c5da
		dc.l	G+$2c6a,G+$2c66,G+$1cff6,G+$b1de,G+$2cfc,G+$e800,G+$26194,G+$b4d0
		dc.l	G+$a3c,G+$f470,0,G+$cd60,G+$fdd4,G+$a464,G+$f32,G+$2c6e
		dc.l	G+$10e2,G+$1c7a0,92,104,G+$a46c,G+$18012,G+$da28,0,G+$a50c
		dc.l	G+$a358,G+$a35c,G+$935a,G+$11842,G+$11e46,G+$bc66
		dc.l	G+$7b68,G+$937c,G+$f170,1,G+$9980
; US release, game at GAMEADDR_US: smaller object records
U		equ	GAMEADDR_US
_EnA_US		dc.l	U+$fd20,U+$9d3c,U+$9d50,U+$1458,U+$f46,U+$8848,U+$1d20c
		dc.l	U+$2d58,U+$2d54,U+$1dc5e,U+$ac9c,U+$2dea,U+$e5ea,U+$271bc,U+$af92
		dc.l	U+$b50,0,U+$18672,U+$c8be,U+$ff3e,U+$9e38,U+$fde,U+$2d5c
		dc.l	U+$118e,U+$1d3d4,78,90,U+$9e3e,U+$18950,U+$d77a,U+$cf74,U+$9f6c
		dc.l	U+$9d26,U+$9d2a,U+$901a,U+$11c0e,U+$12214,U+$b7c4
		dc.l	U+$6918,U+$903c,U+$ef7e,0,U+$966e
	IFNE	_EnA_Demo-_EnA-EA_SIZE
		FAIL	the address table's length
	ENDC
	IFNE	_EnA_US-_EnA_Demo-EA_SIZE
		FAIL	the early PAL address table's length
	ENDC

; The flight main loop's drawing calls, per release (later PAL offsets in the comments)
_PL_Game_PAL_Enh
		PL_START
		PL_PS	$7ec,_EnSnap			; jsr clear: snapshot the camera instead
		PL_S	$7f2,6				; horizon
		PL_S	$818,6				; own aircraft
		PL_S	$824,6				; world
		PL_S	$a04,6				; cockpit and HUD
		PL_S	$a3e,6				; rear-view head and outside-view overlays
		PL_PS	$a44,_EnFrames			; swap, warnings, VBL wait, instruments
		PL_SA	$a4a,$a62
		PL_PS	$fc8,_EnObj			; objects: recorded in the step, blended in frames
		PL_PSS	$d73c,_EnSweep,2		; radar sweep: by time, not by frame
		PL_PS	$d178,_EnBeep			; warning beep: counted in steps
		PL_PS	$ef00,_EnLadder			; pitch ladder, inside its native clip setup
		PL_SA	$ef06,$f108
		PL_END

; On a 68040 or 68060 the CPU clears and plots text faster than waited blits.
_PL_Game_PAL_Fast
		PL_START
		PL_PS	$87ca,_EnClear			; the clear by the CPU
		PL_S	$87d0,$8850-$87d0
		PL_P	$11940,_EnChar			; the text plot by the CPU
		PL_P	$fe4c,_EnWaitBlit		; every blit waits here: the text goes first
		PL_END

_PL_Game_Demo_Enh
		PL_START
		PL_PS	$782,_EnSnap			; $7ec
		PL_S	$788,6				; $7f2
		PL_S	$7b8,6				; $818
		PL_S	$7c4,6				; $824
		PL_S	$94a,6				; $a04
		PL_S	$984,6				; $a3e
		PL_PS	$98a,_EnFrames			; swap, copper list, VBL wait, instruments
		PL_SA	$990,$9a8
		PL_PS	$f32,_EnObj			; $fc8
		PL_PSS	$d782,_EnSweep,2		; $d73c
		PL_PS	$eeb2,_EnLadder			; $ef00
		PL_SA	$eeb8,$f0b8
		PL_END

_PL_Game_Demo_Fast
		PL_START
		PL_PS	$8b88,_EnClear			; $87ca
		PL_S	$8b8e,$8c0e-$8b8e
		PL_P	$11890,_EnChar			; $11940
		PL_P	$fe70,_EnWaitBlit		; $fe4c
		PL_END

_PL_Game_US_Enh
		PL_START
		PL_PS	$824,_EnSnap			; $7ec
		PL_S	$82a,6				; $7f2
		PL_S	$850,6				; $818
		PL_S	$85c,6				; $824
		PL_S	$a3c,6				; $a04
		PL_S	$a70,6				; $a3e
		PL_PS	$a76,_EnFrames			; $a44
		PL_SA	$a7c,$a94
		PL_PS	$fde,_EnObj			; $fc8
		PL_PSS	$d4b4,_EnSweep,2		; $d73c
		PL_PS	$cef0,_EnBeep			; $d178
		PL_PS	$ecc8,_EnLadder			; $ef00
		PL_SA	$ecce,$eed0
		PL_END

_PL_Game_US_Fast
		PL_START
		PL_PS	$8848,_EnClear			; $87ca
		PL_S	$884e,$88ce-$884e
		PL_P	$11c64,_EnChar			; $11940
		PL_P	$ffdc,_EnWaitBlit		; $fe4c
		PL_END

; The step in quarter fields, from the lines past 255 in a field: a PAL field
; has 57, an NTSC one 7. 68000.
_EnMeasure	movem.l	d0-d1/a0,-(sp)
		lea	_custom+vposr+1,a0		; V8 in bit 0, V7-V0 in the next byte
		moveq	#0,d1
.low		btst	#0,(a0)				; to the lines past 255
		beq	.low
.high		move.b	1(a0),d0
		cmp.b	d1,d0
		bls	.next
		move.b	d0,d1
.next		btst	#0,(a0)
		bne	.high
		cmp.b	#32,d1
		bhs	.pal
		lea	_EnTick(pc),a0
		move.l	#EN_TICK60,(a0)
.pal		movem.l	(sp)+,d0-d1/a0
		rts

; With the enhanced framerate on: this release's addresses into _EnA and its
; patches, and on a 68040 or 68060 the CPU drawing. a0 = the address table,
; a1 = the patch list, a3 = the 68040 list, a4 = the game. 68000 code.
_EnSetup	move.b	_Enhanced(pc),d0
		beq	.off
		lea	_EnA(pc),a2
		moveq	#EA_SIZE/4-1,d0
.copy		move.l	(a0)+,(a2)+
		dbf	d0,.copy
		move.l	a1,a0
		move.l	a4,a1
		move.l	_resload(pc),a2
		jsr	resload_Patch(a2)
		move.l	_AttnFlags(pc),d0
		btst	#3,d0				; AFB_68040 (a 68060 sets it too)
		beq	.off
		move.l	a3,a0
		move.l	a4,a1
		move.l	_resload(pc),a2
		jsr	resload_Patch(a2)
.off		rts

_EnTick		dc.l	EN_TICK				; a step, in quarter fields of the display
_Enhanced	dc.b	0
_EnValid	dc.b	0				; a step has been snapshot
_EnView		dc.l	-1				; the view and look at the last step
_EnTrack	dc.l	0				; the object view 8 followed then
_EnT		dc.l	0				; time of the last step, in quarter fields
_EnShown	dc.l	0				; field of the last frame shown
_EnCost		dc.l	2				; fields from a frame's start to its swap
_EnPrev		ds.b	CAM_SIZE			; camera at the previous step
		ds.w	1				; followed by its fine HUD pitch
_EnCur		ds.b	CAM_SIZE			; camera at the last step
		ds.w	1
_EnLive		ds.b	CAM_SIZE+COPY_SIZE		; live camera and copy while a frame draws
_EnMode		dc.b	0				; 1 the step records objects, 2 a frame blends them
		even
_EnBuf		dc.l	0				; the object tables (ExpMem), 0 without
_EnCurN		dc.w	0				; objects recorded in the last step
_EnPrevN	dc.w	0				; in the step before
_EnCurTab	dc.l	0
_EnPrevTab	dc.l	0
_EnRestN	dc.w	0				; objects blended in this frame
_EnFind		dc.w	0				; where the last search hit
_EnK		dc.l	0				; this frame's k
_EnSwT		dc.l	0				; the sweep's last time, quarter fields
_EnSwR		dc.l	0				; and its remainder
_EnBeepT	dc.l	0				; the step the beep counter last counted
_EnTxPrev	dc.w	0				; the text plot's last glyph row (the blitter's carry)
_EnTxAddr	dc.l	0				; the screen word the text masks are for, 0 none
_EnTxOn		dc.b	0				; gather text: only while a frame draws
		even

		machine	68020

; At the step's drawing point: snapshot the camera.
_EnSnap		movem.l	d0-d3/a0-a2,-(sp)
		lea	_EnCur(pc),a1
		lea	_EnPrev(pc),a2
		move.l	([_EnA+EA_FIELDS,pc]),d0
		move.w	([_EnA+EA_VIEW,pc]),d2		; a camera cut: view, look or followed object
		moveq	#0,d3
		cmp.w	#8,d2
		bne	.notrack
		move.l	([_EnA+EA_TRACK,pc]),d3
.notrack	swap	d2
		move.w	([_EnA+EA_LOOK,pc]),d2
		tst.b	_EnValid(pc)
		beq	.restart
		cmp.l	_EnView(pc),d2
		bne	.restart
		cmp.l	_EnTrack(pc),d3
		bne	.restart
		move.l	d0,d1
		lsl.l	#2,d1				; EN_Q
		sub.l	_EnT(pc),d1			; signed: a step runs up to a frame early
		cmp.l	#EN_GAP,d1
		bgt	.restart
		move.l	_EnA+EA_CAM(pc),a0			; previous = last, last = live
		bsr	.shift
		move.l	_EnA+EA_PLAYER(pc),a0
		bsr	.shift
		move.w	(a1),(a2)			; previous HUD pitch = last
		bra	.done
.shift		moveq	#POSE/2-1,d1
.copy		move.w	(a1),(a2)+
		move.w	(a0)+,(a1)+
		dbf	d1,.copy
		rts
.restart	lea	_EnT(pc),a1			; no blend: previous = last = live, the step starts now
		move.l	d0,d1
		lsl.l	#2,d1				; EN_Q
		move.l	d1,(a1)
		lea	_EnShown(pc),a1
		move.l	d0,(a1)
		lea	_EnView(pc),a1
		move.l	d2,(a1)+
		move.l	d3,(a1)
		lea	_EnValid(pc),a1
		sf	(a1)				; .done: no objects to blend from
		lea	_EnCur(pc),a1
		move.l	_EnA+EA_CAM(pc),a0
		bsr	.same
		move.l	_EnA+EA_PLAYER(pc),a0
		bsr	.same
		lea	_EnPrev(pc),a1
		bsr	_EnFine
		bra	.done
.same		moveq	#POSE/2-1,d1
.copy2		move.w	(a0),(a2)+
		move.w	(a0)+,(a1)+
		dbf	d1,.copy2
		rts
.done		lea	_EnCur(pc),a1
		bsr	_EnFine
		lea	_EnCurTab(pc),a0		; the objects: previous = last, record anew
		move.l	(a0),d0
		move.l	4(a0),(a0)
		move.l	d0,4(a0)
		lea	_EnCurN(pc),a0
		move.w	(a0),2(a0)
		clr.w	(a0)
		tst.b	_EnValid(pc)			; a restart cleared it: nothing to blend from
		bne	.mode
		clr.w	2(a0)
		lea	_EnValid(pc),a0
		st	(a0)
.mode		lea	_EnMode(pc),a0
		move.b	#1,(a0)
		movem.l	(sp)+,d0-d3/a0-a2
		rts

; The flight model keeps pitch in 1/64 degree (EA_FINEP, 90-270 degrees for level
; flight) and $b7fa-$b822 give the drawing whole degrees: a slow pull moved the nose
; a degree on some steps and none on others. Where the whole degrees match the
; recorded pose, the poses take the fine pitch, in the drawing's steps of 4 (0.35
; degree); the camera too where it had the player's pitch (the cockpit).
; a1 = a camera and player pose pair followed by HUD pitch, 32768 a turn.
_EnFine		move.w	14(a1),d0
		lsl.w	#3,d0
		move.w	d0,CAM_SIZE(a1)			; default to the recorded camera angle
		moveq	#90,d2				; whole degrees, as $b7fa-$b822
		move.w	([_EnA+EA_FINEP,pc]),d1
		asr.w	#6,d1
		bsr	.deg
		ext.l	d1				; x 4096 / 360
		moveq	#12,d0
		asl.l	d0,d1
		divs.w	#360,d1
		and.w	#$ffc,d1
		cmp.w	POSE+14(a1),d1
		bne	.no
		move.w	#90*64,d2			; then the 1/64 degrees
		move.w	([_EnA+EA_FINEP,pc]),d1
		bsr	.deg
		move.w	d1,d2				; keep the model's angle for the HUD
		ext.l	d1				; x 4096 / (360 x 64)
		asl.l	#3,d1
		divs.w	#45,d1
		and.w	#$ffc,d1
		move.w	POSE+14(a1),d0
		move.w	d1,POSE+14(a1)
		cmp.w	14(a1),d0
		bne	.no
		move.w	d1,14(a1)
		ext.l	d2				; x 32768 / (360 x 64)
		asl.l	#6,d2
		divs.w	#45,d2
		move.w	d2,CAM_SIZE(a1)
.no		rts
.deg		move.w	d2,d0				; d1 to -90..90 degrees as $bf7a, d2 = 90
		neg.w	d0
		cmp.w	d0,d1
		bge	.deg1
		add.w	d2,d1
		add.w	d2,d1
		add.w	d2,d1
		add.w	d2,d1
.deg1		cmp.w	d2,d1
		ble	.deg3
		move.w	d2,d0
		add.w	d2,d0
		add.w	d2,d0
		cmp.w	d0,d1
		blt	.deg2
		sub.w	d2,d1
		sub.w	d0,d1
		rts
.deg2		neg.w	d1
		add.w	d2,d1
		add.w	d2,d1
.deg3		rts

; At the swap: the warnings call it replaced, then frames until the next step is due.
_EnFrames	movem.l	d0-d7/a0-a6,-(sp)
		lea	_EnMode(pc),a0
		clr.b	(a0)
		move.l	_EnA+EA_WARN(pc),d0		; early PAL: none
		beq	.frame
		move.l	d0,a0
		jsr	(a0)
.frame		move.l	([_EnA+EA_FIELDS,pc]),d0			; d0 = now
		move.l	_EnShown(pc),d2
		addq.l	#1,d2				; not before the field after the last frame
		move.l	d0,d3
		add.l	_EnCost(pc),d3			; nor before it can be drawn
		cmp.l	d3,d2
		bhs	.target
		move.l	d3,d2
.target		move.l	d2,d7				; d7 = target field F
		lsl.l	#2,d2				; k = F - T, in quarter fields (EN_Q)
		sub.l	_EnT(pc),d2
		cmp.l	_EnTick(pc),d2
		bhi	.step				; past this step: the next one first
.k		move.l	d2,d6				; d6 = k
		move.l	d0,d5				; d5 = start field
		move.l	d6,d0
		bsr	_EnDraw
		move.l	([_EnA+EA_FIELDS,pc]),d0			; cost = fields to here, plus the field it shows in
		sub.l	d5,d0
		addq.l	#1,d0
		lea	_EnCost(pc),a0
		move.l	d0,(a0)
		BLITWAIT
		move.l	d7,d1				; swap in the field before F
		subq.l	#1,d1
.wait1		cmp.l	([_EnA+EA_FIELDS,pc]),d1
		bhi	.wait1
		movem.l	d6-d7,-(sp)
		jsr	([_EnA+EA_SWAP,pc])
		move.l	_EnA+EA_COPPER(pc),d0		; early PAL: the copper list apart
		beq	.swapped
		move.l	d0,a0
		jsr	(a0)
.swapped
		movem.l	(sp)+,d6-d7
		move.l	([_EnA+EA_FIELDS,pc]),d1			; then wait for the VBL that shows it
.wait2		cmp.l	([_EnA+EA_FIELDS,pc]),d1
		beq	.wait2
		move.l	([_EnA+EA_FIELDS,pc]),d1
		lea	_EnShown(pc),a0
		move.l	d1,(a0)
		move.l	_EnA+EA_BLITMODE(pc),a0		; the instruments, as at $a54-$a68
		move.w	#3,(a0)
		movem.l	d1/d6-d7,-(sp)
		jsr	([_EnA+EA_INSTR,pc])
		movem.l	(sp)+,d1/d6-d7
		move.l	_EnA+EA_BLITMODE(pc),a0
		move.w	#2,(a0)
		bra	.frame
.step		move.l	_EnT(pc),d0			; the next step's time, on the fixed cadence
		add.l	_EnTick(pc),d0
		move.l	d7,d1				; more than a step behind: drop the time
		lsl.l	#2,d1				; EN_Q
		sub.l	d0,d1
		cmp.l	_EnTick(pc),d1
		bls	.next
		move.l	d7,d0
		lsl.l	#2,d0
		sub.l	_EnTick(pc),d0
.next		lea	_EnT(pc),a0
		move.l	d0,(a0)
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; Draw a frame with the camera k/EN_TICK of the way from the previous step's.
; d0 = k
_EnDraw		movem.l	d0-d7/a0-a6,-(sp)
		move.l	d0,d7
		lea	_EnK(pc),a0
		move.l	d0,(a0)
		lea	_EnLive(pc),a1			; keep the live poses and camera copy
		move.l	_EnA+EA_CAM(pc),a0
		moveq	#POSE/2-1,d1
.save1		move.w	(a0)+,(a1)+
		dbf	d1,.save1
		move.l	_EnA+EA_PLAYER(pc),a0
		moveq	#POSE/2-1,d1
.save3		move.w	(a0)+,(a1)+
		dbf	d1,.save3
		move.l	_EnA+EA_CAMCOPY(pc),a0
		moveq	#COPY_SIZE/2-1,d1
.save2		move.w	(a0)+,(a1)+
		dbf	d1,.save2
		lea	_EnPrev(pc),a0			; blend into the live poses
		lea	_EnCur(pc),a1
		move.l	_EnA+EA_CAM(pc),a2
		bsr	_EnBlend
		move.l	_EnA+EA_PLAYER(pc),a2
		bsr	_EnBlend

		; the main loop's camera setup ($70e-$744)
		move.l	_EnA+EA_CAM(pc),a0
		move.l	_EnA+EA_CAMCOPY(pc),a1
		move.l	(a0),(a1)
		move.l	4(a0),4(a1)
		move.l	8(a0),8(a1)
		move.w	14(a0),d0
		move.w	16(a0),d1
		move.w	12(a0),d2
		jsr	([_EnA+EA_MATRIX,pc])
		; the drawing calls of $7ec-$830 and $a04-$a3e
		lea	_EnTxOn(pc),a0			; text gathers from here to the frame's end
		st	(a0)
		jsr	([_EnA+EA_CLEAR,pc])
		jsr	([_EnA+EA_HORIZON,pc])
		move.l	_EnA+EA_SORTN1(pc),a0
		clr.l	(a0)
		move.l	_EnA+EA_SORTN2(pc),a0
		clr.l	(a0)
		lea	_EnMode(pc),a0			; objects from here on are blended
		move.b	#2,(a0)
		jsr	([_EnA+EA_SORT,pc])
		move.l	_EnA+EA_PLAYER(pc),a0
		tst.w	4(a0)				; y
		bpl	.noown
		jsr	([_EnA+EA_OWN,pc])
.noown		move.l	([_EnA+EA_DEBRIS,pc],8),a1	; the debris, as $1d1de draws it
.debris		move.l	_EnA+EA_DEBRIS(pc),a0
		cmp.l	4(a0),a1
		beq	.nodebris
		move.l	_EnA+EA_DRAWLIST(pc),a5
		jsr	([_EnA+EA_OBJXFORM,pc])
		add.l	_EnA+EA_DEBRISLEN(pc),a1
		move.l	_EnA+EA_DEBRIS(pc),a0
		cmp.l	12(a0),a1
		blo	.debris
		move.l	(a0),a1
		bra	.debris
.nodebris	jsr	([_EnA+EA_WORLD,pc])
		jsr	([_EnA+EA_HUD,pc])
		move.l	_EnA+EA_STATE(pc),a0		; messages: drawn here, decided in the step
		move.w	(a0),-(sp)			; (landed, crashed on the ground, Q)
		jsr	([_EnA+EA_MSG,pc])
		move.l	_EnA+EA_STATE(pc),a0
		move.w	(sp)+,(a0)
		jsr	([_EnA+EA_OVERLAY,pc])		; rear-view head over the cockpit, as at $a3e
		lea	_EnMode(pc),a0
		clr.b	(a0)
		lea	_EnTxOn(pc),a0
		sf	(a0)
		bsr	_EnTxFlush
		bsr	_EnRestore
		lea	_EnLive(pc),a0			; the live poses and camera copy back
		move.l	_EnA+EA_CAM(pc),a1
		moveq	#POSE/2-1,d1
.rest1		move.w	(a0)+,(a1)+
		dbf	d1,.rest1
		move.l	_EnA+EA_PLAYER(pc),a1
		moveq	#POSE/2-1,d1
.rest3		move.w	(a0)+,(a1)+
		dbf	d1,.rest3
		move.l	_EnA+EA_CAMCOPY(pc),a1
		moveq	#COPY_SIZE/2-1,d1
.rest2		move.w	(a0)+,(a1)+
		dbf	d1,.rest2
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; Pitch ladder. Work in 36 equal intervals around a turn, each 57 pixels apart.
; Draw the nearest rung and its neighbours. Any farther rung is at least 85.5
; pixels from the centre, beyond the corners of the HUD window.
_EnLadder	movem.l	d0-d7/a0-a4,-(sp)
		move.w	_EnPrev+CAM_SIZE(pc),d0
		move.w	_EnCur+CAM_SIZE(pc),d1
		sub.w	d0,d1				; interpolate pitch the short way
		add.w	#$4000,d1
		and.w	#$7fff,d1
		sub.w	#$4000,d1
		muls.w	_EnK+2(pc),d1
		divs.w	_EnTick+2(pc),d1
		add.w	d1,d0
		and.w	#$7fff,d0
		mulu.w	#36,d0
		add.l	#$4000,d0			; round to the nearest rung
		add.l	d0,d0
		swap	d0
		move.w	d0,d7				; rung index, 0..36
		clr.w	d0
		swap	d0
		sub.l	#$8000,d0			; signed fraction of a rung, 16 bits
		muls.w	#57,d0
		asr.l	#8,d0
		move.w	d0,d5				; signed distance in pixels, 8 fractional bits

		move.l	_EnA+EA_LADSIN(pc),a0
		move.w	([_EnA+EA_CAM,pc],12),d0		; the same bank angle as the horizon
		movem.w	(a0,d0.w),d3-d4			; sin and cos, 15 fractional bits
		moveq	#28,d0				; half-width in the direction (cos, -sin)
		muls.w	d4,d0
		lsl.l	#8,d0
		move.l	d0,a3
		moveq	#-28,d0
		muls.w	d3,d0
		lsl.l	#8,d0
		move.l	d0,a4
		add.w	#57*256,d5			; rung before the nearest one
		subq.w	#1,d7
		bpl.s	.first
		moveq	#35,d7
.first		moveq	#2,d6
.rung		move.w	d5,d0
		muls.w	d3,d0
		move.l	d0,a1
		move.w	d5,d1
		muls.w	d4,d1
		move.l	d1,a2
		sub.l	a3,d0
		sub.l	a4,d1
		bsr.s	.pack
		move.l	d1,d2				; label end
		move.l	a1,d0
		move.l	a2,d1
		add.l	a3,d0
		add.l	a4,d1
		bsr.s	.pack
		moveq	#15,d0
		jsr	([_EnA+EA_LADLINE,pc])
		bsr.s	.label
		sub.w	#57*256,d5
		addq.w	#1,d7
		cmp.w	#36,d7
		blo.s	.next
		moveq	#0,d7
.next		dbf	d6,.rung
		movem.l	(sp)+,d0-d7/a0-a4
		rts

; Round the projected endpoint to pixels and pack it as x:y for the clipper.
.pack		add.l	#(160<<23)+(1<<22),d0
		add.l	#(50<<23)+(1<<22),d1
		swap	d0
		swap	d1
		lsr.w	#7,d0
		asr.w	#7,d1
		swap	d0
		move.w	d1,d0
		move.l	d0,d1
		rts

; Plot the two 3x5 digits as a mask across two screen words. The game's number
; routine forces x to a multiple of 4 so its single-word glyphs cannot cross a
; word boundary. A pitch label's x can land on any pixel.
.label		move.w	_EnA+EA_LADMASK+2(pc),d0
		and.w	d7,d0
		bne	.off
		move.w	d2,d1
		cmp.w	#10,d1
		bls	.off
		cmp.w	#92,d1
		bhi	.off
		swap	d2
		cmp.w	#96,d2
		bls	.off
		cmp.w	#220,d2
		bhi	.off
		addq.w	#4,d1
		mulu.w	#40,d1
		move.l	([_EnA+EA_BACKBUF,pc]),a2
		add.l	d1,a2
		move.w	d2,d0
		lsr.w	#4,d0
		add.w	d0,d0
		adda.w	d0,a2
		move.l	_EnA+EA_LADNUM(pc),a0
		moveq	#0,d0
		move.b	(a0,d7.w),d0
		move.w	d0,d1
		lsr.w	#4,d0
		and.w	#15,d1
		mulu.w	#10,d0
		mulu.w	#10,d1
		move.l	_EnA+EA_FONT(pc),a0
		lea	10*'0'(a0),a0
		lea	(a0,d1.w),a1
		adda.w	d0,a0
		and.w	#15,d2
		moveq	#4,d0
		bsr	_EnTxFlush
		BLITWAIT
.row		moveq	#0,d1
		move.w	(a1)+,d1
		lsr.w	#4,d1
		or.w	(a0)+,d1
		swap	d1
		lsr.l	d2,d1
		or.l	d1,(a2)
		or.l	d1,8000(a2)
		or.l	d1,16000(a2)
		or.l	d1,24000(a2)
		lea	40(a2),a2
		dbf	d0,.row
.off		rts

;---------------------------------------------------------------------------
; Objects. Every object the drawing sees goes through the transform ($fc8), from the
; sort's tree query, the debris and the outside views' own aircraft. In the step
; (mode 1) it records the object; in a frame (mode 2) an object recorded in both
; of the last two steps gets its blended position and angles (and the matrix
; rebuilt when it turned), put back by _EnRestore after the frame.
; a1 = object record. Replaces "lea $143a(pc),a2; movem.l 14(a1),d0-d2".
_EnObj		move.b	_EnMode(pc),d0
		beq	.orig
		move.l	_EnBuf(pc),d1
		beq	.orig
		movem.l	d2-d7/a0/a2-a6,-(sp)
		cmp.b	#1,d0
		bne	.blend
		move.w	_EnCurN(pc),d0			; record it
		cmp.w	#OBJ_N,d0
		bhs	.out
		lea	_EnCurN(pc),a0
		addq.w	#1,(a0)
		mulu.w	#OE_SIZE,d0
		move.l	_EnCurTab(pc),a0
		add.l	d0,a0
		move.l	a1,(a0)+
		move.l	_EnA+EA_OTYPE(pc),d0
		move.w	(a1,d0.l),(a0)+
		movem.l	O_POS(a1),d0-d2
		movem.l	d0-d2,(a0)
		move.l	O_ANG(a1),12(a0)
		move.w	O_ANG+4(a1),16(a0)
		bra	.out
.blend		move.l	_EnCurTab(pc),a3
		move.w	_EnCurN(pc),d3
		bsr	_EnSearch
		beq	.out
		move.l	a0,a4				; a4 = last step's entry
		move.l	_EnPrevTab(pc),a3
		move.w	_EnPrevN(pc),d3
		bsr	_EnSearch
		beq	.out				; a0 = the previous step's
		move.w	OE_TYPE(a0),d0
		cmp.w	OE_TYPE(a4),d0
		bne	.out
		lea	OE_POSE(a0),a0
		lea	OE_POSE(a4),a4
		moveq	#POSE/4-1,d1			; unmoved: nothing to do
		move.l	a0,a2
		move.l	a4,a3
.same		cmpm.l	(a2)+,(a3)+
		dbne	d1,.same
		bne	.moved
		cmpm.w	(a2)+,(a3)+
		beq	.out
.moved		moveq	#3-1,d1				; too far: a new object in an old record
.far		move.l	(a4,d1.w*4),d0
		sub.l	(a0,d1.w*4),d0
		bpl	.abs
		neg.l	d0
.abs		cmp.l	#O_LIMIT,d0
		bhs	.out
		dbf	d1,.far
		move.w	_EnRestN(pc),d0			; keep the record's own
		cmp.w	#REST_N,d0
		bhs	.out
		lea	_EnRestN(pc),a2
		addq.w	#1,(a2)
		mulu.w	#RE_SIZE,d0
		move.l	_EnBuf(pc),a2
		add.l	#2*OBJ_N*OE_SIZE,a2
		add.l	d0,a2
		move.l	a1,(a2)+
		movem.l	O_POS(a1),d0-d2
		movem.l	d0-d2,(a2)
		move.l	O_ANG(a1),12(a2)
		move.w	O_ANG+4(a1),16(a2)
		lea	O_MAT(a1),a3
		lea	18(a2),a2
		moveq	#9-1,d0
.savem		move.w	(a3)+,(a2)+
		dbf	d0,.savem
		lea	_EnK(pc),a2			; blend into the record
		move.l	(a2),d7
		move.l	a4,a2				; pose layout: x, y, z, angles
		move.l	a0,a3
		move.l	a1,-(sp)
		lea	-POSE(sp),sp
		move.l	a3,a0
		move.l	a2,a1
		move.l	sp,a2
		bsr	_EnBlend
		move.l	POSE(sp),a1
		movem.l	(sp),d0-d2
		movem.l	d0-d2,O_POS(a1)
		move.l	12(sp),d0
		move.w	16(sp),d1
		lea	POSE+4(sp),sp
		move.l	O_ANG(a1),d2
		move.w	O_ANG+4(a1),d3
		move.l	d0,O_ANG(a1)
		move.w	d1,O_ANG+4(a1)
		cmp.l	d0,d2				; turned: rebuild its matrix
		bne	.matrix
		cmp.w	d1,d3
		beq	.out
.matrix		move.l	a1,-(sp)
		jsr	([_EnA+EA_OBJMATRIX,pc])
		move.l	(sp)+,a1
.out		movem.l	(sp)+,d2-d7/a0/a2-a6
.orig		move.l	_EnA+EA_CAMCOPY(pc),a2			; the replaced code
		movem.l	O_POS(a1),d0-d2
		addq.l	#4,(sp)
		rts

;---------------------------------------------------------------------------
; The instruments run once a frame. The radar sweep turned $40 a frame (32 frames
; a turn): it turns $40 a step instead, by the time since the last frame. And the
; warning beep's counter ($d1fc, 21 frames between beeps) counts steps.

; Replaces "subi.w #$40,sweep" (the andi.w #$7fc after it stays).
_EnSweep	movem.l	d0-d1/a0,-(sp)
		move.l	([_EnA+EA_FIELDS,pc]),d0
		lsl.l	#2,d0				; EN_Q
		move.l	d0,d1
		lea	_EnSwT(pc),a0
		sub.l	(a0),d1				; quarter fields since the last frame
		move.l	d0,(a0)
		cmp.l	#EN_GAP,d1			; a pause or the first frame: no turn
		bls	.turn
		moveq	#0,d1
.turn		lsl.l	#4,d1				; $40 a step, in units of 4
		add.l	_EnSwR(pc),d1
		divu.w	_EnTick+2(pc),d1		; low word the units, high the remainder
		move.l	d1,d0
		clr.w	d0
		swap	d0
		lea	_EnSwR(pc),a0
		move.l	d0,(a0)
		lsl.w	#2,d1
		move.l	_EnA+EA_SWEEP(pc),a0
		sub.w	d1,(a0)
		movem.l	(sp)+,d0-d1/a0
		rts

; Replaces "subq.w #1,beep"; the bpl after it skips the beep while N is clear.
_EnBeep		movem.l	d0/a0,-(sp)
		move.l	_EnT(pc),d0
		cmp.l	_EnBeepT(pc),d0
		beq	.same
		lea	_EnBeepT(pc),a0
		move.l	d0,(a0)
		move.l	_EnA+EA_BEEP(pc),a0
		subq.w	#1,(a0)
		movem.l	(sp)+,d0/a0			; movem and rts keep the flags
		rts
.same		movem.l	(sp)+,d0/a0
		andi.b	#$f7,ccr			; N clear: no beep this frame
		rts

;---------------------------------------------------------------------------
; Frame cost: two blitter jobs the CPU does faster on a 68020 or better, where
; every blit was waited for before the next.

; The clear ($87ca): over the 3D window, the first plane all ones, the third
; and fourth zero (the second is all drawn over), as its three waited blits did.
; The blitter clears the fourth, as the last of them, while the CPU fills the
; other two; it leaves the blitter registers, a0 and d1 as the original did.
_EnClear	bsr	_EnTxFlush
		movem.l	d0/d2-d5/a1-a2,-(sp)
		BLITWAIT
		lea	_custom,a1
		move.l	_EnA+EA_CLRMOD(pc),a2
		move.w	(a2)+,d3			; d3 = modulo
		move.w	(a2),d4				; d4 = width in words
		move.w	([_EnA+EA_CLRH,pc]),d5		; d5 = height
		move.w	d5,d1				; the blit size
		lsl.w	#6,d1
		or.w	d4,d1
		move.l	([_EnA+EA_CLRWIN,pc]),a0
		move.l	#$ffffffff,bltafwm(a1)
		move.w	d3,bltdmod(a1)
		move.l	#$01f00000,bltcon0(a1)
		clr.w	bltadat(a1)
		pea	$5dc0(a0)
		move.l	(sp),bltdpt(a1)
		move.w	d1,bltsize(a1)			; the fourth plane, under way
		move.w	d1,-(sp)
		moveq	#-1,d0
		bsr	.plane
		lea	$3e80(a0),a0
		moveq	#0,d0
		bsr	.plane
		move.w	(sp)+,d1
		move.l	(sp)+,a0			; a0 = the fourth plane, as the original left it
		movem.l	(sp)+,d0/d2-d5/a1-a2
		rts
.plane		move.l	a0,a2
		move.w	d5,d2
		subq.w	#1,d2
		bmi	.done
.row		move.w	d4,d1
		lsr.w	#1,d1
		bra	.l2
.l1		move.l	d0,(a2)+
.l2		dbf	d1,.l1
		btst	#0,d4
		beq	.even
		move.w	d0,(a2)+
.even		add.w	d3,a2
		dbf	d2,.row
.done		rts

;---------------------------------------------------------------------------
; The text plot ($11940): a character d0 at x, y in the back buffer a5, x moving
; on 4. Its four waited blits (one a plane, 1 word by 5 lines, shifted by x & 15,
; minterm $ca: the glyph's 1s where the colour bit is set, 0s where it is not),
; with the blitter's carry of the row before. Four characters share a screen
; word, so while a frame draws (_EnTxOn) the masks gather in ExpMem and the word
; is written once, when the next character is for another word, a blit waits
; or the frame ends (_EnTxFlush). Elsewhere (menus) it writes straight through.
_EnChar		movem.l	d1/d6/a3-a4,-(sp)
		move.l	_EnA+EA_TXPOS(pc),a1
		move.w	4(a1),d7			; colour
		move.w	2(a1),d3			; y
		mulu.w	#40,d3
		move.l	a5,a2
		add.l	d3,a2
		move.w	(a1),d2				; x
		move.w	d2,d3
		lsr.w	#4,d3
		add.w	d3,d3
		add.w	d3,a2				; a2 = the screen word
		addq.w	#4,(a1)
		and.w	#15,d2				; d2 = shift
		and.w	#$3f,d0
		mulu.w	#10,d0
		move.l	_EnA+EA_FONT(pc),a0
		add.l	d0,a0
		move.l	_EnBuf(pc),d0
		beq	.direct
		tst.b	_EnTxOn(pc)
		beq	.direct
		cmp.l	_EnTxAddr(pc),a2
		beq	.gather
		bsr	_EnTxFlush			; another word: the last one out
		move.l	d0,a4
		add.l	#TX_OFF,a4
		moveq	#4*5-1,d1
.zero		clr.l	(a4)+
		dbf	d1,.zero
		lea	_EnTxAddr(pc),a1
		move.l	a2,(a1)
.gather		move.l	d0,a4
		add.l	#TX_OFF,a4			; a4 = set : clear masks, plane by row
		move.w	_EnTxPrev(pc),d3
		moveq	#4-1,d6
.gplane		move.l	a0,a3
		moveq	#5-1,d1
.grow		swap	d3
		move.w	(a3)+,d3
		move.l	d3,d4
		lsr.l	d2,d4				; d4 = the mask
		move.w	d4,d5
		not.w	d5
		and.w	d5,(a4)				; this glyph decides its own bits
		and.w	d5,2(a4)
		btst	#0,d7
		beq	.gclr
		or.w	d4,(a4)
		bra	.gnext
.gclr		or.w	d4,2(a4)
.gnext		addq.l	#4,a4
		dbf	d1,.grow
		lsr.w	#1,d7
		dbf	d6,.gplane
		bra	.out
.direct		BLITWAIT				; without ExpMem: straight to the screen
		move.w	_EnTxPrev(pc),d3
		moveq	#4-1,d6
.plane		move.l	a0,a3
		move.l	a2,a1
		moveq	#5-1,d1
.row		swap	d3
		move.w	(a3)+,d3			; d3 = row before : row
		move.l	d3,d4
		lsr.l	d2,d4				; the mask the blit wrote through
		btst	#0,d7
		beq	.clear
		or.w	d4,(a1)
		bra	.next
.clear		not.w	d4
		and.w	d4,(a1)
.next		lea	40(a1),a1
		dbf	d1,.row
		lsr.w	#1,d7
		lea	$1f40(a2),a2
		dbf	d6,.plane
.out		lea	_EnTxPrev(pc),a1
		move.w	d3,(a1)
		move.w	([_EnA+EA_TXPOS,pc],4),d7	; d7 the colour, as the original left it
		movem.l	(sp)+,d1/d6/a3-a4
		rts

; Write the gathered text word out, once the blitter is done with the screen.
; Keeps every register.
_EnTxFlush	tst.l	_EnTxAddr(pc)
		beq	.none
		movem.l	d0-d4/a0-a2,-(sp)
		lea	_EnTxAddr(pc),a0
		move.l	(a0),a1
		clr.l	(a0)
		BLITWAIT
		move.l	_EnBuf(pc),a0
		add.l	#TX_OFF,a0
		moveq	#4-1,d2
.plane		move.l	a1,a2
		moveq	#5-1,d1
.row		move.w	(a0)+,d0			; set
		move.w	(a0)+,d3			; clear
		move.w	d0,d4
		or.w	d3,d4
		beq	.skip
		not.w	d3
		move.w	(a2),d4
		and.w	d3,d4
		or.w	d0,d4
		move.w	d4,(a2)
.skip		lea	40(a2),a2
		dbf	d1,.row
		lea	$1f40(a1),a1
		dbf	d2,.plane
		movem.l	(sp)+,d0-d4/a0-a2
.none		rts

; The game's blitter wait: the gathered text goes out first.
_EnWaitBlit	tst.l	_EnTxAddr(pc)
		beq	.wait
		bra	_EnTxFlush
.wait		BLITWAIT
		rts

; Find a1 in the table a3 of d3 entries, from where the last search hit.
; Out: a0 = the entry, Z clear when found. d0-d2 trashed.
_EnSearch	tst.w	d3
		beq	.none
		move.w	_EnFind(pc),d0
		cmp.w	d3,d0
		blo	.from
		moveq	#0,d0
.from		move.w	d3,d1
		subq.w	#1,d1
.look		move.w	d0,d2
		mulu.w	#OE_SIZE,d2
		lea	(a3,d2.l),a0
		cmp.l	(a0),a1
		beq	.hit
		addq.w	#1,d0
		cmp.w	d3,d0
		blo	.next
		moveq	#0,d0
.next		dbf	d1,.look
.none		moveq	#0,d0				; Z set: not found
		rts
.hit		addq.w	#1,d0
		lea	_EnFind(pc),a0
		move.w	d0,(a0)
		lea	(a3,d2.l),a0
		moveq	#1,d0				; Z clear
		rts

; Put back the records a frame blended, last first.
_EnRestore	movem.l	d0-d4/a0-a2,-(sp)
		move.w	_EnRestN(pc),d4
		beq	.done
		move.l	_EnBuf(pc),a2
		add.l	#2*OBJ_N*OE_SIZE,a2
		move.w	d4,d0
		mulu.w	#RE_SIZE,d0
		add.l	d0,a2
		subq.w	#1,d4
.each		lea	-RE_SIZE(a2),a2
		move.l	(a2),a1
		movem.l	4(a2),d0-d2
		movem.l	d0-d2,O_POS(a1)
		move.l	16(a2),O_ANG(a1)
		move.w	20(a2),O_ANG+4(a1)
		lea	22(a2),a0
		lea	O_MAT(a1),a1
		moveq	#9-1,d0
.mat		move.w	(a0)+,(a1)+
		dbf	d0,.mat
		dbf	d4,.each
		lea	_EnRestN(pc),a0
		clr.w	(a0)
.done		movem.l	(sp)+,d0-d4/a0-a2
		rts

; Blend a pose k/EN_TICK of the way from (a0)+ to (a1)+ into (a2)+.
; d7 = k
_EnBlend	moveq	#3-1,d5
.pos		move.l	(a0)+,d0			; prev + (cur - prev) * k / EN_TICK
		move.l	(a1)+,d1
		sub.l	d0,d1
		divsl.l	_EnTick(pc),d2:d1		; d1 = q, d2 = r (sign of the dividend)
		muls.l	d7,d1
		muls.w	d7,d2
		divs.w	_EnTick+2(pc),d2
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
		divs.w	_EnTick+2(pc),d1
		add.w	d1,d0
		addq.w	#2,d0
		and.w	#4092,d0
		move.w	d0,(a2)+
		dbf	d5,.ang
		rts

		machine	68000
