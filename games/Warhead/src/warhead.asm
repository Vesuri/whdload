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
;		- with CUSTOM1 on a 68020 or better flight keeps 25 ticks per second
;		  when frames are slow: a tick that is due runs its game part only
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
	IFD	VERIFY
_expmem		dc.l	$111000			;ws_ExpMem: the test build's state copies
	ELSE
_expmem		dc.l	-$11000			;ws_ExpMem, optional: the renderer's code
	ENDC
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
		dc.b	"Version 2.0b (11.12.2026)",0
		dc.b	"$VER: Warhead.Slave 2.0b (11.12.2026)",0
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
		lea	_pl020,a0		;and the code that changes itself
		lea	0,a1
		move.l	_resload,a2
		jsr	(resload_Patch,a2)

		move.l	_custom1(pc),d0		;and with Enhanced framerate the pace
		beq	.2
		lea	_plfast,a0
		lea	0,a1
		move.l	_resload,a2
		jsr	(resload_Patch,a2)
		bsr	_reloc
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

	;68020 or better
_pl020		PL_START
		PL_PSS	$46b78-$ab2,_hline,2	;a HUD line's case: a jump, not a branch
		PL_S	$46b80-$ab2,8		;it rewrites before taking it (cached
		PL_PS	$46bb2-$ab2,_hline2	;stale with the caches on)
		PL_W	$46bba-$ab2,$4ed0	;jmp (a0)
		PL_W	$46bbc-$ab2,$4e71	;nop
		PL_PSS	$5ba72-$ab2,_txtc,2	;the text's colour: two branch words it
		PL_PSS	$5b926-$ab2,_txtc,2	;rewrites ($5bb08, $5bb3a), then the caches
		PL_END				;flushed

; a1 the colour's table, d0 the colour * 2: the second branch word, then the caches flushed
; (stale, the text drew in an earlier string's colour: GAME CONTROL's menu red with yellow
; flecks with the caches on)
_txtc		move.w	(0,a1,d0.w),$5bb3a
		cmp.w	_tcol(pc),d0		;(only when the colour changed)
		beq	.x
		movem.l	d0-d1/a0-a2,-(a7)
		lea	_tcol(pc),a0
		move.w	d0,(a0)
		move.l	(_resload),a2
		jsr	(resload_FlushCache,a2)
		movem.l	(a7)+,d0-d1/a0-a2
.x		rts
_tcol		dc.w	-1			;the colour the caches last saw

	;68020 or better, Enhanced framerate
_plfast		PL_START
		PL_P	$5af5a-$ab2,_vbl1	;set the swap flag, wait for the VBL
		PL_P	$5af66-$ab2,_pace	;every scene frame's wait after its swap
		PL_PS	$4c102-$ab2,_wait3	;flight: three screens, the clear started at the swap
		PL_S	$4c118-$ab2,$4c12a-$4c118 ;... instead of after the wait
		PL_PS	$4c158-$ab2,_swap3
		PL_PSS	$4c0ec-$ab2,_t4ad70,2	;an undrawn tick: no stars to camera space
		PL_P	$47628-$ab2,_fsort	;the faces sorted by a merge sort
		PL_P	$47494-$ab2,_cull	;the faces culled in registers
		PL_P	$5c58a-$ab2,_delay8	;a sound restart's wait: 8 lines
		PL_P	$47172-$ab2,_rot	;the rotation's matrix read from the slave
		PL_PS	$46458-$ab2,_rpoly	;the boxes of what a flight frame draws
		PL_PSS	$46d62-$ab2,_rdisc,2
		PL_PS	$443b6-$ab2,_bwg1	;the blits that set up without waiting first
		PL_PS	$44402-$ab2,_bwg1	;wait (the clear may still run), and note
		PL_PS	$44442-$ab2,_bwg1	;that the frame drew before its wait
		PL_PS	$44662-$ab2,_bwg2
		PL_PS	$44710-$ab2,_bwg2
		PL_PS	$44476-$ab2,_fillg
		PL_PS	$44a2e-$ab2,_copyg	;the CPU's screen copy: wait for the clear too
		PL_P	$4c088-$ab2,_floop	;the flight scene's loop: a fixed 25 Hz tick
		PL_PSS	$44560-$ab2,_sk44560,2	;drawing a tick that is not drawn skips:
		PL_PSS	$5ba8e-$ab2,_sk5ba8e,2	;bobs, text, HUD lines and points, the
		PL_PS	$5ba56-$ab2,_sk5ba56	;target box, the screen fill
		PL_PSS	$46b50-$ab2,_sk46b50,2
		PL_PS	$46912-$ab2,_sk46912
		PL_PSS	$46964-$ab2,_sk46964,2
		PL_PS	$4ced8-$ab2,_sk4ced8
		PL_PS	$465e6-$ab2,_clip	;a polygon on the screen: no clipping
		PL_PS	$5c60a-$ab2,_snd0a	;a render pass starts no sound
		PL_PS	$5c694-$ab2,_snd0b
		PL_PS	$5c6f6-$ab2,_snd1a
		PL_PS	$5c780-$ab2,_snd1b
		PL_PS	$5c7e2-$ab2,_snd2a
		PL_PS	$5c86c-$ab2,_snd2b
		PL_PS	$5c8ce-$ab2,_snd3a
		PL_PS	$5c958-$ab2,_snd3b
		PL_PSS	$4f02a-$ab2,_seqd,4	;the docking and game over sequences draw
		PL_PS	$4eefe-$ab2,_seqg	;their own frames
		PL_PS	$4ec10-$ab2,_vwait	;the ship title and GAME CONTROL: a frame
		PL_PS	$49108-$ab2,_vwait	;a field (not paced to 25)
		PL_PS	$4ec16-$ab2,_ttclr	;the ship title: its stars erased, not
		PL_PS	$4ec28-$ab2,_ttdraw	;the whole picture copied; their steps
		PL_PSS	$4ec46-$ab2,_ttstep,2	;by the fields gone by
		PL_PSS	$4910e-$ab2,_gcclr,10	;GAME CONTROL: the pointer's rows copied
		PL_PSS	$4911e-$ab2,_gcdraw,10	;back, not the whole picture
		PL_P	$4aa72-$ab2,_launch	;the launch from the dock
		PL_PSS	$4aa26-$ab2,_dock,2	;the docked view
		PL_P	$4c2f6-$ab2,_tloop	;the tactical view's loop: a fixed 25 Hz tick
		PL_PS	$4c4b2-$ab2,_wait3t	;... its frame wait
		PL_P	$4c340-$ab2,_mloop	;the long-range view's loop, the same
		PL_PS	$4c5fa-$ab2,_wait3m
		PL_PSS	$4b758-$ab2,_dcent,2	;the technical catalog (D): as GAME
		PL_PS	$4b766-$ab2,_vwait	;CONTROL, a frame a field, the
		PL_PSS	$4b76c-$ab2,_gcclr,10	;pointer's rows put back from the
		PL_PSS	$4b77c-$ab2,_dcdraw,2	;picture
		PL_PSS	$4b832-$ab2,_tsent,2	;an item's tech sheet: left on a click
		PL_PS	$4bf54-$ab2,_tsbtn	;after the one that opened it
		PL_PSS	$4b846-$ab2,_tsset,2	;the tech sheet's frames: what the last
		PL_P	$4be6c-$ab2,_tsfr	;one drew put back from the picture, a
		PL_PSS	$4be72-$ab2,_chput,10	;halfway frame between the opening's
		PL_PS	$4bee2-$ab2,_chswap	;turning steps
		PL_P	$4bef0-$ab2,_tsst
		PL_PSS	$4bef6-$ab2,_chput,10
		PL_PS	$4bf3c-$ab2,_chswap
		PL_PSS	$49df2-$ab2,_chent,2	;the solar system chart (S): only what
		PL_PS	$4a7b6-$ab2,_planets	;the planets' tables: d7 cleared first
		PL_PSS	$4a406-$ab2,_chput,10	;its last frame drew into a buffer put
		PL_PS	$4a542-$ab2,_chswap
		PL_PS	$4a400-$ab2,_chfr	;and a frame between its ticks
		PL_PSS	$4a46e-$ab2,_chmk,2	;the blinking mark, as the tick decides
		PL_PSS	$4a4f0-$ab2,_chrot,6	;the dots turned and projected only when
		PL_PSS	$4a504-$ab2,_chproj,2	;the view or the planets changed
		PL_PSS	$49e28-$ab2,_chorb,6
		PL_PSS	$4959e-$ab2,_gment,4	;the galaxy map (N): as the chart
		PL_PSS	$4987e-$ab2,_chsel,2
		PL_PS	$49aa6-$ab2,_gmfr
		PL_PSS	$49aac-$ab2,_chput,10
		PL_PSS	$49b3a-$ab2,_chmk,2
		PL_PSS	$49bbc-$ab2,_chrot,6
		PL_PSS	$49bd0-$ab2,_gmproj,2
		PL_PS	$49bdc-$ab2,_chswap	;back from its picture, not the whole
		PL_PSS	$4a550-$ab2,_chsel,2	;picture (again when it writes there)
		PL_NOP	$4c5dc-$ab2,4		;... its tick: the grid's points not rotated
		PL_NOP	$4c5f0-$ab2,4		;and projected (only its frames draw them)
		PL_END

; The ship title ($4eb88, program offset $47fcc) and GAME CONTROL ($49108) copy their whole
; picture ($6e7ae, 32000 bytes) into the back buffer every frame ($443b2) and draw a little
; on it: the title its stars (single pixels where the picture is black, $476c2), GAME
; CONTROL the pointer (a 19-row bob, $493e8). The blitter takes about a field for the copy,
; so they ran at 25 frames a second. With ExpMem each of the two screens keeps what it drew
; and puts back only that from the picture (a buffer's first frame, or after more than 4
; fields without one, copies it all). The title's stars step 10 a field, not 20 a frame.
TLIST		= CODEOFF+$3600			;per screen: the count, then x and y
TMAX		= 120

_bufidx		moveq	#0,d0			;d0 0 or 1: the back buffer; mi neither
		cmp.l	#$5edae,($100c).w
		beq	.x
		moveq	#1,d0
		cmp.l	#$66aae,($100c).w
		beq	.x
		moveq	#-1,d0
.x		tst.w	d0
		rts

; d0 the buffer, a0 its screen's last frame field and valid bits: ne when the buffer
; holds the picture and what its list says, eq when it is to be copied whole (and is valid
; from then on); the bits cleared after a gap
_bufok		move.l	d1,-(a7)
		move.l	($101c).w,d1
		sub.l	(a0),d1
		add.l	d1,(a0)
		cmp.l	#4,d1
		bls	.1
		clr.w	(4,a0)
.1		movem.l	(a7)+,d1		;(flags not changed)
		bset	d0,(5,a0)		;eq: it was clear
		rts

; ne when there is ExpMem, d0 kept: the routines it replaces keep d0's upper word, and the
; game's code after them divides d0 by .w (the catalog's click, $4b78e)
EXPT		macro
		move.l	d0,-(a7)
		move.l	_expmem(pc),d0
		movem.l	(a7)+,d0		;(flags not changed)
		endm

_ttclr		EXPT

		beq	.full
		movem.l	d0-d3/a0-a4,-(a7)
		bsr	_bufidx
		bmi	.f
		lea	_tlast(pc),a0
		bsr	_bufok
		beq	.f			;not valid: copy it all
		move.l	_expmem(pc),a0
		add.l	#TLIST,a0
		tst.w	d0
		beq	.b0
		lea	(TMAX*4+2,a0),a0
.b0		move.l	($100c).w,a1
		lea	$6e7ae,a2
		move.w	(a0)+,d3
		subq.w	#1,d3
		bmi	.done
.l		move.w	(a0)+,d0
		move.w	(a0)+,d1
		lsr.w	#3,d0
		and.w	#-2,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d2,d1
		add.w	d1,d0			;the star's word
		lea	(a2,d0.w),a3
		lea	(a1,d0.w),a4
		move.w	(a3),(a4)
		move.w	(8000,a3),(8000,a4)
		move.w	(16000,a3),(16000,a4)
		move.w	(24000,a3),(24000,a4)
		dbf	d3,.l
.done		movem.l	(a7)+,d0-d3/a0-a4
		rts
.f		movem.l	(a7)+,d0-d3/a0-a4
.full		jmp	$443b2

_ttdraw		jsr	$476c2
		move.l	_expmem(pc),d0
		beq	.x
		movem.l	d0-d4/a0-a3,-(a7)
		bsr	_bufidx
		bmi	.out
		move.l	_expmem(pc),a0
		add.l	#TLIST,a0
		tst.w	d0
		beq	.b0
		lea	(TMAX*4+2,a0),a0
.b0		move.l	a0,a1
		clr.w	(a0)+
		move.w	($11aa).w,d1
		cmp.w	#TMAX,d1
		bls	.n
		lea	_tvalid(pc),a2		;too many to keep: copy it all next time
		move.w	(a2),d2
		bclr	d0,d2
		move.w	d2,(a2)
		bra	.out
.n		lea	$52ea,a2
		lea	$5542,a3
		moveq	#0,d4
		subq.w	#1,d1
		bmi	.out
.l		move.w	(a2)+,d2
		move.w	(a3)+,d3
		cmp.w	#319,d2			;as $476c2: on the screen
		bhi	.s
		cmp.w	#199,d3
		bhi	.s
		move.w	d2,(a0)+
		move.w	d3,(a0)+
		addq.w	#1,d4
.s		dbf	d1,.l
		move.w	d4,(a1)
.out		movem.l	(a7)+,d0-d4/a0-a3
.x		rts

_ttstep		movem.l	d0/a0,-(a7)		;d1 += 10 a field gone by
		lea	_tstep(pc),a0
		move.l	($101c).w,d0
		sub.l	(a0),d0
		add.l	d0,(a0)
		cmp.l	#4,d0
		bls	.1
		moveq	#2,d0
.1		add.w	d0,d0
		add.w	d0,d1
		lsl.w	#2,d0
		add.w	d0,d1
		movem.l	(a7)+,d0/a0
		cmp.w	#3500,d1
		rts

GROWS0		= 10				;the pointer's rows: y-10 to y+12
GROWS1		= 12
_gcclr		EXPT
		beq	.full
		movem.l	d0-d2/a0-a2,-(a7)
		bsr	_bufidx
		bmi	.f
		lea	_glast(pc),a0
		bsr	_bufok
		beq	.f
		add.w	d0,d0
		lea	_gy(pc),a0
		move.w	(a0,d0.w),d0		;y the pointer was drawn at
		move.w	d0,d1
		sub.w	#GROWS0,d0
		bpl	.1
		moveq	#0,d0
.1		add.w	#GROWS1,d1
		cmp.w	#200,d1
		bls	.2
		move.w	#200,d1
.2		sub.w	d0,d1			;rows
		move.w	d0,d2
		lsl.w	#5,d0
		lsl.w	#3,d2
		add.w	d2,d0			;y0 * 40
		move.l	($100c).w,a1
		lea	$6e7ae,a0
		add.w	d0,a0
		add.w	d0,a1
		move.w	d1,d0
		lsl.w	#3,d1
		add.w	d0,d0
		add.w	d0,d1			;rows * 10 longs
		subq.w	#1,d1
		bmi	.done
.l		move.l	(a0),(a1)
		move.l	(8000,a0),(8000,a1)
		move.l	(16000,a0),(16000,a1)
		move.l	(24000,a0),(24000,a1)
		addq.l	#4,a0
		addq.l	#4,a1
		dbf	d1,.l
.done		movem.l	(a7)+,d0-d2/a0-a2
		rts
.f		movem.l	(a7)+,d0-d2/a0-a2
.full		jsr	$443b2
		bra	_bwait

_gcdraw		jsr	$493e8			;(waits for its blit)
		movem.l	d0/a0,-(a7)
		bsr	_bufidx
		bmi	.x
		add.w	d0,d0
		lea	_gy(pc),a0
		move.w	($1056).w,(a0,d0.w)
.x		movem.l	(a7)+,d0/a0
		rts

; The technical catalog's loop ($4b766, program offset $4acb4) has GAME CONTROL's shape: its
; picture ($6e7ae) copied whole every frame and the pointer drawn on it; the same patches,
; its lists given up when it builds its picture ($4b758)
_dcent		move.l	a0,-(a7)
		lea	_gvalid(pc),a0
		clr.w	(a0)
		move.l	(a7)+,a0
		move.l	#$66aae,($100c).w
		rts
_dcdraw		bsr	_gcdraw			;$4b77c: the pointer
		tst.w	($1048).w		;(the button, for the beq after)
		rts

; An item's tech sheet ($4b832) goes back on the mouse button ($4bf54); the catalog's
; frames now come a field apart and open it earlier in the click, so it would see the
; same click and close at once: it waits for the button to be up first
_tsent		move.l	a0,-(a7)		;$4b832
		lea	_tsrel(pc),a0
		sf	(a0)
		move.l	(a7)+,a0
		jsr	$4b846
		jmp	$4bf4a
_tsbtn		tst.w	($1048).w		;$4bf54: tst.w $1048, bne.s $4bf60
		beq	.up
		btst	#0,_tsrel(pc)
		beq	.x			;the click that opened it
		addq.l	#4,a7			;$4bf60: rts
		rts
.up		move.l	a0,-(a7)
		lea	_tsrel(pc),a0
		st	(a0)
		move.l	(a7)+,a0
.x		rts
_tsrel		dc.b	0,0

