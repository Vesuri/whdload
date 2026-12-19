; Arcade batches share the polygon renderer. Capture its world-space inputs
; while the foreground builds each batch, including the explosion cel chosen
; by the foreground. Replay the inputs without calling those writers again.
SnapshotEntrySize	= 72
SnapshotEntryXYZ	= 52
SnapshotEntrySource = 64
SnapshotEntryInsert = 68
SnapshotMaxEntries = 256
SnapshotEntries	= SnapshotMaxEntries*SnapshotEntrySize
SnapshotPolygonImage = 2*SnapshotEntries
SnapshotExactImage = SnapshotPolygonImage+CORRIDOR_IMAGE
SnapshotBackdropImage = SnapshotExactImage+CORRIDOR_IMAGE
SnapshotFastImage = SnapshotBackdropImage+CORRIDOR_IMAGE
		IFGT	SnapshotFastImage+CORRIDOR_IMAGE-VerifyExpSize
		FAIL	"Arcade snapshots exceed the verification workspace"
		ENDC
SnapshotBatchCall = 0
SnapshotBatch	= 4
SnapshotCamera	= 8
SnapshotSwap	= 12
SnapshotBack	= 16
SnapshotClear	= 20
SnapshotViewMode = 24
SnapshotViewFlag = 28
SnapshotView	= 32
SnapshotShift	= 34
SnapshotGroupBytes = 36
SnapshotPool	= 38
SnapshotPublish	= 42
SnapshotCameraCall = 46
SnapshotInserts	= 50
DuelExternalView = GAME_OVERLAY+$64e6
DuelFullViewport = GAME_OVERLAY+$85f
DuelAimShape	= RENDERER+$1f16
DuelAimCallback = GAME_OVERLAY+$a040
FlightSwapCall	= GAME_OVERLAY+$1d2
FlightSwap	= GAME_OVERLAY+$17c8
FlightViewportLine = $13
ArcadeInsertPoint = RENDERER+$1df8
VerifyFlightDecoupled = 3
VerifyExactPreview = 4
VerifyDriveDecoupled = 5
VerifyDriveFastPreview = 10
DriveViewportRows = 122
DriveViewportBytes = DriveViewportRows*40
DriveViewportBottom = RENDERER+$5a
DriveMusicCode	= $d0000

_ArcadeSnapshotSites
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#11,d0
		beq.b	.duel
		cmpi.l	#10,d0
		beq.b	.drive
		lea	(.pal_flight,pc),a1
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.done
		lea	(.ntsc_flight,pc),a1
.done		rts
.duel		lea	(.duel_view,pc),a1
		rts
.drive		lea	(.pal_drive,pc),a1
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.done
		lea	(.ntsc_drive,pc),a1
		rts
.pal_flight	dc.l	GAME_OVERLAY+$222,GAME_OVERLAY+$4d78
		dc.l	GAME_OVERLAY+$15b4,GAME_OVERLAY+$17c8,GAME_OVERLAY+$1dc8
		dc.l	GAME_OVERLAY+$5302,GAME_OVERLAY+$52ee,GAME_OVERLAY+$4eb2
		dc.w	0,1000,12
		dc.l	GAME_OVERLAY+$3d3a,GAME_OVERLAY+$179a
		dc.l	0
		dc.w	$4e5c,$4ee8,$4f24,$5464,$5606,0
.ntsc_flight	dc.l	GAME_OVERLAY+$222,GAME_OVERLAY+$4d6c
		dc.l	GAME_OVERLAY+$15b4,GAME_OVERLAY+$17c8,GAME_OVERLAY+$1dbc
		dc.l	GAME_OVERLAY+$52f6,GAME_OVERLAY+$52e2,GAME_OVERLAY+$4ea6
		dc.w	0,1000,12
		dc.l	GAME_OVERLAY+$3d2e,GAME_OVERLAY+$179a
		dc.l	0
		dc.w	$4e50,$4edc,$4f18,$5458,$55fa,0
.pal_drive	dc.l	GAME_OVERLAY+$268,GAME_OVERLAY+$8cc2
		dc.l	GAME_OVERLAY+$1ace,GAME_OVERLAY+$1f14,GAME_OVERLAY+$4f40
		dc.l	0,GAME_OVERLAY+$139f2,0
		dc.w	3,0,12
		dc.l	GAME_OVERLAY+$6156,GAME_OVERLAY+$1ee6
		dc.l	GAME_OVERLAY+$13874
		dc.w	$8eda,$8f16,$9046,$91e8,$f246,$f30a,$fbb4,0
.ntsc_drive	dc.l	GAME_OVERLAY+$268,GAME_OVERLAY+$8cc4
		dc.l	GAME_OVERLAY+$1ace,GAME_OVERLAY+$1f14,GAME_OVERLAY+$4f42
		dc.l	0,GAME_OVERLAY+$13986,0
		dc.w	3,0,12
		dc.l	GAME_OVERLAY+$6158,GAME_OVERLAY+$1ee6
		dc.l	GAME_OVERLAY+$13808
		dc.w	$8edc,$8f18,$9048,$91ea,$f1e8,$f2ac,$fb56,0
.duel_view	dc.l	GAME_OVERLAY+$370,GAME_OVERLAY+$6436
		dc.l	GAME_OVERLAY+$146e,GAME_OVERLAY+$162e,GAME_OVERLAY+$37b0
		dc.l	0,GAME_OVERLAY+$6560,0
		dc.w	7,0,4
		dc.l	0,0
		dc.l	0
		dc.w	$6458,$64ae,$64cc,$651e,$916a,$9f3e,$9f94,$9ff8,0

