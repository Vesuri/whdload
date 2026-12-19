; Pace the native driving, flight and duel foreground loops from their
; field handlers. The render probes share these update boundaries.
ScenePeriod	= 0
SceneGate	= 4
SceneStep	= 8
SceneOriginal	= 12
SceneClock	= 16
SceneElapsed	= 20
SceneSpeed	= 24
SceneScale	= 28
SceneDrive	= 32
SceneRaster	= 36
VerifyDuelScanline = 12
VerifyDuelQuery	= 13
VerifyFlightTarget = 3
VerifyDriveCollision = 4
VerifyFlightFinish = 5
VerifyLatePreview = 6
VerifyFlightFormation = 7
VerifyArcadeLateSteps = 8
VerifyArcadeInputOverrun = 9
FlightPositionFromSpeed = $5fec-$5e8a
FlightTargetGroup1 = $a15c-$5e8a
FlightTargetGroup2 = $a476-$5e8a
FlightTargetGroup3 = $a9a4-$5e8a
FlightSecondAerial = GAME_OVERLAY+$33cce+46+34
FlightSpinPAL	= GAME_OVERLAY+$7972
FlightSpinNTSC	= GAME_OVERLAY+$7966
FlightSpinCameraPAL = GAME_OVERLAY+$52ee
FlightSpinCameraNTSC = GAME_OVERLAY+$52e2
FlightImpactSoundPAL = GAME_OVERLAY+$a98c
FlightImpactSoundNTSC = GAME_OVERLAY+$a980
FlightMessage	= GAME_OVERLAY+$6aa
FlightMessageReadPAL = GAME_OVERLAY+$1a534
FlightMessageReadNTSC = GAME_OVERLAY+$1a528
FlightMessageCountPAL = GAME_OVERLAY+$1aa7c
FlightMessageCountNTSC = GAME_OVERLAY+$1aa70
FlightMessageBlinkFirst = $30
FlightMessageBlinkSecond = $c0
FlightMessageBlinkFlag = 6
DuelSwap	= GAME_OVERLAY+$162e
DuelSwapAim	= GAME_OVERLAY+$164c
DuelAimX	= GAME_OVERLAY+$a1a0
DuelAimY	= DuelAimX+2

DriveSwapCall	= GAME_OVERLAY+$224
DriveBatchCall	= GAME_OVERLAY+$268
DriveSwap	= 0
DriveBack	= 4
DriveRead	= 8
DriveReadCall	= 12
DrivePause	= 16
DrivePauseFlag	= 20
DriveBatch	= 24
DrivePositionFromSpeed = $9c9c-$9c92

ArcadeField	= 0
ArcadeNext	= 4
ArcadeSteps	= 8
ArcadeLate	= 12
ArcadeDrawn	= 16
ArcadeSkipped	= 20
ArcadePeriod	= 24
ArcadeSuppress	= 28
ArcadeLast	= 32
ArcadeElapsed	= 36
ArcadeSpeed	= 40
ArcadeRoadColor	= 44
ArcadeHeld	= 48
ArcadeReplayed	= 52
ArcadeFallback	= 56
ArcadePreviews	= 60
ArcadePreviewLate = 64
ArcadeReducedSpans = 68
ArcadeCulledSpans = 72
ArcadePreviewReady = 76
ArcadePreviewDeferred = 80
ArcadeSnapshotReject = 84
ArcadePenQueries = 88
ArcadePenFallback = 92
ArcadeArenaReuses = 96
ArcadePreviewCancelled = 100
ArcadeImpactStarts = 104
ArcadeImpactEnds = 108
ArcadeImpactLate = 112
ArcadeFormationMoved = 116
ArcadeActualStart = 120
ArcadeHistorical = 124
ArcadeInputOverrun = 128
ArcadeAim = 132
ArcadeFastPreviews = 136
ArcadeSize	= 140

ArcadeInputSlots = 32
ArcadeInputSpeed = 0
ArcadeInputAim = 4
ArcadeInputMessage = 8
ArcadeInputText = 12
ArcadeInputFire = 16
ArcadeInputKeys = 20
ArcadeKeyBytes = 100
ArcadeInputBytes = 128

_InstallArcadePacing
		move.l	(_verify_pacing,pc),d0
		beq.w	.done
		cmpi.l	#2,d0
		bls.b	.enabled
		cmpi.l	#5,d0
		blo.w	.done
		cmpi.l	#VerifyDuelQuery,d0
		bhi.w	.done
.enabled
		lea	(.pal_drive,pc),a3
		lea	(.pal_flight,pc),a4
		lea	(.pal_duel,pc),a5
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.try
		lea	(.ntsc_drive,pc),a3
		lea	(.ntsc_flight,pc),a4
		lea	(.ntsc_duel,pc),a5
.try		move.l	(_verify_pacing,pc),d0
		cmpi.l	#VerifyDuelScanline,d0
		bhs.b	.duel
		cmpi.l	#11,d0
		beq.b	.duel
		bsr.w	.check
		bne.b	.install
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#9,d0
		bhs.w	.done
		cmpi.l	#7,d0
		bhs.b	.flight
		cmpi.l	#2,d0
		bhi.w	.done
.flight	move.l	a4,a3
		bsr.w	.check
		bne.b	.install
		; The snapshot option applies to flight only.
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#7,d0
		bhs.w	.done
.duel		move.l	a5,a3
		bsr.w	.check
		beq.w	.done
.install	lea	(_arcade_config,pc),a0
		move.l	a3,(a0)
		lea	(_arcade_state,pc),a0
		moveq	#ArcadeSize/4-1,d0
