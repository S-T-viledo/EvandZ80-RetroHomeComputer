; C80 finite binary32 arithmetic. No alternate registers; IX/IY untouched.
; Binary ABI: left high/low pushed, right DE:HL, pops left, returns DE:HL.
; Mantissas are truncated to 24 bits. Subnormal results flush to signed zero.
; Overflow -> signed infinity; invalid infinity/NaN input -> quiet NaN.
C80_FADD:
        CALL C80_FUNPACK
        JP C,C80_FNAN
        JP C80_FADD_WORK
C80_FSUB:
        LD A,D
        XOR 128
        LD D,A
        JP C80_FADD
C80_FMUL:
        CALL C80_FUNPACK
        JP C,C80_FNAN
        LD A,(FAS)
        LD B,A
        LD A,(FBS)
        XOR B
        LD (FRS),A
        LD A,(FAE)
        LD L,A
        LD H,0
        LD A,(FBE)
        LD E,A
        LD D,0
        ADD HL,DE
        LD DE,127
        OR A
        SBC HL,DE
        LD (FRE),HL
        LD HL,FAM
        CALL C80_FZERO_TEST
        JP Z,C80_FZERO
        LD HL,FBM
        CALL C80_FZERO_TEST
        JP Z,C80_FZERO
        LD HL,FPROD
        LD B,6
        XOR A
C80_FMUL_CLEAR:
        LD (HL),A
        INC HL
        DJNZ C80_FMUL_CLEAR
        LD HL,FAM
        LD DE,FSHIFT
        LD BC,3
        LDIR
        XOR A
        LD (FSHIFT+3),A
        LD (FSHIFT+4),A
        LD (FSHIFT+5),A
        LD A,24
        LD (FCOUNT),A
C80_FMUL_LOOP:
        LD A,(FBM)
        AND 1
        JR Z,C80_FMUL_SKIP
        LD HL,FSHIFT
        LD DE,FPROD
        LD B,6
        OR A
C80_FMUL_ADD:
        LD A,(DE)
        ADC A,(HL)
        LD (DE),A
        INC DE
        INC HL
        DJNZ C80_FMUL_ADD
C80_FMUL_SKIP:
        LD HL,FSHIFT
        LD B,6
        OR A
