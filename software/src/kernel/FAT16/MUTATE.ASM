; Directory-slot and metadata mutation services. All names are FAT16 short 8.3.

; DE=directory cluster. Return a free raw slot in FS_MUT_SLOT_*.
fat16_find_free_slot:
        call    fat16_dir_open_cluster
fat16_free_slot_loop:
        ld      a, (FS_DIR_BUFFER_VALID)
        or      a
        jr      nz, fat16_free_slot_have_sector
        ld      hl, FS_DIR_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_free_slot_io
        ld      a, 1
        ld      (FS_DIR_BUFFER_VALID), a
        xor     a
        ld      (FS_DIR_ENTRY_INDEX), a
fat16_free_slot_have_sector:
        ld      a, (FS_DIR_ENTRY_INDEX)
        cp      16
        jr      nc, fat16_free_slot_advance
        inc     a
        ld      (FS_DIR_ENTRY_INDEX), a
        dec     a
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        push    hl
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      a, (hl)
        pop     hl
        or      a
        jr      z, fat16_free_slot_found
        cp      0xE5
        jr      nz, fat16_free_slot_loop
fat16_free_slot_found:
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      hl, FS_DIR_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        call    fat16_dir_close
        xor     a
        ret
fat16_free_slot_advance:
        xor     a
        ld      (FS_DIR_BUFFER_VALID), a
        ld      hl, (FS_DIR_SECTORS_LEFT)
        dec     hl
        ld      (FS_DIR_SECTORS_LEFT), hl
        ld      a, h
        or      l
        jr      z, fat16_free_slot_cluster_done
        ld      hl, FS_DIR_LBA
        call    increment_dword
        jp      fat16_free_slot_loop
fat16_free_slot_cluster_done:
        ld      a, (FS_DIR_ROOT)
        or      a
        jr      nz, fat16_free_slot_full
        ld      hl, (FS_DIR_CLUSTER)
        call    fat16_next_cluster
        jr      c, fat16_free_slot_chain_end
        ld      (FS_DIR_CLUSTER), hl
        call    fat16_cluster_to_lba
        ld      hl, FS_TEMP_LBA
        ld      de, FS_DIR_LBA
        call    copy_dword
        ld      a, (FS_SECTORS_PER_CLUSTER)
        ld      l, a
        ld      h, 0
        ld      (FS_DIR_SECTORS_LEFT), hl
        jp      fat16_free_slot_loop
fat16_free_slot_chain_end:
        cp      ERR_FS_EOF
        jr      nz, fat16_free_slot_fail
fat16_free_slot_full:
        call    fat16_dir_close
        ld      a, ERR_FS_NO_SPACE
        scf
        ret
fat16_free_slot_io:
        ld      a, ERR_FS_IO
fat16_free_slot_fail:
        push    af
        call    fat16_dir_close
        pop     af
        scf
        ret

; Commit FS_ENTRY_BUFFER to FS_MUT_SLOT_*. The containing sector is preserved.
fat16_commit_mut_entry:
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        ld      a, 7                    ; containing directory sector read
        ld      (FS_IO_PHASE), a
        call    cf_read_sector
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ex      de, hl
        ld      hl, FS_ENTRY_BUFFER
        ld      bc, 32
        ldir
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        ld      a, 8                    ; final directory sector write
        ld      (FS_IO_PHASE), a
        call    cf_write_sector_verified
        jp      c, fat16_mut_io_error
        ; A successful ATA status is not enough on every old CF. Read the
        ; containing sector back and compare the committed short entry before
        ; making the mutation visible to the caller.
        ld      a, 10                   ; directory entry readback
        ld      (FS_IO_PHASE), a
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      de, FS_ENTRY_BUFFER
        ld      b, 32
        xor     a
        ld      (FS_VERIFY_INDEX), a
