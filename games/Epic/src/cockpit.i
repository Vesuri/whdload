; Cockpit presentation for disk v2, HD and the mission disk. A stable tick commits its camera
; and view before the backdrop call. Presentation draws that viewport from
; two camera samples while the world clock waits for the next tick.

EPIC_HD_VIEW_DELTA = $1156

EPIC_MD_VIEW_DELTA = -$202c
EPIC_MD_WORLD_DELTA = $1fc
EPIC_MD_CONTROLS_DELTA = $34
EPIC_MD_CAMERA_DELTA = $1f8
EPIC_MD_EFFECT_DELTA = $14
EPIC_MD_PROJECT_DELTA = -4
EPIC_MD_PICK_DELTA = $ac
EPIC_MD_GRID_DELTA = $20
EPIC_MD_MOVE_DELTA = $1c
EPIC_MD_INSTRUMENT_DELTA = $20

; Check a normalized viewport layout and retain the relocated runtime
; operands. The mission disk changes several A4-relative groups.
EPIC_COCKPIT_LAYOUT:MACRO
\1
	movea.l	a1,a0
	adda.l	#$17d00,a0
	cmpi.l	#$202c2ef0+\2,(a0)
	bne.w	.disabled
	cmpi.w	#$2200,4(a0)
	bne.w	.disabled
	movea.l	a1,a0
	adda.l	#$17bb4,a0
	cmpi.l	#$41ec511e+\2,(a0)
	bne.w	.disabled
	cmpi.w	#$2248,4(a0)
	bne.w	.disabled
	cmpi.l	#$20700834,$28(a0)
	bne.w	.disabled
	cmpi.w	#$4e90,$2c(a0)
	bne.w	.disabled
	cmpi.l	#$206c2440+\4,$4e(a0)
	bne.w	.disabled
	cmpi.w	#$4e90,$52(a0)
	bne.w	.disabled
	; Runtime operands already point at the version's relocated globals.
	cmpi.w	#$45f9,6(a0)
	bne.w	.disabled
	lea	_epic_view_base(pc),a2
	move.l	a1,(a2)+
	move.l	8(a0),(a2)+             ; native camera origin
	movea.l	a1,a0
	adda.l	#$174ec,a0
	cmpi.w	#$4eb9,(a0)
	bne.w	.disabled
	move.l	2(a0),(a2)+             ; rebuild camera matrix
	movea.l	a1,a0
	adda.l	#$17b00,a0
	cmpi.w	#$2a79,(a0)
	bne.w	.disabled
	move.l	2(a0),(a2)+             ; back-buffer pointer
	movea.l	a1,a0
	adda.l	#$120d6+\5,a0
	cmpi.l	#$48e73f3e,(a0)
	bne.w	.disabled
	cmpi.l	#$227aff22,4(a0)
	bne.w	.disabled
	cmpi.w	#$4eb9,$1c(a0)          ; call that projects one explosion
	bne.w	.disabled
	cmpi.l	#$52690024,$22(a0)      ; then increment the entry age
	bne.w	.disabled
	move.l	a0,(a2)+                 ; native effect walker entry
	movea.l	a1,a0
	adda.l	#$e17e+\6,a0
	cmpi.l	#$94ca600a,(a0)
	bne.w	.disabled
	cmpi.l	#$48d100c8,$56(a0)
	bne.w	.disabled
	cmpi.w	#$4847,$5a(a0)
	bne.w	.disabled
	move.l	a0,(a2)                 ; direct projector, past its native call fixup
	movea.l	a1,a0
	adda.l	#$178c4,a0
	cmpi.w	#$4eb9,(a0)
	bne.w	.disabled
	cmpi.l	#$29401008+\3,6(a0)
	bne.w	.disabled
	cmpi.l	#$202c3fd2+\2,10(a0)
	bne.w	.disabled
	cmpi.l	#$41ec2448+\4,14(a0)
	bne.w	.disabled
	lea	$17974-$178c4(a0),a0
	cmpi.l	#$4a6c2ef4+\2,(a0)
	bne.w	.disabled
	cmpi.l	#$6750536c,4(a0)
	bne.w	.disabled
	cmpi.w	#$2ef4+\2,8(a0)
	bne.w	.disabled
	lea	$17a60-$17974(a0),a0
	cmpi.l	#$4a6c2f24+\2,(a0)
	bne.w	.disabled
	cmpi.w	#$6770,4(a0)
	bne.w	.disabled
	movea.l	a1,a0
	adda.l	#$1a044+\7,a0
	cmpi.l	#$4e56fff4,(a0)
	bne.w	.disabled
	cmpi.l	#$48e70014,4(a0)
	bne.w	.disabled
	lea	_epic_actor_unlink_resume(pc),a2
	addq.l	#8,a0
	move.l	a0,(a2)+
	move.l	a1,d0
	addi.l	#$16ab4+\8,d0
	move.l	d0,(a2)+
	addi.l	#$16ace-$16ab4,d0
	move.l	d0,(a2)+
	addi.l	#$16af0-$16ace,d0
	move.l	d0,(a2)+
	move.l	a1,d0
	addi.l	#$1b5b8+\7,d0
	move.l	d0,(a2)
	movea.l	a1,a0
	adda.l	#$12b8c+\9,a0
	cmpi.w	#$4eb9,(a0)
	bne.w	.disabled
	cmpi.l	#$20290024,6(a0)
	bne.w	.disabled
	lea	$12b50-$12b8c(a0),a0
	cmpi.w	#$41f9,-2(a0)
	bne.w	.disabled
	lea	_epic_actor_grid_operand(pc),a2
	move.l	a0,(a2)
	; Fence the native instrument pass before any texture blits,
	; gauge writes or viewport work.
	movea.l	a1,a0
	IFNE	\2
	adda.l	#$14642+EPIC_MD_INSTRUMENT_DELTA,a0
	ELSE
	adda.l	#$14642,a0
	ENDC
	cmpi.l	#$6100fcb0,(a0)
	bne.w	.disabled
	cmpi.l	#$6100fd94,4(a0)
	bne.w	.disabled
	IFNE	\2
	EPIC_SHOT_LAYOUT $10a96-EPIC_MD_VIEW_DELTA,$17eb2-EPIC_MD_VIEW_DELTA,$526a,\4,$20
	EPIC_HUD_LAYOUT EPIC_MD_INSTRUMENT_DELTA,\2,\3,\4
	ELSE
	EPIC_SHOT_LAYOUT $12aa2,$19e32,$506e,0,0
	EPIC_HUD_LAYOUT 0,0,0,0
	ENDC
	moveq	#1,d0
	rts
