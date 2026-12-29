; Independent sequential writer. A new short entry is not placed in its parent
; directory until close, so an interrupted COPY cannot expose a partial file.

; HL=path, DE=start directory cluster.
fat16_file_create_write:
        xor     a
        ld      (FS_WRITE_OPEN), a
        ld      (FS_IO_PHASE), a
        call    fat16_resolve_parent
        ret     c
        ld      (FS_WRITE_PARENT), hl
        ld      hl, FS_NAME_83
        ld      de, FS_WRITE_NAME
        ld      bc, 11
        ldir
        ld      de, (FS_WRITE_PARENT)
        ld      hl, FS_WRITE_NAME
        call    fat16_find_in_dir
        jr      nc, fat16_write_exists
        cp      ERR_FS_NOT_FOUND
        ret     nz
        ld      de, (FS_WRITE_PARENT)
        call    fat16_find_free_slot
        ret     c
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_WRITE_SLOT_LBA
        call    copy_dword
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ld      (FS_WRITE_SLOT_OFFSET), hl
        xor     a
        ld      hl, FS_WRITE_FIRST_CLUSTER
        ld      b, 6
fat16_write_clear_words:
        ld      (hl), a
        inc     hl
        djnz    fat16_write_clear_words
        ld      (FS_WRITE_SECTOR_INDEX), a
        ld      (FS_WRITE_NEEDS_CLUSTER), a
        ld      hl, 0
        ld      (FS_WRITE_BUFFER_OFFSET), hl
        ld      hl, FS_WRITE_SIZE
        ld      b, 4
fat16_write_clear_size:
        ld      (hl), a
        inc     hl
        djnz    fat16_write_clear_size
        call    fat16_clear_sector_buffer
        ld      a, 1
        ld      (FS_WRITE_OPEN), a
        xor     a
        ret
fat16_write_exists:
        ld      a, ERR_FS_EXISTS
        scf
        ret

; HL=source, BC=count. Returns HL=bytes accepted.
fat16_file_write:
        ld      a, (FS_WRITE_OPEN)
        or      a
        jr      z, fat16_write_not_open
        ld      (FS_IO_DEST), hl
        ld      (FS_IO_REQUEST), bc
        call    fat16_invalidate_sector_caches
        ld      hl, 0
        ld      (FS_FILE_READ_COUNT), hl
fat16_write_loop:
        ld      hl, (FS_IO_REQUEST)
        ld      a, h
        or      l
        jr      z, fat16_write_done
        ld      hl, (FS_WRITE_FIRST_CLUSTER)
        ld      a, h
        or      l
        jr      nz, fat16_write_check_boundary
        call    fat16_allocate_cluster
        ret     c
        ld      (FS_WRITE_FIRST_CLUSTER), hl
        ld      (FS_WRITE_CURRENT_CLUSTER), hl
fat16_write_check_boundary:
        ld      a, (FS_WRITE_NEEDS_CLUSTER)
        or      a
        jr      z, fat16_write_store_byte
        call    fat16_allocate_cluster
        ret     c
        ld      (FS_WRITE_PENDING_CLUSTER), hl
        xor     a
        ld      (FS_WRITE_NEEDS_CLUSTER), a
