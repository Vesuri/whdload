; F29 Retaliator imager by DJ Mike

		incdir	Includes:
		include	RawDIC.i


		SLAVE_HEADER
		dc.b	5				; Slave version
		dc.b	0				; Slave flags
		dc.l	.diskUS				; Pointer to the first disk structure
		dc.l	.text				; Pointer to the text displayed in the imager window


		dc.b	"$VER: "
.text		dc.b	"F-29 Retaliator imager v1.0",10
		dc.b	"by DJ Mike "
		dc.b	"(19.11.2025)",0
		dc.b	0
		cnop	0,4

; US version first
.diskUS		dc.l	0				; Pointer to next disk structure
		dc.w	1				; Disk structure version
		dc.w	0				; Disk flags
		dc.l	_TrackList			; List of tracks which contain data
		dc.l	0				; UNUSED, ALWAYS SET TO 0!
		dc.l	FL_NULL				; List of files to be saved
		dc.l	_CRC_US				; Table of certain tracks with CRC values
		dc.l	.disk1				; Alternative disk structure, if CRC failed
		dc.l	0				; Called before a disk is read
		dc.l	_SaveFiles_US			; Called after a disk has been read

; All 2-disk versions
.disk1		dc.l	.disk2				; Pointer to next disk structure
		dc.w	1				; Disk structure version
		dc.w	0				; Disk flags
		dc.l	_TrackList			; List of tracks which contain data
		dc.l	0				; UNUSED, ALWAYS SET TO 0!
		dc.l	FL_NULL				; List of files to be saved
		dc.l	0				; Table of certain tracks with CRC values
		dc.l	0				; Alternative disk structure, if CRC failed
		dc.l	0				; Called before a disk is read
		dc.l	_SaveFiles_PAL_D1			; Called after a disk has been read

.disk2		dc.l	0				; Pointer to next disk structure
		dc.w	1				; Disk structure version
		dc.w	0				; Disk flags
		dc.l	_TrackList			; List of tracks which contain data
		dc.l	0				; UNUSED, ALWAYS SET TO 0!
		dc.l	FL_NULL				; List of files to be saved
		dc.l	0				; Table of certain tracks with CRC values
		dc.l	0				; Alternative disk structure, if CRC failed
		dc.l	0				; Called before a disk is read
		dc.l	_SaveFiletable			; Called after a disk has been read

TRACKSIZE	equ	$1600

_TrackList	
		TLENTRY	0,0,TRACKSIZE,SYNC_STD,DMFM_STD
		TLENTRY	1,1,TRACKSIZE,SYNC_STD,DMFM_NULL	; RN copylock
		TLENTRY	2,159,TRACKSIZE,SYNC_STD,DMFM_STD
		TLEND

; both disks contain loader+game exes.

; offset $2c00 on each disk contains filetable
; spec:
; 0.l = filename hash
; 4.l = file size
; files start from offset $36a00 (i.e. after exes) and are contiguous

_loader		dc.b	"loader",0
_loader_us	dc.b	"loader_us",0
_game		dc.b	"game",0
_game_us	dc.b	"game_us",0
_Pilot		dc.b	"pilot.save",0
_Highs		dc.b	"highs.save",0
		even

; CRC for US version
; Check track 4 as this also allows Skid Row crack to work. (CRC is $4d61 on most 2-disk versions).
_CRC_US		CRCENTRY 4,$05a6
		CRCEND
		
;----------------------------------------------------
; File saver for US version version - single disk.
; All files are packed with Russ Payne Packer (SSUR header, or RUSS in little endian),
; including game exe, to fit everything on disk.
; Loader+game exes are given different names as they are loaded to different addresses.
; a1: ptr to data
; a5: rawdic base
_SaveFiles_US	
		move.l	a1,a4				; a4 = disk image

		; save loader exe
		move.l	#$3800,d0			; d0 = offset
		move.l	#$1600,d1			; d1 = length
		lea	_loader_us(pc),a0
		jsr	rawdic_SaveDiskFile(a5)

		; save user data files from end of disk
		bsr	_SaveUserDataFiles

		; save filetable
		; basically same as other versions, but with 'RUSS' inserted between each entry
		lea	($2c00,a1),a3			; a3 = filetable
		lea	_SaveFilename(pc),a0		; a0 = filename
		move.l	#$5200,d2			; d2 = offset
