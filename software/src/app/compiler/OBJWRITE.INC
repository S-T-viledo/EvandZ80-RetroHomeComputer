; Z8OB v1 TLV writer. CRC excludes the END record. Literal runs are 256
; bytes at most; the public kernel writer sees only complete 512-byte blocks.
ao_write_byte:
        push    af
        push    hl
        ld      hl, (ao_file_count)
        inc     hl
        ld      a, h
        cp      0xB4
        jr      nc, ao_file_overflow
        ld      (ao_file_count), hl
        pop     hl
        pop     af
        push    af
        push    hl
        push    bc
        ld      hl, (ao_crc)
        xor     h
        ld      h, a
        ld      b, 8
ao_crc_bit:
        add     hl, hl
        jr      nc, ao_crc_next
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
ao_crc_next:
        djnz    ao_crc_bit
        ld      (ao_crc), hl
        pop     bc
        pop     hl
        pop     af
        jp      ns_write_byte
ao_file_overflow:
        pop     hl
        pop     af
        ld      a, NA_ERR_SIZE
        scf
        ret
ao_write_block:
        ld      a, b
        or      c
        ret     z
        ld      a, (hl)
        call    ao_write_byte
        ret     c
        inc     hl
        dec     bc
        jr      ao_write_block
; A=type, BC=payload length. Preserves BC/DE/HL.
ao_record:
        call    ao_write_byte
        ret     c
        ld      a, c
        call    ao_write_byte
        ret     c
        ld      a, b
        jp      ao_write_byte
ao_begin:
        ld      a, (ao_mode)
        or      a
        ret     z
        ld      hl, 0xFFFF
        ld      (ao_crc), hl
        ld      hl, 5
        ld      (ao_file_count), hl
        ld      hl, ao_header
        ld      bc, 18
        call    ao_write_block
        ret     c
        xor     a
        ld      (ao_section), a
ao_declare_section:
        ld      a, 2
        ld      bc, 4
        call    ao_record
        ret     c
        ld      a, (ao_section)
        call    ao_write_byte
        ret     c
        xor     a
        call    ao_write_byte
        ret     c
        ld      a, (ao_section)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, ao_sizes
        add     hl, de
        ld      a, (hl)
        call    ao_write_byte
        ret     c
        inc     hl
        ld      a, (hl)
        call    ao_write_byte
        ret     c
        ld      a, (ao_section)
        inc     a
        ld      (ao_section), a
        cp      3
        jr      c, ao_declare_section
        ld      hl, nf_symbols
        ld      (ao_iter), hl
ao_declare_symbol:
        ld      hl, (ao_iter)
        ld      de, (nf_symbol_end)
        or      a
        sbc     hl, de
        jr      z, ao_declarations_done
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      c, (hl)
        ld      b, 0
        inc     hl
        add     hl, bc
        ld      de, 4
        add     hl, de                ; flags
        bit     2, (hl)
        jr      z, ao_symbol_not_public
        bit     0, (hl)
        jp      z, asm_undefined
        call    ao_export
        ret     c
ao_symbol_not_public:
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      e, (hl)
        ld      d, 0
        inc     hl
        add     hl, de
        ld      de, 4
        add     hl, de
        bit     3, (hl)
        jr      z, ao_symbol_next
        call    ao_import
        ret     c
ao_symbol_next:
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      e, (hl)
        ld      d, 0
        ld      hl, (ao_iter)
        add     hl, de
        ld      de, 12
        add     hl, de
        ld      (ao_iter), hl
        jr      ao_declare_symbol
ao_declarations_done:
        xor     a
        ld      (ao_section), a
        jp      ao_select_record

ao_symbol_name:
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      c, (hl)
        ld      b, 0
        ld      a, c
        call    ao_write_byte
        ret     c
        inc     hl
        jp      ao_write_block
ao_symbol_value_pointer:
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      e, (hl)
        ld      d, 0
        inc     hl
        add     hl, de
        ret
