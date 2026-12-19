;*---------------------------------------------------------------------------
; Program:	RoboCop3.s
; Contents:	Slave for "RoboCop 3" (c) 1992 Ocean
; Author:	Mr.Larmer/Wanted Team
; History:	14.07.99 - v1.3 (Mr.Larmer)
;		Reconstructed from the shipped v1.3 slave (no source was
;		published). Labels and comments are the reconstruction's.
; Requires:	WHDLoad 10+
;---------------------------------------------------------------------------*

		INCLUDE	whdload.i
		INCLUDE	hardware/custom.i
		INCLUDE	hardware/dmabits.i

_custom		= $dff000
GAME_OVERLAY	= $17000
MEDIA_RESUME	= $2280		; skip the current script line and dispatch the next
MEDIA_FADE_OUT	= $19ea		; shared tail of the fade down
MEDIA_FADE_IN	= $1a38		; shared tail of the fade up
RENDERER	= $79000
RENDER_ENTRIES	= 17

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	10			;ws_Version
		dc.w	WHDLF_Disk|WHDLF_NoError|WHDLF_EmulTrap|WHDLF_NoDivZero ;ws_flags
		dc.l	$100000			;ws_BaseMemSize
		dc.l	0			;ws_ExecInstall
		dc.w	_Start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$59			;ws_keyexit = F10
		IFD	VERIFY
VerifyExpSize	= $29000
_expmem		dc.l	-VerifyExpSize	; optional arcade verification workspace
		ELSE
_expmem		dc.l	0			;ws_ExpMem
		ENDC
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info

_name		dc.b	"RoboCop 3",0
_copy		dc.b	"1992 Ocean",0
_info		dc.b	"installed & fixed by Mr.Larmer",10
		dc.b	"Version 1.4b (17.12.2026)",0
		dc.b	"$VER: RoboCop3 1.4b (17.12.2026)",0
		EVEN

;======================================================================

_Start		lea	(_resload,pc),a1
		move.l	a0,(a1)
		moveq	#CACRF_EnableI,d0	;instruction cache on
		move.l	d0,d1
		jsr	(resload_SetCACR,a0)

		lea	(_tags,pc),a0
		move.l	(_resload,pc),a2
		jsr	(resload_Control,a2)

	;the boot block
		lea	($864).w,a0
		moveq	#0,d0
		move.l	#$400,d1
		moveq	#1,d2
		bsr.w	_DiskLoad

		move.w	#DMAF_SETCLR|DMAF_MASTER|DMAF_COPPER,(_custom+dmacon).l

	;the boot block's setup routine: two versions of the boot block
		cmpi.l	#$ebfb2b61,(4,a0)
		bne.b	.other
		jsr	($122,a0)
		bra.b	.boot
.other		cmpi.l	#$bda4850b,(4,a0)
		bne.w	_WrongVer
		jsr	($d6,a0)

	;the loader
.boot		lea	($864).w,a0
		move.l	#$3800,d0
		move.l	#$2000,d1
		moveq	#1,d2
		bsr.w	_DiskLoad
	;the directory
		lea	($3078).w,a0
		move.l	#$2c00,d0
		move.l	#$800,d1
		moveq	#1,d2
		bsr.w	_DiskLoad

	;the loader's routines: two returned at once, five jump to ours
		move.w	#$4e75,d0		;rts
		move.w	d0,($abc).w
		move.w	d0,($ac8).w
		move.w	#$4ef9,d0		;jmp
		move.w	d0,($8ba).w
		pea	(_LoadTrack,pc)
		move.l	(sp)+,($8bc).w
		move.w	d0,($ad4).w
		pea	(_SaveTrack,pc)
		move.l	(sp)+,($ad6).w
		move.w	d0,($b42).w
		pea	(_LoadFile,pc)
		move.l	(sp)+,($b44).w
		move.w	d0,($11a2).w
		pea	(_DiskChange,pc)
		move.l	(sp)+,($11a4).w
		move.w	d0,($1228).w
		pea	(_LoadSector,pc)
		move.l	(sp)+,($122a).w
		move.w	#$6004,($1b84).w	;bra.b: skips 4 bytes
		lea	($1dd6).w,a0		;the loader's cache handlers
		bsr.w	_PatchTraps
		jsr	($86c).w

	;the main program
		lea	(_code,pc),a0
		move.l	a0,d1
		move.l	#$8cb8,d2
		bsr.w	_LoadFile

		move.w	#$6002,($149c6).l	;bra.b: skips 2 bytes
		move.l	#$4e714eb9,($152e0).l	;nop, jsr
		pea	(_Fix152e0,pc)
		move.l	(sp)+,($152e4).l

	;PAL ('l') or NTSC ('o') version, and the monitor it needs
		move.l	(_monitor,pc),d0
		move.b	($10e54).l,d1
		cmpi.b	#'l',d1
		beq.b	_Pal
		cmpi.b	#'o',d1
		beq.b	_Ntsc

