; Independent raw SHELL.BIN image. It is assembled for 0100h and uses only the
; stable RST 08h kernel ABI; no kernel-private labels or RAM are referenced.

        org     0x0100
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"

shell_main:
        ld      hl, shell_banner
        call    shell_puts
shell_prompt_loop:
        ld      a, (shell_batch_active)
        or      a
        jp      nz, shell_batch_next
        call    shell_print_prompt
        call    shell_readline
shell_execute_line:
        ld      a, (shell_line_buffer)
        or      a
        jr      z, shell_prompt_loop
        call    shell_parse_command

        jp      shell_dispatch
shell_bad_command:
        ld      hl, shell_unknown
        call    shell_puts
        jp      shell_command_failed

; Walk the command table: word pairs of command-name pointer and handler
; address, a zero name pointer ending it. shell_streq folds the typed line
; to uppercase, so the table names stay uppercase too.
shell_dispatch:
        ld      hl, shell_cmd_table
shell_dispatch_loop:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, e
        or      d
        jp      z, shell_bad_command
        push    hl
        ld      hl, shell_line_buffer
        call    shell_streq
        pop     hl
        jr      z, shell_dispatch_hit
        inc     hl
        inc     hl                      ; skip the handler word
        jr      shell_dispatch_loop
shell_dispatch_hit:
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a
        jp      (hl)

shell_do_help:
        ld      hl, shell_help_text
        call    shell_puts
        jp      shell_prompt_loop
shell_do_ver:
        ld      hl, shell_version_text
        call    shell_puts
        jp      shell_prompt_loop

shell_do_cls:
        ld      a, SYS_CONSOLE_CLEAR
        rst     0x08
        jp      shell_prompt_loop

shell_do_reset:
        ld      a, SYS_SOFT_RESET
        rst     0x08
        jp      shell_prompt_loop

; RUN file: load a CF-root Z8AP application at 1000h through SYS_APP_EXEC.
; A successful exec returns only after the application calls SYS_APP_EXIT,
; which resumes here right after the RST 08h with the Shell context intact.
shell_do_run:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jp      z, shell_missing_arg
        ; Reuse the existing two-argument splitter. A missing second token is
        ; normal for RUN and simply produces an empty application argument.
        call    shell_split_two_args
        jr      c, shell_run_no_tail
        ld      a, 1
        ld      (shell_run_tail), a
        jr      shell_run_have_tail
shell_run_no_tail:
        xor     a
        ld      (shell_run_tail), a
shell_run_have_tail:
        ld      hl, (shell_args_ptr)
        ld      de, shell_ext_sh
        call    shell_has_extension
        jp      z, shell_batch_start
        ld      hl, (shell_args_ptr)
        ld      de, shell_ext_ze
        call    shell_has_extension
        jr      nz, shell_run_bad_extension
        ld      bc, 0
        ld      a, (shell_run_tail)
        or      a
        jr      z, shell_run_execute
        ld      bc, (shell_arg2_ptr)
shell_run_execute:
        ld      hl, (shell_args_ptr)
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_APP_EXEC
        rst     0x08
        jr      c, shell_run_error
        jp      shell_prompt_loop
shell_run_bad_extension:
        ld      hl, shell_run_kind_text
        call    shell_puts
        jp      shell_command_failed
shell_run_error:
        push    af
        ld      hl, shell_run_error_text
        call    shell_puts
        pop     af
        call    shell_hex8
        call    shell_crlf
        jp      shell_command_failed

; Compare a case-folded suffix, keeping argument pointers in RAM.
shell_has_extension:
        push    de
        ld      de, shell_empty
        ld      (shell_ext_ptr), de
shell_ext_scan:
        ld      a, (hl)
        or      a
        jr      z, shell_ext_end
        cp      '.'
        jr      nz, shell_ext_step
        ld      (shell_ext_ptr), hl
shell_ext_step:
        inc     hl
        jr      shell_ext_scan
shell_ext_end:
        pop     de
        ld      hl, (shell_ext_ptr)
        jp      shell_streq