.disabled
	moveq	#0,d0
	rts
	ENDM

	EPIC_COCKPIT_LAYOUT _epic_check_cockpit,0,0,0,0,0,0,0,0
	EPIC_COCKPIT_LAYOUT _epic_check_md_cockpit,EPIC_MD_WORLD_DELTA,EPIC_MD_CONTROLS_DELTA,EPIC_MD_CAMERA_DELTA,EPIC_MD_EFFECT_DELTA,EPIC_MD_PROJECT_DELTA,EPIC_MD_PICK_DELTA,EPIC_MD_MOVE_DELTA,EPIC_MD_GRID_DELTA

_epic_install_v2_cockpit
	movea.l	_long(pc),a1
	moveq	#0,d1
	movea.l	a1,a0
	adda.l	#$25d82,a0
	bra.s	_epic_install_cockpit
_epic_install_hd_cockpit
	movea.l	_expmem(pc),a1
	move.l	#EPIC_HD_VIEW_DELTA,d1
	movea.l	a1,a0
	adda.l	#$27652,a0
_epic_install_cockpit
	bsr.s	_epic_check_cockpit_flash
	bne.s	.disabled
	adda.l	d1,a1
	bsr.w	_epic_check_cockpit
	tst.l	d0
	beq.s	.disabled
	suba.l	d1,a1
	lea	_epic_v2_cockpit_patches(pc),a0
	tst.l	d1
	beq.w	_epic_install_timing
	lea	_epic_hd_cockpit_patches(pc),a0
	bra.w	_epic_install_timing
.disabled
	rts

_epic_install_md_cockpit
	movea.l	_epic_md_base(pc),a1
	movea.l	a1,a0
	adda.l	#$24030,a0
	bsr.s	_epic_check_cockpit_flash
	bne.s	.disabled
	adda.l	#EPIC_MD_VIEW_DELTA,a1
	bsr.w	_epic_check_md_cockpit
	tst.l	d0
	beq.s	.disabled
	movea.l	_epic_md_base(pc),a1
	lea	_epic_md_cockpit_patches(pc),a0
	bra.w	_epic_install_timing
.disabled
	rts

_epic_check_cockpit_flash
	cmpi.w	#$50f9,(a0)              ; st absolute.l
	bne.s	.done
	cmpi.w	#$4e75,6(a0)
	bne.s	.done
	lea	_epic_cockpit_flash_flag(pc),a2
	move.l	2(a0),(a2)
	moveq	#0,d0