; The tech sheet ($4b846, program offset $4ad94) builds its picture ($6e7ae), then opens
; with 32 frames ($4be6c) turning the object a step each from its first pose to its last,
; typing the sheet's text into the picture between them; then frames of the still object
; ($4bef0). Each frame copied the whole picture with the blitter (about a field on the
; a1200: 17 frames a second). With ExpMem each puts back from the picture only what its
; last frame drew into that buffer (_chput, as the chart); text or bobs drawn into the
; picture added to both lists (_pinch, _pinbob). Each frame turns the object 4 degrees
; ($4700e on its matrix $1178) and the opening's a step of 32 towards its last pose: those
; stay at 25 a second, each after a frame halfway from the last one's pose when that can be
; shown before it is due (timed by the beam: the last frame's time).
_tsset		bsr	_pinval0		;$4b846: the picture built again
		move.l	a0,($7650).w
		move.w	(12,a0),d0
		rts
_tsfr		move.l	a0,-(a7)		;$4be6c: an opening frame
		lea	_tsop(pc),a0
		st	(a0)
		move.l	(a7)+,a0
		bsr	_tshalf
		jmp	$4be72
_tsst		move.l	a0,-(a7)		;$4bef0: a frame of the still object
		lea	_tsop(pc),a0
		sf	(a0)
		move.l	(a7)+,a0
		bsr	_tshalf
		jmp	$4bef6

; Before a tech sheet frame: a frame halfway from the last one's pose when it can be shown
; before this one is due (the object turned 2 degrees from the last instead of 4, on a copy
; of its matrix; in the opening its angles half a step back), then the pace
_tshalf		EXPT
		beq	.pace
		movem.l	d0-d2/a0-a1,-(a7)
		bsr	_tnow
		move.l	d0,d2
		sub.l	_tslast(pc),d0
		cmp.l	#4,d0
		bhi	.nohalf
		mulu	#313,d0			;now, in lines from the last frame's field
		add.w	d1,d0
		sub.l	_tsf0(pc),d2		;the last frame took (lines)
		mulu	#313,d2
		add.w	d1,d2
		sub.w	_tsl0(pc),d2
		cmp.w	#313,d0			;a halfway frame starts once that is shown
		bhs	.st
		move.w	#313,d0
.st		add.w	d2,d0
		cmp.w	#2*313-8,d0		;and has to be shown before the next one
		bhi	.nohalf
		bsr	_vwait			;the last frame shown
		bsr	_chput
		moveq	#0,d0
		move.w	d0,($1166).w
		move.w	d0,($1168).w
		move.w	d0,($116a).w
		lea	$4be60,a0		;the pose
		lea	($116c).w,a1
		moveq	#2,d2
.h		move.w	(a0),d0
		btst	#0,_tsop(pc)
		beq	.h1
		move.w	(6,a0),d1		;the opening's: half a step back
		asr.w	#1,d1
		sub.w	d1,d0
.h1		move.w	d0,(a1)+
		addq.l	#2,a0
		dbf	d2,.h
		movem.l	d3-d7/a2-a6,-(a7)
		lea	_tsmat(pc),a1		;the matrix kept
		lea	$1178,a0
		moveq	#8,d2
.k		move.w	(a0)+,(a1)+
		dbf	d2,.k
		move.w	($110a).w,(a1)+
		move.w	($111e).w,(a1)+
		lea	$1178,a0
		moveq	#2,d0
		jsr	$4700e
		jsr	$47838
		bsr	_rstop
		jsr	$5ad2a
		jsr	$5b110
		lea	_tsmat(pc),a1
		lea	$1178,a0
		moveq	#8,d2
.b		move.w	(a1)+,(a0)+
		dbf	d2,.b
		move.w	(a1)+,($110a).w
		move.w	(a1)+,($111e).w
		movem.l	(a7)+,d3-d7/a2-a6
.nohalf		movem.l	(a7)+,d0-d2/a0-a1
		jsr	$5af66			;two fields after the last frame
		move.l	a0,-(a7)
		lea	_tslast(pc),a0
		move.l	($101c).w,(a0)
		movem.l	d0-d1,-(a7)
		bsr	_tnow
		move.l	d0,(_tsf0-_tslast,a0)
		move.w	d1,(_tsl0-_tslast,a0)
		movem.l	(a7)+,d0-d1
		move.l	(a7)+,a0
		rts
.pace		jmp	$5af66
_tsmat		ds.w	11
_tsop		dc.b	0,0			;the opening's frames
_tslast		dc.l	-100			;the last step's field
_tsf0		dc.l	0			;... its frame's start: field, line
_tsl0		dc.w	0

; d0 the field ($101c), d1 the beam's line in it
_tnow		move.l	($101c).w,d0
		move.l	(vposr+_custom),d1
		cmp.l	($101c).w,d0
		bne	_tnow
		lsr.l	#8,d1
		and.w	#$1ff,d1
		rts

; the docked, chart and tech sheet lists given up (the picture built again)
_pinval0	move.l	a0,-(a7)
		lea	_rvalid(pc),a0
		clr.w	(a0)
		move.l	(a7)+,a0
		rts

; A character (_pinch) or bob (_pinbob: d0 x, d1 y, a0 the bob) drawn into the picture
; ($6e7ae): its area added to both buffers' lists, which their next frames put back from
; the picture (a list full: that buffer's picture copied whole)
_pinch		cmp.l	#$6e7ae,($100c).w
		bne	_pinx
		move.l	a2,-(a7)
		lea	_recch(pc),a2
		bra	_pin2
_pinbob		cmp.l	#$6e7ae,($100c).w
		bne	_pinx
		move.l	a2,-(a7)
		lea	_recbob(pc),a2
_pin2		movem.l	d2/a1/a3,-(a7)
		lea	_rlist(pc),a1
		move.l	(a1),-(a7)		;what a frame may be recording
		move.w	(_rmax-_rlist,a1),-(a7)
		move.b	(_rfull-_rlist,a1),d2
		move.l	_expmem(pc),a3
		add.l	#RLIST,a3
		move.l	a3,(a1)
		move.w	#RMAX,(_rmax-_rlist,a1)
		sf	(_rfull-_rlist,a1)
		jsr	(a2)
		tst.b	(_rfull-_rlist,a1)
		beq	.1
		st	(_rfulls-_rlist,a1)
.1		lea	(RMAX*6+2,a3),a3
		move.l	a3,(a1)
		sf	(_rfull-_rlist,a1)
		jsr	(a2)
		tst.b	(_rfull-_rlist,a1)
		beq	.2
		st	(_rfulls+1-_rlist,a1)
.2		move.b	d2,(_rfull-_rlist,a1)
		move.w	(a7)+,(_rmax-_rlist,a1)
		move.l	(a7)+,(a1)
		movem.l	(a7)+,d2/a1/a3
		move.l	(a7)+,a2
_pinx		rts

_vwait		tst.w	($102e).w		;the last swap shown
		bne	_vwait
		rts

; The launch from the dock ($4aa72-$4abd2, program offset $43eb6): 61 frames of the
; ship's nose rising 1 row a frame over the dock picture, then 30 of the gantry falling
; away (4 rows a frame, cut 8) and the nose rising 8, each frame the picture copied by the
; blitter (or cleared and copied by the CPU), the frame's logic ($4acbc), stars and
; headup; at about 25, then 17 frames a second (13 on the A500). With ExpMem the frames'
; logic runs as a tick every 2 fields (91 as before, each counted in $74b2 once), each
; tick followed by a frame halfway from the last tick's (the stars' orientation halved,
; the gantry and nose half a step: 2 and 4 rows) and one of its own; the picture copied
; by the CPU (a quarter of the blitter's time on the a1200). A tick behind with the next
; one due: the frames left out (3 at most in a row).
	CNOP	0,4
_lfc		dc.l	0			;launch frames (tools/warhead.py lfps)
_launch		EXPT
		bne	.go
		jsr	$48510			;as before
		move.w	#60,d7
		jmp	$4aa7a
.go		jsr	$48510
		bsr	_nbuild
		moveq	#1,d0
		moveq	#61,d1
		bsr	_lphase
		jsr	$5e85e
		lea	_rn(pc),a0
		move.l	#$00c800c8,(a0)		;the gantry in all 200 rows of both
		moveq	#2,d0
		moveq	#30,d1
		bsr	_lphase
		bsr	_rinval
		jmp	$4abd2

; d0 the phase (1, 2), d1 its ticks
_lphase		lea	_lmode(pc),a0
		move.w	d0,(a0)
		move.w	d1,(_ln-_lmode,a0)
		clr.w	(_lk-_lmode,a0)
		sf	(_lskip-_lmode,a0)
		move.l	($101c).w,(_ltn-_lmode,a0)
.loop		lea	_lmode(pc),a0
		move.l	($101c).w,d2		;the tick when it is due
		sub.l	(_ltn-_lmode,a0),d2
		bmi	.loop
		cmp.l	#8,d2
		ble	.t
		move.l	($101c).w,(_ltn-_lmode,a0)	;far behind (paused)
.t		bsr	_ltick
		lea	_lmode(pc),a0
		addq.l	#2,(_ltn-_lmode,a0)
		move.w	(_lk-_lmode,a0),d2
		cmp.w	(_ln-_lmode,a0),d2
		beq	.last
		move.l	($101c).w,d2
		sub.l	(_ltn-_lmode,a0),d2
		bmi	.fr
		cmp.b	#3,(_lskip-_lmode,a0)	;behind: no frames for this tick
		bhs	.fr
		addq.b	#1,(_lskip-_lmode,a0)
		addq.l	#1,($74b2).w
		bra	.loop
.fr		sf	(_lskip-_lmode,a0)
		move.w	(_lk-_lmode,a0),d0	;halfway from the last tick's
		add.w	d0,d0
		subq.w	#3,d0			;h = 2 * (k - 1) - 1
		bmi	.ex
		moveq	#1,d1
		bsr	_lframe
		lea	_lmode(pc),a0
		move.l	($101c).w,d2
		sub.l	(_ltn-_lmode,a0),d2
		bmi	.ex
		addq.l	#1,($74b2).w		;the next tick due: not its own
		bra	.loop
.ex		bsr	.own
		bra	.loop
.last		bsr	.own
		rts
.own		move.w	_lk(pc),d0		;the tick's own: h = 2 * (k - 1)
		subq.w	#1,d0
		add.w	d0,d0
		moveq	#0,d1
		bra	_lframe

_ltick		lea	$6b6e,a0		;the orientation before the tick
		lea	_lprev(pc),a1
		moveq	#9-1,d0
.c		move.w	(a0)+,(a1)+
		dbf	d0,.c
		move.w	_lmode(pc),d0
		cmp.w	#1,d0
		bne	.ns
		move.w	_lk(pc),d0
		cmp.w	#30,d0			;as at d7 = 30
		bne	.ns
		jsr	$5e83c
.ns		jsr	$4acbc
		lea	_lk(pc),a0
		addq.w	#1,(a0)
		rts

; d0 h (half steps), d1 ne: halfway (a render pass, not counted)
_lframe		lea	_lfc(pc),a0
		addq.l	#1,(a0)
		lea	_lh(pc),a0
		move.w	d0,(a0)
		move.b	d1,(_lhalf-_lh,a0)
		bsr	_vwait			;the last swap shown
		move.w	_lmode(pc),d0
		cmp.w	#1,d0
		bne	.p2
		bsr	_rput			;the dock picture
		move.w	_lh(pc),d1		;the nose at 270 - k
		addq.w	#1,d1
		lsr.w	#1,d1
		move.w	#270,d0
		sub.w	d1,d0
		bra	.bob
.p2		bsr	_p2put			;the gantry and the nose
		bra	.dp
.bob		move.w	d0,d1
		moveq	#0,d0
		lea	$322f6,a0
		jsr	$44560
		bsr	_bwait
.dp		move.b	_lhalf(pc),d0
		lea	$6b6e,a0
		moveq	#0,d1			;no $4fe80
		bra	_dpres

; the frame's matrix, stars, headup and swap: d0 ne halfway (a render pass with the
; orientation halved from _lprev and (a0)), d1 ne with $4fe80
_dpres		lea	_dflags(pc),a1
		move.b	d0,(a1)+
		move.b	d1,(a1)
		tst.b	d0
		beq	.own
		bsr	_rbegin
		move.l	a0,a1			;the orientation halfway
		lea	_lprev(pc),a0
		lea	_lavg(pc),a2
		moveq	#9-1,d1
.av		move.w	(a0)+,d0
		ext.l	d0
		move.w	(a1)+,d2
		ext.l	d2
		add.l	d2,d0
		asr.l	#1,d0
		move.w	d0,(a2)+
		dbf	d1,.av
		lea	_lavg(pc),a0
.own		lea	$1178,a1
		jsr	$4ad40
		jsr	$4ad70
		jsr	$4ad5c
		jsr	$5923c
		jsr	$5939e
		move.b	_dflags+1(pc),d0
		beq	.n4
		jsr	$4fe80
.n4		move.b	_dflags(pc),d0
		beq	.sw
		bsr	_rend
		bsr	_rstop
		jsr	$5ad3e			;the swap, no frame counted
		jmp	$5b110
.sw		bsr	_rstop
		jsr	$5ad2a
		jmp	$5b110
_dflags		dc.b	0,0

; The tactical view's loop ($4c2f6-$4c322: its pass $4c46e, the keys $484ec: C the next
; object, T back; $4851e): a pass as the flight's, seen from another object, over the
; headup's picture ($6e7ae, copied whole by the blitter each frame, $443b2), at the 25 Hz
; pace and slower when its frames were (20 a second on the a1200). With ExpMem as the flight:
; ticks undrawn when due (the pass to its frame wait, then its game parts, _sktailt),
; frames as fast as they draw from the ticks' poses, halfway or the tick's own by the field
; they are shown in (_tframe), each putting back from the picture only what was drawn into
; its buffer (_rput, as the docked view), on the game's two screens.
; The long-range view's loop ($4c340-$4c3b0: its pass $4c54c, the keys: C, T to the
; tactical view, Z and X the range $74c0) the same way; its camera ($7b60, eased towards
; the ship's orientation each tick) halfway between the ticks' in a halfway frame.
_tloop		lea	_scene(pc),a0
		sf	(a0)
		move.l	_expmem(pc),d0
		bne	_vloop
		jsr	$4c46e
		jmp	$4c2fa
_mloop		lea	_scene(pc),a0
		st	(a0)
		move.l	_expmem(pc),d0
		bne	_vloop
		jsr	$4c54c
		jmp	$4c344
_vloop		bsr	_rinval			;the buffers' lists: not this scene's
		lea	_tnext(pc),a0
		move.l	($101c).w,(a0)
		sf	(_pvalid-_tnext,a0)
		sf	(_tdone-_tnext,a0)
		sf	(_nskip-_tnext,a0)
		clr.l	(_lastf-_tnext,a0)
.pass		lea	_tnext(pc),a0
		move.l	($101c).w,d1		;the frame for the field after the last
		move.l	(_lastf-_tnext,a0),d0	;one's, or the next
		addq.l	#1,d0
		move.l	d1,d2
		addq.l	#1,d2
		cmp.l	d2,d0
		bge	.f1
		move.l	d2,d0
.f1		addq.l	#1,d2			;one frame queued ahead at most
		cmp.l	d2,d0
		ble	.f2
.wf		cmp.l	($101c).w,d1
		beq	.wf
		bra	.pass
.f2		move.l	d1,d2			;far behind (a sequence in between)
		sub.l	(a0),d2
		cmp.l	#8,d2
		ble	.f3
		move.l	d1,(a0)
.f3		move.l	d0,d2			;the ticks due before the frame's field
		subq.l	#1,d2			;first, undrawn
		cmp.l	(a0),d2
		blt	.draw
		cmp.b	#3,(_nskip-_tnext,a0)
		bhs	.draw			;3 ticks without a frame: a frame first
		addq.b	#1,(_nskip-_tnext,a0)
		move.b	(_tdone-_tnext,a0),(_pvalid-_tnext,a0)
		bsr	_snap			;the poses before the tick
		st	(_tdone-_tnext,a0)
		addq.l	#2,(a0)
		st	(_skipp-_tnext,a0)
		btst	#0,_scene(pc)
		bne	.m
		jsr	$4c46e
		bra	.t
.m		lea	$7b60,a0		;the camera before the tick
		lea	_mprev(pc),a1
		moveq	#9-1,d0
.mc		move.w	(a0)+,(a1)+
		dbf	d0,.mc
		jsr	$4c54c
.t		lea	_skipp(pc),a0
		sf	(a0)
		sf	(_skip-_skipp,a0)
		jsr	$484ec			;the loop's keys, once a tick
		move.w	d0,d1
		asr.w	#8,d1
		cmp.b	#67,d1			;C: the next object
		bne	.k1
		jsr	$4c40c
		bra	.pass
.k1		cmp.b	#84,d0			;T: the other view
		beq	.back
		btst	#0,_scene(pc)
		beq	.k4
		cmp.b	#90,d0			;Z, X: the range
		bne	.k2
		move.w	($74c0).w,d1
		add.w	#400,d1
		cmp.w	#16000,d1
		ble	.k1s
		move.w	#16000,d1
		bra	.k1s
.k2		cmp.b	#88,d0
		bne	.k4
		move.w	($74c0).w,d1
		sub.w	#400,d1
		cmp.w	#1000,d1
		bgt	.k1s
		move.w	#1000,d1
.k1s		move.w	d1,($74c0).w
		bra	.pass
.k4		jsr	$4851e
		tst.w	($11ae).w
		beq	.pass
		bsr	_bwait
		rts
.back		bsr	_bwait
		btst	#0,_scene(pc)
		bne	.bt
		jmp	$4c324
.bt		jmp	$4c2f6
.draw		move.l	d0,(_lastf-_tnext,a0)
		sf	(_nskip-_tnext,a0)
		bsr	_tframe
		bra	.pass

; the tactical pass's frame wait ($4c4b2): an undrawn tick goes on with its game parts
_wait3t		btst	#0,_skipp(pc)
		bne	.skip
		jmp	$5af66
.skip		move.l	a0,-(a7)
		lea	_skip(pc),a0
		st	(a0)
		move.l	(a7)+,a0
		addq.l	#4,a7			;back to _tloop after them
_sktailt	tst.w	($1206).w		;$4c4ca-$4c54a without the drawing (the
		beq	.1			;picture, stars, objects, $5939e), the
		jsr	$4c1b8			;swap counting the tick
.1		jsr	$58e24
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$4fe80
		jsr	$5a9d2
		addq.l	#1,($74b2).w
		jsr	$5a9b8
		move.w	($11dc).w,d0		;the object seen from gone: the next
		asl.w	#2,d0
		lea	$682a,a0
		move.l	(a0,d0.w),d0
		bpl	.x
		jsr	$5946a
		jsr	$4c40c
.x		rts

; the long-range pass's frame wait ($4c5fa): an undrawn tick goes on with its game parts:
; $4c612-$4c6a6 without the drawing; $4c6a8 (the map's objects) counts the visible ones
; ($11d2) the target lock reads, so it runs, its drawing skipped
_wait3m		btst	#0,_skipp(pc)
		bne	.skip
		jmp	$5af66
.skip		move.l	a0,-(a7)
		lea	_skip(pc),a0
		st	(a0)
		move.l	(a7)+,a0
		addq.l	#4,a7
		jsr	$4c6a8
		move.w	($11dc).w,d0
		asl.w	#2,d0
		lea	$682a,a0
		move.l	(a0,d0.w),d0
		bpl	.1
		jsr	$5946a
		jmp	$4c40c
.1		jsr	$4c23a
		jsr	$4c7e6
		jsr	$4fe80
		jsr	$5a9d2
		addq.l	#1,($74b2).w
		jmp	$5a9b8

; a tactical or long-range frame for field d0, as _frame
_tframe		movem.l	d0-a6,-(a7)
		lea	_thalf(pc),a0
		sf	(a0)
		move.b	_pvalid(pc),d1
		beq	.exact
		cmp.l	_tnext(pc),d0
		bge	.exact
		st	(a0)
		bsr	_interp
		bsr	.fr
		bsr	_uninterp
		bra	.out
.exact		bsr	.fr
.out		movem.l	(a7)+,d0-a6
		rts
.fr		btst	#0,_scene(pc)
		bne	_mrframe
		bra	_trframe

_mrframe	tst.w	($74d2).w
		bne	.none
		lea	_drawn3(pc),a0
		addq.l	#1,(a0)
		bsr	_rbegin
		lea	$7b60,a5		;the camera, halfway in a halfway frame
		btst	#0,_thalf(pc)
		beq	.c
		lea	_mprev(pc),a0
		lea	_mavg(pc),a1
		moveq	#9-1,d1
.av		move.w	(a0)+,d0
		ext.l	d0
		move.w	(a5)+,d2
		ext.l	d2
		add.l	d2,d0
		asr.l	#1,d0
		move.w	d0,(a1)+
		dbf	d1,.av
		lea	_mavg(pc),a5
.c		moveq	#0,d0			;the presentation, $4c576-$4c5f4
		move.w	d0,($1166).w
		move.w	d0,($1168).w
		move.w	d0,($116a).w
		move.w	d0,($116c).w
		move.w	d0,($116e).w
		move.w	($74c0).w,($1170).w
		move.l	#$44da,($10fa).w
		move.l	#$4732,($10fe).w
		move.l	#$498a,($1102).w
		move.l	#$4be2,($10e6).w
		move.l	#$4e3a,($10ea).w
		move.l	#$5092,($10ee).w
		move.w	($11aa).w,($10e4).w
		move.l	a5,a0
		lea	$1178,a1
		jsr	$4ad40
		jsr	$47172
		move.l	#$52ea,($10f2).w
		move.l	#$5542,($10f6).w
		jsr	$47204
		jsr	$593ca
		bsr	_vwait
		bsr	_rput
		jsr	$4c6a8			;the drawing, $4c612-$4c68a
		jsr	$590c4
		jsr	$476c2
		lea	$7b60,a1		;the camera again (the calls above may
		btst	#0,_thalf(pc)		;change a5)
		beq	.c2
		lea	_mavg(pc),a1
.c2		move.l	($11d8).w,a0
		lea	$1178,a2
		jsr	$47268
		move.w	#1200,($1170).w
		move.w	#47,($76da).w
		move.w	#146,($76dc).w
		move.w	($11dc).w,d0
		asl.w	#2,d0
		lea	$682a,a0
		move.l	(a0,d0.w),d0
		bpl	.ins
		bsr	_rstop			;the object gone: the tick goes on
		bsr	_rend
		rts
.ins		move.l	d0,a0
		move.w	(12,a0),d0
		jsr	$47758
		jsr	$47838
		move.w	#160,($76da).w
		move.w	#100,($76dc).w
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$5939e
		jsr	$4fe80
		bsr	_rstop
		bsr	_rend
		jsr	$5ad3e
		jmp	$5b110
.none		rts

_scene		dc.b	0			;0 tactical, -1 long-range
_thalf		dc.b	0			;the frame is halfway
_mprev		ds.w	9			;the long-range camera before the tick
_mavg		ds.w	9

_trframe	tst.w	($74d2).w
		bne	.none
		lea	_drawn3(pc),a0
		addq.l	#1,(a0)
		bsr	_rbegin
		move.l	($11d8).w,a0		;the presentation, as the pass
		lea	$1178,a1
		jsr	$4ad40
		moveq	#0,d0
		move.w	d0,($1166).w
		move.w	d0,($1168).w
		move.w	d0,($116a).w
		move.w	d0,($116c).w
		move.w	d0,($116e).w
		move.w	d0,($1170).w
		jsr	$4ad70
		jsr	$593ca
		jsr	$47f56
		jsr	$47ee6
		bsr	_vwait			;the buffer no longer shown
		bsr	_rput			;the picture back where drawn; recording
		tst.w	($1206).w		;the drawing, $4c4ca-$4c522
		beq	.1
		jsr	$4c1b8
.1		move.w	#99-1,d0
		move.l	#$3a4e,a3
		move.l	#$3b16,a4
		jsr	$476d0
		moveq	#0,d2
		moveq	#0,d0
		moveq	#0,d1
		jsr	$46964
		jsr	$48142
		jsr	$58e24
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$5939e
		jsr	$4fe80
		bsr	_rstop
		bsr	_rend
		jsr	$5ad3e			;the swap, no tick counted
		jmp	$5b110
.none		rts

; The docked view's pass ($4aa26: its frame $4acf6, then the keys $484ec): with ExpMem the
; frame's logic ($4acbc) as a tick every 2 fields, each followed by a frame halfway from
; the last tick's orientation (the stars) and one of its own, each frame putting back from
; the picture only what was drawn into its buffer (_rput); before at 25 frames a second,
; the picture copied whole by the blitter (about a field).
_dock		EXPT
		bne	.go
		jsr	$4acf6
		jmp	$484ec
.go		lea	_dtn(pc),a0
		move.l	($101c).w,d2
		sub.l	(a0),d2
		cmp.l	#8,d2
		ble	.w
		move.l	($101c).w,(a0)		;the first pass, or after a gap
		sf	(_dpv-_dtn,a0)
		sf	(_dskip-_dtn,a0)
.w		move.l	($101c).w,d2		;the tick when it is due
		sub.l	(a0),d2
		bmi	.w
		move.l	($11d8).w,a1		;the orientation before the tick
		lea	_lprev(pc),a2
		moveq	#9-1,d0
.c		move.w	(a1)+,(a2)+
		dbf	d0,.c
		jsr	$4acbc
		lea	_dtn(pc),a0
		addq.l	#2,(a0)
		move.l	($101c).w,d2
		sub.l	(a0),d2
		bmi	.fr
		cmp.b	#3,(_dskip-_dtn,a0)	;behind: no frames for this tick
		bhs	.fr
		addq.b	#1,(_dskip-_dtn,a0)
		addq.l	#1,($74b2).w
		bra	.keys
.fr		sf	(_dskip-_dtn,a0)
		tst.b	(_dpv-_dtn,a0)
		beq	.own
		moveq	#1,d0			;halfway
		bsr	_dfr
		lea	_dtn(pc),a0
		move.l	($101c).w,d2
		sub.l	(a0),d2
		bmi	.own
		addq.l	#1,($74b2).w		;the next tick due: not its own
		bra	.keys
.own		moveq	#0,d0
		bsr	_dfr
.keys		lea	_dpv(pc),a0
		st	(a0)
		jmp	$484ec

_dfr		lea	_lfc(pc),a0
		addq.l	#1,(a0)
		move.l	d0,-(a7)
		bsr	_vwait
		bsr	_rput
		move.l	(a7)+,d0
		move.l	($11d8).w,a0
		moveq	#1,d1			;with $4fe80
		bra	_dpres

_dtn		dc.l	0			;$101c when the docked view's next tick is due
_dpv		dc.b	0			;the orientation before the tick kept
_dskip		dc.b	0			;ticks in a row without frames
	EVEN

; a0 from, a1 to, d0 rows: copied in the 4 planes (by the CPU)
_rows		movem.l	d0-d7/a0-a6,-(a7)
		moveq	#4-1,d7
.p		movem.l	a0-a1,-(a7)
		move.w	d0,-(a7)
		subq.w	#1,d0
		bmi	.e
.r		movem.l	(a0)+,d1-d6/a2-a5
		movem.l	d1-d6/a2-a5,(a1)
		lea	(40,a1),a1
		dbf	d0,.r
.e		move.w	(a7)+,d0
		movem.l	(a7)+,a0-a1
		lea	(8000,a0),a0
		lea	(8000,a1),a1
		dbf	d7,.p
		movem.l	(a7)+,d0-d7/a0-a6
		rts

; a1 to, d0 rows: cleared in the 4 planes
_clrrows	movem.l	d0-d7/a1-a6,-(a7)
		moveq	#0,d1
		moveq	#0,d2
		moveq	#0,d3
		moveq	#0,d4
		moveq	#0,d5
		moveq	#0,d6
		move.l	d1,a2
		move.l	d1,a3
		move.l	d1,a4
		move.l	d1,a5
		moveq	#4-1,d7
.p		move.l	a1,a6
		move.w	d0,-(a7)
		subq.w	#1,d0
		bmi	.e
.r		movem.l	d1-d6/a2-a5,(a6)
		lea	(40,a6),a6
		dbf	d0,.r
.e		move.w	(a7)+,d0
		lea	(8000,a1),a1
		dbf	d7,.p
		movem.l	(a7)+,d0-d7/a1-a6
		rts

_lmode		dc.w	0			;the launch's phase
_ln		dc.w	0			;its ticks
_lk		dc.w	0			;ticks run
_lh		dc.w	0			;the frame's position in half steps
_ltn		dc.l	0			;$101c when the next tick is due
_lskip		dc.b	0			;ticks in a row without frames
_lhalf		dc.b	0			;the frame is halfway
_lprev		ds.w	9			;the orientation before the tick
_lavg		ds.w	9			;halfway

_tstep		dc.l	0
_tlast		dc.l	0			;$101c at the title's last frame
_tvalid		dc.w	0			;its buffers' lists valid (bits 0, 1)
_glast		dc.l	0			;the same for GAME CONTROL
_gvalid		dc.w	0
_gy		dc.w	0,0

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

	CNOP	0,4
	IFD	VERIFY
_rlog		dcb.l	128,0			;render pass: ranges changed, their number,
_rnr		dc.l	0			;longs changed, picture longs different
_rdiffs		dc.l	0
_rpix		dc.l	0
_vpix		dc.l	0			;picture longs different with the game's clipping
_vsp		dc.l	0			;the stack pointer, the state copy (checks)
_va5		dc.l	0
_vnr		dc.l	0			;ranges logged
_vlog		dcb.l	128,0			;ranges found different: start, last long
_vtests		dc.l	0			;comparisons
_vbad		dc.l	0			;comparisons with a difference
_vdiffs		dc.l	0			;longs different, all comparisons
	ENDC
_drawn3		dc.l	0			;frames drawn (tools/warhead.py fps: the long
_swap3		movem.l	d0-d2/a0-a1,-(a7)	;before the jsr target at $4c158)
		lea	_drawn3(pc),a0
		addq.l	#1,(a0)
		tst.w	($766c).w		;the game's swap, its first part
		beq	.1
		jsr	$5b6c4
		clr.w	($766c).w
.1		btst	#0,_nofc(pc)		;a render frame: not a tick
		bne	.2
		addq.l	#1,($74b2).w
.2		move.l	($100c).w,d0		;X, the frame just drawn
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
		bne	_sw3two
		cmp.l	#8,d2
		bhi	_sw3two
_sw3vbl		move.l	($101c).w,d2		;the last frame queued is shown
		cmp.l	(_qvbl-_q,a1),d2
		beq	_sw3vbl
		moveq	#3,d2			;the third: neither X nor the one shown
		sub.w	d1,d2
		sub.w	(a1),d2
		sf	(_defer-_q,a1)
		bra	_sw3q
_sw3two		moveq	#0,d2			;the game's choice: the other of the two
		cmp.l	(a0),d0
		bne	.a
		moveq	#1,d2
.a		st	(_defer-_q,a1)
_sw3q		move.w	d1,(a1)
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
		lsr.w	#2,d2			;what it holds listed and little: the CPU
		lea	_fok(pc),a0		;clears that at its frame (_rclr, _fclr)
		tst.b	(a0,d2.w)
		beq	.fullc
		st	(_drawn-_q,a1)
		bra	.done
.fullc		move.l	d0,a0			;start the clear (the blitter is idle
		bsr	_bwait			;after the frame's last blit)
		jsr	$44402
		sf	(_drawn-_q,a1)
.done		movem.l	(a7)+,d0-d2/a0-a1
		rts

	IFD	FLOG
_flogp		dc.l	0
	ENDC

_wait3		movem.l	d0/a0,-(a7)
		lea	_skipp(pc),a0
		tst.b	(a0)
		beq	.draw
		st	(_skip-_skipp,a0)	;an undrawn tick: its game part only
		movem.l	(a7)+,d0/a0
		addq.l	#4,a7
		bra	_sktail
.draw		lea	_defer(pc),a0
		tst.b	(a0)
		beq	.pace
.vbl		move.l	($101c).w,d0		;two screens: the vertical blank first
		cmp.l	_qvbl(pc),d0
		beq	.vbl
.pace		bsr	_tickwait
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
	IFD	VERIFY
		bra	_verify
	ENDC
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
_floop		lea	_fok(pc),a0		;no buffer's list known
		clr.w	(a0)
		sf	(2,a0)

		lea	_tnext(pc),a0
		move.l	($101c).w,(a0)
		sf	(_pvalid-_tnext,a0)
		sf	(_tdone-_tnext,a0)
		sf	(_nskip-_tnext,a0)
		clr.l	(_lastf-_tnext,a0)
.pass		lea	_tnext(pc),a0
		bsr	_ifastq			;frames from the ticks' poses?
		beq	.classic
		move.l	($101c).w,d1		;yes: frames as fast as they draw, for the
		move.l	(_lastf-_tnext,a0),d0	;field after the last one's, or the next
		addq.l	#1,d0
		move.l	d1,d2
		addq.l	#1,d2
		cmp.l	d2,d0
		bge	.f1
		move.l	d2,d0
.f1		addq.l	#1,d2			;one frame queued ahead at most
		cmp.l	d2,d0
		ble	.f2
.wf		cmp.l	($101c).w,d1
		beq	.wf
		bra	.pass
.f2		move.l	d1,d2			;far behind (a sequence in between)
		sub.l	(a0),d2
		cmp.l	#8,d2
		ble	.f3
		move.l	d1,(a0)
.f3		move.l	d0,d2			;the ticks due before the frame's field
		subq.l	#1,d2			;first, undrawn
		cmp.l	(a0),d2
		blt	.draw
		cmp.b	#3,(_nskip-_tnext,a0)
		bhs	.draw			;3 ticks without a frame: a frame first
		addq.b	#1,(_nskip-_tnext,a0)
		move.b	(_tdone-_tnext,a0),(_pvalid-_tnext,a0)
		bsr	_snap			;the poses before the tick
		st	(_tdone-_tnext,a0)
		addq.l	#2,(a0)
		st	(_skipp-_tnext,a0)
		bra	.run
.draw		move.l	d0,(_lastf-_tnext,a0)
	IFD	FLOG
		movem.l	d1/a1,-(a7)		;test build: per frame its field, the field
		move.l	_expmem(pc),a1		;it starts and ends in, the ticks before it
		add.l	#FLOGV,a1
		move.w	(a1),d1
		addq.w	#1,(a1)
		and.w	#511,d1
		lsl.w	#3,d1
		lea	(8,a1,d1.w),a1
		move.w	d0,(a1)+
		move.w	($101e).w,(a1)+
		move.b	(_nskip-_tnext,a0),(4,a1)
		move.l	a1,-(a7)
		lea	_flogp(pc),a1
		move.l	(a7)+,(a1)
		movem.l	(a7)+,d1/a1
	ENDC
		sf	(_nskip-_tnext,a0)
		bsr	_frame
	IFD	FLOG
		move.l	a1,-(a7)
		move.l	_flogp(pc),a1
		move.w	($101e).w,(a1)
		move.l	(a7)+,a1
		lea	_tnext(pc),a0
	ENDC
		bra	.pass
.classic
		move.l	a0,-(a7)		;the game draws: no list known
		lea	_fok(pc),a0
		clr.w	(a0)
		sf	(2,a0)
		move.l	(a7)+,a0
		move.l	($101c).w,d0
		sub.l	(a0),d0			;fields since the coming tick was due
		cmp.l	#8,d0
		bgt	.drop			;far behind (a sequence in between)
		cmp.l	#2,d0
		blt	.full			;the tick after it not due yet
	IFD	PACEW
		tst.w	($11d0).w
		bne	.full
	ENDC
		cmp.b	#3,(_nskip-_tnext,a0)
		bhs	.drop
		addq.b	#1,(_nskip-_tnext,a0)	;behind: this tick runs undrawn
		addq.l	#2,(a0)
		st	(_skipp-_tnext,a0)
		bra	.run
.drop		move.l	($101c).w,(a0)		;from now
.full		sf	(_nskip-_tnext,a0)
.run		jsr	$4c0be
		lea	_skipp(pc),a0
		sf	(a0)
		sf	(_skip-_skipp,a0)
		jsr	$5a9b8
		jsr	$484ec
		jsr	$4851e
		tst.w	($763a).w
		bne	.end
		tst.w	($11ae).w
		beq	.cont
		move.w	($11ac).w,d0
		bne	.end
		move.w	($11b0).w,d0
		cmp.b	#70,d0
		bne	.end
		clr.w	($11ae).w
.cont		bra	.pass
.end		movem.l	d0-d1,-(a7)		;the next scene may use $1014 and $6e7ae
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

_fillg		btst	#0,_skip(pc)
		bne	_skret
		bsr	_recall
		lea	_drawn(pc),a0		;$44476: fill the screen in colour d0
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
_skipp		dc.b	0			;the pass runs undrawn
_skip		dc.b	0			;... and is past its game part's wait
_nskip		dc.b	0			;undrawn passes in a row
	EVEN
_tnext		dc.l	0			;$101c when the coming tick is due

; The frame wait of a drawn tick: until the tick is due, then the next 2 fields on.
_tickwait	movem.l	d0/a0,-(a7)
		lea	_tnext(pc),a0
	IFD	PACEW
		tst.w	($11d0).w		;test build, weapons headup on: one field
		beq	.w			;per frame, every tick drawn
		bsr	_pacewait
		move.l	($101c).w,(a0)
		addq.l	#2,(a0)
		bra	.done
	ENDC
.w		move.l	($101c).w,d0
		sub.l	(a0),d0
		bmi	.w
		addq.l	#2,(a0)
.done		movem.l	(a7)+,d0/a0
		rts

	IFD	VERIFY
; Test build (VASM_EXTRA=-DVERIFY): every 16th drawn tick in flight, with interrupts off,
; save Chip RAM but the screens and the stack's scratch, run the frame's drawn part without
; its swap, save the result, restore, run the undrawn part (_sktail), compare with the drawn
; result and restore again; the frame then goes on as usual. tools: verify.
VLO0		= $1000				;compared: $1000-$5edae and $764ae-$80000
VLO1		= $5edae			;without the stack's scratch, $300 below sp
VLO2		= $764ae

_verify		movem.l	d0-a6,-(a7)
		lea	_vcount(pc),a0
		addq.l	#1,(a0)
		moveq	#15,d0
		and.l	(a0),d0
		bne	.out
		move.w	(intenar+_custom),-(a7)
		move.w	#$7fff,(intena+_custom)
		lea	_vsp(pc),a0
		move.l	a7,(a0)
		lea	_vranges(pc),a0		;the ranges: start, end pairs
		move.l	a7,d0
		sub.l	#$300,d0
		and.w	#-4,d0			;the scratch: d0 to d1
		move.l	a7,d1
		addq.l	#3,d1
		and.w	#-4,d1
		move.l	#VLO0,(a0)+
		cmp.l	#VLO0+$400,d0		;the stack in the first area?
		blo	.r2
		cmp.l	#VLO1,d1
		bhs	.r2
		move.l	d0,(a0)+
		move.l	d1,(a0)+
		bra	.r3
.r2		cmp.l	#VLO2+$400,d0		;... or in the second
		blo	.r4
		cmp.l	#$80000,d1
		bhs	.r4
		move.l	#VLO1,(a0)+
		move.l	#VLO2,(a0)+
		move.l	d0,(a0)+
		move.l	d1,(a0)+
		move.l	#$80000,(a0)+
		bra	.r5
.r4		move.l	#VLO1,(a0)+		;elsewhere: both areas whole
		move.l	#VLO2,(a0)+
		move.l	#$80000,(a0)+
		bra	.r5
.r3		move.l	#VLO1,(a0)+
		move.l	#VLO2,(a0)+
		move.l	#$80000,(a0)+
.r5		clr.l	(a0)
		lea	_va5(pc),a0
		move.l	_expmem(pc),(a0)
		bsr	_vregs
		move.l	a5,a1
		bsr	_vcopyout
		move.l	#$f0000,d0		;the cleared back buffer
		bsr	_vscrout
		bsr	_vdraw			;the frame drawn as the slave draws it
		bsr	_vregs
		move.l	a6,a1
		bsr	_vcopyout
		move.l	#$e8000,d0		;its picture
		bsr	_vscrout
		move.l	a5,a1			;again with the game's own clipping
		bsr	_vcopyin
		move.l	#$f0000,d0
		bsr	_vscrin
		lea	_noclip(pc),a0
		st	(a0)
		moveq	#0,d0			;and the game's own renderer code
		bsr	_vcode
		bsr	_vdraw
		moveq	#1,d0
		bsr	_vcode
		lea	_noclip(pc),a0
		sf	(a0)
		bsr	_vregs			;the same picture?
		move.l	a5,a0
		add.l	#$e8000,a0
		move.l	($100c).w,a1
		move.w	#32000/4-1,d0
		moveq	#0,d1
.pix		cmpm.l	(a0)+,(a1)+
		beq	.pix1
		addq.l	#1,d1
.pix1		dbf	d0,.pix
		lea	_vpix(pc),a0
		add.l	d1,(a0)
		move.l	a5,a1
		bsr	_vcopyin
		lea	_skip(pc),a0
		st	(a0)
		movem.l	2(a7),d0-a6
		bsr	_sktail
		subq.l	#1,($74b2).w
		lea	_skip(pc),a0
		sf	(a0)
		bsr	_bwait
		bsr	_vregs
		lea	_vtests(pc),a0
		addq.l	#1,(a0)
		move.l	a6,a1			;compare
		moveq	#0,d6
		bsr	_vcmp
		tst.l	d6
		beq	.same
		lea	_vbad(pc),a0
		addq.l	#1,(a0)
.same		move.l	a5,a1			;a render pass from the same state:
		bsr	_vcopyin		;the drawn picture, the state unchanged
		move.l	#$f0000,d0
		bsr	_vscrin
		lea	_rnoclr(pc),a0
		st	(a0)
		movem.l	2(a7),d0-a6
		bsr	_rbody
		lea	_rnoclr(pc),a0
		sf	(a0)
		bsr	_bwait
		bsr	_vregs
		move.l	a5,a0
		add.l	#$e8000,a0
		move.l	($100c).w,a1
		move.w	#32000/4-1,d0
		moveq	#0,d1
.rp		cmpm.l	(a0)+,(a1)+
		beq	.rp1
		addq.l	#1,d1
.rp1		dbf	d0,.rp
		lea	_rpix(pc),a0
		add.l	d1,(a0)
		move.l	a5,a1
		bsr	_vcmp2
		move.l	a5,a1
		bsr	_vcopyin
		move.w	(a7)+,d0
		or.w	#$8000,d0
		move.w	d0,(intena+_custom)
.out		movem.l	(a7)+,d0-a6
		rts

; the frame's drawn part, $4c108-$4c152 without the clear (in _wait3) and the swap, with
; the frame's registers (above _verify's return and the saved interrupt enable)
_vdraw		movem.l	6(a7),d0-a6
		tst.w	($1206).w
		beq	.f1
		jsr	$4c166
		bra	.f2
.f1		jsr	$4ad5c
		jsr	$4cec2
.f2		jsr	$48142
		jsr	$5923c
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$5939e
		jsr	$4fe80
		jsr	$5a9d2
		bra	_bwait

; d0 offset in the state copy: the back buffer out to it, or back in from it
_vscrout	movem.l	d0/a0-a1,-(a7)
		move.l	_va5(pc),a1
		add.l	d0,a1
		move.l	($100c).w,a0
		bra	_vscr
_vscrin		movem.l	d0/a0-a1,-(a7)
		move.l	_va5(pc),a0
		add.l	d0,a0
		move.l	($100c).w,a1
_vscr		move.w	#32000/4-1,d0
.1		move.l	(a0)+,(a1)+
		dbf	d0,.1
		movem.l	(a7)+,d0/a0-a1
		rts

; a1 drawn copy: count (d6) and log the longs that differ in memory
_vcmp		lea	_vranges(pc),a3
.range		move.l	(a3)+,d0
		beq	.done
		move.l	d0,a0
		move.l	(a3)+,d0
		sub.l	a0,d0
		lsr.l	#2,d0
		bra	.next
.loop		cmpm.l	(a0)+,(a1)+
		beq	.next
		addq.l	#1,d6
		movem.l	d0-d2/a2,-(a7)
		lea	_vdiffs(pc),a2
		addq.l	#1,(a2)
		move.l	a0,d1
		subq.l	#4,d1			;d1 = the long's address
		lea	_vlog(pc),a2
		move.l	_vnr(pc),d0
		bra	.find
.try		cmp.l	(a2),d1			;in a range, or right after one
		blo	.nx
		move.l	4(a2),d2
		cmp.l	d2,d1
		bls	.in
		addq.l	#4,d2
		cmp.l	d2,d1
		bne	.nx
		move.l	d1,4(a2)
		bra	.in
.nx		addq.l	#8,a2
.find		dbf	d0,.try
		lea	_vnr(pc),a2		;a new range, while there is room
		move.l	(a2),d0
		cmp.l	#64,d0
		bhs	.in
		addq.l	#1,(a2)
		lsl.l	#3,d0
		lea	_vlog(pc),a2
		move.l	d1,(a2,d0.l)
		move.l	d1,4(a2,d0.l)
.in		movem.l	(a7)+,d0-d2/a2
.next		subq.l	#1,d0
		bpl	.loop
		bra	.range
.done		rts

; a1 copy: the ranges out to it, or back in from it
_vcopyout	movem.l	d0/a0-a1/a3,-(a7)
		lea	_vranges(pc),a3
.range		move.l	(a3)+,d0
		beq	.done
		move.l	d0,a0
		move.l	(a3)+,d0
		sub.l	a0,d0
		lsr.l	#2,d0
		bra	.next
.loop		move.l	(a0)+,(a1)+
.next		subq.l	#1,d0
		bpl	.loop
		bra	.range
.done		movem.l	(a7)+,d0/a0-a1/a3
		rts
_vcopyin	movem.l	d0/a0-a1/a3,-(a7)
		lea	_vranges(pc),a3
.range		move.l	(a3)+,d0
		beq	.done
		move.l	d0,a0
		move.l	(a3)+,d0
		sub.l	a0,d0
		lsr.l	#2,d0
		bra	.next
.loop		move.l	(a1)+,(a0)+
.next		subq.l	#1,d0
		bpl	.loop
		bra	.range
.done		movem.l	(a7)+,d0/a0-a1/a3
		rts
; a1 saved state: log (_rlog) the longs a render pass left changed
_vcmp2		lea	_vranges(pc),a3
.range		move.l	(a3)+,d0
		beq	.done
		move.l	d0,a0
		move.l	(a3)+,d0
		sub.l	a0,d0
		lsr.l	#2,d0
		bra	.next
.loop		cmpm.l	(a0)+,(a1)+
		beq	.next
		movem.l	d0-d2/a2,-(a7)
		lea	_rdiffs(pc),a2
		addq.l	#1,(a2)
		move.l	a0,d1
		subq.l	#4,d1
		lea	_rlog(pc),a2
		move.l	_rnr(pc),d0
		bra	.find
.try		cmp.l	(a2),d1
		blo	.nx
		move.l	4(a2),d2
		cmp.l	d2,d1
		bls	.in
		addq.l	#4,d2
		cmp.l	d2,d1
		bne	.nx
		move.l	d1,4(a2)
		bra	.in
.nx		addq.l	#8,a2
.find		dbf	d0,.try
		lea	_rnr(pc),a2
		move.l	(a2),d0
		cmp.l	#64,d0
		bhs	.in
		addq.l	#1,(a2)
		lsl.l	#3,d0
		lea	_rlog(pc),a2
		move.l	d1,(a2,d0.l)
		move.l	d1,4(a2,d0.l)
.in		movem.l	(a7)+,d0-d2/a2
.next		subq.l	#1,d0
		bpl	.loop
		bra	.range
.done		rts

_vranges	dcb.l	8,0
_noclip		dc.b	0
	EVEN
_vregs		move.l	_va5(pc),a5		;a5 the state, a6 the drawn result
		move.l	a5,a6
		add.l	#$80000,a6
		rts
_vcount		dc.l	0
	ENDC

; A render pass draws the frame from the game's state without changing it: it saves the
; variables the frame's presentation and drawing write (found by scanning their code),
; runs the presentation (the camera matrix $4ad40, stars $4ad70, target lock $593ca,
; objects to camera space $47f56, the visible list $47ee6) and the drawing ($4c108-$4c152
; without docking), with no sound started (_render; a sound the vertical blank starts still
; plays), and restores them. The saves go to ExpMem after the renderer's code (RSAVE).
RSAVE		= CODEOFF+$2000
RRANGES		macro
		dc.l	$104e,$1054,$105c,$1240	;not the mouse ($1054, $1056) and $1058,
		dc.l	$74d0,$7514		;$105a: the vertical blank writes them
		dc.l	$44d8,$453c,$4730,$4794	;the HUD flecks, which move per frame
		dc.l	$52ea,$534c,$5542,$55a4
		dc.l	$58e18,$58e24,$592d6,$592e2,$5a728,$5a738
		dc.l	$5a8ec,$5a8ee		;the random numbers
		dc.l	$5bb08,$5bb0a,$5bb3a,$5bb3c,0
		endm
_rranges	RRANGES

_rbody		move.l	_expmem(pc),d0
		beq	.none
		bsr	_rbegin
		tst.w	($74d2).w		;as the frame: nothing while $74d2
		bne	.out
		move.l	($11d8).w,a0
		lea	$1178,a1
		jsr	$4ad40
		moveq	#0,d0
		move.w	d0,($1166).w
		move.w	d0,($1168).w
		move.w	d0,($116a).w
		move.w	d0,($116c).w
		move.w	d0,($116e).w
		move.w	d0,($1170).w
		jsr	$4ad70
		jsr	$593ca
		jsr	$47f56
		jsr	$47ee6
		btst	#0,_rnoclr(pc)		;the back buffer cleared (not in the test
		bne	.drw			;build's comparison)
		bsr	_rclr
.drw		tst.w	($1206).w
		beq	.f1
		jsr	$4c166
		bra	.f2
.f1		jsr	$4ad5c
		jsr	$4cec2
.f2		jsr	$48142
		jsr	$5923c
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$5939e
		jsr	$4fe80
		bsr	_frecend
.out		bsr	_rend
.none		rts

; a render pass's start and end: the ranges it writes saved and restored, sound starts
; outside interrupts skipped meanwhile
_rbegin		movem.l	d0-a6,-(a7)
		move.l	_expmem(pc),d0
		add.l	#RSAVE,d0
		move.l	d0,a1
		bsr	_rsave
		lea	_render(pc),a0
		st	(a0)
		movem.l	(a7)+,d0-a6
		rts

_rend		movem.l	d0-a6,-(a7)
		lea	_render(pc),a0
		sf	(a0)
		move.l	_expmem(pc),d0
		add.l	#RSAVE,d0
		move.l	d0,a1
		move.w	($5bb08).l,d2
		move.w	($5bb3a).l,d3
		bsr	_rrest			;the text's branch words among them:
		cmp.w	($5bb08).l,d2		;when they changed, the caches flushed
		bne	.fl
		cmp.w	($5bb3a).l,d3
		beq	.nf
.fl		lea	_tcol(pc),a0
		move.w	#-1,(a0)
		move.l	(_resload),a2
		jsr	(resload_FlushCache,a2)
.nf		movem.l	(a7)+,d0-a6
		rts

; a1 save area: the render pass's ranges out to it, or back
_rsave		lea	_rranges(pc),a2
.r		move.l	(a2)+,d0
		beq	.d
		move.l	d0,a0
		move.l	(a2)+,d1
		sub.l	a0,d1			;bytes: longs, then a word if left
		move.w	d1,d4
		lsr.w	#2,d1
		beq	.w
		subq.w	#1,d1
.c		move.l	(a0)+,(a1)+
		dbf	d1,.c
.w		btst	#1,d4
		beq	.r
		move.w	(a0)+,(a1)+
		bra	.r
.d		rts
_rrest		lea	_rranges(pc),a2
.r		move.l	(a2)+,d0
		beq	.d
		move.l	d0,a0
		move.l	(a2)+,d1
		sub.l	a0,d1			;bytes: longs, then a word if left
		move.w	d1,d4
		lsr.w	#2,d1
		beq	.w
		subq.w	#1,d1
.c		move.l	(a1)+,(a0)+
		dbf	d1,.c
.w		btst	#1,d4
		beq	.r
		move.w	(a1)+,(a0)+
		bra	.r
.d		rts

; the channels' sound starts ($5c60a, $5c694 channel 0 ... $5c8ce, $5c958 channel 3; each
; begins tst.w of its channel's flag): skipped in a render pass but for the vertical blank's
SNDST		macro
\1		btst	#0,_render(pc)
		beq	.play\@
		move.l	d0,-(a7)
		move.w	sr,d0
		and.w	#$700,d0		;in an interrupt: play
		movem.l	(a7)+,d0
		bne	.play\@
		addq.l	#4,a7
		rts
.play\@		tst.w	\2
		rts
		endm
		SNDST	_snd0a,$5c56e
		SNDST	_snd0b,$5c56e
		SNDST	_snd1a,$5c570
		SNDST	_snd1b,$5c570
		SNDST	_snd2a,$5c572
		SNDST	_snd2b,$5c572
		SNDST	_snd3a,$5c574
		SNDST	_snd3b,$5c574
_render		dc.b	0
_rnoclr		dc.b	0			;the test build's render pass: no clear
_nofc		dc.b	0			;a render frame's swap: no tick counted
_pvalid		dc.b	0			;the poses before the last tick kept
_tdone		dc.b	0			;a tick ran in this loop
	EVEN
_lastf		dc.l	0			;$101c the last frame was drawn for

; the back buffer for a render frame: as _wait3 (the clear started at the swap, or after
; the vertical blank with two screens; again when the presentation drew)
_rclr		movem.l	d0/a0,-(a7)
		lea	_defer(pc),a0
		tst.b	(a0)
		beq	.nd
.vbl		move.l	($101c).w,d0
		cmp.l	_qvbl(pc),d0
		beq	.vbl
		bra	.clr
.nd		tst.b	(_drawn-_defer,a0)
		beq	.wait
.clr		sf	(a0)
		tst.w	($1206).w
		bne	.wait
		bsr	_fclr
.wait		bsr	_bwait
		bsr	_frecst
		movem.l	(a7)+,d0/a0
		rts

; A flight render frame records what it draws into its buffer (_frecst to _frecend): the
; stars' bobs and points, the polygons' and discs' boxes (_rpoly, _rdisc); anything else
; drawn (text, HUD lines, fills) marks it whole. A buffer whose list is whole and covers
; at most FAREA words of a plane is cleared next time by the CPU from its list (_fclr)
; instead of whole by the blitter (32 KB, about half a field, which the frame's drawing
; waits for).
FLIST		= CODEOFF+$4000			;in the launch's NOSE (built again at each launch)
FSTRIDE		= $400				;per buffer
FMAX		= (FSTRIDE-2)/6
FAREA		= 2000				;half the screen
FSCANV		= FLIST+3*FSTRIDE		;the FSCAN test build's counts
FLOGV		= CODEOFF+$5000			;the FLOG test build's frames: count, 512 x 8

; d1 a buffer's address: d1 its index (0-2), mi none of the three
_bix		movem.l	d0/a0,-(a7)
		lea	_bufs(pc),a0
		moveq	#2,d0
.f		cmp.l	(a0)+,d1
		beq	.y
		dbf	d0,.f
		moveq	#-1,d1
		bra	.x
.y		moveq	#2,d1
		sub.w	d0,d1
.x		movem.l	(a7)+,d0/a0
		tst.w	d1
		rts

; d1 index: a1 its list
_flist		move.l	_expmem(pc),a1
		add.l	#FLIST,a1
		move.w	d1,-(a7)
		lsl.w	#8,d1			;FSTRIDE
		lsl.w	#2,d1
		add.w	d1,a1
		move.w	(a7)+,d1
		rts

_fclr		movem.l	d0-d7/a0-a4,-(a7)	;the back buffer ($100c) cleared
		move.l	($100c).w,d1
		bsr	_bix
		bmi	.full
		lea	_fok(pc),a0
		tst.b	(a0,d1.w)
		beq	.full
		sf	(a0,d1.w)
		bsr	_flist
		move.l	a1,a0
		move.l	($100c).w,a1
		moveq	#0,d0
		move.w	(a0)+,d7
		subq.w	#1,d7
		bmi	.done
.e		move.w	(a0)+,d2		;offset
		move.w	(a0)+,d3		;words
		move.w	(a0)+,d4		;rows
		subq.w	#1,d3
		subq.w	#1,d4
.r		move.w	d3,d5
		lea	(a1,d2.w),a4
.w		move.w	d0,(a4)
		move.w	d0,(8000,a4)
		move.w	d0,(16000,a4)
		move.w	d0,(24000,a4)
		addq.l	#2,a4
		dbf	d5,.w
		add.w	#40,d2
		dbf	d4,.r
		dbf	d7,.e
.done
	IFD	FSCAN
; test build: after a partial clear, the buffer's non-zero words counted (FSCANV: the
; partial clears, the frames with words left, the words, the last such word's offset)
		move.l	_expmem(pc),a0
		add.l	#FSCANV,a0
		addq.l	#1,(a0)
		move.l	($100c).w,a1
		move.w	#16000-1,d0
		moveq	#0,d1
.s		tst.w	(a1)+
		beq	.s1
		addq.l	#1,d1
		move.l	a1,d2
		sub.l	($100c).w,d2
		subq.l	#2,d2
		move.l	d2,(12,a0)
.s1		dbf	d0,.s
		tst.l	d1
		beq	.s2
		addq.l	#1,(4,a0)
		add.l	d1,(8,a0)
.s2
	ENDC
		movem.l	(a7)+,d0-d7/a0-a4
		rts
.full		jsr	$443fe			;the whole buffer by the blitter
		movem.l	(a7)+,d0-d7/a0-a4
		rts

_frecst		movem.l	d1/a0-a1,-(a7)		;recording into the back buffer's list
		move.l	($100c).w,d1
		bsr	_bix
		bmi	.x
		lea	_fok(pc),a0
		sf	(a0,d1.w)
		move.w	d1,(_frecb-_fok,a0)
		bsr	_flist
		clr.w	(a1)
		move.l	a1,(_rlist-_fok,a0)
		move.w	#FMAX,(_rmax-_fok,a0)
		sf	(_rfull-_fok,a0)
		st	(_rec-_fok,a0)
.x		movem.l	(a7)+,d1/a0-a1
		rts

_frecend	movem.l	d0-d2/a0-a1,-(a7)	;the frame drawn: its list kept if short
		lea	_rec(pc),a0
		tst.b	(a0)
		beq	.x
		sf	(a0)
	IFD	FREASON
; test build: FSCANV+16: frames, frames given up (_rfull), frames over FAREA, last area
		move.l	_expmem(pc),a1
		add.l	#FSCANV+16,a1
		addq.l	#1,(a1)
		tst.b	(_rfull-_rec,a0)
		beq	.fr1
		addq.l	#1,(4,a1)
.fr1
	ENDC
		tst.b	(_rfull-_rec,a0)
		bne	.x
		move.l	_rlist(pc),a1
		move.w	(a1)+,d0
		moveq	#0,d1			;the words of a plane it covers
		subq.w	#1,d0
		bmi	.ok
.a		move.w	(2,a1),d2
		mulu	(4,a1),d2
		add.l	d2,d1
		addq.l	#6,a1
		dbf	d0,.a
	IFD	FREASON
		move.l	_expmem(pc),a0
		add.l	#FSCANV+16,a0
		move.l	d1,(12,a0)
		cmp.l	#FAREA,d1
		bls	.fr2
		addq.l	#1,(8,a0)
.fr2
	ENDC
		cmp.l	#FAREA,d1
		bhi	.x
.ok		move.w	_frecb(pc),d0
		lea	_fok(pc),a0
		st	(a0,d0.w)
.x		movem.l	(a7)+,d0-d2/a0-a1
		rts

; the span fill ($46458: a0 the polygon's x, a1 its y, d0 corners, on the screen): its box
_rpoly		move.l	#$617a,a2
		btst	#0,_rec(pc)
		beq	.x
		movem.l	d0-d6/a0-a1,-(a7)
		subq.w	#1,d0
		bmi	.n
		move.w	#319,d3			;x min, max; y min, max
		moveq	#0,d4
		move.w	#199,d5
		moveq	#0,d6
.v		move.w	(a0)+,d1
		cmp.w	d3,d1
		bge	.1
		move.w	d1,d3
.1		cmp.w	d4,d1
		ble	.2
		move.w	d1,d4
.2		move.w	(a1)+,d1
		cmp.w	d5,d1
		bge	.3
		move.w	d1,d5
.3		cmp.w	d6,d1
		ble	.4
		move.w	d1,d6
.4		dbf	d0,.v
		bsr	_rbox
.n		movem.l	(a7)+,d0-d6/a0-a1
.x		rts

; a disc ($46d62: d0 x, d1 y, d7 radius; none if 1 or less): its box
_rdisc		cmp.w	#1,d7
		bgt	.go
		addq.l	#4,a7			;$46ed4: rts
		rts
.go		btst	#0,_rec(pc)
		beq	.x
		movem.l	d0-d6/a0-a1,-(a7)
		move.w	d0,d3
		sub.w	d7,d3
		subq.w	#1,d3
		move.w	d0,d4
		add.w	d7,d4
		addq.w	#1,d4
		move.w	d1,d5
		sub.w	d7,d5
		subq.w	#1,d5
		move.w	d1,d6
		add.w	d7,d6
		addq.w	#1,d6
		bsr	_rbox
		movem.l	(a7)+,d0-d6/a0-a1
.x		rts

; d3-d4 x, d5-d6 y (inclusive, clipped to the screen here): an entry
_rbox		tst.w	d3
		bpl	.1
		moveq	#0,d3
.1		cmp.w	#319,d4
		ble	.2
		move.w	#319,d4
.2		tst.w	d5
		bpl	.3
		moveq	#0,d5
.3		cmp.w	#199,d6
		ble	.4
		move.w	#199,d6
.4		cmp.w	d3,d4
		blt	.x
		cmp.w	d5,d6
		blt	.x
		lsr.w	#4,d3			;words
		lsr.w	#4,d4
		sub.w	d3,d4
		addq.w	#1,d4
		sub.w	d5,d6			;rows
		addq.w	#1,d6
		move.w	d5,d2			;offset: y * 40 + word * 2
		lsl.w	#5,d2
		lsl.w	#3,d5
		add.w	d5,d2
		add.w	d3,d2
		add.w	d3,d2
		move.w	d4,d3
		move.w	d6,d4
		bsr	_recadd
.x		rts

; The vertices to camera space ($47172; the objects from $47838, the stars from $4ad70):
; the game read its matrix ($1178-$1188) and offsets ($1166-$1170) from Chip RAM 15 times
; a vertex; here they are copied once to the slave (a0, which the game's loop leaves
; free), the same arithmetic.
_rot		movem.l	($1166).w,d1-d7/a4-a5	;$1166-$1189
		lea	_rmat(pc),a0
		movem.l	d1-d7/a4-a5,(a0)
		move.w	($10e4).w,d0
		ext.l	d0
		subq.l	#1,d0
		move.l	($10fa).w,a1
		move.l	($10fe).w,a2
		move.l	($1102).w,a3
		move.l	($10e6).w,a4
		move.l	($10ea).w,a5
		move.l	($10ee).w,a6
.v		move.w	(a1)+,d1
		add.w	(a0),d1			;$1166
		move.w	d1,d4
		move.w	(a2)+,d2
		add.w	2(a0),d2		;$1168
		move.w	d2,d5
		move.w	(a3)+,d3
		add.w	4(a0),d3		;$116a
		move.w	d3,d6
		muls.w	$12(a0),d1		;$1178
		muls.w	$18(a0),d2		;$117e
		muls.w	$1e(a0),d3		;$1184
		add.l	d1,d2
		add.l	d2,d3
		lsl.l	#2,d3
		swap	d3
		add.w	6(a0),d3		;$116c
		move.w	d3,(a4)+
		move.w	d4,d1
		move.w	d5,d2
		move.w	d6,d3
		muls.w	$14(a0),d1		;$117a
		muls.w	$1a(a0),d2		;$1180
		muls.w	$20(a0),d3		;$1186
		add.l	d1,d2
		add.l	d2,d3
		lsl.l	#2,d3
		swap	d3
		add.w	8(a0),d3		;$116e
		move.w	d3,(a5)+
		muls.w	$16(a0),d4		;$117c
		muls.w	$1c(a0),d5		;$1182
		muls.w	$22(a0),d6		;$1188
		add.l	d4,d5
		add.l	d5,d6
		lsl.l	#2,d6
		swap	d6
		add.w	10(a0),d6		;$1170
		move.w	d6,(a6)+
		dbf	d0,.v
		rts
_rmat		ds.w	18

; The faces' culling ($47494, from $47838): for each of an object's $10b0 faces at
; ($1aac) (a count n, then n edges of two vertex numbers) the normal of its first two
; edges (the first scaled down by 8) against the vector to the second corner, the game's
; word and long arithmetic exactly; a face turned to the camera gets its depth (the
; first three edges' starts' z summed, /4) and address at $2058, $10ae counting them.
; The game kept its temporaries in Chip RAM ($10b6-$10d0, read nowhere else) and copied
; each visible face to $1ab0, which nothing reads; here they are registers: the u and v
; of each axis packed in d5-d7 (high: u, low: v), the second corner's coordinates in the
; high words of the vertex numbers' registers d2-d4, the count in d0's high word.
_cull
	IFD	CULLCHK
		bsr	_cullo			;test build: the game's culling, kept
		move.l	_expmem(pc),a0
		add.l	#CULLC,a0
		addq.l	#1,(a0)
		lea	16(a0),a1
		move.w	($10ae).w,d0
		move.w	d0,(a1)+
		cmp.w	#512,d0
		bhi	.k1
		lea	$2058,a2
		bra	.k0
.kc		move.l	(a2)+,(a1)+
		move.l	(a2)+,(a1)+
.k0		dbf	d0,.kc
.k1		bsr	_culln
		move.l	_expmem(pc),a0
		add.l	#CULLC,a0
		lea	16(a0),a1
		move.w	($10ae).w,d0
		cmp.w	(a1)+,d0
		bne	.bad
		cmp.w	#512,d0
		bhi	.ok
		lea	$2058,a2
		bra	.k3
.k2		cmpm.l	(a1)+,(a2)+
		bne	.bad
		cmpm.l	(a1)+,(a2)+
		bne	.bad
.k3		dbf	d0,.k2
.ok		rts
.bad		addq.l	#1,4(a0)
		rts
CULLC		= PIC+3*512*8+8
_cullo		move.w	($10b0).w,d0		;the game's $47494, verbatim
		ext.l	d0
		subq.l	#1,d0
		move.l	#5208,a1
		move.l	#5388,a2
		move.l	#5568,a3
		move.l	($1aac).w,a0
		move.l	#6832,a5
		move.w	#0,($10ae).w
		move.l	#8280,a6
.o1		move.w	(a0),d1
		ext.l	d1
		move.w	2(a0),d2
		move.w	4(a0),d3
		move.w	8(a0),d4
		subq.w	#1,d2
		subq.w	#1,d3
		subq.w	#1,d4
		add.w	d2,d2
		add.w	d3,d3
		add.w	d4,d4
		move.w	(0,a1,d3.w),d6
		move.w	(0,a1,d3.w),d5
		move.w	d5,($10cc).w
		sub.w	(0,a1,d2.w),d5
		asr.w	#3,d5
		move.w	d5,($10ba).w
		move.w	(0,a2,d3.w),d5
		move.w	d5,($10ce).w
		sub.w	(0,a2,d2.w),d5
		asr.w	#3,d5
		move.w	d5,($10bc).w
		move.w	(0,a3,d3.w),d5
		move.w	d5,($10d0).w
		sub.w	(0,a3,d2.w),d5
		asr.w	#3,d5
		move.w	d5,($10be).w
		move.w	(0,a1,d4.w),d5
		sub.w	(0,a1,d2.w),d5
		move.w	(0,a2,d4.w),d6
		sub.w	(0,a2,d2.w),d6
		move.w	(0,a3,d4.w),d7
		sub.w	(0,a3,d2.w),d7
		move.w	d5,d1
		move.w	d6,d2
		move.w	d7,d3
		muls.w	($10bc).w,d3
		muls.w	($10be).w,d2
		sub.w	d2,d3
		move.w	d3,($10c0).w
		muls.w	($10be).w,d1
		muls.w	($10ba).w,d7
		sub.w	d7,d1
		move.w	d1,($10c2).w
		muls.w	($10ba).w,d6
		muls.w	($10bc).w,d5
		sub.w	d5,d6
		move.w	d6,($10c4).w
		moveq	#0,d1
		sub.w	($10cc).w,d1
		moveq	#0,d2
		sub.w	($10ce).w,d2
		moveq	#0,d3
		sub.w	($10d0).w,d3
		muls.w	($10c0).w,d1
		muls.w	($10c2).w,d2
		muls.w	($10c4).w,d3
		add.l	d1,d2
		add.l	d2,d3
		bpl.s	.o3
		move.w	(a0),d1
		ext.l	d1
		lsl.l	#2,d1
		addq.l	#2,d1
		add.l	d1,a0
.o2		dbf	d0,.o1
		rts
.o3		move.w	(a0),d1
		ext.l	d1
		move.l	d1,d2
		add.l	d1,d1
		move.l	a0,a4
		addq.l	#2,a4
		moveq	#2,d2
		move.l	#0,($10b6).w
.o4		move.l	(a4)+,d6
		swap	d6
		subq.w	#1,d6
		add.w	d6,d6
		move.w	(0,a3,d6.w),d6
		ext.l	d6
		add.l	d6,($10b6).w
		dbf	d2,.o4
		move.l	($10b6).w,d6
		asr.l	#2,d6
		move.l	d6,(a6)+
		move.l	a0,(a6)+
.o5		move.w	(a0)+,(a5)+
		dbf	d1,.o5
		addq.w	#1,($10ae).w
		bra	.o2
_culln
	ENDC
		moveq	#0,d0
		move.w	($10b0).w,d0
		subq.w	#1,d0
		lea	$1458,a1		;x, y, z of the vertices
		lea	$150c,a2
		lea	$15c0,a3
		move.l	($1aac).w,a0
		lea	$2058,a6
.face		move.w	2(a0),d2		;corner A
		move.w	4(a0),d3		;B
		move.w	8(a0),d4		;C
		subq.w	#1,d2
		subq.w	#1,d3
		subq.w	#1,d4
		add.w	d2,d2
		add.w	d3,d3
		add.w	d4,d4
		move.w	(a1,d2.w),d1		;x: Ax
		move.w	(a1,d3.w),d5		;Bx
		swap	d2
		move.w	d5,d2			;Bx in d2's high word
		swap	d2
		sub.w	d1,d5
		asr.w	#3,d5			;ux = (Bx-Ax)/8
		swap	d5
		move.w	(a1,d4.w),d5
		sub.w	d1,d5			;vx = Cx-Ax
		move.w	(a2,d2.w),d1		;y
		move.w	(a2,d3.w),d6
		swap	d3
		move.w	d6,d3
		swap	d3
		sub.w	d1,d6
		asr.w	#3,d6
		swap	d6
		move.w	(a2,d4.w),d6
		sub.w	d1,d6
		move.w	(a3,d2.w),d1		;z
		move.w	(a3,d3.w),d7
		swap	d4
		move.w	d7,d4
		swap	d4
		sub.w	d1,d7
		asr.w	#3,d7
		swap	d7
		move.w	(a3,d4.w),d7
		sub.w	d1,d7
		move.w	d7,d1			;nx = vz*uy-vy*uz
		swap	d6
		muls.w	d6,d1
		move.l	d1,a4
		swap	d6
		swap	d7
		move.w	d7,d1
		muls.w	d6,d1
		neg.w	d1
		add.w	a4,d1
		swap	d2
		neg.w	d2
		muls.w	d2,d1			;-Bx*nx
		move.l	d1,a4
		move.w	d5,d1			;ny = vx*uz-vz*ux
		muls.w	d7,d1
		move.l	d1,a5
		swap	d5
		swap	d7
		move.w	d7,d1
		muls.w	d5,d1
		neg.w	d1
		add.w	a5,d1
		swap	d3
		neg.w	d3
		muls.w	d3,d1			;-By*ny
		add.l	d1,a4
		move.w	d6,d1			;nz = vy*ux-vx*uy
		muls.w	d5,d1
		move.l	d1,a5
		swap	d5
		swap	d6
		move.w	d6,d1
		muls.w	d5,d1
		neg.w	d1
		add.w	a5,d1
		swap	d4
		neg.w	d4
		muls.w	d4,d1			;-Bz*nz
		add.l	a4,d1
		bpl	.vis
		move.w	(a0),d1
		ext.l	d1
		lsl.l	#2,d1
		addq.l	#2,d1
		add.l	d1,a0
.next		dbf	d0,.face
		swap	d0
		move.w	d0,($10ae).w
		rts
.vis		move.w	2(a0),d1		;depth: z of the first three edges' starts
		move.w	6(a0),d2
		move.w	10(a0),d3
		subq.w	#1,d1
		subq.w	#1,d2
		subq.w	#1,d3
		add.w	d1,d1
		add.w	d2,d2
		add.w	d3,d3
		move.w	(a3,d1.w),d1
		ext.l	d1
		move.w	(a3,d2.w),d2
		ext.l	d2
		move.w	(a3,d3.w),d3
		ext.l	d3
		add.l	d2,d1
		add.l	d3,d1
		asr.l	#2,d1
		move.l	d1,(a6)+
		move.l	a0,(a6)+
		move.w	(a0),d1
		ext.l	d1
		lsl.l	#2,d1
		addq.l	#2,d1
		add.l	d1,a0
		add.l	#$10000,d0
		bra	.next

; The faces' sort ($47628, from $47af4): the visible faces ($10ae of them at $2058, 8
; bytes each: depth, face) far to near. The game's bubble sort swaps only a smaller depth
; before a larger, so equal depths keep their order: the same as a stable merge sort,
; done here in ExpMem (the launch's picture, PIC, free in flight) and copied back.
SORTA		= PIC
SORTN		= 512				;faces at most (more: an insertion sort in place)
SORTB		= PIC+SORTN*8
_fsort
	IFD	SORTCHK
		movem.l	d0-d7/a0-a6,-(a7)	;test build: the list kept for the game's sort
		move.w	($10ae).w,d0
		ext.l	d0
		cmp.l	#SORTN,d0
		bhi	.k0
		lea	$2058,a0
		move.l	_expmem(pc),a1
		add.l	#SORTC,a1
		subq.w	#1,d0
		bmi	.k0
.k		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		dbf	d0,.k
.k0		movem.l	(a7)+,d0-d7/a0-a6
		bsr	.go
		bra	_fsortc
.go
	ENDC
		movem.l	d0-d7/a0-a6,-(a7)
		move.w	($10ae).w,d7
		ext.l	d7			;d7 n
		cmp.l	#1,d7
		ble	.x
		lea	$2058,a6
		cmp.l	#SORTN,d7
		bhi	.ins
		move.l	_expmem(pc),a0		;the list to A
		add.l	#SORTA,a0
		move.l	a0,a4			;a4 source
		lea	(SORTN*8,a0),a5		;a5 destination
		move.l	a6,a1
		move.w	d7,d0
		subq.w	#1,d0
.in		move.l	(a1)+,(a0)+
		move.l	(a1)+,(a0)+
		dbf	d0,.in
		moveq	#1,d6			;d6 the runs' width
.pass		moveq	#0,d5			;d5 i
		move.l	a5,a3			;a3 out
.pair		move.l	d5,d0			;left [i, i+w), right [i+w, i+2w), cut at n
		add.l	d6,d0
		cmp.l	d7,d0
		ble	.p1
		move.l	d7,d0
.p1		move.l	d0,d1
		add.l	d6,d1
		cmp.l	d7,d1
		ble	.p2
		move.l	d7,d1
.p2		move.l	d5,d2
		lsl.l	#3,d2
		lea	(a4,d2.l),a0		;a0 left
		move.l	d0,d2
		lsl.l	#3,d2
		lea	(a4,d2.l),a1		;a1 left's end, right
		move.l	a1,a2
		move.l	d1,d2
		lsl.l	#3,d2
		lea	(a4,d2.l),a6		;a6 right's end
.m		cmp.l	a1,a0
		bhs	.rt
		cmp.l	a6,a2
		bhs	.lt
		move.l	(a0),d3
		cmp.l	(a2),d3
		blt	.r			;the right's deeper: it first
		move.l	(a0)+,(a3)+
		move.l	(a0)+,(a3)+
		bra	.m
.r		move.l	(a2)+,(a3)+
		move.l	(a2)+,(a3)+
		bra	.m
.lt		cmp.l	a1,a0			;the rest of the left
		bhs	.nx
		move.l	(a0)+,(a3)+
		move.l	(a0)+,(a3)+
		bra	.lt
.rt		cmp.l	a6,a2			;the rest of the right
		bhs	.nx
		move.l	(a2)+,(a3)+
		move.l	(a2)+,(a3)+
		bra	.rt
.nx		move.l	d1,d5
		cmp.l	d7,d5
		blt	.pair
		exg	a4,a5
		add.l	d6,d6
		cmp.l	d7,d6
		blt	.pass
		lea	$2058,a1		;back
		move.w	d7,d0
		subq.w	#1,d0
.out		move.l	(a4)+,(a1)+
		move.l	(a4)+,(a1)+
		dbf	d0,.out
.x		movem.l	(a7)+,d0-d7/a0-a6
		rts
.ins		moveq	#1,d0			;stable insertion sort in place
.i1		move.l	d0,d1
		lsl.l	#3,d1
		move.l	(a6,d1.l),d2		;the entry
		move.l	(4,a6,d1.l),d3
.i2		tst.l	d1
		beq	.i3
		cmp.l	(-8,a6,d1.l),d2		;moves before shallower ones only
		ble	.i3
		move.l	(-8,a6,d1.l),(a6,d1.l)
		move.l	(-4,a6,d1.l),(4,a6,d1.l)
		subq.l	#8,d1
		bra	.i2
.i3		move.l	d2,(a6,d1.l)
		move.l	d3,(4,a6,d1.l)
		addq.l	#1,d0
		cmp.l	d7,d0
		blt	.i1
		bra	.x

	IFD	SORTCHK
SORTC		= PIC+2*SORTN*8			;the list before, then the counts
; the game's bubble sort ($47628) on the kept list, compared with the merge sort's
_fsortc		movem.l	d0-d7/a0-a6,-(a7)
		move.w	($10ae).w,d0
		ext.l	d0
		cmp.l	#SORTN,d0
		bhi	.x
		move.l	_expmem(pc),a0
		add.l	#SORTC,a0
		move.l	a0,a6
		subq.l	#1,d0
		bmi	.x
		beq	.x
.o		moveq	#0,d1			;as $4763a-$47672
.i		move.l	d1,d2
		move.l	d1,d3
		addq.l	#1,d3
		asl.l	#3,d2
		asl.l	#3,d3
		move.l	(0,a0,d2.l),d5
		move.l	(4,a0,d2.l),d6
		cmp.l	(0,a0,d3.l),d5
		bge	.n
		move.l	(0,a0,d3.l),(0,a0,d2.l)
		move.l	(4,a0,d3.l),(4,a0,d2.l)
		move.l	d5,(0,a0,d3.l)
		move.l	d6,(4,a0,d3.l)
.n		addq.l	#1,d1
		cmp.l	d0,d1
		blt	.i
		dbf	d0,.o
		lea	(SORTN*8,a6),a1		;counts: sorts, lists that differ
		addq.l	#1,(a1)
		move.w	($10ae).w,d0
		subq.w	#1,d0
		lea	$2058,a2
.c		cmp.l	(a2)+,(a6)+
		bne	.bad
		cmp.l	(a2)+,(a6)+
		bne	.bad
		dbf	d0,.c
		bra	.x
.bad		addq.l	#1,(4,a1)
.x		movem.l	(a7)+,d0-d7/a0-a6
		rts
	ENDC

_fok		dc.b	0,0,0			;per buffer: its list whole and short
	EVEN
_frecb		dc.w	0			;the buffer recorded

; Frames from the ticks' poses (Enhanced framerate, with ExpMem): every tick runs undrawn
; when it is due, and frames draw as fast as they can in between, each for the field it
; will be shown in (the next one, or the one after the last frame's): the tick's own poses when the tick after it is due
; then, else halfway from the poses before it. A tick is due 2 fields after the last one;
; a tick at field D is shown halfway at D+1 and exactly at D+2.
_ifastq		move.l	_expmem(pc),d0		;ne: frames from the ticks' poses
	IFD	PACEW
		beq	.no
		tst.w	($11d0).w
		beq	.no
		moveq	#0,d0
	ENDC
.no		tst.l	d0
		rts

; a frame for field d0
_frame		movem.l	d0-a6,-(a7)
		move.b	_pvalid(pc),d1
		beq	.exact
		cmp.l	_tnext(pc),d0		;the tick after it due by then: exact
		bge	.exact
		bsr	_interp
		bsr	_rframe
		bsr	_uninterp
		bra	.out
.exact		bsr	_rframe
.out		movem.l	(a7)+,d0-a6
		rts

_rframe		tst.w	($74d2).w		;as the frame: neither drawn nor swapped
		bne	.none
		bsr	_rbody
		lea	_nofc(pc),a0
		st	(a0)
		bsr	_swap3
		lea	_nofc(pc),a0
		sf	(a0)
		jmp	$5b110
.none		rts

; the poses: the object table ($682a), positions ($649a, $6532, $65ca) and orientations
; ($6b6e, 9 words) of the 38 objects; the last tick's at PBUF, the tick's own at CBUF
; while a frame draws halfway
NOBJ		= 38
PBUF		= RSAVE+$802			;2 above a long: the poses' arrays are, so
CBUF		= RSAVE+$1002			;their copies move longs on both sides
PLIMIT		= 2048				;further in a tick: not halfway

_posecopy	lea	$682a,a0		;a1 = buffer: the poses out to it
		move.w	#NOBJ*4,d0
		bsr	_lcopy
		lea	$649a,a0		;x, y, z ($649a, $6532, $65ca) in a row
		move.w	#NOBJ*12,d0
		bsr	_lcopy
		lea	$6b6e,a0
		move.w	#NOBJ*18,d0
;a0 to a1, both 2 above a long, d0 bytes (a multiple of 4, 8 or more): a word, longs, a word
_lcopy		move.w	(a0)+,(a1)+
		lsr.w	#2,d0
		subq.w	#2,d0
.l		move.l	(a0)+,(a1)+
		dbf	d0,.l
		move.w	(a0)+,(a1)+
		rts

_snap		movem.l	d0/a0-a1,-(a7)
		move.l	_expmem(pc),a1
		add.l	#PBUF,a1
		bsr	_posecopy
		movem.l	(a7)+,d0/a0-a1
		rts

_interp		move.l	_expmem(pc),a1
		add.l	#CBUF,a1
		bsr	_posecopy		;the tick's poses kept
		move.l	_expmem(pc),a2
		add.l	#PBUF,a2		;a2 last tick's, a3 this tick's
		move.l	_expmem(pc),a3
		add.l	#CBUF,a3
		moveq	#0,d7			;d7 = object * 4
.obj		move.l	(a2,d7.w),d0
		bmi	.next			;no object
		cmp.l	(a3,d7.w),d0
		bne	.next			;another object since
		moveq	#2,d6			;moved further than PLIMIT: as it is
		move.w	#NOBJ*4,d5		;(the x, y and z arrays in the buffers)
		add.w	d7,d5
.lim		move.l	(a3,d5.w),d3
		sub.l	(a2,d5.w),d3
		bpl	.abs
		neg.l	d3
.abs		cmp.l	#PLIMIT,d3
		bhi	.next
		add.w	#NOBJ*4,d5
		dbf	d6,.lim
		lea	$649a,a0		;halfway
		moveq	#2,d6
		move.w	#NOBJ*4,d5
		add.w	d7,d5
.ax		move.l	(a2,d5.w),d2		;last tick's
		move.l	(a3,d5.w),d3		;this tick's
		sub.l	d2,d3
		asr.l	#1,d3
		add.l	d2,d3
		move.l	d3,(a0,d7.w)
		lea	$98(a0),a0		;the next array ($649a, $6532, $65ca)
		add.w	#NOBJ*4,d5
		dbf	d6,.ax
		move.w	d7,d0			;the orientation: 9 words at 18 per object
		lsr.w	#1,d0			;(object * 2) * 9
		move.w	d0,d1
		lsl.w	#3,d0
		add.w	d1,d0
		lea	$6b6e,a0
		add.w	d0,a0
		move.w	#NOBJ*16,d5
		add.w	d0,d5			;offset in the buffers
		moveq	#8,d6
.m		move.w	(a2,d5.w),d1
		ext.l	d1
		move.w	(a3,d5.w),d2
		ext.l	d2
		add.l	d2,d1
		asr.l	#1,d1
		move.w	d1,(a0)+
		addq.w	#2,d5
		dbf	d6,.m
.next		addq.w	#4,d7
		cmp.w	#NOBJ*4,d7
		blo	.obj
		rts

_uninterp	move.l	_expmem(pc),a1		;the tick's poses back
		add.l	#CBUF+NOBJ*4,a1
		exg	a0,a1
		move.l	#$649a,a1		;$649a-$6661: x, y, z
		move.w	#NOBJ*12,d0
		bsr	_lcopy
		move.l	#$6b6e,a1
		move.w	#NOBJ*18,d0
		bra	_lcopy

; An undrawn tick after its frame wait ($4c108-$4c164 without the drawing): the stars, the
; objects and the weapons headup are pure drawing and left out; the rest runs with the
; drawing primitives skipped (_skip): the screen flashes ($4c166, random numbers and a
; sound), the HUD ($5923c), the countdown ($4c23a), the message line's timer ($4c7e6), the
; annunciators ($4fe80, sounds and counters by the frame counter), docking ($5a9d2). The
; swap only counts the frame ($74b2, the clock of 4c0be's every-8th and every-64th work).
_sktail		tst.w	($1206).w
		beq	.1
		jsr	$4c166
.1		jsr	$5923c
		jsr	$4c23a
		jsr	$4c7e6
		jsr	$4fe80
		jsr	$5a9d2
		addq.l	#1,($74b2).w
		rts

; the tick's stars to camera space ($4ad70: the stars and the second point set, read only
; by their drawing, $4ad5c and $4cec2): not in an undrawn tick (a render pass does it)
_t4ad70		move.w	d0,($1170).w
		btst	#0,_skipp(pc)
		bne	.no
		jmp	$4ad70
.no		rts

_sk44560	btst	#0,_skip(pc)		;bob
		bne	_skret
		btst	#0,_rec(pc)
		beq	.1
		bsr	_recbob
.1		bsr	_pinbob
		bsr	_cbob
		beq	_skret
		sub.w	20(a0),d0
		sub.w	22(a0),d1
		rts

	IFD	BOBCHK
BOBC		= CODEOFF+$7800			;calls, differing; the area before; the CPU's
_bobsv		movem.l	d2-d3/a1,-(a7)		;a1 the area, d7 rows-1 -> a0
		move.w	d7,d2
.r		moveq	#3,d3
.p		move.w	(a1),(a0)+
		move.w	(2,a1),(a0)+
		move.w	(4,a1),(a0)+
		lea	(8000,a1),a1
		dbf	d3,.p
		lea	(40-32000,a1),a1
		dbf	d2,.r
		movem.l	(a7)+,d2-d3/a1
		rts
_bobrs		movem.l	d2-d3/a1,-(a7)		;a0 -> the area
		move.w	d7,d2
.r		moveq	#3,d3
.p		move.w	(a0)+,(a1)
		move.w	(a0)+,(2,a1)
		move.w	(a0)+,(4,a1)
		lea	(8000,a1),a1
		dbf	d3,.p
		lea	(40-32000,a1),a1
		dbf	d2,.r
		movem.l	(a7)+,d2-d3/a1
		rts
	ENDC

; A bob ($44560: d0 x, d1 y, a0 the bob: planes 0-3, mask, hotspot x and y, words,
; rows) the blitter would draw unclipped, 1 or 2 words wide (the stars, the headup's
; small marks), drawn here by the CPU instead of four blits the CPU waits on; on AGA its
; 32-bit reads of the screen need fewer chip slots than the blitter's A, B, C and D. The
; game's blit: words+1 wide, A (the mask) and B (the plane) shifted by x, A's last word
; masked (so nothing carries into a row), D = A&B | ~A&C on each 8000-byte plane.
; Returns Z set when drawn (all registers kept), else Z clear for the game's blits.
_cbob		movem.l	d0-d7/a0-a6,-(a7)
		sub.w	(20,a0),d0		;the game's unclipped test
		sub.w	(22,a0),d1
		move.w	(26,a0),d2		;rows
		move.w	(24,a0),d5		;words
		cmp.w	#1,d1
		blt	.no
		move.w	d1,d3
		add.w	d2,d3
		cmp.w	#199,d3
		bgt	.no
		cmp.w	#1,d0
		blt	.no
		move.w	d5,d3
		lsl.w	#4,d3
		add.w	d0,d3
		cmp.w	#320,d3
		bgt	.no
		subq.w	#1,d5
		cmp.w	#1,d5
		bhi	.no			;0 or more than 2 words
		tst.w	d2
		ble	.no
		lea	_drawn(pc),a1		;a blit into the buffer, as _bwg2 notes it
		st	(a1)
		move.w	d0,d3
		bsr	_bwait			;nothing of the blitter's left to land
		move.w	d3,d0			;(it returns DMACONR in d0)
		add.w	d1,d1
		lea	$44222,a2
		move.w	(a2,d1.w),a1		;the row's offset (movea.w)
		add.l	($100c).w,a1
		move.w	d0,d3
		add.w	d3,d3
		lea	$4519c,a2
		add.w	(a2,d3.w),a1		;the first word
		moveq	#15,d6
		and.w	d0,d6			;the shift
		move.l	(16,a0),a2		;mask
		movem.l	(a0),a3-a6		;planes
		subq.w	#1,d2
		move.w	d2,d7			;rows-1
	IFD	BOBCHK
		move.l	_expmem(pc),a0		;test build: the screen area kept
		add.l	#BOBC+16,a0
		bsr	_bobsv
		move.l	a1,(1800-16,a0)
		move.l	(32,a7),a0		;the bob (a0 in the saved registers)
	ENDC
		tst.w	d5
		bne	.two
.r1		moveq	#0,d1			;one word: two words out
		move.w	(a2)+,d1
		swap	d1
		lsr.l	d6,d1			;the mask shifted over two words
		move.l	d1,d2
		not.l	d2
		move.w	(a3)+,d0
		swap	d0
		clr.w	d0
		lsr.l	d6,d0
		and.l	d1,d0
		move.l	(a1),d3			;plane 0
		and.l	d2,d3
		or.l	d0,d3
		move.l	d3,(a1)
		move.w	(a4)+,d0
		swap	d0
		clr.w	d0
		lsr.l	d6,d0
		and.l	d1,d0
		move.l	(8000,a1),d3
		and.l	d2,d3
		or.l	d0,d3
		move.l	d3,(8000,a1)
		move.w	(a5)+,d0
		swap	d0
		clr.w	d0
		lsr.l	d6,d0
		and.l	d1,d0
		move.l	(16000,a1),d3
		and.l	d2,d3
		or.l	d0,d3
		move.l	d3,(16000,a1)
		move.w	(a6)+,d0
		swap	d0
		clr.w	d0
		lsr.l	d6,d0
		and.l	d1,d0
		move.l	(24000,a1),d3
		and.l	d2,d3
		or.l	d0,d3
		move.l	d3,(24000,a1)
		lea	(40,a1),a1
		dbf	d7,.r1
		bra	.done
.two		moveq	#16,d5			;two words: three out, the third's shift
		sub.w	d6,d5
.r2		move.l	(a2)+,d1		;the mask's first two words out
		move.l	d1,d4
		lsr.l	d6,d1
		lsl.w	d5,d4			;its third: the low word's bits shifted out
		move.l	d1,d2
		not.l	d2
		move.w	d4,a0			;(restored at the end)
		move.l	(a3)+,d0		;plane 0
		bsr	.p2
		move.l	(a4)+,d0
		lea	(8000,a1),a1
		bsr	.p2
		move.l	(a5)+,d0
		lea	(8000,a1),a1
		bsr	.p2
		move.l	(a6)+,d0
		lea	(8000,a1),a1
		bsr	.p2
		lea	(40-24000,a1),a1
		dbf	d7,.r2
		bra	.done
.p2		move.l	d0,d3			;d0 the plane's row, d1/d2 the mask's first
		lsr.l	d6,d0			;two words and their inverse, a0 its third
		and.l	d1,d0
		move.l	(a1),d4
		and.l	d2,d4
		or.l	d0,d4
		move.l	d4,(a1)
		lsl.w	d5,d3
		move.w	a0,d0
		and.w	d0,d3
		not.w	d0
		and.w	(4,a1),d0
		or.w	d3,d0
		move.w	d0,(4,a1)
		rts
.done
	IFD	BOBCHK
		movem.l	(a7),d0-d7/a0-a6	;test build: the CPU's area kept, the
		bsr	.area			;screen's put back, the game's blits, and
		move.l	_expmem(pc),a0		;the two compared
		add.l	#BOBC+16+600,a0
		bsr	_bobsv
		move.l	_expmem(pc),a0
		add.l	#BOBC+16,a0
		bsr	_bobrs
		movem.l	(a7),d0-d7/a0-a6
		sub.w	(20,a0),d0
		sub.w	(22,a0),d1
		jsr	$44568
		bsr	_bwait
		movem.l	(a7),d0-d7/a0-a6
		bsr	.area
		move.l	_expmem(pc),a0
		add.l	#BOBC,a0
		addq.l	#1,(a0)
		lea	(16+600,a0),a2
		move.w	d7,d2
.c0		moveq	#3,d3
		move.l	a1,a3
.c1		cmpm.w	(a2)+,(a3)+
		bne	.bad
		cmpm.w	(a2)+,(a3)+
		bne	.bad
		cmpm.w	(a2)+,(a3)+
		bne	.bad
		lea	(8000-6,a3),a3
		dbf	d3,.c1
		lea	(40,a1),a1
		dbf	d2,.c0
		bra	.cx
.bad		addq.l	#1,(4,a0)
		movem.l	(a7),d0-d7/a0-a6
		move.l	_expmem(pc),a2
		add.l	#BOBC,a2
		move.w	d0,(8,a2)
		move.w	d1,(10,a2)
		move.l	a0,(12,a2)
		bsr	.area
		move.l	a1,(1804,a2)
		lea	(16+1200,a2),a0
		bsr	_bobsv
.cx
	ENDC
		movem.l	(a7)+,d0-d7/a0-a6
		cmp.w	d0,d0			;Z: drawn
		rts
	IFD	BOBCHK
.area		sub.w	(20,a0),d0		;a1 the area's first word, d7 rows-1
		sub.w	(22,a0),d1
		move.w	(26,a0),d7
		subq.w	#1,d7
		add.w	d1,d1
		lea	$44222,a2
		move.w	(a2,d1.w),a1
		add.l	($100c).w,a1
		add.w	d0,d0
		lea	$4519c,a2
		add.w	(a2,d0.w),a1
		rts
	ENDC
.no		movem.l	(a7)+,d0-d7/a0-a6
		moveq	#1,d7			;Z clear (d7 is the game's to set next)
		rts
_sk5ba8e	btst	#0,_skip(pc)		;character
		bne	_skret
		btst	#0,_rec(pc)
		beq	.1
		bsr	_recch
.1		bsr	_pinch
		lea	-60(a7),a7		;movem.l d0-a6,-(sp) under the return
		move.l	60(a7),(a7)
		movem.l	d0-a6,4(a7)
		move.w	($1050).w,d7
		rts
_sk5ba56	btst	#0,_skip(pc)		;string (its characters recorded each)
		bne	_skret
		move.w	($1052).w,d0
		add.w	d0,d0
		rts
_sk46b50	btst	#0,_skip(pc)		;a horizontal line on row d2
		bne	_skret
		btst	#0,_rec(pc)
		beq	.1
		bsr	_rechl
.1		add.w	d7,d7
		lea	$44222,a0
		rts
; The HUD line ($46b78) picks its case (d7) by writing the branch displacement at $46bbc
; from the table at $46d3e and taking the branch at $46bba. _hline keeps the displacement,
; _hline2 (at $46bb2) puts the target in a0, which the cases do not use, for a jmp (a0)
; at $46bba: from its own return address, so the same in any copy of the code.
_hline		btst	#0,_skip(pc)		;an undrawn tick (Enhanced framerate)
		bne	_skret
		btst	#0,_rec(pc)		;a vertical line: x d0, rows d1 to d2
		beq	.1
		bsr	_recvl
.1		add.w	d7,d7
		lea	$46d3e,a0
		move.l	a1,-(a7)
		lea	_hdisp(pc),a1
		move.w	(a0,d7.w),(a1)
		move.l	(a7)+,a1
		rts
_hline2		move.w	(a0,d0.w),d0		;$46bb2-$46bb7
		move.w	d0,d3
		move.l	(a7),a0			;$46bb8: the branch's displacement
		addq.l	#4,a0			;counts from $46bbc
		add.w	_hdisp(pc),a0
		rts
_hdisp		dc.w	0
_sk46912	btst	#0,_skip(pc)		;a point 2 rows high (the dust)
		bne	_skret
		cmp.w	#198,d1
		blt	.1
		move.w	#198,d1
.1		btst	#0,_rec(pc)
		beq	.2
		bsr	_recpt2
.2		addq.l	#4,(a7)			;on at $4691c
		rts
_sk46964	btst	#0,_skip(pc)
		bne	_skret
		btst	#0,_rec(pc)
		beq	.1
		bsr	_recpt
.1
		move.l	($100c).w,a1
		and.w	#15,d2
		rts
_sk4ced8	btst	#0,_skip(pc)		;target box
		bne	_skret
		bsr	_recall
		jmp	$443fe
_skret		addq.l	#4,a7			;back to the primitive's caller
		rts

; What a docked or launch frame draws into its buffer (_rec on): a point's word, a bob's
; words and rows (RLIST in ExpMem, per buffer: the count, then offset, words, rows); the
; next frame into that buffer gets only those back from the picture ($6e7ae, _rput).
; Anything else drawn, or too many, and it gets the whole picture.
RLIST		= CODEOFF+$10000		;2 x (2 + RMAX*6) bytes, to $10e14 (after PIC:
						;not in NOSE, which the launch builds
						;while the docked view's lists are valid)
RMAX		= 300
_recall		btst	#0,_rec(pc)		;drawn, not kept: all of it next time
		beq	.x
		move.l	a0,-(a7)
		lea	_rfull(pc),a0
		st	(a0)
		move.l	(a7)+,a0
.x		rts

; a0 the list's next entry for d2 offset, d3 words, d4 rows (saved and restored around)
_recadd		movem.l	d0/a0-a1,-(a7)
		move.l	_rlist(pc),a0		;the list being recorded: its count, entries
		move.w	(a0),d0
		cmp.w	_rmax(pc),d0
		bhs	.full
		addq.w	#1,(a0)
		lea	(2,a0),a1
		add.w	d0,d0			;6 bytes an entry
		add.w	d0,a1
		add.w	d0,d0
		add.w	d0,a1
		move.w	d2,(a1)+
		move.w	d3,(a1)+
		move.w	d4,(a1)+
		bra	.x
.full		lea	_rfull(pc),a0
		st	(a0)
.x		movem.l	(a7)+,d0/a0-a1
		rts

_recpt		movem.l	d0-d4,-(a7)		;d0 x, d1 y
		cmp.w	#319,d0
		bhi	.x
		cmp.w	#199,d1
		bhi	.x
		lsr.w	#4,d0
		add.w	d0,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d1,d2
		add.w	d0,d2
		moveq	#1,d3
		moveq	#1,d4
		bsr	_recadd
.x		movem.l	(a7)+,d0-d4
		rts

_recch		movem.l	d0-d4,-(a7)		;a character at $104e, $1050: 6 rows, its
		move.w	($1050).w,d1		;word and the next when it reaches it (the
		bmi	.x			;game draws none outside 0-190, 0-312)
		cmp.w	#190,d1
		bgt	.x
		move.w	($104e).w,d0
		bmi	.x
		cmp.w	#312,d0
		bgt	.x
		moveq	#1,d3
		moveq	#15,d2
		and.w	d0,d2
		cmp.w	#10,d2
		blt	.1
		moveq	#2,d3
.1		lsr.w	#4,d0
		add.w	d0,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d1,d2
		add.w	d0,d2
		moveq	#6,d4
		bsr	_recadd
.x		movem.l	(a7)+,d0-d4
		rts
_rechl		movem.l	d0-d4,-(a7)		;row d2: all of it
		cmp.w	#199,d2
		bhi	.all
		move.w	d2,d0
		lsl.w	#5,d2
		lsl.w	#3,d0
		add.w	d0,d2
		moveq	#20,d3
		moveq	#1,d4
		bsr	_recadd
		bra	.x
.all		bsr	_recall
.x		movem.l	(a7)+,d0-d4
		rts
_recvl		movem.l	d0-d4,-(a7)		;x d0, rows d1 to d2: x's word
		cmp.w	#319,d0
		bhi	.all
		cmp.w	d1,d2
		bge	.1
		exg	d1,d2
.1		cmp.w	#199,d1
		bhi	.all
		cmp.w	#199,d2
		bhi	.all
		move.w	d2,d4
		sub.w	d1,d4
		addq.w	#1,d4			;rows
		lsr.w	#4,d0
		add.w	d0,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d1,d2
		add.w	d0,d2
		moveq	#1,d3
		bsr	_recadd
		bra	.x
.all		bsr	_recall
.x		movem.l	(a7)+,d0-d4
		rts
_recpt2		movem.l	d0-d4,-(a7)		;d0 x, d1 y: rows y and y+1 (off the
		cmp.w	#319,d0			;screen: not kept)
		bhi	.all
		cmp.w	#198,d1
		bhi	.all
		lsr.w	#4,d0
		add.w	d0,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d1,d2
		add.w	d0,d2
		moveq	#1,d3
		moveq	#2,d4
		bsr	_recadd
		bra	.x
.all		bsr	_recall
.x		movem.l	(a7)+,d0-d4
		rts

_recbob		movem.l	d0-d5,-(a7)		;d0 x, d1 y, a0 the bob (hotspot, size)
		sub.w	(20,a0),d0
		sub.w	(22,a0),d1
		asr.w	#4,d0			;the first word
		move.w	(24,a0),d3
		addq.w	#1,d3			;words, one more for the shift
		tst.w	d0
		bpl	.1
		add.w	d0,d3
		moveq	#0,d0
.1		move.w	d0,d5
		add.w	d3,d5
		sub.w	#20,d5
		ble	.2
		sub.w	d5,d3
.2		tst.w	d3
		ble	.x
		move.w	(26,a0),d4
		addq.w	#1,d4
		tst.w	d1
		bpl	.3
		add.w	d1,d4
		moveq	#0,d1
.3		move.w	d1,d5
		add.w	d4,d5
		sub.w	#200,d5
		ble	.4
		sub.w	d5,d4
.4		tst.w	d4
		ble	.x
		add.w	d0,d0
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d1,d2
		add.w	d0,d2
		bsr	_recadd
.x		movem.l	(a7)+,d0-d5
		rts

; the back buffer for a docked or launch frame: what was drawn into it last time put back
; from the picture, or the whole picture; then recording
_rput		movem.l	d0-d7/a0-a6,-(a7)
		bsr	_bufidx
		bmi	.all
		lea	_rlast(pc),a0
		bsr	_bufok
		beq	.all1
		move.w	d0,d1
		add.w	d1,d1
		lea	_rfulls(pc),a1
		tst.b	(a1,d0.w)
		bne	.all1
		move.l	_expmem(pc),a0
		add.l	#RLIST,a0
		tst.w	d0
		beq	.b0
		lea	(RMAX*6+2,a0),a0
.b0		move.l	($100c).w,a1
		lea	$6e7ae,a2
		move.w	(a0)+,d7
		subq.w	#1,d7
		bmi	.done
		bsr	_runion
		beq	.e
		subq.w	#1,d3			;the union, in longs
		subq.w	#1,d4
.lr		move.w	d3,d5
		lea	(a2,d1.w),a3
		lea	(a1,d1.w),a4
.lw		move.l	(a3),(a4)
		move.l	(8000,a3),(8000,a4)
		move.l	(16000,a3),(16000,a4)
		move.l	(24000,a3),(24000,a4)
		addq.l	#4,a3
		addq.l	#4,a4
		dbf	d5,.lw
		add.w	#40,d1
		dbf	d4,.lr
		bra	.done
.e		move.w	(a0)+,d2		;offset
		move.w	(a0)+,d3		;words
		move.w	(a0)+,d4		;rows
		subq.w	#1,d4
.r		move.w	d3,d5
		subq.w	#1,d5
		lea	(a2,d2.w),a3
		lea	(a1,d2.w),a4
.w		move.w	(a3),(a4)
		move.w	(8000,a3),(8000,a4)
		move.w	(16000,a3),(16000,a4)
		move.w	(24000,a3),(24000,a4)
		addq.l	#2,a3
		addq.l	#2,a4
		dbf	d5,.w
		add.w	#40,d2
		dbf	d4,.r
		dbf	d7,.e
		bra	.done
.all1		move.l	d0,-(a7)
		jsr	$443b2			;the whole picture (the blitter)
		bsr	_bwait
		move.l	(a7)+,d0
.done
	IFD	RSCAN
		move.l	($100c).w,a1		;test build: the buffer against the
		lea	$6e7ae,a2		;picture, words different counted
		move.l	_expmem(pc),a3
		add.l	#RSCANV,a3
		addq.l	#1,(a3)
		move.w	#16000-1,d2
		moveq	#0,d3
.sc		cmpm.w	(a1)+,(a2)+
		beq	.sn
		addq.l	#1,d3
.sn		dbf	d2,.sc
		add.l	d3,(4,a3)
		tst.l	d3
		beq	.s0
		addq.l	#1,(8,a3)
.s0
	ENDC
		bsr	_recst
		movem.l	(a7)+,d0-d7/a0-a6
		rts
	IFD	RSCAN
RSCANV		= CODEOFF+$10e20		;frames, words different, frames with any
	ENDC
.all		jsr	$443b2			;neither buffer: no recording
		bsr	_bwait
		movem.l	(a7)+,d0-d7/a0-a6
		rts

; a0 a list's first entry, d7 its entries-1: ne and d1 offset, d3 longs, d4 rows when
; the box around them all (in longs: x0 and x1 odd words, the buffers being 2 mod 4, or
; even at the edges) is smaller than their areas added (a big object's faces overlap)
_runion		movem.l	d0/d2/d5-d7/a0/a3,-(a7)
		moveq	#0,d6			;the areas added
		move.w	#200,d1			;y0
		moveq	#0,d2			;y1
		moveq	#20,d3			;x0 (words)
		moveq	#0,d4			;x1
.u		moveq	#0,d0
		move.w	(a0)+,d0
		divu	#40,d0			;y; above it the byte in the row
		move.w	(a0)+,d5		;words
		move.w	(a0)+,a3		;rows
		cmp.w	d1,d0
		bge	.1
		move.w	d0,d1
.1		add.w	a3,d0
		cmp.w	d2,d0
		ble	.2
		move.w	d0,d2
.2		swap	d0
		lsr.w	#1,d0
		cmp.w	d3,d0
		bge	.3
		move.w	d0,d3
.3		add.w	d5,d0
		cmp.w	d4,d0
		ble	.4
		move.w	d0,d4
.4		move.w	a3,d0
		mulu	d5,d0
		add.l	d0,d6
		dbf	d7,.u
		move.w	d3,d0			;x0 down to odd, x1 up to odd
		subq.w	#1,d0
		bset	#0,d0
		bmi	.ev
		move.w	d4,d5
		bset	#0,d5
		cmp.w	#20,d5
		bgt	.ev
		move.w	d0,d3
		move.w	d5,d4
		bra	.al
.ev		bclr	#0,d3			;or to even (2 mod 4: each long 2 accesses)
		addq.w	#1,d4
		bclr	#0,d4
.al		sub.w	d1,d2			;rows
		ble	.no
		sub.w	d3,d4			;words
		ble	.no
		move.w	d2,d0
		mulu	d4,d0
		cmp.l	d6,d0
		bhs	.no
		move.w	d1,d0			;offset y0 * 40 + 2 * x0
		lsl.w	#5,d1
		lsl.w	#3,d0
		add.w	d0,d1
		add.w	d3,d1
		add.w	d3,d1
		lsr.w	#1,d4
		move.w	d4,d3			;longs
		move.w	d2,d4			;rows
		movem.l	(a7)+,d0/d2/d5-d7/a0/a3
		moveq	#1,d6			;(ne; d6 the caller's to set)
		rts
.no		movem.l	(a7)+,d0/d2/d5-d7/a0/a3
		cmp.w	d0,d0			;eq
		rts

; d0 the buffer: recording into its list, emptied
_recst		movem.l	d0/a0,-(a7)
		lea	_recb(pc),a0
		move.w	d0,(a0)
		move.l	_expmem(pc),a0
		add.l	#RLIST,a0
		tst.w	d0
		beq	.c0
		lea	(RMAX*6+2,a0),a0
.c0		clr.w	(a0)
		move.l	a0,-(a7)
		lea	_rlist(pc),a0
		move.l	(a7)+,(a0)
		move.w	#RMAX,(_rmax-_rlist,a0)
		lea	_rfull(pc),a0
		sf	(a0)
		lea	_rec(pc),a0
		st	(a0)
		movem.l	(a7)+,d0/a0
		rts

; The launch's gantry falling away (the back buffer for its frame h), with the ship's nose
; (the bob $322f6 at y 220 - 4h, x 0) drawn by the CPU in the same pass instead of the
; blitter (320 x 71, a third of a field): what was drawn into the buffer last time cleared,
; and the rows below e = max(n, the nose's bottom) it held; then each row above e written
; once: the gantry (rows 0 to n = 200 - 4h, from row 2h of the picture), the nose (rows 1 to
; 199, as the blit clips) over it or over black, or black; recording on
_p2put		movem.l	d0-d7/a0-a6,-(a7)
		move.w	_lh(pc),d1
		moveq	#0,d6			;d6 = n
		cmp.w	#46,d1
		bhi	.n
		move.w	d1,d2
		lsl.w	#2,d2
		move.w	#200,d6
		sub.w	d2,d6
.n		move.w	#255,d2			;e: the nose's bottom, 255 - 4h, at most 200
		lsl.w	#2,d1
		sub.w	d1,d2
		cmp.w	#200,d2
		ble	.bt
		move.w	#200,d2
.bt		cmp.w	d6,d2
		bge	.et
		move.w	d6,d2
.et		move.w	d6,-(a7)		;n
		move.w	d2,d6			;d6 = e
		bsr	_bufidx
		bmi	.all
		lea	_rlast(pc),a0
		bsr	_bufok
		beq	.all
		lea	_rfulls(pc),a1
		tst.b	(a1,d0.w)
		bne	.all
		move.l	_expmem(pc),a0		;its items cleared
		add.l	#RLIST,a0
		tst.w	d0
		beq	.b0
		lea	(RMAX*6+2,a0),a0
.b0		move.l	($100c).w,a1
		move.w	(a0)+,d7
		subq.w	#1,d7
		bmi	.rows
.e		move.w	(a0)+,d2
		move.w	(a0)+,d3
		move.w	(a0)+,d4
		subq.w	#1,d4
.r		move.w	d3,d5
		subq.w	#1,d5
		lea	(a1,d2.w),a4
.w		clr.w	(a4)
		clr.w	(8000,a4)
		clr.w	(16000,a4)
		clr.w	(24000,a4)
		addq.l	#2,a4
		dbf	d5,.w
		add.w	#40,d2
		dbf	d4,.r
		dbf	d7,.e
.rows		lea	_rn(pc),a0		;the rows below e it held
		add.w	d0,a0
		add.w	d0,a0
		move.w	(a0),d1
		move.w	d6,(a0)
		sub.w	d6,d1
		ble	.copy
		move.w	d0,-(a7)
		move.w	d1,d0
		move.w	d6,d1
		bsr	_rowoff
		move.l	($100c).w,a1
		add.w	d1,a1
		bsr	_clrrows
		move.w	(a7)+,d0
		bra	.copy
.all		move.w	d0,-(a7)		;not known: all below e cleared
		move.w	#200,d0
		sub.w	d6,d0
		move.w	d6,d1
		bsr	_rowoff
		move.l	($100c).w,a1
		add.w	d1,a1
		bsr	_clrrows
		move.w	(a7)+,d0
		bmi	.copy
		lea	_rn(pc),a0
		add.w	d0,a0
		add.w	d0,a0
		move.w	d6,(a0)
.copy		move.w	(a7)+,d2		;n
		move.w	d0,-(a7)
		bsr	_p2rows
		move.w	(a7)+,d0
.rec		tst.w	d0
		bmi	.x
		bsr	_recst
.x		movem.l	(a7)+,d0-d7/a0-a6
		rts

; d2 n, d6 e: rows 0 to e of the back buffer written (_p2put)
_p2rows		move.w	_lh(pc),d1		;the picture from row 2h
		move.w	d1,d4
		add.w	d1,d1
		bsr	_rowoff
		move.l	_expmem(pc),a0		;the picture's copy
		add.l	#PIC,a0
		add.w	d1,a0
		move.l	($100c).w,a1
		lsl.w	#2,d4			;t = 184 - 4h, the nose's top
		move.w	#184,d3
		sub.w	d4,d3
		move.w	d3,d4			;d4 its bottom, at most 200
		add.w	#71,d4
		cmp.w	#200,d4
		ble	.b
		move.w	#200,d4
.b		moveq	#1,d0			;d3 its first row drawn, from 1
		sub.w	d3,d0			;a3 its data's row there (200 bytes a row)
		bgt	.c
		moveq	#0,d0
.c		add.w	d0,d3
		move.w	d0,d1
		lsl.w	#7,d0
		lsl.w	#3,d1
		add.w	d1,d0
		add.w	d1,d1
		add.w	d1,d1
		add.w	d1,d1
		add.w	d1,d0
		move.l	_expmem(pc),a3
		add.l	#NOSE,a3
		add.w	d0,a3
		moveq	#0,d5			;d5 the row
.row		cmp.w	d6,d5
		bhs	.x
		cmp.w	d3,d5
		blt	.nn
		cmp.w	d4,d5
		bge	.nn
		cmp.w	d2,d5
		blt	.mg
		lea	(40,a3),a4		;the nose over black
		move.l	a1,a5
		moveq	#4-1,d7
.np		REPT	10
		move.l	(a4)+,(a5)+
		ENDR
		lea	(8000-40,a5),a5
		dbf	d7,.np
		bra	.nnx
.mg		move.l	a0,a4			;the nose over the gantry
		move.l	a1,a5
		lea	(40,a3),a6
		moveq	#4-1,d7
.mp		move.l	a3,a2
		moveq	#10-1,d0
.ml		move.l	(a2)+,d1
		not.l	d1
		and.l	(a4)+,d1
		or.l	(a6)+,d1
		move.l	d1,(a5)+
		dbf	d0,.ml
		lea	(8000-40,a4),a4
		lea	(8000-40,a5),a5
		dbf	d7,.mp
.nnx		move.w	d4,d0			;the nose's last row: its last word
		subq.w	#1,d0
		cmp.w	d0,d5
		bne	.nl
		bsr	.last
.nl		lea	(200,a3),a3
		bra	.next
.nn		move.l	a1,a5
		moveq	#4-1,d7
		cmp.w	d2,d5
		blt	.cp
		moveq	#0,d0			;black
.cl		REPT	10
		move.l	d0,(a5)+
		ENDR
		lea	(8000-40,a5),a5
		dbf	d7,.cl
		bra	.next
.cp		move.l	a0,a4			;the gantry
.cq		REPT	10
		move.l	(a4)+,(a5)+
		ENDR
		lea	(8000-40,a4),a4
		lea	(8000-40,a5),a5
		dbf	d7,.cq
.next		lea	(40,a0),a0
		lea	(40,a1),a1
		addq.w	#1,d5
		bra	.row
.x		rts
.last		move.w	_lh(pc),d1		;its row in the nose: d5 - 184 + 4h
		lsl.w	#2,d1
		move.w	d5,d0
		sub.w	#184,d0
		add.w	d1,d0
		move.w	d0,d1			;10 bytes a row
		lsl.w	#3,d0
		add.w	d1,d1
		add.w	d1,d0
		move.l	_expmem(pc),a2
		add.l	#NLAST,a2
		add.w	d0,a2
		move.w	(a2)+,d1
		not.w	d1
		lea	(38,a1),a5
		moveq	#4-1,d7
.lp		move.w	(a5),d0
		and.w	d1,d0
		or.w	(a2)+,d0
		move.w	d0,(a5)
		lea	(8000,a5),a5
		dbf	d7,.lp
		rts

; The ship's nose for the CPU's draw (_p2rows) built in ExpMem at NOSE: per row its mask,
; then its 4 planes, each 40 bytes shifted left a pixel (the blit at x 0 starts a pixel
; left of the screen, its first pixel cut; its last word, the screen's last 16 columns,
; kept apart in NLAST: the blit's next row starts with that word, and puts back what it
; read before the row's write landed, so it is drawn on the nose's last row only); and
; the dock picture copied to PIC, so that the gantry's rows are read from Fast RAM where
; there is some (only the writes in Chip RAM)
NOSE		= CODEOFF+$4000			;71 rows of 200 bytes
NLAST		= NOSE+71*200			;71 rows of the last word: mask, 4 planes
PIC		= CODEOFF+$8000			;32000 bytes
_nbuild		movem.l	d0-d4/a0-a4,-(a7)
		lea	$6e7ae,a0
		move.l	_expmem(pc),a1
		add.l	#PIC,a1
		move.w	#32000/16-1,d0
.pc		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		dbf	d0,.pc
		move.l	_expmem(pc),a1
		move.l	a1,a4
		add.l	#NLAST,a4
		add.l	#NOSE,a1
		lea	$322f6,a3
		moveq	#71-1,d4
		moveq	#0,d3			;the row's offset in the bob
.r		lea	_noff(pc),a2
		moveq	#5-1,d2
.p		moveq	#0,d0
		move.b	(a2)+,d0
		move.l	(a3,d0.w),a0
		add.w	d3,a0
		moveq	#9-1,d1
.l		move.l	(a0)+,d0
		add.l	d0,d0
		tst.b	(a0)
		bpl	.z
		addq.l	#1,d0
.z		move.l	d0,(a1)+
		dbf	d1,.l
		move.l	(a0)+,d0
		add.l	d0,d0
		move.w	d0,(a4)+		;the last word kept apart
		clr.w	d0
		move.l	d0,(a1)+
		dbf	d2,.p
		add.w	#40,d3
		dbf	d4,.r
		movem.l	(a7)+,d0-d4/a0-a4
		rts
_noff		dc.b	16,0,4,8,12		;the mask, then the planes
	EVEN

; d1 = d1 * 40
_rowoff		move.w	d2,-(a7)
		move.w	d1,d2
		lsl.w	#5,d1
		lsl.w	#3,d2
		add.w	d2,d1
		move.w	(a7)+,d2
		rts

_rn		dc.w	200,200			;per buffer: the rows from the top it holds

; the frame drawn: recording off, its buffer's state kept
_rstop		movem.l	d0/a0,-(a7)
		lea	_rec(pc),a0
		tst.b	(a0)
		beq	.x
		sf	(a0)
		move.w	_recb(pc),d0
		lea	_rfulls(pc),a0
		move.b	_rfull(pc),(a0,d0.w)
.x		movem.l	(a7)+,d0/a0
		rts

; The solar system chart ($4a290, program offset $497de) copies its whole picture ($6e7ae)
; into the back buffer every frame ($443b2, about a field on the a1200's blitter) and draws
; its points, planets, labels and the pointer on it. With ExpMem it puts back only what
; its last frame drew into that buffer (_rput); the picture's own text (a planet chosen,
; $4a550) makes the next frames copy it all.
_chent		bsr	_chinv
		move.l	a0,-(a7)		;$49df2: the chart's loop begins
		bsr	_rinval
		move.l	(a7)+,a0
		move.w	#0,$49f26
		rts
_chput		EXPT		;$4a406: the back buffer from the picture
		beq	.all
		bra	_rput
.all		jsr	$443b2
		bra	_bwait
_chswap		bsr	_rstop			;$4a542: the frame drawn
		move.l	a0,-(a7)
		lea	_lfc(pc),a0		;(tools/warhead.py lfps)
		addq.l	#1,(a0)
		move.l	(a7)+,a0
		btst	#0,_chmid(pc)
		bne	.m
		jmp	$5ad2a
.m		jmp	$5ad3e			;a frame between ticks: none counted

; The chart's frame ($4a290) is its tick: the buttons held (the zoom, the turn), the move
; to a chosen planet (16 steps, $1226), the blinking mark ($74b2 bit 1), at the 25 Hz pace
; ($4a400). Before the tick's frame, when the last frame's time says it is shown before
; the tick is due, a frame of the same scene ($4a4a8 on, nothing of the tick's): the
; pointer where the mouse is now, the move half a step on.
_chfr		move.l	a0,-(a7)		;$4a400: jsr $5af66
		lea	_nfrd(pc),a0
		move.l	#$4a4a8,(a0)+		;its drawing
		move.l	#$31d0e,(a0)		;its mark
		move.l	(a7)+,a0
_nfr		EXPT
		beq	.pace
		movem.l	d0-a6,-(a7)
		bsr	_tnow
		move.l	d0,d2
		sub.l	_chlast(pc),d0
		cmp.l	#4,d0
		bhi	.no
		mulu	#313,d0			;now, in lines from the last tick's field
		add.w	d1,d0
		sub.l	_chf0(pc),d2		;the last frame took (lines)
		mulu	#313,d2
		add.w	d1,d2
		sub.w	_chl0(pc),d2
		tst.w	($1226).w		;still: the frame between leaves out the
		bne	.est			;turn and projection (_chrot) and took
		move.w	_chmd(pc),d1		;what it took last time, or about half
		bne	.est1			;the tick's frame
		lsr.w	#1,d2
		bra	.est
.est1		move.w	d1,d2
.est		cmp.w	#313,d0
		bhs	.st
		move.w	#313,d0
.st		add.w	d2,d0
		cmp.w	#2*313-8,d0
		bhi	.no
		bsr	_vwait
		bsr	_tnow
		lea	_chm0(pc),a0
		move.l	d0,(a0)+
		move.w	d1,(a0)
		bsr	_chput
		move.w	($1226).w,d0		;the move: steps left k, drawn last at k
		beq	.still
		add.w	d0,d0			;h = 2k - 1 half steps, g = 32 - h
		subq.w	#1,d0
		moveq	#32,d1
		sub.w	d0,d1
		lea	($1228).w,a0		;to, from at +6
		lea	($1166).w,a1
		moveq	#2,d4
.ax		move.w	(6,a0),d3
		muls	d1,d3
		move.w	(a0)+,d2
		muls	d0,d2
		add.l	d2,d3
		asr.l	#5,d3
		neg.w	d3
		move.w	d3,(a1)+
		dbf	d4,.ax
		bra	.draw
.still		move.b	_chmkv(pc),d0		;the mark, as the tick's frame drew it
		beq	.nm
		move.l	_nfrm(pc),a0
		move.w	#160,d0
		move.w	#100,d1
		jsr	$44560
.nm		move.w	($122e).w,d0
		neg.w	d0
		move.w	d0,($1166).w
		move.w	($1230).w,d0
		neg.w	d0
		move.w	d0,($1168).w
		move.w	($1232).w,d0
		neg.w	d0
		move.w	d0,($116a).w
.draw		lea	_chmid(pc),a0
		st	(a0)
		move.l	_nfrd(pc),a0
		jsr	(a0)
		lea	_chmid(pc),a0
		sf	(a0)
		tst.w	($1226).w
		bne	.no
		bsr	_tnow			;its time, for the next one
		sub.l	_chm0(pc),d0
		mulu	#313,d0
		add.w	d1,d0
		sub.w	_chm0+4(pc),d0
		lea	_chmd(pc),a0
		move.w	d0,(a0)
.no		movem.l	(a7)+,d0-a6
		jsr	$5af66			;two fields after the last tick
		movem.l	d0-d1/a0,-(a7)
		lea	_chlast(pc),a0
		move.l	($101c).w,(a0)
		bsr	_tnow
		move.l	d0,(_chf0-_chlast,a0)
		move.w	d1,(_chl0-_chlast,a0)
		movem.l	(a7)+,d0-d1/a0
		rts
.pace		jmp	$5af66
_chlast		dc.l	-100			;the last tick's field
_chf0		dc.l	0			;... its frame's start: field, line
_chl0		dc.w	0
_chmid		dc.b	0,0
_nfrd		dc.l	0			;the screen's drawing ($116c on)
_nfrm		dc.l	0			;... and its blinking mark's bob

; The galaxy map (N; its loop $495bc, its frame $49958, program offset $48ea6) is the solar
; system chart's twin: the same patches, its drawing at $49b74, its mark $31cd6
_gment		bsr	_chinv			;$4959e: the map's loop begins
		move.l	a0,-(a7)
		bsr	_rinval
		move.l	(a7)+,a0
		move.l	#371902,(cop1lc+_custom)
		rts
_gmfr		move.l	a0,-(a7)		;$49aa6: jsr $5af66
		lea	_nfrd(pc),a0
		move.l	#$49b74,(a0)+
		move.l	#$31cd6,(a0)
		move.l	(a7)+,a0
		bra	_nfr
_gmproj		btst	#0,_chskip(pc)		;$49bd0: bsr $47204, bsr $476c2
		bne	.s
		jsr	$47204
.s		jmp	$476c2

; $4a4f0: the dots turned ($47172) and, at $4a504, projected ($47204) unless their inputs are
; those of the last time: the camera ($1166-$1170), the matrix ($1178, 9 words) and the
; count ($11aa); the planets moved ($49f36 every 4 ticks, _chorb), one chosen (_chsel) or
; the chart entered (_chent) and they are done again
_chrot		movem.l	d0-d1/a0-a1,-(a7)
		lea	($1166).w,a0
		lea	_chsig(pc),a1
		moveq	#0,d1			;ne: changed
		move.b	(_chsv-_chsig,a1),d0
		bne	.v
		moveq	#1,d1
.v		moveq	#6-1,d0
.c1		cmpm.w	(a0)+,(a1)+
		beq	.n1
		moveq	#1,d1
.n1		dbf	d0,.c1
		lea	($1178).w,a0
		moveq	#9-1,d0
.c2		cmpm.w	(a0)+,(a1)+
		beq	.n2
		moveq	#1,d1
.n2		dbf	d0,.c2
		move.w	($11aa).w,d0
		cmp.w	(a1),d0
		beq	.n3
		moveq	#1,d1
.n3		lea	_chskip(pc),a0
		sf	(a0)
		tst.w	d1
		bne	.do
		st	(a0)
		movem.l	(a7)+,d0-d1/a0-a1
		move.l	#21226,($10f2).w
		rts
.do		lea	($1166).w,a0		;the inputs kept
		lea	_chsig(pc),a1
		moveq	#6-1,d0
.k1		move.w	(a0)+,(a1)+
		dbf	d0,.k1
		lea	($1178).w,a0
		moveq	#9-1,d0
.k2		move.w	(a0)+,(a1)+
		dbf	d0,.k2
		move.w	($11aa).w,(a1)
		lea	_chsv(pc),a0
		st	(a0)
		movem.l	(a7)+,d0-d1/a0-a1
		jsr	$47172
		move.l	#21226,($10f2).w
		rts
_chproj		btst	#0,_chskip(pc)		;$4a504
		bne	.s
		jsr	$47204
.s		move.w	($1202).w,d0
		rts
_chmk		move.l	($74b2).w,d0		;$4a46e: the tick's mark kept
		move.l	a0,-(a7)
		lea	_chmkv(pc),a0
		btst	#1,d0
		sne	(a0)
		move.l	(a7)+,a0
		btst	#1,d0			;(Z for the beq after)
		rts
_chorb		bsr	_chinv			;$49e28
		jsr	$49f36
		move.w	#0,$49f26
		rts
_chinv		move.l	a0,-(a7)
		lea	_chsv(pc),a0
		sf	(a0)
		move.l	(a7)+,a0
		rts
_chsig		ds.w	16
_chsv		dc.b	0
_chskip		dc.b	0
_chmkv		dc.b	0,0
_chm0		dc.l	0			;a frame between's start: field, line
		dc.w	0
_chmd		dc.w	0			;... and its time (lines; 0 not known)
; The planets' tables ($4a7b6, program offset $49d04; from the chart's end, $49e3a, and two
; more) walk a system's records by their child counts, read with move.b 15(a0),d7 and
; tested with tst.w d7: the game leaves d7's upper byte 0 there. Drawn by the CPU (_cbob),
; the chart's pointer no longer sets d7 as the game's blit did, and an upper byte left by
; earlier code made the walk run past the records (a divide by zero at $4a6ee, on S in
; the chart)
_planets	moveq	#0,d7
		move.w	#6,($74aa).w
		rts

_chsel		bsr	_chinv
		move.l	a0,-(a7)		;$4a550: text into the picture
		bsr	_rinval
		move.l	(a7)+,a0
		move.l	#$6e7ae,($100c).w
		rts

; both buffers' lists given up (the launch's gantry scrolls)
_rinval		lea	_rvalid(pc),a0
		clr.w	(a0)
		rts

_rlist		dc.l	0			;the list recorded into
_rmax		dc.w	0			;... its entries at most
_rec		dc.b	0			;recording what is drawn
_rfull		dc.b	0			;... something not kept
_rfulls		dc.b	0,0			;per buffer
_recb		dc.w	0			;the buffer
_rlast		dc.l	0			;$101c at the last such frame
_rvalid		dc.w	0			;the buffers' lists valid

; The renderer's code ($45f18-$47e44, program offsets $3e8aa-$407d6: the span fill, the
; clipper, lines, rotation, projection, the object drawing) runs from ExpMem when there is
; some (Enhanced framerate): copied there after the patches, its calls out of it (the bob
; blit $44560, $459a0; found by a linear scan of the block) through jumps after the copy,
; and its entries from outside jumps to the copy (all at load time, before the program
; moves itself up $ab2). Its data stays where it is (absolute addresses; the seed $47bbc,
; read pc-relative, belongs to $47bbe, which is not an entry and runs in Chip RAM); an
; entry not listed runs the code in Chip RAM, unchanged but for the entries' jumps.
CODE0		= $45f18
CODE1		= $47e44
	IFD	VERIFY
CODEOFF		= $100000
	ELSE
CODEOFF		= 0
	ENDC

_reloc		move.l	_expmem(pc),d0
		beq	.done
		add.l	#CODEOFF,d0		;d0 = the copy
		move.l	d0,a1			;(at load time, $ab2 below where it runs)
		lea	CODE0-$ab2,a0
		move.w	#(CODE1-CODE0)/2-1,d1
.copy		move.w	(a0)+,(a1)+
		dbf	d1,.copy
		move.w	#$4ef9,(a1)		;after it: jmp $44560, jmp $459a0
		move.l	#$44560,2(a1)
		move.w	#$4ef9,6(a1)
		move.l	#$459a0,8(a1)
		lea	_bsrs(pc),a2
.bsr		moveq	#0,d1
		move.w	(a2)+,d1
		beq	.entries
		move.l	d0,a0
		add.l	d1,a0			;a bsr.w out of the block in the copy
		move.l	a1,d2
		add.w	(a2)+,d2		;its jump after the copy
		sub.l	a0,d2
		subq.l	#2,d2
		move.w	d2,2(a0)
		bra	.bsr
.entries	lea	_entries(pc),a2
	IFD	VERIFY
		lea	_eorig(pc),a3		;the test build keeps the entries' code
	ENDC
.entry		moveq	#0,d1
		move.w	(a2)+,d1
		beq	.fill
		lea	CODE0-$ab2,a0
		add.l	d1,a0
	IFD	VERIFY
		move.l	(a0),(a3)+
		move.w	4(a0),(a3)+
		move.l	a0,-(a7)
		move.w	#$4ef9,(a3)+
		move.l	d0,(a3)
		add.l	d1,(a3)+
		move.l	(a7)+,a0
	ENDC
		move.w	#$4ef9,(a0)+		;jmp to the copy
		add.l	d0,d1
		move.l	d1,(a0)
		bra	.entry
.fill		lea	_fillp(pc),a0
		add.l	#$46458-CODE0,d0
		move.l	d0,(a0)
.done		rts

_entries	dc.w	$46912-CODE0,$46964-CODE0,$46b50-CODE0,$46b78-CODE0
		dc.w	$46d62-CODE0,$46ed6-CODE0,$46f1a-CODE0,$46f4a-CODE0
		dc.w	$4700e-CODE0,$470c8-CODE0,$47172-CODE0,$47204-CODE0
		dc.w	$47268-CODE0,$473b6-CODE0,$473e0-CODE0,$47474-CODE0
		dc.w	$47696-CODE0,$476c2-CODE0,$476d0-CODE0,$47758-CODE0
		dc.w	$47838-CODE0,$47d50-CODE0,$47d70-CODE0,$47e32-CODE0,0
_bsrs		dc.w	$4773e-CODE0,0,$47826-CODE0,0,$478c4-CODE0,0,$47904-CODE0,0
		dc.w	$47950-CODE0,0,$4799e-CODE0,0,$47a10-CODE0,0,$47a4c-CODE0,0
		dc.w	$47a96-CODE0,0,$47ae0-CODE0,0,$46ece-CODE0,6,0
_fillp		dc.l	$46458			;the span fill, for _clip
	IFD	VERIFY
_eorig		dcb.w	24*6,0			;per entry: its code, the jump to the copy
_fillc		dc.l	0

; d0 = 0: the renderer's entries as the game has them (its code in Chip RAM), else the
; jumps to the copy
_vcode		movem.l	d0-d2/a0-a3,-(a7)
		move.l	_expmem(pc),d1
		beq	.done
		lea	_entries(pc),a2
		lea	_eorig(pc),a3
		tst.l	d0
		beq	.e
		addq.l	#6,a3
.e		moveq	#0,d1
		move.w	(a2)+,d1
		beq	.f
		lea	CODE0,a0
		add.l	d1,a0
		move.l	(a3),(a0)+
		move.w	4(a3),(a0)
		add.w	#12,a3
		bra	.e
.f		lea	_fillp(pc),a0
		move.l	#$46458,(a0)
		tst.l	d0
		beq	.fl
		move.l	_expmem(pc),d1
		add.l	#CODEOFF+$46458-CODE0,d1
		move.l	d1,(a0)
.fl		move.l	(_resload),a2
		jsr	(resload_FlushCache,a2)
.done		movem.l	(a7)+,d0-d2/a0-a3
		rts
	ENDC

; The polygon clipper ($465e6; d0 corners, a0 x and a1 y words) clips against the four
; screen edges in turn, each pass copying the corners inside, then fills ($46458) from the
; last pass's copy. With every corner on the screen the passes copy the polygon unchanged:
; fill it straight away (fewer than three corners: nothing, as after clipping).
_clip
	IFD	VERIFY
		btst	#0,_noclip(pc)		;the test build's reference drawing
		bne	.clip
	ENDC
		move.w	d0,d1
		subq.w	#1,d1
		bmi	.clip
		moveq	#0,d2
.in		cmp.w	#320,(a0,d2.w)
		bhs	.clip
		cmp.w	#200,(a1,d2.w)
		bhs	.clip
		addq.w	#2,d2
		dbf	d1,.in
		addq.l	#4,a7			;not back into the clipper
		cmp.w	#2,d0
		bgt	.fill
		rts
.fill		move.l	_fillp(pc),-(a7)
		rts
.clip		add.w	d0,d0			;the clipper, as it begins
		move.w	d0,d5
		move.w	d5,d7
		rts
_seqd		bsr	_noskip
		move.w	d0,($763c).w
		jmp	$5ca68
_seqg		bsr	_noskip
		jmp	$5ca68
_noskip		move.l	a0,-(a7)
		lea	_skip(pc),a0
		sf	(a0)
		sf	(_skipp-_skip,a0)
		move.l	(a7)+,a0
		rts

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

; A sound start ($5c60a ...) on a playing channel stops its DMA, sets the period to 124
; and waits ($5c58a: 2000 rounds of a CPU loop, 13 ms on the A500; 211 lines in 1.4)
; before starting the new sample: the stop takes effect after the sample playing (at
; most about 4 lines at a period of 1000) and one of 124 (half a line). With CUSTOM1 on a
; 68020 or better 8 lines, so a restart, also in the vertical blank, no longer holds the
; CPU for two thirds of a field.
_delay8		movem.l	d0-d1,-(a7)
		moveq	#8-1,d1
		bra	_delay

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

