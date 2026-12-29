; Shared minimal polled SIO A console.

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
        ld      a, SIO_WR4_CONSOLE_8N1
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
        and     SIO_RR0_TX_EMPTY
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
