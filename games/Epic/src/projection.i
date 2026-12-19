; The projector writes three transformed coordinates into each game record,
; including rejected objects. Target tracking reads those values on a tick.
; Preserve them across an independent draw, with reverse restoration when
; more than one native pass projects the same record.
EPIC_PROJECT_SAVE_BYTES = 16
EPIC_PROJECT_SAVE_COUNT = 512

_epic_projection_write
	move.l	a0,-(sp)
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bpl.s	.emit
	movem.l	d0-d2/a2,-(sp)
	lea	_epic_projection_end(pc),a0
	movea.l	(a0),a2
	lea	_epic_projection_limit(pc),a0
	cmpa.l	a0,a2
	bhs.s	.full
	move.l	a1,(a2)+
	movem.l	(a1),d0-d2
	movem.l	d0-d2,(a2)
	lea	_epic_projection_end(pc),a0
	lea	12(a2),a2
	move.l	a2,(a0)
	movem.l	(sp)+,d0-d2/a2
.emit
	movea.l	(sp)+,a0
	movem.l	d3/d6-d7,(a1)
	swap	d7
	rts
.full
	; Bound renderer scratch even when more records reach the projector
	; than the native queue can display. Drop the additional projection.
	lea	_epic_projection_overflows(pc),a0
	addq.l	#1,(a0)
	movea.l	_epic_effect_projector(pc),a0
	adda.w	#$d2,a0                ; projector's native empty return
	move.l	a0,20(sp)
	movem.l	(sp)+,d0-d2/a2
	movea.l	(sp)+,a0
	rts

_epic_restore_projection
	lea	_epic_projection_saves(pc),a0
	movea.l	_epic_projection_end(pc),a1
.next
	cmpa.l	a0,a1
	beq.s	.done
	lea	-EPIC_PROJECT_SAVE_BYTES(a1),a1
	movea.l	(a1),a2
	movem.l	4(a1),d0-d2
	movem.l	d0-d2,(a2)
	bra.s	.next
.done
	rts

_epic_projection_overflows
	dc.l	0
_epic_projection_end
	dc.l	0
