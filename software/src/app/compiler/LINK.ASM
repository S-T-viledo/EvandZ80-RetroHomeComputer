; LINK, assembly-native Z8OB linker and raw payload packager.
; RUN LINK.ZE LINK.LST OUT.NEW
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        org     APP_LOAD_BASE
NS_ERR_SHORT_WRITE      equ 0x73
LK_ERR_ARGS             equ 0x70
LK_ERR_SIZE             equ 0x71
LK_ERR_SYNTAX           equ 0x74
LK_ERR_UNDEFINED        equ 0x78
LK_ERR_DUPLICATE        equ 0x79
LK_ERR_SPACE            equ 0x7A
LK_ERR_RANGE            equ 0x7E
LK_ERR_CHANGED          equ 0x80
LK_ERR_OBJECT           equ 0x85
LK_ERR_CRC              equ 0x86
LK_MODULE_BYTES         equ 78
LK_MODULE_MAX           equ 32
LK_SYMBOL_BYTES         equ 8192

link_entry:
        ld      hl, ns_code_end
        ld      de, ns_code_end + 1
        ld      bc, ns_bss_end - ns_code_end - 1
        ld      (hl), 0
        ldir
        ld      hl, lk_symbols
        ld      (lk_sym_end), hl
        ld      hl, 0x1000
        ld      (lk_origin), hl
        ld      a, SYS_FS_GET_CWD
        rst     0x08
        jp      c, lk_fail
        ld      (ns_cwd), hl
        ld      hl, lk_args
        ld      bc, 64
        ld      a, SYS_APP_GET_ARGS
        rst     0x08
        jp      c, lk_fail
        call    lk_args_parse
        jp      c, lk_fail
        call    lk_manifest_read
        jp      c, lk_fail
        call    lk_manifest_parse
        jp      c, lk_fail
        xor     a
        ld      (lk_pass), a
        call    lk_scan_all
        jp      c, lk_fail
        call    lk_place
        jp      c, lk_fail
        call    lk_globals_check
        jp      c, lk_fail
        call    lk_choose_entry
        jp      c, lk_fail
        ld      a, 1
        ld      (lk_pass), a
        call    lk_replay
        jp      c, lk_fail
        ld      hl, (ns_crc)
        ld      (lk_payload_crc), hl
        call    ns_create_output
        jp      c, lk_fail
        call    lk_write_header
        jp      c, lk_fail
        ld      a, 2
        ld      (lk_pass), a
        call    lk_replay
        jp      c, lk_fail
        ld      hl, (ns_crc)
        ld      de, (lk_payload_crc)
        or      a
        sbc     hl, de
        jp      nz, lk_changed
        call    ns_finish_output
        jp      c, lk_fail
        ld      hl, lk_ok
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      e, 0
        jp      lk_exit
lk_changed:
        ld      a, LK_ERR_CHANGED
lk_fail:
        ld      (lk_error), a
        call    ns_abort
        ld      hl, lk_error_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (lk_error)
        call    lk_hex
        ld      e, ':'
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      a, (lk_line + 1)
        call    lk_hex
        ld      a, (lk_line)
        call    lk_hex
        ld      e, ' '
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      hl, (ns_input_path)
        ld      a, h
        or      l
        jr      z, lk_fail_reason
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      hl, te_sep
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
lk_fail_reason:
        ld      a, (lk_error)
        call    te_print_reason
        ld      hl, lk_crlf
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (lk_error)
        ld      e, a
lk_exit:
        ld      a, SYS_APP_EXIT_STATUS
        rst     0x08
        jp      lk_exit
lk_hex:
        push    af
        rrca
        rrca
        rrca
        rrca
        and     15
        call    lk_digit
        pop     af
        and     15
lk_digit:
        add     a, '0'
        cp      '9'+1
        jr      c, lk_digit_out
        add     a, 7
lk_digit_out:
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ret

        include "/SRC/APP/COMPILER/IO.INC"
        include "/SRC/APP/COMPILER/LNKLIST.INC"
        include "/SRC/APP/COMPILER/LNKSYM.INC"
        include "/SRC/APP/COMPILER/LNKOBJ.INC"
        include "/SRC/APP/COMPILER/LNKREPL.INC"
        include "/SRC/APP/COMPILER/ERRMSG.INC"

