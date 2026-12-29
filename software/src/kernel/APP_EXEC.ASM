; Application exec support for the V1 ABI (services 31/32). SYS_APP_EXEC
; validates a Z8AP file with the same rules the frozen ROM applies to OS.BIN,
; loads the payload at APP_LOAD_BASE, clears BSS, and enters the application
; with SP=APP_STACK_TOP. The caller's RST 08h return address stays on the
; caller's stack; SYS_APP_EXIT restores that saved SP and RETs, so control
; resumes in the caller right after the exec call (plan section 11).
;
; V1 exec is non-reentrant and uses the single FAT16 read handle. The read
; handle is closed on every exit path. Applications must end through
; SYS_APP_EXIT; they must not use the alternate register set (PS/2 ISR owner)
; and must not touch kernel-private memory.

EXEC_PAYLOAD_SIZE:      defw 0
EXEC_BSS_SIZE:          defw 0
EXEC_ENTRY_OFFSET:      defw 0
EXEC_EXPECTED_CRC:      defw 0
EXEC_CRC_STATE:         defw 0
EXEC_LOADED_TOTAL:      defw 0
EXEC_ACTIVE:            defb 0
EXEC_SAVED_SP:          defw 0
EXEC_START_DIR:         defw 0          ; directory inherited from Shell RUN
EXEC_ARG_PTR:           defw 0          ; Shell pointer to text after app path
EXEC_ARGS:              defs 64, 0
EXEC_HEADER:            defs BIN_HEADER_SIZE, 0

; HL=path, DE=start directory cluster. On success this service does not
; return. On failure: carry set, A=FS or ERR_APP_* error, caller intact.
kernel_sys_app_exec:
        push    hl
        ld      a, (EXEC_ACTIVE)
        or      a
        jr      nz, app_exec_busy
        ld      (EXEC_START_DIR), de
        ld      (EXEC_ARG_PTR), bc
        ; Defensive CTC teardown: a crashed or careless application may have
        ; left CH1/CH3 armed (CH3 is the app-installable mouse clock input).
        ; Reset them BEFORE loading the new payload, while the previous app's
        ; ISR is still intact, so no interrupt can fire into freshly loaded
        ; bytes. CH0 (tick) and CH2 (keyboard) are kernel-owned and untouched.
        ld      a, CTC_CHANNEL_RESET
        out     (CTC_CH1), a
        out     (CTC_CH3), a
        call    app_exec_load
        jr      c, app_exec_load_failed
        call    app_exec_copy_args
        pop     hl
        ld      (EXEC_SAVED_SP), sp
        ld      a, 1
        ld      (EXEC_ACTIVE), a
        ld      sp, APP_STACK_TOP
        call    keyboard_flush          ; no stale key from the Shell command line
        ld      hl, (EXEC_ENTRY_OFFSET)
        ld      de, APP_LOAD_BASE
        add     hl, de
        jp      (hl)

; Copy the Shell's argument tail before switching to the application stack.
; BC=0 means RUN supplied no argument. The Shell line remains at 0100h while
; the loader runs, but the application must receive a private copy.
app_exec_copy_args:
        ld      hl, (EXEC_ARG_PTR)
        ld      a, h
        or      l
        jr      z, app_exec_args_empty
        ld      de, EXEC_ARGS
        ld      b, 63
app_exec_copy_args_loop:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        or      a
        jr      z, app_exec_copy_args_done
        djnz    app_exec_copy_args_loop
        xor     a
        ld      (de), a
        ret
app_exec_args_empty:
        xor     a
        ld      (EXEC_ARGS), a
app_exec_copy_args_done:
        ret
app_exec_busy:
        pop     hl
        ld      a, ERR_APP_ACTIVE
        scf
        ret
app_exec_load_failed:
        pop     hl
        ret                             ; A and carry come from app_exec_load

