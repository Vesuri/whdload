; The DISK.INFO line painter uses four blitter launches against the
; cropped draw pointer. Recreate its points only for our Fast RAM image.
CorridorLine	= $8d32
CorridorLinePen = $8d26
CorridorLineBody = CorridorLine+8
CorridorLineStride = CorridorLine-4
CorridorLinePlane = CorridorLine-10
CorridorEffectBlit = GAME_OVERLAY+$13bfa
CorridorEffectClip = GAME_OVERLAY+$13c8e
CorridorEffectMask = GAME_OVERLAY+$13c90

_PatchCorridorCpuDrawing
		lea	(_corridor_cpu_drawing_ready,pc),a0
		clr.w	(a0)
		cmpi.l	#$0839000e,(CorridorEffectBlit).l
		bne.b	.done
		cmpi.l	#_custom+dmaconr,(CorridorEffectBlit+4).l
		bne.b	.done
		bsr.b	_PatchCorridorCpuLine
		bne.b	.done
		move.w	#$4ef9,(CorridorEffectBlit).l
		pea	(_CorridorCpuEffect,pc)
		move.l	(sp)+,(CorridorEffectBlit+2).l
		st	(a0)
.done		rts

_PatchCorridorCpuLine
		cmpi.w	#40,(CorridorLineStride).l
		bne.b	.done
		cmpi.l	#8000,(CorridorLinePlane).l
		bne.b	.done
		lea	(_CorridorCpuLine,pc),a1
		cmpi.w	#$4ef9,(CorridorLine).l
		bne.b	.patch
		cmpa.l	(CorridorLine+2).l,a1
		rts
.patch		cmpi.l	#$e64833c0,(CorridorLine).l
		bne.b	.done
		cmpi.l	#CorridorLinePen,(CorridorLine+4).l
		bne.b	.done
		move.w	#$4ef9,(CorridorLine).l
		move.l	a1,(CorridorLine+2).l
		cmpa.l	(CorridorLine+2).l,a1
.done		rts

_corridor_cpu_drawing_ready dc.w 0

_CorridorCpuLine
		move.l	a0,-(sp)
		move.l	(_arcade_fast_canvas,pc),a0
		cmpa.w	#0,a0
		beq.b	.corridor
		cmpa.l	($c0).w,a0
		beq.b	.cpu
.corridor
		move.l	(_corridor_fast_image,pc),a0
		cmpa.w	#0,a0
		beq.w	.native
		lea	(CorridorViewportOffset,a0),a0
		cmpa.l	($c0).w,a0
		bne.w	.native
.cpu
		movem.l	d0-d7/a1-a2,-(sp)
		moveq	#0,d7
		move.w	d0,d7
		lsr.w	#3,d7
		move.l	a0,a2
		moveq	#0,d5
		move.w	d2,d5
		mulu.w	#40,d5
		adda.l	d5,a2
		move.w	d1,d5
		lsr.w	#3,d5
		adda.w	d5,a2
		sub.w	d1,d3
		sub.w	d2,d4
		not.w	d1
		andi.w	#7,d1		; bit index of the first pixel
		moveq	#-1,d0
		tst.w	d3
		bpl.b	.x_positive
		neg.w	d3
		moveq	#1,d0
.x_positive	move.w	d3,d2		; absolute X distance
		move.w	d0,d3		; bit index increment for an X step
		moveq	#40,d0
		tst.w	d4
		bpl.b	.y_positive
		neg.w	d4
		moveq	#-40,d0
.y_positive	move.w	d4,d5		; absolute Y distance
		move.w	d0,d4		; byte increment for a Y step
		cmp.w	d2,d5
		blt.b	.x_major
		tst.w	d5
		beq.b	.done		; the native painter omits a zero-length segment
		bsr.b	.error_terms
.y_loop		bsr.w	_PlotCorridorLinePixel
		adda.w	d4,a2
		tst.w	d6
		bmi.b	.y_step
		sub.w	d2,d6
		bsr.b	_CorridorLineStepX
.y_step		add.w	d0,d6
		dbf	d5,.y_loop
		bra.b	.done
.x_major	exg	d2,d5
		bsr.b	.error_terms
.x_loop		bsr.w	_PlotCorridorLinePixel
		bsr.b	_CorridorLineStepX
		tst.w	d6
		bmi.b	.x_step
		sub.w	d2,d6
		adda.w	d4,a2
.x_step		add.w	d0,d6
		dbf	d5,.x_loop