_WrongVer	subq.l	#8,sp
		pea	(TDREASON_WRONGVER).w
_Abort		move.l	(_resload,pc),-(sp)
		addq.l	#resload_Abort,(sp)
		rts

_Pal		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	_Run
		clr.l	-(sp)
		clr.l	-(sp)
		pea	(TDREASON_MUSTPAL).w
		bra.b	_Abort

_Ntsc		cmpi.l	#NTSC_MONITOR_ID,d0
		beq.b	_Run
		clr.l	-(sp)
		clr.l	-(sp)
		pea	(TDREASON_MUSTNTSC).w
		bra.b	_Abort

_Run		jmp	($8cb8).l

;--------------------------------

_tags		dc.l	WHDLTAG_Private3	;non-zero for registered users
_registered	dc.l	0
		dc.l	WHDLTAG_MONITOR_GET
_monitor	dc.l	0
		IFD	VERIFY
		dc.l	WHDLTAG_CUSTOM2_GET
_verify_preview_control dc.l 0
		dc.l	WHDLTAG_CUSTOM3_GET
_verify_cursor_tape dc.l 0
		dc.l	WHDLTAG_CUSTOM4_GET
_verify_pacing	dc.l	0
		dc.l	WHDLTAG_CUSTOM5_GET
_verify_raster_pass
		dc.l	0
		ENDC
		dc.l	TAG_DONE

;--------------------------------

; called from the main program at $152e0 in place of what it did there
_Fix152e0	sub.l	d0,($30,a0)
		sub.l	d0,($40,a0)
		rts

;--------------------------------
; the game's three cache handlers (exception handlers, hence rte): both caches
; on, both off, flush

_TrapCacheOn	movem.l	d0-d1/a0-a1,-(sp)
		move.l	#CACRF_EnableI|CACRF_EnableD,d0
		move.l	d0,d1
_SetCACR	move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		movem.l	(sp)+,d0-d1/a0-a1
		rte

_TrapCacheOff	movem.l	d0-d1/a0-a1,-(sp)
		moveq	#0,d0
		move.l	#CACRF_EnableI|CACRF_EnableD,d1
		bra.b	_SetCACR

_TrapFlush	movem.l	d0-d1/a0-a1,-(sp)
		move.l	(_resload,pc),a0
		jsr	(resload_FlushCache,a0)
		movem.l	(sp)+,d0-d1/a0-a1
		rte

;--------------------------------
; d1 = file name, d2 = destination: find the name's hash in the directory at
; $3078 (hash, offset on the disk, size), read its first sector, decrunch it
; (the loader at $de8 reads the rest through _LoadSector), then patch the result

_LoadFile	movem.l	d0-a6,-(sp)
		move.l	d1,a0
		move.l	d2,d6
		moveq	#-1,d0
.len		addq.l	#1,d0
		tst.b	(a0)+
		bne.b	.len
		move.l	d0,d5
		subq.l	#1,d0
		move.l	d1,a0
		moveq	#0,d1
		moveq	#0,d2
		moveq	#0,d3
		moveq	#0,d4