_CheckArcadeSnapshots
		move.l	(_expmem,pc),d0
		cmpi.l	#$200000,d0
		blo.w	.unknown
		bsr.w	_ArcadeSnapshotSites
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyFlightDecoupled,d0
		bne.b	.batch
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#8,d0
		bne.w	.unknown
		cmpi.w	#$4eb9,(FlightSwapCall).l
		bne.w	.unknown
		cmpi.l	#FlightSwap,(FlightSwapCall+2).l
		bne.w	.unknown
.batch
		move.l	(SnapshotBatchCall,a1),a2
		cmpi.w	#$4eb9,(a2)
		bne.w	.unknown
		move.l	(SnapshotBatch,a1),d0
		cmp.l	(2,a2),d0
		bne.b	.unknown
		move.l	(SnapshotClear,a1),d0
		beq.b	.camera
		move.l	d0,a2
		cmpi.l	#$0839000e,(a2)
		bne.b	.unknown
.camera		move.l	(SnapshotCameraCall,a1),d0
		beq.b	.inserts
		move.l	d0,a2
		cmpi.w	#$4eb9,(a2)
		bne.b	.unknown
		cmpi.l	#RENDERER+$c,(2,a2)
		bne.b	.unknown
.inserts	lea	(SnapshotInserts,a1),a1
		lea	(GAME_OVERLAY).l,a0
.check		move.w	(a1)+,d0
		beq.b	.valid
		moveq	#0,d1
		move.w	d0,d1
		move.l	a0,a2
		adda.l	d1,a2
		cmpi.w	#$4eb9,(a2)
		bne.b	.unknown
		move.l	(2,a2),d0
		cmpi.l	#RENDERER+$14,d0
		bne.b	.object
		cmpi.l	#$60001de2,(RENDERER+$14).l
		bne.b	.unknown
		cmpi.l	#$94ca600a,(ArcadeInsertPoint).l
		beq.b	.check
		bra.b	.unknown
.object
		cmpi.l	#RENDERER+$18,d0
		beq.b	.check
		cmpi.l	#CORRIDOR_INSERT,d0
		beq.b	.check
.unknown	moveq	#0,d0
		rts
.valid		moveq	#1,d0
		rts

_PatchArcadeSnapshots
		bsr.w	_ArcadeSnapshotSites
		lea	(_arcade_fast_canvas,pc),a2
		clr.l	(a2)
		clr.w	(4,a2)
		move.l	(_verify_cursor_tape,pc),d0
		cmpi.l	#VerifyDriveFastPreview,d0
		bne.b	.config
		cmpi.l	#10,(_verify_pacing-_arcade_fast_canvas,a2)
		bne.b	.config
		move.l	a1,-(sp)
		bsr.w	_PatchCorridorCpuLine
		bne.b	.restore
		st	(4,a2)
.restore	move.l	(sp)+,a1
.config
		lea	(_arcade_snap_config,pc),a2
		move.l	a1,(a2)
		move.l	(SnapshotBatchCall,a1),a0
		bsr.w	_ClearArcadeHistory
		move.w	#8000/4,(_arcade_viewport_longs-_arcade_preview,a2)
		clr.l	(SnapshotChip,a2)
		clr.l	(SnapshotAltChip,a2)
		clr.l	(SnapshotDisplayedChip,a2)
		clr.w	(SnapshotLogicalOnly,a2)
		lea	(_RecordArcadeBatches,pc),a2
		move.l	a2,(2,a0)
		move.l	(SnapshotCameraCall,a1),d0
		beq.b	.capture
		move.l	d0,a0
		lea	(_RecordDriveCamera,pc),a2
		move.l	a2,(2,a0)
.capture
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyFlightDecoupled,d0
		bne.b	.inserts
		pea	(_SwapFlightPictures,pc)
		move.l	(sp)+,(FlightSwapCall+2).l
.inserts
		lea	(SnapshotInserts,a1),a1
		lea	(GAME_OVERLAY).l,a0
.insert		move.w	(a1)+,d0
		beq.b	.raster
		moveq	#0,d1
		move.w	d0,d1
		lea	(_RecordArcadeObject,pc),a2
		cmpi.l	#RENDERER+$14,(2,a0,d1.l)
		bne.b	.set_insert
		lea	(_RecordArcadePoint,pc),a2
.set_insert
		move.l	a2,(2,a0,d1.l)
		bra.b	.insert
.raster		lea	(SceneRaster,a3),a1
		lea	(_ArcadeSnapshotRaster,pc),a0
.patch		move.l	(a1)+,d0
		beq.b	.done
		move.l	d0,a2
		move.l	a0,(2,a2)
		bra.b	.patch
.done		rts

_arcade_snap_config	dc.l	0
_arcade_snap_tail	dc.l	0
_arcade_snap_limit	dc.l	0
_arcade_snap_active	dc.w	0
SnapshotLimit	= _arcade_snap_limit-_arcade_snap_tail
SnapshotActive	= _arcade_snap_active-_arcade_snap_tail
_drive_camera_angles	dcb.l	3,0
_arcade_viewport_longs dc.w	8000/4

; The cockpit setup passes yaw and roll in registers without storing
; them beside the camera position. Save the actual projection inputs.
_RecordDriveCamera
		move.l	a1,-(sp)
		lea	(_drive_camera_angles,pc),a1
		movem.l	d0-d2,(a1)
		move.l	(sp)+,a1
		jmp	(RENDERER+$c).l

_RecordArcadeBatches
		movem.l	a0-a1,-(sp)
		lea	(_arcade_preview,pc),a0
		clr.w	(SnapshotLogicalOnly,a0)
		tst.l	(SnapshotAltChip,a0)
		beq.b	.select
		tst.w	(SnapshotHistory,a0)
		beq.b	.select
		tst.w	(SnapshotHealthy,a0)
		beq.b	.select
		move.l	d0,-(sp)
		bsr.w	_CheckArcadeView
		lea	(_arcade_preview,pc),a0
		beq.b	.keep
		st	(SnapshotLogicalOnly,a0)