.done
	rts

EPIC_COCKPIT_PATCHES:MACRO
\1
	PL_START
	PL_P	$17d00+\2,\3_tail
	PL_PS	$17bb4+\2,\3_origin
	PL_PS	$17bdc+\2,\3_angles
	PL_P	$17c02+\2,\3_stage
	PL_P	$17a60+\2,\3_panel
	PL_P	$120d6+\2+\4,_epic_effects_dispatch
	PL_W	$120dc+\2+\4,$4e71
	PL_PS	$120f2+\2+\4,_epic_effect_project
	PL_PS	$178c4+\2,\3_pick_target
	PL_P	$178ce+\2,\3_end_target_scan
	PL_W	$178d4+\2,$4e71
	PL_P	$17974+\2,\3_external_flash
	PL_W	$1797a+\2,$4e71
	PL_W	$1797c+\2,$4e71
	PL_PS	$e1d4+\2+\5,_epic_projection_write
	PL_P	$1a044+\2+\6,_epic_actor_unlink
	PL_W	$1a04a+\2+\6,$4e71
	PL_PS	$12b8c+\2+\7,_epic_actor_project
	PL_P	\8,\3_request_flash
	EPIC_HUD_PATCHES \2
	IFNE	\4
	PL_PSS	$12636,\3_instruments,2
	PL_PSS	$178e2+\2,_epic_md_shot_first_list,2
	PL_PS	$10a96,_epic_shot_project
	PL_P	$17eb2,_epic_shot_spawn
	PL_W	$17eb8,$4e71
	PL_P	$17f12,_epic_shot_retire
	ELSE
	PL_PSS	$14642+\2,\3_instruments,2
	PL_PSS	$178e2+\2,_epic_shot_first_list,2
	PL_PS	$12aa2+\2,_epic_shot_project
	PL_P	$19e32+\2,_epic_shot_spawn
	PL_W	$19e38+\2,$4e71
	PL_P	$19e92+\2,_epic_shot_retire
	ENDC
	PL_END
	ENDM

	EPIC_COCKPIT_PATCHES _epic_v2_cockpit_patches,0,_epic_cockpit,0,0,0,0,$25d82
	EPIC_COCKPIT_PATCHES _epic_hd_cockpit_patches,EPIC_HD_VIEW_DELTA,_epic_cockpit,0,0,0,0,$27652

	EPIC_COCKPIT_PATCHES _epic_md_cockpit_patches,EPIC_MD_VIEW_DELTA,_epic_md_cockpit,EPIC_MD_EFFECT_DELTA,EPIC_MD_PROJECT_DELTA,EPIC_MD_PICK_DELTA,EPIC_MD_GRID_DELTA,$24030

EPIC_COCKPIT_ROUTINES:MACRO
\1_origin
	dc.w	$42e7                   ; move.w ccr,-(sp)
	lea	_epic_cockpit_mode(pc),a1
	lea	$511e+\2(a4),a0
	tst.b	(a1)
	bpl.s	.ready
	lea	_epic_camera_mixed(pc),a0
.ready
	movea.l	a0,a1
	move.w	(sp)+,ccr
	rts

\1_angles
	dc.w	$42e7                   ; move.w ccr,-(sp)
	movea.l	52(a0,d0.l),a0
	move.l	a0,-(sp)
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bmi.s	.mixed
	movea.l	(sp)+,a0
	move.w	(sp)+,ccr
	jmp	(a0)
.mixed
	addq.l	#6,sp
	movem.w	_epic_camera_mixed+12(pc),d0-d2
	movem.w	d0-d2,$245c+\4(a4)
	movea.l	_epic_view_matrix(pc),a0
	jmp	(a0)

; A4 is the game data base. A2 is the base for the viewport code offsets.
; Stable views use the audited angle callbacks and viewport paths.
\1_eligible
	moveq	#0,d1
	move.w	$2f1c+\2(a4),d1
	cmpi.w	#5,d1
	bhi.s	.out
	cmp.w	$2f1e+\2(a4),d1
	bne.s	.out
	tst.w	$1002+\3(a4)
	bne.s	.out
	tst.l	$0ffe+\3(a4)
	bne.s	.out
	move.l	a2,d0
	addi.l	#$177c2,d0
	cmp.l	$2440+\4(a4),d0
	beq.s	.camera
	addi.l	#$17854-$177c2,d0
	cmp.l	$2440+\4(a4),d0
	bne.s	.out
