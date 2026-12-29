;==============================================================================
; console.inc -- CBIOS console routines + SIO channel A driver.
;
; Shared by cbios.asm (the shipping BIOS) and console_test.asm (the P2 smoke
; test) so the test exercises exactly the code that runs on the board.
;
; The including source must: use .cpu z80, .include "CPMCONF.INC" first (for
; the SIO_* / console constants), and set its own org.  All calls here are
; relative, so the block works at any origin.
;
; Register conventions (verified against the DRI MDS-800 BIOS and bdos.asm):
;   CONST -> A = 0FFh if a character is ready, else 00h
;   CONIN -> character returned in A (blocking)
;   CONOUT-> character taken from C
;   LIST / PUNCH -> character in C;  READER -> character in A
;==============================================================================

;------------------------------------------------------------------------------
; Console -- SIO channel A, polled (interrupts stay off; see WBOOT).
;------------------------------------------------------------------------------
const:
	in	a,(SIO_A_CTRL)		; RR0 status
	and	SIO_RR0_RX_AVAIL
	jr	z,const_no
	ld	a,0FFh
	ret
const_no:
	xor	a
	ret

conin:					; blocking; character in A
	call	sio_getc
	ret

conout:				; character in C
	ld	a,c
	call	sio_putc
	ret

;------------------------------------------------------------------------------
; List / punch / reader -- no physical devices; safe placeholders.
;------------------------------------------------------------------------------
list:					; character in C: discard
	ret
punch:				; character in C: discard
	ret
reader:				; no reader: report EOF (Ctrl-Z)
	ld	a,01Ah
	ret
listst:				; pretend the list device is ready
	ld	a,0FFh
	ret

;------------------------------------------------------------------------------
; SIO driver (channel A).  init/putc are copied from the frozen ROM's
; rom/src/serial.asm (field-proven); getc is the polled receive counterpart.
;------------------------------------------------------------------------------
sio_a_init:
	ld	a,018h
	out	(SIO_B_CTRL),a		; reset channel B
	ld	a,018h
	out	(SIO_A_CTRL),a		; reset channel A
	ld	a,1
	out	(SIO_A_CTRL),a		; select WR1
	xor	a
	out	(SIO_A_CTRL),a		; WR1 = 0: all interrupts disabled
	ld	a,4
	out	(SIO_A_CTRL),a		; select WR4
	ld	a,SIO_WR4_CONSOLE_8N1
	out	(SIO_A_CTRL),a		; WR4: /64 -> 115200 @ 7.3728 MHz
	ld	a,3
	out	(SIO_A_CTRL),a		; select WR3
	ld	a,0C1h
	out	(SIO_A_CTRL),a		; WR3: RX enable, 8 data bits
	ld	a,5
	out	(SIO_A_CTRL),a		; select WR5
	ld	a,0EAh
	out	(SIO_A_CTRL),a		; WR5: TX enable, 8 bits, DTR/RTS
	ret

sio_putc:				; transmit A (wait for TX empty)
	push	af
sio_putc_w:
	in	a,(SIO_A_CTRL)
	and	SIO_RR0_TX_EMPTY
	jr	z,sio_putc_w
	pop	af
	out	(SIO_A_DATA),a
	ret

sio_getc:				; receive into A (wait for RX ready)
sio_getc_w:
	in	a,(SIO_A_CTRL)
	and	SIO_RR0_RX_AVAIL
	jr	z,sio_getc_w
	in	a,(SIO_A_DATA)
	ret