.nextFile	move.l	(a3)+,d0			; d0 = file hash
		move.l	(a3)+,d1			; d1 = length
		; if length is 0 then stop
		beq	.ok
		; skip RUSS marker (can't check it because one entry doesn't have it)
		addq	#4,a3
.unpack		; unpack Russ Payne packed file
		movem.l	d0/a0,-(sp)
		move.l	a4,a0
		add.l	d2,a0				; a0 = packed data
		bsr	_UnpackRuss			; a1 = unpacked data, a2 = end of unpacked data
		movem.l	(sp)+,d3/a0
		bne	.done
		move.l	d3,d0
		; set filename
		cmp.l	#$0404d555,d0			; special case for game exe
		bne	.data
		; before saving game exe, decrypt it
		move.l	a1,a0
		movem.l	d0-d7/a1-a6,-(sp)
		bsr	_RNDecrypt_US
		bsr	_DecryptDrawCode_US
		movem.l (sp)+,d0-d7/a1-a6
		lea	_game_us(pc),a0
		bra	.save
.data		lea	_SaveFilename(pc),a0
		; put hash in filename
		bsr	_BytesToAscii
.save		add.l	d1,d2				; update offset for next file
		move.l	a2,d0
		sub.l	a1,d0				; d0 = length
		jsr	rawdic_SaveFile(a5)
		bra	.nextFile
.ok		moveq	#IERR_OK,d0
		bra	.done
.error		moveq	#IERR_CHECKSUM,d0
.done		rts

;----------------------------------------------------
PILOT_SIZE	EQU	$c8
HIGHS_SIZE	EQU	$1bc

_SaveUserDataFiles
		; track $9e is pilot data
		move.l	#$9e*TRACKSIZE,d0
		move.l	#PILOT_SIZE,d1
		lea	_Pilot(pc),a0
		jsr	rawdic_SaveDiskFile(a5)
		; track $9f is highscores
		move.l	#$9f*TRACKSIZE,d0
		move.l	#HIGHS_SIZE,d1
		lea	_Highs(pc),a0
		jsr	rawdic_SaveDiskFile(a5)
		rts

; File saver for all versions except US.
; a1: ptr to data
; a5: rawdic base
_SaveFiles_PAL_D1
		; Save loader exe
		move.l	#$3000,d0			; d0 = offset
		move.l	#$1600,d1			; d1 = length
		lea	_loader(pc),a0
		jsr	rawdic_SaveDiskFile(a5)

		; Unpack main exe
		lea	($4a00,a1),a0
		; Polish exe is compressed
		cmp.l	#$48e77fff,(a0)
		bne	.notPolish
		cmp.l	#$45fa0122,(4,a0)
		bne	.notPolish
		lea	($128,a0),a0			; a0 = start of compressed data
		bsr	_DecrunchPlExe
		; No whole-exe encryption.
		; But decrypt draw code so it doesn't happen in game (which causes SMC)
		bsr	_DecryptDrawCode_PAL
		move.l	#$4a00+$128,d0
		bra	.saveGameExe
