; Forward-only object reader with per-record bounds, section counters and
; full-file CRC. Replayed declarations must agree with the inventory pass.
lk_obj_byte:
        call    ns_read_byte
        jr      c, lk_obj_read_error
        push    af
        push    bc
        push    hl
        ld      hl, (lk_obj_crc)
        xor     h
        ld      h, a
        ld      b, 8
lk_obj_crc_bit:
        add     hl, hl
        jr      nc, lk_obj_crc_next
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
lk_obj_crc_next:
        djnz    lk_obj_crc_bit
        ld      (lk_obj_crc), hl
        pop     hl
        pop     bc
        pop     af
        or      a
        ret
lk_obj_read_error:
        or      a
        jr      nz, lk_obj_return_error
        ld      a, LK_ERR_OBJECT
lk_obj_return_error:
        scf
        ret
lk_read_field:
        ld      a, b
        or      c
        ret     z
        push    bc
        push    hl
        call    lk_obj_byte
        pop     hl
        pop     bc
        ret     c
        ld      (hl), a
        inc     hl
        dec     bc
        jr      lk_read_field

lk_object_scan:
        ld      hl, 0xFFFF
        ld      (lk_obj_crc), hl
        ld      hl, 0
        ld      (lk_pcs), hl
        ld      (lk_pcs + 2), hl
        ld      (lk_pcs + 4), hl
        ld      (lk_import_count), hl
        xor     a
        ld      (lk_section), a
        ld      (lk_section_mask), a
        ld      (lk_content_seen), a
        ld      (lk_module_seen), a
        ld      hl, lk_header
        ld      bc, 8
        call    lk_read_field
        ret     c
        ld      hl, lk_header
        ld      de, lk_magic
        ld      b, 8
lk_obj_magic:
        ld      a, (de)
        cp      (hl)
        jp      nz, lk_object_bad
        inc     de
        inc     hl
        djnz    lk_obj_magic
lk_object_scan_loop:
        ld      hl, (lk_obj_crc)
        ld      (lk_saved_obj_crc), hl
        call    lk_obj_byte
        ret     c
        ld      (lk_type), a
        call    lk_obj_byte
        ret     c
        ld      (lk_record_size), a
        call    lk_obj_byte
        ret     c
        ld      (lk_record_size + 1), a
        ld      hl, (lk_record_size)
        ld      a, h
        cp      1
        jp      nc, lk_record_check_256
        jr      lk_record_size_ok
lk_record_check_256:
        jp      nz, lk_object_bad
        ld      a, l
        or      a
        jp      nz, lk_object_bad
lk_record_size_ok:
        ld      b, h
        ld      c, l
        ld      hl, lk_record
        call    lk_read_field
        ret     c
        ld      a, (lk_type)
        cp      0x7F
        jp      z, lk_obj_end
        cp      1
        jp      z, lk_obj_module
        cp      2
        jp      z, lk_obj_section
        cp      3
        jp      z, lk_obj_import
        cp      4
        jp      z, lk_obj_export
        ld      a, 1
        ld      (lk_content_seen), a
        ld      a, (lk_section_mask)
        cp      7
        jp      nz, lk_object_bad
        ld      a, (lk_type)
        cp      0x10
        jp      z, lk_obj_select
        cp      0x11
        jp      z, lk_obj_data
        cp      0x12
        jp      z, lk_obj_fill
        cp      0x13
        jp      z, lk_obj_reserve
        cp      0x20
        jp      c, lk_object_bad
        cp      0x24
        jp      nc, lk_object_bad
        jp      lk_obj_fixup
lk_obj_declaration:
        ld      a, (lk_content_seen)
        or      a
        jp      nz, lk_object_bad
        ld      a, (lk_module_seen)
        or      a
        jp      z, lk_object_bad
        xor     a
        ret
lk_obj_size:
        ld      hl, (lk_record_size)
        or      a
        sbc     hl, bc
        jp      nz, lk_object_bad
        xor     a
        ret
lk_obj_module:
        ld      a, (lk_module_seen)
        or      a
        jp      nz, lk_object_bad
        ld      a, (lk_record)
        or      a
        jp      z, lk_object_bad
        cp      9
        jp      nc, lk_object_bad
        inc     a
        ld      c, a
        ld      b, 0
        call    lk_obj_size
        ret     c
        ld      a, 1
        ld      (lk_module_seen), a
        jp      lk_object_scan_loop