fat16_write_store_byte:
        ld      hl, (FS_IO_DEST)
        ld      a, (hl)
        inc     hl
        ld      (FS_IO_DEST), hl
        ld      hl, (FS_WRITE_BUFFER_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      (hl), a
        ld      hl, (FS_WRITE_BUFFER_OFFSET)
        inc     hl
        ld      (FS_WRITE_BUFFER_OFFSET), hl
        ld      hl, FS_WRITE_SIZE
        call    increment_dword
        ld      hl, (FS_IO_REQUEST)
        dec     hl
        ld      (FS_IO_REQUEST), hl
        ld      hl, (FS_FILE_READ_COUNT)
        inc     hl
        ld      (FS_FILE_READ_COUNT), hl
        ld      hl, (FS_WRITE_BUFFER_OFFSET)
        ld      de, SECTOR_SIZE
        or      a
        sbc     hl, de
        jr      nz, fat16_write_loop
        call    fat16_write_flush_sector
        ret     c
        jr      fat16_write_loop
fat16_write_done:
        ld      hl, (FS_FILE_READ_COUNT)
        xor     a
        ret
fat16_write_not_open:
        ld      a, ERR_FS_NOT_OPEN
        scf
        ret

fat16_write_flush_sector:
        ld      hl, (FS_WRITE_PENDING_CLUSTER)
        ld      a, h
        or      l
        jr      nz, fat16_write_have_active_cluster
        ld      hl, (FS_WRITE_CURRENT_CLUSTER)
fat16_write_have_active_cluster:
        call    fat16_cluster_to_lba
        ld      a, (FS_WRITE_SECTOR_INDEX)
        ld      c, a
        ld      b, 0
        ld      hl, FS_TEMP_LBA
        call    add_bc_to_dword
        ld      hl, FS_TEMP_LBA
        ld      de, FS_SECTOR_BUFFER
        ld      a, 6                    ; file data sector write
        ld      (FS_IO_PHASE), a
        call    cf_write_sector_verified
        jr      c, fat16_write_io_error
        call    fat16_invalidate_sector_caches

        ; A newly allocated continuation is linked only after its first data
        ; sector is safely on media.
        ld      hl, (FS_WRITE_PENDING_CLUSTER)
        ld      a, h
        or      l
        jr      z, fat16_write_sector_advance
        ex      de, hl
        ld      hl, (FS_WRITE_CURRENT_CLUSTER)
        call    fat16_write_fat_entry
        ret     c
        ld      hl, (FS_WRITE_PENDING_CLUSTER)
        ld      (FS_WRITE_CURRENT_CLUSTER), hl
        ld      hl, 0
        ld      (FS_WRITE_PENDING_CLUSTER), hl
fat16_write_sector_advance:
        ld      a, (FS_WRITE_SECTOR_INDEX)
        inc     a
        ld      b, a
        ld      a, (FS_SECTORS_PER_CLUSTER)
        cp      b
        jr      nz, fat16_write_same_cluster
        xor     a
        ld      (FS_WRITE_SECTOR_INDEX), a
        ld      a, 1
        ld      (FS_WRITE_NEEDS_CLUSTER), a
        jr      fat16_write_sector_reset
fat16_write_same_cluster:
        ld      a, b
        ld      (FS_WRITE_SECTOR_INDEX), a
fat16_write_sector_reset:
        ld      hl, 0
        ld      (FS_WRITE_BUFFER_OFFSET), hl
        call    fat16_clear_sector_buffer
        xor     a
        ret
fat16_write_io_error:
        ld      a, ERR_FS_IO
        scf
        ret

fat16_file_close_write:
        ld      a, (FS_WRITE_OPEN)
        or      a
        jr      z, fat16_write_not_open
        ld      hl, (FS_WRITE_BUFFER_OFFSET)
        ld      a, h
        or      l
        call    nz, fat16_write_flush_sector
        ret     c
        call    fat16_prepare_file_entry
        ld      hl, FS_WRITE_SLOT_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        ld      hl, (FS_WRITE_SLOT_OFFSET)
        ld      (FS_MUT_SLOT_OFFSET), hl
        call    fat16_commit_mut_entry
        ret     c
        ld      a, 9                    ; final ATA cache flush
        ld      (FS_IO_PHASE), a
        call    cf_flush_cache
        jr      c, fat16_write_io_error
        xor     a
        ld      (FS_WRITE_OPEN), a
        ret

fat16_file_abort_write:
        ld      a, (FS_WRITE_OPEN)
        or      a
        ret     z
        ld      hl, (FS_WRITE_PENDING_CLUSTER)
        call    fat16_free_chain
        jr      c, fat16_write_abort_error
        ld      hl, (FS_WRITE_FIRST_CLUSTER)
        call    fat16_free_chain
        jr      c, fat16_write_abort_error
        xor     a
        ld      (FS_WRITE_OPEN), a
        ret
fat16_write_abort_error:
        push    af
        xor     a
        ld      (FS_WRITE_OPEN), a
        pop     af
        ret

fat16_prepare_file_entry:
        call    fat16_clear_entry_buffer
        ld      hl, FS_WRITE_NAME
        ld      de, FS_ENTRY_BUFFER
        ld      bc, 11
        ldir
        ld      a, 0x20
        ld      (FS_ENTRY_BUFFER + 11), a
        ld      hl, (FS_WRITE_FIRST_CLUSTER)
        ld      (FS_ENTRY_BUFFER + 26), hl
        ld      hl, FS_WRITE_SIZE
        ld      de, FS_ENTRY_BUFFER + 28
        jp      copy_dword

fat16_clear_entry_buffer:
        xor     a
        ld      hl, FS_ENTRY_BUFFER
        ld      b, 32
fat16_clear_entry_loop:
        ld      (hl), a
        inc     hl
        djnz    fat16_clear_entry_loop
        ret

fat16_clear_sector_buffer:
        xor     a
        ld      hl, FS_SECTOR_BUFFER
        ld      (hl), a
        ld      de, FS_SECTOR_BUFFER + 1
        ld      bc, SECTOR_SIZE - 1
        ldir
        ret

fat16_invalidate_sector_caches:
        xor     a
        ld      (FS_FILE_BUFFER_VALID), a
        ld      (FS_DIR_BUFFER_VALID), a
        ret
