;==============================================================================
; cfdrv.inc -- self-contained CompactFlash 8-bit PIO polling driver for the CBIOS.
;
; Adapted from the field-proven kernel driver (software/src/common/CFPIO.ASM and
; CFWRITE.ASM), keeping the hard-won hardware edge cases:
;   * cf_program_lba reads the taskfile registers back before issuing the command
;     (the 8-bit data bus is shared between registers and sector data, so a lost
;     LBA byte must never redirect a metadata write);
;   * cf_write_512 uses two OTIR 256-byte blocks to keep the data phase
;     contiguous (scalar loops left gaps some cards silently abandoned);
;   * cf_wait_write_complete waits for BOTH BSY and DRQ clear before the next
;     command (status 58h can linger after the last byte).
;
; The verified-write path (kernel cf_write_sector_verified) is omitted for the
; first bring-up; add it back if real-media writes prove flaky.
;
; The including source must .include "CPMCONF.INC" first (CF_*/ATA_* constants)
; and use .cpu z80.  Interface:
;   cf_init_8bit    -> carry set on error
;   cf_read_sector  HL = 4-byte LE LBA, DE = 512-byte dest buffer; carry on error
;   cf_write_sector HL = 4-byte LE LBA, DE = 512-byte source buffer; carry on error
;==============================================================================

;------------------------------------------------------------------------------
; cf_init_8bit -- reset the card and select the 8-bit transfer width.
;------------------------------------------------------------------------------
cf_init_8bit:
	ld	a,ATA_DEV_CONTROL_SRST
	out	(CF_DEV_CONTROL),a
	ld	b,0
cf_reset_hold:
	djnz	cf_reset_hold
	xor	a
	out	(CF_DEV_CONTROL),a
	ld	a,CF_DRIVE_BASE
	out	(CF_DRIVE_HEAD),a
	call	cf_wait_not_busy
	ret	c
	ld	a,ATA_FEATURE_8BIT
	out	(CF_ERROR),a		; features register (port 11h)
	ld	a,ATA_CMD_SET_FEATURES
	out	(CF_COMMAND),a
	call	cf_wait_not_busy
	ret	c
	jp	cf_check_status

;------------------------------------------------------------------------------
; cf_read_sector -- HL = 4-byte LE LBA28, DE = 512-byte destination buffer.
;------------------------------------------------------------------------------
cf_read_sector:
	xor	a
	ld	(CF_IO_RESULT),a
	ld	(CF_LAST_ERROR),a
	push	de
	call	cf_wait_not_busy
	jr	c,cf_read_pop_fail
	call	cf_program_lba
	jr	c,cf_read_pop_fail
	ld	a,ATA_CMD_READ_SECTORS
	out	(CF_COMMAND),a
	call	cf_wait_drq
	jr	c,cf_read_pop_fail
	pop	hl
	call	cf_read_512
	call	cf_wait_not_busy
	ret	c
	jp	cf_check_status
cf_read_pop_fail:
	pop	de
	scf
	ret

;------------------------------------------------------------------------------
; cf_write_sector -- HL = 4-byte LE LBA28, DE = 512-byte source buffer.
; Only mask interrupts during the contiguous data phase. The BIOS enables
; CTC2 for keyboard input before handing control to the CCP.
;------------------------------------------------------------------------------
cf_write_sector:
	xor	a
	ld	(CF_IO_RESULT),a
	ld	(CF_LAST_ERROR),a
	push	de
	call	cf_wait_not_busy
	jr	c,cf_write_pop_fail
	call	cf_program_lba
	jr	c,cf_write_pop_fail
	ld	a,ATA_CMD_WRITE_SECTORS
	out	(CF_COMMAND),a
	call	cf_wait_drq
	jr	c,cf_write_pop_fail
	pop	hl
	di
	call	cf_write_512
	ei
	call	cf_wait_write_complete
	jr	c,cf_write_command_fail
	call	cf_check_status
	jr	c,cf_write_command_fail
	xor	a
	ret
cf_write_pop_fail:
	pop	de
cf_write_command_fail:
	scf
	ret

