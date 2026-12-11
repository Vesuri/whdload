; Enhanced framerate, step 5: the polygons by the CPU (docs/open-work.md).
;
; A polygon ($24a2a) is blitter work on a mask plane ($3a79a, 40-byte rows): its edges
; as one-pixel-a-row XOR lines ($2508a), an inclusive area fill over its bounding box
; ($24cd6's end), then per colour plane a combine of the mask into the plane ($24f46;
; $24eec, $24fda the rarer kinds), then a blit that clears the mask ($24f92). Here every
; one of those blits is done by the CPU on the same registers, giving the blitter's
; pixels, and the mask moves to Fast RAM, so only the combines touch Chip RAM, and only
; where the mask has pixels. The ground ($249be) runs the same lines and fill on a
; display plane: then the CPU waits for the blitter first and works in Chip RAM.
; Only with Fast RAM: on a stock A1200 (the game in Chip RAM) the blitter is faster.

ROW		= 40			; bytes a row, the planes and the mask
MASK_BYTES	= ROW*200
TL_BYTES	= 1025*4		; a thin line's words: offset, pixels
PLANE		= ROW*200		; a display plane, the planes one after another
SH_BYTES	= 4*PLANE		; the 3D view's shadow planes, and each buffer's mirror
CK_BYTES	= 4096			; rs_ckblit's sources in Fast RAM
CK_KEYS		= 8
RS_BYTES	= MASK_BYTES+512*2+TL_BYTES+3*SH_BYTES+CK_BYTES+16

; --- set up (from _patchexe, after bl_init) ---
rs_init
	movem.l	d2-d5/a2-a3/a6,-(a7)
	lea	rs_addrs(pc),a2
	lea	rs_addrs_end(pc),a3
.res	move.l	(a2),d0
	bsr	seg_off
	tst.l	d0
	beq	.fail
	move.l	d0,(a2)+
	cmp.l	a3,a2
	bne.b	.res
	move.l	#RS_BYTES,d0
	move.l	#MEMF_PUBLIC|MEMF_CLEAR,d1
	move.l	4.w,a6
	jsr	_LVOAllocMem(a6)
	tst.l	d0
	beq	.fail
	cmp.l	#$200000,d0		; no Fast RAM (a stock A1200): the blitter is faster
	bhs.b	.fast
	move.l	d0,a1
	move.l	#RS_BYTES,d0
	jsr	_LVOFreeMem(a6)
	bra	.fail
.fast	addq.l	#3,d0
	and.w	#-4,d0
	lea	rs_mask(pc),a0
	move.l	d0,(a0)
	add.l	#MASK_BYTES,d0
	lea	rs_mask_end(pc),a0
	move.l	d0,(a0)
	lea	rs_filltab(pc),a0
	move.l	d0,(a0)
	add.l	#512*2,d0
	lea	rs_tlbuf(pc),a0
	move.l	d0,(a0)
	add.l	#TL_BYTES,d0
	lea	rs_shadow(pc),a0
	move.l	d0,(a0)
	add.l	#SH_BYTES,d0
	lea	rs_mirror(pc),a0
	move.l	d0,(a0)
	add.l	#2*SH_BYTES,d0
	lea	rs_cache(pc),a0
	move.l	d0,(a0)
	sub.l	#3*SH_BYTES+TL_BYTES+512*2,d0
	; the inclusive fill a byte at a time, bit 0 first: [carry*256+byte] = carry' << 8 | byte'
	move.l	d0,a0
	moveq	#0,d2			; carry in, byte
.tab	move.w	d2,d0			; bit 8: carry
	move.w	d2,d1			; the byte
	moveq	#7,d3
	moveq	#1,d4			; the bit
.bit	btst	#8,d0
	beq.b	.nc
	or.b	d4,d1			; carry: the bit set (IFE)
.nc	move.w	d2,d5
	and.b	d4,d5
	beq.b	.nt
	bchg	#8,d0			; the original bit set: carry toggles
.nt	add.b	d4,d4
	dbf	d3,.bit
	and.w	#$100,d0
	move.b	d1,d0
	move.w	d0,(a0)+
	addq.w	#1,d2
	cmp.w	#512,d2
	bne.b	.tab
	move.l	_seglist(pc),a1
	lea	pl_raster(pc),a0
	move.l	_resload(pc),a2
	jsr	resload_PatchSeg(a2)
.fail	movem.l	(a7)+,d2-d5/a2-a3/a6
	rts

pl_raster
	PL_START
	PL_PS	$008a2,rs_maskptr	; move.l d0,$3a79a: the mask in Fast RAM
	PL_P	$2514a,rs_line		; $2508a's line blit
	PL_P	$24eb2,rs_fill		; $24cd6's fill blit
	PL_P	$24f18,rs_copy		; $24eec's blit
	PL_P	$24f70,rs_comb		; $24f46's blit
	PL_P	$24f92,rs_clear		; the mask cleared
	PL_P	$25048,rs_dither	; $24fda's blit
	PL_P	$24a2a,rs_poly		; the polygon: fill, combines and clear in one pass
	PL_P	$2486c,rs_back		; the background's four blits
	PL_P	$2462e,rs_tline		; $2455e's line blit per plane
	PL_P	$23db0,rs_disc		; a disc's rows: four one-row blits each
	PL_PSS	$01274,rs_shend_1274,2	; the 3D view drawn: the real planes back for the panel
	PL_PS	$012d2,rs_c2548a	; what draws into the view after: into the shadow
	PL_PS	$012de,rs_c27d78
	PL_PS	$01440,rs_c1fc58
	PL_PS	$014d0,rs_c1fab6
	PL_PS	$0150a,rs_c277b2
	PL_P	$25a2a,rs_ckblit	; the dashboard's top: into the shadow by the CPU
	PL_PS	$259dc,rs_ckhead	; and neither a blitter wait nor its registers
	PL_PS	$25a24,rs_ckwait
	PL_END

; at $8a2, the mask's pointer stored: ours instead of the game's Chip block
rs_maskptr
	move.l	rs_mask(pc),d0
	move.l	a0,-(a7)
	move.l	ra_maskp(pc),a0
	move.l	d0,(a0)
	move.l	(a7)+,a0
	rts

; the blitter idle before the CPU writes where it may be drawing
rs_bwait
	tst.b	$dff002
	IFD	SECT
	btst	#6,$dff002
	beq.b	.done
	machine	mc68020
	SEC_IN	7
	machine	mc68000
	ENDC
.w	btst	#6,$dff002
	bne.b	.w
	IFD	SECT
	machine	mc68020
	SEC_OUT	7
	machine	mc68000
.done
	ENDC
	rts

; d0 = address: not the mask in Fast RAM? then wait for the blitter
rs_wait_chip
	cmp.l	rs_mask(pc),d0
	blo.b	rs_bwait
	cmp.l	rs_mask_end(pc),d0
	bhs.b	rs_bwait
	rts

