SECTION CODE
C69746F61:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE1
    ADD HL,SP
    LD SP,HL
SECTION CODE
    LD HL,6
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
    LD HL,4
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x2710
    PUSH DE
    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x7FFF
    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B0_TRUE
    JP C80_B0_END
C80_B0_TRUE:
    INC HL
C80_B0_END:

    LD A,H
    OR L
    JP Z,C80_I0_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0x002D
    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I0_ELSE:
C80_W0_TEST:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B1_TRUE
    JP C80_B1_END
C80_B1_TRUE:
    INC HL
C80_B1_END:

    LD A,H
    OR L
    JP Z,C80_W0_END

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_W1_TEST:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B2_TRUE
    JP C80_B2_END
C80_B2_TRUE:
    INC HL
C80_B2_END:

    LD A,H
    OR L
    JP Z,C80_W1_END

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W1_TEST
C80_W1_END:

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B3_TRUE
    JP C80_B3_END
C80_B3_TRUE:
    INC HL
C80_B3_END:

    LD A,H
    OR L
    JP Z,C80_I1_ELSE

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I1_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B4_TRUE
    JP C80_B4_END
C80_B4_TRUE:
    INC HL
C80_B4_END:

    LD A,H
    OR L
    JP Z,C80_I2_ELSE

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I2_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B5_TRUE
    JP C80_B5_END
C80_B5_TRUE:
    INC HL
C80_B5_END:

    LD A,H
    OR L
    JP Z,C80_I3_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I3_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x2710
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B6_TRUE
    JP C80_B6_END
C80_B6_TRUE:
    INC HL
C80_B6_END:

    LD A,H
    OR L
    JP Z,C80_I4_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x03E8
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I4_END
C80_I4_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x03E8
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B7_TRUE
    JP C80_B7_END
C80_B7_TRUE:
    INC HL
C80_B7_END:

    LD A,H
    OR L
    JP Z,C80_I5_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0064
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I5_END
C80_I5_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0064
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B8_TRUE
    JP C80_B8_END
C80_B8_TRUE:
    INC HL
C80_B8_END:

    LD A,H
    OR L
    JP Z,C80_I6_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x000A
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I6_END
C80_I6_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B9_TRUE
    JP C80_B9_END
C80_B9_TRUE:
    INC HL
C80_B9_END:

    LD A,H
    OR L
    JP Z,C80_I7_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I7_END
C80_I7_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I7_END:
C80_I6_END:
C80_I5_END:
C80_I4_END:
    JP C80_W0_TEST
C80_W0_END:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE1 EQU 0x000E
SECTION CODE
C6338305F7072696E745F696E74:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE2
    ADD HL,SP
    LD SP,HL
SECTION CODE
    LD HL,4
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C69746F61
    POP BC
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6338305F7772697465
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE2 EQU 0x000E
SECTION CODE
C6338305F6E65776C696E65:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE3
    ADD HL,SP
    LD SP,HL
SECTION CODE

    LD HL,0x000D
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x000A
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0x0000
    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE3 EQU 0x0002
SECTION CODE
C6338305F66746F61:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE4
    ADD HL,SP
    LD SP,HL
SECTION CODE
    LD HL,6
    PUSH IX
    POP DE
    ADD HL,DE
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    LD HL,4
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0x0002
    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    LD A,(HL)
    LD L,A
    LD H,0

    PUSH DE
    PUSH HL

    LD HL,0x0080
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B10_TRUE
    JP C80_B10_END
C80_B10_TRUE:
    INC HL
C80_B10_END:

    LD A,H
    OR L
    JP Z,C80_I8_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0x0003
    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    LD A,(HL)
    LD L,A
    LD H,0

    PUSH DE
    PUSH HL

    LD HL,0x007F
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B11_TRUE
    JP C80_B11_END
C80_B11_TRUE:
    INC HL
C80_B11_END:

    LD A,H
    OR L
    JP Z,C80_I9_ELSE

    LD HL,0x0001
    XOR A
    SUB L
    LD L,A
    LD A,0
    SBC A,H
    LD H,A

    LD SP,IX
    POP IX
    RET
