; 8.3 component normalization and multi-level path resolution.

fat16_path_skip_separators:
        ld      a, (hl)
        cp      '/'
        jr      z, fat16_path_skip_one
        cp      0x5C
        ret     nz
fat16_path_skip_one:
        inc     hl
        jr      fat16_path_skip_separators

; HL points at a component. Produces padded uppercase FS_NAME_83, stores the
; next component pointer, and sets FS_PATH_HAS_MORE.
fat16_normalize_component:
        ld      (FS_PATH_PTR), hl
        ld      de, FS_NAME_83
        ld      b, 11
        ld      a, ' '
fat16_name_clear:
        ld      (de), a
        inc     de
        djnz    fat16_name_clear
        ld      hl, (FS_PATH_PTR)
        ld      a, (hl)
        cp      '.'
        jr      nz, fat16_name_regular
        inc     hl
        ld      a, (hl)
        or      a
        jr      z, fat16_name_dot
        cp      '/'
        jr      z, fat16_name_dot
        cp      0x5C
        jr      z, fat16_name_dot
        cp      '.'
        jp      nz, fat16_name_invalid
        inc     hl
        ld      a, (hl)
        or      a
        jr      z, fat16_name_dotdot
        cp      '/'
        jr      z, fat16_name_dotdot
        cp      0x5C
        jp      nz, fat16_name_invalid
fat16_name_dotdot:
        ld      a, '.'
        ld      (FS_NAME_83), a
        ld      (FS_NAME_83 + 1), a
        jr      fat16_name_finish
fat16_name_dot:
        ld      a, '.'
        ld      (FS_NAME_83), a
        jr      fat16_name_finish

fat16_name_regular:
        ld      de, FS_NAME_83
        ld      b, 0                    ; base count
fat16_name_base_loop:
        ld      a, (hl)
        or      a
        jr      z, fat16_name_base_done
        cp      '/'
        jr      z, fat16_name_base_done
        cp      0x5C
        jr      z, fat16_name_base_done
        cp      '.'
        jr      z, fat16_name_extension_start
        call    fat16_name_validate_char
        ret     c
        ld      c, a
        ld      a, b
        cp      8
        jp      nc, fat16_name_invalid
        ld      a, c
        ld      (de), a
        inc     de
        inc     hl
        inc     b
        jr      fat16_name_base_loop
fat16_name_base_done:
        ld      a, b
        or      a
        jp      z, fat16_name_invalid
        jr      fat16_name_finish
fat16_name_extension_start:
        ld      a, b
        or      a
        jp      z, fat16_name_invalid
        inc     hl
        ld      de, FS_NAME_83 + 8
        ld      b, 0
fat16_name_ext_loop:
        ld      a, (hl)
        or      a
        jr      z, fat16_name_ext_done
        cp      '/'
        jr      z, fat16_name_ext_done
        cp      0x5C
        jr      z, fat16_name_ext_done
        cp      '.'
        jr      z, fat16_name_invalid
        call    fat16_name_validate_char
        ret     c
        ld      c, a
        ld      a, b
        cp      3
        jr      nc, fat16_name_invalid
        ld      a, c
        ld      (de), a
        inc     de
        inc     hl
        inc     b
        jr      fat16_name_ext_loop
fat16_name_ext_done:
        ld      a, b
        or      a
        jr      z, fat16_name_invalid
fat16_name_finish:
        call    fat16_path_skip_separators
        ld      (FS_PATH_PTR), hl
        ld      a, (hl)
        or      a
        jr      z, fat16_name_no_more
        ld      a, 1
        ld      (FS_PATH_HAS_MORE), a
        xor     a
        ret
fat16_name_no_more:
        xor     a
        ld      (FS_PATH_HAS_MORE), a
        ret

fat16_name_validate_char:
        cp      0x21
        jr      c, fat16_name_invalid
        cp      0x7F
        jr      nc, fat16_name_invalid
        cp      ':'
        jr      z, fat16_name_invalid
        cp      0x22
        jr      z, fat16_name_invalid
        cp      '*'
        jr      z, fat16_name_invalid
        cp      '+'
        jr      z, fat16_name_invalid
        cp      ','
        jr      z, fat16_name_invalid
        cp      ';'
        jr      z, fat16_name_invalid
        cp      '<'
        jr      z, fat16_name_invalid
        cp      '='
        jr      z, fat16_name_invalid
        cp      '>'
        jr      z, fat16_name_invalid
        cp      '?'
        jr      z, fat16_name_invalid
        cp      '['
        jr      z, fat16_name_invalid
        cp      ']'
        jr      z, fat16_name_invalid
        cp      '|'
        jr      z, fat16_name_invalid
        cp      'a'
        jr      c, fat16_name_char_ready
        cp      'z' + 1
        jr      nc, fat16_name_char_ready
        sub     'a' - 'A'
fat16_name_char_ready:
        or      a
        ret
fat16_name_invalid:
        ld      a, ERR_FS_NAME_INVALID
        scf
        ret

; HL=path, DE=start cluster (0000=root). Returns FS_ENTRY_BUFFER for the final
; component and preserves its parent cluster in FS_PATH_CLUSTER.
fat16_resolve_entry:
        ld      (FS_PATH_CLUSTER), de
        ld      a, (hl)
        cp      '/'
        jr      z, fat16_resolve_absolute
        cp      0x5C
        jr      nz, fat16_resolve_loop
