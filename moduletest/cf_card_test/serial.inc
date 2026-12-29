sio_a_init:
        ld      a, 0x18
        out     (SIO_B_CTRL), a
        ld      a, 0x18
        out     (SIO_A_CTRL), a
        ld      a, 1
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a
        ld      a, 4
        out     (SIO_A_CTRL), a
        ld      a, 0xC4
        out     (SIO_A_CTRL), a
        ld      a, 3
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a
        ld      a, 5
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

sio_getc:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        jr      z, sio_getc
        in      a, (SIO_A_DATA)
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

sio_hex16:
        ld      a, h
        call    sio_hex8
        ld      a, l
        jp      sio_hex8

sio_crlf:
        ld      a, 13
        call    sio_putc
        ld      a, 10
        jp      sio_putc

