; Four native active projectile lists, ten memory slots in each pool. Save
; their poses before the world pass. Insertion replaces a reused slot's
; sample with the constructor's muzzle pose before its first movement.
EPIC_SHOT_CAPACITY = 40
EPIC_SHOT_BYTES = 64
EPIC_SHOT_BEFORE = 4
EPIC_SHOT_COPY = 24
EPIC_RETIRED_SHOT_BYTES = 36

EPIC_SHOT_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$178e2,a0
	cmpi.l	#$202c0000+\3+12,(a0)
	bne.w	.disabled
	cmpi.l	#$41ec2448+\4,4(a0)
	bne.w	.disabled
	movea.l	a1,a0
	adda.l	#\1,a0
	cmpi.l	#$4ce80007,(a0)
	bne.w	.disabled
	cmpi.w	#$0018,4(a0)
	bne.w	.disabled
	movea.l	a1,a0
	adda.l	#\2,a0
	cmpi.l	#$4e56fff8,(a0)+
	bne.w	.disabled
	cmpi.l	#$48e70014,(a0)+
	bne.w	.disabled
	lea	_epic_shot_insert(pc),a2
	move.l	a0,(a2)+
	lea	$58(a0),a0
	cmpi.l	#$2753fffc,(a0)+
	bne.w	.disabled
	cmpi.l	#$204b584b,(a0)+
	bne.w	.disabled
	cmpi.l	#$4a9066f4,(a0)
	bne.w	.disabled
	addq.l	#4,a0
	cmpi.l	#$535570ff,(a0)
	bne.w	.disabled
	move.l	a0,(a2)+
	move.l	a1,d0
	addi.l	#$12a4a+\5,d0
	move.l	d0,(a2)+
	move.w	#\3,(a2)
	ENDM

; The caller's A4 points at initialized flight globals. Clear the old
; table, then visit each native live list before controls and motion.
_epic_shot_sample
	movem.l	d0-d4/a0-a3,-(sp)
	move.w	_epic_shot_lists(pc),d0
	beq.s	.done
	lea	_epic_retired_shots(pc),a0
	lea	_epic_retired_shot_end(pc),a1
	move.l	a0,(a1)
	lea	(a4,d0.w),a3
	lea	_epic_shot_records(pc),a0
	lea	_epic_shot_end(pc),a2
	move.l	a0,(a2)
	moveq	#3,d4
.list
	moveq	#0,d3
	move.w	(a3),d3
	beq.s	.next_list
	cmpi.w	#10,d3
	bhi.s	.next_list
	movea.l	4(a3),a1
	cmpa.w	#0,a1
	beq.s	.next_list
	subq.w	#1,d3
.next_shot
	movea.l	(a1)+,a0
	cmpa.w	#0,a0
	beq.s	.next_list
	bsr.w	_epic_shot_record
	dbra	d3,.next_shot
.next_list
	addq.l	#8,a3
	dbra	d4,.list
.done
	movem.l	(sp)+,d0-d4/a0-a3
	rts

; Common native list insertion. Only the four audited live headers
; carry projectile pose history. Free pools use the same native routine.
_epic_shot_spawn
	movem.l	d0-d2/a0-a2,-(sp)
	bsr.s	_epic_shot_is_active_list
	bne.s	.native
	movea.l	a1,a0
	bsr.w	_epic_shot_record
.native
	movem.l	(sp)+,d0-d2/a0-a2
	link	a6,#-8
	movem.l	a3/a5,-(sp)
	move.l	_epic_shot_insert(pc),-(sp)
	rts

_epic_shot_is_active_list
	move.l	_epic_shot_end(pc),d0
	beq.s	.inactive
	move.l	a0,d0
	sub.l	a4,d0
	moveq	#0,d1
	move.w	_epic_shot_lists(pc),d1
	sub.l	d1,d0
	cmpi.l	#24,d0
	bhi.s	.inactive
	andi.w	#7,d0
	rts
.inactive
	moveq	#1,d0
	rts

; Enter only after the native removal matched a list item. Save the
; previous visible pose before the pool releases or reuses the record.
_epic_shot_retire
	movem.l	d0-d2/a0-a2,-(sp)
	movea.l	a5,a0
	bsr.s	_epic_shot_is_active_list
	bne.s	.native
	movea.l	-4(a3),a0
	bsr.w	_epic_shot_find
	beq.s	.native
	movea.l	_epic_retired_shot_end(pc),a1
	lea	_epic_retired_shot_limit(pc),a0
	cmpa.l	a0,a1
	bhs.s	.native
	move.l	EPIC_SHOT_COPY+12(a2),12(a1)
	move.w	EPIC_SHOT_COPY+16(a2),16(a1)
	move.l	EPIC_SHOT_BEFORE(a2),18(a1)
	move.l	EPIC_SHOT_BEFORE+4(a2),22(a1)
	move.l	EPIC_SHOT_BEFORE+8(a2),26(a1)
	move.l	EPIC_SHOT_BEFORE+12(a2),30(a1)
	move.w	EPIC_SHOT_BEFORE+16(a2),34(a1)
	lea	EPIC_RETIRED_SHOT_BYTES(a1),a1
	lea	_epic_retired_shot_end(pc),a0
	move.l	a1,(a0)
.native
	movem.l	(sp)+,d0-d2/a0-a2
.shift
	move.l	(a3),-4(a3)
	movea.l	a3,a0
	addq.w	#4,a3
	tst.l	(a0)
	bne.s	.shift
	move.l	_epic_shot_remove(pc),-(sp)
	rts

