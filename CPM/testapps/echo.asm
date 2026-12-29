;==============================================================================
; echo.asm -- ECHO.COM: console input/output end-to-end test.
;
; Reads characters (BDOS fn 1) and echoes them (BDOS fn 2) until CR.  Run
; from A> with:  ECHO   then type; the characters come back.  .COM (0100h).
;==============================================================================
        .cpu    z80
        org     0100h

BDOS    EQU     0005h

start:
loop:
        ld      c, 1              ; BDOS fn 1: console input, char returned in A
        call    BDOS
        cp      0Dh               ; CR -> done
        jr      z, done
        ld      e, a              ; fn 2 takes the character in E
        ld      c, 2              ; BDOS fn 2: console output
        call    BDOS
        jr      loop
done:
        ret
        end