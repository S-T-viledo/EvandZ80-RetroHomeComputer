; Optional Stage 3B Tang Nano text GPU driver.
; Polling only: current hardware has no functional WAIT/interrupt protocol.
; GPU calls are main-context only and must never be made from an ISR.

GPU_POLL_LIMIT          equ 0xFFFF

; Initialized data is part of the kernel payload. No fixed runtime RAM address
; is consumed, preserving FB00h-FFFFh for the existing filesystem/IM2 state.
GPU_AVAILABLE:          defb 0
GPU_LAST_STATUS:        defb 0
GPU_EXPECTED_COMMAND:   defb 0
GPU_ARG0:               defb 0
GPU_ARG1:               defb 0
GPU_ARG2:               defb 0
GPU_CONSOLE_ESC:        defb 0          ; 0=normal, 1=ESC, 2=CSI

gpu_read_status:
        in      a, (GPU_STATUS)
        ld      (GPU_LAST_STATUS), a
        ret

; Wait for signature + ready while allowing sticky error/pending so CANCEL can
; recover an interrupted transaction. Carry+A report a stable GPU error code.
gpu_wait_available:
        ld      bc, GPU_POLL_LIMIT
gpu_wait_available_loop:
        call    gpu_read_status
        ld      d, a
        and     0xB8                    ; signature plus reserved bits
        cp      GPU_STATUS_SIGNATURE
        jr      nz, gpu_wait_available_next
        ld      a, d
        and     GPU_STATUS_BUSY | GPU_STATUS_READY
        cp      GPU_STATUS_READY
        jr      z, gpu_wait_available_ok
gpu_wait_available_next:
        dec     bc
        ld      a, b
        or      c
        jr      nz, gpu_wait_available_loop
        ld      a, (GPU_LAST_STATUS)
        and     0xB8
        cp      GPU_STATUS_SIGNATURE
        ld      a, ERR_GPU_INTERFACE
        jr      nz, gpu_return_error
        ld      a, ERR_GPU_TIMEOUT
        jr      gpu_return_error
gpu_wait_available_ok:
        xor     a
        ret

gpu_wait_idle:
        call    gpu_wait_available
        ret     c
        ld      a, (GPU_LAST_STATUS)
        bit     6, a
        ld      a, ERR_GPU_FAULT
        jr      nz, gpu_return_error
        ld      a, (GPU_LAST_STATUS)
        bit     2, a
        ld      a, ERR_GPU_PROTOCOL
        jr      nz, gpu_return_error
        xor     a
        ret

gpu_return_error:
        scf
        ret

; Allow synchronized write acceptance and completion before the next protocol
; decision. This is not the FPGA write-capture fix; the corrected bitstream
; performs that internally. It only avoids reading an old state immediately
; after a command with no visible pending phase, such as CANCEL/CLEAR.
gpu_bus_settle:
        push    bc
        ld      b, 16
gpu_bus_settle_loop:
        djnz    gpu_bus_settle_loop
        pop     bc
        ret

gpu_require:
        ld      a, (GPU_AVAILABLE)
        or      a
        ret     nz
        ld      a, ERR_GPU_NOT_PRESENT
        scf
        ret

; Public initialization. A missing/faulted GPU is optional and never prevents
; kernel boot; the caller chooses whether to report the returned error.
gpu_init:
        xor     a
        ld      (GPU_AVAILABLE), a
        ld      (GPU_CONSOLE_ESC), a
        call    gpu_wait_available
        ret     c
        ld      a, GPU_CMD_CANCEL
        out     (GPU_COMMAND), a
        call    gpu_bus_settle
        call    gpu_wait_idle
        ret     c
        ld      a, 1
        ld      (GPU_AVAILABLE), a
        xor     a
        ret

; A=expected command. Wait until register 41h confirms command acceptance.
gpu_wait_pending:
        ld      (GPU_EXPECTED_COMMAND), a
        ld      bc, GPU_POLL_LIMIT
gpu_wait_pending_loop:
        call    gpu_read_status
        bit     6, a
        ld      a, ERR_GPU_FAULT
        jr      nz, gpu_return_error
        ld      a, (GPU_LAST_STATUS)
        bit     7, a
        ld      a, ERR_GPU_INTERFACE
        jr      z, gpu_return_error
        in      a, (GPU_PENDING)
        ld      d, a
        ld      a, (GPU_EXPECTED_COMMAND)
        cp      d
        jr      z, gpu_wait_pending_ok
        dec     bc
        ld      a, b
        or      c
        jr      nz, gpu_wait_pending_loop
        ld      a, ERR_GPU_TIMEOUT
        jr      gpu_return_error
gpu_wait_pending_ok:
        xor     a
        ret

; A=opcode. The command is accepted only from a known idle interface.
gpu_begin_command:
        ld      (GPU_EXPECTED_COMMAND), a
        call    gpu_require
        ret     c
        call    gpu_wait_idle
        ret     c
        ld      a, (GPU_EXPECTED_COMMAND)
        out     (GPU_COMMAND), a
        call    gpu_bus_settle
        ld      a, (GPU_EXPECTED_COMMAND)
        jp      gpu_wait_pending

