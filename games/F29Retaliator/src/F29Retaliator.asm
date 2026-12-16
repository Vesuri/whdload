;*---------------------------------------------------------------------------
; Program:	F29Retaliator.asm
; Contents:	Slave for "F-29 Retaliator" (c) 1989 Ocean
; Author:	DJ Mike
; Version:	3.0b
; Requires:	WHDLoad 19+, 512k chip ram
; Copyright:	Public Domain
; Language:	68000 Assembler
; Translator:	vasm
;---------------------------------------------------------------------------*
; History:
; Version 3.0b (2026-12-16) by Vesuri
; - Real-time speed (CUSTOM1) replaces the frame delay: the enhanced
;   framerate on a 68020 or better, a real-time cap on a 68000
; Version 2.0 (2025-11-20) by DJ Mike
; - Patch rewritten
; - Two more versions supported (Polish release, 1-disc US release)
; - Startup crashes/black screen fixed (Mantis issue #334)
; - New RawDIC imager which extracts data to real files
; - Game exe fully decrypted by imager (removes some self-modifying code)
; - Pilot and highscore saves optimised
; - Quit key now works on 68000 machines
; - CPU-dependent loops in sound player fixed
; - Self-modifying code in text draw routine fully fixed
; - Missing blitter waits added
; - Uses of TRAPV fully removed
; - Stack and draw code relocated to fast memory if available
; - Optional frame delay/speed limiter added
; - Registration requirement removed
; - New icon made
; - Manual included
; - Source code included
;---------------------------------------------------------------------------*
;SLVDEBUG
		INCDIR	"Include:"
		INCLUDE	whdload.i
		INCLUDE	whdmacros.i

		IFD BARFLY
		OUTPUT	"F29Retaliator.slave"
		BOPT	O+			;enable optimizing
		BOPT	OG+			;enable optimizing
		BOPT	ODd-			;disable mul optimizing
		BOPT	ODe-			;disable mul optimizing
		BOPT	w4-			;disable 64k warnings
		BOPT	wo-			;disable warnings
		SUPER				;disable supervisor warnings
		ENDC

LOADERADDR_PAL	equ	$e08
LOADERADDR_US	equ	$1608
GAMEADDR_PAL	equ	$720e
GAMEADDR_US	equ	$7a10
BASEMEM_SIZE	equ	$80000
EXPMEM_STACK	equ	$4000			; text plot code, relocated draw code, stack
EXPMEM_SIZE	equ	$8000			; then the enhanced framerate's object tables

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	19			;ws_Version
		dc.w	WHDLF_NoError|WHDLF_ClearMem|WHDLF_EmulDivZero
		dc.l	BASEMEM_SIZE		;ws_BaseMemSize
		dc.l	0
		dc.w	_Start-_base		;ws_GameLoader
		dc.w	_data-_base
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$5d			;ws_keyexit = Num *
_expmem		dc.l	-EXPMEM_SIZE		;ws_ExpMem (OPTIONAL)
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info
		dc.w	0                       ;ws_kickname
		dc.l	0                       ;ws_kicksize
		dc.w	0                       ;ws_kickcrc
		dc.w	_config-_base		;ws_config
		
_name		dc.b	"F-29 Retaliator",0
_copy		dc.b	"1989 Ocean Software",0
_info		dc.b	"Installed and fixed by",10,"Dark Angel & DJ Mike",10
		dc.b	"Enhanced by Vesuri",-1
	IFD	SLVDEBUG
		dc.b	"!!! WARNING !!! DEBUG BUILD !!! "
	ENDIF
		dc.b	"Version 3.0b (16.12.2026)",0
		dc.b	"$VER: F29Retaliator.Slave 3.0b (16.12.2026)",0
		even
_config
		dc.b	"C1:B:Enhanced framerate (68020+);"
		dc.b	0
		even

; PL_SA $addr1,$addr2 - shortcut for "PL_S addr1,addr2-addr1"
PL_SA		MACRO
	IFNE	NARG-2
		FAIL	arguments "PL_SA addr1 addr2"
	ENDC
		PL_S	\1,\2-\1
		ENDM

; PL_PSSA $addr1,_Subroutine,$addr2 - shortcut for "PL_PS addr1,_Subroutine" then "PL_SA addr1+6,addr2"
PL_PSSA		MACRO
	IFNE	NARG-3
		FAIL	arguments "PL_PSSA addr1 routine addr2"
	ENDC
		PL_PS	\1,\2
		PL_SA	(\1+6),\3
		ENDM

STARTRASTERWAIT	MACRO
		IFNE	NARG-1
			FAIL	arguments "STARTRASTERWAIT lines"
		ENDC
		movem.l	d0-d1,-(sp)
		move.l	#(\1)-1,d1
		bra	_RasterWait
		ENDM
_RasterWait	
.int2w1		move.b	(_custom+vhposr),d0
.int2w2		cmp.b	(_custom+vhposr),d0
		beq	.int2w2
		dbf	d1,.int2w1
		movem.l	(sp)+,d0-d1
		rts

; Push WHDL-modified registers onto stack
PUSHWHD		MACRO
		movem.l	d0-d1/a0-a2,-(sp)
		ENDM

; Pop WHDL-modified registers from stack
POPWHD		MACRO
		movem.l	(sp)+,d0-d1/a0-a2
		ENDM

; Push all registers onto stack (except a7)
PUSHALL		MACRO
		movem.l	d0-d7/a0-a6,-(sp)
		ENDM

; Pop all registers from stack (except a7)
POPALL		MACRO
		movem.l	(sp)+,d0-d7/a0-a6
		ENDM

;------------------------------------------------------------------------------

_Start		lea	(_resload,pc),a1
		move.l	a0,(a1)			;save for later
		move.l	a0,a2

		lea     (_CustomTags,pc),a0
                jsr     (resload_Control,a2)
		; Real-time speed: CUSTOM1, the enhanced framerate on a 68020 or better
		move.l	_Custom1(pc),d0
		beq	.noEnh
		move.l	_AttnFlags(pc),d0
		btst	#1,d0				; AFB_68020
		beq	.noEnh
		lea	_Enhanced(pc),a0
		st	(a0)
.noEnh		bsr	_EnMeasure

		; Clear palette
		lea	$dff180,a0
		moveq	#32-1,d0
.clr		move.w	#0,(a0)+
		dbf	d0,.clr

		move.l	_expmem(pc),d0
		beq	.noExpMem
		; Set base address for char plot routine reloc
		lea	_CharPlotBaseAddr(pc),a0
		move.l	d0,(a0)
		; SP to fast mem
		add.l	#EXPMEM_STACK,d0
		move.l	d0,sp
		lea	_EnBuf(pc),a0			; the enhanced framerate's object tables
		move.l	d0,(a0)
		lea	_EnCurTab(pc),a0
		move.l	d0,(a0)+
		add.l	#OBJ_N*OE_SIZE,d0
		move.l	d0,(a0)
.noExpMem
		move.l	_resload(pc),a2
		; Look for US loader exe file first
		lea	_Loader_US(pc),a0
		jsr	resload_GetFileSize(a2)
		tst.l	d0
		beq	.pal

		; US version
		; Load+patch loader
		lea	_Loader_US(pc),a0
		lea	LOADERADDR_US,a3			; a3 = loader addr
		lea	GAMEADDR_US,a4				; a4 = game addr
		move.l	a3,a1
		jsr	resload_LoadFileDecrunch(a2)
		lea	_PL_Loader_US(pc),a0
		move.l	a3,a1
		jsr	resload_Patch(a2)
		; Load+patch game
		lea	_Game_US(pc),a0
		move.l	a4,a1
		jsr	resload_LoadFileDecrunch(a2)
		; Check that game code is as expected
		cmp.l	#$69ce50f9,($28,a4)
		bne	_WrongVer
		cmp.l	#$1106c,($2c,a4)
		bne	_WrongVer
		lea	_PL_Game_US(pc),a0
		move.l	a4,a1
		jsr	resload_Patch(a2)
		lea	_EnA_US(pc),a0
		lea	_PL_Game_US_Enh(pc),a1
		move.l	a3,-(sp)			; the loader
		lea	_PL_Game_US_Fast(pc),a3
		bsr	_EnSetup
		move.l	(sp)+,a3
		bra	.runGame

.pal		; assume one of the PAL/Europe versions
		; Load loader+game
		lea	_Loader_PAL(pc),a0
		lea	LOADERADDR_PAL,a3			; a3 = loader addr
		lea	GAMEADDR_PAL,a4				; a4 = game addr
		move.l	a3,a1
		jsr	resload_LoadFileDecrunch(a2)
		lea	_Game_PAL(pc),a0
		move.l	a4,a1
		jsr	resload_LoadFileDecrunch(a2)
		; check for "Demo 2" exe (very early release)
		cmp.l	#$12024ef9,($28,a3)
		beq	.demo
		; assume later pal version
		; but make sure
		cmp.l	#$30390000,($28,a3)
		bne	_WrongVer
		lea	_PL_Loader_PAL(pc),a0
		move.l	a3,a1
		jsr	resload_Patch(a2)
		lea	_PL_Game_PAL(pc),a0
		move.l	a4,a1
		jsr	resload_Patch(a2)
		lea	_EnA(pc),a0
		lea	_PL_Game_PAL_Enh(pc),a1
		move.l	a3,-(sp)			; the loader
		lea	_PL_Game_PAL_Fast(pc),a3
		bsr	_EnSetup
		move.l	(sp)+,a3
		bra	.runGame
.demo		; demo early release
		lea	_PL_Loader_Demo(pc),a0
		move.l	a3,a1
		jsr	resload_Patch(a2)
		lea	_PL_Game_Demo(pc),a0
		move.l	a4,a1
		jsr	resload_Patch(a2)
		lea	_EnA_Demo(pc),a0
		lea	_PL_Game_Demo_Enh(pc),a1
		move.l	a3,-(sp)			; the loader
		lea	_PL_Game_Demo_Fast(pc),a3
		bsr	_EnSetup
		move.l	(sp)+,a3
.runGame
		move.l	_resload(pc),a2
		; if expmem present, relocate some draw code
		move.l	_expmem(pc),d0
		beq	.noExpReloc
		move.l	_DrawRelocAddr(pc),a5
		move.l	a5,a0					; a0 = src
		add.l	#$400,d0
		move.l	d0,a1					; a1 = exp dest
		move.l	#$1a7e,d1				; d1 = loops, size $34fe
.relocDraw1	move.w	(a0)+,(a1)+
		dbra	d1,.relocDraw1
		; patch original routine
		move.l	a5,a0
	; debugging - move.w #1,$100
	; move.w	#$11fc,(a0)+
	; move.l	#$00010100,(a0)+
		move.w	#$4ef9,(a0)+
		move.l	d0,(a0)

.noExpReloc
		; create code for SMC fixes
		bsr	_SMCCharPlotCreatePerms
		jsr	resload_FlushCache(a2)
		; Call initial setup routine in loader (same offset in all versions)
		move.l	a4,-(sp)
		jsr	(8,a3)
		movea.l	(sp)+,a4
		; run game
		jmp	(a4)

; Loaded to $e08
_PL_Loader_PAL	PL_START
		PL_W	$3e0,1				; df0 available
		PL_L	$3f0,$70014e75			; pass disk 1/2 check
		PL_P	$a2,_LoadFile			; replace disk file load
		PL_R	$5a4				; disable drive access
		PL_R	$5b4				; disable drive access
		PL_R	$5d2				; disable drive access
		PL_R	$5ee				; disable drive access
		PL_SA	$ef0,$f08			; skip drive access
		PL_L	$714,$70004e75			; disable track load
		PL_R	$996				; disable track save
		PL_PS	$1092,_KeybCheckLdr		; add quit key support
		PL_END

; Loaded to $e08
_PL_Loader_Demo
		PL_START
		PL_W	$3f8,1				; df0 available
		PL_L	$408,$70014e75			; pass disk 1/2 check
		PL_P	$ba,_LoadFile			; replace disk file load
		PL_R	$586				; disable drive access
		PL_R	$596				; disable drive access
		PL_R	$5ae				; disable drive access
		PL_R	$5ca				; disable drive access
		PL_SA	$ec4,$edc			; skip drive access
		PL_L	$6f0,$70004e75			; disable track load
		PL_R	$972				; disable track save
		PL_PS	$1066,_KeybCheckLdr		; add quit key support
		PL_END

; Patches for US loader. Loaded to $1608.
_PL_Loader_US	PL_START
		PL_W	$4b6,1				; df0 available
		PL_L	$4c4,$70014e75			; pass disk 1/2 check
		PL_P	$be,_LoadFile			; replace disk file load
		PL_R	$642				; disable drive access
		PL_R	$652				; disable drive access
		PL_R	$66a				; disable drive access
		PL_R	$686				; disable drive access
		PL_SA	$f56,$f6e			; skip drive access
		PL_L	$7ac,$70004e75			; disable track load
		PL_R	$a22				; disable track save
		PL_PS	$10f8,_KeybCheckLdr		; add quit key support
		PL_END

_KeybCheckLdr	move.b	$bfec01,d1
		move.b	d1,d0
		not.b	d0
		ror.b	#1,d0
		cmp.b	_keyexit(pc),d0
		beq	_exit
		rts

; replace game file load
; d1 = filename ptr
; d2 = dest addr
; registers d0-d5/a0-a2 are safe
_LoadFile	move.l	d2,a1				; a1 = addr
		; convert filename to hash
		move.l	d1,a2
		move.l	a2,a0
		moveq	#-1,d0
.nameSize	addq.l	#1,d0
		tst.b	(a0)+
		bne	.nameSize
		move.l	d0,d5
		moveq	#0,d1
		moveq	#0,d2
		moveq	#0,d3
		moveq	#0,d4
		subq.w	#1,d0
		move.l	a2,a0
.nameHash	move.b	(a0)+,d4
		add.b	d4,d1
		ror.b	d4,d1
		eor.b	d4,d2
		rol.b	#1,d2
		mulu.w	d0,d4
		sub.l	d4,d3
		dbra	d0,.nameHash
		move.l	d5,d0
		lsl.l	#8,d0
		move.b	d1,d0
		lsl.l	#8,d0
		move.b	d2,d0
		lsl.l	#8,d0
		move.b	d3,d0				; d0 = name hash
		lea	_DataFilename(pc),a0
		bsr	_BytesToAscii			; put hash in filename
		move.l	_resload(pc),a2
		jsr	resload_LoadFileDecrunch(a2)
		moveq	#1,d0				; 1 = file found
		rts

; PAL game patches - loaded to $720e
_PL_Game_PAL	PL_START
		PL_SA	$0,$14				; skip trap code
		PL_PS	$121aa,_CRCCheck		; wire protection code crc result
		PL_R	$26c82				; disable expmem check (used for caching files)
		PL_SA	$620,$62a			; bypass NTSC check
		PL_PS	$fbfe,_KeybCheckGame		; check keys in game
		PL_PS	$f350,_FixMemOffset		; fix bad use of SSP for end of chip mem
		PL_PS	$db10,_BlitWaitFix		; Missing blitter wait
		PL_PS	$db56,_BlitWaitFix2		; Missing blitter wait
		PL_PSSA	$2b34,_PolygonFacing,$2b50	; test the whole polygon's winding
		PL_PSSA	$2b5e,_PolygonFacing,$2b7a	; same test before viewport clipping
		PL_IFC1
		PL_PS	$a8c,_RealTimeCap		; real time on a 68000
		PL_GA	$fb90,_FrameCountAddr
		PL_ENDIF
		; Pilot/highscores
		PL_SA	$12c78,$12ca2			; skip disk part of pilot load
		PL_P	$12ca8,_LoadPilot		; add load of pilot data
		PL_SA	$12cca,$12cd8			; skip disk part of pilot save
		PL_P	$12cde,_SavePilot		; add save of pilot data (also skip game doing it 3 times!)
		PL_SA	$12dce,$12df8			; skip disk part of highs load
		PL_P	$12dfe,_LoadHighs		; add load of highs data
		PL_SA	$12e0a,$12e18			; skip disk part of highs save
		PL_P	$12e1e,_SaveHighs		; add save of highs data
		; Empty loops in sound player
		PL_PSS	$23a1c,_EmptyDbf180,2
		PL_PSS	$23aa4,_EmptyDbf64,2
		; Protection checks
		PL_PSSA	$13f72,.Copylock,$148c8		; pass copylock check
		PL_B	$6b6,$60			; always pass protection field check
		PL_B	$958,$60			; always pass protection field check
		; Buttonwaits
		PL_PSSA	$11a,.OceanButtonWait,$122
		PL_PSSA	$140,.TitleButtonWait,$148
		PL_PS	$13f00,.MissionButtonWait
		; One routine uses TRAPV calls to exit the routine if overflow flag set,
		; after 6 possible-overflow instructions.
		; The trap is simply "jmp (a3)", and a3 is either $2482 or $2486.
		; Because the onward routine tries to exit by skipping exception frame,
		; this fails on anything above 68000 due to extra 2 bytes.
		; By moving the "jmp (a3)" up to $248c, it is possible to change
		; TRAPV -> BVS (as all distances are then < $7f).
		; Change @ $2486: "lea (14,sp)" ($4fef000e) -> "addq #8,sp" ($504f)
		; so we can shrink instructions to fit in the "jmp (a3)".
		PL_W	$244a,$6940			; trapv -> bvs $248c
		PL_W	$2454,$6936			; trapv -> bvs $248c
		PL_W	$2464,$6926			; trapv -> bvs $248c
		PL_W	$2468,$6922			; trapv -> bvs $248c
		PL_W	$246e,$691c			; trapv -> bvs $248c
		PL_W	$2474,$6916			; trapv -> bvs $248c
		PL_W	$2486,$504f			; lea (14,sp),sp -> addq #8,sp
		PL_L	$2488,$70ff4e75			; moveq #-1,d0; rts (shift by -2)
		PL_W	$248c,$4ed3			; jmp (a3) at branch point
		; Text plot SMC @ $114e0 fixes
		PL_PSSA	$114ea,_SetCharPlotPerm,$1150e	; change text plot permutation
		PL_W	$1156a,$5239			; addq.b #1,$18b00 (moved from end of routine)
		PL_L	$1156c,$00018b00
		PL_L	$11570,$2f3a0004		; move.l (+4,pc),-(sp)
		PL_W	$11574,$4e75			; rts
		PL_L	$11576,0			; reserved for permutation address in expmem
		; addresses needed in patch code
		PL_GA	$11590,_CharPlotOrigCodeAddr
		PL_GA	$11576,_CharPlotVariantAddr
		PL_GA	$31fa,_DrawRelocAddr
		PL_END

; pass copylock check
.Copylock	move.l	#$22e85ed7,d0
		rts
; button waits
.OceanButtonWait
		bsr	_TimedButtonWait
		move.b	#$10,$10494
		rts
.TitleButtonWait
		bsr	_TimedButtonWait
		move.w	#1,$1758e
		rts		
.MissionButtonWait
		bsr	_TimedButtonWait
		jmp	GAMEADDR_PAL+$fcc6

; Patchlist for "Demo 2" early release of game. Loaded to $720e.
_PL_Game_Demo	PL_START
		PL_SA	$0,$14				; skip trap code
		PL_SA	$5e0,$5ea			; bypass NTSC check
		PL_PS	$fc1e,_KeybCheckGame		; check keys in game
		PL_R	$f20c				; remove drive access
		PL_PS	$f2f0,_FixMemOffset		; fix bad use of SSP for end of chip mem
		PL_PS	$dade,_BlitWaitFix		; Missing blitter wait
		PL_PSS	$db1c,.BlitWaitFix2,2		; Missing blitter wait
		PL_PSSA	$2aa2,_PolygonFacing,$2abe	; $2b34
		PL_PSSA	$2acc,_PolygonFacing,$2ae8	; $2b5e
		PL_IFC1
		PL_PS	$9ba,_RealTimeCap		; real time on a 68000
		PL_GA	$fbb0,_FrameCountAddr
		PL_ENDIF
		; Pilot/highscores
		PL_SA	$12834,$1285e			; skip disk part of pilot load
		PL_P	$12864,_LoadPilot		; add load of pilot data
		PL_SA	$12870,$1287e			; skip disk part of pilot save
		PL_P	$12884,_SavePilot		; add save of pilot data (also skip game doing it 3 times!)
		PL_SA	$12898,$128c2			; skip disk part of highs load
		PL_P	$128c8,_LoadHighs		; add load of highs data
		PL_SA	$128d4,$128e2			; skip disk part of highs save
		PL_P	$128e8,_SaveHighs		; add save of highs data
		; Empty loops in sound player
		PL_PSS	$22e06,_EmptyDbf180,2
		PL_PSS	$22e7e,_EmptyDbf64,2
		; Protection checks
		PL_PSSA	$13dbc,.Copylock,$14712		; pass copylock check
		PL_B	$87e,$60			; always pass protection field check
		; Buttonwaits
		PL_PSSA	$11c,.OceanButtonWait,$124
		PL_PSSA	$148,.TitleButtonWait,$150
		PL_PSSA	$174f8,_TimedButtonWait,$17502
		PL_PS	$174b2,.FireSkipCreditsScroll
		PL_PSSA	$1752e,_TimedButtonWait,$17538
		PL_P	$17578,.IntroLastButtonWait
		PL_PS	$13d4c,.MissionButtonWait
		; One routine uses TRAPV calls to exit the routine if overflow flag set,
		; after 6 possible-overflow instructions.
		; The trap is simply "jmp (a3)", and a3 is either $2482 or $2486.
		; Because the onward routine tries to exit by skipping exception frame,
		; this fails on anything above 68000 due to extra 2 bytes.
		; By moving the "jmp (a3)" up to $23fa, it is possible to change
		; TRAPV -> BVS (as all distances are then < $7f).
		; Change @ $2486: "lea (14,sp)" ($4fef000e) -> "addq #8,sp" ($504f)
		; so we can shrink instructions to fit in the "jmp (a3)".
		PL_W	$23b8,$6940			; trapv -> bvs $23fa
		PL_W	$23c2,$6936			; trapv -> bvs $23fa
		PL_W	$23d2,$6926			; trapv -> bvs $23fa
		PL_W	$23d6,$6922			; trapv -> bvs $23fa
		PL_W	$23dc,$691c			; trapv -> bvs $23fa
		PL_W	$23e2,$6916			; trapv -> bvs $23fa
		PL_W	$23f4,$504f			; lea (14,sp),sp -> addq #8,sp
		PL_L	$23f6,$70ff4e75			; moveq #-1,d0; rts (shift by -2)
		PL_W	$23fa,$4ed3			; jmp (a3) at branch point
		; Text plot SMC @ $11430 fixes
		PL_PSSA	$1143a,_SetCharPlotPerm,$1145e	; change text plot permutation
		PL_W	$114ba,$5239			; addq.b #1,$18a50 (moved from end of routine)
		PL_L	$114bc,$00018a50
		PL_L	$114c0,$2f3a0004		; move.l (+4,pc),-(sp)
		PL_W	$114c4,$4e75			; rts
		PL_L	$114c6,0			; reserved for permutation address in expmem
		; addresses needed in patch code
		PL_GA	$114e0,_CharPlotOrigCodeAddr
		PL_GA	$114c6,_CharPlotVariantAddr
		PL_GA	$41a4,_DrawRelocAddr
		PL_END

.BlitWaitFix2	bsr	_BlitWait
		move.w	#$ffff,$dff044
		rts

; pass copylock check
.Copylock	move.l	#$791efe87,d0
		rts
; button waits
.OceanButtonWait
		bsr	_TimedButtonWait
		move.b	#$10,$1084c
		rts
.TitleButtonWait
		bsr	_TimedButtonWait
		move.w	#1,$1752a
		rts		
.MissionButtonWait
		bsr	_TimedButtonWait
		jmp	GAMEADDR_PAL+$fce6
.FireSkipCreditsScroll
		bsr	_ButtonCheck
		beq	.noFire
		bra	.done
		; original code
.noFire		tst.b	$16ee7				; keyb check
.done		rts
.IntroLastButtonWait
		jsr	GAMEADDR_PAL+$1757e
		bra	_TimedButtonWait

; Patches for US game exe. Loaded to $7a10.
_PL_Game_US	PL_START
		PL_SA	$0,$12				; skip trap code
		PL_PS	$124aa,_CRCCheck		; wire protection code crc result
		PL_R	$27074				; disable expmem check (used for caching files)
		PL_PS	$fd8e,_KeybCheckGame		; check keys in game
		PL_R	$27682				; disable cache check
		PL_NOPS	$62,1				; remove cache disable trap
		PL_NOPS	$6f6,1				; remove cache enable trap
		PL_NOPS	$adc,1				; remove cache disable trap
		PL_NOPS	$100a8,1			; remove cache disable trap
		PL_PS	$d872,_BlitWaitFix		; Missing blitter wait
		PL_PS	$d8b8,_BlitWaitFix2		; Missing blitter wait
		PL_PSSA	$2b90,_PolygonFacing,$2bac	; $2b34
		PL_PSSA	$2bba,_PolygonFacing,$2bd6	; $2b5e
		PL_IFC1
		PL_PS	$abe,_RealTimeCap		; real time on a 68000
		PL_GA	$fd20,_FrameCountAddr
		PL_ENDIF
		; Pilot/highscores
		PL_SA	$12f22,$12f58			; skip disk part of pilot load
		PL_P	$12f5e,_LoadPilot		; add load of pilot data
		PL_SA	$12f6a,$12f70			; skip disk part of pilot save
		PL_P	$12f76,_SavePilot		; add save of pilot data (also skip game doing it 3 times!)
		PL_SA	$13056,$1308c			; skip disk part of highs load
		PL_P	$13092,_LoadHighs		; add load of highs data
		PL_SA	$1309e,$130b0			; skip disk part of highs save
		PL_P	$130b6,_SaveHighs		; add save of highs data
		; Empty loops in sound player
		PL_PSS	$23dfa,_EmptyDbf180,2
		PL_PSS	$23e82,_EmptyDbf64,2
		; Protection checks
		PL_PSSA	$14258,.Copylock,$14b72		; pass copylock check
		PL_B	$6ac,$60			; always pass protection field check
		PL_B	$990,$60			; always pass protection field check
		; Buttonwaits
		PL_PSSA	$142,.OceanButtonWait,$14a
		PL_PSSA	$170,.TitleButtonWait,$178
		PL_PSSA	$17d2a,_TimedButtonWait,$17d34
		PL_PS	$17cde,.FireSkipCreditsScroll
		PL_PSSA	$17d60,_TimedButtonWait,$17d6a
		PL_P	$17daa,.IntroLastButtonWait
		PL_PS	$141d8,.MissionButtonWait
		; Text plot SMC fixes
		PL_PSSA	$117f8,_SetCharPlotPerm,$1181c	; change text plot permutation
		PL_W	$1187a,$5239			; addq.b #1,$1961e (moved from end of routine)
		PL_L	$1187c,$0001961e
		PL_L	$11880,$2f3a0004		; move.l (+4,pc),-(sp)
		PL_W	$11884,$4e75			; rts
		PL_L	$11886,0			; reserved for permutation address in expmem
		; addresses needed in patch code
		PL_GA	$118a0,_CharPlotOrigCodeAddr
		PL_GA	$11886,_CharPlotVariantAddr
		PL_GA	$3272,_DrawRelocAddr
		; NOTE: The TRAPV -> BVS fix I did for PAL version was already implemented
		; by original dev for this version. Seems he had the same idea I did. :-)
		PL_END

; pass copylock check
.Copylock	move.l	#$ad44ba13,d0
		rts
; button waits
.OceanButtonWait
		bsr	_TimedButtonWait
		move.b	#$10,$10d14
		rts
.TitleButtonWait
		bsr	_TimedButtonWait
		move.w	#1,$17f80
		rts		
.MissionButtonWait
		bsr	_TimedButtonWait
		jmp	GAMEADDR_US+$fe56
.FireSkipCreditsScroll
		bsr	_ButtonCheck
		beq	.noFire
		bra	.done
		; original code
.noFire		tst.b	$17859				; keyb check
.done		rts
.IntroLastButtonWait
		jsr	GAMEADDR_US+$17db0
		bra	_TimedButtonWait

; --------------------------------------
; Shared routines for all game versions.
; --------------------------------------
; SMC in text char plot
; Routine has $14 bytes of code @ $1156c to OR/AND data to bitplanes.
; There are 32 permutations of this code @ $11590..$11810 for each OR/AND combos.
; Permutation N is bitmask where 1 means "and d0,bpl" and 0 means "or d0,bpl".

; Creates the permutations in expmem for the char plot code @ $1156c.
; Requires 32 bytes * 32 perms = $400 bytes

; addr of original char plot permutation code
_CharPlotOrigCodeAddr
		dc.l	-1
