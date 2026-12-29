; Polled SIO A console used by the ROM stage.

sio_a_init:
        ld      a, 0x18
        out     (SIO_B_CTRL), a          ; channel reset B
        ld      a, 0x18
        out     (SIO_A_CTRL), a          ; channel reset A
        ld      a, 1
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a          ; WR1: all interrupts disabled
        ld      a, 4
        out     (SIO_A_CTRL), a
        ld      a, SIO_WR4_CONSOLE_8N1
        out     (SIO_A_CTRL), a
        ld      a, 3
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a          ; RX enable, 8 data bits
        ld      a, 5
        out     (SIO_A_CTRL), a
        ld      a, 0xEA
        out     (SIO_A_CTRL), a          ; TX enable, 8 bits, DTR/RTS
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

sio_crlf:
        ld      a, 13
        call    sio_putc
        ld      a, 10
        jp      sio_putc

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

; HL points to a little-endian 16-bit value.
sio_hex_word_le:
        push    de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      a, d
        call    sio_hex8
        ld      a, e
        call    sio_hex8
        pop     de
        ret

; HL points to a little-endian 32-bit value.
sio_hex_dword_le:
        push    hl
        push    bc
        ld      bc, 3
        add     hl, bc
        ld      b, 4
sio_hex_dword_loop:
        ld      a, (hl)
        call    sio_hex8
        dec     hl
        djnz    sio_hex_dword_loop
        pop     bc
        pop     hl
        ret

