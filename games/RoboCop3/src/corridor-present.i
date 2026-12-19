; Capture the entries before native projection and sorting modify them.
; The presentation renders use copies of those entries and their own pose.
; The completed native image remains available to gameplay throughout.
CORRIDOR_CLEAR	= GAME_OVERLAY+$f866
CORRIDOR_INSERT	= RENDERER+$1dfc
CORRIDOR_CAMERA	= RENDERER+$1968
CORRIDOR_VIEW	= GAME_OVERLAY+$ff04
CORRIDOR_VIEW_MODE = GAME_OVERLAY+$fda8
CORRIDOR_LISTS	= RENDERER+$84
CORRIDOR_ACTOR_SLOT = RENDERER+$1f0e
CORRIDOR_ACTOR	= GAME_OVERLAY+$124aa
CORRIDOR_MUZZLE	= GAME_OVERLAY+$12590
CORRIDOR_ACTOR_SHAPE = RENDERER+$1330
BeforeOverlay	= 2*CORRIDOR_IMAGE
DrawEntries	= 3*CORRIDOR_IMAGE
EntrySource	= 68
EntrySize	= 72
MaxEntries	= 128
PoseSize	= 18		; pitch, heading, roll and three long coordinates
VerifyFastCorridor = 7
CorridorViewportOffset = 25*40
CorridorViewportBytes = 150*40

_PatchCorridorLists
		cmpi.l	#$4eb90002,($69c,a2)
		bne.b	.unknown
		cmpi.w	#$6866,($6a0,a2)
		bne.b	.unknown
		cmpi.l	#$4eb90007,(GAME_OVERLAY+$fdb6).l
		bne.b	.unknown
		cmpi.w	#$9018,(GAME_OVERLAY+$fdba).l
		bne.b	.unknown
		cmpi.l	#$60001de2,(RENDERER+$18).l
		bne.b	.unknown
		lea	(_VerifyCorridorDraw,pc),a0
		cmpa.l	(CORRIDOR_DRAW1+2,a2),a0
		bne.b	.unknown
		cmpa.l	(CORRIDOR_DRAW2+2,a2),a0
		bne.b	.unknown
		lea	(_corridor_draw,pc),a0
		clr.w	(LastValid,a0)
		clr.l	(EntryTail,a0)
		clr.l	(PreviousStart,a0)
		clr.l	(PreviousEnd,a0)
		pea	(_CorridorBeginDraw,pc)
		move.l	(sp)+,($69e,a2)
		pea	(_CorridorRecordEntry,pc)
		move.l	(sp)+,(GAME_OVERLAY+$fdb8).l
		pea	(_CorridorDrawFirst,pc)
		move.l	(sp)+,(CORRIDOR_DRAW1+2,a2)
		pea	(_CorridorDrawSecond,pc)
		move.l	(sp)+,(CORRIDOR_DRAW2+2,a2)
		moveq	#1,d0
		rts
.unknown	moveq	#0,d0
		rts

EntryStart	= 0
EntryTail	= 4
EntrySplit	= 8
EntryEnd	= 12
EntryLimit	= 16
PreviousStart	= 20
PreviousEnd	= 24
LastValid	= 28
CurrentPose	= 30
LastPose	= CurrentPose+PoseSize
MixedPose	= LastPose+PoseSize
FrameImage	= MixedPose+PoseSize
PresentField	= FrameImage+4
Blend		= PresentField+4
BlendBack	= Blend+2
BackTouched	= BlendBack+2
Presented	= BackTouched+2
_corridor_draw	dcb.b	Presented+2,0
_corridor_fast_image dc.l 0

_CorridorBeginDraw
		movem.l	a0-a1,-(sp)
		lea	(_corridor_draw,pc),a0
		move.l	(_expmem,pc),a1
		adda.l	#DrawEntries,a1
		cmpa.l	(PreviousStart,a0),a1
		bne.b	.buffer
		lea	(MaxEntries*EntrySize,a1),a1
.buffer
		move.l	a1,(EntryStart,a0)
		move.l	a1,(EntryTail,a0)
		move.l	a1,(EntrySplit,a0)
		lea	(MaxEntries*EntrySize,a1),a1
		move.l	a1,(EntryLimit,a0)
		lea	(_corridor_pace,pc),a0
		clr.l	(PaceObjects,a0)
		clr.l	(PaceRejected,a0)
		movem.l	(sp)+,a0-a1
		bsr.w	_BeginFastCorridor
		bne.b	.fast
		jmp	(CORRIDOR_CLEAR).l
.fast		rts

