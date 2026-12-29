; Documented DD/FD displacement encodings. No undocumented IXH/IYH or
; indexed-CB destination registers are accepted by this seed.
asm_index_prefix:
        cp      4
        ld      a, 0xDD
        jr      z, asm_index_prefix_emit
        ld      a, 0xFD
asm_index_prefix_emit:
        jp      asm_emit_byte

asm_ld_index_source:
        ld      a, (asm_reg1)
        cp      8
        jp      nc, asm_syntax
        ld      a, (asm_reg2)
        call    asm_index_prefix
        ret     c
        ld      a, (asm_reg1)
        add     a, a
        add     a, a
        add     a, a
        add     a, 0x46
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte

asm_ld_index_dest:
        ld      a, (asm_kind2)
        cp      AK_IMM
        jr      z, asm_ld_index_immediate
        cp      AK_R8
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        cp      8
        jp      nc, asm_syntax
        ld      a, (asm_reg1)
        call    asm_index_prefix
        ret     c
        ld      a, (asm_reg2)
        add     a, 0x70
        call    asm_emit_byte
        ret     c
        ld      a, (asm_value1)
        jp      asm_emit_byte
asm_ld_index_immediate:
        call    asm_range_byte
        ret     c
        ld      a, (asm_reg1)
        call    asm_index_prefix
        ret     c
        ld      a, 0x36
        call    asm_emit_byte
        ret     c
        ld      a, (asm_value1)
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte

asm_index_inc:
        ld      a, (asm_reg1)
        call    asm_index_prefix
        ret     c
        ld      a, (asm_base_opcode)
        add     a, 0x30
        call    asm_emit_byte
        ret     c
        ld      a, (asm_value1)
        jp      asm_emit_byte
asm_index_alu:
        ld      a, (asm_reg2)
        call    asm_index_prefix
        ret     c
        ld      a, (asm_base_opcode)
        add     a, 6
        call    asm_emit_byte
        ret     c
        jp      asm_emit_value_byte

asm_index_cb:
        ld      a, (asm_reg1)
        call    asm_index_prefix
        ret     c
        ld      a, 0xCB
        call    asm_emit_byte
        ret     c
        ld      a, (asm_value1)
        call    asm_emit_byte
        ret     c
        ld      a, (asm_base_opcode)
        add     a, 6
        jp      asm_emit_byte
asm_index_bit:
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_reg2)
        call    asm_index_prefix
        ret     c
        ld      a, 0xCB
        call    asm_emit_byte
        ret     c
        call    asm_emit_value_byte
        ret     c
        ld      a, (asm_base_opcode)
        ld      b, a
        ld      a, (asm_opcode)
        add     a, b
        add     a, 6
        jp      asm_emit_byte
