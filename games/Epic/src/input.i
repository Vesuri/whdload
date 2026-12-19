; The native IRQ still owns $148 and the held-key table. The flight command
; readers use one private release per tick so IRQs cannot replace it halfway
; through dispatch. Outside flight, the original latch remains available.
EPIC_INPUT_SLOTS = 16
EPIC_INPUT_ENTRY = 8

EPIC_INPUT_CHECK:MACRO
	move.l	#\1,d0
	lea	(a1,d0.l),a0
	cmpi.l	#\2,(a0)
	bne.w	_epic_no_timing
	cmpi.w	#\3,4(a0)
	bne.w	_epic_no_timing
	ENDM

EPIC_INPUT_INSTALL:MACRO
\1
	EPIC_INPUT_CHECK \2,$13c20000,$0148
	IFNE \3
	EPIC_INPUT_CHECK \3,$307c0148,$4a10
	ENDC
	EPIC_INPUT_CHECK \4,$307c0148,$4a10
	EPIC_INPUT_CHECK \5,$327c0148,$4a11
	EPIC_INPUT_CHECK \6,$307c0148,$1950
	cmpi.w	#\8,6(a0)
	bne.w	_epic_no_timing
	EPIC_INPUT_CHECK \7,$2f07307c,$0148
	lea	\1_patches(pc),a0
	lea	_epic_input_enabled(pc),a2
	st	(a2)
	bra.w	_epic_install_timing

\1_patches
	PL_START
	PL_PS	\2,_epic_input_release
	IFNE \3
	PL_PS	\3,_epic_input_test_a0
	ENDC
	PL_PS	\4,_epic_input_test_a0
	PL_PS	\5,_epic_input_test_a1
	PL_PSS	\6,\9,2
	PL_PS	\7,_epic_input_pause
	PL_END
	ENDM

	EPIC_INPUT_INSTALL _epic_install_v2_input,$6080,$15e7c,$15e9a,$15faa,$16000,$1641e,$2192,_epic_input_last
	EPIC_INPUT_INSTALL _epic_install_hd_input,$6fec,$16fd2,$16ff0,$17100,$17156,$17574,$2192,_epic_input_last
	EPIC_INPUT_INSTALL _epic_install_md_input,$607c,0,$13e8a,$13f9a,$13ff0,$1440e,$238a,_epic_md_input_last

; A0 points to the live game clock at mission start.
_epic_input_begin
	move.b	_epic_input_enabled(pc),d0
	beq.s	.done
	move.l	a1,-(sp)
	lea	_epic_input_source(pc),a1
	clr.l	_epic_input_produced-_epic_input_source(a1)
	clr.l	_epic_input_dropped-_epic_input_source(a1)
	clr.l	_epic_flight_late-_epic_input_source(a1)
	clr.l	_epic_flight_rebases-_epic_input_source(a1)
	bsr.w	_epic_pointer_reset
	move.l	a0,(a1)
	movea.l	(sp)+,a1
.done
	rts

; This ISR instruction is followed by a LEA and CLR that replace its
; condition codes. Preserve the native latch and all other IRQ registers.
_epic_input_release
	move.b	d2,$148.w
	tst.b	d2
	beq.s	.done
	lea	_epic_input_paused(pc),a0
	tst.b	(a0)
	bne.s	.done
	movea.l	_epic_input_source(pc),a0
	cmpa.w	#0,a0
	beq.s	.done
	movem.l	d0-d1/a1,-(sp)
	move.l	(a0),d1
	lea	_epic_input_produced(pc),a0
	moveq	#0,d0
	move.b	(a0),d0
	addq.b	#1,d0
	andi.b	#EPIC_INPUT_SLOTS-1,d0
	cmp.b	1(a0),d0
	beq.s	.full
	lea	_epic_input_queue(pc),a1
	move.l	d1,-(sp)
	moveq	#0,d1
	move.b	(a0),d1
	lsl.w	#3,d1
	move.l	(sp)+,(a1,d1.w)
	lea	(a1,d1.w),a1
	move.b	d2,4(a1)
	move.b	d0,(a0)
	bra.s	.restore
.full
	addq.l	#1,_epic_input_dropped-_epic_input_produced(a0)
.restore
	movem.l	(sp)+,d0-d1/a1
.done
	rts

_epic_input_test_a0
	lea	_epic_input_key(pc),a0
	tst.l	_epic_input_source-_epic_input_key(a0)
	bne.s	.ready
	movea.w	#$148,a0
.ready
	tst.b	(a0)
	rts

_epic_input_test_a1
	lea	_epic_input_key(pc),a1
	tst.l	_epic_input_source-_epic_input_key(a1)
	bne.s	.ready
	movea.w	#$148,a1
.ready
	tst.b	(a1)
	rts

