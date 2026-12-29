; Stable RST 08h dispatcher. Service numbers are append-only in common/abi.inc.
; Services 0..SYS_MOUSE_CLOSE are contiguous, so dispatch is a direct
; indexed jump table instead of a cp-chain. Argument discipline is unchanged:
; the handler receives the caller's HL/DE/BC (and IX/IY) untouched and
; returns through the original stack frame; A ends up holding a table byte
; and F is walk residue -- no handler reads either at entry (the direct-call
; paths inside the kernel already enter handlers with arbitrary A/flags).

kernel_syscall_dispatch:
        cp      SYS_MOUSE_CLOSE + 1
        jr      nc, kernel_sys_unknown
        push    hl                      ; args must survive the walk
        push    de
        ld      h, 0
        ld      l, a
        add     hl, hl
        ld      de, kernel_sys_table
        add     hl, de
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a                    ; HL = handler address
        pop     de                      ; DE back to the caller's value
        ex      (sp), hl                ; HL = arg HL; target now at (SP)
        ret                             ; jumps to the handler, stack clean
kernel_sys_unknown:
        ld      a, ERR_FS_BASE
        scf
        ret

kernel_sys_table:
        dw      kernel_sys_putc                 ; 00 SYS_CONSOLE_PUTC
        dw      console_puts                    ; 01 SYS_CONSOLE_PUTS
        dw      kernel_sys_getc                 ; 02 SYS_CONSOLE_GETC
        dw      kernel_sys_get_ticks            ; 03 SYS_GET_TICKS
        dw      kernel_sys_get_kbd_errors       ; 04 SYS_GET_KBD_ERRORS
        dw      fat16_mount_info                ; 05 SYS_FS_MOUNT_INFO
        dw      fat16_file_open_read            ; 06 SYS_FS_OPEN_READ
        dw      kernel_sys_fs_read              ; 07 SYS_FS_READ
        dw      fat16_file_close                ; 08 SYS_FS_CLOSE
        dw      fat16_dir_open_path             ; 09 SYS_FS_OPENDIR
        dw      fat16_dir_read                  ; 10 SYS_FS_READDIR
        dw      fat16_resolve_dir               ; 11 SYS_FS_RESOLVE_DIR
        dw      fat16_file_create_write         ; 12 SYS_FS_CREATE_WRITE
        dw      fat16_file_write                ; 13 SYS_FS_WRITE
        dw      fat16_file_close_write          ; 14 SYS_FS_CLOSE_WRITE
        dw      fat16_file_abort_write          ; 15 SYS_FS_ABORT_WRITE
        dw      fat16_delete_file               ; 16 SYS_FS_DELETE
        dw      fat16_rename_entry              ; 17 SYS_FS_RENAME
        dw      fat16_make_directory            ; 18 SYS_FS_MKDIR
        dw      fat16_remove_directory          ; 19 SYS_FS_RMDIR
        dw      fat16_io_diagnostic             ; 20 SYS_FS_IO_DIAGNOSTIC
        dw      kernel_sys_unknown              ; 21 retired
        dw      gpu_get_state                   ; 22 SYS_GPU_GET_STATE
        dw      gpu_init                        ; 23 SYS_GPU_INIT
        dw      gpu_clear                       ; 24 SYS_GPU_CLEAR
        dw      gpu_set_cursor                  ; 25 SYS_GPU_SET_CURSOR
        dw      gpu_set_style                   ; 26 SYS_GPU_SET_STYLE
        dw      gpu_putc                        ; 27 SYS_GPU_PUTC
        dw      gpu_write                       ; 28 SYS_GPU_WRITE
        dw      console_clear                   ; 29 SYS_CONSOLE_CLEAR
        dw      kernel_sys_unknown              ; 30 retired
        dw      kernel_sys_app_exec             ; 31 SYS_APP_EXEC
        dw      kernel_sys_app_exit             ; 32 SYS_APP_EXIT
        dw      keyboard_poll                   ; 33 SYS_CONSOLE_POLL
        dw      kernel_sys_dbgputc              ; 34 SYS_DEBUG_PUTC
        dw      gpu_console_init                ; 35 SYS_GPU_CONSOLE_RESET
        dw      kernel_sys_fs_get_cwd           ; 36 SYS_FS_GET_CWD
        dw      kernel_sys_app_get_args         ; 37 SYS_APP_GET_ARGS
        dw      kernel_sys_serial_poll          ; 38 SYS_SERIAL_POLL
        dw      kernel_sys_serial_putc          ; 39 SYS_SERIAL_PUTC
        dw      kernel_soft_reset               ; 40 SYS_SOFT_RESET
        dw      kernel_sys_app_exit_status      ; 41 SYS_APP_EXIT_STATUS
        dw      kernel_sys_gpu2_cmd             ; 42 SYS_GPU2_CMD
        dw      kernel_sys_gpu2_status          ; 43 SYS_GPU2_STATUS
        dw      kernel_sys_gpu2_wait_idle       ; 44 SYS_GPU2_WAIT_IDLE
        dw      kernel_sys_gpu2_page_flip       ; 45 SYS_GPU2_PAGE_FLIP
        dw      kernel_sys_gpu2_mode            ; 46 SYS_GPU2_MODE

        dw      ms_open_sys
        dw      ms_poll_sys
        dw      ms_close_sys

