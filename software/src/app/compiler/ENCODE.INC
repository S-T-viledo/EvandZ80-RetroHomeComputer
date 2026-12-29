; Statement parser and first encoder slice. The parser keeps all mutable text
; in BSS; no source line is retained after process_line returns.
AK_IMM                  equ 1
AK_R8                   equ 2
AK_R16                  equ 3
AK_MEMHL                equ 4
AK_MEMABS               equ 5

asm_process_line:
        ; Hash normalized physical lines, including comments and delimiters.
        ; LF/CRLF have equivalent semantics; instruction bytes are not hashed
        ; in pass 1 because forward references have not been resolved yet.
        ld      hl, nf_line
        ld      bc, (nf_line_length)
asm_line_crc:
        ld      a, b
        or      c
        jr      z, asm_line_crc_done
        ld      a, (hl)
        call    ns_crc_byte
        inc     hl
        dec     bc
        jr      asm_line_crc
asm_line_crc_done:
        ld      a, 10
        call    ns_crc_byte
        ld      hl, (ns_crc)
        ld      (asm_source_crc), hl
        ld      hl, nf_line
        ld      (nf_cursor), hl
        call    nf_lex
        ret     c
        or      a
        ret     z
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        call    asm_conditional_line
        ret     c
        or      a
        ret     nz
        ; A leading name followed by ':' is a label.
        call    asm_skip_space
        cp      ':'
        jr      nz, asm_no_label
        inc     hl
        ld      (nf_cursor), hl
        ld      (asm_saved_cursor), hl
        call    asm_copy_name_to_pending
        call    nf_lex
        ret     c
        or      a
        jr      z, asm_label_empty
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        ld      hl, nf_equ_name
        call    asm_name_match
        jr      nz, asm_label_with_instruction
        call    asm_eval_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_restore_pending_name
        jp      asm_define
asm_label_with_instruction:
        call    asm_restore_pending_name
        call    asm_define_label
        ret     c
        ld      hl, (asm_saved_cursor)
        ld      (nf_cursor), hl
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        jr      asm_dispatch
asm_label_empty:
        call    asm_restore_pending_name
        jp      asm_define_label
asm_no_label:
        ; Detect NAME EQU expression without consuming the name as mnemonic.
        call    asm_copy_name_to_pending
        ld      hl, (nf_cursor)
        ld      (asm_saved_cursor), hl
        call    nf_lex
        jr      c, asm_no_label_dispatch
        cp      NF_TOKEN_NAME
        jr      nz, asm_no_label_dispatch
        ld      hl, nf_equ_name
        call    asm_name_match
        jr      nz, asm_no_label_dispatch
        call    asm_eval_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_restore_pending_name
        jp      asm_define
asm_no_label_dispatch:
        call    asm_restore_pending_name
        ld      hl, (asm_saved_cursor)
        ld      (nf_cursor), hl
asm_dispatch:
        jp      asm_encode_instruction

asm_copy_name_to_pending:
        ld      a, (nf_name_length)
        ld      (asm_pending_length), a
        ld      c, a
        ld      b, 0
        ld      hl, nf_name
        ld      de, asm_pending_name
        ldir
        xor     a
        ld      (de), a
        ret
asm_restore_pending_name:
        ld      a, (asm_pending_length)
        ld      (nf_name_length), a
        ld      c, a
        ld      b, 0
        ld      hl, asm_pending_name
        ld      de, nf_name
        ldir
        ret
asm_define_label:
        xor     a
        ld      (asm_unresolved), a
        ld      hl, (nf_pc)
        ld      (nf_value), hl
        ld      hl, (asm_pc_upper)
        ld      (nf_value + 2), hl
        call    ao_clear_meta
        call    ao_pc_meta
        jp      asm_define

; Z if the current token equals the NUL-terminated uppercase string at HL.
asm_name_match:
        push    hl
        push    bc
        push    de
        ld      a, (nf_name_length)
        ld      b, a
        ld      de, nf_name
asm_name_match_loop:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_name_match_done
        inc     hl
        inc     de
        djnz    asm_name_match_loop
        xor     a
        cp      (hl)
asm_name_match_done:
        pop     de
        pop     bc
        pop     hl
        ret

asm_skip_space:
        ld      hl, (nf_cursor)
asm_space_loop:
        ld      a, (hl)
        cp      ' '
        jr      z, asm_space_next
        cp      9
        jr      nz, asm_space_done
asm_space_next:
        inc     hl
        jr      asm_space_loop
asm_space_done:
        ld      (nf_cursor), hl
        ret

asm_at_end:
        ld      hl, (nf_cursor)
asm_at_end_skip:
        ld      a, (hl)
        cp      ' '
        jr      z, asm_at_end_inc
        cp      9
        jr      nz, asm_at_end_check