C80_I9_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0x0003
    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    LD A,(HL)
    LD L,A
    LD H,0

    PUSH DE
    PUSH HL

    LD HL,0x00FF
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B12_TRUE
    JP C80_B12_END
C80_B12_TRUE:
    INC HL
C80_B12_END:

    LD A,H
    OR L
    JP Z,C80_I10_ELSE

    LD HL,0x0001
    XOR A
    SUB L
    LD L,A
    LD A,0
    SBC A,H
    LD H,A

    LD SP,IX
    POP IX
    RET
C80_I10_ELSE:
C80_I8_ELSE:

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0

    CALL C80_FCMP
    LD HL,0
    JP C,C80_B13_TRUE
    JP C80_B13_END
C80_B13_TRUE:
    INC HL
C80_B13_END:

    LD A,H
    OR L
    JP Z,C80_I11_ELSE

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    LD A,D
    XOR 128
    LD D,A

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
C80_I11_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x33,0x32,0x37,0x36,0x37,0x2E,0x30,0

    CALL C80_FCMP
    LD HL,0
    JP C,C80_B14_END
    JP Z,C80_B14_END
    INC HL
C80_B14_END:

    LD A,H
    OR L
    JP Z,C80_I12_ELSE

    LD HL,0x0001
    XOR A
    SUB L
    LD L,A
    LD A,0
    SBC A,H
    LD H,A

    LD SP,IX
    POP IX
    RET
C80_I12_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0x30,0x30,0x30,0x35,0

    CALL C80_FCMP
    LD HL,0
    JP C,C80_B15_TRUE
    JP C80_B15_END
C80_B15_TRUE:
    INC HL
C80_B15_END:

    LD A,H
    OR L
    JP Z,C80_I13_ELSE

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I13_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0x30,0x30,0x30,0x35,0

    CALL C80_FADD

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_F2I

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    CALL C80_I2F

    CALL C80_FSUB

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x31,0x30,0x30,0x30,0x30,0x2E,0x30,0

    CALL C80_FMUL

    CALL C80_F2I

    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD A,H
    OR L
    JP Z,C80_I14_ELSE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0x0000
    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0x002D
    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I14_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16

    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    PUSH HL
    CALL C69746F61
    POP BC
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B16_TRUE
    JP C80_B16_END
C80_B16_TRUE:
    INC HL
C80_B16_END:

    LD A,H
    OR L
    JP Z,C80_I15_ELSE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0x002E
    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0x03E8
    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_W2_TEST:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B17_TRUE
    JP C80_B17_END
C80_B17_TRUE:
    INC HL
C80_B17_END:

    LD A,H
    OR L
    JP Z,C80_W2_END

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFEA
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_W3_TEST:

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B18_TRUE
    JP C80_B18_END
C80_B18_TRUE:
    INC HL
C80_B18_END:

    LD A,H
    OR L
    JP Z,C80_W3_END

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFEA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFEA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W3_TEST
C80_W3_END:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0xFFEA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x03E8
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B19_TRUE
    JP C80_B19_END
C80_B19_TRUE:
    INC HL
C80_B19_END:

    LD A,H
    OR L
    JP Z,C80_I16_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0064
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I16_END
C80_I16_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0064
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B20_TRUE
    JP C80_B20_END
C80_B20_TRUE:
    INC HL
C80_B20_END:

    LD A,H
    OR L
    JP Z,C80_I17_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x000A
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I17_END
C80_I17_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B21_TRUE
    JP C80_B21_END
C80_B21_TRUE:
    INC HL
C80_B21_END:

    LD A,H
    OR L
    JP Z,C80_I18_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I18_END
C80_I18_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I18_END:
C80_I17_END:
C80_I16_END:
    JP C80_W2_TEST
C80_W2_END:
C80_W4_TEST:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    LD A,(HL)
    LD L,A
    LD H,0

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B22_TRUE
    JP C80_B22_END
C80_B22_TRUE:
    INC HL
C80_B22_END:

    LD A,H
    OR L
    JP Z,C80_W4_END

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W4_TEST
C80_W4_END:
C80_I15_ELSE:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0001
    CALL C80_MUL16
    POP DE
    ADD HL,DE

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE4 EQU 0x0016
SECTION CODE
C6E6578745F63686172:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE5
    ADD HL,SP
    LD SP,HL
SECTION CODE
    LD HL,4
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
    CALL C6338305F67657463686172

    PUSH DE
    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE5 EQU 0x0004
SECTION CODE
C6E756D626572:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE6
    ADD HL,SP
    LD SP,HL
SECTION CODE
    LD HL,4
    PUSH IX
    POP DE
    ADD HL,DE
    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0

    PUSH DE
    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
C80_W5_TEST:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0020
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B23_TRUE
    JP C80_B23_END
C80_B23_TRUE:
    INC HL
C80_B23_END:

    LD A,H
    OR L
    JP Z,C80_W5_END

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
    JP C80_W5_TEST
C80_W5_END:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B24_TRUE
    JP C80_B24_END
C80_B24_TRUE:
    INC HL
C80_B24_END:

    LD A,H
    OR L
    JP Z,C80_I19_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
    JP C80_I19_END
C80_I19_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002B
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B25_TRUE
    JP C80_B25_END
C80_B25_TRUE:
    INC HL
C80_B25_END:

    LD A,H
    OR L
    JP Z,C80_I20_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_I20_ELSE:
C80_I19_END:

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_W6_TEST:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B26_TRUE
    JP C80_B26_END
C80_B26_TRUE:
    INC HL
C80_B26_END:

    LD A,H
    OR L
    JP Z,C80_W6_END

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0039
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP C,C80_B27_END
    JP Z,C80_B27_END
    INC HL
C80_B27_END:

    LD A,H
    OR L
    JP Z,C80_I21_ELSE
    JP C80_W6_END
C80_I21_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000C
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B28_TRUE
    JP C80_B28_END
C80_B28_TRUE:
    INC HL
C80_B28_END:

    LD A,H
    OR L
    JP Z,C80_I22_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I22_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B29_TRUE
    JP C80_B29_END
C80_B29_TRUE:
    INC HL
C80_B29_END:

    LD A,H
    OR L
    JP Z,C80_I23_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x31,0x30,0x2E,0x30,0

    CALL C80_FMUL

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    CALL C80_I2F

    CALL C80_FADD

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
C80_I23_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x33,0x32,0x37,0x36,0x37,0x2E,0x30,0

    CALL C80_FCMP
    LD HL,0
    JP C,C80_B30_END
    JP Z,C80_B30_END
    INC HL
C80_B30_END:

    LD A,H
    OR L
    JP Z,C80_I24_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I24_ELSE:

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
    JP C80_W6_TEST
C80_W6_END:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002E
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B31_TRUE
    JP C80_B31_END
C80_B31_TRUE:
    INC HL
C80_B31_END:

    LD A,H
    OR L
    JP Z,C80_I25_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    CALL C80_FLIT
    DB 0x31,0x2E,0x30,0

    PUSH DE
    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
C80_W7_TEST:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B32_TRUE
    JP C80_B32_END
C80_B32_TRUE:
    INC HL
C80_B32_END:

    LD A,H
    OR L
    JP Z,C80_W7_END

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0039
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP C,C80_B33_END
    JP Z,C80_B33_END
    INC HL
C80_B33_END:

    LD A,H
    OR L
    JP Z,C80_I26_ELSE
    JP C80_W7_END
C80_I26_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x31,0x30,0x2E,0x30,0

    CALL C80_FDIV

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0006
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B34_TRUE
    JP C80_B34_END
C80_B34_TRUE:
    INC HL
C80_B34_END:

    LD A,H
    OR L
    JP Z,C80_I27_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I27_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B35_TRUE
    JP C80_B35_END
C80_B35_TRUE:
    INC HL