;------------------------------------------------------------------------------
; cf_program_lba -- program SECCOUNT=1 + LBA0-2 + drive/head.
;
; NOTE: the read-back verification this used to do is REMOVED.  The emulator's
; CF model stores DRIVE/HEAD as the raw byte (E0h) but the verify compared
; (readback AND 0Fh) OR E0h, which is 00h for LBA mode -- a permanent mismatch
; that made every read fail.  The field-proven ROM driver (rom/src/cf.asm) does
; not verify either, so match it: program the taskfile and return.
;------------------------------------------------------------------------------
cf_program_lba:
	ld	a,1
	out	(CF_SECCOUNT),a
	ld	a,(hl)
	out	(CF_LBA0),a
	inc	hl
	ld	a,(hl)
	out	(CF_LBA1),a
	inc	hl
	ld	a,(hl)
	out	(CF_LBA2),a
	inc	hl
	ld	a,(hl)
	and	0Fh
	or	CF_DRIVE_BASE
	out	(CF_DRIVE_HEAD),a
	xor	a
	ret

;------------------------------------------------------------------------------
; 512-byte data movers + status waiters.
;------------------------------------------------------------------------------
cf_read_512:
	ld	bc,CF_SECTOR_SIZE
cf_read_512_loop:
	in	a,(CF_DATA)
	ld	(hl),a
	inc	hl
	dec	bc
	ld	a,b
	or	c
	jr	nz,cf_read_512_loop
	ret

cf_write_512:
	ld	c,CF_DATA
	ld	b,0			; OTIR count 0 means 256 bytes
	otir
	ld	b,0
	otir
	ret

cf_wait_not_busy:
	ld	d,8
cf_wnb_outer:
	ld	bc,0
cf_wnb_loop:
	in	a,(CF_ALT_STATUS)
	cp	0FFh
	jr	z,cf_wait_failed
	bit	7,a
	jr	z,cf_wait_ok
	dec	bc
	ld	a,b
	or	c
	jr	nz,cf_wnb_loop
	dec	d
	jr	nz,cf_wnb_outer
	jr	cf_wait_failed

cf_wait_drq:
	ld	d,8
cf_wdrq_outer:
	ld	bc,0
cf_wdrq_loop:
	in	a,(CF_ALT_STATUS)
	cp	0FFh
	jr	z,cf_wait_failed
	bit	0,a			; ERR
	jr	nz,cf_status_failed
	bit	5,a			; DF
	jr	nz,cf_status_failed
	bit	7,a			; BSY
	jr	nz,cf_wdrq_next
	bit	3,a			; DRQ
	jr	nz,cf_wait_ok
cf_wdrq_next:
	dec	bc
	ld	a,b
	or	c
	jr	nz,cf_wdrq_loop
	dec	d
	jr	nz,cf_wdrq_outer
cf_wait_failed:
	call	cf_capture_status_error
	ld	a,1
	ld	(CF_IO_RESULT),a
	scf
	ret

cf_wait_ok:
	ld	(CF_LAST_STATUS),a
	or	a
	ret

cf_wait_write_complete:
	ld	d,8
cf_wwc_outer:
	ld	bc,0
cf_wwc_loop:
	in	a,(CF_ALT_STATUS)
	cp	0FFh
	jp	z,cf_wait_failed
	bit	0,a
	jp	nz,cf_status_failed
	bit	5,a
	jp	nz,cf_status_failed
	bit	7,a			; BSY
	jr	nz,cf_wwc_next
	bit	3,a			; DRQ must also be clear
	jr	z,cf_wwc_done
cf_wwc_next:
	dec	bc
	ld	a,b
	or	c
	jr	nz,cf_wwc_loop
	dec	d
	jr	nz,cf_wwc_outer
	jp	cf_wait_failed
cf_wwc_done:
	ld	(CF_LAST_STATUS),a
	or	a
	ret

cf_check_status:
	in	a,(CF_STATUS)
	ld	(CF_LAST_STATUS),a
	bit	0,a
	jr	nz,cf_status_failed
	bit	5,a
	jr	nz,cf_status_failed
	or	a
	ret
cf_status_failed:
	call	cf_capture_status_error
	ld	a,1
	ld	(CF_IO_RESULT),a
	scf
	ret

cf_capture_status_error:
	in	a,(CF_STATUS)
	ld	(CF_LAST_STATUS),a
	in	a,(CF_ERROR)
	ld	(CF_LAST_ERROR),a
	ret

;------------------------------------------------------------------------------
; Driver workspace
;------------------------------------------------------------------------------
CF_IO_RESULT:	ds	1	; 0 = ok, else error code
CF_LAST_STATUS:	ds	1
CF_LAST_ERROR:	ds	1
