AK_MEMREG               equ 6
AK_INDEX                equ 7

; Table entry: name pointer, kind/opcode byte, 16-bit code/handler.
; NC/A=metadata byte, HL points to metadata word; C if no match.
asm_table_find:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, d
        or      e
        jr      z, asm_table_missing
        push    hl
        ex      de, hl
        call    asm_name_match
        pop     hl
        jr      z, asm_table_found
        ld      de, 3
        add     hl, de
        jr      asm_table_find
asm_table_found:
        ld      a, (hl)
        inc     hl
        or      a
        ret
asm_table_missing:
        scf
        ret

; Operand parsing returns kind in A and register code in asm_reg2, value
; in nf_value. Parentheses around an entire expression mean memory.
asm_operand:
        call    asm_skip_space
        cp      '('
        jp      nz, asm_scalar
        ld      (asm_outer_cursor), hl
        inc     hl
        ld      (nf_cursor), hl
        ld      a, 1
        ld      (asm_memdepth), a
asm_memory_scan:
        ld      a, (hl)
        or      a
        jp      z, asm_syntax
        cp      0x27
        jr      z, asm_memory_char
        cp      '('
        jr      z, asm_memory_open
        cp      ')'
        jr      z, asm_memory_close
        inc     hl
        jr      asm_memory_scan
asm_memory_char:
        inc     hl
        ld      a, (hl)
        or      a
        jp      z, asm_syntax
        inc     hl
        ld      a, (hl)
        cp      0x27
        jp      nz, asm_syntax
        inc     hl
        jr      asm_memory_scan
asm_memory_open:
        ld      a, (asm_memdepth)
        inc     a
        ld      (asm_memdepth), a
        inc     hl
        jr      asm_memory_scan
asm_memory_close:
        ld      a, (asm_memdepth)
        dec     a
        ld      (asm_memdepth), a
        jr      z, asm_memory_parse
        inc     hl
        jr      asm_memory_scan
asm_memory_parse:
        push    hl
        inc     hl
asm_memory_tail_space:
        ld      a, (hl)
        cp      ' '
        jr      z, asm_memory_tail_next
        cp      9
        jr      nz, asm_memory_tail_check
asm_memory_tail_next:
        inc     hl
        jr      asm_memory_tail_space
asm_memory_tail_check:
        or      a
        jr      z, asm_memory_entire_operand
        cp      ','
        jr      z, asm_memory_entire_operand
        cp      ';'
        jr      z, asm_memory_entire_operand
        ; A grouped expression followed by an operator is an immediate,
        ; e.g. LD BC,(GPU_COLUMNS*GPU_ROWS)-1 in the fixed OS console.
        pop     hl
        ld      hl, (asm_outer_cursor)
        ld      (nf_cursor), hl
        jp      asm_scalar
asm_memory_entire_operand:
        pop     hl
        ld      (asm_memclose), hl
        ld      (hl), 0
        call    asm_memory_scalar
        push    af
        call    asm_at_end
        jr      z, asm_memory_restore
        pop     af
        ld      a, NA_ERR_SYNTAX
        scf
        push    af
asm_memory_restore:
        ld      hl, (asm_memclose)
        ld      (hl), ')'
        inc     hl
        ld      (nf_cursor), hl
        pop     af
        ret     c
        cp      AK_INDEX
        ret     z
        cp      AK_IMM
        jr      z, asm_memory_absolute
        cp      AK_R16
        jr      z, asm_memory_pair
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      1                       ; (C) for I/O only
        jp      nz, asm_syntax
        ld      a, 8
        ld      (asm_reg2), a
        ld      a, AK_MEMREG
        or      a
        ret
asm_memory_pair:
        ld      a, (asm_reg2)
        cp      6                       ; (AF) is not a memory operand
        jp      z, asm_syntax
        cp      2
        jr      z, asm_memory_hl
        ld      a, AK_MEMREG
        or      a
        ret
asm_memory_hl:
        ld      a, 6
        ld      (asm_reg2), a
        ld      a, AK_MEMHL
        or      a
        ret
asm_memory_absolute:
        ld      a, AK_MEMABS
        or      a
        ret