shell_command_failed:
        ld      a, (shell_batch_active)
        or      a
        jp      z, shell_prompt_loop
        ld      hl, shell_batch_error_text
        call    shell_puts
        ld      hl, shell_batch_path
        call    shell_puts
        ld      a, ':'
        call    shell_putc
        ld      hl, shell_batch_line
        call    shell_hex_word_le
        call    shell_crlf
        call    shell_batch_restore_cwd
        jp      shell_prompt_loop

shell_batch_start:
        ld      a, (shell_batch_active)
        or      a
        jp      nz, shell_batch_nested
        ld      a, (shell_run_tail)
        or      a
        jp      nz, shell_missing_arg
        ld      hl, (shell_args_ptr)
        ld      de, shell_batch_path
shell_batch_copy_path:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        or      a
        jr      nz, shell_batch_copy_path
        ld      hl, shell_batch_path
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_OPEN_READ
        rst     0x08
        jp      c, shell_fs_error
        ld      hl, 0
        ld      (shell_batch_size), hl
shell_batch_read:
        ld      hl, (shell_batch_size)
        ld      de, shell_batch_buffer
        add     hl, de
        push    hl
        ld      hl, 1024
        ld      de, (shell_batch_size)
        or      a
        sbc     hl, de
        ld      b, h
        ld      c, l
        pop     hl
        ld      a, SYS_FS_READ
        rst     0x08
        jr      c, shell_batch_read_failed
        ld      a, h
        or      l
        jr      z, shell_batch_loaded
        ld      de, (shell_batch_size)
        add     hl, de
        ld      (shell_batch_size), hl
        ld      de, 1024
        or      a
        sbc     hl, de
        jr      c, shell_batch_read
        ; At capacity probe one byte into the line buffer, never overflow.
        ld      hl, shell_line_buffer
        ld      bc, 1
        ld      a, SYS_FS_READ
        rst     0x08
        jr      c, shell_batch_read_failed
        ld      a, h
        or      l
        jr      z, shell_batch_loaded
        ld      a, ERR_FS_TOO_LARGE
        jr      shell_batch_read_failed
shell_batch_loaded:
        ld      a, SYS_FS_CLOSE
        rst     0x08
        jp      c, shell_fs_error
        ld      hl, (shell_cwd_cluster)
        ld      (shell_batch_cwd), hl
        ld      hl, shell_cwd_path
        ld      de, shell_batch_cwd_path
        ld      bc, 64
        ldir
        xor     a
        ld      hl, 0
        ld      (shell_batch_pos), hl
        ld      (shell_batch_line), hl
        inc     a
        ld      (shell_batch_active), a
        jp      shell_prompt_loop
shell_batch_read_failed:
        push    af
        ld      a, SYS_FS_CLOSE
        rst     0x08
        pop     af
        jp      shell_fs_error
shell_batch_nested:
        ld      hl, shell_batch_nested_text
        call    shell_puts
        jp      shell_command_failed

shell_batch_next:
        ld      hl, (shell_batch_pos)
        ld      de, (shell_batch_size)
        or      a
        sbc     hl, de
        jp      nc, shell_batch_done
        ld      hl, (shell_batch_line)
        inc     hl
        ld      (shell_batch_line), hl
        ld      de, shell_line_buffer
        ld      b, 0
shell_batch_char:
        push    bc
        push    de
        ld      hl, (shell_batch_pos)
        ld      de, (shell_batch_size)
        or      a
        sbc     hl, de
        pop     de
        pop     bc
        jr      nc, shell_batch_line_end
        ld      hl, (shell_batch_pos)
        push    de
        ld      de, shell_batch_buffer
        add     hl, de
        pop     de
        ld      a, (hl)
        ld      hl, (shell_batch_pos)
        inc     hl
        ld      (shell_batch_pos), hl
        cp      10
        jr      z, shell_batch_line_end
        cp      13
        jr      z, shell_batch_char
        cp      9
        jr      nz, shell_batch_not_tab
        ld      a, ' '
shell_batch_not_tab:
        cp      32
        jr      c, shell_batch_invalid
        cp      127
        jr      nc, shell_batch_invalid
        ld      c, a
        ld      a, b
        cp      63
        jr      nc, shell_batch_invalid
        ld      a, c
        ld      (de), a
        inc     de
        inc     b
        jr      shell_batch_char
