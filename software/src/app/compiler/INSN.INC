asm_encode_instruction:
        ld      hl, asm_instruction_table
        call    asm_table_find
        jr      c, asm_unsupported
        ld      (asm_base_opcode), a
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        jp      (hl)
asm_unsupported:
        ld      a, NA_ERR_UNSUPPORTED
        scf
        ret

asm_fixed:
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_base_opcode)
        jp      asm_emit_byte
asm_ed_fixed:
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_base_opcode)
        jp      asm_emit_byte

asm_jump:
        call    asm_condition
        ret     c
        call    asm_operand
        ret     c
        cp      AK_MEMHL
        jr      z, asm_jump_hl
        cp      AK_MEMREG
        jr      z, asm_jump_index
        cp      AK_IMM
        jp      nz, asm_syntax
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_range_address
        ret     c
        ld      a, (asm_reg1)
        cp      0xFF
        ld      a, 0xC3
        jr      z, asm_jump_emit
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, 0xC2
asm_jump_emit:
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_word
asm_jump_hl:
        ld      a, (asm_reg1)
        cp      0xFF
        jp      nz, asm_syntax
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, 0xE9
        jp      asm_emit_byte
asm_jump_index:
        ld      a, (asm_reg1)
        cp      0xFF
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      4
        jr      z, asm_jump_index_ready
        cp      5
        jp      nz, asm_syntax
asm_jump_index_ready:
        ld      (asm_reg1), a
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_prefix_pair
        ret     c
        ld      a, 0xE9
        jp      asm_emit_byte

asm_call:
        call    asm_condition
        ret     c
        call    asm_eval_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_range_address
        ret     c
        ld      a, (asm_reg1)
        cp      0xFF
        ld      a, 0xCD
        jr      z, asm_call_emit
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, 0xC4
asm_call_emit:
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_word

asm_relative:
        ld      a, (asm_base_opcode)
        cp      0x10
        jr      z, asm_relative_eval
        call    asm_condition
        ret     c
        ld      a, (asm_reg1)
        cp      0xFF
        jr      z, asm_relative_eval
        cp      4
        jp      nc, asm_syntax
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x20
        ld      (asm_base_opcode), a
asm_relative_eval:
        call    asm_eval_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (ao_mode)
        or      a
        jp      nz, ao_relative
        ld      a, (asm_pass)
        cp      2
        jr      nz, asm_relative_emit
        call    asm_range_address
        ret     c
        ld      hl, (nf_value)
        ld      de, (nf_pc)
        or      a
        sbc     hl, de
        dec     hl
        dec     hl
        ld      a, h
        or      a
        jr      z, asm_relative_positive
        cp      0xFF
        jp      nz, asm_range_error
        ld      a, l
        cp      0x80
        jp      c, asm_range_error
        jr      asm_relative_store
asm_relative_positive:
        ld      a, l
        cp      0x80
        jp      nc, asm_range_error
asm_relative_store:
        ld      a, l
        ld      (nf_value), a
asm_relative_emit:
        ld      a, (asm_base_opcode)
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte

asm_ret:
        call    asm_at_end
        ld      a, 0xC9
        jp      z, asm_emit_byte
        call    nf_lex
        ret     c
        cp      NF_TOKEN_NAME
        jp      nz, asm_syntax
        ld      hl, asm_condition_table
        call    asm_table_find
        jp      c, asm_syntax
        ld      a, (hl)
        ld      (asm_reg1), a
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, 0xC0
        jp      asm_emit_byte

asm_rst:
        call    asm_eval_operand
        ret     c
        call    ao_require_abs
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_range_byte
        ret     c
        ld      a, (nf_value)
        and     0xC7
        jp      nz, asm_range_error
        ld      a, (nf_value)
        or      0xC7
        jp      asm_emit_byte

asm_inc_dec:
        call    asm_first_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_kind1)
        cp      AK_INDEX
        jp      z, asm_index_inc
        cp      AK_MEMHL
        jr      z, asm_inc_memory
        cp      AK_R16
        jr      z, asm_inc_pair
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      8
        jp      nc, asm_syntax
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_base_opcode)
        add     a, b
        jp      asm_emit_byte
asm_inc_memory:
        ld      a, (asm_base_opcode)
        add     a, 0x30
        jp      asm_emit_byte
asm_inc_pair:
        ld      a, (asm_reg1)
        cp      6
        jp      nc, asm_syntax
        call    asm_prefix_pair
        ret     c
        ld      a, (asm_reg1)
        cp      4
        jr      c, asm_inc_pair_code
        ld      a, 2
