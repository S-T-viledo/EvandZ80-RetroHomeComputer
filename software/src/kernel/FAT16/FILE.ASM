; Single-handle sequential read service. V1 is single-tasking, so one kernel
; file handle is sufficient for Shell TYPE and the initial application loader.

; HL=path, DE=start directory cluster.
fat16_file_open_read:
        xor     a
        ld      (FS_FILE_OPEN), a
        call    fat16_resolve_entry
        ret     c
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jr      nz, fat16_file_is_dir
        ld      hl, (FS_ENTRY_BUFFER + 26)
        ld      (FS_FILE_CLUSTER), hl
        ld      hl, FS_ENTRY_BUFFER + 28
        ld      de, FS_FILE_SIZE
        call    copy_dword
        ld      hl, FS_FILE_SIZE
        call    fat16_dword_nonzero
        jr      z, fat16_file_cluster_ok
        ld      hl, (FS_FILE_CLUSTER)
        ld      a, h
        or      a
        jr      nz, fat16_file_cluster_high
        ld      a, l
        cp      2
        jr      c, fat16_file_bad_cluster
fat16_file_cluster_high:
        ld      de, 0xFFF0
        or      a
        sbc     hl, de
        jr      nc, fat16_file_bad_cluster
fat16_file_cluster_ok:
        ld      hl, FS_FILE_SIZE
        ld      de, FS_FILE_REMAINING
        call    copy_dword
        xor     a
        ld      (FS_FILE_SECTOR_INDEX), a
        ld      (FS_FILE_BUFFER_VALID), a
        ld      hl, 0
        ld      (FS_FILE_BUFFER_OFFSET), hl
        ld      a, 1
        ld      (FS_FILE_OPEN), a
        xor     a
        ret
fat16_file_is_dir:
        ld      a, ERR_FS_NOT_DIR
        scf
        ret
fat16_file_bad_cluster:
        ld      a, ERR_FS_BAD_CLUSTER
        scf
        ret

; DE=destination, BC=requested bytes. Returns HL=bytes copied.
fat16_file_read:
        ld      a, (FS_FILE_OPEN)
        or      a
        jp      z, fat16_file_not_open
        ld      (FS_IO_DEST), de
        ld      (FS_IO_REQUEST), bc
        ld      hl, 0
        ld      (FS_FILE_READ_COUNT), hl
fat16_file_read_loop:
        ld      hl, (FS_IO_REQUEST)
        ld      a, h
        or      l
        jr      z, fat16_file_read_done
        ld      hl, FS_FILE_REMAINING
        call    fat16_dword_nonzero
        jr      z, fat16_file_read_done
        ld      hl, (FS_FILE_BUFFER_OFFSET)
        ld      de, SECTOR_SIZE
        or      a
        sbc     hl, de
        jr      c, fat16_file_offset_ready
        call    fat16_file_advance_sector
        ret     c
fat16_file_offset_ready:
        call    fat16_file_ensure_sector
        ret     c
        ld      hl, (FS_FILE_BUFFER_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      a, (hl)
        ld      hl, (FS_IO_DEST)
        ld      (hl), a
        inc     hl
        ld      (FS_IO_DEST), hl
        ld      hl, (FS_FILE_BUFFER_OFFSET)
        inc     hl
        ld      (FS_FILE_BUFFER_OFFSET), hl
        ld      hl, (FS_IO_REQUEST)
        dec     hl
        ld      (FS_IO_REQUEST), hl
        ld      hl, (FS_FILE_READ_COUNT)
        inc     hl
        ld      (FS_FILE_READ_COUNT), hl
        ld      hl, FS_FILE_REMAINING
        call    fat16_decrement_dword
        jr      fat16_file_read_loop
fat16_file_read_done:
        ld      hl, (FS_FILE_READ_COUNT)
        xor     a
        ret

fat16_file_ensure_sector:
        ld      a, (FS_FILE_BUFFER_VALID)
        or      a
        ret     nz
        ld      hl, (FS_FILE_CLUSTER)
        call    fat16_cluster_to_lba
        ld      a, (FS_FILE_SECTOR_INDEX)
        ld      c, a
        ld      b, 0
        ld      hl, FS_TEMP_LBA
        call    add_bc_to_dword
        ld      hl, FS_TEMP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jr      c, fat16_file_io_error
        ld      a, 1
        ld      (FS_FILE_BUFFER_VALID), a
        xor     a
        ret

fat16_file_advance_sector:
        xor     a
        ld      (FS_FILE_BUFFER_VALID), a
        ld      hl, 0
        ld      (FS_FILE_BUFFER_OFFSET), hl
        ld      a, (FS_FILE_SECTOR_INDEX)
        inc     a
        ld      b, a
        ld      a, (FS_SECTORS_PER_CLUSTER)
        cp      b
        jr      z, fat16_file_advance_cluster
        ld      a, b
        ld      (FS_FILE_SECTOR_INDEX), a
        xor     a
        ret
fat16_file_advance_cluster:
        ld      hl, (FS_FILE_CLUSTER)
        call    fat16_next_cluster
        jr      c, fat16_file_chain_error
        ld      (FS_FILE_CLUSTER), hl
        xor     a
        ld      (FS_FILE_SECTOR_INDEX), a
        ret
fat16_file_chain_error:
        cp      ERR_FS_EOF
        ret     nz
        ld      a, ERR_FS_BAD_CLUSTER
        scf
        ret
fat16_file_io_error:
        ld      a, ERR_FS_IO
        scf
        ret
fat16_file_not_open:
        ld      a, ERR_FS_NOT_OPEN
        scf
        ret

fat16_file_close:
        xor     a
        ld      (FS_FILE_OPEN), a
        ret

fat16_dword_nonzero:
        ld      b, 4
        xor     a
fat16_dword_nonzero_loop:
        or      (hl)
        inc     hl
        djnz    fat16_dword_nonzero_loop
        ret

fat16_decrement_dword:
        ld      b, 4
        scf
fat16_decrement_dword_loop:
        ld      a, (hl)
        sbc     a, 0
        ld      (hl), a
        inc     hl
        djnz    fat16_decrement_dword_loop
        ret
