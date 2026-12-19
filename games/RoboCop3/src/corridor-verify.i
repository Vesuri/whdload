; Field-paced corridor experiment. The native world pass, including its
; authoritative raster, runs on each deadline. Physical presentation can
; be omitted while retaining the last completed logical image for combat.

CORRIDOR_VISIBLE	= GAME_OVERLAY+$1dc
CORRIDOR_BACK	= GAME_OVERLAY+$1e0
CORRIDOR_WAIT	= GAME_OVERLAY+$5f0
CORRIDOR_STAMP	= GAME_OVERLAY+$886
CORRIDOR_ELAPSED = GAME_OVERLAY+$94e
CORRIDOR_MOVE	= GAME_OVERLAY+$f138
CORRIDOR_SWAP	= GAME_OVERLAY+$fad0
CORRIDOR_AIM_READ = GAME_OVERLAY+$fffe
CORRIDOR_IRQ_IMAGE = GAME_OVERLAY+$12e42
CORRIDOR_IRQ_READ = GAME_OVERLAY+$12e48
CORRIDOR_WALL_X = GAME_OVERLAY+$1111a
CORRIDOR_WALL_Z = GAME_OVERLAY+$110e8
CORRIDOR_HIT	= GAME_OVERLAY+$12e8a
CORRIDOR_PLAYER_X = GAME_OVERLAY+$feec
CORRIDOR_PLAYER_Z = GAME_OVERLAY+$fef4
CORRIDOR_BEFORE_X = GAME_OVERLAY+$fefc
CORRIDOR_BEFORE_Z = GAME_OVERLAY+$ff00
CORRIDOR_INPUT	= GAME_OVERLAY+$f1e2
CORRIDOR_AIM_X	= GAME_OVERLAY+$f294
CORRIDOR_AIM_Y	= CORRIDOR_AIM_X+2
CorridorFireButton = GAME_OVERLAY+$f29e
CorridorInputLock = GAME_OVERLAY+$d40
CorridorVblGate = GAME_OVERLAY+$812
CorridorNativeFire = GAME_OVERLAY+$950
CorridorSelectAim = GAME_OVERLAY+$6dc
CorridorReadAimX = GAME_OVERLAY+$70c
CorridorReadAimY = GAME_OVERLAY+$712
CorridorRecordFire = GAME_OVERLAY+$f01c
CorridorActorFire = GAME_OVERLAY+$128d2
CorridorImpactFire = GAME_OVERLAY+$12aac
CorridorImpactPen = GAME_OVERLAY+$12b02
CorridorProjectileFire = GAME_OVERLAY+$12e26
CorridorHeading = GAME_OVERLAY+$fee8
CorridorForward = GAME_OVERLAY+$f29c
CorridorMoveForward = GAME_OVERLAY+$f14e
CorridorMoveHeading = GAME_OVERLAY+$f172
CorridorMoveElapsedX = GAME_OVERLAY+$f19c
CorridorMoveElapsedZ = GAME_OVERLAY+$f1a2
CorridorViewHeading = GAME_OVERLAY+$fd1a
CorridorRecordHeading = GAME_OVERLAY+$f060
CorridorTextCount = GAME_OVERLAY+$142b8
CorridorTextDone = GAME_OVERLAY+$142bc
CorridorTextCursor = GAME_OVERLAY+$142be
CorridorDrawScore = GAME_OVERLAY+$ef46
CORRIDOR_IMAGE	= 32000

PaceField	= 0
PaceNext	= 4
PaceUpdates	= 8
PaceReady	= 12
PaceShown	= 16
PaceSkipped	= 20
PaceLogical	= 24
PaceLastStep	= 28
PaceLate	= 32
PacePeriod	= 36
PaceInterpolated = 40
PaceExactReady	= 44
PaceMissedDraw	= 48
PaceObjects	= 52
PaceContacts	= 56
PaceHits	= 60
PaceRejected	= 64
PaceEpoch	= 68
PaceRasterLate	= 72
PacePending	= 76
PaceLogicalDue	= 80
PaceFastRasters = 84
PaceForegroundPen = 88
PaceInterruptPen = 92
PaceInterruptReads = 96
PaceFrameAim = 100
PaceFrameFire = 104
PaceVblFire = 106
PaceFrameHeading = 108
PaceFrameForward = 110
PaceScheduled	= 112
PaceMoveOrigin	= 116
PaceFrameElapsed = 120
PaceInputOverruns = 124
PaceText	= 128
PaceScore	= 132
PaceSize	= 136
LogicalPhase	= 4
VerifyCorridorLateStep = 8
VerifyCorridorInputOverrun = 9
CorridorInputSlots = 32
InputField	= 0
InputAim	= 4
InputFire	= 8
InputHeading	= 10
InputForward	= 12