lk_obj_section:
        call    lk_obj_declaration
        ret     c
        ld      bc, 4
        call    lk_obj_size
        ret     c
        ld      a, (lk_record + 1)
        or      a                     ; alignment=1 only in v1 implementation
        jp      nz, lk_object_bad
        ld      a, (lk_record)
        cp      3
        jp      nc, lk_object_bad
        ld      c, a
        ld      b, a
        ld      a, 1
        inc     b
lk_section_bit:
        dec     b
        jr      z, lk_section_bit_done
        add     a, a
        jr      lk_section_bit
lk_section_bit_done:
        ld      b, a
        ld      a, (lk_section_mask)
        and     b
        jp      nz, lk_object_bad
        ld      a, (lk_section_mask)
        or      b
        ld      (lk_section_mask), a
        ld      a, c
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, lk_sizes
        add     hl, de
        ld      de, (lk_record + 2)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        jp      lk_object_scan_loop

; Read a counted identifier at HL, normalize, validate its characters;
; return HL after it and lk_name/lk_name_length. Callers verify TLV length.
lk_obj_name:
        ld      a, (hl)
        or      a
        jp      z, lk_object_bad
        cp      64
        jp      nc, lk_object_bad
        ld      (lk_name_length), a
        ld      b, a
        inc     hl
        ld      de, lk_name
lk_obj_name_char:
        ld      a, (hl)
        call    lk_upper
        cp      '.'
        jr      z, lk_obj_name_store
        cp      '_'
        jr      z, lk_obj_name_store
        cp      '0'
        jp      c, lk_object_bad
        cp      '9'+1
        jr      c, lk_obj_name_store
        cp      'A'
        jp      c, lk_object_bad
        cp      'Z'+1
        jp      nc, lk_object_bad
lk_obj_name_store:
        ld      (de), a
        inc     de
        inc     hl
        djnz    lk_obj_name_char
        xor     a
        ld      (de), a
        ret
lk_obj_import:
        call    lk_obj_declaration
        ret     c
        ld      a, (lk_record + 1)
        or      a
        jp      nz, lk_object_bad
        ld      a, (lk_record)
        ld      hl, (lk_import_count)
        cp      l
        jp      nz, lk_object_bad
        ld      a, h
        or      a
        jp      nz, lk_object_bad
        inc     hl
        ld      (lk_import_count), hl
        ld      hl, lk_record + 2
        call    lk_obj_name
        ret     c
        ld      a, (lk_name_length)
        add     a, 3
        ld      c, a
        ld      b, 0
        call    lk_obj_size
        ret     c
        ld      a, (lk_pass)
        or      a
        jr      nz, lk_import_existing
        call    lk_global_get
        jr      lk_import_map
lk_import_existing:
        call    lk_global_find
        jp      c, lk_changed
lk_import_map:
        ret     c
        ex      de, hl
        ld      a, (lk_record)
        ld      l, a
        ld      h, 0
        add     hl, hl
        ld      bc, lk_imports
        add     hl, bc
        ld      (hl), e
        inc     hl
        ld      (hl), d
        jp      lk_object_scan_loop
lk_obj_export:
        call    lk_obj_declaration
        ret     c
        ld      hl, lk_record
        call    lk_obj_name
        ret     c
        ld      (lk_parse_ptr), hl
        ld      a, (lk_name_length)
        add     a, 8
        ld      c, a
        ld      b, 0
        call    lk_obj_size
        ret     c
        ld      hl, (lk_parse_ptr)
        ld      a, (hl)
        cp      2
        jp      nc, lk_object_bad
        ld      (lk_fix_kind), a
        inc     hl
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      (lk_fix_id), de
        ld      a, d
        or      a
        jp      nz, lk_object_bad
        ld      a, (lk_fix_kind)
        or      a
        jr      nz, lk_export_section_id
        ld      a, e
        or      a
        jp      nz, lk_object_bad
        jr      lk_export_value
lk_export_section_id:
        ld      a, e
        cp      3
        jp      nc, lk_object_bad
