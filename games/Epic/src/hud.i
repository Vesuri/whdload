; Score and deadline text use the persistent cockpit texture at view 0+4.
; Keep values, text formatting, radar range and copper gauges on the tick.
; Apply the pending texture edits before the viewport uses the bitmap.
EPIC_RADAR_WIDE_PIXELS = 272
EPIC_RADAR_DOT_PIXELS = 1232
EPIC_RADAR_DOT_COORDS = 932
EPIC_RADAR_WIDE_COORDS = 152
EPIC_GEAR_STROKE_BYTES = 20     ; D0-D2/A0-A1 arguments to the native line drawer
EPIC_GEAR_STROKE_CAPACITY = 64

EPIC_HUD_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$142a2+\1,a0
	cmpi.l	#$23ec0e7a+\3,(a0)
	bne.w	.disabled
	cmpi.l	#$6100ecf0,14(a0)
	bne.w	.disabled
	cmpi.l	#$6100fcb8,18(a0)
	bne.w	.disabled
	lea	_epic_hud_alias(pc),a2
	move.l	4(a0),(a2)+
	lea	$13f6e-$142a2(a0),a0
	move.l	a0,(a2)+
	lea	$12fac-$13f6e(a0),a0
	cmpi.w	#$4eb9,(a0)
	bne.w	.disabled
	cmpi.l	#$202c5142+\2,6(a0)
	bne.w	.disabled
	cmpi.l	#$41ec054a,10(a0)
	bne.w	.disabled
	cmpi.w	#$4eb9,14(a0)
	bne.w	.disabled
	cmpi.w	#$4eb9,30(a0)
	bne.w	.disabled
	move.l	2(a0),(a2)+
	move.l	16(a0),(a2)+
	move.l	32(a0),(a2)+
	lea	$141ea-$12fac(a0),a0
	cmpi.w	#$4eb9,(a0)
	bne.w	.disabled
	move.l	2(a0),d0
	cmp.l	_epic_hud_clear(pc),d0
	bne.w	.disabled
	lea	$14278-$141ea(a0),a0
	cmpi.l	#$7001323c,(a0)+
	bne.w	.disabled
	cmpi.w	#$00e8,(a0)+
	bne.w	.disabled
	move.l	a0,(a2)+
	move.w	#$5142+\2,(a2)+
	move.w	#$0e7a+\3,(a2)+
	move.w	#$0ff6+\3,(a2)+
	move.w	#$20d8+\4,(a2)
	EPIC_STATUS_LAYOUT \1,\3
	EPIC_GEAR_LAYOUT \1,\3
	EPIC_RADAR_LAYOUT \1,\4
	EPIC_RADAR_ALLOC_LAYOUT \1,\4
	ENDM

; The gear state machine still computes its deadline and blink state.
; Its latest rectangle edit and any label can be coalesced until a draw.
EPIC_GEAR_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$142ca+\1,a0
	cmpi.l	#$23ec0efa+\2,(a0)
	bne.w	.disabled
	cmpi.l	#$397c0008,8(a0)
	bne.w	.disabled
	IFEQ \1-$20
	EPIC_GEAR_CLOCK_LAYOUT EPIC_MD_WORLD_CLOCK,$22f2,$22ee
	ELSE
	EPIC_GEAR_CLOCK_LAYOUT EPIC_WORLD_CLOCK,$20fa,$20f6
	ENDC
	lea	$14022-$142ca(a0),a0
	cmpi.l	#$c1414eb9,-2(a0)
	bne.w	.disabled
	cmpi.l	#$32444eb9,$14078-$14022-2(a0)
	bne.w	.disabled
	move.l	2(a0),d0
	cmp.l	$14078-$14022+2(a0),d0
	bne.w	.disabled
	IFEQ \1-$20
	lea	$fafc-$12016(a0),a2
	ELSE
	lea	$11b2c-$14022(a0),a2
	ENDC
	cmp.l	a2,d0
	bne.w	.disabled
	cmpi.l	#$48e73f3e,(a2)
	bne.w	.disabled
	cmpi.l	#$e7483608,4(a2)
	bne.w	.disabled
	lea	_epic_gear_line(pc),a2
	move.l	d0,(a2)
	lea	$140c0-$14022(a0),a0
	cmpi.l	#$7048721a,(a0)
	bne.w	.disabled
	cmpi.l	#$74737620,4(a0)
	bne.w	.disabled
	cmpi.w	#$4eb9,8(a0)
	bne.w	.disabled
	move.l	10(a0),d0
	cmp.l	_epic_hud_clear(pc),d0
	bne.w	.disabled
	move.l	$140ea-$140c0(a0),d0
	EPIC_GEAR_LABEL $140e8-$140c0
	EPIC_GEAR_LABEL $14106-$140c0
	EPIC_GEAR_LABEL $1412e-$140c0
	EPIC_GEAR_LABEL $14140-$140c0
	lea	_epic_gear_print(pc),a2
	move.l	d0,(a2)
	move.w	#$0efa+\2,_epic_gear_texture-_epic_gear_print(a2)
	ENDM