_InstallCorridorPacing
		move.l	(_verify_pacing,pc),d0
		beq.w	.done
		cmpi.l	#4,d0
		bhi.w	.done
		move.l	(_verify_raster_pass,pc),d0
		bne.w	.done
		move.l	(_expmem,pc),d0
		cmpi.l	#$200000,d0
		blo.w	.done
		lea	(GAME_OVERLAY).l,a2
		cmpi.l	#$61000024,($5ca,a2)
		bne.w	.done
		cmpi.l	#$4eb90002,($5ce,a2)
		bne.w	.done
		cmpi.w	#$6138,($5d2,a2)
		bne.w	.done
		cmpi.l	#$4eb90002,($724,a2)
		bne.w	.done
		cmpi.w	#$6ffe,($728,a2)
		bne.w	.done
		cmpi.l	#$42790001,($662,a2)
		bne.w	.done
		cmpi.w	#$794e,($666,a2)
		bne.w	.done
		cmpi.l	#$6100fe02,($7ec,a2)
		bne.w	.done
		cmpi.l	#$4eb90002,($7f0,a2)
		bne.w	.done
		cmpi.w	#$6ad0,($7f4,a2)
		bne.w	.done
		cmpi.l	#$52790001,($92c,a2)
		bne.w	.done
		cmpi.w	#$794e,($930,a2)
		bne.w	.done
		cmpi.l	#$24790001,(CORRIDOR_IRQ_IMAGE).l
		bne.w	.done
		cmpi.w	#$71dc,(CORRIDOR_IRQ_IMAGE+4).l
		bne.w	.done
		cmpi.w	#$4eb9,(CORRIDOR_IRQ_READ).l
		bne.w	.done
		cmpi.l	#CORRIDOR_AIM_READ,(CORRIDOR_IRQ_READ+2).l
		bne.w	.done
		cmpi.l	#$23f90002,(CORRIDOR_WALL_X).l
		bne.w	.done
		cmpi.l	#$6efc0002,(CORRIDOR_WALL_X+4).l
		bne.w	.done
		cmpi.w	#$6eec,(CORRIDOR_WALL_X+8).l
		bne.w	.done
		cmpi.l	#$23f90002,(CORRIDOR_WALL_Z).l
		bne.w	.done
		cmpi.l	#$6f000002,(CORRIDOR_WALL_Z+4).l
		bne.w	.done
		cmpi.w	#$6ef4,(CORRIDOR_WALL_Z+8).l
		bne.w	.done
		cmpi.l	#$06b80000,(CORRIDOR_HIT).l
		bne.w	.done
		cmpi.l	#$00320806,(CORRIDOR_HIT+4).l
		bne.w	.done
		cmpi.l	#$4eb90002,($8b4,a2)
		bne.w	.done
		cmpi.w	#$61e2,($8b8,a2)
		bne.w	.done
		cmpi.l	#$22380806,(CorridorDrawScore).l
		bne.w	.done
		cmpi.l	#$6a000010,(CorridorDrawScore+4).l
		bne.w	.done
		bsr.w	_CheckCorridorSampleSites
		bne.w	.done
		bsr.w	_PatchCorridorLists
		beq.w	.done
		lea	(_corridor_fast_image,pc),a0
		clr.l	(a0)
		lea	(_corridor_pause_seen,pc),a0
		clr.w	(a0)
		bsr.w	_PatchCorridorCpuDrawing

		lea	(_corridor_pace,pc),a0
		moveq	#PaceSize/4-1,d0
