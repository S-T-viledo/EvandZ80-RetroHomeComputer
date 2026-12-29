;===========================================================================
; Z80 Memory Map Test — Minimal Assembly
;
; Memory Layout: ROM 0x0000-0x3FFF, RAM 0x4000-0xFFFF
; Clock: ~1Hz (555 timer) — every bus cycle visible on address LEDs
;
; Assemble: z80asm -b -o=memtest_asm.bin memtest.asm
;===========================================================================

    org 0x0000

;----------------------------------------------------------------------------
; 0x0000: Reset vector
;----------------------------------------------------------------------------
    jp   start                  ; 3 bytes

;----------------------------------------------------------------------------
; 0x0003: PASS result — infinite loop
; LEDs show address 0x0003-0x0005 cycling (mostly dark, distinct from fail)
;----------------------------------------------------------------------------
pass:
    jp   pass

;----------------------------------------------------------------------------
; Pad to RST 38h
;----------------------------------------------------------------------------
    defs 0x0038 - $, 0xFF

;----------------------------------------------------------------------------
; 0x0038: RST 38h handler (interrupt mode 1)
;----------------------------------------------------------------------------
    reti

;----------------------------------------------------------------------------
; Pad to NMI at 0x0066
;----------------------------------------------------------------------------
    defs 0x0066 - $, 0xFF

;----------------------------------------------------------------------------
; 0x0066: NMI handler
;----------------------------------------------------------------------------
    retn

;----------------------------------------------------------------------------
; Pad to main code at 0x0080
;----------------------------------------------------------------------------
    defs 0x0080 - $, 0x00

;===========================================================================
; MAIN TEST CODE at 0x0080
;===========================================================================
start:
    ld   sp, 0xFFF0             ; stack at top of RAM

; --- Test 1: ROM Readability ---
    ld   a, (0x0000)            ; read reset vector byte
    cp   0xC3                    ; must be JP opcode
    jp   nz, fail_t1

; --- Test 2: ROM Write Protection ---
    ld   a, (0x0000)            ; read original
    ld   c, a                   ; save

    xor  a                      ; A = 0x00
    ld   (0x0000), a            ; try to write
    ld   a, (0x0000)            ; read back
    cp   0x00
    jp   z, fail_t2             ; write succeeded → ROM not protected!

    ld   a, 0xFF
    ld   (0x0000), a            ; try write 0xFF
    ld   a, (0x0000)
    cp   0xFF
    jp   z, fail_t2

    ld   a, (0x0000)            ; verify original intact
    cp   c
    jp   nz, fail_t2

; --- Test 3: RAM at 0x4000 (boundary) ---
    ld   a, 0x55
    ld   (0x4000), a
    ld   a, (0x4000)
    cp   0x55
    jp   nz, fail_t3

    ld   a, 0xAA
    ld   (0x4000), a
    ld   a, (0x4000)
    cp   0xAA
    jp   nz, fail_t3

; --- Test 4: RAM at 0x8000 (mid-range, A15 line) ---
    ld   a, 0xA5
    ld   (0x8000), a
    ld   a, (0x8000)
    cp   0xA5
    jp   nz, fail_t4

; --- Test 5: RAM at 0xFFFF (top, all address lines) ---
    ld   a, 0x5A
    ld   (0xFFFF), a
    ld   a, (0xFFFF)
    cp   0x5A
    jp   nz, fail_t5

; --- Test 6: ROM/RAM Boundary Isolation ---
    ld   a, (0x3FFF)            ; last byte of ROM
    ld   c, a

    ld   a, 0x3C
    ld   (0x4000), a            ; write RAM just past boundary

    ld   a, (0x3FFF)            ; re-read ROM
    cp   c                       ; must be unchanged
    jp   nz, fail_t6

    ld   a, (0x4000)            ; verify RAM write succeeded
    cp   0x3C
    jp   nz, fail_t6

; --- ALL PASSED ---
    jp   pass

;===========================================================================
; FAIL RESULT LOOPS (placed after all test code to avoid backward defs)
;
; Each at a distinct 16-byte-aligned address so address LEDs show
; a unique pattern. At 1Hz clock, the JP $ loop address is visible
; for several seconds per cycle.
;
; LED patterns (address visible on bus during opcode fetch):
;   FAIL 1: 0x0100 → A8 lit
;   FAIL 2: 0x0110 → A8 + A4 lit
;   FAIL 3: 0x0120 → A8 + A5 lit
;   FAIL 4: 0x0130 → A8 + A4 + A5 lit
;   FAIL 5: 0x0140 → A8 + A6 lit
;   FAIL 6: 0x0150 → A8 + A4 + A6 lit
;   PASS:   0x0003 → only A0,A1,A8 lit (clearly different from all FAILs)
;===========================================================================

    defs 0x0100 - $, 0xFF
fail_t1:
    jp   fail_t1

    defs 0x0110 - $, 0xFF
fail_t2:
    jp   fail_t2

    defs 0x0120 - $, 0xFF
fail_t3:
    jp   fail_t3

    defs 0x0130 - $, 0xFF
fail_t4:
    jp   fail_t4

    defs 0x0140 - $, 0xFF
fail_t5:
    jp   fail_t5

    defs 0x0150 - $, 0xFF
fail_t6:
    jp   fail_t6
