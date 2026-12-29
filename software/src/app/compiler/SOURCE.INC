; Single-read-handle source manager. Frames hold a 63-character canonical
; path, 32-bit CONSUMED offset, physical line and CRLF state. Parent input
; is reopened and sequentially replayed; no kernel-private handle copying.
asm_source_open_root:
        ld      hl, (ns_input_path)
        ld      de, asm_source_path
        ld      b, 64
asm_root_path_copy:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        or      a
        jr      z, asm_root_path_done
        djnz    asm_root_path_copy
        jp      asm_path_error
asm_root_path_done:
        ld      hl, asm_source_frames
        ld      (asm_source_frame), hl
        xor     a
        ld      (asm_source_depth), a
        call    asm_save_frame_path
        call    asm_reset_frame_position
        ld      hl, asm_source_path
        ld      (ns_input_path), hl
        jp      ns_open_input

asm_save_frame_path:
        ld      de, (asm_source_frame)
        ld      hl, asm_source_path
        ld      bc, 64
        ldir
        ret
asm_reset_frame_position:
        ld      hl, (asm_source_frame)
        ld      de, 64
        add     hl, de
        ld      b, 8
        xor     a
asm_reset_position_byte:
        ld      (hl), a
        inc     hl
        djnz    asm_reset_position_byte
        ret

asm_source_byte:
        call    ns_read_byte
        ret     c
        push    af
        ld      hl, (asm_source_frame)
        ld      de, 64
        add     hl, de
        ld      b, 4
asm_source_position_inc:
        inc     (hl)
        jr      nz, asm_source_position_done
        inc     hl
        djnz    asm_source_position_inc
        pop     af
        ld      a, NA_ERR_SIZE
        scf
        ret
asm_source_position_done:
        pop     af
        or      a
        ret

asm_read_source_line:
        call    nf_read_line
        ret     nc
        or      a
        jr      nz, asm_read_source_error
        ld      a, (asm_source_depth)
        or      a
        jr      z, asm_root_eof
        call    ns_close_input
        ret     c
        ld      hl, (asm_source_frame)
        ld      de, ASM_FRAME_BYTES
        or      a
        sbc     hl, de
        ld      (asm_source_frame), hl
        ld      a, (asm_source_depth)
        dec     a
        ld      (asm_source_depth), a
        ld      de, asm_source_path
        ld      bc, 64
        ldir
        ld      de, asm_replay_remaining
        ld      bc, 4
        ldir
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      (nf_line_number), de
        ld      a, (hl)
        ld      (nf_skip_lf), a
        call    ns_open_input
        ret     c
asm_parent_replay:
        ld      hl, (asm_replay_remaining)
        ld      de, (asm_replay_remaining + 2)
        ld      a, h
        or      l
        or      d
        or      e
        jr      z, asm_read_source_line
        ; Replay complete blocks directly through the public read service.
        ld      bc, 512
        ld      a, d
        or      e
        jr      nz, asm_replay_block
        ld      a, h
        cp      2
        jr      nc, asm_replay_block
        ld      b, h
        ld      c, l
asm_replay_block:
        ld      hl, ns_input_buffer
        ld      a, SYS_FS_READ
        rst     0x08
        ret     c
        ld      a, h
        or      l
        jp      z, asm_replay_error
        ex      de, hl
        ld      hl, (asm_replay_remaining)
        or      a
        sbc     hl, de
        ld      (asm_replay_remaining), hl
        ld      hl, (asm_replay_remaining + 2)
        ld      de, 0
        sbc     hl, de
        ld      (asm_replay_remaining + 2), hl
        jr      asm_parent_replay
asm_replay_error:
        ld      a, NA_ERR_PHASE
asm_read_source_error:
        scf
        ret
asm_root_eof:
        xor     a
        scf
        ret

asm_do_include:
        call    asm_skip_space
        cp      0x22
        jp      nz, asm_syntax
        inc     hl
        ld      de, asm_include_path
        ld      b, 63
asm_include_string:
        ld      a, (hl)
        or      a
        jp      z, asm_syntax
        cp      0x22
        jr      z, asm_include_string_end
        cp      0x5C
        jr      nz, asm_include_string_store
        ld      a, '/'
asm_include_string_store:
        ld      (de), a
        inc     de
        inc     hl
        djnz    asm_include_string
        jp      asm_path_error
asm_include_string_end:
        xor     a
        ld      (de), a
        inc     hl
        ld      (nf_cursor), hl
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_include_path)
        or      a
        jp      z, asm_syntax
        call    asm_make_child_path
        ret     c
        ld      a, (asm_source_depth)
        cp      ASM_INCLUDE_DEPTH - 1
        jp      nc, asm_include_depth_error
        ; Save parent line/CRLF state. Its consumed byte position is already
        ; tracked; ns_input_buffer may contain unconsumed read-ahead bytes.
        ld      hl, (asm_source_frame)
        ld      de, 68
        add     hl, de
        ld      de, (nf_line_number)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        inc     hl
        ld      a, (nf_skip_lf)
        ld      (hl), a
        call    ns_close_input
        ret     c
        ld      hl, (asm_source_frame)
        ld      de, ASM_FRAME_BYTES
        add     hl, de
        ld      (asm_source_frame), hl
        ld      a, (asm_source_depth)
        inc     a
        ld      (asm_source_depth), a
        ld      hl, asm_child_path
        ld      de, asm_source_path
        ld      bc, 64
        ldir
        call    asm_save_frame_path
        call    asm_reset_frame_position
        ld      hl, 0
        ld      (nf_line_number), hl
        xor     a
        ld      (nf_skip_lf), a
        jp      ns_open_input

; Relative includes search from the including file's directory. An include
; beginning with '/' is absolute. The 8.3 source exporter makes every
; INCLUDE path relative to its actual including file, including the fixed
; OS aggregator's historical root-relative child paths.
asm_make_child_path:
        ld      hl, asm_include_path
        ld      a, (hl)
        cp      '/'
        jr      z, asm_child_copy_absolute
        ld      hl, asm_source_path
        ld      de, asm_child_path
        ld      bc, 0                    ; C=count, B=last slash index+1
asm_child_parent_copy:
        ld      a, (hl)
        or      a
        jr      z, asm_child_parent_end
        ld      (de), a
        inc     de
        inc     hl
        inc     c
        cp      '/'
        jr      nz, asm_child_parent_copy
        ld      b, c
        jr      asm_child_parent_copy
asm_child_parent_end:
        ld      c, b
        ld      b, 0
        ld      hl, asm_child_path
        add     hl, bc
        ex      de, hl
        ld      hl, asm_include_path
        jr      asm_child_append
asm_child_copy_absolute:
        ld      de, asm_child_path
        ld      bc, 0
asm_child_append:
        ld      a, (hl)
        or      a
        jr      z, asm_child_path_end
        push    af
        ld      a, c
        cp      63
        jr      nc, asm_child_too_long
        pop     af
        ld      (de), a
        inc     de
        inc     hl
        inc     c
        jr      asm_child_append
asm_child_too_long:
        pop     af
        jp      asm_path_error
asm_child_path_end:
        ld      (de), a
        xor     a
        ret
asm_path_error:
        ld      a, 0x82
        scf
        ret
asm_include_depth_error:
        ld      a, 0x83
        scf
        ret
