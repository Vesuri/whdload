;*---------------------------------------------------------------------------
; Program:	Damocles.s
; Contents:	Slave for "Mercenary 2 - Damocles" (c) 1990 Novagen
; Author:	Graham
; History:	26.11.99 - v1.3
;		         - Fixed game to work with caches even on 68040/68060
;		         - Improved keyboard routines to work safe with fast
;		           processors
; Requires:	WHDLoad 10+
; Info:		Reconstructed from the v1.3 slave (Mercenary2.slave in the
;		whdload.de install package), which shipped without source. It
;		assembles to that slave byte for byte (-no-opt); the labels and
;		comments are new.
;---------------------------------------------------------------------------*

		INCLUDE	whdload.i
		INCLUDE	hardware/custom.i
		INCLUDE	hardware/intbits.i
		INCLUDE	hardware/dmabits.i

SAVESIZE	= $1cd8				;one saved game

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	10			;ws_Version
		dc.w	WHDLF_Disk|WHDLF_NoError	;ws_flags
		dc.l	$80000			;ws_BaseMemSize
		dc.l	0			;ws_ExecInstall
		dc.w	_Start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$41			;ws_keyexit = Backspace
_expmem		dc.l	0			;ws_ExpMem
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info

;============================================================================

_name		dc.b	"Mercenary 2 - Damocles",0
_copy		dc.b	"1990 Novagen",0
_info		dc.b	"fixed by Graham",10
		dc.b	"on 26th November 1999 (V1.3)",0
		dc.b	"$VER:Mercenary 2 slave V1.3 by Graham 26.11.99 ",0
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
		move.w	#$2700,sr
		jmp	$59472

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
		dc.l	TAG_DONE
_resload	dc.l	0
_savename	dc.b	"Mercenary2.save",0,0,0