.clear		clr.l	(a0)+
		dbf	d0,.clear
		moveq	#10,d0
		move.l	(_monitor,pc),d1
		cmpi.l	#PAL_MONITOR_ID,d1
		beq.b	.period
		moveq	#12,d0
.period		move.l	d0,(-PaceSize+PacePeriod,a0)
		bsr.w	_PatchCorridorSampleSites
		move.w	#$2239,(CorridorDrawScore).l
		pea	(_corridor_pace+PaceScore,pc)
		move.l	(sp)+,(CorridorDrawScore+2).l
		move.w	#$6a0e,(CorridorDrawScore+6).l

		move.w	#$4eb9,d0
		move.l	#$4e714e71,d1
		move.w	d0,($5ca,a2)
		pea	(_CorridorStep,pc)
		move.l	(sp)+,($5cc,a2)
		move.l	d1,($5d0,a2)
		pea	(_CorridorReadAim,pc)
		move.l	(sp)+,($726,a2)
		move.w	d0,($662,a2)
		pea	(_CorridorResetElapsed,pc)
		move.l	(sp)+,($664,a2)
		move.w	d0,($7ec,a2)
		pea	(_CorridorComplete,pc)
		move.l	(sp)+,($7ee,a2)
		move.l	d1,($7f2,a2)
		move.w	d0,($92c,a2)
		pea	(_CorridorField,pc)
		move.l	(sp)+,($92e,a2)
		move.w	d0,(CORRIDOR_IRQ_IMAGE).l
		pea	(_CorridorLogicalImage,pc)
		move.l	(sp)+,(CORRIDOR_IRQ_IMAGE+2).l
		pea	(_CorridorReadInterruptAim,pc)
		move.l	(sp)+,(CORRIDOR_IRQ_READ+2).l
		move.w	d0,(CORRIDOR_WALL_X).l
		pea	(_CorridorWallX,pc)
		move.l	(sp)+,(CORRIDOR_WALL_X+2).l
		move.l	d1,(CORRIDOR_WALL_X+6).l
		move.w	d0,(CORRIDOR_WALL_Z).l
		pea	(_CorridorWallZ,pc)
		move.l	(sp)+,(CORRIDOR_WALL_Z+2).l
		move.l	d1,(CORRIDOR_WALL_Z+6).l
		move.w	d0,(CORRIDOR_HIT).l
		pea	(_CorridorHit,pc)
		move.l	(sp)+,(CORRIDOR_HIT+2).l
		move.w	d1,(CORRIDOR_HIT+6).l
		move.l	(_verify_cursor_tape,pc),d0
		beq.b	.flush
		cmpi.l	#2,d0
		bhi.b	.flush
		pea	(_CorridorCursorTape,pc)
		move.l	(sp)+,($8b6,a2)
.flush
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

		dc.b	"RCP1"
_corridor_pace	dcb.b	PaceSize,0
_CorridorStep
		movem.l	d0-d4/a0-a1,-(sp)
		lea	(_corridor_pace,pc),a0
		tst.l	(PaceUpdates,a0)
		bne.b	.wait
		jsr	(CORRIDOR_WAIT).l
		move.l	(PaceField,a0),d1
		move.l	d1,(PaceEpoch,a0)
		moveq	#0,d0
		move.w	(CORRIDOR_ELAPSED).l,d0
		move.l	d1,d2
		sub.l	d0,d2
		move.l	d2,(PaceMoveOrigin,a0)
		bra.b	.sample
.wait		move.l	(PaceField,a0),d0
		move.l	(PaceNext,a0),d1
		sub.l	d1,d0
		bmi.b	.wait
		cmpi.l	#4,(PaceUpdates,a0)
		bne.b	.sample
		move.l	(_verify_cursor_tape,pc),d2
		cmpi.l	#VerifyCorridorLateStep,d2
		beq.b	.force_late
		cmpi.l	#VerifyCorridorInputOverrun,d2
		bne.b	.sample
		cmpi.l	#CorridorInputSlots+3,d0
		blo.b	.wait
		bra.b	.sample
; Leave the field IRQ running while the world update misses its deadline.
.force_late
		cmpi.l	#3,d0
		blo.b	.wait
