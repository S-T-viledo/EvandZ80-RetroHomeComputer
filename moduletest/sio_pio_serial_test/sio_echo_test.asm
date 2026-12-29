;==============================================================================
; Z80 SIO A Echo Test
;
; Purpose:
;   Receive a byte from PC terminal on SIO A and transmit it back.
;   This tests RXDA as well as TXDA after the transmit-only tests pass.
;
; Terminal:
;   28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
;
; Use:
;   Burn this ROM, reset the Z80, then type in the terminal.
;   Each typed character should appear back in the terminal.
;==============================================================================

        org 0x0000

SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
PIO_A_CTRL      equ 0x05
PIO_B_CTRL      equ 0x07
STACK_TOP       equ 0xFFFE

RR0_RX_AVAIL    equ 0x01
RR0_TX_EMPTY    equ 0x04

reset:
        di
        ld      sp, STACK_TOP

        call    sio_a_init_28800_8n1
        call    pio_init_all_inputs

        ld      hl, banner
        call    sio_a_puts

main_loop:
        call    sio_a_getc             ; wait for one byte from PC
        call    sio_a_putc             ; echo it back

        cp      13                     ; make Enter readable on most terminals
        jr      nz, main_loop
        ld      a, 10
        call    sio_a_putc
        jp      main_loop

        defs    0x0038 - $, 0xFF
rst38_handler:
        reti

        defs    0x0066 - $, 0xFF
nmi_handler:
        retn

;------------------------------------------------------------------------------
; SIO A init: async 8N1, x64 clock, no interrupts.
;------------------------------------------------------------------------------
sio_a_init_28800_8n1:
        ld      a, 0x18                 ; WR0: channel reset
        out     (SIO_A_CTRL), a

        ld      a, 0x01                 ; WR1: no interrupts
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a

        ld      a, 0x04                 ; WR4: x64, async, 1 stop, no parity
        out     (SIO_A_CTRL), a
        ld      a, 0xC4
        out     (SIO_A_CTRL), a

        ld      a, 0x03                 ; WR3: Rx enable, 8-bit Rx
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a

        ld      a, 0x05                 ; WR5: DTR, 8-bit Tx, Tx enable, RTS
        out     (SIO_A_CTRL), a
        ld      a, 0xEA
        out     (SIO_A_CTRL), a
        ret

pio_init_all_inputs:
        ld      a, 0xCF
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_CTRL), a

        ld      a, 0xCF
        out     (PIO_B_CTRL), a
        ld      a, 0xFF
        out     (PIO_B_CTRL), a
        ret

;------------------------------------------------------------------------------
; Wait until SIO A has a received byte, then return it in A.
;------------------------------------------------------------------------------
sio_a_getc:
wait_rx_available:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        jr      z, wait_rx_available
        in      a, (SIO_A_DATA)
        ret

;------------------------------------------------------------------------------
; A = byte to transmit. Poll RR0 bit 2 before writing data.
;------------------------------------------------------------------------------
sio_a_putc:
        push    af
wait_tx_empty:
        in      a, (SIO_A_CTRL)
        and     RR0_TX_EMPTY
        jr      z, wait_tx_empty
        pop     af
        out     (SIO_A_DATA), a
        ret

sio_a_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    sio_a_putc
        inc     hl
        jr      sio_a_puts

banner:
        defb    "Z80 SIO A ECHO TEST", 13, 10
        defb    "Type on the PC terminal. Z80 echoes each byte.", 13, 10
        defb    13, 10, 0