.camera
	move.l	a2,d0
	addi.l	#$174d4,d0
	add.w	d1,d1
	lea	_epic_cockpit_cameras(pc),a0
	move.w	(a0,d1.w),d1
	add.l	d1,d0
	move.w	$2f1c+\2(a4),d1
	lsl.w	#6,d1
	lea	$0e76+\3(a4),a0
	tst.w	50(a0,d1.w)
	bne.s	.out
	cmp.l	52(a0,d1.w),d0
	bne.s	.out
	cmpi.w	#5,$2f1c+\2(a4)
	bne.s	.eligible
	tst.w	16(a0,d1.w)
	bne.s	.out
	tst.l	$0fc2+\3(a4)
	bne.s	.out
.eligible
	moveq	#0,d0
.out
	rts

; The native tick has set up the committed view. On a stable cockpit pass
; advance effects and commit the viewport mask and buffer alias before
; leaving drawing to the scheduler.
\1_stage
	pea	0.w
	movem.l	d0-d6/a0-a2,-(sp)
	dc.w	$42e7                   ; move.w ccr,-(sp)
	movea.l	_epic_view_base(pc),a2
	lea	_epic_cockpit_mode(pc),a1
	tst.b	(a1)
	bpl.s	.tick
	; Camera setup and texture painting are done. The backdrop can now
	; clear the old front buffer once the copper has switched away from it.
	bsr.w	\1_wait_buffer
	bra.w	.raster
.tick
	bsr.w	_epic_panel_reset
	bsr.w	\1_eligible
	bne.w	.invalidate
	cmpi.w	#4,$2f1c+\2(a4)
	bne.s	.snapshot
	; An external subview can change while the view number stays at four.
	; The target camera follows a different source when cycling targets.
	move.w	$101e+\3(a4),d0
	moveq	#0,d1
	cmpi.w	#7,d0
	bne.s	.source
	move.l	$5130+\2(a4),d1
.source
	lea	_epic_external_source(pc),a0
	cmp.w	(a0),d0
	bne.s	.cut
	cmp.l	2(a0),d1
	beq.s	.player
.cut
	clr.b	1(a1)
	move.w	d0,(a0)
	move.l	d1,2(a0)
.player
	lea	_epic_external_player(pc),a0
	movem.l	(a0),d2-d6
	movem.l	d2-d6,20(a0)
	movem.l	$50c0+\2(a4),d2-d4
	movem.l	d2-d4,(a0)
	move.l	$50d2+\2(a4),12(a0)
	move.w	$50d6+\2(a4),16(a0)
	bsr.w	_epic_view_cut
	tst.b	d0
	beq.s	.snapshot
	clr.b	1(a1)
.snapshot
	lea	_epic_camera_current(pc),a0
	movem.l	(a0),d2-d6
	movem.l	d2-d6,20(a0)
	movea.l	_epic_view_origin(pc),a2
	movem.l	(a2),d2-d4
	movea.l	_epic_view_base(pc),a2
	movem.l	d2-d4,(a0)
	move.l	$245c+\4(a4),12(a0)
	move.w	$2460+\4(a4),16(a0)
	tst.b	1(a1)
	beq.s	.seed
	; Seed a new pair after a large position discontinuity. Normal
	; player motion is bounded by the 512 speed cap.
	bsr.w	_epic_view_cut
	tst.b	d0
	beq.s	.detach
.seed
	; The native view setup is already committed. For a camera cut, draw
	; the new pose immediately without blending across the old view.
	lea	_epic_camera_current(pc),a0
	movem.l	(a0),d2-d6
	movem.l	d2-d6,20(a0)
	cmpi.w	#4,$2f1c+\2(a4)
	bne.s	.seeded
	lea	_epic_external_player(pc),a0
	movem.l	(a0),d2-d6
	movem.l	d2-d6,20(a0)
.seeded
	st	1(a1)
.detach
	move.b	#1,(a1)
	lea	_epic_cockpit_detached(pc),a0
	addq.l	#1,(a0)
	tst.w	$1004+\3(a4)
	bne.s	.scan
	tst.w	$1032+\3(a4)
	bne.s	.scan
	tst.l	$05a0(a4)
	beq.s	.effects
.scan
	movea.l	a2,a0
	adda.l	#$17892,a0
	jsr	(a0)
	movea.l	_epic_view_base(pc),a2
.effects
	bsr.w	_epic_effect_begin
	movea.l	_epic_effect_walker(pc),a0
	jsr	(a0)
\1_effects_done = *
	movea.l	_epic_view_base(pc),a2
	move.w	$2f1c+\2(a4),d0
	cmpi.w	#4,d0
	beq.s	.external
	add.w	d0,d0
	lea	$2efa+\2(a4),a0
	move.w	(a0,d0.w),$0ff6+\3(a4)
	bra.s	.mask
