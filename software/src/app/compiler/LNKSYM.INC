; Global records [len][name][known][kind][section][module][addend:i32].
; Imports enter unknown globals; exports fill them, duplicates fail.
lk_module_address:
        ld      hl, lk_modules
        or      a
        ret     z
        ld      b, a
        ld      de, LK_MODULE_BYTES
lk_module_address_loop:
        add     hl, de
        djnz    lk_module_address_loop
        ret
lk_global_find:
        ld      hl, lk_symbols
lk_global_find_record:
        ld      de, (lk_sym_end)
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      z, lk_global_missing
        ld      b, (hl)
        inc     hl
        ld      a, (lk_name_length)
        cp      b
        jr      nz, lk_global_skip
        push    hl
        ld      de, lk_name
lk_global_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, lk_global_mismatch
        inc     de
        inc     hl
        djnz    lk_global_compare
        pop     de
        xor     a
        ret
lk_global_mismatch:
        pop     hl
        ld      a, (lk_name_length)
        ld      b, a
lk_global_skip:
        ld      e, b
        ld      d, 0
        add     hl, de
        ld      de, 8
        add     hl, de
        jr      lk_global_find_record
lk_global_missing:
        scf
        ret
lk_global_get:
        call    lk_global_find
        ret     nc
        ld      a, (lk_name_length)
        add     a, 9
        ld      e, a
        ld      d, 0
        ld      hl, (lk_sym_end)
        add     hl, de
        ld      de, lk_symbol_limit
        or      a
        sbc     hl, de
        jp      nc, lk_space_error
        ld      hl, (lk_sym_end)
        ld      a, (lk_name_length)
        ld      (hl), a
        inc     hl
        ex      de, hl
        ld      c, a
        ld      b, 0
        ld      hl, lk_name
        ldir
        push    de
        ld      b, 8
        xor     a
lk_global_zero:
        ld      (de), a
        inc     de
        djnz    lk_global_zero
        ld      (lk_sym_end), de
        pop     hl
        or      a
        ret
lk_space_error:
        ld      a, LK_ERR_SPACE
        scf
        ret
lk_undefined:
        ld      a, LK_ERR_UNDEFINED
        scf
        ret
lk_duplicate:
        ld      a, LK_ERR_DUPLICATE
        scf
        ret
; HL points to global metadata. Return its absolute 32-bit value in
; lk_global_value, without changing the module currently being scanned.
lk_global_value_get:
        ld      a, (hl)
        or      a
        jp      z, lk_undefined
        inc     hl
        ld      a, (hl)
        ld      (lk_global_kind), a
        inc     hl
        ld      a, (hl)
        ld      (lk_global_section), a
        inc     hl
        ld      a, (hl)
        inc     hl
        push    af
        ld      de, lk_global_value
        ld      bc, 4
        ldir
        pop     af
        call    lk_module_address
        ld      a, (lk_global_kind)
        or      a
        ret     z
        ld      a, (lk_global_section)
        add     a, a
        add     a, 70
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      hl, (lk_global_value)
        add     hl, de
        ld      (lk_global_value), hl
        ld      hl, (lk_global_value + 2)
        ld      de, 0
        adc     hl, de
        ld      (lk_global_value + 2), hl
        xor     a
        ret
lk_globals_check:
        ld      hl, lk_symbols
lk_globals_check_loop:
        ld      de, (lk_sym_end)
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        ret     z
        ld      e, (hl)
        ld      d, 0
        inc     hl
        add     hl, de
        ld      a, (hl)
        or      a
        jp      z, lk_undefined
        ld      de, 8
        add     hl, de
        jr      lk_globals_check_loop

lk_scan_all:
        xor     a
        ld      (lk_module_index), a
        call    lk_scan_modules
        ret
lk_scan_modules:
        ld      a, (lk_module_count)
        ld      b, a
        ld      a, (lk_module_index)
        cp      b
        jr      nc, lk_scan_done
        call    lk_open_module
        ret     c
        ld      a, (lk_binary)
        or      a
        jr      z, lk_scan_object
        call    lk_binary_scan
        jr      lk_scan_close
lk_scan_object:
        call    lk_object_scan
lk_scan_close:
        ret     c
        call    ns_close_input
        ret     c
        ld      a, (lk_module_index)
        inc     a
        ld      (lk_module_index), a
        jr      lk_scan_modules
lk_scan_done:
        xor     a
        ret
lk_open_module:
        ld      a, (lk_module_index)
        call    lk_module_address
        ld      (lk_module_ptr), hl
        push    hl
        ld      de, 70
        add     hl, de
        ld      a, (hl)
        ld      (lk_line), a
        inc     hl
        ld      a, (hl)
        ld      (lk_line + 1), a
        pop     hl
        ld      (ns_input_path), hl
        jp      ns_open_input