; --- $2514a: an edge, the blitter's line mode as the game sets it up ---
; < D6.w BLTCON0 (ASH, $b4a: A xor C), D1.w BLTCON1 (octant, SING, LINE, SIGN), D2.w the
;   error (BLTAPTL), D5.w BLTAMOD, D3.w BLTBMOD, D4.w BLTSIZE, D7 the first pixel's word
; Each step: the pixel (with SING only the first of its row), then with the error not
; negative a step on the minor axis and + BLTAMOD, else + BLTBMOD, a step on the major
; axis. CMOD = DMOD = 40, B and the masks $ffff.
rs_line
	movem.l	d0-d7/a0-a2,-(a7)	; the registers stay as the blit's setup left them
	lea	rs_cmod(pc),a0
	move.w	#ROW,(a0)		; the game's BLTCMOD
	move.l	d7,d0
	bsr	rs_wait_chip
	and.b	#$fe,d7			; a byte address: the blitter ignores bit 0
	move.l	d7,a1
	move.w	d6,d0
	rol.w	#4,d0
	and.w	#15,d0
	move.w	#$8000,d7
	lsr.w	d0,d7			; D7: the pixel
	lsr.w	#6,d4
	and.w	#1023,d4
	bne.b	.h
	move.w	#1024,d4
.h	subq.w	#1,d4			; D4: steps - 1
	move.w	#ROW,a2
	btst	#4,d1
	bne.b	.xmaj
	; y major: a pixel a row; AUL y up, SUL x down
	btst	#2,d1
	beq.b	.yd
	move.w	#-ROW,a2
.yd	btst	#3,d1
	bne.b	.ydec
.yinc	eor.w	d7,(a1)
	tst.w	d2
	bmi.b	.yib
	add.w	d5,d2
	ror.w	#1,d7
	bcc.b	.yis
	addq.l	#2,a1
	bra.b	.yis
.yib	add.w	d3,d2
.yis	add.l	a2,a1
	dbf	d4,.yinc
	bra	.end
.ydec	eor.w	d7,(a1)
	tst.w	d2
	bmi.b	.ydb
	add.w	d5,d2
	rol.w	#1,d7
	bcc.b	.yds
	subq.l	#2,a1
	bra.b	.yds
.ydb	add.w	d3,d2
.yds	add.l	a2,a1
	dbf	d4,.ydec
	bra	.end
	; x major: SUL y up, AUL x down; with SING a pixel at the start and after each y step
.xmaj	btst	#3,d1
	beq.b	.xd
	move.w	#-ROW,a2
.xd	btst	#1,d1
	beq.b	.xall
	eor.w	d7,(a1)
	tst.w	d4
	beq	.end
	subq.w	#1,d4
	btst	#2,d1
	bne.b	.sdec
.sinc	tst.w	d2
	bmi.b	.sib
	add.w	d5,d2
	add.l	a2,a1
	ror.w	#1,d7
	bcc.b	.sip
	addq.l	#2,a1
.sip	eor.w	d7,(a1)
	dbf	d4,.sinc
	bra	.end
.sib	add.w	d3,d2
	ror.w	#1,d7
	bcc.b	.sin
	addq.l	#2,a1
.sin	dbf	d4,.sinc
	bra	.end
.sdec	tst.w	d2
	bmi.b	.sdb
	add.w	d5,d2
	add.l	a2,a1
	rol.w	#1,d7
	bcc.b	.sdp
	subq.l	#2,a1
.sdp	eor.w	d7,(a1)
	dbf	d4,.sdec
	bra	.end
.sdb	add.w	d3,d2
	rol.w	#1,d7
	bcc.b	.sdn
	subq.l	#2,a1
.sdn	dbf	d4,.sdec
	bra	.end
	; x major without SING (not used by the polygons): every pixel
.xall	btst	#2,d1
	bne.b	.adec
.ainc	eor.w	d7,(a1)
	tst.w	d2
	bmi.b	.aib
	add.w	d5,d2
	add.l	a2,a1
	bra.b	.ais
.aib	add.w	d3,d2
.ais	ror.w	#1,d7
	bcc.b	.ain
	addq.l	#2,a1
.ain	dbf	d4,.ainc
	bra	.end
.adec	eor.w	d7,(a1)
	tst.w	d2
	bmi.b	.adb
	add.w	d5,d2
	add.l	a2,a1
	bra.b	.ads
.adb	add.w	d3,d2
.ads	rol.w	#1,d7
	bcc.b	.adn
	subq.l	#2,a1
.adn	dbf	d4,.adec
.end	movem.l	(a7)+,d0-d7/a0-a2
	rts

; --- $24eb2: the fill, descending, inclusive (BLTCON1 $000a), in place ---
; < D2 the box's last word, D3.w the modulo, D7.w BLTSIZE  > D0 = 0 (as $24cd6)
rs_fill
	movem.l	d1-d7/a0-a2,-(a7)
	and.w	#-2,d3			; the blitter ignores a modulo's bit 0
	lea	rs_mod(pc),a0
	move.w	d3,(a0)
	move.w	d7,rs_size-rs_mod(a0)
	move.l	d2,rs_end-rs_mod(a0)
	tst.b	rs_defer-rs_mod(a0)	; rs_poly fills with its combines
	bne.b	.done
	bsr.b	rs_dofill
.done	movem.l	(a7)+,d1-d7/a0-a2
	moveq	#0,d0
	rts

; the fill of rs_end, rs_mod, rs_size
rs_dofill
	movem.l	d1-d7/a0-a2,-(a7)
	move.l	rs_end(pc),d2
	move.w	rs_mod(pc),d3
	move.l	d2,d0
	bsr	rs_wait_chip
	move.l	d2,a1
	move.l	rs_filltab(pc),a2
	bsr	rs_size_rows		; D6 rows - 1, D7 words - 1
	ext.l	d3
.row	move.w	d7,d5
	moveq	#0,d4			; carry, as a table offset (0 or 512)
.word	move.w	(a1),d0
	bne.b	.bits
	tst.w	d4
	beq.b	.next			; nothing, no carry: stays 0
	move.w	#-1,(a1)		; inside: all set
	bra.b	.next
.bits	moveq	#0,d1
	move.b	d0,d1
	add.w	d1,d1
	add.w	d4,d1
	move.w	(a2,d1.w),d1		; the low byte
	lsr.w	#8,d0
	move.w	d1,d4
	clr.b	d4
	add.w	d4,d4			; carry' * 512
	add.w	d0,d0
	add.w	d4,d0
	move.w	(a2,d0.w),d0		; the high byte
	move.w	d0,d4
	clr.b	d4
	add.w	d4,d4
	lsl.w	#8,d0
	move.b	d1,d0
	move.w	d0,(a1)
.next	subq.l	#2,a1
	dbf	d5,.word
	sub.l	d3,a1
	dbf	d6,.row
	movem.l	(a7)+,d1-d7/a0-a2
	rts

; < rs_size  > D6.w rows - 1, D7.w words - 1
rs_size_rows
	move.w	rs_size(pc),d6
	move.w	d6,d7
	lsr.w	#6,d6
	and.w	#1023,d6
	bne.b	.h
	move.w	#1024,d6
.h	subq.w	#1,d6
	and.w	#63,d7
	bne.b	.w
	moveq	#64,d7
.w	subq.w	#1,d7
	rts

; --- $24f70: a combine of the mask into a plane (from $24f46) ---
; < D1 the plane's word (B, D), D2 the mask's (A), descending over the box;
;   D4 bit 0: A xor B ($0d3c), else D3 bit 0: A or B ($0dfc), else B and not A ($0d0c)
; Where the mask is 0 the plane stays: only the mask's words are visited.
rs_comb
	movem.l	d0-d7/a0-a2,-(a7)
	moveq	#2,d5			; the kind: 2 xor, 1 or, 0 and not
	btst	#0,d4
	bne.b	.kind
	moveq	#0,d5
	btst	#0,d3
	beq.b	.kind
	moveq	#1,d5