; The normal corridor viewport uses CPU model, span and text routines.
; Render into the inactive logical image while the interrupt reads the
; previous one. Display DMA continues to use the original Chip buffers.
_BeginFastCorridor
		movem.l	d0-d7/a0-a3,-(sp)
		lea	(_corridor_fast_image,pc),a0
		clr.l	(a0)
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyFastCorridor,d0
		bne.b	.native
		lea	(_corridor_cpu_drawing_ready,pc),a1
		tst.w	(a1)
		beq.b	.native
		lea	(_corridor_pace,pc),a1
		tst.l	(PacePending,a1)
		bne.b	.native		; both Fast images are still in use
		tst.w	(CORRIDOR_VIEW_MODE).l
		bne.b	.native
		lea	(CORRIDOR_ACTOR_SLOT-12).l,a1
		cmpi.l	#RENDERER+$11de,(a1)+
		bne.b	.native
		cmpi.l	#RENDERER+$1232,(a1)+
		bne.b	.native
		cmpi.l	#CORRIDOR_ACTOR_SHAPE,(a1)+
		bne.b	.native
		cmpi.l	#CORRIDOR_ACTOR,(a1)+
		bne.b	.native
		moveq	#27,d0		; renderer dispatch slots 4 through 31
.check		tst.l	(a1)+
		dbne	d0,.check
		bne.b	.native
		bra.b	.select
.native		moveq	#0,d0
		movem.l	(sp)+,d0-d7/a0-a3
		rts
.select
		move.l	(_expmem,pc),a1
		cmpa.l	(_corridor_pace+PaceLogical,pc),a1
		bne.b	.clear
		lea	(CORRIDOR_IMAGE,a1),a1
.clear		move.l	a1,(a0)
		lea	(CorridorViewportOffset,a1),a0
		move.l	a0,($c0).w
		move.l	a1,a0
		moveq	#0,d0
		move.l	d0,d1
		move.l	d0,d2
		move.l	d0,d3
		move.l	d0,d4
		move.l	d0,d5
		move.l	d0,d6
		move.l	d0,a1
		move.l	d0,a2
		move.l	d0,a3
		moveq	#CorridorViewportOffset/40-1,d7
		bsr.b	.fill_rows
		move.l	a0,-(sp)
		lea	(CorridorViewportBytes,a0),a0
		move.w	#(CORRIDOR_IMAGE-CorridorViewportOffset-CorridorViewportBytes)/40-1,d7
		bsr.b	.fill_rows
		move.l	(sp)+,a0
		moveq	#-1,d0
		move.l	d0,d1
		move.l	d0,d2
		move.l	d0,d3
		move.l	d0,d4
		move.l	d0,d5
		move.l	d0,d6
		move.l	d0,a1
		move.l	d0,a2
		move.l	d0,a3
		move.w	#CorridorViewportBytes/40-1,d7
		bsr.b	.fill_rows
		lea	(_corridor_pace,pc),a0
		addq.l	#1,(PaceFastRasters,a0)
		moveq	#1,d0
		movem.l	(sp)+,d0-d7/a0-a3
		rts
.fill_rows	movem.l	d0-d6/a1-a3,(a0)
		lea	(40,a0),a0
		dbf	d7,.fill_rows
		rts

_CopyFastCorridorPicture
		move.l	(_corridor_fast_image,pc),d0
		beq.b	.done
		move.l	d0,a0
		move.l	(CORRIDOR_BACK).l,a1
		bsr.w	_CopyCorridorImage
.done		rts

; The caller saves d0-a6. Keep d0-d2 and a1, the projection operands.
_CorridorRecordEntry
		lea	(_corridor_draw,pc),a0
		move.l	(EntryTail,a0),d3
		beq.b	.native
		moveq	#-1,d4
		cmp.l	(EntryLimit,a0),d3
		beq.b	.invalidate
		move.b	(27,a1),d4
		andi.b	#$7c,d4
		cmpi.b	#12,d4
		bhi.b	.invalidate
		bne.b	.copy
		cmpi.w	#1,(46,a1)	; actor draw selector
		bhi.b	.invalidate
.copy
		move.l	d3,a2
		move.l	a1,(EntrySource,a2)
		move.l	a1,a3
		movem.l	(a3)+,d3-d7/a4-a6
		movem.l	d3-d7/a4-a6,(a2)
		lea	(32,a2),a2
		move.l	(a3)+,(a2)+
		move.l	(a3)+,(a2)+
		move.l	(a3)+,(a2)+
		move.w	(a3)+,(a2)+
		move.b	(27,a1),d4
		andi.b	#$7c,d4
		cmpi.b	#12,d4
		bne.b	.advance
		move.w	(a3)+,(a2)+
		movem.l	(a3)+,d3-d7
		movem.l	d3-d7,(a2)
		suba.w	#2,a2