.clear		clr.l	(a0)+
		dbf	d0,.clear
		move.l	(ScenePeriod,a3),(-ArcadeSize+ArcadePeriod,a0)
		move.l	#-1,(-ArcadeSize+ArcadeElapsed,a0)
		move.l	(SceneStep,a3),a2
		lea	(_ArcadeStep,pc),a0
		move.l	a0,(2,a2)
		move.l	(SceneClock,a3),a2
		lea	(_ArcadeClock,pc),a0
		move.w	#$4eb9,(a2)
		move.l	a0,(2,a2)
		lea	(SceneRaster,a3),a1
		lea	(_ArcadeRaster,pc),a0
.patch		move.l	(a1)+,d0
		beq.b	.reads
		move.l	d0,a2
		move.l	a0,(2,a2)
		bra.b	.patch
.reads		lea	(_ArcadeReadElapsed,pc),a0
.patch_read	move.l	(a1)+,d0
		beq.b	.scale
		move.l	d0,a2
		move.w	#$4eb9,(a2)
		move.l	a0,(2,a2)
		bra.b	.patch_read
.scale		move.l	(SceneScale,a3),d0
		beq.b	.publish
		move.l	d0,a2
		lea	(_ArcadeScaleUnsigned,pc),a0
		cmpi.w	#$c0f9,(a2)
		beq.b	.patch_scale
		lea	(_ArcadeScaleSigned,pc),a0
.patch_scale	move.w	#$4eb9,(a2)
		move.l	a0,(2,a2)
.publish	move.l	(_verify_pacing,pc),d0
		cmpi.l	#VerifyDuelScanline,d0
		bhs.b	.duel_scan
		cmpi.l	#2,d0
		bls.w	.flush
		cmpi.l	#10,d0
		beq.b	.drive_snapshot
		cmpi.l	#9,d0
		beq.b	.drive
		cmpi.l	#7,d0
		blo.b	.drive
		bsr.w	_PatchArcadeSnapshots
		bra.w	.flush
.duel_scan
		lea	(_duel_held,pc),a0
		clr.w	(a0)
		bsr.w	_PatchDriveSpans
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#VerifyDuelQuery,d0
		bne.b	.flush
		bsr.w	_PatchDuelQuery
		bra.w	.flush
.drive_snapshot	bsr.w	_PatchArcadeSnapshots
.drive
		lea	(_InstallArcadePacing,pc),a1
		adda.l	(SceneDrive,a3),a1
		pea	(_DrivePublish,pc)
		move.l	(sp)+,(DriveSwapCall+2).l
		move.l	(DriveReadCall,a1),a2
		pea	(_DriveRoadColor,pc)
		move.l	(sp)+,(2,a2)
		move.l	(DrivePause,a1),a2
		move.w	#$4eb9,(a2)
		pea	(_DriveTogglePause,pc)
		move.l	(sp)+,(2,a2)
		move.w	#$4e71,(6,a2)
		pea	(_DriveWorldBatch,pc)
		move.l	(sp)+,(DriveBatchCall+2).l
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#9,d0
		beq.b	.spans
		cmpi.l	#10,d0
		bne.b	.flush
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyDriveDecoupled,d0
		bne.b	.flush
.spans
		bsr.w	_PatchDriveSpans
.flush		bsr.w	_PatchDuelAim
		bsr.w	_PatchArcadeControls
		bsr.w	_PatchFlightMessage
		bsr.w	_PatchFlightSpin
		bsr.w	_PatchFlightImpact
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

.check		move.l	(SceneStep,a3),a2
		cmpi.w	#$4eb9,(a2)
		bne.b	.unknown
		move.l	(SceneOriginal,a3),d0
		cmp.l	(2,a2),d0
		bne.b	.unknown
		move.l	(SceneClock,a3),a2
		cmpi.w	#$5239,(a2)
		bne.b	.unknown
		move.l	(SceneElapsed,a3),d0
		cmp.l	(2,a2),d0
		bne.b	.unknown
		lea	(SceneRaster,a3),a1
.check_call	move.l	(a1)+,d0
		beq.b	.check_read
		move.l	d0,a2
		cmpi.w	#$4eb9,(a2)
		bne.b	.unknown
		move.l	(2,a2),d0
		cmpi.l	#RENDERER+$2c,d0
		beq.b	.check_call
		cmpi.l	#CORRIDOR_RASTER,d0
		beq.b	.check_call
		bra.b	.unknown
.check_read	move.l	(a1)+,d0
		beq.b	.check_scale
		move.l	d0,a2
		cmpi.w	#$1039,(a2)
		bne.b	.unknown
		move.l	(SceneElapsed,a3),d0
		cmp.l	(2,a2),d0
		beq.b	.check_read
		bra.b	.unknown
.check_scale	move.l	(SceneScale,a3),d0
		beq.b	.known
		move.l	d0,a2
		cmpi.w	#$c0f9,(a2)
		beq.b	.scale_operand
		cmpi.w	#$c1f9,(a2)
		bne.b	.unknown
.scale_operand	move.l	(SceneSpeed,a3),d0
		cmp.l	(2,a2),d0
		beq.b	.known
.unknown	moveq	#0,d0
		rts
.known		move.l	(_verify_pacing,pc),d0
		cmpi.l	#2,d0
		bls.w	.valid
		cmpi.l	#VerifyDuelScanline,d0
		bhs.b	.check_duel_scan
		cmpi.l	#10,d0
		beq.b	.snapshot_drive
		cmpi.l	#11,d0
		beq.w	_CheckArcadeSnapshots
		cmpi.l	#9,d0
		beq.b	.check_drive
		cmpi.l	#7,d0
		blo.b	.check_drive
		tst.l	(SceneGate,a3)
		beq.b	.unknown
		bra.w	_CheckArcadeSnapshots
.check_duel_scan
		cmpi.l	#DuelSwap,(SceneOriginal,a3)
		bne.w	.unknown
		cmpi.l	#$13f90001,(DuelSwapAim).l
		bne.w	.unknown
		bsr.w	_CheckDriveSpans
		beq.w	.unknown
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#VerifyDuelQuery,d0
		bne.w	.valid
		bra.w	_CheckDuelQuery
