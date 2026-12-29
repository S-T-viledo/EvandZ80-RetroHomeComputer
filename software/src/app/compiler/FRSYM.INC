; Variable-length records [length][uppercase name][32-bit LE value].
; Bounds are checked before append. Full spelling compared, no truncation.
; Linear lookup is a bounded stage-2 implementation, replaceable by hashing.
; nf_lookup: NC/HL points to value; C/A=undefined.
nf_lookup:
        ld      hl, nf_symbols
nf_lookup_record:
        ld      de, (nf_symbol_end)
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      z, nf_lookup_missing
        ld      b, (hl)
        inc     hl
        ld      a, (nf_name_length)
        cp      b
        jr      nz, nf_lookup_skip
        push    hl
        ld      de, nf_name
nf_lookup_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, nf_lookup_mismatch
        inc     hl
        inc     de
        djnz    nf_lookup_compare
        pop     de
        xor     a
        ret
nf_lookup_mismatch:
        pop     hl
        ld      a, (nf_name_length)
        ld      b, a
nf_lookup_skip:
        ld      e, b
        ld      d, 0
        add     hl, de
        ld      de, 4
        add     hl, de
        jr      nf_lookup_record
nf_lookup_missing:
        ld      a, NF_ERR_UNDEFINED
        scf
        ret

nf_define:
        ld      hl, nf_define_name
        ld      de, nf_name
        ld      a, (nf_define_length)
        ld      (nf_name_length), a
        ld      c, a
        ld      b, 0
        ldir
        call    nf_lookup
        jr      nc, nf_duplicate
        ld      a, (nf_name_length)
        add     a, 5
        ld      e, a
        ld      d, 0
        ld      hl, (nf_symbol_end)
        add     hl, de
        ld      de, ns_bss_end
        or      a
        sbc     hl, de
        jr      c, nf_define_space_ok
        jr      z, nf_define_space_ok
        ld      a, NF_ERR_SYMBOL_SPACE
        scf
        ret
nf_define_space_ok:
        ld      hl, (nf_symbol_end)
        ld      a, (nf_name_length)
        ld      (hl), a
        inc     hl
        ex      de, hl
        ld      hl, nf_name
        ld      c, a
        ld      b, 0
        ldir
        ld      hl, nf_value
        ld      bc, 4
        ldir
        ld      (nf_symbol_end), de
        xor     a
        ret
nf_duplicate:
        ld      a, NF_ERR_DUPLICATE
        scf
        ret

; Probe statement handling is separate from lex/eval and will be replaced
; by the assembler's opcode/directive dispatcher in the next stage.
nf_statement:
        xor     a
        ld      (nf_define_flag), a
        ld      hl, nf_line
        ld      (nf_cursor), hl
        call    nf_lex
        ret     c
        or      a
        ret     z
        cp      NF_TOKEN_NAME
        jr      nz, nf_statement_expression
        ld      a, (nf_name_length)
        ld      (nf_define_length), a
        ld      c, a
        ld      b, 0
        ld      hl, nf_name
        ld      de, nf_define_name
        ldir
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jr      nz, nf_statement_expression
        ld      a, (nf_name_length)
        cp      3
        jr      nz, nf_statement_expression
        ld      hl, nf_name
        ld      a, (hl)
        cp      'E'
        jr      nz, nf_statement_expression
        inc     hl
        ld      a, (hl)
        cp      'Q'
        jr      nz, nf_statement_expression
        inc     hl
        ld      a, (hl)
        cp      'U'
        jr      nz, nf_statement_expression
        ld      a, 1
        ld      (nf_define_flag), a
        jr      nf_statement_eval
nf_statement_expression:
        ld      hl, nf_line
        ld      (nf_cursor), hl
nf_statement_eval:
        call    nf_eval
        ret     c
        ld      hl, (nf_cursor)
        ld      a, (hl)
        or      a
        jr      z, nf_statement_done
        cp      ';'
        jp      nz, nf_syntax_error
nf_statement_done:
        ld      a, (nf_define_flag)
        or      a
        jp      nz, nf_define
        ld      hl, (nf_output_bytes)
        ld      de, 4
        add     hl, de
        ld      a, h
        cp      0xB4
        jr      nc, nf_statement_size
        ld      (nf_output_bytes), hl
        ld      hl, nf_value
        ld      b, 4
nf_statement_emit:
        ld      a, (hl)
        call    ns_write_byte
        ret     c
        inc     hl
        djnz    nf_statement_emit
        ld      hl, (nf_pc)
        ld      de, 4
        add     hl, de
        ld      (nf_pc), hl
        xor     a
        ret
nf_statement_size:
        ld      a, NS_ERR_SIZE
        scf
        ret