.keep		move.l	(sp)+,d0
.select
		move.l	(_expmem,pc),a1
		cmpa.l	(SnapshotPreviousEntries,a0),a1
		bne.b	.buffer
		lea	(SnapshotEntries,a1),a1
.buffer		move.l	a1,(SnapshotCurrentEntries,a0)
		clr.w	(SnapshotBatchOffset,a0)
		lea	(_arcade_snap_tail,pc),a0
		move.l	a1,(a0)
		lea	(SnapshotMaxEntries*SnapshotEntrySize,a1),a1
		move.l	a1,(SnapshotLimit,a0)
		st	(SnapshotActive,a0)
		bsr.w	_SaveArcadeBackdrop
		movem.l	(sp)+,a0-a1
		pea	(.return,pc)
		clr.l	-(sp)
		move.l	a0,-(sp)
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBatch,a0),(4,sp)
		move.l	(sp)+,a0
		rts
.return		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_arcade_snap_active,pc),a0
		clr.w	(a0)
		move.l	(sp)+,a0
		move.w	(sp)+,sr
		bra.w	_SaveArcadePicture

_RecordArcadeObject
		pea	(CORRIDOR_INSERT).l
		bra.b	_RecordArcadeEntry
_RecordArcadePoint
		pea	(ArcadeInsertPoint).l
_RecordArcadeEntry
		move.w	sr,-(sp)
		movem.l	d3/a0/a2,-(sp)
		lea	(_arcade_snap_tail,pc),a0
		move.l	(a0),d3
		beq.b	.native
		tst.w	(SnapshotActive,a0)
		beq.b	.native
		cmp.l	(SnapshotLimit,a0),d3
		beq.b	.full
		move.l	d3,a2
		moveq	#$7c,d3
		and.b	(27,a1),d3
		cmpi.b	#16,d3
		bls.b	.capture
		cmpi.b	#20,d3
		bne.b	.full
		cmpi.l	#DuelAimCallback,(DuelAimShape).l
		bne.b	.full
.capture
		movem.l	d0-d2,(SnapshotEntryXYZ,a2)
		move.l	a1,(SnapshotEntrySource,a2)
		move.l	(14,sp),(SnapshotEntryInsert,a2)
		cmpi.b	#12,d3
		bne.b	.shape
		move.l	(46,a1),(46,a2)
		move.w	(50,a1),(50,a2)
.shape
		move.l	a1,-(sp)
		moveq	#44/4-1,d3
.copy		move.l	(a1)+,(a2)+
		dbf	d3,.copy
		move.w	(a1),(a2)+
		move.l	(sp)+,a1
		lea	(SnapshotEntrySize-46,a2),a2
		move.l	a2,(a0)
.native		movem.l	(sp)+,d3/a0/a2
		move.w	(sp)+,sr
		rts
.full		clr.l	(a0)
		bra.b	.native

_ArcadeSnapshotRaster
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#7,d0
		bne.b	.record_end
		lea	(_arcade_state,pc),a0
		lea	(_arcade_snap_active,pc),a1
		tst.w	(a1)
		beq.b	.native
		move.l	(_arcade_snap_tail,pc),d0
		beq.b	.fallback
		move.l	d0,a4
		move.l	(_arcade_preview+SnapshotCurrentEntries,pc),a3
		movem.l	(CORRIDOR_LISTS).l,d0-d1
		movem.l	d0-d1,-(sp)
		bsr.w	_DrawArcadeBatch
		movem.l	(sp)+,d0-d1
		movem.l	d0-d1,(CORRIDOR_LISTS).l
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeReplayed,a0)
		bsr.b	.reset
		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,sr
		rts
.fallback	addq.l	#1,(ArcadeFallback,a0)
		bsr.b	.reset
.native		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,sr
		bra.w	_ArcadeRaster
.reset		lea	(_arcade_snap_tail,pc),a0
		move.l	(_arcade_preview+SnapshotCurrentEntries,pc),(a0)
		rts
.record_end
		lea	(_arcade_preview,pc),a0
		move.w	(SnapshotBatchOffset,a0),d0
		cmpi.w	#12,d0
		bhs.b	.native
		move.l	(_arcade_snap_tail,pc),(SnapshotEnds,a0,d0.w)
		addq.w	#4,(SnapshotBatchOffset,a0)
		tst.w	(SnapshotLogicalOnly,a0)
		beq.b	.native
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeSkipped,a0)
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#10,d0
		bne.b	.skip
		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,sr
		bra.w	_DrawRoadScanline
.skip
		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,sr
		rts

_SwapFlightPictures
		move.l	a0,-(sp)
		lea	(_arcade_preview,pc),a0
		tst.b	(GAME_OVERLAY+$6a4).l
		bne.b	.native
		tst.w	(SnapshotLogicalOnly,a0)
		bne.b	.logical
.native
		clr.l	(SnapshotDisplayedChip,a0)
		move.l	(sp)+,a0
		jmp	(FlightSwap).l
.logical	move.l	(sp)+,a0
_AdvanceArcadeBuffers
		move.l	a0,-(sp)
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBack,a0),a0
		move.l	(a0),d1
		move.l	(-4,a0),d2
		move.l	d2,(a0)
		move.l	d2,($c0).w
		move.l	d1,(-4,a0)
		move.l	(sp)+,a0
		rts

_DrawArcadeBatch
		clr.l	(CORRIDOR_LISTS).l
		clr.l	(CORRIDOR_LISTS+4).l
		bra.b	.end
