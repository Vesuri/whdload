; Enhanced framerate (CUSTOM1, a 68020 or better): 50 frames a second at the game's own
; speed. Addresses are the game's ($500 + image offset).
;
; The game runs one tick per pass of its main loop ($226c: the task list, the state's
; update and draw, ending in the swap $5dc02), and the timing fix holds a tick to three
; fields. Here each tick still runs exactly once, unchanged, but what it draws is recorded
; instead of drawn: every call of the routines the game draws with (the line $435f2, the
; vertical line $43832, the plot $435a0, the horizontal line $43d04, the HUD glyphs $5c5ac
; and $5c5f2 with their colour $5c56a, the clear $3f742, and the pieces of the HUD that
; write the screen themselves, the sites at SmCall). At the swap the presenter draws the recording
; three times, one frame a field: 1/3 and 2/3 of the way from the previous tick's
; recording, then this one exactly. The game's logic, its random numbers and sounds run as
; they did; only the pictures between two ticks are new.
;
; Pairing: each line and plot has a key, unique in its recording: for a model's lines the
; object being drawn ($752) and the line's place in the model's display list, for the
; star field's dots their place in the lattice, else the code address that drew it and how
; many it drew before. It is paired with the op of the same key in the previous recording
; (a hash table). Unpaired ops, and ops that moved more than SM_T pixels (SM_TID for the
; keyed ones), are drawn where they are now.
;
; Screens: the exact frame is drawn into the game's back screen, as the game would have
; drawn it, and becomes its front screen; the in-between frames into one of two more
; (SM_X0, SM_X1: free Chip RAM; the stack moved to ExpMem). Each frame is drawn for the
; first field it can make (by the last frame's drawing time) and queued, one at most; the
; VBL server ($1806) shows it from its field. An in-between frame is drawn only if the
; exact frame still makes its field after it: slow frames thin out the in-between frames,
; not the game.
;
; Direct mode: when more than half of the recent ticks are late, the hooks only pass
; through and ticks run as the default runs them, until a direct tick's work and its
; in-between frames would fit again.

SM_OPS		= 1536			; ops per recording
SM_OPSZ		= 16
SM_HASH		= 2048			; hash table entries (a power of two)
SM_T		= 40			; farther than this (pixels) is not interpolated
SM_TID		= 96			; the same for keyed ops (the ground's dots)
SM_TL		= 1024			; the same for lines
SM_OOFF		= 256			; lines moved with their model a tick (SmObjOff)
SM_SPRD		= 64			; the ship's sprite moved more in a tick: not interpolated
SM_TDEV		= 48			; a model's line whose end before is farther than
					; this from where the model's box puts it takes
					; its ends from the model (SmObjOff)
SM_TJ		= 8			; a model moved farther than its size and this is
					; another one (its slot reused: SmObjOff)
SM_N		= 3			; fields a tick
SM_MARGIN	= 12			; raster lines added to the last frame's time
SM_LATE		= 128			; more of the recent ticks late than this (of 256, about
					; the last 16 ticks): direct
SM_GO		= 4			; quarters of the tick's fields a smooth tick must fit in
SM_HOLD		= 50			; direct ticks at least, before trying again
SM_KEYS		= 64			; code addresses (by object) counted a tick (SmSeq)
SM_X0		= $60000		; the screens for in-between frames: each in one 64 KB
SM_X1		= $67d00		; bank, as the line drawer's address (low word) needs
SM_STKSZ	= 4096			; the main loop's stack (from $70000), in ExpMem
SM_VLINE	= $28			; the VBL shows a frame no later than this line
SM_CALLSZ	= 5			; slots of a CALL op
	IFD	VERIFY
SM_TIMING	= 1			; (the costs by op type, sv_tcost)
	ENDC
SM_BANDS	= 25			; the screen's bands of 8 rows (SmRender)
SM_CWORDS	= 4			; words a site's CALL op records (+72)
SM_DQ		= 32			; glyph runs queued for the lines' blits (SmDq1)
SM_FRB		= 9			; SmFPre: a run's cost a band copied, against
SM_FRP		= 15			; four lines (and a band read first)
SM_FRN		= 4			; SmFPre: runs a frame at most
SM_CK		= 16			; blocks of 32 bytes a blit of the band clear (SmBClr)
SM_FAST0	= $3f000		; the game's code run from ExpMem (SmFast): the 3D
SM_FAST1	= $45000		; models, the line drawer, the plots
	IFD	VERIFY
SM_LIVE		= 0			; (recorded too, for SmCheck)
	ELSE
SM_LIVE		= $80000000		; a site's word read as it is
	ENDC
	IFD	SM_ALLSTATES
SM_STATES	= -1			; (to check them all)
	ELSE
SM_STATES	= 1<<$00|1<<$01|1<<$02|1<<$03|1<<$04|1<<$05|1<<$06|1<<$07|1<<$08|1<<$09|1<<$0a|1<<$0b|1<<$0d|1<<$0e|1<<$0f|1<<$11|1<<$12|1<<$13|1<<$14|1<<$15
	ENDC

; ExpMem: the two recordings, each its hash table, a next index per op (the hash
; chains), then its ops; a recording's address is its ops'
em_hash		= -SM_HASH*2-SM_OPS*2
em_next		= -SM_OPS*2
em_HDR		= SM_HASH*2+SM_OPS*2
em_RECSIZE	= em_HDR+SM_OPS*SM_OPSZ
em_scr		= 2*em_RECSIZE		; SmRender: 16 bytes an op (SmPrep)
em_stk		= em_scr+SM_OPS*16+SM_STKSZ ; the main loop's stack's top
em_wcol		= em_stk		; each screen's columns with pixels (SM_WCOL bytes:
SM_WCOL		= 4*SM_BANDS*4		; by plane, by band, a bit a column of SM_COLW pixels)
SM_COLW		= 10
em_xcol		= em_wcol+4*SM_WCOL	; a byte a pixel column: its column (x / SM_COLW)
em_oprv		= em_xcol+320		; SmObjOff: SM_OOFF lines' ends before (8 bytes)
em_fb		= em_oprv+SM_OOFF*8	; SmFRun: a screen in Fast RAM (32000 bytes)
em_fast	= em_fb+32000		; the game's code SM_FAST0 to SM_FAST1, run from here
em_cmp		= em_fast+SM_FAST1-SM_FAST0 ; VERIFY: a screen to compare with (SmPCheck),
em_tick		= em_cmp+32000		; the screen as the tick drew it (SmCheck), and
em_rep		= em_tick+32000		; as replayed, when they differed
em_tring	= em_cmp		; SM_TIMING: the ticks' log (SM_TRING of 16 bytes)
SM_TRING	= 256
	IFD	VERIFY
SM_EXPMEM	= (em_rep+32000+$fff)&-$1000
	ELSE
	IFD	SM_TIMING
SM_EXPMEM	= (em_tring+SM_TRING*16+$fff)&-$1000
	ELSE
SM_EXPMEM	= (em_cmp+$fff)&-$1000
	ENDC
	ENDC

; op: +0 type.b (OPF_ flags in bits 5-7), +1 colour.b, +2 key.l (+0..+5 name the op for
; pairing), +6 four words, +14 pair (index into the previous recording, -1 none)
;   LINE   +6 x0 y0 x1 y1 (the line $435f2 draws from the pen to $774, $776)
;   VLINE  +6 x y0 x y1   ($43832: x $774, from $770 to $776)
;   PLOT   +6 x y         ($435a0: d0, d1)
;   HLINE  +6 x0 x1 y     ($43d04: d0, d1, d2)
;   GLYPH  +1 the text colour, +2 the routine (0 $5c5ac, 1 $5c5f2), +4 the character,
;          +6 the screen offset (or the address, OPF_ABS)
;   CLEAR
;   CALL   +2 the registers relative to the screen (bit 0 d0 .. bit 14 a6), +4 d0-d7/a0-a6,
;          +64 the site's entry (SmCall), +68 its trampoline, +72 the words it reads
;          (SM_CWORDS): SM_CALLSZ slots
OPF_ID		= 7			; the key names the thing drawn (SM_TID)
OPF_ABS		= 6			; GLYPH: an address, not a screen offset
OPF_USED	= 5			; SmPair: the previous recording's op is paired
OP_TYPE		= $1f
OP_LINE		= 1
OP_VLINE	= 2
OP_PLOT		= 3
OP_HLINE	= 4
OP_GLYPH	= 5
OP_CLEAR	= 6
OP_CALL		= 7

		RSRESET
sv_mem		rs.l	1		; ExpMem (0: no enhanced framerate)
sv_fd		rs.l	1		; SmFast: the copy's address less SM_FAST0 (0: none)
sv_cur		rs.l	1		; the recording being made
sv_prev		rs.l	1		; the previous tick's
sv_ptr		rs.l	1		; next free op
sv_end		rs.l	1		; where SmNew stops (room for a CALL op after it)
sv_b0		rs.l	1		; the game's back screen when the tick began
sv_disp		rs.l	1		; the screen in the copper list
sv_odisp	rs.l	1		; the one before it (on display until sv_shown)
sv_ready	rs.l	1		; the queued frame's screen (0: none; the VBL shows it)
sv_tgt		rs.l	1		; the screen a frame is drawn into
sv_l0		rs.l	1		; the time a direct tick began
sv_jmp		rs.l	1		; SmRender: the trampoline of a CALL op
sv_vret		rs.l	1		; VERIFY: a site's return
sv_vint		rs.w	1		; VERIFY: INTENA while a site is recorded and run
		rs.w	1
sv_regs		rs.l	15		; SmRender: a CALL op's registers
sv_shown	rs.w	1		; the field from which sv_disp is on display
sv_rt		rs.w	1		; the field the queued frame is for
sv_lastt	rs.w	1		; the field of the last frame queued (or skipped)
sv_base		rs.w	1		; B: the field the last tick's exact frame was for
sv_r		rs.w	1		; lines the last frame took to draw, plus SM_MARGIN
sv_ravg		rs.w	1		; frame drawing time, running average (lines x 8)
sv_late		rs.w	1		; share of recent ticks late (256 = all), running average
sv_hold		rs.w	1		; direct ticks before smooth is tried again
sv_state	rs.w	1		; the game state ($73a) of the last recording
sv_dstate	rs.w	1		; and the one direct mode started in
sv_tcol		rs.w	1		; the text colour last set ($5c56a)
sv_f		rs.w	1		; SmRender: the step (0..32768)
sv_nkeys	rs.w	1		; SmSeq: code addresses counted this tick
sv_keys		rs.l	2*SM_KEYS	; and they, each with its count
sv_rec		rs.b	1		; recording
sv_ok		rs.b	1		; the previous recording can be paired with
sv_ran		rs.b	1		; the last tick was presented smooth
sv_direct	rs.b	1		; ticks run as the default runs them
sv_slow		rs.b	1		; the late share passed SM_LATE this tick
sv_exact	rs.b	1		; SmRender: the exact frame
sv_ticks	rs.l	1		; statistics (read with the gdb stub):
sv_all		rs.l	1		;  every tick, and the field of the first,
sv_f0		rs.l	1
sv_frames	rs.l	1		;  frames drawn (smooth ticks),
sv_dropped	rs.l	1		;  in-between frames not drawn,
sv_lates	rs.l	1		;  late ticks,
sv_dticks	rs.l	1		;  direct ticks,
sv_maxops	rs.l	1		;  most ops in a tick,
sv_ovf		rs.l	1		;  ticks that ran out of ops,
sv_paired	rs.l	1		;  ops paired, last tick,
sv_unpaired	rs.l	1		;  pairable ops not paired, last tick,
sv_rmax		rs.l	1		;  longest frame (lines),
sv_work		rs.l	1		;  the last direct tick's work (lines),
sv_cmpn		rs.l	1		;  VERIFY: exact replays compared,
sv_cmpbad	rs.l	1		;  of them not the same as the tick drew,
sv_cmpoff	rs.l	1		;  the first differing offset of the last such,
sv_cmpst	rs.l	1		;  and its state and ops
sv_tcost	rs.l	8		;  VERIFY: colour clocks per op type, drawing,
sv_tcnt		rs.l	8		;  and ops drawn per type,
sv_bands	rs.l	1		;  bands drawn,
sv_pcmpn	rs.l	1		;  VERIFY: frames drawn by band compared,
sv_pbad		rs.l	1		;  of them not as drawn whole,
sv_poff		rs.l	1		;  the first differing offset of the last such
sv_bhist	rs.l	SM_BANDS	;  frames each band was drawn in
sv_stn		rs.w	32		;  VERIFY: SmCheck's compared, by state,
sv_stbad	rs.w	32		;  and differing
sv_tsig		rs.l	4*SM_BANDS	; each screen's bands' signatures, as last drawn (the
sv_tclip	rs.l	4		; game's two, SM_X0, SM_X1), and the clip window then
sv_nsig		rs.l	SM_BANDS	; SmRender: this frame's
sv_dirty	rs.l	1		; SmRender: the bands to draw (bit 31: always)
sv_wcp		rs.l	1		; SmRender: the screen's columns with pixels (em_wcol)
sv_clipw	rs.w	4		; SmRender: the clip window ($1368-$136e)
sv_t0		rs.l	1		; SM_TIMING: SmRender's start
sv_tmax		rs.l	1		; and its longest (lines)
sv_tk0		rs.l	1		; SM_TIMING: the recording tick's start,
sv_tlog		rs.l	3		;  its lines to the swap: total, ticks, longest
sv_lpl		rs.l	3		; SM_TIMING: lines blitted, their planes, of them set
sv_tidx		rs.l	1		; SM_TIMING: the ticks' log's next entry (em_tring):
sv_tent		rs.l	1		;  +0 logic, +2 frames, +4.. their lines, +10 the queue's
					;  wait, +12 ops, +14 the field presented to
sv_why		rs.l	4		; SM_TIMING: ticks presented, of them without the
					;  clear first, fields missed (late), fits failed
sv_cws		rs.w	SM_CWORDS	; SmRender: a site's words, while it is replayed
sv_tok		rs.b	4		; the screen's signatures are valid
sv_wok		rs.b	4		; and its em_wcol
sv_full		rs.b	1		; SmRender: the whole screen
sv_part		rs.b	1		; SmRender: by bands (the recording starts clear)
sv_lc0		rs.b	1		; SmLineF: the clip's outcodes of the ends
sv_lc1		rs.b	1
		rs.b	1
sv_lr0		rs.w	1		; SmLCols: the line's first row, its last, and
sv_lr1		rs.w	1		;  the band
sv_lb		rs.w	1
sv_dqn		rs.w	1		; SmRender: glyph runs queued (SmDq1), the first
sv_dqh		rs.w	1		;  not drawn yet,
sv_dqu		rs.l	1		;  their bands,
sv_dq		rs.l	2*SM_DQ		;  each one's scratch and op
sv_dqgo		rs.b	1		; SmDq1: drawing one during a line's blit
sv_ovl		rs.b	1		; ExpMem is Fast RAM: SmDq1 and SmBClr's blits
sv_crun		rs.l	2*4*13		; SmBClr: the runs to clear (four planes, 13 each)
sv_obox		rs.w	8		; SmObjOff: a model's ends' box, now and before
sv_obj		rs.l	1		; the object drawn when not $752 (SmObjC; 0: $752)
sv_spc		rs.b	4		; SmSpr: the ship's sprite this tick (VSTART, HSTART, VSTOP;
sv_spp		rs.b	4		;  +3 set), the previous tick's,
sv_rspr		rs.b	8		;  and the queued frame's control words (+0 the first's, +4
					;  the second's VSTART, HSTART; +6 set: the VBL writes them)
sv_fbo		rs.l	1		; SmLine: the fireball whose lines are counted,
		rs.w	1		;  and its count
sv_fr0		rs.l	1		; SmFPre: the run drawn in Fast RAM (0: none),
sv_fr1		rs.l	1		;  the op after it,
sv_fc		rs.l	1		;  its bands to draw,
sv_fp		rs.l	1		;  and those the ops before it draw,
sv_fpl		rs.l	4		;  and by plane, the bands it sets pixels in
sv_frs		rs.l	8*SM_FRN	;  the runs (as the five above), the next
sv_frn		rs.w	1		;  run in them and how many
sv_fri		rs.w	1
sv_fm		rs.b	1		; SmFRun: drawing into Fast RAM (SmLineF)
	IFD	SM_TIMING
sv_tfr		rs.l	10		; SM_TIMING: SmFRun's colour clocks: reading and
	ENDC				;  clearing, drawing, copying; runs; a band's
					;  planes read, cleared, copied; of those copied,
					;  the ones it drew nothing in; the clocks before
					;  (the queued glyphs, the blitter's wait)
	IFD	SM_BENCH
sv_bench	rs.l	8		; SM_BENCH: lines each test took (SmBench)
	ENDC
sv_SIZE		rs.b	0

;----------------------------------------------------------------------------
; Install: d0 = ExpMem (or 0). Called before the game starts, when CUSTOM1 is set on a
; 68020 or better.

SmInit		lea	SmV(pc),a0
		move.l	d0,sv_mem(a0)
		beq.b	.out
		add.l	#em_HDR,d0
		move.l	d0,sv_cur(a0)
		move.l	d0,sv_ptr(a0)
		add.l	#em_RECSIZE,d0
		move.l	d0,sv_prev(a0)
		move.w	#SM_MARGIN,sv_r(a0)
		move.w	#$7fff,sv_state(a0)
		cmp.l	#$200000,sv_mem(a0)	; ExpMem out of Chip RAM: the CPU's work
		shs	sv_ovl(a0)		; during blits (the glyphs, the clear)
		move.l	#$70000,sv_disp(a0)
		move.l	#$70000,sv_odisp(a0)
		move.l	sv_mem(a0),a1		; the pixel columns' column
		add.l	#em_xcol,a1
		moveq	#0,d0
		moveq	#0,d1
.xc		move.b	d1,(a1)+
		addq.w	#1,d0
		cmp.w	#SM_COLW,d0
		blo.b	.xn
		moveq	#0,d0
		addq.w	#1,d1
.xn		cmp.w	#320/SM_COLW,d1
		blo.b	.xc
		move.l	sv_mem(a0),d0		; the main loop's stack, out of Chip RAM:
		add.l	#em_stk,d0		; lea $70000,sp at $2256 (resload_Patch
		move.l	d0,$2258.w		; flushes the caches after)
.out		rts

;----------------------------------------------------------------------------
; After the patch list: the game's code from SM_FAST0 to SM_FAST1 (patched) copied to
; ExpMem, and the calls into it that are known (SmRelocs: jsr or jmp, absolute) made
; to the copy, in the game's code and in the copy alike. The copy reads and writes the
; game's data where the game does (absolute addresses); its own PC-relative references
; stay in it. The slave goes on into the copy (SmJF) after its hooks there.

SmFast		movem.l	d0-d2/a0-a2,-(sp)
		lea	SmV(pc),a2
		move.l	sv_mem(a2),d0
		beq.b	.x
	IFD	SM_NOFAST
		bra.b	.x			; (a test build: the code stays in Chip RAM)
	ENDC
		add.l	#em_fast,d0
		move.l	d0,a1
		lea	SM_FAST0,a0
		move.w	#(SM_FAST1-SM_FAST0)/4-1,d1
.c		move.l	(a0)+,(a1)+
		dbf	d1,.c
		sub.l	#SM_FAST0,d0
		move.l	d0,sv_fd(a2)
		lea	SmRelocs(pc),a2
.r		move.l	(a2)+,d1
		beq.b	.f
		move.l	d1,a1
		bsr.b	.one
		cmp.l	#SM_FAST0,d1		; (in the copy too)
		blo.b	.r
		cmp.l	#SM_FAST1,d1
		bhs.b	.r
		add.l	d0,a1
		bsr.b	.one
		bra.b	.r
.f		move.l	_resload(pc),a0
		jsr	resload_FlushCache(a0)
.x		movem.l	(sp)+,d0-d2/a0-a2
		rts
.one		cmp.w	#$4eb9,(a1)		; jsr or jmp into the copied code
		beq.b	.ok
		cmp.w	#$4ef9,(a1)
		bne.b	.no
.ok		move.l	2(a1),d2
		cmp.l	#SM_FAST0,d2
		blo.b	.no
		cmp.l	#SM_FAST1,d2
		bhs.b	.no
		add.l	d0,d2
		move.l	d2,2(a1)
.no		rts

; The calls into SM_FAST0..SM_FAST1 made to the copy: each a jsr or jmp (absolute
; long) seen run, in traces of play, the wave select, the attract and the menus.
SmRelocs
		dc.l	$29fe,$2a4e,$2aba,$2ac0,$2ce6,$2cfe,$3360
		dc.l	$3372,$3378,$34b6,$34bc,$34f0,$350a,$3510,$351a
		dc.l	$3f72a,$3f7b6,$3f7bc,$3f7e8,$3f7ee,$3f90c,$3f928,$3f940
		dc.l	$3f950,$3fa06,$3fa54,$3fab0,$3fb2e,$3fb8e,$40f78,$40f7e
		dc.l	$40f8e,$40f94,$40fc0,$40fc6,$415e4,$41654,$41672,$41696
		dc.l	$4212a,$42132,$4213a,$42174,$421bc,$421c2,$421d8,$42e9a
		dc.l	$42ea4,$42eb8,$42eca,$43596,$435fe,$4396a,$43a5a,$43a74
		dc.l	$43d6c,$43dda,$43de8,$43df6,$43ef4,$43efa,$4411c,$44298
		dc.l	$44352,$4436a,$44380,$44386,$443ba,$443d4,$443da,$444b0
		dc.l	$444b6,$44518,$4456a,$44598,$4459e,$44688,$447b6,$447bc
		dc.l	$44832,$44896,$44a4e,$44a56,$44a64,$44a8c,$44c84,$44c96
		dc.l	$45a52,$45a60,$45afa,$45b08,$45cf2,$45f06,$45fd0,$4711e
		dc.l	$47158,$47174,$47190,$49292,$4938e,$493a0,$493ac,$49400
		dc.l	$4945c,$49474,$4948c,$494a4,$4969e,$496a4,$5c1e0,$5c224
		dc.l	$5c244,$5c30a,$5c332,$5c378,$5c3a6,$5c3b4,$5c970,$5ca0e
		dc.l	$5ca52,$5ca84,$5dc02
		dc.l	0

; On to \1 of the game's code, in the copy if it is copied (SmFast). All registers and
; the flags kept.
SmJF		MACRO
		subq.l	#4,sp
		pea	(a0)
		movea.l	SmV+sv_fd(pc),a0
		adda.l	#\1,a0
		movem.l	a0,4(sp)
		movea.l	(sp)+,a0
		rts
		ENDM

; d1.l: a code address -> d1.l: the game's (in the copy: less sv_fd).
SmUnF		move.l	d0,-(sp)
		move.l	d1,d0
		sub.l	SmV+sv_fd(pc),d0
		sub.l	#SM_FAST0,d0
		cmp.l	#SM_FAST1-SM_FAST0,d0
		bhs.b	.x
		add.l	#SM_FAST0,d0
		move.l	d0,d1
.x		move.l	(sp)+,d0
		rts

; The game picks routines by rewriting three of its calls in the copied code (move.l
; #routine, the operand): the jsr at $41672 ($3f7b6 or $34f0), the jsr at $4411c ($44380
; or $443c6) and the jmp at $443ba ($4457c or $443c6), by the scene. The writes go to
; the game's code; these write the copy's too (relocated), else the copy goes on calling
; the routines of the scene it was copied in (the objects not turned with the camera).
SmW		MACRO				; \1: the routine, \2: the operand
		movem.l	d0-d1/a0-a1,-(sp)
		move.l	SmV+sv_fd(pc),d0
		beq.b	.n\@
		movea.l	d0,a0
		adda.l	#\2,a0
	IFGE	\1-SM_FAST0
	IFLT	\1-SM_FAST1
		add.l	#\1,d0			; (in the copy: the copy's)
		move.l	d0,(a0)
	ELSE
		move.l	#\1,(a0)
	ENDC
	ELSE
		move.l	#\1,(a0)
	ENDC
		move.l	_resload(pc),a0
		jsr	resload_FlushCache(a0)
.n\@		movem.l	(sp)+,d0-d1/a0-a1
		move.l	#\1,\2		; the original (its flags)
		rts
		ENDM
SmW0		SmW	$4457c,$443bc		; $2948
SmW1		SmW	$44380,$4411e		; $2952, $4922e
SmW2		SmW	$3f7b6,$41674		; $295c, $4921a
SmW3		SmW	$34f0,$41674		; $324e
SmW4		SmW	$443c6,$4411e		; $326e
SmW5		SmW	$443c6,$443bc		; $49224

; $40658 (copied, SmFast): move.w $40706(pc),d0; beq.w $406f8, a countdown that $40662
; and others write by its address: read by its address, as in the copy the PC-relative
; read would be the copy's.
SmCount		move.w	$40706,d0
		bne.b	.x
		add.l	#$406f8-$4065e,(sp)
.x		rts

;----------------------------------------------------------------------------
; Tick start, $226c in the main loop: lea $90e.w,a0; move.w (a0)+,d0

SmTick		movem.l	d0-d2/a0-a1,-(sp)
		lea	SmV(pc),a1
		tst.l	sv_mem(a1)
		beq.w	.out
		tst.l	sv_all(a1)		; (statistics)
		bne.b	.c
		move.w	_FixFields(pc),sv_f0+2(a1)
.c		addq.l	#1,sv_all(a1)
		clr.b	sv_rec(a1)
	IFD	SM_BENCH
		cmp.l	#200,sv_all(a1)
		bne.b	.nb
		movem.l	d0-d7/a0-a6,-(sp)
		bsr	SmBench
		movem.l	(sp)+,d0-d7/a0-a6
.nb
	ENDC
	IFD	SM_DIRECT			; (the baseline: every tick direct)
		st	sv_direct(a1)
		move.w	#SM_HOLD,sv_hold(a1)
	ENDC
		tst.b	sv_direct(a1)
		beq.b	.smooth
	IFND	SM_DIRECT
		move.w	$73a.w,d0		; direct mode is the scene's: another state
		cmp.w	sv_dstate(a1),d0	; tries smooth again
		beq.b	.dr
		clr.b	sv_direct(a1)
		clr.w	sv_late(a1)
		clr.w	sv_hold(a1)
		bra.b	.smooth
	ENDC
.dr		tst.l	sv_ready(a1)		; direct: as the default, once the last
		bne.b	.dr			; frame queued is shown; the time noted
		bsr	SmNow
		move.l	d0,sv_l0(a1)
		bsr	SmInval
		clr.b	sv_ran(a1)
		bra.w	.out
.smooth		move.w	$73a.w,d0		; a state not known to replay right: as
		cmp.w	#32,d0			; the default
		bhs.b	.plain
		move.l	#SM_STATES,d1
		btst	d0,d1
		bne.b	.known
.plain		tst.l	sv_ready(a1)		; (once the last frame queued is shown)
		bne.b	.plain
		clr.b	sv_ran(a1)
		bsr	SmInval
		bra.b	.out
.known		moveq	#0,d2			; the previous recording pairs if it is the
		tst.b	sv_ran(a1)		; same state's, just before
		beq.b	.no
		move.w	$73a.w,d0
		cmp.w	sv_state(a1),d0
		bne.b	.no
		moveq	#1,d2
.no		move.b	d2,sv_ok(a1)
		move.w	$73a.w,sv_state(a1)
		clr.b	sv_ran(a1)
		move.l	sv_cur(a1),a0		; swap the recordings
		move.l	sv_prev(a1),d1
		move.l	a0,sv_prev(a1)
		move.l	d1,sv_cur(a1)
		move.l	sv_spc(a1),sv_spp(a1)	; (the ship's sprite: this tick's to come)
		clr.b	sv_spc+3(a1)
		move.l	d1,sv_ptr(a1)
		add.l	#(SM_OPS-SM_CALLSZ)*SM_OPSZ,d1
		move.l	d1,sv_end(a1)
		move.l	$936.w,sv_b0(a1)
		clr.w	sv_nkeys(a1)
		clr.l	sv_fbo(a1)
		move.w	#-1,sv_tcol(a1)
		st	sv_rec(a1)
	IFD	SM_TIMING
		bsr	SmNow
		move.l	d0,sv_tk0(a1)
	ENDC
.out		movem.l	(sp)+,d0-d2/a0-a1
		lea	$90e.w,a0		; the original
		move.w	(a0)+,d0
		rts

;----------------------------------------------------------------------------
; Recording

; At a hook: on to \1 (the original) unless this call is recorded: a recording tick,
; drawing into its back screen. All registers kept.
SmRec		MACRO
		move.l	a1,-(sp)
		lea	SmV(pc),a1
		tst.b	sv_rec(a1)
		beq.b	.n\@
		move.l	sv_b0(a1),a1
		cmpa.l	$936.w,a1
		movea.l	(sp)+,a1		; (flags kept)
		beq.b	.y\@
		bsr	SmInval			; drawn elsewhere: perhaps a screen
		bra.w	\1
.n\@		movea.l	(sp)+,a1
		bra.w	\1
.y\@
		ENDM

; The game's screens' contents are no longer what their band signatures say (drawn
; directly). SM_X0 and SM_X1 only the replay draws into.
SmInval		move.l	a1,-(sp)
		lea	SmV+sv_tok(pc),a1
		clr.b	(a1)+
		clr.b	(a1)
		lea	SmV+sv_wok(pc),a1
		clr.b	(a1)+
		clr.b	(a1)
		move.l	(sp)+,a1
		rts

; a3: SmV -> d0.w: sv_tgt's screen (0 $70000, 1 $78000, 2 SM_X0, 3 SM_X1)
SmSIdx		move.l	sv_tgt(a3),d0
		cmp.l	#$70000,d0
		beq.b	.0
		cmp.l	#$78000,d0
		beq.b	.1
		cmp.l	#SM_X0,d0
		beq.b	.2
		moveq	#3,d0
		rts
.0		moveq	#0,d0
		rts
.1		moveq	#1,d0
		rts
.2		moveq	#2,d0
		rts

; After recording a call: back to the caller. The VERIFY build also runs the original
; \1, not recording meanwhile, so that the tick draws as the default (SmCheck).
SmDone		MACRO
	IFD	VERIFY
		bsr	SmRecOff
		bsr.w	\1
		bsr	SmRecOn
	ENDC
		rts
		ENDM

	IFD	VERIFY
SmRecOff	move.l	a1,-(sp)
		lea	SmV(pc),a1
		clr.b	sv_rec(a1)
		move.l	(sp)+,a1
		rts
SmRecOn		move.l	a1,-(sp)
		lea	SmV(pc),a1
		st	sv_rec(a1)
		move.l	(sp)+,a1
		rts
	ENDC

; out: a0 = a free op (+0 cleared, no pair), Z clear; Z set when the recording is full.
; d0 trashed.
SmNew		move.l	a1,-(sp)
		lea	SmV(pc),a1
		move.l	sv_ptr(a1),a0
		cmpa.l	sv_end(a1),a0
		bhs.b	.full
		clr.l	(a0)+		; all of it: SmPair compares the four words, and
		clr.l	(a0)+		; plots and horizontal lines set fewer
		clr.l	(a0)+
		move.l	#$ffff,(a0)+	; no pair
		move.l	a0,sv_ptr(a1)
		lea	-SM_OPSZ(a0),a0
		move.l	(sp)+,a1
		moveq	#1,d0			; Z clear
		rts
.full		move.l	(sp)+,a1
		moveq	#0,d0
		rts

; d1.l: a code address -> d1.l: a key: the address (bits 0-17, halved), the object
; drawn (SmObj, hashed: bits 18-23) and how many ops this address recorded before for
; this object this tick (bits 24-31), so that one gone does not shift the others' keys;
; d0.l: that count. a1 trashed.
SmSeq		bsr	SmUnF
		movem.l	d2-d3,-(sp)
		bsr	SmObj
		and.l	#$1fff,d0
		move.l	d0,d2			; the object
		ror.l	#8,d0
		ror.l	#5,d0
		or.l	d1,d0			; counted by the address and the object
		lea	SmV+sv_nkeys(pc),a1
		move.w	(a1)+,d3		; a1: sv_keys
		bra.b	.in
.l		cmp.l	(a1),d0
		beq.b	.hit
		addq.l	#8,a1
.in		dbf	d3,.l
		lea	SmV+sv_nkeys(pc),a1	; a new one
		cmp.w	#SM_KEYS,(a1)
		bhs.b	.new			; no room: the count stays 0
		move.w	(a1),d3
		addq.w	#1,(a1)
		lsl.w	#3,d3
		lea	2(a1,d3.w),a1
		move.l	d0,(a1)+
		clr.l	(a1)
.new		moveq	#0,d0
		bra.b	.k
.hit		addq.l	#1,4(a1)
		move.l	4(a1),d0
.k		move.w	d2,d3			; the object's hash
		lsr.w	#6,d3
		eor.w	d3,d2
		and.l	#$3f,d2
		ror.l	#8,d2
		ror.l	#6,d2
		lsr.l	#1,d1
		and.l	#$3ffff,d1
		or.l	d2,d1
		moveq	#0,d2
		move.b	d0,d2
		ror.l	#8,d2
		or.l	d2,d1
		movem.l	(sp)+,d2-d3
		rts

; -> d0.l: the object being drawn: sv_obj (SmObjC) if set, else the game's $752.
SmObj		move.l	SmV+sv_obj(pc),d0
		bne.b	.x
		move.l	$752.w,d0
.x		rts

; The models drawn without setting their object ($752: then the last object the game set,
; which changes as the shots come and go): the asteroids ($2794, by their record a0) and
; the scenes' single models (the ship's flights at $2f2a, $302a, $30fc, $31d6; $3f712:
; by the site). Over jsr $3f7f8; sv_obj names the object meanwhile.
SmObjA		move.l	a1,-(sp)
		lea	SmV+sv_obj(pc),a1
		move.l	a0,(a1)
		move.l	(sp)+,a1
		bra.b	SmObjC