.sample		move.w	sr,-(sp)
		ori.w	#$0700,sr
		move.l	(PaceField,a0),d0
		move.l	d0,(PaceLastStep,a0)
		cmp.l	d1,d0
		beq.b	.lookup
		addq.l	#1,(PaceLate,a0)
.lookup
		move.l	d1,d0
		bsr.w	_CorridorInputSlot
		cmp.l	(InputField,a1),d1
		beq.b	.latch
; An overwritten deadline cannot be replayed. Expose the loss and rebase.
		addq.l	#1,(PaceInputOverruns,a0)
		move.l	(PaceLastStep,a0),d1
		move.l	d1,d0
		sub.l	(PacePeriod,a0),d0
		move.l	d0,(PaceMoveOrigin,a0)
		move.l	d1,d0
		bsr.w	_CorridorInputSlot
.latch		move.l	(InputAim,a1),(PaceFrameAim,a0)
		move.w	(InputFire,a1),(PaceFrameFire,a0)
		move.w	(InputHeading,a1),(PaceFrameHeading,a0)
		move.w	(InputForward,a1),(PaceFrameForward,a0)
		move.w	(CorridorTextCount).l,(PaceText,a0)
		move.b	(CorridorTextDone).l,(PaceText+2,a0)
		move.b	(CorridorTextCursor).l,(PaceText+3,a0)
		move.l	($806).w,(PaceScore,a0)
		move.w	(sp)+,sr
		move.l	d1,(PaceScheduled,a0)
		move.l	d1,d0
		sub.l	(PaceMoveOrigin,a0),d0
		move.l	d0,(PaceFrameElapsed,a0)
		add.l	(PacePeriod,a0),d1
		move.l	d1,(PaceNext,a0)
		addq.l	#1,(PaceUpdates,a0)
		tst.l	(PaceExactReady,a0)
		beq.b	.move
		clr.l	(PaceExactReady,a0)
		addq.l	#1,(PaceShown,a0)
		jsr	(CORRIDOR_SWAP).l
.move		movem.l	(sp)+,d0-d4/a0-a1
		move.w	(_corridor_pace+PaceFrameElapsed+2,pc),d0
		move.w	d0,(CORRIDOR_STAMP).l
		jmp	(CORRIDOR_MOVE).l

; Only a native pause discards elapsed world time. A slow foreground pass
; keeps its next deadline and catches up with the recorded input.
_corridor_pause_seen dc.w 0
_CorridorResetElapsed
		movem.l	d0-d1/a0-a1,-(sp)
		lea	(_corridor_pace,pc),a0
		move.l	(PaceField,a0),d0
		lea	(_corridor_pause_seen,pc),a1
		tst.w	(a1)
		bne.b	.resume
		move.l	d0,d1
		sub.l	(PaceLastStep,a0),d1
		cmpi.l	#1,d1
		bls.b	.origin
		moveq	#0,d1
		bra.b	.origin
.resume		clr.w	(a1)
		move.l	d0,(PaceLastStep,a0)
		move.l	d0,(PaceScheduled,a0)
		move.l	d0,(PaceMoveOrigin,a0)
		add.l	(PacePeriod,a0),d0
		move.l	d0,(PaceNext,a0)
		lea	(_corridor_draw,pc),a0
		clr.w	(LastValid,a0)
		bra.b	.clear
.origin		add.l	(PaceScheduled,a0),d1
		move.l	d1,(PaceMoveOrigin,a0)
.clear		movem.l	(sp)+,d0-d1/a0-a1
		clr.w	(CORRIDOR_ELAPSED).l
		rts

_CorridorField	movem.l	d0/a0-a1,-(sp)
		lea	(_corridor_pace,pc),a0
		moveq	#0,d0
		tst.w	(CorridorVblGate).l
		beq.b	.lock
		lea	(_corridor_pause_seen,pc),a1
		st	(a1)
		bra.b	.fire_sampled
.lock
		tst.w	(CorridorInputLock).l
		bne.b	.fire_sampled
		move.w	(CorridorFireButton).l,d0
