;*---------------------------------------------------------------------------
;  :Program.	warhead.asm
;  :Contents.	Slave for "Warhead"
;  :Author.	Wepl
;  :Original.	FoamBrick <andrew@parad0x.freeserve.co.uk>
;  :Version.	$Id: warhead.asm 1.5 2006/09/14 21:26:27 wepl Exp wepl $
;		2.0b enhanced by Vesuri
;  :History.	10.12.26 (Vesuri) Warhead Enhanced 2.0b:
;		- on a 68020 or better every blitter wait reads DMACONR once before
;		  polling it
;		- with CUSTOM1 (Enhanced framerate; ws_version 17) on a 68020 or
;		  better every scene frame takes at least two fields, as on a 68000:
;		  game time runs at 25 ticks per second whatever the frame rate
;		22.03.97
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

MAIN		= $6bbc				;the main program's load address
MAINEND		= MAIN+$57800			;... and its end ($2bc blocks)
MAINRUN		= $766e				;where it runs: it moves itself up by $ab2
	; patch lists apply at load time: runtime address R is patched at R-(MAINRUN-MAIN),
	; which the source writes as R-$ab2, as Wepl's .plmain does

	STRUCTURE	globals,$100
		LONG	_resload

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	17			;ws_Version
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
		dc.w	0			;ws_kickname
		dc.l	0			;ws_kicksize
		dc.w	0			;ws_kickcrc
		dc.w	_config-_base		;ws_config

;============================================================================

_config		dc.b	"C1:B:Enhanced framerate",0
_name		dc.b	"Warhead",0
_copy		dc.b	"1989 Glyn Williams",0
_info		dc.b	"install done by Wepl",10
		dc.b	"enhanced by Vesuri",10
		dc.b	"Version 2.0b (10.12.2026)",0
		dc.b	"$VER: Warhead.Slave 2.0b (10.12.2026)",0
	EVEN

_tags		dc.l	WHDLTAG_ATTNFLAGS_GET
_attn		dc.l	0
		dc.l	WHDLTAG_CUSTOM1_GET
_custom1	dc.l	0			;Enhanced framerate
		dc.l	TAG_END

;============================================================================
_start	;	A0 = resident loader
;======================================================================

		move.l	a0,(_resload)
		move.l	a0,a5			;A5 = resload

		lea	_tags(pc),a0
		jsr	(resload_Control,a5)

	;load 1000.exe
		move.l	#$5800,d0		;offset
		move.l	#$578a8,d1		;size
		moveq	#1,d2			;disk
		lea	$1172,a0
		jsr	(resload_DiskLoad,a5)

		lea	.pl,a0
		lea	0,a1
		jsr	(resload_Patch,a5)

		move.l	_attn(pc),d0		;the blitter waits, on a 68020 or better
		btst	#AFB_68020,d0
		beq	.slow
		lea	$1172,a0		;the boot program's code, below the main
		lea	MAIN,a1			;program's load address
		bsr	_fixbw
.slow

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
		PL_PS	$59f8,_aud0on		;the sound starts: clear a stale request
		PL_NOP	$59fe,2			;before enabling the channel's interrupt
		PL_PS	$5a70,_aud1on
		PL_NOP	$5a76,2
		PL_PS	$5ae8,_aud2on
		PL_NOP	$5aee,2
		PL_PS	$5b60,_aud3on
		PL_NOP	$5b66,2
		PL_END

; A sound start enables the channel's interrupt, then writes the sample's pointer and
; length. A request left over from the channel's last sample (the interrupt was off) then
; arrives between the pointer and the length: the handler takes it for the new sample's
; start and queues the silent loop at $5b94, and the length that follows plays the
; program from $5b94 as noise (heard on the 68020 and up). Clear it first.

_aud0on		move.w	#INTF_AUD0,(intreq+_custom)
		move.w	#INTF_SETCLR|INTF_AUD0,(intena+_custom)
		rts
_aud1on		move.w	#INTF_AUD1,(intreq+_custom)
		move.w	#INTF_SETCLR|INTF_AUD1,(intena+_custom)
		rts
_aud2on		move.w	#INTF_AUD2,(intreq+_custom)
		move.w	#INTF_SETCLR|INTF_AUD2,(intena+_custom)
		rts