.snapshot_drive
		bsr.w	_CheckArcadeSnapshots
		beq.w	.unknown
.check_drive
		move.l	(SceneDrive,a3),d0
		beq.w	.unknown
		lea	(_InstallArcadePacing,pc),a1
		adda.l	d0,a1
		cmpi.w	#$4eb9,(DriveSwapCall).l
		bne.w	.unknown
		move.l	(DriveSwap,a1),d0
		cmp.l	(DriveSwapCall+2).l,d0
		bne.w	.unknown
		move.l	(DriveReadCall,a1),a2
		cmpi.w	#$4eb9,(a2)
		bne.w	.unknown
		move.l	(DriveRead,a1),a2
		cmpi.w	#$2079,(a2)
		bne.w	.unknown
		move.l	(DriveBack,a1),d0
		subq.l	#4,d0
		cmp.l	(2,a2),d0
		bne.w	.unknown
		move.l	(DriveReadCall,a1),a2
		move.l	(DriveRead,a1),d0
		cmp.l	(2,a2),d0
		bne.w	.unknown
		move.l	(DrivePause,a1),a2
		cmpi.l	#$0a390001,(a2)
		bne.w	.unknown
		move.l	(4,a2),d0
		cmp.l	(DrivePauseFlag,a1),d0
		bne.w	.unknown
		cmpi.w	#$4eb9,(DriveBatchCall).l
		bne.w	.unknown
		move.l	(DriveBatch,a1),d0
		cmp.l	(DriveBatchCall+2).l,d0
		bne.w	.unknown
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#9,d0
		beq.w	_CheckDriveSpans
		cmpi.l	#10,d0
		bne.b	.valid
		move.l	(_verify_preview_control,pc),d0
		cmpi.l	#VerifyDriveDecoupled,d0
		beq.w	_CheckDriveSpans
.valid		moveq	#1,d0
		rts

.pal_drive	dc.l	10,0
		dc.l	GAME_OVERLAY+$218,GAME_OVERLAY+$aa4e
		dc.l	GAME_OVERLAY+$12464,GAME_OVERLAY+$124d2
		dc.l	GAME_OVERLAY+$9c92,GAME_OVERLAY+$432
		dc.l	.pal_drive_picture-_InstallArcadePacing
		dc.l	GAME_OVERLAY+$8cf6,GAME_OVERLAY+$8d30,GAME_OVERLAY+$8e9e,0
		dc.l	GAME_OVERLAY+$422,GAME_OVERLAY+$452,0
.ntsc_drive	dc.l	12,0
		dc.l	GAME_OVERLAY+$218,GAME_OVERLAY+$a9f0
		dc.l	GAME_OVERLAY+$12408,GAME_OVERLAY+$12476
		dc.l	GAME_OVERLAY+$9c34,GAME_OVERLAY+$432
		dc.l	.ntsc_drive_picture-_InstallArcadePacing
		dc.l	GAME_OVERLAY+$8cf8,GAME_OVERLAY+$8d32,GAME_OVERLAY+$8ea0,0
		dc.l	GAME_OVERLAY+$422,GAME_OVERLAY+$452,0
.pal_flight	dc.l	7,GAME_OVERLAY+$6a4
		dc.l	GAME_OVERLAY+$1cc,GAME_OVERLAY+$1a62
		dc.l	GAME_OVERLAY+$da1c,GAME_OVERLAY+$dae3
		dc.l	GAME_OVERLAY+$5e96,GAME_OVERLAY+$430
		dc.l	0
		dc.l	GAME_OVERLAY+$4db8,GAME_OVERLAY+$4dd6,GAME_OVERLAY+$4e9e,0
		dc.l	GAME_OVERLAY+$408,GAME_OVERLAY+$426,GAME_OVERLAY+$43c,0
.ntsc_flight	dc.l	8,GAME_OVERLAY+$6a4
		dc.l	GAME_OVERLAY+$1cc,GAME_OVERLAY+$1a56
		dc.l	GAME_OVERLAY+$da10,GAME_OVERLAY+$dad7
		dc.l	GAME_OVERLAY+$5e8a,GAME_OVERLAY+$430
		dc.l	0
		dc.l	GAME_OVERLAY+$4dac,GAME_OVERLAY+$4dca,GAME_OVERLAY+$4e92,0
		dc.l	GAME_OVERLAY+$408,GAME_OVERLAY+$426,GAME_OVERLAY+$43c,0
.pal_duel	dc.l	11,0
		dc.l	GAME_OVERLAY+$2f8,GAME_OVERLAY+$162e
		dc.l	GAME_OVERLAY+$380b2,GAME_OVERLAY+$381f5
		dc.l	0,0
		dc.l	0
		dc.l	GAME_OVERLAY+$645e,GAME_OVERLAY+$64de,0
		dc.l	GAME_OVERLAY+$672,0
.ntsc_duel	dc.l	13,0
		dc.l	GAME_OVERLAY+$2f8,GAME_OVERLAY+$162e
		dc.l	GAME_OVERLAY+$380b2,GAME_OVERLAY+$381f5
		dc.l	0,0
		dc.l	0
		dc.l	GAME_OVERLAY+$645e,GAME_OVERLAY+$64de,0
		dc.l	GAME_OVERLAY+$672,0

.pal_drive_picture
		dc.l	GAME_OVERLAY+$1f14,GAME_OVERLAY+$4f40
		dc.l	GAME_OVERLAY+$2f90,GAME_OVERLAY+$d50a
		dc.l	GAME_OVERLAY+$12a66,GAME_OVERLAY+$12c74
		dc.l	GAME_OVERLAY+$8cc2