ao_export:
        push    hl
        inc     hl
        ld      a, (hl)
        cp      2
        pop     hl
        jp      z, ao_reloc_error
        push    hl
        ld      de, 4
        add     hl, de
        ld      a, (hl)
        or      a
        pop     hl
        jp      nz, ao_reloc_error
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      a, (hl)
        add     a, 8
        ld      c, a
        ld      b, 0
        ld      a, 4
        call    ao_record
        ret     c
        call    ao_symbol_name
        ret     c
        call    ao_symbol_value_pointer
        push    hl
        ld      de, 5
        add     hl, de
        ld      bc, 3
        call    ao_write_block
        pop     hl
        ret     c
        ld      bc, 4
        jp      ao_write_block
ao_import:
        ld      hl, (ao_iter)
        inc     hl
        inc     hl
        ld      a, (hl)
        add     a, 3
        ld      c, a
        ld      b, 0
        ld      a, 3
        call    ao_record
        ret     c
        call    ao_symbol_value_pointer
        ld      de, 6
        add     hl, de
        ld      bc, 2
        call    ao_write_block
        ret     c
        jp      ao_symbol_name

ao_emit_literal:
        push    bc
        push    de
        push    hl
        ld      c, a
        ld      hl, (ao_literal_count)
        ld      de, ao_literal
        add     hl, de
        ld      (hl), c
        ld      hl, (ao_literal_count)
        inc     hl
        ld      (ao_literal_count), hl
        ld      a, h
        or      a
        call    nz, ao_flush_literal
        pop     hl
        pop     de
        pop     bc
        ret
ao_flush_literal:
        ld      bc, (ao_literal_count)
        ld      a, b
        or      c
        ret     z
        ld      a, 0x11
        call    ao_record
        ret     c
        ld      hl, ao_literal
        call    ao_write_block
        ret     c
        ld      hl, 0
        ld      (ao_literal_count), hl
        xor     a
        ret
ao_end:
        ld      a, (ao_mode)
        or      a
        ret     z
        call    ao_store_pc
        ld      hl, ao_pcs
        ld      de, ao_sizes
        ld      b, 6
ao_end_sizes:
        ld      a, (de)
        cp      (hl)
        jp      nz, asm_phase_error
        inc     de
        inc     hl
        djnz    ao_end_sizes
        call    ao_flush_literal
        ret     c
        ld      a, 0x7F
        call    ns_write_byte
        ret     c
        ld      a, 2
        call    ns_write_byte
        ret     c
        xor     a
        call    ns_write_byte
        ret     c
        ld      hl, (ao_crc)
        ld      a, l
        call    ns_write_byte
        ret     c
        ld      a, h
        jp      ns_write_byte

ao_store_pc:
        ld      a, (ao_section)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, ao_pcs
        add     hl, de
        ld      de, (nf_pc)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret
ao_select_record:
        ld      a, 0x10
        ld      bc, 1
        call    ao_record
        ret     c
        ld      a, (ao_section)
        jp      ao_write_byte
ao_do_section:
        ld      a, (ao_mode)
        or      a
        jp      z, asm_syntax
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        ld      hl, ao_sections
        call    asm_table_find
        jp      c, asm_syntax
        ld      a, (hl)
        push    af
        call    asm_at_end
        pop     bc
        jp      nz, asm_syntax
        push    bc
        call    ao_store_pc
        ld      a, (asm_pass)
        cp      2
        jr      nz, ao_section_no_flush
        call    ao_flush_literal
        pop     bc
        ret     c
        jr      ao_section_set
ao_section_no_flush:
        pop     bc
ao_section_set:
        ld      a, b
        ld      (ao_section), a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, ao_pcs
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      (nf_pc), de
        ld      hl, 0
        ld      (asm_pc_upper), hl
        ld      a, (asm_pass)
        cp      2
        jr      z, ao_select_record
        xor     a
        ret

ao_do_public:
        ld      a, (ao_mode)
        or      a
        jp      z, asm_syntax
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        call    asm_lookup
        jr      nc, ao_public_found
        call    ao_clear_meta
        ld      hl, 0
        ld      (nf_value), hl
        ld      (nf_value + 2), hl
        ld      a, 1
        ld      (asm_unresolved), a
        call    asm_define
        ret     c
        call    asm_lookup
        ret     c
        ld      de, 4
        add     hl, de
        res     1, (hl)
        jr      ao_public_flag
ao_public_found:
        ld      de, 4
        add     hl, de