SmObjS		move.l	a1,-(sp)
		lea	SmV+sv_obj(pc),a1
		move.l	4(sp),(a1)		; the site's return
		move.l	(sp)+,a1
SmObjC		pea	.r(pc)
		SmJF	$3f7f8
.r		move.l	a1,-(sp)
		lea	SmV+sv_obj(pc),a1
		clr.l	(a1)
		move.l	(sp)+,a1
		rts

; $435f2 the line from the pen ($76e, $770) to $774, $776 in colour $946; the pen moves
; there. The original: move.w $774,$77a
SmLine		SmRec	.run
		movem.l	d0-d1/a0-a1,-(sp)
		bsr	SmNew
		beq.w	.x
		move.b	#OP_LINE,(a0)
		move.b	$947.w,1(a0)
		move.l	16(sp),d1		; the return address (the game's)
		bsr	SmUnF
		cmp.l	#$3fab6,d1		; a model's line (the display lists at $3fa7e,
		beq.w	.obj			; $3fae6): the object, and where in its list
		cmp.l	#$3fb34,d1
		beq.w	.obj
		cmp.l	#$44570,d1		; a fireball's ($443c6, $4457c: $752 its
		beq.w	.fb			; record): its lines in order
		cmp.l	#$4451e,d1
		beq.w	.fb
		bsr	SmSeq
		bra.w	.key
.fb		bset	#OPF_ID,(a0)
		bsr	SmObj
		lea	SmV+sv_fbo(pc),a1
		cmp.l	(a1),d0
		beq.w	.fbn
		move.l	d0,(a1)+
		clr.w	(a1)
		bra.w	.fbc
.fbn		addq.w	#1,4(a1)
		addq.l	#4,a1
.fbc		moveq	#0,d1
		move.b	1(a1),d1
		or.w	#$e000,d1		; (bit 16 set: $1e000, past the display lists)
		bset	#16,d1
		bra.w	.ob
.obj		bset	#OPF_ID,(a0)
		move.l	8(sp),d1		; a0: the display list
		bsr	SmUnF
		sub.l	#$3f000,d1
		and.l	#$1ffff,d1
		bsr	SmObj
.ob		and.l	#$3fff,d0
		swap	d0
		add.l	d0,d0
		or.l	d0,d1
.key		move.l	d1,2(a0)
		move.l	$76e.w,6(a0)		; x0 y0
		move.l	$774.w,10(a0)		; x1 y1
.x
	IFND	VERIFY
		move.l	$774.w,d0		; the pen, as the line drawer leaves it
		move.l	d0,$77a.w
		move.l	d0,$76e.w
	ENDC
		movem.l	(sp)+,d0-d1/a0-a1
		SmDone	.run
.run		move.w	$774.w,$77a.w
		SmJF	$435f8

; $43832 the vertical line at $774 from $770 to $776 in colour $946, then the pen moves to
; $77a, $77c ($4360a). Reached by jsr (the HUD), from $43826 (which sets $77a, $77c) and
; from the line drawer. The original: move.w $946,d0; cmp.w $940,d0
SmVline		SmRec	.run
		movem.l	d0-d1/a0-a1,-(sp)
		bsr	SmNew
		beq.b	.x
		move.b	#OP_VLINE,(a0)
		move.b	$947.w,1(a0)
		move.l	16(sp),d1
		bsr	SmSeq
		move.l	d1,2(a0)
		move.w	$774.w,6(a0)
		move.w	$770.w,8(a0)
		move.w	$774.w,10(a0)
		move.w	$776.w,12(a0)
.x
	IFND	VERIFY
		move.l	$77a.w,d0		; the pen, as $4360a leaves it
		move.l	d0,$774.w
		move.l	d0,$76e.w
	ENDC
		movem.l	(sp)+,d0-d1/a0-a1
		SmDone	.run
.run		move.w	$946.w,d0
		cmp.w	$940.w,d0
		SmJF	$4383a

; $435a0 the plot at d0, d1 in colour $946 (the clipped plot $4358e falls into it). The
; star field's dots ($5c3b4) are keyed by their place in the lattice. The original:
; move.w d0,d4; lea $43b74,a0
SmPlot		SmRec	.run
		movem.l	d0-d2/a0-a1,-(sp)	; the return at 20(sp)
		bsr	SmNew
		beq.w	.x
		move.b	#OP_PLOT,(a0)
		move.b	$947.w,1(a0)
		move.w	2(sp),6(a0)		; d0
		move.w	4+2(sp),8(a0)		; d1
		move.l	20(sp),d1
		bsr	SmUnF
		cmp.l	#$5c3ba,d1
		beq.b	.star
		cmp.l	#$45a66,d1		; space's stars ($45a20): by their index d7
		beq.b	.sky			; (clipped ones are not drawn)
		bsr	SmSeq
		move.l	d1,2(a0)
		bra.w	.x
.sky		bset	#OPF_ID,(a0)
		lsl.l	#8,d1
		move.b	d7,d1
		move.l	d1,2(a0)
		bra.b	.x
.star		bset	#OPF_ID,(a0)		; $5c386 and $5c3a2 pushed the loops' d0-d2/d4
		move.w	$792.w,d0		; (inner, outer). The lattice's cell: the
		bsr.w	.cell			; camera's x and z rounded up to 1024 (as
		sub.w	24+6(sp),d0		; $5c34a builds it), less the loop's count
		and.w	#$3f,d0
		move.w	d0,d2
		move.w	$796.w,d0
		bsr.w	.cell
		sub.w	24+8+6(sp),d0
		and.w	#$3f,d0
		lsl.w	#6,d0
		or.w	d0,d2
		and.l	#$fff,d2
		or.l	#$5c3ba<<12,d2
		move.l	d2,2(a0)
.x		movem.l	(sp)+,d0-d2/a0-a1
		SmDone	.run
.cell		move.w	d0,d1
		neg.w	d1
		and.w	#1023,d1
		add.w	d1,d0
		asr.w	#8,d0
		asr.w	#2,d0
		rts
.run		move.w	d0,d4
		lea	$43b74,a0
		SmJF	$435a8

; $43d04 the horizontal line from d0 to d1 at d2 in colour $946. The original:
; cmp.w $136e,d2; bgt.w $43e04
SmHline		SmRec	.run
		movem.l	d0-d2/a0-a1,-(sp)
		bsr	SmNew
		beq.b	.x
		move.b	#OP_HLINE,(a0)
		move.b	$947.w,1(a0)
		move.w	2(sp),6(a0)		; d0
		move.w	4+2(sp),8(a0)		; d1
		move.w	8+2(sp),10(a0)		; d2
		move.l	20(sp),d1
		bsr	SmSeq
		move.l	d1,2(a0)
.x		movem.l	(sp)+,d0-d2/a0-a1
		SmDone	.run
.run		cmp.w	$136e.w,d2		; (the hook covers half of the bgt.w)
		bgt.b	.out
		SmJF	$43d0c
.out		SmJF	$43e04

; $3f742 the clear of the drawing screen. The original: movea.l #$dff000,a6
SmClear		SmRec	.run
		movem.l	d0/a0,-(sp)
		bsr	SmNew
		beq.b	.x
		move.b	#OP_CLEAR,(a0)
.x		movem.l	(sp)+,d0/a0
		movea.l	#$dff000,a6		; as the clear leaves it
		SmDone	.run
.run		movea.l	#$dff000,a6
		SmJF	$3f748

; $5c56a the text colour d0: copies its plane opcodes into the glyph plots. Recording,
; only noted for the glyphs (nothing is drawn). The original:
; movem.l d1/a0-a4,-(sp); lea $43a8c,a4
SmTCol		SmRec	.run
		move.l	a1,-(sp)
		lea	SmV+sv_tcol(pc),a1
		move.w	d0,(a1)
		move.l	(sp)+,a1
		SmDone	.run
.run		movem.l	d1/a0-a4,-(sp)
		lea	$43a8c,a4
		jmp	$5c574

; $5c5ac and $5c5f2 a glyph: the character d0 at a0, in the text colour. The originals
; start with lea $5c658,a1 (the fix: jsr FixDigitStart)
SmGlyph0	SmRec	.run
		movem.l	d0-d1/a0-a1,-(sp)
		moveq	#0,d1
		bsr.w	SmGlyph
		movem.l	(sp)+,d0-d1/a0-a1
		SmDone	.run
.run		bsr	FixDigitStart
		jmp	$5c5b2
SmGlyph1	SmRec	.run
		movem.l	d0-d1/a0-a1,-(sp)
		moveq	#1,d1
		bsr.w	SmGlyph
		movem.l	(sp)+,d0-d1/a0-a1
		SmDone	.run
.run		bsr	FixDigitStart
		jmp	$5c5f8
SmGlyph		bsr	SmNew			; (the saved d0 at 4(sp), a0 at 12(sp))
		beq.b	.x
		move.b	#OP_GLYPH,(a0)
		move.b	SmV+sv_tcol+1(pc),1(a0)
		move.w	d1,2(a0)
		move.w	4+2(sp),4(a0)		; the character
		move.l	4+8(sp),d0		; the address
		sub.l	SmV+sv_b0(pc),d0
		cmp.l	#32000,d0
		blo.b	.rel
		bset	#OPF_ABS,(a0)
		add.l	SmV+sv_b0(pc),d0
.rel		move.l	d0,6(a0)
		swap	d2			; $5c5f2's first mask for its second bytes
		move.b	d2,10(a0)
		swap	d2
.x		rts

;----------------------------------------------------------------------------
; The pieces of the HUD that write the screen themselves: recorded with their registers
; and run again in each frame. Each site is drawing only, from there to the rts that
; returns from it (the stack holds that return at the site). Its hook: pea its entry;
; bra.w SmCall. The entry: the rows it draws (first, last; -1: unknown; -2: by the
; routine at last, from the entry: a0 the recorded registers -> d4.l, d5.l), the registers it
; reads (bit 0 d0 .. bit 14 a6), its fixup (from the entry; 0 none: what it does besides
; drawing, done when it is recorded instead of run), the addresses of the words it reads
; (0 ends them; at most SM_CWORDS without SM_LIVE: their values are recorded and put back
; while it is replayed; SM_LIVE: read as they are, the VBL's), then its trampoline (the
; instructions the hook replaced, a jump back).

; (sp): the site's entry, then the site's return
SmCall		movem.l	d0-d7/a0-a6,-(sp)
		move.l	60(sp),a0		; the trampoline, after the words
		move.l	a0,d6
		addq.l	#8,a0
.t		tst.l	(a0)+
		bne.b	.t
		move.l	a0,d7
		move.l	a0,60(sp)
		lea	SmV(pc),a1
		tst.b	sv_rec(a1)
		beq.w	.run
		move.l	$936.w,d1
		cmp.l	sv_b0(a1),d1
		bne.w	.run
	IFD	VERIFY
		move.w	$dff01c,sv_vint(a1)	; no interrupts from the words' record to the
		move.w	#$7fff,$dff09a		; site's own run, which reads them (the
	ENDC					; crosshair moves in the VBL's input)
		move.l	sv_ptr(a1),a2		; (SmNew leaves room for one)
		cmpa.l	sv_end(a1),a2
		bhi.b	.skip
		lea	SM_CALLSZ*SM_OPSZ(a2),a0
		move.l	a0,sv_ptr(a1)
		move.l	d6,64(a2)		; the entry, the trampoline
		move.l	d7,68(a2)
		move.w	#OP_CALL<<8,(a2)
		lea	4(a2),a3		; the registers, those in the screen relative
		moveq	#0,d2
		moveq	#0,d3
		move.l	sp,a4
		moveq	#15-1,d4
