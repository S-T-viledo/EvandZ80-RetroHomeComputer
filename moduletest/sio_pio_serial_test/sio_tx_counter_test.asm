;==============================================================================
; Z80 SIO A TX Counter Test
;
; Purpose:
;   Continuous transmit stress test after the first HELLO test passes.
;   The terminal should show:
;       HELLO 0000
;       HELLO 0001
;       HELLO 0002
;       ...
;
; Terminal:
;   28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
;
; Hardware assumptions:
;   SIO A data    = port 00h
;   SIO A control = port 01h
;   COM_CLK       = 1.8432 MHz on TXCA/RXCA
;   SIO WR4 x64   = 28800 baud
;==============================================================================

        org 0x0000

SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
PIO_A_CTRL      equ 0x05
PIO_B_CTRL      equ 0x07
STACK_TOP       equ 0xFFFE

RR0_TX_EMPTY    equ 0x04

reset:
        di
        ld      sp, STACK_TOP

        call    sio_a_init_28800_8n1
        call    pio_init_all_inputs

        ld      hl, banner
        call    sio_a_puts

        ld      hl, 0x0000              ; HL is the visible line counter.

main_loop:
        push    hl
        ld      hl, hello_prefix
        call    sio_a_puts
        pop     hl

        push    hl
        call    sio_a_put_hex16
        call    sio_a_crlf
        pop     hl

        inc     hl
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

;------------------------------------------------------------------------------
; Keep PIO pins as inputs while this serial test is running.
;------------------------------------------------------------------------------
pio_init_all_inputs:
        ld      a, 0xCF                 ; PIO mode 3, bit control
        out     (PIO_A_CTRL), a
        ld      a, 0xFF                 ; all input bits
        out     (PIO_A_CTRL), a

        ld      a, 0xCF
        out     (PIO_B_CTRL), a
        ld      a, 0xFF
        out     (PIO_B_CTRL), a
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

;------------------------------------------------------------------------------
; HL = zero-terminated string.
;------------------------------------------------------------------------------
sio_a_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    sio_a_putc
        inc     hl
        jr      sio_a_puts

sio_a_crlf:
        ld      a, 13
        call    sio_a_putc
        ld      a, 10
        jp      sio_a_putc

;------------------------------------------------------------------------------
; Print HL as four hexadecimal digits. HL is not preserved by this routine.
;------------------------------------------------------------------------------
sio_a_put_hex16:
        ld      a, h
        call    sio_a_put_hex8
        ld      a, l
        jp      sio_a_put_hex8

sio_a_put_hex8:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    sio_a_put_hex_nibble
        pop     af
        and     0x0F
        jp      sio_a_put_hex_nibble

sio_a_put_hex_nibble:
        and     0x0F
        cp      0x0A
        jr      c, hex_digit
        add     a, 0x37                 ; 10 -> 'A'
        jp      sio_a_putc
hex_digit:
        add     a, 0x30                 ; 0 -> '0'
        jp      sio_a_putc

banner:
        defb    "Z80 SIO A TX COUNTER TEST", 13, 10
        defb    "Expect continuous HELLO xxxx lines.", 13, 10
        defb    13, 10, 0

hello_prefix:
        defb    "HELLO ", 0