; HL=path, DE=start directory cluster. Carry clear when the application is
; loaded and validated; carry set with A=error otherwise (handle closed).
app_exec_load:
        call    fat16_file_open_read
        jp      c, app_exec_fail_close
        ; The directory size must equal header + payload and fit one bank.
        ld      a, (FS_FILE_SIZE + 2)
        ld      b, a
        ld      a, (FS_FILE_SIZE + 3)
        or      b
        jr      nz, app_exec_size_bad
        ld      de, EXEC_HEADER
        ld      bc, BIN_HEADER_SIZE
        call    fat16_file_read
        jp      c, app_exec_fail_close
        ld      a, l
        cp      BIN_HEADER_SIZE
        jr      nz, app_exec_size_bad
        ld      a, h
        or      a
        jr      nz, app_exec_size_bad
        call    app_exec_validate_header
        jp      c, app_exec_fail_close
        call    app_exec_read_payload
        jp      c, app_exec_fail_close
        call    fat16_file_close
        call    app_exec_clear_bss
        xor     a
        ret

app_exec_size_bad:
        ld      a, ERR_APP_FILE_SIZE
        scf
        jp      app_exec_fail_close
app_exec_validate_header:
        ld      a, (EXEC_HEADER + 0)
        cp      APP_MAGIC_0
        jp nz, app_exec_header_bad
        ld      a, (EXEC_HEADER + 1)
        cp      APP_MAGIC_1
        jp nz, app_exec_header_bad
        ld      a, (EXEC_HEADER + 2)
        cp      APP_MAGIC_2
        jp nz, app_exec_header_bad
        ld      a, (EXEC_HEADER + 3)
        cp      APP_MAGIC_3
        jp nz, app_exec_header_bad
        ld      a, (EXEC_HEADER + BIN_OFF_VERSION)
        cp      BIN_FORMAT_VERSION
        jp nz, app_exec_header_bad
        ld      a, (EXEC_HEADER + BIN_OFF_HEADER_SIZE)
        cp      BIN_HEADER_SIZE
        jp nz, app_exec_header_bad
        ; Flags/reserved word must be zero, matching the ROM's OS.BIN rule.
        ld      a, (EXEC_HEADER + BIN_OFF_FLAGS)
        ld      b, a
        ld      a, (EXEC_HEADER + BIN_OFF_FLAGS + 1)
        or      b
        jp nz, app_exec_header_bad
        ld      hl, (EXEC_HEADER + BIN_OFF_PAYLOAD_SIZE)
        ld      a, h
        or      l
        jp z, app_exec_header_bad
        ld      de, (FS_FILE_SIZE)
        push    de
        pop     hl
        ld      de, BIN_HEADER_SIZE
        or      a
        sbc     hl, de
        jr      c, app_exec_size_bad2
        ld      de, (EXEC_HEADER + BIN_OFF_PAYLOAD_SIZE)
        or      a
        sbc     hl, de
        jr      nz, app_exec_size_bad2
        ld      hl, (EXEC_HEADER + BIN_OFF_PAYLOAD_SIZE)
        ld      (EXEC_PAYLOAD_SIZE), hl
        ld      hl, (EXEC_HEADER + BIN_OFF_ENTRY_OFFSET)
        ld      de, (EXEC_PAYLOAD_SIZE)
        or      a
        sbc     hl, de
        jp nc, app_exec_header_bad
        ld      hl, (EXEC_HEADER + BIN_OFF_ENTRY_OFFSET)
        ld      (EXEC_ENTRY_OFFSET), hl
        ld      hl, (EXEC_PAYLOAD_SIZE)
        ld      de, (EXEC_HEADER + BIN_OFF_BSS_SIZE)
        add     hl, de
        jr      c, app_exec_too_large
        ld      de, APP_LOAD_LIMIT - APP_LOAD_BASE
        or      a
        sbc     hl, de
        jr      nc, app_exec_too_large
        ld      hl, (EXEC_HEADER + BIN_OFF_BSS_SIZE)
        ld      (EXEC_BSS_SIZE), hl
        ld      hl, (EXEC_HEADER + BIN_OFF_CRC16)
        ld      (EXEC_EXPECTED_CRC), hl
        xor     a
        ret
app_exec_header_bad:
        ld      a, ERR_APP_HEADER
        scf
        ret
app_exec_size_bad2:
        ld      a, ERR_APP_FILE_SIZE
        scf
        ret
app_exec_too_large:
        ld      a, ERR_APP_TOO_LARGE
        scf
        ret