EPIC_GEAR_CLOCK_LAYOUT:MACRO
	cmpi.l	#$202c0000+\1,$13fa4-$142ca(a0)
	bne.w	.disabled
	cmpi.w	#$2200,$13fa8-$142ca(a0)
	bne.w	.disabled
	cmpi.l	#$296c0000+\1,$13fb6-$142ca(a0)
	bne.w	.disabled
	cmpi.w	#\2,$13fb6-$142ca+4(a0)
	bne.w	.disabled
	cmpi.l	#$202c0000+\1,$140a8-$142ca(a0)
	bne.w	.disabled
	cmpi.w	#$2200,$140ac-$142ca(a0)
	bne.w	.disabled
	cmpi.l	#$296c0000+\1,$140ba-$142ca(a0)
	bne.w	.disabled
	cmpi.w	#\3,$140ba-$142ca+4(a0)
	bne.w	.disabled
	ENDM

EPIC_GEAR_LABEL:MACRO
	cmpi.w	#$4eb9,\1(a0)
	bne.w	.disabled
	cmp.l	\1+2(a0),d0
	bne.w	.disabled
	ENDM

EPIC_STATUS_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$1414a+\1,a0
	cmpi.l	#$4e56ffa6,(a0)
	bne.w	.disabled
	cmpi.l	#$48e71704,4(a0)
	bne.w	.disabled
	cmpi.l	#$536c0572,8(a0)
	bne.w	.disabled
	cmpi.l	#$303c0108,$14(a0)
	bne.w	.disabled
	cmpi.w	#$7216,$18(a0)
	bne.w	.disabled
	cmpi.l	#$4cdf20e8,$8a(a0)
	bne.w	.disabled
	lea	_epic_status_draw(pc),a2
	lea	$1a(a0),a0
	move.l	a0,(a2)+
	lea	$70(a0),a0
	move.l	a0,(a2)+
	move.w	#$0eba+\2,(a2)
	ENDM

; The scan builds native coordinate lists at $20ea/$20ee and returns a
; contact count used by the tick's range control. Only defer the four
; calls that restore saved pixels and paint from the coordinate lists.
EPIC_RADAR_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$13564+\1,a0
	cmpi.l	#$2f074a6c,(a0)
	bne.w	.disabled
	cmpi.l	#((($20d8+\2)<<16)|$6718),4(a0)
	bne.w	.disabled
	cmpi.l	#$0c6c0032,$20(a0)
	bne.w	.disabled
	cmpi.l	#$39400304,$40(a0)
	bne.w	.disabled
	cmpi.l	#$397cffff,$60(a0)
	bne.w	.disabled
	cmpi.w	#$20d8+\2,$64(a0)
	bne.w	.disabled
	lea	_epic_radar_scan(pc),a2
	lea	$20(a0),a0
	move.l	a0,(a2)+
	lea	$46(a0),a0
	move.l	a0,(a2)+
	lea	$13570-$135ca(a0),a0
	EPIC_RADAR_CALL 0
	EPIC_RADAR_CALL $1357a-$13570
	EPIC_RADAR_CALL $135b0-$13570
	EPIC_RADAR_CALL $135be-$13570
	ENDM

EPIC_RADAR_CALL:MACRO
	cmpi.w	#$4eb9,\1(a0)
	bne.w	.disabled
	move.l	\1+2(a0),(a2)+
	ENDM

EPIC_RADAR_ALLOC_LAYOUT:MACRO
	movea.l	a1,a0
	adda.l	#$1318e+\1,a0
	EPIC_RADAR_ALLOC_SITE 0,$20da+\2
	EPIC_RADAR_ALLOC_SITE $1319e-$1318e,$20de+\2
	EPIC_RADAR_ALLOC_SITE $131cc-$1318e,$20ee+\2
	cmpi.w	#$4eb9,$131da-$1318e(a0)
	bne.w	.disabled
	cmpi.l	#$4fef000a,$131e0-$1318e(a0)
	bne.w	.disabled
	cmpi.l	#$294020ea+\2,$131e4-$1318e(a0)
	bne.w	.disabled
	ENDM

