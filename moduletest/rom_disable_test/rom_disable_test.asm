; ROM-stage loader for the full-RAM mapping test.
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

        ; If the previous RAM stage requested RESET, finding this marker while
        ; executing the ROM reset vector proves RESET cleared ROM_DISABLED.
        ld      a, (RESET_MARKER)
        cp      0xA5
        jr      nz, no_reset_marker
        ld      a, (RESET_MARKER + 1)
        cp      0x5A
        jr      nz, no_reset_marker
        xor     a
        ld      (RESET_MARKER), a
        ld      (RESET_MARKER + 1), a
        ld      hl, reset_pass_text
        call    sio_puts
no_reset_marker:
        ld      a, (0x0000)
        cp      0xC3                    ; reset vector JP opcode from ROM
        jr      nz, rom_signature_fail

        ld      hl, payload_image
        ld      de, RAM_ENTRY
        ld      bc, payload_image_end - payload_image
        ldir

        ; Compare every copied byte before transferring control.
        ld      hl, payload_image
        ld      de, RAM_ENTRY
        ld      bc, payload_image_end - payload_image
verify_copy:
        ld      a, (de)
        cp      (hl)
        jr      nz, copy_fail
        inc     hl
        inc     de
        dec     bc
        ld      a, b
        or      c
        jr      nz, verify_copy

        ld      hl, copy_ok_text
        call    sio_puts
        jp      RAM_ENTRY

rom_signature_fail:
        ld      hl, signature_fail_text
        jr      boot_fail
copy_fail:
        ld      hl, copy_fail_text
boot_fail:
        call    sio_puts
boot_fail_stop:
        jp      boot_fail_stop

banner:
        defb    13,10,"ROM DISABLE / FULL RAM TEST",13,10
        defb    "serial=28800 8N1; loader executing from ROM",13,10,0
copy_ok_text:
        defb    "C000 payload copy+compare PASS; jumping to RAM",13,10,0
reset_pass_text:
        defb    "RESET PASS: ROM mapping and reset vector restored",13,10,0
signature_fail_text:
        defb    "FAIL: 0000h does not contain ROM reset JP",13,10,0
copy_fail_text:
        defb    "FAIL: C000 payload copy compare",13,10,0

        include "serial.inc"

payload_image:
        binary  "rom_disable_ram.bin"
payload_image_end:
