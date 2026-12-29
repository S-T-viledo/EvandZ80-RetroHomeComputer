; FAT16 allocation and mirrored FAT updates. This module owns no file policy.

; HL=cluster. Returns HL=raw FAT16 entry, including 0000h and EOC values.
fat16_read_fat_entry_raw:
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
        ld      a, 1                    ; FAT allocation scan read
        ld      (FS_IO_PHASE), a
        call    cf_read_sector
        jp      c, fat16_allocate_io_error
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
        xor     a
        ret

; HL=cluster, DE=value. Both FAT copies are updated before success.
fat16_write_fat_entry:
        ld      (FS_FAT_TARGET_CLUSTER), hl
        ld      (FS_FAT_TARGET_VALUE), de
        ld      hl, FS_FIRST_FAT_LBA
        ld      de, FS_FAT_LOOKUP_LBA
        call    copy_dword
        ld      a, 2                    ; FAT1 read/modify/write
        ld      (FS_IO_PHASE), a
        call    fat16_write_fat_copy
        ret     c
        ld      a, (FS_FAT_COUNT)
        cp      2
        jr      c, fat16_write_fat_done
        ld      hl, FS_SECOND_FAT_LBA
        ld      de, FS_FAT_LOOKUP_LBA
        call    copy_dword
        ld      a, 4                    ; FAT2 read/modify/write
        ld      (FS_IO_PHASE), a
        call    fat16_write_fat_copy
        ret     c
fat16_write_fat_done:
        xor     a
        ret

fat16_write_fat_copy:
        ld      hl, (FS_FAT_TARGET_CLUSTER)
        ld      c, h
        ld      b, 0
        push    hl
        ld      hl, FS_FAT_LOOKUP_LBA
        call    add_bc_to_dword
        pop     hl
        ld      a, l
        add     a, a
        ld      e, a
        ld      d, 0
        rl      d
        ld      (FS_FAT_ENTRY_OFFSET), de
        ld      hl, FS_FAT_LOOKUP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_allocate_io_error
        ld      hl, (FS_FAT_ENTRY_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      de, (FS_FAT_TARGET_VALUE)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ld      hl, FS_FAT_LOOKUP_LBA
        ld      de, FS_SECTOR_BUFFER
        ld      a, (FS_IO_PHASE)
        inc     a                       ; 3=FAT1 write, 5=FAT2 write
        ld      (FS_IO_PHASE), a
        call    cf_write_sector_verified
        jp      c, fat16_allocate_io_error
        ; Old CF media can report command completion before metadata is durable.
        ; Read back each FAT copy and verify the exact entry before publishing
        ; any directory entry that depends on this allocation.
        ld      a, 11                   ; FAT entry readback
        ld      (FS_IO_PHASE), a
        ld      hl, FS_FAT_LOOKUP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jr      c, fat16_allocate_io_error
        ld      hl, (FS_FAT_ENTRY_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      de, (FS_FAT_TARGET_VALUE)
        ld      a, (hl)
        cp      e
        jr      nz, fat16_fat_verify_low_fail
        inc     hl
        ld      a, (hl)
        cp      d
        jr      nz, fat16_fat_verify_high_fail
        xor     a
        ld      (FS_FILE_BUFFER_VALID), a
        ld      (FS_DIR_BUFFER_VALID), a
        xor     a
        ret
fat16_fat_verify_low_fail:
        xor     a
        ld      (FS_VERIFY_INDEX), a
        ld      a, e
        jr      fat16_fat_verify_fail
fat16_fat_verify_high_fail:
        ld      a, 1
        ld      (FS_VERIFY_INDEX), a
        ld      a, d
fat16_fat_verify_fail:
        ld      (FS_VERIFY_EXPECTED), a
        ld      a, (hl)
        ld      (FS_VERIFY_ACTUAL), a
        ld      hl, FS_FAT_LOOKUP_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        ld      hl, (FS_FAT_ENTRY_OFFSET)
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      a, ERR_FS_IO
        ld      (FS_RESULT), a
        scf
        ret

fat16_allocate_cluster:
        ld      hl, (FS_ALLOC_HINT)
fat16_allocate_scan:
        push    hl
        ld      de, (FS_MAX_CLUSTER)
        or      a
        sbc     hl, de
        pop     hl
        jr      nc, fat16_allocate_full
        push    hl
        call    fat16_read_fat_entry_raw
        ex      de, hl                   ; DE=entry
        pop     hl                       ; HL=candidate
        ret     c
        ld      a, d
        or      e
        jr      z, fat16_allocate_found
        inc     hl
        jr      fat16_allocate_scan
fat16_allocate_full:
        ld      a, ERR_FS_NO_SPACE
        scf
        ret
fat16_allocate_found:
        push    hl
        ld      de, 0xFFFF
        call    fat16_write_fat_entry
        pop     hl
        ret     c
        push    hl
        inc     hl
        ld      (FS_ALLOC_HINT), hl
        pop     hl
        xor     a
        ret

fat16_allocate_io_error:
        ld      a, ERR_FS_IO
        scf
        ret

; HL=first cluster. Release a complete chain in both FAT copies. Cluster zero
; is the valid empty-file representation and is therefore a no-op.
fat16_free_chain:
        ld      a, h
        or      l
        ret     z
fat16_free_chain_loop:
        push    hl
        ld      de, (FS_ALLOC_HINT)
        or      a
        sbc     hl, de
        pop     hl
        jr      nc, fat16_free_hint_ready
        ld      (FS_ALLOC_HINT), hl
fat16_free_hint_ready:
        push    hl
        call    fat16_read_fat_entry_raw
        ex      de, hl                   ; DE=next raw entry
        pop     hl                       ; HL=cluster being released
        ret     c
        push    de
        ld      de, 0
        call    fat16_write_fat_entry
        pop     hl                       ; HL=next raw entry
        ret     c
        ld      de, 0xFFF8
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        ret     nc
        ld      a, h
        or      a
        jr      nz, fat16_free_chain_high
        ld      a, l
        cp      2
        jr      c, fat16_free_chain_bad
fat16_free_chain_high:
        ld      de, 0xFFF0
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      c, fat16_free_chain_loop
fat16_free_chain_bad:
        ld      a, ERR_FS_BAD_CLUSTER
        scf
        ret