.done		movem.l	(sp)+,d0-d7/a1-a2
		move.l	(sp)+,a0
		rts
.native		move.l	(sp)+,a0
		lsr.w	#3,d0
		move.w	d0,(CorridorLinePen).l
		jsr	(CorridorLineBody).l
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	(_CorridorStep,pc),a0
		cmpa.l	(GAME_OVERLAY+$5cc).l,a0
		bne.b	.line_done
		bsr.w	_CorridorBlitter
		; The shared painter stays installed when another overlay loads.
.line_done	move.l	(sp)+,a0
		move.w	(sp)+,sr
		rts

; The blitter starts at 2*minor-major. A nonnegative error advances
; both coordinates. BLTSIZE counts the major distance, excluding the end.
.error_terms	move.w	d2,d0
		add.w	d0,d0
		move.w	d0,d6
		sub.w	d5,d6
		move.w	d5,d2
		add.w	d2,d2
		subq.w	#1,d5
		rts

_CorridorLineStepX
		add.w	d3,d1
		cmpi.w	#7,d1
		bls.b	.done
		tst.w	d1
		bmi.b	.right
		moveq	#0,d1
		subq.l	#1,a2
		rts
.right		moveq	#7,d1
		addq.l	#1,a2
.done		rts

_PlotCorridorLinePixel
		btst	#0,d7
		beq.b	.clear0
		bset	d1,(a2)
		bra.b	.plane1
.clear0		bclr	d1,(a2)
.plane1		btst	#1,d7
		beq.b	.clear1
		bset	d1,(8000,a2)
		bra.b	.plane2
.clear1		bclr	d1,(8000,a2)
.plane2		btst	#2,d7
		beq.b	.clear2
		bset	d1,(16000,a2)
		bra.b	.plane3
.clear2		bclr	d1,(16000,a2)
.plane3		btst	#3,d7
		beq.b	.clear3
		bset	d1,(24000,a2)
		rts
.clear3		bclr	d1,(24000,a2)
		rts

; The native code has already clipped the impact sprite and selected its
; mask, source planes, shift and destination. Apply the same cookie cut
; as BLTCON0 $ca, carrying both shifted words across rows within a plane.
_CorridorCpuEffect
		move.l	a0,-(sp)
		move.l	(_corridor_fast_image,pc),a0
		cmpa.w	#0,a0
		beq.w	.native_effect
		lea	(CorridorViewportOffset,a0),a0
		cmpa.l	($c0).w,a0
		bne.w	.native_effect
		movem.l	d0-d7/a1-a6,-(sp)
		move.w	d2,d0
		lsr.w	#6,d0
		subq.w	#1,d0
		move.w	d0,-(sp)
		andi.w	#63,d2
		subq.w	#1,d2
		move.w	d2,-(sp)
		move.w	(8,a3),d7
		subq.w	#1,d7
.plane		move.w	d7,-(sp)
		move.w	(4,sp),d7
		move.l	a6,a0
		move.l	a5,a1
		move.l	a4,a2
		moveq	#0,d4
		moveq	#0,d6
.row		move.w	(2,sp),d3
		swap	d4
		move.w	(a0)+,d4
		and.w	(CorridorEffectMask).l,d4
		bra.b	.last_mask
.word		swap	d4
		move.w	(a0)+,d4
.last_mask	tst.w	d3
		bne.b	.shift
		and.w	(CorridorEffectMask+2).l,d4
.shift		move.l	d4,d0
		lsr.l	d5,d0
		swap	d6
		move.w	(a1)+,d6
		move.l	d6,d1
		lsr.l	d5,d1
		move.w	(a2),d2
		eor.w	d2,d1
		and.w	d0,d1
		eor.w	d2,d1
		move.w	d1,(a2)+
		dbf	d3,.word
		move.w	(CorridorEffectClip).l,d0
		adda.w	d0,a0
		adda.w	d0,a1
		add.w	#40,d0
		sub.w	(4,a3),d0
		adda.w	d0,a2
		dbf	d7,.row
		adda.w	(10,a3),a5
		lea	(8000,a4),a4
		move.w	(sp)+,d7
		dbf	d7,.plane
		addq.l	#4,sp
		movem.l	(sp)+,d0-d7/a1-a6
		move.l	(sp)+,a0
		rts
.native_effect	move.l	(sp)+,a0
		btst	#14,(_custom+dmaconr).l
		jmp	(CorridorEffectBlit+8).l
