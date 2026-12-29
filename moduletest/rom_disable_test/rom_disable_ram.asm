; This payload is linked for C000h by build.bat (-r0xC000) and copied there
; before ROM is disabled.  Do not replace the linker origin with an ORG here:
; this z80asm version records ORG in the map but does not relocate operands.
        include "hardware.inc"

ram_entry:
        di
        ld      sp, STACK_TOP

        ; The next instruction fetch remains in high RAM.  GAL_MEM latches the
        ; write and maps RAM over the complete 64 KiB until hardware RESET.
        ld      a, 1
        out     (BOOT_CTRL_PORT), a

        ld      hl, switched_text
        call    sio_puts

        ld      hl, test_table
ram_test_next:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      c, a
        ld      a, d
        or      e
        jr      z, ram_tests_passed
        ld      a, c
        ld      (de), a
        ld      a, (de)
        cp      c
        jr      nz, ram_test_failed
        jr      ram_test_next

ram_tests_passed:
        ld      a, 0xA5
        ld      (RESET_MARKER), a
        ld      a, 0x5A
        ld      (RESET_MARKER + 1), a
        ld      hl, pass_text
        call    sio_puts
ram_wait_reset:
        jp      ram_wait_reset

ram_test_failed:
        push    de
        ld      hl, fail_text
        call    sio_puts
        pop     hl
        ld      a, h
        call    sio_hex8
        ld      a, l
        call    sio_hex8
        ld      hl, crlf
        call    sio_puts
ram_fail_stop:
        jp      ram_fail_stop

test_table:
        defw    0x0000
        defb    0x31
        defw    0x2000
        defb    0x62
        defw    0x4000
        defb    0x94
        defw    0x8000
        defb    0xC7
        defw    0
        defb    0

switched_text:
        defb    13,10,"[RAM@C000] ROM disable OUT completed",13,10,0
pass_text:
        defb    "PASS: RAM works at 0000/2000/4000/8000",13,10
        defb    "Press hardware RESET now; boot banner must return.",13,10,0
fail_text:
        defb    "FAIL: RAM readback at address=",0
crlf:
        defb    13,10,0

        include "serial.inc"