C80_FMUL_SHIFT:
        RL (HL)
        INC HL
        DJNZ C80_FMUL_SHIFT
        LD HL,FBM+2
        SRL (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FMUL_LOOP
        LD A,23
        LD (FCOUNT),A
C80_FMUL_RIGHT:
        LD HL,FPROD+5
        LD B,6
        OR A
C80_FMUL_RIGHT_BYTE:
        RR (HL)
        DEC HL
        DJNZ C80_FMUL_RIGHT_BYTE
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FMUL_RIGHT
        LD HL,FPROD
        LD DE,FRM
        LD BC,4
        LDIR
        JP C80_FPACK

C80_FDIV:
        CALL C80_FUNPACK
        JP C,C80_FNAN
        LD A,(FAS)
        LD B,A
        LD A,(FBS)
        XOR B
        LD (FRS),A
        LD HL,FAM
        CALL C80_FZERO_TEST
        JR NZ,C80_FDIV_NONZERO
        LD HL,FBM
        CALL C80_FZERO_TEST
        JP Z,C80_FNAN
        JP C80_FZERO
C80_FDIV_NONZERO:
        LD HL,FBM
        CALL C80_FZERO_TEST
        JP Z,C80_FINF
        LD A,(FAE)
        LD L,A
        LD H,0
        LD A,(FBE)
        LD E,A
        LD D,0
        OR A
        SBC HL,DE
        LD DE,127
        ADD HL,DE
        LD (FRE),HL
        LD HL,FAM
        LD DE,FREM
        LD BC,3
        LDIR
        XOR A
        LD (FREM+3),A
        LD HL,FRM
        LD B,4
C80_FDIV_CLEAR:
        LD (HL),A
        INC HL
        DJNZ C80_FDIV_CLEAR
        LD A,24
        LD (FCOUNT),A
C80_FDIV_LOOP:
        LD HL,FRM
        LD B,4
        OR A
C80_FDIV_QSHIFT:
        RL (HL)
        INC HL
        DJNZ C80_FDIV_QSHIFT
        LD HL,FREM+3
        LD A,(HL)
        OR A
        JR NZ,C80_FDIV_SUBTRACT
        DEC HL
        LD DE,FBM+2
        LD B,3
C80_FDIV_CMP:
        LD A,(DE)
        CP (HL)
        JR C,C80_FDIV_SUBTRACT
        JR NZ,C80_FDIV_NOSUB
        DEC DE
        DEC HL
        DJNZ C80_FDIV_CMP
C80_FDIV_SUBTRACT:
        LD HL,FBM
        LD DE,FREM
        LD B,3
        OR A
C80_FDIV_SUBBYTE:
        LD A,(DE)
        SBC A,(HL)
        LD (DE),A
        INC HL
        INC DE
        DJNZ C80_FDIV_SUBBYTE
        LD A,(FREM+3)
        SBC A,0
        LD (FREM+3),A
        LD A,(FRM)
        OR 1
        LD (FRM),A
C80_FDIV_NOSUB:
        LD HL,FREM
        LD B,4
        OR A
C80_FDIV_RSHIFT:
        RL (HL)
        INC HL
        DJNZ C80_FDIV_RSHIFT
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FDIV_LOOP
        JP C80_FPACK

; Remove binary operands while preserving return address and runtime caller.
C80_FUNPACK:
        POP BC
        LD (FRET),BC
        LD (FBM),HL
        LD (FBM+2),DE
        POP BC
        LD (FOUTRET),BC
        POP HL
        POP DE
        LD (FAM),HL
        LD (FAM+2),DE
        LD BC,(FOUTRET)
        PUSH BC
        LD BC,(FRET)
        PUSH BC
        LD HL,FAM
        LD DE,FAE
        CALL C80_FDECODE
        RET C
        LD HL,FBM
        LD DE,FBE
        JP C80_FDECODE
C80_FDECODE:
        PUSH HL
        INC HL
        INC HL
        LD C,(HL)
        INC HL
        LD A,(HL)
        AND 128
        LD B,A
        LD A,(HL)
        AND 127
        ADD A,A
        BIT 7,C
        JR Z,C80_FDECODE_EXP
        INC A
C80_FDECODE_EXP:
        LD (DE),A
        INC DE
        LD A,B
        LD (DE),A
        LD (HL),0
        DEC HL
        LD A,C
        AND 127
        LD (HL),A
        DEC DE
        LD A,(DE)
        CP 255
        JR Z,C80_FDECODE_BAD
        OR A
        JR Z,C80_FDECODE_ZERO
        SET 7,(HL)
        POP HL
        XOR A
        RET
C80_FDECODE_ZERO:
        POP HL
        LD B,4
        XOR A
C80_FDECODE_CLEAR:
        LD (HL),A
        INC HL
        DJNZ C80_FDECODE_CLEAR
        RET
C80_FDECODE_BAD:
        POP HL
        SCF
        RET

C80_FADD_WORK:
        LD A,(FAE)
        LD B,A
        LD A,(FBE)
        CP B
        JR C,C80_FADD_ORDERED
        JR Z,C80_FADD_ORDERED
        LD HL,FAM
        LD DE,FBM
        LD B,6
C80_FADD_SWAP:
        LD C,(HL)
        LD A,(DE)
        LD (HL),A
        LD A,C
        LD (DE),A
        INC HL
        INC DE
        DJNZ C80_FADD_SWAP
C80_FADD_ORDERED:
        LD A,(FAE)
        LD L,A
        LD H,0
        LD (FRE),HL
        LD B,A
        LD A,(FBE)
        LD C,A
        LD A,B
        SUB C
        CP 25
        JR C,C80_FADD_ALIGN
        LD HL,FBM
        LD B,4
        XOR A
C80_FADD_SMALL_CLEAR:
        LD (HL),A
        INC HL
        DJNZ C80_FADD_SMALL_CLEAR
        JR C80_FADD_ALIGNED
C80_FADD_ALIGN:
        OR A
        JR Z,C80_FADD_ALIGNED
        LD (FCOUNT),A
C80_FADD_ALIGN_LOOP:
        LD HL,FBM+2
        SRL (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FADD_ALIGN_LOOP
C80_FADD_ALIGNED:
        LD A,(FAS)
        LD (FRS),A
        LD B,A
        LD A,(FBS)
        CP B
        JR NZ,C80_FADD_DIFFERENT
        LD HL,FAM
        LD DE,FBM
        LD BC,FRM
        XOR A
        LD (FCOUNT),A
        LD A,4
        LD (FCOUNT),A
        OR A
C80_FADD_BYTE:
        LD A,(DE)
        ADC A,(HL)
        LD (BC),A
        INC HL
        INC DE
        INC BC
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FADD_BYTE
        JP C80_FPACK
C80_FADD_DIFFERENT:
        LD HL,FAM+2
        LD DE,FBM+2
        LD B,3
C80_FADD_MAGCMP:
        LD A,(DE)
        CP (HL)
        JR C,C80_FADD_SUB_A
        JR NZ,C80_FADD_SUB_B
        DEC HL
        DEC DE
        DJNZ C80_FADD_MAGCMP
        JP C80_FZERO
C80_FADD_SUB_B:
        LD A,(FBS)
        LD (FRS),A
        LD HL,FBM
        LD DE,FAM
        JR C80_FADD_SUB
C80_FADD_SUB_A:
        LD HL,FAM
        LD DE,FBM
C80_FADD_SUB:
        LD BC,FRM
        LD A,4
        LD (FCOUNT),A
        OR A
C80_FSUB_BYTE:
        LD A,(DE)
        LD (FTEMP),A
        LD A,(HL)
        PUSH HL
        LD HL,FTEMP
        SBC A,(HL)
        POP HL
        LD (BC),A
        INC HL
        INC DE
        INC BC
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_FSUB_BYTE
        JP C80_FPACK

C80_FPACK:
        LD HL,FRM
        CALL C80_FZERO_TEST
        LD A,(FRM+3)
        JR NZ,C80_FPACK_RIGHT_TEST
        OR A
        JP Z,C80_FZERO
C80_FPACK_RIGHT_TEST:
        LD A,(FRM+3)
        OR A
        JR Z,C80_FPACK_LEFT_TEST
        LD HL,FRM+3
        SRL (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        LD HL,(FRE)
        INC HL
        LD (FRE),HL
        JR C80_FPACK_RIGHT_TEST
C80_FPACK_LEFT_TEST:
        LD A,(FRM+2)
        AND 128
        JR NZ,C80_FPACK_READY
        LD HL,FRM
        LD B,4
        OR A
C80_FPACK_LEFT:
        RL (HL)
        INC HL
        DJNZ C80_FPACK_LEFT
        LD HL,(FRE)
        DEC HL
        LD (FRE),HL
        JR C80_FPACK_LEFT_TEST
C80_FPACK_READY:
        LD HL,(FRE)
        BIT 7,H
        JP NZ,C80_FZERO
        LD A,H
        OR A
        JP NZ,C80_FINF
        LD A,L
        OR A
        JP Z,C80_FZERO
        CP 255
        JP NC,C80_FINF
        LD B,A
        LD A,(FRM+2)
        AND 127
        LD E,A
        LD A,B
        SRL A
        LD D,A
        LD A,B
        AND 1
        RRCA
        OR E
        LD E,A
        LD A,(FRS)
        OR D
        LD D,A
        LD HL,(FRM)
        RET
C80_FZERO_TEST:
        LD A,(HL)
        INC HL
        OR (HL)
        INC HL
        OR (HL)
        RET
C80_FZERO:
        LD HL,0
        LD E,L
        LD A,(FRS)
        LD D,A
        RET
C80_FINF:
        LD HL,0
        LD E,128
        LD A,(FRS)
        OR 127
        LD D,A
        RET
C80_FNAN:
        LD DE,0x7FC0
        LD HL,0
        RET

; Conversion HL signed/unsigned integer to finite binary32.
C80_I2F:
        XOR A
        LD (FRS),A
        BIT 7,H
        JR Z,C80_U2F_START
        LD A,128
        LD (FRS),A
        EX DE,HL
        LD HL,0
        OR A
        SBC HL,DE
        JR C80_U2F_START
C80_U2F:
        XOR A
        LD (FRS),A
C80_U2F_START:
        LD (FRM),HL
        LD HL,0
        LD (FRM+2),HL
        LD HL,150
        LD (FRE),HL
        JP C80_FPACK
; DEHL to int, truncate toward zero. Out-of-range low word wraps.
C80_F2I:
C80_F2L:
        LD (FRM),HL
        LD (FRM+2),DE
        LD HL,FRM
        LD DE,FAE
        CALL C80_FDECODE
        JR C,C80_F2I_ZERO
        LD A,(FAE)
        CP 127
        JR C,C80_F2I_ZERO
        SUB 150
        JR NC,C80_F2I_LEFT
        NEG
        LD (FCOUNT),A
C80_F2I_RIGHT_LOOP:
        LD HL,FRM+3
        SRL (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        DEC HL
        RR (HL)
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_F2I_RIGHT_LOOP
        JR C80_F2I_SIGN
C80_F2I_LEFT:
        OR A
        JR Z,C80_F2I_SIGN
        LD (FCOUNT),A
C80_F2I_LEFT_LOOP:
        LD HL,FRM
        LD B,4
        OR A
C80_F2I_LEFT_BYTE:
        RL (HL)
        INC HL
        DJNZ C80_F2I_LEFT_BYTE
        LD A,(FCOUNT)
        DEC A
        LD (FCOUNT),A
        JR NZ,C80_F2I_LEFT_LOOP
C80_F2I_SIGN:
        LD HL,(FRM)
        LD DE,(FRM+2)
        LD A,(FAS)
        OR A
        RET Z
        LD A,L
        CPL
        LD L,A
        LD A,H
        CPL
        LD H,A
        LD A,E
        CPL
        LD E,A
        LD A,D
        CPL
        LD D,A
        INC HL
        LD A,H
        OR L
        RET NZ
        INC DE
        RET
C80_F2I_ZERO:
        LD HL,0
        LD DE,0
        RET
; Convert a saved left operand while preserving the right DEHL.
C80_LEFTI:
        LD A,0
        JR C80_LEFT
C80_LEFTU:
        LD A,1
        JR C80_LEFT
C80_LEFTL:
        LD A,2
C80_LEFT:
        LD (FLMODE),A
        POP BC
        LD (FLRET),BC
        LD (FLRIGHT),HL
        LD (FLRIGHT+2),DE
        POP HL
        POP DE
        LD A,(FLMODE)
        OR A
        JR Z,C80_LEFT_SIGNED
        DEC A
        JR Z,C80_LEFT_UNSIGNED
        CALL C80_L2F
        JR C80_LEFT_DONE
C80_LEFT_SIGNED:
        CALL C80_I2F
        JR C80_LEFT_DONE
C80_LEFT_UNSIGNED:
        CALL C80_U2F
C80_LEFT_DONE:
        PUSH DE
        PUSH HL
        LD DE,(FLRIGHT+2)
        LD HL,(FLRIGHT)
        LD BC,(FLRET)
        PUSH BC
        RET
C80_L2F:
        XOR A
        LD (FRS),A
        BIT 7,D
        JR Z,C80_L2F_POSITIVE
        LD A,128
        LD (FRS),A
        LD A,L
        CPL
        LD L,A
        LD A,H
        CPL
        LD H,A
        LD A,E
        CPL
        LD E,A
        LD A,D
        CPL
        LD D,A
        INC HL
        LD A,H
        OR L
        JR NZ,C80_L2F_POSITIVE
        INC DE
C80_L2F_POSITIVE:
        LD (FRM),HL
        LD (FRM+2),DE
        LD HL,150
        LD (FRE),HL
        JP C80_FPACK
; Ordered comparison, flags Z for equal and C for left less than right.
C80_FCMP:
        CALL C80_FUNPACK
        RET C
        LD HL,FAM
        CALL C80_FZERO_TEST
        JR NZ,C80_FCMP_SIGNS
        LD HL,FBM
        CALL C80_FZERO_TEST
        RET Z
C80_FCMP_SIGNS:
        LD A,(FAS)
        LD B,A
        LD A,(FBS)
        CP B
        JR Z,C80_FCMP_MAG
        LD A,B
        OR A
        JR NZ,C80_FCMP_LESS
        LD A,1
        OR A
        RET
C80_FCMP_MAG:
        LD A,(FBE)
        LD B,A
        LD A,(FAE)
        CP B
        JR NZ,C80_FCMP_SIGN_RESULT
        LD HL,FAM+2
        LD DE,FBM+2
        LD B,3
C80_FCMP_BYTE:
        LD A,(DE)
        LD C,A
        LD A,(HL)
        CP C
        JR NZ,C80_FCMP_SIGN_RESULT
        DEC HL
        DEC DE
        DJNZ C80_FCMP_BYTE
        XOR A
        RET
C80_FCMP_SIGN_RESULT:
        PUSH AF
        LD A,(FAS)
        OR A
        JR Z,C80_FCMP_POS_RESULT
        POP AF
        CCF
        RET
C80_FCMP_POS_RESULT:
        POP AF
        RET
C80_FCMP_LESS:
        LD A,1
        OR A
        SCF
        RET
C80_FBOOL:
        LD A,D
        AND 127
        OR E
        OR H
        OR L
        LD HL,0
        RET Z
        INC HL
        RET
; BASIC passes a terminated decimal literal in HL.
C80_FLIT:
        LD (FLPTR),HL
        LD HL,0
        LD (FLACC),HL
        LD (FLACC+2),HL
        XOR A
        LD (FLDOT),A
        LD (FLPLACES),A
        LD (FLEXP),A
        LD (FLNEG),A
C80_FLIT_DIGIT:
        LD HL,(FLPTR)
        LD A,(HL)
        INC HL
        LD (FLPTR),HL
        OR A
        JP Z,C80_FLIT_SCALE
        CP '.'
        JR Z,C80_FLIT_DOT
        CP 'e'
        JR Z,C80_FLIT_EXP
        CP 'E'
        JR Z,C80_FLIT_EXP
        SUB '0'
        LD (FLDIGIT),A
        LD A,(FLDOT)
        OR A
        JR Z,C80_FLIT_ACCUM
        LD A,(FLPLACES)
        INC A
        LD (FLPLACES),A
C80_FLIT_ACCUM:
        LD DE,(FLACC+2)
        LD HL,(FLACC)
        PUSH DE
        PUSH HL
        LD DE,0x4120
        LD HL,0
        CALL C80_FMUL
        PUSH DE
        PUSH HL
        LD A,(FLDIGIT)
        LD L,A
        LD H,0
        CALL C80_U2F
        CALL C80_FADD
        LD (FLACC),HL
        LD (FLACC+2),DE
        JR C80_FLIT_DIGIT
C80_FLIT_DOT:
        LD A,1
        LD (FLDOT),A
        JR C80_FLIT_DIGIT
C80_FLIT_EXP:
        LD HL,(FLPTR)
        LD A,(HL)
        CP '-'
        JR NZ,C80_FLIT_EXP_PLUS
        LD A,1
        LD (FLNEG),A
        INC HL
        JR C80_FLIT_EXP_LOOP
C80_FLIT_EXP_PLUS:
        CP '+'
        JR NZ,C80_FLIT_EXP_LOOP
        INC HL
C80_FLIT_EXP_LOOP:
        LD A,(HL)
        INC HL
        OR A
        JR Z,C80_FLIT_EXP_DONE
        SUB '0'
        LD B,A
        LD A,(FLEXP)
        LD C,A
        ADD A,A
        ADD A,A
        ADD A,C
        ADD A,A
        ADD A,B
        LD (FLEXP),A
        JR C80_FLIT_EXP_LOOP
C80_FLIT_EXP_DONE:
        LD (FLPTR),HL
C80_FLIT_SCALE:
        LD A,(FLEXP)
        LD B,A
        LD A,(FLNEG)
        OR A
        LD A,B
        JR Z,C80_FLIT_EXP_SIGNED
        NEG
C80_FLIT_EXP_SIGNED:
        LD B,A
        LD A,(FLPLACES)
        LD C,A
        LD A,B
        SUB C
        LD (FLEXP),A
C80_FLIT_SCALE_LOOP:
        LD A,(FLEXP)
        OR A
        JR Z,C80_FLIT_RETURN
        LD DE,(FLACC+2)
        LD HL,(FLACC)
        PUSH DE
        PUSH HL
        LD DE,0x4120
        LD HL,0
        LD A,(FLEXP)
        BIT 7,A
        JR NZ,C80_FLIT_DIVIDE
        DEC A
        LD (FLEXP),A
        CALL C80_FMUL
        JR C80_FLIT_SAVE
C80_FLIT_DIVIDE:
        INC A
        LD (FLEXP),A
        CALL C80_FDIV
C80_FLIT_SAVE:
        LD (FLACC),HL
        LD (FLACC+2),DE
        JR C80_FLIT_SCALE_LOOP
C80_FLIT_RETURN:
        LD DE,(FLACC+2)
        LD HL,(FLACC)
        RET
FLMODE: DS 1
FLRET: DS 2
FLRIGHT: DS 4
FLPTR: DS 2
FLACC: DS 4
FLDOT: DS 1
FLPLACES: DS 1
FLEXP: DS 1
FLNEG: DS 1
FLDIGIT: DS 1
FAM: DS 4
FAE: DS 1
FAS: DS 1
FBM: DS 4
FBE: DS 1
FBS: DS 1
FRM: DS 4
FRE: DS 2
FRS: DS 1
FCOUNT: DS 1
FTEMP: DS 1
FRET: DS 2
FOUTRET: DS 2
FPROD: DS 6
FSHIFT: DS 6
FREM: DS 4