.hash		move.b	(a0)+,d4
		add.b	d4,d1
		ror.b	d4,d1
		eor.b	d4,d2
		rol.b	#1,d2
		mulu.w	d0,d4
		sub.l	d4,d3
		dbf	d0,.hash
		move.l	d5,d0
		lsl.l	#8,d0
		move.b	d1,d0
		lsl.l	#8,d0
		move.b	d2,d0
		lsl.l	#8,d0
		move.b	d3,d0

		lea	($3078).w,a1
		move.l	#$5c00,d1
.find		cmp.l	(a1)+,d0
		beq.b	.found
		add.l	(a1)+,d1
		addq.l	#4,a1
		bra.b	.find

.found		move.l	d1,($1066).w
		bsr.w	_LoadSector
		addi.l	#$200,($1066).w
		lea	($8a78).l,a0
		move.l	d6,a1
		jsr	($de8).w		;decrunch

		lea	($4f250).l,a2
		cmpi.w	#$33c0,(a2)
		bne.b	.scan
		cmpi.l	#$00b00e00,(2,a2)
		bne.b	.scan
		move.w	#$6004,(a2)		;skip move.w d0,$b00e00

.scan		exg	a0,a1
.next		cmpi.w	#$23fc,(a0)
		bne.b	.1
		cmpi.l	#$12345678,(2,a0)
		bne.b	.1
		cmpi.l	#$00c00000,(6,a0)
		bne.b	.1
		move.w	#$603e,(a0)		;skip the move.l #$12345678,$c00000 probe
.1		cmpi.w	#$41f9,(a0)
		bne.b	.2
		cmpi.l	#$07f00000,(2,a0)
		bne.b	.2
		move.w	#$606a,(a0)		;skip the lea $7f00000 probe
		move.l	#$00bfe001,($1fc,a0)	;an address the skipped code set
.2		cmpi.l	#$2f00203c,(a0)
		bne.b	.3
		cmpi.l	#$00001919,(4,a0)
		bne.b	.3
		cmpi.l	#$4e7b0002,(8,a0)
		bne.b	.3
		move.w	#$4ef9,d0		;at movec d0,cacr code: the handlers
		bsr.w	_PatchTraps
.3		addq.l	#2,a0
		cmp.l	a0,a1
		bhi.b	.next

		move.l	(8,sp),d2		; original d2, the load destination
		cmpi.l	#RENDERER,d2
		bne.b	.media
		bsr.w	_PatchRenderer
		bra.b	.done
.media		cmpi.l	#GAME_OVERLAY,d2
		bne.b	.done
		bsr.w	_PatchMediaBreak
		bsr.w	_PatchDrivingProbe
		IFD	VERIFY
		bsr.w	_PatchDriveContactCache
		bsr.w	_PatchDriveWaypointCache
		bsr.w	_VerifyCorridor
		bsr.w	_InstallCorridorPacing
		bsr.w	_InstallArcadePacing
		ENDC
.done
		movem.l	(sp)+,d0-a6
		rts

; The renderer's public entries originally jumped to stubs that added a
; displacement to the caller's JSR operand. On a cached CPU, entering the
; stub again through the stale instruction adds the displacement twice.
; Install direct branches after loading the library, before any calls to it.
_PatchRenderer	lea	(RENDERER).l,a2
		cmpi.l	#$312e3135,(a2)		; library version 1.15
		bne.b	.done
		cmpi.l	#$48e78080,($109a,a2)	; shared linker saves d0/a0
		bne.b	.done
		lea	(8,a2),a0
		lea	($10b2,a2),a1
		move.l	#$4efa10a8,d0		; first entry's jmp d16(pc)
		moveq	#RENDER_ENTRIES-1,d7
.check		cmp.l	(a0)+,d0
		bne.b	.done
		cmpi.w	#$4878,(a1)		; pea d16.w, the entry-relative displacement
		bne.b	.done
		addq.l	#2,d0
		addq.l	#6,a1
		dbf	d7,.check

		lea	(8,a2),a0
		lea	($10b2,a2),a1
		moveq	#RENDER_ENTRIES-1,d7
.patch		move.w	(2,a1),d0
		subq.w	#2,d0			; bra.w is relative to its extension word
		move.w	#$6000,(a0)+
		move.w	d0,(a0)+
		addq.l	#6,a1
		dbf	d7,.patch
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

