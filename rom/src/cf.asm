; CompactFlash polling driver for the ROM loader. All operations here are reads
; except ATA SET FEATURES, which changes transfer mode but does not write media.

cf_init_8bit:
        ld      a, ATA_DEV_CONTROL_SRST
        out     (CF_DEV_CONTROL), a
        ld      b, 0
cf_reset_hold:
        djnz    cf_reset_hold           ; ~0.45 ms at 7.3728 MHz, still far
                                        ; above the microsecond-scale SRST
                                        ; hold requirement; BSY polling below
                                        ; is device-driven, not cycle-based
        xor     a
        out     (CF_DEV_CONTROL), a

        ld      a, CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        call    cf_wait_not_busy
        ret     c

        ld      a, ATA_FEATURE_8BIT
        out     (CF_FEATURES), a
        ld      a, ATA_CMD_SET_FEATURES
        out     (CF_COMMAND), a
        call    cf_wait_not_busy
        ret     c
        jp      cf_check_status

; HL -> four-byte little-endian LBA28, DE -> 512-byte destination buffer.
cf_read_sector:
        push    de
        call    cf_wait_not_busy
        jr      c, cf_read_pop_fail
        call    cf_program_lba
        ld      a, ATA_CMD_READ_SECTORS
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_read_pop_fail
        pop     hl
        call    cf_read_512
        call    cf_wait_not_busy
        ret     c
        jp      cf_check_status
cf_read_pop_fail:
        pop     de
        scf
        ret

cf_program_lba:
        ld      a, 1
        out     (CF_SECCOUNT), a
        ld      a, (hl)
        out     (CF_LBA0), a
        inc     hl
        ld      a, (hl)
        out     (CF_LBA1), a
        inc     hl
        ld      a, (hl)
        out     (CF_LBA2), a
        inc     hl
        ld      a, (hl)
        and     0x0F
        or      CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        ret

cf_read_512:
        ld      bc, SECTOR_SIZE
cf_read_512_loop:
        in      a, (CF_DATA)
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_read_512_loop
        ret

cf_wait_not_busy:
        ld      d, 8
cf_wnb_outer:
        ld      bc, 0
cf_wnb_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jr      z, cf_wait_failed
        bit     7, a
        jr      z, cf_wait_ok
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_wnb_loop
        dec     d
        jr      nz, cf_wnb_outer
        jr      cf_wait_failed

cf_wait_drq:
        ld      d, 8
cf_wdrq_outer:
        ld      bc, 0
cf_wdrq_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jr      z, cf_wait_failed
        bit     0, a
        jr      nz, cf_status_failed
        bit     5, a
        jr      nz, cf_status_failed
        bit     7, a
        jr      nz, cf_wdrq_next
        bit     3, a
        jr      nz, cf_wait_ok
cf_wdrq_next:
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_wdrq_loop
        dec     d
        jr      nz, cf_wdrq_outer
cf_wait_failed:
        call    cf_capture_status_error
        ld      a, ERR_CF_TIMEOUT
        ld      (BOOT_ERROR), a
        scf
        ret

cf_wait_ok:
        ld      (CF_LAST_STATUS), a
        or      a
        ret

cf_check_status:
        in      a, (CF_STATUS)
        ld      (CF_LAST_STATUS), a
        bit     0, a
        jr      nz, cf_status_failed
        bit     5, a
        jr      nz, cf_status_failed
        or      a
        ret
cf_status_failed:
        call    cf_capture_status_error
        ld      a, ERR_CF_STATUS
        ld      (BOOT_ERROR), a
        scf
        ret

cf_capture_status_error:
        in      a, (CF_STATUS)
        ld      (CF_LAST_STATUS), a
        in      a, (CF_ERROR)
        ld      (CF_LAST_ERROR), a
        ret


