; C80 ABI: arguments left-to-right, caller pops; IX/IY preserved.
; Include beside generated C ASM, so native labels resolve in one OBJ.
; int c80_getchar(void)
C6338305F67657463686172:
        LD A,2
        RST 8
        RET C
        LD H,0
        RET
; int c80_putchar(int byte)
C6338305F70757463686172:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        LD A,0
        RST 8
        LD HL,0
        RET NC
        LD H,0
        LD L,A
        RET
; int c80_write(char *text): returns count, or negative syscall error.
C6338305F7772697465:
        PUSH IX
        LD IX,0
        ADD IX,SP
        LD L,(IX+4)
        LD H,(IX+5)
        LD BC,0
C80LIB_WRITE_LOOP:
        LD A,(HL)
        OR A
        JR Z,C80LIB_WRITE_DONE
        PUSH HL
        PUSH BC
        LD E,A
        LD A,0
        RST 8
        POP BC
        POP HL
        JR C,C80LIB_WRITE_ERROR
        INC HL
        INC BC
        JR C80LIB_WRITE_LOOP
C80LIB_WRITE_DONE:
        LD H,B
        LD L,C
        POP IX
        RET
C80LIB_WRITE_ERROR:
        LD E,A
        LD D,0
        LD HL,0
        OR A
        SBC HL,DE
        POP IX
        RET
; int c80_ticks(char *four_bytes)
C6338305F7469636B73:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD A,3
        RST 8
        LD HL,0
        RET NC
        LD H,0
        LD L,A
        RET
; int c80_cwd(void)
C6338305F637764:
        LD A,36
        RST 8
        RET
; int c80_open_read(char *path, unsigned int directory)
C6338305F6F70656E5F72656164:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        INC HL
        LD D,(HL)
        INC HL
        LD C,(HL)
        INC HL
        LD H,(HL)
        LD L,C
        LD A,6
        RST 8
        LD HL,0
        RET NC
        LD H,0
        LD L,A
        RET
; int c80_read(char *buffer, unsigned int capacity): count or -error.
C6338305F72656164:
        LD HL,2
        ADD HL,SP
        LD C,(HL)
        INC HL
        LD B,(HL)
        INC HL
        LD E,(HL)
        INC HL
        LD D,(HL)
        EX DE,HL
        LD A,7
        RST 8
        RET NC
        LD E,A
        LD D,0
        LD HL,0
        OR A
        SBC HL,DE
        RET
; int c80_close_read(void)
C6338305F636C6F73655F72656164:
        LD A,8
        RST 8
        LD HL,0
        RET NC
        LD H,0
        LD L,A
        RET
