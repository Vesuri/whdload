; During a held crosshair update the native callback reads the aim pen,
; marks it with pen 15, paints the target and tests whether it covered the
; mark. Use the clipped polygon spans to compute the second pen directly.
DuelShapeCall	= GAME_OVERLAY+$a0a6
DuelPenCall	= GAME_OVERLAY+$a0be
DuelPenRead	= GAME_OVERLAY+$2224
DuelArenaCall	= GAME_OVERLAY+$645e
DuelArenaRead	= GAME_OVERLAY+$a084
DuelArenaEntry	= GAME_OVERLAY+$48fe6
DuelTargetEntry	= GAME_OVERLAY+$1f424
DuelArenaCamera	= GAME_OVERLAY+$146e
DuelArenaMatrix	= RENDERER+$58
DuelArenaFill	= GAME_OVERLAY+$5aaa
DuelArenaPlaneBytes = (DuelAimLastY+1)*40
DuelOpponentEffect = GAME_OVERLAY+$1f462
DuelPlayerEffect = GAME_OVERLAY+$aa30
DuelCaptureAim	= GAME_OVERLAY+$a064
DuelProbeAim	= GAME_OVERLAY+$a10e
DuelShapeCode	= RENDERER+$1232
DuelCommands	= RENDERER+$2086
DuelNearCommands = RENDERER+$25a0

QueryState	= 0
QueryX		= 2
QueryY		= 4
QueryPen	= 6
DuelQueryStart	= 1
DuelQuerySpans	= 2

_duel_query	dcb.w	4,0
_duel_aim	dc.l	0

; Use the field at the start of the world update for combat. A render
; can span another VBL that advances the live cursor.
_PatchDuelAim
		cmpi.l	#DuelSwap,(SceneOriginal,a3)
		bne.b	.done
		lea	(DuelCaptureAim).l,a0
		cmpi.w	#$33f9,(a0)
		bne.b	.done
		cmpi.l	#DuelAimX,(2,a0)
		bne.b	.done
		cmpi.l	#DuelProbeAim,(6,a0)
		bne.b	.done
		cmpi.w	#$33f9,(10,a0)
		bne.b	.done
		cmpi.l	#DuelAimY,(12,a0)
		bne.b	.done
		cmpi.l	#DuelProbeAim+2,(16,a0)
		bne.b	.done
		lea	(_duel_aim,pc),a1
		move.l	a1,(2,a0)
		addq.l	#2,a1
		move.l	a1,(12,a0)
.done		rts

_CheckDuelQuery
		cmpi.l	#$24790007,(DuelShapeCall).l
		bne.w	.unknown
		cmpi.l	#$90504e92,(DuelShapeCall+4).l
		bne.w	.unknown
		cmpi.w	#$4eb9,(DuelPenCall).l
		bne.b	.unknown
		cmpi.l	#DuelPenRead,(DuelPenCall+2).l
		bne.b	.unknown
		cmpi.l	#$4eb90007,(DuelArenaCall).l
		bne.b	.unknown
		cmpi.w	#$902c,(DuelArenaCall+4).l
		bne.b	.unknown
		cmpi.w	#$4eb9,(DuelArenaRead).l
		bne.b	.unknown
		cmpi.l	#DuelPenRead,(DuelArenaRead+2).l
		bne.b	.unknown
		cmpi.l	#$207800c0,(DuelPenRead).l
		bne.b	.unknown
		lea	(DuelCommands).l,a2
		lea	(_DuelShapeCommand,pc),a0
		bsr.b	.check_dispatch
		beq.b	.unknown
		lea	(DuelNearCommands).l,a2
		lea	(_DuelNearCommand,pc),a0
.check_dispatch
		cmpi.w	#$4ef9,(a2)
		beq.b	.installed
		cmpi.l	#$30184efb,(a2)
		bne.b	.unknown
		cmpi.w	#$00fc,(4,a2)
		bne.b	.unknown
