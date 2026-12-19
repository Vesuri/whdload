; Scene clocks for the disk v2, mission and HD programs. Offsets are relative
; to loaded CODE/EPIC. Keep the native field clock live for sound and timers.
	IFND	EPIC_FLIGHT_FIELDS
EPIC_FLIGHT_FIELDS = 6          ; PAL flight cadence, one world pass per 120 ms
	ENDC
EPIC_WORLD_CLOCK = $2ef0        ; A4-relative on disk v2 and HD
EPIC_MISSION_DONE = $5140
EPIC_MD_WORLD_CLOCK = $30ec
EPIC_MD_MISSION_DONE = $533c

; Fast CPU defaults use the independent renderer. CUSTOM3=4 leaves the
; field pacing active with native drawing. Verification can also limit
; the number of independent pictures per tick.
_epic_choose_presentation
	lea	_epic_presentation_mode(pc),a0
	clr.b	(a0)
	move.l	_c2(pc),d0
	bne.s	.done
	move.l	_attnflags(pc),d1
	btst	#AFB_68020,d1
	beq.s	.done
	move.l	_c3(pc),d0
	cmpi.l	#4,d0
	beq.s	.done
	cmpi.l	#1,d0
	beq.s	.enable
	IFD	VERIFY
	cmpi.l	#2,d0
	beq.s	.mode
	cmpi.l	#3,d0
	beq.s	.mode
	ENDC
	btst	#AFB_68030,d1
	beq.s	.done
.enable
	moveq	#1,d0
.mode
	move.b	d0,(a0)
.done
	rts

_epic_presentation_mode
	dc.b	0,0

; The game adjusts its own call operands even after resload_Relocate on HD.
; Install after those fixups so it cannot relocate pointers into the slave.
EPIC_AFTER_RELOC:MACRO
\1
	bsr	_reloc_loop
	movem.l	d0-d1/a0-a2,-(sp)
	move.w	sr,-(sp)                ; the startup relocation is in supervisor mode
	movea.l	22(sp),a1
	suba.l	#\2,a1
	bsr	\3
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0-d1/a0-a2
	rts
	ENDM

	EPIC_AFTER_RELOC _epic_v2_after_reloc,$bae0,_epic_install_v2_timing
	EPIC_AFTER_RELOC _epic_hd_after_reloc,$cc36,_epic_install_hd_timing
	EPIC_AFTER_RELOC _epic_md_after_reloc,$9ab0,_epic_install_md_timing

; Check the complete overwritten instructions. Absolute operands in these
; signatures are relocated by the program loader before the slave sees them.
EPIC_CHECK_ABS:MACRO
	move.l	#\1,d0
	lea	(a1,d0.l),a0
	cmpi.w	#\2,(a0)
	bne.w	_epic_no_timing
	move.l	a1,d0
	addi.l	#\3,d0
	cmp.l	2(a0),d0
	bne.w	_epic_no_timing
	ENDM

EPIC_CHECK_END:MACRO
	move.l	#\1,d0
	lea	(a1,d0.l),a0
	cmpi.l	#$4a6c0000+\2,(a0)
	bne.w	_epic_no_timing
	cmpi.w	#$67c0,4(a0)
	bne.w	_epic_no_timing
	ENDM

EPIC_CHECK_POLYGON_INIT:MACRO
	move.l	#\1,d0
	lea	(a1,d0.l),a0
	cmpi.l	#$4e6442b9,(a0)
	bne.w	_epic_no_timing
	move.l	a1,d0
	addi.l	#\2,d0
	cmp.l	4(a0),d0
	bne.w	_epic_no_timing
	ENDM

_epic_install_v2_timing
	EPIC_CHECK_END $192f2,EPIC_MISSION_DONE
	EPIC_CHECK_ABS $192b2,$4eb9,$25d8c
	EPIC_CHECK_ABS $7ff8,$4eb9,$8230
	EPIC_CHECK_ABS $840e,$4eb9,$56
	EPIC_CHECK_ABS $84fe,$4eb9,$56
	EPIC_CHECK_ABS $7f9e,$4239,$60ee
	EPIC_CHECK_POLYGON_INIT $8570,$11804
	lea	_epic_v2_timing_patches(pc),a0
	bsr.w	_epic_install_timing
	move.b	_epic_presentation_mode(pc),d0
	beq.w	_epic_no_timing
	movea.l	_long(pc),a1
	bsr.w	_epic_install_v2_input
	movea.l	_long(pc),a1
	bsr.w	_epic_install_v2_pointer
	bsr.w	_epic_install_v2_cockpit
	bsr.w	_epic_install_v2_points
	bsr.w	_epic_install_v2_clear
	bra.w	_epic_install_v2_opening