.external
	clr.w	$0ff6+\3(a4)
	lea	_epic_external_flash_active(pc),a0
	move.w	$2ef4+\2(a4),(a0)
	beq.s	.mask
	subq.w	#1,$2ef4+\2(a4)
.mask
	clr.w	$2f24+\2(a4)
	movea.l	_epic_view_buffer(pc),a0
	move.l	(a0),$c0.w
	adda.l	#$17d34,a2
	move.l	a2,42(sp)
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0-d6/a0-a2
	rts
.invalidate
	clr.b	1(a1)
.native
	lea	_epic_effect_end(pc),a0
	clr.l	(a0)
.raster
	bsr.w	_epic_hud_paint
	adda.l	#$17c08,a2
	move.l	a2,42(sp)
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0-d6/a0-a2
	movea.l	$2440+\4(a4),a0
	jmp	(a0)

; The panel callback has just rebuilt the dirty list. These three native
; callbacks list fixed rectangles below the viewport. The backdrop and
; overlay leave those pixels intact between draws of the same view.
; A native pass or the next world pass starts a new texture generation.
\1_panel
	pea	0.w
	movem.l	d0/a0-a1,-(sp)
	movea.l	_epic_view_base(pc),a0
	adda.l	#$17ad6,a0
	tst.w	$2f24+\2(a4)
	beq.w	.resume
	suba.w	#$17ad6-$17a66,a0
	move.b	_epic_cockpit_mode(pc),d0
	bpl.s	.resume
	lea	$12dac+\7-$17a66(a0),a1
	cmpa.l	56(a5),a1
	beq.s	.buffer
	lea	$12f50+\7-$17a66(a0),a1
	cmpa.l	56(a5),a1
	beq.s	.buffer
	lea	$12f6c+\7-$17a66(a0),a1
	cmpa.l	56(a5),a1
	bne.s	.resume
.buffer
	movea.l	_epic_view_buffer(pc),a1
	move.l	(a1),d0
	lea	_epic_panel_buffers(pc),a1
	cmp.l	(a1),d0
	beq.s	.cached
	cmp.l	4(a1),d0
	beq.s	.cached
	move.l	(a1),4(a1)
	move.l	d0,(a1)
	bra.s	.resume
.cached
	; The next overlay can write Chip from the CPU. Preserve the fence
	; the first rectangle would have supplied for any preceding blit.
	BLITWAIT
	clr.w	$2f24+\2(a4)
	adda.w	#$17ad6-$17a66,a0
.resume
	move.l	a0,12(sp)
	movem.l	(sp)+,d0/a0-a1
	rts
\1_panel_end = *

; On the tick, run the original candidate collection and pick once, with
; the committed camera and the same candidate order as the native view.
; During an extra draw the candidate list belongs to the mixed camera.
\1_pick_target
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bmi.s	.committed
	movea.l	_epic_view_base(pc),a0
	adda.l	#$1a2dc+\6,a0
	jmp	(a0)
.committed
	move.l	$1008+\3(a4),d0
	rts

; The candidate scan prefix ends here. Ordinary renderer calls continue
; through the native object and effect drawing path.
\1_end_target_scan
	lea	_epic_cockpit_mode(pc),a0
	cmpi.b	#1,(a0)
	beq.s	.done
	movea.l	_epic_view_base(pc),a0
	adda.l	#$178d6,a0
	move.l	a0,-(sp)
	move.l	$3fd2+\2(a4),d0
	lea	$2448+\4(a4),a0
.done
	rts

; Replay the external-view weapon flash at the age committed by the tick.
; Native frames still test and decrement the original counter in order.
\1_external_flash
	pea	0.w
	move.l	a0,-(sp)
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bmi.s	.saved
	tst.w	$2ef4+\2(a4)
	beq.s	.skip
	subq.w	#1,$2ef4+\2(a4)
	bra.s	.draw
.saved
	lea	_epic_external_flash_active(pc),a0
	tst.w	(a0)
	beq.s	.skip
.draw
	movea.l	_epic_view_base(pc),a0
	adda.l	#$1797e,a0
	bra.s	.resume
.skip
	movea.l	_epic_view_base(pc),a0
	adda.l	#$179ca,a0
.resume
	move.l	a0,4(sp)
	movea.l	(sp)+,a0
	rts