.advance	lea	(EntrySize-46,a2),a2
		move.l	a2,(EntryTail,a0)
.native		jmp	(CORRIDOR_INSERT).l
.invalidate	clr.l	(EntryTail,a0)
		lea	(_corridor_pace,pc),a0
		and.l	#$ff,d4
		move.l	d4,(PaceRejected,a0)
		bra.b	.native

_CorridorDrawFirst
		move.l	a0,-(sp)
		lea	(_corridor_draw,pc),a0
		move.l	(EntryTail,a0),(EntrySplit,a0)
		move.l	(sp)+,a0
		jmp	(CORRIDOR_RASTER).l

_CorridorDrawSecond
		jsr	(CORRIDOR_RASTER).l
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a2,-(sp)
		lea	(_corridor_draw,pc),a0
		move.l	(EntryTail,a0),d0
		clr.l	(EntryTail,a0)
		move.l	d0,(EntryEnd,a0)
		beq.b	.done
		tst.w	(CORRIDOR_VIEW_MODE).l
		bne.b	.invalidate
		lea	(CurrentPose,a0),a1
		lea	(CORRIDOR_VIEW).l,a2
		moveq	#PoseSize/2-1,d0
.pose		move.w	(a2)+,(a1)+
		dbf	d0,.pose
		move.l	(EntryEnd,a0),d0
		sub.l	(EntryStart,a0),d0
		divu.w	#EntrySize,d0
		and.l	#$ffff,d0
		lea	(_corridor_pace,pc),a0
		move.l	d0,(PaceObjects,a0)
		move.l	(_expmem,pc),a1
		adda.l	#BeforeOverlay,a1
		move.l	(_corridor_fast_image,pc),d0
		bne.b	.image
		move.l	(CORRIDOR_BACK).l,d0
.image		move.l	d0,a0
		bsr.w	_CorridorBlitter
		bsr.w	_CopyCorridorImage
.done		movem.l	(sp)+,d0-d7/a0-a2
		move.w	(sp)+,sr
		rts
.invalidate	clr.l	(EntryEnd,a0)
		bra.b	.done

; Aim each render at a field two or more fields ahead. Display the pose
; one world step behind that field. Leave two fields for the exact image
; and the next update even if a preview misses its own field.
_CorridorPresent
		lea	(_corridor_draw,pc),a4
		clr.w	(BackTouched,a4)
		clr.w	(Presented,a4)
		tst.l	(EntryEnd,a4)
		bne.b	.have_view
		clr.w	(LastValid,a4)
		bra.w	.finish
.have_view
		tst.w	(LastValid,a4)
		beq.w	.finish
		cmpi.l	#CORRIDOR_ACTOR,(CORRIDOR_ACTOR_SLOT).l
		bne.w	.finish
		lea	(_corridor_pace,pc),a0
		move.l	(PaceNext,a0),d0
		sub.l	(PaceField,a0),d0
		cmpi.l	#4,d0
		blt.w	.finish
		bsr.w	_BuildCorridorOverlay
.plan		lea	(_corridor_pace,pc),a0
		lea	(_corridor_draw,pc),a4
		move.l	(PaceLastStep,a0),d1
		addq.l	#LogicalPhase,d1
		move.l	(PaceField,a0),d0
		addq.l	#2,d0
		cmp.l	d1,d0
		bhs.b	.target
		move.l	d1,d0
.target		move.l	(PaceNext,a0),d1
		sub.l	d0,d1
		cmpi.l	#2,d1
		blt.w	.finish
		move.l	d0,(PresentField,a4)
		sub.l	(PaceScheduled,a0),d0
		swap	d0
		lsr.l	#1,d0
		divu.w	(PacePeriod+2,a0),d0
		move.w	d0,(Blend,a4)
		neg.w	d0
		addi.w	#$8000,d0
		move.w	d0,(BlendBack,a4)
		bsr.w	_MixCorridorPose
		beq.w	.finish
		st	(BackTouched,a4)
		bsr.w	_DrawCorridorPreview
		lea	(_corridor_pace,pc),a0
		lea	(_corridor_draw,pc),a4
		move.l	(PresentField,a4),d1
		cmp.l	(PaceField,a0),d1
		bls.b	.missed
