; Physical lines: 255 printable ASCII/tab bytes plus NUL. CRLF/LF/CR,
; final unterminated line. Error paths never return a truncated line.
; NC/HL=line, C/A=0 EOF, C/A=nonzero error. State is in BSS across I/O.
nf_read_line:
        ld      hl, 0
        ld      (nf_line_length), hl
nf_line_read:
        call    NF_READ_ROUTINE
        jr      c, nf_line_eof
        ld      e, a
        ld      a, (nf_skip_lf)
        or      a
        jr      z, nf_line_char
        xor     a
        ld      (nf_skip_lf), a
        ld      a, e
        cp      10
        jr      z, nf_line_read
nf_line_char:
        ld      a, e
        cp      13
        jr      z, nf_line_cr
        cp      10
        jr      z, nf_line_done
        cp      9
        jr      z, nf_line_store
        cp      32
        jr      c, nf_line_ascii_error
        cp      127
        jr      nc, nf_line_ascii_error
nf_line_store:
        ld      (nf_digit), a
        ld      hl, (nf_line_length)
        ld      a, l
        cp      255
        jr      z, nf_line_long
        ld      de, nf_line
        add     hl, de
        ld      a, (nf_digit)
        ld      (hl), a
        ld      hl, (nf_line_length)
        inc     hl
        ld      (nf_line_length), hl
        jr      nf_line_read
nf_line_cr:
        ld      a, 1
        ld      (nf_skip_lf), a
nf_line_done:
        ld      hl, (nf_line_length)
        ld      de, nf_line
        add     hl, de
        ld      (hl), 0
        ld      hl, (nf_line_number)
        inc     hl
        ld      (nf_line_number), hl
        ld      a, h
        or      l
        jr      z, nf_line_count_error
        ld      hl, nf_line
        xor     a
        ret
nf_line_eof:
        or      a
        jr      nz, nf_line_error
        ld      hl, (nf_line_length)
        ld      a, h
        or      l
        jr      nz, nf_line_done
        xor     a
        scf
        ret
nf_line_long:
        ld      a, NF_ERR_LINE
        jr      nf_line_error
nf_line_ascii_error:
        ld      a, NF_ERR_ASCII
        jr      nf_line_error
nf_line_count_error:
        ld      a, NS_ERR_SIZE
        scf
        ret
nf_line_error:
        push    af
        ld      hl, (nf_line_number)
        inc     hl
        ld      (nf_line_number), hl
        pop     af
        scf
        ret
