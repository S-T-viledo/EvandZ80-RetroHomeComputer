; Hardware-isolation diagnostic copied from code/cf_card_test. It deliberately
; bypasses FAT16 and the normal Kernel write wrapper.
;
; LBA 00001000h is read into B000h, replaced by 00..FF twice, verified, then
; restored and verified. Power loss between write and restore can corrupt the
; filesystem, so Shell requires an explicit uppercase W before this is called.

CF_DIAG_BACKUP         equ 0xB000

CF_DIAG_TARGET_LBA:    defb 0, 0x10, 0, 0
CF_DIAG_TABLE_PTR:     defw 0
CF_DIAG_ANY_FAILURE:   defb 0
CF_DIAG_LAST_RESULT:   defb 0

cf_write_diag_run:
        ld      hl, 0x1000
        ld      (CF_DIAG_TARGET_LBA), hl
        ld      hl, 0
        ld      (CF_DIAG_TARGET_LBA + 2), hl
        jp      cf_write_diag_common

; Isolate the first FAT sector (partition LBA 800h + reserved 2 sectors).
; This backs up/restores the sector but does not mutate any FAT entry.
cf_write_fat_diag_run:
        xor     a
        ld      (CF_DIAG_ANY_FAILURE), a
        ld      hl, cf_metadata_test_lbas
cf_write_metadata_diag_loop:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      (CF_DIAG_TARGET_LBA), de
        inc     hl
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      (CF_DIAG_TARGET_LBA + 2), de
        inc     hl
        ld      (CF_DIAG_TABLE_PTR), hl
        call    cf_write_diag_common
        jr      c, cf_write_metadata_failed
        call    cf_diag_print_pass
cf_write_metadata_next:
        ld      hl, (CF_DIAG_TABLE_PTR)
        ld      de, cf_metadata_test_lbas_end
        or      a
        sbc     hl, de
        jr      z, cf_write_metadata_done
        ld      hl, (CF_DIAG_TABLE_PTR)
        jr      cf_write_metadata_diag_loop
cf_write_metadata_done:
        ld      a, (CF_DIAG_ANY_FAILURE)
        or      a
        jr      z, cf_write_metadata_all_pass
        ld      a, ERR_CF_DIAG_VERIFY
        scf
        ret
cf_write_metadata_all_pass:
        xor     a
        ret

cf_write_metadata_failed:
        ld      (CF_DIAG_LAST_RESULT), a
        call    cf_diag_print_fail
        ld      a, (CF_DIAG_LAST_RESULT)
        cp      ERR_CF_DIAG_VERIFY
        jr      nz, cf_write_metadata_critical
        ld      a, 1                    ; pattern failed, restore succeeded
        ld      (CF_DIAG_ANY_FAILURE), a
        jr      cf_write_metadata_next
cf_write_metadata_critical:
        scf
        ret

cf_write_diag_common:
        di
        xor     a
        ld      (FS_DIAG_FAILURE), a
        ld      (FS_IO_PHASE), a
        ld      (FS_RESULT), a
        ld      (FS_VERIFY_INDEX), a
        ld      (FS_VERIFY_EXPECTED), a
        ld      (FS_VERIFY_ACTUAL), a
        ld      hl, 0
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      hl, CF_DIAG_TARGET_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
        call    cf_init_8bit
        jp      c, cf_diag_initial_read_fail
        ld      de, CF_DIAG_BACKUP
        call    cf_diag_read_exact
        jp      c, cf_diag_initial_read_fail

        call    cf_diag_fill_pattern
        ld      hl, FS_SECTOR_BUFFER
        call    cf_diag_write_exact
        jr      nc, cf_diag_read_pattern
        ld      a, ERR_CF_DIAG_WRITE
        ld      (FS_DIAG_FAILURE), a
        jr      cf_diag_restore
cf_diag_read_pattern:
        ld      de, FS_SECTOR_BUFFER
        call    cf_diag_read_exact
        jr      nc, cf_diag_verify_pattern
        ld      a, ERR_CF_DIAG_READ
        ld      (FS_DIAG_FAILURE), a
        jr      cf_diag_restore