.rebuild	move.l	a3,a1
		movem.l	(SnapshotEntryXYZ,a1),d0-d2
		lea	(_arcade_preview,pc),a0
		tst.w	(SnapshotBlendBack,a0)
		beq.b	.insert
		bsr.w	_MixArcadeObject
.insert
		move.l	(SnapshotEntryInsert,a1),a2
		jsr	(a2)
		lea	(SnapshotEntrySize,a3),a3
.end		cmpa.l	a4,a3
		blo.b	.rebuild
		jmp	(CORRIDOR_RASTER).l

SnapshotEnds	= 0			; three ends, one per native raster call
SnapshotBatchOffset = 12
SnapshotReady	= 14
SnapshotHistory	= 16
SnapshotTarget	= 18
SnapshotCurrent	= 22
SnapshotPrevious	= SnapshotCurrent+24
SnapshotMixed	= SnapshotPrevious+24
SnapshotCurrentEntries = SnapshotMixed+24
SnapshotPreviousEntries = SnapshotCurrentEntries+4
SnapshotPreviousEnd = SnapshotPreviousEntries+4
SnapshotBlendBack	= SnapshotPreviousEnd+4
SnapshotBudget	= SnapshotBlendBack+2
SnapshotDrawStart = SnapshotBudget+2
SnapshotChip	= SnapshotDrawStart+4
SnapshotAltChip	= SnapshotChip+4
SnapshotDrawChip = SnapshotAltChip+4
SnapshotDisplayedChip = SnapshotDrawChip+4
SnapshotLogicalOnly = SnapshotDisplayedChip+4
SnapshotOverlayReady = SnapshotLogicalOnly+2
SnapshotHealthy	= SnapshotOverlayReady+2
SnapshotPreviousView = SnapshotHealthy+2
SnapshotCancelled = SnapshotPreviousView+2
_arcade_preview	dcb.b	SnapshotCancelled+2,0
_arcade_fast_canvas	dc.l	0
_arcade_fast_enabled	dc.w	0

_ClearArcadeHistory
		lea	(_arcade_preview,pc),a2
		clr.w	(SnapshotHistory,a2)
		clr.w	(SnapshotReady,a2)
		clr.l	(SnapshotPreviousEntries,a2)
		clr.l	(SnapshotPreviousEnd,a2)
		clr.w	(SnapshotBlendBack,a2)
		clr.w	(SnapshotHealthy,a2)
		move.w	#2,(SnapshotBudget,a2)
		rts

_CheckArcadeView
		move.l	(_arcade_config,pc),a0
		move.l	(SceneGate,a0),d0
		beq.b	.camera
		move.l	d0,a0
		tst.b	(a0)
		bne.b	.invalid
.camera		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotViewMode,a0),d0
		beq.b	.flag
		move.l	d0,a1
		move.w	(SnapshotView,a0),d0
		cmp.w	(a1),d0
		beq.b	.flag
		tst.w	(a1)
		bne.b	.invalid
		cmpi.w	#4,(SnapshotGroupBytes,a0)
		bne.b	.invalid
		tst.b	(DuelExternalView).l
		bne.b	.invalid
.flag		move.l	(SnapshotViewFlag,a0),d0
		beq.b	.valid
		move.l	d0,a1
		tst.b	(a1)
		bne.b	.invalid
.valid		moveq	#1,d0
		rts
.invalid	moveq	#0,d0
		rts

_SaveArcadeBackdrop
		move.l	(_arcade_snap_config,pc),a0
		tst.l	(SnapshotClear,a0)
		bne.b	.done
		lea	(_arcade_preview,pc),a0
		tst.w	(SnapshotHistory,a0)
		beq.b	.done
		movem.l	d0-d7/a2,-(sp)
		bsr.b	_CheckArcadeView
		beq.b	.restore
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#10,d0
		beq.b	.drive
		bsr.w	_CorridorBlitter
		bra.b	.copy
.drive
; _DriveWorldBatch has completed the clear. Leave the separate
; dashboard outside the viewport copies.
		lea	(_arcade_viewport_longs,pc),a1
		move.w	#8000/4,(a1)
		cmpi.w	#DriveViewportRows-1,(DriveViewportBottom).l
		bne.b	.copy
		move.w	#DriveViewportBytes/4,(a1)
.copy
		move.l	(SnapshotBack,a0),a0
		move.l	(a0),a0
		move.l	(_expmem,pc),a1
		adda.l	#SnapshotBackdropImage,a1
		bsr.w	_CopyArcadeImage
.restore	movem.l	(sp)+,d0-d7/a2
.done		rts

; Keep the image before foreground HUD and effect drawing. Their final
; pixels are reapplied to the preview through the viewport overlay mask.
_SaveArcadePicture
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a4,-(sp)
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#7,d0
		beq.w	.done
		lea	(_arcade_preview,pc),a4
		clr.w	(SnapshotReady,a4)
		move.l	(_arcade_snap_config,pc),a0
		bsr.w	_ArcadeGroupBytes
		cmp.w	(SnapshotBatchOffset,a4),d0
		bne.w	.groups
		lea	(SnapshotEnds,a4),a1
		tst.l	(-4,a1,d0.w)
		beq.w	.entries
		bsr.w	_CheckArcadeView
		beq.w	.view
		bsr.w	_ReserveArcadePreview
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#10,d0
		bne.b	.camera
		tst.l	(SnapshotChip,a4)
		beq.b	.memory
.camera
		move.l	(SnapshotViewMode,a0),d0
		beq.b	.load_camera
		move.l	d0,a1
		move.w	(a1),d0
		cmp.w	(SnapshotPreviousView,a4),d0
		beq.b	.load_camera
		move.w	d0,(SnapshotPreviousView,a4)
		clr.w	(SnapshotHistory,a4)
