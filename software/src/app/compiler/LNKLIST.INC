lk_upper:
        cp      'a'
        ret     c
        cp      'z'+1
        ret     nc
        sub     32
        ret
; Token cursor HL; DE points to NUL-terminated token, C at end.
lk_get_token:
        ld      a, (hl)
        or      a
        jr      z, lk_token_end
        cp      ';'
        jr      z, lk_token_end
        cp      '#'
        jr      z, lk_token_end
        cp      ' '
        jr      z, lk_token_skip
        cp      9
        jr      nz, lk_token_start
lk_token_skip:
        inc     hl
        jr      lk_get_token
lk_token_start:
        ld      d, h
        ld      e, l
lk_token_scan:
        ld      a, (hl)
        or      a
        ret     z
        cp      ' '
        jr      z, lk_token_split
        cp      9
        jr      z, lk_token_split
        inc     hl
        jr      lk_token_scan
lk_token_split:
        xor     a
        ld      (hl), a
        inc     hl
        ret
lk_token_end:
        scf
        ret
lk_args_parse:
        ld      hl, lk_args
        call    lk_get_token
        jr      c, lk_bad_args
        ld      (ns_input_path), de
        call    lk_get_token
        jr      c, lk_bad_args
        ld      (ns_output_path), de
        call    lk_get_token
        jr      nc, lk_bad_args
        xor     a
        ret
lk_bad_args:
        ld      a, LK_ERR_ARGS
        scf
        ret
lk_manifest_read:
        call    ns_open_input
        ret     c
        ld      hl, lk_manifest
        ld      (lk_list_pos), hl
lk_manifest_byte:
        call    ns_read_byte
        jr      c, lk_manifest_eof
        cp      9
        jr      z, lk_manifest_store
        cp      10
        jr      z, lk_manifest_store
        cp      13
        jr      z, lk_manifest_store
        cp      32
        jp      c, lk_syntax
        cp      127
        jp      nc, lk_syntax
lk_manifest_store:
        ld      hl, (lk_list_pos)
        ld      de, lk_manifest + 1024
        push    af
        or      a
        sbc     hl, de
        jr      z, lk_manifest_large
        pop     af
        ld      hl, (lk_list_pos)
        ld      (hl), a
        inc     hl
        ld      (lk_list_pos), hl
        jr      lk_manifest_byte
lk_manifest_eof:
        or      a
        jr      nz, lk_read_error
        ld      hl, (lk_list_pos)
        ld      (hl), 0
        ld      hl, lk_manifest
        ld      (lk_list_pos), hl
        jp      ns_close_input
lk_manifest_large:
        pop     af
        ld      a, LK_ERR_SIZE
lk_read_error:
        scf
        ret

lk_manifest_parse:
        ld      hl, (lk_list_pos)
        ld      a, (hl)
        or      a
        jr      z, lk_manifest_done
        ld      (lk_cursor), hl
        ld      hl, (lk_line)
        inc     hl
        ld      (lk_line), hl
        ld      hl, (lk_cursor)
lk_line_scan:
        ld      a, (hl)
        or      a
        jr      z, lk_line_found
        cp      10
        jr      z, lk_line_break
        cp      13
        jr      z, lk_line_break
        inc     hl
        jr      lk_line_scan
lk_line_break:
        ld      (hl), 0
        inc     hl
        ld      a, (hl)
        cp      10
        jr      nz, lk_line_found
        inc     hl
lk_line_found:
        ld      (lk_line_next), hl
        ld      hl, (lk_cursor)
        call    lk_get_token
        jr      c, lk_line_finish
        ld      (lk_token), de
        ld      (lk_cursor), hl
        ld      hl, lk_cmd_object
        call    lk_match
        jr      z, lk_list_object
        ld      hl, lk_cmd_binary
        call    lk_match
        jr      z, lk_list_binary
        ld      hl, lk_cmd_format
        call    lk_match
        jp      z, lk_list_format
        ld      hl, lk_cmd_origin
        call    lk_match
        jp      z, lk_list_origin
        ld      hl, lk_cmd_entry
        call    lk_match
        jp      z, lk_list_entry
        ld      hl, lk_cmd_bss
        call    lk_match
        jp      z, lk_list_bss
        jp      lk_syntax
lk_line_finish:
        ld      hl, (lk_line_next)
        ld      (lk_list_pos), hl
        jr      lk_manifest_parse
lk_manifest_done:
        ld      a, (lk_module_count)
        or      a
        jp      z, lk_syntax
        xor     a
        ret
lk_list_binary:
        ld      a, (lk_module_count)
        or      a
        jp      nz, lk_syntax
        ld      a, 1
        ld      (lk_binary), a
        jr      lk_list_add_file
lk_list_object:
        ld      a, (lk_binary)
        or      a
        jp      nz, lk_syntax
lk_list_add_file:
        call    lk_argument
        ret     c
        ld      a, (lk_binary)
        or      a
        jr      z, lk_add_file_count
        ld      a, (lk_module_count)
        or      a
        jp      nz, lk_syntax
lk_add_file_count:
        ld      a, (lk_module_count)
        cp      LK_MODULE_MAX
        jp      nc, lk_size_error
        ld      hl, lk_modules
        ld      de, LK_MODULE_BYTES
        or      a
        jr      z, lk_file_slot_ready
        ld      b, a