.r		move.l	(a4)+,d0
		move.l	d0,d1
		sub.l	sv_b0(a1),d1
		cmp.l	#32000,d1
		bhs.b	.abs
		bset	d3,d2
		move.l	d1,d0
.abs		move.l	d0,(a3)+
		addq.w	#1,d3
		dbf	d4,.r
		move.w	d2,2(a2)
		move.l	d6,a0			; the words it reads
		addq.l	#8,a0
		lea	72(a2),a3
.w		move.l	(a0)+,d0
		beq.b	.wx
		bmi.b	.w
		move.l	d0,a4
		move.w	(a4),(a3)+
		bra.b	.w
.wx
	IFND	VERIFY
		move.l	d6,a0			; its fixup (the VERIFY build runs it)
		move.w	6(a0),d0
		beq.b	.skip
		jsr	(a0,d0.w)
	ENDC
.skip		movem.l	(sp)+,d0-d7/a0-a6
	IFD	VERIFY
		move.l	a1,-(sp)		; run it too, back here after its rts
		lea	SmV+sv_vret(pc),a1
		move.l	8(sp),(a1)
		lea	.vback(pc),a1
		move.l	a1,8(sp)
		move.l	(sp)+,a1
		bsr	SmRecOff
		rts				; into the trampoline
.vback		bsr	SmRecOn
		move.l	d0,-(sp)		; (INTENA back)
		move.w	SmV+sv_vint(pc),d0
		or.w	#$8000,d0
		move.w	d0,$dff09a
		move.l	(sp)+,d0
		move.l	SmV+sv_vret(pc),-(sp)
		rts
	ELSE
		addq.l	#4,sp			; back from the site
		rts
	ENDC
.run		bsr	SmInval			; (drawn directly)
		movem.l	(sp)+,d0-d7/a0-a6
		rts				; into the trampoline

; The sites. The cannons (play, $2b08 and $493b2; and $47f0a at $26bc, $337e, $34c2):
; blits at rows 161 to 199, by the crosshair ($47db6 x, $47db8 y: as they are now, so
; that they follow it as the crosshair does) and $1370.
SmC0		pea	SmS0(pc)
		bra.w	SmCall
SmS0		dc.w	150,199,0,0
		dc.l	$47db6|SM_LIVE,$47db8|SM_LIVE,$1370,0
		move.w	$47db8,d0
		jmp	$47dec
SmC1		pea	SmS1(pc)
		bra.w	SmCall
SmS1		dc.w	150,199,0,0
		dc.l	$47db8|SM_LIVE,0
		move.w	$47db8,d0
		jmp	$47f10

; The shield gauge ($4630a in the task $462ca): rows 0 to 23, by d7 (the hit count down,
; $46252), $74a and $5cf68; with $5cf68 set it also sets the star colour $76a to 6.
SmC2		pea	SmS2(pc)
		bra.w	SmCall
SmS2		dc.w	0,23,1<<7,.fix-SmS2
		dc.l	$74a,$5cf68,$40704,0
		movea.l	$936.w,a0
		adda.w	#16010,a0
		jmp	$46312
.fix		tst.b	$5cf68
		beq.b	.x
		move.w	#6,$76a.w
.x		rts

; The scanner's bars ($494aa, the end of $49438): rows 32 to 58, by $759.
SmC3		pea	SmS3(pc)
		bra.w	SmCall
SmS3		dc.w	32,58,0,0
		dc.l	$758,0
		movea.l	$936.w,a0
		adda.w	#8000,a0
		jmp	$494b2

; The scanner's marks ($5bf90 in $5bf76): rows 35 to 56, by d6, d7 and $5bf74.
SmC4		pea	SmS4(pc)
		bra.w	SmCall
SmS4		dc.w	35,56,1<<6|1<<7,0
		dc.l	$5bf74,0
		move.w	$5bf74,d4
		jmp	$5bf96

; The wave number's big digits ($5b428): rows 4 to 19, by $74c (converted at $5b470,
; which only this reads).
SmC6		pea	SmS6(pc)
		bra.w	SmCall
SmS6		dc.w	4,19,0,0
		dc.l	$74c,0
		movea.l	$936.w,a1
		adda.w	#16190,a1
		jmp	$5b430

; The scanner's bars in the other scenes ($2d04): rows 32 to 51.
SmC7		pea	SmS7(pc)
		bra.w	SmCall
SmS7		dc.w	32,51,0,0
		dc.l	0
		movea.l	$936.w,a0
		adda.w	#8000,a0
		jmp	$2d0c

; The shape blits $470fa (the wave select's, the walkers' scanner marks) and $5c1bc
; (the wave): the shape a0, d4 rows high, at x d0, y d1, into the planes d5.
SmC8		pea	SmS8(pc)
		bra.w	SmCall
SmS8		dc.w	-2,SmBlitRows-SmS8,1<<0|1<<1|1<<4|1<<5|1<<8,0
		dc.l	0
		lea	$43b74,a2
		jmp	$47100
SmC9		pea	SmS9(pc)
		bra.w	SmCall
SmS9		dc.w	-2,SmBlitRows-SmS9,1<<0|1<<1|1<<4|1<<5|1<<8,0
		dc.l	0
		lea	$43b74,a2
		jmp	$5c1c2
SmBlitRows	move.l	#199,d4			; a0: d0-a6 -> d4, d5: rows 199-y to 199-y+h
		move.w	4+2(a0),d5
		ext.l	d5
		sub.l	d5,d4
		move.w	16+2(a0),d5
		ext.l	d5
		add.l	d4,d5
		rts

; The roster's badge ($5d2c0, by $45308 and $45400): 6 rows of planes 1 and 3 at a0.
SmC10		pea	SmS10(pc)
		bra.w	SmCall
SmS10		dc.w	-2,.rows-SmS10,1<<8,0
		dc.l	0
		lea	$5afe6,a1
		jmp	$5d2c6
.rows		move.l	8*4(a0),d4		; a0: d0-a6 -> d4, d5: its 6 rows
		divu	#40,d4
		and.l	#$ffff,d4
		moveq	#5,d5
		add.l	d4,d5
		rts

; The wave select's documents ($44ccc, by $44c84 and $44c96): 43 rows of 3 words ORed
; at a0 (in plane 1).
SmC12		pea	SmS12(pc)
		bra.w	SmCall
SmS12		dc.w	-2,.rows-SmS12,1<<8,0
		dc.l	0
		lea	$40904,a1
		SmJF	$44cd2
.rows		move.l	8*4(a0),d4		; a0: d0-a6 -> d4, d5: its 43 rows
		divu	#40,d4
		and.l	#$ffff,d4
.pl		cmp.w	#200,d4			; (in whichever plane)
		blo.b	.y
		sub.w	#200,d4
		bra.b	.pl
.y		moveq	#42,d5
		add.l	d4,d5
		rts

; The HUD's JEDI letters ($49af0, from the HUD task $5b37e when $746 is 2): rows 5 to
; 20, planes 1 and 3, by the letters won ($5cf70).
SmC13		pea	SmS13(pc)
		bra.w	SmCall
SmS13		dc.w	5,20,0,0
		dc.l	$5cf70,$5cf72,0
		movea.l	$936.w,a0
		adda.w	#8232,a0
		jmp	$49af8

; The scoring page's scrolling table ($1ed0, state $12): its strings by $1cae, the
; scroll. The drawing is followed by the scroll's step (at $1efa), so the site is a copy
; of the drawing only.
SmC11		bsr.b	.s
		jmp	$1efa
.s		pea	SmS11(pc)
		bra.w	SmCall
SmS11		dc.w	0,199,0,0
		dc.l	$1cae,0
		lea	$1cb0.w,a4		; $1ed0-$1ef8
		move.w	#7920,d5
		move.l	$936.w,d6
		addi.w	#7920,d6
.l		movea.l	(a4)+,a2
		cmpa.l	#0,a2
		beq.b	.x
		adda.w	$1cae.w,a2
		move.l	(a4)+,d3
		movea.l	(a4)+,a3
		cmpa.w	d5,a2
		bgt.b	.l
		jsr	$1f0c
		bra.b	.l
.x		rts

; The four icons ($5c008): rows 29 to 53, by their states at $5c004. The drawing is
; followed by their animation (at $5c046), so the site is a copy of the drawing only.
SmC5		bsr.b	.s
		jmp	$5c046
.s		pea	SmS5(pc)
		bra.w	SmCall
SmS5		dc.w	29,53,0,0
		dc.l	$5c004,$5c006,0
		lea	$5c004,a4		; $5c008-$5c044
		moveq	#3,d4
		movea.l	$936.w,a2
		adda.w	#9170,a2
		move.w	#40,d5
.l		move.b	(a4)+,d0
		bmi.b	.n
		lea	$5c088,a0
		ext.w	d0
		add.w	d0,d0
		add.w	d0,d0
		movea.l	(a0,d0.w),a0
		movea.l	a2,a1
		moveq	#23,d3
.r		move.w	(a0)+,d0
		or.w	d0,(a1)
		adda.w	d5,a1
		dbf	d3,.r
.n		adda.w	#6,a2
		dbf	d4,.l
		rts

;----------------------------------------------------------------------------
; The swap $5dc02, the end of every tick: jsr $40ac4 (the hit flash, once a tick), the
; frame count, the wait and the bitplane pointers. A recording tick is presented here.