.kind	move.w	d5,a2
	lea	rs_size(pc),a0
	move.w	d0,(a0)
	bsr	rs_bwait
	move.l	d1,a1
	move.l	d2,a0
	move.w	rs_mod(pc),d3
	ext.l	d3
	bsr	rs_size_rows
	move.w	a2,d2
	subq.w	#1,d2
	bmi.b	.crow
	beq.b	.orow
.xrow	move.w	d7,d5
.xword	move.w	(a0),d0
	beq.b	.xnext
	eor.w	d0,(a1)
.xnext	subq.l	#2,a0
	subq.l	#2,a1
	dbf	d5,.xword
	sub.l	d3,a0
	sub.l	d3,a1
	dbf	d6,.xrow
	bra	.end
.orow	move.w	d7,d5
.oword	move.w	(a0),d0
	beq.b	.onext
	or.w	d0,(a1)
.onext	subq.l	#2,a0
	subq.l	#2,a1
	dbf	d5,.oword
	sub.l	d3,a0
	sub.l	d3,a1
	dbf	d6,.orow
	bra	.end
.crow	move.w	d7,d5
.cword	move.w	(a0),d0
	beq.b	.cnext
	not.w	d0
	and.w	d0,(a1)
.cnext	subq.l	#2,a0
	subq.l	#2,a1
	dbf	d5,.cword
	sub.l	d3,a0
	sub.l	d3,a1
	dbf	d6,.crow
.end	movem.l	(a7)+,d0-d7/a0-a2
	rts

; --- $24a2a: a polygon, as the game's, with the fill, the combines and the clear in one
; pass over the box: per row the filled mask into rs_row (the mask cleared), then each
; plane's combine from it. The planes and kinds as $24a2a picks them, D3/D4 included.
rs_poly
	move.w	#$8400,$dff096		; BLTPRI, as the game's
	movem.l	a5-a6,-(a7)
	lea	rs_defer(pc),a0
	st	(a0)
	move.l	ra_24cd6(pc),a0
	jsr	(a0)
	lea	rs_defer(pc),a0		; (lea and Scc keep the flags)
	sf	(a0)
	bne	.out			; drawn otherwise, or nothing (BLTPRI stays, as the game's)
	move.l	ra_7a0(pc),a0
	tst.w	(a0)
	blt.b	.planes
	move.l	ra_7a4(pc),a1
	move.w	(a1),d5
	beq.b	.planes
	bsr	rs_dofill		; the copy kind: as the game's blits
	move.l	ra_24eec(pc),a0
	jsr	(a0)
	bsr	rs_clear
	bra	.done
.planes	; the planes and their kinds: bit k of $3a79f is the plane at 12 - 4k
	lea	rs_ops(pc),a3
	moveq	#0,d6			; planes drawn
	move.l	ra_79f(pc),a0
	move.b	(a0),d7
	move.l	ra_a0e(pc),a4
	move.l	ra_7a0(pc),a5
	move.l	ra_7a2(pc),a6
	moveq	#0,d5			; k
.plane	btst	d5,d7
	beq.b	.skip
	tst.w	d5
	bne.b	.notk0
	move.w	(a6),d4			; the first plane always loads the xor bits
.notk0	move.w	(a5),d3
	bge.b	.pat
	move.w	(a4),d3			; no pattern: the running bits, D4 kept
	bra.b	.kind
.pat	move.w	(a6),d4
	asr.w	d5,d3
	asr.w	d5,d4
.kind	lsr.w	(a4)
	moveq	#2,d0			; xor
	btst	#0,d4
	bne.b	.k
	moveq	#0,d0			; and not
	btst	#0,d3
	beq.b	.k
	moveq	#1,d0			; or
.k	move.l	ra_76e(pc),a0
	move.l	(a0),a0
	moveq	#12,d1
	move.w	d5,d2
	lsl.w	#2,d2
	sub.w	d2,d1
	move.l	(a0,d1.w),d1		; the plane
	sub.l	rs_mask(pc),d1		; its offset from the mask
	move.l	d1,(a3)+
	move.w	d0,(a3)+
	addq.w	#1,d6
	bra.b	.next
.skip	lsr.w	(a4)
.next	addq.w	#1,d5
	cmp.w	#4,d5
	bne.b	.plane
	bsr	rs_pass
.done	move.w	#$0400,$dff096		; BLTPRI off
.out	lea	$dff000,a0
	movem.l	(a7)+,a5-a6
	rts

; the fill of the box (rs_end, rs_mod, rs_size) and D6.w combines from rs_ops (offset
; from the mask, kind: 0 and not, 1 or, 2 xor, 3 the filled words written), row by row;
; the mask cleared
rs_pass
	IFD	SECT
	machine	mc68020
	SEC_IN	4
	machine	mc68000
	bsr.b	rs_pass0
	machine	mc68020
	SEC_OUT	4
	machine	mc68000
	rts
	ENDC
rs_pass0
	movem.l	d0-d7/a0-a6,-(a7)
	move.l	rs_end(pc),d0
	bsr	rs_wait_chip		; the mask in Chip RAM: not here, but as rs_fill
	tst.w	d6
	beq.b	.noplanes
	bsr	rs_bwait		; the planes: the blitter's earlier work done
.noplanes
	move.l	rs_end(pc),a0
	move.l	rs_filltab(pc),a2
	move.w	rs_mod(pc),d3
	ext.l	d3
	move.w	d6,a4			; planes
	bsr	rs_size_rows		; D6 rows - 1, D7 words - 1
.row	; the fill into rs_row (from its end), the mask cleared
	lea	rs_row+128(pc),a1
	move.l	a0,a5			; the row's last word
	move.w	d7,d5
	moveq	#0,d4
.fword	move.w	(a0),d0
	bne.b	.fbits
	tst.w	d4
	beq.b	.fzero
	moveq	#-1,d0
	move.w	d0,-(a1)
	subq.l	#2,a0
	dbf	d5,.fword
	bra.b	.comb
.fzero	clr.w	-(a1)
	subq.l	#2,a0
	dbf	d5,.fword
	bra.b	.comb
.fbits	clr.w	(a0)
	moveq	#0,d1
	move.b	d0,d1
	add.w	d1,d1
	add.w	d4,d1
	move.w	(a2,d1.w),d1
	lsr.w	#8,d0
	move.w	d1,d4
	clr.b	d4
	add.w	d4,d4
	add.w	d0,d0
	add.w	d4,d0
	move.w	(a2,d0.w),d0
	move.w	d0,d4
	clr.b	d4
	add.w	d4,d4
	lsl.w	#8,d0
	move.b	d1,d0
	move.w	d0,-(a1)
	subq.l	#2,a0
	dbf	d5,.fword
.comb	; each plane: the row's words where filled (A1 the row's first word in rs_row)
	move.w	a4,d2
	beq	.rnext
	lea	rs_ops(pc),a3
	subq.w	#1,d2
.cplane	move.l	(a3)+,a6
	add.l	a5,a6			; the plane's last word of the row
	move.w	(a3)+,d1
	lea	rs_row+128(pc),a1
	move.w	d7,d5
	subq.w	#1,d1
	bmi	.cand
	beq	.cor
	subq.w	#2,d1
	beq	.cset