.valid		moveq	#1,d0
		rts
.installed	cmpa.l	(2,a2),a0
		beq.b	.valid
.unknown	moveq	#0,d0
		rts

_PatchDuelQuery
		lea	(_duel_query,pc),a0
		clr.w	(QueryState,a0)
		lea	(_duel_arena,pc),a0
		clr.l	(a0)
		pea	(_DuelArenaRaster,pc)
		move.l	(sp)+,(DuelArenaCall+2).l
		pea	(_DuelReadArenaPen,pc)
		move.l	(sp)+,(DuelArenaRead+2).l
		move.w	#$4eb9,(DuelShapeCall).l
		pea	(_DuelQueryTarget,pc)
		move.l	(sp)+,(DuelShapeCall+2).l
		move.w	#$4e71,(DuelShapeCall+6).l
		pea	(_DuelQueryAfter,pc)
		move.l	(sp)+,(DuelPenCall+2).l
		move.w	#$4ef9,(DuelCommands).l
		pea	(_DuelShapeCommand,pc)
		move.l	(sp)+,(DuelCommands+2).l
		move.w	#$4ef9,(DuelNearCommands).l
		pea	(_DuelNearCommand,pc)
		move.l	(sp)+,(DuelNearCommands+2).l
		rts

; The first cropped batch contains one arena model, over the same clear
; pattern each pass. Save its completed pen map for a matching camera
; and model. Effects can paint before the target callback, so those
; updates keep the ordinary background raster.
ArenaValid	= 0
ArenaUsed	= 2
ArenaCamera	= 4
ArenaMatrix	= ArenaCamera+24
ArenaEntry	= ArenaMatrix+26	; clip bounds, viewport center and camera matrix
ArenaFill	= ArenaEntry+36
ArenaKeySize	= ArenaFill+40
_duel_arena	dcb.b	ArenaKeySize,0
_duel_arena_key	dcb.b	ArenaKeySize,0

_DuelArenaRaster
		move.w	sr,-(sp)
		movem.l	d0-d2/a0-a2,-(sp)
		lea	(_duel_arena,pc),a0
		clr.w	(ArenaUsed,a0)
		tst.b	(DuelExternalView).l
		bne.w	.native
		tst.b	(DuelFullViewport).l
		bne.w	.native
		tst.w	(DuelOpponentEffect).l
		bne.w	.native
		tst.w	(DuelPlayerEffect).l
		bne.w	.native
		move.l	(_expmem,pc),d0
		cmpi.l	#$200000,d0
		blo.w	.native
		cmpi.l	#DuelArenaEntry,(CORRIDOR_LISTS).l
		bne.w	.native
		tst.l	(DuelArenaEntry+2).l
		bne.w	.native
		tst.l	(DuelArenaEntry+6).l
		bne.w	.native
		tst.l	(CORRIDOR_LISTS+4).l
		bne.w	.native
		lea	(_duel_arena_key,pc),a2
		lea	(ArenaCamera,a2),a2
		lea	(DuelArenaCamera).l,a1
		moveq	#24/2-1,d0
		bsr.w	.copy_key
		lea	(DuelArenaMatrix).l,a1
		moveq	#26/2-1,d0
		bsr.w	.copy_key
		lea	(DuelArenaEntry+10).l,a1
		moveq	#36/2-1,d0
		bsr.w	.copy_key
		lea	(DuelArenaFill).l,a1
		moveq	#40/2-1,d0
		bsr.w	.copy_key
		tst.w	(ArenaValid,a0)
		beq.b	.save
		lea	(ArenaCamera,a0),a1
		lea	(_duel_arena_key+ArenaCamera,pc),a2
		moveq	#(ArenaKeySize-ArenaCamera)/2-1,d0
