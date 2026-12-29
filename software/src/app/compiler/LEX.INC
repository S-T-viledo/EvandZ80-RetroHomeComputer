; Cursor and token payloads live in BSS. NC/A=token, C/A=error.
; Tokens end at NUL, comment or comma, leaving the delimiter unconsumed.
nf_lex:
        call    NF_LEX_META_CLEAR
        ld      hl, (nf_cursor)
nf_lex_space:
        ld      a, (hl)
        cp      ' '
        jr      z, nf_lex_skip
        cp      9
        jr      nz, nf_lex_start
nf_lex_skip:
        inc     hl
        jr      nf_lex_space
nf_lex_start:
        ld      (nf_cursor), hl
        or      a
        ret     z
        cp      ';'
        jp      z, nf_lex_end
        cp      ','
        jp      z, nf_lex_end
        cp      0x27
        jp      z, nf_lex_char
        cp      '$'
        jp      z, nf_lex_dollar
        cp      '0'
        jr      c, nf_lex_not_number
        cp      '9' + 1
        jp      c, nf_lex_number
nf_lex_not_number:
        call    nf_is_name_first
        jp      nc, nf_lex_name
        ld      de, nf_operator_chars
        ld      b, 11
nf_lex_operator:
        ld      a, (de)
        cp      (hl)
        jr      z, nf_lex_operator_found
        inc     de
        djnz    nf_lex_operator
        ld      a, (hl)
        inc     hl
        cp      '<'
        jr      z, nf_lex_less
        cp      '>'
        jr      z, nf_lex_greater
        cp      '='
        jr      z, nf_lex_equal
        cp      '!'
        jr      z, nf_lex_not_equal
        jp      nf_syntax_error
nf_lex_operator_found:
        ld      a, 11
        sub     b
        ld      e, a
        ld      d, 0
        push    hl
        ld      hl, nf_operator_codes
        add     hl, de
        ld      a, (hl)
        pop     hl
        inc     hl
nf_lex_operator_return:
        ld      (nf_cursor), hl
        or      a
        ret
nf_lex_less:
        ld      a, (hl)
        cp      '<'
        ld      a, NF_SHL
        jr      z, nf_lex_pair
        ld      a, (hl)
        cp      '='
        ld      a, NF_LE
        jr      z, nf_lex_pair
        ld      a, NF_LT
        jr      nf_lex_operator_return
nf_lex_greater:
        ld      a, (hl)
        cp      '>'
        ld      a, NF_SHR
        jr      z, nf_lex_pair
        ld      a, (hl)
        cp      '='
        ld      a, NF_GE
        jr      z, nf_lex_pair
        ld      a, NF_GT
        jr      nf_lex_operator_return
nf_lex_equal:
        ld      a, (hl)
        cp      '='
        jp      nz, nf_syntax_error
        ld      a, NF_EQ
        jr      nf_lex_pair
nf_lex_not_equal:
        ld      a, (hl)
        cp      '='
        jp      nz, nf_syntax_error
        ld      a, NF_NE
nf_lex_pair:
        inc     hl
        jr      nf_lex_operator_return
nf_lex_end:
        xor     a
        ret

nf_upper:
        cp      'a'
        ret     c
        cp      'z' + 1
        ret     nc
        sub     32
        ret
; NC for A..Z/a..z/_/. and C otherwise. A normalized on success.
nf_is_name_first:
        call    nf_upper
        cp      '_'
        ret     z
        cp      '.'
        ret     z
        cp      'A'
        ret     c
        cp      'Z' + 1
        ccf
        ret
nf_is_name_char:
        cp      '0'
        jr      c, nf_is_name_first
        cp      '9' + 1
        jr      nc, nf_is_name_first
        or      a
        ret

nf_lex_name:
        ld      de, nf_name
        ld      b, 0
nf_name_loop:
        ld      a, (hl)
        call    nf_is_name_char
        jr      c, nf_name_done
        ld      c, a
        ld      a, b
        cp      63
        jp      z, nf_name_error
        ld      a, c
        ld      (de), a
        inc     de
        inc     hl
        inc     b
        jr      nf_name_loop
nf_name_done:
        xor     a
        ld      (de), a
        ld      a, b
        ld      (nf_name_length), a
        ld      (nf_cursor), hl
        ld      a, b
        cp      3
        jr      nz, nf_name_check_high
        ld      hl, nf_name
        ld      a, (hl)
        cp      'L'
        jr      nz, nf_name_ordinary
        inc     hl
        ld      a, (hl)
        cp      'O'
        jr      nz, nf_name_ordinary
        inc     hl
        ld      a, (hl)
        cp      'W'
        jr      nz, nf_name_ordinary
        ld      a, NF_LOW
        or      a
        ret
nf_name_check_high:
        cp      4
        jr      nz, nf_name_ordinary
        ld      hl, nf_name
        ld      a, (hl)
        cp      'H'
        jr      nz, nf_name_ordinary
        inc     hl
        ld      a, (hl)
        cp      'I'
        jr      nz, nf_name_ordinary
        inc     hl
        ld      a, (hl)
        cp      'G'
        jr      nz, nf_name_ordinary
        inc     hl
        ld      a, (hl)
        cp      'H'
        jr      nz, nf_name_ordinary
        ld      a, NF_HIGH
        or      a
        ret
nf_name_ordinary:
        ld      a, NF_TOKEN_NAME
        or      a
        ret
nf_name_error:
        ld      a, NF_ERR_NAME
        scf
        ret

