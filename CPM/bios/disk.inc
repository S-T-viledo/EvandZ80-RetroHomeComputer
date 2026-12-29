;==============================================================================
; disk.inc -- CP/M 2.2 disk BIOS for the 8-bits Z80 host (CF-backed volume).
;
; Implements the eight disk BIOS entries plus the disk-parameter structures the
; BDOS expects.  Contract decoded from cpm22-asm/bdos.asm (selectdisk) and the
; DRI MDS-800 / skeletal-cbios references:
;
;   SELDSK  drive in C -> HL = 16-byte "disk header" (0 = error)
;   SETTRK  track in BC (16-bit!)      SETSEC  sector in C (1-based)
;   SETDMA  DMA address in BC          HOME    -> track 0
;   SECTRAN BC = logical sector# (0-based), DE = translate vector
;           -> HL = physical sector
;   READ / WRITE  use the current track/sector/DMA; A = 0 ok, else error
;
; The disk header (16 bytes) layout the BDOS unpacks:
;   +0 translate vector   +2 cdrmax   +4 curtrk   +6 currec
;   +8 dirbf  +10 dpblk   +12 chkvec  +14 allvec
; The BDOS copies +8.. into buffa/dpbaddr/checka/alloca (adjacent words), so
; dpbaddr ends up pointing at dpblk and the 15-byte DPB is then mirrored into
; sectpt.  DPB layout (matches sectpt): SPT(w) BSH BLM EXM DSM(w) DRM(w)
; AL0 AL1 CKS(w) OFF(w).
;
; Sector mapping (CF is a 512-byte block device, CP/M uses 128-byte sectors):
;   linear   = track*DSK_SPT + (sector-1)
;   cf_lba   = CPM_VOL_LBA + linear/4        (4 CP/M sectors per CF sector)
;   offset   = (linear mod 4) * 128
; READ does a plain 512-byte read + 128-byte extract; WRITE is read-modify-write.
;
; Requires CPMCONF.INC (geometry + CF ports) and cfdrv.inc (cf_read_sector /
; cf_write_sector).  Use .cpu z80.
;==============================================================================

;------------------------------------------------------------------------------
; Drive state (set by SETTRK/SETSEC/SETDMA, used by READ/WRITE).
;------------------------------------------------------------------------------
cur_trk:	ds	2	; current track (16-bit; SETTRK passes BC)
cur_sec:	ds	1	; current sector (1-based)
dma_addr:	ds	2	; DMA address for the 128-byte record

;------------------------------------------------------------------------------
; Sector translate vector: logical sector# i (0-based) -> physical i+1 (1-based).
; CF has no rotational skew, so this is the identity (offset by the 1-based
; physical numbering the BDOS/SETSEC expect).
;------------------------------------------------------------------------------
trans:	db	1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16
	db	17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32

;------------------------------------------------------------------------------
; BIOS-provided buffers referenced by the disk header.
;------------------------------------------------------------------------------
dirbf:	ds	128	; directory scratch (one 128-byte record)
	ifdef LIBRARY
; Twelve fixed 8 MiB slices, 8 KiB blocks, four logical extents per entry.
; F700..FCFF holds twelve 128-byte ALVs. FF00..FFBF holds private DPHs.
; FDxx and FE44 are owned by the PS/2 driver.
allvec equ 0F700h
dpblk:
	dw 32
	db 6,63,3
	dw 1021,511
	db 0C0h,0
	dw 0,4
drive_id: db 0
	else
chkvec:	ds	DSK_CKS	; check vector (disk-change detection)
allvec:	ds	(DSK_DSM+8)/8	; allocation vector (bitmap), 1 bit per block

;------------------------------------------------------------------------------
; Disk Parameter Block (15 bytes) -- mirrored by the BDOS into sectpt.
;------------------------------------------------------------------------------
dpblk:
	dw	DSK_SPT	; sectors per track (128-byte)
	db	DSK_BSH	; block shift factor (2 KiB blocks)
	db	DSK_BLM	; block mask
	db	DSK_EXM	; extent mask
	dw	DSK_DSM	; max allocation block number
	dw	DSK_DRM	; max directory entry number
	db	0FFh,0	; 512 directory entries occupy eight 2 KiB blocks
	dw	DSK_CKS	; check area size
	dw	DSK_OFF	; reserved (system) tracks
	endif

;------------------------------------------------------------------------------
; Disk header (16 bytes) -- returned by SELDSK for drive 0.
;------------------------------------------------------------------------------
dskhdr:
	dw	trans	; +0  sector translate vector
	dw	0	; +2  cdrmax
	dw	0	; +4  curtrk
	dw	0	; +6  currec
	dw	dirbf	; +8  directory buffer
	dw	dpblk	; +10 disk parameter block
	ifdef LIBRARY
	dw 0
	else
	dw	chkvec	; +12 check vector
	endif
	dw	allvec	; +14 allocation vector

;------------------------------------------------------------------------------
; I/O workspace.
;------------------------------------------------------------------------------
SECTOR_BUFFER: ds	CF_SECTOR_SIZE	; one 512-byte CF sector
cf_lba:	ds	4	; 4-byte LE LBA for cf_read/write_sector
linear_w:	ds	2	; linear 128-byte sector number (scratch)
buf_ptr:	ds	2	; SECTOR_BUFFER + offset (scratch)