te_table:
        defb    0x70
        defw    te_args
        defb    0x71
        defw    te_size
        defb    0x73
        defw    te_write
        defb    0x74
        defw    te_syntax
        defb    0x78
        defw    te_undef
        defb    0x79
        defw    te_duplicate
        defb    0x7A
        defw    te_space
        defb    0x7E
        defw    te_range
        defb    0x80
        defw    te_phase
        defb    0x85
        defw    te_object
        defb    0x86
        defw    te_crc
        defb    0x20
        defw    te_notfound
        defb    0x22
        defw    te_io
        defb    0x27
        defw    te_toolarge
        defb    0x28
        defw    te_full
        defb    0x29
        defw    te_exists
        defb    0

lk_ok:          defb 'L','I','N','K',' ','O','K',13,10,0
lk_error_text:  defb 'L','I','N','K',' ','e','r','r','o','r',' ','$',0
lk_crlf:        defb 13,10,0
lk_magic:       defb 'Z','8','O','B',1,8,0,0
lk_app_header:  defb 'Z','8','A','P',1,16,0,0

ns_code_end:
ns_state                equ ns_code_end
ns_cwd                  equ ns_state
ns_input_open           equ ns_state + 2
ns_output_open          equ ns_state + 3
ns_input_ptr            equ ns_state + 4
ns_input_left           equ ns_state + 6
ns_output_count         equ ns_state + 8
ns_input_path           equ ns_state + 10
ns_output_path          equ ns_state + 12
ns_error                equ ns_state + 14
ns_crc                  equ ns_state + 16
lk_state                equ ns_state + 18
lk_error                equ lk_state
lk_pass                 equ lk_state + 1
lk_format               equ lk_state + 2
lk_binary               equ lk_state + 3
lk_origin               equ lk_state + 4
lk_bss                  equ lk_state + 6
lk_payload              equ lk_state + 8
lk_payload_crc          equ lk_state + 10
lk_entry_offset         equ lk_state + 12
lk_module_count         equ lk_state + 14
lk_module_index         equ lk_state + 15
lk_module_ptr           equ lk_state + 16
lk_list_pos             equ lk_state + 18
lk_line_next            equ lk_state + 20
lk_cursor               equ lk_state + 22
lk_token                equ lk_state + 24
lk_sym_end              equ lk_state + 26
lk_name_length          equ lk_state + 28
lk_sym_ptr              equ lk_state + 29
lk_obj_crc              equ lk_state + 31
lk_type                 equ lk_state + 33
lk_record_size          equ lk_state + 34
lk_section              equ lk_state + 36
lk_section_mask         equ lk_state + 37
lk_content_seen         equ lk_state + 38
lk_module_seen          equ lk_state + 39
lk_pcs                  equ lk_state + 40
lk_sizes                equ lk_state + 46
lk_wanted               equ lk_state + 52
lk_out_count            equ lk_state + 53
lk_target               equ lk_state + 55
lk_fix_kind             equ lk_state + 59
lk_fix_id               equ lk_state + 60
lk_number               equ lk_state + 62
lk_base                 equ lk_state + 64
lk_digit_value          equ lk_state + 65
lk_iter                 equ lk_state + 66
lk_write_addr           equ lk_state + 68
lk_global_kind          equ lk_state + 70
lk_global_section       equ lk_state + 71
lk_global_value         equ lk_state + 72
lk_record_left          equ lk_state + 76
lk_parse_ptr            equ lk_state + 78
lk_saved_obj_crc        equ lk_state + 80
lk_import_count         equ lk_state + 82
lk_emit_byte_saved      equ lk_state + 84
lk_line                 equ lk_state + 85
lk_entry_name           equ lk_state + 87
lk_name                 equ lk_entry_name + 64
lk_args                 equ lk_name + 64
ns_input_buffer         equ lk_args + 64
ns_output_buffer        equ ns_input_buffer + 512
lk_manifest             equ ns_output_buffer + 512
lk_header               equ lk_manifest + 1025
lk_record               equ lk_header + 16
lk_imports              equ lk_record + 256
lk_modules              equ lk_imports + 1024
lk_symbols              equ lk_modules + LK_MODULE_BYTES * LK_MODULE_MAX
lk_symbol_limit         equ lk_symbols + LK_SYMBOL_BYTES
ns_bss_end              equ lk_symbol_limit