SmSwap		movem.l	d0-d7/a0-a6,-(sp)
		lea	SmV(pc),a3
		btst	#0,sv_rec(a3)
		bne.w	.present
		tst.l	sv_mem(a3)
		beq.b	.orig
		bsr	SmInval			; a frame the game drew (the attract's too)
		tst.b	sv_direct(a3)
		beq.b	.orig
		addq.l	#1,sv_dticks(a3)	; a direct tick: its work decides whether to
		bsr	SmNow			; try smooth again
		sub.l	sv_l0(a3),d0
		bpl.b	.w
		moveq	#0,d0
.w		move.l	d0,sv_work(a3)
		tst.w	sv_hold(a3)
		beq.b	.try
		subq.w	#1,sv_hold(a3)
		bra.b	.orig
.try		moveq	#0,d1			; when the work and an in-between frame fit
		move.w	sv_ravg(a3),d1		; SM_GO/4 of the tick's fields (the frame's
		lsr.w	#3,d1			; time no more than the work, which drew
		cmp.l	d0,d1			; one: the average is the last smooth
		bls.b	.tw			; ticks', perhaps long ago)
		move.l	d0,d1
.tw		add.l	d1,d0
		cmp.l	#SM_N*313*SM_GO/4,d0
		bhs.b	.orig
		clr.b	sv_direct(a3)
.orig		movem.l	(sp)+,d0-d7/a0-a6
		jsr	$40ac4			; the original, back here after its rts
		pea	.swapped(pc)
		jmp	$5dc08
.swapped	movem.l	d0/a3,-(sp)		; its front screen is in the copper list,
		lea	SmV(pc),a3		; shown from the next field
		tst.l	sv_mem(a3)
		beq.b	.sx
		move.l	sv_disp(a3),sv_odisp(a3)
		move.l	$93a.w,sv_disp(a3)
		bsr	SmField
		addq.w	#1,d0
		move.w	d0,sv_shown(a3)
.sx		movem.l	(sp)+,d0/a3
		rts

.present	jsr	$40ac4			; the hit flash, as the swap does: recorded
		lea	SmV(pc),a3		; (at the game over it draws the text,
		clr.b	sv_rec(a3)		; $5ca40; it can change a3)
	IFD	SM_TIMING
		bsr	SmNow
		sub.l	sv_tk0(a3),d0
		move.l	sv_tidx(a3),d1		; (the log's entry)
		addq.l	#1,sv_tidx(a3)
		and.w	#SM_TRING-1,d1
		lsl.l	#4,d1
		add.l	sv_mem(a3),d1
		add.l	#em_tring,d1
		move.l	d1,sv_tent(a3)
		move.l	d1,a0
		clr.l	(a0)+
		clr.l	(a0)+
		clr.l	(a0)+
		clr.l	(a0)
		move.l	d1,a0
		move.w	d0,(a0)
		move.l	sv_ptr(a3),d1
		sub.l	sv_cur(a3),d1
		lsr.l	#4,d1
		move.w	d1,12(a0)
		add.l	d0,sv_tlog(a3)
		addq.l	#1,sv_tlog+4(a3)
		cmp.l	sv_tlog+8(a3),d0
		bls.b	.tl
		move.l	d0,sv_tlog+8(a3)
.tl
	ENDC
		addq.l	#1,sv_ticks(a3)
		addq.w	#1,$1884.w		; the frames counted
		move.l	sv_ptr(a3),d0		; statistics
		sub.l	sv_cur(a3),d0
		lsr.l	#4,d0
		cmp.l	sv_maxops(a3),d0
		bls.b	.m
		move.l	d0,sv_maxops(a3)
.m		cmp.w	#SM_OPS-2*SM_CALLSZ,d0
		blo.b	.o
		addq.l	#1,sv_ovf(a3)
.o		bsr	SmPair
		bsr	SmHash
	IFD	VERIFY
		bsr	SmCheck
	ENDC
		move.w	sv_late(a3),d1		; late ticks: the share decays by 1/16 a tick
		lsr.w	#4,d1
		sub.w	d1,sv_late(a3)
		bsr	SmField			; B: back in step if late by more than a
		sub.w	sv_base(a3),d0		; frame, or implausibly early
		cmp.w	#SM_N-1,d0
		bgt.b	.lt
		cmp.w	#-6,d0
		bge.b	.ins
		bra.b	.rs
.lt		tst.b	sv_ok(a3)		; (late, unless the state just began)
		beq.b	.rs
		bsr	SmLate
.rs		bsr	SmField
		move.w	d0,sv_lastt(a3)
		subq.w	#1,d0
		move.w	d0,sv_base(a3)
.ins		moveq	#OP_TYPE,d0		; in-between frames only for a recording
		move.l	sv_cur(a3),a0		; that starts with the clear (the others
		and.b	(a0),d0			; draw over what the game's screen holds)
		cmp.b	#OP_CLEAR,d0
		sne	d5
	IFD	SM_TIMING
		addq.l	#1,sv_why(a3)
		tst.b	d5
		beq.b	.wy
		addq.l	#1,sv_why+4(a3)
.wy
	ENDC
	IFND	SM_ALLSTATES			; (checking them all: the exact frame only,
		tst.b	sv_ok(a3)		; at the game's speed)
		bne.b	.frame
	ENDC
		st	d5
.frame		move.w	sv_r(a3),d0		; j: the first field the frame can make, after
		bsr	SmEta			; its drawing (by the last frame's time) and
		move.w	sv_lastt(a3),d1		; after the frame queued last
		addq.w	#1,d1
		cmp.w	d1,d0
		bpl.b	.e
		move.w	d1,d0
.e		sub.w	sv_base(a3),d0
		cmp.w	#1,d0
		bge.b	.a
		moveq	#1,d0
.a		cmp.w	#SM_N,d0
		ble.b	.b
		moveq	#SM_N,d0
.b		move.w	d0,d6
	IFD	SM_TIMING
		move.w	sv_lastt(a3),d1		; (the fields passed over)
		sub.w	sv_base(a3),d1
		addq.w	#1,d1
		sub.w	d6,d1
		bpl.b	.wf
		neg.w	d1
		ext.l	d1
		add.l	d1,sv_why+8(a3)
.wf
	ENDC
		cmp.w	#SM_N,d6
		bhs.b	.ex
		tst.b	d5
		bne.b	.xx
		move.w	sv_r(a3),d0		; an in-between frame if the exact frame
		move.w	d0,d1			; still makes its field after it (two frames'
		lsr.w	#2,d1			; time from now and a quarter more: the
		add.w	d1,d0			; recording may have grown since)
		add.w	sv_r(a3),d0
		bsr	SmEta
		sub.w	sv_base(a3),d0
		cmp.w	#SM_N,d0
		bgt.b	.xx
		bsr	SmFreeX			; into one of the extra screens
		tst.l	d0
		bne.b	.in
		move.w	sv_base(a3),d0		; none free: skip this frame
		add.w	d6,d0
		move.w	d0,sv_lastt(a3)
		addq.l	#1,sv_dropped(a3)
		bra.b	.frame
.xx
	IFD	SM_TIMING
		tst.b	d5
		bne.b	.wx
		addq.l	#1,sv_why+12(a3)
.wx
	ENDC
		moveq	#SM_N,d6		; no: the exact frame now
.ex		bsr	SmWaitB0
		move.l	sv_b0(a3),d0
.in		move.l	d0,sv_tgt(a3)
		bsr	SmNow
		move.l	d0,d7
		bsr	SmRender
		bsr	SmNow			; the drawing time in lines
		sub.l	d7,d0
		bpl.b	.r0
		moveq	#0,d0
.r0		cmp.l	#SM_N*313,d0
		bls.b	.rt
		move.l	#SM_N*313,d0
.rt		cmp.l	sv_rmax(a3),d0
		bls.b	.rm
		move.l	d0,sv_rmax(a3)
.rm		move.w	sv_ravg(a3),d1		; average += (this - average) / 8
		lsr.w	#3,d1
		sub.w	d1,sv_ravg(a3)
		add.w	d0,sv_ravg(a3)
	IFD	SM_TIMING
		move.l	sv_tent(a3),a0		; (the log: the frame's lines)
		move.w	2(a0),d1
		addq.w	#1,2(a0)
		cmp.w	#3,d1
		bhs.b	.tf
		add.w	d1,d1
		move.w	d0,4(a0,d1.w)
.tf
	ENDC
		add.w	#SM_MARGIN,d0
		move.w	d0,sv_r(a3)
		addq.l	#1,sv_frames(a3)
	IFD	VERIFY
		bsr	SmPCheck		; (not timed)
	ENDC
	IFD	SM_TIMING
		bsr	SmNow
		move.l	d0,d7
	ENDC
.q		tst.l	sv_ready(a3)		; queue it: one frame at most waits
		bne.b	.q
	IFD	SM_TIMING
		bsr	SmNow
		sub.l	d7,d0
		move.l	sv_tent(a3),a0
		add.w	d0,10(a0)
	ENDC
		move.w	sv_base(a3),d4		; its field
		add.w	d6,d4
		cmp.w	#SM_N,d6
		bhs.b	.qe
		bsr	SmField			; an in-between frame that missed its field
		cmp.w	d0,d4			; (it, or the frame before it, took longer
		bgt.b	.qe			; than planned) is dropped: queued, it would
		move.w	d4,sv_lastt(a3)		; hold up the exact frame
		addq.l	#1,sv_dropped(a3)
		bra.w	.frame
.qe		move.w	d4,sv_rt(a3)
		move.w	d4,sv_lastt(a3)
		cmp.w	#SM_N,d6
		blo.b	.qq
		bsr	SmField			; the exact frame misses its field: late
		cmp.w	d0,d4
		bgt.b	.qq
		tst.b	sv_ok(a3)
		beq.b	.qq
		bsr	SmLate
.qq		bsr	SmSprQ
		move.l	sv_tgt(a3),sv_ready(a3)
		cmp.w	#SM_N,d6
		blo.w	.frame
		add.w	#SM_N,sv_base(a3)	; the tick is presented
		move.w	sv_tcol(a3),d0		; the game's glyph opcodes as its tick would
		bmi.b	.tc			; have left them (the replay's glyphs do not
		jsr	$5c56a			; set them)
		lea	SmV(pc),a3
.tc
		st	sv_ran(a3)
		move.l	sv_tgt(a3),d0		; the game's screens as its swap leaves them:
		move.l	d0,$936.w		; the exact frame shown, the other drawn next
		move.w	d0,$93c.w
		eor.w	#$8000,d0
		move.w	d0,$938.w
		lea	_FixLast(pc),a1		; the timing fix counts from the field before
		move.w	sv_base(a3),d0		; the exact frame's
		subq.w	#1,d0
		move.w	d0,(a1)
		tst.b	sv_slow(a3)		; too slow for in-between frames: direct ticks
		beq.b	.out
		clr.b	sv_slow(a3)
		clr.w	sv_late(a3)
	IFND	SM_ALLSTATES			; (checking them all: never)
		st	sv_direct(a3)
		move.w	$73a.w,sv_dstate(a3)
	ENDC
		move.w	#SM_HOLD,sv_hold(a3)
.out
	IFD	SM_TIMING
		move.l	sv_tent(a3),a0
		move.w	sv_base(a3),14(a0)
	ENDC
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; a3: SmV. A late tick.
SmLate		addq.l	#1,sv_lates(a3)
		add.w	#256/16,sv_late(a3)
		cmp.w	#SM_LATE,sv_late(a3)
		bls.b	.x
		st	sv_slow(a3)
.x		rts

; a3: SmV, d0.w: a drawing time (lines) -> d0.w: the first field a frame drawn from now
; for that long can be shown from (the VBL shows it at the field's start)
SmEta		movem.l	d1-d2,-(sp)
		move.w	d0,d2
.a		bsr.w	SmField
		move.w	d0,d1
		bsr.w	SmLine0
		exg	d0,d1			; d0 the field, d1 the line
		move.w	d0,-(sp)
		bsr.w	SmField
		cmp.w	(sp)+,d0
		bne.b	.a
		add.w	d2,d1
		and.l	#$ffff,d1
		divu	#313,d1
		add.w	d1,d0
		addq.w	#1,d0
		movem.l	(sp)+,d1-d2
		rts

; a3: SmV, d0.l: a screen -> Z clear if it is on display, about to be, or queued
SmBusy		movem.l	d1,-(sp)
		cmp.l	sv_ready(a3),d0
		beq.b	.y
		cmp.l	sv_disp(a3),d0
		beq.b	.y
		cmp.l	sv_odisp(a3),d0
		bne.b	.n
		move.l	d0,-(sp)
		bsr.w	SmField
		sub.w	sv_shown(a3),d0
		movem.l	(sp)+,d0		; (flags kept)
		bmi.b	.y
.n		moveq	#0,d1			; Z set: free
		movem.l	(sp)+,d1
		rts
.y		moveq	#1,d1
		movem.l	(sp)+,d1
		rts

; d0.w <- INTENAR; the interrupts off
SmDi		move.w	$dff01c,d0
		move.w	#$4000,$dff09a
		rts
; d0.w: SmDi's INTENAR: the interrupts on again if they were
SmEi		btst	#14,d0
		beq.b	.x
		move.w	#$c000,$dff09a
.x		rts

; a3: SmV -> d0.l: SM_X0 or SM_X1, whichever is neither on display nor queued, waiting
; for the queued frame to be shown if both are; 0 if there is none (one is shown and the
; other queued: a frame skipped, not waited for).
SmFreeX		movem.l	d1-d2,-(sp)
.again		bsr	SmDi			; (no VBL between the tests)
		move.w	d0,d2
		move.l	#SM_X0,d0
		bsr	SmBusy
		beq.b	.ok
		move.l	#SM_X1,d0
		bsr	SmBusy
		beq.b	.ok
		move.w	d2,d0
		bsr	SmEi
		moveq	#0,d0
		bra.b	.x
.ok		move.l	d0,d1
		move.w	d2,d0
		bsr	SmEi
		move.l	d1,d0
.x		movem.l	(sp)+,d1-d2
		rts

; a3: SmV. Waits until the game's back screen (sv_b0) is neither on display nor queued.
SmWaitB0	move.l	d0,-(sp)
.w		move.l	sv_b0(a3),d0
		bsr	SmBusy
		bne.b	.w
		move.l	(sp)+,d0
		rts

; a3: SmV. Waits until no frame is queued (the display is the game's front screen
; then): before the game draws into its back screen itself.
SmDrain		tst.l	sv_ready(a3)
		bne.b	SmDrain
		rts

; $1806 in the VBL server (every register saved): the timing fix's field count, then the
; queued frame shown from its field (or late: at once). Its bitplane pointers go into
; the copper list, which loaded the old ones at line 0, and into BPL1PT-BPL4PT, before
; the display starts; after SM_VLINE only into the copper list, shown from the next field.
SmVbl		lea	_FixFields(pc),a0
		addq.w	#1,(a0)
		lea	SmV(pc),a3
		move.l	sv_ready(a3),d1
		beq.w	.x
		move.w	(a0),d0
		sub.w	sv_rt(a3),d0
		bpl.b	.show
		cmp.w	#-6,d0			; (implausibly far ahead)
		bge.w	.x
.show		clr.l	sv_ready(a3)
		move.l	sv_disp(a3),sv_odisp(a3)
		move.l	d1,sv_disp(a3)
		move.w	(a0),d2			; on display from this field, or the next
		tst.b	sv_rspr+6(a3)		; the ship's sprite as of this frame
		beq.b	.ns
		move.l	sv_rspr(a3),$470ba
		move.w	sv_rspr+4(a3),$470da
		move.w	sv_rspr+2(a3),$470dc
.ns
		bsr.w	SmLine0
		cmp.w	#SM_VLINE,d0
		bhi.b	.late
		lea	$dff0e0,a1
		move.l	d1,d0
		move.l	d0,(a1)+
		add.l	#8000,d0
		move.l	d0,(a1)+
		add.l	#8000,d0
		move.l	d0,(a1)+
		add.l	#8000,d0
		move.l	d0,(a1)
		bra.b	.cop
.late		addq.w	#1,d2
.cop		move.w	d2,sv_shown(a3)
		move.w	#8000,d0		; as the swap writes them
		move.w	d1,$1bca.w
		add.w	d0,d1
		move.w	d1,$1bd2.w
		add.w	d0,d1
		move.w	d1,$1bda.w
		add.w	d0,d1
		move.w	d1,$1be2.w
		swap	d1
		move.w	d1,$1bc6.w
		move.w	d1,$1bce.w
		move.w	d1,$1bd6.w
		move.w	d1,$1bde.w
.x		jmp	$52690			; the original call, returns to the VBL server

; The ship's sprite (sprites 0 and 1, side by side: Vader's in the TIE fighters, state 2,
; and its flight away, $15): $4704a sets their control words ($470ba, $470da) from its
; position ($47046, $47048, moved by the tick), $470aa clears them. Written in the tick,
; it jumped once a tick, ahead of the frames still queued. A recording tick keeps it
; (sv_spc) and each frame queued carries it, interpolated from the tick before's
; (SmSprQ), for the VBL to write as it shows the frame.
SmSpr		move.w	$47046,d0		; (as $4704a)
		move.w	$47048,d1
		cmp.w	#196,d0
		blt.b	.a
		move.w	#196,d0
.a		cmp.w	#114,d1
		blt.b	.b
		move.w	#114,d1
.b		cmp.w	#-168,d0
		bgt.b	.c
		move.w	#-168,d0
.c		cmp.w	#-96,d1
		bgt.b	.d
		move.w	#-96,d1
.d		add.w	#265,d0
		add.w	#50,d1
		move.w	#199,d2
		sub.w	d1,d2
		lsr.w	#1,d0
		lea	SmV(pc),a1
		tst.b	sv_rec(a1)
		beq.b	.w
		lea	sv_spc(a1),a0
		move.b	d2,(a0)+
		move.b	d0,(a0)+
		addq.w	#6,d2
		move.b	d2,(a0)+
		st	(a0)
		rts
.w		lea	$470ba,a0
		lea	$470da,a1
		move.b	d2,(a0)+
		move.b	d2,(a1)+
		move.b	d0,(a0)+
		addq.w	#8,d0
		move.b	d0,(a1)+
		addq.w	#6,d2
		move.b	d2,(a0)
		move.b	d2,(a1)
		rts

SmSprOff	move.l	a0,-(sp)		; (as $470aa: none queued after it)
		lea	SmV(pc),a0
		clr.b	sv_rspr+6(a0)
		clr.b	sv_spc+3(a0)
		clr.b	sv_spp+3(a0)
		move.l	(sp)+,a0
		moveq	#0,d0
		move.l	d0,$470ba
		move.l	d0,$470da
		rts

; a3: SmV, d6: the frame (1 to SM_N) -> sv_rspr: the ship's sprite for it. An in-between
; frame's is d6/SM_N of the way from the tick before's, to the nearest line and pixel:
; HSTART counts two pixels, the control word's H0 the one (the game leaves it clear, as
; the exact frame does); the flight's 4 pixels a tick step 1, 2, 1, not 0, 2, 2.
SmSprQ		movem.l	d0-d3/a0-a1,-(sp)
		lea	sv_spc(a3),a0
		lea	sv_rspr(a3),a1
		move.b	3(a0),6(a1)
		beq.b	.x
		moveq	#0,d0			; VSTART, HSTART (pixels), this tick's
		move.b	(a0),d0
		moveq	#0,d1
		move.b	1(a0),d1
		add.w	d1,d1
		cmp.w	#SM_N,d6
		bhs.b	.s
		tst.b	sv_ok(a3)
		beq.b	.s
		tst.b	sv_spp+3(a3)
		beq.b	.s
		moveq	#0,d2			; or the tick before's, and the way from it
		move.b	sv_spp(a3),d2
		bsr.b	.i
		bne.b	.s
		move.w	d3,d0
		exg	d0,d1
		moveq	#0,d2
		move.b	sv_spp+1(a3),d2
		add.w	d2,d2
		bsr.b	.i
		exg	d0,d1
		bne.b	.s
		move.w	d3,d1
.s		move.b	d0,(a1)			; VSTART, VSTOP
		move.b	d0,4(a1)
		addq.b	#6,d0
		move.b	d0,2(a1)
		moveq	#1,d0			; H0
		and.b	d1,d0
		move.b	d0,3(a1)
		lsr.w	#1,d1			; HSTART, the second's 16 pixels on
		move.b	d1,1(a1)
		addq.b	#8,d1
		move.b	d1,5(a1)
.x		movem.l	(sp)+,d0-d3/a0-a1
		rts
; d0: now, d2: before -> d3: d6/SM_N of the way, rounded; NE: moved more than SM_SPRD
.i		move.w	d0,d3
		sub.w	d2,d3
		bpl.b	.ip
		neg.w	d3
.ip		cmp.w	#SM_SPRD,d3
		bhi.b	.ix
		move.w	d0,d3
		sub.w	d2,d3
		muls	d6,d3
		bmi.b	.in
		addq.l	#SM_N/2,d3
		bra.b	.id
.in		subq.l	#SM_N/2,d3
.id		divs	#SM_N,d3
		add.w	d2,d3
		cmp.w	d3,d3			; (EQ)
.ix		rts

; d0.w: this field: the timing fix's count, plus one while the VBL server has not
; counted it yet (VERTB pending)
SmField		move.l	d1,-(sp)
.a		move.w	_FixFields(pc),d0
		move.w	$dff01e,d1
		cmp.w	_FixFields(pc),d0
		bne.b	.a
		btst	#5,d1
		beq.b	.x
		addq.w	#1,d0
.x		move.l	(sp)+,d1
		rts

; d0.w: the beam's line, read until two reads agree
SmLine0		move.l	d1,-(sp)
.a		move.l	$dff004,d0
		lsr.l	#8,d0
		and.w	#$1ff,d0
		move.l	$dff004,d1
		lsr.l	#8,d1
		and.w	#$1ff,d1
		cmp.w	d1,d0
		bne.b	.a
		move.l	(sp)+,d1
		rts

	IFD	SM_BENCH
; Timings once (the 200th tick, before a frame of it): a1 SmV. Into sv_bench, lines:
; 0 16000 bytes Fast to Chip ($60000), 1 Chip to Fast, 2 Fast cleared, 3 2000 pixels
; of lines in Fast (four planes, bset/bclr each), 4 the same into Chip, 5 Chip cleared
; by the CPU
SmBench		move.l	a1,a3
		move.l	sv_mem(a3),a5
		add.l	#em_scr,a5		; (free before a frame)
		lea	sv_bench(a3),a6
		bsr	SmNow
		move.l	d0,d7
		move.l	a5,a0
		lea	$60000,a1
		move.w	#16000/32-1,d1
.t0		REPT	8
		move.l	(a0)+,(a1)+
		ENDR
		dbf	d1,.t0
		bsr.w	.lap
		move.l	a5,a1
		lea	$60000,a0
		move.w	#16000/32-1,d1
.t1		REPT	8
		move.l	(a0)+,(a1)+
		ENDR
		dbf	d1,.t1
		bsr.w	.lap
		move.l	a5,a0
		moveq	#0,d0
		move.w	#16000/32-1,d1
.t2		REPT	8
		move.l	d0,(a0)+
		ENDR
		dbf	d1,.t2
		bsr.w	.lap
		move.l	a5,a0
		bsr.w	.lines
		bsr.w	.lap
		lea	$60000,a0
		bsr.w	.lines
		bsr.w	.lap
		lea	$60000,a0
		moveq	#0,d0
		move.w	#16000/32-1,d1
.t5		REPT	8
		move.l	d0,(a0)+
		ENDR
		dbf	d1,.t5
		bsr.w	.lap
		rts
.lap		bsr	SmNow
		move.l	d0,d1
		sub.l	d7,d1
		move.l	d1,(a6)+
		bsr	SmNow			; (SmNow itself not counted)
		move.l	d0,d7
		rts
; 50 lines of 40 pixels (dx 40, dy 25) in planes of 4000 bytes at a0: a Bresenham
; step a pixel, the colour's planes set, the others cleared
.lines		moveq	#50-1,d6
.ln		move.l	a0,a2
		moveq	#7,d4			; the bit
		moveq	#40-1,d5
		moveq	#-20,d3			; the error
.px		bset	d4,(a2)
		bclr	d4,4000(a2)
		bset	d4,8000(a2)
		bclr	d4,12000(a2)
		subq.b	#1,d4
		bpl.b	.nx
		moveq	#7,d4
		addq.l	#1,a2
.nx		add.w	#25,d3
		bmi.b	.ny
		sub.w	#40,d3
		lea	40(a2),a2
.ny		dbf	d5,.px
		lea	40(a0),a0
		dbf	d6,.ln
		rts
	ENDC

; d0.l: the time in lines (field * 313 + line; for differences)
SmNow		move.l	d1,-(sp)
.a		bsr.w	SmField
		move.w	d0,d1
		bsr.w	SmLine0
		exg	d0,d1
		move.w	d0,-(sp)
		bsr.w	SmField
		cmp.w	(sp)+,d0
		bne.b	.a
		and.l	#$ffff,d0
		mulu	#313,d0
		and.l	#$ffff,d1
		add.l	d1,d0
		move.l	(sp)+,d1
		rts

;----------------------------------------------------------------------------
; Pairing

; d0.l: a key -> d0.w: its hash's offset in the table; \1 trashed
SmH		MACRO
		move.l	d0,\1
		swap	\1
		eor.w	\1,d0
		move.w	d0,\1
		lsr.w	#7,\1
		eor.w	\1,d0
		and.w	#SM_HASH-1,d0
		add.w	d0,d0
		ENDM

; a3: SmV. Pairs each line and plot of the current recording with the op of the same
; name in the previous one (its hash table), unless it moved too far.
SmPair		move.l	d7,-(sp)
		move.l	sv_cur(a3),a0
		move.l	sv_ptr(a3),a2
		moveq	#0,d5			; paired
		moveq	#0,d6			; not
		tst.b	sv_ok(a3)
		beq.w	.done
		move.l	sv_prev(a3),a4
		lea	em_hash(a4),a5
		lea	em_next(a4),a6
.loop		cmp.l	a2,a0
		bhs.w	.done
		moveq	#OP_TYPE,d0
		and.b	(a0),d0
		cmp.b	#OP_CALL,d0
		beq.w	.call
		cmp.b	#OP_HLINE,d0
		bhi.w	.next
		move.l	2(a0),d0
		SmH	d1
		moveq	#-1,d7			; the earliest unused one near enough: ops of
		moveq	#0,d1			; the same key pair in order (a model drawn
		move.w	(a5,d0.w),d1		; twice), index + 1 (the chain: latest first)
.chain		beq.b	.end
		subq.w	#1,d1
		move.l	d1,d2
		lsl.l	#4,d2
		lea	(a4,d2.l),a1
		move.l	2(a1),d0
		cmp.l	2(a0),d0
		bne.b	.n
		move.b	(a1),d0			; the type (the colour can change: a face's
		cmp.b	(a0),d0			; shade; a used one is marked: not the same)
		bne.b	.n
		bsr.b	.near
		bne.b	.n
		move.w	d1,d7
.n		add.w	d1,d1
		move.w	(a6,d1.w),d1
		bra.b	.chain
.end		tst.w	d7
		bmi.b	.none
		move.w	d7,14(a0)
		moveq	#0,d2
		move.w	d7,d2
		lsl.l	#4,d2
		bset	#OPF_USED,(a4,d2.l)
		addq.l	#1,d5
		bra.b	.next
.none		addq.l	#1,d6
.next		lea	SM_OPSZ(a0),a0
		bra.w	.loop
.call		lea	SM_CALLSZ*SM_OPSZ(a0),a0
		bra.w	.loop
.done		move.l	d5,sv_paired(a3)
		move.l	d6,sv_unpaired(a3)
		tst.b	sv_ok(a3)
		beq.b	.x
		bsr.w	SmObjOff
.x		move.l	(sp)+,d7
		rts
; a0: the op, a1: the previous one -> Z set if each word moved no more than allowed
.near		move.w	#SM_TL,d3		; how far it may have moved: lines (named by
		moveq	#OP_TYPE,d0		; their object, a near one's ends move far)
		and.b	(a0),d0
		cmp.b	#OP_LINE,d0
		beq.b	.t
		moveq	#SM_T,d3
		btst	#OPF_ID,(a0)
		beq.b	.t
		moveq	#SM_TID,d3
.t		movem.l	a0-a1,-(sp)
		addq.l	#6,a0
		addq.l	#6,a1
		moveq	#4-1,d4
.c		move.w	(a0)+,d0
		sub.w	(a1)+,d0
		bvs.b	.far
		bpl.b	.p
		neg.w	d0
.p		cmp.w	d3,d0
		bgt.b	.far
		dbf	d4,.c
		movem.l	(sp)+,a0-a1
		moveq	#0,d0
		rts
.far		movem.l	(sp)+,a0-a1
		moveq	#1,d0
		rts

; \1.w (a data register) into the box at \2(a3): its min, max
SmBox		MACRO
		cmp.w	\2(a3),\1
		bge.b	.a\@
		move.w	\1,\2(a3)
.a\@		cmp.w	\2+2(a3),\1
		ble.b	.b\@
		move.w	\1,\2+2(a3)
.b\@
		ENDM

; a3: SmV. A model's lines not paired (a face turned into view), or far off the model's
; move, move with the model: their ends before (em_oprv's entry n, pair -2-n) are the
; corners other lines share, else by the model's box (.vtx). A model is a run of its
; object's lines. d0-d6/a0-a2/a4-a6 trashed.
SmObjOff	move.l	sv_cur(a3),a0
		move.l	sv_prev(a3),a4
		moveq	#0,d6			; entries used
.l		cmp.l	sv_ptr(a3),a0
		bhs.w	.x
		move.b	(a0),d0
		and.b	#1<<OPF_ID|OP_TYPE,d0
		cmp.b	#1<<OPF_ID|OP_LINE,d0
		beq.w	.st
		moveq	#OP_TYPE,d0
		and.b	(a0),d0
		lea	SM_OPSZ(a0),a0
		cmp.b	#OP_CALL,d0
		bne.w	.l
		lea	(SM_CALLSZ-1)*SM_OPSZ(a0),a0
		bra.w	.l
.st		move.l	a0,a1			; the run, a0 to a1
		move.l	#$7fff8000,d0		; the boxes empty
		move.l	d0,sv_obox(a3)
		move.l	d0,sv_obox+4(a3)
		move.l	d0,sv_obox+8(a3)
		move.l	d0,sv_obox+12(a3)
		moveq	#0,d2			; its paired ends' moves, x
		moveq	#0,d3			; y
		moveq	#0,d4			; the ends
		moveq	#0,d5			; lines not paired
.r		cmp.l	sv_ptr(a3),a1
		bhs.w	.re
		move.b	(a1),d0
		and.b	#1<<OPF_ID|OP_TYPE,d0
		cmp.b	#1<<OPF_ID|OP_LINE,d0
		bne.w	.re
		move.w	2(a1),d0		; the object (the key's bits 17-31)
		move.w	2(a0),d1
		eor.w	d1,d0
		and.w	#$fffe,d0
		bne.w	.re
		moveq	#0,d1
		move.w	14(a1),d1
		bmi.w	.ru
		lsl.l	#4,d1
		lea	6(a4,d1.l),a2
		moveq	#2-1,d1
.e		move.w	(a2)+,d0		; x before
		SmBox	d0,sv_obox+8
		neg.w	d0
		add.w	6(a1),d0
		ext.l	d0
		add.l	d0,d2
		move.w	(a2)+,d0		; y before
		SmBox	d0,sv_obox+12
		neg.w	d0
		add.w	8(a1),d0
		ext.l	d0
		add.l	d0,d3
		move.w	6(a1),d0		; now
		SmBox	d0,sv_obox
		move.w	8(a1),d0
		SmBox	d0,sv_obox+4
		addq.l	#4,a1			; (the other end)
		dbf	d1,.e
		subq.l	#8,a1
		addq.w	#2,d4
		bra.w	.rn
.ru		addq.w	#1,d5
.rn		lea	SM_OPSZ(a1),a1
		bra.w	.r
.re		tst.w	d4
		beq.w	.nx
		divs	d4,d2			; (each end moved SM_TL at most: fits)
		divs	d4,d3
		lea	sv_obox(a3),a2
		bsr.w	.size			; moved farther than its size (now or before,
		move.w	d0,d1			; the smaller): another model in its slot,
		lea	sv_obox+8(a3),a2	; drawn where it is
		bsr.w	.size
		cmp.w	d1,d0
		ble.w	.sm
		move.w	d1,d0
.sm		add.w	#SM_TJ,d0
		move.w	d2,d1
		bpl.w	.ax
		neg.w	d1
.ax		cmp.w	d0,d1
		bgt.w	.new
		move.w	d3,d1
		bpl.w	.ay
		neg.w	d1
.ay		cmp.w	d0,d1
		bgt.w	.new
		move.l	a0,-(sp)		; its lines far off the model's box (the
		moveq	#0,d1			; place in the list drew another edge): not
		moveq	#0,d5			; paired, when most fit it (a model near the
.pc		move.w	14(a0),d0		; camera grows faster than its box)
		bmi.b	.pd
		addq.w	#1,d1
		bsr.w	.dev
		bls.b	.pd
		addq.w	#2,d5
.pd		lea	SM_OPSZ(a0),a0
		cmp.l	a1,a0
		blo.b	.pc
		move.l	(sp),a0
		cmp.w	d1,d5
		bhi.b	.pb
.pa		move.w	14(a0),d0
		bmi.b	.pn
		bsr.w	.dev
		bls.b	.pn
		move.w	#-1,14(a0)
.pn		lea	SM_OPSZ(a0),a0
		cmp.l	a1,a0
		blo.b	.pa
		move.l	(sp),a0
.pb		cmp.w	#-1,14(a0)		; those not paired: their ends before
		bne.b	.pe
		cmp.w	#SM_OOFF,d6
		bhs.b	.pe
		move.l	sv_mem(a3),a2
		add.l	#em_oprv,a2
		move.w	d6,d0
		lsl.w	#3,d0
		add.w	d0,a2
		movem.w	6(a0),d0-d1
		bsr.w	.vtx
		move.w	d0,(a2)+
		move.w	d1,(a2)+
		movem.w	10(a0),d0-d1
		bsr.w	.vtx
		move.w	d0,(a2)+
		move.w	d1,(a2)
		moveq	#-2,d0
		sub.w	d6,d0
		move.w	d0,14(a0)
		addq.w	#1,d6
.pe		lea	SM_OPSZ(a0),a0
		cmp.l	a1,a0
		blo.b	.pb
		addq.l	#4,sp
.nx		move.l	a1,a0
		bra.w	.l
.new		move.w	#-1,14(a0)		; (the run: not paired)
		lea	SM_OPSZ(a0),a0
		cmp.l	a1,a0
		blo.w	.new
		bra.w	.l
.x		rts
; d0.w, d1.w: an end now -> d0.w, d1.w: before. 4(sp): the run's first op, a1 after it.
; The end of a paired line at the same place now (the corner the faces share), else
; the box of the paired lines' ends now mapped to theirs before (the move and the
; model's growth), else the model's move (d2, d3). d4/d5/a5/a6 trashed.
.vtx		move.l	4(sp),a5
.vl		cmp.l	a1,a5
		bhs.b	.vb
		move.w	14(a5),d4
		bmi.b	.vn
		moveq	#0,d5
		cmp.w	6(a5),d0
		bne.b	.v2
		cmp.w	8(a5),d1
		beq.b	.vf
.v2		moveq	#4,d5
		cmp.w	10(a5),d0
		bne.b	.vn
		cmp.w	12(a5),d1
		beq.b	.vf
.vn		lea	SM_OPSZ(a5),a5
		bra.b	.vl
.vf		ext.l	d4
		lsl.l	#4,d4
		lea	6(a4,d4.l),a6
		add.w	d5,a6
		move.w	(a6)+,d0
		move.w	(a6),d1
		rts
.vb		lea	sv_obox(a3),a6
		bsr.b	.vm
		exg	d0,d1
		exg	d2,d3
		addq.l	#4,a6
		bsr.b	.vm
		exg	d2,d3
		exg	d0,d1
		rts
.vm		move.w	2(a6),d4		; d0 by the box at a6 (now; +8 before)
		sub.w	(a6),d4
		ble.b	.vt
		move.w	d0,a5
		move.w	10(a6),d5
		sub.w	8(a6),d5
		sub.w	(a6),d0
		muls	d5,d0
		divs	d4,d0
		bvs.b	.vo
		add.w	8(a6),d0
		rts
.vo		move.w	a5,d0			; (overflow: the move)
.vt		sub.w	d2,d0
		rts
; a2: a box (x min, max, y min, max) -> d0.w: its larger side. d4 trashed.
.size		move.w	2(a2),d0
		sub.w	(a2),d0
		move.w	6(a2),d4
		sub.w	4(a2),d4
		cmp.w	d4,d0
		bge.w	.sz
		move.w	d4,d0
.sz		rts
; d0.w: a0's pair -> LS if each end before is within SM_TDEV of where the model's box
; puts it (.vb: the model's move and growth). d0/d4/a2 trashed.
.dev		movem.l	d1/d5/a5-a6,-(sp)
		ext.l	d0
		lsl.l	#4,d0
		lea	6(a4,d0.l),a2
		movem.w	6(a0),d0-d1
		bsr.w	.vb
		bsr.b	.dd
		bhi.b	.dx
		movem.w	10(a0),d0-d1
		bsr.w	.vb
		bsr.b	.dd
		bhi.b	.dx
		movem.l	(sp)+,d1/d5/a5-a6
		moveq	#0,d0			; LS
		rts
.dx		movem.l	(sp)+,d1/d5/a5-a6
		moveq	#1,d0			; HI
		rts
.dd		sub.w	(a2)+,d0		; d0, d1 against the end at a2 -> HI if far
		bpl.b	.d1
		neg.w	d0
.d1		sub.w	(a2)+,d1
		bpl.b	.d2
		neg.w	d1
.d2		cmp.w	d1,d0
		bhs.b	.d3
		move.w	d1,d0
.d3		cmp.w	#SM_TDEV,d0
		rts

; a3: SmV. The current recording's hash table, for the next tick's pairing.
SmHash		move.l	sv_cur(a3),a4
		lea	em_hash(a4),a5
		lea	em_next(a4),a6
		move.l	a5,a0			; cleared
		move.w	#SM_HASH/2-1,d0
		moveq	#0,d1
.clr		move.l	d1,(a0)+
		dbf	d0,.clr
		move.l	a4,a0
		move.l	sv_ptr(a3),a2
		moveq	#0,d2			; the op's index
.loop		cmp.l	a2,a0
		bhs.b	.done
		moveq	#OP_TYPE,d0
		and.b	(a0),d0
		cmp.b	#OP_CALL,d0
		beq.b	.call
		cmp.b	#OP_HLINE,d0
		bhi.b	.next
		move.l	2(a0),d0
		SmH	d1
		move.w	(a5,d0.w),d1		; the chain: this op first
		move.w	d2,d3
		add.w	d3,d3
		move.w	d1,(a6,d3.w)
		move.w	d2,d1
		addq.w	#1,d1
		move.w	d1,(a5,d0.w)
.next		lea	SM_OPSZ(a0),a0
		addq.w	#1,d2
		bra.b	.loop
.call		lea	SM_CALLSZ*SM_OPSZ(a0),a0
		addq.w	#SM_CALLSZ,d2
		bra.b	.loop
.done		rts

;----------------------------------------------------------------------------
; Drawing

; a3: SmV, d6.w: the frame (1..SM_N). Draws the current recording into sv_tgt, d6/SM_N of
; the way from the previous recording's (SM_N: exactly). Not recording: the hooks run the
; game's routines.
;
; By bands: a recording that starts with the clear is drawn only where the frame differs
; from what sv_tgt shows. Each band of 8 rows has a signature, of the ops drawn in it
; (their coordinates as drawn, in order); the bands whose signature is not the one sv_tgt
; was last drawn with are cleared and their ops drawn again. An op drawn draws all its
; bands, so all of them are drawn (SmPrep).
SmRender	movem.l	d0-d7/a0-a6,-(sp)
		move.l	$936.w,-(sp)		; what the replay changes, restored after
		move.l	$76e.w,-(sp)
		move.l	$774.w,-(sp)
		move.l	$77a.w,-(sp)
		move.w	$946.w,-(sp)
	IFD	SM_TIMING
		bsr	SmNow			; (slot 4: all of it, in lines)
		move.l	d0,sv_t0(a3)
	ENDC
		move.l	sv_tgt(a3),$936.w
		cmp.w	#SM_N,d6
		seq	sv_exact(a3)
		move.l	#32768,d0
		mulu	d6,d0
		divu	#SM_N,d0
		move.w	d0,sv_f(a3)
	IFD	SM_TIMING
		bsr	SmCC
		move.l	d0,-(sp)
	ENDC
		bsr	SmPrep
	IFD	SM_TIMING
		moveq	#0,d1			; (slot 0: SmPrep)
		bsr	SmCost
	ENDC
		move.l	d7,sv_dirty(a3)
		bsr	SmSIdx			; the screen's columns with pixels (all, if
		lea	sv_wok(a3),a0		; not known)
		move.b	(a0,d0.w),d2
		mulu	#SM_WCOL,d0
		add.l	sv_mem(a3),d0
		add.l	#em_wcol,d0
		move.l	d0,sv_wcp(a3)
		tst.b	d2
		bne.b	.wn
		move.l	d0,a0
		moveq	#-1,d1
		moveq	#SM_WCOL/4-1,d2
.wb		move.l	d1,(a0)+
		dbf	d2,.wb
.wn		clr.l	sv_fr0(a3)
		tst.b	sv_part(a3)
		beq.b	.d
	IFND	SM_NOFR			; (the build before, for A/B runs)
		tst.b	sv_ovl(a3)
		beq.b	.nf
		bsr	SmFPre			; (d7: less the run's bands it copies)
		bsr	SmFNext
.nf
	ENDC
	IFD	SM_TIMING
		bsr	SmCC
		move.l	d0,-(sp)
	ENDC
		bsr	SmBClr
	IFD	SM_TIMING
		moveq	#OP_CLEAR,d1		; (the clear's slot: SmBClr)
		bsr	SmCost
	ENDC
.d		move.l	$1368.w,sv_clipw(a3)	; the clip window, for the lines
		move.l	$136c.w,sv_clipw+4(a3)
		clr.l	sv_dqn(a3)		; (sv_dqh)
		clr.l	sv_dqu(a3)
		move.l	sv_cur(a3),a5
		move.l	sv_mem(a3),a1
		add.l	#em_scr,a1
.loop		cmpa.l	sv_ptr(a3),a5
		bhs.w	.done
		moveq	#OP_TYPE,d0
		and.b	(a5),d0
		lea	SM_OPSZ(a5),a4		; the next op
		cmp.b	#OP_CALL,d0
		bne.b	.o
		lea	SM_CALLSZ*SM_OPSZ(a5),a4
.o		cmpa.l	sv_fr0(a3),a5
		beq.w	.fr
		tst.b	sv_part(a3)
		beq.b	.go
		move.l	12(a1),d1		; by bands: any of its to draw?
		and.l	sv_dirty(a3),d1
		beq.b	.skip
.go		tst.w	sv_dqn(a3)		; glyphs queued in its bands (or anywhere):
		beq.b	.pl			; drawn first
		cmp.b	#OP_CLEAR,d0
		beq.b	.dq
		move.l	sv_dqu(a3),d1
		bset	#31,d1
		and.l	12(a1),d1
		beq.b	.pl
		cmp.b	#OP_GLYPH,d0		; (a glyph in the screen: queued after them)
		bne.b	.dq
		btst	#OPF_ABS,(a5)
		beq.b	.pl
.dq		bsr	SmDqAll
.pl		bsr	SmPlanes
	IFD	SM_TIMING
		move.w	d0,-(sp)
		bsr	SmCC
		move.l	d0,-(sp)
		move.w	4(sp),d0
	ENDC
		add.w	d0,d0
		move.w	.tab(pc,d0.w),d0
		movem.l	a1/a3-a5,-(sp)
		jsr	.tab(pc,d0.w)
		movem.l	(sp)+,a1/a3-a5
	IFD	SM_TIMING
		bsr	SmCC
		sub.l	(sp)+,d0
		bpl.b	.cp
		add.l	#313*227,d0
.cp		move.w	(sp)+,d1
		lsl.w	#2,d1
		lea	sv_tcost(a3),a0
		add.l	d0,(a0,d1.w)
		lea	sv_tcnt(a3),a0
		addq.l	#1,(a0,d1.w)
	ENDC
.skip		move.l	a4,a5
		lea	16(a1),a1
		bra.w	.loop
.tab		dc.w	.nop-.tab,.line-.tab,.vline-.tab,.plot-.tab,.hline-.tab
		dc.w	.glyph-.tab,.clear-.tab,.call-.tab
.nop		rts
.fr		bsr	SmFRun			; (a5, a1: after the run)
		bsr	SmFNext
		bra.w	.loop
.done		bsr	SmDqAll
		bsr	SmSIdx			; what sv_tgt now shows
		lea	sv_wok(a3),a0
		st	(a0,d0.w)
		lea	sv_tok(a3),a0
		move.b	sv_part(a3),(a0,d0.w)
		beq.b	.r
		bsr	SmClip
		lsl.w	#2,d0
		lea	sv_tclip(a3),a0
		move.l	d1,(a0,d0.w)
		mulu	#SM_BANDS,d0
		lea	sv_tsig(a3),a1
		add.l	d0,a1
		lea	sv_nsig(a3),a0
		moveq	#SM_BANDS-1,d0
.ts		move.l	(a0)+,(a1)+
		dbf	d0,.ts
.r
	IFD	SM_TIMING
		bsr	SmNow
		sub.l	sv_t0(a3),d0
		add.l	d0,sv_tcost+4*OP_HLINE(a3)
		addq.l	#1,sv_tcnt+4*OP_HLINE(a3)
		cmp.l	sv_t0+4(a3),d0		; and the longest
		bls.b	.tm
		move.l	d0,sv_t0+4(a3)
.tm
	ENDC
		move.w	(sp)+,$946.w
		move.l	(sp)+,$77a.w
		move.l	(sp)+,$774.w
		move.l	(sp)+,$76e.w
		move.l	(sp)+,$936.w
		movem.l	(sp)+,d0-d7/a0-a6
		rts

; a1: the op's coordinates (SmPrep)
.line		moveq	#0,d7
		move.b	1(a5),d7
		movem.w	(a1),d0-d3
		bra	SmLineF
.vline		movem.w	(a1),d0-d3
		move.b	1(a5),$947.w
		move.w	d0,$774.w
		move.w	d1,$770.w
		move.w	d3,$776.w
		jmp	$43832
.plot		movem.w	(a1),d0-d1
		move.b	1(a5),$947.w
		jmp	$435a0
.hline		movem.w	(a1),d0-d2
		move.b	1(a5),$947.w
		jmp	$43d04
.clear		jmp	$3f742
.glyph		move.l	6(a5),a0
		btst	#OPF_ABS,(a5)
		bne.b	.ga
		add.l	sv_tgt(a3),a0
		tst.b	sv_ovl(a3)		; queued, for the lines' blits (SmDq1);
		beq.w	SmGlyphRun		; the loop skips the run's others
		cmp.w	#SM_DQ,sv_dqn(a3)
		bhs.b	.gf
		bsr	SmGScan
		subq.l	#1,d7
		lsl.l	#4,d7
		add.l	d7,4(sp)
		add.l	d7,12(sp)
		move.w	sv_dqn(a3),d0
		addq.w	#1,sv_dqn(a3)
		lsl.w	#3,d0
		lea	sv_dq(a3),a0
		add.w	d0,a0
		move.l	a1,(a0)+
		move.l	a5,(a0)
		move.l	12(a1),d0
		or.l	d0,sv_dqu(a3)
		rts
.gf		bsr	SmDqAll
		bra.w	SmGlyphRun
.ga		move.w	4(a5),d0
		move.b	1(a5),d3
		move.w	2(a5),d1
		move.b	10(a5),d2
		bra.w	SmGlyphD
.call		move.l	68(a5),sv_jmp(a3)
		move.w	2(a5),d2		; the registers, those in the screen relative
		lea	4(a5),a0
		lea	sv_regs(a3),a1
		moveq	#0,d3
		moveq	#15-1,d4
.cr		move.l	(a0)+,d0
		btst	d3,d2
		beq.b	.ra
		add.l	sv_tgt(a3),d0
.ra		move.l	d0,(a1)+
		addq.w	#1,d3
		dbf	d4,.cr
		move.l	64(a5),a0		; the words it reads, as recorded (the
		addq.l	#8,a0			; values now kept)
		lea	72(a5),a1
		lea	sv_cws(a3),a4
	IFD	VERIFY
		move.w	$dff01c,-(sp)		; no interrupts from the words put back to
		move.w	#$7fff,$dff09a		; their restore (as SmCall: the VBL moves
	ENDC					; the crosshair)
.cw		move.l	(a0)+,d0
		beq.b	.cg
		bmi.b	.cw
		move.l	d0,a2
		move.w	(a2),(a4)+
		move.w	(a1)+,(a2)
		bra.b	.cw
.cg		move.l	a5,-(sp)
		bsr.b	.cs
		move.l	(sp)+,a5
		lea	SmV(pc),a3
		move.l	64(a5),a0		; and back
		addq.l	#8,a0
		lea	sv_cws(a3),a4
.cb		move.l	(a0)+,d0
		beq.b	.cx
		bmi.b	.cb
		move.l	d0,a2
		move.w	(a4)+,(a2)
		bra.b	.cb
.cx
	IFD	VERIFY
		move.w	(sp)+,d0
		or.w	#$8000,d0
		move.w	d0,$dff09a
	ENDC
		rts
.cs		move.l	sv_jmp(a3),-(sp)	; the site, back after its rts
		movem.l	sv_regs(a3),d0-d7/a0-a6
		rts				; into its trampoline

; a3: SmV, a5: the op, a1: its scratch, d0.w: its type (kept). The screen's columns
; with pixels (sv_wcp), as the op leaves them: in each band of the op, the columns it
; can set pixels in, for the planes its colour sets (a site: all). A line's are SmLCols'.
SmPlanes	movem.l	d0-d5/a0,-(sp)
		cmp.b	#OP_LINE,d0
		beq.w	.x
		move.l	sv_wcp(a3),a0
		cmp.b	#OP_CLEAR,d0
		beq.b	.clr
		move.l	12(a1),d1		; its bands
		bpl.b	.b
		moveq	#-1,d1			; (always drawn: anywhere)
.b		moveq	#-1,d3			; its columns: all, unless known
		moveq	#15,d2			; the planes it sets
		cmp.b	#OP_CALL,d0
		beq.b	.m
		and.b	1(a5),d2
		cmp.b	#OP_GLYPH,d0
		beq.b	.g
		move.w	(a1),d4			; plot, vertical line: x; horizontal: x0, x1
		move.w	d4,d5
		cmp.b	#OP_HLINE,d0
		bne.b	.c
		move.w	2(a1),d5
		bra.b	.c
.g		btst	#OPF_ABS,(a5)
		bne.b	.m
		move.l	6(a5),d4		; the byte, and the run's four from its even
		divu	#40,d4			; address (and half a glyph on)
		swap	d4
		and.w	#$fffe,d4
		lsl.w	#3,d4
		moveq	#39,d5
		add.w	d4,d5
.c		bsr	SmCols
.m		moveq	#0,d0			; the band
.mb		btst	d0,d1
		beq.b	.mn
		move.w	d0,d4
		lsl.w	#2,d4
		move.b	d2,d5
.mp		lsr.b	#1,d5
		bcc.b	.ms
		or.l	d3,(a0,d4.w)
.ms		add.w	#SM_BANDS*4,d4
		tst.b	d5
		bne.b	.mp
.mn		addq.w	#1,d0
		cmp.w	#SM_BANDS,d0
		blo.b	.mb
		bra.b	.x
.clr		moveq	#SM_WCOL/4-1,d1		; the clear: none
.cl		clr.l	(a0)+
		dbf	d1,.cl
.x		movem.l	(sp)+,d0-d5/a0
		rts

; d4.w, d5.w: pixel columns from, to (either order) -> d3.l: their columns, with a
; pixel more each side (none off the screen). a3: SmV; d4/d5 trashed.
SmCols		cmp.w	d4,d5
		bge.b	.o
		exg	d4,d5
.o		subq.w	#1,d4
		bpl.b	.a
		moveq	#0,d4
.a		addq.w	#1,d5
		cmp.w	#319,d5
		ble.b	.b
		move.w	#319,d5
.b		cmp.w	#319,d4
		bgt.b	.z
		tst.w	d5
		bmi.b	.z
		move.l	a0,-(sp)
		move.l	sv_mem(a3),a0
		add.l	#em_xcol,a0
		move.b	(a0,d5.w),d5
		move.b	(a0,d4.w),d4
		move.l	(sp)+,a0
		moveq	#2,d3			; 2 << last - 1 << first
		lsl.l	d5,d3
		moveq	#1,d5
		lsl.l	d4,d5
		sub.l	d5,d3
		rts
.z		moveq	#0,d3
		rts

; A line of the replay, clipped: d0.w, d1.w to d2.w, d3.w, d7.b its colour -> d7 bits
; 8-11: the planes to blit, those its colour sets and those with pixels in a column it
; can set pixels in (in each band it crosses: elsewhere the plane is zero already); the
; planes its colour sets get its columns (sv_wcp). a3: SmV; d4-d6/a0-a2 trashed.
SmLCols		movem.l	d0-d3,-(sp)
		and.w	#$ff,d7
		moveq	#15,d4
		and.b	d7,d4
		lsl.w	#8,d4
		or.w	d4,d7
		move.w	#199,d4			; the rows, top first
		sub.w	d1,d4
		move.w	#199,d5
		sub.w	d3,d5
		cmp.w	d4,d5
		bge.b	.o
		exg	d4,d5
		exg	d0,d2
.o		tst.w	d4
		bpl.b	.o1
		moveq	#0,d4
.o1		cmp.w	#199,d5
		ble.b	.o2
		move.w	#199,d5
.o2		move.w	d4,sv_lr0(a3)
		move.w	d5,sv_lr1(a3)
		move.w	d0,a1			; a1: x at the first row, a2: to the last,
		sub.w	d0,d2			; d6: the rows between
		move.w	d2,a2
		move.w	d5,d6
		sub.w	d4,d6
		lsr.w	#3,d4
		move.w	d4,sv_lb(a3)
.band		move.w	sv_lb(a3),d0		; the band's rows, one more each side,
		lsl.w	#3,d0			; within the line's
		move.w	d0,d1
		subq.w	#1,d0
		cmp.w	sv_lr0(a3),d0
		bge.b	.r0
		move.w	sv_lr0(a3),d0
.r0		addq.w	#8,d1
		cmp.w	sv_lr1(a3),d1
		ble.b	.r1
		move.w	sv_lr1(a3),d1
.r1		tst.w	d6
		bne.b	.sl
		move.w	a1,d4			; (horizontal: all of it)
		move.w	a2,d5
		add.w	a1,d5
		bra.b	.cs
.sl		bsr.b	.x
		move.w	d0,d4
		move.w	d1,d0
		bsr.b	.x
		move.w	d0,d5
.cs		bsr	SmCols			; d3: the columns
		move.l	sv_wcp(a3),a0
		move.w	sv_lb(a3),d0
		lsl.w	#2,d0
		add.w	d0,a0
		moveq	#0,d4			; the plane
.p		btst	d4,d7
		beq.b	.pz
		or.l	d3,(a0)
		bra.b	.pn
.pz		move.l	(a0),d0
		and.l	d3,d0
		beq.b	.pn
		move.w	d4,d0
		addq.w	#8,d0
		bset	d0,d7
.pn		lea	SM_BANDS*4(a0),a0
		addq.w	#1,d4
		cmp.w	#4,d4
		blo.b	.p
		move.w	sv_lb(a3),d0
		addq.w	#1,d0
		move.w	d0,sv_lb(a3)
		lsl.w	#3,d0
		cmp.w	sv_lr1(a3),d0
		ble.w	.band
		movem.l	(sp)+,d0-d3
		rts
.x		sub.w	sv_lr0(a3),d0		; d0: a row -> d0: x there; d3 trashed
		move.w	a2,d3
		muls	d3,d0
		divs	d6,d0
		add.w	a1,d0
		rts

; $435f2 for the replay (the pen and $76e-$776 left as they were): the line from d0.w,
; d1.w to d2.w, d3.w, clipped as $4397c clips it to sv_clipw, then blitted as $43624
; blits it, only the planes whose bit (8 to 11) d7.w has; d7.b: the colour. Vertical
; and horizontal lines go to the original. a3: SmV; d0-d7/a0-a2/a4-a6 trashed.
SmLineF		lea	sv_clipw(a3),a0
		move.l	d7,-(sp)
		move.w	d0,d4
		move.w	d1,d5
		bsr.w	.oc
		move.b	d6,sv_lc0(a3)
		move.w	d2,d4
		move.w	d3,d5
		bsr.w	.oc
		move.b	d6,sv_lc1(a3)
.cl		move.b	sv_lc0(a3),d4
		move.b	d4,d5
		or.b	sv_lc1(a3),d5
		beq.w	.in			; both in
		and.b	sv_lc1(a3),d4
		bne.w	.out			; both beyond one edge
		move.b	sv_lc0(a3),d4		; the end outside
		bne.b	.c
		move.b	sv_lc1(a3),d4
.c		move.w	d3,d5
		sub.w	d1,d5			; dy
		bvs.w	.out
		move.w	d2,d6
		sub.w	d0,d6			; dx
		bvs.w	.out
		btst	#0,d4
		beq.b	.c1
		move.w	(a0),d7			; x min
		movea.w	d7,a4
		sub.w	d0,d7
		muls.w	d5,d7
		divs.w	d6,d7
		add.w	d1,d7
		movea.w	d7,a2
		bra.b	.set
.c1		btst	#1,d4
		beq.b	.c2
		move.w	4(a0),d7		; x max
		movea.w	d7,a4
		sub.w	d0,d7
		muls.w	d5,d7
		divs.w	d6,d7
		add.w	d1,d7
		movea.w	d7,a2
		bra.b	.set
.c2		btst	#2,d4
		beq.b	.c3
		move.w	2(a0),d7		; y min
		movea.w	d7,a2
		sub.w	d1,d7
		muls.w	d6,d7
		divs.w	d5,d7
		add.w	d0,d7
		movea.w	d7,a4
		bra.b	.set
.c3		btst	#3,d4
		beq.b	.set
		move.w	6(a0),d7		; y max
		movea.w	d7,a2
		sub.w	d1,d7
		muls.w	d6,d7
		divs.w	d5,d7
		add.w	d0,d7
		movea.w	d7,a4
.set		cmp.b	sv_lc0(a3),d4		; a4, a2: the new end
		bne.b	.s1
		move.w	a4,d0
		move.w	a2,d1
		move.w	d0,d4
		move.w	d1,d5
		bsr.b	.oc
		move.b	d6,sv_lc0(a3)
		bra.w	.cl
.s1		move.w	a4,d2
		move.w	a2,d3
		move.w	d2,d4
		move.w	d3,d5
		bsr.b	.oc
		move.b	d6,sv_lc1(a3)
		bra.w	.cl
.oc		moveq	#0,d6			; $43562: d4, d5 -> d6.b
		cmp.w	(a0),d4
		bge.b	.o1
		or.b	#1,d6
.o1		cmp.w	4(a0),d4
		ble.b	.o2
		or.b	#2,d6
.o2		cmp.w	2(a0),d5
		bge.b	.o3
		or.b	#4,d6
.o3		cmp.w	6(a0),d5
		ble.b	.o4
		or.b	#8,d6
.o4		rts
.out		move.l	(sp)+,d7
.out1		rts

.in		move.l	(sp)+,d7
		tst.b	sv_fm(a3)
		bne.w	SmFIn
		bsr	SmLCols			; the planes to blit
		move.w	d7,d4
		and.w	#$0f00,d4
		beq.w	.out1			; (none: zeros over zeros)
		cmp.w	d0,d2
		beq.w	.v
		move.w	#199,d4			; as $43624: d0 x0, d1 x1, d2 and d3 the
		sub.w	d3,d4			; rows (199 - y)
		move.w	#199,d5
		sub.w	d1,d5
		cmp.w	d5,d4
		beq.w	.h
		move.w	d2,d1
		move.w	d5,d2
		move.w	d4,d3
		cmp.w	d1,d0
		blt.b	.o5
		exg	d0,d1
		exg	d2,d3
.o5		sub.w	d0,d1
		cmp.w	d2,d3
		bge.b	.o6
		move.w	d2,d4
		sub.w	d3,d4
		exg	d4,d3
		cmp.w	d3,d1
		beq.b	.o25
		bgt.b	.o89
		exg	d1,d3
		moveq	#69,d6
		bra.b	.o
.o89		moveq	#89,d6
		bra.b	.o
.o25		moveq	#25,d6
		bra.b	.o
.o6		move.w	d3,d4
		sub.w	d2,d3
		cmp.w	d3,d1
		beq.b	.o17
		bgt.b	.o81
		exg	d1,d3
		moveq	#65,d6
		bra.b	.o
.o81		moveq	#81,d6
		bra.b	.o
.o17		moveq	#17,d6
.o		move.w	d3,d4			; d1 the major delta, d3 the minor
		add.w	d4,d4
		move.w	d4,d5
		sub.w	d1,d4
		movea.w	d4,a2			; BLTAPTL: 2dy - dx
		add.w	d5,d5
		movea.w	d5,a4			; BLTBMOD: 4dy
		move.w	d1,d4
		add.w	d4,d4
		add.w	d4,d4
		sub.w	d4,d5			; BLTAMOD: 4dy - 4dx
		move.w	d2,d3			; the byte: row * 40 + x / 8
		lsl.w	#3,d3
		lsl.w	#5,d2
		add.w	d3,d2
		move.w	d0,d4
		lsr.w	#3,d4
		add.w	d2,d4
		movea.l	sv_tgt(a3),a1
		adda.w	d4,a1
		move.w	d0,d4			; BLTCON0, BLTCON1
		and.w	#15,d4
		lsl.w	#8,d4
		lsl.w	#4,d4
		or.w	#$bca,d4
		swap	d6
		move.w	d4,d6
		swap	d6
		addq.w	#1,d1			; BLTSIZE
		lsl.w	#6,d1
		addq.w	#2,d1
		lea	$dff000,a0
		moveq	#0,d3			; (d3: a plane of it started)
	IFD	SM_TIMING
		addq.l	#1,sv_lpl(a3)
	ENDC
		bsr	FixBlitIdle
		move.w	#$8000,116(a0)
		move.w	#40,96(a0)
		move.w	#40,102(a0)
		move.w	#0,80(a0)
		move.l	#-1,68(a0)
		move.w	a4,98(a0)
		move.w	d5,100(a0)
		moveq	#0,d5			; the plane
.p		move.w	d5,d4
		addq.w	#8,d4
		btst	d4,d7
		beq.b	.np
		tst.w	d3
		beq.b	.w
		bsr.b	.dq
.w		bsr	FixBlitIdle
		move.w	#0,114(a0)
		btst	d5,d7
		beq.b	.pb
		move.w	#-1,114(a0)
.pb		move.l	a1,72(a0)
		move.l	a1,84(a0)
		move.l	d6,64(a0)
		move.w	a2,82(a0)
		move.w	d1,88(a0)
		moveq	#1,d3
	IFD	SM_TIMING
		addq.l	#1,sv_lpl+4(a3)
		btst	d5,d7
		beq.b	.np
		addq.l	#1,sv_lpl+8(a3)
	ENDC
.np		lea	8000(a1),a1
		addq.w	#1,d5
		cmp.w	#4,d5
		blo.b	.p
.dq		tst.w	sv_dqn(a3)		; while this line's plane is blitted: the
		beq.b	.dx			; glyphs queued (not in its bands)
		btst	#6,2(a0)
		beq.b	.dx
		st	sv_dqgo(a3)
		bsr	SmDq1
		sf	sv_dqgo(a3)
		bra.b	.dq
.dx		rts
.v		bsr.b	.vars			; (the clipped ends; the pen as it was)
		SmJF	$43832
.h		bsr.b	.vars
		SmJF	$43934
.vars		move.w	d0,$76e.w
		move.w	d1,$770.w
		move.w	d2,$774.w
		move.w	d3,$776.w
		move.b	d7,$947.w
		rts

;----------------------------------------------------------------------------
; Drawing in Fast RAM. With ExpMem in Fast RAM, a frame drawn by bands draws its runs of
; lines, plots, vertical and horizontal lines and glyphs (the 3D scene, the HUD's text)
; into em_fb, a screen in Fast RAM, by the CPU, and copies the runs' bands to sv_tgt:
; the blitter's lines took about 0.7 raster lines a plane, the CPU's 0.5 microseconds a
; pixel in all four, and the glyphs in Chip RAM a read and a write a byte. The lines
; step as the blitter's line mode does (the octant, the sign and the error term of
; $43624), the horizontal lines are $43d04's, the plots and the vertical lines the
; game's own (by $936), the glyphs SmGlyphRun's.

; a3: SmV, d7: the bands to clear. The recording's runs worth it (more ops than the
; bands they copy cost), SM_FRN at most: sv_frs (each as sv_fr0, sv_fr1, sv_fc, sv_fp,
; sv_fpl), sv_frn. d7 less each run's bands that no op before it draws (the copy writes
; them whole; a run taken counts as an op before the next). A line's bands (and a
; vertical line's) are only those in the clip window: SmPrep's are by its ends. A glyph
; at an address (OPF_ABS) ends a run.
SmFPre		movem.l	d0-d6/a0-a2/a4-a6,-(sp)
		clr.l	sv_frn(a3)		; (sv_fri)
		move.w	#199,d0			; a0: the clip window's bands
		sub.w	$136e.w,d0
		bpl.b	.w0
		moveq	#0,d0
.w0		move.w	#199,d1
		sub.w	$136a.w,d1
		cmp.w	#199,d1
		ble.b	.w1
		move.w	#199,d1
.w1		suba.l	a0,a0
		cmp.w	d1,d0
		bgt.b	.w2
		lsr.w	#3,d0
		lsr.w	#3,d1
		moveq	#2,d2
		lsl.l	d1,d2
		moveq	#1,d1
		lsl.l	d0,d1
		sub.l	d1,d2
		move.l	d2,a0
.w2		moveq	#0,d4			; d4: the bands the ops before draw
		suba.l	a2,a2			; a2: the run's first op (0: none)
		move.l	sv_cur(a3),a5
		move.l	sv_mem(a3),a1
		add.l	#em_scr,a1
		move.l	sv_dirty(a3),d3
.l		cmpa.l	sv_ptr(a3),a5
		bhs.w	.end
		moveq	#OP_TYPE,d0
		and.b	(a5),d0
		lea	SM_OPSZ(a5),a4
		cmp.b	#OP_CALL,d0
		bne.b	.o
		lea	SM_CALLSZ*SM_OPSZ(a5),a4
.o		move.l	12(a1),d1
		and.l	d3,d1			; drawn?
		cmp.b	#OP_HLINE,d0
		bls.b	.ri
		cmp.b	#OP_GLYPH,d0		; a glyph in the screen too
		bne.w	.nr
		btst	#OPF_ABS,(a5)
		bne.w	.nr
		tst.l	12(a1)
		bmi.w	.nr
.ri		move.l	a2,d2			; (a nop does not end a run)
		bne.b	.r1
		move.l	a5,a2			; a run starts
		moveq	#0,d5			; d5: its bands, d6: its ops drawn
		moveq	#0,d6
		clr.l	sv_fpl(a3)
		clr.l	sv_fpl+4(a3)
		clr.l	sv_fpl+8(a3)
		clr.l	sv_fpl+12(a3)
.r1		tst.l	d1
		beq.w	.nx
		move.l	12(a1),d2
		cmp.b	#OP_LINE,d0
		beq.b	.rw
		cmp.b	#OP_VLINE,d0
		bne.b	.rb
.rw		move.l	a0,d1
		and.l	d1,d2
		cmp.b	#OP_LINE,d0		; a line beyond one edge: none
		bne.b	.rb
		movem.w	(a1),d0-d1
		cmp.w	$1368.w,d0
		bge.b	.t1
		cmp.w	4(a1),d0		; (both left: the larger one left)
		bge.b	.t0
		move.w	4(a1),d0
.t0		cmp.w	$1368.w,d0
		blt.b	.tz
		movem.w	(a1),d0-d1
.t1		cmp.w	$136c.w,d0
		ble.b	.t3
		cmp.w	4(a1),d0
		ble.b	.t2
		move.w	4(a1),d0
.t2		cmp.w	$136c.w,d0
		bgt.b	.tz
.t3		cmp.w	$136a.w,d1
		bge.b	.t5
		cmp.w	6(a1),d1
		bge.b	.t4
		move.w	6(a1),d1
.t4		cmp.w	$136a.w,d1
		blt.b	.tz
		move.w	2(a1),d1
.t5		cmp.w	$136e.w,d1
		ble.b	.rl
		cmp.w	6(a1),d1
		ble.b	.t6
		move.w	6(a1),d1
.t6		cmp.w	$136e.w,d1
		ble.b	.rl
.tz		moveq	#0,d2
.rl		moveq	#OP_LINE,d0
.rb		or.l	d2,d5
		addq.w	#1,d6
		move.b	1(a5),d1		; the planes its colour sets
		lsr.b	#1,d1
		bcc.b	.c1
		or.l	d2,sv_fpl(a3)
.c1		lsr.b	#1,d1
		bcc.b	.c2
		or.l	d2,sv_fpl+4(a3)
.c2		lsr.b	#1,d1
		bcc.b	.c3
		or.l	d2,sv_fpl+8(a3)
.c3		lsr.b	#1,d1
		bcc.b	.nx
		or.l	d2,sv_fpl+12(a3)
		bra.w	.nx
.nr		move.l	a2,d2			; a run ends here
		beq.b	.p
		bsr.b	.eval
		beq.b	.p
		bsr.b	.take
.p		tst.l	d1
		beq.w	.nx
		cmp.b	#OP_CLEAR,d0
		beq.w	.nx
		or.l	12(a1),d4
.nx		move.l	a4,a5
		lea	16(a1),a1
		bra.w	.l
.end		move.l	a2,d2
		beq.b	.x
		bsr.b	.eval
		beq.b	.x
		bsr.b	.take
.x		movem.l	(sp)+,d0-d6/a0-a2/a4-a6
		rts
.take		move.w	sv_frn(a3),d0		; a run taken (a2 to a5: d5 its bands, d4
		cmp.w	#SM_FRN,d0		; those before)
		bhs.b	.tk
		addq.w	#1,sv_frn(a3)
		lsl.w	#5,d0
		lea	sv_frs(a3),a6
		add.w	d0,a6
		move.l	a2,(a6)+
		move.l	a5,(a6)+
		move.l	d5,(a6)+
		move.l	d4,(a6)+
		move.l	sv_fpl(a3),(a6)+
		move.l	sv_fpl+4(a3),(a6)+
		move.l	sv_fpl+8(a3),(a6)+
		move.l	sv_fpl+12(a3),(a6)
		move.l	d4,d0
		not.l	d0
		and.l	d5,d0
		not.l	d0
		and.l	d0,d7
.tk		or.l	d5,d4			; the ops after: its bands drawn before them
		suba.l	a2,a2
		rts
.eval		tst.l	d4			; d5 its bands, d6 its ops, d4 those before
		bpl.b	.e0			; (anywhere: all)
		moveq	#-1,d4
.e0		move.l	d5,d0
		and.l	d3,d0
		and.l	#(1<<SM_BANDS)-1,d0
		moveq	#0,d1			; d1: the bands to copy, d2: those read
		moveq	#0,d2
		move.l	d0,-(sp)
.e1		lsr.l	#1,d0
		bcc.b	.e2
		add.w	#SM_FRB,d1
.e2		bne.b	.e1
		move.l	(sp),d0
		and.l	d4,d0
.e3		lsr.l	#1,d0
		bcc.b	.e4
		add.w	#SM_FRP,d1
.e4		bne.b	.e3
		move.l	(sp)+,d0
		lsl.w	#2,d6			; four lines' saving against the bands' cost
		cmp.w	d1,d6
		bls.b	.e5
		move.l	d0,d5			; (NE)
		rts
.e5		or.l	d5,d4			; not worth it: its ops are before the next
		suba.l	a2,a2
		moveq	#0,d0			; (EQ)
		rts

; a3: SmV. The next run taken (sv_frs) into sv_fr0-sv_fpl, or sv_fr0 0. d0 trashed.
SmFNext		movem.l	a0-a1,-(sp)
		clr.l	sv_fr0(a3)
		move.w	sv_fri(a3),d0
		cmp.w	sv_frn(a3),d0
		bhs.b	.x
		addq.w	#1,sv_fri(a3)
		lsl.w	#5,d0
		lea	sv_frs(a3),a0
		add.w	d0,a0
		lea	sv_fr0(a3),a1
		moveq	#8-1,d0
.c		move.l	(a0)+,(a1)+
		dbf	d0,.c
.x		movem.l	(sp)+,a0-a1
		rts

; a3: SmV, a5: the run's first op (sv_fr0), a1: its scratch -> a5, a1: after the run.
SmFRun
	IFD	SM_TIMING
		bsr	SmCC
		move.l	d0,-(sp)
	ENDC
		bsr	SmDqAll			; (the glyphs queued: drawn before it)
	IFD	SM_TIMING
		bsr	SmCC
		sub.l	(sp),d0
		bpl.b	.t1
		add.l	#313*227,d0
.t1		add.l	d0,sv_tfr+36(a3)
	ENDC
		bsr	FixBlitIdle
	IFD	SM_TIMING
		addq.l	#1,sv_tfr+12(a3)
		bsr	SmCC
		sub.l	(sp),d0
		bpl.b	.t0
		add.l	#313*227,d0
.t0		add.l	d0,sv_tfr+32(a3)
		bsr	SmCC
		move.l	d0,-(sp)
	ENDC
		move.l	sv_mem(a3),a6
		add.l	#em_fb,a6
		move.l	sv_fc(a3),d6
		move.l	sv_fp(a3),d5
		moveq	#0,d4			; its bands' planes: read if an op before
.i		btst	d4,d6			; drew and they have pixels, else cleared
		beq.b	.in
		move.w	d4,d0
		mulu	#320,d0
		move.l	sv_wcp(a3),a2
		move.w	d4,d1
		lsl.w	#2,d1
		add.w	d1,a2			; a2: the band's columns, plane 0
		moveq	#4-1,d3
.ip		lea	(a6,d0.l),a4
		btst	d4,d5
		beq.b	.ic
		tst.l	(a2)
		beq.b	.ic
		move.l	sv_tgt(a3),a0
		add.l	d0,a0
		bsr.w	SmFCp1
	IFD	SM_TIMING
		addq.l	#1,sv_tfr+16(a3)
	ENDC
		bra.b	.ii
.ic		bsr.w	SmFCl1
	IFD	SM_TIMING
		addq.l	#1,sv_tfr+20(a3)
	ENDC
.ii		add.l	#8000,d0
		lea	SM_BANDS*4(a2),a2
		dbf	d3,.ip
.in		addq.w	#1,d4
		cmp.w	#SM_BANDS,d4
		blo.b	.i
		move.l	a6,$936.w
		st	sv_fm(a3)
	IFD	SM_TIMING
		moveq	#0,d1
		bsr.w	.tf
	ENDC
.d		cmpa.l	sv_fr1(a3),a5
		bhs.b	.dd
		move.l	12(a1),d1
		and.l	sv_dirty(a3),d1
		beq.b	.dn
		moveq	#OP_TYPE,d0
		and.b	(a5),d0
		cmp.b	#OP_GLYPH,d0
		beq.b	.gl
		add.w	d0,d0
		move.w	.tab(pc,d0.w),d0
		movem.l	a1/a3/a5-a6,-(sp)
		jsr	.tab(pc,d0.w)
		movem.l	(sp)+,a1/a3/a5-a6
.dn		lea	SM_OPSZ(a5),a5
		lea	16(a1),a1
		bra.b	.d
.tab		dc.w	.nop-.tab,.line-.tab,.vline-.tab,.plot-.tab,.hline-.tab
.gl		lea	SM_OPSZ(a5),a4		; a glyph run (as SmRender's dispatch: it
		move.l	6(a5),a0		; skips the others)
		add.l	a6,a0
		movem.l	a1/a3-a6,-(sp)
		bsr	SmGlyphRun
		movem.l	(sp)+,a1/a3-a6
		move.l	a4,a5
		lea	16(a1),a1
		bra.b	.d
.dd		sf	sv_fm(a3)
		move.l	sv_tgt(a3),$936.w
	IFD	SM_TIMING
		moveq	#4,d1
		bsr.w	.tf
	ENDC
		move.l	a1,-(sp)
		move.l	sv_fc(a3),d6		; copied: each plane the run set pixels in
		move.l	sv_fp(a3),d5		; or the screen has them in (their columns:
		moveq	#0,d4			; all, or as read, or none)
.o		btst	d4,d6
		beq.b	.on
		move.w	d4,d0
		mulu	#320,d0
		move.l	sv_wcp(a3),a2
		move.w	d4,d1
		lsl.w	#2,d1
		add.w	d1,a2
		lea	sv_fpl(a3),a1
		moveq	#4-1,d3
.op		move.l	(a1)+,d1
		btst	d4,d1
		bne.b	.oc
		tst.l	(a2)
		beq.b	.oz
		btst	d4,d5			; (none set: as read, or none)
		bne.b	.oy
		clr.l	(a2)
.oy		lea	(a6,d0.l),a0
		move.l	sv_tgt(a3),a4
		add.l	d0,a4
		bsr.w	SmFCp1
	IFD	SM_TIMING
		addq.l	#1,sv_tfr+24(a3)
		addq.l	#1,sv_tfr+28(a3)
	ENDC
		bra.b	.oz
.oc		moveq	#-1,d1
		move.l	d1,(a2)
		lea	(a6,d0.l),a0
		move.l	sv_tgt(a3),a4
		add.l	d0,a4
		bsr.w	SmFCp1
	IFD	SM_TIMING
		addq.l	#1,sv_tfr+24(a3)
	ENDC
.oz		add.l	#8000,d0
		lea	SM_BANDS*4(a2),a2
		dbf	d3,.op
.on		addq.w	#1,d4
		cmp.w	#SM_BANDS,d4
		blo.b	.o
		move.l	(sp)+,a1
	IFD	SM_TIMING
		moveq	#8,d1
		bsr.w	.tf
		addq.l	#4,sp
		moveq	#OP_LINE,d1
		bsr	SmCost
	ENDC
.nop		rts
	IFD	SM_TIMING
.tf		bsr	SmCC			; 4(sp): the time before; d1: the slot
		move.l	d0,-(sp)
		sub.l	8(sp),d0
		bpl.b	.tp
		add.l	#313*227,d0
.tp		lea	sv_tfr(a3),a0
		add.l	d0,(a0,d1.w)
		move.l	(sp)+,4(sp)
		rts
	ENDC
.line		moveq	#0,d7
		move.b	1(a5),d7
		movem.w	(a1),d0-d3
		bra	SmLineF
.vline		movem.w	(a1),d0-d3
		move.b	1(a5),$947.w
		move.w	d0,$774.w
		move.w	d1,$770.w
		move.w	d3,$776.w
		jmp	$43832
.plot		movem.w	(a1),d0-d1
		move.b	1(a5),$947.w
		jmp	$435a0
.hline		movem.w	(a1),d0-d2
		moveq	#0,d7
		move.b	1(a5),d7
		bra.w	SmFH

; A band's plane (320 bytes) from a0 to a4; d1/a0/a4 trashed. SmFCl1: a4's cleared.
SmFCp1		moveq	#10-1,d1
.c		REPT	8
		move.l	(a0)+,(a4)+
		ENDR
		dbf	d1,.c
		rts
SmFCl1		moveq	#0,d1
		REPT	80
		move.l	d1,(a4)+
		ENDR
		rts

; SmLineF's line, clipped, into Fast RAM ($936): d0.w, d1.w to d2.w, d3.w, d7 the colour.
SmFIn		cmp.w	d0,d2
		beq.w	.v
		cmp.w	d1,d3
		beq.w	.h
		move.w	d7,-(sp)
		move.w	#199,d4			; as $43624 (SmLineF)
		sub.w	d3,d4
		move.w	#199,d5
		sub.w	d1,d5
		move.w	d2,d1
		move.w	d5,d2
		move.w	d4,d3
		cmp.w	d1,d0
		blt.b	.o5
		exg	d0,d1
		exg	d2,d3
.o5		sub.w	d0,d1
		cmp.w	d2,d3
		bge.b	.o6
		move.w	d2,d4
		sub.w	d3,d4
		exg	d4,d3
		cmp.w	d3,d1
		beq.b	.o25
		bgt.b	.o89
		exg	d1,d3
		moveq	#69,d5
		bra.b	.o
.o89		moveq	#89,d5
		bra.b	.o
.o25		moveq	#25,d5
		bra.b	.o
.o6		sub.w	d2,d3
		cmp.w	d3,d1
		beq.b	.o17
		bgt.b	.o81
		exg	d1,d3
		moveq	#65,d5
		bra.b	.o
.o81		moveq	#81,d5
		bra.b	.o
.o17		moveq	#17,d5
.o		move.w	d2,d4			; d0 x, d2 the row, d1 the major delta, d3
		lsl.w	#3,d4			; the minor, d5 BLTCON1
		lsl.w	#5,d2
		add.w	d4,d2
		move.w	d0,d4
		lsr.w	#3,d4
		add.w	d4,d2
		movea.l	$936.w,a0
		adda.w	d2,a0			; a0: the byte, d4: the bit
		moveq	#7,d4
		and.w	d0,d4
		eor.w	#7,d4
		add.w	d3,d3			; the error term 2dy - dx (BLTAPTL)
		move.w	d3,d2
		add.w	d2,d2			; d2: 4dy (BLTBMOD)
		sub.w	d1,d3
		move.w	d1,d7			; d7: the pixels after the first
		add.w	d1,d1
		add.w	d1,d1
		move.w	d2,d6
		sub.w	d1,d6			; d6: 4dy - 4dx (BLTAMOD)
		moveq	#40,d1			; d1: a row's step
		btst	#4,d5			; SUD: x major, the minor y by SUL
		beq.b	.ym
		btst	#3,d5
		beq.b	.xp
		moveq	#-40,d1
.xp		lea	SmFXT(pc),a1
		bra.b	.go
.ym		btst	#2,d5			; else y major by AUL
		beq.b	.yp
		moveq	#-40,d1
.yp		lea	SmFYT(pc),a1
.go		tst.w	d3			; d5: the first step's sign, the error
		smi	d5			; term's (as the blitter draws BLTCON1's)
		move.w	(sp)+,d0
		and.w	#15,d0
		add.w	d0,d0
		adda.w	(a1,d0.w),a1
		jmp	(a1)
.v		move.w	d0,$76e.w		; (the pen as SmLineF's)
		move.w	d1,$770.w
		move.w	d2,$774.w
		move.w	d3,$776.w
		move.b	d7,$947.w
		SmJF	$43832
.h		move.w	d1,d3			; x0 < x1
		cmp.w	d0,d2
		bgt.b	.h1
		exg	d0,d2
.h1		move.w	d2,d1
		move.w	d3,d2

; $43d04 into Fast RAM ($936): d0.w x0 to d1.w x1 (both in), row d2.w, d7 the colour.
SmFH		cmp.w	$136e.w,d2
		bgt.w	.x
		cmp.w	d0,d1
		ble.w	.x
		cmp.w	$136c.w,d0
		bge.w	.x
		cmp.w	$1368.w,d1
		ble.w	.x
		cmp.w	$1368.w,d0
		bge.b	.c0
		move.w	$1368.w,d0
.c0		cmp.w	$136c.w,d1
		ble.b	.c1
		move.w	$136c.w,d1
.c1		move.w	#199,d3
		sub.w	d2,d3
		cmp.w	#199,d3
		bhi.w	.x			; (off the screen)
		move.w	d3,d2
		lsl.w	#3,d2
		lsl.w	#5,d3
		add.w	d2,d3
		movea.l	$936.w,a0
		adda.w	d3,a0
		move.w	d0,d3
		lsr.w	#3,d3
		adda.w	d3,a0			; a0: the first byte
		move.w	d1,d4
		lsr.w	#3,d4
		sub.w	d3,d4			; d4: the bytes after it
		moveq	#7,d3
		and.w	d0,d3
		move.w	#$ff,d5
		lsr.w	d3,d5			; d5: the first's mask
		moveq	#7,d3
		and.w	d1,d3
		move.w	#$ff80,d6
		lsr.w	d3,d6			; d6: the last's
		tst.w	d4
		bne.b	.m
		and.w	d6,d5
.m		moveq	#4-1,d3
.p		move.l	a0,a1
		lsr.b	#1,d7
		bcc.b	.cl
		or.b	d5,(a1)+
		move.w	d4,d0
		beq.b	.n
		subq.w	#2,d0
		bmi.b	.sl
.sf		st	(a1)+
		dbf	d0,.sf
.sl		or.b	d6,(a1)
		bra.b	.n
.cl		move.b	d5,d0
		not.b	d0
		and.b	d0,(a1)+
		move.w	d4,d1
		beq.b	.n
		subq.w	#2,d1
		bmi.b	.cz
.cf		clr.b	(a1)+
		dbf	d1,.cf
.cz		move.b	d6,d0
		not.b	d0
		and.b	d0,(a1)
.n		lea	8000(a0),a0
		dbf	d3,.p
.x		rts

; The lines' loops by colour: a0 the byte, d4 its bit, d3 the error term, d6 and d2 what
; it adds (sign clear, set), d1 a row's step, d7 the pixels after the first (the first
; step's dbf counts too),
; d5 the first step's sign. A pixel sets the colour's planes and clears the others, then
; the steps: the blitter's (with the sign clear the minor step too, then the sign from
; the error term).
SmFPix		MACRO
		IFNE	(\1)&1
		bset	d4,(a0)
		ELSE
		bclr	d4,(a0)
		ENDC
		IFNE	(\1)&2
		bset	d4,8000(a0)
		ELSE
		bclr	d4,8000(a0)
		ENDC
		IFNE	(\1)&4
		bset	d4,16000(a0)
		ELSE
		bclr	d4,16000(a0)
		ENDC
		IFNE	(\1)&8
		bset	d4,24000(a0)
		ELSE
		bclr	d4,24000(a0)
		ENDC
		ENDM
SmFX		MACRO				; x major (the x step right)
SmFX\1		SmFPix	\1
		tst.b	d5
		bne.b	.n\@
		bra.b	.p\@
.l\@		SmFPix	\1
		tst.w	d3
		bmi.b	.n\@
.p\@		add.w	d6,d3
		adda.w	d1,a0
.n0\@		subq.b	#1,d4
		bpl.b	.d\@
		moveq	#7,d4
		addq.l	#1,a0
.d\@		dbf	d7,.l\@
		rts
.n\@		add.w	d2,d3
		bra.b	.n0\@
		ENDM
SmFY		MACRO				; y major
SmFY\1		SmFPix	\1
		tst.b	d5
		bne.b	.n\@
		bra.b	.p\@
.l\@		SmFPix	\1
		tst.w	d3
		bmi.b	.n\@
.p\@		add.w	d6,d3
		subq.b	#1,d4
		bpl.b	.m\@
		moveq	#7,d4
		addq.l	#1,a0
		bra.b	.m\@
.n\@		add.w	d2,d3
.m\@		adda.w	d1,a0
		dbf	d7,.l\@
		rts
		ENDM
SmFXT		dc.w	SmFX0-SmFXT,SmFX1-SmFXT,SmFX2-SmFXT,SmFX3-SmFXT
		dc.w	SmFX4-SmFXT,SmFX5-SmFXT,SmFX6-SmFXT,SmFX7-SmFXT
		dc.w	SmFX8-SmFXT,SmFX9-SmFXT,SmFX10-SmFXT,SmFX11-SmFXT
		dc.w	SmFX12-SmFXT,SmFX13-SmFXT,SmFX14-SmFXT,SmFX15-SmFXT
SmFYT		dc.w	SmFY0-SmFYT,SmFY1-SmFYT,SmFY2-SmFYT,SmFY3-SmFYT
		dc.w	SmFY4-SmFYT,SmFY5-SmFYT,SmFY6-SmFYT,SmFY7-SmFYT
		dc.w	SmFY8-SmFYT,SmFY9-SmFYT,SmFY10-SmFYT,SmFY11-SmFYT
		dc.w	SmFY12-SmFYT,SmFY13-SmFYT,SmFY14-SmFYT,SmFY15-SmFYT
		SmFX	0
		SmFY	0
		SmFX	1
		SmFY	1
		SmFX	2
		SmFY	2
		SmFX	3
		SmFY	3
		SmFX	4
		SmFY	4
		SmFX	5
		SmFY	5
		SmFX	6
		SmFY	6
		SmFX	7
		SmFY	7
		SmFX	8
		SmFY	8
		SmFX	9
		SmFY	9
		SmFX	10
		SmFY	10
		SmFX	11
		SmFY	11
		SmFX	12
		SmFY	12
		SmFX	13
		SmFY	13
		SmFX	14
		SmFY	14
		SmFX	15
		SmFY	15

; The replay's glyph ($5c5ac, $5c5f2, without their self-modified opcodes): a0 the
; address, d0.w the character, d1.w 0 (at a byte) or 1 (half a byte on), d3.b the text
; colour. A plane whose colour bit is set gets the glyph's pixels set, the others clear
; (the opcodes $5c56a copies from $43a8c). d0-d7/a0-a1 trashed.
; The glyph run from the op a5 (its scratch a1): d7.l how many, d6.l the first's offset.
; a3: SmV; d0/d5/a2/a6 trashed.
SmGScan		moveq	#1,d7			; d7: the run
		move.l	6(a5),d6		; d6: the first's offset
		moveq	#3,d5			; d5: how many more fit (mode 0 four bytes,
		tst.w	2(a5)			; mode 1 one more each)
		beq.b	.m0
		moveq	#2,d5
.m0		btst	#0,d6
		beq.b	.al
		subq.w	#1,d5
.al		move.l	a5,a2
		move.l	a1,a6
.n		tst.w	d5
		beq.b	.go
		lea	SM_OPSZ(a2),a2
		lea	16(a6),a6
		cmpa.l	sv_ptr(a3),a2
		bhs.b	.go
		move.l	(a5),d0			; the type and flags, colour, routine
		cmp.l	(a2),d0
		bne.b	.go
		move.l	6(a2),d0		; the next byte
		sub.l	6-SM_OPSZ(a2),d0
		subq.l	#1,d0
		bne.b	.go
		move.l	12(a1),d0		; the same bands
		cmp.l	12(a6),d0
		bne.b	.go
		addq.w	#1,d7
		subq.w	#1,d5
		bra.b	.n
.go		rts

; Replay of a glyph op in the screen (from SmRender's dispatch, or SmDq1: 4(sp) its a1,
; 12(sp) its a4). The glyphs after it of the same routine and colour in the next bytes (a
; string) are drawn with it, by longs, up to the four bytes from its even address: on
; each plane every glyph of a colour only sets or only clears, so their masks combine.
; The loop's a1 and a4 skip the ops drawn. a0: its address, a5: its op, a1: its scratch,
; a3: SmV. In SmDq1 (sv_dqgo) a line's blit is running, not in its bands: not waited for.
SmGlyphRun	bsr.b	SmGScan
		cmp.w	#1,d7
		bne.b	.run
		move.w	4(a5),d0		; one alone
		move.b	1(a5),d3
		move.w	2(a5),d1
		move.b	10(a5),d2
		bra.w	SmGlyphD
.run		move.l	d7,d0			; the loop skips the others
		subq.l	#1,d0
		lsl.l	#4,d0
		add.l	d0,4(sp)
		add.l	d0,12(sp)
		moveq	#1,d4			; d4: the first's byte in the long
		and.w	d6,d4
		sub.l	d4,a0
		moveq	#16-1,d0		; the rows' set masks at 0(sp), clear masks
		moveq	#0,d1			; at 32(sp)
.z		move.l	d1,-(sp)
		dbf	d0,.z
		move.l	a5,a2
		move.w	d7,d5
		subq.w	#1,d5
.g		lea	$5c658,a6		; its font
		move.w	4(a2),d0
		cmp.b	#32,d0
		bne.b	.c
		moveq	#58,d0
.c		sub.b	#48,d0
		ext.w	d0
		lsl.w	#3,d0
		adda.w	d0,a6
		moveq	#3,d1			; d1: its byte's shift, d6: the next's
		sub.w	d4,d1
		lsl.w	#3,d1
		move.w	d1,d6
		subq.w	#8,d6
		move.l	sp,a4
		moveq	#8-1,d2
		tst.w	2(a2)
		bne.b	.g1
.r0		moveq	#0,d0			; mode 0: the glyph's row, set or cleared
		move.b	(a6)+,d0
		lsl.l	d1,d0
		or.l	d0,(a4)
		or.l	d0,32(a4)
		addq.l	#4,a4
		dbf	d2,.r0
		bra.b	.gn
.g1		moveq	#0,d3			; mode 1 ($5c5f2): sets the row's high half
		move.b	10(a2),d3		; in the low half of its byte, the low half
		not.b	d3			; in the high half of the next; clears the
.r1		moveq	#0,d0			; first's, and in the next byte the previous
		move.b	(a6)+,d0		; row's first's (row 0: the caller's d2
		lsl.l	#4,d0			; bits 16-23, the mask)
		lsl.l	d6,d0
		or.l	d0,(a4)
		moveq	#0,d7
		move.b	-1(a6),d7
		lsr.b	#4,d7
		move.l	d7,d0
		lsl.l	d1,d0
		or.l	d0,32(a4)
		move.l	d3,d0
		lsl.l	d6,d0
		or.l	d0,32(a4)
		move.l	d7,d3
		addq.l	#4,a4
		dbf	d2,.r1
.gn		addq.w	#1,d4
		lea	SM_OPSZ(a2),a2
		dbf	d5,.g
		move.b	1(a5),d3		; the planes
		tst.b	sv_dqgo(a3)
		bne.b	.pw
		bsr	FixBlitIdle
.pw
		moveq	#4-1,d7
.p		move.l	a0,a6
		moveq	#8-1,d2
		lsr.b	#1,d3
		bcc.b	.pc
		move.l	sp,a4
.ps		move.l	(a4)+,d0
		or.l	d0,(a6)
		lea	40(a6),a6
		dbf	d2,.ps
		bra.b	.pn
.pc		lea	32(sp),a4
.pz		move.l	(a4)+,d0
		not.l	d0
		and.l	d0,(a6)
		lea	40(a6),a6
		dbf	d2,.pz
.pn		lea	8000(a0),a0
		dbf	d7,.p
		lea	64(sp),sp
		rts

; a3: SmV. The first glyph run queued (SmRender) drawn and dropped; during a line's blit
; when sv_dqgo is set (the run is not in its bands: SmRender drew those queued in them
; before it). All registers kept.
SmDq1		movem.l	d0-d7/a0-a6,-(sp)
		move.w	sv_dqh(a3),d0
		addq.w	#1,sv_dqh(a3)
		lsl.w	#3,d0
		lea	sv_dq(a3),a0
		movem.l	(a0,d0.w),a1/a5
		lea	SM_OPSZ(a5),a4
		move.l	6(a5),a0
		add.l	sv_tgt(a3),a0
		movem.l	a1/a3-a5,-(sp)		; (as SmRender's dispatch)
		bsr	SmGlyphRun
		lea	16(sp),sp
		lea	SmV(pc),a3
		move.w	sv_dqh(a3),d0
		cmp.w	sv_dqn(a3),d0
		blo.b	.x
		clr.l	sv_dqn(a3)		; (sv_dqh)
		clr.l	sv_dqu(a3)
.x		movem.l	(sp)+,d0-d7/a0-a6
		rts

; a3: SmV. The glyph runs queued, all drawn (SmDq1). All registers kept.
SmDqAll		tst.w	sv_dqn(a3)
		beq.b	.x
		bsr.b	SmDq1
		bra.b	SmDqAll
.x		rts

SmGlyphD	tst.b	sv_dqgo(a3)		; (as FixDigitStart; not in SmDq1)
		bne.b	.go
		bsr	FixBlitIdle
.go
		lea	$5c658,a1
		cmp.b	#32,d0
		bne.b	.c
		moveq	#58,d0
.c		sub.b	#48,d0
		ext.w	d0
		lsl.w	#3,d0
		adda.w	d0,a1
		move.l	(a1)+,d4		; the 8 rows
		move.l	(a1),d5
		moveq	#4-1,d7
		tst.w	d1
		bne.w	.h
.p0		lsr.b	#1,d3
		bcc.w	.c0
		move.l	d4,d6
		rol.l	#8,d6
		or.b	d6,(a0)
		rol.l	#8,d6
		or.b	d6,40(a0)
		rol.l	#8,d6
		or.b	d6,80(a0)
		rol.l	#8,d6
		or.b	d6,120(a0)
		move.l	d5,d6
		rol.l	#8,d6
		or.b	d6,160(a0)
		rol.l	#8,d6
		or.b	d6,200(a0)
		rol.l	#8,d6
		or.b	d6,240(a0)
		rol.l	#8,d6
		or.b	d6,280(a0)
		bra.w	.n0
.c0
		move.l	d4,d6
		not.l	d6
		rol.l	#8,d6
		and.b	d6,(a0)
		rol.l	#8,d6
		and.b	d6,40(a0)
		rol.l	#8,d6
		and.b	d6,80(a0)
		rol.l	#8,d6
		and.b	d6,120(a0)
		move.l	d5,d6
		not.l	d6
		rol.l	#8,d6
		and.b	d6,160(a0)
		rol.l	#8,d6
		and.b	d6,200(a0)
		rol.l	#8,d6
		and.b	d6,240(a0)
		rol.l	#8,d6
		and.b	d6,280(a0)
.n0		lea	8000(a0),a0
		dbf	d7,.p0
		rts
.h		move.b	d2,d0			; (the first row's mask)
		move.l	d4,d1			; firsts: the high halves; seconds: the
		lsl.l	#4,d1			; low halves, shifted up
		and.l	#$f0f0f0f0,d1
		move.l	d5,d2
		lsl.l	#4,d2
		and.l	#$f0f0f0f0,d2
		lsr.l	#4,d4
		and.l	#$0f0f0f0f,d4
		lsr.l	#4,d5
		and.l	#$0f0f0f0f,d5
		ror.l	#8,d0			; the seconds' clear masks, as $5c5f2 has
		and.l	#$ff000000,d0		; them: row 0 the caller's d2 bits 16-23,
		move.l	d4,d6			; then each row the previous row's first's
		not.l	d6			; (d0 rows 0-3, a1 rows 4-7)
		lsr.l	#8,d6
		or.l	d6,d0
		move.l	d5,d6
		not.l	d6
		lsr.l	#8,d6
		move.l	d6,a1
		move.l	d4,d6
		not.l	d6
		ror.l	#8,d6
		and.l	#$ff000000,d6
		add.l	a1,d6
		move.l	d6,a1
.p1		lsr.b	#1,d3
		bcc.w	.c1
		move.l	d4,d6
		rol.l	#8,d6
		or.b	d6,(a0)
		rol.l	#8,d6
		or.b	d6,40(a0)
		rol.l	#8,d6
		or.b	d6,80(a0)
		rol.l	#8,d6
		or.b	d6,120(a0)
		move.l	d5,d6
		rol.l	#8,d6
		or.b	d6,160(a0)
		rol.l	#8,d6
		or.b	d6,200(a0)
		rol.l	#8,d6
		or.b	d6,240(a0)
		rol.l	#8,d6
		or.b	d6,280(a0)
		move.l	d1,d6
		rol.l	#8,d6
		or.b	d6,1(a0)
		rol.l	#8,d6
		or.b	d6,41(a0)
		rol.l	#8,d6
		or.b	d6,81(a0)
		rol.l	#8,d6
		or.b	d6,121(a0)
		move.l	d2,d6
		rol.l	#8,d6
		or.b	d6,161(a0)
		rol.l	#8,d6
		or.b	d6,201(a0)
		rol.l	#8,d6
		or.b	d6,241(a0)
		rol.l	#8,d6
		or.b	d6,281(a0)
		bra.w	.n1
.c1
		move.l	d4,d6
		not.l	d6
		rol.l	#8,d6
		and.b	d6,(a0)
		rol.l	#8,d6
		and.b	d6,40(a0)
		rol.l	#8,d6
		and.b	d6,80(a0)
		rol.l	#8,d6
		and.b	d6,120(a0)
		move.l	d5,d6
		not.l	d6
		rol.l	#8,d6
		and.b	d6,160(a0)
		rol.l	#8,d6
		and.b	d6,200(a0)
		rol.l	#8,d6
		and.b	d6,240(a0)
		rol.l	#8,d6
		and.b	d6,280(a0)
		move.l	d0,d6
		rol.l	#8,d6
		and.b	d6,1(a0)
		rol.l	#8,d6
		and.b	d6,41(a0)
		rol.l	#8,d6
		and.b	d6,81(a0)
		rol.l	#8,d6
		and.b	d6,121(a0)
		move.l	a1,d6
		rol.l	#8,d6
		and.b	d6,161(a0)
		rol.l	#8,d6
		and.b	d6,201(a0)
		rol.l	#8,d6
		and.b	d6,241(a0)
		rol.l	#8,d6
		and.b	d6,281(a0)
.n1		lea	8000(a0),a0
		dbf	d7,.p1
		rts

; a3: SmV, d6.w: the frame. SmRender's first pass: each op's coordinates as drawn, 16
; bytes an op at em_scr (+0 four words, +12 the mask of its bands: 0 none, bit 31 always),
; and the bands' signatures (sv_nsig). Out: d7.l the bands to draw (-1: all), sv_part.
SmPrep		lea	sv_nsig(a3),a2
		move.l	a2,a0
		moveq	#SM_BANDS-1,d0
.c		clr.l	(a0)+
		dbf	d0,.c
		move.l	sv_mem(a3),a1
		add.l	#em_scr,a1
		move.l	sv_cur(a3),a5
		sf	sv_part(a3)		; by bands if the clear comes first
		cmpa.l	sv_ptr(a3),a5
		bhs.b	.l
		moveq	#OP_TYPE,d0
		and.b	(a5),d0
		cmp.b	#OP_CLEAR,d0
		seq	sv_part(a3)
.l		cmpa.l	sv_ptr(a3),a5
		bhs.w	.dirty
		moveq	#OP_TYPE,d0
		and.b	(a5),d0
		lea	SM_OPSZ(a5),a4
		cmp.b	#OP_CALL,d0
		bne.b	.o
		lea	SM_CALLSZ*SM_OPSZ(a5),a4
.o		add.w	d0,d0
		move.w	.tab(pc,d0.w),d0
		moveq	#0,d7
		jsr	.tab(pc,d0.w)		; d4.l, d5.l: its first and last row (d7 1:
		bsr.w	.sig			; always drawn, 2: never), d1.l: its hash
		move.l	a4,a5
		lea	16(a1),a1
		bra.b	.l
.tab		dc.w	.nop-.tab,.line-.tab,.vline-.tab,.plot-.tab,.hline-.tab
		dc.w	.glyph-.tab,.clear-.tab,.call-.tab
.clear		cmpa.l	sv_cur(a3),a5		; not first: not by bands
		beq.b	.nop
		sf	sv_part(a3)
.nop		moveq	#2,d7
		rts
.line
.vline		bsr.w	.coords
		movem.w	d0-d3,(a1)
		bra.b	.rows
.plot		bsr.w	.coords
		moveq	#0,d2
		moveq	#0,d3
		movem.w	d0-d3,(a1)
		move.w	d1,d3
		bra.b	.rows
.hline		bsr.w	.coords
		moveq	#0,d3
		movem.w	d0-d3,(a1)
		move.w	d2,d1
		move.w	d2,d3
.rows		ext.l	d1			; the rows: 199 - y
		ext.l	d3
		move.l	#199,d4
		sub.l	d1,d4
		move.l	#199,d5
		sub.l	d3,d5
		cmp.l	d4,d5
		bge.b	.h
		exg	d4,d5
.h		moveq	#0,d1			; the hash: type, colour, coordinates
		move.w	(a5),d1
		ror.l	#7,d1
		move.l	(a1),d2
		eor.l	d2,d1
		ror.l	#7,d1
		move.l	4(a1),d2
		eor.l	d2,d1
		rts
.glyph		move.l	2(a5),(a1)		; the routine, the character, the offset
		move.l	6(a5),4(a1)
		moveq	#1,d7
		btst	#OPF_ABS,(a5)		; (not in the screen: always drawn)
		bne.b	.h
		moveq	#0,d7
		move.l	6(a5),d4		; its 8 rows from the offset's
		divu	#40,d4
		and.l	#$ffff,d4
		divu	#200,d4
		clr.w	d4
		swap	d4
		moveq	#7,d5
		add.l	d4,d5
		bra.b	.h
.call		move.l	64(a5),a0		; the hash: the site, the registers and the
		move.l	a0,d1			; words it reads
		lea	4(a5),a6
		move.w	4(a0),d3
		moveq	#0,d0
.cr		btst	d0,d3
		beq.b	.cq
		rol.l	#5,d1
		move.l	(a6),d2
		eor.l	d2,d1
.cq		addq.l	#4,a6
		addq.w	#1,d0
		cmp.w	#15,d0
		blo.b	.cr
		movem.w	(a0)+,d4-d5		; its rows
		addq.l	#4,a0
		cmp.w	#-2,d4
		bne.b	.cm
		movem.l	a0/a6,-(sp)		; by its registers
		move.l	64(a5),a6
		add.w	d5,a6
		lea	4(a5),a0
		jsr	(a6)
		movem.l	(sp)+,a0/a6
.cm		lea	72(a5),a6
.cwl		move.l	(a0)+,d0
		beq.b	.ce
		rol.l	#5,d1
		tst.l	d0
		bmi.b	.cv
		move.w	(a6)+,d0		; as recorded
		eor.w	d0,d1
		bra.b	.cwl
.cv		and.l	#~SM_LIVE,d0		; as it is
		move.l	a6,-(sp)
		move.l	d0,a6
		move.w	(a6),d0
		eor.w	d0,d1
		move.l	(sp)+,a6
		bra.b	.cwl
.ce		tst.l	d4
		bpl.b	.cx
		moveq	#0,d4			; not known: all
		move.l	#199,d5
.cx		rts

; a1: the op's scratch, a2: sv_nsig, d4/d5/d7, d1: as .tab leaves them
.sig		moveq	#0,d0
		tst.w	d7
		beq.b	.s0
		cmp.w	#1,d7
		bne.b	.sm
		bset	#31,d0
.sm		move.l	d0,12(a1)
		rts
.s0		cmp.l	#199,d4			; on the screen?
		bgt.b	.sm
		tst.l	d5
		bmi.b	.sm
		tst.l	d4
		bpl.b	.s1
		moveq	#0,d4
.s1		cmp.l	#199,d5
		ble.b	.s2
		move.l	#199,d5
.s2		lsr.w	#3,d4			; its bands
		lsr.w	#3,d5
		moveq	#2,d0
		lsl.l	d5,d0
		moveq	#1,d2
		lsl.l	d4,d2
		sub.l	d2,d0
		move.l	d0,12(a1)
		sub.w	d4,d5
		lsl.w	#2,d4
.s3		move.l	(a2,d4.w),d0		; each band's signature: rotated, the op's
		rol.l	#5,d0			; hash added
		eor.l	d1,d0
		move.l	d0,(a2,d4.w)
		addq.w	#4,d4
		dbf	d5,.s3
		rts

.dirty		move.l	a1,a6			; the scratch's end
		moveq	#-1,d7			; all, unless by bands into a screen whose
		tst.b	sv_part(a3)		; bands are known
		beq.w	.x
		tst.b	sv_full(a3)
		bne.w	.x
		bsr	SmClip
		bsr	SmSIdx
		lea	sv_tok(a3),a0
		tst.b	(a0,d0.w)
		beq.w	.x
		lsl.w	#2,d0
		lea	sv_tclip(a3),a1
		add.w	d0,a1
		mulu	#SM_BANDS,d0
		lea	sv_tsig(a3),a0
		add.l	d0,a0
.ts		cmp.l	(a1),d1
		bne.b	.x
		moveq	#0,d7			; the bands whose signature changed
		moveq	#0,d0
.b		cmpm.l	(a0)+,(a2)+
		beq.b	.be
		bset	d0,d7
.be		addq.w	#1,d0
		cmp.w	#SM_BANDS,d0
		blo.b	.b
.cl		moveq	#0,d3			; and all the bands of the ops drawn in them
		move.l	sv_mem(a3),a1
		add.l	#em_scr,a1
.cw		cmpa.l	a6,a1
		bhs.b	.cn
		move.l	12(a1),d0
		move.l	d0,d1
		and.l	d7,d1
		beq.b	.cy
		cmp.l	d0,d1
		beq.b	.cy
		or.l	d0,d7
		moveq	#1,d3
.cy		lea	16(a1),a1
		bra.b	.cw
.cn		tst.w	d3
		bne.b	.cl
		bset	#31,d7			; the ops always drawn
.x		rts

; a3: SmV, a5: an op -> d0-d3: its four words, d6/SM_N of the way from its pair
.coords		movem.w	6(a5),d0-d3
		tst.b	sv_exact(a3)
		bne.b	.cz
		moveq	#0,d4
		move.w	14(a5),d4
		bpl.b	.cp
		addq.w	#1,d4			; -1: not paired
		beq.b	.cz
		not.w	d4			; -2-n: its ends before, em_oprv's n
		lsl.w	#3,d4
		move.l	sv_mem(a3),a0
		add.l	#em_oprv,a0
		add.w	d4,a0
		bra.b	.cf
.cp		lsl.l	#4,d4
		move.l	sv_prev(a3),a0
		lea	6(a0,d4.l),a0
.cf		move.w	sv_f(a3),d5
		bsr.w	.lerp
		exg	d0,d1
		bsr.w	.lerp
		exg	d0,d1
		exg	d0,d2
		bsr.w	.lerp
		exg	d0,d2
		exg	d0,d3
		bsr.w	.lerp
		exg	d0,d3
.cz		rts
.lerp		move.w	(a0)+,d4		; d0 = p + (d0 - p) * f
		sub.w	d4,d0
		muls	d5,d0
		add.l	d0,d0
		swap	d0
		add.w	d4,d0
		rts

; d1.l: the clip window's hash ($1368-$136e: x, y min, x, y max)
SmClip		move.l	d0,-(sp)
		move.l	$1368.w,d1
		rol.l	#7,d1
		move.l	$136c.w,d0
		eor.l	d0,d1
		move.l	(sp)+,d0
		rts

; a3: SmV, d7: the bands to clear in sv_tgt, sv_wcp: its columns with pixels. Clears
; each plane's runs of the bands to clear that have some, and notes them empty: the CPU
; from the first run on, 32 bytes at a time, and the blitter (as the game's clear $3f742)
; from the last back, SM_CK blocks of 32 bytes a blit, whenever it is idle.
SmBClr		movem.l	d0-d7/a0-a2/a4-a6,-(sp)
		moveq	#0,d0			; (statistics)
.st		btst	d0,d7
		beq.b	.sn
		addq.l	#1,sv_bands(a3)
		lea	sv_bhist(a3),a0
		move.w	d0,d1
		lsl.w	#2,d1
		addq.l	#1,(a0,d1.w)
.sn		addq.w	#1,d0
		cmp.w	#SM_BANDS,d0
		blo.b	.st
		bsr	FixBlitIdle
		move.l	sv_wcp(a3),a2
		move.l	sv_tgt(a3),a1
		lea	sv_crun(a3),a4		; the runs (address, blocks, 8 bytes each)
		moveq	#0,d3			; d3: the blocks not given out yet
		moveq	#4-1,d6
.pl		moveq	#0,d5			; the plane's bands to clear: those to draw
		moveq	#0,d0			; with pixels (their columns then none)
.pb		btst	d0,d7
		beq.b	.pc
		tst.l	(a2)
		beq.b	.pc
		clr.l	(a2)
		bset	d0,d5
.pc		addq.l	#4,a2
		addq.w	#1,d0
		cmp.w	#SM_BANDS,d0
		blo.b	.pb
		moveq	#0,d0
.n		cmp.w	#SM_BANDS,d0
		bhs.b	.np
		btst	d0,d5
		bne.b	.run
		addq.w	#1,d0
		bra.b	.n
.run		move.w	d0,d1			; bands d0 to d1 - 1
.e		addq.w	#1,d1
		cmp.w	#SM_BANDS,d1
		bhs.b	.r
		btst	d1,d5
		bne.b	.e
.r		move.w	d0,d2			; 320 bytes a band
		lsl.w	#6,d2
		move.w	d2,d4
		lsl.w	#2,d2
		add.w	d4,d2
		pea	(a1,d2.w)
		move.l	(sp)+,(a4)+
		move.w	d1,d4			; 10 blocks a band
		sub.w	d0,d4
		move.w	d4,d2
		lsl.w	#3,d4
		add.w	d2,d2
		add.w	d2,d4
		move.w	d4,(a4)+
		addq.l	#2,a4
		add.w	d4,d3
		move.w	d1,d0
		bra.b	.n
.np		lea	8000(a1),a1
		dbf	d6,.pl
		tst.w	d3
		beq.w	.x
		lea	$dff000,a6
		move.l	#$01000000,64(a6)	; D only, zeros
		move.w	#0,102(a6)
		lea	-8(a4),a5		; a5: the blitter's run, d5: its blocks not
		move.w	4(a5),d5		; given out (from its start)
		lea	sv_crun(a3),a4		; a4: the CPU's next run, d4: the blocks left
		moveq	#0,d4			; in its own, a0: where
		moveq	#0,d2
		tst.b	sv_ovl(a3)		; (the CPU alone: run by run)
		beq.b	.co
		bsr.b	.bl
		bra.b	.cn
.cpu		tst.w	d3
		beq.b	.w
		btst	#6,2(a6)		; (eight writes since the last BLTSIZE)
		bne.b	.c
		bsr.b	.bl
.cn		tst.w	d3
		beq.b	.w
.c		tst.w	d4
		bne.b	.c1
		move.l	(a4)+,a0
		move.w	(a4)+,d4
		addq.l	#2,a4
.c1		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		subq.w	#1,d4
		subq.w	#1,d3
		bra.b	.cpu
.w		bsr	FixBlitIdle
.x		movem.l	(sp)+,d0-d7/a0-a2/a4-a6
		rts
.co		move.l	(a4)+,a0
		move.w	(a4)+,d4
		addq.l	#2,a4
		sub.w	d4,d3
		subq.w	#1,d4
.cb		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		move.l	d2,(a0)+
		dbf	d4,.cb
		tst.w	d3
		bne.b	.co
		movem.l	(sp)+,d0-d7/a0-a2/a4-a6
		rts
.bl		cmp.w	#1,d3			; the blitter: the last blocks not given out
		bls.b	.bx			; but one, SM_CK at most, from its run's end
		tst.w	d5			; back (the CPU's block after its BLTSIZE:
		bne.b	.b1			; BBUSY is set by the CPU's next test)
		subq.l	#8,a5
		move.w	4(a5),d5
.b1		move.w	d5,d0
		cmp.w	#SM_CK,d0
		bls.b	.b2
		moveq	#SM_CK,d0
.b2		move.w	d3,d1
		subq.w	#1,d1
		cmp.w	d1,d0
		bls.b	.b3
		move.w	d1,d0
.b3		sub.w	d0,d5
		sub.w	d0,d3
		moveq	#0,d1
		move.w	d5,d1
		lsl.l	#5,d1
		add.l	(a5),d1
		move.l	d1,84(a6)
		lsl.w	#6,d0			; its rows of 16 words
		or.w	#16,d0
		move.w	d0,88(a6)
.bx		rts

	IFD	SM_TIMING
; 4(sp): SmCC's time before, d1.w: the slot. Adds the time since to it, pops the time.
SmCost		move.l	d0,-(sp)
		bsr	SmCC
		sub.l	8(sp),d0
		bpl.b	.p
		add.l	#313*227,d0
.p		lsl.w	#2,d1
		movem.l	a0,-(sp)
		lea	SmV+sv_tcost(pc),a0
		add.l	d0,(a0,d1.w)
		lea	SmV+sv_tcnt(pc),a0
		addq.l	#1,(a0,d1.w)
		movem.l	(sp)+,a0
		move.l	(sp)+,d0
		move.l	(sp)+,(sp)		; the return over the time
		rts

; d0.l: the beam in colour clocks (line * 227 + h)
SmCC		move.l	d1,-(sp)
.a		move.l	$dff004,d0
		move.l	$dff004,d1
		eor.l	d0,d1
		and.l	#$1ff00,d1
		bne.b	.a
		move.l	d0,d1
		and.l	#$ff,d1
		lsr.l	#8,d0
		and.l	#$1ff,d0
		mulu	#227,d0
		add.l	d1,d0
		move.l	(sp)+,d1
		rts

	ENDC

	IFD	VERIFY
; a3: SmV. The exact frame replayed into the tick's back screen, which the hooks also
; drew into (SmDone), compared with what they drew.
SmCheck		movem.l	d0-d7/a0-a6,-(sp)
		move.l	sv_b0(a3),a0
		move.l	sv_mem(a3),a1
		add.l	#em_cmp,a1
		move.w	#32000/4-1,d0
.c		move.l	(a0)+,(a1)+
		dbf	d0,.c
		move.l	sv_b0(a3),sv_tgt(a3)
		moveq	#SM_N,d6
		st	sv_full(a3)
		bsr	SmRender
		sf	sv_full(a3)
		bsr	FixBlitIdle
		addq.l	#1,sv_cmpn(a3)
		moveq	#31,d2			; d2: the state's counter's offset
		and.w	$73a.w,d2
		add.w	d2,d2
		lea	sv_stn(a3),a0
		addq.w	#1,(a0,d2.w)
		move.l	sv_b0(a3),a0
		move.l	sv_mem(a3),a1
		add.l	#em_cmp,a1
		move.w	#32000/4-1,d0
.d		cmpm.l	(a0)+,(a1)+
		bne.b	.bad
		dbf	d0,.d
		bra.b	.x
.bad		addq.l	#1,sv_cmpbad(a3)
		lea	sv_stbad(a3),a1
		addq.w	#1,(a1,d2.w)
		subq.l	#4,a0
		sub.l	sv_b0(a3),a0
		move.l	a0,sv_cmpoff(a3)
		move.b	sv_ok(a3),d0		; (pairable, the state, the ops)
		lsl.w	#8,d0
		move.b	$73b.w,d0
		swap	d0
		move.l	sv_ptr(a3),d1
		sub.l	sv_cur(a3),d1
		lsr.l	#4,d1
		move.w	d1,d0
		move.l	d0,sv_cmpst(a3)
		move.l	sv_b0(a3),a0		; the replay kept beside the tick's
		move.l	sv_mem(a3),a1
		add.l	#em_rep,a1
		move.l	sv_mem(a3),a2
		add.l	#em_cmp,a2
		lea	em_tick-em_rep(a1),a4
		move.w	#32000/4-1,d0
.k		move.l	(a0)+,(a1)+
		move.l	(a2)+,(a4)+
		dbf	d0,.k
.x		movem.l	(sp)+,d0-d7/a0-a6
		rts

; a3: SmV, d6: the frame just drawn into sv_tgt. If it was drawn by bands: drawn again
; whole, and compared.
SmPCheck	tst.b	sv_part(a3)
		beq.b	.out
		movem.l	d0/a0-a1,-(sp)
		bsr	FixBlitIdle
		move.l	sv_tgt(a3),a0
		move.l	sv_mem(a3),a1
		add.l	#em_cmp,a1
		move.w	#32000/4-1,d0
.c		move.l	(a0)+,(a1)+
		dbf	d0,.c
		st	sv_full(a3)
		bsr	SmRender
		sf	sv_full(a3)
		bsr	FixBlitIdle
		addq.l	#1,sv_pcmpn(a3)
		move.l	sv_tgt(a3),a0
		move.l	sv_mem(a3),a1
		add.l	#em_cmp,a1
		move.w	#32000/4-1,d0
.d		cmpm.l	(a0)+,(a1)+
		bne.b	.bad
		dbf	d0,.d
		bra.b	.x
.bad		addq.l	#1,sv_pbad(a3)
		subq.l	#4,a0
		sub.l	sv_tgt(a3),a0
		move.l	a0,sv_poff(a3)
.x		movem.l	(sp)+,d0/a0-a1
.out		rts
	ENDC

;----------------------------------------------------------------------------

_PL_Smooth	PL_START
		PL_PS	$226c,SmTick		; lea $90e.w,a0; move.w (a0)+,d0
		PL_P	$5dc02,SmSwap		; jsr $40ac4
		PL_PS	$1806,SmVbl		; jsr $52690 (FixVblCount)
		PL_P	$4704a,SmSpr		; move.w $47046,d0
		PL_P	$470aa,SmSprOff		; moveq #0,d0; move.l d0,$470ba
		PL_P	$435f2,SmLine		; move.w $774,$77a
		PL_P	$43832,SmVline		; move.w $946,d0; cmp.w $940,d0
		PL_P	$435a0,SmPlot		; move.w d0,d4; lea $43b74,a0
		PL_P	$43d04,SmHline		; cmp.w $136e,d2; bgt.w $43e04
		PL_P	$3f742,SmClear		; movea.l #$dff000,a6
		PL_P	$5c56a,SmTCol		; movem.l d1/a0-a4,-(sp); lea $43a8c,a4
		PL_P	$5c5ac,SmGlyph0		; (the fix's jsr FixDigitStart)
		PL_P	$5c5f2,SmGlyph1
		PL_P	$47de6,SmC0		; move.w $47db8,d0
		PL_P	$47f0a,SmC1		; move.w $47db8,d0
		PL_P	$4630a,SmC2		; movea.l $936,a0; adda.w #16010,a0
		PL_P	$494aa,SmC3		; movea.l $936,a0; adda.w #8000,a0
		PL_P	$5bf90,SmC4		; move.w $5bf74,d4
		PL_P	$5c008,SmC5		; lea $5c004,a4
		PL_P	$5b428,SmC6		; movea.l $936,a1; adda.w #16190,a1
		PL_P	$2d04,SmC7		; movea.l $936,a0; adda.w #8000,a0
		PL_P	$470fa,SmC8		; lea $43b74,a2
		PL_P	$5c1bc,SmC9		; lea $43b74,a2
		PL_P	$5d2c0,SmC10		; lea $5afe6,a1
		PL_P	$1ed0,SmC11		; lea $1cb0.w,a4; move.w #7920,d5
		PL_P	$44ccc,SmC12		; lea $40904,a1
		PL_PSS	$40658,SmCount,2	; move.w $40706(pc),d0; beq.w $406f8 (SmFast)
		PL_PSS	$2948,SmW0,4		; move.l #$4457c,$443bc (SmW)
		PL_PSS	$2952,SmW1,4		; move.l #$44380,$4411e
		PL_PSS	$295c,SmW2,4		; move.l #$3f7b6,$41674
		PL_PSS	$324e,SmW3,4		; move.l #$34f0,$41674
		PL_PSS	$326e,SmW4,4		; move.l #$443c6,$4411e
		PL_PSS	$4921a,SmW2,4		; move.l #$3f7b6,$41674
		PL_PSS	$49224,SmW5,4		; move.l #$443c6,$443bc
		PL_PSS	$4922e,SmW1,4		; move.l #$44380,$4411e
		PL_P	$49af0,SmC13		; movea.l $936.w,a0; adda.w #8232,a0
		PL_PS	$2794,SmObjA		; jsr $3f7f8 (SmObj): the asteroids
		PL_PS	$2f2a,SmObjS		; the ship's flights
		PL_PS	$302a,SmObjS
		PL_PS	$30fc,SmObjS
		PL_PS	$31d6,SmObjS
		PL_PS	$3f712,SmObjS
	IFD	SM_NAMETEST
		PL_P	$2250,SmNameTest	; move.w #14,$73a.w (the boot's roster)
	ENDC
		PL_END

	IFD	SM_NAMETEST
; A test build's boot goes to the name entry ($0f) as a game over with a table score
; does ($5c400), at the table's last rank ($5b184).
SmNameTest	move.w	#25,$5b184		; the rank: the table's last
		jsr	$5c41a
		bmi.b	.r
		move.w	#15,$73a.w
		jmp	$2256
.r		move.w	#14,$73a.w
		jmp	$2256
	ENDC

SmV		ds.b	sv_SIZE
		EVEN