shell_batch_line_end:
        xor     a
        ld      (de), a
        ld      hl, shell_line_buffer
shell_batch_leading:
        ld      a, (hl)
        cp      ' '
        jr      nz, shell_batch_comment
        inc     hl
        jr      shell_batch_leading
shell_batch_comment:
        or      a
        jp      z, shell_batch_next
        cp      '#'
        jp      z, shell_batch_next
        cp      ';'
        jp      z, shell_batch_next
        ; Remove leading whitespace before normal command parsing.
        ld      de, shell_line_buffer
shell_batch_trim:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        or      a
        jr      nz, shell_batch_trim
        ld      hl, shell_line_buffer
        call    shell_puts
        call    shell_crlf
        jp      shell_execute_line
shell_batch_invalid:
        ld      hl, shell_batch_invalid_text
        call    shell_puts
        jp      shell_command_failed
shell_batch_done:
        call    shell_batch_restore_cwd
        ld      hl, shell_batch_done_text
        call    shell_puts
        jp      shell_prompt_loop
shell_batch_restore_cwd:
        xor     a
        ld      (shell_batch_active), a
        ld      hl, (shell_batch_cwd)
        ld      (shell_cwd_cluster), hl
        ld      hl, shell_batch_cwd_path
        ld      de, shell_cwd_path
        ld      bc, 64
        ldir
        ret

; The prompt is the working directory with Linux-style separators and no
; drive prefix; the FAT16 layer accepts '/' and 0x5C interchangeably, so the
; displayed path is always directly usable as input.
shell_print_prompt:
        ld      hl, shell_cwd_path
        call    shell_puts
        ld      a, '>'
        call    shell_putc
        ld      a, ' '
        jp      shell_putc

shell_parse_command:
        ld      hl, shell_line_buffer
shell_parse_scan:
        ld      a, (hl)
        or      a
        jr      z, shell_parse_no_args
        cp      ' '
        jr      z, shell_parse_split
        inc     hl
        jr      shell_parse_scan
shell_parse_split:
        xor     a
        ld      (hl), a
        inc     hl
shell_parse_skip_spaces:
        ld      a, (hl)
        cp      ' '
        jr      nz, shell_parse_store
        inc     hl
        jr      shell_parse_skip_spaces
shell_parse_no_args:
shell_parse_store:
        ld      (shell_args_ptr), hl
        ret

shell_do_pwd:
        ld      hl, shell_cwd_path
        call    shell_puts
        call    shell_crlf
        jp      shell_prompt_loop


shell_do_dir:
        ld      hl, (shell_args_ptr)
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_OPENDIR
        rst     0x08
        jp      c, shell_fs_error
        xor     a
        ld      (shell_dir_lines), a
shell_dir_loop:
        ld      hl, shell_dirent
        ld      a, SYS_FS_READDIR
        rst     0x08
        jr      nc, shell_dir_entry
        cp      ERR_FS_EOF
        jp      z, shell_prompt_loop
        jp      shell_fs_error
shell_dir_entry:
        call    shell_print_dirent
        ld      a, (shell_dir_lines)
        inc     a
        ld      (shell_dir_lines), a
        cp      28
        call    z, shell_dir_pause
        jr      shell_dir_loop

shell_do_cd:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jp      z, shell_missing_arg
        ; Resolve root directly: the FAT path parser expects a component and
        ; the old CD / command failed with NAME_INVALID.
        cp      '/'
        jr      nz, shell_cd_resolve
        inc     hl
        ld      a, (hl)
        or      a
        jr      nz, shell_cd_resolve
        ld      hl, 0
        jr      shell_cd_resolved
shell_cd_resolve:
        ld      hl, (shell_args_ptr)
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_RESOLVE_DIR
        rst     0x08
        jp      c, shell_fs_error
shell_cd_resolved:
        ld      (shell_cwd_cluster), hl
        call    shell_update_cwd_path
        jp      shell_prompt_loop


shell_do_copy:
        call    shell_split_two_args
        jp      c, shell_missing_arg
        ld      hl, (shell_args_ptr)
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_OPEN_READ
        rst     0x08
        jp      c, shell_fs_error
        ld      hl, (shell_arg2_ptr)
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_CREATE_WRITE
        rst     0x08
        jr      c, shell_copy_create_error