_aud3on		move.w	#INTF_AUD3,(intreq+_custom)
		move.w	#INTF_SETCLR|INTF_AUD3,(intena+_custom)
		rts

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

		move.l	_attn(pc),d0		;68020 or better: the blitter waits
		btst	#AFB_68020,d0
		beq	.2
		lea	MAIN,a0
		lea	MAINEND,a1
		bsr	_fixbw

		move.l	_custom1(pc),d0		;and with Enhanced framerate the pace
		beq	.2
		lea	_plfast,a0
		lea	0,a1
		move.l	_resload,a2
		jsr	(resload_Patch,a2)
.2
		move.l	_resload,a2
		jsr	(resload_FlushCache,a2)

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
		PL_PS	$5c62e-$ab2,_aud0on	;the sound starts, as in the boot program
		PL_NOP	$5c634-$ab2,2
		PL_PS	$5c6b8-$ab2,_aud0on
		PL_NOP	$5c6be-$ab2,2
		PL_PS	$5c71a-$ab2,_aud1on
		PL_NOP	$5c720-$ab2,2
		PL_PS	$5c7a4-$ab2,_aud1on
		PL_NOP	$5c7aa-$ab2,2
		PL_PS	$5c806-$ab2,_aud2on
		PL_NOP	$5c80c-$ab2,2
		PL_PS	$5c890-$ab2,_aud2on
		PL_NOP	$5c896-$ab2,2
		PL_PS	$5c8f2-$ab2,_aud3on
		PL_NOP	$5c8f8-$ab2,2
		PL_PS	$5c97c-$ab2,_aud3on
		PL_NOP	$5c982-$ab2,2
		PL_P	$5d310-$ab2,_savegame
		PL_END

	;68020 or better, Enhanced framerate
_plfast		PL_START
		PL_P	$5af5a-$ab2,_vbl1	;set the swap flag, wait for the VBL
		PL_P	$5af66-$ab2,_pace	;every scene frame's wait after its swap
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
; Blitter waits (68020 or better). The game polls "move.w $dff002,d0 / btst #14,d0 / bne.s" (131
; times in the main program), often right after writing BLTSIZE; Agnus sets
; BBUSY a little after the write, so a fast CPU's first read can find the
; blitter idle. Each poll's move.w becomes a jsr to _bwait, which reads DMACONR
; once first and returns with the blitter idle and d0 as the move.w left it.
; a0 = start, a1 = end (both even)

_fixbw		move.l	#$303900df,d0		;move.w $dff002,d0
		move.l	#$f0020800,d1		;... btst #14,d0
.loop		cmp.l	(a0),d0
		bne	.next
		cmp.l	(4,a0),d1
		bne	.next
		cmp.w	#$000e,(8,a0)
		bne	.next
		cmp.b	#$66,(10,a0)		;bne.s
		bne	.next
		move.w	#$4eb9,(a0)		;jsr _bwait
		pea	_bwait(pc)
		move.l	(a7)+,(2,a0)
		addq.l	#8,a0
.next		addq.l	#2,a0
		cmp.l	a1,a0
		blo	.loop
		rts

_bwait		tst.b	(dmaconr+_custom)
.wait		btst	#DMAB_BLTDONE-8,(dmaconr+_custom)
		bne	.wait
		move.w	(dmaconr+_custom),d0
		rts

;--------------------------------
; The frame pace (68020 or better, Enhanced framerate). Every scene frame
; double-buffers: it swaps (COP1LC, the flag $102e set), then calls $5af66,
; which waits for the next vertical blank to clear the flag, and clears the
; buffer that has just gone out of view. A 68000 takes at least two fields per
; frame, and the game advances one tick per frame; a faster CPU took one or two.
; _pace waits for that blank and also until two fields have passed since the
; last frame began, keeping a frame that came late from slowing the next one
; (at most one field of credit). $101c counts vertical blanks.

_pace		movem.l	d0-d1/a0,-(a7)
.vbl		tst.w	($102e).w
		bne	.vbl
		move.l	_last(pc),d1
.wait		move.l	($101c).w,d0
		sub.l	d1,d0
		cmp.l	#2,d0
		blo	.wait
		addq.l	#2,d1			;on time: the next frame two fields on
		cmp.l	#3,d0
		bls	.set
		move.l	($101c).w,d1		;more than a field late: from now
.set		lea	_last(pc),a0
		move.l	d1,(a0)
		movem.l	(a7)+,d0-d1/a0
		rts

_last		dc.l	0

; $5af5a, as the game has it: set the flag and wait for the next vertical blank
_vbl1		move.w	#$ff,($102e).w
.wait		tst.w	($102e).w
		bne	.wait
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