.load_camera
		move.l	(SnapshotCamera,a0),a1
		movem.l	(a1),d0-d5
		tst.l	(SnapshotCameraCall,a0)
		beq.b	.pose
		movem.l	(_drive_camera_angles,pc),d0-d2
.pose
		movem.l	d0-d5,(SnapshotCurrent,a4)
		tst.w	(SnapshotHistory,a4)
		beq.b	.first
		move.l	(SnapshotBack,a0),a0
		move.l	(a0),a0
		move.l	(_expmem,pc),a1
		adda.l	#SnapshotPolygonImage,a1
		bsr.w	_CorridorBlitter
		bsr.w	_CopyArcadeImage
		st	(SnapshotReady,a4)
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePreviewReady,a0)
		bra.b	.done
.first		movem.l	d0-d5,(SnapshotPrevious,a4)
		bsr.w	_RememberArcadeEntries
		st	(SnapshotHistory,a4)
		bra.b	.done
.groups		moveq	#1,d0
		bra.b	.reject
.entries	moveq	#2,d0
		bra.b	.reject
.view		moveq	#3,d0
		bra.b	.reject
.memory		moveq	#4,d0
.reject		lea	(_arcade_state,pc),a0
		move.l	d0,(ArcadeSnapshotReject,a0)
		bsr.w	_ClearArcadeHistory
.done		movem.l	(sp)+,d0-d7/a0-a4
		move.w	(sp)+,sr
		rts

; Flight can reserve from the unused end of its pool below DISK.INFO.
; Driving's second Chip pool also contains the fixed music driver and
; other assets. Keep both preview bitmaps below the music driver.
_ReserveArcadePreview
		move.l	(SnapshotPool,a0),d0
		beq.b	.done
		move.l	d0,a1
		tst.l	(SnapshotClear,a0)
		beq.b	.drive
		move.l	(a1),d0
		cmp.l	(SnapshotChip,a4),d0
		beq.b	.done
		clr.l	(SnapshotChip,a4)
		clr.l	(SnapshotAltChip,a4)
		cmpi.l	#RENDERER,d0
		bne.b	.done
		subi.l	#CORRIDOR_IMAGE,d0
		cmp.l	(4,a1),d0
		blo.b	.done
		move.l	(_verify_preview_control,pc),d1
		cmpi.l	#VerifyFlightDecoupled,d1
		bne.b	.reserve
		move.l	d0,d1
		subi.l	#CORRIDOR_IMAGE,d1
		cmp.l	(4,a1),d1
		blo.b	.reserve
		move.l	d0,(SnapshotAltChip,a4)
		move.l	d1,d0
.reserve
		move.l	d0,(a1)
		move.l	d0,(SnapshotChip,a4)
.done		rts
.drive		cmpi.b	#'C',($9c,a1)
		bne.b	.clear
		move.l	(a1),d0
		cmp.l	(SnapshotChip,a4),d0
		beq.b	.done
		cmpi.l	#$100000,(a1)
		bne.b	.clear
		move.l	(4,a1),d0
		cmpi.l	#$80000,d0
		blo.b	.clear
		cmpi.l	#DriveMusicCode-CORRIDOR_IMAGE,d0
		bhi.b	.clear
		move.l	#DriveMusicCode-CORRIDOR_IMAGE,d0
		move.l	(_verify_preview_control,pc),d1
		cmpi.l	#VerifyDriveDecoupled,d1
		bne.w	.reserve
		move.l	d0,d1
		subi.l	#CORRIDOR_IMAGE,d1
		cmp.l	(4,a1),d1
		blo.w	.reserve
		move.l	d0,(SnapshotAltChip,a4)
		move.l	d1,d0
		bra.w	.reserve
.clear		clr.l	(SnapshotChip,a4)
		clr.l	(SnapshotAltChip,a4)
		rts

; At the wait before the next world update, use the time left in this
; interval for one intermediate camera view, or more with a pair of
; display-only buffers. Reuse the HUD mask over the whole interval.
_PresentArcadeSnapshot
		movem.l	d0-d7/a0-a6,-(sp)
		lea	(_arcade_preview,pc),a4
		tst.w	(SnapshotReady,a4)
		beq.w	.done
		clr.w	(SnapshotReady,a4)
		clr.w	(SnapshotOverlayReady,a4)
.choose_chip	move.l	(SnapshotChip,a4),d0
		beq.b	.draw_chip
		tst.l	(SnapshotAltChip,a4)
		beq.b	.draw_chip
		cmp.l	(SnapshotDisplayedChip,a4),d0
		bne.b	.draw_chip
		move.l	(SnapshotAltChip,a4),d0
.draw_chip	move.l	d0,(SnapshotDrawChip,a4)
		clr.w	(SnapshotCancelled,a4)
		move.l	(ArcadeField,a0),d0
		move.l	d0,(SnapshotDrawStart,a4)
		move.l	d0,d2
		sub.l	(ArcadeLast,a0),d2
		move.l	(ArcadeNext,a0),d1
		subq.l	#2,d1
		tst.l	(SnapshotDrawChip,a4)
		beq.b	.cost
		tst.l	d2
		beq.w	.deferred		; the preceding preview can still be on screen
		tst.w	(SnapshotHealthy,a4)
		bne.b	.separate_canvas
		lea	(_verify_preview_control,pc),a1
		cmpi.l	#VerifyDriveDecoupled,(a1)
		bne.b	.separate_canvas
		lea	(_arcade_fast_enabled,pc),a1
		tst.w	(a1)
		bne.b	.separate_canvas
		lea	(_monitor,pc),a1
		cmpi.l	#PAL_MONITOR_ID,(a1)
		beq.b	.use_budget
.separate_canvas
		moveq	#0,d2