_epic_install_hd_timing
	EPIC_CHECK_END $1a448,EPIC_MISSION_DONE
	EPIC_CHECK_ABS $1a408,$4eb9,$2765c
	EPIC_CHECK_ABS $8efe,$4eb9,$d8
	EPIC_CHECK_ABS $9396,$4eb9,$d8
	EPIC_CHECK_ABS $9496,$4eb9,$d8
	EPIC_CHECK_ABS $8e74,$4239,$705a
	EPIC_CHECK_POLYGON_INIT $9518,$1295a
	lea	_epic_hd_timing_patches(pc),a0
	bsr.w	_epic_install_timing
	move.b	_epic_presentation_mode(pc),d0
	beq.w	_epic_no_timing
	movea.l	_expmem(pc),a1
	bsr.w	_epic_install_hd_input
	movea.l	_expmem(pc),a1
	bsr.w	_epic_install_hd_pointer
	bsr.w	_epic_install_hd_cockpit
	bsr.w	_epic_install_hd_points
	bra.w	_epic_install_hd_opening

_epic_install_md_timing
	EPIC_CHECK_END $17370,EPIC_MD_MISSION_DONE
	EPIC_CHECK_ABS $17330,$4eb9,$2403a
	EPIC_CHECK_ABS $8002,$4eb9,$8242
	EPIC_CHECK_ABS $8420,$4eb9,$52
	EPIC_CHECK_ABS $8510,$4eb9,$52
	EPIC_CHECK_ABS $7f9e,$4239,$60ea
	EPIC_CHECK_POLYGON_INIT $8582,$f7d4
	lea	_epic_md_base(pc),a0
	move.l	a1,(a0)
	lea	_epic_md_timing_patches(pc),a0
	bsr.w	_epic_install_timing
	move.b	_epic_presentation_mode(pc),d0
	beq.w	_epic_no_timing
	movea.l	_epic_md_base(pc),a1
	bsr.w	_epic_install_md_input
	movea.l	_epic_md_base(pc),a1
	bsr.w	_epic_install_md_pointer
	bsr.w	_epic_install_md_cockpit
	bsr.w	_epic_install_md_points
	bsr.w	_epic_install_md_clear
	bra.w	_epic_install_md_opening
_epic_install_timing
	move.l	_c2(pc),d0
	bne.s	_epic_no_timing
	move.l	_attnflags(pc),d0
	btst	#AFB_68020,d0
	beq.s	_epic_no_timing
	move.l	_resload(pc),a2
	jmp	(resload_Patch,a2)
_epic_no_timing
	rts

_epic_v2_timing_patches
	PL_START
	PL_PS	$192b2,_epic_v2_flight_start
	PL_P	$192f2,_epic_v2_flight_end
	PL_PS	$7ff8,_epic_v2_bitmap
	PL_PS	$840e,_epic_v2_composite
	PL_PS	$84fe,_epic_v2_polygon
	PL_PS	$7f9e,_epic_v2_bitmap_init
	PL_PSS	$8570,_epic_v2_polygon_init,2
	PL_END

_epic_hd_timing_patches
	PL_START
	PL_PS	$1a408,_epic_hd_flight_start
	PL_P	$1a448,_epic_hd_flight_end
	PL_PS	$8efe,_epic_hd_bitmap
	PL_PS	$9396,_epic_hd_composite
	PL_PS	$9496,_epic_hd_polygon
	PL_PS	$8e74,_epic_hd_bitmap_init
	PL_PSS	$9518,_epic_hd_polygon_init,2
	PL_END

_epic_md_timing_patches
	PL_START
	PL_PS	$17330,_epic_md_flight_start
	PL_P	$17370,_epic_md_flight_end
	PL_PS	$8002,_epic_md_bitmap
	PL_PS	$8420,_epic_md_composite
	PL_PS	$8510,_epic_md_polygon
	PL_PS	$7f9e,_epic_md_bitmap_init
	PL_PSS	$8582,_epic_md_polygon_init,2
	PL_END