.compare	move.w	(a1)+,d1
		cmp.w	(a2)+,d1
		dbne	d0,.compare
		bne.b	.save
		lea	(_arcade_state,pc),a1
		btst	#0,(ArcadeSteps+3,a1)
		bne.b	.native
		st	(ArenaUsed,a0)
		addq.l	#1,(ArcadeSkipped,a1)
		movem.l	(sp)+,d0-d2/a0-a2
		move.w	(sp)+,sr
		rts
.save		clr.w	(ArenaValid,a0)
		lea	(ArenaCamera,a0),a2
		lea	(_duel_arena_key+ArenaCamera,pc),a1
		moveq	#(ArenaKeySize-ArenaCamera)/2-1,d0
		bsr.b	.copy_key
		movem.l	(sp)+,d0-d2/a0-a2
		move.w	(sp)+,sr
		bsr.w	_ArcadeRaster
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a2,-(sp)
		bsr.w	_CorridorBlitter
		move.l	($c0).w,a0
		move.l	(_expmem,pc),a1
		bsr.b	_DuelCopyArenaPlanes
		lea	(_duel_arena,pc),a0
		st	(ArenaValid,a0)
		movem.l	(sp)+,d0-d7/a0-a2
		move.w	(sp)+,sr
		rts
.native		movem.l	(sp)+,d0-d2/a0-a2
		move.w	(sp)+,sr
		bra.w	_ArcadeRaster
.copy_key	move.w	(a1)+,(a2)+
		dbf	d0,.copy_key
		rts

_DuelCopyArenaPlanes
		move.w	#3,-(sp)
.plane		move.w	#DuelArenaPlaneBytes/32-1,d7
.block		movem.l	(a0)+,d0-d6/a2
		movem.l	d0-d6/a2,(a1)
		lea	(32,a1),a1
		dbf	d7,.block
		lea	(8000-DuelArenaPlaneBytes,a0),a0
		lea	(8000-DuelArenaPlaneBytes,a1),a1
		subq.w	#1,(sp)
		bpl.b	.plane
		addq.l	#2,sp
		rts

; The target can read the arena map directly if it is the first object
; drawn. When another model paints first, put the arena in the native
; back buffer so that its paint can change the pen before the read.
_DuelPrepareArenaPens
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_duel_arena,pc),a0
		tst.w	(ArenaUsed,a0)
		beq.b	.done
		move.l	(CORRIDOR_LISTS).l,a0
		cmpa.w	#0,a0
		beq.b	.materialize
.left		tst.l	(6,a0)
		beq.b	.first
		move.l	(6,a0),a0
		bra.b	.left
.first		cmpa.l	#DuelTargetEntry,a0
		beq.b	.done
.materialize	lea	(_duel_arena,pc),a0
		clr.w	(ArenaUsed,a0)
		movem.l	d0-d7/a1-a2,-(sp)
		bsr.w	_CorridorBlitter
		move.l	(_expmem,pc),a0
		move.l	($c0).w,a1
		bsr.b	_DuelCopyArenaPlanes
		movem.l	(sp)+,d0-d7/a1-a2
.done		move.l	(sp)+,a0
		move.w	(sp)+,sr
		rts

_DuelReadArenaPen
		lea	(_duel_arena,pc),a0
		tst.w	(ArenaUsed,a0)
		beq.b	.native
		clr.w	(ArenaUsed,a0)
		tst.b	(DuelFullViewport).l
		bne.b	.native
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadeArenaReuses,a0)
		move.l	(_expmem,pc),a0
		jmp	(DuelPenRead+4).l
.native		jmp	(DuelPenRead).l

_DuelQueryTarget
		move.l	(RENDERER+$50).l,a2	; displaced shape call
		move.w	sr,-(sp)
		movem.l	d0/a0-a1,-(sp)
		lea	(_duel_query,pc),a1
		clr.w	(QueryState,a1)
		move.w	(_duel_scan,pc),d0
		beq.b	.draw
		cmpa.l	#DuelShapeCode,a2
		bne.b	.draw
		move.w	(DuelProbeAim).l,d0
		cmpi.w	#319,d0
		bhi.b	.draw
		move.w	d0,(QueryX,a1)
		move.w	(DuelProbeAim+2).l,d0
		cmpi.w	#DuelAimLastY,d0
		bhi.b	.draw
		move.w	d0,(QueryY,a1)
		move.w	#15,(QueryPen,a1)
		move.w	#DuelQueryStart,(QueryState,a1)
