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
;		- with CUSTOM1 on a 68020 or better flight draws into three screens:
;		  the back buffer's clear runs while the next frame computes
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

	IFND	PACE
PACE		= 2				;fields per frame with Enhanced framerate
	ENDC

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
		PL_PS	$4c102-$ab2,_wait3	;flight: three screens, the clear started at the swap
		PL_S	$4c118-$ab2,$4c12a-$4c118 ;... instead of after the wait
		PL_PS	$4c158-$ab2,_swap3
		PL_PS	$443b6-$ab2,_bwg1	;the blits that set up without waiting first
		PL_PS	$44402-$ab2,_bwg1	;wait (the clear may still run), and note
		PL_PS	$44442-$ab2,_bwg1	;that the frame drew before its wait
		PL_PS	$44662-$ab2,_bwg2
		PL_PS	$44710-$ab2,_bwg2
		PL_PS	$44476-$ab2,_fillg
		PL_PS	$44a2e-$ab2,_copyg	;the CPU's screen copy: wait for the clear too
		PL_P	$4c09a-$ab2,_ftail	;the flight scene's loop: its end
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

_pace		move.w	d0,-(a7)
.vbl		tst.w	($102e).w
		bne	.vbl
		move.w	(a7)+,d0

	IFD	PACEW
; Test build (VASM_EXTRA=-DPACEW): one field per frame while the weapons headup is on
; (W, $11d0), two otherwise, so a route flies at the game's speed and times at one field.
_pacewait	movem.l	d0-d2/a0,-(a7)
		moveq	#2,d2
		tst.w	($11d0).w
		beq	.p2
		moveq	#1,d2
.p2		move.l	_last(pc),d1
.wait		move.l	($101c).w,d0
		sub.l	d1,d0
		cmp.l	d2,d0
		blo	.wait
		add.l	d2,d1
		addq.l	#1,d2
		cmp.l	d2,d0
		bls	.set
		move.l	($101c).w,d1
.set		lea	_last(pc),a0
		move.l	d1,(a0)
		movem.l	(a7)+,d0-d2/a0
		rts
	ELSE
_pacewait	movem.l	d0-d1/a0,-(a7)
		move.l	_last(pc),d1
.wait		move.l	($101c).w,d0
		sub.l	d1,d0
		cmp.l	#PACE,d0
		blo	.wait
		addq.l	#PACE,d1		;on time: the next frame PACE fields on
		cmp.l	#PACE+1,d0
		bls	.set
		move.l	($101c).w,d1		;more than a field late: from now
.set		lea	_last(pc),a0
		move.l	d1,(a0)
		movem.l	(a7)+,d0-d1/a0
		rts
	ENDC

_last		dc.l	0

; Flight with three screens (68020 or better, Enhanced framerate). The flight loop
; ($4c0be) computes, waits for the vertical blank ($5af66 at $4c102), clears its back
; buffer with the blitter ($443fe) and waits for that clear, draws, swaps ($5ad2a) and
; sets the swap flag ($5b110). The clear (800 lines of 20 words) holds up every frame by
; most of a field. With a third screen the swap queues the frame just drawn and starts
; clearing the third buffer at once, which nothing shows: the one before last left the
; display at the vertical blank since the last swap, which _swap3 waits for. The clear
; then runs while the next frame computes (no blits there: checked by trace); _wait3
; keeps the pace and waits for it before the frame draws. When the frame did not draw
; into the buffer _swap3 gave it, or came more than 4 fields after the last swap (a
; message, a scene change in between), the screen shown is not known: that swap does as
; the game's (the other of the two screens, cleared after the vertical blank).
; The third screen is $6e7ae, where the docked scenes and sequences build the background
; they copy each frame. Flight does not use it (no access in traces), and every scene that
; does builds it in its set-up, after flight has ended.

_swap3		movem.l	d0-d2/a0-a1,-(a7)
		tst.w	($766c).w		;the game's swap, its first part
		beq	.1
		jsr	$5b6c4
		clr.w	($766c).w
.1		addq.l	#1,($74b2).w
		move.l	($100c).w,d0		;X, the frame just drawn
		lea	_bufs(pc),a0
		moveq	#2,d1
.find		move.w	d1,d2
		lsl.w	#2,d2
		cmp.l	(a0,d2.w),d0
		beq	.found
		dbf	d1,.find
		lea	_defer(pc),a0		;not one of the three: the game's swap,
		st	(a0)			;the clear after the vertical blank
		movem.l	(a7)+,d0-d2/a0-a1
		jmp	$5ad3e