; Stream the payload to APP_LOAD_BASE while computing CRC-16/CCITT-FALSE,
; then compare it against the header value.
app_exec_read_payload:
        ld      hl, 0xFFFF               ; CRC-16/CCITT-FALSE initial value
        ld      (EXEC_CRC_STATE), hl
        ld      hl, 0
        ld      (EXEC_LOADED_TOTAL), hl
app_exec_read_loop:
        ld      de, (EXEC_LOADED_TOTAL)
        ld      hl, APP_LOAD_BASE
        add     hl, de
        ex      de, hl                   ; DE = payload destination
        ld      bc, SECTOR_SIZE
        call    fat16_file_read          ; HL = bytes read; DE is clobbered
        ret     c
        ld      a, h
        or      l
        jr      z, app_exec_read_short
        push    hl                       ; chunk length
        ld      de, (EXEC_LOADED_TOTAL)
        add     hl, de
        ld      (EXEC_LOADED_TOTAL), hl  ; commit the new running total
        pop     de                       ; DE = chunk length
        or      a
        sbc     hl, de                   ; HL = offset of the chunk start
        ld      bc, APP_LOAD_BASE        ; keep DE = length for the CRC loop
        add     hl, bc                   ; HL = chunk start address
app_exec_crc_chunk:
        ld      a, (hl)
        call    app_exec_crc_byte
        inc     hl
        dec     de
        ld      a, d
        or      e
        jr      nz, app_exec_crc_chunk
        ld      de, (EXEC_PAYLOAD_SIZE)
        ld      hl, (EXEC_LOADED_TOTAL)
        or      a
        sbc     hl, de
        jr      nz, app_exec_read_loop
        ; Whole payload is on target; verify the CRC.
        ld      hl, (EXEC_CRC_STATE)
        ld      de, (EXEC_EXPECTED_CRC)
        or      a
        sbc     hl, de
        ret     z
        ld      a, ERR_APP_CRC
        scf
        ret
app_exec_read_short:
        ld      a, ERR_APP_FILE_SIZE
        scf
        ret

; A = byte. Advances the 16-bit CRC-16/CCITT-FALSE in EXEC_CRC_STATE. The
; bit order and polynomial match the ROM loader and the PC-side packers.
app_exec_crc_byte:
        push    af
        push    bc
        push    de
        push    hl
        ld      e, a
        ld      hl, (EXEC_CRC_STATE)
        ld      a, e
        xor     h
        ld      h, a
        ld      b, 8
app_exec_crc_bit:
        add     hl, hl
        jr      nc, app_exec_crc_no_xor
        ld      a, h
        xor     0x10
        ld      h, a
        ld      a, l
        xor     0x21
        ld      l, a
app_exec_crc_no_xor:
        djnz    app_exec_crc_bit
        ld      (EXEC_CRC_STATE), hl
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Zero the BSS that follows the payload inside the application region.
app_exec_clear_bss:
        ld      hl, (EXEC_PAYLOAD_SIZE)
        ld      de, APP_LOAD_BASE
        add     hl, de
        ld      de, (EXEC_BSS_SIZE)
app_exec_bss_loop:
        ld      a, d
        or      e
        ret     z
        ld      (hl), 0
        inc     hl
        dec     de
        jr      app_exec_bss_loop

app_exec_fail_close:
        push    af
        call    fat16_file_close
        pop     af
        scf
        ret

; Service 32. Restore the caller's saved SP (which still holds the RST 08h
; return address from SYS_APP_EXEC) and return into it.
kernel_sys_app_exit:
        ld      a, (EXEC_ACTIVE)
        or      a
        jr      z, kernel_sys_app_exit_none
        xor     a
        ld      (EXEC_ACTIVE), a
        call    ms_cleanup
        ld      sp, (EXEC_SAVED_SP)
        ret
kernel_sys_app_exit_none:
        ld      a, ERR_APP_ACTIVE
        scf
        ret

; Explicit tool status, without changing the legacy APP_EXIT convention.
kernel_sys_app_exit_status:
        ld      a, (EXEC_ACTIVE)
        or      a
        jr      z, kernel_sys_app_exit_none
        xor     a
        ld      (EXEC_ACTIVE), a
        call    ms_cleanup
        ld      sp, (EXEC_SAVED_SP)
        ld      a, e
        or      a
        ret     z
        scf
        ret
