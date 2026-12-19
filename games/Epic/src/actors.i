; Grid actors unlink before motion and link again in their new cells. Save
; the old pose at the audited motion calls. Other unlinks retire the sample,
; so a slot reused between updates cannot inherit an earlier actor's pose.
EPIC_ACTOR_SIZE = 64
EPIC_ACTOR_COUNT = 64
EPIC_ACTOR_MODEL = 4
EPIC_ACTOR_FLAGS = 8
EPIC_ACTOR_OLD = 10
EPIC_ACTOR_COPY = 28

_epic_actor_reset
	lea	_epic_actor_end(pc),a0
	pea	_epic_actor_records(pc)
	move.l	(sp)+,(a0)
	rts

_epic_actor_unlink
	movem.l	d0-d2/a0-a2,-(sp)
	move.l	_epic_actor_end(pc),d0
	beq.s	.resume
	bsr.w	_epic_actor_find
	move.l	24(sp),d1
	lea	_epic_actor_move_returns(pc),a2
	moveq	#3,d2
.caller
	cmp.l	(a2)+,d1
	beq.s	.move
	dbra	d2,.caller
	tst.l	d0
	beq.s	.camera
	clr.l	(a1)
.camera
	lea	_epic_external_source(pc),a1
	cmpa.l	2(a1),a0
	bne.s	.resume
	lea	_epic_cockpit_history(pc),a1
	clr.b	(a1)                   ; a later occupant may reuse this camera source
	bra.s	.resume
.move
	tst.l	d0
	bne.s	.resume                 ; keep the first sample if moved twice
	lea	_epic_actor_limit(pc),a2
	cmpa.l	a2,a1
	bhs.s	.resume
	moveq	#$7c,d0
	and.b	17(a0),d0
	cmpi.b	#8,d0                  ; ordinary polygon callbacks
	bhi.s	.resume
	move.l	a0,(a1)
	move.l	12(a0),EPIC_ACTOR_MODEL(a1)
	move.w	16(a0),EPIC_ACTOR_FLAGS(a1)
	lea	EPIC_ACTOR_SIZE(a1),a2
	lea	_epic_actor_end(pc),a1
	move.l	a2,(a1)
	lea	EPIC_ACTOR_OLD-EPIC_ACTOR_SIZE(a2),a1
	lea	18(a0),a0
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.w	(a0),(a1)
.resume
	movem.l	(sp)+,d0-d2/a0-a2
	link	a6,#-12
	movem.l	a3/a5,-(sp)
	movea.l	_epic_actor_unlink_resume(pc),a3
	jmp	(a3)

; A0 is the native record. Return the matching slot in A1, or the next
; append position. D0 indicates a match. The table is owned by the tick.
_epic_actor_find
	lea	_epic_actor_records(pc),a1
	movea.l	_epic_actor_end(pc),a2
.next
	cmpa.l	a2,a1
	bhs.s	.missing
	cmpa.l	(a1),a0
	beq.s	.found
	lea	EPIC_ACTOR_SIZE(a1),a1
	bra.s	.next
.missing
	moveq	#0,d0
	rts
.found
	moveq	#1,d0
	rts

; Reuse native projection and sorting. Queue a private record for a mixed
; actor and restore A1 before the native grid walker follows its next link.
_epic_actor_project
	move.l	a0,-(sp)
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bpl.w	.native
	movea.l	_epic_actor_grid_operand(pc),a0
	movea.l	(a0),a0
	cmpa.l	_epic_actor_dynamic_grid(pc),a0
	bne.w	.native
	movem.l	d0-d7/a1-a3,-(sp)
	movea.l	a1,a0
	bsr.s	_epic_actor_find
	tst.l	d0
	beq.w	.restore
	move.l	12(a0),d0
	cmp.l	EPIC_ACTOR_MODEL(a1),d0
	bne.w	.restore
	move.w	16(a0),d0
	cmp.w	EPIC_ACTOR_FLAGS(a1),d0
	bne.w	.restore
	tst.b	44(a0)
	bmi.w	.restore
	movea.l	a0,a3
	lea	EPIC_ACTOR_OLD(a1),a2
	lea	EPIC_ACTOR_COPY(a1),a0
	move.l	12(a3),12(a0)
	move.w	16(a3),16(a0)
	lea	18(a3),a3
	lea	18(a0),a1
	move.w	_epic_actor_fraction(pc),d0
	move.w	_epic_actor_period(pc),d1
	moveq	#2,d5
.angle
	move.w	(a3)+,d2
	sub.w	(a2),d2
	muls.w	d0,d2
	divs.w	d1,d2
	add.w	(a2)+,d2
	move.w	d2,(a1)+
	dbra	d5,.angle
	moveq	#2,d5
.position
	move.l	(a3)+,d2
	sub.l	(a2),d2
	bvs.s	.restore
	cmpi.l	#4096,d2
	bgt.s	.restore
	cmpi.l	#-4096,d2
	blt.s	.restore
	muls.w	d0,d2
	divs.w	d1,d2
	ext.l	d2
	add.l	(a2)+,d2
	move.l	d2,(a1)+
	dbra	d5,.position
	movem.l	(sp)+,d0-d7/a1-a3
	move.l	a1,-(sp)
	movea.l	a0,a1
	movem.l	24(a1),d0-d2
	movea.l	_epic_effect_projector(pc),a2
	addq.l	#4,a2
	jsr	(a2)
	lea	_epic_actor_blends(pc),a0
	addq.l	#1,(a0)
	movea.l	(sp)+,a1
	movea.l	(sp)+,a0
	rts
.restore
	movem.l	(sp)+,d0-d7/a1-a3
.native
	movea.l	(sp)+,a0
	movea.l	_epic_effect_projector(pc),a2
	addq.l	#4,a2
	jmp	(a2)

_epic_actor_unlink_resume
	dc.l	0
_epic_actor_move_returns
	dcb.l	4,0
_epic_actor_grid_operand
	dc.l	0
_epic_actor_dynamic_grid
	dc.l	0
_epic_actor_fraction
	dc.w	0
_epic_actor_period
	dc.w	1
_epic_actor_blends
	dc.l	0
_epic_actor_end
	dc.l	0
