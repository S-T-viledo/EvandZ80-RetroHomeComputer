lk_replay:
        ld      hl, 0xFFFF
        ld      (ns_crc), hl
        ld      hl, 0
        ld      (lk_out_count), hl
        ld      a, (lk_binary)
        or      a
        jr      nz, lk_replay_binary
        xor     a
        ld      (lk_wanted), a
lk_replay_section:
        xor     a
        ld      (lk_module_index), a
        call    lk_scan_modules
        ret     c
        ld      a, (lk_wanted)
        inc     a
        ld      (lk_wanted), a
        cp      2
        jr      c, lk_replay_section
        jr      lk_replay_count_check
lk_replay_binary:
        xor     a
        ld      (lk_module_index), a
        call    lk_open_module
        ret     c
lk_binary_byte:
        call    ns_read_byte
        jr      c, lk_binary_end
        call    lk_output_byte
        ret     c
        jr      lk_binary_byte
lk_binary_end:
        or      a
        jr      nz, lk_replay_error
        call    ns_close_input
        ret     c
lk_replay_count_check:
        ld      hl, (lk_out_count)
        ld      de, (lk_payload)
        or      a
        sbc     hl, de
        jp      nz, lk_changed
        xor     a
        ret
lk_replay_error:
        scf
        ret

lk_output_byte:
        push    bc
        push    de
        push    hl
        ld      c, a
        ld      hl, (lk_out_count)
        inc     hl
        ld      a, h
        cp      0xB4
        jr      nc, lk_output_overflow
        ld      (lk_out_count), hl
        ld      a, c
        call    ns_crc_byte
        ld      a, (lk_pass)
        cp      2
        jr      z, lk_output_write
        xor     a
        jr      lk_output_return
lk_output_write:
        ld      a, c
        call    ns_write_byte
        jr      lk_output_return
lk_output_overflow:
        ld      a, LK_ERR_SIZE
        scf
lk_output_return:
        pop     hl
        pop     de
        pop     bc
        ret

lk_write_header:
        ld      a, (lk_format)
        cp      2
        jr      z, lk_no_header
        ld      hl, lk_app_header
        ld      de, lk_header
        ld      bc, 8
        ldir
        ld      a, (lk_format)
        or      a
        jr      z, lk_header_fields
        ld      a, 'O'
        ld      (lk_header + 2), a
        ld      a, 'S'
        ld      (lk_header + 3), a
lk_header_fields:
        ld      hl, (lk_payload)
        ld      (lk_header + 8), hl
        ld      hl, (lk_bss)
        ld      (lk_header + 10), hl
        ld      hl, (lk_entry_offset)
        ld      (lk_header + 12), hl
        ld      hl, (lk_payload_crc)
        ld      (lk_header + 14), hl
        ld      hl, lk_header
        ld      b, 16
lk_header_byte:
        ld      a, (hl)
        call    ns_write_byte
        ret     c
        inc     hl
        djnz    lk_header_byte
lk_no_header:
        xor     a
        ret

lk_resolve_fixup:
        ld      hl, lk_record + 3
        ld      de, lk_target
        ld      bc, 4
        ldir
        ld      a, (lk_fix_kind)
        or      a
        jr      z, lk_fix_absolute
        cp      1
        jr      nz, lk_fix_external
        ld      hl, (lk_module_ptr)
        ld      a, (lk_fix_id)
        add     a, a
        add     a, 70
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      hl, (lk_target)
        add     hl, de
        ld      (lk_target), hl
        ld      hl, (lk_target + 2)
        ld      de, 0
        adc     hl, de
        ld      (lk_target + 2), hl
        jr      lk_fix_absolute
lk_fix_external:
        ld      hl, (lk_fix_id)
        add     hl, hl
        ld      de, lk_imports
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        call    lk_global_value_get
        ret     c
        ld      hl, (lk_target)
        ld      de, (lk_global_value)
        add     hl, de
        ld      (lk_target), hl
        ld      hl, (lk_target + 2)
        ld      de, (lk_global_value + 2)
        adc     hl, de
        ld      (lk_target + 2), hl
lk_fix_absolute:
        ; Relocations yield 16-bit addresses. Signed addends are supported
        ; before this check; truncation is never used to hide an overflow.
        ld      hl, (lk_target + 2)
        ld      a, h
        or      l
        jp      nz, lk_range_error
        ld      a, (lk_type)
        cp      0x21
        jr      z, lk_fix_relative
        cp      0x23
        jr      z, lk_fix_high
        xor     a
        ret
lk_fix_high:
        ld      a, (lk_target + 1)
        ld      (lk_target), a
        xor     a
        ret
lk_fix_relative:
        ld      a, (lk_section)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, lk_pcs
        add     hl, de
        ld      c, (hl)
        inc     hl
        ld      b, (hl)
        ld      hl, (lk_module_ptr)
        ld      a, e
        add     a, 70
        ld      e, a
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      h, b
        ld      l, c
        add     hl, de
        inc     hl
        ex      de, hl
        ld      hl, (lk_target)
        or      a
        sbc     hl, de
        ld      a, h
        or      a
        jr      z, lk_rel_positive
        cp      0xFF
        jp      nz, lk_range_error
        ld      a, l
        cp      0x80
        jp      c, lk_range_error
        jr      lk_rel_store
lk_rel_positive:
        ld      a, l
        cp      0x80
        jp      nc, lk_range_error
lk_rel_store:
        ld      a, l
        ld      (lk_target), a
        xor     a
        ret