asm_inc_pair_code:
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_base_opcode)
        cp      4
        ld      a, 3
        jr      z, asm_inc_pair_emit
        ld      a, 0x0B
asm_inc_pair_emit:
        add     a, b
        jp      asm_emit_byte

asm_push_pop:
        call    asm_first_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_kind1)
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      3                       ; SP has no PUSH/POP
        jp      z, asm_syntax
        call    asm_prefix_pair
        ret     c
        ld      a, (asm_reg1)
        cp      6
        jr      z, asm_push_af
        cp      4
        jr      c, asm_push_code
        ld      a, 2
        jr      asm_push_code
asm_push_af:
        ld      a, 3
asm_push_code:
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_base_opcode)
        add     a, b
        jp      asm_emit_byte

; LD: scalar pairs, 8-bit matrix, absolute words/A, BC/DE indirect and
; I/R special transfers. IX/IY direct word forms use DD/FD prefixes.
asm_ld:
        call    asm_first_operand
        ret     c
        call    asm_second_operand
        ret     c
        ld      a, (asm_kind1)
        cp      AK_INDEX
        jp      z, asm_ld_index_dest
        cp      AK_R8
        jp      z, asm_ld_r8
        cp      AK_MEMHL
        jp      z, asm_ld_memhl
        cp      AK_R16
        jp      z, asm_ld_r16
        cp      AK_MEMABS
        jp      z, asm_ld_absolute
        cp      AK_MEMREG
        jp      z, asm_ld_indirect
        jp      asm_syntax

asm_ld_r8:
        ld      a, (asm_reg1)
        cp      8
        jp      nc, asm_ld_special_dest
        ld      a, (asm_kind2)
        cp      AK_INDEX
        jp      z, asm_ld_index_source
        cp      AK_IMM
        jr      z, asm_ld_r8_immediate
        cp      AK_R8
        jr      z, asm_ld_r8_register
        cp      AK_MEMHL
        jr      z, asm_ld_r8_matrix
        ld      a, (asm_reg1)
        cp      7
        jp      nz, asm_syntax
        ld      a, (asm_kind2)
        cp      AK_MEMABS
        jr      z, asm_ld_a_absolute
        cp      AK_MEMREG
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      2
        jp      nc, asm_syntax
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x0A
        jp      asm_emit_byte
asm_ld_r8_register:
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_ld_special_source
asm_ld_r8_matrix:
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_reg2)
        add     a, b
        add     a, 0x40
        jp      asm_emit_byte
asm_ld_r8_immediate:
        call    asm_range_byte
        ret     c
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, 6
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte
asm_ld_a_absolute:
        call    asm_range_address
        ret     c
        ld      a, 0x3A
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_word
asm_ld_memhl:
        ld      a, (asm_kind2)
        cp      AK_IMM
        jr      z, asm_ld_memhl_immediate
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_syntax
        add     a, 0x70
        jp      asm_emit_byte
asm_ld_memhl_immediate:
        call    asm_range_byte
        ret     c
        ld      a, 0x36
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte
asm_ld_r16:
        ld      a, (asm_reg1)
        cp      6
        jp      nc, asm_syntax
        ld      a, (asm_kind2)
        cp      AK_R16
        jp      z, asm_ld_sp
        cp      AK_MEMABS
        jr      z, asm_ld_pair_memory
        cp      AK_IMM
        jp      nz, asm_syntax
        call    asm_range_word
        ret     c
        call    asm_prefix_pair
        ret     c
        ld      a, (asm_reg1)
        cp      4
        jr      c, asm_ld_pair_immediate_code
        ld      a, 2
asm_ld_pair_immediate_code:
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 1
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_word
asm_ld_pair_memory:
        call    asm_range_address
        ret     c
        ld      a, (asm_reg1)
        cp      2
        jr      z, asm_ld_hl_memory
        cp      4
        jr      nc, asm_ld_hl_memory
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x4B
        jr      asm_ld_pair_memory_emit
asm_ld_hl_memory:
        call    asm_prefix_pair
        ret     c
        ld      a, 0x2A
asm_ld_pair_memory_emit:
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_word
asm_ld_sp:
        ld      a, (asm_reg1)
        cp      3
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      2
        jr      z, asm_ld_sp_ready
        cp      4
        jr      z, asm_ld_sp_ready
        cp      5
        jp      nz, asm_syntax
asm_ld_sp_ready:
        ld      (asm_reg1), a
        call    asm_prefix_pair
        ret     c
        ld      a, 0xF9
        jp      asm_emit_byte