EPIC_RADAR_ALLOC_SITE:MACRO
	cmpi.w	#$4eb9,\1(a0)
	bne.w	.disabled
	cmpi.l	#$29400000+\2,\1+6(a0)
	bne.w	.disabled
	ENDM

EPIC_HUD_PATCHES:MACRO
	IFEQ \1-EPIC_MD_VIEW_DELTA
	PL_PSS	$122a4,_epic_hud_format_score,2
	PL_NOP	$121de,6
	PL_P	$1226c,_epic_hud_finish_timer
	PL_P	$12152,_epic_status_defer
	PL_P	$11558,_epic_radar_tick
	PL_P	$1159c,_epic_radar_commit
	EPIC_GEAR_PATCHES EPIC_MD_VIEW_DELTA+$20,_epic_md_gear_stamp_stroke,_epic_md_gear_stamp_text
	EPIC_RADAR_ALLOC_PATCHES EPIC_MD_VIEW_DELTA+$20
	ELSE
	PL_PSS	$142b0+\1,_epic_hud_format_score,2
	PL_NOP	$141ea+\1,6
	PL_P	$14278+\1,_epic_hud_finish_timer
	PL_P	$1415e+\1,_epic_status_defer
	PL_P	$13564+\1,_epic_radar_tick
	PL_P	$135a8+\1,_epic_radar_commit
	EPIC_GEAR_PATCHES \1,_epic_gear_stamp_stroke,_epic_gear_stamp_text
	EPIC_RADAR_ALLOC_PATCHES \1
	ENDC
	ENDM

EPIC_GEAR_PATCHES:MACRO
	PL_PS	$13fa4+\1,_epic_gear_clock
	PL_PS	$13fb6+\1,\2
	PL_PS	$140a8+\1,_epic_gear_clock
	PL_PS	$140ba+\1,\3
	PL_PS	$14022+\1,_epic_gear_defer_stroke
	PL_PS	$14078+\1,_epic_gear_defer_stroke
	PL_PS	$140c8+\1,_epic_gear_defer_clear
	PL_PS	$140e8+\1,_epic_gear_defer_label
	PL_PS	$14106+\1,_epic_gear_defer_label
	PL_PS	$1412e+\1,_epic_gear_defer_label
	PL_PS	$14140+\1,_epic_gear_defer_label
	ENDM

EPIC_RADAR_ALLOC_PATCHES:MACRO
	PL_PS	$1318e+\1,_epic_radar_alloc_wide_pixels
	PL_PS	$1319e+\1,_epic_radar_alloc_dot_pixels
	PL_PS	$131cc+\1,_epic_radar_alloc_dot_coords
	PL_PS	$131da+\1,_epic_radar_alloc_wide_coords
	ENDM

; These lists contain CPU pixel saves and screen coordinates. Native
; sprite and bitmap destinations are still the original Chip pointers.
EPIC_RADAR_BUFFER:MACRO
\1
	pea	\2(pc)
	move.l	(sp)+,d0
	rts
	ENDM
	EPIC_RADAR_BUFFER _epic_radar_alloc_wide_pixels,_epic_radar_wide_pixels
	EPIC_RADAR_BUFFER _epic_radar_alloc_dot_pixels,_epic_radar_dot_pixels
	EPIC_RADAR_BUFFER _epic_radar_alloc_dot_coords,_epic_radar_dot_coords
	EPIC_RADAR_BUFFER _epic_radar_alloc_wide_coords,_epic_radar_wide_coords

_epic_hud_reset
	move.l	a0,-(sp)
	lea	_epic_hud_pending(pc),a0
	clr.l	(a0)
	clr.w	_epic_gear_stroke_size-_epic_hud_pending(a0)
	movea.l	(sp)+,a0
	rts

_epic_hud_format_score
	move.w	_epic_hud_score_offset(pc),d0
	move.l	(a4,d0.w),d0
	lea	$054a(a4),a0
	movea.l	_epic_hud_format(pc),a1
	jsr	(a1)
_epic_hud_score_formatted
	movea.l	_epic_hud_gauges(pc),a0
	jmp	(a0)

; The native timer has already advanced its state and built both text
; fields. Its saved D3 belongs to the native caller's stack.
_epic_hud_finish_timer
	lea	_epic_hud_pending(pc),a0
	st	(a0)
	move.l	(sp)+,d3
	rts