.use_budget
; Until a PAL driving preview has landed, use the time spent in the
; current native pass as a conservative estimate for drawing its scene.
		addq.l	#1,d1
.cost
		moveq	#0,d3
		move.w	(SnapshotBudget,a4),d3
		cmp.l	d3,d2
		bhs.b	.budget
		move.l	d3,d2
.budget		add.l	d2,d0
		cmp.l	d1,d0
		bhi.w	.deferred
		move.l	d0,(SnapshotTarget,a4)
		sub.l	(ArcadeLast,a0),d0
		swap	d0
		lsr.l	#1,d0
		divu.w	(ArcadePeriod+2,a0),d0
		move.w	d0,d6
		neg.w	d0
		addi.w	#$8000,d0
		move.w	d0,(SnapshotBlendBack,a4)
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyExactPreview,d0
		bne.b	.mix
		movem.l	(SnapshotCurrent,a4),d0-d5
		movem.l	d0-d5,(SnapshotMixed,a4)
		clr.w	(SnapshotBlendBack,a4)
		bra.b	.save_hud
.mix
		bsr.w	_MixArcadeCamera
		beq.w	.blocked
.save_hud
		tst.w	(SnapshotOverlayReady,a4)
		bne.b	.set_draw
		tst.l	(SnapshotDrawChip,a4)
		bne.b	.set_draw
		bsr.w	_SaveArcadeHud
.set_draw
		move.l	(SnapshotDrawChip,a4),d0
		beq.b	.save_lists
		lea	(_arcade_fast_canvas,pc),a0
		tst.w	(_arcade_fast_enabled-_arcade_fast_canvas,a0)
		beq.b	.chip
		move.l	(_expmem,pc),d0
		addi.l	#SnapshotFastImage,d0
		move.l	d0,(a0)
.chip
		move.l	d0,($c0).w
.save_lists
		movem.l	(CORRIDOR_LISTS).l,d0-d1
		movem.l	d0-d1,-(sp)
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotCamera,a0),a1
		movem.l	(a1),d0-d5
		movem.l	d0-d5,-(sp)
		movem.l	(SnapshotMixed,a4),d0-d5
		movem.l	d0-d5,(a1)
		lea	(SnapshotMixed,a4),a0
		bsr.w	_SetArcadeCamera
		bsr.w	_DrawArcadeBackdrop
		move.l	(_arcade_snap_config,pc),a0
		bsr.w	_ArcadeViewportShift
		add.l	d0,($c0).w
		bsr.w	_ArcadeGroupBytes
		move.w	d0,d7
		lsr.w	#2,d7
		subq.w	#1,d7
		move.l	(_arcade_preview+SnapshotCurrentEntries,pc),a3
		lea	(_arcade_preview+SnapshotEnds,pc),a5
		move.l	(DuelAimShape).l,-(sp)
		cmpi.l	#DuelAimCallback,(sp)
		bne.b	.groups
		move.l	(RENDERER+$50).l,(DuelAimShape).l
.groups		move.l	(a5)+,a4
		movem.l	d7/a3-a5,-(sp)
		bsr.w	_DrawArcadeBatch
		movem.l	(sp)+,d7/a3-a5
		move.l	a4,a3
		tst.w	d7
		beq.b	.next_group
		lea	(_arcade_preview,pc),a4
		tst.l	(SnapshotDrawChip,a4)
		beq.b	.next_group
		lea	(_arcade_state,pc),a0
		move.l	(ArcadeNext,a0),d1
		move.l	(_verify_cursor_tape,pc),d0
		cmpi.l	#VerifyLatePreview,d0
		bne.b	.check_world
		tst.l	(ArcadePreviewCancelled,a0)
		bne.b	.check_world
; The fixture consumes the remaining render budget once. Keep the same
; draw pointer and renderer state that an abandoned preview must restore.
		subq.l	#1,d1
.force_late	cmp.l	(ArcadeField,a0),d1
		bhi.b	.force_late
		bra.b	.cancel
.check_world	cmp.l	(ArcadeField,a0),d1
		bls.b	.cancel
.next_group	dbf	d7,.groups
		bra.b	.restore_scene
.cancel		st	(SnapshotCancelled,a4)
.restore_scene
		move.l	(sp)+,(DuelAimShape).l
		move.l	(_arcade_snap_config,pc),a0
		bsr.w	_ArcadeViewportShift
		sub.l	d0,($c0).w
		move.l	(SnapshotCamera,a0),a1
		lea	(_arcade_preview,pc),a4
		movem.l	(sp)+,d0-d5
		movem.l	d0-d5,(a1)
		lea	(SnapshotCurrent,a4),a0
		bsr.w	_SetArcadeCamera
		movem.l	(sp)+,d0-d1
		movem.l	d0-d1,(CORRIDOR_LISTS).l
		bsr.w	_CorridorBlitter
		lea	(_arcade_preview,pc),a4	; the camera matrix builder uses A4
		tst.w	(SnapshotCancelled,a4)
		bne.w	.cancelled
		tst.l	(SnapshotDrawChip,a4)
		beq.b	.apply_hud
		tst.w	(SnapshotOverlayReady,a4)
		bne.b	.apply_hud
		bsr.w	_ComposeArcadeHud
		bra.b	.hud_done
.apply_hud
		move.l	(_expmem,pc),a0
		adda.l	#SnapshotPolygonImage,a0
		lea	(CORRIDOR_IMAGE,a0),a1
		move.l	($c0).w,a2
		move.w	(_arcade_viewport_longs,pc),d7
		subq.w	#1,d7
		bsr.w	_ApplyViewportOverlayRows
