;*---------------------------------------------------------------------------
;  :Program.	FA18InterceptorHD.asm
;  :Contents.	Slave for "FA18Interceptor" from 
;  :Author.	JOTD
;  :Original	
;  :Version.	$Id: battleisle.asm 0.5 2000/11/26 21:13:41 jah Exp $
;  :History.	23.05.01 started
;		23.05.01 finished
;		11.12.26 (Vesuri) F/A-18 Interceptor Enhanced 3.0b (IFD ENHANCED,
;		the release build): with CUSTOM1 on a 68020 or better a fixed
;		16.7 Hz game tick with interpolated frames between ticks, the 3D
;		view drawn by the CPU in fast memory; the speed regulation always
;		on (no CUSTOM3). With SHIPPED: JOTD's 2.0 (BUILD=shipped)
;  :Requires.	-
;  :Copyright.	Public Domain
;  :Language.	68000 Assembler
;  :Translator.	Devpac 3.14, Barfly 2.9
;  :To Do.
;---------------------------------------------------------------------------*

	INCDIR	Include:
	INCLUDE	whdload.i
	INCLUDE	whdmacros.i
	INCLUDE	lvo/dos.i

; F/A-18 Interceptor Enhanced 3.0b unless SHIPPED (JOTD's 2.0): this source and its
; makefiles build the release as they are
	IFND	SHIPPED
	IFND	ENHANCED
ENHANCED	= 1
	ENDC
	ENDC

	IFD BARFLY
	OUTPUT	"F-18Interceptor.slave"
	BOPT	O+				;enable optimizing
	BOPT	OG+				;enable optimizing
	BOPT	ODd-				;disable mul optimizing
	BOPT	ODe-				;disable mul optimizing
	BOPT	w4-				;disable 64k warnings
	BOPT	wo-			;disable optimizer warnings
	SUPER
	ENDC

;============================================================================

; number of floppy drives:
;	sets the number of floppy drives, valid values are 0-4.
;	0 means that the number is specified via option Custom1/N
NUMDRIVES=1

; protection state for floppy disks:
;	0 means 'write protected', 1 means 'read/write'
;	bit 0 means drive DF0:, bit 3 means drive DF3:
WPDRIVES=%1111

; enable SetPatch
;	include all patches (nearly all) done by the SetPatch program, usually
;	that is not neccessary and disabling that option makes the Slave
;	around 400 bytes shorter
SETPATCH

; enable debug support for hrtmon:
;	hrtmon reads to much from the stackframe if entered, if the ssp is at
;	the end hrtmon will create a access fault.
;	for better compatibility this option should be disabled
;HRTMON

; calculate minimal amount of free memory
;	if the symbol MEMFREE is defined after each call to exec.AllocMem the
;	size of the largest free memory chunk will be calculated and saved at
;	the specified address if lower than the previous saved value (chipmem
;	at MEMFREE, fastmem at MEMFREE+4)
;MEMFREE=$100

HDINIT
DOSASSIGN
BLACKSCREEN
BOOTDOS
CACHE
IOCACHE = 10000

;CHIP_ONLY
; amount of memory available for the system
	IFD	CHIP_ONLY
CHIPMEMSIZE	= $100000
FASTMEMSIZE	= $0000
	ELSE
CHIPMEMSIZE	= $80000
	IFD	ENHANCED
FASTMEMSIZE	= $7c000		; +176 KB: the in-between frames' buffers (blend.s), the mask, the shadow planes and the buffers' mirrors (raster.s)
	ELSE
FASTMEMSIZE	= $50000
	ENDC
	ENDC
	
; protection removal: offset  1ce70 : 13fc00ff -> 13fc0001
; 40A54 end of line

;============================================================================


slv_Version	= 17
slv_Flags	= WHDLF_NoError|WHDLF_Examine
slv_keyexit	= $5D	; num '*'


;============================================================================

	INCLUDE	whdload/kick13.s
IGNORE_JOY_DIRECTIONS
IGNORE_JOY_PORT0
	include	ReadJoyPad.s
	
;============================================================================

	IFD BARFLY
	DOSCMD	"WDate  >T:date"
	ENDC

DECL_VERSION:MACRO
	IFD	ENHANCED
	dc.b	"3.0b (12.12.2026)"
	ELSE
	dc.b	"2.0"
	IFD BARFLY
		dc.b	" "
		INCBIN	"T:date"
	ENDC
	IFD	DATETIME
		dc.b	" "
		incbin	datetime
	ENDC
	ENDC
	ENDM

	IFD	ENHANCED
	dc.b	"$","VER: FA18Interceptor.slave "
	ELSE
	dc.b	"$","VER: slave "
	ENDC
	DECL_VERSION
	dc.b	$A,0

slv_CurrentDir		dc.b	"data",0
slv_name		dc.b	"F/A-18 Interceptor"
			IFD		CHIP_ONLY
			dc.B	" (debug/chip mode)"
			ENDC
			
			dc.b	0
slv_copy		dc.b	"1988 Intellisoft/Electronic Arts",0
slv_info		dc.b	"Adapted by JOTD",10,10
			dc.b	"Thanks to paraj for speed regulation fix",10,10
	IFD	ENHANCED
			dc.b	"Enhanced by Vesuri",10,10
	ENDC
		dc.b	"Version "
		DECL_VERSION
		dc.b	0

_assign1:
	dc.b	"DF0",0
_assign2:
	dc.b	"F18",0

slv_config:
	dc.b	"BW;"
	IFD	ENHANCED
	dc.b	"C1:B:Enhanced framerate (68020+);"
	ELSE
    dc.b    "C3:B:disable speed regulation;"
	ENDC

	dc.b	0

_program:
	dc.b	"f-18 interceptor",0
_args:
	dc.b	10
_args_end:
	dc.b	0
	even

;============================================================================

	;initialize kickstart and environment

_bootdos
		move.l	(_resload,pc),a2	;a2 = resload

	;get tags
		lea	(_tag,pc),a0
		jsr	(resload_Control,a2)
		
	; detect joypads, with interrupts disabled
	move.l	(4),a6
	jsr	_LVODisable(a6)
	bsr	_detect_controller_types
	jsr	_LVOEnable(a6)

	; stores most significant quadbit for later

	move.b	_expmem(pc),d0
	and.b	#$F0,D0
	lea	_msq(pc),A0
	move.b	D0,(A0)

	;open gfxlib
		lea	(_gfxname,pc),a1
		move.l	(4),a6
		jsr	(_LVOOldOpenLibrary,a6)
		lea	GraphicsBase(pc),a0
		move.l	d0,(a0)			;A6 = dosbase
	;open doslib
		lea	(_dosname,pc),a1
		move.l	(4),a6
		jsr	(_LVOOldOpenLibrary,a6)
		move.l	d0,a6			;A6 = dosbase

	;assigns
		lea	_assign1(pc),a0
		sub.l	a1,a1
		bsr	_dos_assign
		lea	_assign2(pc),a0
		sub.l	a1,a1
		bsr	_dos_assign

	;load exe
		lea	_program(pc),a0
		lea	_args(pc),a1
		moveq	#_args_end-_args,d0
		lea	_patchexe(pc),a5
		bsr	load_exe
	;quit
_quit		pea	TDREASON_OK
		move.l	(_resload,pc),a2
		jmp	(resload_Abort,a2)




; < a0: program name
; < a1: arguments
; < d0: argument string length
; < a5: patch routine (0 if no patch routine)


load_exe:
	movem.l	d0-a6,-(a7)
	move.l	d0,d2
	move.l	a0,a3
	move.l	a1,a4
	move.l	a0,d1
	jsr	(_LVOLoadSeg,a6)
	move.l	d0,d7			;D7 = segment
	beq	.end			;file not found
        lea     _seglist(pc),a0
        move.l  d7,(a0)

        moveq   #71,d0
        bsr     _getseg
        add.l   #357,d0
        lea     _ingamevaraddr(pc),a0
        move.l  d0,(a0)

	;patch here
	cmp.l	#0,A5
	beq.b	.skip
	movem.l	d2/d7/a4,-(a7)
	jsr	(a5)
	bsr	_flushcache
	movem.l	(a7)+,d2/d7/a4
.skip
	;call
	move.l	d7,a3
	add.l	a3,a3
	add.l	a3,a3

	move.l	a4,a0

	movem.l	d7/a6,-(a7)

	move.l	d2,d0			; argument string length
	move.l	_stacksize(pc),-(a7)	; original stack format
	movem.l	(_saveregs,pc),d1-d7/a1-a2/a4-a6	; original registers (BCPL stuff)
	jsr	(4,a3)		; call program
	addq.l	#4,a7

	movem.l	(a7)+,d7/a6

	;remove exe

	move.l	d7,d1
	jsr	(_LVOUnLoadSeg,a6)

	movem.l	(a7)+,d0-a6
	rts

.end
	jsr	(_LVOIoErr,a6)
	move.l	a3,-(a7)
	move.l	d0,-(a7)
	pea	TDREASON_DOSREAD
	move.l	(_resload,pc),-(a7)
	add.l	#resload_Abort,(a7)
	rts

; < D0: numbers of vertical positions to wait
_beamdelay
.bd_loop1
	move.w  d0,-(a7)
        move.b	$dff006,d0	; VPOS
.bd_loop2
	cmp.b	$dff006,d0
	beq.s	.bd_loop2
	move.w	(a7)+,d0
	dbf	d0,.bd_loop1
	rts

_patchexe
	move.l	d7,a1		; seglist

	; remain compatible with unit-a crack, well spread

	pea	_unita_trap0(pc)
	move.l	(a7)+,$80.W
	
	patch	$100,_fix_af_1

	move.l	_resload(pc),a2
	lea		pl_main(pc),a0
	jsr		resload_PatchSeg(a2)

	IFD	ENHANCED
	; a 68020 or better, the option on or off: the text's blitter wait
	move.l	_attnflags(pc),d0
	btst	#AFB_68020,d0
	beq.b	.noenh
	move.l	_seglist(pc),a1
	lea	pl_fast(pc),a0
	jsr	resload_PatchSeg(a2)
	; CUSTOM1 on a 68020 or better: the fixed tick (docs/open-work.md, step 3)
	move.l	_custom1(pc),d0
	beq.b	.noenh
	move.l	_seglist(pc),a1
	lea	pl_enhanced(pc),a0
	jsr	resload_PatchSeg(a2)
	bsr	bl_init			; the frames between steps (blend.s), if memory allows
	IFND	NORASTER
	bsr	rs_init			; the polygons by the CPU (raster.s), if memory allows
	ENDC
.noenh
	ENDC
	rts

	
	IFD	RENDER2
; DBL n,site,target: the jsr at SITE goes to dbl, which calls TARGET twice
DBL	MACRO
	PL_PS	\2,dbl
	PL_GA	\2,dbl_tab+8*\1
	PL_GA	\3,dbl_tab+8*\1+4
	ENDM

dbl
	move.l	(a7),a0
	subq.l	#6,a0
	lea	dbl_tab(pc),a1
.find	cmp.l	(a1)+,a0
	beq.b	.hit
	addq.l	#4,a1
	bra.b	.find
.hit	move.l	(a1),-(a7)
	move.l	(a7),a0
	jsr	(a0)
	move.l	(a7)+,a0
	jmp	(a0)

dbl_tab	ds.l	2*48
	ENDC

pl_main
	PL_START
	; section 1: cpu dependent loop

	PL_PS	$8E2,_emulate_empty_loop
	
	; section 20: protection

	; flag telling that protection was passed
	PL_B	$19737,1
	PL_B	$3a964,1
	PL_NOP	$01a78,6
	
	; section 8: access fault #1
	PL_L	$fd7c,$4EB80100
	
	; section 9: access fault #2

	PL_PSS	$11468,_fix_af_2,2

	; sound
	
	PL_P	$451c8,sound_delay
	
	PL_PSS	$01590,keyboard_test,2
	
	
	PL_IFBW
	PL_PS	$006b4,wait_pic
	PL_ENDIF
	
	IFD	NOLIMIT
	; measurement only: the game's 15 fps timer.device wait ($197d6's loop) returns at once;
	; its fps measurement ($1994e, 800000/ms per 8 frames) would then divide by zero
	PL_W	$198e4,$4e75
	PL_W	$1994e,$4e75
	ENDC

	; experiment only (docs/development.md): the listed calls of the frame $1124 run twice
	IFD	RENDER2
	IFD	R2A
	DBL	0,$11ac,$22e38
	DBL	1,$11cc,$1f19c
	DBL	2,$11da,$231f6
	DBL	3,$11f6,$fa24
	DBL	4,$1204,$fa36
	DBL	5,$1212,$1c0ec
	DBL	6,$1228,$72dc
	DBL	7,$1242,$72dc
	DBL	8,$1250,$fbcc
	DBL	9,$1260,$fbcc
	DBL	10,$126e,$72dc
	DBL	11,$12cc,$25238
	DBL	12,$12d2,$2548a
	DBL	13,$12d8,$25cf2
	DBL	14,$12de,$27d78
	DBL	15,$12e4,$25bf6
	DBL	16,$12ea,$25a4c
	DBL	17,$1308,$2697a
	DBL	18,$130e,$26a10
	DBL	19,$132c,$26c3c
	DBL	20,$1356,$26ade
	DBL	21,$1374,$26bee
	DBL	22,$1392,$253ec
	DBL	23,$13a0,$24b1a
	DBL	24,$13a6,$2736c
	DBL	25,$13ac,$254d4
	DBL	26,$13b2,$26c96
	DBL	27,$13b8,$26d24
	DBL	28,$13be,$26590
	DBL	29,$13c4,$25808
	DBL	30,$13ca,$26528
	DBL	31,$13d0,$26db2
	DBL	32,$13d6,$25630
	DBL	33,$1408,$26a10
	DBL	34,$140e,$26ade
	DBL	35,$1414,$2697a
	DBL	36,$1426,$26db2
	DBL	37,$1440,$1fc58
	DBL	38,$14d0,$1fab6
	ENDC
	IFD	R2B
	DBL	0,$1192,$f770
	DBL	1,$11a0,$19a5e
	DBL	2,$127c,$3d4c
	DBL	3,$1282,$4aa0
	DBL	4,$1434,$4392
	DBL	5,$150a,$277b2
	DBL	6,$1186,$199ac
	DBL	7,$118c,$43f2
	ENDC
	ENDC

	IFD	ENHANCED
	PL_PS	$08286,speed_regulation	; always: no CUSTOM3 (the game ran too fast)
	PL_PS	$092e6,vbl_hook
	ELSE
	PL_IFC3
	PL_PS	$092e6,vbl_hook_no_regulation
	PL_ELSE
	PL_PS	$08286,speed_regulation
	PL_PS	$092e6,vbl_hook
	PL_ENDIF
	ENDC
	PL_END

	IFD	ENHANCED