; Original absolute/relative call with a common flight-clock reset. Compute
; the continuation and original callee from the same hunk base as the hook.
EPIC_FLIGHT_START:MACRO
\1
	pea	0.w
	movem.l	d0/a0,-(sp)
	dc.w	$42e7                   ; move.w ccr,-(sp), 68010+
	lea	_epic_flight_clock(pc),a0
	move.l	\4(a4),(a0)
	clr.w	4(a0)
	move.b	_epic_presentation_mode(pc),d0
	beq.s	.resume
	lea	\4(a4),a0
	bsr.w	_epic_input_begin
	lea	_epic_cockpit_mode(pc),a0
	clr.w	(a0)
	clr.l	_epic_cockpit_frames-_epic_cockpit_mode(a0)
	clr.l	_epic_cockpit_detached-_epic_cockpit_mode(a0)
	clr.b	_epic_cockpit_swap_pending-_epic_cockpit_mode(a0)
	lea	_epic_actor_blends(pc),a0
	clr.l	(a0)
	bsr.w	_epic_actor_reset
	lea	_epic_shot_draws(pc),a0
	clr.l	(a0)
	bsr.w	_epic_shot_sample
	bsr.w	_epic_hud_reset
	bsr.w	_epic_panel_reset
	lea	_epic_effect_end(pc),a0
	clr.l	(a0)
.resume
	move.l	14(sp),d0
	addi.l	#\2-\3,d0
	move.l	d0,10(sp)
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0/a0
	rts
	ENDM

	EPIC_FLIGHT_START _epic_v2_flight_start,$25d8c,$192b8,EPIC_WORLD_CLOCK
	EPIC_FLIGHT_START _epic_hd_flight_start,$2765c,$1a40e,EPIC_WORLD_CLOCK
	EPIC_FLIGHT_START _epic_md_flight_start,$2403a,$17336,EPIC_MD_WORLD_CLOCK

; JMP hook spans the original tst/beq. Test the native exit before waiting.
; No update is inserted on exit. The game continues through its own teardown.
EPIC_FLIGHT_END:MACRO
\1
	pea	0.w
	movem.l	d0-d3/a0-a1,-(sp)
	dc.w	$42e7                   ; move.w ccr,-(sp), 68010+
	move.l	\4(pc),a1
	adda.l	#\3,a1
	tst.w	\5(a4)
	bne.s	.done
	lea	_epic_flight_clock(pc),a0
	lea	\6(a4),a1
	move.b	_epic_presentation_mode(pc),d0
	beq.s	.native_period
	bsr.w	_epic_flight_resume
	moveq	#EPIC_FLIGHT_FIELDS,d1
	bsr	_epic_next_period
	bsr	\7
	bsr.w	_epic_wait_flight
	bsr.w	_epic_input_sample
	move.b	_epic_input_key(pc),d0
	cmpi.b	#$19,d0
	bne.s	.next
	; The native pause handler saves the VBlank clock before it waits
	; for another release. Start it after the queued field begins.
	bsr.w	\8
	bra.s	.next
.native_period
	moveq	#EPIC_FLIGHT_FIELDS,d1
	bsr	_epic_next_period
	bsr	_epic_wait_deadline
.next
	move.l	\4(pc),a1
	adda.l	#\2,a1
.done
	move.b	_epic_presentation_mode(pc),d0
	beq.s	.actor_ready
	lea	_epic_cockpit_mode(pc),a0
	clr.b	(a0)
	tst.w	\5(a4)
	bne.s	.actor_inactive
	bsr.w	_epic_actor_reset
	bsr.w	_epic_shot_sample
	bra.s	.actor_ready
.actor_inactive
	lea	_epic_actor_end(pc),a0
	clr.l	(a0)
	lea	_epic_input_source(pc),a0
	clr.l	(a0)
	lea	_epic_shot_end(pc),a0
	clr.l	(a0)
	bsr.w	_epic_pointer_reset
	bsr.w	_epic_hud_reset
.actor_ready
	move.l	a1,26(sp)
	move.w	(sp)+,ccr
	tst.w	\5(a4)
	movem.l	(sp)+,d0-d3/a0-a1
	rts
	ENDM

	EPIC_FLIGHT_END _epic_v2_flight_end,$192b8,$192f8,_long,EPIC_MISSION_DONE,EPIC_WORLD_CLOCK,_epic_cockpit_present,_epic_cockpit_wait_buffer
	EPIC_FLIGHT_END _epic_hd_flight_end,$1a40e,$1a44e,_expmem,EPIC_MISSION_DONE,EPIC_WORLD_CLOCK,_epic_cockpit_present,_epic_cockpit_wait_buffer
	EPIC_FLIGHT_END _epic_md_flight_end,$17336,$17376,_epic_md_base,EPIC_MD_MISSION_DONE,EPIC_MD_WORLD_CLOCK,_epic_md_cockpit_present,_epic_md_cockpit_wait_buffer