shell_copy_loop:
        ld      hl, shell_io_buffer
        ld      bc, 512
        ld      a, SYS_FS_READ
        rst     0x08
        jr      c, shell_copy_read_error
        ld      a, h
        or      l
        jr      z, shell_copy_finish
        ld      b, h
        ld      c, l
        ld      hl, shell_io_buffer
        ld      a, SYS_FS_WRITE
        rst     0x08
        jr      c, shell_copy_write_error
        jr      shell_copy_loop
shell_copy_finish:
        ld      a, SYS_FS_CLOSE
        rst     0x08
        ld      a, SYS_FS_CLOSE_WRITE
        rst     0x08
        jp      c, shell_fs_error
        jp      shell_prompt_loop
shell_copy_create_error:
        push    af
        ld      a, SYS_FS_CLOSE
        rst     0x08
        pop     af
        jp      shell_fs_error
shell_copy_read_error:
        push    af
        ld      a, SYS_FS_CLOSE
        rst     0x08
        ld      a, SYS_FS_ABORT_WRITE
        rst     0x08
        pop     af
        jp      shell_fs_error
shell_copy_write_error:
        push    af
        ld      a, SYS_FS_ABORT_WRITE
        rst     0x08
        ld      a, SYS_FS_CLOSE
        rst     0x08
        pop     af
        jp      shell_fs_error

shell_do_del:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jp      z, shell_missing_arg
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_DELETE
        rst     0x08
        jr      nc, shell_del_done
        cp      ERR_FS_NOT_FOUND
        jp      nz, shell_fs_error
shell_del_done:
        jp      shell_prompt_loop

shell_do_ren:
        call    shell_split_two_args
        jp      c, shell_missing_arg
        ld      hl, (shell_args_ptr)
        ld      de, (shell_arg2_ptr)
        ld      bc, (shell_cwd_cluster)
        ld      a, SYS_FS_RENAME
        rst     0x08
        jp      c, shell_fs_error
        jp      shell_prompt_loop

shell_do_md:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jp      z, shell_missing_arg
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_MKDIR
        rst     0x08
        jp      c, shell_fs_error
        jp      shell_prompt_loop

shell_do_rd:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jp      z, shell_missing_arg
        ld      de, (shell_cwd_cluster)
        ld      a, SYS_FS_RMDIR
        rst     0x08
        jp      c, shell_fs_error
        jp      shell_prompt_loop

shell_split_two_args:
        ld      hl, (shell_args_ptr)
        ld      a, (hl)
        or      a
        jr      z, shell_split_fail
shell_split_find_space:
        ld      a, (hl)
        or      a
        jr      z, shell_split_fail
        cp      ' '
        jr      z, shell_split_cut
        inc     hl
        jr      shell_split_find_space
shell_split_cut:
        xor     a
        ld      (hl), a
        inc     hl
shell_split_skip:
        ld      a, (hl)
        cp      ' '
        jr      nz, shell_split_ready
        inc     hl
        jr      shell_split_skip
shell_split_ready:
        or      a
        jr      z, shell_split_fail
        ld      (shell_arg2_ptr), hl
        xor     a
        ret
shell_split_fail:
        scf
        ret

shell_missing_arg:
        ld      hl, shell_missing_arg_text
        call    shell_puts
        jp      shell_command_failed
shell_fs_error:
        push    af
        ld      hl, shell_error_text
        call    shell_puts
        pop     af
        call    shell_hex8
        call    shell_crlf
        jp      shell_command_failed

; Blocking line editor. VGA and serial use the same ordinary character echo;
; no CP437 block cursor is painted into the GPU character cell. This keeps
; serial control sequences from becoming a visible "u"-like glyph on VGA.
shell_readline:
        xor     a
        ld      (shell_line_length), a