ms_active: defb 0
ms_open_sys:
        call mouse_open
        jr nc,ms_ready
        push af
        call ms_close_sys
        pop af
        ret
ms_ready:
        ld a,1
        ld (ms_active),a
        xor a
        ret
ms_poll_sys:
        ld a,(ms_active)
        or a
        jp z,kernel_sys_unknown
        call mouse_poll
        ret c
        ld a,(mouse_flags)
        ld b,a
        and 7
        ret
ms_cleanup:
        ld a,(ms_active)
        or a
        ret z
ms_close_sys:
        call mouse_close
        xor a
        ld (ms_active),a
        ret

kernel_sys_putc:
        ld      a, e
        call    console_putc
        xor     a
        ret
kernel_sys_dbgputc:
        ; Debug output must never reach the GPU console mirror: the mirror
        ; prints at the hardware cursor, so a game emitting trace markers
        ; through SYS_CONSOLE_PUTC paints them onto its own playfield (and
        ; after 80 of them the cursor wraps onto row 0). Serial only, then.
        ld      a, e
        call    sio_putc
        xor     a
        ret
kernel_sys_getc:
        call    keyboard_getc
        ld      l, a
        ld      h, 0
        xor     a
        ret
kernel_sys_get_ticks:
        di
        ld      hl, TICK_COUNT
        ld      bc, 4
        ldir
        ei
        xor     a
        ret
kernel_sys_get_kbd_errors:
        di
        ld      hl, (PS2_ERRORS)
        ei
        xor     a
        ret
kernel_sys_fs_get_cwd:
        ld      hl, (EXEC_START_DIR)
        xor     a
        ret
kernel_sys_app_get_args:
        ; Copy a bounded, NUL-terminated private argument string. The caller
        ; supplies HL=destination and BC=capacity; no application pointer is
        ; retained by the kernel after this call.
        ld      a, b
        or      c
        jr      z, kernel_sys_app_args_done
        push    hl
        ld      hl, EXEC_ARGS
        pop     de
        dec     bc
kernel_sys_app_args_loop:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        or      a
        jr      z, kernel_sys_app_args_done
        ld      a, b
        or      c
        jr      z, kernel_sys_app_args_force_end
        dec     bc
        jr      kernel_sys_app_args_loop
kernel_sys_app_args_force_end:
        xor     a
        ld      (de), a
kernel_sys_app_args_done:
        xor     a
        ret
kernel_sys_serial_poll:
        in      a, (SIO_A_CTRL)
        and     SIO_RR0_RX_AVAIL
        jr      z, kernel_sys_serial_empty
        in      a, (SIO_A_DATA)
        ld      l, a
        ld      h, 0
        ld      a, 1
        or      a
        ret
kernel_sys_serial_empty:
        xor     a
        ld      hl, 0
        ret
kernel_sys_serial_putc:
        ld      a, e
        call    sio_putc
        xor     a
        ret
kernel_soft_reset:
        di
        ; SYS_APP_EXIT normally clears EXEC_ACTIVE, but RESET is intentionally
        ; callable while an application is active. Clear every single-task
        ; execution handle before re-entering the boot path, otherwise the
        ; automatic TRANSFER launch would return ERR_APP_ACTIVE (64h).
        xor     a
        ld      (EXEC_ACTIVE), a
        ld      (FS_FILE_OPEN), a
        ld      (FS_WRITE_OPEN), a
        ld      (FS_DIR_OPEN), a
        ld      sp, KERNEL_STACK_TOP
        jp      kernel_entry

kernel_sys_fs_read:
        ex      de, hl                   ; internal reader uses DE=destination
        jp      fat16_file_read

fat16_io_diagnostic:
        ld      a, (FS_IO_PHASE)
        ld      (hl), a
        inc     hl
        ld      a, (FS_CF_STATUS)
        ld      (hl), a
        inc     hl
        ld      a, (FS_CF_ERROR)
        ld      (hl), a
        inc     hl
        ld      a, (FS_RESULT)
        ld      (hl), a
        inc     hl
        ld      a, (FS_VERIFY_INDEX)
        ld      (hl), a
        inc     hl
        ld      a, (FS_VERIFY_EXPECTED)
        ld      (hl), a
        inc     hl
        ld      a, (FS_VERIFY_ACTUAL)
        ld      (hl), a
        inc     hl
        ex      de, hl
        ld      hl, FS_MUT_SLOT_LBA
        call    copy_dword
        ld      hl, (FS_MUT_SLOT_OFFSET)
        ex      de, hl
        ld      (hl), e
        inc     hl
        ld      (hl), d
        xor     a
        ret