asm_ld_absolute:
        ld      a, (asm_kind2)
        cp      AK_R8
        jr      z, asm_ld_memory_a
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      6
        jp      nc, asm_syntax
        ld      (asm_reg1), a
        call    asm_load_first_value
        call    asm_range_address
        ret     c
        ld      a, (asm_reg1)
        cp      2
        jr      z, asm_ld_memory_hl
        cp      4
        jr      nc, asm_ld_memory_hl
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x43
        jr      asm_ld_pair_memory_emit
asm_ld_memory_hl:
        call    asm_prefix_pair
        ret     c
        ld      a, 0x22
        jr      asm_ld_pair_memory_emit
asm_ld_memory_a:
        ld      a, (asm_reg2)
        cp      7
        jp      nz, asm_syntax
        call    asm_load_first_value
        call    asm_range_address
        ret     c
        ld      a, 0x32
        jr      asm_ld_pair_memory_emit
asm_ld_indirect:
        ld      a, (asm_kind2)
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      7
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      2
        jp      nc, asm_syntax
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 2
        jp      asm_emit_byte
asm_ld_special_dest:
        ld      a, (asm_kind2)
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      7
        jp      nz, asm_syntax
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg1)
        sub     8
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x47
        jp      asm_emit_byte
asm_ld_special_source:
        ld      a, (asm_reg1)
        cp      7
        jp      nz, asm_syntax
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg2)
        sub     8
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x57
        jp      asm_emit_byte

; Eight ALU groups share base 80h..B8h. Explicit A is optional for all
; 8-bit groups. ADD/ADC/SBC also recognize the documented pair forms.
asm_alu:
        call    asm_first_operand
        ret     c
        call    asm_at_end
        jr      z, asm_alu_single
        call    asm_second_operand
        ret     c
        ld      a, (asm_kind1)
        cp      AK_R16
        jp      z, asm_alu_pair
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      7
        jp      nz, asm_syntax
        jr      asm_alu_operand_ready
asm_alu_single:
        ld      a, (asm_kind1)
        ld      (asm_kind2), a
        ld      a, (asm_reg1)
        ld      (asm_reg2), a
        call    asm_load_first_value
asm_alu_operand_ready:
        ld      a, (asm_kind2)
        cp      AK_INDEX
        jp      z, asm_index_alu
        cp      AK_IMM
        jr      z, asm_alu_immediate
        cp      AK_R8
        jr      z, asm_alu_register
        cp      AK_MEMHL
        jp      nz, asm_syntax
asm_alu_register:
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_syntax
        ld      b, a
        ld      a, (asm_base_opcode)
        add     a, b
        jp      asm_emit_byte
asm_alu_immediate:
        call    asm_range_byte
        ret     c
        ld      a, (asm_base_opcode)
        add     a, 0x46
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte
asm_alu_pair:
        ld      a, (asm_kind2)
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_base_opcode)
        cp      0x80
        jr      z, asm_add_pair
        cp      0x88
        jr      z, asm_adc_pair
        cp      0x98
        jp      nz, asm_syntax
        ld      a, 0x42
        jr      asm_adc_pair_ready
asm_adc_pair:
        ld      a, 0x4A
asm_adc_pair_ready:
        ld      (asm_opcode), a
        ld      a, (asm_reg1)
        cp      2
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      4
        jp      nc, asm_syntax
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg2)
        jr      asm_alu_pair_emit
asm_add_pair:
        ld      a, (asm_reg1)
        cp      2
        jr      z, asm_add_hl
        cp      4
        jr      z, asm_add_index
        cp      5
        jp      nz, asm_syntax
asm_add_index:
        ld      b, a
        ld      a, (asm_reg2)
        cp      b
        jr      z, asm_add_index_self
        cp      2
        jr      z, asm_add_invalid
        cp      4
        jr      nc, asm_add_invalid
        jr      asm_add_ready
asm_add_index_self:
        ld      a, 2
        ld      (asm_reg2), a
        jr      asm_add_ready
asm_add_invalid:
        jp      asm_syntax
asm_add_hl:
        ld      a, (asm_reg2)
        cp      4
        jp      nc, asm_syntax
asm_add_ready:
        call    asm_prefix_pair
        ret     c
        ld      a, 9
        ld      (asm_opcode), a
        ld      a, (asm_reg2)
asm_alu_pair_emit:
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_opcode)
        add     a, b
        jp      asm_emit_byte

