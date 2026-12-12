; Enhanced framerate, step 4: two frames between the simulation steps (docs/open-work.md).
;
; The step's frame $1124 runs its simulation, then at $1192 (the jsr to $f770 that
; starts the drawing) bl_hook draws up to two in-between frames before the exact
; drawing runs on. Each in-between frame:
;   - writes the objects' poses (position, angles, matrix) and the outside camera
;     blended k/3 of the way from the last step's to this step's (k = 1, 2), and runs
;     the view's matrix code and the camera position on them ($22074 or $22188, $f45e);
;   - draws the 3D view's calls ($f770 to $fbcc, the outside view's speed and altitude
;     text, $1fc58, $1fab6), not the instruments: the first frame borrows the panel rows
;     from the buffer on screen (the step's exact frame) and stashes its own, put back
;     before the exact frame draws there;
;   - restores hunks 71 and 72, except what the VBL server and the swap write;
;   - is shown at the field tick_l after the last step's plus k.
; So the exact frame of every step draws on the state the original's does, and the
; picture lags the simulation by one step. Two frames or none: the exact frames then
; alternate buffers as the original's do. They are left out when they would not fit
; before their fields (measured), at camera cuts, view changes and pause.

	machine	mc68020		; runs on a 68020 or better only

H71		= $3a6e8		; PatchSeg offset of hunk 71 (the globals)
NOBJ		= 17			; object table records ($3b23c, 512 bytes each)
PANEL_Y		= 145			; the panel's first row at most: the 3D view ends at row
					; $3aa3c (144 in the cockpit, 167 outside)
PLANE_BYTES	= 40*200
PANEL_OFF	= PANEL_Y*40
PANEL_LEN	= (200-PANEL_Y)*40
FIELD_LINES	= 313
SWAP_LINE	= 240			; about where WaitBOVP returns in a field

; snapshot record per object
SR_TYPE		= 0			; +$62
SR_TX		= 2			; +$06, +$08: the tile
SR_TS		= 6			; +$0a: the quarter tile
SR_POS		= 8			; +$14, +$18, +$1c
SR_ANG		= 20			; +$66, +$68, +$6a
SR_SIZE		= 64			; (a power of two: bl_run)
; camera after the records
SC_KEY		= 0			; 8 bytes, a difference means no blending
SC_TILE		= 8			; $3aa04, $3aa06: the terrain's tile
SC_POS		= 12			; $3acea-$3acfe: the outside camera, 6 longs
SC_ANG		= 36			; $3ab4c, $3ab4e
SC_TQ		= 40			; $3a908, $3a909: the tile's and the quarter's index
SC_SIZE		= 44
CUT_ANG		= 1800			; a camera angle step above this (22.5 degrees) is a cut
CUT_HOLD	= 0			; and the steps after a cut without in-between frames
SNAP_SIZE	= NOBJ*SR_SIZE+SC_SIZE

; --- set up: resolve the addresses, allocate the buffers (from _patchexe) ---
; < a1 = pl_enhanced was applied; d0-d1/a0-a1 trashed
bl_init
	movem.l	d2-d3/a2-a3/a6,-(a7)
	lea	bl_addrs(pc),a2
	lea	bl_addrs_end(pc),a3
.res	move.l	(a2),d0
	bsr	seg_off
	tst.l	d0
	beq	.fail
	move.l	d0,(a2)+
	cmp.l	a3,a2
	bne.b	.res
	; hunk sizes
	move.l	a_h71(pc),a0
	move.l	-8(a0),d0		; segment's alloc size (data at seg+4)
	subq.l	#8,d0
	lea	h71_len(pc),a1
	move.l	d0,(a1)
	move.l	a_h73(pc),a0
	move.l	-8(a0),d0
	subq.l	#8,d0
	lea	h73_len(pc),a1
	move.l	d0,(a1)
	move.l	a_h72(pc),a0
	move.l	-8(a0),d0
	subq.l	#8,d0
	lea	h72_len(pc),a1
	move.l	d0,(a1)
	move.l	a_h72(pc),d1
	add.l	d0,d1
	sub.l	a_h72e(pc),d1
	move.l	d1,h72e_len-h72_len(a1)
	; one block: saved state (hunk 72 from $43300 only), panel stash, two snapshots
	move.l	d1,d0
	add.l	h71_len(pc),d0
	add.l	h73_len(pc),d0
	add.l	#8*PANEL_LEN+2*SNAP_SIZE+16,d0
	move.l	d0,d2
	move.l	#MEMF_PUBLIC|MEMF_CLEAR,d1
	move.l	4.w,a6
	jsr	_LVOAllocMem(a6)
	tst.l	d0
	beq	.fail
	addq.l	#3,d0
	and.w	#-4,d0
	lea	bl_save(pc),a0
	move.l	d0,(a0)
	add.l	h71_len(pc),d0
	add.l	h72e_len(pc),d0
	add.l	h73_len(pc),d0
	addq.l	#3,d0
	and.w	#-4,d0
	lea	bl_stash(pc),a0
	move.l	d0,(a0)
	add.l	#8*PANEL_LEN,d0
	lea	bl_prev(pc),a0
	move.l	d0,(a0)
	add.l	#SNAP_SIZE,d0
	lea	bl_cur(pc),a0
	move.l	d0,(a0)
	IFD	BLDIFF
	move.l	a_h62(pc),a0		; where a debugger breaks: a blend frame's start and end
	lea	bl_frame(pc),a1
	move.l	a1,16(a0)
	lea	bl_restore(pc),a1
	move.l	a1,20(a0)
	ENDC
	move.l	a_h62(pc),a0		; development: the tools find the counters here
	lea	shown(pc),a1
	move.l	a1,24(a0)
	; the hook
	move.l	_seglist(pc),a1
	lea	pl_blend(pc),a0
	move.l	_resload(pc),a2
	jsr	resload_PatchSeg(a2)
.fail	movem.l	(a7)+,d2-d3/a2-a3/a6
	rts

pl_blend
	PL_START
	PL_PS	$01192,bl_hook		; jsr $f770, the drawing's first call
	PL_PS	$082c6,bl_swapview	; the swap's LoadView: the palette first (bl_pal)
	PL_PSS	$22366,lk_hook,6	; bsr $225b8, movem.l d4-d6,$3ab40: a look direction's camera
	PL_END

; < d0 = PatchSeg offset  > d0 = address, 0 past the end
seg_off
	movem.l	d1/a0,-(a7)
	move.l	_seglist(pc),d1
.next	lsl.l	#2,d1
	move.l	d1,a0
	move.l	-4(a0),d1
	subq.l	#8,d1			; data bytes
	cmp.l	d1,d0
	blo.b	.in
	sub.l	d1,d0
	move.l	(a0),d1
	bne.b	.next
	moveq	#0,d0
	bra.b	.out
.in	add.l	a0,d0
	addq.l	#4,d0
.out	movem.l	(a7)+,d1/a0
	rts

; a call of a routine that draws into the view: into the shadow (raster.s rs_ins)
VIEWCALL	MACRO
	IFND	NORASTER
	bsr	rs_ins
	ELSE
	jsr	(a0)
	ENDC
	ENDM

; measurement build (SECT): lines per section, summed, and the times entered
; (f18.py sect); all registers and the flags kept
SEC_IN	MACRO
	IFD	SECT
	movem.l	d0/a0,-(a7)
	move	ccr,-(a7)
	bsr	now_rel
	lea	sec_t+4*\1(pc),a0
	move.l	d0,(a0)
	move	(a7)+,ccr
	movem.l	(a7)+,d0/a0
	ENDC
	ENDM
SEC_OUT	MACRO
	IFD	SECT
	movem.l	d0/a0,-(a7)
	move	ccr,-(a7)
	bsr	now_rel
	sub.l	sec_t+4*\1(pc),d0
	lea	sec_acc+4*\1(pc),a0
	add.l	d0,(a0)
	addq.l	#1,12*4(a0)
	move	(a7)+,ccr
	movem.l	(a7)+,d0/a0
	ENDC
	ENDM

; --- the hook at $1192, in the step's frame after its simulation ---
bl_hook
	movem.l	d0-d7/a0-a6,-(a7)
	SEC_OUT	11
	bsr	bl_run
	movem.l	(a7)+,d0-d7/a0-a6
	move.l	a_f770(pc),-(a7)	; on to $f770, which returns to $1198
	rts

; at the swap of an exact frame that reloaded terrain tiles, outside: the view drawn again
; from the same state, without the reload. The reload ($f770 with $3a910 set) loads the
; tiles and leaves that frame without its objects, so at each camera jump (a cut, or the
; demo moving its camera) the original showed the new view without the aircraft for a
; frame or two. The redraw is an in-between frame at the step's own poses (k = 3) with the
; panel rows left as the exact frame drew them; then the state is the exact frame's again
ex_redraw
	movem.l	d0-d7/a0-a6,-(a7)
	move.l	a_h71(pc),a5
	tst.b	$3a83d-H71(a5)		; outside
	beq	.out
	tst.b	$3a8ee-H71(a5)		; not with the instruments over it (they draw into the panel)
	bne	.out
	move.l	a_h71(pc),a0
	move.l	bl_save(pc),a1
	move.l	h71_len(pc),d0
	bsr	copy
	move.l	a_h72e(pc),a0
	move.l	h72e_len(pc),d0
	bsr	copy
	move.l	a_h73(pc),a0
	move.l	h73_len(pc),d0
	bsr	copy
	lea	bl_redraw(pc),a0
	st	(a0)
	move.l	bl_k(pc),-(a7)
	lea	bl_k(pc),a0
	move.l	tick_l(pc),(a0)
	bsr	bl_frame
	lea	bl_k(pc),a0
	move.l	(a7)+,(a0)
	bsr	bl_restore
	lea	bl_redraw(pc),a0
	clr.b	(a0)
.out	movem.l	(a7)+,d0-d7/a0-a6
	rts

; outside, an in-between frame that reloaded terrain for its tile is drawn again without the reload,
; on the state it left (as ex_redraw does the exact frame; bl_restore follows): a frame
; that reloads leaves out the objects (the aircraft for a field at a camera tile edge)
bl_again
	move.b	bl_trl(pc),d0		; (not bl_cross's: those keep their objects)
	beq.b	.no
	move.l	a_h71(pc),a5
	tst.b	$3a83d-H71(a5)
	beq.b	.no
	tst.b	$3a8ee-H71(a5)
	bne.b	.no
	lea	bl_redraw(pc),a0
	st	(a0)
	bsr	bl_frame
	lea	bl_redraw(pc),a0
	clr.b	(a0)
.no	rts

bl_run
	move.l	a_h71(pc),a5
	move.l	bl_cur(pc),a1
	bsr	bl_snap
	lea	bl_reload(pc),a0	; the exact frame reloads terrain tiles ($f770)
	tst.b	$3a910-H71(a5)
	sne	(a0)
	lea	bl_valid(pc),a0
	tst.b	(a0)
	st	(a0)
	beq	.none
	IFD	NOBLEND
	bra	.none			; check build: the allocations, no blending
	ENDC
	tst.b	$3a866-H71(a5)		; paused
	bne	.none
	cmp.w	#PANEL_Y-1,$3aa3c-H71(a5)	; a taller panel than the stash holds
	blo	.none
	move.l	bl_prev(pc),a0
	move.l	bl_cur(pc),a1
	lea	NOBJ*SR_SIZE+SC_KEY(a0),a0
	lea	NOBJ*SR_SIZE+SC_KEY(a1),a1
	cmpm.l	(a0)+,(a1)+
	bne	.cut
	cmpm.l	(a0)+,(a1)+
	bne	.cut
	; the terrain's tile: the in-between frames take theirs from their blended poses
	; (bl_tile), and reload the tiles where the step does (its exact frame reloads)
	lea	ld_tile(pc),a2
	move.l	(a0)+,d0		; the last step's: what the tiles were loaded for
	move.l	d0,(a2)
	move.w	SC_TQ-SC_POS(a0),ld_tq-ld_tile(a2)
	cmp.l	(a1),d0
	bne.b	.tchg
	move.w	SC_TQ-SC_TILE(a1),d0
	cmp.w	SC_TQ-SC_POS(a0),d0
.tchg	sne	d0
	addq.l	#4,a1
	and.b	bl_reload(pc),d0
	move.b	d0,bl_tchg-ld_tile(a2)
	; a camera cut changes none of the key: the outside camera's angles jump (the demo's
	; cuts 5045 and 6960 of 28800; its motion at most about 300 a step)
	moveq	#2-1,d1
.cang	move.w	SC_ANG-SC_POS(a1),d0
	sub.w	SC_ANG-SC_POS(a0),d0
	bpl.b	.cpos
	neg.w	d0
.cpos	cmp.w	#28800-CUT_ANG,d0	; the long way round across the wrap
	bhi.b	.cnext
	cmp.w	#CUT_ANG,d0
	bhi	.cut
.cnext	addq.l	#2,a0
	addq.l	#2,a1
	dbf	d1,.cang
	; the steps just after a cut: the exact frames alone (the game draws the objects a
	; step or two late after one, and in-between frames there showed them between frames
	; without them)
	lea	bl_hold(pc),a0
	tst.b	(a0)
	beq.b	.go
	subq.b	#1,(a0)
	bra	.none
.go
	; the in-between frames: as many as fit before the exact frame's field, each blended
	; for the field it is shown in (bl_pick); none fitting is no different from a fast step
	bsr	bl_pick
	beq	.none
	move.l	a_h71(pc),a5		; the buffer on screen holds the last exact frame
	moveq	#1,d1
	sub.w	$3a724-H71(a5),d1
	lea	ex_idx(pc),a0
	move.w	d1,(a0)
	lea	bl_k(pc),a0
	move.l	d0,(a0)
	; save the state once
	SEC_IN	2
	move.l	a_h71(pc),a0
	move.l	bl_save(pc),a1
	move.l	h71_len(pc),d0
	bsr	copy
	move.l	a_h72e(pc),a0		; hunk 72 from $43300: the instruments' lists; before
	move.l	h72e_len(pc),d0		; it the drawing's own work buffers, not kept
	bsr	copy
	move.l	a_h73(pc),a0
	move.l	h73_len(pc),d0
	bsr	copy
	SEC_OUT	2
	bsr	now_rel
	lea	t_start(pc),a0
	move.l	d0,(a0)
	bra.b	.frame1
.frame	bsr	now_rel
	lea	t_start(pc),a0
	move.l	d0,(a0)
.frame1
	SEC_IN	1
	bsr	bl_frame
	bsr	bl_again
	SEC_OUT	1
	SEC_IN	0
	bsr	bl_restore
	SEC_OUT	0
	bsr	now_rel
	sub.l	t_start(pc),d0
	lea	cost_b(pc),a0
	move.l	d0,(a0)
	move.w	tick_last(pc),d0	; shown at its field
	add.w	bl_k+2(pc),d0
	bsr	bl_swap
	bsr	bl_pick
	beq.b	.drawn
	lea	bl_k(pc),a0
	move.l	d0,(a0)
	bra	.frame
.drawn	move.l	a_24038(pc),a0		; the back buffer's plane pointers
	jsr	(a0)
	bra.b	.none
.cut	lea	bl_hold(pc),a0
	move.b	#CUT_HOLD,(a0)
.none	SEC_IN	5
	bsr	panel_exact
	SEC_OUT	5
	; this step's poses are the next one's start
	move.l	bl_cur(pc),a0
	move.l	bl_prev(pc),a1
	move.l	#SNAP_SIZE,d0
	bsr	copy
	bsr	now_rel
	lea	t_hook(pc),a0
	move.l	d0,(a0)
	rts

; the field (after the last step's) the next in-between frame can be shown in: the first
; after its predicted end (its last measured cost, or the exact frame's before any) and
; after the last one shown, as long as it is before the exact frame's (tick_l) and
; the exact frame still fits by then
; > D0.l the field 1..tick_l-1, 0 none (Z set); d1-d2/a0 trashed
bl_pick
	IFD	BLFORCE
	move.w	pub_field(pc),d0	; measurement build: fields 1, 2 always
	sub.w	tick_last(pc),d0
	ext.l	d0
	addq.l	#1,d0
	cmp.l	tick_l(pc),d0
	bhs.b	.no
	tst.l	d0
	rts
	ENDC
	move.l	cost_b(pc),d1
	bne.b	.known
	move.l	cost_e(pc),d1
.known	bsr	now_rel
	add.l	d1,d0			; its end
	move.l	d0,d1			; and the exact frame's: the last reloading one's
	lea	bl_reload(pc),a0	; when it reloads terrain
	tst.b	(a0)
	beq.b	.ce
	tst.l	cost_r-bl_reload(a0)
	beq.b	.cr
	add.l	cost_r-bl_reload(a0),d1
	bra.b	.cx
.cr	add.l	#128,d1			; none yet
.ce	add.l	cost_e(pc),d1
.cx	move.l	tick_l(pc),d2
	mulu.w	#FIELD_LINES,d2
	add.l	#SWAP_LINE,d2
	cmp.l	d2,d1
	bgt.b	.no			; the exact frame would miss its field
	sub.l	#SWAP_LINE-FIELD_LINES+1,d0
	bpl.b	.pos
	moveq	#0,d0
.pos	divu.w	#FIELD_LINES,d0
	ext.l	d0			; the first field whose swap comes after its end
	bne.b	.one
	moveq	#1,d0
.one	move.w	pub_field(pc),d1	; and after the last one shown
	sub.w	tick_last(pc),d1
	addq.w	#1,d1
	ext.l	d1
	cmp.l	d1,d0
	bge.b	.after
	move.l	d1,d0
.after	cmp.l	tick_l(pc),d0
	bhs.b	.no
	tst.l	d0
	rts
.no	moveq	#0,d0
	rts

; one in-between frame; d7 = k
bl_frame
	move.l	a_h71(pc),a5
	move.l	bl_k(pc),d7
	bsr	bl_blend
	lea	bl_trl(pc),a0
	clr.b	(a0)
	move.b	bl_redraw(pc),d0
	bne.b	.tdone
	bsr	bl_tile			; before the camera code, as $f54e in the step
	lea	bl_trl(pc),a0
	sne	(a0)
.tdone	; the view's matrices and the camera position from the blended poses
	lea	bl_infr(pc),a0
	st	(a0)
	tst.b	$3a83d-H71(a5)
	bne.b	.out
	move.l	a_22074(pc),a0
	bra.b	.view
.out	move.l	a_22188(pc),a0
.view	jsr	(a0)
	lea	bl_infr(pc),a0
	clr.b	(a0)
	move.l	a_f45e(pc),a0
	jsr	(a0)
	move.l	a_24038(pc),a0
	jsr	(a0)
	move.l	a_h71(pc),a5
	bsr	panel_save
	; $1192-$1274 less the simulation's $19a5e
	move.l	a_h71(pc),a5
	; a step that reloads the terrain ($3a910, or the blended camera's $f45e) reloads it
	; here too: the reload also gathers the tiles' object lists, and an object just past
	; a tile edge is in none of the old ones. The reload's work buffers stay, hunks 71
	; and 73 go back (bl_restore), and the exact frame reloads again. Not ex_redraw:
	; it draws after the exact frame's reload, without one
	move.b	bl_redraw(pc),d0
	bne.b	.norl
	move.b	bl_trl(pc),d0
	bne.b	.rl
	move.b	bl_cross(pc),d0
	beq.b	.norl
.rl	lea	ld_tile(pc),a0		; the tiles now loaded
	move.l	$3aa04-H71(a5),(a0)
	move.w	$3a908-H71(a5),ld_tq-ld_tile(a0)
	bra.b	.draw
.norl	clr.b	$3a910-H71(a5)
.draw	move.l	a_f770(pc),a0
	jsr	(a0)
	move.l	a_19d28(pc),a0
	jsr	(a0)
	move.l	a_22e38(pc),a0
	jsr	(a0)
	move.l	a_h71(pc),a5
	tst.b	$3a953-H71(a5)
	beq.b	.gnd
	tst.b	$3a868-H71(a5)
	beq.b	.nognd
.gnd	move.l	a_1f19c(pc),a0
	jsr	(a0)
.nognd	move.l	a_231f6(pc),a0
	jsr	(a0)
	move.l	a_h71(pc),a5
	cmp.l	#$f8000000,$3ab1e-H71(a5)
	ble.b	.noobj
	move.l	a_fa24(pc),a0
	jsr	(a0)
	move.l	a_fa36(pc),a0
	jsr	(a0)
	move.l	a_1c0ec(pc),a0
	jsr	(a0)
	move.l	a_h71(pc),a5
	tst.b	$3a865-H71(a5)
	beq.b	.ord
	move.l	a_72dc(pc),a0
	jsr	(a0)
	bra.b	.noobj
.ord	move.l	a_1ad18(pc),a0
	jsr	(a0)
	tst.l	d0
	beq.b	.fb
	move.l	a_72dc(pc),a0
	jsr	(a0)
	move.l	a_fbcc(pc),a0
	jsr	(a0)
	bra.b	.noobj
.fb	move.l	a_fbcc(pc),a0
	jsr	(a0)
	move.l	a_72dc(pc),a0
	jsr	(a0)
.noobj	; the outside view's speed and altitude text ($13f8), or the cockpit's HUD
	IFND	NORASTER
	bsr	rs_shpause		; the 3D view drawn (raster.s)
	ENDC
	move.l	a_h71(pc),a5
	tst.b	$3a83d-H71(a5)
	beq.b	.hud
	move.b	bl_redraw(pc),d0		; ex_redraw: the panel rows stay the exact frame's
	bne	.notext
	tst.b	$3a8ee-H71(a5)
	beq	.text
.hud	move.w	$3a994-H71(a5),d0	; $12a4: no instruments for a viewed type $30
	ext.l	d0
	lsl.l	#8,d0
	add.l	d0,d0
	lea	$3b23c-H71(a5),a0
	cmp.b	#$30,$62(a0,d0.l)
	bne.b	.hudgo
	tst.b	$3a8ee-H71(a5)
	beq	.notext
.hudgo	lea	hud_calls(pc),a2
	moveq	#HUD_CALLS-1,d2
.hudl	move.l	(a2)+,a0
	movem.l	d2/a2,-(a7)
	cmp.w	#HUD_CALLS-1,d2
	beq.b	.hudr			; $25238: the panel's
	VIEWCALL
	bra.b	.hudn
.hudr	jsr	(a0)
.hudn	movem.l	(a7)+,d2/a2
	dbf	d2,.hudl
	bra	.notext
.text
	move.b	#1,$3a891-H71(a5)
	move.l	a_26a10(pc),a0
	jsr	(a0)
	move.l	a_26ade(pc),a0
	jsr	(a0)
	move.l	a_2697a(pc),a0
	jsr	(a0)
	move.l	a_h71(pc),a5
	cmp.b	#2,$3a95e-H71(a5)
	bne.b	.notext
	move.l	a_26db2(pc),a0
	jsr	(a0)
.notext	move.l	a_1fc58(pc),a0
	VIEWCALL
	move.l	a_1fab6(pc),a0
	VIEWCALL
	IFND	NORASTER
	bsr	rs_swapchk		; the shadow to the planes
	ENDC
	move.l	a_h71(pc),a5
	move.b	bl_redraw(pc),d0
	bne.b	.nofix
	SEC_IN	10
	bsr	panel_fix
	SEC_OUT	10
.nofix	rts

; before drawing an in-between frame into the back buffer: keep its own panel rows,
; once until its next exact frame (the HUD calls draw into the panel too)
panel_save
	move.b	bl_redraw(pc),d0
	bne.b	.kept
	move.w	$3a724-H71(a5),d3
	lea	st_active(pc),a0
	tst.b	(a0,d3.w)
	bne.b	.kept
	st	(a0,d3.w)
	bsr	panel_rows
	lea	st_off(pc),a0
	add.w	d3,a0
	add.w	d3,a0
	move.w	d4,(a0)			; this stash's rows
	bsr	back_planes
	bsr	stash_of
	moveq	#4-1,d2
.st	move.l	(a2)+,a0
	add.l	d4,a0
	move.l	d5,d0
	bsr	copy
	dbf	d2,.st
.kept	rts

; > D4.l the panel's offset in a plane (the row after the 3D view, $3aa3c), D5.l its bytes
panel_rows
	moveq	#0,d4
	move.w	$3aa3c-H71(a5),d4
	addq.w	#1,d4
	mulu.w	#40,d4
	move.l	#PLANE_BYTES,d5
	sub.l	d4,d5
	rts

; > D4.l, D5.l as panel_rows for the stash of buffer D3
stash_rows
	lea	st_off(pc),a0
	add.w	d3,a0
	add.w	d3,a0
	moveq	#0,d4
	move.w	(a0),d4
	move.l	#PLANE_BYTES,d5
	sub.l	d4,d5
	rts

; after drawing it: the panel rows of the last exact frame, from the buffer on screen,
; or from the stash when this is that buffer (then its own panel is back)
panel_fix
	move.w	$3a724-H71(a5),d3
	bsr	back_planes
	cmp.w	ex_idx(pc),d3
	beq.b	.own
	bsr	panel_rows
	moveq	#4-1,d2
.bor	move.l	(a3)+,a0
	move.l	(a2)+,a1
	add.l	d4,a0
	add.l	d4,a1
	move.l	d5,d0
	bsr	copy
	dbf	d2,.bor
	rts
.own	lea	st_active(pc),a0
	clr.b	(a0,d3.w)
	bsr	stash_rows
	bsr	stash_of
	move.l	a1,a0
	moveq	#4-1,d2
.un	move.l	(a2)+,a1
	add.l	d4,a1
	move.l	d5,d0
	bsr	copy
	dbf	d2,.un
	rts

; before an exact frame: its buffer's own panel back. With one in-between frame a step
; the exact frames all go to one buffer; the other's stash then misses what the game
; drew meanwhile on frames it believes alternate (instrument updates on two frames in a
; row, the full redraws after a view change): when that buffer next takes an exact
; frame, its panel rows and its radar list (the game's only per-buffer panel state,
; $437c8 + 40 * buffer) are those of the buffer with the last exact frame instead.
panel_exact
	move.l	a_h71(pc),a5
	move.w	$3a724-H71(a5),d3
	lea	st_stale(pc),a0
	tst.b	(a0,d3.w)
	beq.b	.stash
	clr.b	(a0,d3.w)
	lea	st_active(pc),a0
	clr.b	(a0,d3.w)
	bsr	panel_rows
	bsr	back_planes
	moveq	#4-1,d2
.cl	move.l	(a3)+,a0
	move.l	(a2)+,a1
	add.l	d4,a0
	add.l	d4,a1
	move.l	d5,d0
	bsr	copy
	dbf	d2,.cl
	move.l	a_h72e(pc),a0
	add.l	#$437c8-$43300,a0
	move.l	a0,a1
	tst.w	d3
	bne.b	.r1
	add.w	#40,a0			; from buffer 1's list to buffer 0's
	bra.b	.r
.r1	add.w	#40,a1
.r	moveq	#40,d0
	bsr	copy
	bra.b	.track
.stash	lea	st_active(pc),a0
	tst.b	(a0,d3.w)
	beq.b	.track
	clr.b	(a0,d3.w)
	bsr	stash_rows
	bsr	back_planes
	bsr	stash_of
	move.l	a1,a0
	moveq	#4-1,d2
.un	move.l	(a2)+,a1
	add.l	d4,a1
	move.l	d5,d0
	bsr	copy
	dbf	d2,.un
.track	; two exact frames in a row into this buffer: the other one's stash is stale
	move.w	$3a724-H71(a5),d3
	lea	ex_last(pc),a0
	cmp.w	(a0),d3
	bne.b	.alt
	lea	st_stale(pc),a1
	moveq	#1,d0
	sub.w	d3,d0
	st	(a1,d0.w)
.alt	move.w	d3,(a0)
	rts

; < d3 = buffer  > a1 = its stash
stash_of
	move.l	bl_stash(pc),a1
	tst.w	d3
	beq.b	.0
	add.l	#4*PANEL_LEN,a1
.0	rts


; > a2 = back buffer's 4 plane pointers, a3 = front's (by $3a724)
back_planes
	lea	$3a726-H71(a5),a2
	lea	$3a736-H71(a5),a3
	tst.w	$3a724-H71(a5)
	beq.b	.0
	exg	a2,a3
.0	rts

; the terrain's tile for the blended poses, as $f54e sets it before the step's drawing:
; the viewed object's tile words in the cockpit, the camera's position outside
; < a5 = hunk 71  > Z clear: the tiles loaded are not this tile's and the step reloads
; d0-d3/a0 trashed
bl_tile
	tst.b	$3a83d-H71(a5)
	bne.b	.out
	lea	$3b23c-H71(a5),a0
	adda.w	$3a996-H71(a5),a0
	move.w	$06(a0),d0
	move.w	$08(a0),d1
	move.b	$0a(a0),d2
	bra.b	.set
.out	move.l	$3acf6-H71(a5),d0
	move.l	$3acfe-H71(a5),d1
	and.l	#$1fffffff,d0
	and.l	#$1fffffff,d1
	swap	d0
	swap	d1
	asr.w	#4,d0			; quarter tiles
	asr.w	#4,d1
	bsr.b	.idx
	move.b	d3,d2
	asr.w	#2,d0			; tiles
	asr.w	#2,d1
.set	bsr.b	.idx			; d3: the tile's index
	move.w	d0,$3aa04-H71(a5)
	move.w	d1,$3aa06-H71(a5)
	move.b	d3,$3a908-H71(a5)
	move.b	d2,$3a909-H71(a5)
	tst.b	bl_tchg(pc)
	beq.b	.done
	move.l	ld_tile(pc),d3
	cmp.l	$3aa04-H71(a5),d3
	bne.b	.done
	move.w	ld_tq(pc),d3
	cmp.w	$3a908-H71(a5),d3
.done	rts				; Z clear: reload (bl_tchg and a new tile)
; d3 = 15 - 4*(d1&3) - (d0&3), as $f54e's
.idx	move.w	d1,d3
	and.w	#3,d3
	lsl.w	#2,d3
	move.w	d0,-(a7)
	and.w	#3,(a7)
	add.w	(a7)+,d3
	neg.w	d3
	add.w	#15,d3
	rts

; the poses of this step into the snapshot at a1
bl_snap
	movem.l	d2-d7/a2-a3,-(a7)
	lea	$3b23c-H71(a5),a0
	moveq	#NOBJ-1,d0
.rec	move.b	$62(a0),SR_TYPE(a1)
	move.l	$06(a0),SR_TX(a1)
	move.w	$0a(a0),SR_TS(a1)
	move.l	$14(a0),SR_POS(a1)
	move.l	$18(a0),SR_POS+4(a1)
	move.l	$1c(a0),SR_POS+8(a1)
	move.l	$66(a0),SR_ANG(a1)
	move.w	$6a(a0),SR_ANG+4(a1)
	lea	512(a0),a0
	lea	SR_SIZE(a1),a1
	dbf	d0,.rec
	; the camera key: a difference between two steps means no blending
	move.b	$3a83d-H71(a5),SC_KEY(a1)
	move.b	$3a86c-H71(a5),SC_KEY+1(a1)
	move.b	$3a85f-H71(a5),SC_KEY+2(a1)
	move.b	$3a869-H71(a5),SC_KEY+3(a1)
	move.w	$3a996-H71(a5),SC_KEY+4(a1)
	move.b	$3a97e-H71(a5),SC_KEY+6(a1)
	clr.b	SC_KEY+7(a1)
	move.w	$3aa04-H71(a5),SC_TILE(a1)
	move.w	$3aa06-H71(a5),SC_TILE+2(a1)
	movem.l	$3acea-H71(a5),d0-d5
	movem.l	d0-d5,SC_POS(a1)
	move.l	$3ab4c-H71(a5),SC_ANG(a1)
	move.w	$3a908-H71(a5),SC_TQ(a1)
	movem.l	(a7)+,d2-d7/a2-a3
	rts

; write the poses k/3 (d7) of the way from bl_prev to bl_cur into the live state
bl_blend
	lea	bl_cross(pc),a0
	clr.b	(a0)
	lea	bl_bl(pc),a0
	moveq	#NOBJ-1,d0
.clr	clr.b	(a0)+
	dbf	d0,.clr
	lea	$3b23c-H71(a5),a0
	move.l	bl_prev(pc),a1
	move.l	bl_cur(pc),a2
	moveq	#NOBJ-1,d6
.rec	tst.b	SR_TYPE(a2)
	beq	.skip
	move.b	SR_TYPE(a1),d0
	cmp.b	SR_TYPE(a2),d0
	bne	.skip
	; jumps of 2^20 units (5120 ft) a step are a teleport, not motion
	moveq	#3-1,d5
	moveq	#0,d4
.chk	move.l	SR_POS(a2,d4.w),d0
	sub.l	SR_POS(a1,d4.w),d0
	bpl.b	.pos
	neg.l	d0
.pos	cmp.l	#$100000,d0
	bhs	.skip
	addq.w	#4,d4
	dbf	d5,.chk
	; positions
	moveq	#0,d4
	moveq	#3-1,d5
.p	move.l	SR_POS(a2,d4.w),d0
	move.l	SR_POS(a1,d4.w),d1
	sub.l	d1,d0
	muls.l	d7,d0
	divs.l	tick_l(pc),d0
	add.l	d1,d0
	move.l	d0,$14(a0,d4.w)
	addq.w	#4,d4
	dbf	d5,.p
	; angles, 28800 a turn
	moveq	#0,d4
	moveq	#3-1,d5
.a	move.w	SR_ANG(a1,d4.w),d1
	move.w	SR_ANG(a2,d4.w),d2
	bsr	lerp_angle
	move.w	d0,$66(a0,d4.w)
	addq.w	#2,d4
	dbf	d5,.a
	; across a tile edge the tile words are the last step's while the blended position
	; ($14 x, $1c z: a quarter tile is 2^20) is still in its quarter tile: the object is
	; drawn only where its tile words say it is
	move.l	SR_TX(a1),d0
	move.w	SR_TS(a1),d1
	cmp.l	SR_TX(a2),d0
	bne.b	.tile
	cmp.w	SR_TS(a2),d1
	beq.b	.mat
.tile	lea	bl_cross(pc),a3
	st	(a3)
	move.l	SR_POS(a1),d2
	move.l	$14(a0),d3
	eor.l	d3,d2
	and.l	#$fff00000,d2
	bne.b	.mat
	move.l	SR_POS+8(a1),d2
	move.l	$1c(a0),d3
	eor.l	d3,d2
	and.l	#$fff00000,d2
	bne.b	.mat
	move.l	d0,$06(a0)
	move.w	d1,$0a(a0)
.mat	; the matrices from the blended angles, as the step builds them ($2202c: +$80
	; from +$66-+$6a, +$92 from their negations); blended element by element they are
	; not rotations, and the look directions' camera ($225b8) takes angles back out of
	; +$80: near straight down that turned the view back between the steps
	movem.l	d0-d7/a0-a3,-(a7)
	move.l	a0,a1
	movem.w	$66(a1),d4-d6
	move.l	a_22032(pc),a0
	jsr	(a0)
	movem.l	(a7)+,d0-d7/a0-a3
	lea	bl_bl+NOBJ-1(pc),a3
	sub.w	d6,a3
	st	(a3)
.skip	lea	512(a0),a0
	lea	SR_SIZE(a1),a1
	lea	SR_SIZE(a2),a2
	dbf	d6,.rec
	; the outside camera (a1/a2 at the camera now)
	lea	$3acea-H71(a5),a3
	moveq	#0,d4
	moveq	#6-1,d5
.c	move.l	SC_POS(a2,d4.w),d0
	move.l	SC_POS(a1,d4.w),d1
	sub.l	d1,d0
	muls.l	d7,d0
	divs.l	tick_l(pc),d0
	add.l	d1,d0
	move.l	d0,(a3,d4.w)
	addq.w	#4,d4
	dbf	d5,.c
	; $3acea and $3acf2 are the camera's x and z in its tile, -(x & $3fffff) of $3acf6
	; and $3acfe: across a tile edge they jump a tile, so from the blended ones
	move.l	a1,a3
	bsr.b	.rel
	bne.b	.ang
	move.l	a2,a3
	bsr.b	.rel
	bne.b	.ang
	move.l	$3acf6-H71(a5),d0
	and.l	#$3fffff,d0
	neg.l	d0
	move.l	d0,$3acea-H71(a5)
	move.l	$3acfe-H71(a5),d0
	and.l	#$3fffff,d0
	neg.l	d0
	move.l	d0,$3acf2-H71(a5)
.ang	lea	$3ab4c-H71(a5),a3
	moveq	#0,d4
	moveq	#2-1,d5
.ca	move.w	SC_ANG(a1,d4.w),d1
	move.w	SC_ANG(a2,d4.w),d2
	bsr	lerp_angle
	move.w	d0,(a3,d4.w)
	addq.w	#2,d4
	dbf	d5,.ca
	rts
; Z set: the snapshot's camera at a3 has $3acea, $3acf2 = -(x & $3fffff); d0 trashed
.rel	move.l	SC_POS+12(a3),d0
	and.l	#$3fffff,d0
	neg.l	d0
	cmp.l	SC_POS(a3),d0
	bne.b	.rx
	move.l	SC_POS+20(a3),d0
	and.l	#$3fffff,d0
	neg.l	d0
	cmp.l	SC_POS+8(a3),d0
.rx	rts

; a look direction's camera ($22366 in $22074): $225b8 takes the camera's angles out of
; the object's +$80 (a4) turned by the look's offsets (d0, d2, d4). Straight down the
; pitch's cosine is near 0 and the heading and roll come from dividing small elements, so
; they jitter from one pose to the next (the original's frames too, about 1.5 degrees);
; in an in-between frame they are blended from the two steps' instead, each taken from a
; matrix built from that step's angles (as $2202c builds +$80). > d4-d6 into $3ab40
lk_hook
	movem.l	d0-d3/d7/a0-a6,-(a7)
	lea	lk_off(pc),a2
	movem.w	d0/d2/d4,(a2)
	move.b	bl_infr(pc),d1
	beq	.exact
	move.l	a_h71(pc),a5
	lea	$3b23c-H71(a5),a2
	move.l	a0,d1
	sub.l	a2,d1
	lsr.l	#8,d1
	lsr.l	#1,d1			; the object (512 bytes a record)
	cmp.l	#NOBJ,d1
	bhs	.exact
	lea	bl_bl(pc),a2
	tst.b	(a2,d1.l)		; not blended: at this step's pose
	beq	.exact
	lsl.l	#6,d1			; SR_SIZE
	move.l	d1,a6
	move.l	bl_prev(pc),a3
	add.l	a6,a3
	bsr.b	.end
	lea	lk_a(pc),a2
	movem.l	d4-d6,(a2)
	move.l	bl_cur(pc),a3
	add.l	a6,a3
	bsr.b	.end
	move.l	bl_k(pc),d7
	lea	lk_a(pc),a2
	move.l	d4,d2
	move.l	(a2)+,d1
	bsr	lerp_angle
	move.l	d0,d4
	move.l	d5,d2
	move.l	(a2)+,d1
	bsr	lerp_angle
	move.l	d0,d5
	move.l	d6,d2
	move.l	(a2)+,d1
	bsr	lerp_angle
	move.l	d0,d6
	bra.b	.store
.exact	movem.w	lk_off(pc),d0/d2/d4
	move.l	a_225b8(pc),a0
	jsr	(a0)
.store	move.l	a_h71(pc),a5
	movem.l	d4-d6,$3ab40-H71(a5)
	movem.l	(a7)+,d0-d3/d7/a0-a6
	rts
; the camera's angles at the snapshot record a3's pose > d4-d6; d0-d7, a0-a4 trashed
.end	movem.w	SR_ANG(a3),d0/d2/d4
	lea	lk_m(pc),a1
	move.l	a_22b52(pc),a0
	jsr	(a0)
	movem.w	lk_off(pc),d0/d2/d4
	lea	lk_m(pc),a4
	move.l	a_225b8(pc),a0
	jmp	(a0)

; < d1 = from, d2 = to (28800 a turn), d7 = k  > d0; d1-d3 trashed
lerp_angle
	move.w	d2,d3
	or.w	d1,d3			; both >= 0: wrap into 0..28799, else -14400..14399
	ext.l	d1
	ext.l	d2
	move.l	d2,d0
	sub.l	d1,d0
	cmp.l	#14400,d0
	blt.b	.lo
	sub.l	#28800,d0
.lo	cmp.l	#-14400,d0
	bge.b	.ok
	add.l	#28800,d0
.ok	muls.l	d7,d0
	divs.l	tick_l(pc),d0
	add.l	d1,d0
	tst.w	d3
	bmi.b	.signed
	tst.l	d0
	bpl.b	.u1
	add.l	#28800,d0
.u1	cmp.l	#28800,d0
	blt.b	.done
	sub.l	#28800,d0
	rts
.signed	cmp.l	#-14400,d0
	bge.b	.s1
	add.l	#28800,d0
.s1	cmp.l	#14400,d0
	blt.b	.done
	sub.l	#28800,d0
.done	rts

; hunks 71, 72 and 73 (the object passes' lists) back from bl_save, less what the VBL server ($3a82c-$3a831,
; $3a958-$3a95d) and the swap ($3a724) write
bl_restore
	move.l	bl_save(pc),a0
	move.l	a_h71(pc),a1
	lea	bl_ranges(pc),a2
	moveq	#0,d1			; offset done
.r	move.l	(a2)+,d2		; next excluded offset (or the end)
	move.l	(a2)+,d3		; its length
	bmi.b	.last
	move.l	d2,d0
	sub.l	d1,d0
	bsr	copy
	add.l	d3,a0
	add.l	d3,a1
	move.l	d2,d1
	add.l	d3,d1
	bra.b	.r
.last	move.l	h71_len(pc),d0
	sub.l	d1,d0
	bsr	copy
	move.l	a_h72e(pc),a1
	move.l	h72e_len(pc),d0
	bsr	copy
	move.l	a_h73(pc),a1
	move.l	h73_len(pc),d0
	bra	copy

bl_ranges
	dc.l	$3a724-H71,2
	dc.l	$3a82c-H71,6
	dc.l	$3a958-H71,6
	dc.l	0,-1

; < a0 source, a1 dest, d0 bytes; > a0, a1 advanced; d0 trashed
copy	cmp.l	#48,d0
	blo.b	.longs
	movem.l	d1-d7/a2-a6,-(a7)
.blk	movem.l	(a0)+,d1-d7/a2-a6
	movem.l	d1-d7/a2-a6,(a1)
	lea	48(a1),a1
	sub.l	#48,d0
	cmp.l	#48,d0
	bhs.b	.blk
	movem.l	(a7)+,d1-d7/a2-a6
.longs	subq.l	#4,d0
	bmi.b	.tail
.l	move.l	(a0)+,(a1)+
	subq.l	#4,d0
	bpl.b	.l
.tail	addq.l	#4,d0
	beq.b	.done
.b	move.b	(a0)+,(a1)+
	subq.l	#1,d0
	bne.b	.b
.done	rts

; > d0.l = lines since the start of field tick_last (the last step's swap target)
now_rel
	movem.l	d1-d2,-(a7)
.again	move.w	vbl_counter(pc),d1
	move.l	$dff004,d0
	cmp.w	vbl_counter(pc),d1
	bne.b	.again
	lsr.l	#8,d0
	and.l	#$1ff,d0
	sub.w	tick_last(pc),d1
	ext.l	d1
	muls.l	#FIELD_LINES,d1
	add.l	d1,d0
	movem.l	(a7)+,d1-d2
	rts

; show the back buffer at field d0.w, or the field after the last publication when that
; is later (one publication a field, each one seen): the swap's own steps ($827c) less
; its palette work
bl_swap
	move.w	pub_field(pc),d1
	addq.w	#1,d1
	sub.w	d0,d1
	bmi.b	.tgt
	add.w	d1,d0
.tgt	lea	vbl_counter(pc),a0
.w	move.w	(a0),d1
	sub.w	d0,d1
	bmi.b	.w

	move.l	a_h71(pc),a5
	move.l	a_a6da(pc),-(a7)	; WaitBOVP(viewport)
	move.l	a_48f64(pc),a0
	jsr	(a0)
	addq.l	#4,a7
	move.w	$3a724-H71(a5),d0
	ext.l	d0
	lsl.l	#2,d0
	move.l	a_a76a(pc),a0
	move.l	a_a6cc(pc),a1
	move.l	(a0,d0.l),(a1)
	move.l	a_a772(pc),a0
	move.l	a_a6e2(pc),a1
	move.l	(a0,d0.l),(a1)
	bsr.b	bl_pal
	move.l	a_a6c8(pc),-(a7)	; LoadView(view)
	move.l	a_48f0c(pc),a0
	jsr	(a0)
	addq.l	#4,a7
	lea	pub_field(pc),a0
	move.w	vbl_counter(pc),(a0)
	move.l	a_h71(pc),a5
	moveq	#1,d0
	sub.w	$3a724-H71(a5),d0
	move.w	d0,$3a724-H71(a5)
	rts

; the palette into the list about to be shown (vp->DspIns): the VBL server fades only
; the list on screen ($9440), and the game's swap reloads the palette ($3a95c) only on
; exact frames, so with a new buffer every field a fade's steps all landed on one buffer
; and the other stayed unfaded. While fading ($3a958 the level, $3a959 the target): the
; level's colours from $19fa4 as the VBL takes them; with a reload pending, *$3a718.
bl_pal
	move.l	a_h71(pc),a5
	move.b	$3a958-H71(a5),d0
	cmp.b	$3a959-H71(a5),d0
	beq.b	.steady
	ext.w	d0
	moveq	#15,d1
	sub.w	d0,d1
	lsl.w	#5,d1			; 16 colours a level
	move.l	a_19fa4(pc),a0
	add.w	d1,a0
	bra.b	.load
.steady	tst.b	$3a95c-H71(a5)
	beq.b	.none
	move.l	$3a718-H71(a5),a0
.load	pea	16.w			; LoadRGB4(viewport, colours, 16)
	move.l	a0,-(a7)
	move.l	a_a6da(pc),-(a7)
	move.l	a_48e9c(pc),a0
	jsr	(a0)
	lea	12(a7),a7
.none	rts

; the game's swap ($827c) at its LoadView(view), the view's lists set: the palette into
; them first, as bl_swap does, so every list shown carries the fade's level
bl_swapview
	movem.l	d0-d1/a0-a1/a5,-(a7)
	bsr.b	bl_pal
	movem.l	(a7)+,d0-d1/a0-a1/a5
	move.l	a_48f0c(pc),-(a7)
	rts

; in the VBL: count the fields and those that show a new copper list (GfxBase->LOFlist
; changed since the last field), for tools/f18.py shown
shown_count
	movem.l	d0/a0,-(a7)
	lea	shown(pc),a0
	addq.l	#1,(a0)
	move.l	GraphicsBase(pc),d0
	beq.b	.no
	exg	d0,a0
	move.l	50(a0),a0		; gb_LOFlist
	exg	d0,a0
	cmp.l	8(a0),d0
	beq.b	.no
	move.l	d0,8(a0)
	addq.l	#1,4(a0)
.no	movem.l	(a7)+,d0/a0
	rts

; PatchSeg offsets, made addresses by bl_init
bl_addrs
a_h71	dc.l	H71
a_h62	dc.l	$32a38+456-32	; development: pointers for the tools, end of the unused hunk 62
hud_calls			; the instruments that draw into the view (the HUD)
	dc.l	$25238,$2548a,$27d78
HUD_CALLS	= (*-hud_calls)/4
a_h72	dc.l	$3d43c
a_h72e	dc.l	$43300
a_h73	dc.l	$43818
a_f770	dc.l	$0f770
a_19d28	dc.l	$19d28
a_22e38	dc.l	$22e38
a_1f19c	dc.l	$1f19c
a_231f6	dc.l	$231f6
a_fa24	dc.l	$0fa24
a_fa36	dc.l	$0fa36
a_1c0ec	dc.l	$1c0ec
a_72dc	dc.l	$072dc
a_1ad18	dc.l	$1ad18
a_fbcc	dc.l	$0fbcc
a_26a10	dc.l	$26a10
a_26ade	dc.l	$26ade
a_2697a	dc.l	$2697a
a_26db2	dc.l	$26db2
a_1fc58	dc.l	$1fc58
a_1fab6	dc.l	$1fab6
a_22074	dc.l	$22074
a_22188	dc.l	$22188
a_f45e	dc.l	$0f45e
a_24038	dc.l	$24038
a_22032	dc.l	$22032		; +$80 and +$92 from the angles d4-d6, a1 the object
a_22b52	dc.l	$22b52		; a matrix at a1 from the angles d0, d2, d4
a_225b8	dc.l	$225b8		; a look direction's camera angles
a_48f64	dc.l	$48f64		; graphics.WaitBOVP stub
a_48f0c	dc.l	$48f0c		; graphics.LoadView stub
a_48e9c	dc.l	$48e9c		; graphics.LoadRGB4 stub
a_19fa4	dc.l	$19fa4		; the fade's palettes, level 15 first
a_a6c8	dc.l	$0a6c8		; the View
a_a6cc	dc.l	$0a6cc
a_a6da	dc.l	$0a6da		; the ViewPort
a_a6e2	dc.l	$0a6e2
a_a76a	dc.l	$0a76a		; copper lists by buffer
a_a772	dc.l	$0a772
bl_addrs_end

tick_l		dc.l	4		; fields a step (tick_clock): 4 flying, 7 in the demos
shown		dc.l	0,0,0,'SHWN'	; fields, fields with a new picture, last list
h71_len		dc.l	0
h72_len		dc.l	0
h72e_len	dc.l	0		; hunk 72 from $43300 to its end
h73_len		dc.l	0
bl_save		dc.l	0
bl_stash	dc.l	0
bl_prev		dc.l	0
bl_cur		dc.l	0
cost_b		dc.l	0		; lines an in-between frame took (the larger of two)
cost_e		dc.l	0		; lines from the hook to the exact frame's swap
t_start		dc.l	0
t_hook		dc.l	0
bl_k		dc.l	0		; the in-between frame drawn, 1 or 2
pub_field	dc.w	0		; the field of the last publication
tick_last	dc.w	0		; the last step's swap target field
ex_idx		dc.w	0		; the buffer of the last exact frame
st_active	dc.b	0,0		; per buffer: its stash holds its own panel rows
st_off		dc.w	0,0		; per buffer: the stash's offset in a plane
st_stale	dc.b	0,0		; per buffer: missed exact frames (panel_exact)
ex_last		dc.w	-1		; the buffer of the last exact frame
bl_valid	dc.b	0		; bl_prev holds the last step's poses
bl_reload	dc.b	0		; the step's exact frame reloads terrain tiles
bl_redraw	dc.b	0		; ex_redraw's frame: no panel work
bl_cross	dc.b	0		; an object crossed a tile edge this step (bl_blend)
bl_tchg		dc.b	0		; the step's tile changes and its exact frame reloads
bl_trl		dc.b	0		; this in-between frame reloads for its tile (bl_tile)
	even
ld_tile		dc.l	0		; the tile the loaded tiles are for ($3aa04, $3aa06)
ld_tq		dc.w	0		; and its indices ($3a908, $3a909)
lk_off		dc.w	0,0,0		; lk_hook: the look's offset angles
lk_a		dc.l	0,0,0		; the camera's angles at the last step's pose
lk_m		dcb.w	9,0		; a matrix from a step's angles
bl_infr		dc.b	0		; in an in-between frame's view code (lk_hook)
bl_bl		dcb.b	NOBJ,0		; the objects bl_blend blended
	even
bl_hold		dc.b	0		; steps after a cut still without in-between frames
	even
cost_r		dc.l	0		; lines an exact frame that reloaded terrain took
	even
	IFD	SECT
	cnop	0,4
	dc.l	'SECT'
sec_acc	dcb.l	12,0		; 0 restore, 1 in-between frame, 2 save, 3 background,
sec_cnt	dcb.l	12,0		; 4 polygon pass, 5 panel, 6 exact frame,
				; 7 the CPU drawing's blitter waits, 8 discs,
				; 9 the shadow copied, 10 an in-between's panel,
				; 11 from the exact frame's swap to the hook
sec_t	dcb.l	12,0
	ENDC
	machine	mc68000