.ntsc_drive_picture
		dc.l	GAME_OVERLAY+$1f14,GAME_OVERLAY+$4f42
		dc.l	GAME_OVERLAY+$2f92,GAME_OVERLAY+$d4ac
		dc.l	GAME_OVERLAY+$129fa,GAME_OVERLAY+$12c08
		dc.l	GAME_OVERLAY+$8cc4

_arcade_inputs	dcb.b	ArcadeInputSlots*ArcadeInputBytes,0
_arcade_control_keys dc.l 0
_arcade_control_fire dc.l 0
_arcade_step_fire dc.w 0
_arcade_step_keys dcb.b ArcadeKeyBytes,0
_arcade_config	dc.l	0
		dc.b	"RAP1"
_arcade_state	dcb.b	ArcadeSize,0

_ArcadeStep
		clr.l	-(sp)
		movem.l	d0-d2/a0-a2,-(sp)
		lea	(_arcade_state,pc),a0
		move.l	(_arcade_config,pc),a1
		clr.l	(ArcadeSuppress,a0)
		move.l	(SceneGate,a1),d0
		beq.b	.playing
		move.l	d0,a1
		tst.b	(a1)
		beq.b	.playing
		clr.l	(ArcadeNext,a0)
		move.l	#-1,(ArcadeElapsed,a0)
		bsr.w	_ClearArcadeHistory
		bra.w	.native
.playing	move.l	(ArcadeNext,a0),d0
		beq.b	.deadline
		sub.l	(ArcadeField,a0),d0
		ble.b	.deadline		; due work takes precedence over presentation
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#8,d0
		beq.b	.present
		cmpi.l	#10,d0
		blo.b	.deadline
.present	bsr.w	_PresentArcadeSnapshot
.deadline	move.l	(ArcadeNext,a0),d1
		beq.w	.first
.wait		move.l	(ArcadeField,a0),d0
		sub.l	d1,d0
		bmi.b	.wait
		cmpi.l	#4,(ArcadeSteps,a0)
		bne.b	.sample
		move.l	(_verify_cursor_tape,pc),d2
		cmpi.l	#VerifyArcadeLateSteps,d2
		bne.b	.check_overrun
		move.l	(ArcadePeriod,a0),d2
		addq.l	#3,d2
		bra.b	.delay
.check_overrun	cmpi.l	#VerifyArcadeInputOverrun,d2
		bne.b	.sample
		moveq	#ArcadeInputSlots+3,d2
.delay		cmp.l	d2,d0
		blo.b	.wait
.sample		move.w	sr,-(sp)
		ori.w	#$0700,sr
		move.l	(ArcadeField,a0),d2
		move.l	d2,(ArcadeActualStart,a0)
		sub.l	d1,d2
		beq.b	.live
		addq.l	#1,(ArcadeLate,a0)
		bsr.w	_ClearArcadeHistory
		cmpi.l	#ArcadeInputSlots,d2
		bhi.b	.overrun
		addq.l	#1,(ArcadeHistorical,a0)
		move.l	d1,d0
		bsr.w	_ArcadeInputSlot
		bra.b	.latch
.overrun	addq.l	#1,(ArcadeInputOverrun,a0)
		move.l	(ArcadeActualStart,a0),d1
.live		move.l	d1,d0
		bsr.w	_ArcadeInputSlot
		bsr.w	_RecordArcadeInput
.latch		bsr.w	_UseArcadeInput
		move.w	(sp)+,sr
		move.l	(ArcadePeriod,a0),d0
		bra.b	.start
.first		bsr.w	_ArcadeEntryFixture
		move.w	sr,-(sp)
		ori.w	#$0700,sr
		move.l	(ArcadeField,a0),d1
		move.l	d1,(ArcadeActualStart,a0)
		move.l	d1,d0
		bsr.w	_ArcadeInputSlot
		bsr.w	_RecordArcadeInput
		bsr.w	_UseArcadeInput
		move.w	(sp)+,sr
		moveq	#0,d0			; no prior paced interval at a stage entry
.start		move.l	d0,(ArcadeElapsed,a0)
		move.l	d1,(ArcadeLast,a0)
		add.l	(ArcadePeriod,a0),d1
		move.l	d1,(ArcadeNext,a0)
		addq.l	#1,(ArcadeSteps,a0)
		move.l	(_arcade_config,pc),a1
		tst.l	(SceneGate,a1)
		beq.b	.check_skip
		move.l	(_verify_cursor_tape,pc),d0
		cmpi.l	#VerifyFlightFormation,d0
		bne.b	.check_skip
		bsr.w	_ArcadeFormationFixture
.check_skip
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#2,d0
		bne.b	.native
		btst	#0,(ArcadeSteps+3,a0)
		bne.b	.native
		move.l	#1,(ArcadeSuppress,a0)
.native	move.l	(_arcade_config,pc),a1
		move.l	(SceneOriginal,a1),(24,sp)
; The flight foreground can leave a cockpit blit pending at the swap.
		tst.l	(SceneGate,a1)
		beq.b	.check_held
		bsr.w	_CorridorBlitter
.check_held
		lea	(_duel_held,pc),a2
		tst.w	(a2)
		beq.b	.return
; The held duel picture still needs the native crosshair row snapshot.
		clr.w	(a2)
		addq.l	#1,(ArcadeHeld,a0)
		move.l	#DuelSwapAim,(24,sp)
.return
		movem.l	(sp)+,d0-d2/a0-a2
		rts

_ArcadeInputSlot
		andi.w	#ArcadeInputSlots-1,d0
		lsl.w	#7,d0
		lea	(_arcade_inputs,pc),a1
		adda.w	d0,a1
		rts