C80_B35_END:

    LD A,H
    OR L
    JP Z,C80_I28_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    CALL C80_I2F

    PUSH DE
    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_FMUL

    CALL C80_FADD

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
C80_I28_ELSE:

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W7_TEST
C80_W7_END:
C80_I25_ELSE:

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B36_TRUE
    JP C80_B36_END
C80_B36_TRUE:
    INC HL
C80_B36_END:

    LD A,H
    OR L
    JP Z,C80_I29_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I29_ELSE:

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0065
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B37_TRUE
    JP C80_B37_END
C80_B37_TRUE:
    INC HL
C80_B37_END:

    LD A,H
    OR L
    JP Z,C80_I30_ELSE

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I30_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0045
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B38_TRUE
    JP C80_B38_END
C80_B38_TRUE:
    INC HL
C80_B38_END:

    LD A,H
    OR L
    JP Z,C80_I31_ELSE

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I31_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD A,H
    OR L
    JP Z,C80_I32_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B39_TRUE
    JP C80_B39_END
C80_B39_TRUE:
    INC HL
C80_B39_END:

    LD A,H
    OR L
    JP Z,C80_I33_ELSE

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I33_END
C80_I33_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002B
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B40_TRUE
    JP C80_B40_END
C80_B40_TRUE:
    INC HL
C80_B40_END:

    LD A,H
    OR L
    JP Z,C80_I34_ELSE

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I34_ELSE:
C80_I33_END:

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0x0000
    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE
C80_W8_TEST:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B41_TRUE
    JP C80_B41_END
C80_B41_TRUE:
    INC HL
C80_B41_END:

    LD A,H
    OR L
    JP Z,C80_W8_END

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0039
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP C,C80_B42_END
    JP Z,C80_B42_END
    INC HL
C80_B42_END:

    LD A,H
    OR L
    JP Z,C80_I35_ELSE
    JP C80_W8_END
C80_I35_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0002
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NC,C80_B43_TRUE
    JP C80_B43_END
C80_B43_TRUE:
    INC HL
C80_B43_END:

    LD A,H
    OR L
    JP Z,C80_I36_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I36_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B44_TRUE
    JP C80_B44_END
C80_B44_TRUE:
    INC HL
C80_B44_END:

    LD A,H
    OR L
    JP Z,C80_I37_ELSE

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    CALL C80_MUL16
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0x0030
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I37_ELSE:

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0006
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP C,C80_B45_END
    JP Z,C80_B45_END
    INC HL
C80_B45_END:

    LD A,H
    OR L
    JP Z,C80_I38_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I38_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    ADD HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFF2
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W8_TEST
C80_W8_END:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B46_TRUE
    JP C80_B46_END
C80_B46_TRUE:
    INC HL
C80_B46_END:

    LD A,H
    OR L
    JP Z,C80_I39_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I39_ELSE:

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B47_TRUE
    JP C80_B47_END
C80_B47_TRUE:
    INC HL
C80_B47_END:

    LD A,H
    OR L
    JP Z,C80_I40_ELSE
C80_W9_TEST:

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B48_TRUE
    JP C80_B48_END
C80_B48_TRUE:
    INC HL
C80_B48_END:

    LD A,H
    OR L
    JP Z,C80_W9_END

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD A,H
    OR L
    JP Z,C80_I41_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x31,0x30,0x2E,0x30,0

    CALL C80_FDIV

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
    JP C80_I41_END
C80_I41_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x31,0x30,0x2E,0x30,0

    CALL C80_FMUL

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
C80_I41_END:

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFEE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W9_TEST
C80_W9_END:
C80_I40_ELSE:
C80_I32_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x33,0x32,0x37,0x36,0x37,0x2E,0x30,0

    CALL C80_FCMP
    LD HL,0
    JP C,C80_B49_END
    JP Z,C80_B49_END
    INC HL
C80_B49_END:

    LD A,H
    OR L
    JP Z,C80_I42_ELSE

    LD HL,0xFFFE
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I42_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B50_TRUE
    JP C80_B50_END
C80_B50_TRUE:
    INC HL
