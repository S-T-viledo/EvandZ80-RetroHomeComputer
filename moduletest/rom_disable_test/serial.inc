; Polling SIO A helpers.  Board clock is 1.8432 MHz, SIO clock is x64,
; therefore the terminal setting is 28800 baud 8N1.
sio_a_init:
        ld      a, 0x18
        out     (SIO_B_CTRL), a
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

sio_putc:
        push    af
sio_putc_wait:
        in      a, (SIO_A_CTRL)
        and     RR0_TX_EMPTY
        jr      z, sio_putc_wait
        pop     af
        out     (SIO_A_DATA), a
        ret

sio_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    sio_putc
        inc     hl
        jr      sio_puts

sio_hex8:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    sio_hex_nibble
        pop     af
        and     0x0F
sio_hex_nibble:
        and     0x0F
        cp      10
        jr      c, sio_hex_digit
        add     a, 'A' - 10
        jp      sio_putc
sio_hex_digit:
        add     a, '0'
        jp      sio_putc