lk_place:
        ld      a, (lk_binary)
        or      a
        jr      z, lk_place_objects
        ld      hl, (lk_modules + 64)
        ld      (lk_payload), hl
        jp      lk_layout_bounds
lk_place_objects:
        ld      hl, (lk_bss)
        ld      a, h
        or      l
        jp      nz, lk_syntax
        ld      hl, (lk_origin)
        ld      (lk_write_addr), hl
        xor     a
        ld      (lk_wanted), a
lk_place_section:
        xor     a
        ld      (lk_module_index), a
lk_place_module:
        ld      a, (lk_module_index)
        call    lk_module_address
        ld      a, (lk_wanted)
        add     a, a
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      de, 64
        add     hl, de
        ld      c, (hl)
        inc     hl
        ld      b, (hl)
        ld      de, 5
        add     hl, de
        ld      de, (lk_write_addr)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ex      de, hl
        add     hl, bc
        jp      c, lk_size_error
        ld      (lk_write_addr), hl
        ld      a, (lk_module_count)
        ld      b, a
        ld      a, (lk_module_index)
        inc     a
        ld      (lk_module_index), a
        cp      b
        jr      c, lk_place_module
        ld      a, (lk_wanted)
        cp      1
        jr      nz, lk_place_next_section
        ld      hl, (lk_write_addr)
        ld      de, (lk_origin)
        or      a
        sbc     hl, de
        ld      (lk_payload), hl
lk_place_next_section:
        ld      a, (lk_wanted)
        inc     a
        ld      (lk_wanted), a
        cp      3
        jr      c, lk_place_section
        ld      hl, (lk_write_addr)
        ld      de, (lk_origin)
        or      a
        sbc     hl, de
        ld      de, (lk_payload)
        or      a
        sbc     hl, de
        ld      (lk_bss), hl
lk_layout_bounds:
        ld      hl, (lk_payload)
        ld      a, h
        or      l
        jp      z, lk_size_error
        ld      de, (lk_bss)
        add     hl, de
        jp      c, lk_size_error
        ld      de, 0xB400
        ld      a, (lk_format)
        cp      1
        jr      nz, lk_bounds_limit
        ld      de, 0x2B00
lk_bounds_limit:
        or      a
        sbc     hl, de
        jp      nc, lk_size_error
        ld      hl, (lk_origin)
        ld      de, (lk_payload)
        add     hl, de
        jp      c, lk_size_error
        ld      de, (lk_bss)
        add     hl, de
        jp      c, lk_size_error
        ld      a, (lk_format)
        cp      2
        ret     z
        ld      hl, (lk_payload)
        ld      de, 16
        add     hl, de
        ld      de, 0xB400
        or      a
        sbc     hl, de
        jp      nc, lk_size_error
        ld      a, (lk_format)
        or      a
        ld      de, 0x1000
        jr      z, lk_bounds_origin
        ld      de, 0xD000
lk_bounds_origin:
        ld      hl, (lk_origin)
        or      a
        sbc     hl, de
        jp      nz, lk_syntax
        xor     a
        ret

lk_choose_entry:
        ld      hl, 0
        ld      (lk_entry_offset), hl
        ld      a, (lk_entry_name)
        or      a
        ret     z
        ld      a, (lk_binary)
        or      a
        jr      z, lk_entry_symbol
        ld      hl, lk_entry_name
        ld      (lk_token), hl
        call    lk_parse_number
        ret     c
        jr      lk_entry_check
lk_entry_symbol:
        ld      hl, lk_entry_name
        ld      de, lk_name
        call    lk_copy_name
        ret     c
        ld      a, 0
        ld      hl, lk_name
lk_entry_length:
        ld      b, (hl)
        inc     hl
        inc     a
        inc     b
        dec     b
        jr      nz, lk_entry_length
        dec     a
        ld      (lk_name_length), a
        call    lk_global_find
        jp      c, lk_undefined
        call    lk_global_value_get
        ret     c
        ld      hl, (lk_global_value + 2)
        ld      a, h
        or      l
        jp      nz, lk_range_error
        ld      hl, (lk_global_value)
        ld      de, (lk_origin)
        or      a
        sbc     hl, de
        jp      c, lk_range_error
lk_entry_check:
        ld      (lk_entry_offset), hl
        ld      de, (lk_payload)
        or      a
        sbc     hl, de
        jp      nc, lk_range_error
        xor     a
        ret
lk_range_error:
        ld      a, LK_ERR_RANGE
        scf
        ret
