; Per-write diagnostic, loaded from CF as OS.BIN at D000h.
; Does not use gpu.inc or abort on GPU error. Record raw registers after each
; operation before printing, so a failing write is not obscured by recovery.
        include "../hardware.inc"
        org     0
        phase   KERNEL_BASE
        jp      start
        defs    KERNEL_SYSCALL_GATE - $, 0
        ret
start:
        di
        ld      sp, APP_STACK_TOP
        call    sio_a_init
        ld      hl, banner
        call    sio_puts
probe_repeat:
        call    pause
        ld      hl, before_text
        call    snapshot_print

        ; Cancel is allowed to clear an existing sticky error.
        ld      bc, GPU_COMMAND
        xor     a
        out     (c), a
        ld      hl, cancel_text
        call    snapshot_print

        ld      bc, GPU_COMMAND
        ld      a, GPU_CMD_CURSOR
        out     (c), a
        ld      hl, cursor_cmd_text
        call    snapshot_print

        ld      bc, GPU_DATA
        ld      a, 37
        out     (c), a
        ld      hl, column_text
        call    snapshot_print

        ld      bc, GPU_DATA
        ld      a, 11
        out     (c), a
        ld      hl, row_text
        call    snapshot_print

        ; A separate command checks the exact FG=FF operation in text stage 03.
        ld      bc, GPU_COMMAND
        xor     a
        out     (c), a
        ld      hl, recover_text
        call    snapshot_print

        ld      bc, GPU_COMMAND
        ld      a, GPU_CMD_FG
        out     (c), a
        ld      hl, fg_cmd_text
        call    snapshot_print

        ld      bc, GPU_DATA
        ld      a, 0xFF
        out     (c), a
        ld      hl, fg_data_text
        call    snapshot_print
        jp      probe_repeat

; Capture before any serial I/O; do not hide errors with retry or CANCEL here.
snapshot_print:
        ld      bc, GPU_STATUS
        in      a, (c)
        ld      (samples), a
        inc     c
        in      a, (c)
        ld      (samples + 1), a
        inc     c
        in      a, (c)
        ld      (samples + 2), a
        inc     c
        in      a, (c)
        ld      (samples + 3), a
        call    sio_puts
        ld      hl, samples
        ld      b, 4
print_samples:
        ld      a, (hl)
        call    sio_hex8
        ld      a, ' '
        call    sio_putc
        inc     hl
        djnz    print_samples
        jp      sio_crlf

; About 0.46 seconds at 3.6864 MHz, independent of interrupts.
pause:
        ld      de, 0xFFFF
pause_loop:
        dec     de
        ld      a, d
        or      e
        jr      nz, pause_loop
        ret

        include "../serial.inc"
samples:         defs 4, 0
banner:          defm 13,10,"[GPU WRITE TRACE V1 @ D000]",13,10
                 defm "Columns: STATUS PENDING COL ROW (hex). Repeats even on errors.",13,10
                 defm "I/O high byte=00; slow isolated writes; no clear/character writes.",13,10,0
before_text:     defm "BEFORE          : ",0
cancel_text:     defm "40<-00 CANCEL   : ",0
cursor_cmd_text: defm "40<-02 CURSOR   : ",0
column_text:     defm "41<-25 COLUMN   : ",0
row_text:        defm "41<-0B ROW      : ",0
recover_text:    defm "40<-00 RECOVER  : ",0
fg_cmd_text:     defm "40<-03 FG CMD   : ",0
fg_data_text:    defm "41<-FF FG DATA  : ",0
payload_end:
        assert  payload_end <= KERNEL_IMAGE_LIMIT
        dephase