cf_diag_verify_pattern:
        call    cf_diag_check_pattern
        jr      nc, cf_diag_restore
        ld      a, ERR_CF_DIAG_VERIFY
        ld      (FS_DIAG_FAILURE), a

cf_diag_restore:
        ld      hl, CF_DIAG_BACKUP
        call    cf_diag_write_exact
        jp      c, cf_diag_restore_fail
        ld      de, FS_SECTOR_BUFFER
        call    cf_diag_read_exact
        jp      c, cf_diag_restore_fail
        ld      hl, FS_SECTOR_BUFFER
        ld      de, CF_DIAG_BACKUP
        ld      bc, SECTOR_SIZE
cf_diag_restore_compare:
        ld      a, (de)
        cp      (hl)
        jp      nz, cf_diag_restore_compare_fail
        inc     de
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_diag_restore_compare
        ld      a, (FS_DIAG_FAILURE)
        or      a
        jp      nz, cf_diag_return_failure
        ei
        xor     a
        ret

cf_metadata_test_lbas:
        defb    0x02, 0x08, 0x00, 0x00 ; FAT1 first
        defb    0x03, 0x08, 0x00, 0x00 ; FAT1 second
        defb    0x7D, 0x08, 0x00, 0x00 ; FAT1 middle
        defb    0xF8, 0x08, 0x00, 0x00 ; FAT1 last
        defb    0xF9, 0x08, 0x00, 0x00 ; FAT2 first
        defb    0xFA, 0x08, 0x00, 0x00 ; FAT2 second
        defb    0x74, 0x09, 0x00, 0x00 ; FAT2 middle
        defb    0xEF, 0x09, 0x00, 0x00 ; FAT2 last
cf_metadata_test_lbas_end:

cf_diag_print_pass:
        ld      hl, cf_diag_lba_text
        call    console_puts
        call    cf_diag_print_target_lba
        ld      hl, cf_diag_pass_text
        jp      console_puts

cf_diag_print_fail:
        ld      hl, cf_diag_lba_text
        call    console_puts
        call    cf_diag_print_target_lba
        ld      hl, cf_diag_fail_text
        call    console_puts
        ld      a, (CF_DIAG_LAST_RESULT)
        call    cf_diag_console_hex8
        ld      hl, cf_diag_off_text
        call    console_puts
        ld      a, (FS_MUT_SLOT_OFFSET + 1)
        call    cf_diag_console_hex8
        ld      a, (FS_MUT_SLOT_OFFSET)
        call    cf_diag_console_hex8
        ld      hl, cf_diag_exp_text
        call    console_puts
        ld      a, (FS_VERIFY_EXPECTED)
        call    cf_diag_console_hex8
        ld      hl, cf_diag_got_text
        call    console_puts
        ld      a, (FS_VERIFY_ACTUAL)
        call    cf_diag_console_hex8
        ld      a, 13
        call    console_putc
        ld      a, 10
        jp      console_putc

cf_diag_print_target_lba:
        ld      a, (CF_DIAG_TARGET_LBA + 3)
        call    cf_diag_console_hex8
        ld      a, (CF_DIAG_TARGET_LBA + 2)
        call    cf_diag_console_hex8
        ld      a, (CF_DIAG_TARGET_LBA + 1)
        call    cf_diag_console_hex8
        ld      a, (CF_DIAG_TARGET_LBA)
        jp      cf_diag_console_hex8

cf_diag_console_hex8:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    cf_diag_console_nibble
        pop     af
cf_diag_console_nibble:
        and     0x0F
        cp      10
        jr      c, cf_diag_console_digit
        add     a, 'A' - 10
        jp      console_putc
cf_diag_console_digit:
        add     a, '0'
        jp      console_putc

cf_diag_lba_text:      defm "CFFAT LBA=", 0
cf_diag_pass_text:     defm " PASS", 13, 10, 0
cf_diag_fail_text:     defm " FAIL code=", 0
cf_diag_off_text:      defm " off=", 0
cf_diag_exp_text:      defm " exp=", 0
cf_diag_got_text:      defm " got=", 0
cf_diag_initial_read_fail:
        ei
        ld      a, ERR_CF_DIAG_READ
        scf
        ret
cf_diag_restore_fail:
        ei
        ld      a, ERR_CF_DIAG_RESTORE
        scf
        ret
