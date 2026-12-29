; Parallel expression metadata: kind:u8, base_id:u16, transform:u8.
; 0=absolute, 1=section-relative, 2=external. Value remains a 32-bit addend.
ao_clear_meta:
        push    af
        push    hl
        ld      hl, 0
        ld      (ao_meta), hl
        ld      (ao_meta + 2), hl
        pop     hl
        pop     af
        ret
ao_pc_meta:
        ld      a, (ao_mode)
        or      a
        ret     z
        ld      a, 1
        ld      (ao_meta), a
        ld      a, (ao_section)
        ld      (ao_meta + 1), a
        xor     a
        ld      (ao_meta + 2), a
        ld      (ao_meta + 3), a
        ret
ao_push_meta:
        push    af
        push    bc
        push    de
        push    hl
        ld      a, (nf_value_count)
        add     a, a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, ao_meta_stack
        add     hl, de
        ex      de, hl
        ld      hl, ao_meta
        ld      bc, 4
        ldir
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret
ao_pop_meta:
        push    af
        push    bc
        push    de
        push    hl
        ld      hl, nf_lhs
        or      a
        sbc     hl, de
        ld      hl, ao_lmeta
        jr      z, ao_pop_meta_dest
        ld      hl, nf_rhs
        or      a
        sbc     hl, de
        ld      hl, ao_rmeta
        jr      z, ao_pop_meta_dest
        ld      hl, ao_meta
ao_pop_meta_dest:
        push    hl
        ld      a, (nf_value_count)
        add     a, a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, ao_meta_stack
        add     hl, de
        pop     de
        ld      bc, 4
        ldir
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret
ao_result_meta:
        push    bc
        push    de
        push    hl
        ld      hl, ao_result
        ld      de, ao_meta
        ld      bc, 4
        ldir
        pop     hl
        pop     de
        pop     bc
        ret
ao_save_sizes:
        call    ao_store_pc
        ld      hl, ao_pcs
        ld      de, ao_sizes
        ld      bc, 6
        ldir
        ret
ao_reset:
        ld      hl, 0
        ld      (ao_pcs), hl
        ld      (ao_pcs + 2), hl
        ld      (ao_pcs + 4), hl
        ld      (ao_import_next), hl
        ld      (ao_literal_count), hl
        ld      (ao_meta), hl
        ld      (ao_meta + 2), hl
        xor     a
        ld      (ao_section), a
        ld      a, (ao_mode)
        or      a
        ret     z
        ld      hl, 0
        ld      (nf_pc), hl
        ret

ao_apply:
        ld      hl, 0
        ld      (ao_result), hl
        ld      (ao_result + 2), hl
        ld      a, (ao_mode)
        or      a
        jp      z, nf_apply
        ld      a, (nf_apply_op)
        cp      NF_POS
        jr      nc, ao_unary
        ld      a, (ao_lmeta)
        ld      b, a
        ld      a, (ao_rmeta)
        or      b
        jp      z, nf_apply
        ld      a, (ao_lmeta + 3)
        ld      b, a
        ld      a, (ao_rmeta + 3)
        or      b
        jp      nz, ao_reloc_error
        ld      a, (nf_apply_op)
        cp      NF_ADD
        jr      z, ao_add
        cp      NF_SUB
        jp      nz, ao_reloc_error
        ld      a, (ao_rmeta)
        or      a
        jr      z, ao_use_left
        ld      a, (ao_lmeta)
        or      a
        jp      z, ao_reloc_error
        ld      hl, ao_lmeta
        ld      de, ao_rmeta
        ld      b, 3
ao_same_base:
        ld      a, (de)
        cp      (hl)
        jp      nz, ao_reloc_error
        inc     de
        inc     hl
        djnz    ao_same_base
        jp      nf_apply
ao_add:
        ld      a, (ao_lmeta)
        or      a
        jr      z, ao_use_right
        ld      a, (ao_rmeta)
        or      a
        jp      nz, ao_reloc_error
ao_use_left:
        ld      hl, ao_lmeta
        jr      ao_copy_result
ao_use_right:
        ld      hl, ao_rmeta
ao_copy_result:
        ld      de, ao_result
        ld      bc, 4
        ldir
        jp      nf_apply
ao_unary:
        ld      a, (ao_rmeta)
        or      a
        jp      z, nf_apply
        ld      a, (ao_rmeta + 3)
        or      a
        jp      nz, ao_reloc_error
        ld      a, (nf_apply_op)
        cp      NF_POS
        jr      z, ao_use_right
        cp      NF_LOW
        jr      z, ao_extract
        cp      NF_HIGH
        jp      nz, ao_reloc_error
ao_extract:
        ld      b, a
        ld      hl, ao_rmeta
        ld      de, ao_result
        ld      bc, 3
        ldir
        ld      a, (nf_apply_op)
        sub     NF_LOW
        add     a, 0x22
        ld      (ao_result + 3), a
        ld      hl, nf_rhs
        ld      de, nf_result
        ld      bc, 4
        ldir
        xor     a
        ret
ao_reloc_error:
        ld      a, 0x84
        scf
        ret
ao_require_abs:
        ld      a, (ao_meta)
        or      a
        jp      nz, ao_reloc_error
        xor     a
        ret
ao_word_range:
        ld      a, (ao_meta)
        or      a
        jr      z, ao_word_absolute
        ld      a, (ao_meta + 3)
        or      a
        jp      nz, ao_reloc_error
        xor     a
        ret
ao_word_absolute:
        jp      asm_range_word_abs
ao_address_range:
        ld      a, (ao_meta)
        or      a
        jr      z, ao_address_absolute
        ld      a, (ao_meta + 3)
        or      a
        jp      nz, ao_reloc_error
        xor     a
        ret
ao_address_absolute:
        jp      asm_range_address_abs
ao_byte_range:
        ld      a, (ao_meta)
        or      a
        jr      z, ao_byte_absolute
        ld      a, (ao_meta + 3)
        cp      0x22
        jr      z, ao_byte_relative_ok
        cp      0x23
        jp      nz, ao_reloc_error
ao_byte_relative_ok:
        xor     a
        ret
ao_byte_absolute:
        jp      asm_range_byte_abs