EPIC_MOVIE_RESET = 6
EPIC_MOVIE_PERIOD = 8          ; upcoming display interval, in monitor fields
EPIC_MOVIE_PHASE = 10          ; byte offset into the A_6 cadence table
EPIC_MOVIE_INTERVALS = 12
EPIC_MOVIE_FRACTION = 14

; Each scene entry clears the clock even when a previous scene used the same
; filename, such as when replaying a skipped sequence.
EPIC_MOVIE_INIT:MACRO
\1
	IFNE \4
	move.l	a4,usp
	ENDC
	move.l	a0,-(sp)
	lea	_epic_movie_clock(pc),a0
	st	EPIC_MOVIE_RESET(a0)
	move.l	4(sp),a0
	adda.l	#\3-\2,a0
	IFNE \4
	clr.l	(a0)
	ELSE
	clr.b	(a0)
	ENDC
	move.l	(sp)+,a0
	rts
	ENDM

	EPIC_MOVIE_INIT _epic_v2_bitmap_init,$7fa4,$60ee,0
	EPIC_MOVIE_INIT _epic_hd_bitmap_init,$8e7a,$705a,0
	EPIC_MOVIE_INIT _epic_v2_polygon_init,$8576,$11804,1
	EPIC_MOVIE_INIT _epic_hd_polygon_init,$951e,$1295a,1
	EPIC_MOVIE_INIT _epic_md_bitmap_init,$7fa4,$60ea,0
	EPIC_MOVIE_INIT _epic_md_polygon_init,$8588,$f7d4,1

; The movie hooks wrap the bitmap decoder or the swap. Native sound cues
; and the exits still run once per script pass.
; Track palette/copper handling and skip tests through the original path.
; Use the first four characters of the current script filename as the scene key.
EPIC_MOVIE:MACRO
\1
	pea	0.w
	movem.l	d0-d3/a0-a2,-(sp)
	dc.w	$42e7                   ; move.w ccr,-(sp), 68010+
	move.l	34(sp),a2
	suba.l	#\2,a2
	move.l	a2,d0
	addi.l	#\3,d0
	move.l	d0,30(sp)
	movea.l	a2,a1
	adda.l	#\4,a1
	adda.l	#\5,a2
	move.l	(a2),d2
	moveq	#\6,d1
	bsr	_epic_pace_movie
	IFNE	\7
	moveq	#\7,d2
	bsr	_epic_opening_present
	tst.b	d0
	beq.s	.native
	; The swap is complete. Discard the synthetic callee and return once
	; to the game's original JSR continuation.
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0-d3/a0-a2
	addq.l	#4,sp
	rts
.native
	ENDC
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0-d3/a0-a2
	rts
	ENDM

	EPIC_MOVIE _epic_v2_bitmap,$7ffe,$8230,$22a5c,$89c0,1,0
	EPIC_MOVIE _epic_v2_composite,$8414,$56,$22a5c,$89c0,3,1
	EPIC_MOVIE _epic_v2_polygon,$8504,$56,$22a5c,$89c0,3,2
	EPIC_MOVIE _epic_hd_bitmap,$8f04,$d8,$23bb2,$99a6,1,0
	EPIC_MOVIE _epic_hd_composite,$939c,$d8,$23bb2,$99a6,3,1
	EPIC_MOVIE _epic_hd_polygon,$949c,$d8,$23bb2,$99a6,3,2
	EPIC_MOVIE _epic_md_bitmap,$8008,$8242,$20d04,$8950,1,0
	EPIC_MOVIE _epic_md_composite,$8426,$52,$20d04,$8950,3,1
	EPIC_MOVIE _epic_md_polygon,$8516,$52,$20d04,$8950,3,2

_epic_pace_movie
	lea	_epic_movie_clock(pc),a0
	tst.b	EPIC_MOVIE_RESET(a0)
	beq.s	.same
	clr.b	EPIC_MOVIE_RESET(a0)
	move.l	(a1),(a0)
	clr.w	4(a0)
	clr.w	EPIC_MOVIE_PHASE(a0)
	clr.l	EPIC_MOVIE_INTERVALS(a0)
	bra.s	.forecast
.same
	move.w	d1,-(sp)
	move.w	EPIC_MOVIE_PERIOD(a0),d1
	bsr.w	_epic_wait_deadline
	move.w	(sp)+,d1