.fire_sampled	move.w	d0,(PaceVblFire,a0)
		addq.l	#1,(PaceField,a0)
		move.l	(PaceField,a0),d0
		bsr.b	_CorridorInputSlot
		move.l	(PaceField,a0),(InputField,a1)
		move.l	(CORRIDOR_AIM_X).l,(InputAim,a1)
		move.w	(PaceVblFire,a0),(InputFire,a1)
		move.w	(CorridorHeading).l,(InputHeading,a1)
		move.w	(CorridorForward).l,(InputForward,a1)
		tst.l	(PacePending,a0)
		beq.b	.done
		move.l	(PaceField,a0),d0
		cmp.l	(PaceLogicalDue,a0),d0
		bne.b	.done
		bsr.w	_CorridorLatch
.done		movem.l	(sp)+,d0/a0-a1
		addq.w	#1,(CORRIDOR_ELAPSED).l
		rts

_CorridorInputSlot
		andi.w	#CorridorInputSlots-1,d0
		lsl.w	#4,d0
		lea	(_corridor_inputs,pc),a1
		adda.w	d0,a1
		rts

_corridor_inputs dcb.b CorridorInputSlots*16,0

_CorridorLatch	move.l	(PacePending,a0),(PaceLogical,a0)
		clr.l	(PacePending,a0)
		addq.l	#1,(PaceReady,a0)
		rts

_CorridorWallX	bsr.b	_CorridorContact
		move.l	(CORRIDOR_BEFORE_X).l,(CORRIDOR_PLAYER_X).l
		rts
_CorridorWallZ	bsr.b	_CorridorContact
		move.l	(CORRIDOR_BEFORE_Z).l,(CORRIDOR_PLAYER_Z).l
		rts
_CorridorContact
		move.l	a0,-(sp)
		lea	(_corridor_pace,pc),a0
		addq.l	#1,(PaceContacts,a0)
		move.l	(sp)+,a0
		rts
_CorridorHit	move.l	a0,-(sp)
		lea	(_corridor_pace,pc),a0
		addq.l	#1,(PaceHits,a0)
		move.l	(sp)+,a0
		addi.l	#50,($806).w
		rts

; Host mouse deltas can be spread over several scanlines by the emulator.
; Apply the selected cursor fixture after the native poll. The hardware
; still supplies the buttons, and the game consumes this aim normally.
_CorridorCursorTape
		jsr	(CORRIDOR_INPUT).l
		move.w	sr,-(sp)
		movem.l	d0-d1/a0,-(sp)
		lea	(_corridor_pace,pc),a0
		tst.l	(PaceUpdates,a0)
		beq.b	.done
		move.l	(PaceField,a0),d0
		sub.l	(PaceEpoch,a0),d0
		lea	(.wall,pc),a0
		move.l	(_verify_cursor_tape,pc),d1
		cmpi.l	#2,d1
		bne.b	.tape
		lea	(.alley,pc),a0
.tape
		moveq	#0,d1
.find		move.w	(a0)+,d1
		bmi.b	.done
		cmp.l	d1,d0
		blo.b	.done
		move.w	(a0)+,d1
		bmi.b	.y
		move.w	d1,(CORRIDOR_AIM_X).l
.y		move.w	(a0)+,d1
		bmi.b	.find
		move.w	d1,(CORRIDOR_AIM_Y).l
		bra.b	.find
.done		movem.l	(sp)+,d0-d1/a0
		move.w	(sp)+,sr
		rts
.wall		dc.w	8,213,-1,14,266,-1,20,319,-1
		dc.w	121,266,-1,127,213,-1,133,160,-1,-1
.alley		dc.w	8,160,75,374,0,75,411,160,75,492,153,67,-1

; A2 is the input to the VBL shot query. The native MOVEA preserves CCR.
_CorridorLogicalImage
		move.w	sr,-(sp)
		move.l	(_corridor_pace+PaceLogical,pc),a2
		cmpa.w	#0,a2
		bne.b	.done
		move.l	(CORRIDOR_VISIBLE).l,a2
.done		move.w	(sp)+,sr
		rts

