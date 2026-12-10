;*---------------------------------------------------------------------------
;  :Program.	warhead.asm
;  :Contents.	Slave for "Warhead"
;  :Author.	Wepl
;  :Original.	FoamBrick <andrew@parad0x.freeserve.co.uk>
;  :Version.	$Id: warhead.asm 1.5 2006/09/14 21:26:27 wepl Exp wepl $
;  :History.	22.03.97
;		28.07.99 reworked
;		03.09.06 snoop bugs fixed
;		07.09.06 keyboard delay fixed
;		13.09.06 finally found extro bug, blitwaits added
;  :Requires.	-
;  :Copyright.	Public Domain
;  :Language.	68000 Assembler
;  :Translator.	Barfly V2.9
;  :To Do.
;---------------------------------------------------------------------------*

	INCDIR	Includes:
	INCLUDE	whdload.i
	INCLUDE	whdmacros.i

	IFD	BARFLY
	OUTPUT	wart:w/warhead/Warhead.Slave
	BOPT	O+				;enable optimizing
	BOPT	OG+				;enable optimizing
	BOPT	ODd-				;disable mul optimizing
	BOPT	ODd-				;disable mul optimizing
	BOPT	w4-				;disable 64k warnings
	SUPER
	ENDC

	STRUCTURE	globals,$100
		LONG	_resload

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	10			;ws_Version
		dc.w	WHDLF_Disk|WHDLF_NoError|WHDLF_EmulTrap	;ws_flags
		dc.l	$80000			;ws_BaseMemSize
		dc.l	0			;ws_ExecInstall
		dc.w	_start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug = none
_keyexit	dc.b	$59			;ws_keyexit = F10
_expmem		dc.l	0			;ws_ExpMem
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info

;============================================================================

	; vasm: DOSCMD is Barfly's; the build date comes from a datetime file (DATETIME) instead
	IFD	BARFLY
	IFND	.passchk
	DOSCMD	"WDate  >T:date"
.passchk
	ENDC
	ENDC

_name		dc.b	"Warhead",0
_copy		dc.b	"1989 Glyn Williams",0
_info		dc.b	"install done by Wepl",10
		dc.b	"Version 1.4 "
	IFD	BARFLY
		INCBIN	"T:date"
	ENDC
	IFD	DATETIME
		INCBIN	"datetime"
	ENDC
		dc.b	0
	EVEN

;============================================================================
_start	;	A0 = resident loader
;======================================================================

		move.l	a0,(_resload)
		move.l	a0,a5			;A5 = resload

	;load 1000.exe
		move.l	#$5800,d0		;offset
		move.l	#$578a8,d1		;size
		moveq	#1,d2			;disk
		lea	$1172,a0
		jsr	(resload_DiskLoad,a5)

		lea	.pl,a0
		lea	0,a1
		jsr	(resload_Patch,a5)
		
		jmp	$175a

.pl		PL_START
		PL_P	$6258,_loader
		PL_S	$436c,$9e-$6c		;preserve exceptions
		PL_PS	$4c40,_keyb
		PL_PS	$4c5e,_keyback
		PL_ORW	$4316,$200		;color in bplcon0
		PL_P	$43de,_dmaon
		PL_S	$4c1a,8			;illegal $bfed00
		PL_P	$59a2,_delay1
		PL_END

_dmaon		waitvb
		move.w	#$87d0,$dff096		;original
		rts

; a0=dest a1=tmpbuf d0=?(0) d1=startblock d2=blockcount d3=cmd(8000=read)

_loader		mulu	#512,d1			;start on disk
		move.l	d1,d0			;offset
		mulu	#512,d2			;amount of blocks
		move.l	d2,d1			;size
		moveq	#1,d2			;disk
		move.l	a0,-(a7)
		move.l	(_resload),a1
		jsr	(resload_DiskLoad,a1)
		cmp.l	#$6bbc,(a7)+		;main loading address
		bne	.1

		lea	.plmain,a0
		lea	0,a1
		move.l	_resload,a2
		jsr	(resload_Patch,a2)
		
.1		moveq	#0,d0
		rts

.plmain		PL_START
		PL_PS	$443b6-$ab2,_bw1
		PL_PS	$44662-$ab2,_bw2
		PL_S	$4834c-$ab2,($5c-$4c)	;copylock
		PL_W	$4d91a-$ab2,$303c	;extro bug 'move.w $40,d0' -> 'move.w #$40,d0'
	;	PL_L	$5895c-$ab2,$303c0007	;skip to extro
		PL_ORW	$5abe2-$ab2,$200	;color in bplcon0
		PL_S	$5ac38-$ab2,($6a-$38)	;preserve exceptions
		PL_S	$5b59c-$ab2,8		;illegal $bfed00
		PL_PS	$5b5d8-$ab2,_keyb
		PL_PS	$5b5f6-$ab2,_keyback
		PL_P	$5c58a-$ab2,_delay1
		PL_P	$5d310-$ab2,_savegame
		PL_END

_bw		BLITWAIT
		rts
_bw1		bsr	_bw
		move.l	a0,$dff054
		rts
_bw2		bsr	_bw
		move.w	d3,$dff064
		rts
		
;--------------------------------

_savegame	move.l	a2,-(a7)
		move.l	(_resload),a2
		add.w	#resload_LoadFile,a2
		cmp.w	#$8000,d3
		beq	.load
		add.w	#resload_SaveFile-resload_LoadFile,a2
		cmp.w	#$8001,d3
		beq	.save
		illegal
.load
.save		mulu	#512,d2
		move.l	d2,d0			;size
		move.l	a0,a1			;address
		sub.w	#$6d9-'1',d1
		lea	(.file_ext),a0
		move.b	d1,(a0)
		lea	(.file),a0		;name
		jsr	(a2)
		move.l	(a7)+,a2
		moveq	#0,d0
		rts

.file		dc.b	"save/game."
.file_ext	dc.b	0,0

;--------------------------------

_keyb		move.b	$bfec01,d0
		ror.b	#1,d0
		not.b	d0
		
		cmp.b	(_keydebug),d0
		bne	.1
		addq.l	#4,a7			;return address
		movem.l	(a7)+,d0-d1/a0
		move.w	(a7),(6,a7)		;sr
		move.l	(2,a7),(a7)		;pc
		clr.w	(4,a7)			;ext.l sr
		bra	_debug			;coredump & quit
.1
		cmp.b	(_keyexit),d0
		beq	_exit

		move.b	$bfed01,d0		;orginal
		rts

_keyback	movem.l	d0-d1,-(a7)

		moveq	#3-1,d1
.wait1		move.b	(vhposr+_custom),d0
.wait2		cmp.b	(vhposr+_custom),d0
		beq	.wait2
		dbf	d1,.wait1

		movem.l	(a7)+,_MOVEMREGS
		addq.l	#2,(a7)
		rts

;--------------------------------

_delay1		movem.l	d0-d1,-(a7)
		move.w	#210,d1

_delay
.wait1		move.b	(vhposr+_custom),d0
.wait2		cmp.b	(vhposr+_custom),d0
		beq	.wait2
		dbf	d1,.wait1

		movem.l	(a7)+,_MOVEMREGS
		rts

;--------------------------------

_exit		pea	TDREASON_OK
		bra	_end
_debug		pea	TDREASON_DEBUG
_end		move.l	(_resload),-(a7)
		add.l	#resload_Abort,(a7)
		rts

;======================================================================

	END

