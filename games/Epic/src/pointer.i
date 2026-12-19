; The VBlank handler integrates JOY0's wrapped counters into bounded axes.
; Save those outputs by field. Each tick gets the native axes at its
; input cutoff and the buttons observed down since its preceding sample.
EPIC_POINTER_FIELDS = 32

EPIC_POINTER_INSTALL:MACRO
\1
	move.b	_epic_input_enabled(pc),d0
	beq.w	_epic_no_timing
	EPIC_CHECK_ABS \2,$1039,\3
	EPIC_INPUT_CHECK \4,$307c0142,$303c
	cmpi.w	#$fe00,6(a0)
	bne.w	_epic_no_timing
	EPIC_INPUT_CHECK \5,$327c0144,$303c
	cmpi.w	#$fe00,6(a0)
	bne.w	_epic_no_timing
	EPIC_INPUT_CHECK \6,$307c0140,$4a10
	EPIC_INPUT_CHECK \7,$307c0141,$4a10
	lea	\1_patches(pc),a0
	bra.w	_epic_install_timing

\1_patches
	PL_START
	PL_PS	\2,\1_capture
	PL_PSS	\4,_epic_pointer_x,2
	PL_PSS	\5,_epic_pointer_y,2
	PL_PS	\6,_epic_pointer_primary
	PL_PS	\7,_epic_pointer_secondary
	PL_END

\1_capture
	bsr.w	_epic_pointer_capture
	move.l	a0,-(sp)
	movea.l	4(sp),a0
	move.b	\3-\2-6(a0),d0
	movea.l	(sp)+,a0
	rts
	ENDM

	EPIC_POINTER_INSTALL _epic_install_v2_pointer,$5f68,$60ee,$1646e,$1647e,$164c6,$164b0
	EPIC_POINTER_INSTALL _epic_install_hd_pointer,$6ee2,$705a,$175c4,$175d4,$1761c,$17606
	EPIC_POINTER_INSTALL _epic_install_md_pointer,$5f78,$60ea,$1445e,$1446e,$144b6,$144a0

_epic_pointer_reset
	move.l	a0,-(sp)
	lea	_epic_pointer_valid(pc),a0
	clr.w	(a0)
	movea.l	(sp)+,a0
	rts

_epic_pointer_capture
	movem.l	d0-d1/a0-a1,-(sp)
	lea	_epic_input_paused(pc),a0
	tst.b	(a0)
	bne.s	.done
	movea.l	_epic_input_source(pc),a0
	cmpa.w	#0,a0
	beq.s	.done
	move.l	(a0),d0
	lea	_epic_pointer_latest(pc),a0
	move.l	d0,d1
	sub.l	(a0),d1
	move.l	d0,(a0)
	subq.l	#1,d1
	beq.s	.contiguous
	clr.b	4(a0)
.contiguous
	cmpi.b	#EPIC_POINTER_FIELDS,4(a0)
	bhs.s	.store
	addq.b	#1,4(a0)
.store
	lea	_epic_pointer_history(pc),a1
	andi.w	#EPIC_POINTER_FIELDS-1,d0
	lsl.w	#3,d0
	lea	(a1,d0.w),a1
	move.l	$142.w,(a1)+
	move.w	$140.w,(a1)
.done
	movem.l	(sp)+,d0-d1/a0-a1
	rts

_epic_pointer_sample
	movem.l	d0-d5/a0-a1,-(sp)
	lea	_epic_pointer_latest(pc),a0
	clr.b	5(a0)
.retry
	move.l	_epic_input_field(pc),d0
	move.l	d0,d2
	sub.l	_epic_pointer_previous-_epic_pointer_latest(a0),d2
	move.l	(a0),d5
	move.l	d5,d1
	sub.l	d0,d1
	moveq	#0,d3
	move.b	4(a0),d3
	cmp.l	d3,d1
	bhs.s	.done
	sub.l	d1,d3
	cmp.l	d3,d2
	bls.s	.count
	move.l	d3,d2
.count
	; Even if this is the first tick at a rebased clock, keep its level.
	tst.w	d2
	bne.s	.level
	moveq	#1,d2
.level
	bsr.s	_epic_pointer_slot
	move.l	(a1),_epic_pointer_axes-_epic_pointer_latest(a0)
	moveq	#0,d4
	subq.w	#1,d2
.button
	bsr.s	_epic_pointer_slot
	or.w	4(a1),d4
	subq.l	#1,d0
	dbra	d2,.button
	cmp.l	(a0),d5
	bne.s	.retry                 ; VBlank interrupted the history read
	move.w	d4,_epic_pointer_buttons-_epic_pointer_latest(a0)
	st	5(a0)
.done
	move.l	_epic_input_field(pc),_epic_pointer_previous-_epic_pointer_latest(a0)
	movem.l	(sp)+,d0-d5/a0-a1
	rts

_epic_pointer_slot
	move.w	d0,d1
	andi.w	#EPIC_POINTER_FIELDS-1,d1
	lsl.w	#3,d1
	lea	_epic_pointer_history(pc),a1
	adda.w	d1,a1
	rts

; Active flight reads the sample. Other calls can still use native input.
EPIC_POINTER_AXES:MACRO
\1
	lea	_epic_pointer_axes+\4(pc),\2
	tst.b	_epic_pointer_sampled-_epic_pointer_axes-\4(\2)
	bne.s	.ready
	movea.w	#\3,\2
.ready
	move.w	#-512,d0
	rts
	ENDM
; Test the sample-valid byte without reading the axis data or live IRQ state.
	EPIC_POINTER_AXES _epic_pointer_x,a0,$142,0
	EPIC_POINTER_AXES _epic_pointer_y,a1,$144,2

EPIC_POINTER_BUTTON:MACRO
\1
	lea	_epic_pointer_buttons+\3(pc),a0
	tst.b	_epic_pointer_sampled-_epic_pointer_buttons-\3(a0)
	bne.s	.ready
	movea.w	#\2,a0
.ready
	tst.b	(a0)
	rts
	ENDM
	EPIC_POINTER_BUTTON _epic_pointer_primary,$140,0
	EPIC_POINTER_BUTTON _epic_pointer_secondary,$141,1

_epic_pointer_latest
	dc.l	0
_epic_pointer_valid
	dc.b	0
_epic_pointer_sampled
	dc.b	0
_epic_pointer_buttons
	dc.w	0
_epic_pointer_axes
	dc.l	0
_epic_pointer_previous
	dc.l	0
_epic_pointer_history
	dcb.l	EPIC_POINTER_FIELDS*2,0