; Enhanced framerate: a simulation step every tick_l fields while flying (blend.s):
; FLY_FIELDS (12.5 steps a second on PAL, 2.0's speed on fast machines), DEMO_FIELDS in
; the demos (7.1, the flight model's real time: a step is 0.139 s, internals.md).
; The frame $1124 runs unchanged (simulation and its exact draw); the swap waits for
; the step's field instead of the game's 15 fps timer.device wait.
FLY_FIELDS = 4
DEMO_FIELDS = 7
pl_enhanced
	PL_START
	PL_PS	$08286,tick_clock	; the swap's WaitBOVP
	PL_PS	$092e6,vbl_hook		; count fields
	PL_W	$19942,$4e75		; $197d6: measure the frame time once, no wait
	PL_PS	$1996c,fps_guard	; $1994e: 800000/ms, ms clamped (no divide by zero)
	PL_END

; 3.0b, a 68020 or better: the text routine ($271de) writes its characters with the CPU,
; and on a fast CPU while the blitter still fills the strip behind them: the fill set
; another plane under the letters, which came out green (HDG, KTS, the manoeuvres' names).
; Never seen on a 68000, where the wait slowed the credits' typing.
pl_fast
	PL_START
	PL_PS	$27264,text_wait
	PL_END

; the text routine's first plane pointer read ($27264: move.l (a0,d5.w),d1; add.w d6,d6):
; the blitter done first
text_wait
	tst.b	$dff002
.w	btst	#6,$dff002
	bne.b	.w
	move.l	(a0,d5.w),d1
	add.w	d6,d6
	rts

; at the swap ($8286): outside flight the text-screen pacing as before; while flying,
; wait for the step's field, then WaitBOVP. More than 2 steps late, or a deadline
; ahead of the clock (after menus, pause), restarts the clock at this field.
tick_clock
	IFND	NORASTER
	bsr	rs_swapchk		; a frame not drawn into the shadow: no mirrors
	ENDC
	move.l	_ingamevaraddr(pc),a0
	tst.b	(a0)
	bne.b	.flying
	lea	bl_valid(pc),a0		; no blending across menus
	clr.b	(a0)
	lea	st_active(pc),a0	; the game redraws its panel
	clr.w	(a0)
	lea	st_stale(pc),a0
	clr.w	(a0)
	lea	ex_last(pc),a0
	move.w	#-1,(a0)
	IFND	NORASTER
	bsr	rs_cinval		; the planes and the dashboard's image may change
	ENDC
	bra	speed_regulation
.flying	move.l	a_h71(pc),a0		; the step's length: the demos ($3a95e 3, the rolling
	moveq	#FLY_FIELDS,d1		; demo; 2, the manoeuvres') at real time
	move.b	$3a95e-H71(a0),d0
	cmp.b	#2,d0
	beq.b	.demo
	cmp.b	#3,d0
	bne.b	.len
.demo	moveq	#DEMO_FIELDS,d1
.len	lea	tick_l(pc),a0
	move.l	d1,(a0)
	move.b	bl_reload(pc),d0	; outside, a frame that reloaded terrain: drawn again
	beq.b	.noredraw
	bsr	ex_redraw
.noredraw
	bsr	now_rel			; the exact frame's drawing time, from the hook
	sub.l	t_hook(pc),d0
	lea	cost_e(pc),a0
	tst.b	bl_reload-cost_e(a0)
	beq.b	.cost
	lea	cost_r(pc),a0		; one that reloaded terrain tiles
.cost	move.l	d0,(a0)
	IFD	SECT
	lea	sec_acc+4*6(pc),a0
	add.l	d0,(a0)
	addq.l	#1,12*4(a0)
	ENDC
	lea	vbl_counter(pc),a0
	lea	tick_next(pc),a1
	move.w	(a0),d0
	sub.w	(a1),d0
	move.l	tick_l(pc),d1
	add.w	d1,d1
	cmp.w	d1,d0
	bgt.b	.rebase
	move.l	tick_l(pc),d1
	neg.w	d1
	cmp.w	d1,d0
	bge.b	.wait
.rebase	move.w	(a0),(a1)
	lea	bl_valid(pc),a2
	clr.b	(a2)
.wait	move.w	(a0),d0
	sub.w	(a1),d0
	bmi.b	.wait
	move.w	(a0),d0			; and after the field of the last publication
	cmp.w	pub_field(pc),d0
	beq.b	.wait
	lea	tick_last(pc),a2
	move.w	(a1),(a2)
	move.l	tick_l(pc),d1
	add.w	d1,(a1)
	bsr	wait_bovp
	lea	pub_field(pc),a2
	move.w	vbl_counter(pc),(a2)
	IFD	SECT
	bsr	now_rel			; the hook's section 11 starts (blend.s)
	lea	sec_t+4*11(pc),a0
	move.l	d0,(a0)
	ENDC
	rts

; replaces move.l #800000,d0 before divu.w d1,d0; d1 = ms for the last 8 frames
fps_guard
	cmp.l	#13,d1			; 800000/13 still fits a word
	bge.b	.ok
	moveq	#13,d1
.ok	move.l	#800000,d0
	rts

tick_next
	dc.w	0

	INCLUDE	blend.s
	INCLUDE	raster.s
	ENDC

wait_bovp
	; wait but maybe several times (speed regulation)
	MOVE.L	A6,-(A7)		;48f64: 2f0e
	MOVEA.L	8+4(A7),A0		;48f66: 206f0008
	MOVEA.L	GraphicsBase(pc),A6		;48f6a: 2c790000a77a
	JSR	(_LVOWaitBOVP,A6)	;48f70: 4eaefe6e graphics.library (off=-402)
	MOVEA.L	(A7)+,A6		;48f74: 2c5f
	RTS				;48f76: 4e75
	
speed_regulation
        ; Determine frame interval (d0)

        move.l _ingamevaraddr(pc),a0
        moveq   #4,d0 ; In game minimum frame interval
        tst.b   (a0)
        bne.b   .notext
        ; Displaying text, don't want to wait one frame
        ; every time (too slow)
        moveq   #0,d0
        lea     text_counter(pc),a0
        subq.w  #1,(a0)
        bpl.b   .notext
        move.w  #4,(a0)
        moveq   #1,d0
.notext
	
        lea     vbl_counter(pc),a0
.wait
        cmp.w   (a0),d0
        bhi.b   .wait
        clr.w   (a0)
        bsr.b   wait_bovp
	rts

wait_pic:
.loop1
	btst	#7,$BFE001
	beq.b	.loop1
	btst	#6,$BFE001
	beq.b	.loop1
.loop2
	btst	#6,$BFE001
	beq.b	.out
	btst	#7,$BFE001
	bne.b	.loop2
.out
	MOVE.L	A6,-(A7)		;48c60: 2f0e
	MOVEA.L	$4,A6		;48c62: 2c790000a378
	MOVEA.L	8(A7),A1		;48c68: 226f0008
	JSR	(_LVOCloseLibrary,A6)	;48c6c: 4eaefe62 exec.library (off=-414)
	MOVEA.L	(A7)+,A6		;48c70: 2c5f

	rts
	
vbl_hook
	; add to counter
	move.l	a0,-(a7)
    lea vbl_counter(pc),a0
    addq.w  #1,(a0)
	IFD	ENHANCED
	bsr	shown_count
	ENDC
	move.l	(a7)+,a0
vbl_hook_no_regulation
	bsr		_joystick
	move.w	_custom+joy0dat,d0
	rts
	
; d1 & d2: current & previous joystates

TESTKEY:MACRO
	btst	#JPB_BTN_\1,d1
	beq.b	.no_\1
	; play pressed, was it the first time
	btst	#JPB_BTN_\1,d2
	bne.b	.out_\1	; already pressed

	move.b    #\2,d0	; play pressed
	bra.b	.out_\1
.no_\1
	; blue not pressed, was it the first time
	btst	#JPB_BTN_\1,d2
	beq.b	.out_\1
	move.b    #\2+$80,d0	; play released
.out_\1
    ENDM
	
keyboard_test
	movem.l	a0/d1/d2,-(a7)
	move.l	joy1(pc),d1
	lea		prev_joy1(pc),a0
	move.l	(a0),d2		; d2: previous
	move.l	d1,(a0)		; store current
	
	TESTKEY	PLAY,$19
	TESTKEY	BLU,$44	; select weapon
	TESTKEY	YEL,$14	; target select
	TESTKEY	GRN,$23	; F flare
	TESTKEY	REVERSE,$0B	; thrust down
	TESTKEY	FORWARD,$0C	; thrust up
	
	movem.l	(a7)+,a0/d1/d2
	
	MOVE.B	D0,-1(A6)		;01590: 1d40ffff
	CMPI.B	#$ff,D0			;01594: 0c0000ff

	rts
	
	
sound_delay
	moveq	#4,d0
.bd_loop1
	move.w  d0,-(a7)
    move.b	$dff006,d0	; VPOS
.bd_loop2
	cmp.b	$dff006,d0
	beq.s	.bd_loop2
	move.w	(a7)+,d0
	dbf	d0,.bd_loop1
	MOVEM.L	(A7)+,D0-D3/A0-A4	;451d2: 4cdf1f0f
	RTS				;451d6: 4e75
_unita_trap0
	moveq	#0,d0
	RTE

; must be a while(i++<10000); or something like that in C
; happens a few times
; - title
; - after the "welcome" message

_emulate_empty_loop:
	move.l	D0,-(a7)
	move.w	#200,d0
	bsr		_beamdelay
	move.l	(a7)+,d0
	add.l	#10,(a7)	; skip rest of active cpu loop
	rts


_fix_af_1
	movem.l	D0,-(A7)
	move.l	(A0)+,d0
	move.l	d0,a1
	rol.l	#8,D0
	tst.b	D0
	beq.b	.ok
	or.b	_msq(pc),d0
	ror.l	#8,D0
	move.l	D0,A1
.ok
	movem.l	(A7)+,D0
	tst.w	(A1)	; stolen code
	rts

_fix_af_2
	move.l	(2,A1),D7
	move.l	D7,a2
	rol.l	#8,D7
	tst.b	D7
	beq.b	.ok
	or.b	_msq(pc),D7
	ror.l	#8,D7
	move.l	D7,A2
.ok
	MOVE.L	4(A2),D7
	rts

_wrong_version
	pea	TDREASON_WRONGVER
	move.l	_resload(pc),-(a7)
	addq.l	#resload_Abort,(a7)
	rts

_getseg:
        move.l  _seglist(pc),a0
        bra.b   .iter
.loop:  add.l   a0,a0
        add.l   a0,a0
        move.l  (a0),a0
.iter:  dbf     d0,.loop
        move.l  a0,d0
        lsl.l   #2,d0
        addq.l  #4,d0
        rts

_tag		dc.l	WHDLTAG_CUSTOM1_GET
_custom1	dc.l	0
		dc.l	WHDLTAG_CUSTOM5_GET
_custom5	dc.l	0
		dc.l	0
_seglist:
	dc.l	0
_msq:
	dc.w	0
_saveregs
		ds.l	16,0
_stacksize
		dc.l	0
prev_joy1
	dc.l	0
GraphicsBase
	dc.l	0
vbl_counter
	dc.w	0
text_counter
        dc.w    0

_ingamevaraddr
        dc.l    0

_gfxname
	dc.b	"graphics.library",0
	even
;============================================================================


;============================================================================

	END