nf_lex_char:
        inc     hl
        ld      e, (hl)
        ld      a, e
        or      a
        jp      z, nf_syntax_error
        inc     hl
        ld      a, (hl)
        cp      0x27
        jp      nz, nf_syntax_error
        inc     hl
        ld      (nf_cursor), hl
        ld      hl, nf_value
        ld      (hl), e
        inc     hl
        ld      (hl), 0
        inc     hl
        ld      (hl), 0
        inc     hl
        ld      (hl), 0
        ld      a, NF_TOKEN_VALUE
        or      a
        ret

nf_lex_dollar:
        inc     hl
        ld      a, (hl)
        call    nf_hex_value
        jr      nc, nf_number_hex_start
        ld      (nf_cursor), hl
        ld      hl, (nf_pc)
        ld      (nf_value), hl
        ld      hl, (NF_PC_UPPER)
        ld      (nf_value + 2), hl
        call    NF_PC_META
        ld      a, NF_TOKEN_VALUE
        or      a
        ret

; Collect literal boundary first, so 10h/10b/0x10 can be distinguished
; without truncation or accepting a malformed suffix as another token.
nf_lex_number:
        ld      a, 10
        ld      (nf_base), a
        ld      a, (hl)
        cp      '0'
        jr      nz, nf_number_scan_start
        inc     hl
        ld      a, (hl)
        call    nf_upper
        cp      'X'
        jr      z, nf_number_hex_prefix
        cp      'B'
        jr      z, nf_number_binary_prefix
        dec     hl
nf_number_scan_start:
        push    hl
nf_number_scan:
        ld      a, (hl)
        call    nf_is_name_char
        jr      c, nf_number_scan_end
        inc     hl
        jr      nf_number_scan
nf_number_scan_end:
        ld      (nf_cursor), hl
        dec     hl
        ld      a, (hl)
        call    nf_upper
        cp      'H'
        jr      z, nf_number_hex_suffix
        cp      'B'
        jr      z, nf_number_binary_suffix
        inc     hl
        jr      nf_number_scan_ready
nf_number_hex_suffix:
        ld      a, 16
        jr      nf_number_suffix
nf_number_binary_suffix:
        ld      a, 2
nf_number_suffix:
        ld      (nf_base), a
nf_number_scan_ready:
        ld      (nf_number_end), hl
        pop     hl
        jp      nf_number_convert
nf_number_hex_prefix:
        inc     hl
nf_number_hex_start:
        ld      a, 16
        jr      nf_number_prefixed
nf_number_binary_prefix:
        inc     hl
        ld      a, 2
nf_number_prefixed:
        ld      (nf_base), a
        push    hl
nf_number_prefix_scan:
        ld      a, (hl)
        call    nf_is_name_char
        jr      c, nf_number_prefix_end
        inc     hl
        jr      nf_number_prefix_scan
nf_number_prefix_end:
        ld      (nf_cursor), hl
        ld      (nf_number_end), hl
        pop     hl
nf_number_convert:
        ld      de, (nf_number_end)
        or      a
        push    hl
        sbc     hl, de
        pop     hl
        jp      z, nf_number_error
        push    hl
        ld      hl, 0
        ld      (nf_value), hl
        ld      (nf_value + 2), hl
        pop     hl
nf_number_digit_loop:
        ld      de, (nf_number_end)
        or      a
        push    hl
        sbc     hl, de
        pop     hl
        jr      z, nf_number_done
        ld      a, (hl)
        call    nf_hex_value
        jp      c, nf_number_error
        ld      (nf_digit), a
        ld      a, (nf_base)
        ld      b, a
        ld      a, (nf_digit)
        cp      b
        jp      nc, nf_number_error
        push    hl
        call    nf_number_accumulate
        pop     hl
        ret     c
        inc     hl
        jr      nf_number_digit_loop
nf_number_done:
        ld      a, NF_TOKEN_VALUE
        or      a
        ret

nf_hex_value:
        call    nf_upper
        cp      '0'
        jr      c, nf_hex_bad
        cp      '9' + 1
        jr      c, nf_hex_decimal
        cp      'A'
        jr      c, nf_hex_bad
        cp      'F' + 1
        jr      nc, nf_hex_bad
        sub     'A' - 10
        ret
nf_hex_decimal:
        sub     '0'
        ret
nf_hex_bad:
        scf
        ret

; Checked 32-bit literal accumulation. Separate from wrapping expression
; arithmetic: an out-of-range spelling must not silently lose high bits.
nf_number_accumulate:
        ld      hl, 0
        ld      (nf_result), hl
        ld      (nf_result + 2), hl
        ld      a, (nf_base)
        ld      b, a
nf_number_multiply:
        ld      hl, (nf_result)
        ld      de, (nf_value)
        add     hl, de
        ld      (nf_result), hl
        ld      hl, (nf_result + 2)
        ld      de, (nf_value + 2)
        adc     hl, de
        ld      (nf_result + 2), hl
        jp      c, nf_number_error
        djnz    nf_number_multiply
        ld      a, (nf_digit)
        ld      hl, nf_result
        add     a, (hl)
        ld      (hl), a
        ld      b, 3
nf_number_carry:
        inc     hl
        ld      a, 0
        adc     a, (hl)
        ld      (hl), a
        djnz    nf_number_carry
        jp      c, nf_number_error
        ld      hl, nf_result
        ld      de, nf_value
        ld      bc, 4
        ldir
        xor     a
        ret
nf_number_error:
        ld      a, NF_ERR_NUMBER
        scf
        ret

nf_operator_chars:
        defm    "|^&+-*/%~()"
nf_operator_codes:
        defb    NF_OR, NF_XOR, NF_AND, NF_ADD, NF_SUB
        defb    NF_MUL, NF_DIV, NF_MOD, NF_NOT, NF_OPEN, NF_CLOSE