; The early-abort path directly calls two fades whose normal script entries
; tail-call the interpreter. With a non-script A0, that interprets data as
; text and can overwrite the beam-wait code while trying to wrap a line.
; Patch only the matching MEDIABRK layout after a load to its overlay slot.
_PatchMediaBreak
		lea	(GAME_OVERLAY).l,a2
		cmpi.l	#$33c60001,(a2)		; move.w d6,MEDIABRK+$22e
		bne.b	.done
		cmpi.l	#$4eb90001,($212,a2)	; abort path calls fade up
		bne.b	.done
		cmpi.l	#$89f03e3c,($216,a2)
		bne.b	.done
		cmpi.l	#$4eb90001,($222,a2)	; abort path calls fade down
		bne.b	.done
		cmpi.l	#$898a4ef9,($226,a2)
		bne.b	.done
		cmpi.l	#$4ef90001,(MEDIA_FADE_OUT,a2)
		bne.b	.done
		cmpi.w	#$9280,(MEDIA_FADE_OUT+4,a2)
		bne.b	.done
		cmpi.l	#$4ef90001,(MEDIA_FADE_IN,a2)
		bne.b	.done
		cmpi.w	#$9280,(MEDIA_FADE_IN+4,a2)
		bne.b	.done
		lea	(_MediaFadeDone,pc),a0
		move.l	a0,(MEDIA_FADE_OUT+2,a2)
		move.l	a0,(MEDIA_FADE_IN+2,a2)
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

_MediaFadeDone	cmpi.l	#GAME_OVERLAY+$218,(sp)	; return from standalone fade up
		beq.b	.done
		cmpi.l	#GAME_OVERLAY+$228,(sp)	; return from standalone fade down
		beq.b	.done
		jmp	(GAME_OVERLAY+MEDIA_RESUME).l
.done		rts

; The driving overlay still runs a hardware probe whose result is discarded
; by the unconditional branch at +$4a. Its encrypted I/O operands are
; rewritten immediately before execution, which faults with an I-cache/MMU.
_PatchDrivingProbe
		lea	(GAME_OVERLAY+$b930).l,a2	; PAL DRIVING.3D probe
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.check
		lea	(GAME_OVERLAY+$b8d2).l,a2	; NTSC DRIVING.3D probe
.check		cmpi.l	#$48e7c080,(a2)
		bne.b	.done
		cmpi.l	#$203c0007,(10,a2)
		bne.b	.done
		cmpi.l	#$45d291a8,(14,a2)
		bne.b	.done
		cmpi.l	#$303900e7,($1a,a2)
		bne.b	.done
		cmpi.l	#$60000010,($4a,a2)	; confirm the probe result is already ignored
		bne.b	.done
		cmpi.l	#$4cdf0103,($5c,a2)
		bne.b	.done
		move.w	#$4e75,(a2)
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

		IFD	VERIFY
; OCP Tower and Crazed Punks use the same two corridor raster calls.
; CUSTOM5 selects the native enemy counter value at which to skip them.
; Both arms retain the clear, collision and actor passes and the aim read.
CORRIDOR_AI_COUNTER = GAME_OVERLAY+$13084
CORRIDOR_DRAW1	= $6e6
CORRIDOR_DRAW2	= $6fe
CORRIDOR_RASTER	= RENDERER+$1ed8

_VerifyCorridor	lea	(GAME_OVERLAY).l,a2
		cmpi.l	#$61000024,($5ca,a2)	; first VBL wait in the live loop
		bne.b	.done
		cmpi.l	#$4eb90007,(CORRIDOR_DRAW1,a2)
		bne.b	.done
		cmpi.w	#$902c,(CORRIDOR_DRAW1+4,a2)
		bne.b	.done
		cmpi.l	#$4eb90007,(CORRIDOR_DRAW2,a2)
		bne.b	.done
		cmpi.w	#$902c,(CORRIDOR_DRAW2+4,a2)
		bne.b	.done
		cmpi.l	#$4eb90002,($724,a2)	; the foreground aim read
		bne.b	.done
		cmpi.w	#$6ffe,($728,a2)
		bne.b	.done
		cmpi.l	#$203ae1aa,(CORRIDOR_RASTER).l
		bne.b	.done
		lea	(_VerifyCorridorDraw,pc),a0
		move.l	a0,(CORRIDOR_DRAW1+2,a2)
		move.l	a0,(CORRIDOR_DRAW2+2,a2)
		lea	(_verify_raster_skips,pc),a0
		clr.w	(a0)
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

		dc.b	"RCR1"