shell_readline_loop:
        call    shell_getc
        cp      13
        jr      z, shell_line_enter
        cp      8
        jr      z, shell_line_backspace
        cp      0x20
        jr      c, shell_readline_loop
        cp      0x7F
        jr      nc, shell_readline_loop
        ld      c, a
        ld      a, (shell_line_length)
        cp      63
        jr      nc, shell_readline_loop
        ld      e, a
        ld      d, 0
        ld      hl, shell_line_buffer
        add     hl, de
        ld      a, c
        ld      (hl), a
        call    shell_rl_echo
        ld      a, (shell_line_length)
        inc     a
        ld      (shell_line_length), a
        jr      shell_readline_loop

; A = ordinary input character; Shell putc preserves BC/DE/HL internally.
shell_rl_echo:
        jp      shell_putc

shell_line_backspace:
        ld      a, (shell_line_length)
        or      a
        jr      z, shell_readline_loop
        dec     a
        ld      (shell_line_length), a
        ld      hl, shell_erase_char
        call    shell_puts
        jr      shell_readline_loop

shell_line_enter:
        ld      a, (shell_line_length)
        ld      e, a
        ld      d, 0
        ld      hl, shell_line_buffer
        add     hl, de
        ld      (hl), 0
        call    shell_crlf
        ret

; Z flag means equal. User input is folded to uppercase.
shell_streq:
        ld      a, (hl)
        cp      'a'
        jr      c, shell_streq_folded
        cp      'z' + 1
        jr      nc, shell_streq_folded
        sub     'a' - 'A'
shell_streq_folded:
        ld      b, a
        ld      a, (de)
        cp      b
        ret     nz
        or      a
        ret     z
        inc     de
        inc     hl
        jr      shell_streq

shell_print_dirent:
        ld      hl, shell_dirent
        ld      b, 8
shell_dir_base_loop:
        ld      a, (hl)
        inc     hl
        cp      ' '
        call    nz, shell_putc
        djnz    shell_dir_base_loop
        ld      a, (shell_dirent + 8)
        cp      ' '
        jr      z, shell_dir_after_name
        ld      a, '.'
        call    shell_putc
        ld      hl, shell_dirent + 8
        ld      b, 3
shell_dir_ext_loop:
        ld      a, (hl)
        inc     hl
        cp      ' '
        call    nz, shell_putc
        djnz    shell_dir_ext_loop
shell_dir_after_name:
        ld      a, (shell_dirent + 11)
        bit     4, a
        jr      z, shell_dir_file
        ld      hl, shell_dir_mark
        call    shell_puts
        jp      shell_crlf
shell_dir_file:
        ld      hl, shell_dir_size_text
        call    shell_puts
        ld      hl, shell_dirent + 28
        call    shell_hex_dword_le
        jp      shell_crlf

; Every 28 listed entries pause until Space so long directories stay readable.
shell_dir_pause:
        xor     a
        ld      (shell_dir_lines), a
        ld      hl, shell_dir_pause_text
        call    shell_puts
        call    shell_crlf
shell_dir_pause_wait:
        call    shell_getc
        cp      ' '
        jr      nz, shell_dir_pause_wait
        jp      shell_crlf

shell_update_cwd_path:
        ld      hl, (shell_args_ptr)
        ld      (shell_path_scan_ptr), hl
        ld      a, (hl)
        cp      '/'
        jr      z, shell_cwd_reset_root
        cp      0x5C
        jr      nz, shell_cwd_component_loop
shell_cwd_reset_root:
        ld      hl, shell_cwd_path
        ld      (hl), '/'
        inc     hl
        ld      (hl), 0

shell_cwd_component_loop:
        ld      hl, (shell_path_scan_ptr)
shell_cwd_skip_separators:
        ld      a, (hl)
        cp      '/'
        jr      z, shell_cwd_skip_one
        cp      0x5C
        jr      nz, shell_cwd_component_start
shell_cwd_skip_one:
        inc     hl
        jr      shell_cwd_skip_separators
shell_cwd_component_start:
        ld      (shell_path_scan_ptr), hl
        or      a
        ret     z
        ld      (shell_component_ptr), hl
        ld      b, 0
shell_cwd_component_scan:
        ld      a, (hl)
        or      a
        jr      z, shell_cwd_component_ready
        cp      '/'
        jr      z, shell_cwd_component_ready
        cp      0x5C
        jr      z, shell_cwd_component_ready
        inc     hl
        inc     b
        jr      shell_cwd_component_scan
