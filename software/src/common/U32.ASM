; Small shared helpers for little-endian 32-bit LBA values.

; Copy four bytes from HL to DE while preserving BC.
copy_dword:
        push    bc
        ld      bc, 4
        ldir
        pop     bc
        ret

; Add unsigned BC to the little-endian dword at HL.
add_bc_to_dword:
        ld      a, (hl)
        add     a, c
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, b
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, 0
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, 0
        ld      (hl), a
        ret

increment_dword:
        ld      b, 4
increment_dword_loop:
        ld      a, (hl)
        inc     a
        ld      (hl), a
        ret     nz
        inc     hl
        djnz    increment_dword_loop
        ret