_epic_hud_paint
	move.l	a0,-(sp)
	lea	_epic_hud_pending(pc),a0
	tst.b	(a0)
	beq.s	.done
	clr.b	(a0)
	movem.l	d0-a6,-(sp)
	move.l	usp,a0
	move.l	a0,-(sp)
	movea.l	_epic_hud_alias(pc),a0
	move.l	(a0),-(sp)
	move.w	_epic_hud_texture_offset(pc),d0
	move.l	(a4,d0.w),(a0)
	move.w	_epic_hud_mask_offset(pc),d0
	move.w	(a4,d0.w),-(sp)
	move.w	#4,(a4,d0.w)
	bsr.w	_epic_radar_paint

	moveq	#48,d0
	moveq	#63,d1
	moveq	#94,d2
	moveq	#69,d3
	movea.l	_epic_hud_clear(pc),a0
	jsr	(a0)
	moveq	#3,d0
	moveq	#48,d1
	moveq	#63,d2
	lea	$054c(a4),a0
	movea.l	_epic_hud_print_score(pc),a1
	jsr	(a1)

	move.w	#230,d0
	moveq	#11,d1
	move.w	#268,d2
	moveq	#28,d3
	movea.l	_epic_hud_clear(pc),a0
	jsr	(a0)
	bsr.s	_epic_hud_print_timer
	bsr.s	_epic_status_paint
	bsr.w	_epic_gear_paint

	move.w	_epic_hud_mask_offset(pc),d0
	move.w	(sp)+,(a4,d0.w)
	movea.l	_epic_hud_alias(pc),a0
	move.l	(sp)+,(a0)
	movea.l	(sp)+,a0
	move.l	a0,usp
	movem.l	(sp)+,d0-a6
.done
	movea.l	(sp)+,a0
	rts

_epic_hud_print_timer
	move.l	d3,-(sp)
	moveq	#1,d0
	move.w	#232,d1
	move.l	_epic_hud_timer_tail(pc),-(sp)
	rts

; The eight-tick countdown has already expired and reloaded. Only the
; associated texture draw is pending. The native epilogue owns the stack.
_epic_status_defer
	lea	_epic_hud_pending(pc),a0
	st	2(a0)
	move.l	_epic_status_exit(pc),-(sp)
	rts

_epic_status_paint
	lea	_epic_hud_pending(pc),a0
	tst.b	2(a0)
	beq.s	.done
	clr.b	2(a0)
	move.w	_epic_status_texture(pc),d0
	movea.l	_epic_hud_alias(pc),a0
	move.l	(a4,d0.w),(a0)
	move.w	_epic_hud_mask_offset(pc),d0
	move.w	#16,(a4,d0.w)
	link	a6,#-90
	movem.l	d3/d5-d7/a5,-(sp)
	move.w	#264,d0
	moveq	#22,d1
	move.l	_epic_status_draw(pc),-(sp)
.done
	rts

; The world pass keeps the same elapsed-field tests even if a VBlank
; falls in the middle of its instrument work.
_epic_gear_clock
	move.l	_epic_flight_clock(pc),d0
	move.l	d0,d1
	rts

EPIC_GEAR_STAMP:MACRO
\1
	move.l	_epic_flight_clock(pc),\2(a4)
	rts
	ENDM

	EPIC_GEAR_STAMP _epic_gear_stamp_stroke,$20fa
	EPIC_GEAR_STAMP _epic_gear_stamp_text,$20f6
	EPIC_GEAR_STAMP _epic_md_gear_stamp_stroke,$22f2
	EPIC_GEAR_STAMP _epic_md_gear_stamp_text,$22ee

_epic_gear_defer_clear
	lea	_epic_hud_pending(pc),a0
	st	3(a0)
	lea	_epic_gear_label(pc),a0
	clr.l	(a0)
	rts

_epic_gear_defer_label
	lea	_epic_gear_label(pc),a1
	move.l	a0,(a1)
	rts

; The native animation cursor has already selected the line's color and
; endpoints. Keep strokes in order even when several ticks share a frame.
; If rendering is starved, drain the full queue on the current gear texture.
_epic_gear_defer_stroke
	movem.l	d3/a2,-(sp)
	lea	_epic_gear_stroke_size(pc),a2
	move.w	(a2),d3
	cmpi.w	#EPIC_GEAR_STROKE_CAPACITY*EPIC_GEAR_STROKE_BYTES,d3
	blo.s	.append
	movem.l	d0-d2/a0-a1,-(sp)
	bsr.w	_epic_gear_flush_strokes
	movem.l	(sp)+,d0-d2/a0-a1
	moveq	#0,d3
.append
	addi.w	#EPIC_GEAR_STROKE_BYTES,(a2)
	lea	_epic_gear_strokes(pc),a2
	movem.l	d0-d2/a0-a1,(a2,d3.w)
	movem.l	(sp)+,d3/a2
	rts

