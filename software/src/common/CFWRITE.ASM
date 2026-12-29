; Kernel-only CF media write extension. Include after common/cf_pio.asm.

; HL -> four-byte LBA28, DE -> 512-byte source buffer.
cf_write_sector:
        ; The standalone hardware write test runs with interrupts disabled.
        ; Keep the complete command/data phase equally contiguous: old CF
        ; media may not tolerate a CTC/keyboard ISR pause between data bytes.
        di
        xor     a
        ld      (CF_IO_RESULT), a
        ld      (CF_LAST_ERROR), a
        push    de
        call    cf_wait_not_busy
        jr      c, cf_write_pop_fail
        call    cf_program_lba
        jr      c, cf_write_pop_fail
        ld      a, ATA_CMD_WRITE_SECTORS
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_write_pop_fail
        pop     hl
        call    cf_write_512
        ; After the final data byte, BSY can still be clear briefly while DRQ
        ; remains set (status 58h). Do not issue another command until both
        ; BSY and DRQ are clear; otherwise an apparently successful WRITE can
        ; be interrupted before the card commits the sector.
        call    cf_wait_write_complete
        jr      c, cf_write_command_fail
        call    cf_check_status
        jr      c, cf_write_command_fail
        ei
        xor     a
        ret
cf_write_pop_fail:
        pop     de
cf_write_command_fail:
        ei
        scf
        ret

; HL -> LBA, DE -> 512-byte source. Old media has intermittently reported a
; successful write without retaining the sector. Preserve the source, wait a
; guard interval, read the complete sector back, and retry up to three times.
; Success means all 512 bytes compared equal, not merely ATA status success.
cf_write_sector_verified:
        ld      (CF_VERIFY_SOURCE_PTR), de
        ld      de, CF_VERIFY_LBA
        call    copy_dword
        ; Reserve the source copy below the caller's stack. Calls/interrupts
        ; grow farther downward and cannot overwrite it. This keeps the frozen
        ; 1000h-C7FFh application and FB00h-FFFFh runtime maps intact.
        ld      (CF_VERIFY_OLD_SP), sp
        ld      hl, -SECTOR_SIZE
        add     hl, sp
        ld      sp, hl
        ld      (CF_VERIFY_BUFFER_PTR), hl
        ld      hl, (CF_VERIFY_SOURCE_PTR)
        ld      de, (CF_VERIFY_BUFFER_PTR)
        ld      bc, SECTOR_SIZE
        ldir
        ld      a, 3
        ld      (CF_VERIFY_RETRIES), a
cf_write_verified_retry:
        ld      hl, CF_VERIFY_LBA
        ld      de, (CF_VERIFY_BUFFER_PTR)
        call    cf_write_sector
        jr      c, cf_write_verified_failed_attempt
        call    cf_write_guard_delay
        ld      hl, CF_VERIFY_LBA
        ld      de, FS_SECTOR_BUFFER
        call    cf_read_sector
        jr      c, cf_write_verified_failed_attempt
        ld      hl, FS_SECTOR_BUFFER     ; actual
        ld      de, (CF_VERIFY_BUFFER_PTR) ; expected
        ld      bc, SECTOR_SIZE
cf_write_verified_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, cf_write_verified_mismatch
        inc     de
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_write_verified_compare
        xor     a
        jr      cf_write_verified_return
cf_write_verified_mismatch:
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
        ld      hl, CF_VERIFY_LBA
        ld      de, FS_MUT_SLOT_LBA
        call    copy_dword
cf_write_verified_failed_attempt:
        call    cf_write_guard_delay
        ld      a, (CF_VERIFY_RETRIES)
        dec     a
        ld      (CF_VERIFY_RETRIES), a
        jr      nz, cf_write_verified_retry
        ld      a, ERR_FS_IO
        ld      (CF_IO_RESULT), a
        scf
cf_write_verified_return:
        ld      sp, (CF_VERIFY_OLD_SP)
        ret

; Approximately 20 ms at 7.3728 MHz (count doubled from 0x1000 when the
; crystal went 3.6864 -> 7.3728 MHz so the wall-clock delay is preserved).
; It is deliberately cycle-based so it can be used before/without the CTC
; tick and while recovering from I/O errors.
cf_write_guard_delay:
        push    bc
        ld      bc, 0x2000
cf_write_guard_loop:
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_write_guard_loop
        pop     bc
        ret

cf_write_512:
        ; Two 256-byte block transfers keep the old CF data phase contiguous.
        ; The former scalar loop took about 6.9 ms and left ~13 us between
        ; bytes; some cards silently abandoned writes without setting ERR.
        ld      c, CF_DATA
        ld      b, 0                    ; OTIR count 0 means 256 bytes
        otir
        ld      b, 0
        otir
        ret

cf_wait_write_complete:
        ld      d, 8
cf_wwc_outer:
        ld      bc, 0
cf_wwc_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jp      z, cf_wait_failed
        bit     0, a
        jp      nz, cf_status_failed
        bit     5, a
        jp      nz, cf_status_failed
        bit     7, a                    ; BSY
        jr      nz, cf_wwc_next
        bit     3, a                    ; DRQ must also be clear
        jr      z, cf_wwc_done
cf_wwc_next:
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_wwc_loop
        dec     d
        jr      nz, cf_wwc_outer
        jp      cf_wait_failed
cf_wwc_done:
        ld      (CF_LAST_STATUS), a
        or      a
        ret

cf_flush_cache:
        ld      a, (CF_FLUSH_SUPPORTED)
        or      a
        ret     z
        call    cf_wait_not_busy
        ret     c
        ld      a, ATA_CMD_FLUSH_CACHE
        out     (CF_COMMAND), a
        call    cf_wait_not_busy
        ret     c
        call    cf_check_status
        ret     nc
        ; FLUSH CACHE is optional on older CompactFlash cards. A pure command
        ; abort means all preceding WRITE SECTORS commands completed, but E7h
        ; itself is unsupported. Disable it for the rest of this boot. Any
        ; other ATA error remains fatal.
        ld      a, (CF_LAST_ERROR)
        cp      0x04                    ; ABRT only
        jr      nz, cf_flush_real_error
        xor     a
        ld      (CF_FLUSH_SUPPORTED), a
        ld      (CF_IO_RESULT), a
        ret
cf_flush_real_error:
        ld      a, ERR_CF_STATUS
        scf
        ret

CF_VERIFY_LBA:          defs 4, 0
CF_VERIFY_RETRIES:      defb 0
CF_VERIFY_BUFFER_PTR:   defw 0
CF_VERIFY_OLD_SP:       defw 0
CF_VERIFY_SOURCE_PTR:   defw 0
