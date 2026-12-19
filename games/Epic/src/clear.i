; The hybrid clear leaves the plane-two blit running while the CPU clears
; plane three. Projection may overlap it, but CPU point writes must wait.
EPIC_TERRAIN_POINTS:MACRO
\1
	movea.l	\2(pc),a1
	EPIC_CHECK_ABS \3,$4eb9,\4
	lea	_epic_native_terrain_points(pc),a0
	move.l	d0,(a0)
	lea	\1_patch(pc),a0
	bra.w	_epic_install_timing

\1_patch
	PL_START
	PL_PS	\3,_epic_terrain_points
	PL_END
	ENDM

	EPIC_TERRAIN_POINTS _epic_install_v2_points,_long,$17812,$280a4
	EPIC_TERRAIN_POINTS _epic_install_hd_points,_expmem,$18968,$29a72
	EPIC_TERRAIN_POINTS _epic_install_md_points,_epic_md_base,$157e6,$265a8

_epic_terrain_points
	move.l	a1,-(sp)
	lea	_epic_cockpit_mode(pc),a1
	tst.b	(a1)
	bpl.s	.draw
	BLITWAIT
.draw
	movea.l	(sp)+,a1
	move.l	_epic_native_terrain_points(pc),-(sp)
	rts

_epic_native_terrain_points
	dc.l	0

; The 030 can clear four contiguous 320x200 planes with CPU stores
; faster than the native full-terrain clear completes. Keep this path
; on the measured CPU and only on independently rendered back buffers.
EPIC_TERRAIN_CLEAR:MACRO
\1
	move.l	_attnflags(pc),d0
	btst	#AFB_68030,d0
	beq.w	_epic_no_timing
	btst	#AFB_68040,d0
	bne.w	_epic_no_timing
	movea.l	\2(pc),a1
	EPIC_CHECK_ABS \3,$4eb9,\4
	movea.l	d0,a0
	cmpi.l	#$33fc0400,(a0)
	bne.w	_epic_no_timing
	cmpi.l	#$00dff096,4(a0)
	bne.w	_epic_no_timing
	cmpi.l	#$303c3214,8(a0)
	bne.w	_epic_no_timing
	lea	_epic_native_terrain_clear(pc),a2
	move.l	a0,(a2)
	lea	\1_patch(pc),a0
	bra.w	_epic_install_timing

\1_patch
	PL_START
	PL_PS	\3,_epic_cpu_terrain_clear
	PL_END
	ENDM

	EPIC_TERRAIN_CLEAR _epic_install_v2_clear,_long,$177f4,$2787e
	EPIC_TERRAIN_CLEAR _epic_install_md_clear,_epic_md_base,$157c8,$25d82

_epic_cpu_terrain_clear
	lea	_epic_cockpit_mode(pc),a0
	tst.b	(a0)
	bmi.s	.present
	move.l	_epic_native_terrain_clear(pc),-(sp)
	rts
.present
	BLITWAIT
	movea.l	$c0.w,a0
	lea	32000(a0),a0
	movem.l	d2-d7/a2-a4,-(sp)
	move.w	#799,d1
	moveq	#0,d2
	move.l	d2,d3
	move.l	d2,d4
	move.l	d2,d5
	move.l	d2,d6
	move.l	d2,d7
	movea.l	d2,a1
	movea.l	d2,a2
	movea.l	d2,a3
	movea.l	d2,a4
.row
	movem.l	d2-d7/a1-a4,-(a0)
	dbra	d1,.row
	movem.l	(sp)+,d2-d7/a2-a4
	lea	24000(a0),a0           ; match the native clear's output registers
	cmpi.w	#8,$4074.w
	bge.s	.result
	move.w	#199,d1               ; native unrolled path leaves the count intact
.result
	move.w	#$3214,d0
	; The next native backdrop routine expects the blitter's clear setup.
	; Leave its destination at the end of plane two without starting DMA.
	move.l	#$01f00000,$dff040
	move.l	#-1,$dff044
	move.l	a0,$dff054
	move.w	#0,$dff066
	move.w	#0,$dff074
	move.w	#$8400,$dff096
	rts

_epic_native_terrain_clear
	dc.l	0
