;==============================================================================
; hello.asm -- HELLO.COM: the classic CP/M "first program" smoke test.
;
; Prints a banner over the console (BDOS fn 9) and returns to the CCP (RET).
; Assembled to .COM format (origin 0100h).  Placed on the CP/M volume by
; make_cpm_volume.py --put and run from the A> prompt with:  HELLO
;==============================================================================
        .cpu    z80
        org     0100h

BDOS    EQU     0005h             ; CP/M BDOS entry vector (jmp E006h)

start:
        ld      de, msg
        ld      c, 9              ; BDOS fn 9: print '$'-terminated string at DE
        call    BDOS
        ret                       ; return to the CCP -> A> prompt

msg:    db      0Dh, 0Ah
        db      'HELLO FROM CP/M 2.2 ON 8-BITS Z80', 0Dh, 0Ah
        db      '$'
        end