; Only an independent frame enters the epilogue without advancing the
; committed view and distance state. Its swap belongs to the scheduler.
\1_tail
	pea	0.w
	move.l	a0,-(sp)
	movea.l	_epic_view_base(pc),a0
	move.b	_epic_cockpit_mode(pc),d0
	bmi.s	.frame_done
	move.l	EPIC_WORLD_CLOCK+\2(a4),d0
	move.l	d0,d1
	adda.l	#$17d06,a0
	bra.s	.resume
.frame_done
	adda.l	#$17d8e,a0
.resume
	move.l	a0,4(sp)
	movea.l	(sp)+,a0
	rts

; A0/A1 and D1 are the scheduled tick field, live field clock and period.
; A publication made in the live field already owns the next scanout.
; Include the deadline field at alpha 1 with the finished pose pair.
\1_present
	move.b	_epic_cockpit_mode(pc),d0
	beq.w	.out
	move.b	_epic_presentation_mode(pc),d0
	cmpi.b	#2,d0                  ; verification with zero independent pictures
	beq.w	.out
	movem.l	d0-d7/a0-a6,-(sp)
	move.l	a0,a5
	move.l	a1,a6
	move.l	d1,d7
.next
	move.l	(a6),d0
	lea	_epic_cockpit_swap_field(pc),a0
	tst.b	_epic_cockpit_swap_pending-_epic_cockpit_swap_field(a0)
	beq.s	.target
	cmp.l	(a0),d0
	bne.s	.target
	addq.l	#1,d0                     ; the next scanout is already queued
.target
	sub.l	(a5),d0
	cmp.l	d7,d0
	bhs.s	.finished              ; tick due, deadline picture queued, or clock reset
	addq.w	#1,d0
	move.w	d7,d1
	bsr	\1_draw
	move.b	_epic_presentation_mode(pc),d0
	cmpi.b	#3,d0                  ; verification with at most one picture per tick
	beq.s	.finished
	bra.s	.next
.finished
	; Only overlap a tick with a swap that owns its deadline field.
	; The native instrument pass will retire that swap before display writes.
	lea	_epic_cockpit_swap_field(pc),a0
	tst.b	_epic_cockpit_swap_pending-_epic_cockpit_swap_field(a0)
	beq.s	.leave
	move.l	(a6),d0
	cmp.l	(a0),d0
	bne.s	.retire
	sub.l	(a5),d0
	addq.l	#1,d0
	cmp.l	d7,d0
	beq.s	.leave
.retire
	bsr.w	\1_wait_buffer
.leave
	lea	_epic_cockpit_mode(pc),a0
	clr.b	(a0)
	movem.l	(sp)+,d0-d7/a0-a6
.out
	rts

; Use native projection, clipping, sorting and planar drawing. Feed the
; interpolated pose to the renderer without changing the player record.
; Preserve the committed camera outputs for the next tick.
\1_draw
	movem.l	d6-d7/a5-a6,-(sp)
	bsr.w	_epic_hud_paint
	movea.l	_epic_view_base(pc),a5
	lea	_epic_cockpit_mode(pc),a0
	st	(a0)
	lea	_epic_actor_fraction(pc),a0
	move.w	d0,(a0)+
	move.w	d1,(a0)
	lea	_epic_actor_dynamic_grid(pc),a0
	lea	$3fd6+\2(a4),a1
	move.l	a1,(a0)
	lea	_epic_projection_end(pc),a0
	lea	_epic_projection_saves(pc),a1
	move.l	a1,(a0)
	movea.l	_epic_view_origin(pc),a3
	movem.l	(a3),d2-d4
	movem.l	d2-d4,-(sp)
	movem.l	$2448+\4(a4),d2-d4
	movem.l	d2-d4,-(sp)
	movem.l	$50d8+\2(a4),d2-d4
	movem.l	d2-d4,-(sp)
	movem.l	$2f24+\2(a4),d2-d7/a0-a2
	movem.l	d2-d7/a0-a2,-(sp)
	movem.l	$2f48+\2(a4),d2-d5
	movem.l	d2-d5,-(sp)
	move.w	$0ff6+\3(a4),-(sp)
	lea	_epic_camera_mixed(pc),a0
	lea	_epic_camera_previous(pc),a1
	lea	_epic_camera_current(pc),a2
	bsr.w	_epic_mix_view_pose
	cmpi.w	#4,$2f1c+\2(a4)
	bne.s	.viewport
	; The external view also projects the player craft and its flash.
	; Stage their render inputs until rasterization and projection restore.
	movem.l	$50c0+\2(a4),d2-d5/a0-a1
	movem.l	d2-d5/a0-a1,-(sp)
	movem.l	$50ee+\2(a4),d2-d5/a0-a1
	movem.l	d2-d5/a0-a1,-(sp)
	lea	_epic_external_mixed(pc),a0
	lea	_epic_external_previous(pc),a1
	lea	_epic_external_player(pc),a2
	bsr.w	_epic_mix_view_pose
	lea	_epic_external_mixed(pc),a0
	movem.l	(a0)+,d2-d4
	movem.l	d2-d4,$50c0+\2(a4)
	move.l	(a0)+,$50d2+\2(a4)
	move.w	(a0),$50d6+\2(a4)
