;*---------------------------------------------------------------------------
; Program:	Damocles.s
; Contents:	Slave for "Mercenary 2 - Damocles" (c) 1990 Novagen
; Author:	Graham, Vesuri
; History:	26.11.99 - v1.3 (Graham; src/original/ rebuilds it)
;		30.11.26 - performance version: a WHDLoad 17 header with the
;		           Enhanced framerate option (Custom5), Custom1 feature
;		           bits as Mercenary 3's, the optional ExpMem block;
;		           cache-safe self-modifying code on the 68040/060 and
;		           the CPU-timed delay timed by the beam (both always on)
; Requires:	WHDLoad 17+
;---------------------------------------------------------------------------*

		INCLUDE	whdload.i
		INCLUDE	hardware/custom.i
		INCLUDE	hardware/intbits.i
		INCLUDE	hardware/dmabits.i

SAVESIZE	= $1cd8				;one saved game
STACKSIZE	= $1000				;bit 2: the supervisor stack
EXPSIZE		= STACKSIZE			;ws_ExpMem, whole 4 KB pages
DELAYLINES	= 14063				;45 PAL fields: $50A24 on the A500
; Custom1 bits (Mercenary 3's numbers, docs/plan.md "Bits"). FIXES are on in both
; settings; Custom5 (Enhanced framerate) selects ACCEPTED.
FIXES		= 1<<15
ACCEPTED	= 1<<1|1<<2|1<<3|1<<15|1<<24

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	17			;ws_Version
		dc.w	WHDLF_Disk|WHDLF_NoError	;ws_flags
		dc.l	$80000			;ws_BaseMemSize
		dc.l	0			;ws_ExecInstall
		dc.w	_Start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$41			;ws_keyexit = Backspace
_expmem		dc.l	-EXPSIZE		;ws_ExpMem, optional
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info
		dc.w	0			;ws_kickname
		dc.l	0			;ws_kicksize
		dc.w	0			;ws_kickcrc
		dc.w	_config-_base		;ws_config

;============================================================================

_name		dc.b	"Mercenary 2 - Damocles",0
_copy		dc.b	"1990 Novagen",0
_info		dc.b	"fixed by Graham, Vesuri",10
		dc.b	"Version 2.0b (30.11.2026)",10
		dc.b	"enhanced framerate edition"
	IFD VERIFY
		dc.b	" (VERIFY)"
	ENDC
		dc.b	0
_config		dc.b	"C5:B:Enhanced framerate",0
		EVEN

;======================================================================
_Start						;A0 = resident loader
;======================================================================

		lea	($1800).w,sp
		move.l	sp,usp
		lea	_resload(pc),a1
		move.l	a0,(a1)
		movea.l	a0,a2
		lea	_tags(pc),a0
		jsr	(resload_Control,a2)

	;release: the fixes, or every accepted bit with Custom5; VERIFY: Custom1 as given
		lea	_custom1(pc),a0
	IFND VERIFY
		move.l	#FIXES,(a0)
	ENDC
		tst.l	_enhanced-_custom1(a0)
		beq.s	.features
		move.l	#ACCEPTED,(a0)
.features

	;title picture: disk offset 0, $7d80 bytes to $4000
		lea	($4000).w,a0
		moveq	#0,d0
		move.l	#$7d80,d1
		bsr.w	_DiskLoad

		lea	_Int68(pc),a0
		move.l	a0,($68).w
		move.b	#$7f,$bfed01
		tst.b	$bfed01
		move.w	#INTF_SETCLR|INTF_INTEN|INTF_PORTS,$dff09a
		move.b	#$88,$bfed01

	;four interleaved planes of 8000 bytes from $4080 to $48000, 8192 apart
		lea	($4080).w,a0
		lea	$48000,a1
		move.w	#4000-1,d0
.planes		move.w	(a0)+,(a1)+
		move.w	(a0)+,8190(a1)
		move.w	(a0)+,16382(a1)
		move.w	(a0)+,24574(a1)
		dbf	d0,.planes

	;16 colours from $4004, scaled to 12 bits
		moveq	#15,d0
		lea	($4004).w,a0
		lea	$dff180,a1
.colours	move.w	(a0)+,d1
		add.w	d1,d1
		move.w	d1,(a1)+
		dbf	d0,.colours

		lea	$dff000,a6
		lea	_copper(pc),a0
		lea	($800).w,a1
		move.l	a1,(cop1lc,a6)
.copy		move.l	(a0)+,(a1)+
		bpl.s	.copy
		clr.w	(copjmp1,a6)
		move.w	#DMAF_SETCLR|DMAF_MASTER|DMAF_RASTER|DMAF_COPPER,(dmacon,a6)

	;show it for 128 frames or until a button
		moveq	#127,d0
.wait		btst	#6,$bfe001
		beq.s	.go
		btst	#7,$bfe001
		beq.s	.go
		btst	#0,(vposr+1,a6)
		beq.s	.wait			;polls the buttons until line 256
.vb2		btst	#0,(vposr+1,a6)
		bne.s	.vb2
		dbf	d0,.wait

.go		move.w	#$7fff,(dmacon,a6)
		lea	($100).w,a0
		move.w	#-33,d0			;$ffe0 x 8 bytes: $100-$80000
.clear		clr.l	(a0)+
		clr.l	(a0)+
		dbf	d0,.clear

	;the game: disk offset $9000, $6cbc0 bytes to $5f40
		lea	($5f40).w,a0
		move.l	#$9000,d0
		move.l	#$6cbc0,d1
		bsr.w	_DiskLoad

		move.w	#$4e75,$63b00		;rts

		move.l	#$4e714eb9,d0		;nop / jsr abs.l
		lea	$50000,a0
		lea	_Rts(pc),a1
		move.w	d0,($17a0,a0)
		move.l	a1,($17a2,a0)
		move.w	d0,($1c52,a0)
		move.l	a1,($1c54,a0)
		lea	_AckVertb(pc),a1
		move.l	d0,($17a6,a0)
		move.l	a1,($17aa,a0)
		move.l	d0,($1c58,a0)
		move.l	a1,($1c5c,a0)
		lea	_AckAud1(pc),a1
		move.l	d0,($167e,a0)
		move.l	a1,($1682,a0)
		move.l	d0,($1694,a0)
		move.l	a1,($1698,a0)
		move.l	d0,($169e,a0)
		move.l	a1,($16a2,a0)
		lea	_Load(pc),a1
		move.w	#$4ef9,($4f22,a0)	;jmp abs.l
		move.l	a1,($4f24,a0)
		lea	_Save(pc),a1
		move.w	#$4ef9,($4fc6,a0)
		move.l	a1,($4fc8,a0)

	;the game's keyboard reads to the key and flag at $8 and $9
		lea	$55300,a1
		lea	($8).w,a0
		move.l	a0,(210,a1)
		addq.l	#1,a0
		move.l	a0,(202,a1)
		move.l	a0,(222,a1)
		move.l	a0,(236,a1)

	;the CPU-timed delay (always): jsr _Delay / nop over subq/bne and the restore
		move.w	#$4eb9,$50a36
		lea	_Delay(pc),a1
		move.l	a1,$50a38
		move.w	#$4e71,$50a3c
		bsr.w	_CacheSafe
		bsr.w	_Stack
		bsr.w	_Gate

	;68040 and up: four jsr targets through vectors at $c0-$cc
		move.w	_attnflags+2(pc),d0
		btst	#AFB_68040,d0
		beq.s	.no040
		lea	($c0).w,a0
		move.l	a0,$458cc
		addq.l	#4,a0
		move.l	a0,$458d6
		addq.l	#4,a0
		move.l	a0,$4f1d6
		addq.l	#4,a0
		move.l	a0,$4f1dc
		move.l	#$207800c0,d0		;movea.l ($c0).w,a0
		move.w	#$4e90,d1		;jsr (a0)
		move.l	d0,$459b8
		move.w	d1,$459bc
		addq.w	#4,d0
		move.l	d0,$459c4
		move.w	d1,$459c8
		addq.w	#4,d0
		move.l	d0,$4f31a
		move.w	d1,$4f31e
		addq.w	#4,d0
		move.l	d0,$4f362
		move.w	d1,$4f366

.no040		move.l	#CACRF_EnableI,d0
		move.l	d0,d1
		movea.l	_resload(pc),a0
		jsr	(resload_SetCACR,a0)
		bsr.w	_Fmode
		move.w	#$2700,sr
		jmp	$59472

;----------------------------------------------------------------------
; Custom1 bit 15, 68040 and up: the self-modifying code the shipped slave leaves alone
; (docs/internals.md). Each written instruction becomes a call that reads the value
; from slave data, and its writers store there instead. After Mercenary 3's R5.

_CacheSafe	btst	#7,_custom1+2(pc)
		beq.w	.done
		move.w	_attnflags+2(pc),d0
		btst	#AFB_68040,d0
		beq.w	.done
		move.w	#$4eb9,d1		;jsr abs.l
	;the clipper's row limit: cmpi.w #limit,d7 at $4F314, written at $4F4B0/$4F4C8
		lea	_cliplimit(pc),a0
		move.w	$4f316,(a0)
		move.l	a0,$4f4b4
		move.l	a0,$4f4cc
		lea	_ClipRow(pc),a0		;$4F312: move.w a3,d7 / cmpi.w #limit,d7
		move.w	d1,$4f312
		move.l	a0,$4f314
		lea	_ClipLast(pc),a0	;$4F338: cmp.w $4F316(pc),d0 / bcc.s $4F368
		move.w	d1,$4f338
		move.l	a0,$4f33a
	;line drawing's octant swap: the two words at $53CB0, written at $53BB6
		lea	_octant(pc),a0
		move.l	$53cb0,(a0)
		move.l	a0,$53bb8
		lea	_Octant(pc),a0		;$53CB0: nop / nop / move.l a4,-(sp)
		move.w	d1,$53cb0
		move.l	a0,$53cb2
	;the item tests' operands: tst.b $6FAA at $511F4 and $53DE2, written at
	;$54D2A/$54DE8 and $54D30/$54DD4 (the inventory set-up)
		lea	_item1(pc),a0
		move.l	$511f6,(a0)
		move.l	a0,$54d2c
		move.l	a0,$54dea
		lea	_Item1(pc),a0
		move.w	d1,$511f4
		move.l	a0,$511f6
		lea	_item2(pc),a0
		move.l	$53de4,(a0)
		move.l	a0,$54d32
		move.l	a0,$54dd6
		lea	_Item2(pc),a0
		move.w	d1,$53de2
		move.l	a0,$53de4
	;the routine at $53872 switched by a key ($555DC) between its first word and rts
		lea	_switch(pc),a0
		move.w	$53872,(a0)
		move.l	a0,$555e4
		move.l	a0,$555f0
		move.l	a0,$555fa
		move.l	a0,$55604
		lea	_Switch(pc),a0
		move.w	#$4ef9,$53872		;jmp abs.l
		move.l	a0,$53874
.done		rts

_ClipRow	move.w	a3,d7
		cmp.w	_cliplimit(pc),d7
		rts

_ClipLast	cmp.w	_cliplimit(pc),d0
		bcs.s	.below
		addq.l	#4,sp
		jmp	$4f368
.below		rts

_Octant		btst	#7,_octant(pc)		;exg d4,d5 ($c945), else nop
		beq.s	.second
		exg	d4,d5
.second		btst	#7,_octant+2(pc)	;exg d3,d5 ($c745), else nop
		beq.s	.push
		exg	d3,d5
.push		subq.l	#4,sp			;move.l a4,-(sp) under the return
		move.l	4(sp),(sp)
		move.l	a4,4(sp)
		rts

_Item1		move.l	a0,-(sp)
		movea.l	_item1(pc),a0
		tst.b	(a0)
		movea.l	(sp)+,a0		;keeps the flags
		rts

_Item2		move.l	a0,-(sp)
		movea.l	_item2(pc),a0
		tst.b	(a0)
		movea.l	(sp)+,a0
		rts

_Switch		btst	#6,_switch(pc)		;rts ($4e75), else the cmpi.w ($0c78)
		bne.s	.off
		cmpi.w	#1,$7a8e.w
		jmp	$53878
.off		rts

;----------------------------------------------------------------------
; Custom1 bit 2: the supervisor stack (lea $7fffa,a0 / unlk a0 at $59484, $59498,
; $594DE and the replay start $50A40) in the ExpMem block, fast memory when fitted.

_Stack		btst	#2,_custom1+3(pc)
		beq.s	.done
		move.l	_expmem(pc),d0
		beq.s	.done
		add.l	#STACKSIZE-6,d0
		move.l	d0,$59486
		move.l	d0,$5949a
		move.l	d0,$594e0
		move.l	d0,$50a42
.done		rts

;----------------------------------------------------------------------
; Custom1 bit 3: the logic gate. The main-loop head $5953C (move.w $7E1A.w,d7 /
; addq.w #2,d7) becomes jsr _LogicGate, which runs the two instructions itself.
; The NTSC Disk.1 counts 600 fields where the PAL one counts 500 ($5096A): its replay
; pace is the PAL one in real time.

_Gate		btst	#3,_custom1+3(pc)
		beq.s	.done
		move.w	#$4eb9,$5953c
		lea	_LogicGate(pc),a0
		move.l	a0,$5953e
		cmp.w	#600,$5096c
		bne.s	.done
		lea	_pacespace(pc),a0
		move.l	#PACESPACE*6/5,(a0)
.done		rts

; Passes start at least four VERTBs ($516CC) apart in walking mode ($7A8E = 1), and in
; vehicles (0) and space (2) while the live mode ($7AAE) is the same; $5162E gets the
; true count, which the game still clamps to 4..8 ticks. The first pass, also after
; another mode, keeps the native count. After Mercenary 3's _logicgate (L1).

_LogicGate	movem.l	d0-d2/a0,-(sp)
		bsr.w	_ReplayGate
		bne.s	.done
		lea	_logicstamp(pc),a0
		move.w	$7a8e.w,d0
		cmp.w	#1,d0
		beq.s	.modeok
		cmp.w	$7aae.w,d0
		bne.s	.other
		cmp.w	#2,d0
		bhi.s	.other
.modeok		tst.w	2(a0)
		beq.s	.first
.check		move.w	$516cc,d0
		sub.w	(a0),d0			;word subtraction handles the wrap
		cmp.w	#4,d0
		bhs.s	.ready
		move.w	$516cc,d0
.wait		cmp.w	$516cc,d0
		beq.s	.wait
		bra.s	.check
.ready		move.w	d0,$5162e
		add.w	d0,(a0)
		bra.s	.done
.first		move.w	$516cc,(a0)
		move.w	#1,2(a0)
		bra.s	.done
.other		clr.w	2(a0)
.done		movem.l	(sp)+,d0-d2/a0
		move.w	$7e1a.w,d7
		addq.w	#2,d7
		rts

; Custom1 bit 24: the opening is recorded input replayed per pass ($7A0C). Its course
; does not depend on the pass lengths, but the clock at the landing does: in space it runs
; about 6 game seconds a field. Pace replayed space passes ($7A8E = 2) at the A500's 3
; fields (shipped slave: 184 of its 220), the NTSC disk's at 3.6, on a 16.16 timeline,
; so a short pass makes up for a long one; more than 8 fields behind restarts it. Other
; passes go to the logic gate (surface flight at 4). Z clear when it paced the pass.
PACESPACE	= 3<<16				;fields, 16.16

_ReplayGate	lea	_replaystamp(pc),a0
		tst.w	$7a0c.w
		beq.s	.no
		btst	#0,_custom1(pc)
		beq.s	.no
		cmp.w	#2,$7a8e.w
		bne.s	.no
		move.l	_pacespace(pc),d1
		tst.w	4(a0)
		beq.s	.first
.check		move.w	$516cc,d2
		move.w	d2,d0
		sub.w	(a0),d0			;fields past the target
		bpl.s	.ready
.wait		cmp.w	$516cc,d2
		beq.s	.wait
		bra.s	.check
.ready		cmp.w	#8,d0
		bls.s	.elapsed
		move.w	d2,(a0)			;far behind: restart the timeline
		clr.w	2(a0)
.elapsed	move.w	d2,d0
		sub.w	6(a0),d0
		move.w	d0,$5162e
		bra.s	.next
.first		move.w	$516cc,d2
		move.w	d2,(a0)
		clr.w	2(a0)
		move.w	#1,4(a0)
.next		move.w	d2,6(a0)
		add.l	d1,(a0)			;the next pass's start
		moveq	#1,d0
		rts
.no		clr.w	4(a0)
		moveq	#0,d0
		rts

;----------------------------------------------------------------------
; Custom1 bit 1, AGA: 64-bit bitplane fetch. The game's two copper lists that set the
; fetch window ($517C4, $51808) end it at $b8; their planes are 8-byte aligned.

_Fmode		btst	#1,_custom1+3(pc)
		beq.s	.done
		move.w	$dff07c,d0		;LISAID
		cmp.b	#$f8,d0
		bne.s	.done
		move.w	#$b8,$517ce
		move.w	#$b8,$51812
		move.w	#3,$dff1fc		;FMODE
.done		rts

;----------------------------------------------------------------------
; The delay at $50A24 counted 327,680 subq/bne (45 fields on the A500, 2 on the 68040):
; DELAYLINES raster lines instead, then the replaced restore of the copper list.

_Delay		move.l	d1,-(sp)
		move.l	#DELAYLINES,d0
.line		move.b	$dff006,d1
.same		cmp.b	$dff006,d1
		beq.s	.same
		subq.l	#1,d0
		bne.s	.line
		move.l	(sp)+,d1
		move.l	d1,$7c14.w
		rts

;----------------------------------------------------------------------
; d0 = offset, d1 = size, a0 = destination; disk 1

_DiskLoad	moveq	#1,d2
		movea.l	_resload(pc),a2
		jmp	(resload_DiskLoad,a2)

_Rts		rts

_AckVertb	bsr.s	_Keyboard
		move.w	#INTF_VERTB,$dff09c
		move.w	#INTF_VERTB,$dff09c
		nop
		nop
		rts

_AckAud1	bsr.s	_Keyboard
		move.w	#INTF_AUD1,$dff09c
		move.w	#INTF_AUD1,$dff09c
		nop
		nop
		rts

_Int68		bsr.s	_Keyboard
		move.w	#INTF_PORTS,$dff09c
		move.w	#INTF_PORTS,$dff09c
		nop
		nop
		rte

;----------------------------------------------------------------------
; polls the keyboard: the key at $8, $ff at $9; quit and the trainer key

_Keyboard	movem.l	d0-d1/a0,-(sp)
		move.w	#INTF_SETCLR|INTF_PORTS,$dff09a
		lea	$bfe001,a0
		btst	#3,($d00,a0)		;ciaicr SP
		beq.s	.end
		move.w	#INTF_PORTS,$dff09c
		move.b	($c00,a0),d0		;ciasdr
		ori.b	#$40,($e00,a0)		;ciacra output: handshake
		move.w	d0,-(sp)
		ror.b	#1,d0
		not.b	d0
		cmp.b	_keyexit(pc),d0
		beq.s	_Quit
		cmp.b	#$78,d0			;reset warning
		beq.s	_Quit
		cmp.b	#$46,d0			;Del: the time trainer
		bne.s	.hand
		move.l	#$4e714e71,d0
		move.l	d0,$51bd6
		move.l	d0,$51bae
		move.l	d0,$51bb2
.hand		moveq	#2,d0			;three raster lines
.line		move.b	$dff006,d1
.same		cmp.b	$dff006,d1
		beq.s	.same
		dbf	d0,.line
		andi.b	#~$40,($e00,a0)
		move.w	(sp)+,d0
		move.b	d0,($8).w
		moveq	#-1,d1
		move.b	d1,($9).w
.end		movem.l	(sp)+,d0-d1/a0
		rts

_Quit		move.l	#TDREASON_OK,-(sp)
		movea.l	_resload(pc),a0
		jmp	(resload_Abort,a0)

;----------------------------------------------------------------------
; the game's load: a0 = buffer, cleared when there is no saved game

_Load		movem.l	d0-a6,-(sp)
		movea.l	a0,a1
		clr.l	(a1)
		bsr.s	_SaveName
		move.l	a1,-(sp)
		jsr	(resload_GetFileSize,a2)
		movea.l	(sp)+,a1
		cmp.l	#SAVESIZE,d0
		bne.s	.audio
		bsr.s	_SaveName
		jsr	(resload_LoadFile,a2)
.audio		move.w	#DMAF_AUD2,$dff096
		moveq	#0,d0
		move.l	d0,$dff0a8
		move.l	d0,$dff0b8
		move.l	d0,$dff0c8
		move.l	d0,$dff0d8
		movem.l	(sp)+,d0-a6
		moveq	#0,d0
		rts

_Save		movem.l	d0-a6,-(sp)
		bsr.s	_SaveName
		lea	($6140).w,a1
		move.l	#SAVESIZE,d0
		jsr	(resload_SaveFile,a2)
		movem.l	(sp)+,d0-a6
		jmp	$54f54

; a0 = "Mercenary2.save<n>" for the slot at $55027, a2 = resload

_SaveName	move.b	$55027,d0
		lsr.b	#1,d0
		subq.b	#1,d0
		ori.b	#"0",d0
		lea	_savename(pc),a0
		move.b	d0,(15,a0)
		movea.l	_resload(pc),a2
		rts

;----------------------------------------------------------------------

_copper		dc.w	diwstrt,$2c81
		dc.w	diwstop,$f4c1
		dc.w	ddfstrt,$0038
		dc.w	ddfstop,$00d0
		dc.w	bplcon0,$4200
		dc.w	bplcon1,0
		dc.w	bplcon2,0
		dc.w	bpl1mod,0
		dc.w	bpl2mod,0
		dc.w	bplpt+0,$0004,bplpt+2,$8000
		dc.w	bplpt+4,$0004,bplpt+6,$a000
		dc.w	bplpt+8,$0004,bplpt+10,$c000
		dc.w	bplpt+12,$0004,bplpt+14,$e000
		dc.w	$ffff,$fffe

_tags		dc.l	WHDLTAG_ATTNFLAGS_GET
_attnflags	dc.l	0
		dc.l	WHDLTAG_CUSTOM5_GET
_enhanced	dc.l	0
		dc.l	WHDLTAG_CUSTOM1_GET
_custom1	dc.l	0
		dc.l	TAG_DONE
_resload	dc.l	0
_savename	dc.b	"Mercenary2.save",0,0,0
		EVEN
_cliplimit	dc.w	0
_switch		dc.w	0
_octant		dc.l	0
_item1		dc.l	0
_item2		dc.l	0
_logicstamp	dc.w	0,0			;VERTB of the last gated pass, valid
_replaystamp	dc.l	0			;the next replay pass's start, 16.16
		dc.w	0,0			;valid, VERTB of the last replay pass
_pacespace	dc.l	PACESPACE

; The version string (docs/releasing.md); last, so every other byte keeps its offset.
		dc.b	"$VER: Damocles.slave 2.0b (30.11.2026)",0
