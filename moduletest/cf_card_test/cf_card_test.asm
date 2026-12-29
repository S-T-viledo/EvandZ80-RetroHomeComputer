; CompactFlash 8-bit PIO IDENTIFY/read/destructive-write/restore validation.
        org     0x0000
        include "hardware.inc"

reset:
        jp      start
        defs    0x0038 - $, 0xFF
        reti
        defs    0x0066 - $, 0xFF
        retn

start:
        di
        ld      sp, STACK_TOP
        call    sio_a_init
        ld      hl, banner
        call    sio_puts

        call    cf_soft_reset
        ld      a, CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        ld      hl, stage_reset
        call    cf_wait_not_busy_report
        jp      c, fatal_stop

        ; CompactFlash SET FEATURES 01h enables byte-wide transfers on D7-D0.
        ld      a, 0x01
        out     (CF_FEATURES), a
        ld      a, CMD_SET_FEATURE
        out     (CF_COMMAND), a
        ld      hl, stage_8bit
        call    cf_wait_not_busy_report
        jp      c, fatal_stop
        call    cf_check_error
        jp      c, fatal_stop
        ld      hl, mode_ok
        call    sio_puts

        call    cf_identify
        jp      c, fatal_stop
        call    print_identify
        call    validate_test_lba
        jp      c, fatal_stop

        ld      hl, read_text
        call    sio_puts
        call    print_test_lba
        call    sio_crlf
        call    cf_read_test_lba
        jp      c, fatal_stop
        ld      hl, SECTOR_BUFFER
        call    crc16_512
        push    hl
        ld      hl, crc_text
        call    sio_puts
        pop     hl
        call    sio_hex16
        call    sio_crlf

        ; Preserve the original sector before asking for destructive consent.
        ld      hl, SECTOR_BUFFER
        ld      de, BACKUP_BUFFER
        ld      bc, 512
        ldir
        ld      hl, warning_text
        call    sio_puts
        call    sio_getc
        cp      'W'
        jr      z, do_write_test
        ld      hl, skipped_text
        call    sio_puts
        jp      done_stop

do_write_test:
        ld      hl, write_begin
        call    sio_puts
        call    fill_pattern
        ld      hl, SECTOR_BUFFER
        call    cf_write_test_lba
        jp      c, write_failed_restore

        ; Read and compare the test pattern.
        call    cf_read_test_lba
        jp      c, write_failed_restore
        call    verify_pattern
        jr      c, pattern_failed_restore
        ld      hl, write_pass
        call    sio_puts

restore_original:
        ld      hl, restore_text
        call    sio_puts
        ld      hl, BACKUP_BUFFER
        call    cf_write_test_lba
        jp      c, restore_failed
        call    cf_read_test_lba
        jp      c, restore_failed
        ld      hl, SECTOR_BUFFER
        ld      de, BACKUP_BUFFER
        ld      bc, 512
restore_compare:
        ld      a, (de)
        cp      (hl)
        jr      nz, restore_failed
        inc     hl
        inc     de
        dec     bc
        ld      a, b
        or      c
        jr      nz, restore_compare
        ld      hl, restore_pass
        call    sio_puts
        jp      done_stop

write_failed_restore:
        ld      hl, write_fail_text
        call    sio_puts
        jp      restore_original
pattern_failed_restore:
        ld      hl, pattern_fail_text
        call    sio_puts
        jp      restore_original
restore_failed:
        ld      hl, restore_fail_text
        call    sio_puts
        call    cf_print_status_error
        jp      fatal_stop

done_stop:
        ld      hl, done_text
        call    sio_puts
fatal_stop:
        jp      fatal_stop

; --- CF command helpers -----------------------------------------------------
cf_soft_reset:
        ld      a, 0x04
        out     (CF_DEV_CONTROL), a
        ld      b, 0
cf_reset_hold:
        djnz    cf_reset_hold
        xor     a
        out     (CF_DEV_CONTROL), a
        ret

; HL points to a stage name.  Carry set prints status/error on timeout/fault.
cf_wait_not_busy_report:
        push    hl
        call    cf_wait_not_busy
        pop     hl
        ret     nc
        push    af
        ld      de, timeout_prefix
        ex      de, hl
        call    sio_puts
        ex      de, hl
        call    sio_puts
        pop     af
        call    cf_print_status_error_a
        scf
        ret

cf_wait_not_busy:
        ld      d, 8
cf_wnb_outer:
        ld      bc, 0
cf_wnb_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jr      z, cf_wait_fail
        bit     7, a
        jr      z, cf_wait_ok
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_wnb_loop
        dec     d
        jr      nz, cf_wnb_outer
