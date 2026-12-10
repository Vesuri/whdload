;*---------------------------------------------------------------------------
; Program:	Damocles.s
; Contents:	Slave for "Mercenary 2 - Damocles" (c) 1990 Novagen
; Author:	Graham, Vesuri
; History:	26.11.99 - v1.3 (Graham; src/original/ rebuilds it)
;		30.11.26 - performance version: a WHDLoad 17 header with the
;		           Enhanced framerate option (Custom5), Custom1 feature
;		           bits as Mercenary 3's, the optional ExpMem block;
;		           cache-safe self-modifying code on the 68040/060 and
;		           the CPU-timed delay timed by the beam (both always on)
; Requires:	WHDLoad 17+
;---------------------------------------------------------------------------*

		INCLUDE	whdload.i
		INCLUDE	hardware/custom.i
		INCLUDE	hardware/intbits.i
		INCLUDE	hardware/dmabits.i

SAVESIZE	= $1cd8				;one saved game
STACKSIZE	= $1000				;bit 2: the supervisor stack
HOTSIZE		= $1000				;bit 5: the hot code, 2,710 bytes
TABLESIZE	= $6104				;bit 6: the lookup tables $60000..$66103
TABLEMEM	= $7000				;page rounded
RESTOREMEM	= $6000				;bits 4/14: _restore_ranges, 24,488 bytes
RENDERMEM	= $d000				;bits 9/17: the renderer's copies (F2's $C70A)
STAGEMEM	= $18000			;bit 10: the 32 KB view, its low word $8000 (S4);
; reserved already: on a 1 MB A500 a request that only just fits starves WHDLoad (its Resload
; overlay: 84 KB boots, 136 KB does not), one that does not fit gets no ExpMem and boots
OBJECTMEM	= $3000				;bit 11: 256 pose histories (40 bytes each), page rounded
OBJECTSAVE	= 256*40			;then live positions replaced for the depth sort
OBJECTSAVES	= (OBJECTMEM-OBJECTSAVE)/14
EXPSIZE		= STACKSIZE+HOTSIZE+TABLEMEM+RESTOREMEM+RENDERMEM+STAGEMEM+OBJECTMEM ;ws_ExpMem, whole 4 KB pages
DELAYLINES	= 14063				;45 PAL fields: $50A24 on the A500
; Custom1 bits (Mercenary 3's numbers, docs/plan.md "Bits"). FIXES are on in both
; settings; Custom5 (Enhanced framerate) selects ACCEPTED.
FIXES		= 1<<15
ACCEPTED	= 1<<1|1<<2|1<<3|1<<4|1<<5|1<<6|1<<7|1<<8|1<<9|1<<10|1<<11|1<<12|1<<14|1<<15|1<<17|1<<18|1<<19|1<<24

;======================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	17			;ws_Version
		dc.w	WHDLF_Disk|WHDLF_NoError	;ws_flags
		dc.l	$80000			;ws_BaseMemSize
		dc.l	0			;ws_ExecInstall
		dc.w	_Start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$41			;ws_keyexit = Backspace
_expmem		dc.l	-EXPSIZE		;ws_ExpMem, optional
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info
		dc.w	0			;ws_kickname
		dc.l	0			;ws_kicksize
		dc.w	0			;ws_kickcrc
		dc.w	_config-_base		;ws_config

;============================================================================

_name		dc.b	"Mercenary 2 - Damocles",0
_copy		dc.b	"1990 Novagen",0
_info		dc.b	"fixed by Graham, Vesuri",10
		dc.b	"Version 2.0b (30.11.2026)",10
		dc.b	"enhanced framerate edition"
	IFD VERIFY
		dc.b	" (VERIFY)"
	ENDC
		dc.b	0
_config		dc.b	"C5:B:Enhanced framerate",0
		EVEN

;======================================================================
_Start						;A0 = resident loader
;======================================================================

		lea	($1800).w,sp
		move.l	sp,usp
		lea	_resload(pc),a1
		move.l	a0,(a1)
		movea.l	a0,a2
		lea	_tags(pc),a0
		jsr	(resload_Control,a2)

	;release: the fixes, or every accepted bit with Custom5; VERIFY: Custom1 as given
		lea	_custom1(pc),a0
	IFND VERIFY
		move.l	#FIXES,(a0)
	ENDC
		tst.l	_enhanced-_custom1(a0)
		beq.s	.features
		move.l	#ACCEPTED,(a0)
.features

	;title picture: disk offset 0, $7d80 bytes to $4000
		lea	($4000).w,a0
		moveq	#0,d0
		move.l	#$7d80,d1
		bsr.w	_DiskLoad

		lea	_Int68(pc),a0
		move.l	a0,($68).w
		move.b	#$7f,$bfed01
		tst.b	$bfed01
		move.w	#INTF_SETCLR|INTF_INTEN|INTF_PORTS,$dff09a
		move.b	#$88,$bfed01

	;four interleaved planes of 8000 bytes from $4080 to $48000, 8192 apart
		lea	($4080).w,a0
		lea	$48000,a1
		move.w	#4000-1,d0
.planes		move.w	(a0)+,(a1)+
		move.w	(a0)+,8190(a1)
		move.w	(a0)+,16382(a1)
		move.w	(a0)+,24574(a1)
		dbf	d0,.planes

	;16 colours from $4004, scaled to 12 bits
		moveq	#15,d0
		lea	($4004).w,a0
		lea	$dff180,a1
.colours	move.w	(a0)+,d1
		add.w	d1,d1
		move.w	d1,(a1)+
		dbf	d0,.colours

		lea	$dff000,a6
		lea	_copper(pc),a0
		lea	($800).w,a1
		move.l	a1,(cop1lc,a6)
.copy		move.l	(a0)+,(a1)+
		bpl.s	.copy
		clr.w	(copjmp1,a6)
		move.w	#DMAF_SETCLR|DMAF_MASTER|DMAF_RASTER|DMAF_COPPER,(dmacon,a6)

	;show it for 128 frames or until a button
		moveq	#127,d0
.wait		btst	#6,$bfe001
		beq.s	.go
		btst	#7,$bfe001
		beq.s	.go
		btst	#0,(vposr+1,a6)
		beq.s	.wait			;polls the buttons until line 256
.vb2		btst	#0,(vposr+1,a6)
		bne.s	.vb2
		dbf	d0,.wait

.go		move.w	#$7fff,(dmacon,a6)
		lea	($100).w,a0
		move.w	#-33,d0			;$ffe0 x 8 bytes: $100-$80000
.clear		clr.l	(a0)+
		clr.l	(a0)+
		dbf	d0,.clear

	;the game: disk offset $9000, $6cbc0 bytes to $5f40
		lea	($5f40).w,a0
		move.l	#$9000,d0
		move.l	#$6cbc0,d1
		bsr.w	_DiskLoad

		move.w	#$4e75,$63b00		;rts

		move.l	#$4e714eb9,d0		;nop / jsr abs.l
		lea	$50000,a0
		lea	_Rts(pc),a1
		move.w	d0,($17a0,a0)
		move.l	a1,($17a2,a0)
		move.w	d0,($1c52,a0)
		move.l	a1,($1c54,a0)
		lea	_AckVertb(pc),a1
		move.l	d0,($17a6,a0)
		move.l	a1,($17aa,a0)
		move.l	d0,($1c58,a0)
		move.l	a1,($1c5c,a0)
		lea	_AckAud1(pc),a1
		move.l	d0,($167e,a0)
		move.l	a1,($1682,a0)
		move.l	d0,($1694,a0)
		move.l	a1,($1698,a0)
		move.l	d0,($169e,a0)
		move.l	a1,($16a2,a0)
		lea	_Load(pc),a1
		move.w	#$4ef9,($4f22,a0)	;jmp abs.l
		move.l	a1,($4f24,a0)
		lea	_Save(pc),a1
		move.w	#$4ef9,($4fc6,a0)
		move.l	a1,($4fc8,a0)

	;the game's keyboard reads to the key and flag at $8 and $9
		lea	$55300,a1
		lea	($8).w,a0
		move.l	a0,(210,a1)
		addq.l	#1,a0
		move.l	a0,(202,a1)
		move.l	a0,(222,a1)
		move.l	a0,(236,a1)

	;the CPU-timed delay (always): jsr _Delay / nop over subq/bne and the restore
		move.w	#$4eb9,$50a36
		lea	_Delay(pc),a1
		move.l	a1,$50a38
		move.w	#$4e71,$50a3c
		bsr.w	_CacheSafe
		bsr.w	_Stack
		bsr.w	_Gate
		bsr.w	_presentinit
		bsr.w	_patchspans
		bsr.w	_hotdata		;before M1's copy, so the copies inherit it
		bsr.w	_f3data
		bsr.w	_stageinit
		bsr.w	_hotcode		;after every patch: the copies inherit them

	;four self-written jsr targets through vectors at $c0-$cc: on the 68040 and up, and on
	;any 68020+ whose renderer copies (S3) hold them, where the cache misses the writes too
		move.w	_attnflags+2(pc),d0
		btst	#AFB_68040,d0
		bne.s	.vectors
		btst	#1,_custom1+2(pc)
		beq.s	.no040
		bsr.w	_fastexp
		beq.s	.no040
.vectors	lea	($c0).w,a0
		move.l	a0,$458cc
		addq.l	#4,a0
		move.l	a0,$458d6
		addq.l	#4,a0
		move.l	a0,$4f1d6
		addq.l	#4,a0
		move.l	a0,$4f1dc
		move.l	#$207800c0,d0		;movea.l ($c0).w,a0
		move.w	#$4e90,d1		;jsr (a0)
		move.l	d0,$459b8
		move.w	d1,$459bc
		addq.w	#4,d0
		move.l	d0,$459c4
		move.w	d1,$459c8
		addq.w	#4,d0
		move.l	d0,$4f31a
		move.w	d1,$4f31e
		addq.w	#4,d0
		move.l	d0,$4f362
		move.w	d1,$4f366

.no040		bsr.w	_hotrenderer		;the last patch: the copies take the rest
		move.l	#CACRF_EnableI,d0
		move.l	d0,d1
		movea.l	_resload(pc),a0
		jsr	(resload_SetCACR,a0)
		bsr.w	_Fmode
		move.w	#$2700,sr
		jmp	$59472

;----------------------------------------------------------------------
; Custom1 bit 18, 68020 and up with fast memory: the renderer's hot data in fast memory
; (Mercenary 3's F3), in the tail of M2's table slot: the projection state $42C04..$42C75
; at +$6200, the line masks $49880..$49B33 at +$62D0 (so their base $498B0 at +$6300), and
; the row offsets $43080..$4318F at +$6600. The display pointer $42C00 stays in chip. The
; long operands that address them (data-f3.i, from tools/relocation.py) and the slave's own
; (_f3_slave) take the copies' addresses before any code is copied, so the copies inherit
; them; the restore set's projection range follows.
_f3data		btst	#2,_custom1+1(pc)
		beq.w	.done
		bsr.w	_fastexp
		beq.w	.done
		addi.l	#STACKSIZE+HOTSIZE+RESTOREMEM+$6200,d0
		move.l	d0,d6
		movea.l	d0,a1
		lea	$42c04,a0
		moveq	#($42c76-$42c04)/2-1,d0
.state		move.w	(a0)+,(a1)+
		dbra	d0,.state
		movea.l	d6,a1
		adda.w	#$d0,a1
		lea	$49880,a0
		move.w	#($49b34-$49880)/2-1,d0
.masks		move.w	(a0)+,(a1)+
		dbra	d0,.masks
		movea.l	d6,a1
		adda.w	#$400,a1
		lea	$43080,a0
		move.w	#($43190-$43080)/2-1,d0
.rows		move.w	(a0)+,(a1)+
		dbra	d0,.rows
		lea	_f3_operands(pc),a0
.next		move.l	(a0)+,d0
		beq.b	.slave
		movea.l	d0,a1
		bsr.b	.patch
		bra.b	.next
.slave		lea	_f3_slave(pc),a0
.nextslave	move.w	(a0)+,d0
		beq.b	.restore
		lea	_base(pc),a1
		adda.w	d0,a1
		bsr.b	.patch
		bra.b	.nextslave
.restore	lea	_restore_projection(pc),a0
		move.l	d6,(a0)
.done		rts
.patch		move.l	(a1),d0
		cmpi.l	#$498b0,d0
		bne.b	.projection
		move.l	d6,d0
		addi.l	#$100,d0
		bra.b	.store
.projection	cmpi.l	#$43080,d0
		blo.b	.stateptr
		subi.l	#$43080-$400,d0
		add.l	d6,d0
		bra.b	.store
.stateptr	subi.l	#$42c04,d0
		add.l	d6,d0
.store		move.l	d0,(a1)
		rts
_f3_slave	dc.w	_f3sky0+2-_base,_f3sky1+2-_base,_f3sky2+2-_base
		dc.w	_f3sky3+2-_base,_f3sky4+2-_base,_f3sky5+2-_base,0
		INCLUDE	data-f3.i

;----------------------------------------------------------------------
; Custom1 bit 10, 68020 and up with fast memory: the 3D view drawn in fast memory (Mercenary
; 3's S4). The view writers' 58 loads of the back-buffer pointer $42C00 read _drawbase
; instead, which the clear ($59DB8, its first load a call to _stageclear) points at the
; staging bitmap while the room word $7B34 is negative (the 3D view; Mercenary 3's special
; screens test), else at the chip buffer. The publication ($599D0) first copies the view's
; 136 rows of four planes (5,440 bytes each, 8,000 apart) to the chip buffer. The panel,
; the interrupts' text, the menus and full-screen copies keep the chip pointer. The drawing
; adds row offsets to the low word, so the bitmap's low word is $8000, as the chip
; buffers' ($68000, $78000). Before the copies are made: they inherit the patches.
_stageinit	btst	#2,_custom1+2(pc)
		beq.w	.done
		bsr.w	_fastexp
		beq.w	.done
		addi.l	#STACKSIZE+HOTSIZE+TABLEMEM+RESTOREMEM+RENDERMEM+$7fff,d0
		andi.l	#$ffff0000,d0
		ori.l	#$8000,d0
		lea	_stagebase(pc),a0
		move.l	d0,(a0)
		lea	_drawbase(pc),a0
		move.l	$42c00,(a0)
		move.l	a0,d0
		lea	_stageoperands(pc),a1
.next		move.l	(a1)+,d1
		beq.b	.hooks
		movea.l	d1,a2
		move.l	d0,(a2)
		bra.b	.next
.hooks		move.w	#$4eb9,$59db8		;jsr _stageclear over movea.l $42C00,a6
		lea	_stageclear(pc),a0
		move.l	a0,$59dba
		move.w	#$4ef9,$599d0		;jmp _stagepublish over movea.l $7C18.w,a0 /
		lea	_stagepublish(pc),a0	;tst.w $7834.w
		move.l	a0,$599d2
		move.w	#$4e71,$599d6
.done		rts

_stageclear	move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	_drawbase(pc),a0
		move.l	$42c00,(a0)
		tst.w	$7b34.w
		bpl.b	.chip
		move.l	_stagebase(pc),(a0)
		lea	_stagepending(pc),a0
		move.w	#1,(a0)
.chip		movea.l	_drawbase(pc),a6
		movea.l	(sp)+,a0
		move.w	(sp)+,ccr
		rts

_stagepublish	move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		move.w	_stagepending(pc),d0
		beq.b	.native
		tst.w	$7b34.w
		bpl.b	.native
		movea.l	_stagebase(pc),a0
		movea.l	$42c00,a1
		moveq	#3,d0
.plane		move.w	#5440/32-1,d1
.copy		movem.l	(a0)+,d2-d7/a2-a3
		movem.l	d2-d7/a2-a3,(a1)
		lea	32(a1),a1
		dbra	d1,.copy
		lea	8000-5440(a0),a0
		lea	8000-5440(a1),a1
		dbra	d0,.plane
.native		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		movea.l	$7c18.w,a0
		tst.w	$7834.w
		jsr	$599d8
		move.w	sr,-(sp)
		move.l	a0,-(sp)
		lea	_stagepending(pc),a0
		clr.w	(a0)
		lea	_drawbase(pc),a0
		move.l	$42c00,(a0)
		movea.l	(sp)+,a0
		move.w	(sp)+,ccr
		rts
_stagebase	dc.l	0
_drawbase	dc.l	0
_stagepending	dc.w	0
; The view writers' long operands of $42C00 (Mercenary 3's 58, mapped by tools/m3map.py).
_stageoperands
		dc.l	$45874,$4662e,$46700,$467d2,$468a4,$46976
		dc.l	$46a48,$46b1a,$46bec,$46cbe,$46d90,$46e62
		dc.l	$46f34,$47006,$470d8,$471aa,$4727c,$473b0
		dc.l	$475c2,$477d4,$479e6,$47bf8,$47e0a,$4801c
		dc.l	$4822e,$48440,$48652,$48864,$48a76,$48c88
		dc.l	$48e9a,$490ac,$492be,$4f1ea,$4f964,$4f992
		dc.l	$4f9c0,$4f9ee,$4fa1c,$4fa4a,$4fa78,$4faa6
		dc.l	$4fad4,$4fb02,$4fb30,$4fb5e,$4fb8c,$4fbba
		dc.l	$4fbe8,$4fc16,$51200,$57cbc,$57cf4,$57d3a
		dc.l	$59a92,$59dc6,$59dd4,$59de2
		dc.l	0

;----------------------------------------------------------------------
; Custom1 bit 5, 68020 and up with fast memory: the hot code in fast memory (Mercenary 3's
; M1). The numeric helpers $4B134..$4B2E2 and the projection kernels $564A6..$56D8E are
; copied whole: their branches stay inside each block, they have no PC-relative operands,
; and outside code enters them only at the seven entries, which become jumps to the
; copies. The long-input entry $4B1D4 keeps its first two instructions and falls through the
; $4B1D8 entry. The copy comes before the jumps; the SetCACR at boot flushes both.

_hotcode	btst	#5,_custom1+3(pc)
		beq.b	.done
		bsr.w	_fastexp
		beq.b	.done
		addi.l	#STACKSIZE,d0
		movea.l	d0,a1
		movea.l	d0,a2
		lea	$4b134,a0
		move.w	#($4b2e2-$4b134)/2-1,d0
.copy1		move.w	(a0)+,(a1)+
		dbra	d0,.copy1
		lea	$564a6,a0
		move.w	#($56d8e-$564a6)/2-1,d0
.copy2		move.w	(a0)+,(a1)+
		dbra	d0,.copy2
	;F4 (bit 19): bfffo finds the log conversion's leading bit, in the copy (log-f4.i)
		btst	#3,_custom1+1(pc)
		beq.b	.entries
		lea	_f4code(pc),a0
		lea	$4b1d8-$4b134(a2),a1
		moveq	#(_f4end-_f4code)/2-1,d0
.copy4		move.w	(a0)+,(a1)+
		dbra	d0,.copy4
		move.b	#_f4word-_f4code+4,$4b1d3-$4b134(a2)	;$4B1D2's bra.s to _f4word
.entries	lea	_hotentries(pc),a0
.next		move.l	(a0)+,d0
		beq.b	.done
		movea.l	d0,a1
		moveq	#0,d0
		move.w	(a0)+,d0
		add.l	a2,d0
		move.w	#$4ef9,(a1)+		;jmp abs.l
		move.l	d0,(a1)
		bra.b	.next
.done		rts

;----------------------------------------------------------------------
; Custom1 bit 7: the full-word interiors of the sixteen horizontal colour spans (Mercenary
; 3's R1; the variants at $45ADC + colour*$B6 are byte-identical). Each count set-up
; (move.w d2,d7 / lsr.w #4,d7 / bra.s) becomes a call, then bra.s over the old word loop
; to its unchanged right-edge mask. The 68000 writes pairs of words with long stores; a
; 68020 or better uses the aligned loop with fast memory, and keeps the native loop
; without (in Mercenary 3 the call cost more than it gained there), as does the 68030
; (the opening: 3,324 frames native, 3,320 with either variant).
_patchspans	btst	#7,_custom1+3(pc)
		beq.b	.done
		lea	_span000(pc),a0
		move.w	_attnflags+2(pc),d0
		btst	#AFB_68020,d0
		beq.b	.install
		btst	#AFB_68040,d0
		bne.b	.fast
		btst	#AFB_68030,d0
		bne.b	.done
.fast		bsr.w	_fastexp
		beq.b	.done
		lea	_span020(pc),a0
.install	lea	_spans(pc),a2
		lea	$45adc,a1
		moveq	#15,d1
.next		move.w	(a0)+,d0
		ext.l	d0
		add.l	a2,d0
		move.w	#$4eb9,(a1)
		move.l	d0,2(a1)
		move.w	#$6010,6(a1)
		adda.w	#$b6,a1
		dbra	d1,.next
.done		rts

; d5=0, d6=-1 from native setup; d2 is the remaining pixel width.
; Retain native masks at both ends and write exactly its complete words.
; 000: pairs at either even alignment. 020+: align to a longword first;
; the small paired loop fits the instruction cache without unrolling.
_SPAN MACRO
	move.w	d2,d7
	lsr.w	#4,d7
	beq.b	.done
	IFNE \5
	move.w	a0,d5
	andi.w	#2,d5
	beq.b	.aligned
	moveq	#0,d5
	move.w	\1,(a0)+
	move.w	\2,(7998,a0)
	move.w	\3,(15998,a0)
	move.w	\4,(23998,a0)
	subq.w	#1,d7
.aligned
	moveq	#0,d5
	subq.w	#2,d7
	bmi.b	.tail
.loop	move.l	\1,(a0)+
	move.l	\2,(7996,a0)
	move.l	\3,(15996,a0)
	move.l	\4,(23996,a0)
	subq.w	#2,d7
	bpl.b	.loop
.tail	addq.w	#1,d7
	bmi.b	.done
	move.w	\1,(a0)+
	move.w	\2,(7998,a0)
	move.w	\3,(15998,a0)
	move.w	\4,(23998,a0)
	ELSE
	lsr.w	#1,d7
	bcc.b	.pairs
	move.w	\1,(a0)+
	move.w	\2,(7998,a0)
	move.w	\3,(15998,a0)
	move.w	\4,(23998,a0)
.pairs	subq.w	#1,d7
	bmi.b	.done
.loop	move.l	\1,(a0)+
	move.l	\2,(7996,a0)
	move.l	\3,(15996,a0)
	move.l	\4,(23996,a0)
	dbra	d7,.loop
	ENDC
.done	move.w	#-1,d7
	rts
	ENDM

		cnop	0,16			;the loops' cache lines independent of the code before
_span000
	dc.w	_span0_000-_spans,_span1_000-_spans,_span2_000-_spans,_span3_000-_spans,_span4_000-_spans,_span5_000-_spans,_span6_000-_spans,_span7_000-_spans,_span8_000-_spans,_span9_000-_spans,_span10_000-_spans,_span11_000-_spans,_span12_000-_spans,_span13_000-_spans,_span14_000-_spans,_span15_000-_spans
_span020
	dc.w	_span0_020-_spans,_span1_020-_spans,_span2_020-_spans,_span3_020-_spans,_span4_020-_spans,_span5_020-_spans,_span6_020-_spans,_span7_020-_spans,_span8_020-_spans,_span9_020-_spans,_span10_020-_spans,_span11_020-_spans,_span12_020-_spans,_span13_020-_spans,_span14_020-_spans,_span15_020-_spans
_spans
_span0_000
	_SPAN	d5,d5,d5,d5,0
_span1_000
	_SPAN	d6,d5,d5,d5,0
_span2_000
	_SPAN	d5,d6,d5,d5,0
_span3_000
	_SPAN	d6,d6,d5,d5,0
_span4_000
	_SPAN	d5,d5,d6,d5,0
_span5_000
	_SPAN	d6,d5,d6,d5,0
_span6_000
	_SPAN	d5,d6,d6,d5,0
_span7_000
	_SPAN	d6,d6,d6,d5,0
_span8_000
	_SPAN	d5,d5,d5,d6,0
_span9_000
	_SPAN	d6,d5,d5,d6,0
_span10_000
	_SPAN	d5,d6,d5,d6,0
_span11_000
	_SPAN	d6,d6,d5,d6,0
_span12_000
	_SPAN	d5,d5,d6,d6,0
_span13_000
	_SPAN	d6,d5,d6,d6,0
_span14_000
	_SPAN	d5,d6,d6,d6,0
_span15_000
	_SPAN	d6,d6,d6,d6,0
_span0_020
	_SPAN	d5,d5,d5,d5,1
_span1_020
	_SPAN	d6,d5,d5,d5,1
_span2_020
	_SPAN	d5,d6,d5,d5,1
_span3_020
	_SPAN	d6,d6,d5,d5,1
_span4_020
	_SPAN	d5,d5,d6,d5,1
_span5_020
	_SPAN	d6,d5,d6,d5,1
_span6_020
	_SPAN	d5,d6,d6,d5,1
_span7_020
	_SPAN	d6,d6,d6,d5,1
_span8_020
	_SPAN	d5,d5,d5,d6,1
_span9_020
	_SPAN	d6,d5,d5,d6,1
_span10_020
	_SPAN	d5,d6,d5,d6,1
_span11_020
	_SPAN	d6,d6,d5,d6,1
_span12_020
	_SPAN	d5,d5,d6,d6,1
_span13_020
	_SPAN	d6,d5,d6,d6,1
_span14_020
	_SPAN	d5,d6,d6,d6,1
_span15_020
	_SPAN	d6,d6,d6,d6,1

;----------------------------------------------------------------------
; Custom1 bit 6, 68020 and up with fast memory: the lookup tables in fast memory (Mercenary
; 3's M2). The read-only region $60000..$66103 (the numeric and trigonometric tables, and
; the angle lookup from $66002 that indexing from $64000 reaches) is copied whole, and the
; explicit table-base loads (movea.l/lea of $60000 and $64000) take the copy's address.
; Other readers keep the chip original, which nothing writes.
_hotdata	btst	#6,_custom1+3(pc)
		beq.b	.done
		bsr.w	_fastexp
		beq.b	.done
		addi.l	#STACKSIZE+HOTSIZE+RESTOREMEM,d0	;$8000 in: no signed word index leaves ExpMem
		movea.l	d0,a1
		move.l	d0,d1
		lea	$60000,a0
		move.w	#TABLESIZE/4-1,d0
.copy		move.l	(a0)+,(a1)+
		dbra	d0,.copy
		lea	_table60000(pc),a0
		bsr.b	.patch
		addi.l	#$4000,d1
		lea	_table64000(pc),a0
.patch		move.l	(a0)+,d0
		beq.b	.done
		movea.l	d0,a1
		move.l	d1,(a1)
		bra.b	.patch
.done		rts

; The operands of the table-base loads, from a sweep of the code $44000..$5EFFF (none in
; M1's blocks; Mercenary 3 has 77, Damocles 82), less the intro's four ($50CCE, $50CD4,
; $50DC2, $50DC8): its star loop feeds each result back as the next index and reads the
; code below the tables (index -$8000 from $64000, harmless in chip, outside ExpMem here).
_table60000
		dc.l	$45194,$45608,$45814,$458ae,$4bcc0,$4c1b4
		dc.l	$4c48c,$4de06,$4ded2,$4f120,$4f4d8,$4f54a
		dc.l	$5019c,$505e8,$5273c,$52bce,$52cb6,$52cf6
		dc.l	$5321c,$53510,$538ce,$53c8a,$5460a,$55616
		dc.l	$55650,$55da4,$561c8,$56250,$562d8,$563a2
		dc.l	$5643e,$5750c,$57d6e,$58556,$5883e,$59b14
		dc.l	$5a996,$5b33a
		dc.l	0
_table64000
		dc.l	$4518e,$4519a,$45602,$4580e,$458a8,$4bcba
		dc.l	$4c1ae,$4c1ba,$4c486,$4de00,$4decc,$4f11a
		dc.l	$4f4d2,$4f544,$50196,$505e2,$52736,$52bc8
		dc.l	$52cb0,$52cf0,$53216,$5350a,$538c8,$53c84
		dc.l	$54604,$5564a,$55d9e,$55daa,$561c2,$5624a
		dc.l	$562d2,$5639c,$56438,$57506,$57d68,$58550
		dc.l	$58838,$59b0e,$5a990,$5b334
		dc.l	0

; The ExpMem block in fast memory, on a 68020 or better: d0 its base and Z clear, else
; d0 0 and Z set. Zorro II fast memory ($200000..$9FFFFF) or 32-bit memory; not chip
; memory and not the $C00000 slow memory. After Mercenary 3's test.
_fastexp	move.w	_attnflags+2(pc),d0
		btst	#AFB_68020,d0
		beq.b	.no
		move.l	_expmem(pc),d0
		cmpi.l	#$200000,d0
		blo.b	.no
		cmpi.l	#$a00000,d0
		blo.b	.yes
		cmpi.l	#$1000000,d0
		blo.b	.no
.yes		tst.l	d0
		rts
.no		moveq	#0,d0
		rts

; Each entry and its offset in the copy (Mercenary 3's $4B134, $4B1C6, $4B1D8, $57380,
; $57388, $573A0 and $57914).
_hotentries	dc.l	$4b134
		dc.w	0
		dc.l	$4b1c6
		dc.w	$4b1c6-$4b134
		dc.l	$4b1d8
		dc.w	$4b1d8-$4b134
		dc.l	$564a6
		dc.w	$4b2e2-$4b134
		dc.l	$564ae
		dc.w	$4b2e2-$4b134+$564ae-$564a6
		dc.l	$564c6
		dc.w	$4b2e2-$4b134+$564c6-$564a6
		dc.l	$56a3a
		dc.w	$4b2e2-$4b134+$56a3a-$564a6
		dc.l	0

		machine	68020
		INCLUDE	log-f4.i
		machine	68000

;----------------------------------------------------------------------
; Custom1 bit 9, 68020 and up with fast memory: the renderer in fast memory (Mercenary 3's
; S3); bit 17 adds the rest of the hot code (its F2). tools/relocation.py writes the
; tables (renderer-relocs.i, renderer-f2.i): the blocks, copied at their length; the long
; words holding an address in a block (operands in the copies and out, pointer tables),
; which take the copy's; a JMP island for each word branch that leaves its block; and
; chip entry jumps for unmoved code's relative branches and the slave's calls. Under
; F2, addresses in M1's blocks go to M1's copies. The restore set's ranges in the blocks
; follow. Runs after every other patch, so the copies inherit them; SetCACR flushes.
_hotrenderer	btst	#1,_custom1+2(pc)
		beq.w	.done
		bsr.w	_fastexp
		beq.w	.done
		lea	_render_ranges(pc),a0
		lea	_render_operands(pc),a1
		lea	_render_branches(pc),a2
		lea	_render_entries(pc),a3
		btst	#1,_custom1+1(pc)
		beq.b	.tables
		lea	_f2_ranges(pc),a0
		lea	_f2_operands(pc),a1
		lea	_f2_branches(pc),a2
		lea	_f2_entries(pc),a3
.tables		lea	_render_tables(pc),a4
		movem.l	a0-a3,(a4)
		addi.l	#STACKSIZE+HOTSIZE+TABLEMEM+RESTOREMEM,d0
		lea	_render_base(pc),a0
		move.l	d0,(a0)
		move.l	d0,d6
		movea.l	_render_tables(pc),a2
.copyrange	move.l	(a2)+,d0
		beq.b	.operands
		movea.l	d0,a0
		move.l	(a2)+,d1
		sub.l	d0,d1
		move.l	(a2)+,d0
		add.l	d6,d0
		movea.l	d0,a1
		lsr.l	#1,d1
		subq.w	#1,d1
.copy		move.w	(a0)+,(a1)+
		dbra	d1,.copy
		bra.b	.copyrange
.operands	movea.l	_render_tables+4(pc),a0
.nextop		move.l	(a0)+,d0
		beq.b	.branches
		movea.l	d0,a1
		move.l	(a1),d0			;the value, as patched in chip
		bsr.w	_rendermap
		move.l	d0,d3
		move.l	a1,d0
		bsr.w	_rendermap		;the slot, in its copy if it moved
		movea.l	d0,a1
		move.l	d3,(a1)
		bra.b	.nextop
.branches	movea.l	_render_tables+8(pc),a0
.nextbr		move.l	(a0)+,d0		;the displacement word
		beq.b	.entries
		bsr.w	_rendermap
		movea.l	d0,a1
		move.l	(a0)+,d0		;the target
		bsr.w	_rendermap
		move.l	d0,d3
		move.l	(a0)+,d0		;the island
		add.l	d6,d0
		movea.l	d0,a3
		move.w	#$4ef9,(a3)+		;jmp abs.l
		move.l	d3,(a3)
		sub.l	a1,d0
		move.w	d0,(a1)
		bra.b	.nextbr
.entries	movea.l	_render_tables+12(pc),a0
.nextentry	move.l	(a0)+,d0
		beq.b	.restore
		movea.l	d0,a1
		bsr.w	_rendermap
		move.w	#$4ef9,(a1)+		;jmp abs.l
		move.l	d0,(a1)
		bra.b	.nextentry
	;the presentations save and restore the moved state, not its idle chip original
.restore	lea	_restore_ranges(pc),a0
.nextrange	move.l	(a0),d0
		beq.b	.done
		bsr.w	_rendermap
		move.l	d0,(a0)
		addq.l	#6,a0
		bra.b	.nextrange
.done		rts

; d0: a chip address -> its copy's, unchanged outside the copies. Uses d1, d2 and a2; d6 is
; the area's base during installation.
_rendermap	btst	#1,_custom1+1(pc)
		beq.b	.ranges
		btst	#5,_custom1+3(pc)
		beq.b	.ranges
		cmpi.l	#$4b134,d0
		blo.b	.ranges
		cmpi.l	#$4b2e2,d0
		bhs.b	.projection
		subi.l	#$4b134,d0
		bra.b	.hot
.projection	cmpi.l	#$564a6,d0
		blo.b	.ranges
		cmpi.l	#$56d8e,d0
		bhs.b	.ranges
		subi.l	#$564a6-($4b2e2-$4b134),d0
.hot		add.l	_expmem(pc),d0
		addi.l	#STACKSIZE,d0
		rts
.ranges		movea.l	_render_tables(pc),a2
.next		move.l	(a2)+,d1
		beq.b	.done
		move.l	(a2)+,d2
		cmp.l	d1,d0
		blo.b	.skip
		cmp.l	d2,d0
		bhs.b	.skip
		sub.l	d1,d0
		add.l	(a2),d0
		add.l	d6,d0
		rts
.skip		addq.l	#4,a2
		bra.b	.next
.done		rts

	IFD VERIFY
		dc.b	'DMRENDER'		;tools/presentation_check.py: the area, its size
	ENDC
_render_base	dc.l	0
		dc.l	RENDERMEM
_render_tables	dc.l	0,0,0,0
		INCLUDE	renderer-relocs.i
		INCLUDE	renderer-f2.i

;----------------------------------------------------------------------
; Custom1 bit 15, 68040 and up: the self-modifying code the shipped slave leaves alone
; (docs/internals.md). Each written instruction becomes a call that reads the value
; from slave data, and its writers store there instead. After Mercenary 3's R5.

_CacheSafe	btst	#7,_custom1+2(pc)
		beq.w	.done
		move.w	_attnflags+2(pc),d0
		btst	#AFB_68040,d0
		beq.w	.done
		move.w	#$4eb9,d1		;jsr abs.l
	;the clipper's row limit: cmpi.w #limit,d7 at $4F314, written at $4F4B0/$4F4C8
		lea	_cliplimit(pc),a0
		move.w	$4f316,(a0)
		move.l	a0,$4f4b4
		move.l	a0,$4f4cc
		lea	_ClipRow(pc),a0		;$4F312: move.w a3,d7 / cmpi.w #limit,d7
		move.w	d1,$4f312
		move.l	a0,$4f314
		lea	_ClipLast(pc),a0	;$4F338: cmp.w $4F316(pc),d0 / bcc.s $4F368
		move.w	d1,$4f338
		move.l	a0,$4f33a
	;line drawing's octant swap: the two words at $53CB0, written at $53BB6
		lea	_octant(pc),a0
		move.l	$53cb0,(a0)
		move.l	a0,$53bb8
		lea	_Octant(pc),a0		;$53CB0: nop / nop / move.l a4,-(sp)
		move.w	d1,$53cb0
		move.l	a0,$53cb2
	;the item tests' operands: tst.b $6FAA at $511F4 and $53DE2, written at
	;$54D2A/$54DE8 and $54D30/$54DD4 (the inventory set-up)
		lea	_item1(pc),a0
		move.l	$511f6,(a0)
		move.l	a0,$54d2c
		move.l	a0,$54dea
		lea	_Item1(pc),a0
		move.w	d1,$511f4
		move.l	a0,$511f6
		lea	_item2(pc),a0
		move.l	$53de4,(a0)
		move.l	a0,$54d32
		move.l	a0,$54dd6
		lea	_Item2(pc),a0
		move.w	d1,$53de2
		move.l	a0,$53de4
	;the routine at $53872 switched by a key ($555DC) between its first word and rts
		lea	_switch(pc),a0
		move.w	$53872,(a0)
		move.l	a0,$555e4
		move.l	a0,$555f0
		move.l	a0,$555fa
		move.l	a0,$55604
		lea	_Switch(pc),a0
		move.w	#$4ef9,$53872		;jmp abs.l
		move.l	a0,$53874
.done		rts

_ClipRow	move.w	a3,d7
		cmp.w	_cliplimit(pc),d7
		rts

_ClipLast	cmp.w	_cliplimit(pc),d0
		bcs.s	.below
		addq.l	#4,sp
		jmp	$4f368
.below		rts

_Octant		btst	#7,_octant(pc)		;exg d4,d5 ($c945), else nop
		beq.s	.second
		exg	d4,d5
.second		btst	#7,_octant+2(pc)	;exg d3,d5 ($c745), else nop
		beq.s	.push
		exg	d3,d5
.push		subq.l	#4,sp			;move.l a4,-(sp) under the return
		move.l	4(sp),(sp)
		move.l	a4,4(sp)
		rts

_Item1		move.l	a0,-(sp)
		movea.l	_item1(pc),a0
		tst.b	(a0)
		movea.l	(sp)+,a0		;keeps the flags
		rts

_Item2		move.l	a0,-(sp)
		movea.l	_item2(pc),a0
		tst.b	(a0)
		movea.l	(sp)+,a0
		rts

_Switch		btst	#6,_switch(pc)		;rts ($4e75), else the cmpi.w ($0c78)
		bne.s	.off
		cmpi.w	#1,$7a8e.w
		jmp	$53878
.off		rts

;----------------------------------------------------------------------
; Custom1 bit 2: the supervisor stack (lea $7fffa,a0 / unlk a0 at $59484, $59498,
; $594DE and the replay start $50A40) in the ExpMem block, fast memory when fitted.

_Stack		btst	#2,_custom1+3(pc)
		beq.s	.done
		move.l	_expmem(pc),d0
		beq.s	.done
		add.l	#STACKSIZE-6,d0
		move.l	d0,$59486
		move.l	d0,$5949a
		move.l	d0,$594e0
		move.l	d0,$50a42
.done		rts

;----------------------------------------------------------------------
; Custom1 bit 3: the logic gate. The main-loop head $5953C (move.w $7E1A.w,d7 /
; addq.w #2,d7) becomes jsr _logicgate, which runs the two instructions itself.
; The NTSC Disk.1 counts 600 fields where the PAL one counts 500 ($5096A): its replay
; pace is the PAL one in real time.

_Gate		btst	#3,_custom1+3(pc)
		beq.s	.done
		move.w	#$4eb9,$5953c
		lea	_logicgate(pc),a0
		move.l	a0,$5953e
		cmp.w	#600,$5096c
		bne.s	.done
		lea	_pacespace(pc),a0
		move.l	#PACESPACE*6/5,(a0)
.done		rts

; Passes start at least four VERTBs ($516CC) apart in walking mode ($7A8E = 1), and in
; vehicles (0) and space (2) while the live mode ($7AAE) is the same; $5162E gets the
; true count, which the game still clamps to 4..8 ticks. The first pass, also after
; another mode, keeps the native count. After Mercenary 3's _logicgate (L1).

_logicgate	movem.l	d0-d2/a0,-(sp)
		bsr.s	_gatepass
		movem.l	(sp)+,d0-d2/a0
		move.w	$7e1a.w,d7
		addq.w	#2,d7
		rts
_gatepass	bsr.w	_replaygate		;uses d0-d2/a0
		bne.s	.done
		lea	_logicstamp(pc),a0
		move.w	$7a8e.w,d0
		cmp.w	#1,d0
		beq.s	.modeok
		cmp.w	$7aae.w,d0
		bne.s	.other
		cmp.w	#2,d0
		bhi.s	.other
.modeok		tst.w	2(a0)
		beq.s	.first
.check		move.w	$516cc,d0
		sub.w	(a0),d0			;word subtraction handles the wrap
		cmp.w	#4,d0
		bhs.s	.ready
		move.w	$516cc,d0
.wait		cmp.w	$516cc,d0
		beq.s	.wait
		bra.s	.check
.ready		move.w	d0,$5162e
		add.w	d0,(a0)
		bra.s	.done
.first		move.w	$516cc,(a0)
		move.w	#1,2(a0)
		bra.s	.done
.other		clr.w	2(a0)
.done		rts

; Custom1 bit 24: the opening is recorded input replayed per pass ($7A0C). Its course
; does not depend on the pass lengths, but the clock at the landing does: in space it runs
; about 6 game seconds a field. Pace replayed space passes ($7A8E = 2) at the A500's 3
; fields (shipped slave: 184 of its 220), the NTSC disk's at 3.6, on a 16.16 timeline,
; so a short pass makes up for a long one; more than 8 fields behind restarts it. Other
; passes go to the logic gate (surface flight at 4). Z clear when it paced the pass.
PACESPACE	= 3<<16				;fields, 16.16

_replaygate	lea	_replaystamp(pc),a0
		tst.w	$7a0c.w
		beq.s	_replayno
		btst	#0,_custom1(pc)
		beq.s	_replayno
		cmp.w	#2,$7a8e.w
		bne.s	_replayno
		move.l	_pacespace(pc),d1
		tst.w	4(a0)
		beq.s	_replayfirst
.check		move.w	$516cc,d2
		move.w	d2,d0
		sub.w	(a0),d0			;fields past the target
		bpl.s	.ready
.wait		cmp.w	$516cc,d2
		beq.s	.wait
		bra.s	.check
.ready		cmp.w	#8,d0
		bls.s	_replaycharge
		move.w	d2,(a0)			;far behind: restart the timeline
		clr.w	2(a0)
; d2 = the field the pass is charged to start at, d1 = the pace, a0 = _replaystamp
_replaycharge	move.w	d2,d0
		sub.w	6(a0),d0
		move.w	d0,$5162e
		bra.s	_replaynext
_replayfirst	move.w	$516cc,d2
		move.w	d2,(a0)
		clr.w	2(a0)
		move.w	#1,4(a0)
_replaynext	move.w	d2,6(a0)
		add.l	d1,(a0)			;the next pass's start
		moveq	#1,d0
		rts
_replayno	clr.w	4(a0)
		moveq	#0,d0
		rts

;----------------------------------------------------------------------
; Custom1 bits 4, 8 and 14: walking presentation frames (Mercenary 3's P1 with P4, S1 and
; S2: docs/internals.md, "Presentation frames"). Logic passes stay native, four fields
; apart. In the spare fields between them the slave redraws the view from saved state and
; restores the state after it (_restore_ranges, in ExpMem after the stack). One delayed
; camera timeline serves both: every frame, native or not, shows the player interpolated
; between the last two passes at the fields since the pass began (sampled after the
; publication's field wait), so the display runs one pass behind the logic.
_presentinit	btst	#4,_custom1+3(pc)
		beq.w	.done
		move.w	#$4eb9,$5953c		;without the buffer or bit 14: the gate only
		lea	_logicgate(pc),a0
		move.l	a0,$5953e
		btst	#6,_custom1+2(pc)
		beq.w	.done
		move.l	_expmem(pc),d0
		beq.w	.done
		add.l	#STACKSIZE+HOTSIZE,d0
		lea	_restore_buffer(pc),a0
		move.l	d0,(a0)
		lea	_cliplimit(pc),a1
		lea	_restore_slave(pc),a0
		move.l	a1,(a0)
		lea	_presentgate(pc),a0
		move.l	a0,$5953e
	;the publication $59A56: addq.w #1,$7AE8.w / move.w $5162C.l,d1 (ten bytes)
		move.w	#$4eb9,$59a56
		lea	_pubcount(pc),a0
		move.l	a0,$59a58
		move.l	#$4e714e71,$59a5c
	;the view hooks: jsr, then a branch or nop word (0: none); bit 12 the transports'
		moveq	#0,d7
		btst	#4,_custom1+2(pc)
		beq.s	.walkhooks
		moveq	#1,d7
		move.l	#$4e714e71,$5987c	;bsr.w $55D9C: done with the view pose at publication
		lea	_spacescene_call+2(pc),a1
		move.l	$599a0,(a1)		;the space scene's jsr $52708 at $5999E
		lea	_spacescene(pc),a1
		move.l	a1,$599a0
.walkhooks	lea	_viewhooks(pc),a1
.next		move.l	(a1)+,d0
		beq.s	.tableend
		movea.l	d0,a0
		move.w	#$4eb9,(a0)+
		move.w	(a1)+,d0
		lea	_viewhooks(pc),a2
		adda.w	d0,a2
		move.l	a2,(a0)+
		move.w	(a1)+,d0
		beq.s	.next
		move.w	d0,(a0)
		bra.s	.next
.tableend	tst.w	d7
		beq.s	.geometry
		moveq	#0,d7
		lea	_viewtransporthooks(pc),a1
		bra.s	.next
	;the object pass and the scene setup draw with the presented pose
.geometry	bsr.w	_objectinit		;its jmp first: the view wrapper enters it
		lea	$52ce4,a0
		lea	_viewobjects_call+2(pc),a1
		lea	_viewobjects(pc),a2
		lea	_objectnative(pc),a3
		bsr.s	_viewhook
		lea	$52b84,a0
		lea	_viewscene_call+2(pc),a1
		lea	_viewscene(pc),a2
		lea	_viewscenechip(pc),a3
		bsr.s	_viewhook
.done		rts

; a0 = routine, a1 = the operand of its _VIEWDRAW call, a2 = the wrapper, a3 = the native
; entry for a routine still in chip memory (its first six bytes, then the rest)
_viewhook	cmpi.w	#$4e75,(a0)
		beq.s	.done
		cmpi.w	#$4ef9,(a0)
		bne.s	.chip
		movea.l	2(a0),a3
.chip		move.l	a3,(a1)
		move.w	#$4ef9,(a0)+
		move.l	a2,(a0)
.done		rts
_objectnative	clr.w	$7882.w
		move.w	#$7fff,$7b42.w
		jmp	$52cee
_viewscenechip	tst.w	$7aaa.w
		beq.s	.zero
		jmp	$52b8a
.zero		jmp	$52b9a

;----------------------------------------------------------------------
; Custom1 bit 11: objects (Mercenary 3's P2 with P11's depth order). The object pass
; $52CE4 records every visible object's pose (the list $7D19, $7B4E entries; X, Y, Z
; $63A8/$67A8/$6BA8, location and flags $6FA8/$73A8, heading $77A8) after each logic pass,
; and every frame draws them between their last two poses at the view's alpha, as the
; player. Logic passes draw the previous pose too, so presentations never rewind. History
; per object: previous XYZ, current XYZ, location, flags, generation, previous/current
; heading bytes, changed flag, padding (40 bytes), in ExpMem after the restore buffer.
; Damocles' slots: the player's stand-in is 29 (Mercenary 3: 10), the projectiles 8..15
; (50..63; life $612A, velocities $614A/$616A/$618A, $20 apart), headings 0..22 ($7804
; after the table is a variable; Mercenary 3: 1..27).
PROXYSLOT	= 29*4
SHOTFIRST	= 8*4
SHOTLAST	= 15*4
HEADSLOTS	= 23*4

_objectinit	btst	#3,_custom1+2(pc)
		beq.w	.done
		move.l	_restore_buffer(pc),d0
		beq.w	.done
		move.l	_expmem(pc),d0
		cmpi.l	#$200000,d0
		blo.w	.done
		move.w	_attnflags+2(pc),d1
		btst	#AFB_68020,d1
		beq.w	.done
		addi.l	#STACKSIZE+HOTSIZE+TABLEMEM+RESTOREMEM+RENDERMEM+STAGEMEM,d0
		lea	_object_buffer(pc),a0
		move.l	d0,(a0)
		movea.l	d0,a0
		move.w	#OBJECTMEM/4-1,d1
.clear		clr.l	(a0)+
		dbra	d1,.clear
		move.w	#$4ef9,$52ce4
		lea	_objectdraw(pc),a0
		move.l	a0,$52ce6
	;the model's pose, after its distance and selection test: adda.l (a4,d0.w),a4 /
	;move.w (a4),d7 at $53190
		move.w	#$4ef9,$53190
		lea	_objectmodel(pc),a0
		move.l	a0,$53192
.done		rts
_object_buffer	dc.l	0
_object_generation dc.w	0
_object_scene	dc.l	-1
_object_active	dc.w	0
_object_alpha	dc.w	0
_object_saved	dc.w	0

_objectdraw	move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		lea	_inpresent(pc),a6
		lea	_object_active(pc),a0
		clr.w	(a0)
		move.w	$7aae.w,d0
		cmp.w	$7a8e.w,d0
		bne.w	.reset
		cmpi.w	#1,d0
		bne.s	.transport
		tst.w	$7b34.w			;walking in an enclosed room
		bpl.w	.reset
		bra.s	.modeok
.transport	btst	#4,_custom1+2(pc)
		beq.w	.reset
		cmpi.w	#2,d0
		bhi.w	.reset
.modeok		move.w	_object_generation(pc),d5
		tst.w	(a6)
		bne.s	.time
		addq.w	#1,d5
		bne.s	.generation
	;on the wrap every visible object snaps
		lea	_object_scene(pc),a0
		move.l	#-1,(a0)
		movea.l	_object_buffer(pc),a0
		move.w	#255,d0
.wrap		clr.w	32(a0)
		lea	40(a0),a0
		dbra	d0,.wrap
		moveq	#1,d5
.generation	lea	_object_generation(pc),a0
		move.w	d5,(a0)
.time		move.w	_viewalpha(pc),d6
		move.w	_pstate+4(pc),d7
		tst.w	(a6)
		bne.s	.clamp
		move.w	_staged(pc),d1
		bne.s	.clamp
		move.w	d7,d6			;a native frame of the committed pose (P1)
.clamp		cmp.w	d7,d6
		bls.s	.ratio
		move.w	d7,d6
.ratio		lea	_object_alpha(pc),a0
		move.w	d6,(a0)
		lea	_object_active(pc),a0
		move.w	#1,(a0)
		lea	$7d19.w,a3
		move.w	$7b4e.w,d4
		beq.w	.draw
		subq.w	#1,d4
.next		moveq	#0,d0
		move.b	(a3)+,d0
		beq.w	.skip			;the player/world marker
		cmpi.w	#PROXYSLOT/4,d0		;the player's stand-in follows the camera
		beq.w	.skip
		move.w	d0,d1
		mulu.w	#40,d1
		movea.l	_object_buffer(pc),a1
		adda.l	d1,a1
		add.w	d0,d0
		add.w	d0,d0
		movea.w	d0,a0			;object index * 4
		tst.w	(a6)
		bne.w	.skip
		move.l	12(a1),(a1)
		move.l	16(a1),4(a1)
		move.l	20(a1),8(a1)
		move.b	35(a1),34(a1)
		move.l	$63a8(a0),12(a1)
		move.l	$67a8(a0),16(a1)
		move.l	$6ba8(a0),20(a1)
		moveq	#0,d1
		cmpi.w	#HEADSLOTS,d0
		bhs.s	.heading
		move.b	$77a8(a0),d1
.heading	move.b	d1,35(a1)
		move.l	$73a8(a0),d1
		clr.b	d1			;the last byte is the changing spatial cell
		cmp.l	24(a1),d1
		bne.s	.snap
		move.l	$6fa8(a0),d2
		cmp.l	28(a1),d2
		bne.s	.snap
		move.w	d5,d2
		subq.w	#1,d2
		cmp.w	32(a1),d2
		bne.s	.snap
		move.l	$7ac4.w,d2
		cmp.l	_object_scene(pc),d2
		bne.s	.snap
	;large jumps snap, wrapped world coordinates too; objects moving with the camera
	;in vehicles and flight take the camera's limit
		move.l	#32767,d1
		cmpi.w	#1,$7aae.w
		beq.s	.walklimit
		move.l	#VEHICLELIMIT,d1
.walklimit	moveq	#0,d2
.validate	move.l	12(a1,d2.w),d3
		sub.l	(a1,d2.w),d3
		bpl.s	.magnitude
		neg.l	d3
		bmi.s	.snap
.magnitude	cmp.l	d1,d3
		bgt.s	.snap
		addq.w	#4,d2
		cmpi.w	#12,d2
		bne.s	.validate
		bra.s	.record
.snap		movem.l	12(a1),d1-d3
		movem.l	d1-d3,(a1)
		move.b	35(a1),34(a1)
	;projectiles ($504D4) first appear one pass after spawning, already one velocity
	;step on: in the same scene start them one step back. Life $7FFF is static.
		cmpi.w	#SHOTFIRST,d0
		blo.s	.record
		cmpi.w	#SHOTLAST,d0
		bhi.s	.record
		move.w	$612a(a0),d1
		beq.s	.record
		cmpi.w	#$7fff,d1
		beq.s	.record
		move.l	$7ac4.w,d1
		cmp.l	_object_scene(pc),d1
		bne.s	.record
		lea	$614a(a0),a2
		moveq	#2,d2
.check		move.l	(a2),d1
		addi.l	#32767,d1
		cmpi.l	#2*32767,d1
		bhi.s	.record
		lea	$20(a2),a2
		dbra	d2,.check
		lea	$614a(a0),a2
		movea.l	a1,a4
		moveq	#2,d2
.step		move.l	(a2),d1
		sub.l	d1,(a4)+
		lea	$20(a2),a2
		dbra	d2,.step
.record		move.l	$73a8(a0),d1
		clr.b	d1
		move.l	d1,24(a1)
		move.l	$6fa8(a0),28(a1)
		move.w	d5,32(a1)
		clr.w	36(a1)
		move.l	(a1),d1			;static objects need no staging
		cmp.l	12(a1),d1
		bne.s	.changed
		move.l	4(a1),d1
		cmp.l	16(a1),d1
		bne.s	.changed
		move.l	8(a1),d1
		cmp.l	20(a1),d1
		bne.s	.changed
		move.b	34(a1),d1
		cmp.b	35(a1),d1
		beq.s	.skip
.changed	move.w	#1,36(a1)
.skip		dbra	d4,.next
		tst.w	(a6)
		bne.s	.draw
		lea	_object_scene(pc),a0
		move.l	$7ac4.w,(a0)
		bra.s	.draw
.reset		lea	_object_scene(pc),a0
		move.l	#-1,(a0)
.draw		move.w	_object_active(pc),d0
		beq.s	.native
		cmpi.w	#1,$7aae.w		;walking: nothing moves with the camera
		beq.s	.native
		bsr.w	_objectsortstage
.native		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		bsr.w	_objectnative
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		bsr.w	_objectsortrestore
		lea	_object_active(pc),a0
		clr.w	(a0)
		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		rts

; The pass sorts objects by distance from the drawn camera, so the order must use the
; drawn object positions too, or an object moving with the camera sorts a pass away from
; it. Write each recorded object's drawn position into the live tables for the sort and the
; models, saving the live one, restored after the pass. Vehicles, flight and space only.
_objectsortstage
		movea.l	_object_buffer(pc),a4
		lea	OBJECTSAVE(a4),a2
		moveq	#0,d3
		move.w	_object_alpha(pc),d6
		move.w	_pstate+4(pc),d7
		beq.w	.end
		sub.w	d7,d6			;scale back from the current pose
		move.w	_object_generation(pc),d5
		lea	$7d19.w,a3
		move.w	$7b4e.w,d4
		beq.w	.end
		subq.w	#1,d4
.next		moveq	#0,d0
		move.b	(a3)+,d0
		beq.w	.skip
		cmpi.w	#PROXYSLOT/4,d0
		beq.w	.skip
		move.w	d0,d1
		mulu.w	#40,d1
		lea	(a4,d1.l),a1
		cmp.w	32(a1),d5
		bne.w	.skip			;not recorded on this timeline
		add.w	d0,d0
		add.w	d0,d0
		movea.w	d0,a0
		tst.w	36(a1)
		bne.s	.moving
		move.l	$63a8(a0),d1
		cmp.l	12(a1),d1
		bne.s	.moving
		move.l	$67a8(a0),d1
		cmp.l	16(a1),d1
		bne.s	.moving
		move.l	$6ba8(a0),d1
		cmp.l	20(a1),d1
		beq.w	.skip
.moving		cmpi.w	#OBJECTSAVES,d3
		bhs.w	.end
		move.w	a0,(a2)
		move.l	$63a8(a0),2(a2)
		move.l	$67a8(a0),6(a2)
		move.l	$6ba8(a0),10(a2)
		lea	$63a8(a0),a5
		moveq	#0,d1
		moveq	#0,d2
.axis		move.l	12(a1,d2.w),d0
		sub.l	(a1,d2.w),d0
		bsr.w	_scalelong
		add.l	12(a1,d2.w),d0
		cmp.l	(a5),d0
		beq.s	.same
		move.l	d0,(a5)
		moveq	#1,d1
.same		lea	$400(a5),a5
		addq.w	#4,d2
		cmpi.w	#12,d2
		bne.s	.axis
		tst.w	d1
		beq.w	.skip
		lea	14(a2),a2
		addq.w	#1,d3
.skip		dbra	d4,.next
.end		lea	_object_saved(pc),a0
		move.w	d3,(a0)
		rts
_objectsortrestore
		move.w	_object_saved(pc),d3
		beq.s	.done
		movea.l	_object_buffer(pc),a2
		lea	OBJECTSAVE(a2),a2
		subq.w	#1,d3
.restore	movea.w	(a2)+,a0
		move.l	(a2)+,$63a8(a0)
		move.l	(a2)+,$67a8(a0)
		move.l	(a2)+,$6ba8(a0)
		dbra	d3,.restore
		lea	_object_saved(pc),a0
		clr.w	(a0)
.done		rts

; Stage the model's geometry, restored before it returns; the distance order and the
; nearest-object result before it saw _objectsortstage's positions. a0 = index * 4.
_objectmodel	movem.l	d0/a1,-(sp)
		move.w	_object_active(pc),d0
		beq.w	.native
		move.w	a0,d0
		beq.w	.native
		cmpi.w	#PROXYSLOT,d0
		beq.s	.native
		cmpi.w	#255*4,d0
		bhi.s	.native
		mulu.w	#10,d0
		movea.l	_object_buffer(pc),a1
		adda.l	d0,a1
		move.w	_object_generation(pc),d0
		cmp.w	32(a1),d0
		bne.s	.unrecorded
		tst.w	36(a1)
		bne.s	.moving
	;objects move after the drawing ($504D4): a pose recorded as static may already
	;be a pass ahead, so draw the recorded one
		move.l	$63a8(a0),d0
		cmp.l	12(a1),d0
		bne.s	.moving
		move.l	$67a8(a0),d0
		cmp.l	16(a1),d0
		bne.s	.moving
		move.l	$6ba8(a0),d0
		cmp.l	20(a1),d0
		bne.s	.moving
		cmpa.w	#HEADSLOTS,a0
		bhs.s	.native
		move.b	$77a8(a0),d0
		cmp.b	35(a1),d0
		beq.s	.native
.moving		movem.l	(sp)+,d0/a1
		bra.s	.stage
; A projectile spawned after the last pass's recording is not on the drawn timeline yet
; (its live pose is a pass ahead): presentations draw it as an empty model (opcode 0
; returns, $531AC), after the committed selection test.
.unrecorded	move.w	_inpresent(pc),d0
		beq.s	.native
		move.w	a0,d0
		cmpi.w	#SHOTFIRST,d0
		blo.s	.native
		cmpi.w	#SHOTLAST,d0
		bhi.s	.native
		move.w	$612a(a0),d0
		beq.s	.native
		cmpi.w	#$7fff,d0
		beq.s	.native
		movem.l	(sp)+,d0/a1
		rts
.native		movem.l	(sp)+,d0/a1
		bra.w	_modelnative
.stage		suba.w	#20,sp			;object pointer, XYZ, heading word, active word
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		lea	62(sp),a5
		clr.w	18(a5)
		move.w	a0,d0
		mulu.w	#10,d0
		movea.l	_object_buffer(pc),a1
		adda.l	d0,a1
		move.w	_object_alpha(pc),d6
		move.w	_pstate+4(pc),d7
		tst.w	d7
		beq.w	.draw
		cmp.w	d7,d6			;caught up: the recorded pose
		bls.s	.alpha
		move.w	d7,d6
.alpha		move.l	a0,(a5)
		move.l	$63a8(a0),4(a5)
		move.l	$67a8(a0),8(a5)
		move.l	$6ba8(a0),12(a5)
		move.w	#1,18(a5)
		moveq	#0,d2
		lea	$63a8(a0),a2
		move.w	d6,d5
		sub.w	d7,d6			;scale back from the current pose, as the camera
.position	move.l	12(a1,d2.w),d0
		sub.l	(a1,d2.w),d0
		bsr.w	_scalelong
		add.l	12(a1,d2.w),d0
		move.l	d0,(a2)
		lea	$400(a2),a2
		addq.w	#4,d2
		cmpi.w	#12,d2
		bne.s	.position
		cmpa.w	#HEADSLOTS,a0
		bhs.s	.draw
		move.b	$77a8(a0),16(a5)
		move.w	d5,d6
		moveq	#0,d1
		move.b	35(a1),d1
		sub.b	34(a1),d1
		ext.w	d1
		muls.w	d6,d1
		divs.w	d7,d1
		add.b	34(a1),d1
		move.b	d1,$77a8(a0)
.draw		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		bsr.w	_modelnative
		move.w	sr,-(sp)
		movem.l	d0/a0-a1,-(sp)
		lea	14(sp),a1
		tst.w	18(a1)
		beq.s	.done
		movea.l	(a1),a0
		move.l	4(a1),$63a8(a0)
		move.l	8(a1),$67a8(a0)
		move.l	12(a1),$6ba8(a0)
		cmpa.w	#HEADSLOTS,a0
		bhs.s	.done
		move.b	16(a1),$77a8(a0)
.done		movem.l	(sp)+,d0/a0-a1
		move.w	(sp)+,ccr
		adda.w	#20,sp
		rts
_modelnative	adda.l	(a4,d0.w),a4
		move.w	(a4),d7
		jmp	$53196

; The walking path $59670..$5979F: the sky heading and camera (Mercenary 3's $5A40A), the
; collision call, the camera after a collision rollback, and the object pass at the end
; (Mercenary 3 hooks the jsr $509F2 after it, which Damocles doesn't have).
_viewhooks	dc.l	$59670
		dc.w	_nativewalk-_viewhooks,$6000+($59692-($59670+8))
		dc.l	$5973c
		dc.w	_nativecollision-_viewhooks,$4e71
		dc.l	$59774
		dc.w	_rollbackcamera-_viewhooks,$4e71
		dc.l	$59798
		dc.w	_endwalk-_viewhooks,$4e71
		dc.l	$56358
		dc.w	_collisiontail-_viewhooks,0
		dc.l	0
; Bit 12 (Mercenary 3's P3): the vehicle path's sky block and camera $59824..$59863, its
; collision call $59900 and the jsr $505A8 after its objects $5991E; the space path's
; camera $5994E..$5995B and the jsr $505A8 after its scene $599A4.
_viewtransporthooks
		dc.l	$59824
		dc.w	_nativevehicle-_viewhooks,$6000+($59864-($59824+8))
		dc.l	$5994e
		dc.w	_nativespace-_viewhooks,$6000+($5995c-($5994e+8))
		dc.l	$59900
		dc.w	_nativecollision-_viewhooks,$4e71
		dc.l	$5991e
		dc.w	_endvehicle-_viewhooks,0
		dc.l	$599a4
		dc.w	_endvehicle-_viewhooks,0
		dc.l	0

_viewalpha	dc.w	0
_viewready	dc.w	0
_staged		dc.w	0			;the camera is a staged pose's
_viewpose	dcb.l	14,0			;pose $7AAE, navigation $799A, room $79A8
_viewspaceactive dc.w	0			;a logic pass draws space with the view's navigation
_committednav	dcb.l	3,0
_collisiononly	dc.w	0
_drawcollision	dc.w	0

_viewtime	move.w	$516cc,d6
		sub.w	_pstate(pc),d6
		move.w	_pstate+4(pc),d7
		cmp.w	d7,d6
		bls.s	.clamped
		move.w	d7,d6
.clamped	lea	_viewalpha(pc),a0
		move.w	d6,(a0)
		rts

; Stage the player, derive the camera, then put the committed pose back before
; returning to the game. d6/d7 is the alpha frozen at the publication. Without
; presentations in this pass's wait (_pstate+10), or when the pass took its whole length
; (alpha = ticks), the frame shows the committed pose: only remember it, and leave the
; committed camera in place (_staged clear). Staging alone would delay the view and add
; no frame (a machine whose passes take four fields or more).
_viewcamera	lea	_staged(pc),a0
		clr.w	(a0)
		move.w	_pstate+10(pc),d6
		beq.w	_rememberview
		move.w	_viewalpha(pc),d6
		cmp.w	_pstate+4(pc),d6
		bne.s	.stage
		bra.w	_rememberview
.stage		move.w	#1,(a0)
		movem.l	$7aae.w,d0-d7
		movem.l	d0-d7,-(sp)
		movem.l	$799a.w,d0-d2
		movem.l	d0-d2,-(sp)
		movem.l	$79a8.w,d0-d2
		movem.l	d0-d2,-(sp)
		move.w	_viewalpha(pc),d6
		move.w	_pstate+4(pc),d7
		bsr.w	_interpolateplayer
		bsr.w	_rememberview
		bsr.s	_deriveview
		movem.l	(sp)+,d0-d2
		movem.l	d0-d2,$79a8.w
		movem.l	(sp)+,d0-d2
		movem.l	d0-d2,$799a.w
		movem.l	(sp)+,d0-d7
		movem.l	d0-d7,$7aae.w
		rts

; The camera inputs from the pose, as the main loop derives them ($593F6, $59670, $59010).
_deriveview	cmpi.w	#2,$7aae.w
		beq.s	.space
		tst.w	$7aae.w
		bne.s	.camera
		move.w	$7aba.w,d1
		asr.w	#2,d1
		addi.w	#256,d1
		andi.w	#$3ff,d1
		move.w	d1,$7a22.w
_f3sky0	equ	*
		move.w	d1,$42c70
		move.w	$7ab2.w,d0
		asr.w	#2,d0
		andi.w	#$3ff,d0
		move.w	d0,$7a1e.w
.camera		jsr	$58ffc
		jsr	$59106
		jsr	$55d9c
		move.w	$7a1e.w,d0
		movea.l	$7aa6.w,a1
		add.w	$62ea(a1),d0
		andi.w	#$3ff,d0
_f3sky1	equ	*
		move.w	d0,$42c6c
		rts
.space		jsr	$59008
		jsr	$55d9c
		jmp	$42d14			;the space rotation matrix

_nativewalk	lea	_drawcollision(pc),a0
		clr.w	(a0)
		bra.s	_prepareview
; In place of the sky block, bsr.w $58FFC and bsr.w $57F60 (an animation step) at $59824
_nativevehicle	jsr	$58ffc
		jsr	$57f60
		bra.s	_prepareview
_nativespace	lea	_drawcollision(pc),a0
		clr.w	(a0)
_prepareview	lea	_staged(pc),a0
		clr.w	(a0)
		lea	_viewready(pc),a0
		move.w	#1,(a0)
		bra.w	_deriveview

; The publication has finished its field wait: sample the alpha once here, so crossing a
; field while the camera is prepared cannot change the interval.
_publishedview	move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		move.w	_viewready(pc),d0
		beq.s	.done
		bsr.w	_viewtime
		move.w	_inpresent(pc),d0
		beq.s	.native
		bsr.w	_interpolateplayer
		bsr.w	_rememberview
		bsr.w	_deriveview
		bra.s	.done
.native		cmpi.w	#2,$7aae.w
		beq.s	.space
		bsr.w	_viewcamera
		bra.s	.done
; Space: the scene ($52708) reads the navigation pose itself. Draw it with the view's,
; keeping the committed one for _spacescene and _endvehicle.
.space		lea	_committednav(pc),a0
		movem.l	$799a.w,d0-d2
		movem.l	d0-d2,(a0)
		bsr.w	_viewcamera
		move.w	_staged(pc),d0
		beq.s	.done
		lea	_viewspaceactive(pc),a0
		move.w	#1,(a0)
		movem.l	_viewpose+32(pc),d0-d2
		movem.l	d0-d2,$799a.w
.done		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		rts
_rollbackcamera	bra.w	_viewcamera

; In place of bsr.w $52CE4 / bra.w $5953C: the object pass, then the committed camera
; for the next pass's logic.
_endwalk	jsr	$52ce4
		lea	_viewready(pc),a0
		clr.w	(a0)
		move.w	_staged(pc),d0
		beq.s	.committed
		bsr.w	_deriveview
.committed	addq.l	#4,sp
		jmp	$5953c
; In place of the jsr $505A8 after a vehicle's objects ($5991E) or the space scene ($599A4)
_endvehicle	lea	_viewspaceactive(pc),a0
		tst.w	(a0)
		beq.s	.camera
		clr.w	(a0)
		movem.l	_committednav(pc),d0-d2
		movem.l	d0-d2,$799a.w
.camera		lea	_viewready(pc),a0
		clr.w	(a0)
		move.w	_staged(pc),d0
		beq.s	.committed
		bsr.w	_deriveview
.committed	jmp	$505a8

; The space scene $52708 is game logic as well as drawing: from the navigation pose it
; finds the nearest body, its distance in $791C (space movement reads it, $5897E) and
; pointer in $7924; unless its countdown $7B0A runs it copies the pointer to $7920 (the
; arrival, $59302) and sets the arrival flag $7A28 when the ship is close. A logic pass
; that drew it with the view's pose would feed that pose to the next pass: after the
; drawing, put the committed pose back and recompute those outputs from it (Mercenary 3's
; _spacescene). Presentations restore them anyway.
_spacescene	move.l	a0,-(sp)
		lea	_inpresent(pc),a0
		tst.w	(a0)
		bne.s	.native
		lea	_viewspaceactive(pc),a0
		tst.w	(a0)
		bne.s	.logic
.native		move.l	(sp)+,a0
		bra.w	_spacescene_call
.logic		clr.w	(a0)
		move.l	(sp)+,a0
		move.w	$7b0a.w,-(sp)
		move.w	$7a28.w,-(sp)
		bsr.w	_spacescene_call
		movem.l	d0-d7/a0-a6,-(sp)
		move.w	60(sp),$7a28.w		;undo a flag the view's pose set
		movem.l	_committednav(pc),d0-d2
		movem.l	d0-d2,$799a.w
		bsr.w	_deriveview		;the committed rotation: the search uses it
		lea	_staged(pc),a0
		clr.w	(a0)
		bsr.w	_spacenearest
		tst.w	62(sp)
		bne.s	.done			;the countdown ran: no arrival update
		move.l	$7924.w,$7920.w		;$52AB2..$52AD7
		movea.l	$7920.w,a0
		move.w	a0,d0
		beq.s	.done
		move.w	$791c.w,d0
		sub.w	24640(a0),d0
		cmpi.w	#-7,d0
		bpl.s	.done
		move.w	#-1,$7a28.w
.done		movem.l	(sp)+,d0-d7/a0-a6
		addq.l	#4,sp
		rts
_spacescene_call
		jmp	0

; One step of the scene's distance estimate ($527C0..$5282F, $52830..$5289F): \1 and \2
; are two log-coded components, \2 gets their combination. Uses d6/d7.
_SPACEHYPOT	MACRO
		cmp.l	\2,\1
		blt.s	.a\@
		exg	\1,\2
.a\@		move.l	\1,d6
		move.l	\2,d7
		swap	d6
		swap	d7
		sub.w	d6,d7
		cmpi.w	#11,d7
		bgt.s	.e\@
		asr.w	d7,\1
		add.w	\1,\2
		bpl.s	.p\@
		eor.l	d6,d7
		bmi.s	.m\@
		btst	#13,\2
		bne.s	.e\@
		asr.w	#1,\2
		addi.l	#65536,\2
		bra.s	.e\@
.l\@		asl.w	#1,\2
		subi.l	#65536,\2
.m\@		btst	#12,\2
		bne.s	.l\@
		bra.s	.e\@
.p\@		bne.s	.q\@
		addi.l	#-1044480,\2
		bra.s	.e\@
.q\@		eor.l	d6,d7
		bmi.s	.r\@
		btst	#13,\2
		beq.s	.e\@
		asr.w	#1,\2
		addi.l	#65536,\2
		bra.s	.e\@
.s\@		asl.w	#1,\2
		subi.l	#65536,\2
.r\@		btst	#12,\2
		beq.s	.s\@
.e\@		andi.w	#-2,\2
		ENDM

; The nearest-body search of $52710..$528C1 with the committed navigation pose,
; instruction for instruction, without the drawing list. Its rotation ($564C6, through
; the matrix at $42C20) stores the bodies' view coordinates as the native pass leaves them.
_spacenearest	move.l	#$201000,$791c.w
		movea.l	$7c0e.w,a0
		movea.l	$799a.w,a1
		movea.l	$799e.w,a2
		movea.l	$79a2.w,a3
		movea.l	#$64000,a5
		movea.l	#$60000,a6
.body		move.l	24384(a0),d3
		sub.l	a1,d3
		move.l	25194(a0),d4
		bmi.w	.next
		sub.l	a2,d4
		move.l	24512(a0),d5
		sub.l	a3,d5
		exg	d3,d1
		jsr	$4b1d8
		exg	d3,d1
		exg	d4,d1
		jsr	$4b1d8
		exg	d4,d1
		exg	d5,d1
		jsr	$4b1d8
		exg	d5,d1
_f3sky2	equ	*
		movea.l	#$42c20,a4
		jsr	$564c6
		move.l	2112(a0),d0
		move.l	1472(a0),d1
		move.l	832(a0),d2
		move.w	(a5,d0.w),d0
		add.l	d0,d0
		ror.w	#4,d0
		andi.w	#$1ffe,d0
		move.w	(a6,d0.w),d0
		move.w	(a5,d1.w),d1
		add.l	d1,d1
		ror.w	#4,d1
		andi.w	#$1ffe,d1
		move.w	(a6,d1.w),d1
		move.w	(a5,d2.w),d2
		add.l	d2,d2
		ror.w	#4,d2
		andi.w	#$1ffe,d2
		move.w	(a6,d2.w),d2
		_SPACEHYPOT d0,d1
		_SPACEHYPOT d1,d2
		move.w	(a5,d2.w),d2
		asr.l	#1,d2
		lsr.w	#4,d2
		andi.w	#$ffe,d2
		move.w	(a6,d2.w),d2
		move.l	d2,5568(a0)
		cmp.l	$791c.w,d2
		bpl.s	.next
		move.l	d2,$791c.w
		move.l	a0,$7924.w
.next		subq.w	#4,a0
		move.w	a0,d0
		bpl.w	.body
		rts

; The collision routine $55F2E draws the buildings it tests ($56352): decide with the
; committed camera, draw with the presented one.
_nativecollision
		lea	_drawcollision(pc),a0
		clr.w	(a0)
		move.w	_staged(pc),d0
		beq.s	.committed
		bsr.w	_deriveview
.committed	lea	_collisiononly(pc),a0
		move.w	#1,(a0)
		jsr	$55f2e
		lea	_collisiononly(pc),a0
		clr.w	(a0)
		bsr.w	_viewcamera
		bsr.s	_drawbuildings
		move.b	$794a.w,d0
		rts
; Over cmpi.w #$8000,d3 / beq.s (rts) at $56358; the loop's back edge enters at $56356.
_collisiontail	addq.l	#4,sp
		move.w	_collisiononly(pc),d0
		bne.s	.done
		cmpi.w	#-32768,d3
		beq.s	.return
		jmp	$5635e
.done		lea	_drawcollision(pc),a0
		move.w	#1,(a0)
.return		rts
_drawbuildings	move.w	_drawcollision(pc),d0
		beq.s	.done
		jmp	$56352
.done		rts

; Model and secondary-view code reads the live pose: give it the camera's world,
; navigation and room-local pose, restored before the game's logic runs.
_rememberview	lea	_viewpose(pc),a0
		movem.l	$7aae.w,d0-d7
		movem.l	d0-d7,(a0)
		movem.l	$799a.w,d0-d2
		movem.l	d0-d2,32(a0)
		movem.l	$79a8.w,d0-d2
		movem.l	d0-d2,44(a0)
		lea	_viewready(pc),a0
		move.w	#1,(a0)
		rts

_VIEWDRAW	MACRO
		suba.w	#56,sp
		move.w	sr,-(sp)
		movem.l	d0-d7/a0-a1,-(sp)
		lea	42(sp),a1
		movem.l	$7aae.w,d0-d7
		movem.l	d0-d7,(a1)
		movem.l	$799a.w,d0-d2
		movem.l	d0-d2,32(a1)
		movem.l	$79a8.w,d0-d2
		movem.l	d0-d2,44(a1)
		move.w	_viewready(pc),d0
		beq.s	.native
		lea	_viewpose(pc),a0
		movem.l	(a0),d0-d7
		movem.l	d0-d7,$7aae.w
		movem.l	32(a0),d0-d2
		movem.l	d0-d2,$799a.w
		movem.l	44(a0),d0-d2
		movem.l	d0-d2,$79a8.w
.native		movem.l	(sp)+,d0-d7/a0-a1
		move.w	(sp)+,ccr
\1		jsr	0
		move.w	sr,-(sp)
		movem.l	d0-d7/a0,-(sp)
		lea	38(sp),a0
		movem.l	(a0),d0-d7
		movem.l	d0-d7,$7aae.w
		movem.l	32(a0),d0-d2
		movem.l	d0-d2,$799a.w
		movem.l	44(a0),d0-d2
		movem.l	d0-d2,$79a8.w
		movem.l	(sp)+,d0-d7/a0
		move.w	(sp)+,ccr
		adda.w	#56,sp
		rts
		ENDM
_viewobjects	_VIEWDRAW _viewobjects_call
_viewscene	_VIEWDRAW _viewscene_call

; The presented pose: the last pass's pose ($7AAE: mode, X, Y, Z longs, the angles at
; +16..+20, the floor and model words at +22/+24) moved back toward the one before it
; (_previous) by d6 - d7 of d7 fields. Mode, floor or model changes, rooms (walking with
; $7B34 not negative) and jumps (a height change over 1,024, a horizontal one over 16,383) snap.
_interpolateplayer
		move.w	_pstate+2(pc),d0
		beq.w	.done
		cmpi.w	#1,$7aae.w
		bne.s	.outside
		tst.w	$7b34.w
		bpl.w	.done
.outside	lea	_previous(pc),a0
		lea	$7aae.w,a1
		move.l	(a1),d0
		cmp.l	(a0),d0
		bne.w	.done
		move.l	22(a1),d0
		cmp.l	22(a0),d0
		bne.w	.done
		move.l	24(a1),d0
		cmp.l	24(a0),d0
		bne.w	.done
		sub.w	d7,d6
		cmpi.w	#1,(a1)
		bne.s	.vehicle
		move.l	8(a1),d0
		sub.l	8(a0),d0
		bpl.s	.height
		neg.l	d0
.height		cmpi.l	#1024,d0
		bgt.w	.done
		move.l	#16383,d3
		bra.s	.limit
.vehicle	btst	#4,_custom1+2(pc)
		beq.w	.done
		move.l	#VEHICLELIMIT,d3
.limit		moveq	#2,d5
		moveq	#4,d4
.validate	move.l	(a1,d4.w),d0
		sub.l	(a0,d4.w),d0
		asl.l	#4,d0
		asr.l	#4,d0
		cmp.l	d3,d0
		bgt.w	.done
		neg.l	d0
		cmp.l	d3,d0
		bgt.w	.done
		addq.w	#4,d4
		dbra	d5,.validate
		moveq	#2,d5
		moveq	#4,d4
.position	move.l	(a1,d4.w),d0
		sub.l	(a0,d4.w),d0
		bsr.w	_scalelong
		add.l	d0,(a1,d4.w)
		cmpi.w	#1,(a1)
		bne.s	.spaceposition
		btst	#0,_custom1+1(pc)	;bit 16 (P2): the room-local XYZ words
		beq.s	.next
		lea	$79a4.w,a2
		add.w	d0,(a2,d4.w)
		bra.s	.next
.spaceposition	cmpi.w	#2,(a1)
		bne.s	.next
		lea	$7996.w,a2		;space: the navigation pose too
		add.l	d0,(a2,d4.w)
.next		addq.w	#4,d4
		dbra	d5,.position
		moveq	#2,d5
.angle		move.w	(a1,d4.w),d0
		sub.w	(a0,d4.w),d0
		addi.w	#$200,d0
		andi.w	#$3ff,d0
		subi.w	#$200,d0
		muls.w	d6,d0
		divs.w	d7,d0
		add.w	d0,(a1,d4.w)
		andi.w	#$3ff,(a1,d4.w)
		addq.w	#2,d4
		dbra	d5,.angle
.done		rts

VEHICLELIMIT	= $ffffff

; d0.l = d0.l * d6.w / d7.w, truncated toward zero. |d0| < 2^27, |d6| <= d7, 0 < d7 <= 8.
_scalelong	movem.l	d1-d3,-(sp)
		moveq	#0,d3
		tst.l	d0
		bpl.s	.positive
		neg.l	d0
		not.w	d3
.positive	move.w	d6,d1
		bpl.s	.factor
		neg.w	d1
		not.w	d3
.factor		move.l	d0,d2
		swap	d2
		mulu.w	d1,d2
		mulu.w	d1,d0
		swap	d2
		clr.w	d2
		add.l	d2,d0
		move.l	d0,d2
		clr.w	d2
		swap	d2
		divu.w	d7,d2
		move.w	d2,d1
		move.w	d0,d2
		divu.w	d7,d2
		swap	d1
		move.w	d2,d1
		move.l	d1,d0
		tst.w	d3
		beq.s	.done
		neg.l	d0
.done		movem.l	(sp)+,d1-d3
		rts

; The head of each pass in place of _logicgate. Walking passes ($7AAE = $7A8E = 1), and
; with bit 12 vehicle (0) and space (2) passes in their own mode, start four fields apart;
; the opening's replayed space passes (bit 24) on the replay timeline (_replaygate). While
; waiting, a presentation is drawn when there is time for one (with one field left only
; if the last one fitted a field), unless the player walks in an enclosed room ($7B34
; not negative; only walking sets it). A replayed pass that a presentation made late is charged exactly its length, so the replay keeps
; its clock. Other passes go to the logic gate.
_presentgate	move.w	sr,-(sp)
		movem.l	d0-d7/a0-a6,-(sp)
		lea	_viewready(pc),a0
		clr.w	(a0)
		lea	_pstate(pc),a5
		clr.w	10(a5)
		clr.w	12(a5)
		move.w	#4,8(a5)
		move.w	$7aae.w,d0
		cmp.w	$7a8e.w,d0
		bne.w	.other
		cmpi.w	#1,d0
		beq.s	.timeline
		btst	#4,_custom1+2(pc)
		beq.w	.other
		cmpi.w	#2,d0
		bhi.w	.other
		bne.s	.timeline
		tst.w	$7a0c.w
		beq.s	.timeline
		btst	#0,_custom1(pc)
		beq.s	.timeline
		move.w	#1,12(a5)		;a paced replay space pass
		bra.s	.modeok
.timeline	lea	_replaystamp(pc),a0
		clr.w	4(a0)
.modeok		cmp.w	_previous(pc),d0
		bne.w	.first
		tst.w	2(a5)
		beq.w	.first
		tst.w	12(a5)
		beq.s	.check
		move.w	_replaystamp+4(pc),d1
		beq.w	.first
.check		move.w	$516cc,d0		;d0 = the fields left
		tst.w	12(a5)
		bne.s	.replayleft
		sub.w	(a5),d0
		sub.w	8(a5),d0
		neg.w	d0
		bra.s	.left
.replayleft	sub.w	_replaystamp(pc),d0
		neg.w	d0
.left		ble.s	.ready
		cmpi.w	#1,d0
		bne.s	.screen
		cmpi.w	#1,6(a5)
		bhi.s	.waitfield
.screen		cmpi.w	#1,$7aae.w		;the room word $7B34 is the walking path's
		bne.s	.render
		tst.w	$7b34.w
		bmi.s	.render
.waitfield	move.w	$516cc,d0
.wait		cmp.w	$516cc,d0
		beq.s	.wait
		bra.s	.check
.render		move.w	$516cc,-(sp)
		bsr.w	_present
		lea	_pstate(pc),a5
		move.w	$516cc,d0
		sub.w	(sp)+,d0
		move.w	d0,6(a5)
		move.w	#1,10(a5)
		bra.s	.check
.ready		tst.w	12(a5)
		bne.s	.replayready
		move.w	$516cc,d0
		sub.w	(a5),d0			;the elapsed fields
		tst.w	10(a5)
		beq.s	.elapsed
		tst.w	$7a0c.w
		beq.s	.elapsed
		btst	#0,_custom1(pc)
		beq.s	.elapsed
		move.w	8(a5),d0		;a replay late after a presentation: its length
		add.w	d0,(a5)
		move.w	d0,$5162e
		bra.s	.stamped
.elapsed	move.w	d0,$5162e
		bra.s	.accept
.replayready	tst.w	10(a5)
		bne.s	.late
		bsr.w	_replaygate
		bra.s	.charged
.late		lea	_replaystamp(pc),a0	;late after a presentation: on the timeline
		move.l	_pacespace(pc),d1
		move.w	(a0),d2
		bsr.w	_replaycharge
.charged	lea	_pstate(pc),a5
		move.w	_replaystamp+6(pc),(a5)
		move.w	$5162e,d0
		bra.s	.stamped
.first		tst.w	12(a5)
		beq.s	.native
		bsr.w	_replaygate
		lea	_pstate(pc),a5
.native		move.w	$5162e,d0
.accept		move.w	$516cc,(a5)
.stamped	move.w	#1,2(a5)
		lea	_logicstamp(pc),a0
		clr.w	2(a0)
		moveq	#4,d1			;the game's minimum; replay space passes their own
		tst.w	12(a5)
		beq.s	.min
		moveq	#1,d1
.min		cmp.w	d1,d0
		bge.s	.minok
		move.w	d1,d0
.minok		cmpi.w	#8,d0
		ble.s	.maxok
		moveq	#8,d0
.maxok		move.w	d0,4(a5)
		lea	$7aae.w,a0
		lea	_previous(pc),a1
		movem.l	(a0),d0-d7
		movem.l	d0-d7,(a1)
		bra.s	.done
.other		bsr.w	_gatepass
		lea	_pstate(pc),a5
		clr.w	2(a5)
.done		movem.l	(sp)+,d0-d7/a0-a6
		move.w	(sp)+,ccr
		move.w	$7e1a.w,d7
		addq.w	#2,d7
		rts

_pstate		dc.w	0,0,4,2,4,0,0		;stamp, valid, ticks, last cost, pass fields, presented, replay space
_previous	dcb.l	8,0			;the pose block $7AAE of the last pass

; The pass counter $7AE8 counts logic passes only; VERIFY counts publications.
		IFD VERIFY
		dc.b	'DMPUB001'
_presentcount	dc.w	0
		ENDC
_inpresent	dc.w	0
_pubcount	move.l	a0,-(sp)
		lea	_inpresent(pc),a0
		IFD VERIFY
		addq.w	#1,-2(a0)
		ENDC
		tst.w	(a0)
		bne.s	.presentation
		addq.w	#1,$7ae8.w
.presentation	move.l	(sp)+,a0
		bsr.w	_publishedview
		move.w	$5162c,d1
		rts

; The walking path's drawing ($59670..$5979B) from the staged pose: camera, sights,
; publication, clear, palette, scene, the collision routine's buildings, the objects.
_present
		IFD VERIFY
		bsr.w	_verify_before
		ENDC
		bsr.w	_savepresent
		lea	_inpresent(pc),a0
		move.w	#1,(a0)
		lea	_viewready(pc),a0
		move.w	#1,(a0)
		cmpi.w	#1,$7aae.w
		bne.w	.transport
		jsr	$58ffc
		move.w	$7a1e.w,d0
		movea.l	$7aa6.w,a1
		add.w	$62ea(a1),d0
		andi.w	#$3ff,d0
_f3sky3	equ	*
		move.w	d0,$42c6c
		jsr	$59106
		jsr	$55d9c
		jsr	$511ee			;the sights
		jsr	$599d0			;the publication
		jsr	$59db8			;clear
		jsr	$42d14
		jsr	$42d18
		movea.l	$7c18.w,a0
		move.w	$7c86.w,$10(a0)
		move.w	$7a1a.w,d0
		tst.w	$78a6.w
		beq.s	.palette
		move.w	$7c88.w,d0
.palette	move.w	d0,$20(a0)
		move.w	$7aee.w,$1c(a0)
		move.w	#$ca8,$1e(a0)
		move.w	#$864,$1a(a0)
		jsr	$4ff40
		jsr	$52b84			;the scene setup
		bsr.w	_drawbuildings
		jsr	$545ec
		jsr	$56420
		jsr	$52ce4			;the objects
		bra.s	.restore
.transport	bsr.w	_presenttransport
.restore	lea	_viewready(pc),a0
		clr.w	(a0)
		bsr.w	_restorepresent
		lea	_inpresent(pc),a0
		clr.w	(a0)
		IFD VERIFY
		bsr.w	_verify_after
		ENDC
		rts

; Bit 12: the vehicle path's drawing ($59824..$5991D) and the space path's ($5994E..$599A3)
; without their logic: the animation step $57F60, the ground and sky state ($546C6,
; $4FEEA), the collision's own result and the pass's end.
_presenttransport
		cmpi.w	#2,$7aae.w
		beq.w	.space
		move.w	$7aba.w,d1
		asr.w	#2,d1
		addi.w	#256,d1
		andi.w	#$3ff,d1
		move.w	d1,$7a22.w
_f3sky4	equ	*
		move.w	d1,$42c70
		move.w	$7ab2.w,d0
		asr.w	#2,d0
		andi.w	#$3ff,d0
		move.w	d0,$7a1e.w
		movea.l	$7aa6.w,a1
		add.w	$62ea(a1),d0
		andi.w	#$3ff,d0
_f3sky5	equ	*
		move.w	d0,$42c6c
		jsr	$58ffc
		jsr	$59106
		jsr	$511ee			;the sights
		jsr	$599d0			;the publication
		jsr	$59db8			;clear
		jsr	$55d9c
		jsr	$42d14
		jsr	$42d18
		movea.l	$7c18.w,a0
		move.w	$7c86.w,$10(a0)
		move.w	$7aee.w,$1c(a0)
		move.w	#$864,$1a(a0)
		tst.w	$78a6.w
		bne.s	.interior
		tst.w	$7aaa.w
		beq.s	.interior
		move.w	$7a1a.w,$20(a0)
		move.w	#$ca8,$1e(a0)
		jsr	$4ff40
		jsr	$52b84			;the scene setup
		bra.s	.objects
.interior	move.w	$7a1a.w,d0
		tst.w	$78a6.w
		bne.s	.colour
		tst.w	$7a30.w
		beq.s	.setcolour
.colour		move.w	$7c88.w,d0
.setcolour	move.w	d0,$1e(a0)
		jsr	$4fd84
		jsr	$52b84
		jsr	$59a8c
.objects	bsr.w	_drawbuildings
		jsr	$545ec
		tst.w	$7a30.w
		bne.s	.models
		jsr	$56420
.models		jmp	$52ce4			;the objects
.space		jsr	$511ee
		jsr	$599d0
		movea.l	$7c18.w,a0
		move.w	#2,$10(a0)
		move.w	#$eee,$1e(a0)
		move.w	#$822,$1c(a0)
		move.w	#$864,$1a(a0)
		jsr	$59db8
		jsr	$50006
		jmp	$52708			;the space scene, its native entry

_savepresent	lea	_restore_ranges(pc),a2
		movea.l	_restore_buffer(pc),a1
.next		move.l	(a2)+,d0
		beq.s	.done
		movea.l	d0,a0
		move.w	(a2)+,d0
		btst	#0,_custom1+2(pc)
		beq.s	.words
		bsr.s	_copylongs
		bra.s	.next
.words		move.w	(a0)+,(a1)+
		dbra	d0,.words
		bra.s	.next
.done		rts
_restorepresent	lea	_restore_ranges(pc),a2
		movea.l	_restore_buffer(pc),a0
.next		move.l	(a2)+,d0
		beq.s	.done
		movea.l	d0,a1
		move.w	(a2)+,d0
		btst	#0,_custom1+2(pc)
		beq.s	.words
		bsr.s	_copylongs
		bra.s	.next
.words		move.w	(a0)+,(a1)+
		dbra	d0,.words
		bra.s	.next
.done		rts

; Bit 8: range lengths are words minus one; 32 bytes a loop, then longs and a last word.
; The gate saves every register used here.
_copylongs	addq.w	#1,d0
		move.w	d0,d1
		lsr.w	#4,d0
		beq.s	.pairs
		subq.w	#1,d0
.bulk		movem.l	(a0)+,d2-d7/a3-a4
		movem.l	d2-d7/a3-a4,(a1)
		lea	32(a1),a1
		dbra	d0,.bulk
.pairs		move.w	d1,d0
		andi.w	#15,d0
		lsr.w	#1,d0
		beq.s	.tail
		subq.w	#1,d0
.loop		move.l	(a0)+,(a1)+
		dbra	d0,.loop
.tail		btst	#0,d1
		beq.s	.done
		move.w	(a0)+,(a1)+
.done		rts

		IFD VERIFY
_verify_before	nop
		rts
		dc.b	'DMBEFORE'
_verify_after	nop
		rts
		dc.b	'DMAFTER!'
		ENDC

; What the walking, vehicle and space paths' drawing stores (tools/write_audit.py
; --window over the walk route and the opening's flight, SKIP= the vehicle path's logic),
; whole for the scratch $340..$5F3F as in Mercenary 3, merged over gaps without live
; state, and the pose blocks the interpolation stages. Live and not restored: the display
; pointers ($42C00, $7C16..$7C1B), the copper lists' colours and the drawing list
; ($8ED4..$9051), the bitmaps, the stack and what the interrupts write (write_audit.py
; --irq: the clock $793C, $787A, $7886, $7B98..$7BA3, $7BE6, $7BF6, $7C0C, $7E1A,
; $62EA..$6369, $4B394).
_restore_ranges
		dc.l	$c0
		dc.w	$7			;$000c0..$000cf
		dc.l	$340
		dc.w	$2dff			;$00340..$05f3f
		dc.l	$7882
		dc.w	$0			;$07882..$07883
		dc.l	$791c
		dc.w	$5			;$0791c..$07927
		dc.l	$797e
		dc.w	$1f			;$0797e..$079bd
		dc.l	$79f0
		dc.w	$2f			;$079f0..$07a4f
		dc.l	$7a8e
		dc.w	$61			;$07a8e..$07b51
		dc.l	$7b86
		dc.w	$5			;$07b86..$07b91
		dc.l	$7be2
		dc.w	$0			;$07be2..$07be3
		dc.l	$7c12
		dc.w	$1			;$07c12..$07c15
		dc.l	$7c86
		dc.w	$0			;$07c86..$07c87
		dc.l	$b21c
		dc.w	$0			;$0b21c..$0b21d
		dc.l	$c4c0
		dc.w	$21			;$0c4c0..$0c503
		dc.l	$c988
		dc.w	$3f			;$0c988..$0ca07, a clipped polygon's points
		dc.l	$cd34
		dc.w	$0			;$0cd34..$0cd35
		dc.l	$3e414
		dc.w	$b			;$3e414..$3e42b
_restore_projection
		dc.l	$42c04
		dc.w	$38			;$42c04..$42c75 (F3: its copy)
		dc.l	$459ba
		dc.w	$7			;$459ba..$459c9
		dc.l	$4f072
		dc.w	$a			;$4f072..$4f087
		dc.l	$4f316
		dc.w	$4			;$4f316..$4f31f
		dc.l	$4f364
		dc.w	$1			;$4f364..$4f367
		dc.l	$500c4
		dc.w	$1e			;$500c4..$50101
		dc.l	$5162c
		dc.w	$1			;$5162c..$5162f
		dc.l	$5203c
		dc.w	$1			;$5203c..$5203f
		dc.l	$52caa
		dc.w	$1			;$52caa..$52cad
		dc.l	$52fd0
		dc.w	$8			;$52fd0..$52fe1
		dc.l	$53636
		dc.w	$0			;$53636..$53637
		dc.l	$53a8e
		dc.w	$4			;$53a8e..$53a97
		dc.l	$53cb0
		dc.w	$1			;$53cb0..$53cb3
		dc.l	$5b2e4
		dc.w	$b			;$5b2e4..$5b2fb
_restore_slave	dc.l	0			;_cliplimit.._octant (B2), set at install
		dc.w	3
		dc.l	0
_restore_buffer	dc.l	0

;----------------------------------------------------------------------
; Custom1 bit 1, AGA: 64-bit bitplane fetch. The game's two copper lists that set the
; fetch window ($517C4, $51808) end it at $b8; their planes are 8-byte aligned.

_Fmode		btst	#1,_custom1+3(pc)
		beq.s	.done
		move.w	$dff07c,d0		;LISAID
		cmp.b	#$f8,d0
		bne.s	.done
		move.w	#$b8,$517ce
		move.w	#$b8,$51812
		move.w	#3,$dff1fc		;FMODE
.done		rts

;----------------------------------------------------------------------
; The delay at $50A24 counted 327,680 subq/bne (45 fields on the A500, 2 on the 68040):
; DELAYLINES raster lines instead, then the replaced restore of the copper list.

_Delay		move.l	d1,-(sp)
		move.l	#DELAYLINES,d0
.line		move.b	$dff006,d1
.same		cmp.b	$dff006,d1
		beq.s	.same
		subq.l	#1,d0
		bne.s	.line
		move.l	(sp)+,d1
		move.l	d1,$7c14.w
		rts

;----------------------------------------------------------------------
; d0 = offset, d1 = size, a0 = destination; disk 1

_DiskLoad	moveq	#1,d2
		movea.l	_resload(pc),a2
		jmp	(resload_DiskLoad,a2)

_Rts		rts

_AckVertb	bsr.s	_Keyboard
		move.w	#INTF_VERTB,$dff09c
		move.w	#INTF_VERTB,$dff09c
		nop
		nop
		rts

_AckAud1	bsr.s	_Keyboard
		move.w	#INTF_AUD1,$dff09c
		move.w	#INTF_AUD1,$dff09c
		nop
		nop
		rts

_Int68		bsr.s	_Keyboard
		move.w	#INTF_PORTS,$dff09c
		move.w	#INTF_PORTS,$dff09c
		nop
		nop
		rte

;----------------------------------------------------------------------
; polls the keyboard: the key at $8, $ff at $9; quit and the trainer key

_Keyboard	movem.l	d0-d1/a0,-(sp)
		move.w	#INTF_SETCLR|INTF_PORTS,$dff09a
		lea	$bfe001,a0
		btst	#3,($d00,a0)		;ciaicr SP
		beq.s	.end
		move.w	#INTF_PORTS,$dff09c
		move.b	($c00,a0),d0		;ciasdr
		ori.b	#$40,($e00,a0)		;ciacra output: handshake
		move.w	d0,-(sp)
		ror.b	#1,d0
		not.b	d0
		cmp.b	_keyexit(pc),d0
		beq.s	_Quit
		cmp.b	#$78,d0			;reset warning
		beq.s	_Quit
		cmp.b	#$46,d0			;Del: the time trainer
		bne.s	.hand
		move.l	#$4e714e71,d0
		move.l	d0,$51bd6
		move.l	d0,$51bae
		move.l	d0,$51bb2
.hand		moveq	#2,d0			;three raster lines
.line		move.b	$dff006,d1
.same		cmp.b	$dff006,d1
		beq.s	.same
		dbf	d0,.line
		andi.b	#~$40,($e00,a0)
		move.w	(sp)+,d0
		move.b	d0,($8).w
		moveq	#-1,d1
		move.b	d1,($9).w
.end		movem.l	(sp)+,d0-d1/a0
		rts

_Quit		move.l	#TDREASON_OK,-(sp)
		movea.l	_resload(pc),a0
		jmp	(resload_Abort,a0)

;----------------------------------------------------------------------
; the game's load: a0 = buffer, cleared when there is no saved game

_Load		movem.l	d0-a6,-(sp)
		movea.l	a0,a1
		clr.l	(a1)
		bsr.s	_SaveName
		move.l	a1,-(sp)
		jsr	(resload_GetFileSize,a2)
		movea.l	(sp)+,a1
		cmp.l	#SAVESIZE,d0
		bne.s	.audio
		bsr.s	_SaveName
		jsr	(resload_LoadFile,a2)
.audio		move.w	#DMAF_AUD2,$dff096
		moveq	#0,d0
		move.l	d0,$dff0a8
		move.l	d0,$dff0b8
		move.l	d0,$dff0c8
		move.l	d0,$dff0d8
		movem.l	(sp)+,d0-a6
		moveq	#0,d0
		rts

_Save		movem.l	d0-a6,-(sp)
		bsr.s	_SaveName
		lea	($6140).w,a1
		move.l	#SAVESIZE,d0
		jsr	(resload_SaveFile,a2)
		movem.l	(sp)+,d0-a6
		jmp	$54f54

; a0 = "Mercenary2.save<n>" for the slot at $55027, a2 = resload

_SaveName	move.b	$55027,d0
		lsr.b	#1,d0
		subq.b	#1,d0
		ori.b	#"0",d0
		lea	_savename(pc),a0
		move.b	d0,(15,a0)
		movea.l	_resload(pc),a2
		rts

;----------------------------------------------------------------------

_copper		dc.w	diwstrt,$2c81
		dc.w	diwstop,$f4c1
		dc.w	ddfstrt,$0038
		dc.w	ddfstop,$00d0
		dc.w	bplcon0,$4200
		dc.w	bplcon1,0
		dc.w	bplcon2,0
		dc.w	bpl1mod,0
		dc.w	bpl2mod,0
		dc.w	bplpt+0,$0004,bplpt+2,$8000
		dc.w	bplpt+4,$0004,bplpt+6,$a000
		dc.w	bplpt+8,$0004,bplpt+10,$c000
		dc.w	bplpt+12,$0004,bplpt+14,$e000
		dc.w	$ffff,$fffe

_tags		dc.l	WHDLTAG_ATTNFLAGS_GET
_attnflags	dc.l	0
		dc.l	WHDLTAG_CUSTOM5_GET
_enhanced	dc.l	0
		dc.l	WHDLTAG_CUSTOM1_GET
_custom1	dc.l	0
		dc.l	TAG_DONE
_resload	dc.l	0
_savename	dc.b	"Mercenary2.save",0,0,0
		EVEN
_cliplimit	dc.w	0
_switch		dc.w	0
_octant		dc.l	0
_item1		dc.l	0
_item2		dc.l	0
_logicstamp	dc.w	0,0			;VERTB of the last gated pass, valid
_replaystamp	dc.l	0			;the next replay pass's start, 16.16
		dc.w	0,0			;valid, VERTB of the last replay pass
_pacespace	dc.l	PACESPACE

; The version string (docs/releasing.md); last, so every other byte keeps its offset.
		dc.b	"$VER: Damocles.slave 2.0b (30.11.2026)",0