; addr of current variant of char plot
_CharPlotVariantAddr	
		dc.l	-1
; Base addr for relocated char plot subroutines.
; Defaults to safe chip addr, but is moved to expmem if available.
_CharPlotBaseAddr
		dc.l	$400				
_SMCCharPlotCreatePerms
		PUSHALL
		moveq	#32-1,d0			; d0 = permutations
		move.l	_CharPlotOrigCodeAddr(pc),a0	; a0 = next permutation code
		move.l	_CharPlotBaseAddr(pc),a1
.nextPerm	; fixed code at start
		move.w	#$101a,(a1)+			; move.b (a2)+,d0
		; permutation code
		movem.l	(a0)+,d1-d5
		movem.l	d1-d5,(a1)
		adda.w	#$14,a1
		; fixed code at end
		move.l	#$d2fc0028,(a1)+		; adda.w #$28,a1
		move.l	#$51c9ffe4,(a1)+		; dbra d1,.loopStart
		move.w	#$4e75,(a1)+			; rts
		dbra	d0,.nextPerm
		POPALL
		rts

; Switches text char plot code permutation.
; d6.b = permutation
; a1/a2 safe
_SetCharPlotPerm
		move.l	_CharPlotBaseAddr(pc),a1
		ext.w	d6
		lsl.w	#5,d6
		adda.w	d6,a1
		move.l	_CharPlotVariantAddr(pc),a2
		move.l	a1,(a2)
		rts

