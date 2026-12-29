;==============================================================================
; Z80 PIO Input Test
;
; Purpose:
;   Configure Z84C20 PIO ports A and B as inputs, then repeatedly print the
;   current port values through SIO A.
;
; Terminal:
;   28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
;
; Expected output:
;   PA=FF PB=FF
;   PA=FE PB=FF
;   ...
;
; Notes:
;   - Floating PIO input pins may read randomly. For a clean test, use pull-ups
;     and temporarily connect one input bit to GND to watch the corresponding
;     bit change from 1 to 0.
;   - PIO mode 3 bit-control is used with I/O-select = FFh, meaning all bits
;     are inputs.
;   - This version assumes 74HCT138 A<-A4, B<-A3, C<-A2 and PIO /CE on Y1.
;     Because the 138 A input is the least-significant select bit, Y1 selects
;     ports 10h-13h.
;==============================================================================

        org 0x0000

SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
PIO_A_DATA      equ 0x10
PIO_A_CTRL      equ 0x11
PIO_B_DATA      equ 0x12
PIO_B_CTRL      equ 0x13

STACK_TOP       equ 0xFFFE
RR0_TX_EMPTY    equ 0x04
DELAY_OUTER     equ 0x04

reset:
        di
        ld      sp, STACK_TOP

        call    sio_a_init_28800_8n1
        call    pio_init_all_inputs

        ld      hl, banner
        call    sio_a_puts

main_loop:
        ld      hl, pa_text
        call    sio_a_puts
        in      a, (PIO_A_DATA)
        call    sio_a_put_hex8

        ld      hl, pb_text
        call    sio_a_puts
        in      a, (PIO_B_DATA)
        call    sio_a_put_hex8
        call    sio_a_crlf

        call    delay_visible
        jp      main_loop

        defs    0x0038 - $, 0xFF
rst38_handler:
        reti

        defs    0x0066 - $, 0xFF
nmi_handler:
        retn

sio_a_init_28800_8n1:
        ld      a, 0x18
        out     (SIO_A_CTRL), a

        ld      a, 0x01
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a

        ld      a, 0x04
        out     (SIO_A_CTRL), a
        ld      a, 0xC4
        out     (SIO_A_CTRL), a

        ld      a, 0x03
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a

        ld      a, 0x05
        out     (SIO_A_CTRL), a
        ld      a, 0xEA
        out     (SIO_A_CTRL), a
        ret

pio_init_all_inputs:
        ld      a, 0xCF                 ; mode 3: bit-control mode
        out     (PIO_A_CTRL), a
        ld      a, 0xFF                 ; I/O select: 1=input for each bit
        out     (PIO_A_CTRL), a

        ld      a, 0xCF
        out     (PIO_B_CTRL), a
        ld      a, 0xFF
        out     (PIO_B_CTRL), a
        ret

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

sio_a_crlf:
        ld      a, 13
        call    sio_a_putc
        ld      a, 10
        jp      sio_a_putc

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
        add     a, 0x37
        jp      sio_a_putc
hex_digit:
        add     a, 0x30
        jp      sio_a_putc

delay_visible:
        ld      b, DELAY_OUTER
delay_outer:
        ld      de, 0xFFFF
delay_inner:
        dec     de
        ld      a, d
        or      e
        jr      nz, delay_inner
        djnz    delay_outer
        ret

banner:
        defb    "Z80 PIO INPUT TEST", 13, 10
        defb    "PIO A/B mode 3, all bits input.", 13, 10
        defb    "Ground an input bit and watch it change to 0.", 13, 10
        defb    13, 10, 0

pa_text:
        defb    "PA=", 0
pb_text:
        defb    " PB=", 0