; Render a retired shot from the preceding sample until the impact
; boundary. Limit the combined live and retired lists to the original
; maximum number of native projection candidates.
_epic_shot_present_retired
	move.l	a0,-(sp)
	lea	_epic_cockpit_mode(pc),a1
	tst.b	(a1)
	bpl.s	.done
	move.w	_epic_actor_fraction(pc),d0
	cmp.w	_epic_actor_period(pc),d0
	bhs.s	.done
	lea	_epic_retired_shots(pc),a0
	move.l	_epic_retired_shot_end(pc),d1
	cmp.l	a0,d1
	bls.s	.done
	move.w	_epic_shot_lists(pc),d0
	lea	(a4,d0.w),a1
	moveq	#EPIC_SHOT_CAPACITY,d0
	sub.w	(a1),d0
	sub.w	8(a1),d0
	sub.w	16(a1),d0
	sub.w	24(a1),d0
	ble.s	.done
	lea	_epic_retired_shot_list(pc),a1
.entry
	cmp.l	a0,d1
	bls.s	.terminate
	move.l	a0,(a1)+
	lea	EPIC_RETIRED_SHOT_BYTES(a0),a0
	subq.w	#1,d0
	bne.s	.entry
.terminate
	clr.l	(a1)
	lea	_epic_retired_shot_list(pc),a1
	move.l	(a1),d1
	beq.s	.done
	move.l	a1,d0
	movea.l	(sp)+,a0
	movea.l	_epic_shot_walk(pc),a1
	jmp	(a1)
.done
	movea.l	(sp)+,a0
	rts

EPIC_SHOT_PRESENT:MACRO
\1
	move.l	a1,-(sp)
	lea	$2448+\2(a4),a0
	bsr.s	_epic_shot_present_retired
	movea.l	(sp)+,a1
	move.l	\3(a4),d0
	lea	$2448+\2(a4),a0
	rts
	ENDM
	EPIC_SHOT_PRESENT _epic_shot_first_list,0,$507a
	EPIC_SHOT_PRESENT _epic_md_shot_first_list,$1f8,$5276

; A0 is the native record. A2 receives the matching entry or the end.
; Only ordinary polygon records have a verified render-copy layout.
_epic_shot_record
	cmpi.b	#4,17(a0)
	bne.s	.done
	bsr.s	_epic_shot_find
	bne.s	.store
	move.l	a2,d0
	lea	_epic_shot_limit(pc),a2
	cmp.l	a2,d0
	bhs.s	.done
	lea	_epic_shot_end(pc),a2
	addi.l	#EPIC_SHOT_BYTES,d0
	move.l	d0,(a2)
	movea.l	d0,a2
	lea	-EPIC_SHOT_BYTES(a2),a2
.store
	move.l	a0,(a2)
	move.l	12(a0),EPIC_SHOT_COPY+12(a2)
	move.w	16(a0),EPIC_SHOT_COPY+16(a2)
	move.l	18(a0),EPIC_SHOT_BEFORE(a2)
	move.l	22(a0),EPIC_SHOT_BEFORE+4(a2)
	move.l	26(a0),EPIC_SHOT_BEFORE+8(a2)
	move.l	30(a0),EPIC_SHOT_BEFORE+12(a2)
	move.w	34(a0),EPIC_SHOT_BEFORE+16(a2)
.done
	rts

_epic_shot_find
	lea	_epic_shot_records(pc),a2
	move.l	_epic_shot_end(pc),d1
.scan
	cmp.l	a2,d1
	bls.s	.missing
	cmpa.l	(a2),a0
	beq.s	.found
	lea	EPIC_SHOT_BYTES(a2),a2
	bra.s	.scan
.found
	moveq	#1,d0
	rts
.missing
	moveq	#0,d0
	rts

; The list walker checks draw range before handing a record to the
; native projector. Substitute the same mixed pose for both operations.
_epic_shot_project
	move.l	a1,-(sp)
	lea	_epic_cockpit_mode(pc),a1
	tst.b	(a1)
	bpl.s	.native
	cmpi.b	#4,17(a0)
	bne.s	.native
	movem.l	d3-d5/a2-a3,-(sp)
	bsr.s	_epic_shot_find
	beq.s	.restore
	lea	EPIC_SHOT_COPY(a2),a3
	move.l	12(a0),12(a3)
	move.w	16(a0),16(a3)
	lea	18(a3),a3
	lea	EPIC_SHOT_BEFORE(a2),a2
	lea	18(a0),a1
	move.w	_epic_actor_fraction(pc),d0
	move.w	_epic_actor_period(pc),d1
	moveq	#2,d3
.angle
	move.w	(a1)+,d2
	sub.w	(a2),d2
	muls.w	d0,d2
	divs.w	d1,d2
	add.w	(a2)+,d2
	move.w	d2,(a3)+
	dbra	d3,.angle
	moveq	#2,d3
.position
	move.l	(a1)+,d2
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
	move.l	d2,(a3)+
	dbra	d3,.position
	lea	-36(a3),a0
	lea	_epic_shot_draws(pc),a1
	addq.l	#1,(a1)
.restore
	movem.l	(sp)+,d3-d5/a2-a3
.native
	movea.l	(sp)+,a1
	movem.l	24(a0),d0-d2
	rts

_epic_shot_insert
	dc.l	0
_epic_shot_remove
	dc.l	0
_epic_shot_walk
	dc.l	0
_epic_shot_lists
	dc.w	0
_epic_shot_draws
	dc.l	0
_epic_shot_end
	dc.l	0
_epic_retired_shot_end
	dc.l	0