lk_export_value:
        ld      de, lk_target
        ld      bc, 4
        ldir
        ld      a, (lk_fix_kind)
        or      a
        jr      z, lk_export_offset_valid
        ld      hl, (lk_target + 2)
        ld      a, h
        or      l
        jp      nz, lk_object_bad
        ld      hl, (lk_fix_id)
        add     hl, hl
        ld      de, lk_sizes
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      hl, (lk_target)
        or      a
        sbc     hl, de
        jr      c, lk_export_offset_valid
        jp      nz, lk_object_bad
lk_export_offset_valid:
        ld      a, (lk_pass)
        or      a
        jr      nz, lk_export_verify_only
        call    lk_global_get
        ret     c
        ld      a, (hl)
        or      a
        jp      nz, lk_duplicate
        ld      (hl), 1
        inc     hl
        ld      a, (lk_fix_kind)
        ld      (hl), a
        inc     hl
        ld      a, (lk_fix_id)
        ld      (hl), a
        inc     hl
        ld      a, (lk_module_index)
        ld      (hl), a
        inc     hl
        ex      de, hl
        ld      hl, lk_target
        ld      bc, 4
        ldir
        jp      lk_object_scan_loop
lk_export_verify_only:
        call    lk_global_find
        jp      c, lk_changed
        ; Each module's original full-file CRC is also checked on replay.
        jp      lk_object_scan_loop

lk_obj_select:
        ld      bc, 1
        call    lk_obj_size
        ret     c
        ld      a, (lk_record)
        cp      3
        jp      nc, lk_object_bad
        ld      (lk_section), a
        jp      lk_object_scan_loop
lk_obj_data:
        ld      a, (lk_section)
        cp      2
        jp      z, lk_object_bad
        ld      bc, (lk_record_size)
        ld      a, b
        or      c
        jp      z, lk_object_bad
        ld      hl, lk_record
lk_obj_data_byte:
        ld      a, (hl)
        call    lk_content_byte
        ret     c
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, lk_obj_data_byte
        jp      lk_object_scan_loop
lk_obj_fill:
        ld      bc, 3
        call    lk_obj_size
        ret     c
        ld      a, (lk_section)
        cp      2
        jp      z, lk_object_bad
        ld      bc, (lk_record)
lk_fill_loop:
        ld      a, b
        or      c
        jr      z, lk_fill_done
        ld      a, (lk_record + 2)
        call    lk_content_byte
        ret     c
        dec     bc
        jr      lk_fill_loop
lk_fill_done:
        jp      lk_object_scan_loop
lk_obj_reserve:
        ld      bc, 2
        call    lk_obj_size
        ret     c
        ld      a, (lk_section)
        cp      2
        jp      nz, lk_object_bad
        ld      hl, (lk_pcs + 4)
        ld      de, (lk_record)
        add     hl, de
        jp      c, lk_object_bad
        ld      (lk_pcs + 4), hl
        ld      de, (lk_sizes + 4)
        or      a
        sbc     hl, de
        jp      c, lk_object_scan_loop
        jp      z, lk_object_scan_loop
        jp      lk_object_bad

lk_obj_fixup:
        ld      bc, 7
        call    lk_obj_size
        ret     c
        ld      a, (lk_section)
        cp      2
        jp      z, lk_object_bad
        ld      a, (lk_record)
        cp      3
        jp      nc, lk_object_bad
        ld      (lk_fix_kind), a
        ld      hl, (lk_record + 1)
        ld      (lk_fix_id), hl
        or      a
        jr      nz, lk_fix_check_base
        ld      a, h
        or      l
        jp      nz, lk_object_bad
        jr      lk_fix_check_done
lk_fix_check_base:
        ld      a, h
        or      a
        jp      nz, lk_object_bad
        ld      a, (lk_fix_kind)
        cp      1
        jr      nz, lk_fix_import_id
        ld      a, l
        cp      3
        jp      nc, lk_object_bad
        jr      lk_fix_check_done
lk_fix_import_id:
        ld      de, (lk_import_count)
        or      a
        sbc     hl, de
        jp      nc, lk_object_bad