; each kind in longs (the Chip bus is 32 bits): a word first when the row's end is not
; long aligned, then pairs, then a last word; a zero word leaves the plane as it is
.cxor	bsr	.calign
	bne.b	.cxl
	move.w	-(a1),d0
	subq.l	#2,a6
	beq.b	.cxl0
	eor.w	d0,(a6)
.cxl0	subq.w	#1,d5
.cxl	bsr	.cpairs
	bmi.b	.cxo
.cxp	move.l	-(a1),d0
	subq.l	#4,a6
	beq.b	.cxq
	eor.l	d0,(a6)
.cxq	dbf	d4,.cxp
.cxo	btst	#0,d5
	beq	.cpn
	move.w	-(a1),d0
	beq	.cpn
	eor.w	d0,-(a6)
	bra	.cpn
.cor	bsr	.calign
	bne.b	.col
	move.w	-(a1),d0
	subq.l	#2,a6
	beq.b	.col0
	or.w	d0,(a6)
.col0	subq.w	#1,d5
.col	bsr	.cpairs
	bmi.b	.coo
.cop	move.l	-(a1),d0
	subq.l	#4,a6
	beq.b	.coq
	cmp.l	#-1,d0
	beq.b	.cof
	or.l	d0,(a6)
	dbf	d4,.cop
	bra.b	.coo
.cof	move.l	d0,(a6)
.coq	dbf	d4,.cop
.coo	btst	#0,d5
	beq	.cpn
	move.w	-(a1),d0
	beq	.cpn
	or.w	d0,-(a6)
	bra	.cpn
.cand	bsr	.calign
	bne.b	.cal
	move.w	-(a1),d0
	subq.l	#2,a6
	not.w	d0
	and.w	d0,(a6)
	subq.w	#1,d5
.cal	bsr	.cpairs
	bmi.b	.cao
.cap	move.l	-(a1),d0
	subq.l	#4,a6
	beq.b	.caq
	not.l	d0
	beq.b	.caz
	and.l	d0,(a6)
	dbf	d4,.cap
	bra.b	.cao
.caz	move.l	d0,(a6)
.caq	dbf	d4,.cap
.cao	btst	#0,d5
	beq	.cpn
	move.w	-(a1),d0
	not.w	d0
	and.w	d0,-(a6)
	bra	.cpn
.cset	bsr	.calign
	bne.b	.csl
	move.w	-(a1),d0
	subq.l	#2,a6
	beq.b	.csl0
	move.w	d0,(a6)
.csl0	subq.w	#1,d5
.csl	bsr	.cpairs
	bmi.b	.cso
.csp	move.l	-(a1),d0
	subq.l	#4,a6
	beq.b	.csq
	tst.w	d0
	beq.b	.csh
	swap	d0
	tst.w	d0
	beq.b	.csl2
	swap	d0
	move.l	d0,(a6)
	dbf	d4,.csp
	bra.b	.cso
.csh	swap	d0			; the low word zero: the high word only
	move.w	d0,(a6)
	dbf	d4,.csp
	bra.b	.cso
.csl2	swap	d0			; the high word zero: the low word only
	move.w	d0,2(a6)
.csq	dbf	d4,.csp
.cso	btst	#0,d5
	beq	.cpn
	move.w	-(a1),d0
	beq	.cpn
	move.w	d0,-(a6)
	bra	.cpn
; < A6 the plane's last word of the row > A6 past it, NE when that is long aligned (D5
; the words - 1 as before; with EQ the caller does one word and takes it off D5)
.calign	addq.l	#2,a6
	move.w	a6,d4
	and.w	#2,d4
	eor.w	#2,d4
	rts
; < D5 the words left - 1 > D4 the pairs - 1 (MI: none), D5 bit 0 a last word
.cpairs	addq.w	#1,d5
	move.w	d5,d4
	lsr.w	#1,d4
	subq.w	#1,d4
	rts
.cpn	dbf	d2,.cplane
.rnext	sub.l	d3,a0
	dbf	d6,.row
	movem.l	(a7)+,d0-d7/a0-a6
	rts

; --- $2462e: a thin line ($2455e), one blit per plane of the colour: line mode without
; SING, BLTCON0 $bfa (the pixel set) or $b0a (cleared) by the plane's colour bit
; < D1.w BLTCON1, D2.w the error, D3.w BLTBMOD, D4.w BLTSIZE, D5.w BLTAMOD, D6.w BLTCON0's
;   ASH | $b00, D7 the first pixel's byte offset in a plane
; The line's words are walked once into rs_tlbuf (pixels of a word in a row merged), then
; set or cleared in each plane.
rs_tline
	move.w	d5,a3			; as the game's: A3 BLTAMOD, A1 the offset
	move.l	d7,a1
	movem.l	d1-d4/d6/a1/a3-a6,-(a7)
	move.l	rs_tlbuf(pc),a4
	move.l	a4,a5
	and.b	#$fe,d7			; the blitter ignores bit 0
	move.w	d6,d0
	rol.w	#4,d0
	and.w	#15,d0
	move.w	#$8000,d6
	lsr.w	d0,d6			; D6: the pixel
	moveq	#0,d0			; D0: this word's pixels
	lsr.w	#6,d4
	and.w	#1023,d4
	bne.b	.h
	move.w	#1024,d4
.h	subq.w	#1,d4
	move.w	#ROW,a6
	btst	#4,d1
	bne	.xmaj
	; y major: AUL y up, SUL x down; a word a pixel
	btst	#2,d1
	beq.b	.yd
	move.w	#-ROW,a6
.yd	btst	#3,d1
	bne.b	.ydec
.yinc	move.w	d7,(a4)+
	move.w	d6,(a4)+
	tst.w	d2
	bmi.b	.yib
	add.w	d5,d2
	ror.w	#1,d6
	bcc.b	.yis
	addq.w	#2,d7
	bra.b	.yis
.yib	add.w	d3,d2
.yis	add.w	a6,d7
	dbf	d4,.yinc
	bra	.walked
.ydec	move.w	d7,(a4)+
	move.w	d6,(a4)+
	tst.w	d2
	bmi.b	.ydb
	add.w	d5,d2
	rol.w	#1,d6
	bcc.b	.yds
	subq.w	#2,d7
	bra.b	.yds
.ydb	add.w	d3,d2
.yds	add.w	a6,d7
	dbf	d4,.ydec
	bra	.walked
	; x major: SUL y up, AUL x down; a word's pixels gathered until the word or row changes
.xmaj	btst	#3,d1
	beq.b	.xd
	move.w	#-ROW,a6
.xd	btst	#2,d1
	bne.b	.xdec
.xinc	or.w	d6,d0
	tst.w	d2
	bmi.b	.xib
	add.w	d5,d2
	move.w	d7,(a4)+		; a row step: this word done
	move.w	d0,(a4)+
	moveq	#0,d0
	add.w	a6,d7
	bra.b	.xis
.xib	add.w	d3,d2
.xis	ror.w	#1,d6
	bcc.b	.xin
	tst.w	d0
	beq.b	.xnw
	move.w	d7,(a4)+		; the next word
	move.w	d0,(a4)+
	moveq	#0,d0