asm_at_end_inc:
        inc     hl
        jr      asm_at_end_skip
asm_at_end_check:
        cp      0
        ret     z
        cp      ';'
        ret
asm_expect_comma:
        ld      hl, (nf_cursor)
asm_comma_skip:
        ld      a, (hl)
        cp      ' '
        jr      z, asm_comma_inc
        cp      9
        jr      nz, asm_comma_check
asm_comma_inc:
        inc     hl
        jr      asm_comma_skip
asm_comma_check:
        cp      ','
        jp      nz, asm_syntax
        inc     hl
        ld      (nf_cursor), hl
        xor     a
        ret

asm_eval_operand:
        xor     a
        ld      (asm_unresolved), a
        call    nf_eval
        ret     c
        ld      a, (asm_pass)
        cp      2
        ret     z
        ld      a, (asm_unresolved)
        or      a
        ret     z
        ; The result is not valid until pass 2. Count fixed-width operands
        ; using a placeholder and defer all immediate/range checks.
        ld      hl, 0
        ld      (nf_value), hl
        ld      (nf_value + 2), hl
        xor     a
        ret
asm_apply_expression:
        ld      a, (ao_mode)
        or      a
        jr      z, asm_apply_raw
        call    ao_apply
        jr      asm_apply_checked
asm_apply_raw:
        call    nf_apply
asm_apply_checked:
        ret     nc
        ld      c, a
        ld      a, (asm_pass)
        cp      2
        jr      z, asm_expression_error
        ld      a, (asm_unresolved)
        or      a
        jr      z, asm_expression_error
        ; An unresolved divisor/shift may temporarily fail numerically.
        ; Syntax, literal overflow and stack limits remain strict; this
        ; hook handles only the already-tokenized arithmetic operation.
        ld      a, c
        cp      NF_ERR_DIV_ZERO
        jr      z, asm_expression_placeholder
        cp      0x84
        jr      z, asm_expression_placeholder
        cp      NF_ERR_NUMBER
        jr      nz, asm_expression_error
asm_expression_placeholder:
        ld      hl, 0
        ld      (nf_result), hl
        ld      (nf_result + 2), hl
        ld      (ao_result), hl
        ld      (ao_result + 2), hl
        xor     a
        ret
asm_expression_error:
        ld      a, c
        scf
        ret
asm_require_known:
        ld      a, (asm_unresolved)
        or      a
        jp      z, ao_require_abs
        ld      a, NA_ERR_UNDEFINED
        scf
        ret
asm_range_byte:
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_byte_range
asm_range_byte_abs:
        ld      a, (nf_value + 1)
        ld      b, a
        ld      a, (nf_value + 2)
        or      b
        ld      b, a
        ld      a, (nf_value + 3)
        or      b
        jr      z, asm_range_byte_ok
        cp      0xFF
        jr      nz, asm_range_error
        ld      a, (nf_value + 2)
        cp      0xFF
        jr      nz, asm_range_error
        ld      a, (nf_value + 1)
        cp      0xFF
        jr      nz, asm_range_error
        ld      a, (nf_value)
        cp      0x80
        jr      c, asm_range_error
asm_range_byte_ok:
        xor     a
        ret
asm_range_word:
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_word_range
asm_range_word_abs:
        ld      a, (nf_value + 2)
        ld      b, a
        ld      a, (nf_value + 3)
        or      b
        jr      z, asm_range_word_ok
        cp      0xFF
        jr      nz, asm_range_error
        ld      a, (nf_value + 2)
        cp      0xFF
        jr      nz, asm_range_error
        ld      a, (nf_value + 1)
        and     0x80
        jr      z, asm_range_error
asm_range_word_ok:
        xor     a
        ret
asm_range_error:
        ld      a, NA_ERR_RANGE
        scf
        ret
asm_range_address:
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_address_range
asm_range_address_abs:
        ld      hl, (nf_value + 2)
        ld      a, h
        or      l
        jr      nz, asm_range_error
        xor     a
        ret

asm_do_org:
        ld      a, (ao_mode)
        or      a
        jp      nz, asm_syntax
        call    asm_eval_operand
        ret     c
        call    asm_require_known
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_range_address
        ret     c
        ld      a, (asm_org_seen)
        or      a
        jp      nz, asm_syntax
        ld      hl, (asm_bytes)
        ld      a, h
        or      l
        jp      nz, asm_syntax
        ld      a, 1
        ld      (asm_org_seen), a
        ld      hl, (nf_value)
        ld      (nf_pc), hl
        ld      hl, 0
        ld      (asm_pc_upper), hl
        xor     a
        ret