fat16_commit_verify_loop:
        ld      a, (de)
        cp      (hl)
        jr      nz, fat16_mut_verify_error
        inc     de
        inc     hl
        ld      a, (FS_VERIFY_INDEX)
        inc     a
        ld      (FS_VERIFY_INDEX), a
        djnz    fat16_commit_verify_loop
        call    fat16_invalidate_sector_caches
        xor     a
        ret
fat16_mut_verify_error:
        ld      (FS_VERIFY_EXPECTED), a
        ld      a, (hl)
        ld      (FS_VERIFY_ACTUAL), a
        ld      a, ERR_FS_IO
        scf
        ret

fat16_mark_mut_deleted:
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ld      (hl), 0xE5
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_write_sector_verified
        jp      c, fat16_mut_io_error
        call    fat16_invalidate_sector_caches
        xor     a
        ret
fat16_mut_io_error:
        ld      a, ERR_FS_IO
        scf
        ret

; Resolve a mutation target through its parent so "." and ".." can never
; accidentally refer to a stale physical directory slot.
; HL=path, DE=start. Returns entry in FS_ENTRY_BUFFER and saves its slot.
fat16_lookup_mut_target:
        call    fat16_resolve_parent
        ret     c
        ld      (FS_MUT_PARENT), hl
        ex      de, hl
        ld      hl, FS_NAME_83
        call    fat16_find_in_dir
        ret     c
        ld      hl, FS_LAST_ENTRY_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        ld      hl, (FS_LAST_ENTRY_OFFSET)
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      hl, (FS_ENTRY_BUFFER + 26)
        ld      (FS_MUT_CLUSTER), hl
        xor     a
        ret

; HL=path, DE=start directory.
fat16_delete_file:
        call    fat16_lookup_mut_target
        ret     c
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jr      nz, fat16_delete_is_dir
        call    fat16_mark_mut_deleted
        ret     c
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_CLUSTER)
        call    fat16_free_chain
        ret     c
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        xor     a
        ret
fat16_delete_is_dir:
        ld      a, ERR_FS_NOT_DIR
        scf
        ret

; HL=old path, DE=new path, BC=start directory. V1 rename stays in one parent.
fat16_rename_entry:
        ld      (FS_IO_DEST), hl
        ld      (FS_IO_REQUEST), de
        ld      (FS_WRITE_PARENT), bc
        ld      hl, (FS_IO_DEST)
        ld      de, (FS_WRITE_PARENT)
        call    fat16_lookup_mut_target
        ret     c
        ld      hl, (FS_MUT_PARENT)
        ld      (FS_WRITE_PARENT), hl    ; old parent
        ld      hl, (FS_IO_REQUEST)
        ld      de, (FS_WRITE_PARENT)
        call    fat16_resolve_parent
        ret     c
        ld      de, (FS_WRITE_PARENT)
        push    hl
        or      a
        sbc     hl, de
        pop     hl
        jr      nz, fat16_rename_different_dir
        ld      de, FS_MUT_NAME
        ld      hl, FS_NAME_83
        ld      bc, 11
        ldir
        ld      de, (FS_WRITE_PARENT)
        ld      hl, FS_MUT_NAME
        call    fat16_find_in_dir
        jr      nc, fat16_rename_exists
        cp      ERR_FS_NOT_FOUND
        ret     nz
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ld      de, FS_SECTOR_BUFFER
        add     hl, de
        ex      de, hl
        ld      hl, FS_MUT_NAME
        ld      bc, 11
        ldir
        ld      hl, FS_MUT_SLOT_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_write_sector_verified
        jp      c, fat16_mut_io_error
        call    fat16_invalidate_sector_caches
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        xor     a
        ret
fat16_rename_exists:
        ld      a, ERR_FS_EXISTS
        scf
        ret
fat16_rename_different_dir:
        ld      a, ERR_FS_DIFFERENT_DIR
        scf
        ret

; HL=path, DE=start directory.
fat16_make_directory:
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
        jp      nc, fat16_mkdir_exists
        cp      ERR_FS_NOT_FOUND
        ret     nz
        ld      de, (FS_WRITE_PARENT)
        call    fat16_find_free_slot
        ret     c
        call    fat16_allocate_cluster
        ret     c
        ld      (FS_MUT_CLUSTER), hl
        xor     a
        ld      (FS_WRITE_SECTOR_INDEX), a
