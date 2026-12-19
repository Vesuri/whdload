RoadSampleX	= 160
RoadSampleY	= 110
SpanStack	= RENDERER+$5766
OpaqueSpans	= $9e72
OpaqueSpansEnd	= OpaqueSpans+16*4

; The native viewport shares Chip RAM between CPU span writes and DMA
; lines. Keep data caching off for that batch and restore it after the
; final line completes. The instruction cache and Fast RAM stay enabled.
_DriveSerialRaster
		move.w	sr,-(sp)
		movem.l	d0-d1/a0-a1,-(sp)
		moveq	#0,d0
		move.l	#CACRF_EnableD,d1
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		lea	(_drive_saved_cache,pc),a0
		move.l	d0,(a0)
		movem.l	(sp)+,d0-d1/a0-a1
		move.w	(sp)+,sr
		rts

_DriveRestoreCache
		move.w	sr,-(sp)
		movem.l	d0-d1/a0-a1,-(sp)
		bsr.w	_CorridorBlitter
		move.l	(_drive_saved_cache,pc),d0
		move.l	#CACRF_EnableD,d1
; WHDLoad returns both cache flags and accepts only the masked bits here.
		and.l	d1,d0
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		movem.l	(sp)+,d0-d1/a0-a1
		move.w	(sp)+,sr
		rts
_drive_saved_cache	dc.l	0

DriveContactPAL	= GAME_OVERLAY+$b158
DriveContactNTSC = GAME_OVERLAY+$b0fa
DriveContactTail = $5a
DriveContactRewrite = $94
DriveContactResume = $b0
DriveContactSetupBytes = 22
DriveWaypointPAL = GAME_OVERLAY+$ff42
DriveWaypointNTSC = GAME_OVERLAY+$fee4
DriveWaypointTail = $42

; The traffic contact routine writes instructions and runs them before
; restoring their original bytes. Keep that whole native sequence coherent.
_PatchDriveContactCache
		lea	(DriveContactPAL).l,a2
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.check
		lea	(DriveContactNTSC).l,a2
.check		cmpi.l	#$48e7c080,(a2)
		bne.b	.done
		cmpi.l	#$6100008e,(4,a2)
		bne.b	.done
		cmpi.w	#$41f9,(8,a2)
		bne.b	.done
		cmpi.l	#$61000038,(DriveContactTail,a2)
		bne.b	.done
		cmpi.l	#$4cdf0103,(DriveContactTail+4,a2)
		bne.b	.done
		cmpi.l	#$6000004c,(DriveContactTail+8,a2)
		bne.b	.done
		lea	(_drive_contact_body,pc),a0
		pea	(8,a2)
		move.l	(sp)+,(a0)+
		pea	(DriveContactRewrite,a2)
		move.l	(sp)+,(a0)+
		pea	(DriveContactResume,a2)
		move.l	(sp)+,(a0)
		move.w	#$4ef9,(a2)
		pea	(_DriveContactCacheStart,pc)
		move.l	(sp)+,(2,a2)
		move.w	#$4ef9,(DriveContactTail,a2)
		pea	(_DriveContactCacheEnd,pc)
		move.l	(sp)+,(DriveContactTail+2,a2)
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

_drive_contact_body	dc.l	0
_drive_contact_rewrite	dc.l	0
_drive_contact_resume	dc.l	0
_drive_contact_setup	dcb.b	DriveContactSetupBytes+6,0

_DriveContactCacheStart
		movem.l	d0-d1/a0,-(sp)	; native saved registers
		move.l	a1,-(sp)
		moveq	#0,d0
		move.l	#CACRF_EnableI|CACRF_EnableD,d1
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		move.l	(sp)+,a1
		move.l	d0,-(sp)		; cache flags until the native tail
		move.l	(8,sp),d1
		pea	(.stage,pc)
		move.l	(_drive_contact_rewrite,pc),-(sp)
		rts
.stage		movem.l	d0-d1/a0-a1,-(sp)
		move.l	(_drive_contact_body,pc),a0
		lea	(_drive_contact_setup,pc),a1
		moveq	#DriveContactSetupBytes/4-1,d0
.copy		move.l	(a0)+,(a1)+
		dbf	d0,.copy
		move.w	(a0)+,(a1)+
; Run the native setup away from the instructions it updates, then take
; a fresh instruction stream at their original location.
		move.w	#$4ef9,(a1)+
		move.l	a0,(a1)
		move.l	(_resload,pc),a0
		jsr	(resload_FlushCache,a0)
		movem.l	(sp)+,d0-d1/a0-a1
		bra.w	_drive_contact_setup

_DriveContactCacheEnd
		pea	(.restore,pc)
		move.l	(_drive_contact_rewrite,pc),-(sp)
		rts
.restore	move.w	sr,-(sp)
		move.l	a1,-(sp)
		move.l	(6,sp),d0
		move.l	#CACRF_EnableI|CACRF_EnableD,d1
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		move.l	(sp)+,a1
; The stack holds the saved SR, old cache flags and native d0/d1/a0.
; Restore the registers before reusing the A0 slot for the continuation.
		movem.l	(6,sp),d0-d1/a0
		move.l	(_drive_contact_resume,pc),(14,sp)
		move.w	(sp),sr
		lea	(14,sp),sp
		rts