.viewport
	movea.l	a5,a0
	adda.l	#$17b2c,a0
	jsr	(a0)
	bsr.w	_epic_restore_projection
	cmpi.w	#4,$2f1c+\2(a4)
	bne.s	.restore_view
	movem.l	(sp)+,d2-d5/a0-a1
	movem.l	d2-d5/a0-a1,$50ee+\2(a4)
	movem.l	(sp)+,d2-d5/a0-a1
	movem.l	d2-d5/a0-a1,$50c0+\2(a4)
.restore_view

	; Restore the committed camera and cockpit scratch, including the
	; matrix used by the next game's pass.
	move.w	(sp)+,$0ff6+\3(a4)
	movem.l	(sp)+,d2-d5
	movem.l	d2-d5,$2f48+\2(a4)
	lea	$2f24+\2(a4),a0
	moveq	#8,d0
.restore_dirty
	move.l	(sp)+,(a0)+
	dbra	d0,.restore_dirty
	movem.l	(sp)+,d0-d2
	movem.l	d0-d2,$50d8+\2(a4)
	movem.l	(sp)+,d0-d2
	movem.l	d0-d2,$2448+\4(a4)
	movem.l	(sp)+,d0-d2
	movea.l	_epic_view_origin(pc),a0
	movem.l	d0-d2,(a0)
	movem.w	_epic_camera_current+12(pc),d0-d2
	movem.w	d0-d2,$245c+\4(a4)
	movea.l	_epic_view_matrix(pc),a0
	jsr	(a0)

	bsr.w	_epic_wait_publish
	move.w	d0,-(sp)
	movea.l	a5,a0
	adda.l	#$17afe,a0
	jsr	(a0)
	lea	_epic_cockpit_swap_field(pc),a0
	move.l	EPIC_WORLD_CLOCK+\2(a4),(a0)
	st	_epic_cockpit_swap_pending-_epic_cockpit_swap_field(a0)
	lea	_epic_cockpit_frames(pc),a0
	addq.l	#1,(a0)
	move.w	(sp)+,sr
	movem.l	(sp)+,d6-d7/a5-a6
	rts

; Rejoin the instrument routine at its third call. The first two original
; calls can update a cockpit texture and start blits.
\1_instruments
	movem.l	d0/a0,-(sp)
	bsr.w	\1_wait_buffer
	movem.l	(sp)+,d0/a0
	movea.l	_epic_view_base(pc),a0
	adda.l	#$142f4+\7,a0
	jsr	(a0)
	movea.l	_epic_view_base(pc),a0
	adda.l	#$143dc+\7,a0
	jmp	(a0)

; The IRQ consumes this flash request at the next VBlank. A tick in the
; swap gap must queue it after the VBlank that publishes the pending swap.
\1_request_flash
	movem.l	d0/a0,-(sp)
	dc.w	$42e7                   ; move.w ccr,-(sp), 68010+
	bsr.w	\1_wait_buffer
	movea.l	_epic_cockpit_flash_flag(pc),a0
	st	(a0)
	move.w	(sp)+,ccr
	movem.l	(sp)+,d0/a0
	rts

; The publication guard keeps the native copper request ahead of VBlank. Its
; old scanout buffer and copper list can be reused as soon as VBlank runs.
\1_wait_buffer
	lea	_epic_cockpit_swap_field(pc),a0
	tst.b	_epic_cockpit_swap_pending-_epic_cockpit_swap_field(a0)
	beq.s	.ready
	move.l	(a0),d0
\1_retire_poll = *
	cmp.l	EPIC_WORLD_CLOCK+\2(a4),d0
	beq.s	\1_retire_poll
\1_retire_polled = *
	addq.l	#1,d0
	move.l	d0,$0a14+\5(a4)          ; native frame field at retirement
	clr.b	_epic_cockpit_swap_pending-_epic_cockpit_swap_field(a0)