asm_do_db:
        call    asm_skip_space
        cp      0x22
        jr      z, asm_db_string
        call    asm_eval_operand
        ret     c
        call    asm_range_byte
        ret     c
        call    asm_emit_value_byte
        ret     c
        call    asm_at_end
        ret     z
        call    asm_expect_comma
        ret     c
        jr      asm_do_db
asm_db_string:
        call    asm_string
        ret     c
        call    asm_at_end
        ret     z
        call    asm_expect_comma
        ret     c
        jr      asm_do_db

asm_do_dm:
        ; Actual OS sources use DEFM "text",13,10,0. DB and DEFM
        ; therefore share the same mixed string/byte list semantics.
        jp      asm_do_db
asm_string:
        inc     hl
asm_string_byte:
        ld      a, (hl)
        or      a
        jp      z, asm_syntax
        cp      0x22
        jr      z, asm_string_end
        call    asm_emit_byte
        ret     c
        inc     hl
        jr      asm_string_byte
asm_string_end:
        inc     hl
        ld      (nf_cursor), hl
        xor     a
        ret
asm_do_dw:
        call    asm_eval_operand
        ret     c
        call    asm_range_word
        ret     c
        call    asm_emit_value_word
        ret     c
        call    asm_at_end
        ret     z
        call    asm_expect_comma
        ret     c
        jr      asm_do_dw
asm_do_ds:
        call    asm_eval_operand
        ret     c
        call    asm_require_known
        ret     c
        call    asm_range_address
        ret     c
        ld      hl, (nf_value)
        ld      (asm_value2), hl
        call    asm_at_end
        jr      nz, asm_ds_fill_expression
        xor     a
        ld      (nf_value), a
        jr      asm_ds_have_fill
asm_ds_fill_expression:
        call    asm_expect_comma
        ret     c
        call    asm_eval_operand
        ret     c
        call    asm_range_byte
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
asm_ds_have_fill:
        call    ao_require_abs
        ret     c
        ld      a, (ao_mode)
        or      a
        jr      z, asm_ds_raw
        ld      a, (ao_section)
        cp      2
        jp      z, ao_reserve
asm_ds_raw:
        ld      hl, (asm_value2)
        ld      a, h
        or      l
        ret     z
asm_ds_loop:
        ld      a, (nf_value)
        call    asm_emit_byte
        ret     c
        ld      hl, (asm_value2)
        dec     hl
        ld      (asm_value2), hl
        ld      a, h
        or      l
        jr      nz, asm_ds_loop
        xor     a
        ret

asm_emit_value_byte:
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_emit_value_byte
        ld      a, (nf_value)
        jp      asm_emit_byte
asm_emit_value_word:
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_emit_value_word
        ld      a, (nf_value)
        call    asm_emit_byte
        ret     c
        ld      a, (nf_value + 1)
        jp      asm_emit_byte
asm_emit_byte:
        push    bc
        push    de
        push    hl
        ld      c, a
        ld      a, (ao_mode)
        or      a
        jr      z, asm_emit_count
        ld      a, (ao_section)
        cp      2
        jp      z, asm_emit_bss_error
asm_emit_count:
        ld      hl, (asm_bytes)
        inc     hl
        ld      a, h
        cp      0xB4
        jr      nc, asm_emit_size_error
        ld      (asm_bytes), hl
        ld      hl, (asm_pc_upper)
        ld      a, h
        or      l
        jr      nz, asm_emit_size_error
        ld      hl, (nf_pc)
        inc     hl
        ld      (nf_pc), hl
        ld      a, h
        or      l
        jr      nz, asm_emit_pc_ok
        inc     hl
        ld      (asm_pc_upper), hl       ; allow last byte at FFFFh once
asm_emit_pc_ok:
        ld      a, (asm_phase_active)
        or      a
        jr      z, asm_emit_phase_ok
        ld      hl, (asm_phase_delta)
        inc     hl
        ld      (asm_phase_delta), hl
asm_emit_phase_ok:
        ld      a, (asm_pass)
        cp      2
        jr      z, asm_emit_write
        xor     a
        jr      asm_emit_return
asm_emit_write:
        ld      a, c
        ld      b, a
        ld      a, (ao_mode)
        or      a
        ld      a, b
        jr      z, asm_emit_raw_write
        call    ao_emit_literal
        jr      asm_emit_return
asm_emit_raw_write:
        call    ns_write_byte
        jr      asm_emit_return
asm_emit_size_error:
        ld      a, NA_ERR_SIZE
        scf
        jr      asm_emit_return
asm_emit_bss_error:
        ld      a, NA_ERR_SYNTAX
        scf
asm_emit_return:
        pop     hl
        pop     de
        pop     bc
        ret

asm_syntax:
        ld      a, NA_ERR_SYNTAX
        scf
        ret
