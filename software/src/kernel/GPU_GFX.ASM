; Stage 11 GPU 2D engine syscalls (42-45): thin, non-blocking wrappers over
; the Stage 10/11 command FIFO (46h push / 47h control) and the blit engine.
; The byte-level transport and draw-opcode contract lives in common/hw.inc
; and the FPGA bitstream; these calls add no policy of their own. Main
; context only (never from an ISR), same as the text-GPU calls. They do not
; check GPU_AVAILABLE: without the card the ports do not decode, so STATUS
; and WAIT_IDLE fail with ERR_GPU_TIMEOUT and CMD / PAGE_FLIP writes land in
; undecoded space. Probe once via SYS_GPU_INIT (or SYS_GPU_GET_STATE) first.

kernel_sys_gpu2_cmd:
        ; B=opcode, C=len_words, HL=param buffer (3+5*C bytes, header payload
        ; bytes first). Room gate is FREE_HI (47h bit4, >=256 words free):
        ; any command up to 254 words fits; larger streams must pre-check
        ; SYS_GPU2_STATUS. Nothing is pushed on error, so the caller can
        ; simply retry after draining with SYS_GPU2_WAIT_IDLE.
        in      a, (GPU_CMDCTL_REG)
        bit     2, a
        jr      nz, gpu2_fault          ; sticky FIFO_ERROR: reject cleanly
        bit     4, a
        ld      a, ERR_GPU_ROOM
        jr      z, gpu2_fail
        push    hl
        ld      a, b
        out     (GPU_CMDDATA_REG), a    ; opcode
        ld      a, c
        out     (GPU_CMDDATA_REG), a    ; len_words
        ld      b, 3
        call    gpu2_push_b             ; header payload bytes
gpu2_cmd_word:
        ld      a, c
        or      a
        jr      z, gpu2_cmd_end
        ld      b, 5
        push    bc
        call    gpu2_push_b             ; one padded FIFO word of params
        pop     bc
        dec     c
        jr      gpu2_cmd_word
gpu2_cmd_end:
        pop     hl
        xor     a
        ret

gpu2_push_b:                            ; push B bytes from (HL); HL advances
        ld      a, (hl)
        out     (GPU_CMDDATA_REG), a
        inc     hl
        djnz    gpu2_push_b
        ret

kernel_sys_gpu2_status:
        ; H = 46h free-words low byte, L = 47h status (its bit4 is free-words
        ; bit 8, so free words = H + 256*(L & FREE_HI); free is never 0 in
        ; normal operation).
        in      a, (GPU_CMDCTL_REG)
        ld      l, a
        in      a, (GPU_CMDDATA_REG)
        ld      h, a
        xor     a
        ret

kernel_sys_gpu2_wait_idle:
        ; B = deadline in ticks from now, mod 256 (0 = a single poll, no
        ; waiting). Returns L = last 47h status. CMD_DONE (ring empty &&
        ; consumer idle) ends the wait; a latched FIFO_ERROR (engine errors
        ; included) fails immediately with ERR_GPU_FAULT.
        ld      a, (TICK_COUNT)         ; low byte: single-byte read is atomic
        add     a, b
        ld      c, a                    ; mod-256 deadline
gpu2_wait_loop:
        in      a, (GPU_CMDCTL_REG)
        ld      l, a
        bit     2, a
        jr      nz, gpu2_fault
        bit     1, a
        jr      nz, gpu2_wait_ok
        ld      a, b
        or      a
        jr      z, gpu2_wait_timeout    ; B=0: a single poll, still busy
        ld      a, (TICK_COUNT)
        cp      c
        jr      z, gpu2_wait_timeout
        jr      gpu2_wait_loop
gpu2_wait_ok:
        xor     a
        ret
gpu2_wait_timeout:
        ld      a, ERR_GPU_TIMEOUT
        jr      gpu2_fail

kernel_sys_gpu2_page_flip:
        ; E = target display page (0 = A, 1 = B); applied frame-atomically at
        ; the next frame boundary by the FPGA. L = 45h readback (active |
        ; pending), so the caller can poll pending (bit1) via the same read.
        ld      a, e
        and     0xFE
        ld      a, ERR_GPU_PROTOCOL
        jr      nz, gpu2_fail           ; bits 7:1 must be zero
        ld      a, e
        out     (GPU_PAGE_REG), a
        in      a, (GPU_PAGE_REG)
        ld      l, a
        xor     a
        ret

kernel_sys_gpu2_mode:
        ; E = mode request (0 = text, 1 = graphics); applied frame-atomically
        ; at the next frame boundary by the FPGA.  Any other value fails with
        ; ERR_GPU_PROTOCOL without touching 44h -- the hardware latches its
        ; sticky 40h error on dirty writes, so the kernel pre-validates to
        ; keep the failure clean.  L = the 44h readback {bit0 active,
        ; bit1 pending}: a refused request (framebuffer not ready) simply
        ; never sets pending, so the caller polls this same readback --
        ; identical contract to PAGE_FLIP.
        ld      a, e
        and     0xFE
        ld      a, ERR_GPU_PROTOCOL
        jr      nz, gpu2_fail
        ld      a, e
        out     (GPU_MODE_REG), a
        in      a, (GPU_MODE_REG)
        ld      l, a
        xor     a
        ret

gpu2_fault:
        ld      a, ERR_GPU_FAULT
        ; fall through
gpu2_fail:
        scf
        ret