.ready
	rts

	ENDM

	EPIC_COCKPIT_ROUTINES _epic_cockpit,0,0,0,0,0,0
	EPIC_COCKPIT_ROUTINES _epic_md_cockpit,EPIC_MD_WORLD_DELTA,EPIC_MD_CONTROLS_DELTA,EPIC_MD_CAMERA_DELTA,4,EPIC_MD_PICK_DELTA,EPIC_MD_INSTRUMENT_DELTA

_epic_panel_reset
	lea	_epic_panel_buffers(pc),a0
	clr.l	(a0)+
	clr.l	(a0)
	rts

_epic_panel_buffers
	dc.l	0,0

_epic_cockpit_flash_flag
	dc.l	0

_epic_view_cut
	moveq	#2,d3
.axis
	move.l	(a0)+,d4
	sub.l	16(a0),d4
	bvs.s	.cut
	cmpi.l	#2048,d4
	bgt.s	.cut
	cmpi.l	#-2048,d4
	blt.s	.cut
	dbra	d3,.axis
	moveq	#0,d0
	rts
.cut
	moveq	#1,d0
	rts

; A0 is the mixed pose, A1 and A2 are the previous and current poses.
; The tick bounds positional differences before this word multiply.
_epic_mix_view_pose
	moveq	#2,d5
.position
	move.l	(a2)+,d2
	sub.l	(a1),d2
	muls.w	d0,d2
	divs.w	d1,d2
	ext.l	d2
	add.l	(a1)+,d2
	move.l	d2,(a0)+
	dbra	d5,.position
	moveq	#2,d5
.angle
	move.w	(a2)+,d2
	sub.w	(a1),d2
	muls.w	d0,d2
	divs.w	d1,d2
	add.w	(a1)+,d2
	move.w	d2,(a0)+
	dbra	d5,.angle
	rts

EPIC_PUBLISH_FIRST = 8
EPIC_PUBLISH_MARGIN = 8          ; complete lines for the native swap and field stamp

; Finish blitting and wait with interrupts enabled. Recheck with interrupts
; masked so the copper request and its field stamp both precede the reload.
; D0 returns the saved SR for the caller to restore after publication.
_epic_wait_publish
	BLITWAIT
	move.l	d1,-(sp)
	move.w	sr,-(sp)
	move.w	#312-EPIC_PUBLISH_MARGIN-EPIC_PUBLISH_FIRST,d1
	move.l	_monitor(pc),d0
	cmpi.l	#NTSC_MONITOR_ID,d0
	bne.s	.beam
	move.w	#262-EPIC_PUBLISH_MARGIN-EPIC_PUBLISH_FIRST,d1
.beam
	bsr.s	.in_window
	bhs.s	.beam
	ori.w	#$0700,sr
	bsr.s	.in_window
	bhs.s	.retry
	move.w	(sp)+,d0
	move.l	(sp)+,d1
	rts
.retry
	move.w	(sp),sr
	bra.s	.beam
.in_window
	move.l	$dff004,d0
	lsr.l	#8,d0
	andi.w	#$01ff,d0
	; Reject a long read split by the field wrap (old V8, new low byte).
	btst	#8,d0
	beq.s	.range
	btst	#0,$dff005
	bne.s	.range
	moveq	#0,d0
.range
	subq.w	#EPIC_PUBLISH_FIRST,d0
	cmp.w	d1,d0
	rts

_epic_cockpit_mode
	dc.b	0                    ; ordinary, deferred (+1), presentation (-1)
_epic_cockpit_history
	dc.b	0
_epic_cockpit_frames
	dc.l	0
_epic_cockpit_detached
	dc.l	0
_epic_cockpit_swap_field
	dc.l	0
_epic_cockpit_swap_pending
	dc.b	0,0
_epic_camera_current
	dcb.b	20,0
_epic_camera_previous
	dcb.b	20,0
_epic_camera_mixed
	dcb.b	18,0
_epic_external_source
	dc.w	-1
	dc.l	0
_epic_external_flash_active
	dc.w	0
_epic_external_player
	dcb.b	20,0
_epic_external_previous
	dcb.b	20,0
_epic_external_mixed
	dcb.b	18,0
_epic_cockpit_cameras
	dc.w	0,$174f4-$174d4,$17522-$174d4,$17548-$174d4
	dc.w	$17570-$174d4,0
_epic_view_base
	dc.l	0
_epic_view_origin
	dc.l	0
_epic_view_matrix
	dc.l	0
_epic_view_buffer
	dc.l	0
_epic_effect_walker
	dc.l	0
_epic_effect_projector
	dc.l	0

	include	"effects.i"
	include	"projection.i"
	include	"actors.i"