.hud_done
		lea	(_arcade_fast_canvas,pc),a0
		tst.l	(a0)
		beq.b	.estimate_clock
		move.l	(a0),a1
		clr.l	(a0)
		move.l	a1,a0
		move.l	(SnapshotDrawChip,a4),a1
		bsr.w	_CopyArcadeImage
		trap	#6			; make the CPU's final writes visible to DMA
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeFastPreviews,a0)
.estimate_clock
		lea	(_arcade_state,pc),a0
		lea	(_arcade_preview,pc),a4
		tst.l	(SnapshotDrawChip,a4)
		beq.b	.estimate
		move.l	(_arcade_snap_config,pc),a1
		move.l	(SnapshotBack,a1),a1
		move.l	(a1),($c0).w
.estimate
		move.l	(ArcadeField,a0),d0
		sub.l	(SnapshotDrawStart,a4),d0
		addq.l	#1,d0
		tst.l	(SnapshotAltChip,a4)
		bne.b	.measured
		cmpi.l	#2,d0
		bhs.b	.measured
		moveq	#2,d0
.measured	move.w	d0,(SnapshotBudget,a4)
		move.l	(SnapshotTarget,a4),d1
		cmp.l	(ArcadeField,a0),d1
		bhi.b	.wait_picture
		bne.w	.missed
		tst.l	(SnapshotAltChip,a4)
		beq.w	.missed
		move.l	(_verify_pacing,pc),d2
		cmpi.l	#8,d2
		bne.b	.missed
; The flight Copper list waits until line $13 before reading BPLxPT.
; Leave a scanline for the four pointer moves.
		move.l	(_custom+vposr).l,d2
		andi.l	#$1ff00,d2
		cmpi.l	#(FlightViewportLine-1)*256,d2
		bhs.b	.missed
		bra.b	.at_field
.wait_picture	cmp.l	(ArcadeField,a0),d1
		bhi.b	.wait_picture
.at_field
		tst.l	(SnapshotDrawChip,a4)
		bne.b	.publish_chip
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotSwap,a0),a0
		jsr	(a0)
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePreviews,a0)
		move.l	(ArcadeField,a0),d0
.wait_retire	cmp.l	(ArcadeField,a0),d0
		beq.b	.wait_retire
		bra.b	.restore
.publish_chip	bsr.w	_PublishArcadePreview
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePreviews,a0)
		st	(SnapshotHealthy,a4)
		tst.w	(SnapshotLogicalOnly,a4)
		beq.w	.remember
		move.l	(ArcadeField,a0),d0
		moveq	#0,d1
		move.w	(SnapshotBudget,a4),d1
		add.l	d0,d1
		addq.l	#1,d1
		cmp.l	(ArcadeNext,a0),d1
		bhs.b	.remember
; Wait for the Copper to retire the old preview before drawing into it.
.wait_next	cmp.l	(ArcadeField,a0),d0
		beq.b	.wait_next
		st	(SnapshotOverlayReady,a4)
		bra.w	.choose_chip
.missed		addq.l	#1,(ArcadePreviewLate,a0)
		tst.l	(SnapshotDrawChip,a4)
		beq.b	.restore
		move.l	(ArcadeField,a0),d0
		cmp.l	(ArcadeNext,a0),d0
		bhs.b	.blocked
		tst.w	(SnapshotLogicalOnly,a4)
		bne.b	.publish_chip
; A dedicated picture can still be used on the next field if it
; finishes before the update. Keep the already displayed native image
; if there is no spare field.
		move.l	d0,d1
		addq.l	#1,d1
		cmp.l	(ArcadeNext,a0),d1
		blo.w	.wait_picture
		bra.b	.blocked
.restore	move.l	(_expmem,pc),a0
		adda.l	#SnapshotExactImage,a0
		move.l	($c0).w,a1
		bsr.w	_CopyCorridorImage
		bra.b	.remember
.cancelled
		lea	(_arcade_fast_canvas,pc),a0
		clr.l	(a0)
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBack,a0),a1
		move.l	(a1),($c0).w
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePreviewLate,a0)
		addq.l	#1,(ArcadePreviewCancelled,a0)
		bra.b	.blocked
.deferred	tst.w	(SnapshotOverlayReady,a4)
		bne.b	.remember
		addq.l	#1,(ArcadePreviewDeferred,a0)
.blocked	clr.w	(SnapshotHealthy,a4)
.remember	lea	(_arcade_preview,pc),a4
		clr.w	(SnapshotBlendBack,a4)
		movem.l	(SnapshotCurrent,a4),d0-d5
		movem.l	d0-d5,(SnapshotPrevious,a4)
		bsr.w	_RememberArcadeEntries
.done		movem.l	(sp)+,d0-d7/a0-a6
		rts

_PublishArcadePreview
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBack,a0),a1
		subq.l	#4,a1
		move.w	sr,-(sp)
		ori.w	#$0700,sr
		move.l	a1,-(sp)
		move.l	(a1),-(sp)
		move.l	(SnapshotDrawChip,a4),(a1)
		move.l	(SnapshotDrawChip,a4),(SnapshotDisplayedChip,a4)
		move.l	(SnapshotPublish,a0),a0
		jsr	(a0)
		move.l	(4,sp),a1
		move.l	(sp)+,(a1)
		addq.l	#4,sp
		move.w	(sp)+,sr
		rts

_ArcadeViewportShift
		move.w	(SnapshotShift,a0),d0
		ext.l	d0
		bne.b	.done
		cmpi.w	#4,(SnapshotGroupBytes,a0)
		bne.b	.done
		tst.b	(DuelFullViewport).l
		bne.b	.done
		move.l	#1000,d0
.done		rts

_ArcadeGroupBytes
		cmpi.w	#4,(SnapshotGroupBytes,a0)
		bne.b	.default
		bsr.b	_ArcadeViewportShift
		cmpi.l	#1000,d0
		bne.b	.default
		moveq	#8,d0
		rts