asm_scalar:
        ld      hl, (nf_cursor)
        ld      (asm_saved_cursor), hl
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jr      nz, asm_scalar_expression
        ld      hl, asm_register_table
        call    asm_table_find
        jr      c, asm_scalar_expression
        ld      b, a
        ld      a, (hl)
        ld      (asm_reg2), a
        ld      a, b
        or      a
        ret
asm_scalar_expression:
        ld      hl, (asm_saved_cursor)
        ld      (nf_cursor), hl
        call    asm_eval_operand
        ret     c
        ld      a, AK_IMM
        or      a
        ret

; Read one operand, retaining the first kind/register/value for two-operand
; encoders. Arithmetic evaluation uses different scratch buffers.
asm_first_operand:
        call    asm_operand
        ret     c
        ld      (asm_kind1), a
        ld      a, (asm_reg2)
        ld      (asm_reg1), a
        ld      hl, nf_value
        ld      de, asm_value1
        ld      bc, 4
        ldir
        ld      hl, ao_meta
        ld      de, ao_first_meta
        ld      bc, 4
        ldir
        xor     a
        ret
asm_second_operand:
        call    asm_expect_comma
        ret     c
        call    asm_operand
        ret     c
        ld      (asm_kind2), a
        call    asm_at_end
        jp      nz, asm_syntax
        xor     a
        ret

; Condition names follow the hardware cc order NZ,Z,NC,C,PO,PE,P,M.
; If no condition is present, restore the cursor for address evaluation.
asm_condition:
        ld      hl, (nf_cursor)
        ld      (asm_saved_cursor), hl
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jr      nz, asm_no_condition
        ld      hl, asm_condition_table
        call    asm_table_find
        jr      c, asm_no_condition
        ld      a, (hl)
        ld      (asm_reg1), a
        call    asm_expect_comma
        ret
asm_no_condition:
        ld      hl, (asm_saved_cursor)
        ld      (nf_cursor), hl
        ld      a, 0xFF
        ld      (asm_reg1), a
        xor     a
        ret

asm_load_first_value:
        ld      hl, asm_value1
        ld      de, nf_value
        ld      bc, 4
        ldir
        ld      hl, ao_first_meta
        ld      de, ao_meta
        ld      bc, 4
        ldir
        ret
asm_prefix_pair:
        ld      a, (asm_reg1)
        cp      4
        jr      z, asm_prefix_ix
        cp      5
        jr      z, asm_prefix_iy
        xor     a
        ret
asm_prefix_ix:
        ld      a, 0xDD
        jp      asm_emit_byte
asm_prefix_iy:
        ld      a, 0xFD
        jp      asm_emit_byte

; A signed displacement is a real byte [-128..127], unlike DB/n which
; also accept 128..255. Pass-1 unresolved expressions are already deferred.
asm_range_displacement:
        call    ao_require_abs
        ret     c
        call    asm_range_byte
        ret     c
        ld      a, (nf_value + 1)
        cp      0xFF
        jr      z, asm_displacement_ok
        ld      a, (nf_value)
        cp      128
        jp      nc, asm_range_error
asm_displacement_ok:
        xor     a
        ret

asm_memory_scalar:
        ld      hl, (nf_cursor)
        ld      (asm_index_cursor), hl
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jr      nz, asm_memory_plain_scalar
        ld      hl, asm_register_table
        call    asm_table_find
        jr      c, asm_memory_plain_scalar
        cp      AK_R16
        jr      nz, asm_memory_plain_scalar
        ld      a, (hl)
        cp      4
        jr      c, asm_memory_plain_scalar
        cp      6
        jr      nc, asm_memory_plain_scalar
        ld      (asm_reg2), a
        call    asm_skip_space
        cp      '+'
        jr      z, asm_memory_index_eval
        cp      '-'
        jr      nz, asm_memory_plain_scalar
asm_memory_index_eval:
        call    asm_eval_operand
        ret     c
        call    asm_range_displacement
        ret     c
        ld      a, AK_INDEX
        or      a
        ret
asm_memory_plain_scalar:
        ld      hl, (asm_index_cursor)
        ld      (nf_cursor), hl
        jp      asm_scalar