; The waypoint loop also rewrites the operands of its next instructions.
; Its setup is already executable when loaded, so stage the two native
; blocks once at install time and keep the mutable body at its original PC.
_PatchDriveWaypointCache
		lea	(DriveWaypointPAL).l,a2
		move.l	(_monitor,pc),d0
		cmpi.l	#PAL_MONITOR_ID,d0
		beq.b	.check
		lea	(DriveWaypointNTSC).l,a2
.check		cmpi.w	#$41f9,(a2)
		bne.b	.done
		lea	(DriveContactSetupBytes,a2),a0
		cmpa.l	(2,a2),a0
		bne.b	.done
		cmpi.l	#$02400303,(DriveWaypointTail,a2)
		bne.b	.done
		cmpi.l	#$04400100,(DriveWaypointTail+4,a2)
		bne.b	.done
		cmpi.l	#$60000016,(DriveWaypointTail+8,a2)
		bne.b	.done
		move.l	a2,a0
		lea	(_drive_waypoint_setup,pc),a1
		moveq	#DriveContactSetupBytes/4-1,d0
.copy		move.l	(a0)+,(a1)+
		dbf	d0,.copy
		move.w	(a0)+,(a1)+
		move.w	#$4ef9,(a1)+
		move.l	a0,(a1)
		lea	(DriveWaypointTail,a2),a0
		lea	(_drive_waypoint_tail,pc),a1
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.w	#$4ef9,(a1)+
		move.l	a0,(a1)
		move.w	#$4ef9,(a2)
		pea	(_DriveWaypointCacheStart,pc)
		move.l	(sp)+,(2,a2)
		move.w	#$4ef9,(DriveWaypointTail,a2)
		pea	(_DriveWaypointCacheEnd,pc)
		move.l	(sp)+,(DriveWaypointTail+2,a2)
		move.l	(_resload,pc),a0
		jmp	(resload_FlushCache,a0)
.done		rts

_DriveWaypointCacheStart
		move.l	a1,-(sp)
		moveq	#0,d0
		move.l	#CACRF_EnableI|CACRF_EnableD,d1
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		move.l	(sp)+,a1
		move.l	d0,-(sp)
		bra.b	_drive_waypoint_setup

_DriveWaypointCacheEnd
		move.w	sr,-(sp)
		movem.l	d0-d1/a0-a1,-(sp)
		move.l	(18,sp),d0
		move.l	#CACRF_EnableI|CACRF_EnableD,d1
		move.l	(_resload,pc),a0
		jsr	(resload_SetCACR,a0)
		movem.l	(sp)+,d0-d1/a0-a1
		move.w	(sp)+,sr
		addq.l	#4,sp
		bra.b	_drive_waypoint_tail

_drive_waypoint_setup	dcb.b	DriveContactSetupBytes+6,0
_drive_waypoint_tail	dcb.b	8+6,0

_drive_span_sites
		dc.w	$384a,$1f1a,$3872,$1ef2,$45a8,$11bc
		dc.w	$45ba,$11aa,$4712,$1052,0

_CheckDriveSpans
		lea	(_drive_span_sites,pc),a0
		lea	(_DriveSpan,pc),a1
		lea	(RENDERER).l,a2
.next		move.w	(a0)+,d0
		beq.b	.valid
		cmpi.w	#$4ef9,(a2,d0.w)
		beq.b	.installed
		cmpi.w	#$43fa,(a2,d0.w)
		bne.b	.unknown
		move.w	(a0)+,d1
		cmp.w	(2,a2,d0.w),d1
		bne.b	.unknown
		cmpi.l	#$28544ed4,(4,a2,d0.w)
		beq.b	.next
.unknown	moveq	#0,d0
		rts
.installed	cmpa.l	(2,a2,d0.w),a1
		bne.b	.unknown
		addq.l	#2,a0
		bra.b	.next
.valid		moveq	#1,d0
		rts

_PatchDriveSpans
		lea	(_drive_span_sites,pc),a0
		lea	(_DriveSpan,pc),a1
		lea	(RENDERER).l,a2
.next		move.w	(a0)+,d0
		beq.b	.done
		move.w	#$4ef9,(a2,d0.w)
		move.l	a1,(2,a2,d0.w)
		addq.l	#2,a0
		bra.b	.next
.done		rts

_drive_scan	dc.w	0
_duel_held	dc.w	0
_duel_scan	dc.w	0

; The crosshair reader uses this renderer's origin, and even a VBL
; during drawing can only move the aim within rows 0 through 139.
DuelAimLastY	= 139

_DrawDuelAimRows
		move.w	sr,-(sp)
		cmpi.w	#DuelAimLastY,(DuelAimY).l
		bhi.b	.native
		move.l	a0,-(sp)
		lea	(_duel_held,pc),a0
		st	(a0)
		st	(_duel_scan-_duel_held,a0)
		move.l	(sp)+,a0
		move.w	(sp)+,sr
		jsr	(CORRIDOR_RASTER).l
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_duel_scan,pc),a0
		clr.w	(a0)
		move.l	(sp)+,a0
		move.w	(sp)+,sr
		rts