;------------------------------------------------------------------------------
; SELDSK -- drive in C.  HL = disk header (0 = error).  One CF volume = drive 0.
;------------------------------------------------------------------------------
seldsk:
	ld	a,c
	ifdef LIBRARY
	cp 12
	jr nc,seldsk_err
	ld (drive_id),a
	; Copy constant fields only. BDOS maintains words +2,+4,+6.
	add a,a
	add a,a
	add a,a
	add a,a
	ld l,a
	ld h,0FFh
	push hl
	ld de,trans
	ld (hl),e
	inc hl
	ld (hl),d
	ld de,7
	add hl,de
	ex de,hl
	ld hl,dskhdr+8
	ld bc,6
	ldir
	ld a,(drive_id)
	srl a
	ld h,a
	ld l,0
	rr l
	ld bc,allvec
	add hl,bc
	ex de,hl
	ld (hl),e
	inc hl
	ld (hl),d
	pop hl
	ret
	else
	or	a
	jr	nz,seldsk_err
	ld	hl,dskhdr
	ret
	endif
seldsk_err:
	ld	hl,0
	ret

;------------------------------------------------------------------------------
; SETTRK / SETSEC / SETDMA / HOME -- latch the current position.
;------------------------------------------------------------------------------
settrk:					; track in BC (16-bit)
	ld	a,c
	ld	(cur_trk),a
	ld	a,b
	ld	(cur_trk+1),a
	ret

setsec:					; sector in C (1-based)
	ld	a,c
	ld	(cur_sec),a
	ret

setdma:					; DMA address in BC
	ld	a,c
	ld	(dma_addr),a
	ld	a,b
	ld	(dma_addr+1),a
	ret

home:					; CF has no head; reset position to 0
	xor	a
	ld	(cur_trk),a
	ld	(cur_trk+1),a
	ret

;------------------------------------------------------------------------------
; SECTRAN -- BC = logical sector# (0-based), DE = translate vector.
;            HL = trans[sector#] (physical sector).
;------------------------------------------------------------------------------
sectran:
	ld	h,d
	ld	l,e		; HL = table address
	add	hl,bc		; HL = table + sector#
	ld	a,(hl)		; A = physical sector
	ld	h,0
	ld	l,a
	ret

;------------------------------------------------------------------------------
; calc_lba -- from cur_trk/cur_sec compute:
;   cf_lba   = CPM_VOL_LBA + (track*DSK_SPT + sector-1)/4   (4-byte LE)
;   buf_ptr  = SECTOR_BUFFER + ((track*DSK_SPT + sector-1) mod 4)*128
;------------------------------------------------------------------------------
calc_lba:
	ld	hl,(cur_trk)
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl		; HL = track * 32 (DSK_SPT)
	ld	a,(cur_sec)
	dec	a		; sector-1
	ld	e,a
	ld	d,0
	add	hl,de		; HL = linear
	ld	(linear_w),hl
	srl	h
	rr	l
	srl	h
	rr	l		; HL = linear / 4
	ifdef LIBRARY
	; Base = (drive + 1) * 4000h sectors, including LBA bits 16..17.
	ld a,(drive_id)
	inc a
	rrca
	rrca
	ld d,a
	and 3
	ld (cf_lba+2),a
	ld a,d
	and 0C0h
	or h
	ld h,a
	ld (cf_lba),hl
	xor a
	else
	ld	de,CPM_VOL_LBA
	add	hl,de		; HL = CF LBA (low 16 bits)
	ld	(cf_lba),hl
	xor	a
	ld	(cf_lba+2),a
	endif
	ld	(cf_lba+3),a
	; buf_ptr = SECTOR_BUFFER + (linear & 3)*128
	ld	hl,(linear_w)
	ld	a,l
	and	3
	ld	h,0
	ld	l,a
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl
	add	hl,hl		; HL = (linear & 3) * 128
	ld	de,SECTOR_BUFFER
	add	hl,de
	ld	(buf_ptr),hl
	ret

;------------------------------------------------------------------------------
; READ -- read the current 128-byte record into the DMA address.
;------------------------------------------------------------------------------
read:
	call	calc_lba
	ld	hl,cf_lba
	ld	de,SECTOR_BUFFER
	call	cf_read_sector
	ld	a,(CF_IO_RESULT)
	or	a
	jr	nz,read_err
	ld	hl,(buf_ptr)	; source: the 128 bytes inside the CF sector
	ld	de,(dma_addr)
	ld	bc,128
	ldir
	xor	a		; A = 0 (ok)
	ret
read_err:
	ld	a,1
	ret

;------------------------------------------------------------------------------
; WRITE -- write the current 128-byte record from the DMA address
; (read-modify-write of the enclosing 512-byte CF sector).
;------------------------------------------------------------------------------
write:
	call	calc_lba
	ld	hl,cf_lba
	ld	de,SECTOR_BUFFER
	call	cf_read_sector	; fetch the sector to be modified
	ld	a,(CF_IO_RESULT)
	or	a
	jr	nz,write_err
	ld	hl,(dma_addr)	; source
	ld	de,(buf_ptr)	; destination inside the buffer
	ld	bc,128
	ldir
	ld	hl,cf_lba
	ld	de,SECTOR_BUFFER
	call	cf_write_sector
	ld	a,(CF_IO_RESULT)
	or	a
	jr	nz,write_err
	xor	a
	ret
write_err:
	ld	a,1
	ret