.default	move.w	(SnapshotGroupBytes,a0),d0
		rts

_RememberArcadeEntries
		move.l	(SnapshotCurrentEntries,a4),(SnapshotPreviousEntries,a4)
		move.l	(_arcade_snap_tail,pc),(SnapshotPreviousEnd,a4)
		rts

; Match a source record and model in the same batch order. A changed
; model or a relocated/reused record uses its current discrete pose.
_MixArcadeObject
		move.l	a1,d3
		sub.l	(SnapshotCurrentEntries,a0),d3
		add.l	(SnapshotPreviousEntries,a0),d3
		cmp.l	(SnapshotPreviousEnd,a0),d3
		bhs.w	.done
		move.l	d3,a2
		move.l	(SnapshotEntrySource,a1),d3
		cmp.l	(SnapshotEntrySource,a2),d3
		bne.b	.done
		move.l	(SnapshotEntryInsert,a1),d3
		cmp.l	(SnapshotEntryInsert,a2),d3
		bne.b	.done
		move.l	(22,a1),d3
		cmp.l	(22,a2),d3
		bne.b	.done
		move.w	(26,a1),d3
		cmp.w	(26,a2),d3
		bne.b	.done
		movem.l	(SnapshotEntryXYZ,a2),d3-d5
		sub.l	d0,d3
		sub.l	d1,d4
		sub.l	d2,d5
		cmpi.l	#-2048,d3
		blt.b	.done
		cmpi.l	#2048,d3
		bgt.b	.done
		cmpi.l	#-2048,d4
		blt.b	.done
		cmpi.l	#2048,d4
		bgt.b	.done
		cmpi.l	#-2048,d5
		blt.b	.done
		cmpi.l	#2048,d5
		bgt.b	.done
		move.w	(SnapshotBlendBack,a0),d6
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

_SaveArcadeHud
		bsr.w	_CorridorBlitter
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBack,a0),a0
		move.l	(a0),a0
		move.l	a0,($c0).w
		move.l	(_expmem,pc),a1
		adda.l	#SnapshotExactImage,a1
		bsr.w	_CopyCorridorImage
		move.l	(_expmem,pc),a0
		adda.l	#SnapshotPolygonImage,a0
		lea	(CORRIDOR_IMAGE,a0),a1
		bra.w	_BuildViewportOverlay

; The native viewport stays intact while a dedicated preview is drawn.
; Compare and apply its HUD in one pass. Keep the mask and pens for any
; subsequent preview during this interval.
_ComposeArcadeHud
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotBack,a0),a0
		move.l	(a0),a1
		move.l	($c0).w,a2
		move.l	(_expmem,pc),a0
		adda.l	#SnapshotPolygonImage,a0
		lea	(CORRIDOR_IMAGE,a0),a3
		move.w	(_arcade_viewport_longs,pc),d7
		subq.w	#1,d7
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
		beq.b	.next
		move.l	d1,(a3)
		move.l	d3,(8000,a3)
		move.l	d4,(16000,a3)
		move.l	d5,(24000,a3)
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
.next		move.l	d0,(a0)+
		addq.l	#4,a1
		addq.l	#4,a2
		addq.l	#4,a3
		dbf	d7,.pixels
		rts

_SetArcadeCamera
		movem.l	(a0)+,d0-d2
		jsr	(RENDERER+$c).l
; The renderer flushes the matrix before it writes the camera origin
; into instruction operands. Publish the origin without changing CACR.
		trap	#6
		rts

_DrawArcadeBackdrop
		move.l	(_arcade_snap_config,pc),a0
		move.l	(SnapshotClear,a0),d0
		beq.b	.copy
		move.l	d0,a0
		jmp	(a0)
.copy		move.l	(_expmem,pc),a0
		adda.l	#SnapshotBackdropImage,a0
		move.l	($c0).w,a1

_CopyArcadeImage
		move.w	(_arcade_viewport_longs,pc),d7
		cmpi.w	#DriveViewportBytes/4,d7
		bne.w	_CopyCorridorImage
		move.w	#3,-(sp)
.plane		move.w	#DriveViewportBytes/32-1,d7
.block		movem.l	(a0)+,d0-d6/a2
		movem.l	d0-d6/a2,(a1)
		lea	(32,a1),a1
		dbf	d7,.block
		movem.l	(a0)+,d0-d3
		movem.l	d0-d3,(a1)
		lea	(8000-DriveViewportBytes,a0),a0
		lea	(8000-DriveViewportBytes+16,a1),a1
		subq.w	#1,(sp)
		bpl.b	.plane
		addq.l	#2,sp
		rts

_MixArcadeCamera
		lea	(SnapshotCurrent,a4),a0
		lea	(SnapshotPrevious,a4),a1
		lea	(SnapshotMixed,a4),a2
		moveq	#2,d7
.angles		move.l	(a0)+,d0
		sub.w	(2,a1),d0
		cmpi.w	#-$2000,d0
		blt.b	.cut
		cmpi.w	#$2000,d0
		bgt.b	.cut
		bsr.b	.scale
		add.w	(2,a1),d0
		ext.l	d0
		move.l	d0,(a2)+
		addq.l	#4,a1
		dbf	d7,.angles
		moveq	#2,d7
.coords		move.l	(a0)+,d0
		sub.l	(a1),d0
		cmpi.l	#-4096,d0
		blt.b	.cut
		cmpi.l	#4096,d0
		bgt.b	.cut
		bsr.b	.scale
		add.l	(a1)+,d0
		move.l	d0,(a2)+
		dbf	d7,.coords
		moveq	#1,d0
		rts
.cut		moveq	#0,d0
		rts
.scale		muls.w	d6,d0
		add.l	d0,d0
		swap	d0
		ext.l	d0
		rts