shell_cwd_component_ready:
        ld      (shell_path_scan_ptr), hl
        ld      a, b
        ld      (shell_component_len), a
        cp      1
        jr      nz, shell_cwd_check_dotdot
        ld      hl, (shell_component_ptr)
        ld      a, (hl)
        cp      '.'
        jr      z, shell_cwd_component_loop
shell_cwd_check_dotdot:
        ld      a, (shell_component_len)
        cp      2
        jr      nz, shell_cwd_append_component
        ld      hl, (shell_component_ptr)
        ld      a, (hl)
        cp      '.'
        jr      nz, shell_cwd_append_component
        inc     hl
        ld      a, (hl)
        cp      '.'
        jr      nz, shell_cwd_append_component
        call    shell_cwd_pop_component
        jp      shell_cwd_component_loop

shell_cwd_append_component:
        ld      hl, shell_cwd_path
        ld      b, 0
shell_cwd_find_end:
        ld      a, (hl)
        or      a
        jr      z, shell_cwd_append_at_end
        inc     hl
        inc     b
        jr      shell_cwd_find_end
shell_cwd_append_at_end:
        ld      a, b
        cp      1
        jr      z, shell_cwd_append_copy
        cp      63
        jr      nc, shell_cwd_component_loop
        ld      (hl), '/'
        inc     hl
        inc     b
shell_cwd_append_copy:
        ld      de, (shell_component_ptr)
        ld      a, (shell_component_len)
        ld      c, a
shell_cwd_copy_component:
        ld      a, c
        or      a
        jr      z, shell_cwd_terminate
        ld      a, b
        cp      63
        jr      nc, shell_cwd_terminate
        ld      a, (de)
        ld      (hl), a
        inc     hl
        inc     de
        inc     b
        dec     c
        jr      shell_cwd_copy_component
shell_cwd_terminate:
        xor     a
        ld      (hl), a
        jp      shell_cwd_component_loop

shell_cwd_pop_component:
        ld      hl, shell_cwd_path
shell_cwd_pop_find_end:
        ld      a, (hl)
        or      a
        jr      z, shell_cwd_pop_at_end
        inc     hl
        jr      shell_cwd_pop_find_end
shell_cwd_pop_at_end:
        dec     hl
        ld      de, shell_cwd_path
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        ret     z                       ; already at root
shell_cwd_pop_scan_sep:
        ld      a, (hl)
        cp      '/'
        jr      z, shell_cwd_pop_cut
        dec     hl
        jr      shell_cwd_pop_scan_sep
shell_cwd_pop_cut:
        ld      de, shell_cwd_path
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      z, shell_cwd_pop_root
        xor     a
        ld      (hl), a
        ret
shell_cwd_pop_root:
        inc     hl
        xor     a
        ld      (hl), a
        ret

shell_putc:
        push    bc
        push    hl
        push    de
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        pop     de
        pop     hl
        pop     bc
        ret
shell_puts:
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ret
shell_getc:
        ld      a, SYS_CONSOLE_GETC
        rst     0x08
        ld      a, l
        ret
shell_crlf:
        ld      a, 13
        call    shell_putc
        ld      a, 10
        jp      shell_putc

shell_hex8:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    shell_hex_nibble
        pop     af
        and     0x0F
shell_hex_nibble:
        and     0x0F
        cp      10
        jr      c, shell_hex_digit
        add     a, 'A' - 10
        jp      shell_putc
shell_hex_digit:
        add     a, '0'
        jp      shell_putc

shell_hex_word_le:
        push    de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      a, d
        call    shell_hex8
        ld      a, e
        call    shell_hex8
        pop     de
        ret
shell_hex_dword_le:
        push    hl
        push    bc
        ld      bc, 3
        add     hl, bc
        ld      b, 4
shell_hex_dword_loop:
        ld      a, (hl)
        call    shell_hex8
        dec     hl
        djnz    shell_hex_dword_loop
        pop     bc
        pop     hl
        ret

