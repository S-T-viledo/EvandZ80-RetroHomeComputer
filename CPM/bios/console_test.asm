;==============================================================================
; console_test.asm -- P2 smoke test for the CBIOS console.
;
; Assembled as a standalone ROM (org 0000h).  It includes the very same
; console.inc that cbios.asm uses, so this exercises the shipping console code
; (SIO init + CONST/CONIN/CONOUT).  Run it in the emulator via
; CPM/tools/test_console.py: it prints a banner over SIO A, then echoes every
; received character.  For injected input "HELLO\r\n" the expected output is:
;     CPM CBIOS CONSOLE TEST
;     HELLO
;
; The test runs from ROM, so the stack is pointed at high RAM (4000h-FFFFh is
; RAM even while ROM is enabled; 0000h-3FFFh is the ROM itself).
;==============================================================================
	.cpu	z80
	.include "CPMCONF.INC"
	org	0000h

test_start:
	ld	sp,0FF00h		; stack in RAM (SP is undefined after reset)
	call	sio_a_init		; bring up the 115200 8N1 console
	ld	hl,msg
out_msg:
	ld	a,(hl)
	or	a
	jp	z,echo_loop
	ld	c,a
	call	conout		; print the character (in C)
	inc	hl
	jp	out_msg
echo_loop:
	call	conin		; blocking read; character in A
	ld	c,a
	call	conout		; echo it back
	jp	echo_loop

msg:	db	"CPM CBIOS CONSOLE TEST",0Dh,0Ah,00h

	.include "console.inc"
	end