.forecast
	cmpi.l	#'RED_',d2
	bne.s	.check_launch
	moveq	#3,d1                  ; ALERT and the matching red screen style
	bra.s	.period
.check_launch
	cmpi.l	#'PREP',d2
	bne.s	.check_tunnel
	moveq	#2,d1
	bra.s	.period
.check_tunnel
	cmpi.l	#'PLAU',d2
	bne.s	.check_opening
	moveq	#4,d1                  ; 24 updates in the 100-field A500 reference
	bra.s	.period
.check_opening
	move.l	d2,d0
	andi.l	#$ffff00ff,d0
	cmpi.l	#$415f002e,d0           ; A_?. (case-sensitive native names)
	bne.s	.period
	move.l	d2,d0
	lsr.w	#8,d0
	subi.w	#'1',d0
	cmpi.w	#5,d0
	bhi.s	.period
	beq.s	.a6
	lea	_epic_opening_periods(pc),a2
	move.b	(a2,d0.w),d1
	bra.s	.period
.a6
	bsr.s	_epic_a6_period
.period
	bsr.s	_epic_next_period
	move.w	d1,EPIC_MOVIE_PERIOD(a0)
	rts

; Carry the fraction within each retirement phase. The first pass displays
; immediately, so the table counts the 219 intervals between 220 passes.
_epic_a6_period
	move.w	EPIC_MOVIE_PHASE(a0),d0
	lea	_epic_a6_phases(pc),a2
	lea	(a2,d0.w),a2
	moveq	#0,d0
	move.b	(a2),d0
	beq.s	.tail
	moveq	#0,d1
	move.b	1(a2),d1
	moveq	#0,d3
	move.b	2(a2),d3
	add.w	EPIC_MOVIE_FRACTION(a0),d3
	cmp.w	d0,d3
	blo.s	.fraction
	addq.w	#1,d1
	sub.w	d0,d3
.fraction
	move.w	d3,EPIC_MOVIE_FRACTION(a0)
	addq.w	#1,EPIC_MOVIE_INTERVALS(a0)
	cmp.w	EPIC_MOVIE_INTERVALS(a0),d0
	bne.s	.done
	clr.w	EPIC_MOVIE_INTERVALS(a0)
	addq.w	#3,EPIC_MOVIE_PHASE(a0)
.done
	rts
.tail
	moveq	#3,d1
	rts

; The NTSC interval is 6/5 of the PAL interval. Carry the remainder across
; calls so five 6-field PAL periods take 36 fields on NTSC.
_epic_next_period
	move.l	_monitor(pc),d0
	cmpi.l	#NTSC_MONITOR_ID,d0
	bne.s	.pal
	move.w	d1,d0
	add.w	4(a0),d0
.ntsc
	subq.w	#5,d0
	bmi.s	.remainder
	addq.w	#1,d1
	bra.s	.ntsc
.remainder
	addq.w	#5,d0
	move.w	d0,4(a0)
.pal
	rts

; A0 = clock (last scheduled field, fractional remainder), A1 = live source.
; A long pause or render overrun rebases the clock. Short jitter is absorbed
; by advancing the scheduled field. The subtraction also handles wraparound.
_epic_wait_deadline
	move.l	(a0),d3
	add.l	d1,d3
.wait
	move.l	(a1),d0
	sub.l	d3,d0
	bpl.s	.due
	neg.l	d0
	cmp.l	d1,d0
	bls.s	.wait                   ; normal wait is at most one period
	bra.s	.rebase                 ; native counter reset
.due
	cmp.l	d1,d0
	blo.s	.commit
.rebase
	move.l	(a1),d3
	clr.w	4(a0)
.commit
	move.l	d3,(a0)
	rts

_epic_opening_periods
	dc.b	10,11,10,8,7            ; representative stock A500 intervals
_epic_a6_phases
	; Intervals, whole PAL fields per interval, fractional numerator.
	dc.b	1,7,0,1,9,0,1,10,0,1,11,0,1,13,0,2,14,0
	dc.b	66,11,36,1,11,0,5,9,3,40,8,1,20,5,2,60,5,1,20,2,7
	dc.b	0
	even

_epic_flight_clock
	dc.l	0
	dc.w	0
_epic_movie_clock
	dc.l	0
	dc.w	0,0,0,0,0,0
_epic_md_base
	dc.l	0

	include	"input.i"
	include	"pointer.i"
	include	"projectiles.i"
	include	"hud.i"
	include	"cockpit.i"
	include	"clear.i"
	include	"opening.i"