.wait_field	cmp.l	(PaceField,a0),d1
		bhi.b	.wait_field
		jsr	(CORRIDOR_SWAP).l
		lea	(_corridor_pace,pc),a0
		lea	(_corridor_draw,pc),a4
		st	(Presented,a4)
		addq.l	#1,(PaceShown,a0)
		addq.l	#1,(PaceInterpolated,a0)
		bra.w	.plan
.missed		addq.l	#1,(PaceMissedDraw,a0)
		bra.w	.plan
.finish		lea	(_corridor_draw,pc),a4
		tst.w	(BackTouched,a4)
		beq.b	.remember
		move.l	(FrameImage,a4),a0
		move.l	(CORRIDOR_BACK).l,a1
		bsr.w	_CopyCorridorImage
.remember	tst.l	(EntryEnd,a4)
		beq.b	.result
		lea	(CurrentPose,a4),a0
		lea	(LastPose,a4),a1
		moveq	#PoseSize/2-1,d7
.save_pose	move.w	(a0)+,(a1)+
		dbf	d7,.save_pose
		move.w	#1,(LastValid,a4)
.result		lea	(_corridor_pace,pc),a0
		moveq	#0,d0
		tst.w	(Presented,a4)
		beq.b	.done
		moveq	#1,d0
		move.l	d0,(PaceExactReady,a0)
.done		rts

_MixCorridorPose
		lea	(CurrentPose,a4),a0
		lea	(LastPose,a4),a1
		lea	(MixedPose,a4),a2
		moveq	#2,d7
.angles		move.w	(a0)+,d0
		sub.w	(a1),d0
		cmpi.w	#-$2000,d0
		blt.b	.cut
		cmpi.w	#$2000,d0
		bgt.b	.cut
		bsr.b	.scale
		add.w	(a1)+,d0
		move.w	d0,(a2)+
		dbf	d7,.angles
		moveq	#2,d7
.coords		move.l	(a0)+,d0
		sub.l	(a1),d0
		cmpi.l	#-256,d0
		blt.b	.cut
		cmpi.l	#256,d0
		bgt.b	.cut
		bsr.b	.scale
		add.l	(a1)+,d0
		move.l	d0,(a2)+
		dbf	d7,.coords
		moveq	#1,d0
		rts
.cut		moveq	#0,d0
		rts
.scale		muls.w	(Blend,a4),d0
		add.l	d0,d0
		swap	d0
		ext.l	d0
		rts

_DrawCorridorPreview
		movem.l	(CORRIDOR_LISTS).l,d0-d1
		movem.l	d0-d1,-(sp)
		pea	(_DrawPresentedActor,pc)
		move.l	(sp)+,(CORRIDOR_ACTOR_SLOT).l
		jsr	(CORRIDOR_CLEAR).l
		lea	(_corridor_draw+MixedPose,pc),a0
		bsr.w	_ApplyCorridorCamera
		lea	(_corridor_draw,pc),a0
		move.l	(EntryStart,a0),a3
		move.l	(EntrySplit,a0),a4
		bsr.w	_DrawCorridorEntries
		lea	(_corridor_draw,pc),a0
		move.l	(EntrySplit,a0),a3
		move.l	(EntryEnd,a0),a4
		bsr.w	_DrawCorridorEntries
		move.l	#CORRIDOR_ACTOR,(CORRIDOR_ACTOR_SLOT).l
		lea	(_corridor_draw+CurrentPose,pc),a0
		bsr.w	_ApplyCorridorCamera
		movem.l	(sp)+,d0-d1
		movem.l	d0-d1,(CORRIDOR_LISTS).l
		bsr.w	_CorridorBlitter
		bra.w	_ApplyCorridorOverlay

_ApplyCorridorCamera
		movem.w	(a0)+,d0-d2
		jmp	(CORRIDOR_CAMERA).l

_DrawCorridorEntries
		clr.l	(CORRIDOR_LISTS).l
		clr.l	(CORRIDOR_LISTS+4).l
		bra.b	.test
.entry		move.l	a3,a1
		bsr.b	_MixCorridorObject
		jsr	(CORRIDOR_INSERT).l
		lea	(EntrySize,a3),a3
.test		cmpa.l	a4,a3
		blo.b	.entry
		jmp	(CORRIDOR_RASTER).l