_CorridorComplete
		movem.l	d0-d7/a0-a2,-(sp)
		move.l	(_corridor_fast_image,pc),d0
		beq.b	.native_image
		move.l	d0,a1
		move.l	(CORRIDOR_BACK).l,d0
		addi.l	#CorridorViewportOffset,d0
		move.l	d0,($c0).w
		bra.b	.image_ready
.native_image
		lea	(_corridor_pace,pc),a0
.wait_retire	tst.l	(PacePending,a0)
		bne.b	.wait_retire
		move.l	(_expmem,pc),a1
		cmpa.l	(_corridor_pace+PaceLogical,pc),a1
		bne.b	.copy
		lea	(CORRIDOR_IMAGE,a1),a1
.copy		move.l	a1,-(sp)
		move.l	(CORRIDOR_BACK).l,a0
		bsr.w	_CorridorBlitter
		bsr.w	_CopyCorridorImage
		move.l	(sp)+,a1
.image_ready
		lea	(_corridor_draw,pc),a0
		move.l	a1,(FrameImage,a0)
		lea	(_corridor_pace,pc),a0

; Publish at the end of the due field's interrupt, after combat used the
; previous image. The foreground can draw while the completed image waits.
		move.w	sr,-(sp)
		ori.w	#$0700,sr
		move.l	(PaceLastStep,a0),d1
		addq.l	#LogicalPhase,d1
		move.l	(PaceField,a0),d0
		cmp.l	d0,d1
		bge.b	.queue
		addq.l	#1,(PaceRasterLate,a0)
		move.l	d0,d1
		addq.l	#1,d1
.queue		move.l	a1,(PacePending,a0)
		move.l	d1,(PaceLogicalDue,a0)
		cmp.l	d0,d1
		bne.b	.restore
		bsr.w	_CorridorLatch
.restore	move.w	(sp)+,sr

		move.l	(_verify_pacing,pc),d0
		cmpi.l	#3,d0
		beq.b	.interpolate
		bsr.b	.wait_logical
		cmpi.l	#2,d0
		bne.b	.swap
		btst	#0,(PaceReady+3,a0)
		bne.b	.swap
		addq.l	#1,(PaceSkipped,a0)
		movem.l	(sp)+,d0-d7/a0-a2
		rts
.interpolate	movem.l	a3-a6,-(sp)
		bsr.w	_CorridorPresent
		lea	(_corridor_draw,pc),a1
		move.l	(EntryStart,a1),(PreviousStart,a1)
		move.l	(EntryEnd,a1),(PreviousEnd,a1)
		movem.l	(sp)+,a3-a6
		tst.l	d0
		beq.b	.show
		movem.l	(sp)+,d0-d7/a0-a2
		rts
.show		bsr.b	.wait_logical
.swap		bsr.w	_CopyFastCorridorPicture
		lea	(_corridor_pace,pc),a0
		addq.l	#1,(PaceShown,a0)
		movem.l	(sp)+,d0-d7/a0-a2
		jmp	(CORRIDOR_SWAP).l
.wait_logical	tst.l	(PacePending,a0)
		bne.b	.wait_logical
		rts

; a0/a1 are CPU pointers, so either side can be Fast RAM.
_CopyCorridorImage
		move.w	#CORRIDOR_IMAGE/32-1,d7
.block		movem.l	(a0)+,d0-d6/a2
		movem.l	d0-d6/a2,(a1)
		lea	(32,a1),a1
		dbf	d7,.block
		rts

_CorridorBlitter
		btst	#6,(_custom+dmaconr).l
		bne.b	_CorridorBlitter
		rts

; The foreground samples the bitmap immediately after the raster. Wait
; for the last blit even when this pass had no usable presentation entries.
_CorridorReadAim
		move.l	(_corridor_fast_image,pc),d2
		beq.b	.wait
		move.l	d2,a2
		bra.b	.read
.wait		bsr.b	_CorridorBlitter
.read		jmp	(CORRIDOR_AIM_READ).l

_CorridorReadInterruptAim
		jsr	(CORRIDOR_AIM_READ).l
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_corridor_pace,pc),a0
		move.w	d0,(PaceInterruptPen+2,a0)
		addq.l	#1,(PaceInterruptReads,a0)
		move.l	(sp)+,a0
		move.w	(sp)+,sr
		rts