.xnw	addq.w	#2,d7
.xin	dbf	d4,.xinc
	bra.b	.xend
.xdec	or.w	d6,d0
	tst.w	d2
	bmi.b	.xdb
	add.w	d5,d2
	move.w	d7,(a4)+
	move.w	d0,(a4)+
	moveq	#0,d0
	add.w	a6,d7
	bra.b	.xds
.xdb	add.w	d3,d2
.xds	rol.w	#1,d6
	bcc.b	.xdn
	tst.w	d0
	beq.b	.xdw
	move.w	d7,(a4)+
	move.w	d0,(a4)+
	moveq	#0,d0
.xdw	subq.w	#2,d7
.xdn	dbf	d4,.xdec
.xend	tst.w	d0
	beq.b	.walked
	move.w	d7,(a4)+
	move.w	d0,(a4)+
.walked	; each plane of the colour: bit k the plane at 12 - 4k, set where $3a7a1's bit k
	; (no pattern: $3aa0f's) is set, else cleared
	move.l	a4,d3			; the list's end
	move.l	ra_76e(pc),a2
	move.l	(a2),a2
	move.l	ra_79f(pc),a0
	move.b	(a0),d1
	move.l	ra_7a0(pc),a0
	move.l	ra_a0e(pc),a3
	addq.l	#1,a3			; $3aa0f
	tst.w	(a0)
	blt.b	.bits
	lea	1(a0),a3		; $3a7a1
.bits	move.b	(a3),d2
	moveq	#0,d4			; k
	bsr	rs_bwait
.plane	btst	d4,d1
	beq.b	.pnext
	moveq	#12,d0
	move.w	d4,d6
	lsl.w	#2,d6
	sub.w	d6,d0
	move.l	(a2,d0.w),a6		; the plane
	move.l	a5,a4
	btst	d4,d2
	beq.b	.clr
.set	move.w	(a4)+,d0
	move.w	(a4)+,d6
	or.w	d6,(a6,d0.w)
	cmp.l	d3,a4
	blo.b	.set
	bra.b	.pnext
.clr	move.w	(a4)+,d0
	move.w	(a4)+,d6
	not.w	d6
	and.w	d6,(a6,d0.w)
	cmp.l	d3,a4
	blo.b	.clr
.pnext	addq.w	#1,d4
	cmp.w	#4,d4
	bne.b	.plane
	movem.l	(a7)+,d1-d4/d6/a1/a3-a6
	moveq	#-1,d0
	lea	$dff000,a0
	move.l	ra_76e(pc),a2
	move.l	(a2),a2
	rts

; --- $2486c: the view's background, rows 1 to $3aa3c of each plane: plane 0 clear, 1 set,
; 2 set with $3a953 (else clear), 3 clear; then the ground ($249be-$249ec).
rs_back
	machine	mc68020
	SEC_IN	3
	machine	mc68000
	bsr	rs_shbegin
	bsr	rs_bwait
	move.l	ra_76e(pc),a2
	move.l	(a2),a2			; A2: the planes, as the game's at $249be
	move.l	ra_aa3c(pc),a0
	move.w	(a0),d1			; rows
	ble.b	.go
	moveq	#0,d0
	bsr	.plane			; plane 0
	moveq	#-1,d0
	bsr	.plane			; plane 1
	moveq	#0,d0
	move.l	ra_953(pc),a0
	tst.b	(a0)
	beq.b	.p2
	moveq	#-1,d0
.p2	bsr	.plane
	moveq	#0,d0
	bsr.b	.plane			; plane 3
	sub.w	#16,a2
.go	; the ground ($249be-$249ec): its lines and fill into the mask instead of plane 3,
	; then plane 3 written with the filled words (rows 1 up were just cleared; row 0 is
	; never drawn), and with $3a953 plane 2 cleared under them
	move.l	ra_22e5a(pc),a0
	jsr	(a0)
	bne.b	.skip
	lea	rs_defer(pc),a0
	st	(a0)
	move.l	ra_24cd6(pc),a0
	jsr	(a0)
	lea	rs_defer(pc),a0
	sf	(a0)
	bne.b	.skip
	move.l	ra_76e(pc),a2
	move.l	(a2),a2
	lea	rs_ops(pc),a3
	move.l	12(a2),d0
	sub.l	rs_mask(pc),d0
	move.l	d0,(a3)+
	move.w	#3,(a3)+
	moveq	#1,d6
	move.l	ra_953(pc),a0
	tst.b	(a0)
	beq.b	.one
	move.l	8(a2),d0
	sub.l	rs_mask(pc),d0
	move.l	d0,(a3)+
	clr.w	(a3)+
	moveq	#2,d6
.one	bsr	rs_pass
.skip
	machine	mc68020
	SEC_OUT	3
	machine	mc68000
	lea	$dff000,a0
	move.l	ra_249f2(pc),-(a7)
	rts
; D0 the long, D1.w rows, A2 the plane's pointer (advanced)
.plane	movem.l	d1-d7/a1/a3-a6,-(a7)
	move.l	(a2)+,a1
	move.w	d1,d7
	mulu.w	#ROW,d7
	lea	ROW(a1,d7.l),a1		; past the last row
	move.l	d0,d2
	move.l	d0,d3
	move.l	d0,d4
	move.l	d0,d5
	move.l	d0,d6
	move.l	d0,a3
	move.l	d0,a4
	move.l	d0,a5
	move.l	d0,a6
	subq.w	#1,d1
.row	movem.l	d0/d2-d6/a3-a6,-(a1)	; 40 bytes
	dbf	d1,.row
	movem.l	(a7)+,d1-d7/a1/a3-a6
	rts

; --- $23db0: a disc ($23cb2), its rows from the span table, each row one blit per plane:
; BLTCON0 $3fa (A or C) where the colour's bit is set, else $30a (C and not A), A the
; constant $ffff under the first and last word masks, D = C, the planes 8000 bytes apart.
; The masks and the width are worked out as the game's, from its own tables.
; < A1 the row in the first plane, A4 the span table, D4/D6 its counts, A6 the frame
;   (-6: x offset)
rs_disc
	machine	mc68020
	SEC_IN	8
	machine	mc68000
	bsr	rs_bwait
	movem.l	d2-d3/a3,-(a7)
	move.l	ra_aa0c(pc),a3
	move.w	(a3),a3			; A3: the colour
.row	move.w	(a4),d0
	add.w	-6(a6),d0
	bge.b	.x0
	clr.w	d0
.x0	move.w	2(a4),d7
	add.w	-6(a6),d7
	cmp.w	#320,d7
	blt.b	.x1
	move.w	#319,d7
.x1	sub.w	d0,d7
	move.w	d0,d1
	and.w	#15,d0
	and.w	#-16,d1
	asr.w	#3,d1
	lea	(a1,d1.w),a0
	move.w	d7,d1
	move.w	d0,d7
	neg.w	d0
	add.w	#16,d0
	cmp.w	d1,d0
	ble.b	.f
	move.w	d1,d0
	addq.w	#1,d0
.f	sub.w	d0,d1
	add.w	d0,d0
	move.l	ra_23e2e(pc),a2
	move.w	(a2,d0.w),d2
	ror.w	d7,d2			; D2: the first word's mask
	moveq	#1,d5			; D5: the words
	cmp.w	#15,d1
	blt.b	.m
	move.w	d1,d0
	addq.w	#1,d0
	and.w	#-16,d0
	sub.w	d0,d1
	asr.w	#4,d0
	add.w	d0,d5
.m	moveq	#-1,d3			; D3: the last word's mask
	tst.w	d1
	blt.b	.l
	addq.w	#1,d5
	add.w	d1,d1
	move.l	ra_23e76(pc),a2
	move.w	(a2,d1.w),d3
.l	and.w	#63,d5
	bne.b	.w
	moveq	#64,d5
.w	move.w	a3,d1
	moveq	#3,d7
.plane	move.l	a0,a2
	cmp.w	#1,d5
	bne.b	.many
	move.w	d2,d0
	and.w	d3,d0
	lsr.w	#1,d1
	bcc.b	.c1
	or.w	d0,(a2)
	bra.b	.pn
.c1	not.w	d0
	and.w	d0,(a2)
	bra.b	.pn
.many	move.w	d5,d0
	subq.w	#3,d0			; the words between, - 1
	lsr.w	#1,d1
	bcc.b	.clr
	or.w	d2,(a2)+
	tst.w	d0
	bmi.b	.s2
.s1	move.w	#-1,(a2)+
	dbf	d0,.s1
.s2	or.w	d3,(a2)
	bra.b	.pn
.clr	not.w	d2
	not.w	d3
	and.w	d2,(a2)+
	tst.w	d0
	bmi.b	.c3
.c2	clr.w	(a2)+
	dbf	d0,.c2
.c3	and.w	d3,(a2)
	not.w	d2
	not.w	d3
.pn	lea	8000(a0),a0
	dbf	d7,.plane
	lea	ROW(a1),a1
	tst.w	d4
	blt.b	.e
	addq.w	#4,a4
	subq.w	#1,d4
	bge	.row
.e	subq.w	#4,a4
	subq.w	#1,d6
	bge	.row
	movem.l	(a7)+,d2-d3/a3
	machine	mc68020
	SEC_OUT	8
	machine	mc68000
	move.l	ra_23f6a(pc),-(a7)
	rts

; --- the 3D view in Fast RAM: from the background (the start of $22e38's drawing) to the
; end of the object passes ($1274, bl_frame's .noobj) the planes drawn ($3a76e) are
; shadow planes in Fast RAM, laid out as the real ones (each plane's offset from the
; first kept: the disc code steps 8000 bytes a plane), then rows 1 to $3aa3c (those the
; background clears) are copied to the real planes and the list is put back. Everything
; drawn in between takes its planes from $3a76e and is the CPU's (pl_raster).
rs_shbegin
	IFD	NOSHADOW
	rts
	ENDC
	movem.l	d0-d2/a0-a2,-(a7)
	lea	rs_shon(pc),a2
	tst.b	(a2)
	bne.b	.out
	move.l	ra_76e(pc),a0
	move.l	(a0),a1			; the back buffer's planes
	move.l	12(a1),d1		; the first plane
	lea	rs_shlist(pc),a2
	moveq	#3,d2
.l	move.l	(a1)+,d0
	sub.l	d1,d0
	cmp.l	#3*PLANE,d0
	bhi.b	.out			; not laid out as expected: no shadow
	add.l	rs_shadow(pc),d0
	move.l	d0,(a2)+
	dbf	d2,.l
	lea	rs_shreal(pc),a2
	move.l	(a0),(a2)
	lea	rs_shlist(pc),a2
	move.l	a2,(a0)
	lea	rs_shon(pc),a2
	st	(a2)
.out	movem.l	(a7)+,d0-d2/a0-a2
	rts

; at $1274: move.w #$c0,$3ab8c (the stage marker) replaced
rs_shend_1274
	bsr.b	rs_shpause
	move.l	a0,-(a7)
	move.l	ra_ab8c(pc),a0
	move.w	#$c0,(a0)
	move.l	(a7)+,a0
	rts

; the object passes done: the real planes back for the panel's instruments (their blits),
; the shadow kept for what still draws into the view (rs_ins), until rs_flush
rs_shpause
	move.l	a0,-(a7)
	lea	rs_shon(pc),a0
	tst.b	(a0)
	beq.b	.out
	move.l	ra_76e(pc),a0
	move.l	rs_shreal(pc),(a0)
.out	move.l	(a7)+,a0
	rts

; > A0 a routine that draws into the view, called with the shadow's planes while the frame
; is in the shadow (the HUD, the dashboard's top, the ground objects, the message text)
rs_ins
	move.l	a1,-(a7)
	lea	rs_shon(pc),a1
	tst.b	(a1)
	bne.b	.sh
	move.l	(a7)+,a1
	jmp	(a0)
.sh	move.l	ra_76e(pc),a1
	pea	rs_shlist(pc)
	move.l	(a7)+,(a1)
	move.l	(a7)+,a1
	jsr	(a0)
	move.l	a1,-(a7)
	move.l	ra_76e(pc),a1
	move.l	rs_shreal(pc),(a1)
	move.l	(a7)+,a1
	rts

; the frame's calls of those ($1124's jsr abs.l)
rs_c2548a
	move.l	ra_2548a(pc),a0
	bra.b	rs_ins
rs_c27d78
	move.l	ra_27d78(pc),a0
	bra.b	rs_ins
rs_c1fc58
	move.l	ra_1fc58(pc),a0
	bra.b	rs_ins
rs_c1fab6
	move.l	ra_1fab6(pc),a0
	bra.b	rs_ins
rs_c277b2
	move.l	ra_277b2(pc),a0
	bsr.b	rs_ins
	bra	rs_flush		; the frame's last drawing: the shadow to the planes

; $25a2a: $2597e's blit per plane (only the dashboard's top, $2548a, uses it): D = B | C & ~A,
; no shift, A and B modulo D5+1-A5, C and D D5. Into the shadow by the CPU
rs_ckblit
	move.l	d1,-(a7)
	move.l	d4,d1
	sub.l	rs_shadow(pc),d1
	cmp.l	#SH_BYTES,d1
	movem.l	(a7)+,d1
	blo.b	.cpu
	move.w	d2,64(a0)
	move.l	d0,80(a0)
	move.l	d3,76(a0)
	move.l	d4,72(a0)
	move.l	d4,84(a0)
	move.w	d6,88(a0)
	rts
.cpu	movem.l	d0-d7/a0-a3,-(a7)
	move.l	d0,a0			; A
	move.l	d3,a1			; B
	move.l	d4,a2			; C, D
	move.w	d5,d3
	and.w	#-2,d3
	move.w	a5,d1
	sub.w	d1,d5
	addq.w	#1,d5
	and.w	#-2,d5			; A, B modulo
	ext.l	d3
	ext.l	d5
	move.w	d6,d7
	lsr.w	#6,d7
	subq.w	#1,d7			; rows - 1
	and.w	#63,d6
	subq.w	#1,d6			; words - 1
	bmi.b	.x
	move.w	d6,d1			; the sources' bytes: rows * (words * 2 + modulo)
	addq.w	#1,d1
	add.w	d1,d1
	add.w	d5,d1
	move.w	d7,d0
	addq.w	#1,d0
	mulu.w	d0,d1
	bsr	rs_cached		; A
	exg	a0,a1
	bsr	rs_cached		; B
	exg	a0,a1
.row	move.w	d6,d4
.w	move.w	(a0)+,d0
	not.w	d0
	and.w	(a2),d0
	or.w	(a1)+,d0
	move.w	d0,(a2)+
	dbf	d4,.w
	add.l	d5,a0
	add.l	d5,a1
	add.l	d3,a2
	dbf	d7,.row
.x	movem.l	(a7)+,d0-d7/a0-a3
	rts

; $259dc, $25a24: $2597e's jsr WaitBlit before a plane's blit; none when the plane is
; the shadow's (the panel's blits before it may still run)
rs_ckwait
	move.l	d1,-(a7)
	move.l	d4,d1
	sub.l	rs_shadow(pc),d1
	cmp.l	#SH_BYTES,d1
	movem.l	(a7)+,d1
	blo.b	.no
	move.l	ra_48f20(pc),-(a7)
.no	rts

; $259dc: $2597e's first jsr WaitBlit, before it sets BLTCON1, the masks and the modulos
; ($259e2-$25a0a). When the planes are the shadow's, the panel's blits before it may still
; run, so none of those registers may change: only D5 as they leave it (C and D modulo), and
; on at $25a0e. Otherwise the wait, and on at $259e2.
rs_ckhead
	move.l	d1,-(a7)
	move.l	d4,d1			; the first plane's C and D
	sub.l	rs_shadow(pc),d1
	cmp.l	#SH_BYTES,d1
	movem.l	(a7)+,d1
	blo.b	.sh
	move.l	ra_48f20(pc),-(a7)
	rts
.sh	swap	d2
	sub.w	d2,d5
	swap	d2
	subq.w	#1,d5
	add.w	a5,d5
	add.l	#$25a0e-$259e2,(a7)
	rts

; > A0 a source in Chip RAM, D1.l its bytes; < A0 the same bytes in Fast RAM (rs_ckblit's
; sources, the dashboard's image and mask: read once a flight, rs_cinval when it ends),
; or A0 unchanged when the cache is full
rs_cached
	movem.l	d0/d2/a1-a2,-(a7)
	lea	rs_ckeys(pc),a1
	move.w	rs_ccount(pc),d2
	bra.b	.next
.find	cmp.l	(a1),a0
	bne.b	.skip
	cmp.l	4(a1),d1
	bne.b	.skip
	move.l	8(a1),a0
	bra.b	.out
.skip	lea	12(a1),a1
.next	dbf	d2,.find
	lea	rs_ccount(pc),a2	; A1: the next free key
	cmp.w	#CK_KEYS,(a2)
	bhs.b	.out
	moveq	#0,d0
	move.w	rs_cnext(pc),d0
	move.l	d0,d2
	add.l	d1,d2
	cmp.l	#CK_BYTES,d2
	bhi.b	.out
	addq.w	#1,(a2)
	addq.l	#1,d2
	and.w	#-2,d2
	move.w	d2,rs_cnext-rs_ccount(a2)
	move.l	rs_cache(pc),a2
	add.l	d0,a2
	move.l	a0,(a1)+
	move.l	d1,(a1)+
	move.l	a2,(a1)
	move.l	d1,d0
.copy	move.b	(a0)+,(a2)+
	subq.l	#1,d0
	bne.b	.copy
	move.l	(a1),a0
.out	movem.l	(a7)+,d0/d2/a1-a2
	rts

; leaving flight: the cached sources are read again
rs_cinval
	move.l	a0,-(a7)
	lea	rs_ccount(pc),a0
	clr.w	(a0)
	clr.w	rs_cnext-rs_ccount(a0)
	clr.w	rs_mvalid-rs_ccount(a0)
	move.l	(a7)+,a0
	rts

; at the swap (tick_clock) and an in-between frame's publication: the frame drawn into the
; shadow goes to its planes, rows 1 to $3aa3c. The mirror of the buffer (what those rows
; of its planes hold, from the last frame drawn into them) gives the longs that changed,
; and only those are written; without a valid mirror the rows are copied whole. A frame
; drawn straight into the planes (no shadow) makes both mirrors invalid.
; at a publication (tick_clock, bl_frame): a frame not drawn into the shadow (drawn
; straight into the planes) leaves both mirrors invalid
rs_swapchk
	bsr	rs_flush
	move.l	a0,-(a7)
	lea	rs_flushed(pc),a0
	tst.b	(a0)
	bne.b	.ok
	clr.w	rs_mvalid-rs_flushed(a0)
.ok	sf	(a0)
	move.l	(a7)+,a0
	rts

rs_flush
	movem.l	d0-d7/a0-a4,-(a7)
	lea	rs_shon(pc),a0
	tst.b	(a0)
	beq	.out
	sf	(a0)
	st	rs_flushed-rs_shon(a0)
	IFD	SECT
	machine	mc68020
	SEC_IN	9
	machine	mc68000
	ENDC
	move.l	ra_76e(pc),a0
	move.l	rs_shreal(pc),a1
	move.l	a1,(a0)			; the real planes back
	bsr	rs_bwait
	moveq	#0,d6			; the buffer
	lea	-$48+16(a0),a2		; $3a736
	cmp.l	a2,a1
	bne.b	.b0
	moveq	#1,d6
.b0	move.l	ra_aa3c(pc),a0
	move.w	(a0),d7			; rows
	ble	.done
	move.l	12(a1),d5		; the first plane
	move.l	rs_mirror(pc),a4
	move.l	d6,d0
	mulu.w	#SH_BYTES,d0
	add.l	d0,a4			; the buffer's mirror
	sub.l	rs_shadow(pc),a4	; mirror - shadow
	move.l	d5,a3
	sub.l	rs_shadow(pc),a3	; planes - shadow
	lea	rs_mvalid(pc),a0
	lea	rs_mrows(pc),a2
	add.w	d6,a2
	add.w	d6,a2
	lea	rs_mplane(pc),a1
	move.w	d6,d0
	lsl.w	#2,d0
	add.w	d0,a1
	tst.b	(a0,d6.w)
	beq.b	.full
	cmp.w	(a2),d7
	bne.b	.full
	cmp.l	(a1),d5
	beq.b	.diff
.full	st	(a0,d6.w)
	move.w	d7,(a2)
	move.l	d5,(a1)
	subq.w	#1,d7
	lea	rs_shlist(pc),a2
	moveq	#3,d6
.fp	move.l	(a2)+,a0
	lea	ROW(a0),a0		; from row 1
	lea	(a0,a3.l),a1		; the plane
	move.w	d7,d5
.fr	movem.l	(a0)+,d0-d4
	movem.l	d0-d4,(a1)
	movem.l	d0-d4,-20(a0,a4.l)
	movem.l	(a0)+,d0-d4
	movem.l	d0-d4,20(a1)
	movem.l	d0-d4,-20(a0,a4.l)
	lea	ROW(a1),a1
	dbf	d5,.fr
	dbf	d6,.fp
	bra	.done
.diff	subq.w	#1,d7
	lea	rs_shlist(pc),a2
	moveq	#3,d6
.dp	move.l	(a2)+,a0
	lea	ROW(a0),a0
	lea	(a0,a4.l),a1		; the mirror
	move.w	d7,d5
.dr
	REPT	ROW/4
	cmpm.l	(a0)+,(a1)+
	beq.b	*+14
	move.l	-4(a0),d0
	move.l	d0,-4(a1)
	move.l	d0,-4(a0,a3.l)
	ENDR
	dbf	d5,.dr
	dbf	d6,.dp
.done
	IFD	SECT
	machine	mc68020
	SEC_OUT	9
	machine	mc68000
	ENDC
.out	movem.l	(a7)+,d0-d7/a0-a4
	rts

; --- $24f92: the mask's box cleared ($0d0c, A = B = D = the mask) ---
rs_clear
	movem.l	d1-d7/a0-a1,-(a7)
	move.l	ra_aa26(pc),a0
	lea	rs_size(pc),a1
	move.w	(a0),(a1)
	move.l	ra_aa18(pc),a0
	move.l	(a0),d0
	bsr	rs_wait_chip
	move.l	d0,a1
	move.w	rs_mod(pc),d3
	ext.l	d3
	bsr	rs_size_rows
.row	move.w	d7,d5
.word	clr.w	(a1)
	subq.l	#2,a1
	dbf	d5,.word
	sub.l	d3,a1
	dbf	d6,.row
	movem.l	(a7)+,d1-d7/a0-a1
	rts

; --- $24f18: $0fca, A the mask, B plane 0, C = D plane 1: D = A ? B : C ---
; < D0.w BLTSIZE, D1 the mask's last word, D2 plane 1's, D3 plane 0's
rs_copy
	movem.l	d1-d7/a0-a4,-(a7)
	lea	rs_size(pc),a0
	move.w	d0,(a0)
	bsr	rs_bwait
	move.l	d1,a0			; A
	move.l	d3,a2			; B
	move.l	d2,a1			; D
	move.l	d2,a3			; C: from D, with the BLTCMOD the last blit left
	move.w	rs_cmod(pc),a4
	move.w	rs_mod(pc),d3
	ext.l	d3
	bsr	rs_size_rows
.row	move.w	d7,d5
.word	move.w	(a0),d0
	move.w	(a3),d2
	move.w	d2,d1
	tst.w	d0
	beq.b	.put
	move.w	(a2),d1
	eor.w	d2,d1
	and.w	d0,d1
	eor.w	d2,d1
.put	move.w	d1,(a1)
	subq.l	#2,a0
	subq.l	#2,a1
	subq.l	#2,a2
	subq.l	#2,a3
	dbf	d5,.word
	sub.l	d3,a0
	sub.l	d3,a1
	sub.l	d3,a2
	sub.l	a4,a3
	dbf	d6,.row
	movem.l	(a7)+,d1-d7/a0-a4
	rts

; --- $25048: $24fda's combine with a pattern on C ---
; < D0.w BLTSIZE, D1 the plane's word (B, D), D2 the mask's (A), D5 the pattern's (C),
;   D4.w C's modulo; D3 bit 0: B or (A and C) ($0fec), else B and not (A and C) ($0f4c)
rs_dither
	movem.l	d1-d7/a0-a3,-(a7)
	lea	rs_size(pc),a0
	move.w	d0,(a0)
	and.w	#-2,d4
	lea	rs_cmod(pc),a0
	move.w	d4,(a0)
	bsr	rs_bwait
	move.l	d1,a1
	move.l	d2,a0
	move.l	d5,a2
	move.w	d4,a3			; C's modulo, sign extended
	move.w	d3,d2
	move.w	rs_mod(pc),d3
	ext.l	d3
	bsr	rs_size_rows
.row	move.w	d7,d5
.word	move.w	(a0),d0
	and.w	(a2),d0
	beq.b	.next
	btst	#0,d2
	beq.b	.clr
	or.w	d0,(a1)
	bra.b	.next
.clr	not.w	d0
	and.w	d0,(a1)
.next	subq.l	#2,a0
	subq.l	#2,a1
	subq.l	#2,a2
	dbf	d5,.word
	sub.l	d3,a0
	sub.l	d3,a1
	sub.l	a3,a2
	dbf	d6,.row
	movem.l	(a7)+,d1-d7/a0-a3
	rts

rs_end		dc.l	0		; the fill's box: its last word
rs_defer	dc.b	0		; set: rs_fill leaves the fill to rs_poly
	even
rs_ops		ds.w	4*3		; rs_poly: per plane drawn, the offset from the mask (long), the kind
rs_row		ds.w	64		; rs_poly: a row of the filled mask
rs_mask		dc.l	0
rs_mask_end	dc.l	0
rs_filltab	dc.l	0
rs_tlbuf	dc.l	0
rs_shadow	dc.l	0		; the shadow planes
rs_shreal	dc.l	0		; the real list while the shadow is on
rs_shlist	dc.l	0,0,0,0		; the shadow's list
rs_shon		dc.b	0,0		; set: the frame is drawn into the shadow (rs_shbegin to rs_flush)
rs_mirror	dc.l	0		; the buffers' mirrors, SH_BYTES each
rs_cache	dc.l	0		; rs_cached's copies, CK_BYTES
rs_ckeys	ds.b	CK_KEYS*12	; per copy: the source, its bytes, the copy
rs_ccount	dc.w	0		; the copies
rs_cnext	dc.w	0		; the next copy's offset
rs_mplane	dc.l	0,0		; a mirror's buffer: its first plane
rs_mrows	dc.w	0,0		; its rows
rs_mvalid	dc.b	0,0		; set: the mirror holds its buffer's rows
rs_flushed	dc.b	0,0		; set: a frame went from the shadow to the planes since the last publication
rs_mod		dc.w	0		; the fill's modulo, the combines' too
rs_size		dc.w	0		; the fill's BLTSIZE, the box
rs_cmod		dc.w	ROW		; BLTCMOD as the polygons' blits last set it

rs_addrs
ra_maskp	dc.l	$3a79a
ra_aa18		dc.l	$3aa18
ra_aa26		dc.l	$3aa26
ra_79f		dc.l	$3a79f		; the colour's planes
ra_7a0		dc.l	$3a7a0		; its pattern bits, negative: none
ra_7a2		dc.l	$3a7a2		; its xor bits
ra_7a4		dc.l	$3a7a4		; the copy kind
ra_a0e		dc.l	$3aa0e		; the bits when no pattern
ra_76e		dc.l	$3a76e		; the planes drawn
ra_aa20		dc.l	$3aa20		; the box's last word, from a plane's start
ra_24cd6	dc.l	$24cd6		; lines and fill
ra_24eec	dc.l	$24eec		; the copy kind's blit
ra_aa3c		dc.l	$3aa3c		; the view's rows
ra_953		dc.l	$3a953		; plane 2 set in the background
ra_249f2	dc.l	$249f2		; after the ground
ra_22e5a	dc.l	$22e5a		; the ground's polygon
ra_aa0c		dc.l	$3aa0c		; a disc's colour
ra_23e2e	dc.l	$23e2e		; its first word's masks by pixels
ra_23e76	dc.l	$23e76		; its last word's masks by pixels - 1
ra_23f6a	dc.l	$23f6a		; its end (unlk, rts)
ra_ab8c		dc.l	$3ab8c		; the frame's stage marker
ra_2548a	dc.l	$2548a		; the dashboard's top over the view
ra_48f20	dc.l	$48f20		; graphics.WaitBlit's stub
ra_27d78	dc.l	$27d78		; the HUD
ra_1fc58	dc.l	$1fc58
ra_1fab6	dc.l	$1fab6		; the fixed ground objects
ra_277b2	dc.l	$277b2		; the message text
rs_addrs_end