gpu_clear:
        call    gpu_require
        ret     c
        call    gpu_wait_idle
        ret     c
        ld      a, GPU_CMD_CLEAR
        out     (GPU_COMMAND), a
        call    gpu_bus_settle
        jp      gpu_wait_idle

; D=column, E=row. Preserve BC/DE/HL for the public ABI.
gpu_set_cursor:
        ld      a, d
        ld      (GPU_ARG0), a
        ld      a, e
        ld      (GPU_ARG1), a
        push    bc
        push    de
        push    hl
        ld      a, GPU_CMD_SET_CURSOR
        call    gpu_begin_command
        jr      c, gpu_set_cursor_done
        ld      a, (GPU_ARG0)
        out     (GPU_DATA), a
        call    gpu_bus_settle
        ld      a, (GPU_ARG1)
        out     (GPU_DATA), a
        call    gpu_bus_settle
        call    gpu_wait_idle
gpu_set_cursor_done:
        pop     hl
        pop     de
        pop     bc
        ret

; Internal: A=opcode, E=parameter. Preserves BC/DE/HL.
gpu_command_byte:
        ld      (GPU_EXPECTED_COMMAND), a
        ld      a, e
        ld      (GPU_ARG0), a
        push    bc
        push    de
        push    hl
        ld      a, (GPU_EXPECTED_COMMAND)
        call    gpu_begin_command
        jr      c, gpu_command_byte_done
        ld      a, (GPU_ARG0)
        out     (GPU_DATA), a
        call    gpu_bus_settle
        call    gpu_wait_idle
gpu_command_byte_done:
        pop     hl
        pop     de
        pop     bc
        ret

; D=foreground, E=background, C=attributes. No partial rollback is attempted;
; a failure is reported and SYS_GPU_INIT can recover the protocol state.
gpu_set_style:
        ld      a, d
        ld      (GPU_ARG0), a
        ld      a, e
        ld      (GPU_ARG1), a
        ld      a, c
        ld      (GPU_ARG2), a
        push    bc
        push    de
        push    hl
        ld      a, (GPU_ARG0)
        ld      e, a
        ld      a, GPU_CMD_SET_FG
        call    gpu_command_byte
        jr      c, gpu_set_style_done
        ld      a, (GPU_ARG1)
        ld      e, a
        ld      a, GPU_CMD_SET_BG
        call    gpu_command_byte
        jr      c, gpu_set_style_done
        ld      a, (GPU_ARG2)
        ld      e, a
        ld      a, GPU_CMD_SET_ATTR
        call    gpu_command_byte
gpu_set_style_done:
        pop     hl
        pop     de
        pop     bc
        ret

; E=raw glyph byte. The FPGA advances and wraps its hardware cursor.
gpu_putc:
        push    bc
        push    de
        push    hl
        call    gpu_require
        jr      c, gpu_putc_done
        call    gpu_wait_idle
        jr      c, gpu_putc_done
        ld      a, e
        out     (GPU_CHARACTER), a
        call    gpu_bus_settle
        call    gpu_wait_idle
gpu_putc_done:
        pop     hl
        pop     de
        pop     bc
        ret

; HL=raw glyph bytes, BC=16-bit count. Zero count writes nothing. The direct
; stream is the proven fast path; no CR/LF, ANSI, clipping, or scrolling policy.
; Full 256-byte chunks go through OTIR (16 T/byte, a full-screen flush fits
; inside one frame) and the remainder through one more OTIR; OTIR stops at
; B=0 by itself, so the counters can never run away. The port's high half
; (outi/otir's counting B) is ignored by the FPGA decode.
gpu_write:
        push    bc
        push    hl
        call    gpu_require
        jr      c, gpu_write_prepare_failed
        call    gpu_wait_idle
        jr      c, gpu_write_prepare_failed
        pop     hl
        pop     bc
gpu_write_chunk:
        ld      a, b
        or      a
        jr      z, gpu_write_tail
        push    bc
        ld      c, GPU_CHARACTER
        ld      b, 0                   ; OTIR: B=0 means exactly 256 bytes
        otir
        pop     bc
        dec     b
        jr      gpu_write_chunk
gpu_write_tail:
        ld      a, c
        or      a
        jr      z, gpu_write_done
        ld      c, GPU_CHARACTER
        ld      b, a
        otir                           ; emits exactly A bytes
gpu_write_done:
        call    gpu_bus_settle
        jp      gpu_wait_idle
gpu_write_prepare_failed:
        pop     hl
        pop     bc
        ret

; HL=destination for status,pending,column,row. Preserve caller HL.
gpu_get_state:
        call    gpu_require
        ret     c
        push    hl
        in      a, (GPU_STATUS)
        ld      (hl), a
        inc     hl
        in      a, (GPU_PENDING)
        ld      (hl), a
        inc     hl
        in      a, (GPU_COLUMN)
        ld      (hl), a
        inc     hl
        in      a, (GPU_ROW)
        ld      (hl), a
        pop     hl
        xor     a
        ret