asm_io:
        call    asm_first_operand
        ret     c
        call    asm_second_operand
        ret     c
        ld      a, (asm_base_opcode)
        cp      0xDB
        jr      z, asm_input
        ; OUT (n),A or OUT (C),r.
        ld      a, (asm_kind2)
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_kind1)
        cp      AK_MEMABS
        jr      z, asm_output_immediate
        cp      AK_MEMREG
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_syntax
        ld      (asm_reg1), a
        ld      a, 0x41
        jr      asm_io_c
asm_output_immediate:
        ld      a, (asm_reg2)
        cp      7
        jp      nz, asm_syntax
        call    asm_load_first_value
        jr      asm_io_immediate
asm_input:
        ld      a, (asm_kind1)
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_kind2)
        cp      AK_MEMABS
        jr      z, asm_input_immediate
        cp      AK_MEMREG
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      8
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      8
        jp      nc, asm_syntax
        ld      a, 0x40
        jr      asm_io_c
asm_input_immediate:
        ld      a, (asm_reg1)
        cp      7
        jp      nz, asm_syntax
asm_io_immediate:
        call    asm_range_byte
        ret     c
        ld      a, (asm_base_opcode)
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte
asm_io_c:
        ld      (asm_opcode), a
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        ld      b, a
        ld      a, (asm_opcode)
        add     a, b
        jp      asm_emit_byte

asm_im:
        call    asm_eval_operand
        ret     c
        call    ao_require_abs
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_range_byte
        ret     c
        ld      a, (nf_value)
        cp      3
        jp      nc, asm_range_error
        ld      b, a
        ld      a, 0xED
        call    asm_emit_byte
        ret     c
        ld      a, b
        or      a
        ld      a, 0x46
        jp      z, asm_emit_byte
        ld      a, b
        add     a, 1
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x46
        jp      asm_emit_byte

asm_cb:
        call    asm_first_operand
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_kind1)
        cp      AK_INDEX
        jp      z, asm_index_cb
        cp      AK_R8
        jr      z, asm_cb_ready
        cp      AK_MEMHL
        jp      nz, asm_syntax
asm_cb_ready:
        ld      a, (asm_reg1)
        cp      8
        jp      nc, asm_syntax
        ld      a, 0xCB
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg1)
        ld      b, a
        ld      a, (asm_base_opcode)
        add     a, b
        jp      asm_emit_byte
asm_bit:
        call    asm_eval_operand
        ret     c
        call    ao_require_abs
        ret     c
        call    asm_range_byte
        ret     c
        ld      a, (nf_value)
        cp      8
        jp      nc, asm_range_error
        add     a, a
        add     a, a
        add     a, a
        ld      (asm_opcode), a
        call    asm_expect_comma
        ret     c
        call    asm_operand
        ret     c
        cp      AK_INDEX
        jp      z, asm_index_bit
        cp      AK_R8
        jr      z, asm_bit_ready
        cp      AK_MEMHL
        jp      nz, asm_syntax
asm_bit_ready:
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_syntax
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, 0xCB
        call    asm_emit_byte
        ret     c
        ld      a, (asm_reg2)
        ld      b, a
        ld      a, (asm_opcode)
        add     a, b
        ld      b, a
        ld      a, (asm_base_opcode)
        add     a, b
        jp      asm_emit_byte

asm_ex:
        call    asm_first_operand
        ret     c
        call    asm_expect_comma
        ret     c
        call    asm_operand
        ret     c
        ld      (asm_kind2), a
        ld      a, (asm_kind1)
        cp      AK_MEMREG
        jr      z, asm_ex_sp
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_kind2)
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_reg1)
        cp      6
        jr      z, asm_ex_af
        cp      1
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      2
        jp      nz, asm_syntax
        ld      a, 0xEB
        jr      asm_ex_finish
asm_ex_af:
        ld      a, (asm_reg2)
        cp      6
        jp      nz, asm_syntax
        ld      hl, (nf_cursor)
        ld      a, (hl)
        cp      0x27
        jp      nz, asm_syntax
        inc     hl
        ld      (nf_cursor), hl
        ld      a, 8
        jr      asm_ex_finish
asm_ex_sp:
        ld      a, (asm_reg1)
        cp      3
        jp      nz, asm_syntax
        ld      a, (asm_kind2)
        cp      AK_R16
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      2
        jr      z, asm_ex_sp_ready
        cp      4
        jr      z, asm_ex_sp_ready
        cp      5
        jp      nz, asm_syntax
asm_ex_sp_ready:
        ld      (asm_reg1), a
        call    asm_prefix_pair
        ret     c
        ld      a, 0xE3
asm_ex_finish:
        ld      (asm_opcode), a
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_opcode)
        jp      asm_emit_byte