ao_public_flag:
        set     2, (hl)
        call    asm_at_end
        ret     z
        call    asm_expect_comma
        ret     c
        jr      ao_do_public

ao_do_extern:
        ld      a, (ao_mode)
        or      a
        jp      z, asm_syntax
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        ld      hl, (ao_import_next)
        ld      a, h
        or      a
        jp      nz, ao_reserve_bad
        ld      (ao_meta + 1), hl
        inc     hl
        ld      (ao_import_next), hl
        ld      a, 2
        ld      (ao_meta), a
        xor     a
        ld      (ao_meta + 3), a
        ld      (asm_unresolved), a
        ld      hl, 0
        ld      (nf_value), hl
        ld      (nf_value + 2), hl
        call    asm_define
        ret     c
        call    asm_lookup
        ret     c
        ld      de, 4
        add     hl, de
        set     3, (hl)
        call    asm_at_end
        ret     z
        call    asm_expect_comma
        ret     c
        jr      ao_do_extern

; Emit a fixup while counting the same logical bytes as in a dry scan.
ao_emit_value_word:
        ld      a, (ao_meta)
        or      a
        jr      z, ao_emit_absolute_word
        ld      a, 0x20
        ld      b, 2
        jp      ao_fixup
ao_emit_absolute_word:
        ld      a, (nf_value)
        call    asm_emit_byte
        ret     c
        ld      a, (nf_value + 1)
        jp      asm_emit_byte
ao_emit_value_byte:
        ld      a, (ao_meta)
        or      a
        jr      z, ao_emit_absolute_byte
        ld      a, (ao_meta + 3)
        ld      b, 1
        jp      ao_fixup
ao_emit_absolute_byte:
        ld      a, (nf_value)
        jp      asm_emit_byte
ao_relative:
        ld      a, (asm_base_opcode)
        call    asm_emit_byte
        ret     c
        ld      a, 0x21
        ld      b, 1
ao_fixup:
        push    af
        push    bc
        ld      a, (ao_section)
        cp      2
        jp      z, ao_fixup_bad
        ld      hl, (nf_pc)
        ld      e, b
        ld      d, 0
        add     hl, de
        ld      (nf_pc), hl
        ld      hl, (asm_bytes)
        add     hl, de
        ld      (asm_bytes), hl
        ld      a, h
        cp      0xB4
        jr      nc, ao_fixup_bad
        ld      a, (asm_pass)
        cp      2
        jr      z, ao_fixup_write
        pop     bc
        pop     af
        xor     a
        ret
ao_fixup_write:
        call    ao_flush_literal
        pop     bc
        pop     de
        ret     c
        ld      a, d
        ld      bc, 7
        call    ao_record
        ret     c
        ld      hl, ao_meta
        ld      bc, 3
        call    ao_write_block
        ret     c
        ld      hl, nf_value
        ld      bc, 4
        jp      ao_write_block
ao_fixup_bad:
        pop     bc
        pop     af
        ld      a, NA_ERR_SIZE
        scf
        ret

ao_reserve:
        ld      a, (nf_value)
        or      a
        jp      nz, asm_syntax
        ld      hl, (nf_pc)
        ld      de, (asm_value2)
        add     hl, de
        jp      c, ao_reserve_bad
        ld      a, h
        cp      0xB4
        jp      nc, ao_reserve_bad
        ld      (nf_pc), hl
        ld      a, (asm_pass)
        cp      2
        jr      z, ao_reserve_write
        xor     a
        ret
ao_reserve_write:
        ld      a, 0x13
        ld      bc, 2
        call    ao_record
        ret     c
        ld      hl, asm_value2
        jp      ao_write_block
ao_reserve_bad:
        ld      a, NA_ERR_SIZE
        scf
        ret

ao_header:
        defb    'Z','8','O','B',1,8,0,0
        defb    1,7,0,6,'M','O','D','U','L','E'
ao_sections:
        defw    ao_code_name
        defb    1
        defw    0
        defw    ao_data_name
        defb    1
        defw    1
        defw    ao_bss_name
        defb    1
        defw    2
        defw    0
ao_code_name: defb 'C','O','D','E',0
ao_data_name: defb 'D','A','T','A',0
ao_bss_name:  defb 'B','S','S',0