C80_B50_END:

    LD A,H
    OR L
    JP Z,C80_I43_ELSE

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    LD A,D
    XOR 128
    LD D,A

    LD SP,IX
    POP IX
    RET
C80_I43_ELSE:

    LD HL,0xFFF8
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD SP,IX
    POP IX
    RET

C80_SIZE6 EQU 0x0014
SECTION CODE
PUBLIC _C_MAIN
_C_MAIN:

    PUSH IX
    LD IX,0
    ADD IX,SP
    LD HL,-C80_SIZE7
    ADD HL,SP
    LD SP,HL
SECTION CODE
C80_W10_TEST:

    LD HL,0x0001
    LD A,H
    OR L
    JP Z,C80_W10_END

    LD HL,0x003E
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0020
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0000
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0071
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B51_TRUE
    JP C80_B51_END
C80_B51_TRUE:
    INC HL
C80_B51_END:

    LD A,H
    OR L
    JP Z,C80_I44_ELSE

    LD HL,0x0000
    LD SP,IX
    POP IX
    RET
C80_I44_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B52_TRUE
    JP C80_B52_END
C80_B52_TRUE:
    INC HL
C80_B52_END:

    LD A,H
    OR L
    JP Z,C80_I45_ELSE
    JP C80_W10_TEST
C80_I45_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B53_TRUE
    JP C80_B53_END
C80_B53_TRUE:
    INC HL
C80_B53_END:

    LD A,H
    OR L
    JP Z,C80_I46_ELSE
    JP C80_W10_TEST
C80_I46_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E756D626572
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
C80_W11_TEST:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0020
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B54_TRUE
    JP C80_B54_END
C80_B54_TRUE:
    INC HL
C80_B54_END:

    LD A,H
    OR L
    JP Z,C80_W11_END

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W11_TEST
C80_W11_END:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E756D626572
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
C80_W12_TEST:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0020
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B55_TRUE
    JP C80_B55_END
C80_B55_TRUE:
    INC HL
C80_B55_END:

    LD A,H
    OR L
    JP Z,C80_W12_END

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W12_TEST
C80_W12_END:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B56_TRUE
    JP C80_B56_END
C80_B56_TRUE:
    INC HL
C80_B56_END:

    LD A,H
    OR L
    JP Z,C80_I47_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B57_TRUE
    JP C80_B57_END
C80_B57_TRUE:
    INC HL
C80_B57_END:

    LD A,H
    OR L
    JP Z,C80_I48_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I48_ELSE:
C80_I47_ELSE:

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0

    PUSH DE
    PUSH HL

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    INC HL
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002B
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B58_TRUE
    JP C80_B58_END
C80_B58_TRUE:
    INC HL
C80_B58_END:

    LD A,H
    OR L
    JP Z,C80_I49_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_FADD

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
    JP C80_I49_END
C80_I49_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B59_TRUE
    JP C80_B59_END
C80_B59_TRUE:
    INC HL
C80_B59_END:

    LD A,H
    OR L
    JP Z,C80_I50_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_FSUB

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
    JP C80_I50_END
C80_I50_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B60_TRUE
    JP C80_B60_END
C80_B60_TRUE:
    INC HL
C80_B60_END:

    LD A,H
    OR L
    JP Z,C80_I51_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_FMUL

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
    JP C80_I51_END
C80_I51_ELSE:

    LD HL,0xFFF4
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x002F
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B61_TRUE
    JP C80_B61_END
C80_B61_TRUE:
    INC HL
C80_B61_END:

    LD A,H
    OR L
    JP Z,C80_I52_ELSE

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    CALL C80_FLIT
    DB 0x30,0x2E,0x30,0

    CALL C80_FCMP
    LD HL,0
    JP Z,C80_B62_TRUE
    JP C80_B62_END
C80_B62_TRUE:
    INC HL
C80_B62_END:

    LD A,H
    OR L
    JP Z,C80_I53_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I53_END
C80_I53_ELSE:

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFF6
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFF0
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    CALL C80_FDIV

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    INC BC
    LD A,E
    LD (BC),A
    INC BC
    LD A,D
    LD (BC),A