fat16_mkdir_sector_loop:
        call    fat16_clear_sector_buffer
        ld      a, (FS_WRITE_SECTOR_INDEX)
        or      a
        call    z, fat16_make_dot_entries
        ld      hl, (FS_MUT_CLUSTER)
        call    fat16_cluster_to_lba
        ld      a, (FS_WRITE_SECTOR_INDEX)
        ld      c, a
        ld      b, 0
        ld      hl, FS_TEMP_LBA
        call    add_bc_to_dword
        ld      hl, FS_TEMP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_write_sector_verified
        jr      c, fat16_mkdir_cleanup_io
        ld      a, 12                   ; new directory sector readback
        ld      (FS_IO_PHASE), a
        ld      hl, FS_TEMP_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jr      c, fat16_mkdir_cleanup_io
        call    fat16_verify_new_directory_sector
        jr      c, fat16_mkdir_cleanup_io
        ld      a, (FS_WRITE_SECTOR_INDEX)
        inc     a
        ld      (FS_WRITE_SECTOR_INDEX), a
        ld      b, a
        ld      a, (FS_SECTORS_PER_CLUSTER)
        cp      b
        jr      nz, fat16_mkdir_sector_loop
        call    fat16_clear_entry_buffer
        ld      hl, FS_WRITE_NAME
        ld      de, FS_ENTRY_BUFFER
        ld      bc, 11
        ldir
        ld      a, 0x10
        ld      (FS_ENTRY_BUFFER + 11), a
        ld      hl, (FS_MUT_CLUSTER)
        ld      (FS_ENTRY_BUFFER + 26), hl
        call    fat16_commit_mut_entry
        ret     c                       ; uncertain write: never free its cluster
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        xor     a
        ret
fat16_mkdir_exists:
        ld      a, ERR_FS_EXISTS
        scf
        ret
fat16_mkdir_cleanup_io:
        ld      a, ERR_FS_IO
fat16_mkdir_cleanup:
        push    af
        ld      hl, (FS_MUT_CLUSTER)
        call    fat16_free_chain
        pop     af
        scf
        ret

fat16_make_dot_entries:
        ld      hl, FS_SECTOR_BUFFER
        ld      (hl), '.'
        inc     hl
        ld      b, 10
        ld      a, ' '
fat16_dot_pad:
        ld      (hl), a
        inc     hl
        djnz    fat16_dot_pad
        ld      a, 0x10
        ld      (FS_SECTOR_BUFFER + 11), a
        ld      hl, (FS_MUT_CLUSTER)
        ld      (FS_SECTOR_BUFFER + 26), hl
        ld      a, '.'
        ld      (FS_SECTOR_BUFFER + 32), a
        ld      (FS_SECTOR_BUFFER + 33), a
        ld      hl, FS_SECTOR_BUFFER + 34
        ld      b, 9
        ld      a, ' '
fat16_dotdot_pad:
        ld      (hl), a
        inc     hl
        djnz    fat16_dotdot_pad
        ld      a, 0x10
        ld      (FS_SECTOR_BUFFER + 43), a
        ld      hl, (FS_WRITE_PARENT)
        ld      (FS_SECTOR_BUFFER + 58), hl
        ret