; Missing blitter wait when game updates first/last word mask in one function. 
_BlitWaitFix	andi.w	#15,d0
		move.w	d0,d2
_BlitWait	BLITWAIT
		rts
; Another missing wait in same function
_BlitWaitFix2	bsr	_BlitWait
		move.w	d0,$dff044
		rts

; The projected outline can start with three nearly collinear vertices.
; Their winding can flip as projection rounds to pixels, hiding the whole face.
; a1 = second copy of the packed x:y words, d6 = their length in bytes.
; Sum the signed edge cross products in d3:d7. Vertices can be off screen.
_PolygonFacing	movem.l	d3/a1,-(sp)
		move.w	d6,d2
		lsr.w	#2,d2
		subq.w	#1,d2
		move.l	-4(a1),d0			; close the outline, last vertex to first
		moveq	#0,d3
		moveq	#0,d7
.edge		move.l	(a1),d1
		move.l	d0,d5
		swap	d5
		muls.w	d1,d5				; previous x * next y
		swap	d1
		muls.w	d0,d1				; previous y * next x
		sub.l	d1,d5
		smi	d1
		ext.w	d1
		ext.l	d1
		add.l	d5,d7
		addx.l	d1,d3
		move.l	(a1)+,d0
		dbf	d2,.edge
		tst.l	d3				; native BPL accepts front faces and zero area
		movem.l	(sp)+,d3/a1
		rts