C80_I53_END:
    JP C80_I52_END
C80_I52_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I52_END:
C80_I51_END:
C80_I50_END:
C80_I49_END:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B63_TRUE
    JP C80_B63_END
C80_B63_TRUE:
    INC HL
C80_B63_END:

    LD A,H
    OR L
    JP Z,C80_I54_ELSE

    LD HL,0xFFEC
    PUSH IX
    POP BC
    ADD HL,BC
    LD C,(HL)
    INC HL
    LD B,(HL)
    INC HL
    LD E,(HL)
    INC HL
    LD D,(HL)
    LD H,B
    LD L,C

    PUSH DE
    PUSH HL

    LD HL,0xFFDE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6338305F66746F61
    POP BC
    POP BC
    POP BC

    PUSH DE
    PUSH HL

    LD HL,0xFFDC
    PUSH IX
    POP BC
    ADD HL,BC
    POP DE
    LD (HL),E
    INC HL
    LD (HL),D
    POP DE

    LD HL,0xFFDC
    PUSH IX
    POP BC
    ADD HL,BC

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0001
    XOR A
    SUB L
    LD L,A
    LD A,0
    SBC A,H
    LD H,A

    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B64_TRUE
    JP C80_B64_END
C80_B64_TRUE:
    INC HL
C80_B64_END:

    LD A,H
    OR L
    JP Z,C80_I55_ELSE

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    PUSH HL

    LD HL,0x0001
    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_I55_ELSE:
C80_I54_ELSE:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0002
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x0000
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B65_TRUE
    JP C80_B65_END
C80_B65_TRUE:
    INC HL
C80_B65_END:

    LD A,H
    OR L
    JP Z,C80_I56_ELSE

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x003D
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0020
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFDE
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6338305F7772697465
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6338305F6E65776C696E65

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_I56_END
C80_I56_ELSE:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0045
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0052
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0x0052
    PUSH HL
    CALL C6338305F70757463686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6338305F6E65776C696E65

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
C80_W13_TEST:

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000D
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP NZ,C80_B66_TRUE
    JP C80_B66_END
C80_B66_TRUE:
    INC HL
C80_B66_END:

    LD A,H
    OR L
    JP Z,C80_W13_END

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    LD DE,0x0000
    ADD HL,DE

    LD E,(HL)
    INC HL
    LD D,(HL)
    EX DE,HL

    PUSH DE
    PUSH HL

    LD HL,0x000A
    EX DE,HL
    POP HL
    OR A
    SBC HL,DE
    POP BC
    LD HL,0
    JP Z,C80_B67_TRUE
    JP C80_B67_END
C80_B67_TRUE:
    INC HL
C80_B67_END:

    LD A,H
    OR L
    JP Z,C80_I57_ELSE
    JP C80_W13_END
C80_I57_ELSE:

    LD HL,0xFFFA
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL

    LD HL,0xFFFC
    PUSH IX
    POP BC
    ADD HL,BC

    PUSH HL
    CALL C6E6578745F63686172
    POP BC

    POP BC
    LD A,L
    LD (BC),A
    INC BC
    LD A,H
    LD (BC),A
    JP C80_W13_TEST
C80_W13_END:
C80_I56_END:
    JP C80_W10_TEST
C80_W10_END:

    LD HL,0x0000
    LD SP,IX
    POP IX
    RET

    LD HL,0

    LD DE,0

    LD SP,IX
    POP IX
    RET

C80_SIZE7 EQU 0x0024

C80_MUL16:
    PUSH BC
    PUSH HL
    POP BC
    LD HL,0
    LD A,16
C80_MUL16_LOOP:
    BIT 0,E
    JR Z,C80_MUL16_SKIP
    ADD HL,BC
C80_MUL16_SKIP:
    SRL D
    RR E
    SLA C
    RL B
    DEC A
    JR NZ,C80_MUL16_LOOP
    POP BC
    RET

C80_INDIRECT: JP (HL)

INCLUDE "/SRC/C80/LIB/FLOAT.ASM"
