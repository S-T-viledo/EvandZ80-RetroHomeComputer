;==============================================================================
; cbios.asm -- Custom BIOS for the 8-bits Z80 host (CP/M 2.2 port).
;
; P3: console (SIO channel A, polled) + 17-entry jump table + BOOT/WBOOT, plus
; the real CF disk driver (cfdrv.inc) and disk BIOS (disk.inc).
;
; The console routines and the SIO driver live in console.inc, shared with the
; P2 smoke test (console_test.asm) so the test exercises the shipping code.
;
; Register conventions (verified against the DRI MDS-800 BIOS in the CP/M 2.2
; manual and against cpm22-asm/bdos.asm call sites):
;   CONST  -> A = 0FFh if a character is ready, else 00h
;   CONIN  -> character returned in A
;   CONOUT -> character taken from C
;   LIST / PUNCH -> character in C
;   READER -> character in A
;   SELDSK -> drive in C, disk-header pointer returned in HL (0 = error)
;
; The jump table MUST sit at BIOS_ORIGIN (EE00h): bdos.asm computes
;   bios = (end_of_bdos & 0FF00h) + 100h
; and calls the entries at bios+3n.  Changing the BDOS origin changes this.
;==============================================================================
	.cpu	z80
	.include "CPMCONF.INC"
	org	BIOS_ORIGIN

;------------------------------------------------------------------------------
; BIOS jump table -- 17 entries x 3 bytes (jp abs).  Order fixed by bdos.asm.
; (asl Z80 mode uses "jp"; "jmp" is only accepted in .cpu 8080 mode.)
;------------------------------------------------------------------------------
	jp	boot		; bios+0   cold boot
	jp	wboot		; bios+3   warm boot
	jp	dual_status
	jp	dual_input
	jp	dual_output
	jp	list		; bios+15  list output
	jp	punch		; bios+18  punch output
	jp	reader		; bios+21  reader input
	jp	home		; bios+24  move head to track 0
	jp	seldsk		; bios+27  select disk
	jp	settrk		; bios+30  set track
	jp	setsec		; bios+33  set sector
	jp	setdma		; bios+36  set DMA address
	jp	read		; bios+39  read sector
	jp	write		; bios+42  write sector
	jp	listst		; bios+45  list status
	jp	sectran		; bios+48  sector translation

;------------------------------------------------------------------------------
; Console routines + SIO driver (shared with console_test.asm).
;------------------------------------------------------------------------------
	.include "console.inc"

;------------------------------------------------------------------------------
; CF disk driver + disk BIOS (SELDSK/SETTRK/.../READ/WRITE, DPB, disk header).
;------------------------------------------------------------------------------
	.include "cfdrv.inc"
	.include "disk.inc"

;------------------------------------------------------------------------------
	include "load_block.inc"
	include "terminal.inc"
	include "keyboard.inc"

; Cold boot clears IOBYTE and user/drive. Warm boot preserves them.
boot:
	di
	ld	sp,TPA_TOP
	call	video_init
	xor	a
	ld	(IOBYTE_ADDR),a
	ld	(4),a
wboot:
	di
	im	1
	ld	sp,TPA_TOP
	call	sio_a_init
; A transient program may have overwritten the CCP and its original stack.
; Reload from the reserved tracks (see make_cpm_volume.py).
reload:
	call	cf_init_8bit
	jr	c,reload
	ld	hl,BDOS_ORIGIN
	ld	de,CPM_VOL_LBA+SYS_BIOS_COUNT
	ld	b,SYS_BDOS_COUNT
	call	load_block
	jr	c,reload
	ld	hl,CCP_ORIGIN
	ld	de,CPM_VOL_LBA+SYS_BIOS_COUNT+SYS_BDOS_COUNT
	ld	b,SYS_CCP_COUNT
	call	load_block
	jr	c,reload

	ld	a,0C3h
	ld	(WBOOT_ADDR),a
	ld	(BDOS_JMP_ADDR),a
	ld	hl,BIOS_ORIGIN+3
	ld	(WBOOT_ADDR+1),hl
	ld	hl,BDOS_ORIGIN+6
	ld	(BDOS_JMP_ADDR+1),hl
	call	key_init
	ld	a,(4)
	ld	c,a
	ei
	jp	CCP_ORIGIN

	end