lk_fix_check_done:
        ld      a, (lk_pass)
        or      a
        jr      z, lk_fix_placeholder
        call    lk_resolve_fixup
        ret     c
        jr      lk_fix_emit
lk_fix_placeholder:
        ld      hl, 0
        ld      (lk_target), hl
        ld      (lk_target + 2), hl
lk_fix_emit:
        ld      a, (lk_target)
        call    lk_content_byte
        ret     c
        ld      a, (lk_type)
        cp      0x20
        jp      nz, lk_object_scan_loop
        ld      a, (lk_target + 1)
        call    lk_content_byte
        ret     c
        jp      lk_object_scan_loop

lk_content_byte:
        push    bc
        push    de
        push    hl
        ld      (lk_emit_byte_saved), a
        ld      a, (lk_section)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, lk_pcs
        add     hl, de
        ld      c, (hl)
        inc     hl
        ld      b, (hl)
        inc     bc
        ld      (hl), b
        dec     hl
        ld      (hl), c
        ld      hl, lk_sizes
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      h, b
        ld      l, c
        or      a
        sbc     hl, de
        jr      c, lk_content_bounds_ok
        jr      z, lk_content_bounds_ok
        ld      a, LK_ERR_OBJECT
        scf
        jr      lk_content_return
lk_content_bounds_ok:
        ld      a, (lk_pass)
        or      a
        jr      z, lk_content_success
        ld      a, (lk_wanted)
        ld      b, a
        ld      a, (lk_section)
        cp      b
        jr      nz, lk_content_success
        ld      a, (lk_emit_byte_saved)
        call    lk_output_byte
        jr      lk_content_return
lk_content_success:
        xor     a
lk_content_return:
        pop     hl
        pop     de
        pop     bc
        ret

lk_obj_end:
        ld      bc, 2
        call    lk_obj_size
        ret     c
        ld      hl, (lk_record)
        ld      de, (lk_saved_obj_crc)
        or      a
        sbc     hl, de
        jp      nz, lk_crc_error
        ld      a, (lk_section_mask)
        cp      7
        jp      nz, lk_object_bad
        ld      hl, lk_pcs
        ld      de, lk_sizes
        ld      b, 6
lk_obj_end_sizes:
        ld      a, (de)
        cp      (hl)
        jp      nz, lk_object_bad
        inc     de
        inc     hl
        djnz    lk_obj_end_sizes
        ld      hl, (lk_module_ptr)
        ld      de, 64
        add     hl, de
        ld      a, (lk_pass)
        or      a
        jr      nz, lk_obj_end_replay
        ex      de, hl
        ld      hl, lk_sizes
        ld      bc, 6
        ldir
        ld      hl, (lk_module_ptr)
        ld      de, 76
        add     hl, de
        ld      de, (lk_saved_obj_crc)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        jr      lk_obj_end_eof
lk_obj_end_replay:
        ld      de, lk_sizes
        ld      b, 6
lk_obj_compare_inventory:
        ld      a, (de)
        cp      (hl)
        jp      nz, lk_changed
        inc     de
        inc     hl
        djnz    lk_obj_compare_inventory
        ld      hl, (lk_module_ptr)
        ld      de, 76
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      hl, (lk_saved_obj_crc)
        or      a
        sbc     hl, de
        jp      nz, lk_changed
lk_obj_end_eof:
        call    ns_read_byte
        jp      nc, lk_object_bad
        or      a
        jr      nz, lk_object_return_error
        xor     a
        ret
lk_crc_error:
        ld      a, LK_ERR_CRC
        scf
        ret
lk_object_bad:
        ld      a, LK_ERR_OBJECT
lk_object_return_error:
        scf
        ret

lk_binary_scan:
        ld      hl, 0
        ld      (lk_sizes), hl
lk_binary_size_loop:
        call    ns_read_byte
        jr      c, lk_binary_size_end
        ld      hl, (lk_sizes)
        inc     hl
        ld      a, h
        cp      0xB4
        jp      nc, lk_size_error
        ld      (lk_sizes), hl
        jr      lk_binary_size_loop
lk_binary_size_end:
        or      a
        jr      nz, lk_object_return_error
        ld      hl, (lk_sizes)
        ld      (lk_modules + 64), hl
        xor     a
        ret
