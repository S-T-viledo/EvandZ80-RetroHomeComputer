; Directory sector iterator. Cluster 0000h denotes the fixed FAT16 root.

fat16_dir_open_cluster:
        xor     a
        ld      (FS_DIR_OPEN), a
        ld      (FS_DIR_BUFFER_VALID), a
        ld      (FS_DIR_ENTRY_INDEX), a
        ld      (FS_DIR_CLUSTER), de
        ld      a, d
        or      e
        jr      nz, fat16_dir_open_subdir
        ld      a, 1
        ld      (FS_DIR_ROOT), a
        ld      hl, FS_ROOT_DIR_LBA
        ld      de, FS_DIR_LBA
        call    copy_dword
        ld      hl, (FS_ROOT_DIR_SECTORS)
        ld      (FS_DIR_SECTORS_LEFT), hl
        jr      fat16_dir_open_ready
fat16_dir_open_subdir:
        xor     a
        ld      (FS_DIR_ROOT), a
        ld      hl, (FS_DIR_CLUSTER)
        call    fat16_cluster_to_lba
        ld      hl, FS_TEMP_LBA
        ld      de, FS_DIR_LBA
        call    copy_dword
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      l, a
        ld      h, 0
        ld      (FS_DIR_SECTORS_LEFT), hl
fat16_dir_open_ready:
        ld      a, 1
        ld      (FS_DIR_OPEN), a
        xor     a
        ret

; HL receives one raw 32-byte short entry.
fat16_dir_read:
        ld      a, (FS_DIR_OPEN)
        or      a
        jp      z, fat16_dir_not_open
        push    hl
fat16_dir_read_loop:
        ld      a, (FS_DIR_BUFFER_VALID)
        or      a
        jr      nz, fat16_dir_have_sector
        ld      hl, FS_DIR_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_dir_read_io_pop
        ld      a, 1
        ld      (FS_DIR_BUFFER_VALID), a
        xor     a
        ld      (FS_DIR_ENTRY_INDEX), a
fat16_dir_have_sector:
        ld      a, (FS_DIR_ENTRY_INDEX)
        cp      16
        jr      nc, fat16_dir_advance_sector
        inc     a
        ld      (FS_DIR_ENTRY_INDEX), a
        dec     a
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl                  ; 16-bit entry_index * 32
        ld      de, FS_SECTOR_BUFFER
        add     hl, de                  ; preserves the bit-8 sector offset
        ld      a, (hl)
        or      a
        jp      z, fat16_dir_read_eof_pop
        cp      0xE5
        jr      z, fat16_dir_read_loop
        push    hl
        ld      de, 11
        add     hl, de
        ld      a, (hl)
        pop     hl
        cp      0x0F
        jr      z, fat16_dir_read_loop
        bit     3, a
        jr      nz, fat16_dir_read_loop
        push    hl
        ld      hl, FS_DIR_LBA
        ld      de, FS_LAST_ENTRY_LBA
        call    copy_dword
        ld      a, (FS_DIR_ENTRY_INDEX)
        dec     a
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      (FS_LAST_ENTRY_OFFSET), hl
        pop     hl
        pop     de                      ; caller destination
        ld      bc, FS_DIRENT_SIZE
        ldir
        xor     a
        ret

fat16_dir_advance_sector:
        xor     a
        ld      (FS_DIR_BUFFER_VALID), a
        ld      hl, (FS_DIR_SECTORS_LEFT)
        dec     hl
        ld      (FS_DIR_SECTORS_LEFT), hl
        ld      a, h
        or      l
        jr      z, fat16_dir_cluster_done
        ld      hl, FS_DIR_LBA
        call    increment_dword
        jp      fat16_dir_read_loop
fat16_dir_cluster_done:
        ld      a, (FS_DIR_ROOT)
        or      a
        jr      nz, fat16_dir_read_eof_pop
        ld      hl, (FS_DIR_CLUSTER)
        call    fat16_next_cluster
        jr      c, fat16_dir_next_failed
        ld      (FS_DIR_CLUSTER), hl
        call    fat16_cluster_to_lba
        ld      hl, FS_TEMP_LBA
        ld      de, FS_DIR_LBA
        call    copy_dword
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      l, a
        ld      h, 0
        ld      (FS_DIR_SECTORS_LEFT), hl
        jp      fat16_dir_read_loop
fat16_dir_next_failed:
        cp      ERR_FS_EOF
        jr      z, fat16_dir_read_eof_pop
        pop     hl
        scf
        ret
fat16_dir_read_io_pop:
        pop     hl
        ld      a, ERR_FS_IO
        scf
        ret
fat16_dir_read_eof_pop:
        pop     hl
        ld      a, ERR_FS_EOF
        scf
        ret
fat16_dir_not_open:
        ld      a, ERR_FS_NOT_OPEN
        scf
        ret

fat16_dir_close:
        xor     a
        ld      (FS_DIR_OPEN), a
        ret

; HL=path, DE=start cluster.
fat16_dir_open_path:
        call    fat16_resolve_dir
        ret     c
        ex      de, hl
        jp      fat16_dir_open_cluster

; DE=directory cluster, HL=11-byte normalized name. Result copied to
; FS_ENTRY_BUFFER.
fat16_find_in_dir:
        push    hl
        call    fat16_dir_open_cluster
        pop     hl
        ld      (FS_FIND_NAME_PTR), hl
fat16_find_loop:
        ld      hl, FS_ENTRY_BUFFER
        call    fat16_dir_read
        jr      c, fat16_find_failed
        ld      hl, (FS_FIND_NAME_PTR)
        ld      de, FS_ENTRY_BUFFER
        ld      b, 11
fat16_find_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, fat16_find_loop
        inc     de
        inc     hl
        djnz    fat16_find_compare
        call    fat16_dir_close
        xor     a
        ret
fat16_find_failed:
        push    af                      ; dir_close clears A and Carry
        call    fat16_dir_close
        pop     af
        cp      ERR_FS_EOF
        ret     nz
        ld      a, ERR_FS_NOT_FOUND
        scf
        ret