lk_file_slot:
        add     hl, de
        djnz    lk_file_slot
lk_file_slot_ready:
        ex      de, hl
        push    de
        pop     hl
        ld      bc, 70
        add     hl, bc
        ld      a, (lk_line)
        ld      (hl), a
        inc     hl
        ld      a, (lk_line + 1)
        ld      (hl), a
        ld      hl, (lk_token)
        call    lk_copy_name
        ret     c
        ld      a, (lk_module_count)
        inc     a
        ld      (lk_module_count), a
        jp      lk_line_finish
lk_list_format:
        call    lk_argument
        ret     c
        ld      hl, lk_cmd_app
        call    lk_match
        jr      z, lk_format_app
        ld      hl, lk_cmd_os
        call    lk_match
        jr      z, lk_format_os
        ld      hl, lk_cmd_raw
        call    lk_match
        jp      nz, lk_syntax
        ld      a, 2
        ld      (lk_format), a
        jp      lk_line_finish
lk_format_os:
        ld      a, 1
        ld      (lk_format), a
        ld      hl, 0xD000
        jr      lk_format_origin_set
lk_format_app:
        xor     a
        ld      (lk_format), a
        ld      hl, 0x1000
lk_format_origin_set:
        ld      (lk_origin), hl
        jp      lk_line_finish
lk_list_origin:
        call    lk_argument
        ret     c
        call    lk_parse_number
        ret     c
        ld      (lk_origin), hl
        jp      lk_line_finish
lk_list_bss:
        call    lk_argument
        ret     c
        call    lk_parse_number
        ret     c
        ld      (lk_bss), hl
        jp      lk_line_finish
lk_list_entry:
        call    lk_argument
        ret     c
        ld      hl, (lk_token)
        ld      de, lk_entry_name
        call    lk_copy_name
        ret     c
        jp      lk_line_finish
lk_argument:
        ld      hl, (lk_cursor)
        call    lk_get_token
        jp      c, lk_syntax
        ld      (lk_token), de
        call    lk_get_token
        jp      nc, lk_syntax
        xor     a
        ret
lk_match:
        ld      de, (lk_token)
lk_match_byte:
        ld      a, (de)
        call    lk_upper
        cp      (hl)
        ret     nz
        or      a
        ret     z
        inc     de
        inc     hl
        jr      lk_match_byte
lk_copy_name:
        ld      b, 64
lk_copy_name_byte:
        ld      a, (hl)
        call    lk_upper
        ld      (de), a
        inc     hl
        inc     de
        or      a
        ret     z
        djnz    lk_copy_name_byte
        jp      lk_size_error

lk_parse_number:
        ld      hl, (lk_token)
        ld      a, 10
        ld      (lk_base), a
        ld      a, (hl)
        cp      '$'
        jr      z, lk_number_hex
        cp      '0'
        jr      nz, lk_number_start
        inc     hl
        ld      a, (hl)
        call    lk_upper
        cp      'X'
        jr      z, lk_number_hex
        dec     hl
        jr      lk_number_start
lk_number_hex:
        inc     hl
        ld      a, 16
        ld      (lk_base), a
lk_number_start:
        ld      a, (hl)
        or      a
        jp      z, lk_syntax
        ld      de, 0
        ld      (lk_number), de
lk_number_loop:
        ld      a, (hl)
        or      a
        jr      z, lk_number_done
        call    lk_upper
        cp      '0'
        jp      c, lk_syntax
        cp      '9'+1
        jr      c, lk_number_decimal_digit
        cp      'A'
        jp      c, lk_syntax
        cp      'F'+1
        jp      nc, lk_syntax
        sub     'A'-10
        jr      lk_number_digit
lk_number_decimal_digit:
        sub     '0'
lk_number_digit:
        ld      (lk_digit_value), a
        ld      a, (lk_base)
        ld      b, a
        ld      a, (lk_digit_value)
        cp      b
        jp      nc, lk_syntax
        push    hl
        ld      hl, 0
        ld      de, (lk_number)
lk_number_multiply:
        add     hl, de
        jr      c, lk_number_overflow
        djnz    lk_number_multiply
        ld      a, (lk_digit_value)
        ld      e, a
        ld      d, 0
        add     hl, de
        jr      c, lk_number_overflow
        ld      (lk_number), hl
        pop     hl
        inc     hl
        jr      lk_number_loop
lk_number_done:
        ld      hl, (lk_number)
        xor     a
        ret
lk_number_overflow:
        pop     hl
lk_size_error:
        ld      a, LK_ERR_SIZE
        scf
        ret
lk_syntax:
        ld      a, LK_ERR_SYNTAX
        scf
        ret
lk_cmd_object: defb 'O','B','J','E','C','T',0
lk_cmd_binary: defb 'B','I','N','A','R','Y',0
lk_cmd_format: defb 'F','O','R','M','A','T',0
lk_cmd_origin: defb 'O','R','I','G','I','N',0
lk_cmd_entry:  defb 'E','N','T','R','Y',0
lk_cmd_bss:    defb 'B','S','S',0
lk_cmd_app:    defb 'A','P','P',0
lk_cmd_os:     defb 'O','S',0
lk_cmd_raw:    defb 'R','A','W',0