fat16_resolve_absolute:
        ld      de, 0
        ld      (FS_PATH_CLUSTER), de
        call    fat16_path_skip_separators
fat16_resolve_loop:
        ld      a, (hl)
        or      a
        jr      z, fat16_resolve_empty
        call    fat16_normalize_component
        ret     c
        ld      a, (FS_NAME_83)
        cp      '.'
        jr      nz, fat16_resolve_normal
        ld      a, (FS_NAME_83 + 1)
        cp      '.'
        jr      z, fat16_resolve_dotdot
        ld      a, (FS_PATH_HAS_MORE)
        or      a
        jr      z, fat16_resolve_current_marker
        ld      hl, (FS_PATH_PTR)
        jr      fat16_resolve_loop
fat16_resolve_dotdot:
        ld      de, (FS_PATH_CLUSTER)
        ld      a, d
        or      e
        jr      z, fat16_resolve_dotdot_done
        ld      hl, FS_NAME_83
        call    fat16_find_in_dir
        ret     c
        call    fat16_entry_cluster
        ld      (FS_PATH_CLUSTER), hl
fat16_resolve_dotdot_done:
        ld      a, (FS_PATH_HAS_MORE)
        or      a
        jr      z, fat16_resolve_current_marker
        ld      hl, (FS_PATH_PTR)
        jr      fat16_resolve_loop
fat16_resolve_normal:
        ld      de, (FS_PATH_CLUSTER)
        ld      hl, FS_NAME_83
        call    fat16_find_in_dir
        ret     c
        ld      a, (FS_PATH_HAS_MORE)
        or      a
        ret     z
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jp      z, fat16_resolve_not_dir
        call    fat16_entry_cluster
        ld      (FS_PATH_CLUSTER), hl
        ld      hl, (FS_PATH_PTR)
        jr      fat16_resolve_loop
fat16_resolve_not_dir:
        ld      a, ERR_FS_NOT_DIR
        scf
        ret
fat16_resolve_empty:
        ld      a, ERR_FS_NAME_INVALID
        scf
        ret
fat16_resolve_current_marker:
        ld      a, 0x10
        ld      (FS_ENTRY_BUFFER + 11), a
        ld      hl, (FS_PATH_CLUSTER)
        ld      (FS_ENTRY_BUFFER + 26), hl
        xor     a
        ret

fat16_entry_cluster:
        ld      hl, (FS_ENTRY_BUFFER + 26)
        ret

; HL=path, DE=start cluster. Return HL=parent directory cluster and leave the
; normalized final short name in FS_NAME_83. The final component may not be
; empty, ".", or "..".
fat16_resolve_parent:
        ld      (FS_PATH_CLUSTER), de
        ld      a, (hl)
        cp      '/'
        jr      z, fat16_parent_absolute
        cp      0x5C
        jr      nz, fat16_parent_loop
fat16_parent_absolute:
        ld      de, 0
        ld      (FS_PATH_CLUSTER), de
        call    fat16_path_skip_separators
fat16_parent_loop:
        ld      a, (hl)
        or      a
        jr      z, fat16_parent_invalid
        call    fat16_normalize_component
        ret     c
        ld      a, (FS_PATH_HAS_MORE)
        or      a
        jr      z, fat16_parent_final
        ld      a, (FS_NAME_83)
        cp      '.'
        jr      nz, fat16_parent_descend
        ld      a, (FS_NAME_83 + 1)
        cp      '.'
        jr      z, fat16_parent_up
        ld      hl, (FS_PATH_PTR)
        jr      fat16_parent_loop
fat16_parent_up:
        ld      de, (FS_PATH_CLUSTER)
        ld      a, d
        or      e
        jr      z, fat16_parent_next
        ld      hl, FS_NAME_83
        call    fat16_find_in_dir
        ret     c
        call    fat16_entry_cluster
        ld      (FS_PATH_CLUSTER), hl
fat16_parent_next:
        ld      hl, (FS_PATH_PTR)
        jr      fat16_parent_loop
fat16_parent_descend:
        ld      de, (FS_PATH_CLUSTER)
        ld      hl, FS_NAME_83
        call    fat16_find_in_dir
        ret     c
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jp      z, fat16_resolve_not_dir
        call    fat16_entry_cluster
        ld      (FS_PATH_CLUSTER), hl
        ld      hl, (FS_PATH_PTR)
        jr      fat16_parent_loop
fat16_parent_final:
        ld      a, (FS_NAME_83)
        cp      '.'
        jr      nz, fat16_parent_ready
        ld      a, ERR_FS_NAME_INVALID
        scf
        ret
fat16_parent_ready:
        ld      hl, (FS_PATH_CLUSTER)
        xor     a
        ret
fat16_parent_invalid:
        ld      a, ERR_FS_NAME_INVALID
        scf
        ret

; Resolve a directory path. Empty path and root separators are valid.
fat16_resolve_dir:
        ld      a, (hl)
        or      a
        jr      z, fat16_resolve_dir_start
        push    hl
        call    fat16_path_skip_separators
        ld      a, (hl)
        pop     hl
        jr      z, fat16_resolve_dir_root
        call    fat16_resolve_entry
        ret     c
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jp      z, fat16_resolve_not_dir
        call    fat16_entry_cluster
        xor     a
        ret
fat16_resolve_dir_start:
        ex      de, hl
        xor     a
        ret
fat16_resolve_dir_root:
        ld      hl, 0
        xor     a
        ret