; Verify a just-written directory sector before the parent entry can expose it.
; Sector zero contains . and .. followed by a zero terminator. All later
; sectors are entirely zero. FS_VERIFY_INDEX records the low byte of offset.
fat16_verify_new_directory_sector:
        ld      a, (FS_WRITE_SECTOR_INDEX)
        or      a
        jr      nz, fat16_verify_directory_all_zero
        ld      a, (FS_SECTOR_BUFFER + 0)
        cp      '.'
        jr      nz, fat16_verify_directory_field_fail
        ld      a, (FS_SECTOR_BUFFER + 11)
        cp      0x10
        jr      nz, fat16_verify_directory_field_fail
        ld      hl, (FS_SECTOR_BUFFER + 26)
        ld      de, (FS_MUT_CLUSTER)
        or      a
        sbc     hl, de
        jr      nz, fat16_verify_directory_field_fail
        ld      a, (FS_SECTOR_BUFFER + 32)
        cp      '.'
        jr      nz, fat16_verify_directory_field_fail
        ld      a, (FS_SECTOR_BUFFER + 33)
        cp      '.'
        jr      nz, fat16_verify_directory_field_fail
        ld      a, (FS_SECTOR_BUFFER + 43)
        cp      0x10
        jr      nz, fat16_verify_directory_field_fail
        ld      hl, (FS_SECTOR_BUFFER + 58)
        ld      de, (FS_WRITE_PARENT)
        or      a
        sbc     hl, de
        jr      nz, fat16_verify_directory_field_fail
        ld      hl, FS_SECTOR_BUFFER + 64
        ld      bc, SECTOR_SIZE - 64
        jr      fat16_verify_directory_zero_loop
fat16_verify_directory_all_zero:
        ld      hl, FS_SECTOR_BUFFER
        ld      bc, SECTOR_SIZE
fat16_verify_directory_zero_loop:
        ld      a, (hl)
        or      a
        jr      nz, fat16_verify_directory_zero_fail
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, fat16_verify_directory_zero_loop
        xor     a
        ret
fat16_verify_directory_field_fail:
        ld      a, 0xFF                 ; structured field mismatch
        ld      (FS_VERIFY_INDEX), a
        jr      fat16_verify_directory_fail
fat16_verify_directory_zero_fail:
        ld      a, l                    ; low byte is enough for diagnostics
        ld      (FS_VERIFY_INDEX), a
        xor     a
        ld      (FS_VERIFY_EXPECTED), a
        ld      a, (hl)
        ld      (FS_VERIFY_ACTUAL), a
fat16_verify_directory_fail:
        ld      a, ERR_FS_IO
        ld      (FS_RESULT), a
        ld      hl, FS_TEMP_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        ld      hl, 0
        ld      (FS_MUT_SLOT_OFFSET), hl
        scf
        ret

; HL=path, DE=start directory.
fat16_remove_directory:
        call    fat16_lookup_mut_target
        ret     c
        ld      a, (FS_ENTRY_BUFFER + 11)
        bit     4, a
        jr      z, fat16_rmdir_not_dir
        ld      de, (FS_MUT_CLUSTER)
        ld      a, d
        or      e
        jr      z, fat16_rmdir_not_dir
        call    fat16_dir_open_cluster
fat16_rmdir_scan:
        ld      hl, FS_ENTRY_BUFFER
        call    fat16_dir_read
        jr      c, fat16_rmdir_scan_end
        ld      a, (FS_ENTRY_BUFFER)
        cp      '.'
        jr      nz, fat16_rmdir_not_empty_close
        ld      a, (FS_ENTRY_BUFFER + 1)
        cp      ' '
        jr      z, fat16_rmdir_scan
        cp      '.'
        jr      nz, fat16_rmdir_not_empty_close
        ld      a, (FS_ENTRY_BUFFER + 2)
        cp      ' '
        jr      z, fat16_rmdir_scan
fat16_rmdir_not_empty_close:
        call    fat16_dir_close
        ld      a, ERR_FS_DIR_NOT_EMPTY
        scf
        ret
fat16_rmdir_scan_end:
        push    af
        call    fat16_dir_close
        pop     af
        cp      ERR_FS_EOF
        ret     nz
        call    fat16_mark_mut_deleted
        ret     c
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        ld      hl, (FS_MUT_CLUSTER)
        call    fat16_free_chain
        ret     c
        call    cf_flush_cache
        jp      c, fat16_mut_io_error
        xor     a
        ret
fat16_rmdir_not_dir:
        ld      a, ERR_FS_NOT_DIR
        scf
        ret