; Command dispatch table: name pointer, handler address; zero name ends it.
shell_cmd_table:
        defw    command_help, shell_do_help
        defw    command_ver, shell_do_ver
        defw    command_lsdir, shell_do_dir
        defw    command_cd, shell_do_cd
        defw    command_pwd, shell_do_pwd
        defw    command_copy, shell_do_copy
        defw    command_del, shell_do_del
        defw    command_ren, shell_do_ren
        defw    command_md, shell_do_md
        defw    command_rd, shell_do_rd
        defw    command_cls, shell_do_cls
        defw    command_reset, shell_do_reset
        defw    command_run, shell_do_run
        defw    0

command_help:           defm "HELP"
                        defb 0
command_ver:            defm "VER"
                        defb 0
command_lsdir:          defm "LSDIR"
                        defb 0
command_cd:             defm "CD"
                        defb 0
command_pwd:            defm "PWD"
                        defb 0
command_copy:           defm "COPY"
                        defb 0
command_del:            defm "DEL"
                        defb 0
command_ren:            defm "REN"
                        defb 0
command_md:             defm "MD"
                        defb 0
command_rd:             defm "RD"
                        defb 0
command_cls:            defm "CLS"
                        defb 0
command_reset:          defm "RESET"
                        defb 0
command_run:            defm "RUN"
                        defb 0

shell_banner:
        defb    13, 10
        defm    "Z80 SHELL 1.3"
        defb    13, 10, 0
shell_erase_char:
        defb    27, '[', 'D', ' ', 27, '[', 'D', 0
shell_unknown:
        defm    "Bad command"
        defb    13, 10, 0
shell_help_text:
        defm    "HELP VER CLS RESET"
        defb    13, 10
        defm    "LSDIR"
        defb    13, 10
        defm    "CD / PWD"
        defb    13, 10
        defm    "COPY/REN/MD/RD/DEL"
        defb    13, 10
        defm    "RUN .ZE [a] / .SH"
        defb    13, 10
        defm    "SH:1KiB,63/line"
        defb    13, 10, 0
shell_version_text:
        defm    "Z80 Shell 1.3 + ZE/SH"
        defb    13, 10, 0
shell_dir_mark:
        defm    "  <DIR>"
        defb    0
shell_dir_size_text:
        defm    "  size="
        defb    0
shell_dir_pause_text:
        defm    "Press Space to Continue"
        defb    0
shell_error_text:
        defm    "FS error "
        defb    0
shell_missing_arg_text:
        defm    "Need argument"
        defb    13, 10, 0
shell_run_error_text:
        defm    "RUN error "
        defb    0
shell_empty:             defb 0
shell_ext_sh:            defm ".SH"
                         defb 0
shell_ext_ze:            defm ".ZE"
                         defb 0
shell_run_kind_text:     defm "RUN needs .ZE or .SH"
                         defb 13, 10, 0
shell_batch_nested_text: defm "Nested SH rejected"
                         defb 13, 10, 0
shell_batch_invalid_text:defm "Invalid SH line"
                         defb 13, 10, 0
shell_batch_error_text:  defm "SH stopped: "
                         defb 0
shell_batch_done_text:   defm "SH done"
                         defb 13, 10, 0
shell_run_tail:          defb 0
shell_dir_lines:         defb 0
shell_ext_ptr:           defw 0
shell_batch_active:      defb 0
shell_batch_size:        defw 0
shell_batch_pos:         defw 0
shell_batch_line:        defw 0
shell_batch_path:        defs 64, 0
shell_batch_cwd:         defw 0
shell_batch_cwd_path:    defs 64, 0
shell_batch_buffer:      defs 1024, 0
shell_line_length:      defb 0
shell_line_buffer:      defs 64, 0
shell_args_ptr:         defw 0
shell_arg2_ptr:         defw 0
shell_cwd_cluster:      defw 0
shell_path_scan_ptr:    defw 0
shell_component_ptr:    defw 0
shell_component_len:    defb 0
shell_cwd_path:         defb '/', 0
                        defs 62, 0
shell_dirent:           defs FS_DIRENT_SIZE, 0
shell_io_buffer:        defs 512, 0

shell_image_end:
        if shell_image_end > SHELL_END
        defw 1 / 0                       ; fail assembly if image exceeds 0FFFh
        endif
