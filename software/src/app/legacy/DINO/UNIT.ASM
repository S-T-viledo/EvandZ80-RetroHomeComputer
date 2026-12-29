SECTION CODE
PUBLIC START
START:
        CALL _C_MAIN
        PUSH HL
        CALL _C_GPU_CLOSE
        POP DE
        LD A,D
        OR E
        JR Z,DINO_EXIT
        EX DE,HL
DINO_EXIT:
        LD E,L
        LD A,41
        RST 8
        JR START
INCLUDE "MAIN.ASM"
SECTION CODE
INCLUDE "GPU.ASM"