_verify_raster_skips
		dc.w	0
_VerifyCorridorDraw
		move.w	sr,-(sp)
		movem.l	d0/a0,-(sp)
		move.l	(_verify_raster_pass,pc),d0
		beq.b	.draw
		cmp.w	(CORRIDOR_AI_COUNTER).l,d0
		bne.b	.draw
		lea	(_verify_raster_skips,pc),a0
		addq.w	#1,(a0)
		movem.l	(sp)+,d0/a0
		move.w	(sp)+,sr
		rts
.draw		movem.l	(sp)+,d0/a0
		move.w	(sp)+,sr
		jmp	(CORRIDOR_RASTER).l
		INCLUDE	corridor-verify.i
		INCLUDE	arcade-verify.i
		INCLUDE	arcade-snapshot.i
		INCLUDE	drive-road.i
		INCLUDE	duel-query.i
		ENDC

; a0 = the game's three cache handlers, at +0, +$10 and +$1c: jump to ours
_PatchTraps	move.w	d0,(a0)
		pea	(_TrapCacheOn,pc)
		move.l	(sp)+,(2,a0)
		move.w	d0,($10,a0)
		pea	(_TrapCacheOff,pc)
		move.l	(sp)+,($12,a0)
		move.w	d0,($1c,a0)
		pea	(_TrapFlush,pc)
		move.l	(sp)+,($1e,a0)
		rts

;--------------------------------

_LoadSector	lea	($8a78).l,a0
		move.l	($1066).w,d0
		move.l	#$200,d1
		lea	(_disk,pc),a1
		moveq	#0,d2
		move.b	(a1),d2
		bra.w	_DiskLoad

; d1 = the disk's name: its fifth letter is the disk number
_DiskChange	movem.l	d0-d1/a0-a1,-(sp)
		move.l	d1,a0
		moveq	#0,d0
		move.b	(5,a0),d0
		subi.b	#'@',d0
		lea	(_disk,pc),a1
		move.b	d0,(a1)
		lea	($3078).w,a0
		move.l	#$2c00,d0
		move.l	#$800,d1
		moveq	#0,d2
		move.b	(a1),d2
		bsr.b	_DiskLoad
		jsr	($f44).w
		move.l	d0,($106a).w
		movem.l	(sp)+,d0-d1/a0-a1
		moveq	#1,d0
		rts

; d0 = track, a1 = destination
_LoadTrack	movem.l	d0-d1/a0-a1,-(sp)
		move.l	a1,a0
		andi.l	#15,d0
		mulu.w	#$1600,d0
		lea	(_disk,pc),a1
		moveq	#0,d2
		move.b	(a1),d2
		bsr.b	_DiskLoad
		movem.l	(sp)+,d0-d1/a0-a1
		moveq	#0,d0
		rts

; the high scores, into Disk.3 (registered users only)
_SaveTrack	movem.l	d0-d1/a0-a1,-(sp)
		move.l	(_registered,pc),d2
		beq.b	.done
		exg	d0,d1
		andi.l	#15,d1
		mulu.w	#$1600,d1
		lea	(_savename,pc),a0
		move.l	(_resload,pc),a2
		jsr	(resload_SaveFileOffset,a2)
.done		movem.l	(sp)+,d0-d1/a0-a1
		moveq	#0,d0
		rts

_disk		dc.b	1
_savename	dc.b	"Disk.3",0
_code		dc.b	"CODE",0
		EVEN
_resload	dc.l	0

_DiskLoad	movem.l	d0-d1/a0-a2,-(sp)
		move.l	(_resload,pc),a2
		jsr	(resload_DiskLoad,a2)
		movem.l	(sp)+,d0-d1/a0-a2
		rts
		dc.w	0			;pads the hunk as shipped (vasm would pad with a nop)