.draw		movem.l	(sp)+,d0/a0-a1
		move.w	(sp)+,sr
		jmp	(a2)

; These commands set up geometry, submit an opaque triangle or quad,
; or return from the model. Fall back before any other primitive runs.
_DuelShapeCommand
		clr.l	-(sp)
		move.w	(a0)+,d0
		move.w	sr,-(sp)
		move.l	a2,-(sp)
		lea	(_duel_query,pc),a2
		tst.w	(QueryState,a2)
		beq.b	.dispatch
		cmpi.w	#$4b2,d0
		beq.b	.query
		cmpi.w	#$3ae,d0
		beq.b	.query
		cmpi.w	#$3e2,d0
		beq.b	.query
		cmpi.w	#$3a,d0
		beq.b	.query
		bsr.b	_DuelQueryFallback
		bra.b	.dispatch
.query		move.w	#DuelQuerySpans,(QueryState,a2)
.dispatch	lea	(DuelCommands).l,a2
_DuelResumeCommand
		lea	(a2,d0.w),a2
		move.l	a2,(6,sp)
		move.l	(sp)+,a2
		move.w	(sp)+,sr
		rts

_DuelNearCommand
		clr.l	-(sp)
		move.w	(a0)+,d0
		move.w	sr,-(sp)
		move.l	a2,-(sp)
		bsr.b	_DuelQueryFallback
		lea	(DuelNearCommands).l,a2
		bra.b	_DuelResumeCommand

; An unsupported painter can still use the native bitmap. Write back
; the one pen affected by earlier commands before handing it over.
_DuelQueryFallback
		movem.l	d0-d2/a0-a1,-(sp)
		lea	(_duel_query,pc),a1
		move.w	(QueryState,a1),d0
		beq.b	.done
		clr.w	(QueryState,a1)
		cmpi.w	#DuelQuerySpans,d0
		bne.b	.count
		move.w	(QueryX,a1),d0
		move.w	(QueryY,a1),d1
		bsr.b	_DuelPenAddress
		move.w	(QueryPen,a1),d0
		moveq	#3,d2
.plane		lsr.w	#1,d0
		bcc.b	.clear
		bset	d1,(a0)
		bra.b	.next
.clear		bclr	d1,(a0)
.next		lea	(8000,a0),a0
		dbf	d2,.plane
.count		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePenFallback,a0)
.done		movem.l	(sp)+,d0-d2/a0-a1
		rts

_DuelQueryAfter
		move.l	a1,-(sp)
		lea	(_duel_query,pc),a1
		cmpi.w	#DuelQuerySpans,(QueryState,a1)
		bne.b	.native
		clr.w	(QueryState,a1)
		lea	(_arcade_state,pc),a0
		addq.l	#1,(ArcadePenQueries,a0)
		bsr.b	_DuelPenAddress
		moveq	#0,d0
		move.w	(QueryPen,a1),d0
		move.l	(sp)+,a1
		rts
.native		clr.w	(QueryState,a1)
		move.l	(sp)+,a1
		jmp	(DuelPenRead).l

; Match the register outputs of the native pen reader's address setup.
_DuelPenAddress
		move.l	($c0).w,a0
		lsl.w	#3,d1
		move.w	d1,d2
		lsl.w	#2,d1
		add.w	d2,d1
		adda.w	d1,a0
		move.w	d0,d1
		not.w	d1
		andi.w	#7,d1
		lsr.w	#3,d0
		adda.w	d0,a0
		rts