; The clock seals the record for the field just ending. At an on-time
; update read live data for the new field. The IRQ owns the live inputs.
_RecordArcadeInput
		move.l	(_arcade_config,pc),a2
		clr.l	(ArcadeInputAim,a1)
		clr.l	(ArcadeInputSpeed,a1)
		move.l	(SceneSpeed,a2),d0
		beq.b	.duel
		move.l	d0,a2
		move.w	(a2),(ArcadeInputSpeed+2,a1)
		move.l	(_flight_message_count,pc),d0
		beq.b	.controls
		move.l	d0,a2
		move.l	(FlightMessage).l,(ArcadeInputMessage,a1)
		move.w	(a2),(ArcadeInputText,a1)
		move.b	(FlightMessageBlinkFlag,a2),(ArcadeInputText+2,a1)
.controls	bra.b	_RecordArcadeControls
.duel		move.l	(DuelAimX).l,(ArcadeInputAim,a1)
_RecordArcadeControls
		move.l	(_arcade_control_fire,pc),d0
		beq.b	.keys
		move.l	d0,a2
		move.b	(a2),(ArcadeInputFire,a1)
.keys		move.l	(_arcade_control_keys,pc),d0
		beq.b	.done
		move.l	d0,a2
		move.l	a1,-(sp)
		lea	(ArcadeInputKeys,a1),a1
		bsr.b	_CopyArcadeKeys
		move.l	(sp)+,a1
.done		rts

_UseArcadeInput
		move.w	(ArcadeInputSpeed+2,a1),(ArcadeSpeed+2,a0)
		lea	(_duel_aim,pc),a2
		move.l	(ArcadeInputAim,a1),(ArcadeAim,a0)
		move.l	(ArcadeInputAim,a1),(a2)
		lea	(_flight_message_pointer,pc),a2
		move.l	(ArcadeInputMessage,a1),(a2)+
		move.l	(ArcadeInputText,a1),(a2)
		lea	(_arcade_step_fire,pc),a2
		move.b	(ArcadeInputFire,a1),(a2)
		addq.l	#2,a2
		lea	(ArcadeInputKeys,a1),a1
		exg	a1,a2
_CopyArcadeKeys
		moveq	#ArcadeKeyBytes/4-1,d0
.copy		move.l	(a2)+,(a1)+
		dbf	d0,.copy
		rts

; Only foreground consumers use the sampled held keys and cannon flag.
; The field handlers and the stage command paths retain the live inputs.
_PatchArcadeControls
		lea	(_arcade_control_keys,pc),a0
		clr.l	(a0)
		clr.l	(4,a0)
		lea	(.duel,pc),a1
		cmpi.l	#DuelSwap,(SceneOriginal,a3)
		beq.b	.check
		move.l	(_monitor,pc),d0
		tst.l	(SceneGate,a3)
		beq.b	.drive
		lea	(.pal_flight,pc),a1
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.check
		lea	(.ntsc_flight,pc),a1
		bra.b	.check
.drive		lea	(.pal_drive,pc),a1
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.check
		lea	(.ntsc_drive,pc),a1
.check		move.l	(a1)+,a2
		move.w	(a1)+,d0
		cmp.w	(a2)+,d0
		bne.b	.done
		move.l	(a1)+,d0
		cmp.l	(a2),d0
		bne.b	.done
		move.l	(a1)+,d1
		beq.b	.keys
		move.l	d1,a1
		cmpi.w	#$4a39,(a1)+
		bne.b	.done
		move.l	(a1),d1
		cmpi.l	#GAME_OVERLAY+$381f8,d1
		beq.b	.fire
		cmpi.l	#GAME_OVERLAY+$dae6,d1
		beq.b	.fire
		cmpi.l	#GAME_OVERLAY+$dada,d1
		bne.b	.done
.fire		move.l	d1,(4,a0)
		pea	(_arcade_step_fire,pc)
		move.l	(sp)+,(a1)
.keys		move.l	d0,(a0)
		pea	(_arcade_step_keys,pc)
		move.l	(sp)+,(a2)
.done		rts
.pal_drive	dc.l	GAME_OVERLAY+$97ba
		dc.w	$4bf9
		dc.l	GAME_OVERLAY+$1263a,0
.ntsc_drive	dc.l	GAME_OVERLAY+$975c
		dc.w	$4bf9
		dc.l	GAME_OVERLAY+$125ce,0
.pal_flight	dc.l	GAME_OVERLAY+$6180
		dc.w	$41f9
		dc.l	GAME_OVERLAY+$dbe8,GAME_OVERLAY+$4e20
.ntsc_flight	dc.l	GAME_OVERLAY+$6174
		dc.w	$41f9
		dc.l	GAME_OVERLAY+$dbdc,GAME_OVERLAY+$4e14
.duel		dc.l	GAME_OVERLAY+$3843a
		dc.w	$41f9
		dc.l	GAME_OVERLAY+$3832a,GAME_OVERLAY+$89a0

; CUSTOM3 selects an encounter close to the starting camera. All collision,
; cannon and scoring decisions still run through the native game.
_ArcadeEntryFixture
		tst.l	(ArcadeSteps,a0)
		bne.w	.done
		move.l	(_verify_cursor_tape,pc),d0
		cmpi.l	#VerifyDriveCollision,d0
		beq.w	.drive
		cmpi.l	#VerifyFlightTarget,d0
		beq.b	.flight
		cmpi.l	#VerifyFlightFormation,d0
		beq.b	.flight
		cmpi.l	#VerifyFlightFinish,d0
		bne.w	.done
.flight
		move.l	(_arcade_config,pc),a1
		tst.l	(SceneGate,a1)
		beq.w	.done
		move.l	(SceneSpeed,a1),a1
		cmpi.l	#VerifyFlightFinish,d0
		bne.b	.position
; Leave the first aerial target active. The ordinary cannon path removes
; it and decides when to start the mission-completion timer.
		clr.w	(FlightTargetGroup1,a1)
		move.l	#$01010101,(FlightTargetGroup1+2,a1)
		move.b	#1,(FlightTargetGroup1+6,a1)
		clr.w	(FlightTargetGroup2,a1)
		move.l	#$01010101,(FlightTargetGroup2+2,a1)
		move.w	#$0101,(FlightTargetGroup2+6,a1)
		move.w	#1,(FlightTargetGroup3,a1)
		move.w	#1,(FlightTargetGroup3+2,a1)
		move.b	#1,(FlightTargetGroup3+4,a1)
