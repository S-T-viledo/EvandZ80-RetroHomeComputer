; Mount state, FAT-chain traversal, and cluster-to-LBA conversion.

fat16_init:
        xor     a
        ld      (FS_MOUNTED), a
        ld      (FS_FILE_OPEN), a
        ld      (FS_WRITE_OPEN), a
        ld      (FS_DIR_OPEN), a
        ; The hardware-proven CF rejects optional ATA E7h and may discard the
        ; just-finished metadata update when aborting it. Sector completion and
        ; explicit readback are used instead, so never probe E7h at runtime.
        xor     a
        ld      (FS_FLUSH_SUPPORTED), a
        ld      a, (BOOT_FS_SPC)
        or      a
        jp      z, fat16_init_fail
        ld      (FS_SECTORS_PER_CLUSTER), a
        ld      hl, BOOT_FIRST_FAT_LBA
        ld      de, FS_FIRST_FAT_LBA
        call    copy_dword
        ld      hl, BOOT_ROOT_DIR_LBA
        ld      de, FS_ROOT_DIR_LBA
        call    copy_dword
        ld      hl, BOOT_DATA_AREA_LBA
        ld      de, FS_DATA_AREA_LBA
        call    copy_dword
        ld      hl, (BOOT_ROOT_DIR_SECTORS)
        ld      (FS_ROOT_DIR_SECTORS), hl

        ; Read the already-validated VBR again to retain the write-side fields
        ; that the frozen ROM did not need after loading OS.BIN.
        ld      hl, BOOT_PARTITION_LBA
        ld      de, FS_TEMP_LBA
        call    copy_dword
        ld      hl, FS_TEMP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_init_fail
        ld      a, (FS_SECTOR_BUFFER + BPB_FAT_COUNT)
        or      a
        jp      z, fat16_init_fail
        cp      3
        jp      nc, fat16_init_fail
        ld      (FS_FAT_COUNT), a
        ld      hl, (FS_SECTOR_BUFFER + BPB_SECTORS_PER_FAT_16)
        ld      a, h
        or      l
        jp      z, fat16_init_fail
        ld      (FS_SECTORS_PER_FAT), hl
        ld      a, h
        or      a
        jr      nz, fat16_init_max_fat16
        ld      h, l                    ; sectors/FAT * 256 entries
        ld      l, 0
        ld      de, 0xFFF0
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      c, fat16_init_store_max
fat16_init_max_fat16:
        ld      hl, 0xFFF0
fat16_init_store_max:
        ld      (FS_MAX_CLUSTER), hl
        ld      hl, FS_FIRST_FAT_LBA
        ld      de, FS_SECOND_FAT_LBA
        call    copy_dword
        ld      bc, (FS_SECTORS_PER_FAT)
        ld      hl, FS_SECOND_FAT_LBA
        call    add_bc_to_dword
        ld      hl, 2
        ld      (FS_ALLOC_HINT), hl
        ld      a, 1
        ld      (FS_MOUNTED), a
        xor     a
        ret
fat16_init_fail:
        ld      a, ERR_FS_IO
        scf
        ret

; Copy the compact public mount record to HL.
fat16_mount_info:
        ld      a, (FS_MOUNTED)
        ld      (hl), a
        inc     hl
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      (hl), a
        inc     hl
        ld      de, FS_ROOT_DIR_SECTORS
        ld      a, (de)
        ld      (hl), a
        inc     de
        inc     hl
        ld      a, (de)
        ld      (hl), a
        inc     hl
        ex      de, hl
        ld      hl, FS_FIRST_FAT_LBA
        call    copy_dword
        ld      hl, FS_ROOT_DIR_LBA
        call    copy_dword
        ld      hl, FS_DATA_AREA_LBA
        call    copy_dword
        xor     a
        ret

; HL=cluster (>=2). Result dword is written to FS_TEMP_LBA.
fat16_cluster_to_lba:
        dec     hl
        dec     hl                      ; relative cluster number
        ld      c, 0                    ; high byte of 24-bit sector offset
        ld      a, (FS_SECTORS_PER_CLUSTER)
fat16_cluster_shift_loop:
        cp      1
        jr      z, fat16_cluster_offset_ready
        add     hl, hl
        rl      c
        srl     a
        jr      fat16_cluster_shift_loop
fat16_cluster_offset_ready:
        push    hl
        push    bc
        ld      hl, FS_DATA_AREA_LBA
        ld      de, FS_TEMP_LBA
        call    copy_dword
        pop     bc
        pop     de                      ; DE=low 16 bits, C=high byte
        ld      hl, FS_TEMP_LBA
        ld      a, (hl)
        add     a, e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, d
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, c
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        adc     a, 0
        ld      (hl), a
        ret

; HL=current cluster. Returns HL=next cluster. EOC/bad chains are errors while
; a caller still expects data.
fat16_next_cluster:
        push    hl
        ld      hl, FS_FIRST_FAT_LBA
        ld      de, FS_FAT_LOOKUP_LBA
        call    copy_dword
        pop     hl
        ld      c, h
        ld      b, 0
        push    hl
        ld      hl, FS_FAT_LOOKUP_LBA
        call    add_bc_to_dword
        pop     hl
        ld      a, l
        add     a, a
        ld      (FS_FAT_ENTRY_OFFSET), a
        ld      a, 0
        adc     a, 0
        ld      (FS_FAT_ENTRY_OFFSET + 1), a
        ld      hl, FS_FAT_LOOKUP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jr      c, fat16_io_fail
        xor     a
        ld      (FS_FILE_BUFFER_VALID), a
        ld      (FS_DIR_BUFFER_VALID), a
        ld      hl, (FS_FAT_ENTRY_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        ld      a, h
        or      a
        jr      nz, fat16_next_check_high
        ld      a, l
        cp      2
        jr      c, fat16_bad_cluster
fat16_next_check_high:
        ld      de, 0xFFF8
        or      a
        sbc     hl, de
        jr      nc, fat16_end_of_chain
        add     hl, de
        ld      de, 0xFFF0
        or      a
        sbc     hl, de
        jr      nc, fat16_bad_cluster
        add     hl, de
        xor     a
        ret
fat16_bad_cluster:
        ld      a, ERR_FS_BAD_CLUSTER
        scf
        ret
fat16_end_of_chain:
        ld      a, ERR_FS_EOF
        scf
        ret
fat16_io_fail:
        ld      a, ERR_FS_IO
        scf
        ret