.notPolish	; Look for "demo version" exe
		cmp.l	#$e3f1,(a0)
		bne	.notDemo
		cmp.l	#$de2c1c9f,(4,a0)
		bne	.notDemo
		; Demo exe uses different initial encryption size
		move.l	#$45ff,d0
		move.l	a1,-(sp)
		bsr	_DecryptExe_PAL
		; Demo contains encrypted draw code
		bsr	_DecryptDrawCode_Demo
		; ... however that draw code contains nasty SMC.
		; Apply newer draw code (which is still compatible) to fix.
		; (Stored as eor'd data to avoid including actual code.)
		lea	_DemoDrawFix1(pc),a1
		lea	(DEMOFIX_OFF1,a0),a2
		move.l	#(DEMOFIX_LEN1/4)-1,d1
.demoEor1	move.l	(a1)+,d0
		eor.l	d0,(a2)+
		dbra	d1,.demoEor1
		lea	_DemoDrawFix2(pc),a1
		lea	(DEMOFIX_OFF2,a0),a2
		move.l	#(DEMOFIX_LEN2/4)-1,d1
.demoEor2	move.l	(a1)+,d0
		eor.l	d0,(a2)+
		dbra	d1,.demoEor2
		; New code is shorter than old code, so clear extra bytes
		lea	($41a4+($1a7e+1)*2,a0),a1
		move.l	($1cc1-$1a7e)-1,d1
.demoClear	move.w	#0,(a1)+
		dbra	d1,.demoClear
		move.l	(sp)+,a1
		; Save
		move.l	#$4a00,d0
		bra	.saveGameExe
.notDemo	; Assume v1 exe.
		; This is encrypted by simple cipher - decrypt first.
		move.l	a1,-(sp)
		; 1st decrypt pass for entire exe
		move.l	#$c7ff,d0
		bsr	_DecryptExe_PAL
		; 2nd decrypt pass for Rob Northen encryption
		bsr	_RNDecrypt_PAL
		; 3rd decrypt pass for draw routines
		bsr	_DecryptDrawCode_PAL
		move.l	(sp)+,a1
		move.l	#$4a00,d0
		; Save game exe
.saveGameExe	
		move.l	#$27200,d1			; d1 = length
		lea	_game(pc),a0
		jsr	rawdic_SaveDiskFile(a5)
		
		bsr	_SaveUserDataFiles
		; fall through to save filetable files

_SaveFiletable	lea	($2c00,a1),a3			; a3 = filetable
		lea	_SaveFilename(pc),a0		; a0 = filename
		move.l	#$36a00,d2			; d2 = offset
		move.l	a1,a4				; a4 = disk image
.nextFile	move.l	(a3)+,d0			; d0 = file hash
		move.l	(a3)+,d1			; d1 = length
		; if length is 0 then stop
		beq	.ok
		; stop if file hash $158f0 - end of table on disk 2
		cmp.l	#$158f0,d0
		beq	.ok
		; put hash in filename
		bsr	_BytesToAscii
		move.l	d2,d0				; d0 = offset
		add.l	d1,d2				; next file offset
		; unpack file - a1/d0 are set to correct addr/length for save
		move.l	a4,a1
		bsr	_UnpackRLE
		bne	.done
		move.l	d1,d0
		;jsr	rawdic_SaveDiskFile(a5)
		jsr	rawdic_SaveFile(a5)
		bra	.nextFile
		; done
.ok		moveq	#IERR_OK,d0
.done		rts

; Decrunches RLE-packed game data file.
; a1 = disk data
; d0 = offset
; d1 = length
; => a1 = unpacked addr ($3000)
; => d0 = return code
; => d1 = unpacked length
_UnpackRLE	movem.l	d2-d7/a0/a2-a6,-(sp)
		move.l	a1,a0
		add.l	d0,a0				; a0 = packed data
		move.l	a0,d7
		add.l	d1,d7				; d7 = expected end of packed data
		; First 4 bytes are unpacked length
		bsr	_ReadUnalignedLong		; d0 = unpacked size
		cmp.l	#$30000,d0
		bhi	.TooBig
		move.l	d0,d6				; d6 = unpacked size (for return)
		; Next $20 bytes is table of 256 bits, each bit N infers whether equivalent
		; byte value N is an RLE value or plain data.
		; if bit N set, when byte value N is encountered, a count byte R is read
		; and value N is then repeated R+1 times.
		; if bit N unset, when byte value N is encountered it is added to output as is.
		; To speed up lookup, expand table to 1 byte per value.
		; Can use start of disk image data as scratch space as we don't need it.
		move.l	a1,a2				; a2 = RLE table
		; Total of 256 flags to read
		moveq	#(256/8)-1,d2			; d2 = outer loop count
.nextRLEx8	; Next 8 flags
		move.b	(a0)+,d1			; d1 = next 8 flags
		moveq	#8-1,d3				; d3 = inner loop count
.nextRLE	asr.b	#1,d1
		scs.b	(a2)+
		dbra	d3,.nextRLE
		dbra	d2,.nextRLEx8
		move.l	a1,a2				; a2 = RLE table
		; use spare area of disk data to store unpacked file
		; (since we no longer need bytes from $3000-$36a00)
		lea	($3000,a1),a3			; a3 = output (for writing)
		move.l	a3,a4				; a4 = output (for return)
		moveq	#0,d1
.nextByte	; read next byte value
		move.b	(a0)+,d1			; d1 = input value
		moveq	#0,d2				; d2 = RLE loop count
		tst.b	(a2,d1.w)			; check if RLE value
		beq	.repeatByte
		move.b	(a0)+,d2			; read loop count
.repeatByte	move.b	d1,(a3)+
		subq.l	#1,d0				; unpacked size--
		dbeq	d2,.repeatByte			; doesn't loop if not RLE (since 0 above)
		bne	.nextByte			; loop to read another byte if size > 0
		; sanity check - packed data ptr should not exceed packed size
		cmp.l	d7,a0
		bhi	.CRCError
		; sanity check - unpacked data ptr should be == unpacked size
		sub.l	d6,a3
		cmp.l	a3,a4
		bne	.TooBig
		; all OK - set offset+length to unpacked file
		move.l	a4,a1				; a1 = unpacked addr
		move.l	d6,d1				; d1 = length
		moveq	#IERR_OK,d0
.done		movem.l	(sp)+,d2-d7/a0/a2-a6
		rts
.CRCError	moveq	#IERR_CRCFAIL,d0
		bra	.done
.TooBig		moveq	#IERR_DISKRANGE,d0
		bra	.done

; Reads unaligned longword value.
; a0 = buffer (will be incremented by 4)
; => d0.l = value
_ReadUnalignedLong
		move.b	(a0)+,d0
		lsl.w	#8,d0
		move.b	(a0)+,d0
		swap	d0
		move.b	(a0)+,d0
		lsl.w	#8,d0
		move.b	(a0)+,d0
		rts

; decrypts game exe
; a0 = data addr
; d0 = size (longwords) - 1
_DecryptExe_PAL	movem.l	a0-a1,-(sp)
		moveq	#0,d2
.dec1		add.l	d0,d2
		move.l	(a0),d1
		sub.w	d2,d1
		swap	d1
		eor.l	d2,d1
		sub.l	d0,d1
		rol.l	d2,d1
		move.l	d1,(a0)+
		dbra	d0,.dec1
		; subq.l	#1,d0
		; bpl.b	.dec1
		movem.l	(sp)+,a0-a1
		rts

; extra decrypt for Rob Northen PAL v1 version
; a0 = start of exe
_RNDecrypt_PAL
		movem.l	a0-a1,-(sp)
 		lea	($bc,a0),a3
 		movea.l	a3,a4
 		adda.l	#$27128,a4
		move.l	#$980665,d0			; d0 = decrypt key
.eor		eor.l	d0,(a3)+
		cmpa.l	a4,a3
		blt.b	.eor
		; move code back
		move.l	(sp),a1
		lea	($108,a1),a0
		move.w	#$270f,d0
.copy		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		dbra	d0,.copy
		movem.l	(sp)+,a0-a1
		rts

; extra decrypt for Rob Northen US version
; a0 = start of exe
_RNDecrypt_US
		movem.l	a0-a1,-(sp)
 		lea	($12c,a0),a3
 		movea.l	a3,a4				;284B
 		adda.l	#$27708,a4			;D9FC00027128
		move.l	#$980665,d0			; d0 = decrypt key (same as PAL)!
.eor		eor.l	d0,(a3)+
		cmpa.l	a4,a3
		blt.b	.eor
		; move code back
		move.l	(sp),a1
		lea	($158,a1),a0
		move.w	#$276d,d0
.copy		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		move.l	(a0)+,(a1)+
		dbra	d0,.copy
		movem.l	(sp)+,a0-a1
		rts

_DecryptDrawCode_PAL
		move.l	#$670c,d0
		move.l	#$ca30,d1
		bra	_DecryptDrawCode
_DecryptDrawCode_Demo
		move.l	#$7b3c,d0
		move.l	#$cc44,d1
		bra	_DecryptDrawCode
_DecryptDrawCode_US
		move.l	#$6784,d0
		move.l	#$c7a2,d1
		bra	_DecryptDrawCode
; Additional encryption applied to some draw code.
; Although we can let the game decrypt this, it leads to SMC,
; and it's nicer not to have to do this every time the game is run.
; a0 = start of exe
; d0.l = encrypted offset 1
; d1.l = encrypted offset 2
_DecryptDrawCode
		movem.l	a0-a1,-(sp)
		move.l	a0,a1
		add.l	d0,a1
		cmp.l	#$48e7f0c0,(a1)
		bne	.doneBlock1
		; Can simply call exe routine. Registers are preserved.
		; However it does "subq.l #4,(sp)", so we need to account for this.
		pea	.doneBlock1(pc)
		jmp	(a1)
		nop
		nop
.doneBlock1
		move.l	a0,a1
		add.l	d1,a1
		cmp.l	#$48e7f0c0,(a1)
		bne	.doneBlock2
		pea	.doneBlock2(pc)
		jmp	(a1)
		nop
		nop
.doneBlock2
		movem.l	(sp)+,a0-a1
		rts

_BytesToAscii	;d0 = input bytes - same on return
		;a0 = filename pointer - has new name on return
		movem.l	d0/d5-d6,-(sp)
		moveq	#8-1,d5			; d5 = character count - 1
.nl0		move.b	d0,d6			;get next 4 bits of value
		and.b	#$0f,d6
		add.b	#'0',d6
		cmp.b	#'9',d6			;check if greater than '9'
		ble	.ns0
		add.b	#('a'-'9'-1),d6		;use 'A'-'F' instead
.ns0		move.b	d6,(6,a0,d5)		;this assumes 'disk1_' start for filename
		lsr.l	#4,d0
		dbra	d5,.nl0
		movem.l	(sp)+,d0/d5-d6
		rts

_SaveFilename	dc.b	"gdata_00000000",0
		even

;----------------------------------------------------
; Decruncher for Polish version of game exe
; a0 = start of compressed data
_DecrunchPlExe
		movem.l	d0-d7/a0-a6,-(sp)
		move.l	a0,a2
		move.l	a2,a1
		move.l	(a2)+,d1
		move.l	(a2)+,d2
		lea	(0,a2),a3
		cmpa.l	a1,a3
		ble.b	.lbC000036
		movea.l	a1,a3
		adda.l	d1,a3
		cmpa.l	a2,a3
		ble.b	.lbC000036
		movea.l	a2,a3
		lea	(0,a1),a4
		move.l	d2,d7
		lsr.l	#2,d7
		addq.l	#1,d7
		movea.l	a4,a2
.lbC000030	move.l	(a3)+,(a4)+
		subq.l	#1,d7
		bne.b	.lbC000030
.lbC000036	movea.l	a1,a5
		adda.l	d1,a1
		adda.l	d2,a2
		move.w	-(a2),d0
		move.l	-(a2),d6
		moveq	#$10,d7
		sub.w	d0,d7
		lsr.l	d7,d6
		move.w	d0,d7
		moveq	#$10,d3
		moveq	#0,d4
.lbC00004C	cmpa.l	a5,a1
		ble.w	.lbC00011E
		bsr.b	.lbC0000D2
		bcc.b	.lbC000076
		moveq	#0,d4
.lbC000058	moveq	#8,d1
		bsr.w	.lbC0000EA
		move.b	d0,-(a1)
		dbra	d4,.lbC000058
		bra.b	.lbC00004C

.lbC000066	moveq	#14,d4
		moveq	#5,d1
		bsr.b	.lbC0000D2
		bcs.b	.lbC000070
		moveq	#14,d1
.lbC000070	bsr.b	.lbC0000EA
		add.w	d0,d4
		bra.b	.lbC000058

.lbC000076	bsr.b	.lbC0000D2
		bcs.b	.lbC000080
		moveq	#1,d1
		moveq	#1,d4
		bra.b	.lbC000098

.lbC000080	bsr.b	.lbC0000D2
		bcs.b	.lbC00008A
		moveq	#2,d1
		moveq	#3,d4
		bra.b	.lbC000098

.lbC00008A	bsr.b	.lbC0000D2
		bcs.b	.lbC000094
		moveq	#4,d1
		moveq	#7,d4
		bra.b	.lbC000098

.lbC000094	moveq	#8,d1
		moveq	#$17,d4
.lbC000098	bsr.b	.lbC0000EA
		add.w	d0,d4
		cmpi.w	#$16,d4
		beq.b	.lbC000066
		blt.b	.lbC0000A6
		subq.w	#1,d4
.lbC0000A6	bsr.b	.lbC0000D2
		bcs.b	.lbC0000B0
		moveq	#9,d1
		moveq	#$20,d2
		bra.b	.lbC0000C0

.lbC0000B0	bsr.b	.lbC0000D2
		bcs.b	.lbC0000BA
		moveq	#5,d1
		moveq	#0,d2
		bra.b	.lbC0000C0

.lbC0000BA	moveq	#14,d1
		move.w	#$220,d2
.lbC0000C0	bsr.b	.lbC0000EA
		add.w	d2,d0
		lea	(a1,d0.w),a3
.lbC0000C8	move.b	-(a3),-(a1)
		dbra	d4,.lbC0000C8
		bra.w	.lbC00004C

.lbC0000D2	subq.w	#1,d7
		bne.b	.lbC0000E6
		moveq	#$10,d7
		move.w	d6,d0
		lsr.l	#1,d6
		swap	d6
		move.w	-(a2),d6
		swap	d6
		lsr.w	#1,d0
		rts

.lbC0000E6	lsr.l	#1,d6
		rts

.lbC0000EA	move.w	d6,d0
		lsr.l	d1,d6
		sub.w	d1,d7
		bgt.b	.lbC0000FA
		add.w	d3,d7
		ror.l	d7,d6
		move.w	-(a2),d6
		rol.l	d7,d6
.lbC0000FA	add.w	d1,d1
		and.w	(.lbC000100,pc,d1.w),d0
.lbC000100	rts

		dc.w	1
		dc.w	3
		dc.w	7
		dc.w	15
		dc.w	$1f
		dc.w	$3f
		dc.w	$7f
		dc.w	$ff
		dc.w	$1ff
		dc.w	$3ff
		dc.w	$7ff
		dc.w	$fff
		dc.w	$1fff
		dc.w	$3fff

.lbC00011E	movem.l	(sp)+,d0-d7/a0-a6
		rts
;----------------------------------------------------
; Decruncher for Russ Payne Packer files in US release.
; a0 = src buffer
; => a1 = unpacked data (_Temp)
; => a2 = end of unpacked data
; => d0 = error code
_UnpackRuss	lea	_Temp,a1
		movem.l	d1-d7/a0-a1/a3-a6,-(sp)
		moveq	#0,d2
		movea.l	a1,a2				; a1 = a2 = dest buffer
		lea	(.lbC000306,pc),a3
		lea	(.lbC0002DC,pc),a5
		bsr.w	.ReadUnalignedLongLittleEndian
		cmp.l	#$52555353,d7
		bne.w	.errorHeader
		bsr.w	.ReadUnalignedLongLittleEndian
		cmp.l	#$30000,d7
		bhi	.errorHeader
		adda.l	d7,a1
		move.l	a1,-(sp)
		bsr.w	.ReadUnalignedLongLittleEndian
		movea.l	d7,a6
		jsr	(a3)
		bcs.w	.lbC0002BC
.lbC00025C	jsr	(a5)
		move.w	d0,d2
		move.w	d0,d3
		subq.w	#1,d2
.lbC000264	clr.w	d0
		add.l	d7,d7
		bne.b	.lbC00026C
		jsr	(a3)
.lbC00026C	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC000274
		jsr	(a3)
.lbC000274	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC00027C
		jsr	(a3)
.lbC00027C	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC000284
		jsr	(a3)
.lbC000284	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC00028C
		jsr	(a3)
.lbC00028C	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC000294
		jsr	(a3)
.lbC000294	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC00029C
		jsr	(a3)
.lbC00029C	addx.w	d0,d0
		add.l	d7,d7
		bne.b	.lbC0002A4
		jsr	(a3)
.lbC0002A4	addx.w	d0,d0
		move.b	d0,-(a1)
		dbra	d2,.lbC000264
		cmpa.l	a2,a1
		ble.b	.lbC0002D2
		not.w	d3
		bne.b	.lbC0002BC
.lbC0002B4	add.l	d7,d7
		bne.b	.lbC0002BA
		jsr	(a3)
.lbC0002BA	bcc.b	.lbC00025C
.lbC0002BC	jsr	(a5)
		move.w	d0,d2
		jsr	(a5)
		move.w	d0,d3
		addq.w	#2,d3
.lbC0002C6	move.b	(-1,a1,d2.l),-(a1)
		dbra	d3,.lbC0002C6
		cmpa.l	a2,a1
		bgt.b	.lbC0002B4
.lbC0002D2	move.l	a6,d0
		bne.w	.error
.ok		moveq	#IERR_OK,d0
		bra	.done
.error		moveq	#IERR_NOWFILE,d0
		bra	.done
.errorHeader	moveq	#IERR_NOSECTOR,d0
.done		movea.l	(sp)+,a2			; a2 = end of unpacked data
		movem.l	(sp)+,d1-d7/a0-a1/a3-a6
		rts

.lbC0002DC	clr.w	d0
		clr.w	d1
		add.l	d7,d7
		bne.b	.lbC0002E6
		jsr	(a3)
.lbC0002E6	addx.w	d1,d1
		add.l	d7,d7
		bne.b	.lbC0002EE
		jsr	(a3)
.lbC0002EE	addx.w	d1,d1
		addq.w	#1,d1
		add.w	d1,d1
		add.w	d1,d1
		subq.w	#1,d1
.lbC0002F8	add.l	d7,d7
		bne.b	.lbC0002FE
		jsr	(a3)
.lbC0002FE	addx.w	d0,d0
		dbra	d1,.lbC0002F8
		rts

.lbC000306	bsr.w	.ReadUnalignedLongLittleEndian
		not.l	d7
		suba.l	d7,a6
		ori.b	#$10,ccr
		addx.l	d7,d7
		rts

; Reads unaligned Little Endian longword value.
; Used for Russ Payne Packer
; a0 = buffer (will be incremented by 4)
; => d7.l = value
.ReadUnalignedLongLittleEndian
		move.b	(a0)+,d7
		ror.l	#8,d7
		move.b	(a0)+,d7
		ror.l	#8,d7
		move.b	(a0)+,d7
		ror.l	#8,d7
		move.b	(a0)+,d7
		ror.l	#8,d7
		rts

_DemoDrawFix1	INCBIN	"drawfix1.bin"
_DemoDrawFix2	INCBIN	"drawfix2.bin"
_DemoDrawFixEnd
DEMOFIX_OFF1	EQU	$41a4+$50
DEMOFIX_OFF2	EQU	$41a4+$1748
DEMOFIX_LEN1	EQU	_DemoDrawFix2-_DemoDrawFix1
DEMOFIX_LEN2	EQU	_DemoDrawFixEnd-_DemoDrawFix2
;----------------------------------------------------
	section	"BSS",bss

_Temp		ds.b	$30000			; temp area for decrunching files