.position
		lea	(FlightPositionFromSpeed,a1),a1
		clr.l	(a1)
		move.l	#-4000,(4,a1)
		move.l	#-1700,(8,a1)
.done		rts
.drive		move.l	(_arcade_config,pc),a1
		tst.l	(SceneDrive,a1)
		beq.b	.done
		move.l	(SceneSpeed,a1),a1
		move.w	#257,(a1)
		move.l	#23349,(DrivePositionFromSpeed,a1)	; 500 units behind the first car
		rts

; After the lead aircraft is down, place the next aircraft ahead of the
; player once. The native targeting and cannon must score both hits.
_ArcadeFormationFixture
		tst.l	(ArcadeFormationMoved,a0)
		bne.b	.done
		move.l	(SceneSpeed,a1),a2
		tst.b	(FlightTargetGroup3+2,a2)
		beq.b	.done
		tst.b	(FlightTargetGroup3+3,a2)
		bne.b	.done
		move.l	#1,(ArcadeFormationMoved,a0)
		move.l	#FlightSecondAerial,d1
		cmpa.l	#GAME_OVERLAY+$5e8a,a2
		beq.b	.place
		addi.l	#12,d1
.place		move.l	a0,-(sp)
		move.l	d1,a0
		clr.l	(-6,a0)		; pre-projection pitch and yaw
		clr.w	(-2,a0)		; roll
		move.l	(FlightPositionFromSpeed,a2),d0
		addi.l	#18,d0		; allow for the first left turn during target lock
		move.l	d0,(a0)+
		move.l	(FlightPositionFromSpeed+4,a2),(a0)+
		move.l	(FlightPositionFromSpeed+8,a2),d0
		addi.l	#1700,d0
		move.l	d0,(a0)
		move.l	(sp)+,a0
.done		rts

; The message length advances in VBL. The same world update can reach
; the text painter in different fields when polygon work is omitted.
_PatchFlightMessage
		lea	(_flight_message_count,pc),a2
		clr.l	(a2)
		tst.l	(SceneGate,a3)
		beq.b	.done
		lea	(FlightMessageReadPAL).l,a0
		move.l	#FlightMessageCountPAL,d0
		move.l	(_monitor,pc),d1
		cmpi.l	#PAL_MONITOR_ID,d1
		beq.b	.check
		lea	(FlightMessageReadNTSC).l,a0
		move.l	#FlightMessageCountNTSC,d0
.check		cmpi.w	#$3e39,(a0)
		bne.b	.done
		cmp.l	(2,a0),d0
		bne.b	.done
		lea	(FlightMessageBlinkFirst,a0),a1
		bsr.b	.check_blink
		bne.b	.done
		lea	(FlightMessageBlinkSecond,a0),a1
		bsr.b	.check_blink
		bne.b	.done
		move.l	d0,(a2)
		move.w	#$4eb9,(a0)
		pea	(_ReadFlightMessage,pc)
		move.l	(sp)+,(2,a0)
		lea	(FlightMessageBlinkFirst,a0),a1
		bsr.b	.patch_blink
		lea	(FlightMessageBlinkSecond,a0),a1
.patch_blink	move.w	#$4eb9,(a1)
		pea	(_ReadFlightMessageBlink,pc)
		move.l	(sp)+,(2,a1)
.done		rts
.check_blink	cmpi.w	#$4a39,(a1)
		bne.b	.done
		move.l	d0,d1
		addq.l	#FlightMessageBlinkFlag,d1
		cmp.l	(2,a1),d1
		rts

_flight_message_count	dc.l	0
_flight_message_pointer	dc.l	0
_flight_message_length	dc.w	0
_flight_message_blink	dc.w	0

_ReadFlightMessage
		move.l	a0,-(sp)
		move.l	(_flight_message_count,pc),a0
		move.w	(a0),d7
		lea	(_arcade_state,pc),a0
		tst.l	(ArcadeElapsed,a0)
		bmi.b	.done
		cmpa.l	(_flight_message_pointer,pc),a6
		bne.b	.done
		cmp.w	(_flight_message_length,pc),d7
		blt.b	.done			; the message restarted during this update
		move.w	(_flight_message_length,pc),d7
.done		move.l	(sp)+,a0
		tst.w	d7
		rts

_ReadFlightMessageBlink
		move.l	a0,-(sp)
		lea	(_arcade_state,pc),a0
		tst.l	(ArcadeElapsed,a0)
		bmi.b	.native
		lea	(_flight_message_blink,pc),a0
		tst.b	(a0)
		move.l	(sp)+,a0
		rts
.native		move.l	(_flight_message_count,pc),a0
		tst.b	(FlightMessageBlinkFlag,a0)
		move.l	(sp)+,a0
		rts

; The crash changes roll and fall speed once per native foreground pass.
; Leave the renderer and the subsequent 400-field VBL timer independent.
_PatchFlightSpin
		tst.l	(SceneGate,a3)
		beq.b	.done
		move.l	(_monitor,pc),d1
		cmpi.l	#PAL_MONITOR_ID,d1
		lea	(FlightSpinPAL).l,a0
		lea	(_FlightSpinPAL,pc),a1
		beq.b	.pal
		lea	(FlightSpinNTSC).l,a0
		lea	(_FlightSpinNTSC,pc),a1
		move.l	#FlightSpinCameraNTSC,d1
		moveq	#11,d0
		bra.b	.check
.pal
		move.l	#FlightSpinCameraPAL,d1
		moveq	#9,d0