cf_wait_fail:
        in      a, (CF_STATUS)
        scf
        ret
cf_wait_ok:
        or      a
        ret

cf_wait_drq:
        ld      d, 8
cf_wdrq_outer:
        ld      bc, 0
cf_wdrq_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jr      z, cf_wait_fail
        bit     0, a
        jr      nz, cf_wait_fail
        bit     5, a
        jr      nz, cf_wait_fail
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
        jr      cf_wait_fail

cf_check_error:
        in      a, (CF_STATUS)
        bit     0, a
        jr      nz, cf_error_found
        bit     5, a
        jr      nz, cf_error_found
        or      a
        ret
cf_error_found:
        call    cf_print_status_error_a
        scf
        ret

cf_print_status_error:
        in      a, (CF_STATUS)
cf_print_status_error_a:
        push    af
        ld      hl, status_text
        call    sio_puts
        pop     af
        call    sio_hex8
        ld      hl, error_text
        call    sio_puts
        in      a, (CF_ERROR)
        call    sio_hex8
        call    sio_crlf
        ret

cf_identify:
        call    cf_wait_not_busy
        jr      c, identify_fail
        ld      a, CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        ld      a, CMD_IDENTIFY
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, identify_fail
        ld      hl, SECTOR_BUFFER
        call    cf_read_512
        call    cf_wait_not_busy
        jr      c, identify_fail
        call    cf_check_error
        ret
identify_fail:
        ld      hl, identify_fail_text
        call    sio_puts
        call    cf_print_status_error
        scf
        ret

cf_set_test_lba:
        ld      a, 1
        out     (CF_SECCOUNT), a
        ld      a, TEST_LBA_0
        out     (CF_LBA0), a
        ld      a, TEST_LBA_1
        out     (CF_LBA1), a
        ld      a, TEST_LBA_2
        out     (CF_LBA2), a
        ld      a, CF_DRIVE_BASE | (TEST_LBA_3 & 0x0F)
        out     (CF_DRIVE_HEAD), a
        ret

cf_read_test_lba:
        call    cf_wait_not_busy
        jr      c, cf_rw_fail
        call    cf_set_test_lba
        ld      a, CMD_READ
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_rw_fail
        ld      hl, SECTOR_BUFFER
        call    cf_read_512
        call    cf_wait_not_busy
        jr      c, cf_rw_fail
        call    cf_check_error
        ret

; HL = source buffer
cf_write_test_lba:
        push    hl
        call    cf_wait_not_busy
        jr      c, cf_write_pop_fail
        call    cf_set_test_lba
        ld      a, CMD_WRITE
        out     (CF_COMMAND), a
        call    cf_wait_drq
        jr      c, cf_write_pop_fail
        pop     hl
        call    cf_write_512
        call    cf_wait_not_busy
        jr      c, cf_rw_fail
        call    cf_check_error
        ret
cf_write_pop_fail:
        pop     hl
cf_rw_fail:
        call    cf_print_status_error
        scf
        ret

cf_read_512:
        ld      bc, 512
cf_read_loop:
        in      a, (CF_DATA)
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_read_loop
        ret

cf_write_512:
        ld      bc, 512
cf_write_loop:
        ld      a, (hl)
        out     (CF_DATA), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_write_loop
        ret

; --- Data generation, verification, and reporting --------------------------
fill_pattern:
        ld      hl, SECTOR_BUFFER
        ld      bc, 512
        xor     a
fill_pattern_loop:
        ld      (hl), a
        inc     a
        inc     hl
        dec     bc
        ld      d, a
        ld      a, b
        or      c
        ld      a, d
        jr      nz, fill_pattern_loop
        ret

verify_pattern:
        ld      hl, SECTOR_BUFFER
        ld      bc, 512
        xor     a
verify_pattern_loop:
        cp      (hl)
        jr      nz, verify_pattern_fail
        inc     a
        inc     hl
        dec     bc
        ld      d, a
        ld      a, b
        or      c
        ld      a, d
        jr      nz, verify_pattern_loop
        or      a
        ret
verify_pattern_fail:
        scf
        ret

; CRC-16/CCITT-FALSE: input HL=512-byte buffer, output HL=CRC.
crc16_512:
        push    de
        push    bc
        ex      de, hl
        ld      hl, 0xFFFF
        ld      bc, 512
crc_byte:
        ld      a, (de)
        inc     de
        xor     h
        ld      h, a
        push    bc
        ld      b, 8