; Consume releases only through the field selected by the scheduler.
_epic_input_sample
	bsr.w	_epic_pointer_sample
	movem.l	d0-d1/a0-a1,-(sp)
	lea	_epic_input_produced(pc),a0
	tst.l	_epic_input_source-_epic_input_produced(a0)
	beq.s	.restore
	clr.b	_epic_input_key-_epic_input_produced(a0)
	moveq	#0,d0
	move.b	1(a0),d0
	cmp.b	(a0),d0
	beq.s	.restore
	lea	_epic_input_queue(pc),a1
	lsl.w	#3,d0
	lea	(a1,d0.w),a1
	move.l	_epic_input_field(pc),d1
	sub.l	(a1),d1
	bmi.s	.restore
	move.b	4(a1),d1
	move.b	d1,_epic_input_key-_epic_input_produced(a0)
	cmp.b	$148.w,d1
	bne.s	.pop
	clr.b	$148.w                  ; this release has had its flight dispatch
.pop
	lsr.w	#3,d0
	addq.b	#1,d0
	andi.b	#EPIC_INPUT_SLOTS-1,d0
	move.b	d0,1(a0)
.restore
	movem.l	(sp)+,d0-d1/a0-a1
	rts

EPIC_INPUT_LAST:MACRO
\1
	bsr.w	_epic_input_test_a0
	move.b	(a0),\2(a4)
	rts
	ENDM
	EPIC_INPUT_LAST _epic_input_last,$2192
	EPIC_INPUT_LAST _epic_md_input_last,$238a

; The native pause loop still sees fresh releases through $148. Its entry
; has no internal callers into the replaced instructions.
_epic_input_pause
	movea.l	(sp)+,a0
	move.l	d7,-(sp)
	move.l	a0,-(sp)
	lea	_epic_input_paused(pc),a0
	st	(a0)
	clr.b	_epic_input_key-_epic_input_paused(a0)
	movea.w	#$148,a0
	rts

; A0 = schedule, A1 = native field clock. Pause restores the native
; mission clock and starts a fresh cadence and a fresh input history.
_epic_flight_resume
	move.l	a2,-(sp)
	lea	_epic_input_produced(pc),a2
	tst.b	_epic_input_paused-_epic_input_produced(a2)
	beq.s	.done
	move.l	(a1),(a0)
	clr.w	4(a0)
	clr.l	(a2)
	bsr.w	_epic_pointer_reset
	addq.l	#1,_epic_flight_rebases-_epic_input_produced(a2)
	lea	_epic_cockpit_mode(pc),a2
	clr.w	(a2)
.done
	movea.l	(sp)+,a2
	rts

; Keep overdue ticks pending. Each completed pass returns through the
; scheduler, so the live field clock and input are checked before the
; next pass even when several ticks are overdue.
_epic_wait_flight
	move.l	_epic_input_source(pc),d0
	beq.w	_epic_wait_deadline
	move.l	a2,-(sp)
	move.l	(a0),d3
	add.l	d1,d3
.wait
	move.l	(a1),d0
	sub.l	d3,d0
	bpl.s	.due
	cmpi.l	#-1,d0
	bne.s	.before
	; Presentation leaves a pending swap only when it owns the deadline.
	lea	_epic_cockpit_swap_pending(pc),a2
	tst.b	(a2)
	bne.s	.early
.before
	neg.l	d0
	cmp.l	d1,d0
	bls.s	.wait
	move.l	(a1),d3
	clr.w	4(a0)
	lea	_epic_input_produced(pc),a2
	move.b	(a2),1(a2)
	bsr.w	_epic_pointer_reset
	lea	_epic_flight_rebases(pc),a2
	bra.s	.count
.due
	tst.l	d0
	beq.s	.commit
	lea	_epic_flight_late(pc),a2
.count
	addq.l	#1,(a2)
.commit
	move.l	d3,d0
	bra.s	.sample
_epic_flight_early = *
.early
	move.l	d3,d0
	subq.l	#1,d0
.sample
	lea	_epic_input_field(pc),a2
	move.l	d0,(a2)
	move.l	d3,(a0)
	movea.l	(sp)+,a2
	rts

_epic_input_enabled
	dc.b	0
	dc.b	0
_epic_input_source
	dc.l	0
_epic_input_field
	dc.l	0
_epic_input_produced
	dc.b	0
_epic_input_consumed
	dc.b	0
_epic_input_paused
	dc.b	0
_epic_input_key
	dc.b	0
_epic_input_dropped
	dc.l	0
_epic_flight_late
	dc.l	0
_epic_flight_rebases
	dc.l	0
_epic_input_queue
	dcb.b	EPIC_INPUT_SLOTS*EPIC_INPUT_ENTRY,0