.check		cmpi.l	#$33fc0004,(a0)
		bne.b	.done
		cmp.l	(4,a0),d1
		bne.b	.done
		lea	(_flight_spin_clock,pc),a2
		clr.l	(a2)
		move.l	d0,(4,a2)
		move.w	#$4ef9,(a0)+
		move.l	a1,(a0)
.done		rts

_FlightSpinPAL
		bsr.b	_FlightSpinDue
		bmi.b	_FlightSpinHold
		move.w	#4,(FlightSpinCameraPAL).l
		jmp	(FlightSpinPAL+8).l
_FlightSpinNTSC
		bsr.b	_FlightSpinDue
		bmi.b	_FlightSpinHold
		move.w	#4,(FlightSpinCameraNTSC).l
		jmp	(FlightSpinNTSC+8).l
_FlightSpinHold	rts

_FlightSpinDue
		movem.l	d0/a0,-(sp)
		lea	(_flight_spin_clock,pc),a0
		move.l	(_arcade_state+ArcadeField,pc),d0
		tst.l	(a0)
		bne.b	.check
		move.l	d0,(a0)
.check		sub.l	(a0),d0
		bmi.b	.hold
		move.l	(4,a0),d0
		add.l	d0,(a0)
		moveq	#0,d0
.hold		movem.l	(sp)+,d0/a0
		rts

_flight_spin_clock	dc.l	0,0

; The falling aircraft starts two samples with a two-field pause between
; them. Keep the pause on the field clock so it cannot delay a world pass.
_PatchFlightImpact
		lea	(_flight_impact_pending,pc),a2
		clr.w	(a2)
		tst.l	(SceneGate,a3)
		beq.w	.done
		lea	(FlightImpactSoundPAL).l,a0
		move.l	#GAME_OVERLAY+$e8a2,d0
		move.l	#GAME_OVERLAY+$1a62,d1
		move.l	(_monitor,pc),d2
		cmpi.l	#PAL_MONITOR_ID,d2
		beq.b	.check
		lea	(FlightImpactSoundNTSC).l,a0
		subi.l	#12,d0
		subi.l	#12,d1
.check		cmpi.w	#$4eb9,(a0)
		bne.b	.done
		cmp.l	(2,a0),d0
		bne.b	.done
		cmpi.w	#$4eb9,(6,a0)
		bne.b	.done
		cmp.l	(8,a0),d1
		bne.b	.done
		cmpi.w	#$4eb9,(12,a0)
		bne.b	.done
		cmp.l	(14,a0),d1
		bne.b	.done
		cmpi.l	#$303c0001,(18,a0)
		bne.b	.done
		cmpi.l	#$323c0002,(22,a0)
		bne.b	.done
		cmpi.w	#$4eb9,(26,a0)
		bne.b	.done
		cmp.l	(28,a0),d0
		bne.b	.done
		move.l	d0,(_flight_impact_sound-_flight_impact_pending,a2)
		pea	(_QueueFlightImpact,pc)
		move.l	(sp)+,(2,a0)
		move.w	#$6018,(6,a0)	; skip both waits and the deferred call
.done		rts

_QueueFlightImpact
		move.l	a0,-(sp)
		lea	(_flight_impact_pending,pc),a0
		move.w	sr,-(sp)
		ori.w	#$0700,sr
		addq.w	#1,(a0)
		cmpi.w	#1,(a0)
		bne.b	.queued
		bsr.b	_StartFlightImpact
.queued		move.w	(sp)+,sr
		move.l	(sp)+,a0
		move.w	#2,d1		; the original second sound call used channel 2
		rts

_StartFlightImpact
		move.l	(_arcade_state+ArcadeField,pc),d1
		addq.l	#2,d1
		move.l	d1,(_flight_impact_due-_flight_impact_pending,a0)
		move.w	#3,d1
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeImpactStarts,a0)
		bra.b	_PlayFlightImpact

_FlightImpactField
		movem.l	d0-d1/a0,-(sp)
		lea	(_flight_impact_pending,pc),a0
		move.l	(ArcadeField,a1),d0
		sub.l	(_flight_impact_due-_flight_impact_pending,a0),d0
		bmi.b	.done
		beq.b	.play
		addq.l	#1,(ArcadeImpactLate,a1)
.play
		addq.l	#1,(ArcadeImpactEnds,a1)
		move.w	#2,d1
		bsr.b	_PlayFlightImpact
		lea	(_flight_impact_pending,pc),a0
		subq.w	#1,(a0)
		beq.b	.done
		bsr.b	_StartFlightImpact
.done		movem.l	(sp)+,d0-d1/a0
		rts

_PlayFlightImpact
		move.w	#1,d0
		move.l	(_flight_impact_sound,pc),a0
		jmp	(a0)

_flight_impact_pending	dc.w	0
_flight_impact_due	dc.l	0
_flight_impact_sound	dc.l	0

_ArcadeClock	movem.l	d0/a0-a2,-(sp)
		lea	(_arcade_state,pc),a0
		move.l	(ArcadeField,a0),d0
		bsr.w	_ArcadeInputSlot
		bsr.w	_RecordArcadeInput
		addq.l	#1,(ArcadeField,a0)
		lea	(_flight_impact_pending,pc),a0
		tst.w	(a0)
		beq.b	.elapsed
		move.l	a1,-(sp)
		lea	(_arcade_state,pc),a1
		bsr.b	_FlightImpactField
		move.l	(sp)+,a1
.elapsed
		move.l	(_arcade_config,pc),a0
		move.l	(SceneElapsed,a0),a0
		addq.b	#1,(a0)
		movem.l	(sp)+,d0/a0-a2
		rts

; The foreground resets its diagnostic byte after rendering. Integration
; uses the interval between update starts, which is independent of when
; the renderer returned. Cinematic paths retain the native byte.
_ArcadeReadElapsed
		move.l	a0,-(sp)
		lea	(_arcade_state,pc),a0
		tst.l	(ArcadeElapsed,a0)
		bmi.b	.native
		move.b	(ArcadeElapsed+3,a0),d0
		move.l	(sp)+,a0
		rts
