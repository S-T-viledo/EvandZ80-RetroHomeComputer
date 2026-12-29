; Stage 3B text driver. Requires hardware.inc. No OS services or interrupts.
;
; Public routines preserve BC/DE/HL/IX/IY. AF is volatile.
; Success: Carry=0. Failure: Carry=1, A=GPU_ERR_*, gpu_last_error=A.
; gpu_last_status retains the most recent status sample, including failures.
; The caller owns the GPU for each complete call: do not access it from an ISR.
; Strings are raw glyph bytes: there is no CR/LF, ANSI, or scrolling policy.

gpu_read_status:
        in      a, (GPU_STATUS)
        ld      (gpu_last_status), a
        ret

; Internal: wait for ready, allowing sticky error/pending so CANCEL can recover.
; Reject reserved status bits as well as a missing signature (00h/FFh bus).
gpu_wait_available:
        push    de
        ld      de, GPU_POLL_LIMIT
gpu_wait_loop:
        call    gpu_read_status
        and     0xB8
        cp      0x80
        jr      nz, gpu_wait_next
        ld      a, (gpu_last_status)
        and     0x03
        cp      0x01
        jr      z, gpu_wait_ok
gpu_wait_next:
        dec     de
        ld      a, d
        or      e
        jr      nz, gpu_wait_loop
        pop     de
        ld      a, (gpu_last_status)
        and     0xB8
        cp      0x80
        ld      a, GPU_ERR_INTERFACE
        jr      nz, gpu_error
        ld      a, GPU_ERR_TIMEOUT
        jr      gpu_error
gpu_wait_ok:
        pop     de
        or      a
        ret

gpu_wait_idle:
        call    gpu_wait_available
        ret     c
        ld      a, (gpu_last_status)
        bit     6, a
        jr      nz, gpu_sticky_error
        bit     2, a
        jr      nz, gpu_pending_error
        xor     a
        ld      (gpu_last_error), a
        ret
gpu_sticky_error:
        ld      a, GPU_ERR_STICKY
        jr      gpu_error
gpu_pending_error:
        ld      a, GPU_ERR_PENDING
gpu_error:
        ld      (gpu_last_error), a
        scf
        ret

; Confirm command acceptance before putting its first parameter on the bus.
gpu_wait_pending:
        push    bc
        push    de
        ld      bc, GPU_POLL_LIMIT
gpu_pending_loop:
        call    gpu_read_status
        bit     6, a
        jr      nz, gpu_wait_pending_sticky
        bit     7, a
        jr      z, gpu_wait_pending_interface
        in      a, (GPU_PENDING)
        ld      d, a
        ld      a, (gpu_expected_command)
        cp      d
        jr      z, gpu_pending_ok
        dec     bc
        ld      a, b
        or      c
        jr      nz, gpu_pending_loop
        ld      a, GPU_ERR_TIMEOUT
        jr      gpu_wait_pending_error
gpu_wait_pending_sticky:
        ld      a, GPU_ERR_STICKY
        jr      gpu_wait_pending_error
gpu_wait_pending_interface:
        ld      a, GPU_ERR_INTERFACE
gpu_wait_pending_error:
        pop     de
        pop     bc
        ld      (gpu_last_error), a
        scf
        ret
gpu_pending_ok:
        pop     de
        pop     bc
        xor     a
        ret

; No software-controlled reset line exists on the Z80 bus. Wait for the
; FPGA's own initialization, then cancel any partial command / sticky error.
gpu_init:
gpu_cancel:
        call    gpu_wait_available
        ret     c
        xor     a
        out     (GPU_COMMAND), a
        jp      gpu_wait_idle

; Internal: A=opcode. Preserve the opcode across the pre-command status check.
gpu_begin:
        push    af
        call    gpu_wait_idle
        jr      c, gpu_begin_failed
        pop     af
        out     (GPU_COMMAND), a
        or      a
        ret
gpu_begin_failed:
        pop     af
        ld      a, (gpu_last_error)
        scf
        ret

gpu_clear:
        ld      a, GPU_CMD_CLEAR
        call    gpu_begin
        ret     c
        ; IN follows CALL/RET instructions, well beyond the FPGA write CDC
        ; latency at the supported Z80 clock. Poll through the entire clear.
        jp      gpu_wait_idle

; D=column, E=row (unsigned, FPGA clamps to 79/29).
gpu_set_cursor:
        ld      a, GPU_CMD_CURSOR
        ld      (gpu_expected_command), a
        call    gpu_begin
        ret     c
        call    gpu_wait_pending
        ret     c
        ld      a, d
        out     (GPU_DATA), a
        ld      a, e
        out     (GPU_DATA), a
        jp      gpu_wait_idle

; A=RGB332 or attributes, respectively.
gpu_set_foreground:
        push    de
        ld      e, a
        ld      a, GPU_CMD_FG
        call    gpu_parameter_command
        pop     de
        ret
gpu_set_background:
        push    de
        ld      e, a
        ld      a, GPU_CMD_BG
        call    gpu_parameter_command
        pop     de
        ret
gpu_set_attributes:
        push    de
        ld      e, a
        ld      a, GPU_CMD_ATTR
        call    gpu_parameter_command
        pop     de
        ret

; A=glyph byte, sent using command 06h (also test the command-based path).
gpu_command_char:
        push    de
        ld      e, a
        ld      a, GPU_CMD_CHAR
        call    gpu_parameter_command
        pop     de
        ret
gpu_parameter_command:
        ld      (gpu_expected_command), a
        call    gpu_begin
        ret     c
        call    gpu_wait_pending
        ret     c
        ld      a, e
        out     (GPU_DATA), a
        jp      gpu_wait_idle

; A=glyph byte, sent to the direct character port.
gpu_putc:
        push    af
        call    gpu_wait_idle
        jr      c, gpu_begin_failed
        pop     af
        out     (GPU_CHARACTER), a
        jp      gpu_wait_idle

; HL=zero-terminated raw string. No 255-byte limit; zero is not displayed.
gpu_puts:
        call    gpu_wait_idle
        ret     c
        push    hl
gpu_puts_loop:
        ld      a, (hl)
        or      a
        jr      z, gpu_puts_done
        out     (GPU_CHARACTER), a
        inc     hl
        jr      gpu_puts_loop
gpu_puts_done:
        pop     hl
        jp      gpu_wait_idle

; HL=buffer, BC=16-bit count. Zero count sends nothing, including no glyph 00h.
gpu_write:
        call    gpu_wait_idle
        ret     c
        push    bc
        push    hl
gpu_write_loop:
        ld      a, b
        or      c
        jr      z, gpu_write_done
        ld      a, (hl)
        out     (GPU_CHARACTER), a
        inc     hl
        dec     bc
        jr      gpu_write_loop
gpu_write_done:
        pop     hl
        pop     bc
        jp      gpu_wait_idle

; HL=buffer, B=8-bit length, command 07h. B=0 is an empty string, not 256.
gpu_write_string:
        ld      a, GPU_CMD_STRING
        ld      (gpu_expected_command), a
        call    gpu_begin
        ret     c
        call    gpu_wait_pending
        ret     c
        push    bc
        push    hl
        ld      a, b
        out     (GPU_DATA), a
        or      a
        jr      z, gpu_string_done
gpu_string_loop:
        ld      a, (hl)
        out     (GPU_DATA), a
        inc     hl
        djnz    gpu_string_loop
gpu_string_done:
        pop     hl
        pop     bc
        jp      gpu_wait_idle

gpu_last_status: defb 0
gpu_last_error:  defb 0
gpu_expected_command: defb 0