; Foreground combat consumes one aim and fire sample per world update.
; The projectile interrupt sees the previous native field's fire input.
_CheckCorridorSampleSites
		lea	(_corridor_sample_sites,pc),a0
.next		move.l	(a0)+,d0
		beq.b	.valid
		move.l	d0,a1
		move.w	(a0)+,d0
		cmp.w	(a1)+,d0
		bne.b	.done
		move.l	(a0)+,d0
		cmp.l	(a1),d0
		bne.b	.done
		addq.l	#2,a0
		bra.b	.next
.valid		moveq	#0,d0
.done		rts

_PatchCorridorSampleSites
		lea	(_corridor_sample_sites,pc),a0
.next		move.l	(a0)+,d0
		beq.b	.done
		move.l	d0,a1
		addq.l	#6,a0
		lea	(_corridor_pace,pc),a3
		adda.w	(a0)+,a3
		move.l	a3,(2,a1)
		bra.b	.next
.done		rts

_corridor_sample_sites
		dc.l	CorridorSelectAim
		dc.w	$23f9
		dc.l	CORRIDOR_AIM_X
		dc.w	PaceFrameAim
		dc.l	CorridorReadAimX
		dc.w	$3039
		dc.l	CORRIDOR_AIM_X
		dc.w	PaceFrameAim
		dc.l	CorridorReadAimY
		dc.w	$3239
		dc.l	CORRIDOR_AIM_Y
		dc.w	PaceFrameAim+2
		dc.l	GAME_OVERLAY+$72a
		dc.w	$33c0
		dc.l	GAME_OVERLAY+$814
		dc.w	PaceForegroundPen+2
		dc.l	CorridorRecordFire
		dc.w	$4a79
		dc.l	CorridorNativeFire
		dc.w	PaceFrameFire
		dc.l	CorridorActorFire
		dc.w	$4a79
		dc.l	CorridorNativeFire
		dc.w	PaceFrameFire
		dc.l	CorridorImpactFire
		dc.w	$4a79
		dc.l	CorridorNativeFire
		dc.w	PaceFrameFire
		dc.l	CorridorImpactPen
		dc.w	$3039
		dc.l	GAME_OVERLAY+$814
		dc.w	PaceForegroundPen+2
		dc.l	CorridorProjectileFire
		dc.w	$4a79
		dc.l	CorridorNativeFire
		dc.w	PaceVblFire
		dc.l	CorridorMoveForward
		dc.w	$4a79
		dc.l	CorridorForward
		dc.w	PaceFrameForward
		dc.l	CorridorMoveHeading
		dc.w	$3039
		dc.l	CorridorHeading
		dc.w	PaceFrameHeading
		dc.l	CorridorMoveElapsedX
		dc.w	$c1f9
		dc.l	CORRIDOR_ELAPSED
		dc.w	PaceFrameElapsed+2
		dc.l	CorridorMoveElapsedZ
		dc.w	$c3f9
		dc.l	CORRIDOR_ELAPSED
		dc.w	PaceFrameElapsed+2
		dc.l	CorridorViewHeading
		dc.w	$33f9
		dc.l	CorridorHeading
		dc.w	PaceFrameHeading
		dc.l	CorridorRecordHeading
		dc.w	$3379
		dc.l	CorridorHeading
		dc.w	PaceFrameHeading
; The VBL types the mission text and blinks its cursor. Draw from one
; update's text state even when the raster finishes across a field boundary.
		dc.l	GAME_OVERLAY+$13cd4
		dc.w	$4a39
		dc.l	CorridorTextDone
		dc.w	PaceText+2
		dc.l	GAME_OVERLAY+$13d42
		dc.w	$3e39
		dc.l	CorridorTextCount
		dc.w	PaceText
		dc.l	GAME_OVERLAY+$13d72
		dc.w	$4a39
		dc.l	CorridorTextCursor
		dc.w	PaceText+3
		dc.l	GAME_OVERLAY+$13e02
		dc.w	$4a39
		dc.l	CorridorTextCursor
		dc.w	PaceText+3
		dc.l	0

		INCLUDE	corridor-present.i
		INCLUDE	corridor-cpu.i