.native	move.l	(_arcade_config,pc),a0
		move.l	(SceneElapsed,a0),a0
		move.b	(a0),d0
		move.l	(sp)+,a0
		rts

; The speed can change in the field interrupt while a polygon is being
; drawn. Pair it with the elapsed interval from the same update boundary.
_ArcadeScaleUnsigned
		move.l	a0,-(sp)
		bsr.b	_ArcadeSpeedAddress
		mulu.w	(a0),d0
		move.l	(sp)+,a0
		rts

_ArcadeScaleSigned
		move.l	a0,-(sp)
		bsr.b	_ArcadeSpeedAddress
		muls.w	(a0),d0
		move.l	(sp)+,a0
		rts

_ArcadeSpeedAddress
		lea	(_arcade_state,pc),a0
		tst.l	(ArcadeElapsed,a0)
		bmi.b	.native
		lea	(ArcadeSpeed+2,a0),a0
		rts
.native	move.l	(_arcade_config,pc),a0
		move.l	(SceneSpeed,a0),a0
		rts

_ArcadeRaster
		movem.l	d0/a0,-(sp)
		lea	(_arcade_state,pc),a0
		tst.l	(ArcadeSuppress,a0)
		bne.b	.skip
		addq.l	#1,(ArcadeDrawn,a0)
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#VerifyDuelScanline,d0
		bhs.b	.duel
		cmpi.l	#9,d0
		bne.b	.draw
		btst	#0,(ArcadeSteps+3,a0)
		bne.b	.draw
		movem.l	(sp)+,d0/a0
		bra.w	_DrawRoadScanline
.duel		btst	#0,(ArcadeSteps+3,a0)
		bne.b	.draw
		tst.b	(DuelExternalView).l
		bne.b	.draw
		movem.l	(sp)+,d0/a0
		bsr.w	_DuelPrepareArenaPens
		bra.w	_DrawDuelAimRows
.draw		movem.l	(sp)+,d0/a0
		jmp	(CORRIDOR_RASTER).l
.skip		addq.l	#1,(ArcadeSkipped,a0)
		movem.l	(sp)+,d0/a0
		rts

; The native road test reads the pixel at (160,110) from the preceding
; picture. Sample the same completed raster before exchanging or reusing
; it. A held display keeps its front buffer while the rasterizer redraws
; the back buffer at the next logical pose.
_DrivePublish
		clr.l	-(sp)
		movem.l	d0-d2/a0-a2,-(sp)
		move.l	(_arcade_config,pc),a2
		move.l	(SceneDrive,a2),d0
		lea	(_InstallArcadePacing,pc),a2
		adda.l	d0,a2
		bsr.w	_CorridorBlitter
		move.l	(DriveBack,a2),a0
		move.l	(a0),a0
		move.w	#RoadSampleX,d0
		move.w	#RoadSampleY,d1
		move.l	(DriveRead,a2),a1
		jsr	(6,a1)
		lea	(_arcade_state,pc),a0
		move.l	d0,(ArcadeRoadColor,a0)
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#6,d0
		beq.b	.swap
		cmpi.l	#10,d0
		beq.b	.snapshot
		btst	#0,(ArcadeSteps+3,a0)
		bne.b	.swap
		addq.l	#1,(ArcadeHeld,a0)
		move.l	(DriveBack,a2),a1
		move.l	(a1),($c0).w
		movem.l	(sp)+,d0-d2/a0-a2
		addq.l	#4,sp
		rts
.snapshot
		lea	(_arcade_preview,pc),a1
		tst.w	(SnapshotLogicalOnly,a1)
		beq.b	.complete
		lea	(_AdvanceArcadeBuffers,pc),a1
		move.l	a1,(24,sp)
		movem.l	(sp)+,d0-d2/a0-a2
		rts
.complete	clr.l	(SnapshotDisplayedChip,a1)
.swap		move.l	(DriveSwap,a2),(24,sp)
		movem.l	(sp)+,d0-d2/a0-a2
		rts

_DriveRoadColor	move.l	(_arcade_state+ArcadeRoadColor,pc),d0
		rts

; The driving background can clear three planes with the blitter.
; Let that clear overlap scene prep, then finish it before the CPU
; rasterizer paints into those planes or the snapshot copies them.
_DriveWorldBatch
		bsr.w	_DriveSerialRaster
		pea	(_DriveRestoreCache,pc)
		clr.l	-(sp)
		movem.l	d0/a0-a1,-(sp)
		bsr.w	_CorridorBlitter
		move.l	(_verify_pacing,pc),d0
		cmpi.l	#10,d0
		bne.b	.native
		lea	(_RecordArcadeBatches,pc),a1
		bra.b	.draw
.native
		move.l	(_arcade_config,pc),a0
		lea	(_InstallArcadePacing,pc),a1
		adda.l	(SceneDrive,a0),a1
		move.l	(DriveBatch,a1),a1
.draw		move.l	a1,(12,sp)
		movem.l	(sp)+,d0/a0-a1
		rts

; Police Strike services the keyboard while paused, outside _ArcadeStep.
; Start a new interval on resume so paused fields cannot move the car.
_DriveTogglePause
		movem.l	a0-a2,-(sp)
		lea	(_arcade_state,pc),a0
		clr.l	(ArcadeNext,a0)
		move.l	#-1,(ArcadeElapsed,a0)
		bsr.w	_ClearArcadeHistory
		move.l	(_arcade_config,pc),a0
		lea	(_InstallArcadePacing,pc),a1
		adda.l	(SceneDrive,a0),a1
		move.l	(DrivePauseFlag,a1),a0
		eori.b	#1,(a0)
		movem.l	(sp)+,a0-a2
		rts
