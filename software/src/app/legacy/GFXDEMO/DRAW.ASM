; Standalone assembly consumer of the same graphics library as C80.
SECTION CODE
PUBLIC START
START:
        CALL GFX_INIT
        JP C,DRAW_EXIT
        LD HL,DRAW_BACKGROUND
        CALL GFX_CLEAR
        JP C,DRAW_CLOSE
        LD HL,DRAW_RECT
        CALL GFX_FILL
        JP C,DRAW_CLOSE
        LD HL,DRAW_LINE
        CALL GFX_LINE
        JP C,DRAW_CLOSE
        LD HL,DRAW_LETTER
        CALL GFX_CHAR
        JP C,DRAW_CLOSE
        LD HL,DRAW_UPLOAD
        CALL GFX_STREAM
        JP C,DRAW_CLOSE
        LD HL,DRAW_SPRITE
        CALL GFX_BLIT_T
        JP C,DRAW_CLOSE
        CALL GFX_PRESENT
DRAW_CLOSE:
        PUSH HL
        CALL GFX_SHUTDOWN
        POP DE
        LD A,D
        OR E
        JP Z,DRAW_EXIT
        EX DE,HL
DRAW_EXIT:
        LD E,L
        LD A,41
        RST 8
        JP DRAW_EXIT

DRAW_BACKGROUND: DB 0,0,0
DRAW_RECT: DW 40,40,80,40
           DB 31,0,0,0,0
DRAW_LINE: DW 40,80,120,40
           DB 252,0,0,0,0
DRAW_LETTER: DW 40,96
             DB 65,255,0,0
DRAW_UPLOAD: DW 0
             DB 0
             DW DRAW_PIXELS,1
DRAW_PIXELS: DB 31,0,31,0
DRAW_SPRITE: DW 320,40,4,1,0
             DB 0,0,0
INCLUDE "/SRC/C80/LIB/GFXC80.ASM"