cf_diag_restore_compare_fail:
        ld      (FS_VERIFY_EXPECTED), a
        ld      a, (hl)
        ld      (FS_VERIFY_ACTUAL), a
        push    hl
        ld      de, FS_SECTOR_BUFFER
        or      a
        sbc     hl, de
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      a, l
        ld      (FS_VERIFY_INDEX), a
        pop     hl
        ld      hl, (CF_DIAG_TARGET_LBA)
        ld      (FS_MUT_SLOT_LBA + 0), hl
        ld      hl, (CF_DIAG_TARGET_LBA + 2)
        ld      (FS_MUT_SLOT_LBA + 2), hl
        ld      a, 0x21                 ; original-sector restore compare
        ld      (FS_IO_PHASE), a
        ld      a, ERR_CF_DIAG_RESTORE_CMP
        ld      (FS_RESULT), a
        ei
        ld      a, ERR_CF_DIAG_RESTORE_CMP
        scf
        ret
cf_diag_return_failure:
        ei
        scf
        ret

cf_diag_set_lba:
        ld      hl, CF_DIAG_TARGET_LBA
        jp      cf_program_lba

; DE=destination. Same command ordering as the proven standalone test.
cf_diag_read_exact:
        push    de
        call    cf_wait_not_busy
        jr      c, cf_diag_read_pop_fail
        call    cf_diag_set_lba
        jr      c, cf_diag_read_pop_fail
        ld      a, ATA_CMD_READ_SECTORS
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_diag_read_pop_fail
        pop     hl
        call    cf_read_512
        call    cf_wait_not_busy
        ret     c
        jp      cf_check_status
cf_diag_read_pop_fail:
        pop     de
        scf
        ret

; HL=source. Keep the isolated command path, but use the hardware-proven
; post-data condition: both BSY and DRQ must clear before readback.
cf_diag_write_exact:
        push    hl
        call    cf_wait_not_busy
        jr      c, cf_diag_write_pop_fail
        call    cf_diag_set_lba
        jr      c, cf_diag_write_pop_fail
        ld      a, ATA_CMD_WRITE_SECTORS
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_diag_write_pop_fail
        pop     hl
        call    cf_diag_write_512
        call    cf_wait_write_complete
        ret     c
        jp      cf_check_status
cf_diag_write_pop_fail:
        pop     hl
        scf
        ret

cf_diag_write_512:
        ld      c, CF_DATA
        ld      b, 0
        otir
        ld      b, 0
        otir
        ret

cf_diag_fill_pattern:
        ld      hl, FS_SECTOR_BUFFER
        ld      bc, SECTOR_SIZE
        xor     a
cf_diag_fill_loop:
        ld      (hl), a
        inc     a
        inc     hl
        dec     bc
        ld      d, a
        ld      a, b
        or      c
        ld      a, d
        jr      nz, cf_diag_fill_loop
        ret

cf_diag_check_pattern:
        ld      hl, FS_SECTOR_BUFFER
        ld      bc, SECTOR_SIZE
        xor     a
cf_diag_check_loop:
        cp      (hl)
        jr      nz, cf_diag_check_fail
        inc     a
        inc     hl
        dec     bc
        ld      d, a
        ld      a, b
        or      c
        ld      a, d
        jr      nz, cf_diag_check_loop
        or      a
        ret
cf_diag_check_fail:
        ld      (FS_VERIFY_EXPECTED), a
        ld      a, (hl)
        ld      (FS_VERIFY_ACTUAL), a
        push    hl
        ld      de, FS_SECTOR_BUFFER
        or      a
        sbc     hl, de
        ld      (FS_MUT_SLOT_OFFSET), hl
        ld      a, l
        ld      (FS_VERIFY_INDEX), a
        pop     hl
        ld      hl, (CF_DIAG_TARGET_LBA)
        ld      (FS_MUT_SLOT_LBA + 0), hl
        ld      hl, (CF_DIAG_TARGET_LBA + 2)
        ld      (FS_MUT_SLOT_LBA + 2), hl
        ld      a, 0x20                 ; raw pattern readback compare
        ld      (FS_IO_PHASE), a
        ld      a, ERR_CF_DIAG_VERIFY
        ld      (FS_RESULT), a
        scf
        ret