crc_bit:
        add     hl, hl
        jr      nc, crc_no_xor
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
crc_no_xor:
        djnz    crc_bit
        pop     bc
        dec     bc
        ld      a, b
        or      c
        jr      nz, crc_byte
        pop     bc
        pop     de
        ret

print_identify:
        ld      hl, identify_ok
        call    sio_puts
        ld      hl, model_text
        call    sio_puts
        ld      hl, SECTOR_BUFFER + 54
        ld      b, 20                    ; 20 ATA words = 40 chars
print_model_loop:
        inc     hl
        ld      a, (hl)
        call    sio_putc
        dec     hl
        ld      a, (hl)
        call    sio_putc
        inc     hl
        inc     hl
        djnz    print_model_loop
        ld      a, ']'
        call    sio_putc
        call    sio_crlf
        ld      hl, sectors_text
        call    sio_puts
        ld      a, (SECTOR_BUFFER + 123)
        call    sio_hex8
        ld      a, (SECTOR_BUFFER + 122)
        call    sio_hex8
        ld      a, (SECTOR_BUFFER + 121)
        call    sio_hex8
        ld      a, (SECTOR_BUFFER + 120)
        call    sio_hex8
        call    sio_crlf
        ret

print_test_lba:
        ld      a, TEST_LBA_3
        call    sio_hex8
        ld      a, TEST_LBA_2
        call    sio_hex8
        ld      a, TEST_LBA_1
        call    sio_hex8
        ld      a, TEST_LBA_0
        jp      sio_hex8

; IDENTIFY words 60-61 contain the first invalid LBA.  Require capacity to be
; strictly greater than TEST_LBA before any read or write command is issued.
validate_test_lba:
        ld      a, (SECTOR_BUFFER + 123)
        cp      TEST_LBA_3
        jr      c, test_lba_too_large
        jr      nz, test_lba_valid
        ld      a, (SECTOR_BUFFER + 122)
        cp      TEST_LBA_2
        jr      c, test_lba_too_large
        jr      nz, test_lba_valid
        ld      a, (SECTOR_BUFFER + 121)
        cp      TEST_LBA_1
        jr      c, test_lba_too_large
        jr      nz, test_lba_valid
        ld      a, (SECTOR_BUFFER + 120)
        cp      TEST_LBA_0
        jr      c, test_lba_too_large
        jr      z, test_lba_too_large
test_lba_valid:
        or      a
        ret
test_lba_too_large:
        ld      hl, lba_range_fail
        call    sio_puts
        scf
        ret

banner:
        defb 13,10,"CF 8-BIT PIO IDENTIFY / READ / WRITE-RESTORE TEST",13,10
        defb "ports=10h-17h/18h-1Fh; serial=28800 8N1",13,10,0
stage_reset:          defb "soft reset",0
stage_8bit:           defb "enable 8-bit PIO",0
timeout_prefix:       defb "FAIL/TIMEOUT stage=",0
mode_ok:              defb "8-bit PIO mode PASS",13,10,0
identify_ok:          defb "IDENTIFY PASS",13,10,0
identify_fail_text:   defb "IDENTIFY FAIL",13,10,0
model_text:           defb "model=[",0
sectors_text:         defb "LBA28 sectors=",0
read_text:            defb "READ test LBA=",0
crc_text:             defb "READ PASS CRC16=",0
warning_text:
        defb 13,10,"DESTRUCTIVE WRITE TEST at LBA 00001000",13,10
        defb "Use only a blank/backed-up CF. Power loss can prevent restore.",13,10
        defb "Send uppercase W to write+verify+restore; any other key skips: ",0
skipped_text:         defb 13,10,"WRITE TEST SKIPPED",13,10,0
write_begin:          defb 13,10,"Writing 00..FF pattern...",13,10,0
write_pass:           defb "WRITE+READBACK PATTERN PASS",13,10,0
write_fail_text:      defb "WRITE COMMAND FAIL; attempting restore",13,10,0
pattern_fail_text:    defb "PATTERN VERIFY FAIL; attempting restore",13,10,0
restore_text:         defb "Restoring original sector...",13,10,0
restore_pass:         defb "RESTORE+VERIFY PASS",13,10,0
restore_fail_text:    defb "CRITICAL: ORIGINAL SECTOR RESTORE FAILED",13,10,0
done_text:            defb "CF TEST COMPLETE; hardware RESET to run again",13,10,0
status_text:          defb " STATUS=",0
error_text:           defb " ERROR=",0
lba_range_fail:       defb "FAIL: test LBA is outside reported capacity",13,10,0

        include "serial.inc"
