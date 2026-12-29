; Optional compact formatting helpers layered on common/sio_core.asm.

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
