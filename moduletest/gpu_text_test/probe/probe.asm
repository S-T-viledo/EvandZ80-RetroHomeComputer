; CF-loaded scope probe: repeat GPU reads regardless of the values returned.
; No GPU command writes, no error abort, no dependency on GPU_READY.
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
        ld      de, 4096
probe_reads:
        ; IN (C) keeps A15..A8=0 and makes all four addresses explicit.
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
        dec     de
        ld      a, d
        or      e
        jr      nz, probe_reads

        ; Snapshot only, not a claim that the device actually drove the bus.
        ld      hl, sample_label
        call    sio_puts
        ld      hl, samples
        ld      b, 4
probe_print:
        ld      a, (hl)
        call    sio_hex8
        ld      a, ' '
        call    sio_putc
        inc     hl
        djnz    probe_print
        call    sio_crlf
        jp      probe_repeat

        include "../serial.inc"
samples:        defs 4, 0
banner:         defm 13,10,"[GPU CS SCOPE PROBE V1 @ D000]",13,10
                defm "READ ONLY 0040-0043; repeats forever even for C1/FF/00.",13,10
                defm "16384 reads per burst; brief SIO print gap; no GPU writes.",13,10,0
sample_label:   defm "RAW 40/41/42/43: ",0
payload_end:
        assert  payload_end <= KERNEL_IMAGE_LIMIT
        dephase