_FrameCountAddr	dc.l	-1				; address of game's field counter
_CapT		dc.l	0				; the next frame's time, quarter fields
; Real-time speed on a 68000 (CUSTOM1; DJ Mike's frame delay before): the
; original loop, a frame no sooner than a step (1/8 s) after the last. Once a
; frame, at the main loop's end. The enhanced framerate paces itself.
_RealTimeCap	movem.l	d0-d1/a0,-(sp)
		move.b	_Enhanced(pc),d0
		bne	.skip
		move.l	_FrameCountAddr(pc),a0
		move.l	_CapT(pc),d1			; d1 = T
		move.l	(a0),d0
		lsl.l	#2,d0				; quarter fields
		sub.l	d0,d1
		subq.l	#EN_Q,d1			; far ahead: the counter moved back
		cmp.l	_EnTick(pc),d1
		ble	.wait
		move.l	d0,d1
		bra	.set
.wait		move.l	_CapT(pc),d1
.wait1		move.l	(a0),d0
		lsl.l	#2,d0
		cmp.l	d1,d0
		blt	.wait1
		subq.l	#EN_Q-1,d0			; late: no catching up, the next a step on
		cmp.l	d0,d1
		bge	.set
		move.l	d0,d1
.set		add.l	_EnTick(pc),d1
		lea	_CapT(pc),a0
		move.l	d1,(a0)
.skip		movem.l	(sp)+,d0-d1/a0
		; original code
		cmpi.w	#$191,($10,a0)
		rts

	INCLUDE	F29RetaliatorEnhanced.s

_FlushCache	move.l	_resload(pc),a0
		jsr	resload_FlushCache(a0)
		rte

; Game incorrectly assumes SSP is at end of chipmem, and allocates addresses relative to it.
; Fix to expected (safe) position in chipmem
_FixMemOffset	lea	$80000-$800,a1			; originally "lea (-$800,sp),a1"
		; original code
		move.l	d0,(a0)
		suba.l	d0,a1
		move.l	a1,-(a0)
		rts

; Game does CRC check of block of code $1229e..$16ba6, including protection.
; ($12528..$16e58 in US version).
; Wire result from unmodified code.
; NOTE: This result is not correct for US version, but I also could not see the code 
; ever called in it, so it is probably not important.
_CRCCheck	move.l	#$199D72F5,d7
		rts

_KeybCheckGame	; original code
		bset	#0,($e00,a1)
		move.l	d0,-(sp)
		move.b	d2,d0
		not.b	d0
		ror.b	#1,d0
		cmp.b	_keyexit(pc),d0
		beq	_exit
	IFD	SLVDEBUG
		cmp.b	#$58,d0
		bne	.done
		PUSHWHD
		lea	GAMEADDR_PAL,a0
		move.l	#$27200,d0
		move.l	_resload(pc),a2
		jsr	resload_ProtectSMC(a2)
		POPWHD
	ENDC
.done
		move.l	(sp)+,d0
		rts
		
; Button wait that also finishes after a few seconds.
_TimedButtonWait
		movem.l	d0-d1,-(sp)
		move.l	#150-1,d1
.wait		waitvb
		bsr	_ButtonCheck
		dbne	d1,.wait
.done		movem.l	(sp)+,d0-d1
		rts

; Tests if fire button on either port has been pressed, and waits for release if they have.
; d0.b = 1 if pressed+released, 0 if not pressed.
_ButtonCheck	btst	#7,$bfe001
		beq	.waitRelease
		btst	#6,$bfe001
		beq	.waitRelease
		moveq	#0,d0
		rts
.waitRelease	; Make sure fire buttons are released before continuing
		btst	#7,$bfe001
		beq	.waitRelease
		btst	#6,$bfe001
		beq	.waitRelease
		moveq	#1,d0
		rts

_EmptyDbf180	STARTRASTERWAIT $180/40
_EmptyDbf64	STARTRASTERWAIT $64/40

_BytesToAscii	;d0 = input bytes - same on return
		;a0 = filename pointer - has new name on return
		movem.l	d0/d5-d6,-(sp)
		moveq	#8-1,d5			; d5 = character count - 1
.nl0		move.b	d0,d6			;get next 4 bits of value
		and.b	#$0f,d6
		add.b	#'0',d6
		cmp.b	#'9',d6			;check if greater than '9'
		ble	.ns0
		add.b	#('a'-'9'-1),d6		;use 'A'-'F' instead
.ns0		move.b	d6,(6,a0,d5)		;this assumes 'disk1_' start for filename
		lsr.l	#4,d0
		dbra	d5,.nl0
		movem.l	(sp)+,d0/d5-d6
		rts

; User data tracks:
; $9d = looks like second pilot, but is never used (track is random data)
; $9e = pilot (size $c8)
; $9f = highscores (size $1bc)
; Game loads entire $1600-byte track to $5c0e but then copies actual data elsewhere.

PILOT_SIZE	EQU	$c8
; Replaces track load of pilot data.
; a1 = dest addr
_LoadPilot	PUSHWHD
		; Check if pilot data exists
		move.l	_resload(pc),a2
		lea	_Pilot(pc),a0			; a0 = filename
		movem.l	a0-a1,-(sp)
		jsr	resload_GetFileSizeDec(a2)
		movem.l	(sp)+,a0-a1
		cmp.l	#PILOT_SIZE,d0
		bne	.done
		; load data
		jsr	resload_LoadFileDecrunch(a2)
.done		POPWHD
		rts

; Replaces track save of pilot data.
; a0 = src addr
_SavePilot	PUSHWHD
		move.l	_resload(pc),a2
		move.l	#PILOT_SIZE,d0			; d0 = size
		move.l	a0,a1				; a1 = addr
		lea	_Pilot(pc),a0			; a0 = filename
		jsr	resload_SaveFile(a2)
		POPWHD
		rts

HIGHS_SIZE	EQU	$1bc
; Replaces track load of highscores data.
; a1 = dest addr
_LoadHighs	PUSHWHD
		; Check if data exists
		move.l	_resload(pc),a2
		lea	_Highs(pc),a0			; a0 = filename
		movem.l	a0-a1,-(sp)
		jsr	resload_GetFileSizeDec(a2)
		movem.l	(sp)+,a0-a1
		cmp.l	#HIGHS_SIZE,d0
		bne	.done
		; load data
		jsr	resload_LoadFileDecrunch(a2)
.done		POPWHD
		rts

; Replaces track save of highscores data.
; a0 = src addr
_SaveHighs	PUSHWHD
		move.l	_resload(pc),a2
		move.l	#HIGHS_SIZE,d0			; d0 = size
		move.l	a0,a1				; a1 = addr
		lea	_Highs(pc),a0			; a0 = filename
		jsr	resload_SaveFile(a2)
		POPWHD
		rts

;-----
; General data and exit routines
_exit		pea	TDREASON_OK
		bra	_end
_WrongVer	pea	TDREASON_WRONGVER
		bra	_end
_debug		pea	TDREASON_DEBUG
_end		move.l	(_resload,pc),-(a7)
		add.l	#resload_Abort,(a7)
		rts

_resload	dc.l	0			;address of resident loader
_CustomTags	dc.l	WHDLTAG_CUSTOM1_GET
_Custom1	dc.l	0
		dc.l	WHDLTAG_ATTNFLAGS_GET
_AttnFlags	dc.l	0
		dc.l	0			;TAG_DONE
_DrawRelocAddr	dc.l	0			; address of draw code to relocate to expmem
_data		dc.b	"data",0
_Loader_PAL	dc.b	"loader",0
_Loader_US	dc.b	"loader_us",0
_Game_PAL	dc.b	"game",0
_Game_US	dc.b	"game_us",0
_DataFilename	dc.b	"gdata_00000000",0
_Pilot		dc.b	"pilot.save",0
_Highs		dc.b	"highs.save",0
		even