.found		lea	_q(pc),a1
		move.l	($101c).w,d2
		sub.l	(_qvbl-_q,a1),d2
		cmp.l	(_next-_q,a1),d0
		bne	.two
		cmp.l	#4,d2
		bhi	.two
.vbl		move.l	($101c).w,d2		;the last frame queued is shown
		cmp.l	(_qvbl-_q,a1),d2
		beq	.vbl
		moveq	#3,d2			;the third: neither X nor the one shown
		sub.w	d1,d2
		sub.w	(a1),d2
		sf	(_defer-_q,a1)
		bra	.queue
.two		moveq	#0,d2			;the game's choice: the other of the two
		cmp.l	(a0),d0
		bne	.a
		moveq	#1,d2
.a		st	(_defer-_q,a1)
.queue		move.w	d1,(a1)
		lsl.w	#2,d1
		move.l	(_cops-_bufs,a0,d1.w),(cop1lc+_custom)
		move.l	($101c).w,(_qvbl-_q,a1)
		move.l	d0,($1010).w
		lsl.w	#2,d2
		move.l	(a0,d2.w),d0
		move.l	d0,($100c).w
		move.l	d0,($1014).w
		move.l	d0,(_next-_q,a1)
		tst.b	(_defer-_q,a1)
		bne	.done
		move.l	d0,a0			;start the clear (the blitter is idle
		bsr	_bwait			;after the frame's last blit)
		jsr	$44402
		sf	(_drawn-_q,a1)
.done		movem.l	(a7)+,d0-d2/a0-a1
		rts

_wait3		movem.l	d0/a0,-(a7)
		lea	_defer(pc),a0
		tst.b	(a0)
		beq	.pace
.vbl		move.l	($101c).w,d0		;two screens: the vertical blank first
		cmp.l	_qvbl(pc),d0
		beq	.vbl
.pace		bsr	_pacewait
		tst.b	(a0)			;two screens, or a blit into the buffer
		bne	.clear			;since the swap: clear after the wait, as
		tst.b	(_drawn-_defer,a0)	;the game does (it skips the clear when
		beq	.wait			;$1206 is set, and fills the screen)
.clear		sf	(a0)
		tst.w	($1206).w
		bne	.wait
		jsr	$443fe
.wait		bsr	_bwait			;the clear done before the frame draws
		movem.l	(a7)+,d0/a0
		rts

; the blit set-ups of the copy, clear, fill and bob routines: wait for the blitter
; first and note the blit; _swap3 resets the note when it starts the clear
_bwg1		move.l	a1,-(a7)
		lea	_drawn(pc),a1
		st	(a1)
		move.l	(a7)+,a1
		bra	_bw1
_bwg2		move.l	a1,-(a7)
		lea	_drawn(pc),a1
		st	(a1)
		move.l	(a7)+,a1
		bra	_bw2
_copyg		bsr	_bwait			;$44a2e: copy a screen with the CPU
		move.l	#8000,d0
		rts

; The flight scene's loop ($4c088-$4c0bc), from its test whether to go on. When it ends,
; the next scene sets up the screens itself, but may first use $1014 and $6e7ae: wait for
; the clear and leave it the game's two screens.
_ftail		tst.w	($763a).w
		bne	.end
		tst.w	($11ae).w
		beq	.loop
		move.w	($11ac).w,d0
		bne	.end
		move.w	($11b0).w,d0
		cmp.b	#70,d0
		bne	.end
		clr.w	($11ae).w
.loop		jmp	$4c088
.end		movem.l	d0-d1,-(a7)
		bsr	_bwait
		move.l	($100c).w,d0
		cmp.l	#$6e7ae,d0
		bne	.ok
		move.l	#$5edae,d0		;the other of the two
		cmp.l	($1010).w,d0
		bne	.set
		move.l	#$66aae,d0
.set		move.l	d0,($100c).w
		move.l	d0,($1014).w
.ok		movem.l	(a7)+,d0-d1
		rts

_fillg		lea	_drawn(pc),a0		;$44476: fill the screen in colour d0
		st	(a0)
		move.l	($100c).w,a0
		move.w	d0,d5
		rts

_bufs		dc.l	$5edae,$66aae,$6e7ae	;the two screens and the scenes' background
_cops		dc.l	$5acbe,$5ace2,$5ad06	;buffer, with the game's copper lists
_q		dc.w	0			;the screen last queued (index)
_qvbl		dc.l	0			;$101c when it was queued
_next		dc.l	0			;the buffer handed to the next frame
_defer		dc.b	0			;clear after the vertical blank (_wait3)
_drawn		dc.b	0			;a blit since the clear started
	EVEN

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