; Reused slots qualify only if the source record, shape and draw type
; agree. A shifted list, a new shape or a jump uses the current position.
_MixCorridorObject
		movem.l	(34,a1),d0-d2
		lea	(_corridor_draw,pc),a0
		move.l	(PreviousEnd,a0),d3
		beq.w	.done
		move.l	a1,d4
		sub.l	(EntryStart,a0),d4
		add.l	(PreviousStart,a0),d4
		cmp.l	d3,d4
		bhs.b	.done
		move.l	d4,a2
		move.l	(EntrySource,a1),d3
		cmp.l	(EntrySource,a2),d3
		bne.b	.done
		move.l	(22,a1),d3
		cmp.l	(22,a2),d3
		bne.b	.done
		move.w	(26,a1),d3
		cmp.w	(26,a2),d3
		bne.b	.done
		movem.l	(34,a2),d3-d5
		sub.l	d0,d3
		sub.l	d1,d4
		sub.l	d2,d5
		cmpi.l	#-128,d3
		blt.b	.done
		cmpi.l	#128,d3
		bgt.b	.done
		cmpi.l	#-128,d4
		blt.b	.done
		cmpi.l	#128,d4
		bgt.b	.done
		cmpi.l	#-128,d5
		blt.b	.done
		cmpi.l	#128,d5
		bgt.b	.done
		move.w	(BlendBack,a0),d6
		muls.w	d6,d3
		muls.w	d6,d4
		muls.w	d6,d5
		add.l	d3,d3
		add.l	d4,d4
		add.l	d5,d5
		swap	d3
		swap	d4
		swap	d5
		ext.l	d3
		ext.l	d4
		ext.l	d5
		add.l	d3,d0
		add.l	d4,d1
		add.l	d5,d2
.done		rts

; The native type-12 dispatcher also marks the aim pixel and records a
; selected actor. Reuse only its shape and muzzle drawing on this pass.
_DrawPresentedActor
		move.l	a1,-(sp)
		tst.w	(46,a1)
		beq.b	.normal
		moveq	#10,d0
		jsr	(RENDERER+$20).l
		jsr	(CORRIDOR_ACTOR_SHAPE).l
		jsr	(RENDERER+$24).l
		bra.b	.muzzle
.normal		jsr	(CORRIDOR_ACTOR_SHAPE).l
.muzzle		move.l	(sp)+,a1
		tst.w	(18,a1)		; mixed depth can cross the camera plane
		ble.b	.done
		jmp	(CORRIDOR_MUZZLE).l
.done		rts

; Combine the four plane differences into one mask per 32 pixels. Reuse
; the first plane of the before-effects snapshot for the masks.
_BuildCorridorOverlay
		move.l	(_expmem,pc),a0
		adda.l	#BeforeOverlay,a0
		move.l	(_corridor_draw+FrameImage,pc),a1
_BuildViewportOverlay
		move.w	#8000/4-1,d7
.pixels		move.l	(a0),d0
		move.l	(a1),d1
		eor.l	d1,d0
		move.l	(8000,a0),d2
		move.l	(8000,a1),d3
		eor.l	d3,d2
		or.l	d2,d0
		move.l	(16000,a0),d2
		move.l	(16000,a1),d4
		eor.l	d4,d2
		or.l	d2,d0
		move.l	(24000,a0),d2
		move.l	(24000,a1),d5
		eor.l	d5,d2
		or.l	d2,d0
		move.l	d0,(a0)+
		addq.l	#4,a1
		dbf	d7,.pixels
		rts

_ApplyCorridorOverlay
		move.l	(_expmem,pc),a0
		adda.l	#BeforeOverlay,a0
		move.l	(_corridor_draw+FrameImage,pc),a1
		move.l	(CORRIDOR_BACK).l,a2
_ApplyViewportOverlay
		move.w	#8000/4-1,d7
_ApplyViewportOverlayRows
.pixels		move.l	(a0)+,d0
		beq.b	.next
		move.l	(a1),d1
		move.l	(8000,a1),d3
		move.l	(16000,a1),d4
		move.l	(24000,a1),d5
		move.l	(a2),d2
		eor.l	d2,d1
		and.l	d0,d1
		eor.l	d2,d1
		move.l	d1,(a2)
		move.l	(8000,a2),d2
		eor.l	d2,d3
		and.l	d0,d3
		eor.l	d2,d3
		move.l	d3,(8000,a2)
		move.l	(16000,a2),d2
		eor.l	d2,d4
		and.l	d0,d4
		eor.l	d2,d4
		move.l	d4,(16000,a2)
		move.l	(24000,a2),d2
		eor.l	d2,d5
		and.l	d0,d5
		eor.l	d2,d5
		move.l	d5,(24000,a2)
.next		addq.l	#4,a1
		addq.l	#4,a2
		dbf	d7,.pixels
		rts
