; The native ring has ten 38-byte entries. Keep its original walker on the
; tick, and capture the exact entries and post-increment ages it would draw.
EPIC_EFFECT_SIZE = 38
EPIC_EFFECT_CAPACITY = 10

_epic_effects_dispatch
	movem.l	d2-d7/a2-a6,-(sp)
	lea	_epic_cockpit_mode(pc),a2
	tst.b	(a2)
	bmi.s	.present
	movea.l	_epic_effect_walker(pc),a2
	movea.l	a2,a1
	suba.w	#$d8,a1                ; native first-live pointer at entry - $d8
	movea.l	(a1),a1
	addq.l	#8,a2
	jmp	(a2)
.present
	lea	_epic_effect_copies(pc),a5
	movea.l	_epic_effect_end(pc),a3
	cmpa.w	#0,a3
	beq.s	.done
	move.w	_epic_actor_fraction(pc),d0
	cmp.w	_epic_actor_period(pc),d0
	bhs.s	.project
	move.l	_epic_effect_previous_end(pc),d0
	beq.s	.project
	movea.l	d0,a3
	lea	_epic_effect_previous(pc),a5
.project
	movea.l	_epic_effect_projector(pc),a6
.next
	cmpa.l	a3,a5
	beq.s	.done
	movea.l	a5,a1
	movem.l	24(a1),d0-d2
	jsr	(a6)
	lea	EPIC_EFFECT_SIZE(a5),a5
	bra.s	.next
.done
	movem.l	(sp)+,d2-d7/a2-a6
	rts

; The walker calls this just before aging and possibly retiring the effect.
; Its ordinary path uses the original projection routine and candidate list.
_epic_effect_project
	lea	_epic_cockpit_mode(pc),a2
	tst.b	(a2)
	bne.s	.capture
	movea.l	_epic_effect_projector(pc),a2
	jmp	(a2)
.capture
	movea.l	_epic_effect_end(pc),a0
	lea	_epic_effect_limit(pc),a2
	cmpa.l	a2,a0
	bhs.s	.done
	move.b	17(a1),17(a0)
	movem.l	d0-d2,24(a0)
	move.w	36(a1),36(a0)
	addq.w	#1,36(a0)
	lea	EPIC_EFFECT_SIZE(a0),a2
	lea	_epic_effect_end(pc),a0
	move.l	a2,(a0)
.done
	rts

; Presentation is one tick behind the committed camera. Preserve the
; effect list at that same boundary, so a newly retired shot and its
; explosion switch together. An empty previous list is a valid sample.
_epic_effect_begin
	lea	_epic_effect_end(pc),a0
	lea	_epic_effect_copies(pc),a1
	move.l	(a0),d0
	move.l	a1,(a0)
	lea	_epic_effect_previous_end(pc),a0
	clr.l	(a0)
	tst.l	d0
	beq.s	.ready
	sub.l	a1,d0
	lea	_epic_effect_previous(pc),a0
	bra.s	.remaining
.copy
	move.w	(a1)+,(a0)+
.remaining
	subq.w	#2,d0
	bpl.s	.copy
	lea	_epic_effect_previous_end(pc),a1
	move.l	a0,(a1)
.ready
	rts

_epic_effect_end
	dc.l	0
_epic_effect_previous_end
	dc.l	0
_epic_effect_copies
	dcb.b	EPIC_EFFECT_SIZE*EPIC_EFFECT_CAPACITY,0
_epic_effect_limit
_epic_effect_previous
	dcb.b	EPIC_EFFECT_SIZE*EPIC_EFFECT_CAPACITY,0