.native		move.w	(sp)+,sr
		jmp	(CORRIDOR_RASTER).l

; Keep the native projection, clipping and paint order. Opaque spans
; on the queried row only need to cover the sampled pixel.
_DrawRoadScanline
		movem.l	d0-d1/a0-a1,-(sp)
		move.l	(_arcade_config,pc),a0
		move.l	(SceneDrive,a0),d0
		lea	(_InstallArcadePacing,pc),a0
		adda.l	d0,a0
		move.l	(DriveBack,a0),a0
		move.l	(a0),d0
		sub.l	($c0).w,d0
		addi.l	#RoadSampleY*40,d0
		bmi.b	.native
		cmpi.l	#199*40,d0
		bhi.b	.native
		divu.w	#40,d0
		move.l	d0,d1
		swap	d1
		tst.w	d1
		bne.b	.native
		add.w	d0,d0
		addq.w	#2,d0
		lea	(_drive_scan,pc),a0
		move.w	d0,(a0)
		movem.l	(sp)+,d0-d1/a0-a1
		jsr	(CORRIDOR_RASTER).l
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_drive_scan,pc),a0
		clr.w	(a0)
		move.l	(sp)+,a0
		move.w	(sp)+,sr
		rts
.native		movem.l	(sp)+,d0-d1/a0-a1
		jmp	(CORRIDOR_RASTER).l

_DriveSpan
		lea	(SpanStack).l,a1
		move.w	sr,-(sp)
		movem.l	d0-d2/a0/a2,-(sp)
		move.w	(_duel_scan,pc),d0
		bne.b	.duel
		move.w	(_drive_scan,pc),d0
		beq.b	.paint
		subq.w	#2,d0
		move.l	(4,a1),a2
		move.w	d0,d2
		sub.w	(a2)+,d2
		bmi.b	.cull
.scan		move.w	(a2)+,d1
		cmp.w	(a2)+,d1
		bgt.b	.cull
		subq.w	#2,d2
		bpl.b	.scan
		move.l	(-4,a2),d1
		cmpa.l	#OpaqueSpans,a4
		blo.b	.reduce
		cmpa.l	#OpaqueSpansEnd,a4
		bhs.b	.reduce
		cmpi.w	#RoadSampleX,d1
		blt.b	.cull
		swap	d1
		cmpi.w	#RoadSampleX,d1
		bgt.b	.cull
		move.l	#RoadSampleX*65536+RoadSampleX,d1
.reduce
		move.l	(4,a1),a0
		move.w	d0,(a0)+
		move.l	d1,(a0)+
		move.l	#$013f0000,(a0)
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeReducedSpans,a0)
.paint		movem.l	(sp)+,d0-d2/a0/a2
		move.w	(sp)+,sr
		move.l	(a4),a4
		jmp	(a4)
.cull		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeCulledSpans,a0)
		movem.l	(sp)+,d0-d2/a0/a2
		move.w	(sp)+,sr
		move.l	(a1),sp
		rts

.duel		move.w	(_duel_query+QueryState,pc),d0
		cmpi.w	#DuelQuerySpans,d0
		beq.w	.query
.duel_rows	move.l	(4,a1),a2
		move.w	(a2)+,d0
		cmpi.w	#DuelAimLastY*2,d0
		bhi.b	.cull
		move.w	#(DuelAimLastY+1)*2,d2
		sub.w	d0,d2
.scan_duel	move.w	(a2)+,d1
		cmp.w	(a2)+,d1
		bgt.b	.paint
		subq.w	#2,d2
		bne.b	.scan_duel
		cmpi.l	#$013f0000,(a2)
		beq.b	.paint
		move.l	#$013f0000,(a2)
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeReducedSpans,a0)
		bra.b	.paint

.query		lea	(_duel_query,pc),a0
		move.l	(4,a1),a2
		move.w	(QueryY,a0),d2
		add.w	d2,d2
		sub.w	(a2)+,d2
		bmi.w	.cull
.query_row	move.w	(a2)+,d0
		move.w	(a2)+,d1
		cmp.w	d0,d1
		blt.w	.cull
		subq.w	#2,d2
		bpl.b	.query_row
		move.w	(QueryX,a0),d2
		cmp.w	d0,d2
		blt.w	.cull
		cmp.w	d1,d2
		bgt.w	.cull
		move.l	a4,d0
		subi.l	#OpaqueSpans,d0
		cmpi.l	#16*4,d0
		blo.b	.opaque
		cmpi.l	#24*4,d0
		bne.b	.query_fallback
; The 6/7 checkerboard painter alternates the low bit across both axes.
		move.w	(QueryY,a0),d0
		eor.w	d2,d0
		andi.w	#1,d0
		addq.w	#6,d0
		bra.b	.pen
.opaque	lsr.w	#2,d0
.pen		move.w	d0,(QueryPen,a0)
		bra.w	.cull
.query_fallback	bsr.w	_DuelQueryFallback
		bra.w	.duel_rows