_epic_gear_flush_strokes
	movem.l	a2-a3/a6,-(sp)
	lea	_epic_gear_stroke_size(pc),a0
	move.w	(a0),d0
	beq.s	.empty
	clr.w	(a0)
	lea	_epic_gear_strokes(pc),a2
	lea	(a2,d0.w),a3
	movea.l	_epic_gear_line(pc),a6
.stroke
	movem.l	(a2)+,d0-d2/a0-a1
	jsr	(a6)
	cmpa.l	a3,a2
	blo.s	.stroke
	; The final plane's stroke is still in flight when the drawer returns.
	BLITWAIT
.empty
	movem.l	(sp)+,a2-a3/a6
	rts

_epic_gear_paint
	move.w	_epic_gear_stroke_size(pc),d0
	bne.s	.texture
	lea	_epic_hud_pending(pc),a0
	tst.b	3(a0)
	beq.s	.done
.texture
	move.w	_epic_gear_texture(pc),d0
	movea.l	_epic_hud_alias(pc),a0
	move.l	(a4,d0.w),(a0)
	move.w	_epic_hud_mask_offset(pc),d0
	move.w	#8,(a4,d0.w)
	bsr.w	_epic_gear_flush_strokes
	lea	_epic_hud_pending(pc),a0
	tst.b	3(a0)
	beq.s	.done
	clr.b	3(a0)
	moveq	#72,d0
	moveq	#26,d1
	moveq	#115,d2
	moveq	#32,d3
	movea.l	_epic_hud_clear(pc),a0
	jsr	(a0)
	movea.l	_epic_gear_label(pc),a0
	cmpa.w	#0,a0
	beq.s	.done
	moveq	#6,d0
	moveq	#72,d1
	moveq	#26,d2
	movea.l	_epic_gear_print(pc),a1
	jmp	(a1)
.done
	rts

; Match the saved D7 expected by the native range control's epilogue.
_epic_radar_tick
	move.l	d7,-(sp)
	moveq	#1,d7
	bra.s	_epic_radar_pending

_epic_radar_commit
	moveq	#2,d7
_epic_radar_pending
	lea	_epic_hud_pending(pc),a0
	move.b	d7,1(a0)
	add.w	d7,d7
	add.w	d7,d7
	lea	_epic_radar_scan-4(pc),a0
	movea.l	(a0,d7.w),a0
	jmp	(a0)

_epic_radar_paint
	lea	_epic_hud_pending(pc),a0
	moveq	#0,d7
	move.b	1(a0),d7
	beq.s	.done
	clr.b	1(a0)
	move.w	_epic_radar_offset(pc),d0
	lea	(a4,d0.w),a3
	tst.w	(a3)
	beq.s	.draw
	movea.l	2(a3),a0
	movea.l	_epic_radar_erase_wide(pc),a1
	jsr	(a1)
	movea.l	6(a3),a0
	movea.l	_epic_radar_erase_dot(pc),a1
	jsr	(a1)
	clr.w	(a3)
.draw
	cmpi.b	#2,d7
	bne.s	.done
	movea.l	22(a3),a0
	movea.l	6(a3),a1
	movea.l	_epic_radar_draw_dot(pc),a2
	jsr	(a2)
	movea.l	18(a3),a0
	movea.l	2(a3),a1
	movea.l	_epic_radar_draw_wide(pc),a2
	jsr	(a2)
	move.w	#-1,(a3)
.done
	rts

_epic_hud_alias
	dc.l	0
_epic_hud_gauges
	dc.l	0
_epic_hud_clear
	dc.l	0
_epic_hud_format
	dc.l	0
_epic_hud_print_score
	dc.l	0
_epic_hud_timer_tail
	dc.l	0
_epic_hud_score_offset
	dc.w	0
_epic_hud_texture_offset
	dc.w	0
_epic_hud_mask_offset
	dc.w	0
_epic_radar_offset
	dc.w	0
_epic_hud_pending
	dc.b	0,0,0,0
_epic_status_draw
	dc.l	0
_epic_status_exit
	dc.l	0
_epic_status_texture
	dc.w	0
_epic_gear_print
	dc.l	0
_epic_gear_texture
	dc.w	0
_epic_gear_label
	dc.l	0
_epic_gear_line
	dc.l	0
_epic_gear_stroke_size
	dc.w	0
_epic_radar_scan
	dc.l	0
_epic_radar_range
	dc.l	0
_epic_radar_erase_wide
	dc.l	0
_epic_radar_erase_dot
	dc.l	0
_epic_radar_draw_dot
	dc.l	0
_epic_radar_draw_wide
	dc.l	0
