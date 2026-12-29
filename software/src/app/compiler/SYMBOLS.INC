; Hash-linked records: next:u16, len:u8, name, value:u32, flags:u8,
; metadata(kind:u8,base_id:u16,transform:u8). Flags: known/seen/public/extern.
; Full spelling, no truncation. Seen resets each scan; definitions cannot
; silently change on the emitting pass. Forward EQU converges by scans.
nf_lookup:
        call    asm_lookup
        jr      c, asm_lookup_unresolved
        push    hl
        ld      de, 5
        add     hl, de
        ld      de, ao_meta
        ld      bc, 4
        ldir
        pop     hl
        push    hl
        ld      de, 4
        add     hl, de
        bit     0, (hl)
        pop     hl
        ret     nz
asm_lookup_unresolved:
        ld      a, (asm_pass)
        cp      2
        jp      z, asm_undefined
        ld      a, 1
        ld      (asm_unresolved), a
        ld      hl, asm_zero_value
        xor     a
        ret
asm_zero_value:
        defw    0, 0

asm_hash:
        ld      a, (nf_name_length)
        ld      b, a
        ld      hl, nf_name
        xor     a
asm_hash_byte:
        rlca
        xor     (hl)
        inc     hl
        djnz    asm_hash_byte
        and     0x7F                    ; 128 buckets in asm_hash_heads
        ld      l, a
        ld      h, 0
        add     hl, hl
        ld      de, asm_hash_heads
        add     hl, de
        ld      (asm_symbol_slot), hl
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        ret
asm_lookup:
        call    asm_hash
asm_lookup_record:
        ld      a, h
        or      l
        jr      z, asm_undefined
        ld      (asm_symbol_record), hl
        inc     hl
        inc     hl
        ld      b, (hl)
        inc     hl
        ld      a, (nf_name_length)
        cp      b
        jr      nz, asm_lookup_next
        ld      de, nf_name
asm_lookup_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_lookup_next
        inc     hl
        inc     de
        djnz    asm_lookup_compare
        xor     a
        ret
asm_lookup_next:
        ld      hl, (asm_symbol_record)
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        jr      asm_lookup_record
asm_undefined:
        ld      a, NA_ERR_UNDEFINED
        scf
        ret

asm_define:
        ld      a, (asm_unresolved)
        xor     1
        ld      (asm_definition_known), a
        call    asm_lookup
        jp      c, asm_define_new
        push    hl
        ld      de, 4
        add     hl, de
        bit     1, (hl)
        jp      nz, asm_define_duplicate
        set     1, (hl)
        ld      a, (asm_pass)
        cp      2
        jr      z, asm_define_check_final
        ld      a, (asm_definition_known)
        or      a
        jr      z, asm_define_unknown
        bit     0, (hl)
        set     0, (hl)
        pop     hl
        jr      z, asm_define_update
        push    hl
        ld      de, nf_value
        ld      b, 4
asm_define_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_define_changed
        inc     de
        inc     hl
        djnz    asm_define_compare
        inc     hl                     ; flags follows value
        ld      de, ao_meta
        ld      b, 4
asm_define_meta_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_define_changed
        inc     de
        inc     hl
        djnz    asm_define_meta_compare
        pop     hl
        xor     a
        ret
asm_define_changed:
        pop     hl
asm_define_update:
        ex      de, hl
        ld      hl, nf_value
        ld      bc, 4
        ldir
        inc     de
        ld      hl, ao_meta
        ld      bc, 4
        ldir
        ld      hl, (asm_changes)
        inc     hl
        ld      (asm_changes), hl
        xor     a
        ret
asm_define_unknown:
        pop     hl
        ld      hl, (asm_unknowns)
        inc     hl
        ld      (asm_unknowns), hl
        xor     a
        ret
asm_define_check_final:
        bit     0, (hl)
        jr      z, asm_define_final_bad
        ld      a, (asm_definition_known)
        or      a
        jr      z, asm_define_final_bad
        pop     hl
        push    hl
        ld      de, nf_value
        ld      b, 4
asm_define_final_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_define_final_bad
        inc     hl
        inc     de
        djnz    asm_define_final_compare
        inc     hl
        ld      de, ao_meta
        ld      b, 4
asm_define_final_meta_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, asm_define_final_bad
        inc     hl
        inc     de
        djnz    asm_define_final_meta_compare
        pop     hl
        xor     a
        ret
asm_define_final_bad:
        pop     hl
        ld      a, NA_ERR_PHASE
        scf
        ret
asm_define_duplicate:
        pop     hl
        ld      a, NA_ERR_DUPLICATE
        scf
        ret
asm_define_new:
        ld      a, (asm_pass)
        cp      2
        jr      z, asm_define_final_new
        ld      a, (nf_name_length)
        add     a, 12
        ld      e, a
        ld      d, 0
        ld      hl, (nf_symbol_end)
        add     hl, de
        ld      de, asm_symbol_limit
        or      a
        sbc     hl, de
        jr      c, asm_define_space
        jr      z, asm_define_space
        ld      a, NA_ERR_SYMBOL_SPACE
        scf
        ret
asm_define_final_new:
        ld      a, NA_ERR_PHASE
        scf
        ret
asm_define_space:
        ld      hl, (asm_symbol_slot)
        ld      c, (hl)
        inc     hl
        ld      b, (hl)
        ld      de, (nf_symbol_end)
        ld      (hl), d
        dec     hl
        ld      (hl), e
        ex      de, hl
        ld      (hl), c
        inc     hl
        ld      (hl), b
        inc     hl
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
        ld      a, (asm_definition_known)
        or      2
        ld      (de), a
        inc     de
        ld      hl, ao_meta
        ld      bc, 4
        ldir
        ld      (nf_symbol_end), de
        ld      hl, (asm_changes)
        inc     hl
        ld      (asm_changes), hl
        ld      a, (asm_definition_known)
        or      a
        jr      z, asm_define_unknown_new
        xor     a
        ret
asm_define_unknown_new:
        ld      hl, (asm_unknowns)
        inc     hl
        ld      (asm_unknowns), hl
        xor     a
        ret

asm_clear_seen:
        ld      hl, nf_symbols
asm_clear_seen_loop:
        ld      de, (nf_symbol_end)
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        ret     z
        inc     hl
        inc     hl
        ld      e, (hl)
        ld      d, 0
        inc     hl
        add     hl, de
        ld      de, 4
        add     hl, de
        res     1, (hl)
        inc     hl
        ld      de, 4
        add     hl, de
        jr      asm_clear_seen_loop
