; ============================================================
;  The Wizard of the Ages  -  reconstructed 6502 source
;  Reconstructed from the-wizard-of-the-ages.prg (42300 bytes)
;  Target: Commodore 64 (PAL), load addr $0801, ends $AD3D
;  Assemble with ca65/ACME; syntax kept standard 6502.
; ============================================================

* = $0801

; ---- BASIC stub: 10 SYS 2064 ----
.word $080C          ; next line pointer -> $080C (end)
.word 10             ; line length
.byte $9E            ; SYS token
.text "2064"         ; argument = 2064 = $0810
.byte 0,0,0,0,0,0    ; terminator + padding to $0810


; ============================================================
; INIT / startup  (copy 4K $9D3B->$D000, vectors, CIA2, zero-page)
; ============================================================
init:
    SEI
    CLD
    LDX #$FF
    TXS
    LDA #$7F
    STA $DC0D
    STA $DD0D
    LDA $DC0D
    LDA $DD0D
    LDA #$34
    STA $01
    LDA #$3B
    STA $02
    LDA #$9D
    STA $03
    LDA #$00
    STA $04
    LDA #$D0
    STA $05
    LDX #$10
    LDY #$00
loc_083B:
    LDA ($02),y
    STA ($04),y
    INY
    BNE loc_083B
    INC $03
    INC $05
    DEX
    BNE loc_083B
    LDA #$35
    STA $01
    LDA #$00
    TAX
loc_0850:
    STA $02,x
    INX
    CPX #$FA
    BNE loc_0850
    STA $D020
    STA $D011
    LDA #$8B
    STA $FFFA
    LDA #$08
    STA $FFFB
    LDA $DD02
    ORA #$03
    STA $DD02
    LDA $DD00
    AND #$FC
    STA $DD00
    LDA #$00
    STA $DC02
    JSR init_tbl
    LDA #$2C
    LDY #$3E
    LDX #$00
    JSR delay_setup
    JMP main

; ============================================================
; IRQ stub + delay / print helpers
; ============================================================
irq:
    RTI
delay_setup:
    STX $08
    LDX #$E8
    STX $09
    JMP print_str
init_tbl:
    LDA #$00
    STA $02
    LDA #$B0
    STA $03
    LDX #$00
loc_089F:
    LDA $02
    STA $B900,x
    CLC
    ADC #$0A
    STA $02
    LDA $03
    STA $BA00,x
    ADC #$00
    STA $03
    INX
    BNE loc_089F
    RTS
print_wrap:
    SEI
    PHA
    LDA #$34
    STA $01
    PLA
    JSR print_str
    LDA #$35
    STA $01
    CLI
    RTS

; ============================================================
; STRING / TILE PRINT ENGINE  (draw string from ($06) to ($08))
; ============================================================
print_str:
    STA $06
    STY $07
loc_08CA:
    LDY #$00
    LDA ($06),y
    BEQ print_rts
    INC $06
    BNE loc_08D6
    INC $07
loc_08D6:
    TAX
    BMI loc_08E9
loc_08D9:
    LDA ($06),y
    STA ($08),y
    INY
    DEX
    BNE loc_08D9
    TYA
    JSR put_char
    TYA
    JMP put_char2
loc_08E9:
    AND #$3F
    CLC
    ADC #$03
    STA $0A
    TXA
    AND #$40
    BEQ loc_0906
    LDA $08
    SEC
    SBC ($06),y
    STA $02
    LDA $09
    SBC #$00
    STA $03
    LDA #$01
    BNE loc_0916
loc_0906:
    LDA $08
    SEC
    SBC ($06),y
    STA $02
    INY
    LDA $09
    SBC ($06),y
    STA $03
    LDA #$02
loc_0916:
    JSR put_char
    LDY #$00
loc_091B:
    LDA ($02),y
    STA ($08),y
    INY
    CPY $0A
    BNE loc_091B
    TYA
put_char2:
    CLC
    ADC $08
    STA $08
    BCC loc_08CA
    INC $09
    BNE loc_08CA
put_char:
    CLC
    ADC $06
    STA $06
    BCC loc_0939
    INC $07
loc_0939:
    RTS
print_rts:
    RTS
; ---- data $093B-$09C3 (137 bytes) ----
        .byte $48,$8A,$48,$98,$48,$0E,$19,$D0,$A6,$25,$F0,$49,$EC,$70,$B8,$F0  ; 093B "H.H.H....%.I.p.."
        .byte $1A,$BD,$79,$B8,$AC,$6E,$B8,$E8,$EC,$70,$B8,$8D,$21,$D0,$D0,$61  ; 094B "..y..n...p..!..a"
        .byte $8C,$22,$D0,$AC,$6F,$B8,$8C,$23,$D0,$D0,$56,$A0,$02,$88,$D0,$FD  ; 095B "."..o..#..V....."
        .byte $A9,$00,$8D,$21,$D0,$A9,$0A,$8D,$18,$D0,$A9,$C8,$8D,$16,$D0,$E6  ; 096B "...!............"
        .byte $15,$A2,$00,$86,$25,$A9,$1E,$8D,$12,$D0,$AD,$11,$D0,$29,$7F,$8D  ; 097B "....%........).."
        .byte $11,$D0,$4C,$C4,$09,$A5,$E5,$8D,$16,$D0,$A5,$E6,$8D,$18,$D0,$AD  ; 098B "..L............."
        .byte $79,$B8,$8D,$21,$D0,$AD,$61,$B8,$8D,$22,$D0,$AD,$62,$B8,$8D,$23  ; 099B "y..!..a.."..b..#"
        .byte $D0,$E8,$86,$25,$BD,$71,$B8,$8D,$12,$D0,$58,$20,$D0,$31,$4C,$C4  ; 09AB "...%.q....X .1L."
        .byte $09,$86,$25,$BD,$71,$B8,$8D,$12,$D0  ; 09BB "..%.q...."
    PLA
    TAY
    PLA
    TAX
    PLA
    RTI

; ============================================================
; NMI (raster) HANDLER
; ============================================================
nmi:
    PHA
    TXA
    PHA
    TYA
    PHA
    ASL $D019
    INC $15
    JSR music_tick
    JMP $09C4

; ============================================================
; NMI / raster IRQ setup
; ============================================================
init_nmi:
    LDA #$CA
    LDY #$09
    LDX #$FA
    BNE loc_09E8
    LDA #$3B
    LDY #$09
    LDX #$FA
loc_09E8:
    SEI
    STA $FFFE
    STY $FFFF
    STX $D012
    LDA $D011
    AND #$7F
    STA $D011
    LDA #$00
    STA $25
    LDA #$01
    STA $D01A
    ASL $D019
    CLI
    RTS
wait_frame:
    LDA $15
loc_0A0A:
    CMP $15
    BEQ loc_0A0A
    RTS
sub_0A0F:
    LDX #$00
    LDA $D801,x
    STA $D800,x
    LDA $D829,x
    STA $D828,x
    LDA $D851,x
    STA $D850,x
    LDA $D879,x
    STA $D878,x
    LDA $D8A1,x
    STA $D8A0,x
    LDA $D8C9,x
    STA $D8C8,x
    LDA $D8F1,x
    STA $D8F0,x
    LDA $D919,x
    STA $D918,x
    LDA $D941,x
    STA $D940,x
    LDA $D969,x
    STA $D968,x
    LDA $D991,x
    STA $D990,x
    LDA $D9B9,x
    STA $D9B8,x
    LDA $D9E1,x
    STA $D9E0,x
    LDA $DA09,x
    STA $DA08,x
    LDA $DA31,x
    STA $DA30,x
    LDA $DA59,x
    STA $DA58,x
    LDA $DA81,x
    STA $DA80,x
    LDA $DAA9,x
    STA $DAA8,x
    LDA $DAD1,x
    STA $DAD0,x
    INX
    CPX #$27
    BEQ loc_0A8B
    JMP $0A11
loc_0A8B:
    LDX #$27
    JMP sub_0B0C
sub_0A90:
    LDX #$26
    LDA $D800,x
    STA $D801,x
    LDA $D828,x
    STA $D829,x
    LDA $D850,x
    STA $D851,x
    LDA $D878,x
    STA $D879,x
    LDA $D8A0,x
    STA $D8A1,x
    LDA $D8C8,x
    STA $D8C9,x
    LDA $D8F0,x
    STA $D8F1,x
    LDA $D918,x
    STA $D919,x
    LDA $D940,x
    STA $D941,x
    LDA $D968,x
    STA $D969,x
    LDA $D990,x
    STA $D991,x
    LDA $D9B8,x
    STA $D9B9,x
    LDA $D9E0,x
    STA $D9E1,x
    LDA $DA08,x
    STA $DA09,x
    LDA $DA30,x
    STA $DA31,x
    LDA $DA58,x
    STA $DA59,x
    LDA $DA80,x
    STA $DA81,x
    LDA $DAA8,x
    STA $DAA9,x
    LDA $DAD0,x
    STA $DAD1,x
    DEX
    BMI loc_0B0A
    JMP $0A92
loc_0B0A:
    LDX #$00
sub_0B0C:
    LDA $BB00
    STA $D800,x
    LDA $BB01
    STA $D828,x
    LDA $BB02
    STA $D850,x
    LDA $BB03
    STA $D878,x
    LDA $BB04
    STA $D8A0,x
    LDA $BB05
    STA $D8C8,x
    LDA $BB06
    STA $D8F0,x
    LDA $BB07
    STA $D918,x
    LDA $BB08
    STA $D940,x
    LDA $BB09
    STA $D968,x
    LDA $BB0A
    STA $D990,x
    LDA $BB0B
    STA $D9B8,x
    LDA $BB0C
    STA $D9E0,x
    LDA $BB0D
    STA $DA08,x
    LDA $BB0E
    STA $DA30,x
    LDA $BB0F
    STA $DA58,x
    LDA $BB10
    STA $DA80,x
    LDA $BB11
    STA $DAA8,x
    LDA $BB12
    STA $DAD0,x
    RTS
    LDA $E3
    CMP #$01
    BNE loc_0B88
    JMP $0BAC
loc_0B88:
    CMP #$03
    BNE loc_0B8F
    JMP $0C53
loc_0B8F:
    LDA $1C
    CLC
    ADC #$01
    STA $1E
    LDA $1D
    ADC #$00
    STA $1F
    LDX #$27
    JSR sub_0E3F
    LDA #$FF
    STA $1E
    STA $1F
    LDA #$01
    STA $E3
    RTS
    LDA $20
    BEQ loc_0BB3
    JMP $0C02
loc_0BB3:
    LDX #$00
    LDA $C001,x
    STA $C400,x
    LDA $C029,x
    STA $C428,x
    LDA $C051,x
    STA $C450,x
    LDA $C079,x
    STA $C478,x
    LDA $C0A1,x
    STA $C4A0,x
    LDA $C0C9,x
    STA $C4C8,x
    LDA $C0F1,x
    STA $C4F0,x
    LDA $C119,x
    STA $C518,x
    LDA $C141,x
    STA $C540,x
    LDA $C169,x
    STA $C568,x
    LDA $C191,x
    STA $C590,x
    INX
    CPX #$27
    BEQ loc_0BFF
    JMP $0BB5
loc_0BFF:
    JMP loc_0C4E
    LDX #$00
    LDA $C401,x
    STA $C000,x
    LDA $C429,x
    STA $C028,x
    LDA $C451,x
    STA $C050,x
    LDA $C479,x
    STA $C078,x
    LDA $C4A1,x
    STA $C0A0,x
    LDA $C4C9,x
    STA $C0C8,x
    LDA $C4F1,x
    STA $C0F0,x
    LDA $C519,x
    STA $C118,x
    LDA $C541,x
    STA $C140,x
    LDA $C569,x
    STA $C168,x
    LDA $C591,x
    STA $C190,x
    INX
    CPX #$27
    BEQ loc_0C4E
    JMP $0C04
loc_0C4E:
    LDA #$03
    STA $E3
    RTS
    LDA $20
    BEQ loc_0C5A
    JMP $0C97
loc_0C5A:
    LDX #$00
    LDA $C1B9,x
    STA $C5B8,x
    LDA $C1E1,x
    STA $C5E0,x
    LDA $C209,x
    STA $C608,x
    LDA $C231,x
    STA $C630,x
    LDA $C259,x
    STA $C658,x
    LDA $C281,x
    STA $C680,x
    LDA $C2A9,x
    STA $C6A8,x
    LDA $C2D1,x
    STA $C6D0,x
    INX
    CPX #$27
    BEQ loc_0C94
    JMP $0C5C
loc_0C94:
    JMP loc_0CD1
    LDX #$00
    LDA $C5B9,x
    STA $C1B8,x
    LDA $C5E1,x
    STA $C1E0,x
    LDA $C609,x
    STA $C208,x
    LDA $C631,x
    STA $C230,x
    LDA $C659,x
    STA $C258,x
    LDA $C681,x
    STA $C280,x
    LDA $C6A9,x
    STA $C2A8,x
    LDA $C6D1,x
    STA $C2D0,x
    INX
    CPX #$27
    BEQ loc_0CD1
    JMP $0C99
loc_0CD1:
    LDA #$00
    STA $E3
    LDA $1C
    CLC
    ADC #$01
    STA $1E
    LDA $1D
    ADC #$00
    STA $1F
    RTS
    LDA $E3
    CMP #$02
    BNE loc_0CEC
    JMP $0D10
loc_0CEC:
    CMP #$04
    BNE loc_0CF3
    JMP $0DB3
loc_0CF3:
    LDA $1C
    SEC
    SBC #$01
    STA $1E
    LDA $1D
    SBC #$00
    STA $1F
    LDX #$00
    JSR sub_0E3F
    LDA #$FF
    STA $1E
    STA $1F
    LDA #$02
    STA $E3
    RTS
    LDA $20
    BEQ loc_0D17
    JMP $0D64
loc_0D17:
    LDX #$26
    LDA $C000,x
    STA $C401,x
    LDA $C028,x
    STA $C429,x
    LDA $C050,x
    STA $C451,x
    LDA $C078,x
    STA $C479,x
    LDA $C0A0,x
    STA $C4A1,x
    LDA $C0C8,x
    STA $C4C9,x
    LDA $C0F0,x
    STA $C4F1,x
    LDA $C118,x
    STA $C519,x
    LDA $C140,x
    STA $C541,x
    LDA $C168,x
    STA $C569,x
    LDA $C190,x
    STA $C591,x
    DEX
    BMI loc_0D61
    JMP $0D19
loc_0D61:
    JMP loc_0DAE
    LDX #$26
    LDA $C400,x
    STA $C001,x
    LDA $C428,x
    STA $C029,x
    LDA $C450,x
    STA $C051,x
    LDA $C478,x
    STA $C079,x
    LDA $C4A0,x
    STA $C0A1,x
    LDA $C4C8,x
    STA $C0C9,x
    LDA $C4F0,x
    STA $C0F1,x
    LDA $C518,x
    STA $C119,x
    LDA $C540,x
    STA $C141,x
    LDA $C568,x
    STA $C169,x
    LDA $C590,x
    STA $C191,x
    DEX
    BMI loc_0DAE
    JMP $0D66
loc_0DAE:
    LDA #$04
    STA $E3
    RTS
    LDA $20
    BEQ loc_0DBA
    JMP $0DF5
loc_0DBA:
    LDX #$26
    LDA $C1B8,x
    STA $C5B9,x
    LDA $C1E0,x
    STA $C5E1,x
    LDA $C208,x
    STA $C609,x
    LDA $C230,x
    STA $C631,x
    LDA $C258,x
    STA $C659,x
    LDA $C280,x
    STA $C681,x
    LDA $C2A8,x
    STA $C6A9,x
    LDA $C2D0,x
    STA $C6D1,x
    DEX
    BMI loc_0DF2
    JMP $0DBC
loc_0DF2:
    JMP loc_0E2D
    LDX #$26
    LDA $C5B8,x
    STA $C1B9,x
    LDA $C5E0,x
    STA $C1E1,x
    LDA $C608,x
    STA $C209,x
    LDA $C630,x
    STA $C231,x
    LDA $C658,x
    STA $C259,x
    LDA $C680,x
    STA $C281,x
    LDA $C6A8,x
    STA $C2A9,x
    LDA $C6D0,x
    STA $C2D1,x
    DEX
    BMI loc_0E2D
    JMP $0DF7
loc_0E2D:
    LDA #$00
    STA $E3
    LDA $1C
    SEC
    SBC #$01
    STA $1E
    LDA $1D
    SBC #$00
    STA $1F
    RTS
sub_0E3F:
    STX $0A
    LDA $20
    EOR #$01
    ASL a
    ASL a
    ORA #$C0
    STA $09
    STX $08
    TXA
    CLC
    ADC $1E
    STA $0B
    LDA $1F
    ADC #$00
    LSR a
    LDA $0B
    ROR a
    TAX
    LDA #$00
    ROL a
    STA $0C
    LDA $B900,x
    STA $02
    LDA $BA00,x
    STA $03
    LDA #$00
    STA $0D
    LDX #$00
loc_0E71:
    LDY $0D
    LDA ($02),y
    TAY
    LDA $0C
    BNE loc_0E90
    LDA $AA00,y
    STA $BB00,x
    LDA $AC00,y
    STA $BB01,x
    LDA $A800,y
    PHA
    LDA $A600,y
    JMP $0EA3
loc_0E90:
    LDA $AB00,y
    STA $BB00,x
    LDA $AD00,y
    STA $BB01,x
    LDA $A900,y
    PHA
    LDA $A700,y
    LDY #$00
    STA ($08),y
    PLA
    LDY #$28
    STA ($08),y
    LDA $08
    CLC
    ADC #$50
    STA $08
    BCC loc_0EB7
    INC $09
loc_0EB7:
    INX
    INX
    INC $0D
    LDA $0D
    CMP #$0A
    BNE loc_0E71
    LDA $08
    SEC
    SBC #$28
    STA $08
    BCS loc_0ECC
    DEC $09
loc_0ECC:
    LDA $0A
    AND #$07
    ASL a
    ORA #$B0
    LDY #$00
    STA ($08),y
    RTS
sub_0ED8:
    LDA $1C
    STA $1E
    LDA $1D
    STA $1F
    LDX #$27
loc_0EE2:
    TXA
    PHA
    JSR sub_0E3F
    PLA
    PHA
    TAX
    JSR sub_0B0C
    PLA
    TAX
    DEX
    BPL loc_0EE2
    LDA #$FF
    STA $1E
    STA $1F
    RTS
sub_0EF9:
    CMP #$A0
    BCC loc_0F00
    LDA #$00
    RTS
loc_0F00:
    LSR a
    LSR a
    LSR a
    LSR a
    STA $12
    LDA $0F
    ASL a
    ASL a
    ASL a
    ASL a
    STA $11
    LDA $0E
    LSR a
    LSR a
    LSR a
    LSR a
    ORA $11
    STA $11
sub_0F18:
    TAX
    LDA $B900,x
    STA $02
    LDA $BA00,x
    STA $03
    LDY $12
    LDA ($02),y
    STA $13
    TAX
    LDA $AE00,x
    RTS
sub_0F2E:
    CMP #$01
    BEQ loc_0F4B
    CMP #$08
    BEQ loc_0F4B
    CMP #$0E
    BEQ loc_0F4B
    CMP #$0B
    BEQ loc_0F40
    CLC
    RTS
loc_0F40:
    LDA $36
    CMP #$03
    BCC loc_0F4B
    JSR sub_1071
    CLC
    RTS
loc_0F4B:
    SEC
    RTS
    STA $13
    LDX $11
    LDA $B900,x
    STA $02
    LDA $BA00,x
    STA $03
    LDY $12
    LDA $13
    STA ($02),y
    LDA $E7
    BPL loc_0F70
    LDA $12
    STA $E7
    LDA $11
    STA $E8
    JMP $0F94
loc_0F70:
    LDA #$FF
    STA $E7
    STA $1E
    STA $1F
    LDA #$00
    STA $E3
    JMP $0F94
sub_0F7F:
    LDA $E7
    BMI loc_0F93
    STA $12
    LDA #$FF
    STA $E7
    LDA $E8
    STA $11
    JSR sub_0F18
    JMP $0F94
loc_0F93:
    RTS
    LDA $11
    ASL a
    STA $0A
    LDA #$00
    ROL a
    STA $0B
    LDA $0A
    SEC
    SBC $1C
    STA $0A
    LDA $0B
    SBC $1D
    BNE loc_0FB7
    LDA $0A
    CMP #$27
    BCC loc_0FC6
    BNE loc_0FC5
    LDA #$01
    BNE loc_0FC8
loc_0FB7:
    CMP #$FF
    BNE loc_0FC5
    LDA $0A
    CMP #$FF
    BNE loc_0FC5
    LDA #$02
    BNE loc_0FC8
loc_0FC5:
    RTS
loc_0FC6:
    LDA #$03
loc_0FC8:
    STA $0C
    LDA $12
    ASL a
    TAX
    LDA $1037,x
    CLC
    ADC $0A
    STA $08
    STA $04
    LDA $1050,x
    ADC #$00
    LDY $0A
    CPY #$FF
    BNE loc_0FE6
    SEC
    SBC #$01
loc_0FE6:
    STA $0D
    LDX $20
    CLC
    ADC $1035,x
    STA $09
    LDA $0D
    CLC
    ADC #$D8
    STA $05
    LDX $13
    LDA $0C
    LSR a
    BCC loc_1016
    LDY #$00
    LDA $A600,x
    STA ($08),y
    LDA $AA00,x
    STA ($04),y
    LDY #$28
    LDA $A800,x
    STA ($08),y
    LDA $AC00,x
    STA ($04),y
loc_1016:
    LDA $0C
    AND #$02
    BEQ loc_1034
    LDY #$01
    LDA $A700,x
    STA ($08),y
    LDA $AB00,x
    STA ($04),y
    LDY #$29
    LDA $A900,x
    STA ($08),y
    LDA $AD00,x
    STA ($04),y
loc_1034:
    RTS
; ---- data $1035-$1068 (52 bytes) ----
        .byte $C0,$C4,$00,$28,$50,$78,$A0,$C8,$F0,$18,$40,$68,$90,$B8,$E0,$08  ; 1035 "...(Px....@h...."
        .byte $30,$58,$80,$A8,$D0,$F8,$20,$48,$70,$98,$C0,$00,$00,$00,$00,$00  ; 1045 "0X.... Hp......."
        .byte $00,$00,$01,$01,$01,$01,$01,$01,$02,$02,$02,$02,$02,$02,$02,$03  ; 1055 "................"
        .byte $03,$03,$03,$03  ; 1065 "...."
sub_1069:
    LDX $13
    LDA $AF00,x
    JMP $0F4D
sub_1071:
    LDA $11
    PHA
    LDA $12
    PHA
    LDX $B869
    LDY #$02
loc_107C:
    STX $11
    LDA #$06
    STA $12
    LDX $11
    TYA
    PHA
    JSR sub_10A3
    INC $12
    JSR sub_10A3
    DEC $12
    PLA
    TAY
    LDX $11
    INX
    DEY
    BNE loc_107C
    PLA
    STA $12
    PLA
    STA $11
    LDA #$0C
    JMP music_setup
sub_10A3:
    LDX $11
    TXA
    JSR sub_0F18
    CMP #$0B
    BNE loc_10B0
    JMP sub_1069
loc_10B0:
    RTS
sub_10B1:
    LDX $39
    LDA $9D33,x
    LDY $9D37,x
    LDX #$00
    STX $08
    LDX #$B0
    STX $09
    JSR print_wrap
    JSR sub_1173
    LDX #$0F
loc_10C9:
    TXA
    PHA
    JSR sub_11CA
    PLA
    TAX
    DEX
    BPL loc_10C9
    LDX $39
    LDA $9D1B,x
    LDY $9D1F,x
    LDX #$00
    STX $08
    LDX #$A6
    STX $09
    JSR print_wrap
    LDX $39
    LDA $9D23,x
    LDY $9D27,x
    LDX #$00
    STX $08
    LDX #$E0
    STX $09
    JSR print_wrap
    LDX $39
    LDA $9D2B,x
    LDY $9D2F,x
    LDX #$40
    STX $08
    LDX #$F3
    STX $09
    JSR print_wrap
    LDX #$07
loc_110E:
    LDA #$00
    STA $B8C0,x
    DEX
    BPL loc_110E
    LDX #$00
loc_1118:
    LDA $B86A,x
    JSR sub_122F
    LDY #$07
loc_1120:
    LDA ($02),y
    STA ($04),y
    DEY
    BPL loc_1120
    INX
    CPX #$06
    BNE loc_1118
    LDA #$00
    STA $36
    STA $40
    STA $45
    STA $4E
    STA $4F
    LDA #$28
    STA $3D
    LDA #$00
    STA $3E
    LDA #$6B
    STA $3F
    LDX #$1F
    LDA #$00
loc_1148:
    STA $B8C0,x
    DEX
    BPL loc_1148
    LDA $39
    CMP #$01
    BNE loc_1172
    LDA $4D
    BEQ loc_1172
    LDA #$02
    STA $12
loc_115C:
    LDA #$33
    JSR sub_0F18
    CMP #$0E
    BNE loc_116E
    LDX $13
    LDA $AF00,x
    LDY $12
    STA ($02),y
loc_116E:
    DEC $12
    BNE loc_115C
loc_1172:
    RTS
sub_1173:
    LDA #$00
    STA $02
    LDA #$B0
    STA $03
    LDA #$00
    STA $04
    LDA #$A4
    STA $05
    LDY #$00
loc_1185:
    LDA ($02),y
    STA ($04),y
    INY
    BPL loc_1185
    LDA #$03
    STA $0D
loc_1190:
    LDA $04
    STA $02
    LDA $05
    STA $03
    LDA #$7F
    SEC
    ADC $04
    STA $04
    BCC loc_11A3
    INC $05
loc_11A3:
    LDY #$00
loc_11A5:
    STY $0A
    TYA
    SEC
    SBC #$10
    AND #$7F
    TAY
    LDA ($02),y
    AND #$03
    TAX
    LDY $0A
    LDA ($02),y
    LSR a
    LSR a
    ORA $11C6,x
    STA ($04),y
    INY
    BPL loc_11A5
    DEC $0D
    BNE loc_1190
    RTS
; ---- data $11C6-$11C9 (4 bytes) ----
        .byte $00,$40,$80,$C0  ; 11C6 ".@.."
sub_11CA:
    LDA $121F,x
    STA $05
    LDA #$00
    STA $04
    STA $02
    LDY #$B1
    LDA #$C0
    CPX #$08
    BCC loc_11E1
    LDY #$B2
    LDA #$00
loc_11E1:
    STY $03
    STA $0B
    LDY #$18
    CPX #$08
    BCC loc_11ED
    LDY #$20
loc_11ED:
    STY $0C
    TXA
    AND #$07
    STA $0D
    LDY #$00
loc_11F6:
    STY $0A
    LDA ($02),y
    STA $58
    TYA
    SEC
    SBC $0C
    BCS loc_1204
    ADC $0B
loc_1204:
    TAY
    LDA ($02),y
    STA $57
    LDA $58
    LDX $0D
    BEQ loc_1215
loc_120F:
    LSR $57
    ROR a
    DEX
    BNE loc_120F
loc_1215:
    LDY $0A
    STA ($04),y
    INY
    CPY $0B
    BNE loc_11F6
    RTS
; ---- data $121F-$122E (16 bytes) ----
        .byte $02,$03,$04,$05,$06,$07,$BC,$BD,$9E,$9F,$A0,$A1,$A2,$A3,$BE,$BF  ; 121F "................"
sub_122F:
    STA $02
    LDA #$00
    STA $03
    ASL $02
    ROL $03
    ASL $02
    ROL $03
    ASL $02
    ROL $03
    LDA $03
    CLC
    ADC #$E0
    STA $03
    TXA
    ASL a
    ASL a
    ASL a
    CLC
    ADC #$84
    STA $04
    LDA #$34
    ADC #$00
    STA $05
    RTS
sub_1258:
    LDA #$00
    STA $D015
    STA $5B
    CMP $5A
    BEQ loc_1268
    STA $5A
    JSR sub_168A
loc_1268:
    LDA #$FF
    STA $5C
    STA $5D
    STA $5E
    STA $5F
    LDA #$00
    STA $21
    STA $26
    STA $29
    STA $2B
    STA $2C
    STA $2D
    STA $2E
    STA $32
    STA $31
    STA $3A
    STA $46
    STA $4A
    STA $40
    STA $3C
    LDX #$03
loc_1292:
    STA $B0,x
    DEX
    BPL loc_1292
    STA $9E
    STA $9F
    LDX #$1F
loc_129D:
    LDA $B8C0,x
    CMP #$01
    BNE loc_12A9
    LDA #$00
    STA $B8C0,x
loc_12A9:
    DEX
    BPL loc_129D
    LDA #$5A
    STA $30
    LDA #$06
    STA $33
    LDA #$20
    STA $34
    LDA $3D
    STA $27
    LDA $3E
    STA $28
    LDA $3F
    STA $2A
    JSR sub_12E8
    LDA $1A
    STA $18
    LDA $1B
    STA $19
    JSR sub_1336
    LDA #$00
    STA $20
    LDA #$01
    STA $20
    JSR sub_0ED8
    LDA #$00
    STA $20
    JSR sub_28E4
    JSR sub_1348
    RTS
sub_12E8:
    LDA $27
    SEC
    SBC #$8C
    PHP
    AND #$FE
    PLP
    STA $1A
    LDA $28
    SBC #$00
    STA $1B
    BPL loc_1301
    LDA #$00
    STA $1A
    STA $1B
loc_1301:
    LDA $B860
    STA $0B
    LDA #$00
    STA $0A
    LDA $0B
    ASL a
    ROL $0A
    ASL a
    ROL $0A
    ASL a
    ROL $0A
    ASL a
    ROL $0A
    SEC
    SBC #$40
    STA $0B
    LDA $0A
    SBC #$01
    STA $0A
    LDA $1A
    CMP $0B
    LDA $1B
    SBC $0A
    BCC loc_1335
    LDA $0B
    STA $1A
    LDA $0A
    STA $1B
loc_1335:
    RTS
sub_1336:
    LDA $19
    STA $1D
    LDA $18
    LSR $1D
    ROR a
    LSR $1D
    ROR a
    LSR $1D
    ROR a
    STA $1C
    RTS
sub_1348:
    LDA $18
    AND #$07
    EOR #$07
    ORA #$10
    STA $23
    LDA $20
    ASL a
    ASL a
    ASL a
    ASL a
    ORA #$08
    STA $24
    RTS
sub_135D:
    LDA #$00
    STA $21
    JSR sub_12E8
    LDA $1A
    SEC
    SBC $18
    STA $0A
    LDA $1B
    SBC $19
    BMI loc_1396
    BNE loc_137E
    LDA $0A
    BNE loc_137A
    JMP $1430
loc_137A:
    CMP #$02
    BCC loc_1380
loc_137E:
    LDA #$02
loc_1380:
    STA $0A
    LDA #$00
    STA $22
    LDA $18
    CLC
    ADC $0A
    STA $1A
    LDA $19
    ADC #$00
    STA $1B
    JMP $13BE
loc_1396:
    LDA #$01
    STA $22
    LDA $18
    SEC
    SBC $1A
    STA $0A
    LDA $19
    SBC $1B
    BNE loc_13AD
    LDA $0A
    CMP #$02
    BCC loc_13AF
loc_13AD:
    LDA #$02
loc_13AF:
    STA $0A
    LDA $18
    SEC
    SBC $0A
    STA $1A
    LDA $19
    SBC #$00
    STA $1B
    LDA $1A
    EOR $18
    AND #$F8
    BEQ sub_1424
    LDA $1C
    CLC
    LDX $22
    BNE loc_13D8
    ADC #$01
    STA $0A
    LDA $1D
    ADC #$00
    JMP $13E1
loc_13D8:
    SEC
    SBC #$01
    STA $0A
    LDA $1D
    SBC #$00
    CMP $1F
    BNE loc_1410
    LDY $0A
    CPY $1E
    BNE loc_1410
    LDA $22
    CLC
    ADC #$01
    STA $21
    JSR sub_1424
    LDA $1E
    STA $1C
    LDA $1F
    STA $1D
    LDA $20
    EOR #$01
    STA $20
    LDA #$FF
    STA $1E
    STA $1F
    LDA #$00
    STA $E3
    JMP sub_1348
loc_1410:
    LDA $18
    LDX $22
    BNE loc_141A
    ORA #$06
    BNE loc_141C
loc_141A:
    AND #$F8
loc_141C:
    STA $18
    JSR sub_1348
    JMP $1437
sub_1424:
    LDA $1A
    STA $18
    LDA $1B
    STA $19
    LDA $21
    BNE loc_1436
    JSR sub_1348
    JMP $1437
loc_1436:
    RTS
    LDA $22
    BNE loc_1470
    LDA $1C
    CLC
    ADC #$01
    CMP $1E
    BNE loc_144B
    LDA $1F
    CMP #$FF
    BEQ loc_144B
    RTS
loc_144B:
    LDA $B860
    ASL a
    STA $0A
    LDA #$00
    ROL a
    STA $0B
    LDA $0A
    SEC
    SBC #$29
    STA $0A
    LDA $0B
    SBC #$00
    STA $0B
    LDA $0A
    CMP $1C
    LDA $0B
    SBC $1D
    BCC loc_1488
    JMP $0B7F
loc_1470:
    LDA $1C
    ORA $1D
    BEQ loc_1488
    LDA $1C
    SEC
    SBC #$01
    CMP $1E
    BNE loc_1485
    LDA $1F
    CMP #$FF
    BNE loc_1488
loc_1485:
    JMP $0CE3
loc_1488:
    RTS
sub_1489:
    LDX #$00
    STX $0A
    LDY #$00
    LDA #$00
    STA $0B
    STA $0C
    LDX #$07
loc_1497:
    TXA
    ASL a
    TAY
    LDA $70,x
    STA $D000,y
    LDA $80,x
    STA $D001,y
    LDA $90,x
    STA $D027,x
    LDA $88,x
    STA $C3F8,x
    STA $C7F8,x
    LDA $78,x
    LSR a
    ROL $0B
    LDA $80,x
    CMP #$01
    ROL $0C
    DEX
    BPL loc_1497
    LDA $0B
    STA $D010
    LDA $E2
    STA $D017
    STA $D01D
    LDA $0C
    STA $D015
    RTS
sub_14D2:
    SEC
    SBC $18
    STA $0A
    TYA
    SBC $19
    STA $0B
    LDA $0A
    CLC
    ADC #$1F
    STA $70,x
    LDA $0B
    ADC #$00
    BEQ loc_14F3
    CMP #$01
    BNE loc_14F7
    LDY $70,x
    CPY #$58
    BCS loc_14F7
loc_14F3:
    STA $78,x
    CLC
    RTS
loc_14F7:
    LDA #$00
    STA $80,x
    STA $78,x
    SEC
    RTS
    LDA #$FF
    STA $5A
    LDA #$00
    STA $39
    STA $4D
    STA $37
    STA $50
    STA $51
    STA $52
    LDA #$01
    STA $38
    LDA #$03
    STA $35
    JSR sub_2D79
    JSR sub_10B1
    LDA #$00
    STA $D011
    STA $63
    JSR sub_1258
    JSR sub_18C0
    JSR sub_16BD
    LDA $39
    CLC
    ADC #$01
    JSR music_init
    JSR wait_frame
    LDA #$1B
    STA $D011
    LDA #$00
    STA $15
loc_1543:
    LDA $15
    BEQ loc_1543
    CMP #$02
    BCC loc_154D
    INC $59
loc_154D:
    LDA #$00
    STA $15
    LDA $23
    STA $E5
    LDA $24
    STA $E6
    JSR sub_1489
    LDA $21
    STA $E4
    BEQ loc_1575
    CMP #$01
    BNE loc_156F
    JSR sub_0A0F
    JSR sub_0F7F
    JMP loc_1575
loc_156F:
    JSR sub_0A90
    JSR sub_0F7F
loc_1575:
    JSR sub_16BD
    INC $14
    LDA $46
    CMP #$FF
    BEQ loc_1582
    INC $46
loc_1582:
    JSR sub_18F8
    LDA $5B
    CMP $5A
    BEQ loc_158E
    JSR sub_1613
loc_158E:
    JSR sub_1904
    LDA $4A
    BEQ loc_1598
    JMP $15D0
loc_1598:
    JSR sub_1912
    JSR sub_1D43
    JSR sub_1F05
    JSR sub_2065
    LDA $E4
    BNE loc_15AB
    JSR sub_1F73
loc_15AB:
    JSR sub_244F
    JSR sub_26B3
    LDA $E4
    BNE loc_15B8
    JSR sub_2942
loc_15B8:
    JSR sub_135D
    LDA $45
    BNE loc_15C2
    JMP loc_1543
loc_15C2:
    INC $45
    LDA $45
    CMP #$8C
    BCS loc_15CD
    JMP loc_1543
loc_15CD:
    JMP $2DA3
    INC $4A
    LDA $4A
    CMP #$46
    BCS loc_1609
    LDA $2A
    CMP #$28
    BCC loc_15F6
    LDA $4A
    CMP #$14
    BCS loc_15EB
    DEC $2A
    DEC $2A
    JMP loc_15F6
loc_15EB:
    LDA $2A
    CMP #$CD
    BCS loc_15F6
    CLC
    ADC #$03
    STA $2A
loc_15F6:
    JSR sub_2065
    JSR sub_26B3
    JSR sub_2942
    JSR sub_1348
    LDA #$00
    STA $21
    JMP loc_1543
loc_1609:
    DEC $35
    BEQ loc_1610
    JMP $151F
loc_1610:
    JMP $2E38
sub_1613:
    LDX $5A
    LDA $34C4,x
    STA $0C
    LDA $5B
    STA $5A
    CMP #$00
    BEQ loc_1627
    LDA #$0C
    JSR music_setup
loc_1627:
    LDA #$00
    STA $15
    LDY #$00
loc_162D:
    LDA $15
    BEQ loc_162D
    LDA #$00
    STA $15
    TYA
    AND #$04
    BNE loc_163E
    LDA #$01
    BNE loc_1649
loc_163E:
    LDA $0C
    CPY #$0C
    BCC loc_1649
    LDX $5A
    LDA $34C4,x
loc_1649:
    STA $D028
    CPY #$0B
    BNE loc_1680
    LDA #$C9
    STA $C3F9
    STA $C7F9
    LDA #$01
    STA $D028
    LDA $D015
    AND #$FE
    STA $D015
    TYA
    PHA
    JSR sub_168A
    PLA
    TAY
    LDA $89
    STA $C3F9
    STA $C7F9
    LDA $D015
    ORA #$01
    STA $D015
    LDA #$00
    STA $15
loc_1680:
    INY
    CPY #$1A
    BNE loc_162D
    LDA #$00
    STA $15
    RTS
sub_168A:
    LDX $5A
    LDA #$00
    STA $08
    LDA #$C8
    STA $09
    LDY $34CC,x
    LDA $34C8,x
    JMP print_str
; ---- data $169D-$16BC (32 bytes) ----
        .byte $00,$18,$30,$48,$60,$78,$90,$A8,$00,$18,$30,$48,$60,$78,$90,$A8  ; 169D "..0H`x....0H`x.."
        .byte $00,$20,$40,$60,$80,$A0,$C0,$E0,$00,$20,$40,$60,$80,$A0,$C0,$E0  ; 16AD ". @`..... @`...."
sub_16BD:
    LDA $18
    CMP $5D
    BNE loc_16C4
    RTS
loc_16C4:
    STA $5D
    CLC
    ADC #$02
    LSR a
    LSR a
    STA $58
    LDA $18
    SEC
    SBC $58
    AND #$3F
    TAY
    AND #$07
    TAX
    LDA $121F,x
    STA $172E
    STA $1734
    STA $173A
    STA $1740
    STA $1746
    STA $174C
    STA $1752
    STA $1758
    TYA
    LSR a
    LSR a
    LSR a
    EOR #$07
    TAX
    LDA $169E,x
    STA $172D
    LDA $169F,x
    STA $1733
    LDA $16A0,x
    STA $1739
    LDA $16A1,x
    STA $173F
    LDA $16A2,x
    STA $1745
    LDA $16A3,x
    STA $174B
    LDA $16A4,x
    STA $1751
    LDA $16A5,x
    STA $1757
    LDY #$00
loc_172C:
    LDA $FF00,y
    STA $E600,y
    LDA $FF00,y
    STA $E618,y
    LDA $FF00,y
    STA $E630,y
    LDA $FF00,y
    STA $E648,y
    LDA $FF00,y
    STA $E660,y
    LDA $FF00,y
    STA $E678,y
    LDA $FF00,y
    STA $E690,y
    LDA $FF00,y
    STA $E6A8,y
    INY
    CPY #$18
    BNE loc_172C
    LDA $18
    LSR a
    AND #$3F
    TAY
    AND #$07
    TAX
    LDA $1227,x
    STA $17C0
    STA $17C6
    STA $17CC
    STA $17D2
    STA $17D8
    STA $17DE
    STA $17E4
    STA $17EA
    TYA
    LSR a
    LSR a
    LSR a
    EOR #$07
    TAX
    LDA $16AE,x
    STA $17BF
    LDA $16AF,x
    STA $17C5
    LDA $16B0,x
    STA $17CB
    LDA $16B1,x
    STA $17D1
    LDA $16B2,x
    STA $17D7
    LDA $16B3,x
    STA $17DD
    LDA $16B4,x
    STA $17E3
    LDA $16B5,x
    STA $17E9
    LDY #$00
loc_17BE:
    LDA $FF00,y
    STA $E700,y
    LDA $FF00,y
    STA $E720,y
    LDA $FF00,y
    STA $E740,y
    LDA $FF00,y
    STA $E760,y
    LDA $FF00,y
    STA $E780,y
    LDA $FF00,y
    STA $E7A0,y
    LDA $FF00,y
    STA $E7C0,y
    LDA $FF00,y
    STA $E7E0,y
    INY
    CPY #$20
    BNE loc_17BE
    LDA $18
    AND #$07
    LSR a
    SEC
    SBC $18
    AND #$1F
    TAY
    AND #$03
    LSR a
    PHP
    CLC
    ADC #$A4
    STA $1880
    STA $1886
    STA $188C
    STA $1892
    STA $1898
    STA $189E
    STA $18A4
    STA $18AA
    LDA #$00
    PLP
    ROR a
    STA $57
    TYA
    LSR a
    LSR a
    EOR #$07
    CLC
    ADC #$01
    ASL a
    ASL a
    ASL a
    ASL a
    AND #$7F
    ORA $57
    STA $187F
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $1885
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $188B
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $1891
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $1897
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $189D
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $18A3
    CLC
    ADC #$10
    AND #$7F
    ORA $57
    STA $18A9
    LDY #$0F
loc_187E:
    LDA $FF00,y
    STA $E580,y
    LDA $FF00,y
    STA $E590,y
    LDA $FF00,y
    STA $E5A0,y
    LDA $FF00,y
    STA $E5B0,y
    LDA $FF00,y
    STA $E5C0,y
    LDA $FF00,y
    STA $E5D0,y
    LDA $FF00,y
    STA $E5E0,y
    LDA $FF00,y
    STA $E5F0,y
    DEY
    BPL loc_187E
    RTS
sub_18B2:
    JSR sub_1069
    LDA $5A
    CMP #$03
    BCS loc_18BF
    ADC #$01
    STA $5B
loc_18BF:
    RTS
sub_18C0:
    LDA $23
    STA $E5
    LDA $24
    STA $E6
    LDA #$00
    STA $D020
    STA $D017
    STA $D01D
    STA $D01B
    LDA #$FE
    STA $D01C
    LDA #$00
    STA $D025
    LDA #$01
    STA $D026
    LDA #$FF
    STA $1E
    STA $1F
    LDA #$00
    STA $E3
    STA $E4
    LDA #$FF
    STA $E7
    JMP $09E2
sub_18F8:
    LDA $49
    BEQ loc_18FF
    ASL a
    BCC loc_1901
loc_18FF:
    EOR #$1D
loc_1901:
    STA $49
    RTS
sub_1904:
    LDA $16
    STA $17
    LDA $DC00
    EOR #$FF
    AND #$1F
    STA $16
    RTS
sub_1912:
    LDA $30
    BEQ loc_1918
    DEC $30
loc_1918:
    LDA $31
    BEQ loc_191E
    DEC $31
loc_191E:
    LDA $3A
    BEQ loc_1924
    DEC $3A
loc_1924:
    LDX $5A
    LDA $14
    AND $2B59,x
    BNE loc_1937
    LDA $34
    CMP #$20
    BCS loc_1937
    INC $34
    INC $48
loc_1937:
    LDA $16
    AND #$08
    BEQ loc_1975
    LDA #$00
    STA $2D
    LDA $27
    CLC
    ADC #$02
    STA $27
    BCC loc_194C
    INC $28
loc_194C:
    LDA #$12
    JSR sub_1B6F
    BCC loc_19B8
    LDA $27
    CLC
    ADC #$12
    AND #$F0
    SEC
    SBC #$13
    STA $0A
    LDA $28
    SBC #$00
    LDY $27
    CPY #$EE
    BCC loc_196C
    CLC
    ADC #$01
loc_196C:
    STA $28
    LDA $0A
    STA $27
    JMP loc_19B8
loc_1975:
    LDA $16
    AND #$04
    BEQ loc_19BD
    LDA #$01
    STA $2D
    LDA $27
    SEC
    SBC #$02
    STA $27
    BCS loc_1992
    DEC $28
    BPL loc_1992
    LDA #$00
    STA $27
    STA $28
loc_1992:
    LDA #$05
    JSR sub_1B6F
    BCC loc_19B8
    LDA $27
    CLC
    ADC #$05
    ORA #$0F
    SEC
    SBC #$04
    STA $0A
    LDA $28
    SBC #$00
    LDY $27
    CPY #$FB
    BCC loc_19B2
    CLC
    ADC #$01
loc_19B2:
    STA $28
    LDA $0A
    STA $27
loc_19B8:
    INC $3C
    JMP $19C1
loc_19BD:
    LDA #$00
    STA $3C
    LDA $40
    BEQ loc_19DB
    LDA $27
    CMP $B882
    LDA $28
    SBC $B883
    BCS loc_19DB
    LDA $B882
    STA $27
    LDA $B883
    STA $28
loc_19DB:
    LDA $16
    AND #$01
    BEQ loc_1A0B
    LDA $17
    AND #$01
    BNE loc_19EB
    LDA #$06
    STA $56
loc_19EB:
    LDA $56
    BEQ loc_1A1B
    DEC $56
    LDA $2E
    BEQ loc_1A1B
    LDA #$00
    STA $2E
    STA $56
    LDA #$C0
    STA $2B
    LDA #$FA
    STA $2C
    LDA #$00
    JSR music_setup
    JMP loc_1A1B
loc_1A0B:
    LDA #$00
    STA $56
    LDA $2C
    BPL loc_1A1B
    CMP #$FE
    BCS loc_1A1B
    LDA #$FE
    STA $2C
loc_1A1B:
    LDA $2A
    STA $3B
    LDA $2B
    CLC
    ADC #$42
    STA $2B
    LDA $2C
    ADC #$00
    STA $2C
    BMI loc_1A3A
    CMP #$05
    BCC loc_1A3A
    LDA #$05
    STA $2C
    LDA #$00
    STA $2B
loc_1A3A:
    LDA $29
    CLC
    ADC $2B
    STA $29
    LDA $2A
    ADC $2C
    STA $2A
    LDA $2C
    BPL loc_1A83
    LDA $2A
    CMP #$06
    BCS loc_1A58
    LDA #$06
    STA $2A
    JMP $1A76
loc_1A58:
    LDA #$0B
    JSR sub_1B63
    LDA $2A
    CLC
    ADC #$02
    JSR sub_0EF9
    JSR sub_0F2E
    BCC loc_1A7C
    LDA $2A
    CLC
    ADC #$12
    AND #$F0
    SEC
    SBC #$02
    STA $2A
    LDA #$00
    STA $2C
    STA $2B
loc_1A7C:
    LDA #$00
    STA $2E
    JMP $1AC2
loc_1A83:
    LDA $2A
    CMP #$C8
    BCC loc_1A99
    LDA #$08
    JSR music_setup
    LDA #$01
    STA $4A
    LDA #$00
    STA $33
    INC $48
    RTS
loc_1A99:
    LDA #$08
    JSR sub_1B8B
    BCS loc_1AAA
    LDA #$0F
    JSR sub_1B8B
    BCS loc_1AAA
    JMP loc_1A7C
loc_1AAA:
    LDA $2A
    CLC
    ADC #$15
    AND #$F0
    SEC
    SBC #$15
    STA $2A
    LDA #$00
    STA $2C
    STA $2B
    STA $29
    LDA #$01
    STA $2E
    LDA #$0B
    JSR sub_1B63
    LDA $2A
    CLC
    ADC #$0E
    JSR sub_1BB8
    LDA #$0B
    JSR sub_1B63
    LDA $2A
    CLC
    ADC #$03
    JSR sub_1BB8
    LDA $16
    AND #$02
    BEQ loc_1AFA
    LDA $17
    AND #$02
    BNE loc_1AFA
    LDX $37
    INX
    CPX $38
    BCC loc_1AF1
    LDX #$00
loc_1AF1:
    STX $37
    INC $48
    LDA #$0D
    JSR music_setup
loc_1AFA:
    LDA $16
    AND #$10
    BEQ loc_1B48
    LDA $17
    AND #$10
    BEQ loc_1B1A
    LDA $32
    CMP #$28
    BCS loc_1B19
    INC $32
    LDA $32
    CMP #$28
    BNE loc_1B19
    LDA #$0E
    JMP music_setup
loc_1B19:
    RTS
loc_1B1A:
    LDA #$00
    STA $32
    LDX $37
    LDA $34
    CMP $1B5E,x
    BCS loc_1B29
    LDX #$00
loc_1B29:
    CPX #$03
    BEQ loc_1B31
    JSR sub_1CD0
    RTS
loc_1B31:
    LDA $34
    SEC
    SBC $1B61
    STA $34
    INC $48
    LDA #$DC
    STA $3A
    LDA #$0E
    STA $31
    LDA #$0F
    JMP music_setup
loc_1B48:
    LDA $32
    CMP #$28
    BCC loc_1B59
    LDA $34
    CMP #$04
    BCC loc_1B59
    LDX #$04
    JSR sub_1CD0
loc_1B59:
    LDA #$00
    STA $32
    RTS
; ---- data $1B5E-$1B62 (5 bytes) ----
        .byte $00,$02,$03,$0A,$04  ; 1B5E "....."
sub_1B63:
    CLC
    ADC $27
    STA $0E
    LDA $28
    ADC #$00
    STA $0F
    RTS
sub_1B6F:
    JSR sub_1B63
    LDA $2A
    CLC
    ADC #$04
    JSR sub_0EF9
    JSR sub_0F2E
    BCS loc_1B8A
    LDA $2A
    CLC
    ADC #$12
    JSR sub_0EF9
    JSR sub_0F2E
loc_1B8A:
    RTS
sub_1B8B:
    JSR sub_1B63
    LDA $2A
    CLC
    ADC #$15
    JSR sub_0EF9
    CMP #$02
    BEQ loc_1BA7
    CMP #$0D
    BNE loc_1BA4
    LDA $4F
    BEQ loc_1BA7
    CLC
    RTS
loc_1BA4:
    JMP sub_0F2E
loc_1BA7:
    LDA $3B
    CLC
    ADC #$14
    LSR a
    LSR a
    LSR a
    LSR a
    CMP $12
    BCC loc_1BB6
    CLC
    RTS
loc_1BB6:
    SEC
    RTS
sub_1BB8:
    JSR sub_0EF9
    CMP #$03
    BCC loc_1BDC
    BEQ loc_1BE6
    CMP #$0C
    BEQ loc_1BDD
    CMP #$04
    BEQ loc_1BF8
    CMP #$05
    BEQ loc_1C07
    CMP #$06
    BEQ loc_1C21
    CMP #$09
    BEQ loc_1C3B
    CMP #$0A
    BNE loc_1BDC
    JMP $1C73
loc_1BDC:
    RTS
loc_1BDD:
    LDA $4E
    BNE loc_1BDC
    LDA #$01
    JMP sub_1C84
loc_1BE6:
    LDA $30
    BNE loc_1BEF
    LDA #$02
    JSR sub_1C84
loc_1BEF:
    LDA #$80
    STA $2B
    LDA #$FB
    STA $2C
    RTS
loc_1BF8:
    JSR sub_18B2
    INC $36
    LDA #$05
    JSR sub_1CBE
    LDA #$09
    JMP music_setup
loc_1C07:
    JSR sub_1069
    LDA $34
    CLC
    ADC #$04
    CMP #$21
    BCC loc_1C15
    LDA #$20
loc_1C15:
    STA $34
    LDA #$01
    JSR sub_1CBE
    LDA #$0A
    JMP music_setup
loc_1C21:
    JSR sub_18B2
    LDA $33
    CLC
    ADC #$02
    CMP #$07
    BCC loc_1C2F
    LDA #$06
loc_1C2F:
    STA $33
    LDA #$02
    JSR sub_1CBE
    LDA #$09
    JMP music_setup
loc_1C3B:
    LDA $11
    STA $0A
    LDA #$00
    STA $0B
    LDX #$04
loc_1C45:
    ASL $0A
    ROL $0B
    DEX
    BNE loc_1C45
    LDA $0A
    CMP $3D
    BNE loc_1C58
    LDA $0B
    CMP $3E
    BEQ loc_1BDC
loc_1C58:
    LDA $0A
    STA $3D
    LDA $0B
    STA $3E
    LDA $12
    CLC
    ADC #$01
    ASL a
    ASL a
    ASL a
    ASL a
    SEC
    SBC #$15
    STA $3F
    LDA #$0B
    JMP music_setup
    LDA #$01
    STA $4D
    JSR sub_1069
    LDA #$10
    JSR sub_1CBE
    LDA #$0C
    JMP music_setup
sub_1C84:
    LDX $30
    BNE loc_1CBD
    LDX $45
    BNE loc_1CBD
    STA $0A
    LDA $33
    SEC
    SBC $0A
    BCS loc_1C97
    LDA #$00
loc_1C97:
    STA $33
    INC $48
    LDA #$4B
    STA $30
    LDA #$00
    STA $5B
    LDA #$00
    STA $2B
    LDA #$FD
    STA $2C
    LDA $33
    BNE loc_1CB8
    LDA #$01
    STA $4A
    LDA #$08
    JMP music_setup
loc_1CB8:
    LDA #$07
    JMP music_setup
loc_1CBD:
    RTS
sub_1CBE:
    SEI
    SED
    CLC
    ADC $51
    STA $51
    LDA $50
    ADC #$00
    STA $50
    CLD
    CLI
    INC $48
    RTS
sub_1CD0:
    LDY #$00
    LDA $9E
    BEQ loc_1CDC
    INY
    LDA $9F
    BEQ loc_1CDC
    RTS
loc_1CDC:
    LDA $34
    SEC
    SBC $1B5E,x
    STA $34
    INC $48
    CPX #$04
    BNE loc_1CEB
    DEX
loc_1CEB:
    INX
    TXA
    STA $009E,y
    LDA #$0C
    STA $31
    LDA $2D
    STA $00A0,y
    BNE loc_1D0D
    LDA $27
    CLC
    ADC #$0E
    STA $0098,y
    LDA $28
    ADC #$00
    STA $009A,y
    JMP $1D23
loc_1D0D:
    LDA $27
    SEC
    SBC #$0E
    STA $0098,y
    LDA $28
    SBC #$00
    BCS loc_1D20
    LDA #$00
    STA $0098,y
loc_1D20:
    STA $009A,y
    LDA $2A
    CLC
    ADC #$02
    STA $009C,y
    LDA #$3C
    STA $00A2,y
    LDA $009E,y
    CLC
    ADC #$00
    JMP music_setup
; ---- data $1D39-$1D42 (10 bytes) ----
        .byte $00,$04,$06,$04,$03,$00,$01,$02,$03,$05  ; 1D39 ".........."
sub_1D43:
    LDX #$01
    LDA $9E,x
    BNE loc_1D4C
    JMP $1DFB
loc_1D4C:
    TAY
    DEC $A2,x
    BNE loc_1D54
    JMP loc_1DF7
loc_1D54:
    LDA $A0,x
    BNE loc_1D69
    LDA $98,x
    CLC
    ADC $1D39,y
    STA $98,x
    LDA $9A,x
    ADC #$00
    STA $9A,x
    JMP $1D79
loc_1D69:
    LDA $98,x
    SEC
    SBC $1D39,y
    STA $98,x
    LDA $9A,x
    SBC #$00
    STA $9A,x
    BMI loc_1DF7
    CPY #$03
    BNE loc_1D85
    LDA $14
    AND #$01
    BEQ loc_1D85
    INC $9C,x
loc_1D85:
    LDA $98,x
    SEC
    SBC $18
    STA $0A
    LDA $9A,x
    SBC $19
    BEQ loc_1D9C
    CMP #$01
    BNE loc_1DF7
    LDA $0A
    CMP #$40
    BCS loc_1DF7
loc_1D9C:
    LDA $98,x
    CLC
    ADC #$0C
    STA $0E
    LDA $9A,x
    ADC #$00
    STA $0F
    LDA $9C,x
    CLC
    ADC #$0A
    STX $57
    JSR sub_0EF9
    LDX $57
    CMP #$08
    BEQ loc_1DCB
    CMP #$01
    BEQ loc_1DF7
    CMP #$0E
    BEQ loc_1DF7
    CMP #$0B
    BEQ loc_1DF7
    JSR sub_1E0F
    JMP $1DFB
loc_1DCB:
    LDA $9E,x
    CMP #$02
    BEQ loc_1DD5
    CMP #$03
    BNE loc_1DF7
loc_1DD5:
    LDA #$00
    STA $9E,x
    JSR sub_1069
    DEC $12
    JSR sub_1E02
    INC $12
    INC $12
    JSR sub_1E02
    LDA #$06
    JSR music_setup
    LDA #$05
    JSR sub_1CBE
    LDX $57
    JMP $1DFB
loc_1DF7:
    LDA #$00
    STA $9E,x
    DEX
    BMI loc_1E01
    JMP $1D45
loc_1E01:
    RTS
sub_1E02:
    LDA $11
    JSR sub_0F18
    CMP #$08
    BNE loc_1E0E
    JMP sub_1069
loc_1E0E:
    RTS
sub_1E0F:
    LDY #$03
loc_1E11:
    LDA $00B0,y
    BEQ loc_1E1E
    CMP #$05
    BCC loc_1E22
    CMP #$07
    BCS loc_1E22
loc_1E1E:
    DEY
    BPL loc_1E11
    RTS
loc_1E22:
    LDA #$14
    STA $58
    LDA #$1D
    STA $0D
    LDA $00B0,y
    CMP #$07
    BCC loc_1E3F
    LDA $39
    CMP #$03
    BNE loc_1E3F
    LDA #$2C
    STA $58
    LDA #$30
    STA $0D
loc_1E3F:
    LDA $98,x
    SEC
    SBC $00A4,y
    STA $0A
    LDA $9A,x
    SBC $00A8,y
    BEQ loc_1E5A
    CMP #$FF
    BNE loc_1E1E
    LDA $0A
    CMP #$EC
    BCC loc_1E1E
    BCS loc_1E60
loc_1E5A:
    LDA $0A
    CMP $58
    BCS loc_1E1E
loc_1E60:
    LDA $9C,x
    SEC
    SBC $00AC,y
    CLC
    ADC #$0E
    CMP $0D
    BCS loc_1E1E
    STX $57
    LDA $9E,x
    TAX
    LDA $1D3E,x
    STA $0C
    LDX $57
    LDA $9E,x
    CMP #$04
    BNE loc_1E86
    LDA $00B0,y
    CMP #$07
    BCC loc_1E8A
loc_1E86:
    LDA #$00
    STA $9E,x
loc_1E8A:
    LDA $00B0,y
    CMP #$07
    BCS loc_1ECD
    LDA $00B8,y
    SEC
    SBC $0C
    BEQ loc_1EAB
    BCC loc_1EAB
    STA $00B8,y
    LDA #$06
    STA $00CC,y
    LDA #$05
    JSR music_setup
    LDX $57
    RTS
loc_1EAB:
    LDX $C4,y
    CPX #$FF
    BEQ loc_1EB6
    LDA #$02
    STA $B8C0,x
loc_1EB6:
    LDA #$06
    STA $00B0,y
    LDA #$00
    STA $00BC,y
    LDA #$02
    JSR sub_1CBE
    LDA #$06
    JSR music_setup
    LDX $57
    RTS
loc_1ECD:
    LDA $40
    CMP #$01
    BNE loc_1F02
    LDA $41
    SEC
    SBC $0C
    BCS loc_1EDC
    LDA #$00
loc_1EDC:
    STA $41
    INC $48
    LDA #$05
    STA $44
    LDA $41
    BNE loc_1EFD
    LDA #$02
    STA $40
    LDA #$00
    STA $42
    LDA #$50
    JSR sub_1CBE
    LDA #$06
    JSR music_setup
    LDX $57
    RTS
loc_1EFD:
    LDA #$05
    JSR music_setup
loc_1F02:
    LDX $57
    RTS
sub_1F05:
    LDA $14
    AND #$07
    BEQ loc_1F0C
    RTS
loc_1F0C:
    LDY #$00
    LDA $14
    CMP #$80
    BCC loc_1F15
    INY
loc_1F15:
    CPY $4E
    BEQ loc_1F27
    STY $4E
    LDX #$00
    JSR sub_1F43
    LDX #$01
    LDY $4E
    JSR sub_1F43
loc_1F27:
    LDY #$00
    LDA $14
    CMP #$B0
    BCC loc_1F30
    INY
loc_1F30:
    CPY $4F
    BEQ loc_1F42
    STY $4F
    LDX #$02
    JSR sub_1F43
    LDX #$03
    LDY $4F
    JSR sub_1F43
loc_1F42:
    RTS
sub_1F43:
    LDA $B86A,x
    BEQ loc_1F42
    STY $0C
    LDA #$00
    CPX #$02
    BCS loc_1F53
    LDA $B888
loc_1F53:
    STA $57
    LDA $B86A,x
    JSR sub_122F
    LDY #$07
loc_1F5D:
    LDA ($04),y
    LDX $0C
    BEQ loc_1F6D
    LDA $57
    BNE loc_1F6D
    CPY #$00
    BNE loc_1F6D
    LDA #$44
loc_1F6D:
    STA ($02),y
    DEY
    BPL loc_1F5D
    RTS
sub_1F73:
    LDA $40
    BNE loc_1FA1
    LDA #$06
    STA $58
loc_1F7B:
    INC $47
    LDX $47
    CPX $B863
    BCC loc_1F88
    LDX #$00
    STX $47
loc_1F88:
    LDA $B863
    BEQ loc_1FA1
    LDA $B8C0,x
    BNE loc_1FA2
    JSR sub_2015
    BCC loc_1FA2
    LDY #$03
loc_1F99:
    LDA $00B0,y
    BEQ loc_1FA7
    DEY
    BPL loc_1F99
loc_1FA1:
    RTS
loc_1FA2:
    DEC $58
    BNE loc_1F7B
    RTS
loc_1FA7:
    LDA #$01
    STA $B8C0,x
    TXA
    STA $00C4,y
    LDA $0A
    STA $00A4,y
    LDA $0B
    STA $00A8,y
    LDA #$00
    STA $00DC,y
    LDA $B840,x
    CMP #$08
    BCC loc_1FCB
    LDA #$01
    STA $00DC,y
loc_1FCB:
    AND #$07
    CLC
    ADC #$01
    STA $00B0,y
    CMP #$02
    BEQ loc_1FE4
    LDA $B820,x
    ASL a
    ASL a
    ASL a
    ASL a
    SEC
    SBC #$05
    JMP $1FEB
loc_1FE4:
    LDA $B820,x
    ASL a
    ASL a
    ASL a
    ASL a
    STA $00AC,y
    STA $00D4,y
    LDX $B0,y
    LDA $2010,x
    STA $00B8,y
    LDA #$00
    STA $00BC,y
    STA $00C0,y
    STA $00C8,y
    STA $00CC,y
    STA $00D8,y
    LDA $0D
    STA $00B4,y
    RTS
; ---- data $2010-$2014 (5 bytes) ----
        .byte $00,$01,$01,$01,$01  ; 2010 "....."
sub_2015:
    LDA $B800,x
    STA $0A
    LDA #$00
    STA $0B
    LDY #$04
loc_2020:
    ASL $0A
    ROL $0B
    DEY
    BNE loc_2020
    STY $0D
    LDA $0A
    SEC
    SBC $18
    STA $0C
    LDA $0B
    SBC $19
    BEQ loc_2055
    BMI loc_204A
    CMP #$01
    BNE loc_2063
    INC $0D
    LDA $0C
    CMP #$38
    BCC loc_205B
    CMP #$54
    BCS loc_2063
    SEC
    RTS
loc_204A:
    CMP #$FF
    BNE loc_2063
    LDA $0C
    CMP #$E4
    BCC loc_2063
    RTS
loc_2055:
    LDA $0C
    BPL loc_205B
    INC $0D
loc_205B:
    LDA $46
    CMP #$28
    BCS loc_2063
    SEC
    RTS
loc_2063:
    CLC
    RTS
sub_2065:
    LDX #$03
loc_2067:
    STX $4B
    LDA $B0,x
    BEQ loc_20A6
    CMP #$07
    BCS loc_20A6
    LDY $CC,x
    BEQ loc_2077
    DEC $CC,x
loc_2077:
    CMP #$06
    BEQ loc_2087
    LDY $3A
    BEQ loc_2087
    LDA $14
    AND #$03
    BNE loc_2098
    LDA $B0,x
loc_2087:
    ASL a
    TAY
    LDA $20AF,y
    STA $02
    LDA $20B0,y
    STA $03
    JSR sub_20AC
    LDX $4B
loc_2098:
    LDA $B0,x
    BEQ loc_20A6
    CMP #$06
    BEQ loc_20A6
    JSR sub_20BD
    JSR sub_20FC
loc_20A6:
    LDX $4B
    DEX
    BPL loc_2067
    RTS
sub_20AC:
    JMP ($0002)
    BRK
; ---- data $20B0-$20BC (13 bytes) ----
        .byte $00,$D9,$21,$3F,$22,$94,$22,$1B,$23,$AF,$23,$02,$24  ; 20B0 "..!?".".#.#.$"
sub_20BD:
    LDA $A4,x
    SEC
    SBC $18
    STA $0A
    LDA $A8,x
    SBC $19
    BEQ loc_20D6
    BMI loc_20D7
    CMP #$01
    BNE loc_20E1
    LDA $0A
    CMP #$78
    BCS loc_20E1
loc_20D6:
    RTS
loc_20D7:
    CMP #$FF
    BNE loc_20E1
    LDA $0A
    CMP #$C8
    BCS loc_20D6
loc_20E1:
    LDA $B0,x
    CMP #$05
    LDA #$00
    STA $B0,x
    BCS loc_20D6
    LDY $C4,x
    BMI loc_20D6
    LDA $B8C0,y
    CMP #$02
    BEQ loc_20D6
    LDA #$00
    STA $B8C0,y
    RTS
sub_20FC:
    LDA $B0,x
    BEQ loc_215D
    JSR sub_215E
    LDA $B0,x
    CMP #$07
    BCC loc_212A
    LDA $39
    CMP #$03
    BNE loc_212A
    LDA $0B
    BNE loc_215D
    LDA $0A
    CMP #$22
    BCS loc_215D
    LDA $2A
    SEC
    SBC $AC,x
    CLC
    ADC #$08
    CMP #$2A
    BCS loc_215D
    LDA #$01
    JMP sub_1C84
loc_212A:
    LDA $0B
    BEQ loc_213A
    CMP #$FF
    BNE loc_215D
    LDA $0A
    CMP #$F2
    BCC loc_215D
    BCS loc_2140
loc_213A:
    LDA $0A
    CMP #$0E
    BCS loc_215D
loc_2140:
    LDA $2A
    SEC
    SBC $AC,x
    CLC
    ADC #$0F
    CMP #$1E
    BCS loc_215D
    LDA $B0,x
    CMP #$05
    BNE loc_2158
    LDA $30
    BNE loc_215D
    STA $B0,x
loc_2158:
    LDA #$01
    JMP sub_1C84
loc_215D:
    RTS
sub_215E:
    LDA $27
    SEC
    SBC $A4,x
    STA $0A
    LDA $28
    SBC $A8,x
    STA $0B
    RTS
sub_216C:
    STA $0C
    STY $0D
    LDA $B4,x
    BNE loc_2186
    LDA $D8,x
    CLC
    ADC $0C
    STA $D8,x
    LDA $A4,x
    ADC $0D
    STA $A4,x
    BCC loc_2185
    INC $A8,x
loc_2185:
    RTS
loc_2186:
    LDA $D8,x
    SEC
    SBC $0C
    STA $D8,x
    LDA $A4,x
    SBC $0D
    STA $A4,x
    BCS loc_2197
    DEC $A8,x
loc_2197:
    RTS
; ---- data $2198-$235F (456 bytes) ----
        .byte $18,$75,$A4,$85,$0E,$B5,$A8,$69,$00,$85,$0F,$60,$86,$57,$20,$F9  ; 2198 ".u.....i...`.W ."
        .byte $0E,$A6,$57,$60,$B5,$B4,$49,$01,$95,$B4,$60,$B4,$B4,$B9,$D7,$21  ; 21A8 "..W`..I...`....!"
        .byte $20,$98,$21,$B5,$AC,$18,$69,$0C,$20,$A4,$21,$C9,$01,$F0,$0E,$C9  ; 21B8 " .!...i. .!....."
        .byte $08,$F0,$0A,$C9,$0B,$F0,$06,$C9,$0E,$F0,$02,$18,$60,$38,$60,$13  ; 21C8 "............`8`."
        .byte $04,$A9,$90,$A0,$00,$20,$6C,$21,$F6,$BC,$B5,$BC,$4A,$4A,$4A,$29  ; 21D8 "..... l!....JJJ)"
        .byte $01,$95,$C8,$B5,$BC,$29,$03,$D0,$20,$20,$B3,$21,$B0,$18,$B4,$B4  ; 21E8 ".....)..  .!...."
        .byte $B9,$D7,$21,$20,$98,$21,$B5,$AC,$18,$69,$16,$20,$A4,$21,$C9,$01  ; 21F8 "..! .!...i. .!.."
        .byte $F0,$07,$C9,$02,$F0,$03,$4C,$AC,$21,$60,$20,$5E,$21,$A5,$0B,$0A  ; 2208 "......L.!` ^!..."
        .byte $A9,$00,$2A,$95,$B4,$A8,$B5,$A4,$85,$0A,$B5,$A8,$85,$0B,$B5,$AC  ; 2218 "..*............."
        .byte $18,$69,$03,$85,$0D,$E6,$E0,$A9,$02,$C0,$00,$F0,$02,$A9,$FE,$A0  ; 2228 ".i.............."
        .byte $02,$20,$60,$23,$A6,$4B,$60,$B5,$DC,$F0,$0B,$B5,$BC,$29,$7F,$C9  ; 2238 ". `#.K`......).."
        .byte $46,$D0,$03,$20,$12,$22,$A9,$00,$A0,$01,$20,$6C,$21,$F6,$BC,$B5  ; 2248 "F.. .".... l!..."
        .byte $BC,$4A,$4A,$4A,$29,$01,$95,$C8,$B5,$BC,$29,$3F,$A8,$B9,$0F,$24  ; 2258 ".JJJ).....)?...$"
        .byte $18,$75,$D4,$95,$AC,$B5,$BC,$29,$1F,$D0,$20,$20,$5E,$21,$A5,$0B  ; 2268 ".u.....)..  ^!.."
        .byte $F0,$0F,$C9,$FF,$D0,$15,$A5,$0A,$C9,$A0,$B0,$0F,$A9,$01,$95,$B4  ; 2278 "................"
        .byte $60,$A5,$0A,$C9,$60,$90,$04,$A9,$00,$95,$B4,$60,$B5,$C0,$D0,$20  ; 2288 "`...`......`... "
        .byte $A9,$00,$95,$C8,$F6,$BC,$B5,$BC,$C9,$2C,$90,$76,$A9,$00,$95,$BC  ; 2298 ".........,.v...."
        .byte $20,$5E,$21,$A5,$0B,$0A,$A9,$00,$2A,$95,$B4,$A9,$F2,$95,$C0,$60  ; 22A8 " ^!.....*......`"
        .byte $A9,$01,$95,$C8,$20,$B3,$21,$B0,$07,$A9,$60,$A0,$01,$20,$6C,$21  ; 22B8 ".... .!...`.. l!"
        .byte $B5,$C0,$85,$0A,$0A,$A5,$0A,$6A,$85,$0A,$0A,$A5,$0A,$6A,$18,$75  ; 22C8 ".......j.....j.u"
        .byte $AC,$95,$AC,$C9,$BE,$90,$0C,$A9,$00,$95,$B0,$B4,$C4,$A9,$02,$99  ; 22D8 "................"
        .byte $C0,$B8,$60,$F6,$C0,$D0,$02,$F6,$C0,$B5,$C0,$30,$25,$A9,$0B,$20  ; 22E8 "..`........0%.. "
        .byte $98,$21,$B5,$AC,$18,$69,$15,$20,$A4,$21,$C9,$01,$F0,$04,$C9,$02  ; 22F8 ".!...i. .!......"
        .byte $D0,$10,$B5,$AC,$18,$69,$15,$29,$F0,$38,$E9,$15,$95,$AC,$A9,$00  ; 2308 ".....i.).8......"
        .byte $95,$C0,$60,$20,$5E,$21,$A5,$0B,$0A,$A9,$00,$2A,$95,$B4,$F6,$BC  ; 2318 "..` ^!.....*...."
        .byte $B5,$BC,$29,$0F,$D0,$04,$A9,$00,$95,$C8,$B5,$BC,$C9,$64,$90,$27  ; 2328 "..)..........d.'"
        .byte $A9,$00,$95,$BC,$A9,$01,$95,$C8,$B5,$B4,$85,$0C,$B4,$A4,$84,$0A  ; 2338 "................"
        .byte $B4,$A8,$84,$0B,$B5,$AC,$85,$0D,$A0,$00,$A5,$0C,$F0,$04,$A9,$FE  ; 2348 "................"
        .byte $D0,$02,$A9,$02,$20,$60,$23,$60  ; 2358 ".... `#`"
    STA $57
    STY $58
    LDY #$03
loc_2366:
    LDA $00B0,y
    BEQ loc_2373
    DEY
    BPL loc_2366
    LDA #$00
    STA $E0
    RTS
loc_2373:
    LDA $E0
    STA $00DC,y
    LDA #$00
    STA $E0
    LDA #$05
    STA $00B0,y
    LDA $0A
    STA $00A4,y
    LDA $0B
    STA $00A8,y
    LDA $0D
    STA $00AC,y
    LDA $57
    STA $00D0,y
    LDA $58
    STA $00C0,y
    LDA #$00
    STA $00BC,y
    STA $00C8,y
    STA $00CC,y
    LDA #$FF
    STA $00C4,y
    LDA #$10
    JMP music_setup
; ---- data $23AF-$244E (160 bytes) ----
        .byte $F6,$BC,$B5,$BC,$C9,$AA,$B0,$46,$4A,$4A,$29,$01,$95,$C8,$B5,$D0  ; 23AF ".......FJJ)....."
        .byte $30,$0B,$18,$75,$A4,$95,$A4,$90,$0D,$F6,$A8,$D0,$09,$18,$75,$A4  ; 23BF "0..u..........u."
        .byte $95,$A4,$B0,$02,$D6,$A8,$B5,$C0,$85,$0A,$0A,$A5,$0A,$6A,$85,$0A  ; 23CF ".............j.."
        .byte $0A,$A5,$0A,$6A,$18,$75,$AC,$95,$AC,$C9,$B4,$B0,$11,$A9,$0B,$20  ; 23DF "...j.u......... "
        .byte $98,$21,$B5,$AC,$18,$69,$0A,$20,$A4,$21,$C9,$01,$D0,$04,$A9,$00  ; 23EF ".!...i. .!......"
        .byte $95,$B0,$60,$F6,$BC,$B5,$BC,$C9,$0F,$90,$04,$A9,$00,$95,$B0,$60  ; 23FF "..`............`"
        .byte $00,$01,$03,$04,$05,$07,$08,$09,$0A,$0B,$0C,$0C,$0D,$0D,$0E,$0E  ; 240F "................"
        .byte $0E,$0E,$0E,$0D,$0D,$0C,$0C,$0B,$0A,$09,$08,$07,$05,$04,$03,$01  ; 241F "................"
        .byte $00,$FF,$FD,$FC,$FB,$F9,$F8,$F7,$F6,$F5,$F4,$F4,$F3,$F3,$F2,$F2  ; 242F "................"
        .byte $F2,$F2,$F2,$F3,$F3,$F4,$F4,$F5,$F6,$F7,$F8,$F9,$FB,$FC,$FD,$FF  ; 243F "................"
sub_244F:
    LDA $40
    BNE loc_24A4
    LDA $45
    BNE loc_24A3
    LDA $B884
    CMP $27
    LDA $B885
    SBC $28
    BCS loc_24A3
    LDA #$01
    STA $40
    LDX #$03
    LDA #$00
loc_246B:
    STA $B0,x
    DEX
    BPL loc_246B
    LDX $39
    LDA $2605,x
    STA $41
    STA $55
    LDA $B886
    STA $A4
    LDA $B887
    STA $A8
    LDA #$14
    STA $AC
    LDA #$07
    STA $B0
    LDA #$08
    STA $B1
    LDA #$00
    STA $42
    STA $44
    LDA #$01
    STA $43
    INC $48
    LDA #$06
    JSR music_init
    JMP loc_255E
loc_24A3:
    RTS
loc_24A4:
    CMP #$02
    BNE loc_24AB
    JMP $25AF
loc_24AB:
    LDA $3A
    BEQ loc_24B8
    LDA $14
    AND #$03
    BEQ loc_24B8
    JMP $259E
loc_24B8:
    INC $42
    LDA $44
    BEQ loc_24C0
    DEC $44
loc_24C0:
    LDX #$00
    LDA $43
    STA $B4
    LDA $41
    ASL a
    CMP $55
    LDA #$C0
    LDY #$00
    BCS loc_24D4
    LDA #$60
    INY
loc_24D4:
    JSR sub_216C
    LDA $43
    BNE loc_24F8
    LDA $B886
    CLC
    ADC #$20
    STA $0A
    LDA $B887
    ADC #$00
    STA $0B
    LDA $A4
    CMP $0A
    LDA $A8
    SBC $0B
    BCC loc_2514
    INC $43
    BNE loc_2514
loc_24F8:
    LDA $B882
    CLC
    ADC $B88C
    STA $0A
    LDA $B883
    ADC #$00
    STA $0B
    LDA $A4
    CMP $0A
    LDA $A8
    SBC $0B
    BCS loc_2514
    DEC $43
loc_2514:
    LDA $42
    AND #$3F
    TAY
    LDA $240F,y
    CLC
    ADC #$3E
    STA $0A
    LDA $AC
    CMP #$2E
    BCS loc_252C
    INC $AC
    JMP $2530
loc_252C:
    LDA $0A
    STA $AC
    LDX $39
    LDA $42
    AND $2609,x
    BNE loc_253C
    JSR sub_2615
loc_253C:
    LDA $39
    CMP #$02
    BNE loc_255E
    LDA $42
    BNE loc_255E
    LDA $49
    AND #$7F
    CLC
    ADC $B882
    ADC #$3C
    STA $A4
    LDA $B883
    ADC #$00
    STA $A8
    LDA #$0F
    JSR music_setup
loc_255E:
    LDA $39
    CMP #$03
    BEQ loc_2576
    LDA $A4
    STA $A5
    LDA $A8
    STA $A9
    LDA $AC
    CLC
    ADC #$15
    STA $AD
    JMP $259E
loc_2576:
    LDA $A4
    CLC
    ADC #$30
    STA $A5
    LDA $A8
    ADC #$00
    STA $A9
    LDA $AC
    STA $AD
    LDA $A4
    CLC
    ADC #$24
    TAY
    LDA $A8
    ADC #$00
    STA $0B
    CPY $27
    LDA $0B
    SBC $28
    LDA #$00
    ROL a
    STA $E1
    LDA $40
    CMP #$01
    BNE loc_25AE
    LDX #$00
    JSR sub_20FC
    LDX #$01
    JSR sub_20FC
loc_25AE:
    RTS
    INC $42
    LDA $42
    AND #$07
    BNE loc_25EE
    LDA #$06
    JSR music_setup
    LDY #$02
    LDA $49
    LSR a
    BCC loc_25C4
    INY
loc_25C4:
    LDA #$06
    STA $00B0,y
    LDA #$00
    STA $00BC,y
    LDX $39
    LDA $49
    AND $260D,x
    CLC
    ADC $A4
    STA $00A4,y
    LDA $A8
    ADC #$00
    STA $00A8,y
    LDA $49
    LSR a
    LSR a
    AND #$1F
    CLC
    ADC $AC
    STA $00AC,y
loc_25EE:
    LDA $42
    CMP #$6E
    BCC loc_25AE
    LDA #$00
    STA $B0
    STA $B1
    STA $40
    LDA #$01
    STA $45
    LDA #$07
    JMP music_init
; ---- data $2605-$2614 (16 bytes) ----
        .byte $0C,$12,$18,$22,$3F,$3F,$2F,$3F,$0F,$0F,$0F,$3F,$00,$01,$02,$01  ; 2605 "..."??/?...?...."
sub_2615:
    LDA $39
    BEQ loc_2694
    CMP #$03
    BEQ loc_2656
    LDA $A4
    STA $0A
    LDA $A8
    STA $0B
    LDA $AC
    CLC
    ADC #$0C
    STA $0D
    LDX #$00
    JSR sub_26A7
    LDY #$02
    LDA $0C
    BPL loc_2639
    LDY #$FE
loc_2639:
    STY $57
    LDA $2A
    SEC
    SBC $0D
    CMP #$28
    BCC loc_2646
    LDA #$28
loc_2646:
    LSR a
    LSR a
    TAY
    LDA $A4
    STA $0A
    LDA $A8
    STA $0B
    LDA $57
    JMP $2360
loc_2656:
    LDA $A4
    LDY $E1
    BNE loc_265F
    CLC
    ADC #$48
loc_265F:
    STA $0A
    LDA $A8
    ADC #$00
    LDY $E1
    BEQ loc_266B
    LDA $A8
loc_266B:
    STA $0B
    LDA $AC
    CLC
    ADC #$08
    STA $0D
    INC $E0
    LDA $2A
    SEC
    SBC $0D
    BCS loc_267F
    LDA #$00
loc_267F:
    CMP #$38
    BCC loc_2685
    LDA #$38
loc_2685:
    LSR a
    LSR a
    LSR a
    TAY
    LDA #$02
    LDX $E1
    BEQ loc_2691
    LDA #$FE
loc_2691:
    JMP $2360
loc_2694:
    LDA $27
    STA $0A
    LDA $28
    STA $0B
    LDA #$0A
    STA $0D
    LDY #$0A
    LDA #$00
    JMP $2360
sub_26A7:
    LDA $27
    SEC
    SBC $A4
    LDA $28
    SBC $A8
    STA $0C
    RTS
sub_26B3:
    LDA #$00
    LDY $39
    CPY #$03
    BNE loc_26C3
    LDY $B0
    CPY #$07
    BNE loc_26C3
    LDA #$30
loc_26C3:
    STA $E2
    LDA $2A
    CLC
    ADC #$32
    STA $80
    STA $81
    LDX #$00
    LDA $27
    LDY $28
    JSR sub_14D2
    LDX #$01
    LDA $27
    LDY $28
    JSR sub_14D2
    LDA $4A
    BNE loc_2709
    LDA $30
    CMP #$37
    BCS loc_2703
    LDA $31
    BNE loc_26FF
    LDA $2E
    BEQ loc_26FB
    LDA $3C
    LSR a
    LSR a
    AND #$03
    JMP loc_270F
loc_26FB:
    LDA #$04
    BNE loc_270F
loc_26FF:
    LDA #$05
    BNE loc_270F
loc_2703:
    LDY $46
    CPY #$5A
    BCC loc_270D
loc_2709:
    LDA #$06
    BNE loc_270F
loc_270D:
    LDA #$00
loc_270F:
    ASL a
    LDX $2D
    BEQ loc_2717
    CLC
    ADC #$0E
loc_2717:
    CLC
    ADC #$20
    STA $88
    ADC #$01
    STA $89
    LDA #$0A
    STA $90
    LDX $5A
    LDA $34C4,x
    LDX $32
    CPX #$28
    BCC loc_273B
    LDA $14
    AND #$02
    BEQ loc_2739
    LDA #$01
    BNE loc_273B
loc_2739:
    LDA #$07
loc_273B:
    STA $91
    LDA $30
    BEQ loc_274F
    AND #$04
    BEQ loc_274F
    LDX $4A
    BNE loc_274F
    LDA #$00
    STA $80
    STA $81
loc_274F:
    LDX #$01
loc_2751:
    LDA #$00
    STA $82,x
    LDY $9E,x
    BEQ loc_278C
    LDA $28A8,y
    STA $92,x
    LDA $14
    LSR a
    LSR a
    AND #$01
    CLC
    ADC $28AD,y
    LDY $A0,x
    BEQ loc_2772
    LDY $9E,x
    CLC
    ADC $28B2,y
loc_2772:
    TAY
    LDA $28B7,y
    STA $8A,x
    LDA $9C,x
    CLC
    ADC #$32
    STA $82,x
    STX $4B
    LDY $9A,x
    LDA $98,x
    INX
    INX
    JSR sub_14D2
    LDX $4B
loc_278C:
    DEX
    BPL loc_2751
    LDX #$03
    STX $4B
    LDA #$00
    STA $84,x
    LDA $B0,x
    BNE loc_279E
    JMP $289F
loc_279E:
    LDA $AC,x
    CLC
    ADC #$32
    STA $84,x
    LDA $B0,x
    CMP #$05
    BCC loc_2817
    BNE loc_27B0
    JMP $2846
loc_27B0:
    CMP #$06
    BNE loc_27B7
    JMP $287D
loc_27B7:
    SEC
    SBC #$07
    LDY $39
    CPY #$03
    BNE loc_27EE
    CLC
    ADC #$E5
    STA $0A
    LDA $42
    AND #$3F
    CMP #$32
    BCS loc_27DD
    CMP #$0A
    BCC loc_27DD
    LSR a
    LSR a
    LSR a
    AND #$03
    TAY
    LDA $2611,y
    JMP $27DF
loc_27DD:
    LDA #$03
    ASL a
    LDY $E1
    BEQ loc_27E6
    ORA #$08
loc_27E6:
    CLC
    ADC $0A
    STA $8C,x
    JMP $2809
loc_27EE:
    LDY $40
    CPY #$02
    BEQ loc_2801
    PHA
    LDY $39
    LDA $42
    AND $2609,y
    CMP #$0E
    PLA
    BCS loc_2804
loc_2801:
    CLC
    ADC #$02
loc_2804:
    CLC
    ADC #$DD
    STA $8C,x
    LDA $B868
    LDY $44
    BEQ loc_2812
    LDA #$01
loc_2812:
    STA $94,x
    JMP $2894
loc_2817:
    TAY
    DEY
    LDA $B864,y
    STA $94,x
    LDA $DC,x
    BEQ loc_2829
    LDA $B88B
    STA $94,x
    LDY #$05
loc_2829:
    LDA $CC,x
    BEQ loc_2831
    LDA #$01
    STA $94,x
loc_2831:
    TYA
    ASL a
    ASL a
    CLC
    ADC $C8,x
    LDY $B4,x
    BEQ loc_283E
    CLC
    ADC #$02
loc_283E:
    CLC
    ADC #$CD
    STA $8C,x
    JMP $2894
    LDA $DC,x
    BEQ loc_286B
    LDA $D0,x
    ASL a
    LDA #$20
    BCC loc_2853
    LDA #$26
loc_2853:
    CLC
    ADC $C8,x
    TAY
    LDA $28B7,y
    STA $8C,x
    LDA $14
    AND #$04
    BEQ loc_2864
    LDA #$02
loc_2864:
    ORA #$08
    STA $94,x
    JMP $2894
loc_286B:
    LDA #$0A
    STA $94,x
    LDA $C8,x
    CLC
    ADC #$2B
    TAY
    LDA $28B7,y
    STA $8C,x
    JMP $2894
    LDA #$07
    STA $94,x
    LDA $BC,x
    LDY #$28
    CMP #$05
    BCC loc_288F
    INY
    CMP #$0A
    BCC loc_288F
    INY
loc_288F:
    LDA $28B7,y
    STA $8C,x
    LDA $A4,x
    LDY $A8,x
    INX
    INX
    INX
    INX
    JSR sub_14D2
    LDX $4B
    DEX
    BMI loc_28A7
    JMP $2791
loc_28A7:
    RTS
; ---- data $28A8-$28E3 (60 bytes) ----
        .byte $00,$03,$07,$08,$03,$00,$1C,$1E,$20,$22,$00,$00,$06,$06,$00,$20  ; 28A8 "........ "..... "
        .byte $21,$22,$23,$24,$25,$26,$27,$28,$29,$2A,$2B,$2C,$2D,$2E,$2F,$30  ; 28B8 "!"#$%&'()*+,-./0"
        .byte $31,$32,$33,$34,$35,$36,$37,$38,$39,$3A,$3B,$3C,$3D,$3E,$3F,$C0  ; 28C8 "123456789:;<=>?."
        .byte $C1,$C2,$C3,$C4,$C5,$C6,$C7,$C8,$C9,$CA,$CB,$CC  ; 28D8 "............"
sub_28E4:
    LDX #$00
loc_28E6:
    LDA $2A19,x
    JSR sub_293A
    STA $C348,x
    LDA $2AB9,x
    STA $DB48,x
    INX
    CPX #$A0
    BNE loc_28E6
    LDX #$27
loc_28FC:
    TXA
    AND #$07
    ASL a
    ORA #$B0
    STA $C2F8,x
    STA $C6F8,x
    ORA #$01
    STA $C320,x
    STA $C720,x
    LDA $B889
    STA $DAF8,x
    LDA $B88A
    STA $DB20,x
    DEX
    BPL loc_28FC
    LDX $39
    LDY $2BBD,x
    LDX #$00
loc_2926:
    LDA $2BC1,y
    JSR sub_293A
    STA $C3A6,x
    INY
    INX
    CPX #$0B
    BNE loc_2926
    INC $48
    JMP sub_2942
sub_293A:
    CMP #$60
    BCS loc_2941
    SEC
    SBC #$20
loc_2941:
    RTS
sub_2942:
    LDA $48
    BNE loc_2947
    RTS
loc_2947:
    LDA #$00
    STA $48
    LDX #$00
    LDY #$00
loc_294F:
    LDA $50,x
    LSR a
    LSR a
    LSR a
    LSR a
    ORA #$10
    STA $C34E,y
    INY
    LDA $50,x
    AND #$0F
    ORA #$10
    STA $C34E,y
    INY
    INX
    CPX #$03
    BNE loc_294F
    LDA $35
    ORA #$10
    STA $C36B
    LDX #$00
loc_2973:
    LDA #$61
    CPX $33
    BCC loc_297B
    LDA #$62
loc_297B:
    STA $C377,x
    INX
    CPX #$06
    BNE loc_2973
    LDA $34
    STA $0A
    LDX #$00
loc_2989:
    LDA $0A
    CMP #$04
    BCC loc_2991
    LDA #$04
loc_2991:
    STA $0B
    CLC
    ADC #$63
    STA $C384,x
    LDA $0A
    SEC
    SBC $0B
    STA $0A
    INX
    CPX #$08
    BNE loc_2989
    LDX #$00
loc_29A7:
    LDA #$69
    CPX $36
    BCC loc_29AF
    LDA #$6A
loc_29AF:
    STA $C35D,x
    INX
    CPX #$03
    BNE loc_29A7
    LDA $37
    ASL a
    ASL a
    ASL a
    TAX
    LDY #$00
loc_29BF:
    LDA $2B5D,x
    JSR sub_293A
    STA $C38E,y
    INX
    INY
    CPY #$07
    BNE loc_29BF
    LDA $40
    BNE loc_29DD
    LDX #$27
    LDA #$00
loc_29D6:
    STA $C3C0,x
    DEX
    BPL loc_29D6
    RTS
loc_29DD:
    LDA $39
    ASL a
    ASL a
    ASL a
    ASL a
    TAY
    LDX #$00
loc_29E6:
    LDA $2B7D,y
    JSR sub_293A
    STA $C3C0,x
    INY
    INX
    CPX #$0F
    BNE loc_29E6
    LDA $41
    STA $0A
    LDX #$00
loc_29FB:
    LDA $0A
    CMP #$02
    LDA #$63
    BCC loc_2A05
    LDA #$67
loc_2A05:
    STA $C3D0,x
    LDA $0A
    SEC
    SBC #$02
    BCS loc_2A11
    LDA #$00
loc_2A11:
    STA $0A
    INX
    CPX #$14
    BNE loc_29FB
    RTS
; ---- data $2A19-$2BEC (468 bytes) ----
        .byte $53,$43,$4F,$52,$45,$20,$30,$30,$30,$30,$30,$30,$20,$20,$20,$52  ; 2A19 "SCORE 000000   R"
        .byte $55,$4E,$45,$53,$20,$20,$20,$20,$20,$20,$20,$20,$4C,$49,$56,$45  ; 2A29 "UNES        LIVE"
        .byte $53,$20,$58,$33,$20,$20,$20,$20,$45,$4E,$45,$52,$47,$59,$20,$20  ; 2A39 "S X3    ENERGY  "
        .byte $20,$20,$20,$20,$20,$20,$20,$4D,$41,$4E,$41,$20,$20,$20,$20,$20  ; 2A49 "       MANA     "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2A59 "                "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2A69 "                "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2A79 "                "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2A89 "                "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2A99 "                "
        .byte $20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20,$20  ; 2AA9 "                "
        .byte $0E,$0E,$0E,$0E,$0E,$0E,$01,$01,$01,$01,$01,$01,$0E,$0E,$0E,$0E  ; 2AB9 "................"
        .byte $0E,$0E,$0E,$0E,$0E,$07,$07,$07,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E  ; 2AC9 "................"
        .byte $0E,$0E,$01,$01,$01,$01,$01,$01,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$0A  ; 2AD9 "................"
        .byte $0A,$0A,$0A,$0A,$0A,$0E,$0E,$0E,$0E,$0E,$0E,$0E,$03,$03,$03,$03  ; 2AE9 "................"
        .byte $03,$03,$03,$03,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07,$07  ; 2AF9 "................"
        .byte $0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D  ; 2B09 "................"
        .byte $0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D  ; 2B19 "................"
        .byte $0D,$0D,$0D,$0D,$0D,$0D,$0D,$0D,$01,$01,$01,$01,$01,$01,$01,$01  ; 2B29 "................"
        .byte $01,$01,$01,$01,$01,$01,$01,$01,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A  ; 2B39 "................"
        .byte $0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A,$0A  ; 2B49 "................"
        .byte $1F,$0F,$0F,$07  ; 2B59 "...."
str_2B5D:
        .text "SPARK   BOLT    FIRE    TIME    STORM MAGE      FIRE MAGE       TECHNO MAGE     THE TIME DRAGON "
        .byte 0
        .byte $0B,$16,$21,$41,$4E,$43,$2E,$20,$47,$52,$45,$45,$43,$45,$52,$4F  ; 2BBE "..!ANC. GREECERO"
        .byte $4D,$41,$4E,$20,$45,$4D,$50,$2E,$20,$54,$48,$45,$20,$46,$55,$54  ; 2BCE "MAN EMP. THE FUT"
        .byte $55,$52,$45,$20,$42,$45,$59,$4F,$4E,$44,$20,$54,$49,$4D,$45  ; 2BDE "URE BEYOND TIME"
sub_2BED:
    LDA #$00
    STA $D011
    STA $D015
    STA $D020
    STA $D021
    LDX #$00
loc_2BFD:
    LDA #$00
    STA $C000,x
    STA $C100,x
    STA $C200,x
    STA $C2E8,x
    LDA #$01
    STA $D800,x
    STA $D900,x
    STA $DA00,x
    STA $DAE8,x
    INX
    BNE loc_2BFD
    LDA #$0A
    STA $D018
    LDA #$C8
    STA $D016
    JSR init_nmi
    LDA #$00
    STA $D020
    STA $D021
    RTS
sub_2C32:
    STA $06
    STY $07
    LDY #$00
    LDA ($06),y
    CMP #$FF
    BEQ loc_2C88
    TAX
    INY
    LDA $1037,x
    CLC
    ADC ($06),y
    STA $08
    STA $04
    LDA $1050,x
    ADC #$00
    PHA
    CLC
    ADC #$C0
    STA $09
    PLA
    ADC #$D8
    STA $05
    INY
    LDA ($06),y
    STA $0A
    LDA #$03
    JSR sub_2C7E
    LDY #$00
loc_2C66:
    LDA ($06),y
    BEQ loc_2C76
    JSR sub_293A
    STA ($08),y
    LDA $0A
    STA ($04),y
    INY
    BNE loc_2C66
loc_2C76:
    INY
    TYA
    JSR sub_2C7E
    JMP $2C36
sub_2C7E:
    CLC
    ADC $06
    STA $06
    BCC loc_2C87
    INC $07
loc_2C87:
    RTS
loc_2C88:
    RTS
sub_2C89:
    STA $0D
loc_2C8B:
    JSR wait_frame
    JSR sub_1904
    LDA $17
    EOR #$FF
    AND $16
    AND #$10
    BNE loc_2CA1
    DEC $0D
    BNE loc_2C8B
    CLC
    RTS
loc_2CA1:
    SEC
    RTS

; ============================================================
; MAIN GAME LOGIC
; ============================================================
main:
    LDA #$00
    STA $D011
    STA $D015
    STA $63
    JSR init_nmi
    LDA #$3F
    LDY #$7E
    LDX #$00
    STX $08
    LDX #$E0
    STX $09
    JSR print_str
    LDA #$7E
    LDY #$97
    LDX #$00
    STX $08
    LDX #$C4
    STX $09
    JSR print_str
    LDA #$C7
    LDY #$9A
    LDX #$00
    STX $08
    LDX #$C0
    STX $09
    JSR print_str
    LDX #$00
loc_2CDF:
    LDA $C000,x
    STA $D800,x
    LDA $C100,x
    STA $D900,x
    LDA $C200,x
    STA $DA00,x
    LDA $C2E8,x
    STA $DAE8,x
    INX
    BNE loc_2CDF
    LDA #$00
    STA $D020
    STA $D021
    LDA #$18
    STA $D018
    LDA #$D8
    STA $D016
    LDA #$00
    JSR music_init
    JSR wait_frame
    LDA #$3B
    STA $D011
loc_2D19:
    JSR wait_frame
    JSR sub_1904
    INC $49
    LDA $17
    EOR #$FF
    AND $16
    AND #$10
    BEQ loc_2D19
    LDA #$00
    STA $D011
    LDA #$2C
    LDY #$3E
    LDX #$00
    JSR delay_setup
    LDA #$9A
    LDY #$3F
    LDX #$00
    STX $08
    LDX #$CF
    STX $09
    JSR print_str
    LDA #$EB
    LDY #$3F
    LDX #$00
    STX $08
    LDX #$F0
    STX $09
    JSR print_str
    JSR sub_2D5D
    JMP $14FF
sub_2D5D:
    JSR sub_2BED
    LDA #$58
    LDY #$2E
    JSR sub_2C32
    LDA #$1B
    STA $D011
    LDA #$FA
    JSR sub_2C89
    BCS loc_2D78
    LDA #$FA
    JSR sub_2C89
loc_2D78:
    RTS
sub_2D79:
    LDA #$00
    STA $63
    JSR sub_2BED
    LDX $39
    LDA $2D9B,x
    LDY $2D9F,x
    JSR sub_2C32
    LDA #$08
    JSR music_init
    LDA #$1B
    STA $D011
    LDA #$C8
    JSR sub_2C89
    RTS
; ---- data $2D9B-$2DA2 (8 bytes) ----
        .byte $52,$88,$DB,$23,$2F,$2F,$2F,$30  ; 2D9B "R..#///0"
    LDA #$00
    STA $63
    LDX $39
    INX
    CPX #$04
    BEQ loc_2E18
    STX $39
    LDY $38
    CPY #$04
    BCS loc_2DB8
    INC $38
loc_2DB8:
    LDA $38
    SEC
    SBC #$01
    STA $37
    JSR sub_2DC5
    JMP $1519
sub_2DC5:
    LDA #$00
    STA $D015
    STA $D011
    LDX #$5A
loc_2DCF:
    LDY #$00
    LDA #$0F
    CPX #$5A
    BNE loc_2DDE
    STX $58
    JSR music_setup
    LDX $58
loc_2DDE:
    TXA
    ASL a
    ASL a
    STA $57
loc_2DE3:
    LDA $D012
    CLC
    ADC $57
    LSR a
    LSR a
    LSR a
    AND #$0F
    TAY
    LDA $2E08,y
    STA $D020
    LDA $D011
    BPL loc_2DE3
loc_2DFA:
    LDA $D011
    BMI loc_2DFA
    DEX
    BNE loc_2DCF
    LDA #$00
    STA $D020
    RTS
; ---- data $2E08-$2E17 (16 bytes) ----
        .byte $00,$09,$09,$08,$08,$07,$07,$01,$07,$07,$08,$08,$09,$09,$00,$00  ; 2E08 "................"
loc_2E18:
    JSR sub_2BED
    LDA #$A2
    LDY #$30
    JSR sub_2C32
    LDA #$00
    JSR music_init
    LDA #$1B
    STA $D011
    LDX #$00
loc_2E2E:
    LDA #$FA
    JSR sub_2C89
    BCC loc_2E2E
    JMP main
    LDA #$00
    STA $63
    JSR sub_2BED
    LDA #$78
    LDY #$30
    JSR sub_2C32
    LDA #$08
    JSR music_init
    LDA #$1B
    STA $D011
    LDA #$FA
    JSR sub_2C89
    JMP main
; ---- data $2E58-$3145 (750 bytes) ----
        .byte $04,$05,$03  ; 2E58 "..."
str_2E5B:
        .text "THREE WIZARDS AND A DRAGON"
        .byte 0
        .byte $06,$05,$07  ; 2E76 "..."
str_2E79:
        .text "BROKE THE HOURGLASS OF TIME."
        .byte 0
        .byte $09,$05,$01  ; 2E96 "..."
str_2E99:
        .text "CHASE THEM THROUGH THE AGES."
        .byte 0
        .byte $0B,$05,$01  ; 2EB6 "..."
str_2EB9:
        .text "FIND THREE RUNES IN EACH AGE"
        .byte 0
        .byte $0D,$05,$01  ; 2ED6 "..."
str_2ED9:
        .text "TO OPEN THE GATE OF THE RIVAL."
        .byte 0
        .byte $0F,$05,$01  ; 2EF8 "..."
str_2EFB:
        .text "BEAT HIM AND TAKE HIS MAGIC."
        .byte 0
        .byte $13,$05,$05  ; 2F18 "..."
str_2F1B:
        .text "UP JUMP   FIRE CAST (HOLD = BIG)"
        .byte 0
        .byte $15,$05,$05  ; 2F3C "..."
str_2F3F:
        .text "DOWN CHANGE SPELL"
        .byte 0
        .byte $FF,$09,$0D,$01  ; 2F51 "...."
str_2F55:
        .text "ANCIENT GREECE"
        .byte 0
        .byte $0B,$11,$07  ; 2F64 "..."
str_2F67:
        .text "432 BC"
        .byte 0
        .byte $0F,$09,$03  ; 2F6E "..."
str_2F71:
        .text "RIVAL: THE STORM MAGE"
        .byte 0
        .byte $FF,$09,$0C,$01  ; 2F87 "...."
str_2F8B:
        .text "THE ROMAN EMPIRE"
        .byte 0
        .byte $0B,$11,$07  ; 2F9C "..."
str_2F9F:
        .text "80 AD"
        .byte 0
        .byte $0F,$0A,$0A  ; 2FA5 "..."
str_2FA8:
        .text "RIVAL: THE FIRE MAGE"
        .byte 0
        .byte $12,$07,$03  ; 2FBD "..."
str_2FC0:
        .text "NEW MAGIC: LIGHTNING BOLT"
        .byte 0
        .byte $FF,$09,$0F,$01  ; 2FDA "...."
str_2FDE:
        .text "THE FUTURE"
        .byte 0
        .byte $0B,$12,$07  ; 2FE9 "..."
str_2FEC:
        .text "2982"
        .byte 0
        .byte $0F,$09,$0E  ; 2FF1 "..."
str_2FF4:
        .text "RIVAL: THE TECHNO MAGE"
        .byte 0
        .byte $12,$0A,$03  ; 300B "..."
str_300E:
        .text "NEW MAGIC: FIREBALL"
        .byte 0
        .byte $FF,$09,$0E,$01  ; 3022 "...."
str_3026:
        .text "BEYOND TIME"
        .byte 0
        .byte $0B,$11,$07  ; 3032 "..."
str_3035:
        .text "?????"
        .byte 0
        .byte $0F,$04,$0E  ; 303B "..."
str_303E:
        .text "THE GREAT TIME DRAGON IS WAITING"
        .byte 0
        .byte $12,$0A,$03  ; 305F "..."
str_3062:
        .text "NEW MAGIC: SLOW TIME"
        .byte 0
        .byte $FF,$0B,$0F,$0A  ; 3077 "...."
str_307B:
        .text "GAME OVER"
        .byte 0
        .byte $0E,$08,$01  ; 3085 "..."
str_3088:
        .text "TIME WAITS FOR NO WIZARD"
        .byte 0
        .byte $FF,$05,$08,$07  ; 30A1 "...."
str_30A5:
        .text "THE HOURGLASS IS WHOLE"
        .byte 0
        .byte $09,$04,$01  ; 30BC "..."
str_30BF:
        .text "THE SAND IS FALLING AGAIN AND THE"
        .byte 0
        .byte $0B,$04,$01  ; 30E1 "..."
str_30E4:
        .text "AGES ARE BACK WHERE THEY BELONG."
        .byte 0
        .byte $0F,$09,$03  ; 3105 "..."
str_3108:
        .text "YOU ARE THE WIZARD OF"
        .byte 0
        .byte $11,$0F,$03  ; 311E "..."
str_3121:
        .text "THE AGES"
        .byte 0
        .byte $16,$09,$05  ; 312A "..."
str_312D:
        .text "VITOMIND 2026 - THE END"
        .byte 0
        .byte $FF  ; 3145 "."

; ============================================================
; SID MUSIC PLAYER  (3 melodic voices + drum voice)
; ============================================================
music_init:
    PHA
    LDA #$00
    STA $63
    LDX #$17
loc_314D:
    STA $D400,x
    DEX
    BPL loc_314D
    PLA
    TAX
    LDA $3C15,x
    STA $02
    LDA $3C1E,x
    STA $03
    LDY #$00
    LDA ($02),y
    STA $3443
    LDA #$01
    STA $3444
    LDX #$00
loc_316D:
    INY
    LDA ($02),y
    STA $344B,x
    INY
    LDA ($02),y
    STA $344E,x
    LDA #$00
    STA $3451,x
    STA $345A,x
    STA $345D,x
    STA $3445
    STA $347B,x
    STA $3466,x
    LDA #$01
    STA $3460,x
    STA $3463,x
    LDA #$FF
    STA $3457,x
    INX
    CPX #$03
    BNE loc_316D
    LDA #$1F
    STA $D418
    LDA #$42
    STA $D417
    LDA #$60
    STA $D416
    LDA #$01
    STA $63
    RTS
music_setup:
    STX $31CE
    TAX
    LDA #$00
    STA $3445
    LDA $3E0A,x
    STA $3446
    LDA $3E1B,x
    STA $3447
    LDA #$01
    STA $3445
    LDX #$00
    RTS
music_tick:
    LDA $63
    BNE loc_31D7
    JMP $322A
loc_31D7:
    INC $3442
    LDA $3442
    BPL loc_31E1
    EOR #$FF
loc_31E1:
    LSR a
    CLC
    ADC #$58
    STA $D416
    DEC $3444
    BEQ loc_320F
    LDA $3444
    CMP #$02
    BNE loc_3222
    LDX #$02
loc_31F6:
    LDA $3460,x
    CMP #$01
    BNE loc_320A
    LDA $347B,x
    AND #$FE
    STA $347B,x
    LDA #$00
    STA $3481,x
loc_320A:
    DEX
    BPL loc_31F6
    BMI loc_3222
loc_320F:
    LDA $3443
    STA $3444
    LDX #$02
loc_3217:
    DEC $3460,x
    BNE loc_321F
    JSR music_note
loc_321F:
    DEX
    BPL loc_3217
loc_3222:
    LDX #$02
loc_3224:
    JSR music_chan
    DEX
    BPL loc_3224
    LDA $3445
    BEQ loc_3232
    JSR music_drum
loc_3232:
    RTS
music_note:
    LDA $3457,x
    CMP #$FF
    BEQ loc_32AE
    STA $61
    LDA $3454,x
    STA $60
    LDY $345A,x
loc_3244:
    LDA ($60),y
    INY
    CMP #$FF
    BEQ loc_32AE
    CMP #$C0
    BCS loc_329D
    CMP #$80
    BCS loc_32A4
    PHA
    TYA
    STA $345A,x
    LDA $3463,x
    STA $3460,x
    PLA
    CMP #$61
    BEQ loc_3296
    CMP #$60
    BEQ loc_3297
    CLC
    ADC $345D,x
    STA $3469,x
    LDY $3466,x
    LDA $35D0,y
    STA $346C,x
    LDA $35E0,y
    STA $346F,x
    LDA $35F0,y
    STA $3472,x
    LDA $3620,y
    STA $3478,x
    LDA #$00
    STA $3475,x
    STA $347E,x
    LDA #$01
    STA $3481,x
loc_3296:
    RTS
loc_3297:
    LDA #$00
    STA $3481,x
    RTS
loc_329D:
    AND #$1F
    STA $3466,x
    BPL loc_3244
loc_32A4:
    AND #$3F
    STA $3463,x
    INC $3463,x
    BNE loc_3244
loc_32AE:
    LDA $344B,x
    STA $60
    LDA $344E,x
    STA $61
    LDY $3451,x
    LDA ($60),y
    INY
    CMP #$FF
    BEQ loc_32EE
    CMP #$80
    BCS loc_32E5
    STA $62
    TYA
    STA $3451,x
    LDY $62
    LDA $3B1C,y
    STA $3454,x
    LDA $3B42,y
    STA $3457,x
    LDA #$00
    STA $345A,x
    LDA $3457,x
    JMP $323A
loc_32E5:
    SEC
    SBC #$A0
    STA $345D,x
    JMP $32BB
loc_32EE:
    LDA ($60),y
    TAY
    JMP $32BB
music_chan:
    LDY $3478,x
    LDA $3630,y
    CMP #$FF
    BNE loc_3305
    LDA $3676,y
    TAY
    LDA $3630,y
loc_3305:
    STA $347B,x
    LDA $3676,y
    INY
    PHA
    TYA
    STA $3478,x
    PLA
    BMI loc_331A
    CLC
    ADC $3469,x
    BPL loc_331C
loc_331A:
    AND #$7F
loc_331C:
    TAY
    LDA $34D0,y
    STA $3449
    LDA $3550,y
    STA $344A
    LDA $347E,x
    CMP #$2C
    BCC loc_3332
    LDA #$0B
loc_3332:
    CLC
    ADC #$01
    STA $347E,x
    LDY $3466,x
    LDA $3610,y
    BEQ loc_337B
    LDA $347E,x
    SEC
    SBC #$0C
    BCC loc_337B
    AND #$0F
    CMP #$08
    BCC loc_3350
    EOR #$0F
loc_3350:
    LDY $344A
    STY $62
    LSR $62
    LSR $62
    TAY
    BEQ loc_337B
loc_335C:
    LDA $3449
    CLC
    ADC $62
    STA $3449
    BCC loc_336A
    INC $344A
loc_336A:
    LDA $3449
    CLC
    ADC #$0A
    STA $3449
    BCC loc_3378
    INC $344A
loc_3378:
    DEY
    BNE loc_335C
loc_337B:
    LDY $3466,x
    LDA $3475,x
    CLC
    ADC $3600,y
    STA $3475,x
    BCC loc_339B
    INC $3472,x
    LDA $3472,x
    AND #$0F
    CMP #$0D
    BCC loc_339B
    LDA #$03
    STA $3472,x
loc_339B:
    CPX #$02
    BNE loc_33A4
    LDA $3445
    BNE loc_33E0
loc_33A4:
    LDY $33E1,x
    LDA $3481,x
    BEQ loc_33B8
    LDA $346C,x
    STA $D405,y
    LDA $346F,x
    STA $D406,y
loc_33B8:
    LDA $3449
    STA $D400,y
    LDA $344A
    STA $D401,y
    LDA $3475,x
    STA $D402,y
    LDA $3472,x
    STA $D403,y
    LDA $347B,x
    LDY $3481,x
    BNE loc_33DA
    AND #$FE
loc_33DA:
    LDY $33E1,x
    STA $D404,y
loc_33E0:
    RTS
; ---- data $33E1-$33E3 (3 bytes) ----
        .byte $00,$07,$0E  ; 33E1 "..."
music_drum:
    LDA $3445
    CMP #$01
    BNE loc_3412
    LDA $3446
    STA $60
    LDA $3447
    STA $61
    LDY #$00
    LDA ($60),y
    STA $D413
    INY
    LDA ($60),y
    STA $D414
    LDA #$02
    STA $3445
    LDA #$08
    STA $D412
    LDA #$02
    STA $3448
    RTS
loc_3412:
    LDA $3446
    STA $60
    LDA $3447
    STA $61
    LDY $3448
    LDA ($60),y
    BEQ loc_343B
    STA $D412
    INY
    LDA ($60),y
    STA $D40F
    LDA #$00
    STA $D40E
    LDA #$08
    STA $D411
    INY
    STY $3448
    RTS
loc_343B:
    STA $3445
    STA $D412
    RTS
; ---- data $3442-$AD3A (30969 bytes) ----
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3442 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3452 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3462 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3472 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3482 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 3492 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 34A2 "................"
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00  ; 34B2 "................"
        .byte $00,$00,$08,$03,$02,$07,$11,$02,$DE,$DE,$41,$43,$44,$46,$16,$27  ; 34C2 "..........ACDF.'"
        .byte $39,$4B,$5F,$74,$8A,$A1,$BA,$D4,$F0,$0E,$2D,$4E,$71,$96,$BE,$E7  ; 34D2 "9K_t......-Nq..."
        .byte $14,$42,$74,$A9,$E0,$1B,$5A,$9C,$E2,$2D,$7B,$CF,$27,$85,$E8,$51  ; 34E2 ".Bt...Z..-{.'..Q"
        .byte $C1,$37,$B4,$38,$C4,$59,$F7,$9D,$4E,$0A,$D0,$A2,$81,$6D,$67,$70  ; 34F2 ".7.8.Y..N....mgp"
        .byte $89,$B2,$ED,$3B,$9C,$13,$A0,$45,$02,$DA,$CE,$E0,$11,$64,$DA,$76  ; 3502 "...;...E.....d.v"
        .byte $39,$26,$40,$89,$04,$B4,$9C,$C0,$23,$C8,$B4,$EB,$72,$4C,$80,$12  ; 3512 "9&@.....#...rL.."
        .byte $08,$68,$39,$80,$45,$90,$68,$D6,$E3,$99,$00,$24,$10,$FF,$FF,$FF  ; 3522 ".h9.E.h....$...."
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF  ; 3532 "................"
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$01,$01  ; 3542 "................"
        .byte $01,$01,$01,$01,$01,$01,$01,$01,$01,$02,$02,$02,$02,$02,$02,$02  ; 3552 "................"
        .byte $03,$03,$03,$03,$03,$04,$04,$04,$04,$05,$05,$05,$06,$06,$06,$07  ; 3562 "................"
        .byte $07,$08,$08,$09,$09,$0A,$0A,$0B,$0C,$0D,$0D,$0E,$0F,$10,$11,$12  ; 3572 "................"
        .byte $13,$14,$15,$17,$18,$1A,$1B,$1D,$1F,$20,$22,$24,$27,$29,$2B,$2E  ; 3582 "......... "$')+."
        .byte $31,$34,$37,$3A,$3E,$41,$45,$49,$4E,$52,$57,$5C,$62,$68,$6E,$75  ; 3592 "147:>AEINRW\bhnu"
        .byte $7C,$83,$8B,$93,$9C,$A5,$AF,$B9,$C4,$D0,$DD,$EA,$F8,$FF,$FF,$FF  ; 35A2 "|..............."
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF  ; 35B2 "................"
        .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$09,$4A  ; 35C2 "...............J"
        .byte $08,$09,$08,$08,$08,$08,$06,$07,$03,$3A,$07,$06,$06,$0A,$A9,$AA  ; 35D2 ".........:......"
        .byte $04,$48,$25,$86,$86,$86,$04,$05,$01,$AB,$36,$68,$68,$0A,$04,$08  ; 35E2 ".H%.......6hh..."
        .byte $06,$03,$02,$07,$07,$07,$08,$08,$08,$05,$03,$06,$06,$08,$28,$0A  ; 35F2 "..............(."
        .byte $3C,$18,$32,$1E,$1E,$1E,$00,$00,$00,$12,$3C,$2C,$2C,$00,$01,$01  ; 3602 "<.2.......<,,..."
        .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$00,$00,$00,$00,$00,$02  ; 3612 "................"
        .byte $04,$09,$0C,$0F,$14,$19,$1E,$25,$2B,$2E,$30,$34,$3B,$42,$41,$FF  ; 3622 ".......%+.04;BA."
        .byte $11,$FF,$81,$41,$41,$41,$FF,$41,$41,$FF,$21,$41,$FF,$41,$41,$41  ; 3632 "...AAA.AA.!A.AAA"
        .byte $41,$FF,$41,$41,$41,$41,$FF,$41,$41,$41,$41,$FF,$81,$41,$41,$41  ; 3642 "A.AAAA.AAAA..AAA"
        .byte $10,$10,$FF,$81,$41,$81,$80,$80,$FF,$81,$80,$FF,$21,$FF,$41,$21  ; 3652 "....A.......!.A!"
        .byte $41,$FF,$41,$41,$41,$41,$41,$41,$FF,$41,$41,$41,$41,$41,$41,$FF  ; 3662 "A.AAAAAA.AAAAAA."
        .byte $15,$11,$11,$FF,$00,$00,$00,$02,$D0,$00,$00,$00,$07,$0C,$00,$0A  ; 3672 "................"
        .byte $00,$00,$0D,$00,$03,$07,$0C,$0F,$00,$04,$07,$0C,$14,$00,$05,$07  ; 3682 "................"
        .byte $0C,$19,$BC,$A8,$9E,$98,$90,$90,$23,$C6,$B0,$CC,$C8,$C8,$29,$DE  ; 3692 "........#.....)."
        .byte $DE,$2C,$00,$2E,$0C,$00,$00,$31,$00,$07,$0C,$0F,$13,$0C,$34,$00  ; 36A2 ".,.....1......4."
        .byte $07,$0C,$10,$13,$0C,$3B,$18,$0C,$0C,$44,$C3,$87,$1A,$1A,$16,$16  ; 36B2 ".....;...D......"
        .byte $1D,$1D,$18,$15,$FF,$C5,$8F,$32,$C6,$2E,$C6,$35,$C6,$87,$30,$2D  ; 36C2 ".......2...5..0-"
        .byte $FF,$C0,$83,$39,$81,$3E,$40,$87,$41,$83,$3E,$81,$3C,$3A,$87,$3E  ; 36D2 "...9.>@.A.>.<:.>"
        .byte $83,$3C,$81,$39,$3C,$87,$35,$83,$34,$81,$37,$3C,$87,$3D,$FF,$CF  ; 36E2 ".<.9<.5.4.7<.=.."
        .byte $83,$3E,$41,$45,$41,$3E,$41,$46,$41,$3C,$41,$45,$41,$3C,$40,$43  ; 36F2 ".>AEA>AFA<AEA<@C"
        .byte $40,$FF,$C8,$81,$24,$CC,$80,$1A,$1A,$81,$26,$80,$1A,$1A,$C8,$81  ; 3702 "@...$.....&....."
        .byte $24,$CC,$80,$1A,$26,$1A,$1A,$26,$1A,$C8,$81,$24,$CC,$80,$1A,$1A  ; 3712 "$...&..&...$...."
        .byte $81,$26,$80,$1A,$1A,$C8,$81,$24,$CC,$80,$1A,$26,$1A,$1A,$26,$1A  ; 3722 ".&.....$...&..&."
        .byte $C8,$81,$24,$CC,$80,$16,$16,$81,$22,$80,$16,$16,$C8,$81,$24,$CC  ; 3732 "..$.....".....$."
        .byte $80,$16,$22,$16,$16,$22,$16,$C8,$81,$24,$CC,$80,$15,$15,$81,$21  ; 3742 "..".."...$.....!"
        .byte $80,$15,$15,$C8,$81,$24,$CC,$80,$15,$21,$15,$15,$21,$15,$FF,$C8  ; 3752 ".....$...!..!..."
        .byte $81,$24,$CC,$80,$13,$13,$81,$1F,$80,$13,$13,$C8,$81,$24,$CC,$80  ; 3762 ".$...........$.."
        .byte $13,$1F,$13,$13,$1F,$13,$C8,$81,$24,$CC,$80,$1A,$1A,$81,$26,$80  ; 3772 "........$.....&."
        .byte $1A,$1A,$C8,$81,$24,$CC,$80,$1A,$26,$1A,$1A,$26,$1A,$C8,$81,$24  ; 3782 "....$...&..&...$"
        .byte $CC,$80,$1B,$1B,$81,$27,$80,$1B,$1B,$C8,$81,$24,$CC,$80,$1B,$27  ; 3792 ".....'.....$...'"
        .byte $1B,$1B,$27,$1B,$C8,$81,$24,$CC,$80,$15,$15,$81,$21,$80,$15,$15  ; 37A2 "..'...$.....!..."
        .byte $C8,$81,$24,$CC,$80,$15,$21,$15,$15,$21,$15,$FF,$CD,$82,$26,$26  ; 37B2 "..$...!..!....&&"
        .byte $81,$26,$82,$26,$26,$81,$26,$CD,$82,$26,$26,$81,$26,$82,$26,$26  ; 37C2 ".&.&&.&..&&.&.&&"
        .byte $81,$26,$CE,$82,$22,$22,$81,$22,$82,$22,$22,$81,$22,$CE,$82,$21  ; 37D2 ".&.."".".""."..!"
        .byte $21,$81,$21,$82,$21,$21,$81,$21,$FF,$CD,$82,$1F,$1F,$81,$1F,$82  ; 37E2 "!.!.!!.!........"
        .byte $1F,$1F,$81,$1F,$CD,$82,$26,$26,$81,$26,$82,$26,$26,$81,$26,$CE  ; 37F2 "......&&.&.&&.&."
        .byte $82,$27,$27,$81,$27,$82,$27,$27,$81,$27,$CE,$82,$21,$21,$81,$21  ; 3802 ".''.'.''.'..!!.!"
        .byte $82,$21,$21,$81,$21,$FF,$CB,$85,$32,$81,$34,$87,$35,$83,$34,$32  ; 3812 ".!!.!...2.4.5.42"
        .byte $87,$39,$85,$3A,$81,$39,$83,$37,$35,$85,$34,$81,$35,$83,$34,$31  ; 3822 ".9.:.9.75.4.5.41"
        .byte $FF,$CB,$85,$37,$81,$39,$83,$3A,$3E,$87,$39,$83,$35,$32,$85,$33  ; 3832 "...7.9.:>.9.52.3"
        .byte $81,$35,$83,$37,$3A,$8B,$39,$81,$37,$34,$FF,$CB,$8B,$3E,$81,$3C  ; 3842 ".5.7:.9.74...>.<"
        .byte $3E,$87,$39,$83,$35,$39,$85,$3E,$81,$41,$83,$40,$3E,$8B,$3D,$83  ; 3852 ">.9.59.>.A.@>.=."
        .byte $39,$FF,$CB,$85,$3A,$81,$3C,$83,$3E,$43,$8B,$41,$81,$40,$3E,$85  ; 3862 "9...:.<.>C.A.@>."
        .byte $3F,$81,$3E,$83,$3C,$3A,$8F,$39,$FF,$9F,$60,$FF,$C8,$81,$24,$CC  ; 3872 "?.>.<:.9..`...$."
        .byte $80,$15,$15,$81,$21,$80,$15,$15,$C8,$81,$24,$CC,$80,$15,$21,$15  ; 3882 "....!.....$...!."
        .byte $15,$21,$15,$C8,$81,$24,$CC,$80,$11,$11,$81,$1D,$80,$11,$11,$C8  ; 3892 ".!...$.........."
        .byte $81,$24,$CC,$80,$11,$1D,$11,$11,$1D,$11,$C8,$81,$24,$CC,$80,$1A  ; 38A2 ".$..........$..."
        .byte $1A,$81,$26,$80,$1A,$1A,$C8,$81,$24,$CC,$80,$1A,$26,$1A,$1A,$26  ; 38B2 "..&.....$...&..&"
        .byte $1A,$C8,$81,$24,$CC,$80,$10,$10,$81,$1C,$80,$10,$10,$C8,$81,$24  ; 38C2 "...$...........$"
        .byte $CC,$80,$10,$1C,$10,$10,$1C,$10,$FF,$CD,$82,$21,$21,$81,$21,$82  ; 38D2 "...........!!.!."
        .byte $21,$21,$81,$21,$CE,$82,$1D,$1D,$81,$1D,$82,$1D,$1D,$81,$1D,$CD  ; 38E2 "!!.!............"
        .byte $82,$26,$26,$81,$26,$82,$26,$26,$81,$26,$CE,$82,$1C,$1C,$81,$1C  ; 38F2 ".&&.&.&&.&......"
        .byte $82,$1C,$1C,$81,$1C,$FF,$CB,$85,$39,$81,$34,$83,$39,$3B,$85,$3C  ; 3902 "........9.4.9;.<"
        .byte $81,$39,$87,$35,$85,$3E,$81,$3C,$83,$3B,$39,$85,$3B,$81,$38,$87  ; 3912 ".9.5.>.<.;9.;.8."
        .byte $34,$FF,$CB,$83,$3C,$81,$3C,$3E,$83,$40,$3C,$39,$81,$39,$3B,$87  ; 3922 "4...<.<>.@<9.9;."
        .byte $3C,$83,$41,$40,$3E,$3C,$3B,$81,$3C,$3E,$87,$40,$FF,$C4,$81,$1C  ; 3932 "<.A@><;.<>.@...."
        .byte $1C,$10,$1C,$1C,$10,$1C,$1F,$18,$18,$0C,$18,$18,$0C,$18,$1C,$1A  ; 3942 "................"
        .byte $1A,$0E,$1A,$1A,$0E,$1A,$1E,$17,$17,$0B,$17,$17,$17,$1B,$1E,$FF  ; 3952 "................"
        .byte $C5,$83,$34,$81,$34,$34,$87,$34,$C6,$83,$30,$81,$30,$30,$87,$30  ; 3962 "..4.44.4..0.00.0"
        .byte $C6,$83,$32,$81,$32,$32,$87,$32,$C6,$83,$2F,$81,$2F,$2F,$87,$2F  ; 3972 "..2.22.2.././/./"
        .byte $FF,$C0,$81,$3B,$40,$83,$43,$81,$42,$40,$83,$3B,$87,$3C,$83,$37  ; 3982 "...;@.C.B@.;.<.7"
        .byte $34,$81,$39,$3E,$83,$42,$81,$40,$3E,$83,$39,$87,$3B,$3F,$FF,$81  ; 3992 "4.9>.B.@>.9.;?.."
        .byte $C8,$24,$60,$CA,$24,$60,$C9,$24,$60,$CA,$24,$60,$C8,$24,$60,$C8  ; 39A2 ".$`.$`.$`.$`.$`."
        .byte $24,$60,$C9,$24,$60,$CA,$24,$60,$C8,$24,$60,$CA,$24,$60,$C9,$24  ; 39B2 "$`.$`.$`.$`.$`.$"
        .byte $60,$CA,$24,$60,$C8,$24,$60,$C8,$24,$60,$C9,$24,$60,$CA,$24,$CA  ; 39C2 "`.$`.$`.$`.$`.$."
        .byte $24,$FF,$C2,$81,$40,$3B,$37,$34,$3B,$37,$34,$2F,$3C,$37,$34,$30  ; 39D2 "$...@;74;74/<740"
        .byte $37,$34,$30,$2B,$3E,$39,$36,$32,$39,$36,$32,$2D,$3B,$36,$33,$2F  ; 39E2 "740+>962962-;63/"
        .byte $36,$33,$2F,$2A,$FF,$C3,$83,$18,$60,$14,$60,$16,$60,$12,$60,$18  ; 39F2 "63/*....`.`.`.`."
        .byte $60,$14,$60,$12,$12,$13,$13,$FF,$CF,$81,$3C,$43,$3F,$43,$3C,$44  ; 3A02 "`.`.......<C?C<D"
        .byte $3F,$44,$3A,$41,$3E,$41,$3A,$42,$3D,$42,$3C,$43,$3F,$43,$3C,$44  ; 3A12 "?D:A>A:B=B<C?C<D"
        .byte $3F,$44,$36,$3D,$3A,$3D,$37,$3E,$3B,$41,$FF,$C1,$87,$37,$3F,$3E  ; 3A22 "?D6=:=7>;A...7?>"
        .byte $3A,$3C,$38,$3A,$3B,$FF,$81,$CA,$24,$60,$CA,$24,$60,$C8,$24,$60  ; 3A32 ":<8:;...$`.$`.$`"
        .byte $CA,$24,$60,$CA,$24,$60,$CA,$24,$60,$C8,$24,$60,$CA,$24,$CA,$24  ; 3A42 ".$`.$`.$`.$`.$.$"
        .byte $CA,$24,$60,$CA,$24,$60,$C8,$24,$60,$CA,$24,$60,$CA,$24,$60,$CA  ; 3A52 ".$`.$`.$`.$`.$`."
        .byte $24,$60,$C8,$24,$60,$C9,$24,$60,$FF,$C4,$81,$1A,$1A,$1B,$1A,$1A  ; 3A62 "$`.$`.$`........"
        .byte $1A,$1D,$1C,$1A,$1A,$1B,$1A,$16,$16,$18,$19,$FF,$C5,$81,$32,$60  ; 3A72 "..............2`"
        .byte $32,$32,$60,$32,$C6,$83,$35,$C5,$81,$32,$60,$32,$32,$C6,$2E,$2E  ; 3A82 "22`2..5..2`22..."
        .byte $83,$30,$FF,$81,$C8,$24,$60,$CA,$24,$C8,$24,$C9,$24,$60,$CA,$24  ; 3A92 ".0...$`.$.$.$`.$"
        .byte $60,$C8,$24,$60,$CA,$24,$C8,$24,$C9,$24,$60,$C9,$24,$C9,$24,$FF  ; 3AA2 "`.$`.$.$.$`.$.$."
        .byte $C0,$83,$3E,$81,$3F,$3E,$83,$39,$38,$39,$81,$35,$38,$87,$39,$FF  ; 3AB2 "..>.?>.989.58.9."
        .byte $C0,$81,$3E,$41,$83,$44,$81,$43,$41,$83,$3F,$81,$3E,$3C,$3A,$38  ; 3AC2 "..>A.D.CA.?.><:8"
        .byte $87,$39,$FF,$C3,$83,$18,$18,$11,$13,$8F,$18,$9F,$60,$FF,$9F,$60  ; 3AD2 ".9..........`..`"
        .byte $60,$FF,$C6,$87,$30,$83,$35,$37,$8F,$3C,$9F,$60,$FF,$C0,$81,$3C  ; 3AE2 "`...0.57.<.`...<"
        .byte $40,$43,$40,$45,$48,$47,$4A,$8F,$48,$9F,$60,$FF,$C3,$87,$1A,$16  ; 3AF2 "@C@EHGJ.H.`....."
        .byte $8F,$15,$9F,$60,$FF,$C5,$87,$32,$C6,$2E,$8F,$2D,$9F,$60,$FF,$CF  ; 3B02 "...`...2...-.`.."
        .byte $83,$39,$3E,$41,$3E,$8F,$40,$9F,$60,$FF,$BC,$C7,$D3,$F1,$04,$61  ; 3B12 ".9>A>.@.`......a"
        .byte $BE,$EB,$18,$33,$4D,$64,$7B,$7E,$DB,$08,$24,$3F,$62,$83,$A1,$D4  ; 3B22 "...3Md{~..$?b..."
        .byte $F7,$0A,$2D,$38,$6B,$7E,$95,$B2,$C2,$D5,$E0,$E4,$EF,$FE,$07,$11  ; 3B32 "..-8k~.........."
        .byte $36,$36,$36,$36,$37,$37,$37,$37,$38,$38,$38,$38,$38,$38,$38,$39  ; 3B42 "6666777788888889"
        .byte $39,$39,$39,$39,$39,$39,$39,$3A,$3A,$3A,$3A,$3A,$3A,$3A,$3A,$3A  ; 3B52 "9999999:::::::::"
        .byte $3A,$3A,$3A,$3A,$3B,$3B,$00,$FF,$00,$01,$FF,$00,$02,$02,$03,$02  ; 3B62 "::::;;.........."
        .byte $FF,$00,$06,$68,$3B,$6B,$3B,$6E,$3B,$04,$05,$FF,$00,$06,$07,$FF  ; 3B72 "...h;k;n;......."
        .byte $00,$0C,$0C,$0C,$0C,$08,$09,$0A,$0B,$FF,$00,$06,$7B,$3B,$7F,$3B  ; 3B82 "............{;.;"
        .byte $83,$3B,$0D,$FF,$00,$0E,$FF,$00,$0F,$10,$FF,$00,$05,$94,$3B,$97  ; 3B92 ".;............;."
        .byte $3B,$9A,$3B,$11,$FF,$00,$12,$FF,$00,$14,$13,$13,$15,$14,$FF,$00  ; 3BA2 ";.;............."
        .byte $04,$A5,$3B,$A8,$3B,$AB,$3B,$16,$FF,$00,$17,$FF,$00,$18,$19,$FF  ; 3BB2 "..;.;.;........."
        .byte $00,$06,$B9,$3B,$BC,$3B,$BF,$3B,$00,$FF,$00,$01,$FF,$00,$02,$02  ; 3BC2 "...;.;.;........"
        .byte $03,$02,$FF,$00,$06,$CA,$3B,$CD,$3B,$D0,$3B,$1A,$FF,$00,$1B,$FF  ; 3BD2 "......;.;.;....."
        .byte $00,$1C,$1D,$1E,$FF,$00,$04,$DD,$3B,$E0,$3B,$E3,$3B,$1F,$20,$FF  ; 3BE2 "........;.;.;. ."
        .byte $01,$21,$20,$FF,$01,$22,$20,$FF,$01,$05,$EF,$3B,$F3,$3B,$F7,$3B  ; 3BF2 ".! .." ....;.;.;"
        .byte $23,$20,$FF,$01,$24,$20,$FF,$01,$25,$20,$FF,$01,$07,$02,$3C,$06  ; 3C02 "# ..$ ..% ....<."
        .byte $3C,$0A,$3C,$74,$8D,$9E,$B2,$C3,$D6,$E8,$FB,$0E,$3B,$3B,$3B,$3B  ; 3C12 "<.<t........;;;;"
        .byte $3B,$3B,$3B,$3B,$3C,$05,$80,$11,$0C,$11,$0E,$11,$10,$11,$12,$11  ; 3C22 ";;;;<..........."
        .byte $14,$11,$16,$11,$18,$11,$1A,$11,$1C,$00,$04,$70,$41,$46,$41,$41  ; 3C32 "...........pAFAA"
        .byte $41,$3C,$41,$37,$41,$32,$41,$2D,$41,$28,$41,$23,$41,$1E,$00,$04  ; 3C42 "A<A7A2A-A(A#A..."
        .byte $90,$81,$5A,$41,$3C,$81,$50,$41,$28,$81,$3C,$41,$19,$81,$1E,$81  ; 3C52 "..ZA<.PA(.<A...."
        .byte $14,$00,$05,$A0,$81,$28,$81,$26,$81,$24,$81,$22,$81,$20,$81,$1E  ; 3C62 ".....(.&.$.". .."
        .byte $81,$1C,$81,$1A,$81,$18,$81,$16,$81,$14,$81,$12,$81,$10,$81,$0E  ; 3C72 "................"
        .byte $00,$05,$B0,$81,$14,$41,$17,$81,$1A,$41,$1D,$81,$20,$41,$23,$81  ; 3C82 ".....A...A.. A#."
        .byte $26,$41,$29,$81,$2C,$41,$2F,$81,$32,$41,$35,$81,$38,$41,$3B,$81  ; 3C92 "&A).,A/.2A5.8A;."
        .byte $3E,$41,$41,$00,$02,$60,$81,$32,$41,$1E,$41,$12,$41,$0C,$00,$04  ; 3CA2 ">AA..`.2A.A.A..."
        .byte $A7,$81,$1E,$81,$1D,$81,$1C,$81,$1B,$81,$1A,$81,$19,$81,$18,$81  ; 3CB2 "................"
        .byte $17,$81,$16,$81,$15,$81,$14,$81,$13,$81,$12,$81,$11,$81,$10,$81  ; 3CC2 "................"
        .byte $0F,$81,$0E,$81,$0D,$81,$0C,$81,$0B,$00,$04,$A0,$21,$1E,$21,$1C  ; 3CD2 "............!.!."
        .byte $21,$1A,$21,$18,$21,$16,$21,$14,$21,$12,$21,$10,$21,$0E,$21,$0C  ; 3CE2 "!.!.!.!.!.!.!.!."
        .byte $21,$0A,$21,$08,$00,$05,$B8,$41,$3C,$41,$3A,$41,$2E,$41,$2C,$41  ; 3CF2 "!.!....A<A:A.A,A"
        .byte $34,$41,$32,$41,$26,$41,$24,$41,$2C,$41,$2A,$41,$1E,$41,$1C,$41  ; 3D02 "4A2A&A$A,A*A.A.A"
        .byte $24,$41,$22,$41,$16,$41,$14,$41,$1C,$41,$1A,$41,$0E,$41,$0C,$41  ; 3D12 "$A"A.A.A.A.A.A.A"
        .byte $14,$41,$12,$41,$06,$41,$04,$00,$04,$A8,$11,$22,$11,$22,$11,$2B  ; 3D22 ".A.A.A.....".".+"
        .byte $11,$2B,$11,$33,$11,$33,$11,$44,$11,$44,$11,$56,$11,$56,$11,$66  ; 3D32 ".+.3.3.D.D.V.V.f"
        .byte $11,$66,$11,$88,$11,$88,$00,$02,$80,$11,$5A,$11,$5A,$11,$78,$11  ; 3D42 ".f........Z.Z.x."
        .byte $78,$11,$78,$00,$04,$A8,$41,$22,$41,$22  ; 3D52 "x.x...A"A""
str_3D5C:
        .text "A3A3ADADA3A3ADAD"
        .byte 0
        .byte $05,$B8,$81,$08,$81,$09,$81,$0A,$81,$0B,$81,$08,$81,$09,$81,$0A  ; 3D6D "................"
        .byte $81,$0B,$81,$08,$81,$09,$81,$0A,$81,$0B,$81,$08,$81,$09,$81,$0A  ; 3D7D "................"
        .byte $81,$0B,$81,$08,$81,$09,$81,$0A,$81,$0B,$81,$08,$81,$09,$81,$0A  ; 3D8D "................"
        .byte $81,$0B,$81,$08,$81,$09,$00,$02  ; 3D9D "........"
str_3DA5:
        .text "`A<AP"
        .byte 0
        .byte $04,$80,$11,$28,$11,$30,$11,$38,$11,$40,$11,$48,$11,$50,$11,$58  ; 3DAB "...(.0.8.@.H.P.X"
        .byte $11,$60,$11,$68,$11,$70,$00,$06,$B8,$15,$64,$15,$61,$15,$5E,$15  ; 3DBB ".`.h.p....d.a.^."
        .byte $5B,$15,$58,$15,$55,$15,$52,$15,$4F,$15,$4C,$15,$49,$15,$46,$15  ; 3DCB "[.X.U.R.O.L.I.F."
        .byte $43,$15,$40,$15,$3D,$15,$3A,$15,$37,$15,$34,$15,$31,$15,$2E,$15  ; 3DDB "C.@.=.:.7.4.1..."
        .byte $2B,$15,$28,$15,$25,$15,$22,$15,$1F,$15,$1C,$15,$19,$15,$16,$15  ; 3DEB "+.(.%."........."
        .byte $13,$15,$10,$15,$0D,$00,$03,$60,$41,$28,$41,$1E,$41,$16,$00,$27  ; 3DFB ".......`A(A.A..'"
        .byte $3C,$51,$64,$83,$A6,$B1,$DC,$F7,$2A,$49,$56,$6D,$A4,$AB,$C2,$01  ; 3E0B "<Qd.....*IVm...."
        .byte $3C,$3C,$3C,$3C,$3C,$3C,$3C,$3C,$3C,$3D,$3D,$3D,$3D,$3D,$3D,$3D  ; 3E1B "<<<<<<<<<======="
        .byte $3E,$01,$00,$C4,$01,$01,$18,$C1,$01,$03,$00,$18,$00,$E5,$01,$03  ; 3E2B ">..............."
        .byte $38,$18,$30,$C2,$08,$08,$0C,$18,$30,$30,$30,$18,$0C,$00,$C0,$04  ; 3E3B "8.0.....000....."
        .byte $02,$0C,$0C,$C1,$14,$C7,$51,$01,$7E,$C0,$51,$C9,$2C,$01,$7E,$C7  ; 3E4B "......Q.~.Q.,.~."
        .byte $3D,$14,$38,$00,$00,$06,$0C,$18,$30,$60,$00,$00  ; 3E5B "=.8.....0`.."
str_3E67:
        .text "<fn~vf<"
        .byte 0
        .byte $18,$38,$C1,$81,$01,$3C,$C0,$10,$C0,$19,$08,$30,$7E,$00,$7E,$0C  ; 3E6F ".8...<.....0~.~."
        .byte $18,$0C,$06,$C0,$18,$0C,$0C,$1C,$3C,$6C,$7E,$0C,$0C,$00,$7E,$60  ; 3E7F "........<l~...~`"
        .byte $7C,$06,$C0,$10,$06,$00,$1C,$30,$60,$7C,$66,$C0,$08,$02,$7E,$06  ; 3E8F "|......0`|f...~."
        .byte $C2,$7A,$C0,$30,$01,$66,$C1,$03,$C1,$08,$04,$3E,$06,$0C,$38,$C1  ; 3E9F ".z.0.f.....>..8."
        .byte $5C,$C0,$5F,$D1,$B2,$C0,$54,$C7,$0E,$C2,$68,$C0,$F0,$C8,$10,$06  ; 3EAF "\._...T...h....."
str_3EBF:
        .text "ff~ff"
        .byte 0
        .byte $C0,$5D,$C1,$03,$18,$00  ; 3EC5 ".]...."
str_3ECB:
        .text "<f```f<"
        .byte 0
str_3ED3:
        .text "xlffflx"
        .byte 0
        .byte $7E,$60,$60,$7C,$60,$60,$7E,$C2,$08,$C0,$1A,$C1,$20,$C0,$2F,$02  ; 3EDB "~``|``~..... ./."
        .byte $3E,$00,$C2,$37,$C0,$38,$02,$3C,$18,$C3,$C0,$02,$1E,$0C,$C0,$01  ; 3EEB ">..7.8.<........"
        .byte $03,$6C,$38,$00,$C0,$34,$01,$70,$C0,$3C,$02,$00,$60,$C0,$01,$C1  ; 3EFB ".l8..4.p.<..`..."
        .byte $38,$03,$66,$7E,$7E,$C1,$28,$C0,$30,$03,$76,$7E,$6E,$C0,$30,$C1  ; 3F0B "8.f~~.(.0.v~n.0."
        .byte $70,$C0,$B8,$C1,$70,$C1,$50,$C3,$80,$02,$6C,$3E,$C2,$10,$C1,$38  ; 3F1B "p...p.P...l>...8"
        .byte $0A,$3E,$60,$60,$3C,$06,$06,$7C,$00,$7E,$18,$C2,$01,$C0,$68,$C3  ; 3F2B ".>``<..|.~....h."
        .byte $30,$C3,$07,$C1,$10,$C1,$52,$C0,$10,$C0,$0D,$C0,$3C,$C1,$10,$C1  ; 3F3B "0.....R.....<..."
        .byte $83,$83,$18,$01,$C0,$70,$E5,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01  ; 3F4B ".....p.........."
        .byte $11,$6C,$FE,$FE,$FE,$7C,$38,$10,$00,$6C,$92,$82,$82,$44,$28,$10  ; 3F5B ".l...|8..l...D(."
        .byte $00,$FF,$C1,$16,$C0,$06,$02,$FF,$C0,$C1,$01,$C0,$08,$01,$F0,$C1  ; 3F6B "................"
        .byte $01,$C0,$08,$01,$FC,$C1,$01,$C0,$08,$C3,$01,$C6,$40,$10,$18,$3C  ; 3F7B "............@..<"
        .byte $7E,$E7,$E7,$7E,$3C,$18,$18,$24,$42,$81,$81,$42,$24,$18,$00,$08  ; 3F8B "~..~<..$B..B$..."
        .byte $00,$F0,$00,$03,$A4,$00,$0E,$FB,$C1,$03,$03,$01,$AC,$00,$C0,$0F  ; 3F9B "................"
        .byte $EB,$01,$0C,$00,$30,$00,$0C,$20,$C0,$03,$BB,$00,$3B,$FE,$E0,$C0  ; 3FAB "....0.. ....;..."
        .byte $06,$C0,$0C,$C0,$12,$E9,$01,$10,$0F,$00,$E0,$3B,$00,$3B,$38,$3F  ; 3FBB "...........;.;8?"
        .byte $0F,$E0,$F0,$03,$CF,$80,$00,$0E,$C0,$7F,$EA,$3F,$10,$00,$00,$0E  ; 3FCB "...........?...."
        .byte $C0,$2C,$FC,$B3,$B0,$0F,$0B,$C0,$02,$F3,$C0,$00,$B0,$EC,$40,$00  ; 3FDB ".,............@."
        .byte $0C,$08,$AA,$00,$28,$AF,$A0,$82,$BF,$E8,$2A,$BF,$F8,$C0,$06,$C0  ; 3FEB "....(.....*....."
        .byte $0C,$C0,$12,$E8,$01,$10,$20,$AA,$00,$02,$AF,$A0,$2A,$FF,$E8,$82  ; 3FFB "...... .....*..."
        .byte $BF,$F8,$2A,$BF,$E8,$02,$EC,$40,$10,$00,$00,$AA,$00,$0A,$FF,$A0  ; 400B "..*....@........"
        .byte $2B,$FF,$E8,$2F,$D7,$F8,$AF,$7D,$FA,$C0,$03,$C0,$09,$C0,$0F,$C0  ; 401B "+../...}........"
        .byte $15,$C0,$1B,$E0,$80,$11,$28,$08,$02,$BE,$80,$0B,$FF,$E0,$2F,$55  ; 402B "......(......./U"
        .byte $F8,$2D,$FF,$78,$AD,$EB,$7A,$C0,$03,$C0,$09,$C0,$0F,$C0,$15,$C0  ; 403B ".-.x..z........."
        .byte $1B,$C0,$21,$DA,$41,$10,$F0,$00,$00,$EC,$0B,$FC,$2C,$EC,$0F,$0B  ; 404B "..!.A.......,..."
        .byte $F0,$02,$F3,$C0,$00,$B0,$D1,$BD,$DB,$41,$0E,$38,$03,$B0,$0E,$CE  ; 405B ".........A.8...."
        .byte $3F,$03,$E0,$F0,$03,$CF,$80,$00,$0E,$EC,$3F,$0C,$00,$AA,$20,$0A  ; 406B "?.........?... ."
        .byte $FA,$28,$2B,$FE,$82,$2F,$FE,$A8,$C0,$06,$C0,$0C,$C0,$12,$EA,$40  ; 407B ".(+../.........@"
        .byte $0D,$08,$0A,$FA,$80,$2B,$FF,$A8,$2F,$FE,$82,$2B,$FE,$A8,$C0,$0C  ; 408B ".....+../..+...."
        .byte $EC,$40,$08,$3C,$00,$03,$BE,$C0,$0E,$FF,$B0,$C0,$03,$C0,$09,$C0  ; 409B ".@.<............"
        .byte $0F,$EA,$01,$10,$00,$0C,$28,$30,$02,$BE,$80,$3B,$C3,$EC,$2F,$00  ; 40AB "......(0...;../."
        .byte $F8,$BC,$00,$3E,$C0,$03,$C0,$09,$C0,$0F,$C0,$15,$C0,$1B,$DF,$40  ; 40BB "...>...........@"
        .byte $06,$30,$28,$0C,$02,$00,$80,$C0,$09,$02,$20,$00,$81,$A8,$01,$03  ; 40CB ".0(....... ....."
        .byte $C0,$00,$03,$C0,$06,$03,$80,$00,$02,$C0,$03,$C3,$0F,$C6,$1B,$C0  ; 40DB "................"
        .byte $27,$C0,$2D,$CD,$40,$08,$01,$54,$00,$06,$F9,$00,$07,$FD,$C0,$06  ; 40EB "'.-.@..T........"
        .byte $C0,$0C,$DF,$BD,$D0,$40,$08,$06,$AA,$40,$1A,$FA,$40,$1B,$FE,$C1  ; 40FB ".....@...@..@..."
        .byte $06,$C0,$0C,$EB,$46,$00,$01,$00,$CC,$01,$0D,$3F,$F0,$00,$C3,$00  ; 410B "....F......?...."
        .byte $00,$C3,$00,$03,$FF,$C0,$00,$FC,$C5,$15,$03,$0F,$F0,$00,$D5,$01  ; 411B "................"
        .byte $34,$01,$45,$10,$06,$9A,$64,$1A,$AA,$A4,$6A,$AA,$A4,$1A,$9A,$67  ; 412B "4.E...d...j....g"
        .byte $1A,$40,$0F,$19,$34,$D3,$05,$34,$D2,$04,$00,$12,$01,$01,$02,$07  ; 413B ".@..4..4........"
        .byte $FD,$02,$19,$F6,$42,$19,$F0,$02,$19,$F6,$42,$6A,$56,$92,$69,$1D  ; 414B "....B.....BjV.i."
        .byte $66,$54,$75,$D2,$00,$C3,$03,$06,$55,$56,$00,$69,$69,$00,$DF,$80  ; 415B "fTu.....UV.ii..."
        .byte $FF,$80,$1B,$69,$F0,$02,$69,$F5,$02,$15,$55,$02,$01,$FD,$02,$01  ; 416B "...i..i...U....."
        .byte $F7,$42,$01,$D7,$D2,$01,$D1,$52,$05,$41,$92,$06,$90,$01,$E4,$80  ; 417B ".B.....R.A......"
        .byte $01,$FC,$F6,$80,$1E,$02,$59,$F6,$42,$A9,$F0,$02,$6A,$7D,$42,$15  ; 418B "......Y.B...j}B."
        .byte $55,$52,$07,$FF,$D2,$1F,$47,$D2,$7D,$01,$F6,$50,$00,$76,$90,$00  ; 419B "UR....G.}..P.v.."
        .byte $56,$90,$00,$BC,$00,$01,$BF,$00,$01,$E4,$80,$01,$C0,$DE,$80,$04  ; 41AB "V..............."
        .byte $A7,$6A,$AA,$AF,$C2,$80,$04,$02,$19,$34,$D2,$C6,$80,$1B,$17,$FD  ; 41BB ".j.......4......"
        .byte $02,$69,$F6,$42,$A5,$F0,$02,$51,$FD,$02,$01,$55,$52,$07,$F7,$F6  ; 41CB ".i.B...Q...UR..."
        .byte $1F,$55,$F6,$1D,$40,$55,$1A,$40,$69,$CF,$50,$BF,$80,$01,$C0,$09  ; 41DB ".U..@U.@i.P....."
        .byte $83,$00,$01,$08,$34,$D3,$04,$00,$1F,$01,$01,$0F,$8D,$80,$02,$06  ; 41EB "....4..........."
        .byte $1D,$64,$54,$75,$D0,$00,$C2,$03,$06,$00,$55,$54,$00,$69,$68,$C1  ; 41FB ".dTu......UT.ih."
        .byte $83,$BF,$03,$01,$BF,$03,$01,$C8,$EA,$C7,$7D,$01,$3F,$9E,$FF,$01  ; 420B "..........}.?..."
        .byte $40,$00,$00,$04,$51,$40,$19,$A6,$90,$1A,$AA,$A4,$1A,$AA,$A9,$D9  ; 421B "@...Q@.........."
        .byte $A6,$A4,$F0,$01,$A4,$C7,$1C,$64,$87,$1C,$50,$84,$00,$10,$80,$40  ; 422B ".......d..P....@"
        .byte $40,$80,$7F,$D0,$81,$9F,$64,$80,$0F,$64,$81,$9F,$64,$86,$95,$A9  ; 423B "@.....d..d..d..."
        .byte $99,$74,$69,$87,$5D,$15,$87,$5D,$00,$87,$5D,$00,$95,$55,$00,$69  ; 424B ".ti.]..]..]..U.i"
        .byte $69,$E3,$80,$FF,$80,$19,$69,$80,$5F,$69,$80,$55,$54,$80,$7F,$40  ; 425B "i.....i._i.UT..@"
        .byte $81,$DF,$40,$87,$D7,$40,$85,$47,$40,$86,$41,$50,$40,$06,$90,$E2  ; 426B "..@..@.G@.AP@..."
        .byte $80,$01,$3F,$FB,$80,$1C,$65,$80,$0F,$6A,$81,$7D,$A9,$85,$55,$54  ; 427B "..?...e..j.}..UT"
        .byte $87,$FF,$D0,$87,$D1,$F4,$9F,$40,$7D,$9D,$00,$05,$95,$00,$06,$69  ; 428B ".......@}......i"
        .byte $00,$06,$DE,$80,$BF,$00,$01,$BF,$00,$01,$01,$03,$DE,$80,$04,$DA  ; 429B "................"
        .byte $AA,$A4,$FA,$C2,$80,$04,$80,$01,$A4,$87,$CA,$80,$19,$D4,$81,$9F  ; 42AB "................"
        .byte $69,$80,$0F,$5A,$80,$7F,$45,$85,$55,$40,$9F,$DF,$D0,$9F,$55,$F4  ; 42BB "i..Z..E.U@....U."
        .byte $55,$01,$74,$69,$01,$A4,$CE,$4F,$BF,$80,$01,$01,$19,$84,$00,$01  ; 42CB "U.ti...O........"
        .byte $08,$64,$C7,$1C,$50,$F4,$00,$10,$F0,$8E,$80,$02,$10,$19,$74,$69  ; 42DB ".d..P.........ti"
        .byte $07,$5D,$15,$07,$5D,$00,$07,$5D,$00,$15,$55,$00,$29,$82,$05,$04  ; 42EB ".]..]..]..U.)..."
        .byte $B9,$03,$01,$BF,$03,$01,$00,$01,$00,$CB,$01,$06,$00,$3F,$C0,$00  ; 42FB ".............?.."
        .byte $C3,$00,$C0,$03,$C1,$09,$01,$3F,$C5,$15,$03,$0F,$FC,$00,$D5,$01  ; 430B ".......?........"
        .byte $32,$01,$50,$00,$06,$95,$00,$1A,$AA,$94,$1A,$AA,$A9,$1A,$55,$67  ; 431B "2.P...........Ug"
        .byte $19,$40,$1F,$19,$34,$D3,$19,$34,$D2,$1A,$40,$16,$05,$40,$52,$07  ; 432B ".@..4..4..@..@R."
        .byte $AD,$02,$1A,$FA,$42,$1A,$A0,$02,$19,$A9,$82,$1A,$FA,$42,$15,$55  ; 433B "....B........B.U"
        .byte $42,$07,$5D,$C3,$03,$08,$42,$05,$55,$52,$06,$96,$91,$00,$E3,$80  ; 434B "B.]...B.UR......"
        .byte $01,$F0,$FD,$80,$18,$05,$A9,$02,$06,$BE,$42,$01,$55,$02,$01,$F5  ; 435B "..........B.U..."
        .byte $02,$01,$DF,$42,$01,$D1,$52,$05,$41,$92,$06,$90,$01,$E0,$80,$BF  ; 436B "...B..R.A......."
        .byte $00,$01,$1B,$66,$A0,$02,$51,$A9,$42,$06,$BE,$42,$15,$55,$52,$1F  ; 437B "...f..Q.B..B.UR."
        .byte $47,$D2,$7D,$01,$F6,$50,$00,$76,$90,$00,$56,$90,$00,$69,$E0,$80  ; 438B "G.}..P.v..V..i.."
        .byte $BF,$00,$01,$BF,$00,$01,$01,$C0,$DE,$80,$04,$97,$1A,$AA,$AB,$C2  ; 439B "................"
        .byte $80,$01,$12,$C0,$7D,$C6,$80,$04,$17,$AD,$02,$69,$81,$00,$01,$03  ; 43AB "....}......i...."
        .byte $32,$16,$AA,$81,$F1,$01,$0C,$07,$D7,$F6,$1F,$45,$76,$1D,$40,$55  ; 43BB "2..........Ev.@U"
        .byte $1A,$40,$69,$D0,$50,$BF,$80,$01,$01,$64,$83,$00,$01,$C0,$03,$06  ; 43CB ".@i.P....d......"
        .byte $1A,$40,$1F,$05,$40,$5F,$8E,$80,$02,$03,$40,$07,$5D,$C4,$03,$06  ; 43DB ".@..@_....@.]..."
        .byte $05,$55,$50,$06,$96,$90,$C9,$83,$BF,$03,$01,$BF,$03,$01,$01,$03  ; 43EB ".UP............."
        .byte $C0,$EA,$C1,$7D,$C2,$09,$C5,$F6,$03,$3F,$F0,$00,$D7,$01,$32,$05  ; 43FB "...}.....?....2."
        .byte $40,$00,$56,$90,$16,$AA,$A4,$6A,$AA,$A4,$D9,$55,$A4,$F4,$01,$64  ; 440B "@.V....j...U...d"
        .byte $C7,$1C,$64,$87,$1C,$64,$94,$01,$A4,$85,$01,$50,$80,$7A,$D0,$81  ; 441B "..d..d.....P.z.."
        .byte $AF,$A4,$80,$0A,$A4,$82,$6A,$64,$81,$AF,$A4,$81,$55,$54,$81,$75  ; 442B "......jd....UT.u"
        .byte $D0,$C3,$03,$06,$85,$55,$50,$46,$96,$90,$DB,$80,$C5,$FC,$FE,$80  ; 443B ".....UPF........"
        .byte $18,$A4,$80,$6A,$50,$81,$BE,$90,$80,$55,$40,$80,$5F,$40,$81,$F7  ; 444B "...jP....U@._@.."
        .byte $40,$85,$47,$40,$86,$41,$50,$40,$06,$E3,$80,$BF,$00,$01,$19,$99  ; 445B "@.G@.AP@........"
        .byte $81,$6A,$45,$81,$BE,$90,$85,$55,$54,$87,$D1,$F4,$9F,$40,$7D,$9D  ; 446B ".jE....UT....@}."
        .byte $00,$05,$95,$00,$06,$69,$00,$06,$D7,$80,$BF,$00,$01,$BF,$00,$01  ; 447B ".....i.........."
        .byte $C5,$15,$DE,$80,$04,$D6,$AA,$A4,$EA,$C2,$80,$02,$84,$01,$C0,$7D  ; 448B "...............}"
        .byte $C9,$80,$19,$D4,$81,$AF,$69,$8C,$0A,$99,$81,$AA,$94,$85,$55,$50  ; 449B "......i.......UP"
        .byte $9F,$D7,$D0,$9D,$51,$F4,$55,$01,$74,$69,$01,$A4,$CE,$4E,$BF,$80  ; 44AB "....Q.U.ti...N.."
        .byte $01,$01,$19,$84,$00,$01,$C1,$03,$04,$F4,$01,$A4,$F5,$8E,$80,$02  ; 44BB "................"
        .byte $06,$01,$55,$54,$01,$75,$D0,$C3,$03,$86,$80,$03,$B9,$03,$01,$BF  ; 44CB "..UT.u.........."
        .byte $03,$01,$00,$01,$00,$C9,$01,$08,$C3,$00,$03,$FF,$F0,$03,$0C,$30  ; 44DB "...............0"
        .byte $C1,$03,$04,$FF,$C0,$00,$FC,$C5,$18,$01,$03,$C0,$0A,$D4,$01,$40  ; 44EB "...............@"
        .byte $00,$41,$40,$05,$55,$54,$15,$55,$50,$55,$55,$54,$15,$14,$53,$14  ; 44FB ".A@.UT.UPUUT..S."
        .byte $00,$0F,$14,$D3,$43,$04,$D3,$42,$04,$00,$12,$01,$01,$02,$07,$FD  ; 450B "....C..B........"
        .byte $02,$19,$F9,$82,$19,$A8,$02,$19,$AA,$92,$6A,$55,$52,$6A,$6A,$92  ; 451B "..........jURjj."
        .byte $69,$19,$66,$54,$19,$66,$00,$19,$66,$00,$54,$56,$00,$7D,$7D,$00  ; 452B "i.fT.f..f.TV.}}."
        .byte $E3,$80,$01,$F0,$FA,$80,$1B,$6A,$98,$02,$6A,$AA,$42,$15,$55,$42  ; 453B ".......j..j.B.UB"
        .byte $01,$AA,$42,$01,$A6,$42,$01,$96,$92,$01,$91,$52,$05,$41,$D2,$07  ; 454B "..B..B.....R.A.."
        .byte $D0,$01,$DA,$80,$C7,$F6,$F7,$80,$1E,$02,$59,$F9,$82,$AA,$6A,$02  ; 455B "..........Y...j."
        .byte $6A,$AA,$92,$15,$55,$52,$06,$AA,$92,$1A,$46,$92,$69,$01,$A6,$50  ; 456B "j...UR....F.i..P"
        .byte $00,$66,$D0,$00,$56,$D0,$00,$A5,$00,$01,$DB,$80,$BF,$00,$01,$FF  ; 457B ".f..V..........."
        .byte $80,$04,$53,$55,$55,$5F,$C2,$80,$02,$02,$14,$C0,$7D,$C5,$80,$1B  ; 458B "..SUU_......}..."
        .byte $1F,$FD,$02,$66,$F9,$82,$A9,$A8,$02,$A6,$AA,$42,$45,$55,$52,$06  ; 459B "...f.......BEUR."
        .byte $A6,$A6,$1A,$55,$A6,$19,$50,$55,$1F,$40,$7D,$D0,$4C,$BF,$80,$02  ; 45AB "...U..PU.@}.L..."
        .byte $01,$50,$84,$00,$01,$08,$D3,$43,$04,$00,$1F,$01,$01,$0F,$8E,$80  ; 45BB ".P.....C........"
        .byte $02,$10,$90,$69,$19,$64,$54,$19,$64,$00,$19,$64,$00,$54,$54,$00  ; 45CB "...i.dT.d..d.TT."
        .byte $7D,$7C,$C0,$83,$B5,$03,$01,$BF,$03,$01,$CF,$7D,$06,$00,$0F,$FF  ; 45DB "}|.........}...."
        .byte $C0,$0C,$30,$C1,$03,$C1,$7D,$01,$3F,$C4,$17,$02,$3F,$C0,$D7,$7C  ; 45EB "..0...}.?...?..|"
        .byte $03,$01,$41,$00,$C0,$FD,$C2,$80,$30,$55,$C5,$14,$54,$F0,$00,$14  ; 45FB "..A.....0U..T..."
        .byte $C1,$C7,$14,$81,$C7,$10,$84,$00,$10,$80,$40,$40,$80,$7F,$D0,$82  ; 460B "..........@@...."
        .byte $6F,$64,$80,$2A,$64,$86,$AA,$64,$85,$55,$A9,$86,$A9,$A9,$99,$64  ; 461B "od.*d..d.U.....d"
        .byte $69,$99,$64,$15,$99,$64,$00,$95,$15,$80,$7F,$03,$E3,$80,$01,$0F  ; 462B "i.d..d.........."
        .byte $FD,$80,$1A,$26,$A9,$81,$AA,$A9,$81,$55,$54,$81,$AA,$40,$81,$9A  ; 463B "...&.....UT..@.."
        .byte $40,$86,$96,$40,$85,$46,$40,$87,$41,$50,$40,$07,$D0,$E3,$80,$01  ; 464B "@..@.F@.AP@....."
        .byte $00,$F9,$80,$1E,$6F,$65,$80,$A9,$AA,$86,$AA,$A9,$85,$55,$54,$86  ; 465B "....oe.......UT."
        .byte $AA,$90,$86,$91,$A4,$9A,$40,$69,$99,$00,$05,$95,$00,$07,$7D,$00  ; 466B "......@i......}."
        .byte $07,$00,$BF,$00,$01,$BF,$00,$01,$FF,$80,$04,$C5,$55,$54,$F5,$C2  ; 467B "............UT.."
        .byte $80,$02,$80,$00,$C0,$7D,$C9,$80,$19,$F4,$82,$6F,$99,$80,$2A,$6A  ; 468B ".....}.....o..*j"
        .byte $81,$AA,$9A,$85,$55,$51,$9A,$9A,$90,$9A,$55,$A4,$55,$05,$64,$7D  ; 469B "....UQ....U.U.d}"
        .byte $01,$F4,$CE,$4D,$BF,$80,$02,$01,$05,$84,$00,$01,$08,$14,$C1,$C7  ; 46AB "...M............"
        .byte $10,$F4,$00,$10,$F0,$8E,$80,$02,$10,$06,$A9,$A9,$19,$64,$69,$19  ; 46BB ".............di."
        .byte $64,$15,$19,$64,$00,$15,$15,$00,$3D,$81,$05,$04,$BA,$83,$02,$BF  ; 46CB "d..d....=......."
        .byte $03,$01,$00,$01,$00,$CD,$01,$04,$3C,$03,$0C,$30,$C1,$03,$04,$FF  ; 46DB "........<..0...."
        .byte $C0,$00,$FC,$C5,$14,$03,$0F,$F0,$00,$D5,$01,$40,$01,$14,$40,$05  ; 46EB "...........@..@."
        .byte $55,$50,$15,$55,$54,$3D,$55,$5C,$1E,$BE,$B7,$17,$D7,$C3,$14,$D3  ; 46FB "UP.UT=U\........"
        .byte $43,$04,$D3,$42,$04,$00,$12,$01,$01,$02,$07,$FD,$02,$1E,$9E,$42  ; 470B "C..B...........B"
        .byte $1E,$A0,$02,$1E,$9E,$42,$15,$55,$42,$06,$AA,$92,$06,$96,$92,$06  ; 471B ".....B.UB......."
        .byte $55,$92,$07,$41,$D2,$05,$51,$56,$07,$D1,$F5,$00,$E2,$80,$FF,$80  ; 472B "U..A..QV........"
        .byte $18,$06,$9E,$42,$05,$55,$42,$01,$AA,$42,$01,$A6,$42,$01,$96,$92  ; 473B "...B.UB..B..B..."
        .byte $01,$D1,$D2,$05,$41,$52,$07,$D0,$01,$E2,$80,$03,$30,$0F,$FC,$FA  ; 474B "....AR......0..."
        .byte $80,$1B,$4E,$A0,$02,$51,$A7,$42,$05,$55,$52,$06,$AA,$92,$1A,$56  ; 475B "..N..Q.B.UR....V"
        .byte $92,$69,$41,$E6,$74,$00,$76,$50,$00,$56,$D0,$00,$7D,$C0,$80,$BF  ; 476B ".iA.t.vP.V..}..."
        .byte $00,$01,$BF,$00,$01,$FF,$80,$04,$57,$3D,$55,$5F,$C2,$80,$02,$C2  ; 477B "........W=U_...."
        .byte $14,$C0,$7D,$C5,$80,$04,$17,$FD,$02,$7E,$C7,$80,$0C,$52,$06,$A6  ; 478B "..}......~...R.."
        .byte $A6,$1A,$55,$A6,$1D,$40,$75,$1F,$40,$C4,$FA,$E3,$80,$A6,$80,$01  ; 479B "..U..@u.@......."
        .byte $01,$B4,$84,$00,$01,$08,$D3,$43,$04,$00,$1F,$01,$01,$0F,$8E,$80  ; 47AB ".......C........"
        .byte $02,$10,$90,$06,$96,$90,$06,$55,$90,$07,$41,$D0,$05,$51,$54,$07  ; 47BB ".......U..A..QT."
        .byte $D1,$F4,$C9,$83,$BF,$03,$01,$BF,$03,$01,$06,$3C,$00,$00,$0C,$30  ; 47CB "...........<...0"
        .byte $C0,$C0,$03,$C1,$7D,$01,$3F,$C7,$7C,$9F,$00,$01,$36,$35,$55,$7C  ; 47DB "....}.?.|...65U|"
        .byte $DE,$BE,$B4,$C3,$D7,$D4,$C1,$C7,$14,$81,$C7,$10,$84,$00,$10,$80  ; 47EB "................"
        .byte $40,$40,$80,$7F,$D0,$81,$B6,$B4,$80,$0A,$B4,$81,$B6,$B4,$81,$55  ; 47FB "@@.............U"
        .byte $54,$86,$AA,$90,$86,$96,$90,$86,$55,$90,$87,$41,$D0,$95,$45,$50  ; 480B "T.......U..A..EP"
        .byte $5F,$47,$D0,$E4,$80,$FF,$80,$16,$B6,$90,$81,$55,$50,$81,$AA,$40  ; 481B "_G.........UP..@"
        .byte $81,$9A,$40,$86,$96,$40,$87,$47,$40,$85,$41,$50,$40,$07,$E3,$80  ; 482B "..@..@.G@.AP@..."
        .byte $03,$3F,$F0,$0C,$FC,$80,$1A,$B1,$81,$DA,$45,$85,$55,$50,$86,$AA  ; 483B ".?........E.UP.."
        .byte $90,$86,$95,$A4,$9B,$41,$69,$9D,$00,$1D,$95,$00,$05,$7D,$00,$07  ; 484B ".....Ai......}.."
        .byte $00,$BF,$00,$01,$BF,$00,$01,$FF,$80,$04,$D5,$55,$54,$F5,$C2,$80  ; 485B "...........UT..."
        .byte $04,$83,$D7,$D4,$81,$CA,$80,$04,$D4,$81,$B6,$BD,$C3,$80,$80,$00  ; 486B "................"
        .byte $01,$0C,$9A,$9A,$90,$9A,$55,$A4,$5D,$01,$74,$7D,$01,$F4,$C3,$4F  ; 487B "......U.].t}...O"
        .byte $A3,$80,$01,$A4,$00,$01,$01,$1E,$84,$00,$01,$08,$14,$C1,$C7,$10  ; 488B "................"
        .byte $F4,$00,$10,$F0,$8E,$80,$02,$89,$80,$03,$06,$15,$45,$50,$1F,$47  ; 489B "............EP.G"
        .byte $D0,$BC,$03,$03,$BF,$03,$01,$00,$01,$00,$CA,$01,$10,$01,$01,$00  ; 48AB "................"
        .byte $00,$05,$15,$5F,$7F,$FF,$FF,$00,$00,$50,$54,$F5,$FD,$C1,$08,$C3  ; 48BB "..._.....PT....."
        .byte $12,$C0,$08,$C2,$12,$C3,$28,$02,$40,$40,$C2,$2D,$01,$07,$C1,$01  ; 48CB "......(.@@.-...."
        .byte $01,$1F,$C0,$2F,$C7,$01,$03,$D0,$D0,$F4,$C0,$37,$C0,$38,$C1,$25  ; 48DB ".../.......7.8.%"
        .byte $04,$D0,$D0,$D0,$1F,$C0,$01,$C1,$26,$04,$FF,$FF,$FC,$FC,$C3,$22  ; 48EB "........&......""
        .byte $20,$FC,$3C,$03,$03,$FF,$FF,$F4,$F4,$F4,$F4,$D0,$D0,$D0,$D0,$3F  ; 48FB " .<............?"
        .byte $F5,$D5,$D6,$D9,$DA,$D5,$D6,$FC,$5F,$57,$97,$57,$A7,$67,$97,$55  ; 490B "........_W.W.g.U"
        .byte $6A,$C1,$01,$0C,$6A,$69,$55,$BD,$BD,$99,$99,$69,$69,$A9,$07,$01  ; 491B "j...jiU....ii..."
        .byte $C0,$94,$C0,$01,$C0,$39,$02,$55,$55,$C0,$08,$02,$D0,$40,$C0,$7C  ; 492B ".....9.UU....@.|"
        .byte $C0,$01,$C1,$34,$04,$D5,$F5,$FF,$3F,$C1,$34,$18,$57,$5F,$FF,$FC  ; 493B "...4....?.4.W_.."
        .byte $69,$65,$6A,$55,$AA,$95,$95,$AA,$A9,$59,$A9,$55,$AA,$56,$56,$AA  ; 494B "iejU.....Y.U.VV."
        .byte $03,$03,$02,$03,$C1,$01,$01,$C0,$C4,$01,$C1,$34,$03,$03,$0F,$3F  ; 495B "...........4...?"
        .byte $C0,$98,$01,$0F,$C2,$86,$C2,$52,$C3,$A8,$01,$F0,$C1,$99,$C3,$D8  ; 496B ".......R........"
        .byte $04,$C0,$F0,$FF,$FF,$C0,$3F,$03,$6A,$AA,$AA,$C1,$08,$04,$95,$A9  ; 497B "......?.j......."
        .byte $AA,$AA,$C3,$18,$02,$0F,$F5,$C2,$3F,$01,$F5,$C1,$83,$04,$3D,$D5  ; 498B "........?.....=."
        .byte $55,$55,$C1,$08,$02,$7C,$57,$C1,$08,$C2,$35,$01,$5F,$C2,$08,$C1  ; 499B "UU...|W...5._..."
        .byte $4B,$0D,$5F,$03,$03,$0F,$0F,$0F,$0E,$0F,$0F,$C0,$C0,$B0,$F0,$C1  ; 49AB "K._............."
        .byte $01,$02,$00,$03,$C2,$12,$0A,$0F,$F0,$FC,$FC,$FC,$FB,$EE,$FB,$EE  ; 49BB "................"
        .byte $00,$C4,$51,$C4,$57,$C0,$38,$02,$03,$3D,$C0,$57,$02,$55,$03,$C0  ; 49CB "..Q.W.8..=.W.U.."
        .byte $57,$C1,$01,$C0,$06,$CE,$01,$04,$6A,$6F,$6F,$6F,$C0,$08,$06,$55  ; 49DB "W.......jooo...U"
        .byte $A9,$F9,$F9,$F9,$57,$C4,$14,$01,$C0,$C0,$7F,$C3,$80,$02,$C0,$7C  ; 49EB "....W..........|"
        .byte $C0,$7F,$C3,$80,$C0,$89,$C4,$60,$02,$F0,$0B,$C0,$74,$01,$3F,$C0  ; 49FB ".......`....t.?."
        .byte $01,$08,$F0,$F0,$E0,$F0,$FC,$B8,$FC,$F8,$C0,$FE,$C1,$10,$01,$FF  ; 4A0B "................"
        .byte $C0,$FE,$C9,$01,$01,$EF,$C4,$08,$01,$FE,$C1,$9C,$04,$BB,$EF,$BB  ; 4A1B "................"
        .byte $EF,$C1,$D0,$C1,$AC,$04,$3F,$D5,$F5,$DF,$C1,$01,$04,$FC,$57,$5F  ; 4A2B "......?.......W_"
        .byte $FB,$C1,$01,$01,$00,$C4,$A1,$C4,$A7,$03,$55,$6F,$6A,$C3,$08,$02  ; 4A3B "..........Uoj..."
        .byte $F9,$A9,$C3,$08,$C0,$8F,$C3,$90,$C4,$99,$10,$3E,$3F,$3F,$3B,$3F  ; 4A4B "...........>??;?"
        .byte $3F,$2F,$FF,$FC,$F8,$F8,$F8,$FC,$E8,$FC,$FB,$C2,$66,$C1,$81,$01  ; 4A5B "?/..........f..."
        .byte $FF,$C0,$68,$C0,$6E,$08,$BF,$EF,$BB,$EE,$BB,$EE,$BF,$FF,$C1,$76  ; 4A6B "..h.n..........v"
        .byte $01,$BF,$C0,$1B,$C0,$04,$C5,$8A,$C0,$02,$02,$F8,$EC,$C2,$7D,$03  ; 4A7B "..............}."
        .byte $FA,$EA,$3F,$C2,$7D,$02,$AF,$AB,$83,$3C,$02,$0E,$7F,$7F,$7F,$FF  ; 4A8B "..?.}....<......"
        .byte $55,$5A,$5A,$5A,$5A,$55,$AA,$FF,$55,$95,$C0,$01,$C0,$08,$03,$BF  ; 4A9B "UZZZZU..U......."
        .byte $FF,$FE,$C0,$54,$03,$FF,$BE,$FA,$C0,$37,$C0,$04,$02,$0F,$03,$83  ; 4AAB "...T.....7......"
        .byte $01,$01,$C0,$48,$01,$0E,$C2,$08,$C0,$66,$01,$FF,$C0,$14,$C1,$66  ; 4ABB "...H.....f.....f"
        .byte $01,$AA,$C0,$01,$C0,$47,$C2,$08,$C0,$20,$01,$C2,$C3,$28,$02,$BB  ; 4ACB ".....G... ...(.."
        .byte $EC,$C1,$08,$03,$B8,$E0,$80,$C2,$38,$C1,$1F,$C0,$BF,$03,$AA,$FF  ; 4ADB "........8......."
        .byte $57,$C2,$68,$C1,$28,$01,$9E,$C1,$68,$80,$2A,$01,$C2,$6B,$04,$EE  ; 4AEB "W.h.(...h.*..k.."
        .byte $FA,$FE,$BB,$C1,$68,$03,$9A,$9A,$A6,$C2,$01,$01,$F7,$C4,$01,$01  ; 4AFB "....h..........."
        .byte $DE,$C4,$01,$C0,$3F,$01,$56,$C0,$01,$01,$AA,$C1,$47,$C1,$48,$C0  ; 4B0B "....?.V.....G.H."
        .byte $9B,$C1,$3B,$08,$BF,$FA,$FA,$FE,$EB,$FE,$FA,$BE,$C0,$38,$C0,$01  ; 4B1B "..;..........8.."
        .byte $C0,$3C,$84,$C7,$01,$C0,$2D,$C1,$01,$02,$57,$AB,$C3,$0F,$02,$FF  ; 4B2B ".<....-...W....."
        .byte $FF,$C3,$10,$02,$FF,$FF,$C3,$10,$02,$D7,$EB,$C3,$10,$02,$D7,$EB  ; 4B3B "................"
        .byte $C3,$10,$02,$D5,$EA,$C0,$10,$C3,$60,$C2,$01,$04,$D5,$AA,$FF,$FD  ; 4B4B "........`......."
        .byte $C1,$01,$C1,$A8,$01,$FF,$C2,$6B,$C1,$9C,$04,$FE,$FA,$EE,$FB,$C1  ; 4B5B ".......k........"
        .byte $9C,$C1,$6A,$01,$96,$C3,$01,$02,$AA,$FD,$C3,$28,$C4,$38,$01,$57  ; 4B6B "..j........(.8.W"
        .byte $C0,$08,$83,$39,$01,$02,$FE,$BA,$C0,$32,$04,$FA,$FA,$FB,$95,$C2  ; 4B7B "...9.....2......"
        .byte $01,$06,$95,$AA,$2A,$95,$9D,$BF,$C1,$01,$04,$A8,$56,$76,$FE,$C1  ; 4B8B "....*.......Vv.."
        .byte $01,$0D,$7D,$7D,$7D,$55,$AA,$7D,$7D,$7D,$9F,$9F,$9F,$55,$AA,$C0  ; 4B9B "..}}}U.}}}...U.."
        .byte $05,$C0,$CE,$C2,$3B,$19,$FE,$EA,$FE,$FB,$BE,$FA,$FE,$FB,$BF,$9F  ; 4BAB "....;..........."
        .byte $9F,$97,$97,$95,$95,$2A,$FE,$F6,$F6,$D6,$D6,$56,$56,$A8,$FF,$C4  ; 4BBB ".....*.....VV..."
        .byte $F1,$C1,$88,$81,$2C,$01,$02,$57,$57,$C5,$B0,$C3,$F0,$C4,$E2,$03  ; 4BCB "....,..WW......."
        .byte $AA,$D7,$D7,$C2,$10,$C0,$08,$C3,$10,$02,$D5,$D5,$C3,$10,$10,$55  ; 4BDB "...............U"
        .byte $7F,$6A,$6F,$6F,$6B,$6B,$6A,$55,$FD,$A9,$F9,$F9,$E9,$E9,$E9,$C1  ; 4BEB ".jookkjU........"
        .byte $B1,$01,$AA,$C0,$18,$C0,$AE,$82,$B8,$01,$C1,$58,$C1,$08,$0D,$6A  ; 4BFB "...........X...j"
        .byte $6A,$6B,$6B,$6F,$7F,$55,$AA,$E9,$A9,$A9,$E9,$F9,$C2,$D8,$06,$FB  ; 4C0B "jkko.U.........."
        .byte $BA,$AA,$A9,$A5,$A9,$C0,$7A,$01,$EE,$C0,$1D,$01,$6A,$C0,$85,$01  ; 4C1B "......z.....j..."
        .byte $AE,$C1,$28,$C0,$08,$0A,$EB,$AA,$AA,$9A,$AA,$AA,$96,$55,$96,$AA  ; 4C2B "..(..........U.."
        .byte $C4,$01,$C0,$0D,$82,$D8,$03,$04,$30,$30,$D3,$D3,$C1,$08,$04,$C0  ; 4C3B "........00......"
        .byte $C3,$4F,$4D,$C0,$52,$03,$5A,$6A,$AA,$80,$F1,$03,$C0,$45,$C1,$06  ; 4C4B ".OM.R.Zj.....E.."
        .byte $03,$A6,$95,$A6,$C4,$2E,$C0,$3E,$C2,$06,$C4,$10,$C3,$1C,$10,$AA  ; 4C5B ".......>........"
        .byte $D3,$D7,$D7,$DB,$DB,$69,$AA,$AA,$4D,$5D,$5D,$6D,$6D,$A6,$AA,$C0  ; 4C6B ".....i..M]]mm..."
        .byte $50,$F3,$01,$00,$0C,$00,$00,$02,$04,$06,$0C,$09,$0D,$09,$10,$12  ; 4C7B "P..............."
        .byte $00,$C0,$01,$06,$1B,$00,$1D,$1F,$21,$22,$C1,$01,$20,$00,$00  ; 4C8B "........!".. .."
str_4C9A:
        .text "/13568:"
        .byte 0
        .byte $3B,$3D,$09  ; 4CA2 ";=."
str_4CA5:
        .text "?AC="
        .byte 0
        .byte $56,$00,$00,$58,$5A,$5C,$5E,$60,$00  ; 4CAA "V..XZ\^`."
str_4CB3:
        .text "bbbb"
        .byte 0
        .byte $C2,$25,$C1,$0F,$C2,$05,$22,$63,$62,$62,$22,$C1,$C7,$69,$D3,$69  ; 4CB8 ".%...."cbb"..i.i"
        .byte $D3,$C7,$6C,$43,$C7,$CD,$CD,$69,$6F,$71,$73,$71,$71,$75,$C1,$69  ; 4CC8 "..lC...ioqsqqu.i"
        .byte $D3,$43,$43,$22,$22,$22,$CD,$77,$10,$C0,$0F,$40,$22,$43,$E0,$E8  ; 4CD8 ".CC""".w...@"C.."
        .byte $69,$F8,$69,$F8,$22,$22,$7F,$43,$E8,$F0,$E8,$F0,$69,$22,$22,$7C  ; 4CE8 "i.i."".C....i""|"
        .byte $E8,$81,$E0,$69,$6F,$22,$22,$F0,$82,$22,$22,$22,$7C,$E0,$22,$22  ; 4CF8 "...io"".."""|."""
        .byte $F8,$22,$22,$84,$84,$E2,$EA,$69,$FA,$69,$43,$43,$FA,$EA,$8A,$43  ; 4D08 ".""....i.iCC...C"
        .byte $EA,$F2,$43,$F2,$69,$43,$6F,$8D,$8F,$8D,$91,$E2,$C0,$30,$10,$22  ; 4D18 "..C.iCo......0.""
        .byte $43,$43,$F2,$92,$FA,$82,$84,$84,$99,$9B,$9D,$9F,$9D,$9F,$00,$FF  ; 4D28 "CC.............."
        .byte $01,$0A,$01,$03,$05,$00,$09,$09,$0E,$0F,$11,$13,$C1,$0E,$06,$1C  ; 4D38 "................"
        .byte $00,$1E,$20,$00,$23,$C1,$01,$1A,$00  ; 4D48 ".. .#...."
str_4D51:
        .text ".024379"
        .byte 0
        .byte $00,$3C,$3E,$09  ; 4D59 ".<>."
str_4D5D:
        .text "@BD>"
        .byte 0
        .byte $57,$00,$00,$59,$5B,$5D,$5F,$61,$82,$00,$01,$C3,$25,$C1,$0F,$C2  ; 4D62 "W..Y[]_a....%..."
        .byte $05,$22,$64,$62,$62,$23,$C4,$68,$D0,$68,$C4,$D6,$CA,$6D,$44,$6E  ; 4D72 "."dbb#.h.h...mDn"
        .byte $D0,$68,$D6,$70,$72,$72,$74,$72,$76,$68,$CA,$6E,$44,$44,$23,$23  ; 4D82 ".h.prrtrvh.nDD##"
        .byte $23,$6E,$78,$11,$C0,$0F,$10,$23,$44,$E4,$68,$F4,$68,$E4,$FC,$23  ; 4D92 "#nx....#D.h.h..#"
        .byte $23,$80,$44,$67,$F4,$EC,$68,$C0,$09,$40,$E4,$7C,$76,$68,$EC,$76  ; 4DA2 "#.Dg..h..@.|vh.v"
        .byte $23,$23,$67,$83,$23,$23,$23,$FC,$7C,$23,$23,$67,$23,$23,$85,$85  ; 4DB2 "##g.###.|##g##.."
        .byte $E6,$68,$F6,$68,$E6,$44,$44,$FE,$EE,$8B,$44,$7B,$F6,$44,$68,$FE  ; 4DC2 ".h.h.DD...D{.Dh."
        .byte $44,$8C,$8E,$8E,$90,$76,$68,$EE,$23,$23,$23,$44,$44,$7B,$93,$7B  ; 4DD2 "D....vh.###DD{.{"
        .byte $83,$85,$85,$9A,$9C,$9E,$A0,$9E,$A0,$00,$FF,$01,$43,$07,$09,$09  ; 4DE2 "............C..."
        .byte $0A,$14,$15,$15,$15,$17,$19,$00  ; 4DF2 "........"
str_4DFA:
        .text "%')*"
        .byte 0
        .byte $09,$09,$2D,$27,$29,$00,$09,$2D,$24,$45,$33,$33,$33,$48,$33,$33  ; 4DFF "..-')..-$E333H33"
        .byte $49,$28,$4B,$4D,$09,$4F,$51,$53,$55,$C0,$62,$D2,$C6,$65,$C0,$C6  ; 4E0F "I(KM.OQSU.b..e.."
        .byte $CC,$D2,$CC,$D2,$69,$CC,$69,$6A,$6A,$C0,$C6,$CC,$65,$CC,$D2,$C0  ; 4E1F "....i.ijj...e..."
        .byte $C6,$62,$C6,$C0,$06,$60,$62,$C6,$69,$D2,$C2,$C8,$69,$D4,$69,$D4  ; 4E2F ".b...`b.i...i.i."
        .byte $C8,$79,$53,$C8,$CE,$CE,$69,$76,$D4,$7C,$C8,$CE,$7C,$C2,$69,$D4  ; 4E3F ".yS...iv.|..|.i."
        .byte $53,$53,$C8,$79,$D4,$CE,$7D,$17,$7C,$C2,$C8,$C2,$53,$E1,$E9,$69  ; 4E4F "SS.y..}.|...S..i"
        .byte $F9,$69,$F9,$E1,$E9,$86,$53,$E9,$F1,$E9,$F1,$69,$76,$F9,$7C,$E9  ; 4E5F ".i....S....iv.|."
        .byte $7C,$E1,$69,$76,$69,$F1,$F1,$88,$69,$F9,$69,$7C,$E1,$F1,$E9,$F9  ; 4E6F "|.ivi...i.i|...."
        .byte $E9,$86,$84,$84,$E3,$94,$94,$94,$94,$53,$53,$FB,$EB,$95,$53,$EB  ; 4E7F ".........SS...S."
        .byte $F3,$53,$94,$94,$53,$76,$C1,$01,$11,$94,$94,$E3,$EB,$76,$53,$53  ; 4E8F ".S..Sv.......vSS"
        .byte $F3,$97,$FB,$88,$84,$84,$A1,$A3,$A5,$A7,$C0,$FD,$FF,$01,$04,$08  ; 4E9F "................"
        .byte $09,$09,$0B,$C0,$FF,$7F,$16,$18,$1A,$24,$26,$28,$00,$2B,$2C,$09  ; 4EAF ".........$&(.+,."
        .byte $09,$00,$28,$00,$00,$09,$00,$25,$46,$33,$33,$47,$33,$33,$33,$4A  ; 4EBF "..(....%F33G333J"
        .byte $29,$4C,$09,$4E,$50,$52,$54,$09,$C3,$62,$D5,$C9,$66,$C3,$67,$CF  ; 4ECF ")L.NPRT..b..f.g."
        .byte $D5,$CF,$68,$C3,$68,$D5,$6B,$6B,$C3,$C9,$CF,$66,$CF,$67,$C3,$C9  ; 4EDF "..h.h.kk...f.g.."
        .byte $62,$C9,$67,$D5,$C3,$62,$68,$CF,$D5,$C5,$68,$D1,$68,$C5,$D7,$CB  ; 4EEF "b.g..bh...h.h..."
        .byte $7A,$54,$7B,$D1,$68,$D7,$76,$D7,$C5,$7C,$D1,$6F,$68,$CB,$7B,$54  ; 4EFF "zT{.h.v..|.oh.{T"
        .byte $54,$CB,$7A,$D7,$7B,$7E,$18,$D7,$7C,$CB,$C5,$54,$E5,$68,$F5,$68  ; 4F0F "T.z.{~..|..T.h.h"
        .byte $E5,$FD,$E5,$ED,$87,$54,$6E,$F5,$ED,$68,$FD,$76,$FD,$E5,$7C,$6F  ; 4F1F ".....Tn..h.v..|o"
        .byte $68,$ED,$76,$ED,$68,$02,$6E,$89,$C0,$19,$30,$FD,$7C,$F5,$68,$6E  ; 4F2F "h.v.h.n...0.|.hn"
        .byte $6E,$87,$85,$85,$E7,$94,$94,$94,$94,$54,$54,$FF,$EF,$96,$54,$67  ; 4F3F "n........TT...Tg"
        .byte $F7,$54,$94,$94,$54,$6F,$6F,$6F,$6F,$6F,$94,$94,$E7,$EF,$6F,$54  ; 4F4F ".T..Tooooo....oT"
        .byte $54,$67,$98,$67,$89,$85,$85,$A2,$A4,$A6,$A8,$FF,$FD,$C0,$E9,$C5  ; 4F5F "Tg.g............"
        .byte $01,$01,$0F,$C2,$06,$06,$0D,$09,$0D,$0D,$0D,$09,$C6,$01,$C3,$14  ; 4F6F "................"
        .byte $C1,$01,$02,$0B,$0D,$C6,$0B,$CC,$1B,$C6,$15,$03,$05,$05,$09,$C0  ; 4F7F "................"
        .byte $02,$04,$05,$0D,$0B,$05,$C0,$0A,$C2,$01,$C1,$10,$02,$0B,$0B,$C1  ; 4F8F "................"
        .byte $08,$C3,$5F,$01,$0B,$C2,$23,$C0,$1D,$C0,$24,$C0,$25,$C3,$22,$C3  ; 4F9F ".._...#...$.%."."
        .byte $07,$01,$0A,$C2,$0D,$C2,$03,$02,$0F,$0F,$C2,$27,$02,$0B,$0B,$C3  ; 4FAF "...........'...."
        .byte $4C,$01,$0B,$C0,$0B,$C1,$4D,$C2,$29,$C0,$16,$06,$05,$0F,$05,$0A  ; 4FBF "L.....M.)......."
        .byte $0F,$0F,$C3,$87,$C7,$FF,$BF,$00,$01,$C2,$82,$C0,$CE,$C0,$FF,$B3  ; 4FCF "................"
        .byte $00,$01,$C2,$FF,$C1,$B4,$C1,$D5,$C3,$21,$C2,$C7,$C3,$5F,$C2,$BD  ; 4FDF ".........!..._.."
        .byte $C2,$23,$82,$00,$01,$C0,$07,$C2,$EF,$C5,$D8,$01,$0A,$C5,$09,$82  ; 4FEF ".#.............."
        .byte $00,$01,$83,$39,$01,$C3,$4C,$C1,$03,$C4,$4D,$82,$00,$01,$C0,$4B  ; 4FFF "...9..L...M....K"
        .byte $9A,$00,$01,$BF,$00,$02,$C2,$D9,$8E,$00,$01,$C1,$BA,$02,$0D,$05  ; 500F "................"
        .byte $C2,$01,$C3,$B7,$C3,$0F,$C2,$F4,$C2,$FB,$8A,$00,$02,$C1,$E9,$C4  ; 501F "................"
        .byte $C7,$C1,$27,$C0,$5F,$C0,$16,$84,$00,$02,$C2,$24,$C4,$25,$C5,$4C  ; 502F "..'._......$.%.L"
        .byte $01,$0A,$C1,$08,$C2,$5D,$03,$0D,$0F,$0F,$C1,$13,$87,$00,$02,$C0  ; 503F ".....].........."
        .byte $0B,$C1,$8A,$C2,$27,$86,$00,$02,$CD,$FE,$BF,$00,$01,$C6,$EC,$83  ; 504F "....'..........."
        .byte $08,$01,$93,$00,$01,$C6,$E7,$83,$00,$01,$C5,$E5,$C2,$0F,$8A,$00  ; 505F "................"
        .byte $02,$86,$E0,$01,$82,$00,$01,$C0,$5F,$C1,$12,$83,$00,$02,$C2,$24  ; 506F "........_......$"
        .byte $C7,$39,$C3,$4E,$01,$0A,$C2,$32,$C1,$0F,$87,$00,$01,$C2,$28,$8E  ; 507F ".9.N...2......(."
        .byte $00,$01,$C0,$AA,$8F,$00,$01,$FF,$01,$02,$04,$0A,$C6,$0B,$01,$02  ; 508F "................"
        .byte $C1,$01,$CC,$1F,$01,$05,$C4,$30,$CB,$25,$C2,$09,$C5,$11,$D3,$2B  ; 509F ".......0.%.....+"
        .byte $02,$05,$05,$C1,$28,$02,$01,$04,$C1,$22,$01,$05,$C5,$3B,$C0,$24  ; 50AF "....(...."...;.$"
        .byte $C3,$09,$C6,$11,$01,$06,$C0,$4E,$C1,$09,$C0,$03,$02,$0B,$0B,$C4  ; 50BF ".......N........"
        .byte $39,$C1,$4C,$C3,$03,$C7,$74,$C0,$16,$0B,$09,$00,$06,$0B,$0B,$01  ; 50CF "9.L...t........."
        .byte $01,$01,$03,$01,$03,$CE,$F7,$FF,$01,$FF,$01,$01,$4B,$CA,$0E,$02  ; 50DF "............K..."
        .byte $51,$5A,$C2,$07,$01,$4E,$C1,$05,$01,$54,$C6,$16,$01,$6E,$CD,$35  ; 50EF "QZ...N...T...n.5"
        .byte $01,$76,$C7,$0B,$02,$79,$73,$C2,$07,$0C,$99,$97,$00,$00,$00,$95  ; 50FF ".v...ys........."
        .byte $00,$00,$9D,$00,$00,$A4,$C7,$1D,$02,$A1,$AC,$C1,$16,$02,$A1,$9C  ; 510F "................"
        .byte $C7,$A7,$FF,$01,$32,$2A,$4B,$6E,$95,$B8,$BC,$00,$00,$00,$19,$2B  ; 511F "....2*Kn.......+"
        .byte $4C,$6F,$96,$B9,$BC,$01,$05,$00,$1A,$2B,$4D,$70,$97,$B8,$BC,$02  ; 512F "Lo.......+Mp...."
        .byte $06,$00,$1B,$2B,$4E,$71,$98,$B9,$BC,$03,$06,$0B,$1C,$2B,$4F,$72  ; 513F "...+Nq.......+Or"
        .byte $99,$B8,$BC,$02,$07,$0C,$1D,$C3,$28,$04,$04,$08,$0D,$1E,$C1,$28  ; 514F "........(......("
        .byte $C1,$3C,$02,$0E,$1F,$C2,$28,$C1,$46,$01,$20,$C0,$28,$01,$9A,$C2  ; 515F ".<....(.F. .(..."
        .byte $50,$01,$21,$C1,$28,$C2,$14,$01,$22,$C0,$28,$01,$9B,$C0,$14,$C0  ; 516F "P.!.(...".(....."
        .byte $01,$04,$2C,$50,$73,$9C,$C0,$14,$C2,$78,$02,$74,$95,$C3,$14,$04  ; 517F "..,Ps....x.t...."
        .byte $2D,$51,$75,$9D,$C1,$14,$06,$0F,$23,$2E,$52,$76,$9E,$CB,$28,$06  ; 518F "-Qu.....#.Rv..(."
        .byte $10,$24,$2F,$53,$77,$9F,$C1,$14,$06,$11,$25,$30,$54,$78,$A0,$C1  ; 519F ".$/Sw.....%0Tx.."
        .byte $14,$06,$12,$26,$31,$55,$79,$A1,$C1,$14,$03,$13,$27,$32,$C0,$28  ; 51AF "...&1Uy.....'2.("
        .byte $C1,$B4,$C3,$C8,$C1,$A0,$C1,$50,$02,$7A,$9D,$C1,$A0,$03,$00,$00  ; 51BF ".......P.z......"
        .byte $33,$C0,$28,$C3,$50,$01,$34,$C5,$A0,$02,$00,$35,$C0,$C8,$C5,$78  ; 51CF "3.(.P.4....5...x"
        .byte $02,$7A,$A2,$C3,$14,$04,$36,$56,$7B,$A3,$C3,$14,$06,$37,$57,$7C  ; 51DF ".z....6V{....7W|"
        .byte $A5,$00,$BD,$85,$18,$01,$C0,$0A,$C4,$A0,$C3,$0A,$04,$38,$58,$7D  ; 51EF ".............8X}"
        .byte $A6,$C0,$28,$C1,$0A,$04,$59,$7E,$A7,$B9,$C3,$0A,$04,$5A,$7F,$A8  ; 51FF "..(...Y~.....Z.."
        .byte $B8,$C0,$82,$C0,$0A,$04,$5B,$80,$A9,$B9,$81,$36,$01,$10,$00,$38  ; 520F "......[....6...8"
        .byte $5C,$79,$A7,$B8,$BC,$03,$06,$00,$28,$39,$5D,$81,$AA,$B9,$C1,$96  ; 521F "\y......(9]....."
        .byte $02,$28,$3A,$C1,$A0,$C1,$96,$02,$28,$3B,$C0,$A0,$C1,$3C,$C3,$A0  ; 522F ".(:.....(;...<.."
        .byte $C8,$F0,$83,$86,$01,$03,$5E,$82,$AB,$C1,$14,$06,$00,$1A,$2B,$5F  ; 523F "......^.......+_"
        .byte $83,$AC,$C1,$14,$80,$86,$01,$C4,$A0,$06,$0B,$1C,$2B,$57,$7C,$A4  ; 524F "............+W|."
        .byte $C1,$14,$02,$0C,$1D,$C5,$28,$02,$14,$1E,$C4,$28,$03,$09,$15,$1F  ; 525F "......(....(...."
        .byte $C5,$28,$02,$16,$20,$C2,$28,$82,$86,$01,$C6,$50,$01,$22,$C5,$50  ; 526F ".(.. .(....P.".P"
        .byte $80,$D5,$0A,$C4,$78,$03,$0F,$23,$3D,$80,$72,$01,$C3,$14,$C0,$A0  ; 527F "....x..#=.r....."
        .byte $02,$67,$BA,$85,$18,$01,$C0,$0A,$81,$7C,$01,$03,$3E,$55,$67,$C2  ; 528F ".g.......|..>Ug."
        .byte $0A,$04,$11,$25,$3F,$60,$C3,$0A,$03,$12,$26,$40,$C0,$C8,$83,$7C  ; 529F "...%?`....&@...|"
        .byte $01,$01,$41,$C1,$C8,$C0,$FA,$C4,$C8,$C0,$E6,$C4,$C8,$C0,$E6,$87  ; 52AF "..A............."
        .byte $58,$02,$83,$90,$01,$87,$68,$01,$83,$4A,$01,$01,$37,$C0,$A0,$86  ; 52BF "X.....h..J..7..."
        .byte $68,$01,$01,$AD,$C3,$0A,$04,$2D,$61,$7A,$AE,$85,$68,$01,$02,$84  ; 52CF "h......-az..h..."
        .byte $A6,$C4,$0A,$03,$59,$73,$A7,$C4,$0A,$03,$62,$7F,$AF,$C1,$0A,$82  ; 52DF "....Ys....b....."
        .byte $68,$01,$C2,$0A,$82,$68,$01,$C5,$1E,$80,$68,$01,$8E,$B8,$01,$02  ; 52EF "h....h....h....."
        .byte $63,$7A,$80,$B8,$01,$C1,$E6,$04,$2E,$64,$76,$9E,$C3,$14,$04,$2C  ; 52FF "cz.......dv....,"
        .byte $65,$73,$9C,$C1,$0A,$02,$01,$05,$C5,$A0,$02,$02,$06,$C5,$A0,$02  ; 530F "es.............."
        .byte $03,$06,$C0,$C8,$01,$B0,$C2,$14,$01,$07,$85,$90,$01,$02,$04,$08  ; 531F "................"
        .byte $CB,$C8,$84,$A4,$01,$C0,$C8,$83,$A4,$01,$86,$68,$01,$01,$1B,$81  ; 532F "...........h...."
        .byte $68,$01,$84,$A4,$01,$03,$5F,$85,$AC,$84,$A4,$01,$02,$56,$86,$C0  ; 533F "h....._......V.."
        .byte $28,$04,$01,$05,$0D,$1E,$C3,$28,$04,$02,$07,$0E,$1F,$C3,$28,$08  ; 534F "(......(......(."
        .byte $04,$08,$00,$20,$42,$5F,$83,$B1,$C2,$3C,$02,$21,$42,$C5,$50,$02  ; 535F "... B_...<.!B.P."
        .byte $22,$42,$C2,$50,$89,$98,$03,$03,$10,$24,$43,$C4,$78,$06,$17,$25  ; 536F ""B.P.....$C.x..%"
        .byte $44,$66,$87,$B2,$C0,$14,$04,$0A,$17,$26,$45,$C4,$A0,$03,$18,$27  ; 537F "Df.......&E....'"
        .byte $46,$C1,$A0,$87,$B8,$01,$84,$48,$03,$01,$88,$C0,$0A,$84,$58,$02  ; 538F "F......H......X."
        .byte $C0,$0A,$88,$20,$03,$01,$06,$C2,$28,$01,$B3,$81,$D4,$03,$87,$B8  ; 539F "... ....(......."
        .byte $01,$84,$20,$03,$C0,$96,$83,$20,$03,$CC,$F0,$04,$00,$3C,$67,$67  ; 53AF ".. .... .....<gg"
        .byte $C3,$50,$02,$19,$42,$C5,$0A,$02,$1A,$42,$C1,$28,$C2,$FA,$81,$E8  ; 53BF ".P..B....B.(...."
        .byte $03,$01,$BB,$C3,$FA,$04,$4D,$89,$97,$BB,$C3,$FA,$03,$68,$8A,$98  ; 53CF "......M......h.."
        .byte $C1,$0A,$C0,$FA,$03,$4F,$8B,$99,$81,$04,$01,$C0,$FA,$C0,$28,$81  ; 53DF ".....O........(."
        .byte $0C,$03,$C0,$FA,$C1,$46,$C0,$6E,$C0,$FA,$C1,$50,$C3,$FA,$C9,$78  ; 53EF ".....F.n...P...x"
        .byte $96,$10,$04,$C5,$C8,$85,$26,$02,$C1,$14,$80,$66,$03,$81,$70,$03  ; 53FF "......&....f..p."
        .byte $C3,$0A,$03,$69,$8C,$A8,$81,$94,$02,$C0,$0A,$03,$6A,$8D,$A9,$C3  ; 540F "...i........j..."
        .byte $F0,$03,$38,$6B,$7A,$80,$26,$02,$C0,$F0,$84,$26,$02,$83,$A8,$02  ; 541F "..8kz.&....&...."
        .byte $01,$7E,$80,$08,$02,$C0,$F0,$81,$88,$04,$8A,$E8,$03,$85,$98,$03  ; 542F ".~.............."
        .byte $C0,$0A,$95,$38,$04,$88,$C0,$03,$01,$8E,$C2,$28,$C3,$50,$C1,$0A  ; 543F "...8.......(.P.."
        .byte $C5,$50,$C4,$28,$C8,$50,$81,$24,$04,$C5,$C8,$C0,$82,$C4,$C8,$C0  ; 544F ".P.(.P.$........"
        .byte $82,$83,$78,$05,$82,$4E,$02,$85,$50,$05,$84,$78,$05,$82,$54,$01  ; 545F "..x..N..P..x..T."
        .byte $82,$40,$01,$83,$54,$01,$02,$4C,$8F,$C2,$28,$89,$78,$05,$01,$42  ; 546F ".@..T..L..(.x..B"
        .byte $86,$78,$05,$82,$40,$01,$83,$4E,$02,$C4,$50,$03,$10,$29,$47,$C1  ; 547F ".x..@..N..P..)G."
        .byte $28,$84,$C0,$03,$02,$90,$B4,$83,$3C,$05,$02,$40,$6C,$86,$C0,$03  ; 548F "(.......<..@l..."
        .byte $01,$63,$8A,$88,$04,$86,$72,$01,$C2,$14,$01,$16,$85,$68,$01,$02  ; 549F ".c....r......h.."
        .byte $09,$16,$C2,$F0,$C1,$BE,$01,$16,$C1,$28,$81,$54,$01,$C3,$C8,$81  ; 54AF ".........(.T...."
        .byte $44,$02,$87,$78,$05,$84,$58,$02,$C0,$D2,$8A,$50,$05,$8A,$D0,$02  ; 54BF "D..x..X....P...."
        .byte $C3,$14,$01,$48,$C5,$F0,$02,$00,$49,$C0,$F0,$8E,$F0,$05,$03,$4B  ; 54CF "...H....I......K"
        .byte $74,$B5,$C3,$B4,$03,$30,$6D,$91,$92,$F0,$05,$C4,$50,$03,$53,$74  ; 54DF "t....0m.....P.St"
        .byte $95,$C5,$B4,$02,$92,$9E,$CA,$C8,$C0,$AB,$C4,$50,$C0,$97,$C4,$78  ; 54EF "...........P...x"
        .byte $C0,$97,$89,$B8,$01,$03,$93,$B6,$67,$C4,$78,$02,$94,$B7,$C1,$0A  ; 54FF "........g.x....."
        .byte $8A,$B0,$04,$8F,$A0,$05,$01,$19,$83,$68,$01,$C0,$59,$82,$F8,$02  ; 550F ".........h..Y..."
        .byte $83,$1C,$07,$81,$68,$01,$84,$1C,$07,$C0,$C8,$84,$1C,$07,$C0,$28  ; 551F "....h..........("
        .byte $84,$1C,$07,$84,$90,$01,$83,$F8,$02,$84,$1C,$07,$C5,$F0,$01,$21  ; 552F "...............!"
        .byte $C1,$28,$84,$1C,$07,$8B,$F8,$02,$86,$96,$05,$C3,$14,$01,$4A,$C6  ; 553F ".(............J."
        .byte $F0,$01,$3A,$D9,$A0,$C5,$F0,$EC,$01,$14,$13,$1D,$21,$2D,$39,$3B  ; 554F "..:.........!-9;"
        .byte $4A,$53,$59,$5C,$67,$6F,$76,$7C,$88,$91,$94,$97,$9D,$A4,$C8,$20  ; 555F "JSY\gov|....... "
        .byte $08,$00,$07,$04,$07,$07,$03,$07,$04,$C0,$04,$C2,$03,$C1,$05,$01  ; 556F "................"
        .byte $07,$C9,$41,$08,$00,$01,$02,$00,$09,$00,$03,$02,$C0,$07,$03,$01  ; 557F "..A............."
        .byte $00,$02,$C0,$0A,$80,$09,$0A,$C9,$1F,$0A,$C8,$0F,$09,$14,$0F,$0A  ; 558F "................"
        .byte $05,$0F,$06,$B2,$C0,$0E,$08,$00,$08,$09,$03,$00,$92,$B2,$DA,$C1  ; 559F "................"
        .byte $0B,$01,$0E,$85,$BF,$0A,$0C,$44,$0B,$7C,$0B,$30,$0C,$00,$08,$08  ; 55AF ".......D.|.0...."
        .byte $0D,$18,$00,$EF,$01,$00,$07,$AA,$AA,$AE,$EE,$EF,$EF,$FF,$C1,$01  ; 55BF "................"
        .byte $06,$FF,$BF,$BF,$FF,$FF,$AA,$C2,$01,$08,$EA,$FB,$EB,$FB,$EE,$EB  ; 55CF "................"
        .byte $AB,$AA,$C4,$10,$10,$AB,$AB,$BA,$BE,$BE,$FF,$FF,$FF,$FE,$FF,$FF  ; 55DF "................"
        .byte $AA,$AB,$BB,$BB,$BB,$C0,$29,$C0,$2D,$03,$AF,$AF,$AF,$C2,$20,$04  ; 55EF "......).-..... ."
        .byte $EA,$EA,$FA,$FE,$C0,$02,$04,$FB,$FB,$EA,$EA,$C1,$40,$C3,$32,$02  ; 55FF "............@.2."
        .byte $EE,$EF,$C0,$25,$C2,$50,$C3,$32,$01,$EF,$C0,$0D,$C1,$30,$C3,$5F  ; 560F "...%.P.2.....0._"
        .byte $06,$EB,$FE,$FE,$FA,$FA,$FA,$C1,$30,$01,$00,$FE,$01,$FF,$01,$0C  ; 561F "........0......."
        .byte $01,$1F,$7F,$FF,$FF,$FB,$FB,$DF,$DF,$7F,$7F,$FF,$C3,$01,$C3,$98  ; 562F "................"
        .byte $C0,$07,$03,$7F,$77,$F7,$C2,$13,$CA,$18,$03,$80,$F8,$FE,$C0,$15  ; 563F "....w..........."
        .byte $CE,$18,$C2,$1B,$04,$C0,$F0,$F8,$FC,$C2,$11,$01,$FE,$C3,$24,$C9  ; 564F "..............$."
        .byte $67,$C0,$0F,$03,$DF,$DB,$FB,$CA,$30,$03,$01,$0F,$3F,$C1,$2B,$02  ; 565F "g.......0...?.+."
        .byte $EF,$EF,$C0,$7B,$C9,$18,$C3,$2B,$CF,$60,$02,$81,$F3,$CC,$78,$F6  ; 566F "...{...+.`....x."
        .byte $FC,$C7,$69,$11,$7C,$38,$00,$01,$07,$0F,$1F,$1F,$3F,$3F,$3F,$3F  ; 567F "..i.|8......????"
        .byte $1F,$1D,$0F,$03,$01,$C3,$1A,$01,$93,$C4,$62,$01,$03,$C0,$0C,$01  ; 568F "..........b....."
        .byte $FE,$C3,$D3,$08,$FF,$FD,$DF,$FA,$BC,$03,$7E,$38,$C3,$01,$01,$3E  ; 569F "..........~8...>"
        .byte $C4,$21,$01,$07,$C1,$F8,$0C,$C0,$E0,$E0,$E0,$B0,$90,$B1,$23,$63  ; 56AF ".!............#c"
        .byte $43,$83,$03,$C3,$42,$01,$4C,$C4,$1F,$02,$C0,$80,$C9,$6D,$08,$FF  ; 56BF "C...B.L......m.."
        .byte $FD,$FF,$FA,$BF,$C3,$7E,$1C,$C0,$01,$01,$9D,$C1,$21,$C5,$80,$02  ; 56CF ".....~......!..."
        .byte $07,$0F,$C0,$01,$08,$0F,$8F,$C7,$C7,$C1,$80,$C0,$40,$C2,$32,$01  ; 56DF "............@.2."
        .byte $32,$C5,$80,$C3,$38,$C2,$3C,$06,$DF,$FB,$BF,$C0,$7E,$0E,$C4,$01  ; 56EF "2...8.<.....~..."
        .byte $01,$6E,$C5,$80,$10,$00,$C0,$E0,$F8,$F8,$FC,$EC,$FC,$CC,$E8,$AC  ; 56FF ".n.............."
        .byte $D0,$38,$E1,$C3,$03,$C3,$81,$01,$C9,$C6,$80,$C9,$F0,$01,$FC,$C0  ; 570F ".8.............."
        .byte $CB,$04,$F3,$FA,$86,$FC,$C0,$C0,$01,$BB,$C1,$1E,$00,$3B,$00,$00  ; 571F ".............;.."
        .byte $02,$04,$06,$07,$10,$0B,$11,$0B,$14,$16,$18,$19,$00,$00,$00,$00  ; 572F "................"
str_573F:
        .text "$$$&("
        .byte 0
        .byte $2A,$2B,$06,$2D,$2D,$00,$00  ; 5745 "*+.--.."
str_574C:
        .text "BDFGI"
        .byte 0
        .byte $00,$4C,$16,$4E,$16,$00,$16,$4A,$00,$2D,$2D,$50,$52,$19,$28,$53  ; 5752 ".L.N...J.--PR.(S"
        .byte $0B,$0B,$54,$00,$00,$6E,$C0,$12,$20,$00,$00,$71,$00,$71,$2D,$2D  ; 5762 "..T..n.. ..q.q--"
        .byte $2D,$72,$74,$4B,$76,$79,$76,$78,$76,$76,$7A,$0B,$16,$16,$16,$7B  ; 5772 "-rtKvyvxvvz....{"
        .byte $00,$71,$74,$72,$19,$7D,$7F,$A4,$82,$C3,$15,$01,$2D,$C2,$22,$08  ; 5782 ".qtr.}......-."."
        .byte $2D,$2D,$C1,$C7,$CD,$71,$C1,$2D,$C1,$01,$04,$CD,$D3,$4C,$D3,$C0  ; 5792 "--...q.-.....L.."
        .byte $07,$10,$4B,$D3,$84,$C7,$4C,$D3,$C1,$85,$2D,$89,$8A,$C7,$71,$71  ; 57A2 "..K...L...-...qq"
        .byte $4C,$C7,$C0,$22,$20,$84,$D3,$4C,$D3,$71,$16,$16,$4C,$CD,$E0,$E8  ; 57B2 "L.." ..L.q..L..."
        .byte $F0,$71,$E0,$71,$F0,$F8,$4C,$F8,$4B,$84,$E8,$4C,$F8,$2D,$2D,$4C  ; 57C2 ".q.q..L.K..L.--L"
        .byte $2D,$95,$E8,$71,$2D,$C0,$08,$08,$2D,$2D,$E8,$2D,$E0,$84,$85,$F8  ; 57D2 "-..q-...--.-...."
        .byte $C0,$27,$C1,$4C,$0E,$97,$97,$4C,$F0,$E2,$EA,$F2,$71,$E2,$71,$F2  ; 57E2 ".'.L...L....q.q."
        .byte $FA,$4C,$FA,$C1,$56,$1C,$25,$9C,$EA,$4C,$FA,$9C,$9D,$9F,$71,$4C  ; 57F2 ".L..V.%..L....qL"
        .byte $EA,$E2,$FA,$71,$EA,$A1,$14,$14,$97,$97,$4C,$F2,$AA,$AC,$AC,$07  ; 5802 "...q......L....."
        .byte $A1,$00,$CE,$01,$0D,$01,$03,$05,$00,$08,$0B,$0B,$12,$13,$15,$17  ; 5812 "................"
        .byte $18,$1A,$C1,$11  ; 5822 "...."
str_5826:
        .text "L%%%')"
        .byte 0
        .byte $02,$2C,$00,$2E,$2E,$00  ; 582D ".,...."
str_5833:
        .text "ACEDH"
        .byte 0
        .byte $00,$00,$4D,$17,$00,$17,$4F,$17,$4B,$00,$2E,$2E,$51,$52,$1A,$29  ; 5839 "..M...O.K...QR.)"
        .byte $0B,$0B,$0B,$55,$00,$00,$6F,$17,$00,$17,$00,$70,$00,$70,$00,$2E  ; 5849 "...U..o....p.p.."
        .byte $2E,$2E,$73,$75,$78,$77,$77,$7A,$77,$79,$77,$4C,$0B,$17,$17,$17  ; 5859 "..suxwwzwywL...."
        .byte $7C,$70,$00,$75,$73,$1A,$7E,$80,$81,$83,$C3,$15,$01,$2E,$C2,$22  ; 5869 "|p.us.~........""
        .byte $08,$2E,$2E,$C4,$CA,$70,$D6,$70,$2E,$C1,$01,$32,$D0,$D6,$C4,$4B  ; 5879 ".....p.p...2...K"
        .byte $2E,$2E,$2E,$4C,$D6,$C4,$84,$D0,$84,$C4,$4C,$2E,$89,$8B,$70,$D0  ; 5889 "...L......L...p."
        .byte $CA,$D0,$4B,$2E,$8C,$CA,$D0,$84,$C4,$70,$C4,$17,$17,$D6,$4B,$E4  ; 5899 "..K......p....K."
        .byte $EC,$70,$FC,$70,$EC,$F4,$FC,$E4,$4B,$4C,$E4,$84,$F4,$84,$C0,$2D  ; 58A9 ".p.p....KL.....-"
        .byte $04,$2E,$96,$70,$F4,$C0,$35,$0C,$F4,$2E,$2E,$4B,$2E,$88,$F4,$4C  ; 58B9 "...p..5....K...L"
        .byte $70,$E4,$17,$17,$C1,$4C,$0D,$98,$98,$FC,$4B,$E6,$EE,$70,$FE,$70  ; 58C9 "p....L....K..p.p"
        .byte $EE,$F6,$FE,$E6,$C1,$56,$1C,$9B,$24,$E6,$84,$F6,$9B,$4C,$9E,$A0  ; 58D9 ".....V..$....L.."
        .byte $F6,$F6,$4B,$94,$70,$E6,$70,$A2,$15,$15,$98,$98,$FE,$4B,$AB,$AD  ; 58E9 "..K.p.p......K.."
        .byte $AD,$08,$A2,$CE,$FF,$7F,$00,$09,$0B,$0B,$0C,$0E,$1B,$1C,$1C,$1C  ; 58F9 "................"
        .byte $1E,$20,$18,$22,$00,$30,$32,$34,$35,$37,$39,$3B,$3D,$00,$0B,$0B  ; 5909 ". .".024579;=..."
        .byte $40,$35,$37,$56,$58,$44,$44,$5A,$44,$44,$5C,$5E,$61,$20,$00,$20  ; 5919 "@57VXDDZDD\^a . "
        .byte $00,$20,$5F,$63,$00,$65,$67,$65,$22,$3D,$69,$0B,$6B,$0B,$C0,$C6  ; 5929 ". _c.ege"=i.k..."
        .byte $5E,$20,$CC,$20,$D2,$C0,$71,$CC,$71,$25,$C6,$CC,$D2,$25,$4C,$D2  ; 5939 "^ . ..q.q%...%L."
        .byte $84,$C6,$4C,$D2,$C0,$84,$0B,$20,$20,$20,$86,$C6,$71,$25,$C6,$22  ; 5949 "..L....   ..q%.""
        .byte $D2,$C0,$C6,$CC,$C6,$84,$D2,$4C,$C6,$CC,$C0,$0B,$D2,$25,$CC,$25  ; 5959 ".......L.....%.%"
        .byte $CC,$D2,$C2,$C8,$CE,$71,$C2,$71,$CE,$71,$CE,$D4,$CE,$D4,$4B,$D4  ; 5969 ".....q.q.q....K."
        .byte $D4,$4B,$C8,$4C,$8D,$10,$8F,$8D,$90,$8D,$8D,$91,$C2,$4C,$92,$C8  ; 5979 ".K.L.........L.."
        .byte $71,$71,$4B,$C8,$C8,$C2,$C1,$11,$28,$D4,$71,$20,$20,$4B,$CE,$E1  ; 5989 "qqK.....(.q  K.."
        .byte $E9,$F1,$71,$E1,$71,$F1,$F9,$4B,$F9,$4C,$84,$E9,$4C,$F9,$84,$F1  ; 5999 "..q.q..K.L..L..."
        .byte $4C,$F9,$99,$E9,$71,$F1,$71,$E1,$4B,$E1,$E9,$E9,$F9,$E1,$84,$84  ; 59A9 "L...q.q.K......."
        .byte $F9,$C1,$27,$21,$E9,$4C,$E9,$97,$97,$4B,$F1,$E3,$EB,$A3,$A3,$A3  ; 59B9 "..'!.L...K......"
        .byte $A3,$F3,$FB,$4B,$FB,$EB,$F3,$FB,$4C,$4C,$4C,$EB,$4C,$FB,$4C,$A4  ; 59C9 "...K....LLL.L.L."
        .byte $A6,$A3,$4B,$EB,$E3,$C0,$17,$03,$A8,$1E,$1E,$C0,$24,$04,$F3,$AE  ; 59D9 "..K.........$..."
        .byte $AC,$00,$D0,$01,$06,$00,$0A,$0B,$0B,$0D,$0F,$C0,$FF,$20,$1D,$1F  ; 59E9 "............. .."
        .byte $21,$18  ; 59F9 "!."
str_59FB:
        .text "#/13"
        .byte 0
        .byte $36,$38,$3A,$3C,$3E,$3F,$0B,$0B,$00  ; 5A00 "68:<>?..."
str_5A09:
        .text "68WDDYDD[]^b!"
        .byte 0
        .byte $C0,$02,$63,$60,$64,$00,$66,$68,$66,$23,$3E,$0B,$6A,$6C,$6D,$C3  ; 5A17 "..c`d.fhf#>.jlm."
        .byte $C9,$5E,$21,$CF,$21,$D5,$70,$C9,$70,$D5,$C3,$C9,$CF,$24,$C3,$4C  ; 5A27 ".^!.!.p.p....$.L"
        .byte $D5,$C3,$85,$CF,$84,$C3,$4B,$0B,$21,$21,$21,$87,$70,$CF,$CF,$24  ; 5A37 "......K.!!!.p..$"
        .byte $23,$D5,$88,$C9,$CF,$C9,$CF,$85,$C3,$84,$CF,$C3,$0B,$24,$D5,$24  ; 5A47 "#............$.$"
        .byte $D5,$24,$D5,$C5,$CB,$70,$D7,$70,$CB,$70,$D7,$D1,$D7,$D1,$D7,$C5  ; 5A57 ".$...p.p.p......"
        .byte $4C,$4C,$C5,$CB,$90,$8E,$8E,$91,$8E,$8F,$8E,$4B,$C5,$4C,$93,$70  ; 5A67 "LL.........K.L.p"
        .byte $D1,$CB,$D1,$4C,$4C,$94,$C1,$11,$36,$70,$C5,$21,$21,$D7,$4C,$E5  ; 5A77 "...LL...6p.!!.L."
        .byte $ED,$70,$FD,$70,$ED,$F5,$FD,$E5,$4C,$4C,$E5,$85,$F5,$84,$4B,$F5  ; 5A87 ".p.p....LL....K."
        .byte $4C,$4C,$9A,$70,$F5,$70,$FD,$70,$F5,$E5,$4C,$4C,$FD,$8C,$F5,$4B  ; 5A97 "LL.p.p.p..LL...K"
        .byte $70,$E5,$21,$21,$E5,$ED,$4C,$70,$98,$98,$FD,$4C,$E7,$EF,$A3,$C0  ; 5AA7 "p.!!..Lp...L...."
        .byte $01,$20,$F7,$FF,$E7,$4C,$EF,$F7,$FF,$4B,$4B,$E7,$85,$F7,$85,$4B  ; 5AB7 ". ...L...KK....K"
        .byte $A5,$A7,$A3,$F7,$4C,$88,$A3,$A3,$A3,$A9,$1F,$1F,$98,$98,$FF,$4C  ; 5AC7 "....L..........L"
        .byte $AF,$AD,$D1,$FF,$01,$09,$C1,$01,$01,$0F,$C2,$06,$02,$0B,$0F,$C2  ; 5AD7 "................"
        .byte $08,$0A,$0F,$0F,$0F,$0D,$0F,$09,$0D,$0D,$0D,$09,$C3,$01,$C4,$1C  ; 5AE7 "................"
        .byte $01,$0B,$C0,$04,$C0,$09,$02,$0D,$0A,$C0,$1F,$C3,$1D,$C0,$12,$C1  ; 5AF7 "................"
        .byte $1F,$C3,$34,$C0,$37,$C2,$01,$02,$0A,$0B,$80,$50,$01,$C0,$45,$C3  ; 5B07 "..4.7......P..E."
        .byte $26,$C3,$14,$C4,$22,$06,$09,$02,$02,$02,$09,$02,$C2,$30,$C5,$09  ; 5B17 "&..."........0.."
        .byte $C0,$07,$C1,$0C,$03,$09,$0A,$0D,$C0,$0F,$C2,$0C,$C2,$13,$08,$0B  ; 5B27 "................"
        .byte $0B,$09,$02,$05,$05,$05,$09,$C0,$02,$C1,$05,$C1,$08,$C1,$2E,$02  ; 5B37 "................"
        .byte $0D,$05,$C4,$6F,$C3,$15,$C0,$27,$C3,$5A,$C0,$26,$C6,$2D,$C3,$12  ; 5B47 "...o...'.Z.&.-.."
        .byte $C0,$09,$C1,$C5,$C0,$19,$C1,$0A,$C3,$24,$02,$0F,$0A,$C0,$BB,$A4  ; 5B57 ".........$......"
        .byte $00,$01,$02,$08,$09,$CB,$FF,$C1,$FE,$C0,$04,$83,$00,$01,$01,$08  ; 5B67 "................"
        .byte $8B,$00,$01,$C4,$34,$C4,$EB,$97,$00,$01,$C7,$F6,$C1,$0A,$88,$08  ; 5B77 "....4..........."
        .byte $01,$82,$00,$01,$C1,$13,$C6,$11,$03,$0B,$0B,$02,$C2,$CD,$C1,$D9  ; 5B87 "................"
        .byte $C4,$FF,$C2,$7C,$C1,$08,$C4,$0C,$C1,$17,$02,$0B,$0B,$C4,$EE,$C6  ; 5B97 "...|............"
        .byte $2D,$C8,$FF,$04,$09,$0D,$0F,$05,$C2,$2F,$C0,$DE,$C2,$13,$A9,$00  ; 5BA7 "-......../......"
        .byte $01,$C0,$3E,$C1,$BD,$88,$00,$01,$C1,$EE,$C1,$DF,$85,$00,$02,$C0  ; 5BB7 "..>............."
        .byte $A9,$03,$0B,$02,$0B,$C2,$AF,$01,$0F,$C0,$BB,$01,$0F,$84,$CB,$01  ; 5BC7 "................"
        .byte $83,$00,$01,$C1,$14,$C1,$16,$C1,$CE,$C1,$D9,$02,$0A,$02,$C3,$10  ; 5BD7 "................"
        .byte $C4,$EF,$C2,$09,$C3,$3B,$C3,$01,$02,$02,$09,$C0,$33,$82,$16,$01  ; 5BE7 ".....;......3..."
        .byte $C1,$0E,$90,$00,$02,$C3,$02,$80,$00,$02,$C5,$E8,$84,$00,$02,$C1  ; 5BF7 "................"
        .byte $0E,$C0,$96,$C3,$F9,$C1,$2D,$C2,$1B,$C3,$31,$83,$00,$02,$C3,$DE  ; 5C07 "......-...1....."
        .byte $C1,$24,$02,$09,$0A,$C0,$FD,$A5,$00,$02,$81,$E2,$01,$95,$00,$01  ; 5C17 ".$.............."
        .byte $01,$08,$87,$00,$01,$C5,$CE,$C0,$B4,$C3,$DC,$84,$00,$02,$C1,$C9  ; 5C27 "................"
        .byte $C2,$E8,$C3,$21,$01,$0A,$C0,$FF,$C0,$02,$C5,$FF,$C2,$01,$C1,$EF  ; 5C37 "...!............"
        .byte $C4,$FF,$C0,$14,$85,$00,$02,$C1,$0F,$90,$00,$02,$C2,$05,$C0,$25  ; 5C47 "...............%"
        .byte $C1,$14,$C2,$12,$84,$00,$02,$C0,$0C,$C0,$33,$C3,$14,$83,$EE,$02  ; 5C57 "..........3....."
        .byte $C3,$31,$C2,$2E,$C0,$F4,$C3,$DE,$C3,$24,$86,$00,$01,$90,$04,$07  ; 5C67 ".1.......$......"
        .byte $C1,$05,$04,$06,$05,$0E,$04,$C5,$11,$01,$08,$C1,$05,$02,$02,$02  ; 5C77 "................"
        .byte $C7,$22,$01,$05,$C1,$02,$C3,$13,$02,$04,$08,$C7,$14,$C2,$08,$C0  ; 5C87 ".".............."
        .byte $BA,$C8,$4C,$C0,$81,$C0,$08,$C0,$27,$C7,$13,$C1,$EF,$C6,$4F,$C2  ; 5C97 "..L.....'.....O."
        .byte $FD,$C4,$37,$C6,$21,$C5,$08,$C6,$44,$C4,$A3,$C9,$44,$C0,$1E,$C2  ; 5CA7 "..7.!...D...D..."
        .byte $35,$C2,$0B,$C4,$27,$C0,$4C,$80,$2D,$01,$C4,$28,$CD,$8D,$01,$09  ; 5CB7 "5...'.L.-..(...."
        .byte $C4,$08,$03,$03,$06,$06,$C1,$24,$01,$01,$C0,$01,$02,$03,$00,$F4  ; 5CC7 ".......$........"
        .byte $01,$02,$26,$00,$80,$13,$09,$C3,$0B,$02,$20,$24,$C4,$14,$03,$3A  ; 5CD7 "..&....... $...:"
        .byte $00,$3C,$D0,$2A,$03,$3E,$47,$39,$C2,$08,$02,$38,$00,$F7,$01,$02  ; 5CE7 ".<.*.>G9...8...."
        .byte $6D,$6C,$E2,$27,$02,$BB,$AE,$C1,$06,$02,$AE,$BA,$DD,$28,$04,$C9  ; 5CF7 "ml.'.........(.."
        .byte $AA,$DC,$E0,$D9,$20,$06,$38,$6C,$99,$C6,$EA,$EC,$C1,$0A,$34,$39  ; 5D07 ".... .8l......49"
        .byte $6D,$9A,$C7,$EA,$EC,$01,$06,$00,$1D,$3A,$6E,$9B,$C8,$EA,$EC,$02  ; 5D17 "m........:n....."
        .byte $07,$00,$1E,$3A,$6F,$9C,$C9,$EA,$EC,$03,$07,$0E,$1F,$3A,$70,$9D  ; 5D27 "...:o........:p."
        .byte $CA,$EA,$EC,$02,$08,$0F,$20,$3A,$71,$9E,$CB,$EA,$EC,$04,$09,$10  ; 5D37 "...... :q......."
        .byte $21,$3B,$72,$C0,$28,$C0,$3C,$04,$11,$22,$3A,$73,$C0,$28,$C1,$46  ; 5D47 "!;r.(.<..":s.(.F"
        .byte $01,$23,$C1,$28,$C2,$0A,$01,$24,$C1,$28,$C3,$5A,$04,$3D,$74,$9F  ; 5D57 ".#.(...$.(.Z.=t."
        .byte $CC,$C3,$0A,$04,$3E,$75,$A0,$CD,$C2,$0A,$02,$25,$3F,$C0,$28,$C2  ; 5D67 "....>u.....%?.(."
        .byte $6E,$02,$25,$40,$C0,$28,$C1,$5A,$C3,$28,$C1,$5A,$C5,$28,$CF,$A0  ; 5D77 "n.%@.(.Z.(.Z.(.."
        .byte $C3,$3C,$01,$41,$C0,$A0,$C3,$0A,$01,$42,$C0,$A0,$D6,$28,$03,$00  ; 5D87 ".<.A.....B...(.."
        .byte $3C,$76,$C6,$78,$01,$77,$C3,$50,$0D,$12,$27,$43,$78,$A1,$CE,$05  ; 5D97 "<v.x.w.P..'Cx..."
        .byte $ED,$00,$00,$13,$29,$44,$C0,$28,$C1,$0A,$06,$14,$2B,$45,$76,$9F  ; 5DA7 "....)D.(....+Ev."
        .byte $05,$C0,$0A,$06,$00,$12,$2C,$46,$79,$A2,$C3,$0A,$04,$26,$47,$78  ; 5DB7 "......,Fy....&Gx"
        .byte $05,$C2,$0A,$04,$13,$28,$39,$6D,$C3,$0A,$02,$14,$2A,$C1,$50,$02  ; 5DC7 ".....(9m....*.P."
        .byte $E3,$EE,$C2,$28,$03,$7A,$A2,$CF,$C0,$0A,$C1,$28,$03,$7B,$A1,$CE  ; 5DD7 "...(.z.....(.{.."
        .byte $C0,$0A,$C1,$28,$01,$7C,$C1,$78,$C1,$28,$C3,$78,$C4,$50,$01,$CF  ; 5DE7 "...(.|.x.(.x.P.."
        .byte $E7,$C8,$81,$F2,$03,$C1,$28,$C0,$0A,$80,$E1,$02,$C0,$28,$01,$D0  ; 5DF7 "......(......(.."
        .byte $C0,$0A,$03,$0A,$00,$05,$C0,$50,$01,$D1,$C0,$0A,$03,$0B,$00,$05  ; 5E07 ".......P........"
        .byte $C0,$C8,$01,$D2,$C2,$0A,$C8,$28,$C1,$50,$C3,$14,$04,$48,$7D,$A3  ; 5E17 ".......(.P...H}."
        .byte $D3,$C3,$14,$04,$49,$7E,$A0,$D4,$C3,$14,$04,$4A,$7F,$A4,$D5,$C3  ; 5E27 "....I~.....J...."
        .byte $46,$04,$4B,$80,$A5,$D6,$C3,$1E,$0E,$4C,$81,$A6,$D7,$EA,$EC,$05  ; 5E37 "F.K......L......"
        .byte $0C,$0C,$05,$4D,$82,$A7,$D8,$82,$86,$01,$04,$2D,$4E,$83,$99,$C0  ; 5E47 "...M.......-N..."
        .byte $32,$08,$02,$07,$00,$2D,$4F,$84,$A8,$D9,$81,$F4,$01,$81,$40,$01  ; 5E57 "2....-O.......@."
        .byte $02,$A9,$CC,$82,$9A,$01,$01,$2E,$81,$90,$01,$82,$9A,$01,$03,$2E  ; 5E67 "................"
        .byte $38,$85,$C3,$C8,$06,$00,$2F,$50,$86,$AA,$AA,$91,$68,$01,$A1,$90  ; 5E77 "8...../P....h..."
        .byte $01,$01,$51,$C2,$50,$81,$40,$01,$01,$52,$80,$40,$01,$C1,$0A,$08  ; 5E87 "..Q.P.@..R.@...."
        .byte $13,$28,$53,$7C,$9A,$C7,$00,$EE,$85,$40,$01,$C0,$0A,$84,$40,$01  ; 5E97 ".(S|.....@....@."
        .byte $C0,$0A,$82,$90,$01,$03,$A1,$CE,$00,$83,$68,$01,$C7,$28,$01,$74  ; 5EA7 "..........h..(.t"
        .byte $C6,$28,$01,$7A,$CF,$28,$C0,$78,$C4,$50,$C0,$C8,$C6,$50,$01,$AB  ; 5EB7 ".(.z.(.x.P...P.."
        .byte $96,$90,$01,$06,$15,$30,$54,$87,$AC,$DA,$C7,$C8,$81,$18,$01,$C5  ; 5EC7 ".....0T........."
        .byte $28,$08,$02,$08,$00,$25,$55,$88,$AD,$DB,$81,$04,$01,$06,$00,$25  ; 5ED7 "(....%U........%"
        .byte $56,$89,$AE,$DC,$CC,$F0,$01,$31,$81,$0E,$01,$8E,$E0,$01,$01,$72  ; 5EE7 "V......1.......r"
        .byte $86,$E0,$01,$01,$73,$86,$A8,$02,$01,$85,$CD,$78,$81,$70,$03,$01  ; 5EF7 "....s......x.p.."
        .byte $AF,$C1,$28,$81,$FF,$01,$03,$6F,$B0,$C9,$C1,$0A,$06,$0E,$1F,$05  ; 5F07 "..(....o........"
        .byte $70,$B1,$CA,$C1,$0A,$04,$0F,$32,$05,$8A,$82,$48,$03,$04,$05,$10  ; 5F17 "p......2...H...."
        .byte $21,$05,$83,$30,$02,$04,$05,$11,$22,$05,$83,$F8,$02,$04,$05,$00  ; 5F27 "!..0...."......."
        .byte $23,$05,$83,$70,$03,$03,$05,$16,$33,$C1,$28,$84,$68,$01,$8A,$70  ; 5F37 "#..p....3.(.h..p"
        .byte $03,$D5,$F0,$06,$12,$26,$57,$8B,$B2,$DD,$83,$7C,$01,$C1,$C8,$83  ; 5F47 ".....&W....|...."
        .byte $2C,$01,$04,$38,$6C,$B3,$C6,$83,$2C,$01,$04,$58,$8C,$B4,$DE,$C0  ; 5F57 ",..8l...,..X...."
        .byte $0A,$C4,$28,$83,$54,$01,$C0,$50,$C4,$28,$01,$59,$C0,$C8,$C4,$28  ; 5F67 "..(.T..P.(.Y...("
        .byte $02,$8D,$B5,$C0,$28,$85,$E0,$01,$C3,$0A,$04,$3E,$77,$B6,$CD,$C3  ; 5F77 "....(......>w..."
        .byte $0A,$C3,$50,$85,$5E,$01,$CB,$28,$03,$17,$34,$5A,$84,$40,$01,$06  ; 5F87 "..P.^..(..4Z.@.."
        .byte $18,$35,$5B,$8E,$B7,$DF,$C1,$0A,$03,$19,$36,$5C,$C4,$A0,$03,$1A  ; 5F97 ".5[.......6\...."
        .byte $37,$5D,$C0,$28,$83,$86,$01,$C1,$A0,$83,$9E,$02,$81,$E4,$02,$82  ; 5FA7 "7].(............"
        .byte $9E,$02,$06,$2D,$5E,$8F,$9A,$05,$EB,$81,$9A,$01,$04,$2D,$5F,$90  ; 5FB7 "...-^........-_."
        .byte $B8,$C0,$0A,$80,$9A,$01,$04,$2D,$60,$91,$05,$C0,$0A,$C0,$63,$03  ; 5FC7 ".......-`.....c."
        .byte $2D,$61,$92,$C5,$0A,$02,$62,$05,$C5,$0A,$01,$63,$C6,$0A,$04,$4F  ; 5FD7 "-a....b....c...O"
        .byte $84,$B9,$D9,$83,$0E,$01,$01,$64,$85,$18,$01,$02,$31,$65,$80,$C2  ; 5FE7 ".......d....1e.."
        .byte $01,$C3,$6E,$01,$45,$C1,$78,$C1,$5A,$06,$1D,$3A,$93,$BA,$E0,$EA  ; 5FF7 "..n.E.x.Z..:...."
        .byte $C0,$5A,$06,$00,$1E,$3A,$94,$BB,$E1,$C1,$28,$06,$0E,$1F,$3A,$88  ; 6007 ".Z...:....(...:."
        .byte $AD,$E2,$C1,$0A,$80,$0A,$05,$84,$08,$02,$02,$10,$21,$C1,$28,$84  ; 6017 "............!.(."
        .byte $0A,$05,$03,$94,$BC,$E1,$83,$0A,$05,$C1,$28,$84,$0A,$05,$02,$89  ; 6027 "..........(....."
        .byte $BD,$8A,$30,$02,$85,$A8,$02,$C0,$0A,$82,$A8,$02,$8B,$38,$04,$85  ; 6037 "..0..........8.."
        .byte $A8,$02,$C3,$28,$03,$43,$78,$BE,$C4,$28,$01,$44,$CE,$28,$01,$1B  ; 6047 "...(.Cx..(.D.(.."
        .byte $C0,$28,$02,$A2,$E3,$C0,$D2,$02,$0D,$1B,$C1,$50,$C1,$0A,$02,$00  ; 6057 ".(.........P...."
        .byte $1C,$C1,$50,$C0,$0A,$CB,$50,$03,$66,$79,$A2,$C5,$50,$C8,$78,$01  ; 6067 "..P...P.fy..P.x."
        .byte $BF,$C6,$50,$01,$A9,$AF,$B0,$04,$01,$E4,$C7,$28,$86,$3E,$03,$01  ; 6077 "..P........(.>.."
        .byte $DB,$84,$E8,$03,$8E,$B8,$01,$C3,$28,$81,$B8,$01,$82,$48,$03,$01  ; 6087 "........(....H.."
        .byte $E2,$81,$52,$03,$83,$48,$03,$81,$F0,$05,$8B,$48,$03,$02,$C0,$E5  ; 6097 "..R..H.....H...."
        .byte $C4,$78,$02,$95,$BF,$99,$F0,$05,$02,$96,$B3,$C3,$A0,$04,$1D,$3A  ; 60A7 ".x.............:"
        .byte $88,$C1,$82,$68,$01,$80,$A4,$01,$C0,$50,$83,$A4,$01,$81,$90,$01  ; 60B7 "...h.....P......"
        .byte $83,$A4,$01,$81,$B8,$01,$84,$A4,$01,$C0,$78,$C1,$96,$80,$A4,$01  ; 60C7 "..........x....."
        .byte $04,$89,$C2,$E6,$05,$C1,$82,$06,$23,$3A,$93,$C3,$E7,$05,$C1,$82  ; 60D7 "........#:......"
        .byte $01,$24,$C1,$28,$95,$B0,$04,$06,$12,$26,$67,$97,$C4,$E8,$83,$36  ; 60E7 ".$.(.....&g....6"
        .byte $01,$81,$30,$02,$83,$36,$01,$85,$90,$01,$06,$12,$2C,$68,$98,$C5  ; 60F7 "..0..6......,h.."
        .byte $E9,$C3,$28,$01,$69,$C6,$28,$01,$38,$C6,$28,$01,$39,$EE,$28,$01  ; 6107 "..(.i.(.8.(.9.(."
        .byte $6A,$C0,$28,$C3,$82,$01,$6B,$86,$50,$05,$01,$64,$A1,$E0,$06,$EB  ; 6117 "j.(...k.P..d...."
        .byte $01,$18,$00,$08,$08,$0E,$21,$25,$2A,$31,$32,$3A,$3E,$49,$4F,$54  ; 6127 "......!%*12:>IOT"
        .byte $60,$69,$71,$81,$81,$86,$8E,$9B,$9D,$A4,$C6,$20,$08,$03,$07,$07  ; 6137 "`iq........ ...."
        .byte $04,$07,$06,$07,$05,$C0,$07,$06,$07,$07,$07,$03,$03,$03,$C0,$05  ; 6147 "................"
        .byte $C0,$02,$C4,$20,$82,$3B,$0A,$03,$01,$02,$03,$81,$6C,$09,$0C,$01  ; 6157 "... .;......l..."
        .byte $02,$02,$00,$01,$09,$03,$00,$02,$01,$00,$09,$87,$11,$0A,$0A,$C8  ; 6167 "................"
        .byte $08,$09,$17,$0E,$08,$0C,$0A,$02,$B2,$C2,$6E,$C0,$20,$03,$92,$B2  ; 6177 "..........n. ..."
        .byte $DA,$C1,$0B,$01,$0E,$85,$9F,$09,$06,$44,$0B,$7C,$0B,$30,$0C,$C0  ; 6187 ".........D.|.0.."
        .byte $89,$02,$02,$18,$B0,$2B,$09,$00,$30,$00,$01,$02,$00,$02,$00,$03  ; 6197 ".....+..0......."
        .byte $00,$00,$01,$06,$06,$06,$06,$08,$0A,$0F,$00,$16,$00,$18,$18,$06  ; 61A7 "................"
        .byte $06,$06,$06,$1C,$1E,$0F,$1E,$18,$18,$16,$20,$22,$22,$00,$00,$0F  ; 61B7 ".......... ""..."
        .byte $00,$00,$02,$16,$02,$00,$01,$0F,$00,$C0,$29,$C0,$0E,$08,$16,$01  ; 61C7 "..........)....."
        .byte $00,$01,$22,$22,$18,$18,$C1,$03,$23,$01,$22,$01,$02,$18,$18,$18  ; 61D7 "..""....#."....."
        .byte $02,$C1,$C7,$1C,$1E,$1E,$1E,$1D,$22,$22,$22,$CD,$22,$22,$1C,$1E  ; 61E7 "........"""."".."
        .byte $0F,$D3,$0C,$0E,$0D,$0F,$0D,$0E,$22,$22,$C1,$C7,$C0,$11,$C3,$0D  ; 61F7 "........""......"
        .byte $06,$C7,$CD,$C1,$C7,$D3,$26,$C0,$56,$18,$16,$E0,$E8,$0F,$F8,$E0  ; 6207 "......&.V......."
        .byte $F0,$2E,$30,$F0,$0F,$E8,$0F,$E8,$F0,$0F,$E0,$E8,$2E,$33,$F8,$18  ; 6217 "..0..........3.."
        .byte $18,$0F,$C1,$16,$02,$0F,$F0,$C0,$0A,$C4,$01,$21,$34,$34,$E2,$EA  ; 6227 "...........!44.."
        .byte $1C,$1E,$3A,$1E,$FA,$2E,$3C,$F2,$1C,$1E,$3B,$1E,$3D,$3F,$3F,$3B  ; 6237 "..:...<...;.=??;"
        .byte $3E,$2E,$3C,$41,$18,$18  ; 6247 ">.<A.."
str_624D:
        .text " 44IMO"
        .byte 0
        .byte $C1,$01,$FF,$01,$01,$04,$C0,$04,$C0,$F3,$18,$07,$09,$0B,$00,$15  ; 6254 "................"
        .byte $17,$15,$19,$19,$06,$06,$06,$06,$1D,$1D,$1E,$1F,$19,$19,$17,$21  ; 6264 "...............!"
        .byte $23,$23,$00,$C0,$01,$03,$0F,$15,$17,$C1,$07,$01,$15,$C2,$04,$02  ; 6274 "##.............."
        .byte $0F,$17,$C0,$05,$04,$23,$23,$19,$19,$C1,$03,$23,$00,$23,$00,$00  ; 6284 ".....##....#.#.."
        .byte $19,$19,$19,$00,$C4,$CA,$1E,$1D,$0F,$1E,$1F,$23,$23,$23,$D0,$23  ; 6294 "...........###.#"
        .byte $23,$1E,$1E,$1E,$D6,$0E,$0E,$0D,$0E,$0E,$10,$23,$23,$C4,$CA,$C0  ; 62A4 "#..........##..."
        .byte $11,$C3,$0D,$06,$CA,$D0,$C4,$CA,$D6,$27,$C0,$56,$0C,$17,$E4,$EC  ; 62B4 ".........'.V...."
        .byte $F4,$FC,$0F,$15,$2F,$31,$F4,$E4,$15,$C1,$0B,$04,$E4,$15,$32,$31  ; 62C4 "..../1........21"
        .byte $C0,$78,$04,$FC,$0F,$F4,$FC,$C0,$0F,$C0,$0A,$C4,$01,$20,$35,$35  ; 62D4 ".x........... 55"
        .byte $E6,$EE,$1E,$1E,$3B,$1F,$FE,$3C,$31,$F6,$1E,$3A,$1D,$1F,$3E,$3E  ; 62E4 "....;..<1..:..>>"
        .byte $40,$3E,$15,$3C,$31,$42,$19,$19,$21,$35,$35,$4A,$4E,$50,$FE,$FB  ; 62F4 "@>.<1B..!55JNP.."
        .byte $82,$D1,$01,$12,$02,$05,$02,$01,$00,$0C,$0D,$0F,$0D,$11,$13,$0F  ; 6304 "................"
        .byte $00,$1A,$01,$00,$00,$0C,$C0,$AD,$18,$0C,$0E,$0F,$0E,$0C,$0D,$1A  ; 6314 "................"
        .byte $24,$0C,$0E,$C0,$C6,$0F,$D2,$C0,$CC,$1A,$C6,$CC,$D2,$0F,$C6,$06  ; 6324 "$..............."
        .byte $06,$C0,$06,$20,$C6,$1A,$06,$CC,$C0,$D2,$0F,$CC,$D2,$06,$06,$06  ; 6334 "... ............"
        .byte $C0,$C0,$CC,$06,$C6,$0F,$C0,$C6,$06,$C2,$C8,$0C,$0D,$0E,$0E,$0E  ; 6344 "................"
        .byte $D4,$28,$2A,$CE,$C1,$0B,$33,$0F,$D4,$0F,$C8,$CE,$0F,$C2,$C8,$CE  ; 6354 ".(*...3........."
        .byte $28,$2D,$28,$2A,$0D,$0E,$0F,$D4,$C2,$0F,$CE,$D4,$28,$2D,$28,$2A  ; 6364 "(-(*........(-(*"
        .byte $28,$26,$0E,$D4,$1A,$1A,$E1,$E9,$0F,$F9,$E1,$F1,$2E,$37,$F1,$0F  ; 6374 "(&...........7.."
        .byte $E9,$1C,$1E,$1E,$0F,$1D,$1D,$2E,$39,$F9,$C0,$14,$C3,$0D,$16,$1D  ; 6384 "........9......."
        .byte $F1,$F9,$F1,$1C,$0F,$2E,$37,$39,$0F,$34,$34,$E3,$EB,$3D,$3D,$43  ; 6394 "......79.44..==C"
        .byte $3D,$FB,$44,$45,$F3,$C1,$08,$01,$3D,$C1,$05,$09,$44,$45,$47,$EB  ; 63A4 "=.DE....=...DEG."
        .byte $F3,$24,$34,$34,$4B,$C4,$FC,$FF,$01,$01,$05,$C0,$04,$0C,$0D,$0E  ; 63B4 ".$44K..........."
        .byte $0D,$10,$12,$14,$00,$15,$1B,$15,$15,$00,$80,$AD,$02,$C0,$0F,$30  ; 63C4 "...............0"
        .byte $0D,$10,$0E,$0D,$1B,$25,$0E,$0D,$C3,$C9,$CF,$D5,$0F,$15,$1B,$C9  ; 63D4 ".....%.........."
        .byte $CF,$D5,$C3,$15,$06,$07,$CF,$15,$D5,$0F,$1B,$06,$15,$C3,$D5,$C3  ; 63E4 "................"
        .byte $CF,$D5,$06,$06,$07,$C3,$C3,$CF,$06,$C9,$D5,$C3,$0F,$06,$C5,$CB  ; 63F4 "................"
        .byte $C1,$36,$19,$10,$D7,$29,$2B,$D1,$C5,$CB,$0E,$0E,$0E,$D7,$C5,$CB  ; 6404 ".6...)+........."
        .byte $D1,$D7,$C5,$15,$D1,$2C,$2B,$29,$2B,$0D,$0F,$D1,$C1,$0F,$01,$15  ; 6414 ".....,+)+......."
        .byte $C1,$0C,$1E,$2C,$27,$10,$D7,$1B,$1B,$E5,$ED,$F5,$FD,$0F,$15,$36  ; 6424 "...,'..........6"
        .byte $31,$F5,$E5,$15,$1D,$1D,$1D,$1D,$1E,$1F,$38,$31,$15,$E5,$ED,$FD  ; 6434 "1.........81...."
        .byte $0F,$C3,$0D,$0D,$15,$FD,$F5,$1D,$F5,$36,$31,$31,$E5,$35,$35,$E7  ; 6444 ".........611.55."
        .byte $EF,$C0,$F3,$18,$15,$FF,$45,$46,$F7,$3D,$43,$3D,$15,$3D,$3D,$43  ; 6454 "......EF.=C=.==C"
        .byte $3D,$15,$45,$46,$48,$EF,$F7  ; 6464 "=.EFH.."
str_646B:
        .text "%55L"
        .byte 0
        .byte $FF,$01,$04,$09,$09,$0F,$09,$C0,$01,$C4,$07,$01,$08,$C0,$06,$01  ; 6470 "................"
        .byte $0B,$C3,$10,$C0,$09,$C0,$0B,$C1,$05,$01,$0B,$C4,$0F,$C0,$24,$C5  ; 6480 "..............$."
        .byte $29,$04,$0B,$0F,$09,$0F,$C0,$18,$C4,$21,$C0,$13,$C0,$17,$06,$06  ; 6490 ")........!......"
        .byte $06,$09,$0F,$0F,$0F,$C0,$2F,$03,$0B,$06,$0B,$C1,$15,$01,$06,$C3  ; 64A0 "....../........."
        .byte $17,$C0,$0F,$01,$06,$C0,$11,$C4,$24,$C1,$01,$C1,$40,$01,$0B,$C0  ; 64B0 "........$...@..."
        .byte $7A,$C0,$7E,$02,$0F,$0F,$C0,$07,$01,$09,$C0,$0C,$C1,$89,$C0,$03  ; 64C0 "z.~............."
        .byte $C6,$0D,$C5,$01,$C0,$21,$0C,$00,$09,$0F,$08,$0F,$00,$0F,$09,$00  ; 64D0 ".....!.........."
        .byte $09,$0B,$08,$C0,$47,$02,$0F,$08,$C1,$84,$C2,$1B,$C0,$7E,$BF,$00  ; 64E0 "....G........~.."
        .byte $01,$C6,$01,$89,$00,$01,$C5,$F2,$8C,$00,$01,$CA,$1A,$85,$00,$01  ; 64F0 "................"
        .byte $C5,$19,$02,$06,$06,$C0,$3D,$85,$00,$01,$C1,$06,$80,$0D,$01,$C0  ; 6500 "......=........."
        .byte $03,$84,$00,$01,$C3,$0D,$87,$00,$01,$C1,$7C,$C4,$DF,$C8,$88,$C5  ; 6510 "..........|....."
        .byte $0D,$8A,$00,$01,$C0,$F3,$C0,$19,$04,$0F,$00,$0B,$08,$C1,$A3,$C0  ; 6520 "................"
        .byte $05,$8C,$00,$01,$BF,$00,$01,$C1,$B9,$87,$00,$01,$C4,$79,$C0,$DA  ; 6530 ".............y.."
        .byte $C4,$E2,$C0,$B3,$C1,$C4,$C1,$BB,$C0,$BD,$C1,$06,$02,$0B,$09,$C1  ; 6540 "................"
        .byte $0D,$C2,$CB,$C3,$16,$C3,$0E,$81,$01,$02,$C0,$F7,$C2,$E4,$C3,$15  ; 6550 "................"
        .byte $C2,$0B,$C1,$FC,$C7,$22,$81,$07,$02,$88,$00,$02,$C1,$DB,$C1,$7D  ; 6560 ".....".........}"
        .byte $C1,$CC,$C6,$0D,$84,$1D,$01,$83,$21,$01,$C1,$F4,$C1,$2A,$C2,$FC  ; 6570 "........!....*.."
        .byte $C3,$05,$C0,$16,$C0,$1F,$C0,$FE,$FE,$01,$89,$D5,$01,$86,$00,$01  ; 6580 "................"
        .byte $C0,$AF,$C5,$08,$82,$CA,$02,$C0,$C6,$81,$07,$01,$C6,$D8,$C0,$1C  ; 6590 "................"
        .byte $C0,$15,$C4,$0F,$C3,$E6,$C1,$09,$C2,$C7,$83,$00,$01,$81,$00,$02  ; 65A0 "................"
        .byte $C3,$22,$C2,$F4,$C5,$2F,$C1,$0C,$C1,$24,$89,$00,$02,$87,$7E,$03  ; 65B0 ".".../...$....~."
        .byte $87,$8F,$01,$82,$06,$03,$C1,$E1,$89,$00,$01,$C5,$FF,$8E,$00,$01  ; 65C0 "................"
        .byte $FF,$01,$01,$01,$C4,$08,$02,$08,$04,$81,$0C,$05,$02,$02,$02,$C4  ; 65D0 "................"
        .byte $18,$C0,$0A,$04,$05,$06,$0D,$0D,$84,$24,$05,$8D,$30,$05,$03,$0D  ; 65E0 ".........$..0..."
        .byte $02,$02,$C1,$03,$02,$00,$0D,$C0,$28,$C4,$33,$C1,$17,$C0,$30,$C1  ; 65F0 "........(.3...0."
        .byte $33,$C7,$10,$C2,$05,$C8,$3D,$01,$0C,$C0,$56,$01,$05,$D0,$86,$C9  ; 6600 "3.....=...V....."
        .byte $78,$C5,$01,$02,$0B,$0B,$93,$B6,$01,$08,$02,$02,$06,$0B,$0B,$01  ; 6610 "x..............."
        .byte $01,$03,$DC,$FB,$FF,$01,$01,$1B,$C6,$0A,$01,$24,$C8,$16,$01,$35  ; 6620 "...........$...5"
        .byte $FC,$56,$02,$4B,$57,$E4,$29,$02,$7F,$7B,$D5,$1A,$03,$B5,$A9,$A7  ; 6630 ".V.KW.)..{......"
        .byte $C3,$DE,$BF,$FA,$01,$06,$24,$4A,$78,$A1,$BC,$BD,$81,$06,$09,$04  ; 6640 "......$Jx......."
        .byte $25,$4B,$79,$A2,$C1,$0A,$06,$00,$16,$26,$4C,$7A,$A3,$C1,$0A,$06  ; 6650 "%Ky......&Lz...."
        .byte $00,$17,$27,$4D,$7B,$A4,$C1,$0A,$06,$00,$18,$28,$4E,$7C,$A5,$C2  ; 6660 "..'M{......(N|.."
        .byte $0A,$04,$19,$25,$4F,$79,$C2,$14,$06,$00,$0D,$29,$50,$7D,$A6,$C1  ; 6670 "...%Oy.....)P}.."
        .byte $0A,$06,$03,$00,$27,$51,$7B,$A7,$C0,$14,$C0,$01,$04,$2A,$52,$7E  ; 6680 "....'Q{......*R~"
        .byte $A8,$C3,$0A,$06,$2B,$53,$7F,$A9,$BC,$BD,$81,$D7,$01,$04,$2C,$54  ; 6690 "....+S........,T"
        .byte $80,$AA,$C3,$14,$01,$2D,$C7,$28,$01,$55,$C0,$78,$C2,$0A,$02,$25  ; 66A0 ".....-.(.U.x...%"
        .byte $56,$C1,$78,$26,$00,$0A,$10,$1A,$26,$57,$7A,$AB,$BC,$BD,$00,$0B  ; 66B0 "V.x&....&Wz....."
        .byte $00,$1B,$27,$58,$7B,$AC,$BC,$BD,$00,$0C,$10,$1C,$2E,$59,$81,$AD  ; 66C0 "..'X{........Y.."
        .byte $BC,$BD,$00,$0D,$11,$1D,$2F,$1D,$82,$AE,$C0,$32,$CA,$50,$02,$27  ; 66D0 "....../....2.P.'"
        .byte $5A,$C1,$50,$08,$00,$08,$00,$00,$30,$5B,$83,$AF,$C3,$14,$04,$30  ; 66E0 "Z.P.....0[.....0"
        .byte $5C,$84,$B0,$C4,$0A,$03,$5D,$85,$B1,$C4,$0A,$03,$5E,$86,$B2,$C2  ; 66F0 "\.....].....^..."
        .byte $0A,$04,$08,$30,$5F,$87,$C2,$1E,$06,$12,$15,$31,$60,$88,$B3,$C3  ; 6700 "...0_......1`..."
        .byte $0A,$C1,$50,$C3,$0A,$C1,$50,$03,$00,$BE,$00,$84,$18,$01,$C0,$0A  ; 6710 "..P...P........."
        .byte $C0,$32,$C1,$A0,$C3,$14,$02,$32,$61,$C3,$78,$06,$00,$02,$27,$62  ; 6720 ".2.....2a.x...'b"
        .byte $89,$B4,$C3,$5A,$04,$24,$63,$8A,$B5,$C4,$C8,$03,$4B,$73,$73,$D3  ; 6730 "...Z.$c.....Kss."
        .byte $A0,$01,$03,$C0,$DC,$03,$2E,$57,$81,$C4,$DC,$03,$25,$58,$79,$C4  ; 6740 ".......W....%Xy."
        .byte $DC,$03,$26,$59,$7A,$C4,$DC,$03,$33,$1D,$8B,$C1,$DC,$86,$90,$01  ; 6750 "..&Yz...3......."
        .byte $01,$01,$C1,$50,$03,$64,$7E,$A8,$83,$40,$01,$06,$2C,$65,$7F,$A9  ; 6760 "...P.d~..@..,e.."
        .byte $00,$BE,$C1,$14,$C9,$A0,$01,$8C,$C0,$A0,$01,$04,$C2,$78,$01,$8D  ; 6770 ".............x.."
        .byte $C1,$A0,$01,$02,$C3,$78,$C2,$1E,$19,$16,$34,$4C,$8E,$A3,$00,$BE  ; 6780 ".....x....4L...."
        .byte $00,$07,$00,$17,$2A,$66,$78,$A4,$00,$BE,$03,$00,$00,$18,$36,$67  ; 6790 "....*fx.......6g"
        .byte $8F,$A5,$C2,$1E,$04,$19,$2C,$4F,$80,$C0,$14,$81,$C2,$01,$04,$33  ; 67A0 "......,O.......3"
        .byte $50,$8B,$A6,$C7,$50,$C1,$46,$C2,$50,$C4,$F0,$04,$30,$68,$90,$AF  ; 67B0 "P...P.F.P...0h.."
        .byte $C3,$78,$04,$30,$69,$91,$B0,$C3,$14,$04,$37,$6A,$92,$B1,$83,$F4  ; 67C0 ".x.0i.....7j...."
        .byte $01,$03,$30,$6B,$93,$82,$54,$01,$06,$01,$00,$30,$6C,$94,$B0,$C2  ; 67D0 "..0k..T....0l..."
        .byte $BE,$08,$00,$31,$6D,$95,$B3,$BC,$BD,$04,$C6,$C8,$01,$05,$C2,$A0  ; 67E0 "...1m..........."
        .byte $04,$79,$B6,$BC,$BD,$81,$03,$05,$C1,$A0,$C0,$0A,$80,$6F,$0B,$C1  ; 67F0 ".y...........o.."
        .byte $C8,$C1,$0A,$02,$0F,$06,$C1,$28,$C3,$14,$04,$25,$6E,$89,$B4,$C1  ; 6800 ".......(...%n..."
        .byte $0A,$06,$08,$06,$2C,$6F,$8A,$B5,$CA,$28,$03,$0E,$0E,$06,$C0,$A0  ; 6810 "....,o...(......"
        .byte $C0,$28,$01,$07,$80,$82,$0B,$C0,$A0,$80,$68,$01,$C0,$D2,$01,$1E  ; 6820 ".(........h....."
        .byte $83,$A8,$02,$C0,$8B,$01,$1F,$85,$A8,$02,$01,$09,$8A,$A8,$02,$01  ; 6830 "................"
        .byte $8D,$84,$A8,$02,$04,$38,$50,$96,$A6,$C3,$96,$03,$27,$5A,$97,$84  ; 6840 ".....8P.....'Z.."
        .byte $80,$02,$02,$39,$70,$82,$A8,$02,$C0,$C9,$04,$25,$71,$7F,$A9,$C3  ; 6850 "...9p......%q..."
        .byte $D2,$C1,$A0,$C3,$D2,$C3,$78,$01,$08,$C4,$C8,$C2,$32,$84,$20,$03  ; 6860 "......x.....2. ."
        .byte $01,$01,$86,$A8,$02,$08,$07,$0B,$00,$20,$3A,$58,$7B,$AC,$C0,$8C  ; 6870 "......... :X{..."
        .byte $04,$0C,$10,$1C,$3B,$84,$A8,$02,$01,$13,$87,$A8,$02,$04,$12,$3C  ; 6880 "....;..........<"
        .byte $54,$98,$C2,$50,$03,$04,$00,$3D,$C6,$78,$04,$30,$5B,$99,$AF,$C2  ; 6890 "T..P...=.x.0[..."
        .byte $BE,$02,$12,$3E,$85,$A8,$02,$04,$03,$3E,$5D,$85,$85,$54,$01,$03  ; 68A0 "...>.....>]..T.."
        .byte $5E,$86,$73,$C3,$3C,$01,$3F,$84,$A8,$02,$03,$02,$00,$40,$80,$A8  ; 68B0 "^.s.<.?......@.."
        .byte $02,$C2,$DC,$C2,$A0,$C0,$3C,$87,$58,$02,$CE,$A0,$89,$80,$02,$82  ; 68C0 "......<.X......."
        .byte $30,$02,$03,$72,$89,$B4,$C2,$5A,$84,$A8,$02,$C0,$DB,$C4,$28,$01  ; 68D0 "0..r...Z......(."
        .byte $05,$C4,$28,$C3,$64,$01,$3A,$83,$58,$02,$C0,$DC,$01,$3B,$80,$A8  ; 68E0 "..(.d.:.X....;.."
        .byte $02,$C0,$0A,$82,$A8,$02,$02,$8D,$AC,$C0,$0A,$82,$A8,$02,$02,$9A  ; 68F0 "................"
        .byte $AD,$C0,$0A,$02,$0D,$14,$82,$A8,$02,$C0,$0A,$02,$0F,$15,$84,$20  ; 6900 "............... "
        .byte $03,$08,$00,$04,$15,$00,$25,$64,$9B,$A8,$C0,$0A,$80,$37,$01,$04  ; 6910 "......%d.....7.."
        .byte $2C,$65,$9C,$A9,$C2,$0A,$C2,$50,$C3,$0A,$01,$41,$C2,$28,$C5,$A0  ; 6920 ",e.....P...A.(.."
        .byte $C0,$0A,$01,$05,$8D,$A8,$02,$C2,$AA,$04,$17,$24,$4D,$78,$84,$6A  ; 6930 "...........$Mx.j"
        .byte $04,$04,$35,$4E,$8F,$A5,$80,$F8,$02,$83,$A8,$02,$C0,$14,$85,$A8  ; 6940 "..5N............"
        .byte $02,$D3,$F0,$C0,$DB,$82,$A8,$02,$C0,$14,$C0,$82,$80,$A8,$02,$85  ; 6950 "................"
        .byte $FC,$03,$03,$6A,$06,$B1,$83,$C2,$01,$04,$30,$73,$06,$B2,$C4,$14  ; 6960 "...j......0s...."
        .byte $02,$6C,$06,$C4,$1E,$01,$06,$80,$A8,$02,$C1,$0A,$03,$03,$21,$06  ; 6970 ".l............!."
        .byte $C6,$50,$04,$06,$4B,$79,$B7,$86,$08,$02,$01,$B8,$8A,$60,$04,$01  ; 6980 ".P..Ky.......`.."
        .byte $01,$C1,$78,$01,$06,$C1,$28,$C0,$0B,$04,$25,$73,$06,$B4,$C1,$B4  ; 6990 "..x...(...%s...."
        .byte $C0,$C8,$03,$6F,$06,$B5,$83,$C2,$01,$C5,$28,$C3,$A0,$C2,$AA,$98  ; 69A0 "...o......(....."
        .byte $50,$05,$01,$05,$94,$50,$05,$02,$38,$74,$81,$50,$05,$01,$07,$C1  ; 69B0 "P....P..8t.P...."
        .byte $78,$01,$75,$85,$28,$05,$02,$42,$70,$85,$50,$05,$80,$A8,$02,$84  ; 69C0 "x.u.(..Bp.P....."
        .byte $60,$04,$01,$43,$83,$B8,$01,$01,$07,$83,$68,$01,$C2,$B4,$8F,$18  ; 69D0 "`..C......h....."
        .byte $01,$03,$0A,$10,$22,$86,$50,$05,$01,$23,$8F,$50,$05,$01,$14,$81  ; 69E0 "....".P..#.P...."
        .byte $A8,$02,$C0,$50,$80,$CC,$01,$86,$08,$02,$01,$15,$C4,$F0,$C0,$4F  ; 69F0 "...P...........O"
        .byte $90,$50,$05,$01,$08,$88,$50,$05,$01,$44,$80,$50,$05,$C3,$1E,$84  ; 6A00 ".P....P..D.P...."
        .byte $50,$05,$C0,$FB,$04,$31,$60,$88,$B6,$8A,$48,$03,$C0,$A1,$C4,$50  ; 6A10 "P....1`...H....P"
        .byte $90,$B8,$01,$01,$08,$89,$28,$05,$01,$09,$84,$A8,$02,$C0,$47,$04  ; 6A20 "......(.......G."
        .byte $24,$63,$9D,$B9,$C3,$46,$03,$25,$76,$8D,$88,$D0,$02,$C2,$14,$C4  ; 6A30 "$c...F.%v......."
        .byte $50,$01,$07,$81,$50,$05,$02,$77,$9E,$C0,$DC,$01,$09,$83,$A8,$02  ; 6A40 "P...P..w........"
        .byte $92,$50,$05,$C3,$50,$C7,$78,$02,$45,$64,$84,$4A,$01,$06,$04,$2C  ; 6A50 ".P..P.x.Ed.J...,"
        .byte $65,$9F,$BA,$06,$C1,$0A,$06,$08,$27,$5A,$A0,$BB,$06,$93,$48,$03  ; 6A60 "e.......'Z....H."
        .byte $C0,$6F,$C6,$A0,$04,$16,$46,$4C,$8E,$84,$C2,$01,$01,$47,$83,$A8  ; 6A70 ".o....FL.....G.."
        .byte $02,$04,$09,$00,$18,$48,$80,$A8,$02,$C1,$0A,$85,$A8,$02,$01,$01  ; 6A80 ".....H.........."
        .byte $84,$A8,$02,$81,$08,$02,$D3,$50,$82,$A8,$02,$C2,$6E,$87,$A8,$02  ; 6A90 ".......P....n..."
        .byte $01,$49,$80,$50,$05,$C2,$0A,$82,$50,$05,$C3,$0A,$01,$3F,$86,$50  ; 6AA0 ".I.P....P....?.P"
        .byte $05,$01,$40,$82,$A8,$02,$81,$96,$05,$01,$47,$8A,$58,$02,$94,$08  ; 6AB0 "..@.......G.X..."
        .byte $07,$EB,$01,$18,$00,$06,$0E,$1A,$22,$27,$30,$41,$48,$4A,$51,$58  ; 6AC0 "........"'0AHJQX"
        .byte $60,$69,$6F,$7B,$81,$88,$8D,$92,$95,$9C,$9D,$A4,$C6,$20,$04,$07  ; 6AD0 "`io{......... .."
        .byte $07,$07,$03,$C0,$02,$10,$07,$05,$07,$02,$07,$03,$03,$07,$06,$07  ; 6AE0 "................"
        .byte $07,$02,$07,$04,$07,$07,$C8,$42,$02,$02,$01,$81,$42,$10,$08,$03  ; 6AF0 ".......B....B..."
        .byte $02,$09,$00,$01,$09,$00,$03,$C0,$0F,$81,$9E,$09,$C5,$1E,$16,$00  ; 6B00 "................"
        .byte $C8,$0E,$06,$17,$03,$07,$0D,$0C,$03,$B2,$26,$27,$22,$23,$0E,$0B  ; 6B10 "..........&'"#.."
        .byte $03,$00,$92,$B2,$DA,$C3,$7A,$C4,$22,$0C,$44,$0B,$7C,$0B,$30,$0C  ; 6B20 "......z.".D.|.0."
        .byte $00,$0B,$08,$05,$18,$00,$EF,$01,$00,$04,$AA,$FF,$FF,$AA,$C1,$01  ; 6B30 "................"
        .byte $01,$55,$C1,$07,$C0,$0D,$01,$55,$CC,$01,$C0,$13,$01,$EA,$C1,$01  ; 6B40 ".U.....U........"
        .byte $01,$D5,$C2,$07,$C0,$2D,$CC,$30,$C2,$03,$C0,$04,$D9,$10,$03,$FA  ; 6B50 ".....-.0........"
        .byte $FA,$FA,$C4,$10,$CF,$40,$01,$00,$C2,$01,$FF,$01,$FF,$01,$C0,$B6  ; 6B60 ".....@.........."
        .byte $0A,$CF,$CF,$FF,$FF,$F9,$F9,$FF,$FF,$C9,$C9,$C0,$98,$01,$3F,$C3  ; 6B70 "..............?."
        .byte $01,$06,$32,$B2,$BF,$BF,$BE,$BE,$C3,$04,$06,$B3,$B3,$BF,$00,$00  ; 6B80 "..2............."
        .byte $C0,$C2,$01,$10,$C0,$40,$40,$C0,$C0,$40,$5F,$DF,$DF,$59,$59,$DF  ; 6B90 ".....@@..@_..YY."
        .byte $DF,$D9,$D9,$DF,$CB,$4C,$01,$FE,$C3,$01,$03,$26,$26,$FE,$C3,$5B  ; 6BA0 ".....L.....&&..["
        .byte $C5,$57,$C5,$04,$CA,$F8,$06,$00,$7F,$7F,$7F,$67,$67,$C1,$04,$C0  ; 6BB0 ".W.........gg..."
        .byte $09,$C1,$0D,$02,$64,$64,$C3,$0D,$02,$7C,$7C,$C2,$04,$C2,$01,$06  ; 6BC0 "....dd...||....."
        .byte $00,$F0,$F0,$F0,$90,$90,$C2,$04,$C2,$01,$03,$96,$96,$F6,$C2,$01  ; 6BD0 "................"
        .byte $C5,$F8,$FF,$01,$C3,$7A,$C5,$04,$C5,$86,$C8,$20,$01,$FC,$C3,$01  ; 6BE0 ".....z..... ...."
        .byte $02,$9C,$9C,$C9,$04,$85,$39,$01,$C0,$05,$C2,$08,$C1,$04,$C5,$E6  ; 6BF0 "......9........."
        .byte $C1,$F6,$C0,$20,$01,$C0,$CB,$01,$01,$CF,$C3,$01,$02,$CC,$CC,$C2  ; 6C00 "... ............"
        .byte $04,$91,$88,$01,$0C,$FF,$F2,$F2,$FF,$FF,$93,$93,$FF,$FF,$9E,$9E  ; 6C10 "................"
        .byte $FF,$C3,$14,$01,$03,$C7,$01,$06,$03,$F3,$F3,$F3,$73,$73,$C0,$05  ; 6C20 "............ss.."
        .byte $C3,$08,$C6,$34,$0E,$3F,$3F,$FF,$FF,$3C,$3C,$FF,$FF,$FC,$FC,$FF  ; 6C30 "...4.??..<<....."
        .byte $FF,$E4,$E4,$C1,$04,$C1,$14,$C4,$40,$01,$80,$C5,$01,$01,$BF,$C5  ; 6C40 "........@......."
        .byte $01,$81,$CD,$01,$C1,$06,$00,$01,$00,$C9,$01,$01,$0C,$C1,$05,$03  ; 6C50 "................"
        .byte $30,$30,$30,$C6,$11,$02,$03,$0F,$C0,$03,$18,$3F,$FF,$FF,$FE,$F9  ; 6C60 "000........?...."
        .byte $3F,$FF,$FF,$FF,$FA,$AA,$95,$5A,$FC,$FF,$FF,$FF,$AF,$AA,$56,$A5  ; 6C70 "?......Z......V."
        .byte $00,$C0,$F0,$C0,$0B,$02,$BF,$6F,$C2,$28,$C0,$0D,$10,$3F,$F5,$D5  ; 6C80 ".......o.(...?.."
        .byte $D6,$D9,$DA,$D5,$D6,$FC,$5F,$57,$97,$57,$A7,$67,$97,$C3,$18,$22  ; 6C90 "......_W.W.g...""
        .byte $01,$05,$00,$01,$05,$15,$5A,$69,$69,$A6,$15,$55,$5A,$6B,$6B,$AB  ; 6CA0 "......Zii..UZkk."
        .byte $A9,$A9,$54,$55,$99,$9A,$6A,$6A,$AA,$A9,$00,$40,$50,$54,$95,$69  ; 6CB0 "..TU..jj...@PT.i"
        .byte $69,$AA,$C2,$28,$C0,$0D,$C6,$71,$12,$3F,$3F,$3E,$FE,$F9,$F9,$F9  ; 6CC0 "i..(...q.??>...."
        .byte $E5,$A6,$9E,$5E,$6E,$AA,$AA,$AA,$AB,$AB,$AB,$C3,$05,$C1,$01,$12  ; 6CD0 "...^n..........."
        .byte $EA,$EA,$EA,$5B,$9A,$E6,$E5,$E9,$AA,$AA,$AA,$F0,$FC,$FC,$BC,$BF  ; 6CE0 "...[............"
        .byte $6F,$6F,$C0,$80,$C3,$81,$C1,$7C,$04,$D5,$F5,$FF,$3F,$C0,$7C,$06  ; 6CF0 "oo.....|....?.|."
        .byte $97,$57,$5F,$FF,$FC,$00,$C4,$81,$30,$06,$16,$1B,$1B,$5B,$69,$69  ; 6D00 ".W_.....0....[ii"
        .byte $66,$A6,$9A,$9A,$6A,$6B,$AB,$AF,$AC,$A6,$A6,$9F,$FF,$F0,$C0,$00  ; 6D10 "f...jk.........."
        .byte $00,$A9,$A6,$F6,$FF,$0F,$03,$00,$00,$A9,$A9,$A7,$A7,$DB,$DA,$FA  ; 6D20 "................"
        .byte $3A,$90,$94,$A4,$A4,$A5,$99,$99,$69,$C4,$38,$02,$40,$03,$C0,$01  ; 6D30 ":.......i.8.@..."
        .byte $0C,$03,$0F,$0F,$0F,$E6,$E7,$E7,$EB,$DA,$9A,$9A,$9A,$C2,$80,$C1  ; 6D40 "................"
        .byte $90,$C4,$01,$01,$EA,$C4,$01,$C5,$9C,$09,$9B,$9B,$9B,$AB,$A7,$A6  ; 6D50 "................"
        .byte $A6,$A6,$C0,$C1,$01,$06,$F0,$F0,$F0,$FF,$FF,$56,$C1,$01,$04,$AA  ; 6D60 "...........V...."
        .byte $FF,$FF,$55,$C1,$01,$08,$AA,$FF,$EE,$BB,$FF,$AE,$BA,$FF,$C1,$08  ; 6D70 "..U............."
        .byte $06,$FF,$BA,$EB,$FF,$AA,$01,$C1,$01,$03,$05,$05,$06,$C1,$98,$11  ; 6D80 "................"
        .byte $6A,$AA,$AB,$AB,$B0,$B0,$F0,$C0,$C0,$C0,$00,$00,$0E,$0D,$0F,$03  ; 6D90 "j..............."
        .byte $03,$C0,$98,$80,$23,$01,$06,$A9,$A6,$A6,$DA,$DA,$40,$C1,$01,$04  ; 6DA0 "....#.......@..."
        .byte $90,$90,$90,$0F,$C3,$01,$06,$0F,$9A,$9A,$9E,$9E,$9E,$C0,$90,$C0  ; 6DB0 "................"
        .byte $85,$C2,$79,$C1,$84,$04,$FA,$FE,$BF,$AF,$C4,$9F,$06,$EA,$A6,$A6  ; 6DC0 "..y............."
        .byte $E6,$E6,$E6,$C0,$88,$01,$F0,$C4,$01,$C0,$7F,$C2,$80,$C0,$8F,$C2  ; 6DD0 "................"
        .byte $90,$C1,$10,$04,$57,$5F,$7E,$FB,$C1,$10,$04,$EF,$BF,$FF,$C0,$C1  ; 6DE0 "....W_~........."
        .byte $10,$04,$FB,$EF,$BF,$03,$C0,$10,$06,$56,$D6,$F6,$EE,$BF,$06,$C2  ; 6DF0 ".........V......"
        .byte $01,$08,$05,$05,$A7,$A7,$DB,$DB,$EB,$6B,$C0,$E8,$0C,$EA,$EE,$ED  ; 6E00 ".........k......"
        .byte $ED,$E6,$E6,$DA,$90,$50,$50,$90,$90,$C3,$88,$82,$1B,$01,$C0,$83  ; 6E10 ".....PP........."
        .byte $06,$DB,$EB,$E7,$E6,$E6,$AB,$C5,$79,$84,$A6,$01,$C0,$7B,$02,$A7  ; 6E20 "........y....{.."
        .byte $AB,$80,$0D,$01,$C0,$7B,$82,$0B,$01,$83,$D6,$01,$10,$0F,$3D,$00  ; 6E30 ".....{........=."
        .byte $00,$0F,$3D,$F5,$D5,$55,$55,$00,$00,$F0,$7C,$5F,$57,$C0,$08,$83  ; 6E40 "..=..UU...|_W..."
        .byte $37,$02,$02,$7C,$56,$C3,$98,$0C,$AA,$55,$57,$56,$5B,$5F,$7F,$7C  ; 6E50 "7..|V....UWV[_.|"
        .byte $BC,$EC,$B0,$F0,$C2,$34,$04,$3F,$0E,$0B,$03,$C1,$08,$09,$56,$D6  ; 6E60 ".....4.?......V."
        .byte $D6,$F6,$E6,$BE,$3E,$3E,$55,$C4,$C8,$C0,$9D,$82,$3B,$01,$02,$AB  ; 6E70 "....>>U.....;..."
        .byte $A7,$83,$3A,$01,$C0,$45,$80,$70,$01,$02,$70,$70,$C0,$65,$80,$B0  ; 6E80 "..:..E.p..pp.e.."
        .byte $01,$04,$0E,$0E,$DA,$EA,$83,$3A,$01,$03,$90,$90,$50,$82,$3B,$01  ; 6E90 ".......:....P.;."
        .byte $08,$FF,$FF,$55,$AA,$5A,$69,$AA,$AA,$C1,$08,$01,$A5,$C0,$08,$C0  ; 6EA0 "...U.Zi........."
        .byte $55,$C2,$01,$10,$F9,$F9,$F9,$FE,$3E,$3F,$3F,$0F,$AA,$AA,$AB,$6B  ; 6EB0 "U.......>??....k"
        .byte $5B,$9A,$A6,$E5,$C1,$C4,$84,$52,$01,$0C,$E9,$E5,$A6,$9A,$5B,$6F  ; 6EC0 "[......R......[o"
        .byte $6F,$6F,$BF,$BC,$FC,$FC,$C2,$8D,$C3,$C4,$C3,$C0,$C0,$04,$C6,$01  ; 6ED0 "oo.............."
        .byte $01,$6A,$C0,$25,$C1,$08,$01,$A9,$C0,$4D,$C0,$D4,$C2,$01,$C1,$D4  ; 6EE0 ".j.%.....M......"
        .byte $C5,$0C,$06,$57,$57,$57,$AB,$F8,$E0,$82,$D9,$01,$06,$80,$3B,$0F  ; 6EF0 "...WWW........;."
        .byte $0F,$0F,$02,$C0,$A3,$C0,$ED,$C0,$D3,$03,$D6,$EA,$01,$C4,$57,$0A  ; 6F00 "..............W."
        .byte $69,$69,$67,$57,$1B,$1A,$16,$06,$AC,$AF,$C3,$D2,$81,$15,$01,$04  ; 6F10 "iigW............"
        .byte $FF,$AF,$9A,$9A,$C1,$71,$09,$FF,$F6,$A6,$9A,$3A,$FA,$EB,$EB,$AB  ; 6F20 ".....q.....:...."
        .byte $C0,$D0,$80,$9B,$02,$06,$65,$A4,$A4,$94,$90,$40,$C4,$38,$02,$0F  ; 6F30 "......e....@.8.."
        .byte $03,$C4,$C8,$0C,$FE,$FF,$FF,$3F,$0F,$03,$00,$5A,$95,$AA,$FA,$FF  ; 6F40 ".......?...Z...."
        .byte $C0,$0B,$C4,$AC,$01,$F5,$C5,$A4,$02,$6F,$6A,$C3,$08,$02,$F9,$A9  ; 6F50 ".........oj....."
        .byte $C1,$A0,$86,$78,$01,$10,$5F,$56,$57,$5F,$5F,$5F,$5E,$5B,$AF,$95  ; 6F60 "...x.._VW___^[.."
        .byte $D5,$F5,$F5,$E5,$B5,$F5,$C1,$3C,$01,$AA,$81,$28,$02,$C0,$07,$C1  ; 6F70 ".......<...(...."
        .byte $A3,$C1,$08,$C1,$2F,$02,$AA,$05,$C3,$A9,$06,$00,$6A,$6A,$69,$59  ; 6F80 "..../.......jjiY"
        .byte $15,$C0,$0D,$80,$45,$03,$06,$AB,$A9,$66,$55,$15,$50,$C4,$89,$04  ; 6F90 "....E....fU.P..."
        .byte $A5,$56,$AA,$AF,$C0,$3C,$03,$FC,$6F,$BF,$C0,$05,$80,$2E,$01,$85  ; 6FA0 ".V...<..o......."
        .byte $31,$01,$03,$FE,$FE,$96,$C1,$01,$04,$AA,$FF,$55,$5A,$C0,$01,$C0  ; 6FB0 "1..........UZ..."
        .byte $58,$02,$55,$95,$C0,$01,$03,$55,$AA,$F7,$C4,$01,$01,$DE,$C4,$01  ; 6FC0 "X.U....U........"
        .byte $83,$FF,$01,$02,$57,$AB,$C3,$9E,$01,$FF,$84,$A7,$02,$84,$36,$03  ; 6FD0 "....W.........6."
        .byte $03,$55,$D5,$EA,$C0,$46,$C2,$48,$04,$7D,$7D,$7D,$55,$C0,$05,$06  ; 6FE0 ".U...F.H.}}}U..."
        .byte $7D,$9F,$9F,$9F,$55,$AA,$C0,$05,$02,$56,$56,$C3,$18,$C1,$56,$18  ; 6FF0 "}...U....VV...V."
        .byte $95,$95,$95,$AA,$55,$7F,$6A,$6F,$6F,$6B,$6B,$6A,$55,$FD,$A9,$F9  ; 7000 "....U.jookkjU..."
        .byte $F9,$E9,$E9,$E9,$5F,$57,$5F,$9F,$C1,$04,$04,$F5,$D5,$F5,$F6,$C1  ; 7010 "...._W_........."
        .byte $04,$14,$6A,$6A,$6B,$6B,$6F,$7F,$55,$AA,$E9,$A9,$A9,$E9,$F9,$FD  ; 7020 "..jjkko.U......."
        .byte $55,$AA,$15,$6A,$6E,$7F,$C1,$01,$04,$54,$A9,$B9,$FD,$C1,$01,$C0  ; 7030 "U..jn....T......"
        .byte $F1,$C1,$F2,$02,$AA,$7F,$C2,$46,$03,$6A,$15,$FD,$C0,$46,$C0,$2C  ; 7040 ".......F.j...F.,"
        .byte $02,$54,$FF,$C0,$8B,$04,$6A,$65,$66,$66,$C0,$08,$20,$55,$A9,$56  ; 7050 ".T....jeff.. U.V"
        .byte $AA,$55,$FF,$D5,$DA,$DB,$DB,$DA,$D5,$55,$FF,$57,$A5,$E5,$E5,$A5  ; 7060 ".U.......U.W...."
        .byte $55,$55,$66,$66,$66,$65,$6A,$55,$AA,$AA,$69,$55,$AA,$C0,$02,$80  ; 7070 "UUfffejU..iU...."
        .byte $3F,$02,$C0,$94,$03,$AA,$AA,$A9,$C2,$08,$01,$6A,$82,$A0,$02,$06  ; 7080 "?..........j...."
        .byte $04,$14,$55,$75,$55,$59,$C4,$08,$01,$56,$82,$FD,$04,$08,$A9,$55  ; 7090 "..UuUY...V.....U"
        .byte $54,$9A,$99,$69,$65,$54,$80,$45,$01,$00,$32,$00,$00,$00,$01,$02  ; 70A0 "T..ieT.E..2....."
        .byte $00,$01,$00,$00,$04,$06,$08,$09,$00,$0C,$0E,$10,$02  ; 70B0 "............."
str_70BD:
        .text "#%')+++-/1"
        .byte 0
str_70C8:
        .text "3F%HJ"
        .byte 0
        .byte $4C,$4E,$00,$50,$52,$00,$54,$56,$58,$00,$5A,$5C,$5C,$5C,$00,$C1  ; 70CE "LN.PR.TVX.Z\\\.."
        .byte $01,$01,$78,$C0,$09,$34,$7A,$66,$7B,$7D,$7B,$6A,$7F,$5E,$81,$81  ; 70DE "..x..4zf{}{j.^.."
        .byte $5C,$5C,$82,$5C,$5C,$00,$85,$AE,$09,$87,$01,$2D,$2D,$5E,$81,$81  ; 70EE "\\.\\......--^.."
        .byte $82,$82,$5C,$5C,$88,$8A,$5C,$C1,$C7,$CD,$D3,$5C,$5C,$D3,$50,$81  ; 70FE "..\\..\....\\.P."
        .byte $5C,$5C,$81,$81,$50,$D3,$C7,$8F,$50,$94,$C0,$37,$40,$5C,$81,$50  ; 710E "\\..P...P..7@\.P"
        .byte $C1,$8F,$95,$95,$C7,$50,$E0,$E8,$F0,$F8,$F8,$50,$E0,$8F,$F0,$8F  ; 711E ".....P.....P...."
        .byte $50,$F8,$2D,$2D,$E0,$50,$99,$9B,$50,$E0,$95,$95,$E8,$50,$E8,$8F  ; 712E "P.--.P..P....P.."
        .byte $E2,$EA,$F2,$FA,$FA,$50,$E2,$8F,$F2,$8F,$9F,$50,$FA,$EA,$8F,$E2  ; 713E ".....P.....P...."
        .byte $50,$50,$E2,$9F,$95,$95,$EA,$50,$A4,$A6,$AA,$AC,$00,$D2,$01,$FF  ; 714E "PP.....P........"
        .byte $01,$29,$03,$05,$07,$00,$0A,$0B,$0D,$0F,$00,$00  ; 715E ".).........."
str_716A:
        .text "$&(*,,,.0"
        .byte 0
str_7174:
        .text "24G%IK"
        .byte 0
        .byte $4D,$4F,$00,$51,$00,$53,$55,$57,$00,$59,$5B,$5D,$5D,$5D,$C1,$2D  ; 717B "MO.Q.SUW.Y[]]].-"
        .byte $20,$77,$79,$5D,$5D,$5D,$65,$7B,$7C,$7B,$69,$7E,$64,$80,$81,$81  ; 718B " wy]]]e{|{i~d..."
        .byte $5D,$5D,$83,$5D,$5D,$84,$86,$AF,$0A,$00,$00,$2E,$2E,$80,$81,$81  ; 719B "]].]]..........."
        .byte $83,$C0,$0F,$58,$89,$00,$5D,$C4,$CA,$D0,$D6,$5D,$5D,$55,$C4,$81  ; 71AB "...X..]....]]U.."
        .byte $5D,$5D,$81,$81,$C4,$55,$8E,$D0,$50,$55,$5D,$5D,$5D,$5D,$81,$CA  ; 71BB "]]...U..PU]]]].."
        .byte $55,$D6,$96,$96,$55,$D0,$E4,$EC,$F4,$FC,$55,$E4,$8E,$EC,$8E,$FC  ; 71CB "U...U.....U....."
        .byte $E4,$55,$2E,$2E,$55,$EC,$9A,$9C,$EC,$55,$96,$96,$55,$F4,$8E,$F4  ; 71DB ".U..U....U..U..."
        .byte $E6,$EE,$F6,$FE,$55,$E6,$8E,$EE,$8E,$FE,$A0,$E6,$55,$8E,$F6,$55  ; 71EB "....U.......U..U"
        .byte $EE,$EE,$55,$A0,$96,$96,$55,$F6,$A5,$A7,$AB,$AD,$C9,$EA,$FF,$01  ; 71FB "..U...U........."
        .byte $83,$FE,$01,$7F,$00,$01,$00,$02,$11,$13,$15,$17,$19,$1B,$1D,$1F  ; 720B "................"
        .byte $21,$00  ; 721B "!."
str_721D:
        .text "5%8:<>@"
        .byte 0
        .byte $42,$00,$00  ; 7225 "B.."
str_7228:
        .text "D^`%cLfhjk"
        .byte 0
        .byte $00,$6D,$6F,$71,$73,$75,$66,$68,$6A,$C0,$C6,$CC,$D2,$CC,$D2,$8B  ; 7233 ".moqsufhj......."
        .byte $C6,$CC,$8C,$8C,$8C,$8C,$8C,$8C,$2C,$D2,$C6,$8F,$55,$91,$91,$93  ; 7243 "........,...U..."
        .byte $C0,$D2,$C0,$8B,$19,$CC,$C6,$2C,$CC,$C0,$CC,$8F,$55,$93,$D2,$C6  ; 7253 ".......,....U..."
        .byte $8B,$D2,$8C,$C2,$C8,$CE,$D4,$C2,$C8,$D4,$97,$C2,$8F,$CE,$8F,$8F  ; 7263 "................"
        .byte $55,$D4,$C8,$8F,$55,$98,$D4,$C2,$97,$CE,$CE,$55,$C2,$8F,$95,$95  ; 7273 "U...U......U...."
        .byte $C8,$97,$E1,$E9,$F1,$F9,$F9,$97,$E1,$8F,$F1,$18,$8F,$55,$F9,$E9  ; 7283 ".............U.."
        .byte $8F,$E1,$97,$9D,$9B,$55,$E1,$95,$95,$E9,$97,$E9,$8F,$E3,$EB,$F3  ; 7293 ".....U.........."
        .byte $FB,$FB,$97,$A1,$C0,$01,$10,$A2,$55,$FB,$A1,$A1,$E3,$97,$55,$E3  ; 72A3 "........U.....U."
        .byte $A2,$95,$95,$EB,$97,$A8,$A6,$D4,$EF,$FF,$01,$30,$00,$12,$14,$16  ; 72B3 "...........0...."
        .byte $18,$1A,$1C,$1E,$20,$22,$00,$36,$37,$39,$3B,$3D,$3F,$41,$00,$43  ; 72C3 ".... ".679;=?A.C"
        .byte $00,$00  ; 72D3 ".."
str_72D5:
        .text "E_abdegiOl"
        .byte 0
        .byte $00,$6E,$70,$72,$74,$76,$67,$69,$4F,$C3,$C9,$CF,$D5,$CF,$2C,$C0  ; 72E0 ".nprtvgiO.....,."
        .byte $06,$01,$8D,$C2,$01,$68,$C3,$2B,$8E,$CF,$90,$92,$92,$50,$C3,$D5  ; 72F0 ".....h.+.....P.."
        .byte $2C,$C9,$1A,$CF,$C9,$C9,$CF,$2B,$8E,$D5,$90,$50,$D5,$2C,$CF,$D5  ; 7300 ",......+...P.,.."
        .byte $8D,$C5,$CB,$D1,$D7,$C5,$CB,$55,$C5,$8E,$CB,$8E,$D7,$CB,$C5,$50  ; 7310 ".......U.......P"
        .byte $8E,$D1,$50,$50,$D7,$55,$CB,$D1,$8E,$CB,$50,$D7,$96,$96,$55,$D1  ; 7320 "..PP.U....P...U."
        .byte $E5,$ED,$F5,$FD,$55,$E5,$8E,$ED,$8E,$FD,$E5,$50,$8E,$F5,$55,$ED  ; 7330 "....U......P..U."
        .byte $9E,$9C,$ED,$50,$96,$96,$55,$F5,$8E,$F5,$E7,$EF,$F7,$FF,$55,$E7  ; 7340 "...P..U.......U."
        .byte $A1,$A1,$A1,$A1,$A3,$E7,$50,$A1,$A1,$55,$EF,$EF,$50,$A3,$C0,$1A  ; 7350 "......P..U..P..."
        .byte $03,$F7,$A9,$A7,$CD,$E8,$FF,$01,$01,$09,$C0,$01,$03,$0F,$09,$0F  ; 7360 "................"
        .byte $C0,$05,$C0,$01,$01,$09,$C4,$0E,$C1,$01,$01,$0B,$C0,$09,$C0,$12  ; 7370 "................"
        .byte $C5,$15,$C1,$02,$C5,$24,$C8,$2D,$C1,$20,$C3,$30,$C2,$25,$03,$09  ; 7380 ".....$.-. .0.%.."
        .byte $0B,$0B,$C1,$10,$C3,$01,$01,$05,$C0,$01,$C0,$06,$C3,$24,$03,$09  ; 7390 ".............$.."
        .byte $05,$05,$C6,$38,$02,$05,$09,$C1,$17,$01,$02,$C1,$01,$01,$09,$C0  ; 73A0 "...8............"
        .byte $02,$06,$09,$09,$02,$0B,$0B,$02,$C1,$3E,$03,$02,$0F,$0F,$C0,$12  ; 73B0 ".........>......"
        .byte $C7,$1A,$C0,$32,$C2,$09,$C0,$03,$C0,$1A,$C2,$48,$CD,$F2,$BF,$00  ; 73C0 "...2.......H...."
        .byte $01,$C5,$C8,$C3,$E3,$C6,$BE,$01,$0B,$C5,$F3,$C2,$FF,$C5,$02,$C4  ; 73D0 "................"
        .byte $0F,$8D,$00,$01,$C2,$3E,$83,$00,$01,$C6,$10,$84,$00,$01,$C0,$EE  ; 73E0 ".....>.........."
        .byte $C2,$F4,$C0,$03,$C1,$1A,$C2,$11,$C2,$17,$C2,$E5,$C3,$EF,$C0,$37  ; 73F0 "...............7"
        .byte $C0,$FC,$C2,$E6,$C6,$FF,$C5,$02,$C3,$21,$C2,$1A,$8F,$00,$01,$FF  ; 7400 ".........!......"
        .byte $01,$C3,$C5,$C4,$F5,$C3,$CE,$C7,$DF,$C2,$D7,$C3,$21,$84,$0B,$01  ; 7410 "............!..."
        .byte $C0,$C6,$C2,$01,$C0,$DD,$C2,$3A,$C0,$E6,$C3,$D7,$C2,$EC,$C1,$18  ; 7420 ".......:........"
        .byte $C1,$10,$C1,$09,$C0,$E6,$C3,$01,$C1,$F0,$C1,$38,$C2,$05,$C1,$16  ; 7430 "...........8...."
        .byte $8E,$00,$02,$C1,$E1,$8E,$00,$02,$C2,$5F,$C1,$FE,$86,$00,$02,$C0  ; 7440 "........._......"
        .byte $58,$D6,$F0,$BF,$00,$02,$C4,$01,$C3,$0A,$C5,$F9,$86,$09,$01,$C6  ; 7450 "X..............."
        .byte $0B,$C1,$D6,$C5,$E7,$C2,$0F,$80,$CA,$01,$C1,$1A,$C1,$14,$83,$F2  ; 7460 "................"
        .byte $01,$C3,$13,$C0,$EA,$C8,$FF,$C1,$2F,$C0,$07,$C2,$0A,$8F,$00,$02  ; 7470 "......../......."
        .byte $C1,$E1,$8F,$00,$02,$C1,$FF,$C2,$06,$86,$00,$02,$9B,$00,$01,$FF  ; 7480 "................"
        .byte $01,$01,$04,$C9,$0D,$01,$0D,$D1,$22,$C0,$99,$C6,$09,$C9,$16,$C0  ; 7490 "........"......."
        .byte $03,$C3,$40,$02,$0D,$0D,$C4,$12,$C0,$04,$C3,$09,$C2,$05,$C6,$40  ; 74A0 "..@............@"
        .byte $C4,$38,$02,$0B,$0B,$C9,$58,$C3,$37,$02,$09,$0C,$CF,$18,$01,$06  ; 74B0 ".8....X.7......."
        .byte $C6,$09,$C1,$1A,$04,$01,$01,$01,$03,$D5,$E6,$FF,$01,$FF,$01,$01  ; 74C0 "................"
        .byte $4B,$E6,$2A,$02,$5D,$5E,$D3,$18,$02,$7C,$7D,$CB,$10,$01,$9D,$C5  ; 74D0 "K.*.]^...|}....."
        .byte $09,$03,$95,$96,$97,$D2,$A0,$FF,$01,$09,$07,$00,$00,$31,$5B,$7A  ; 74E0 ".............1[z"
        .byte $94,$AC,$AE,$C0,$0D,$08,$00,$32,$5C,$7B,$95,$AC,$AE,$01,$C0,$0A  ; 74F0 ".......2\{......"
        .byte $04,$33,$5D,$7C,$96,$C1,$14,$06,$04,$00,$34,$5E,$7D,$97,$C1,$1E  ; 7500 ".3]|......4^}..."
        .byte $08,$00,$01,$31,$5F,$7A,$94,$00,$AF,$C0,$13,$0C,$00,$32,$60,$7B  ; 7510 "...1_z.......2`{"
        .byte $95,$00,$AF,$00,$08,$12,$1E,$35,$C0,$28,$C0,$32,$18,$09,$13,$1F  ; 7520 ".......5.(.2...."
        .byte $36,$61,$7E,$98,$AC,$AE,$00,$0A,$14,$20,$37,$62,$7F,$99,$AC,$AE  ; 7530 "6a~...... 7b...."
        .byte $00,$0B,$15,$21,$38,$C0,$50,$C3,$5A,$01,$39,$C0,$28,$C0,$32,$80  ; 7540 "...!8.P.Z.9.(.2."
        .byte $69,$09,$C1,$50,$C0,$0A,$C0,$01,$04,$3A,$63,$80,$9A,$C1,$6E,$06  ; 7550 "i..P.....:c...n."
        .byte $00,$22,$3B,$64,$81,$9B,$C1,$28,$06,$00,$23,$3C,$65,$82,$9C,$C1  ; 7560 ".";d...(..#<e..."
        .byte $0A,$06,$06,$24,$3D,$66,$83,$9E,$C1,$0A,$03,$01,$25,$3E,$C0,$28  ; 7570 "...$=f......%>.("
        .byte $C3,$46,$02,$3F,$67,$C2,$28,$C4,$A0,$C2,$0A,$C6,$A0,$06,$16,$26  ; 7580 ".F.?g.(........&"
        .byte $40,$68,$84,$9F,$C1,$0A,$03,$17,$27,$32,$C4,$78,$02,$18,$28,$C5  ; 7590 "@h......'2.x..(."
        .byte $28,$08,$16,$29,$41,$69,$85,$A0,$00,$AF,$C0,$DC,$C0,$F0,$C1,$C8  ; 75A0 "(..)Ai.........."
        .byte $12,$02,$00,$19,$00,$42,$6A,$86,$A1,$00,$AF,$03,$0C,$19,$00,$43  ; 75B0 ".....Bj........C"
        .byte $6B,$87,$A2,$C0,$0A,$C0,$14,$C5,$A0,$06,$01,$00,$44,$6C,$6C,$6C  ; 75C0 "k...........Dlll"
        .byte $C3,$AA,$02,$45,$5C,$C1,$F0,$C0,$F9,$02,$00,$46,$C0,$C8,$C3,$14  ; 75D0 "...E\......F...."
        .byte $04,$47,$6D,$6D,$6D,$C3,$0A,$01,$48,$C0,$50,$C1,$0A,$01,$11,$82  ; 75E0 ".Gmmm...H.P....."
        .byte $40,$01,$C2,$3C,$C0,$A0,$C1,$28,$06,$00,$0D,$1A,$2A,$49,$6E,$C2  ; 75F0 "@..<...(....*In."
        .byte $A0,$19,$0E,$1B,$2B,$4A,$6F,$88,$A3,$AC,$AE,$00,$0F,$1C,$2C,$4C  ; 7600 "....+Jo.......,L"
        .byte $70,$89,$A4,$AC,$AE,$00,$10,$1D,$2D,$4D,$71,$CD,$C8,$89,$90,$01  ; 7610 "p.......-Mq....."
        .byte $01,$4E,$C4,$C8,$10,$05,$00,$3A,$72,$8A,$9C,$AC,$AE,$00,$03,$00  ; 7620 ".N.....:r......."
        .byte $22,$3B,$66,$83,$9D,$C2,$1E,$02,$2E,$3C,$84,$18,$01,$03,$0C,$2F  ; 7630 "";f......<...../"
        .byte $3D,$85,$18,$01,$03,$30,$3E,$72,$81,$40,$01,$81,$27,$03,$04,$3F  ; 7640 "=....0>r.@..'..?"
        .byte $66,$8B,$9D,$C2,$3C,$C6,$50,$06,$16,$26,$4F,$73,$8C,$A5,$C0,$0A  ; 7650 "f...<.P..&Os...."
        .byte $04,$06,$17,$27,$50,$C0,$A0,$83,$22,$01,$C5,$78,$06,$16,$29,$51  ; 7660 "...'P..."..x..)Q"
        .byte $74,$8D,$A6,$C3,$78,$04,$32,$60,$8B,$A7,$C0,$0A,$04,$11,$00,$00  ; 7670 "t...x.2`........"
        .byte $52,$82,$90,$01,$C0,$45,$03,$00,$53,$75,$C1,$78,$01,$01,$C7,$A0  ; 7680 "R....E..Su.x...."
        .byte $C0,$0B,$06,$54,$6C,$6C,$6C,$AC,$AE,$C0,$1D,$06,$00,$46,$76,$8E  ; 7690 "...Tlll......Fv."
        .byte $A8,$AD,$C1,$3C,$06,$01,$46,$77,$8F,$A9,$AD,$C2,$46,$01,$55,$80  ; 76A0 "...<..Fw....F.U."
        .byte $22,$01,$87,$58,$02,$8D,$B8,$01,$01,$56,$C2,$78,$81,$44,$02,$01  ; 76B0 ""..X.....V.x.D.."
        .byte $48,$C3,$50,$80,$44,$02,$04,$57,$78,$90,$AA,$83,$44,$02,$04,$58  ; 76C0 "H.P.D..Wx...D..X"
        .byte $79,$91,$AB,$83,$44,$02,$01,$59,$C2,$A0,$81,$3A,$02,$C4,$C8,$80  ; 76D0 "y...D..Y...:...."
        .byte $95,$02,$C6,$50,$80,$18,$01,$C3,$A0,$83,$18,$01,$84,$44,$02,$85  ; 76E0 "...P.........D.."
        .byte $30,$02,$01,$24,$86,$18,$01,$02,$25,$5A,$C3,$28,$C0,$D3,$01,$5A  ; 76F0 "0..$....%Z.(...Z"
        .byte $C2,$28,$82,$B8,$01,$C6,$50,$04,$42,$6A,$92,$A1,$C2,$C8,$08,$00  ; 7700 ".(....P.Bj......"
        .byte $43,$6B,$93,$A2,$AC,$AE,$06,$87,$90,$01,$F7,$01,$FF,$01,$FF,$01  ; 7710 "Ck.............."
        .byte $FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01  ; 7720 "................"
        .byte $FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01  ; 7730 "................"
        .byte $06,$00,$06,$09,$22,$2C,$33,$D8,$20,$04,$07,$03,$03,$07,$9A,$75  ; 7740 "....",3. ......u"
        .byte $09,$04,$09,$09,$02,$01,$D8,$1F,$14,$50,$08,$09,$05,$0D,$08,$05  ; 7750 ".........P......"
        .byte $0E,$0D,$3A,$9B,$9C,$2D,$2E,$0E,$06,$02,$00,$B2,$DA,$CA,$22,$0C  ; 7760 "..:..-........"."
        .byte $00,$C4,$03,$FC,$03,$7C,$04,$00,$08,$08,$03,$70,$F0,$C0,$00,$01  ; 7770 ".....|.....p...."
        .byte $00,$C8,$01,$09,$02,$AA,$80,$08,$00,$20,$23,$C3,$C8,$C0,$03,$06  ; 7780 "......... #....."
        .byte $20,$00,$08,$20,$FF,$08,$C0,$0F,$C0,$15,$02,$00,$28,$C2,$1B,$0E  ; 7790 " .. ........(..."
        .byte $82,$20,$20,$82,$08,$30,$82,$0C,$00,$AA,$00,$02,$00,$80,$C0,$03  ; 77A0 ".  ..0.........."
        .byte $03,$0F,$00,$F0,$C4,$3F,$CC,$46,$C0,$3D,$C0,$43,$03,$83,$C3,$C2  ; 77B0 ".....?.F.=.C...."
        .byte $C1,$09,$02,$FF,$C8,$C3,$43,$03,$0A,$AA,$A0,$C6,$40,$03,$00,$82  ; 77C0 "......C.....@..."
        .byte $00,$C4,$40,$FB,$80,$FF,$80,$21,$50,$00,$05,$65,$00,$59,$6A,$96  ; 77D0 "..@....!P..e.Yj."
        .byte $A9,$1A,$BE,$A4,$06,$BE,$90,$01,$FF,$40,$01,$D7,$40,$00,$7D,$00  ; 77E0 ".........@..@.}."
        .byte $00,$69,$00,$01,$A6,$40,$00,$41,$00,$DD,$01,$02,$55,$00,$C3,$34  ; 77F0 ".i...@.A....U..4"
        .byte $12,$15,$7D,$54,$6A,$69,$A9,$69,$69,$69,$64,$69,$19,$50,$69,$45  ; 7800 "..}Tji.iiidi.PiE"
        .byte $00,$14,$00,$E1,$01,$DA,$80,$01,$9A,$F5,$80,$03,$51,$69,$05,$C0  ; 7810 "............Qi.."
        .byte $80,$E3,$01,$E0,$61,$1B,$05,$A9,$50,$1A,$FA,$A4,$1B,$EA,$A4,$6A  ; 7820 "....a...P......j"
        .byte $79,$E9,$6A,$59,$69,$6A,$AA,$AA,$69,$FF,$69,$1A,$AA,$A9,$05,$55  ; 7830 "y.jYij..i.i....U"
        .byte $50,$DD,$9B,$02,$AA,$90,$C0,$D5,$18,$06,$FA,$90,$06,$9E,$70,$06  ; 7840 "P.............p."
        .byte $96,$50,$06,$AA,$90,$06,$7D,$90,$06,$AA,$A4,$01,$AA,$40,$04,$69  ; 7850 ".P....}......@.i"
        .byte $10,$C0,$A4,$E2,$80,$18,$05,$6A,$50,$1A,$AF,$A4,$1A,$AB,$E4,$6B  ; 7860 ".......jP......k"
        .byte $6D,$A9,$69,$65,$A9,$AA,$AA,$A9,$69,$FF,$69,$6A,$AA,$A4,$DF,$80  ; 7870 "m.ie....i.ij...."
        .byte $03,$06,$AA,$40,$C1,$80,$08,$AF,$90,$0D,$B6,$90,$05,$96,$90,$C3  ; 7880 "...@............"
        .byte $80,$03,$1A,$AA,$90,$D1,$80,$10,$0C,$00,$03,$2A,$30,$00,$BE,$00  ; 7890 "...........*0..."
        .byte $02,$BE,$80,$01,$55,$40,$06,$AA,$81,$8C,$01,$80,$86,$01,$C0,$03  ; 78A0 "....U@.........."
        .byte $08,$01,$E9,$40,$07,$AA,$90,$07,$96,$C2,$03,$C0,$18,$01,$EA,$C1  ; 78B0 "...@............"
        .byte $18,$C0,$06,$CA,$80,$01,$03,$C0,$04,$06,$28,$30,$02,$AE,$00,$00  ; 78C0 "..........(0...."
        .byte $F3,$40,$06,$00,$30,$00,$0C,$A8,$C0,$D3,$80,$01,$6B,$C0,$0F,$03  ; 78D0 ".@..0.......k..."
        .byte $D0,$06,$96,$C1,$03,$C0,$09,$02,$01,$AB,$C1,$40,$C0,$06,$CA,$40  ; 78E0 "...........@...@"
        .byte $0C,$00,$00,$C0,$0C,$28,$00,$00,$BA,$80,$02,$BE,$00,$E8,$40,$0A  ; 78F0 ".....(........@."
        .byte $7F,$FF,$FD,$15,$55,$54,$07,$00,$D0,$07,$C0,$19,$01,$EB,$81,$7A  ; 7900 "....UT.........z"
        .byte $02,$C0,$06,$02,$07,$28,$C1,$0F,$C0,$18,$C3,$1E,$C0,$28,$03,$17  ; 7910 ".....(.......(.."
        .byte $D7,$D4,$C0,$03,$C0,$0C,$31,$69,$7D,$69,$6A,$D7,$A9,$7A,$96,$AD  ; 7920 "......1i}ij..z.."
        .byte $76,$AA,$9D,$06,$AA,$90,$00,$06,$BA,$90,$1A,$BA,$A4,$1A,$FA,$A9  ; 7930 "v..............."
        .byte $6A,$BA,$A9,$6B,$AA,$E9,$6A,$AB,$A9,$6A,$EA,$B9,$6A,$AA,$AA,$6B  ; 7940 "j..k..j..j..j..k"
        .byte $AB,$A9,$6A,$AA,$A9,$7B,$BB,$B9,$C0,$34,$98,$A4,$01,$C4,$80,$C0  ; 7950 "..j..{...4......"
        .byte $6E,$C7,$80,$04,$CB,$40,$07,$08,$CA,$80,$18,$C5,$55,$53,$D6,$55  ; 7960 "n....@......US.U"
        .byte $97,$D6,$96,$97,$75,$55,$5D,$79,$7D,$6D,$1A,$D7,$A4,$06,$A6,$90  ; 7970 "....uU]y}m......"
        .byte $01,$AA,$90,$E5,$80,$9B,$80,$03,$28,$44,$65,$01,$99,$69,$41,$A9  ; 7980 "........(De..iA."
        .byte $1A,$A5,$DA,$1A,$69,$AA,$06,$9A,$5F,$05,$AA,$69,$41,$6A,$F4,$50  ; 7990 "....i..._..iAj.P"
        .byte $6A,$F4,$65,$AA,$F4,$1A,$AA,$D0,$05,$6A,$64,$00,$64,$64,$00,$50  ; 79A0 "j.e......jd.dd.P"
        .byte $14,$D5,$42,$23,$44,$00,$01,$99,$00,$01,$A9,$01,$55,$DA,$06,$A9  ; 79B0 "..B#D.......U..."
        .byte $AA,$1A,$A6,$9F,$69,$A5,$69,$59,$A6,$B4,$46,$96,$F4,$56,$6A,$B4  ; 79C0 "....i.iY..F..Vj."
        .byte $65,$AA,$B4,$1A,$9A,$40,$05,$D8,$40,$2A,$11,$00,$05,$66,$40,$59  ; 79D0 "e....@..@*...f@Y"
        .byte $6A,$41,$69,$A7,$5A,$A4,$AA,$69,$A4,$F5,$A6,$90,$69,$AA,$50,$1F  ; 79E0 "jAi.Z..i....i.P."
        .byte $A9,$41,$1F,$A9,$05,$1F,$AA,$59,$07,$AA,$A4,$19,$A9,$50,$19,$19  ; 79F0 ".A.....Y.....P.."
        .byte $00,$14,$05,$00,$D4,$40,$26,$00,$00,$66,$40,$00,$6A,$40,$00,$A7  ; 7A00 ".....@&..f@.j@.."
        .byte $55,$40,$AA,$6A,$90,$F6,$9A,$A4,$69,$5A,$69,$1E,$9A,$65,$1F,$96  ; 7A10 "U@.j....iZi..e.."
        .byte $91,$1E,$A9,$95,$1E,$AA,$59,$01,$A6,$A4,$19,$19,$50,$C0,$40,$D4  ; 7A20 "......Y.....P.@."
        .byte $01,$60,$06,$6D,$00,$41,$AD,$01,$91,$AD,$01,$A6,$AD,$01,$A9,$AD  ; 7A30 ".`.m.A.........."
        .byte $01,$A9,$6B,$16,$AA,$6B,$05,$5A,$9B,$06,$95,$A7,$51,$AA,$57,$A4  ; 7A40 "..k..k.Z....Q.W."
        .byte $6A,$A7,$A4,$1A,$6A,$64,$05,$6A,$64,$01,$AA,$64,$16,$AA,$69,$6A  ; 7A50 "j...jd.jd..d..ij"
        .byte $AA,$6A,$AA,$AF,$1A,$AA,$AA,$06,$A9,$5A,$01,$54,$06,$00,$00,$01  ; 7A60 ".j.......Z.T...."
        .byte $00,$40,$00,$00,$50,$10,$00,$64,$75,$00,$64,$1F,$50,$64,$1A,$A4  ; 7A70 ".@..P..du.d.Pd.."
        .byte $65,$6B,$A9,$66,$6A,$A4,$66,$AA,$50,$A5,$AA,$A4,$A9,$A5,$50,$AA  ; 7A80 "ek.fj.f.P.....P."
        .byte $B4,$00,$C1,$03,$03,$D0,$00,$AB,$C0,$03,$06,$40,$00,$FD,$00,$00  ; 7A90 "...........@...."
        .byte $F9,$81,$91,$02,$03,$00,$1A,$40,$C1,$03,$C3,$94,$C0,$46,$24,$04  ; 7AA0 ".......@.....F$."
        .byte $00,$17,$59,$00,$67,$D5,$05,$1A,$D6,$06,$5A,$B6,$06,$96,$B5,$06  ; 7AB0 "..Y.g.....Z....."
        .byte $A9,$6D,$06,$AA,$5F,$1A,$AA,$97,$55,$55,$57,$A6,$AA,$AA,$65,$6A  ; 7AC0 ".m.._...UUW...ej"
        .byte $6A,$64,$15,$D3,$80,$C1,$40,$16,$00,$10,$00,$00,$75,$00,$00,$1F  ; 7AD0 "jd....@.....u..."
        .byte $50,$00,$1A,$A4,$41,$6B,$A9,$96,$6A,$A4,$96,$AA,$50,$95,$E1,$80  ; 7AE0 "P...Ak..j...P..."
        .byte $9C,$9B,$05,$22,$05,$51,$A4,$1A,$A7,$A4,$6A,$57,$65,$A5,$5F,$66  ; 7AF0 "...".Q....jWe._f"
        .byte $56,$5E,$65,$69,$7A,$15,$A5,$BA,$6A,$96,$FF,$1A,$5B,$EA,$06,$6B  ; 7B00 "V^eiz...j...[..k"
        .byte $5A,$01,$17,$46,$00,$01,$CE,$80,$10,$01,$6B,$A9,$06,$6A,$A4,$06  ; 7B10 "Z..F......k..j.."
        .byte $AA,$50,$05,$AA,$A4,$59,$A5,$50,$EA,$E0,$80,$20,$74,$00,$01,$74  ; 7B20 ".P...Y.P... t..t"
        .byte $00,$46,$BD,$00,$51,$AD,$01,$96,$AD,$01,$A5,$AD,$01,$A9,$6D,$06  ; 7B30 ".F..Q.........m."
        .byte $AA,$5B,$15,$6A,$97,$56,$55,$57,$A5,$AA,$97,$A4,$C1,$FD,$97,$80  ; 7B40 ".[.j.VUW........"
        .byte $01,$02,$90,$00,$C4,$03,$1E,$40,$14,$00,$40,$7D,$40,$51,$6A,$90  ; 7B50 ".......@..@}@Qj."
        .byte $66,$6B,$A4,$66,$AA,$A4,$A5,$AA,$F4,$A9,$AA,$F4,$AA,$B6,$90,$AA  ; 7B60 "fk.f............"
        .byte $B5,$90,$AA,$D0,$40,$D6,$80,$C0,$44,$30,$00,$04,$05,$00,$5D,$19  ; 7B70 "....@...D0....]."
        .byte $05,$F4,$19,$1A,$A4,$19,$6A,$E9,$59,$1A,$A9,$99,$05,$AA,$99,$1A  ; 7B80 "......j.Y......."
        .byte $AA,$5A,$05,$5A,$6A,$00,$1E,$AA,$00,$1E,$AA,$00,$07,$AA,$00,$07  ; 7B90 ".Z.Zj..........."
        .byte $EA,$00,$01,$EA,$00,$00,$7F,$00,$00,$6F,$C1,$42,$02,$01,$A4,$C1  ; 7BA0 ".........o.B...."
        .byte $03,$40,$00,$50,$00,$79,$90,$00,$7A,$41,$00,$7A,$46,$40,$7A,$9A  ; 7BB0 ".@.P.y..zA.zF@z."
        .byte $40,$7A,$6A,$40,$E9,$6A,$40,$E9,$AA,$94,$E6,$A5,$50,$DA,$56,$90  ; 7BC0 "@zj@.j@.....P.V."
        .byte $D5,$AA,$45,$DA,$A9,$1A,$A9,$A4,$1A,$A9,$50,$19,$AA,$40,$19,$AA  ; 7BD0 "..E.......P..@.."
        .byte $94,$19,$AA,$A9,$69,$FA,$AA,$A9,$AA,$AA,$A4,$A5,$6A,$90,$90,$15  ; 7BE0 "....i.......j..."
        .byte $40,$40,$83,$69,$01,$18,$00,$04,$00,$00,$5D,$00,$05,$F4,$00,$1A  ; 7BF0 "@@.i......]....."
        .byte $A4,$00,$6A,$E9,$41,$1A,$A9,$96,$05,$AA,$96,$1A,$AA,$56,$E1,$80  ; 7C00 "..j.A........V.."
        .byte $C1,$3F,$26,$10,$40,$00,$65,$D4,$00,$57,$D9,$00,$97,$A4,$50,$9E  ; 7C10 ".?&.@.e..W....P."
        .byte $A5,$90,$5E,$96,$90,$79,$6A,$90,$F5,$AA,$90,$D6,$AA,$A4,$D5,$55  ; 7C20 "..^..yj........U"
        .byte $55,$AA,$AA,$9A,$A9,$A9,$59,$AA,$54,$E5,$80,$10,$40,$1A,$A9,$90  ; 7C30 "U.....Y.T...@..."
        .byte $05,$AA,$90,$1A,$AA,$50,$05,$5A,$65,$00,$1E,$AB,$DC,$80,$D8,$01  ; 7C40 ".....P.Ze......."
        .byte $21,$45,$50,$05,$DA,$A4,$1A,$D5,$A9,$1A,$F5,$5A,$59,$B5,$95,$99  ; 7C50 "!EP........ZY..."
        .byte $AD,$69,$59,$AE,$5A,$54,$FF,$96,$A9,$AB,$E5,$A4,$A5,$E9,$90,$91  ; 7C60 ".iY.ZT.........."
        .byte $D4,$40,$C3,$81,$01,$06,$C4,$03,$1B,$14,$01,$01,$7D,$01,$06,$A9  ; 7C70 ".@..........}..."
        .byte $45,$1A,$E9,$99,$1A,$AA,$99,$1F,$AA,$5A,$1F,$AA,$6A,$06,$9E,$AA  ; 7C80 "E........Z..j..."
        .byte $06,$5E,$AA,$01,$D8,$80,$26,$1D,$00,$00,$1D,$40,$00,$7E,$91,$00  ; 7C90 ".^....&....@.~.."
        .byte $7A,$45,$00,$7A,$96,$40,$7A,$5A,$40,$79,$6A,$40,$E5,$AA,$90,$D6  ; 7CA0 "zE.z.@zZ@yj@...."
        .byte $A9,$54,$D5,$55,$95,$D6,$AA,$5A,$A9,$A9,$1A,$A9,$54,$97,$80,$01  ; 7CB0 ".T.U...Z....T..."
        .byte $00,$1C,$AA,$AA,$AB,$AB,$AF,$AF,$FF,$FD,$B5,$F5,$F5,$D5,$D5,$D7  ; 7CC0 "................"
        .byte $F7,$FF,$AA,$AA,$AA,$FF,$FF,$FF,$55,$57,$5F,$5F,$7F,$7F,$C0,$09  ; 7CD0 "........UW__...."
        .byte $C0,$10,$07,$EA,$EA,$FA,$FA,$FF,$FF,$FE,$C0,$0D,$C3,$10,$C1,$32  ; 7CE0 "...............2"
        .byte $20,$AF,$BF,$BD,$BD,$B5,$F5,$F5,$F5,$D5,$FF,$AA,$BA,$BF,$FF,$FF  ; 7CF0 " ..............."
        .byte $F5,$D5,$55,$55,$55,$55,$57,$57,$5F,$5F,$FF,$AA,$AE,$FE,$FF,$FF  ; 7D00 "..UUUUWW__......"
        .byte $5F,$C1,$3E,$C5,$30,$C1,$42,$01,$FB,$C1,$0B,$03,$FD,$FD,$F5,$C0  ; 7D10 "_.>.0.B........."
        .byte $60,$C1,$01,$C0,$25,$02,$FE,$FF,$C3,$23,$01,$00,$FF,$01,$FF,$01  ; 7D20 "`...%....#......"
        .byte $0A,$00,$2D,$3F,$3F,$00,$0F,$0D,$06,$05,$01,$C6,$12,$02,$3F,$0C  ; 7D30 "..-??.........?."
        .byte $C1,$01,$01,$BE,$C0,$A1,$0F,$FF,$EF,$F7,$7B,$BD,$DE,$EF,$B7,$3B  ; 7D40 "..........{....;"
        .byte $15,$06,$02,$02,$00,$FF,$C2,$18,$01,$DF,$C1,$18,$C0,$16,$C2,$1B  ; 7D50 "................"
        .byte $03,$E9,$F0,$58,$C4,$36,$0C,$00,$6D,$FF,$FF,$00,$FC,$DC,$EC,$E0  ; 7D60 "...X.6..m......."
        .byte $60,$A0,$C0,$DF,$75,$12,$03,$07,$07,$07,$07,$03,$00,$00,$5B,$7F  ; 7D70 "`...u.........[."
        .byte $7F,$00,$1F,$1D,$0E,$0B,$03,$01,$C2,$7F,$03,$60,$FC,$FE,$C0,$01  ; 7D80 "...........`...."
        .byte $04,$FC,$60,$60,$6D,$C2,$7D,$06,$F7,$78,$BC,$DC,$60,$20,$C8,$38  ; 7D90 "..``m.}..x..` .8"
        .byte $06,$00,$A0,$E0,$E0,$00,$80,$C0,$02,$D0,$01,$FF,$01,$09,$06,$06  ; 7DA0 "................"
        .byte $0D,$0C,$1D,$1D,$3C,$3D,$3D,$C2,$03,$84,$A0,$01,$08,$02,$07,$07  ; 7DB0 "....<==........."
        .byte $0E,$0E,$1E,$1E,$3E,$C4,$01,$03,$BE,$3E,$BE,$C4,$03,$86,$C0,$01  ; 7DC0 "....>....>......"
        .byte $08,$00,$80,$00,$C0,$80,$60,$C0,$A0,$C2,$03,$0A,$A1,$61,$C1,$A3  ; 7DD0 "......`......a.."
        .byte $63,$C7,$A7,$67,$C7,$A7,$8C,$E0,$01,$06,$01,$01,$03,$03,$07,$87  ; 7DE0 "c..g............"
        .byte $C1,$01,$04,$A7,$A7,$97,$B7,$C0,$03,$C9,$20,$09,$40,$E0,$E0,$D0  ; 7DF0 ".......... .@..."
        .byte $D0,$C8,$D8,$D4,$CC,$C5,$03,$03,$CD,$D9,$D5,$CF,$40,$C2,$01,$09  ; 7E00 "............@..."
        .byte $63,$63,$43,$D3,$D3,$C3,$DB,$D3,$CB,$C5,$20,$0C,$00,$30,$30,$70  ; 7E10 "ccC....... ..00p"
        .byte $70,$F0,$F4,$F4,$F2,$F6,$F5,$F3,$C9,$03,$8F,$60,$02,$10,$00,$08  ; 7E20 "p..........`...."
        .byte $08,$1C,$18,$18,$38,$3A,$7A,$79,$7B,$7A,$79,$7B,$FF,$FF,$00,$01  ; 7E30 "....8:zy{zy{...."
        .byte $00,$D7,$01,$31,$03,$06,$0E,$0A,$1A,$2D,$E5,$A4,$B0,$90,$93,$C3  ; 7E40 "...1.....-......"
        .byte $47,$08,$00,$20,$60,$C0,$40,$80,$00,$01,$01,$04,$02,$0F,$3F,$7E  ; 7E50 "G.. `.@.......?~"
        .byte $F9,$07,$3F,$F4,$FF,$5E,$F3,$FE,$7A,$CF,$49,$7E,$DE,$FB,$AC,$B0  ; 7E60 "..?..^..z.I~...."
        .byte $40,$2A,$A4,$90,$40,$C1,$35,$01,$95,$C4,$3D,$03,$97,$0D,$01,$C2  ; 7E70 "@*..@.5...=....."
        .byte $08,$18,$D5,$75,$AC,$B9,$6D,$2F,$1B,$0B,$AA,$2B,$8A,$82,$80,$A2  ; 7E80 "...u..m/...+...."
        .byte $88,$E0,$00,$00,$80,$E0,$B0,$B8,$AC,$2E,$CA,$78,$FF,$01,$FF,$01  ; 7E90 "...........x...."
        .byte $FF,$01,$31,$01,$09,$03,$02,$02,$10,$50,$C0,$C0,$C0,$81,$91,$B3  ; 7EA0 "..1......P......"
        .byte $3B,$3B,$69,$69,$ED,$A7,$AE,$BB,$4F,$18,$2C,$E0,$B0,$91,$4F,$ED  ; 7EB0 ";;ii....O.,...O."
        .byte $01,$03,$0F,$2C,$B5,$D1,$BD,$BD,$DC,$5D,$6E,$5E,$DB,$F8,$EC,$B0  ; 7EC0 "...,.....]n^...."
        .byte $DC,$70,$40,$80,$C0,$34,$01,$20,$C1,$39,$04,$08,$02,$81,$03,$C1  ; 7ED0 ".p@..4. .9......"
        .byte $08,$0C,$80,$20,$A8,$E4,$00,$00,$40,$50,$54,$34,$3C,$3C,$C3,$54  ; 7EE0 "... ....@PT4<<.T"
        .byte $18,$00,$B0,$0E,$0E,$06,$02,$03,$03,$03,$01,$D4,$D0,$F4,$B1,$A4  ; 7EF0 "................"
        .byte $9C,$DC,$FD,$0B,$0B,$03,$02,$02,$02,$C1,$2E,$06,$80,$C0,$C0,$E0  ; 7F00 "................"
        .byte $F0,$B0,$D4,$B7,$FF,$01,$23,$0F,$09,$0B,$0C,$0C,$00,$00,$00,$FF  ; 7F10 "......#........."
        .byte $99,$2F,$2C,$2C,$EC,$2C,$00,$AA,$D6,$E4,$B4,$34,$34,$35,$00,$3F  ; 7F20 "./,,.,.....445.?"
        .byte $14  ; 7F30 "."
str_7F31:
        .text "((((X"
        .byte 0
        .byte $BF,$D5,$18,$C0,$01,$06,$15,$00,$E0,$60,$E0,$A0,$C0,$8B,$C0,$71  ; 7F37 ".........`.....q"
        .byte $FF,$01,$40,$00,$83,$2D,$EE,$6A,$6E,$6A,$6A,$6B,$AA,$AD,$AA,$AB  ; 7F47 "..@..-.jnjjk...."
        .byte $AF,$B7,$FE,$AB,$D4,$00,$6D,$62,$FE,$F5,$5E,$80,$00,$00,$92,$7A  ; 7F57 "......mb..^....z"
        .byte $E9,$B0,$40,$00,$00,$00,$40,$C0,$00,$03,$0F,$0C,$08,$3C,$00,$09  ; 7F67 "..@...@......<.."
        .byte $57,$4A,$08,$20,$08,$02,$00,$00,$D8,$A1,$44,$10,$00,$00,$79,$3A  ; 7F77 "WJ. ......D...y:"
        .byte $16,$05,$04,$C0,$20,$30,$2C,$04,$C0,$C0,$C0,$E0,$A0,$20,$B0,$72  ; 7F87 ".... 0,...... .r"
        .byte $23,$22,$20,$00,$00,$10,$00,$00,$C0,$C0,$D0,$20,$0C,$00,$D3,$A3  ; 7F97 "#" ........ ...."
        .byte $AD,$F7,$65,$2D,$3F,$1B,$04,$40,$C4,$91,$65,$39,$4F,$BE,$B0,$38  ; 7FA7 "..e-?..@..e9O..8"
        .byte $2C,$2C,$8C,$8E,$8E,$EB,$DB,$B4,$FF,$01,$02,$1C,$18,$C0,$02,$21  ; 7FB7 ",,.............!"
        .byte $D8,$54,$00,$26,$34,$24,$34,$34,$14,$16,$00,$D4,$34,$14,$34,$14  ; 7FC7 ".T.&4$44....4.4."
        .byte $14,$16,$00,$1F,$10,$18,$18,$18,$95,$DD,$00,$80,$80,$00,$30,$F0  ; 7FD7 "..............0."
        .byte $60,$B9,$3F,$01,$10,$00,$01,$07,$06,$06,$0E,$7A,$6B,$EC,$A4,$90  ; 7FE7 "`.?........zk..."
        .byte $80,$C0,$00,$D0,$40,$CA,$1C,$02,$0B,$00,$82,$5A,$02,$11,$0C,$0F  ; 7FF7 "....@......Z...."
        .byte $00,$02,$0A,$26,$28,$20,$A0,$40,$D0,$40,$0F,$30,$2C,$10,$D0,$82  ; 8007 "...&( .@.@.0,..."
        .byte $38,$02,$4C,$00,$02,$09,$27,$00,$00,$00,$A2,$AA,$65,$5F,$7F,$08  ; 8017 "8.L...'.....e_.."
        .byte $00,$A8,$A0,$A8,$68,$D2,$F6,$05,$07,$15,$3F,$7F,$7B,$EE,$FA,$44  ; 8027 "....h.....?.{..D"
        .byte $55,$D5,$FF,$FF,$FF,$EF,$BF,$00,$00,$82,$62,$58,$7A,$D9,$F6,$06  ; 8037 "U.........bXz..."
        .byte $09,$01,$03,$00,$30,$C0,$CC,$AB,$A6,$8C,$6F,$99,$16,$35,$09,$95  ; 8047 "....0.....o..5.."
        .byte $E5,$ED,$F9,$AF,$A6,$7F,$BA,$00,$40,$80,$80,$50,$90,$D0,$F0,$CD  ; 8057 "........@..P...."
        .byte $95,$02,$0D,$03,$C3,$08,$10,$55,$95,$E5,$39,$3D,$3E,$3E,$3F,$95  ; 8067 ".......U..9=>>?."
        .byte $57,$6C,$6C,$AC,$AC,$AC,$68,$C6,$EA,$09,$30,$10,$18,$18,$9C,$D4  ; 8077 "Wll...h...0....."
        .byte $54,$0E,$01,$C3,$0F,$10,$59,$95,$E5,$27,$27,$2B,$1B,$D8,$5C,$70  ; 8087 "T.....Y..''+..\p"
        .byte $C0,$FF,$25,$39,$09,$0A,$C0,$13,$0C,$B3,$71,$C2,$C2,$C2,$00,$00  ; 8097 "..%9......q....."
        .byte $00,$BF,$55,$6A,$80,$C1,$23,$06,$AA,$95,$E7,$1B,$DB,$00,$80,$D1  ; 80A7 "..Uj..#........."
        .byte $01,$C2,$0E,$04,$00,$08,$24,$24,$80,$49,$01,$C8,$73,$0D,$95  ; 80B7 "......$$.I..s.."
str_80C6:
        .text "%:::"
        .byte 0
        .byte $00,$00,$56,$E9,$FE,$C3,$C3,$C1,$11,$13,$40,$60,$9C,$98,$00,$AA  ; 80CB "..V.......@`...."
        .byte $D5  ; 80DB "."
str_80DC:
        .text "5-///"
        .byte 0
        .byte $A0,$55,$F5,$AF,$C3,$C2,$C0,$7F,$06,$00,$70,$50,$98,$97,$E6,$C6  ; 80E2 ".U........pP...."
        .byte $A8,$04,$07,$07,$06,$24,$80,$70,$03,$C8,$BC,$60,$00,$03,$3C,$14  ; 80F2 ".....$.p...`..<."
        .byte $18,$06,$06,$09,$05,$8E,$26,$09,$03,$32,$3E,$FE,$2B,$D8,$D8,$EC  ; 8102 "......&..2>.+..."
        .byte $BC,$C0,$02,$0E,$3B,$28,$F0,$C0,$C3,$80,$C0,$C0,$30,$30,$F3,$C3  ; 8112 "....;(......00.."
        .byte $C3,$A5,$97,$97,$5F,$FF,$7F,$7F,$7F,$FF,$FF,$FA,$FF,$FF,$BB,$FE  ; 8122 "...._..........."
        .byte $BB,$FF,$FF,$EE,$BB,$AF,$BF,$EB,$BB,$A9,$66,$99,$67,$99,$66,$9A  ; 8132 "..........f.g.f."
        .byte $6A,$99,$77,$9D,$65,$9D,$65,$DD,$75,$FD,$FD,$FD,$BB,$AF,$BF,$AF  ; 8142 "j.w.e.e.u......."
        .byte $AB,$C0,$F0,$B0,$2A,$58,$6E,$4A,$40,$02,$00,$40,$C0,$C3,$06,$C0  ; 8152 "....*XnJ@..@...."
        .byte $34,$AD,$E9,$3A,$06,$C1,$FB,$08,$DC,$E4,$A4,$7F,$99,$27,$3B,$0A  ; 8162 "4..:.........';."
        .byte $83,$D2,$03,$02,$E0,$50,$8D,$87,$03,$20,$0F,$0F,$0D,$07,$0B,$0B  ; 8172 ".....P... ......"
        .byte $03,$03,$54,$54,$54,$56,$D6,$D7,$D5,$D5,$00,$00,$03,$02,$01,$01  ; 8182 "..TTTV.........."
        .byte $01,$0D,$98,$AB,$9B,$AA,$AA,$BA,$FA,$FA,$83,$C8,$01,$0C,$82,$C3  ; 8192 "................"
        .byte $EC,$AC,$AC,$A4,$A4,$B0,$B0,$B0,$0A,$3A,$C3,$02,$08,$C1,$4B,$CA  ; 81A2 ".........:....K."
        .byte $40,$40,$C0,$C0,$40,$C1,$30,$0C,$01,$0D,$09,$0A,$9C,$6C,$6C,$70  ; 81B2 "@@..@.0......llp"
        .byte $B0,$F0,$C0,$C0,$C3,$E1,$0A,$01,$01,$95,$D5,$75,$75,$65,$4D,$CD  ; 81C2 "...........uueM."
        .byte $CD,$C2,$77,$04,$40,$40,$60,$3A,$C4,$01,$01,$80,$C0,$01,$0E,$82  ; 81D2 "..w.@@`:........"
        .byte $83,$81,$A5,$D8,$A8,$A8,$A8,$AC,$7C,$B0,$F0,$25,$35,$C3,$02,$02  ; 81E2 "........|..%5..."
        .byte $C0,$80,$C3,$02,$18,$F5,$35,$39,$3A,$3D,$3A,$3E,$3A,$C0,$80,$40  ; 81F2 "......59:=:>:..@"
        .byte $40,$40,$70,$60,$60,$38,$34,$78,$34,$74,$74,$76,$32,$C5,$B0,$21  ; 8202 "@@p``84x4ttv2..!"
        .byte $0C,$0A,$0B,$0A,$09,$01,$09,$0B,$F0,$11,$43,$1F,$79,$DF,$BA,$BF  ; 8212 "..........C.y..."
        .byte $48,$43,$87,$0E,$AA,$76,$F4,$A8,$8D,$C7,$3C,$30,$C0,$03,$0C,$C0  ; 8222 "HC...v....<0...."
        .byte $09,$C1,$01,$40,$27,$27,$27,$FF,$FF,$FF,$FF,$F7,$F7,$F5,$FF,$FF  ; 8232 "...@'''........."
        .byte $FB,$AE,$BB,$FE,$FB,$FE,$FB,$EE,$BF,$EB,$FF,$BB,$FF,$EE,$BF,$FE  ; 8242 "................"
        .byte $BB,$FF,$BB,$FE,$BF,$EE,$FB,$99,$67,$99,$66,$95,$6A,$99,$76,$5E  ; 8252 "........g.f.j.v^"
        .byte $56,$D5,$77,$D5,$77,$9D,$77,$C2,$E2,$E0,$70,$F0,$70,$68,$70,$80  ; 8262 "V.w.w.w...p.php."
        .byte $40,$02,$28,$0C,$82,$F8,$03,$08,$04,$20,$20,$A0,$B0,$F0,$02,$03  ; 8272 "@.(......  ....."
        .byte $C3,$78,$06,$FC,$76,$DD,$35,$25,$0B,$C1,$0A,$06,$80,$40,$70,$58  ; 8282 ".x..v.5%.....@pX"
        .byte $D6,$25,$C5,$90,$80,$3B,$05,$C0,$2C,$2C,$00,$00,$D5,$D5,$D5,$F5  ; 8292 ".%...;..,,......"
        .byte $F5,$75,$F5,$BD,$0D,$05,$85,$87,$C7,$E7,$F6,$56,$F5,$B5,$35,$3D  ; 82A2 ".u.........V..5="
        .byte $3D,$2D,$2D,$0F,$41,$41,$41,$61,$61,$79,$5D,$55,$90,$90,$80,$80  ; 82B2 "=--.AAAaay]U...."
        .byte $C0,$C0,$C0,$40,$0D,$05,$C3,$02,$40,$40,$40,$40,$C0,$C0,$40,$C2  ; 82C2 "...@....@@@@..@."
        .byte $43,$27,$17,$17,$9F,$5E,$5A,$7C,$78,$C0,$80,$80,$00,$00,$02,$03  ; 82D2 "C'...^Z|x......."
        .byte $01,$01,$09,$0D,$05,$87,$86,$24,$34,$46,$03,$AA,$AA,$55,$01,$01  ; 82E2 ".......$4F...U.."
        .byte $00,$60,$50,$50,$50,$D8,$DC,$DC,$D4,$25,$25,$05,$25,$05,$25,$2D  ; 82F2 ".`PPP....%%.%.%-"
        .byte $25,$AB,$7A,$1E,$0E,$4E,$47,$47,$43,$82,$55,$01,$C0,$1D,$01,$25  ; 8302 "%.z..NGGC.U....%"
        .byte $C4,$01,$01,$C0,$C4,$01,$0C,$25,$25,$25,$37,$35,$17,$17,$17,$60  ; 8312 ".......%%%75...`"
        .byte $60,$E0,$60,$C1,$10,$10,$60,$24,$2C,$2C,$2C,$18,$18,$18,$C0,$00  ; 8322 "`.`...`$,,,....."
        .byte $C0,$30,$00,$30,$00,$00,$82,$DD,$01,$6C,$18,$0C,$0B,$F5,$95,$B0  ; 8332 ".0.0.....l......"
        .byte $55,$65,$6C,$38,$39,$D0,$00,$20,$B8,$90,$30,$B8,$F6,$00,$30,$30  ; 8342 "Uel89.. ..0...00"
        .byte $3C,$08,$04,$00,$00,$1F,$16,$A5,$A9,$00,$0A,$2F,$9F,$FF,$FF,$FF  ; 8352 "<........../...."
        .byte $FF,$7F,$1F,$4E,$5F,$AE,$FF,$AE,$BB,$EF,$BB,$FE,$BF,$9A,$66,$99  ; 8362 "...N_.........f."
        .byte $76,$9D,$66,$9A,$AA,$A9,$67,$99,$66,$99,$66,$AA,$AA,$DD,$77,$9D  ; 8372 "v.f...g.f.f...w."
        .byte $55,$DD,$67,$99,$A7,$9D,$76,$9D,$76,$D9,$77,$55,$56,$A0,$60,$E0  ; 8382 "U.g...v.v.wUV.`."
        .byte $60,$A0,$60,$90,$60,$01,$01,$08,$00,$80,$18,$02,$03,$90,$20,$90  ; 8392 "`.`.`......... ."
        .byte $40,$40,$51,$C1,$8D,$00,$CA,$01,$03,$0C,$0F,$0E,$C4,$0A,$04,$80  ; 83A2 "@@Q............."
        .byte $B0,$60,$30,$80,$A9,$04,$86,$18,$03,$20,$BD,$3D,$3D,$3D,$3D,$3F  ; 83B2 ".`0...... .====?"
        .byte $2F,$27,$A8,$AC,$AC,$A4,$A0,$B0,$B0,$B0,$0F,$0F,$0F,$0B,$09,$03  ; 83C2 "/'.............."
        .byte $01,$03,$55,$57,$D7,$D7,$DE,$D6,$D4,$F4,$85,$D8,$03,$20,$05,$05  ; 83D2 "..UW......... .."
        .byte $25,$17,$DF,$A2,$00,$00,$81,$81,$CD,$45,$57,$20,$00,$00,$BC,$B0  ; 83E2 "%........EW ...."
        .byte $EE,$E5,$FF,$00,$00,$00,$0E,$07,$94,$6B,$FE,$00,$00,$00,$C0,$EB  ; 83F2 ".........k......"
        .byte $02,$D4,$65,$C4,$2C,$80,$BC,$01,$06,$00,$D4,$F6,$D5,$7D,$7D,$C0  ; 8402 "..e.,........}}."
        .byte $0C,$80,$18,$01,$02,$17,$5F,$81,$02,$06,$10,$82,$C0,$40,$50,$20  ; 8412 "......_......@P "
        .byte $00,$00,$DC,$D4,$D4,$F6,$B5,$35,$0D,$0B,$2D,$82,$3E,$01,$02,$65  ; 8422 ".......5..-.>..e"
        .byte $57,$81,$2C,$01,$0D,$C1,$89,$A5,$57,$2B,$EF,$9F,$6F,$7C,$7C,$F0  ; 8432 "W.,.....W+..o||."
        .byte $C0,$80,$C1,$71,$C1,$50,$04,$09,$0F,$0E,$0E,$82,$12,$07,$06,$44  ; 8442 "...q.P.........D"
        .byte $00,$40,$40,$C0,$90,$C0,$94,$C2,$18,$10,$ED,$EB,$C6,$D7,$01,$15  ; 8452 ".@@............."
        .byte $5F,$1F,$E4,$B4,$C1,$11,$14,$00,$04,$00,$80,$08,$05,$81,$47,$07  ; 8462 "_.............G."
        .byte $43,$02,$7C,$FF,$F9,$FC,$ED,$E5,$F7,$B7,$4E,$41,$05,$04,$5D,$FB  ; 8472 "C.|.......NA..]."
        .byte $EF,$D0,$EE,$FA,$57,$01,$00,$B5,$5F,$01,$FF,$FF,$FF,$5F,$AF,$2F  ; 8482 "....W..._...._./"
        .byte $5D,$5F,$FE,$FF,$FF,$F5,$D4,$D1,$D7,$F5,$EA,$AF,$D5,$00,$01,$FF  ; 8492 "]_.............."
        .byte $51,$00,$FA,$5F,$57,$71,$ED,$AB,$E9,$1B,$50,$70,$D8,$78,$D8,$58  ; 84A2 "Q.._Wq....Pp.x.X"
        .byte $DC,$D8,$03,$02,$82,$40,$03,$08,$A1,$AC,$24,$94,$10,$90,$10,$04  ; 84B2 ".....@....$....."
        .byte $C0,$AA,$80,$B6,$01,$06,$30,$F0,$30,$00,$0F,$0C,$C0,$02,$10,$0F  ; 84C2 "......0.0......."
        .byte $3F,$08,$08,$08,$2A,$0A,$2A,$89,$29,$1C,$18,$98,$D0,$D0,$60,$80  ; 84D2 "?...*.*.).....`."
        .byte $E4,$07,$C4,$01,$0C,$0F,$07,$0D,$09,$09,$01,$01,$01,$60,$60,$40  ; 84E2 ".............``@"
        .byte $40,$C0,$CB,$01,$80,$85,$B8,$02,$08,$DC,$5C,$DC,$58,$D0,$90,$90  ; 84F2 "@.........\.X..."
        .byte $10,$8A,$80,$04,$08,$02,$02,$03,$0C,$25,$A2,$73,$80,$C0,$01,$30  ; 8502 ".........%.s...0"
        .byte $00,$05  ; 8512 ".."
str_8514:
        .text "EEMmmo"
        .byte 0
        .byte $50,$10,$00,$00,$F0,$60,$20,$00,$D5,$CA,$CA,$0A,$0A,$0E,$0B,$00  ; 851B "P....` ........."
        .byte $79,$FE,$3E,$0A,$0E,$0E,$0E,$00,$36,$04,$24,$04,$F4,$D4,$04,$00  ; 852B "y.>.....6.$....."
        .byte $D5,$23,$20,$20,$2A,$2A,$23,$80,$21,$07,$C4,$74,$C3,$61,$03,$D5  ; 853B ".#  **#.!..t.a.."
        .byte $5F,$EA,$C2,$08,$02,$5F,$F8,$C0,$8B,$D0,$01,$10,$06,$03,$06,$06  ; 854B "_...._.........."
        .byte $46,$06,$0E,$1A,$84,$B4,$B4,$A5,$A5,$AD,$AD,$AC,$C3,$16,$54,$80  ; 855B "F.............T."
        .byte $C0,$9D,$10,$0B,$0B,$00,$26,$09,$00,$88,$02,$0A,$09,$09,$03,$0B  ; 856B "......&........."
        .byte $03,$03,$A3,$83,$2B,$29,$81,$89,$29,$BE,$BF,$AD,$BD,$BF,$BF,$AE  ; 857B "....+)..)......."
        .byte $AB,$04,$3C,$7C,$B7,$AF,$BF,$FD,$BF,$3A,$1E,$BA,$FB,$FA,$EB,$AF  ; 858B "..<|.....:......"
        .byte $FF,$AD,$AF,$ED,$AF,$FF,$FF,$FF,$FF,$94,$B5,$9D,$B7,$BD,$BD,$AF  ; 859B "................"
        .byte $AF,$90,$D1,$B6,$BF,$7F,$5B,$F5,$BF,$C6,$93,$E7,$EB,$EA,$FA,$FA  ; 85AB "......[........."
        .byte $FA,$D8,$58,$C1,$01,$02,$52,$72,$C1,$FE,$06,$C0,$42,$42,$40,$A0  ; 85BB "..X...Rr....BB@."
        .byte $22,$C3,$6A,$01,$CC,$80,$16,$04,$10,$0C,$03,$0C,$3F,$28,$28,$A8  ; 85CB "".j.........?((."
        .byte $A2,$AA,$A9,$AD,$B6,$A5,$B6,$DC,$50,$91,$0F,$07,$03,$01,$03,$02  ; 85DB "........P......."
        .byte $C2,$08,$CD,$1B,$02,$30,$20,$C3,$08,$08,$08,$07,$07,$36,$26,$26  ; 85EB ".....0 ......6&&"
        .byte $26,$E6,$C4,$BF,$0E,$40,$70,$63,$91,$15,$08,$00,$00,$00,$4F,$4F  ; 85FB "&....@pc......OO"
        .byte $C5,$05,$08,$C7,$2F,$04,$03,$0D,$0F,$05,$C1,$10,$06,$78,$09,$09  ; 860B "..../........x.."
        .byte $09,$05,$0C,$C0,$11,$04,$04,$24,$04,$36,$C0,$20,$06,$00,$10,$10  ; 861B ".......$.6. ...."
        .byte $13,$95,$C0,$83,$3F,$04,$89,$29,$01,$C3,$75,$03,$25,$D5,$5F,$C2  ; 862B "....?..)..u.%._."
        .byte $08,$03,$6C,$56,$F9,$C3,$17,$01,$20,$86,$A8,$05,$18,$5A,$3B,$2B  ; 863B "..lV.... ....Z;+"
        .byte $6B,$EF,$AF,$A7,$B7,$AC,$BC,$BD,$B1,$90,$90,$90,$90,$E0,$30,$38  ; 864B "k.............08"
        .byte $2C,$0E,$0B,$0B,$03,$C3,$3A,$1C,$40,$C0,$83,$83,$01,$03,$03,$02  ; 865B ",.....:.@......."
        .byte $02,$00,$0E,$16,$56,$D6,$96,$BE,$9E,$B6,$6F,$6B,$6F,$6B,$6B,$6F  ; 866B "....V.....okokko"
        .byte $6F,$6F,$BE,$FF,$C3,$01,$30,$EF,$F7,$F7,$FF,$DF,$FF,$77,$7F,$AA  ; 867B "oo....0......w.."
        .byte $AA,$A6,$AA,$AA,$AA,$9A,$BA,$AE,$7B,$EE,$BA,$EA,$EB,$DF,$EB,$EF  ; 868B "........{......."
        .byte $7B,$5F,$77,$DF,$77,$DD,$F7,$5D,$A7,$95,$A6,$9A,$7A,$95,$56,$5E  ; 869B "{_w.w..]....z.V^"
        .byte $6A,$AA,$6A,$9A,$66,$AB,$67,$C8,$9B,$10,$02,$0A,$2A,$03,$29,$AA  ; 86AB "j.j.f.g.....*.)."
        .byte $AA,$A9,$A5,$96,$D8,$60,$80,$9C,$70,$40,$C0,$14,$02,$08,$22,$C5  ; 86BB ".....`..p@...."."
        .byte $1E,$08,$08,$02,$8A,$0A,$08,$2A,$0F,$0B,$C4,$0F,$94,$61,$08,$84  ; 86CB ".......*.....a.."
        .byte $0E,$06,$80,$D6,$04,$10,$D5,$5D,$7D,$6D,$6D,$6D,$CD,$8F,$40,$60  ; 86DB ".......]}mmm..@`"
        .byte $70,$50,$50,$58,$5C,$54,$C8,$68,$10,$0D,$09,$35,$16,$27,$25,$57  ; 86EB "pPPX\T.h...5.'%W"
        .byte $5F,$7C,$F0,$F0,$C0,$C0,$55,$FD,$AF,$C2,$DA,$22,$C0,$64,$98,$E8  ; 86FB "_|....U....".d.."
        .byte $E8,$38,$38,$08,$95,$35,$09,$09,$09,$0A,$09,$0A,$55,$6A,$BF,$B0  ; 870B ".88..5......Uj.."
        .byte $B0,$B0,$B0,$B0,$55,$A6,$FE,$0E,$0E,$02,$03,$03,$C1,$0D,$C1,$18  ; 871B "....U..........."
        .byte $04,$CA,$FA,$AD,$B4,$C0,$15,$06,$A0,$A0,$A8,$AD,$0B,$02,$C2,$4E  ; 872B "...............N"
        .byte $08,$60,$A0,$A0,$A0,$E0,$20,$20,$20,$C5,$5E,$02,$B7,$B3,$C0,$01  ; 873B ".`....   .^....."
        .byte $0C,$F7,$57,$53,$80,$B0,$80,$90,$90,$90,$80,$B0,$03,$C4,$18,$08  ; 874B "..WS............"
        .byte $80,$60,$64,$28,$09,$07,$06,$01,$C4,$0E,$0E,$90,$BE,$AE,$6E,$3E  ; 875B ".`d(..........n>"
        .byte $06,$02,$02,$02,$6F,$6F,$AF,$6F,$AE,$C0,$04,$0C,$FF,$FF,$BE,$BF  ; 876B "....oo.o........"
        .byte $FF,$FF,$FB,$BF,$FE,$FB,$FB,$FB,$81,$48,$01,$60,$EF,$AF,$BF,$FF  ; 877B ".........H.`...."
        .byte $4B,$0F,$5D,$F5,$EB,$EA,$FE,$FB,$F3,$D3,$D6,$7B,$BD,$BF,$FD,$FF  ; 878B "K.]........{...."
        .byte $6D,$7F,$FF,$FF,$99,$66,$99,$A6,$69,$AA,$59,$6A,$FC,$78,$D0,$70  ; 879B "m....f..i.Yj.x.p"
        .byte $F0,$70,$70,$70,$00,$00,$03,$03,$0F,$0F,$3C,$30,$1D,$74,$50,$40  ; 87AB ".ppp......<0.tP@"
        .byte $45,$1A,$28,$62,$00,$00,$4E,$6A,$FE,$3A,$EE,$FB,$00,$3A,$5A,$AA  ; 87BB "E.(b..Nj.:...:Z."
        .byte $5A,$AA,$9A,$FF,$00,$AF,$FF,$B5,$FD,$BD,$EA,$55,$01,$AA,$D9,$0D  ; 87CB "Z..........U...."
        .byte $C3,$0F,$CF,$3F,$80,$60,$60,$60,$68,$D0,$38,$3E,$95,$47,$01,$0C  ; 87DB "...?.```h.8>.G.."
        .byte $0A,$0A,$0B,$3B,$29,$29,$6C,$E4,$47,$87,$0B,$03,$81,$7B,$04,$02  ; 87EB "...;))l.G....{.."
        .byte $54,$56,$82,$6A,$06,$01,$F5,$C2,$B6,$0C,$C2,$42,$42,$6B,$AB,$AB  ; 87FB "TV.j.......BBk.."
        .byte $AB,$AE,$AB,$AA,$FB,$40,$80,$28,$09,$87,$59,$02,$03,$2F,$25,$0C  ; 880B ".....@.(..Y../%."
        .byte $82,$95,$02,$03,$AB,$55,$05,$C2,$01,$2C,$8D,$8D,$70,$70,$60,$60  ; 881B ".....U...,..pp``"
        .byte $55,$55,$6E,$60,$20,$38,$18,$D0,$50,$50,$D0,$90,$07,$0F,$0F,$0B  ; 882B "UUn` 8..PP......"
        .byte $03,$03,$00,$00,$56,$55,$D5,$B5,$AD,$FB,$EA,$3A,$00,$C0,$70,$A8  ; 883B "....VU.....:..p."
        .byte $AB,$69,$E9,$E6,$38,$20,$82,$A4,$02,$86,$80,$02,$0D,$C7,$47,$CE  ; 884B ".i..8 ........G."
        .byte $5A,$7A,$6B,$EC,$A4,$D0,$D2,$D0,$52,$40,$C5,$A5,$03,$30,$3C,$33  ; 885B "Zzk.....R@...0<3"
        .byte $C5,$20,$04,$60,$64,$5C,$1A,$81,$47,$01,$7F,$01,$01,$01,$02,$02  ; 886B ". .`d\..G......."
        .byte $82,$C0,$F0,$AF,$6F,$AB,$6F,$AF,$AF,$AF,$AF,$FF,$BF,$FF,$FF,$EF  ; 887B "....o.o........."
        .byte $EF,$AF,$EF,$FF,$FF,$FF,$FE,$EF,$AF,$AF,$80,$E9,$9A,$EE,$FF,$FF  ; 888B "................"
        .byte $FF,$57,$15,$7E,$7F,$FE,$7B,$EA,$FE,$55,$51,$AF,$BB,$9E,$BF,$DF  ; 889B ".W.~..{..UQ....."
        .byte $9F,$C7,$17,$AA,$6A,$99,$6A,$9A,$6A,$59,$7B,$B0,$B0,$B0,$91,$90  ; 88AB "....j.j.jY{....."
        .byte $90,$80,$80,$50,$41,$45,$03,$0E,$0A,$0A,$1A,$A5,$B3,$FD,$75,$7D  ; 88BB "...PAE........u}"
        .byte $F5,$55,$41,$DF,$EA,$8D,$37,$F9,$A5,$B5,$B7,$FC,$FA,$AF,$96,$56  ; 88CB ".UA...7........V"
        .byte $56,$5F,$F0,$55,$A5,$5A,$A0,$94,$A4,$FD,$01,$AB,$7A,$49,$61,$48  ; 88DB "V_.U.Z......zIaH"
        .byte $64,$74,$B8,$58,$EB,$2B,$5A,$42,$32,$67,$01,$A7,$C0,$97,$C2,$01  ; 88EB "dt.X.+ZB2g......"
        .byte $C5,$98,$85,$4D,$07,$0C,$5D,$55,$6E,$6F,$60,$F0,$E0,$E0,$AA,$55  ; 88FB "...M..]Uno`....U"
        .byte $FF,$FF,$C1,$16,$18,$65,$55,$A9,$A9,$39,$3B,$2E,$2E,$62,$72,$50  ; 890B ".....eU..9;..brP"
        .byte $50,$5C,$5C,$54,$54,$F5,$F5,$E5,$E5,$E5,$BD,$B9,$39,$C0,$F5,$82  ; 891B "P\\TT.......9..."
        .byte $53,$07,$02,$06,$03,$C3,$01,$09,$58,$AC,$EC,$A8,$AC,$AC,$AC,$BC  ; 892B "S.......X......."
        .byte $0E,$C1,$01,$04,$0F,$0E,$0F,$60,$C4,$01,$03,$18,$38,$28,$85,$FD  ; 893B ".......`....8(.."
        .byte $04,$06,$20,$B8,$EC,$4C,$44,$2F,$84,$78,$02,$10,$5A,$56,$D7,$F5  ; 894B ".. ..LD/.x..ZV.."
        .byte $3D,$0F,$0F,$07,$50,$5C,$54,$54,$5E,$96,$96,$97,$C5,$86,$02,$A0  ; 895B "=...P\TT^......."
        .byte $90,$C9,$98,$03,$05,$7E,$88,$C0,$2F,$0C,$00,$A0,$AA,$5E,$00,$30  ; 896B ".....~../....^.0"
        .byte $CC,$03,$00,$03,$0C,$F0,$83,$51,$01,$13,$F0,$3C,$70,$78,$1C,$1E  ; 897B ".......Q...<px.."
        .byte $07,$07,$05,$01,$AF,$AB,$EB,$EF,$FF,$DF,$57,$53,$EF,$C0,$07,$C1  ; 898B "..........WS...."
        .byte $01,$01,$AD,$84,$C8,$03,$20,$54,$FF,$FF,$FF,$FE,$A6,$E9,$F9,$1F  ; 899B "...... T........"
        .byte $FB,$BE,$FF,$FE,$5F,$7F,$7F,$FD,$7F,$DF,$7F,$DF,$F7,$5D,$F5,$DD  ; 89AB "...._........].."
        .byte $7D,$DD,$75,$F7,$F6,$DC,$D8,$80,$30,$09,$C2,$62,$38,$1B,$1B,$0B  ; 89BB "}.u.....0..b8..."
        .byte $17,$06,$03,$05,$01,$82,$E9,$65,$67,$E4,$F4  ; 89CB ".......eg.."
str_89D6:
        .text "tflC"
        .byte 0
        .byte $03,$00,$30,$3F,$3F,$F0,$F0,$C0,$FB,$ED,$29,$E9,$55,$88,$21,$29  ; 89DB "..0??.....).U.!)"
        .byte $A9,$65,$55,$7D,$F5,$9E,$63,$53,$53,$6B,$6B,$AA,$63,$ED,$FD,$FD  ; 89EB ".eU}..cSSkk.c..."
        .byte $F5,$FC,$FD,$E4,$E4,$80,$20,$08,$8A,$80,$02,$08,$05,$07,$26,$37  ; 89FB "...... .......&7"
        .byte $17,$17,$5F,$55,$80,$A5,$08,$80,$B1,$04,$C0,$5D,$C4,$01,$30,$0D  ; 8A0B ".._U.......]..0."
        .byte $0D,$0D,$07,$07,$03,$06,$0A,$D6,$D7,$DD,$97,$D5,$D5,$D5,$79,$3F  ; 8A1B "..............y?"
        .byte $2F,$0F,$83,$C2,$40,$60,$50,$A0,$A0,$E8,$E6,$F9,$2F,$0B,$00,$02  ; 8A2B "/...@`P...../..."
        .byte $03,$02,$0E,$95,$57,$EE,$F0,$DC,$7C,$54,$74,$F4,$F0,$80,$00,$81  ; 8A3B "....W...|Tt....."
        .byte $CC,$01,$18,$2B,$AB,$D5,$00,$60,$60,$E0,$55,$D5,$FF,$AA,$00,$02  ; 8A4B "...+...``.U....."
        .byte $0E,$36,$57,$5A,$BE,$FF,$00,$C4,$86,$85,$85,$C1,$4C,$C1,$54,$80  ; 8A5B ".6WZ........L.T."
        .byte $FC,$08,$02,$A0,$02,$C0,$01,$0C,$01,$01,$0D,$05,$BE,$FF,$FF,$7E  ; 8A6B "...............~"
        .byte $7E,$7C,$7C,$78,$C4,$70,$0C,$00,$FE,$FA,$E9,$A0,$90,$40,$40,$00  ; 8A7B "~||x.p.......@@."
        .byte $78,$A8,$80,$C2,$10,$02,$7A,$06,$C3,$8B,$31,$54,$B5,$AF,$6F,$1A  ; 8A8B "x.....z...1T..o."
        .byte $0E,$02,$01,$14,$15,$45,$91,$E4,$FD,$AF,$BD,$00,$00,$40,$40,$40  ; 8A9B ".....E.......@@@"
        .byte $10,$D4,$B5,$D2,$70,$78,$34,$5C,$14,$0D,$07,$FF,$FF,$9F,$2F,$07  ; 8AAB "....px4\....../."
        .byte $03,$02,$00,$FF,$F7,$FF,$7F,$FF,$FF,$F7,$BF,$FA,$84,$48,$01,$18  ; 8ABB ".............H.."
        .byte $AA,$66,$9D,$A7,$AD,$A7,$AA,$AA,$99,$A5,$99,$56,$9A,$57,$9F,$AE  ; 8ACB ".f.........V.W.."
        .byte $D0,$70,$E0,$B0,$B0,$F0,$60,$60,$C3,$6E,$46,$0C,$03,$0C,$00,$0C  ; 8ADB ".p....``.nF....."
        .byte $30,$0C,$33,$FC,$3F,$A7,$67,$AD,$6D,$91,$51,$53,$50,$CF,$FE,$0D  ; 8AEB "0.3.?.g.m.QSP..."
        .byte $CA,$8A,$7A,$6E,$6A,$B5,$57,$AE,$9E,$EA,$6A,$AA,$AA,$55,$55,$5D  ; 8AFB "..znj.W...j..UU]"
        .byte $56,$58,$A8,$A8,$A2,$B2,$BE,$3E,$37,$37,$24,$DC,$90,$E0,$E1,$64  ; 8B0B "VX.....>77$....d"
        .byte $25,$EC,$AD,$AD,$AD,$C0,$00,$C0,$30,$CC,$F3,$FC,$3F,$02,$0E,$3A  ; 8B1B "%.......0...?..:"
        .byte $00,$C0,$8C,$04,$51,$7E,$FF,$EF,$84,$68,$04,$01,$E8,$8A,$D0,$03  ; 8B2B "....Q~...h......"
        .byte $03,$05,$27,$AF,$C2,$08,$03,$EB,$BF,$FF,$C2,$08,$03,$98,$E7,$FE  ; 8B3B "..'............."
        .byte $9E,$43,$05,$0C,$00,$03,$0F,$33,$00,$00,$00,$22,$82,$2A,$A9,$A7  ; 8B4B ".C.....3...".*.."
        .byte $81,$78,$02,$04,$88,$AA,$9A,$F6,$81,$77,$02,$08,$40,$00,$40,$50  ; 8B5B ".x.......w..@.@P"
        .byte $D6,$F5,$9D,$27,$C0,$0B,$06,$00,$95,$57,$5F,$FF,$A0,$C0,$08,$02  ; 8B6B "...'.....W_....."
        .byte $D0,$E0,$A1,$EC,$0D,$02,$08,$BA,$C5,$0A,$23,$DD,$17,$26,$05,$09  ; 8B7B "..........#..&.."
        .byte $03,$00,$00,$7D,$BE,$F5,$D3,$E7,$BE,$E7,$3B,$43,$51,$B5,$2D,$E9  ; 8B8B "...}......;CQ.-."
        .byte $AA,$9E,$9B,$00,$40,$C0,$40,$50,$50,$90,$B4,$3D,$2D,$07,$82,$24  ; 8B9B "....@.@PP..=-..$"
        .byte $05,$7F,$FD,$F7,$FF,$77,$19,$00,$00,$02,$FF,$F7,$DF,$56,$AA,$0B  ; 8BAB ".....w.......V.."
        .byte $2B,$27,$E6,$D7,$57,$6B,$AB,$AB,$EB,$AF,$60,$60,$E0,$60,$E0,$E0  ; 8BBB "+'..Wk....``.`.."
        .byte $C8,$EA,$02,$02,$0A,$22,$AA,$2A,$BA,$BA,$55,$56,$D6,$52,$D6,$56  ; 8BCB ".....".*..UV.R.V"
        .byte $55,$17,$A4,$A0,$AC,$AD,$F5,$38,$EC,$F5,$9A,$1B,$36,$09,$02,$03  ; 8BDB "U......8....6..."
        .byte $FF,$FF,$AA,$AA,$EA,$A6,$69,$6A,$DA,$25,$FF,$FE,$F9,$B6,$E8,$9F  ; 8BEB "......ij.%......"
        .byte $AC,$B3,$A3,$43,$C3,$33,$FF,$F3,$C0,$03,$5B,$53,$A3,$AB,$EF,$9B  ; 8BFB "...C.3....[S...."
        .byte $54,$63,$8A,$22,$A8,$AA,$55,$D5,$2A,$22,$A8,$AA,$AF,$AA,$FE,$57  ; 8C0B "Tc."..U.*".....W"
        .byte $95,$AB,$00,$B8,$EA,$FB,$BC,$E7,$55,$55,$00,$00,$80,$80,$A0,$28  ; 8C1B "........UU.....("
        .byte $EE,$01,$FB,$C4,$AF,$A7,$C9,$0E,$80,$F6,$07,$18,$0F,$3F,$C3,$3F  ; 8C2B ".............?.?"
        .byte $8A,$2A,$AA,$AB,$AD,$BD,$AD,$B5,$2A,$B5,$95,$57,$57,$56,$54,$54  ; 8C3B ".*......*..WWVTT"
        .byte $AA,$5A,$57,$55,$C1,$01,$08,$A8,$AA,$AA,$FA,$7A,$7A,$5E,$5E,$81  ; 8C4B ".ZWU.......zz^^."
        .byte $38,$04,$04,$0C,$F0,$FC,$FF,$D6,$5F,$16,$40,$C0,$41,$EA,$AA,$A9  ; 8C5B "8......._.@.A..."
        .byte $55,$03,$0E,$3B,$AD,$AA,$FF,$40,$00,$F4,$D1,$40,$00,$AD,$55,$45  ; 8C6B "U..;...@...@..UE"
        .byte $C0,$97,$C0,$03,$03,$FA,$FE,$AB,$C1,$23,$06,$80,$A0,$AC,$BF,$0A  ; 8C7B ".........#......"
        .byte $03,$C3,$2F,$03,$DA,$AF,$2A,$82,$73,$0E,$08,$9C,$74,$97,$6B,$5D  ; 8C8B "../...*.s...t.k]"
        .byte $99,$26,$05,$C2,$43,$7F,$80,$C0,$D0,$0A,$02,$08,$02,$4A,$13,$1E  ; 8C9B ".&..C........J.."
        .byte $17,$5B,$6B,$6A,$2A,$5B,$5B,$AB,$6B,$AF,$AF,$AD,$B5,$E5,$55,$95  ; 8CAB ".[kj*[[.k.....U."
        .byte $57,$BA,$BB,$FE,$AA,$A9,$96,$6C,$AF,$AA,$A5,$5F,$F6,$5A,$A2,$88  ; 8CBB "W......l..._.Z.."
        .byte $22,$95,$57,$58,$20,$88,$02,$88,$03,$AC,$AC,$F4,$E4,$E0,$A0,$AC  ; 8CCB "".WX ..........."
        .byte $AC,$0C,$03,$0C,$3F,$C2,$3D,$06,$27,$E9,$2A,$DA,$6A,$7E,$BA,$FE  ; 8CDB "....?.=.'.*.j~.."
        .byte $3E,$AF,$9F,$DB,$A7,$A5,$A9,$EA,$BB,$C3,$F0,$CC,$30,$CF,$73,$60  ; 8CEB ">...........0.s`"
        .byte $53,$AF,$98,$EC,$5B,$5B,$5B,$9F,$9B,$00,$30,$CC,$30,$0C,$33,$CC  ; 8CFB "S...[[[...0.0.3."
        .byte $33,$CF,$33,$CF,$03,$CF,$30,$CC,$33,$D5,$BD,$A5,$2F,$2B,$2B,$AD  ; 8D0B "3.3...0.3.../++."
        .byte $BD,$AF,$AF,$AB,$9B,$01,$9B,$C0,$03,$04,$C0,$E0,$E0,$60,$81,$4B  ; 8D1B ".............`.K"
        .byte $11,$94,$2E,$01,$81,$D0,$05,$30,$00,$0A,$0B,$A9,$BA,$00,$00,$04  ; 8D2B ".......0........"
        .byte $01,$04,$16,$9B,$AB,$A9,$2A,$A9,$AA,$AA,$A7,$AF,$6F,$A5,$B5,$B5  ; 8D3B "......*.....o..."
        .byte $B5,$95,$95,$95,$B5,$54,$5C,$DC,$DC,$D4,$B4,$A4,$24,$55,$D5,$DD  ; 8D4B ".....T\.....$U.."
        .byte $55,$D5,$D5,$D5,$B5,$5E,$5E,$56,$C2,$01,$08,$68,$A2,$A0,$AA,$EA  ; 8D5B "U....^^V...h...."
        .byte $6A,$5A,$FA,$81,$40,$04,$03,$C0,$F0,$CC,$83,$18,$06,$04,$03,$CC  ; 8D6B "jZ..@..........."
        .byte $B3,$00,$8B,$B1,$01,$01,$06,$C2,$06,$03,$2B,$DF,$7A,$C1,$07,$04  ; 8D7B "..........+.z..."
        .byte $05,$BA,$A9,$55,$81,$B4,$02,$10,$A8,$EB,$E2,$2A,$A2,$A2,$08,$00  ; 8D8B "...U.......*...."
        .byte $00,$F0,$AE,$2B,$C0,$A0,$28,$0A,$80,$C7,$08,$80,$C0,$13,$81,$8A  ; 8D9B "...+..(........."
        .byte $0C,$03,$84,$07,$09,$84,$50,$01,$33,$70,$60,$5C,$9C,$1C,$27,$07  ; 8DAB "......P.3p`\..'."
        .byte $09,$AB,$2B,$0A,$0A,$0A,$02,$00,$20,$AD,$AF,$AD,$B5,$A5,$B5,$BD  ; 8DBB "..+..... ......."
        .byte $BF,$A6,$9A,$9B,$6B,$6E,$6B,$9F,$AB,$68,$E0,$E8,$E2,$8A,$A2,$A8  ; 8DCB "....knk..h......"
        .byte $AA,$0C,$03,$CF,$03,$CF,$33,$CF,$3F,$46,$13,$55,$C2,$01,$34,$AD  ; 8DDB "......3.?F.U..4."
        .byte $ED,$E8,$E5,$E5,$E6,$E6,$F6,$D7,$9B,$9F,$63,$73,$BF,$FE,$FA,$FE  ; 8DEB "..........cs...."
        .byte $FE,$FE,$AA,$EA,$AA,$A9,$A5,$BA,$BA,$AA,$A6,$9A,$5A,$6A,$6A,$DC  ; 8DFB "............Zjj."
        .byte $D4,$E7,$F6,$85,$BA,$FA,$BE,$ED,$ED,$6D,$6D,$6D,$6D,$ED,$EF,$AA  ; 8E0B ".........mmmm..."
        .byte $2A,$A8,$AA,$C0,$01,$18,$FB,$FF,$FF,$FF,$3B,$EF,$BE,$E9,$A6,$AE  ; 8E1B "*.........;....."
        .byte $BA,$E9,$A5,$A6,$5B,$6F,$BF,$AA,$6B,$AC,$BF,$BC,$F0,$F0,$C0,$DC  ; 8E2B "....[o..k......."
        .byte $91,$1E,$02,$04,$CC,$3F,$00,$03,$C3,$08,$60,$FF,$33,$0F,$00,$C0  ; 8E3B ".....?....`.3..."
        .byte $03,$CC,$33,$AB,$66,$55,$15,$45,$15,$55,$56,$EE,$BF,$AE,$AB,$57  ; 8E4B "..3.fU.E.UV....W"
        .byte $6B,$AB,$6B,$D5,$55,$F5,$B7,$E6,$A6,$A8,$B8,$A4,$AC,$C8,$8A,$08  ; 8E5B "k.k.U..........."
        .byte $22,$80,$02,$25,$35,$35,$35,$35,$35,$2D,$05,$56,$56,$5E,$5F,$5F  ; 8E6B ""..%55555-.VV^__"
        .byte $57,$FE,$7A,$A5,$A5,$A7,$E7,$EF,$FF,$BE,$BA,$55,$E5,$D5,$E9,$E9  ; 8E7B "W.z........U...."
        .byte $AA,$AA,$AA,$A8,$A2,$A8,$A2,$DA,$F6,$DD,$66,$C0,$30,$FC,$FF,$3F  ; 8E8B "..........f.0..?"
        .byte $FF,$FF,$FF,$3A,$AD,$B4,$D4,$50,$10,$40,$00,$83,$66,$0B,$02,$02  ; 8E9B "...:...P.@..f..."
        .byte $2A,$81,$FE,$04,$7F,$05,$57,$5A,$6B,$40,$01,$05,$55,$5E,$AA,$B4  ; 8EAB "*.....WZk@..U^.."
        .byte $1D,$05,$01,$54,$55,$AA,$FF,$77,$6A,$7C,$57,$05,$50,$AD,$AA,$A5  ; 8EBB "...TU..wj|W.P..."
        .byte $A9,$07,$03,$41,$50,$14,$D0,$E4,$FC,$40,$D0,$C4,$81,$D6,$1B,$29  ; 8ECB "...AP....@.....)"
        .byte $2A,$02,$03,$00,$50,$AC,$7E,$ED,$B9,$44,$C5,$D5,$E1,$30,$34,$94  ; 8EDB "*...P.~..D...04."
        .byte $A5,$2F,$3B,$5E,$1A,$1A,$56,$55,$14,$EA,$BA,$FE,$FF,$FF,$35,$D5  ; 8EEB "./;^..VU......5."
        .byte $95,$FF,$BF,$AF,$FA,$FE,$7F,$5F,$57,$AA,$AA,$AE,$7F,$55,$D5,$AE  ; 8EFB "......._W....U.."
        .byte $BE,$AE,$BF,$AD,$ED,$55,$55,$D5,$B5,$65,$75,$B5,$B5,$F5,$56,$AA  ; 8F0B ".....UU..eu...V."
        .byte $A6,$EA,$E9,$E5,$95,$95,$66,$59,$95,$D5,$75,$D5,$55,$55,$F5,$D5  ; 8F1B "......fY..u.UU.."
        .byte $AA,$57,$75,$77,$21,$57,$DF,$57,$DF,$AA,$AE,$AA,$9A,$5A,$95,$59  ; 8F2B ".Wuw!W.W.....Z.Y"
        .byte $99,$0D,$6D,$69,$6D,$56,$99,$69,$6B,$7B,$EA,$A9,$9A,$6A,$AE,$BF  ; 8F3B "..mimV.ik{...j.."
        .byte $AF,$BB,$9A,$6B,$AF,$BF,$81,$68,$05,$10,$E8,$A2,$E8,$E2,$88,$22  ; 8F4B "...k...h.......""
        .byte $08,$A2,$C0,$00,$CC,$00,$CC,$33,$CC,$33,$81,$16,$02,$C0,$08,$63  ; 8F5B ".......3.3.....c"
        .byte $3F,$00,$00,$C0,$03,$CC,$F3,$FF,$FF,$0A,$22,$88,$A2,$A8,$AA,$9A  ; 8F6B "?........."....."
        .byte $A6,$AE,$A6,$AA,$2A,$AA,$AA,$A9,$77,$0A,$2A,$9E,$AF,$AF,$BF,$9F  ; 8F7B "....*...w.*....."
        .byte $BF,$5A,$56,$5A,$66,$AA,$BF,$FF,$BF,$A9,$FF,$B9,$E1,$CA,$40,$C0  ; 8F8B ".ZVZf.........@."
        .byte $80,$94,$80,$C4,$40,$10,$10,$40,$00,$08,$00,$08,$08,$28,$28,$A8  ; 8F9B "....@..@.....((."
        .byte $20,$0D,$07,$0F,$0F,$0A,$02,$00,$00,$DE,$9A,$9F,$97,$9F,$A7,$09  ; 8FAB " ..............."
        .byte $00,$AA,$BA,$EA,$EA,$EA,$FB,$FE,$9F,$FD,$7A,$9A,$6A,$5A,$FA,$FE  ; 8FBB "..........z.jZ.."
        .byte $F6,$68,$AA,$82,$C8,$01,$02,$A7,$FF,$C0,$74,$60,$CF,$FF,$FF,$BF  ; 8FCB ".h........t`...."
        .byte $00,$01,$05,$05,$15,$57,$46,$1A,$57,$5E,$5A,$68,$AC,$B3,$CF,$33  ; 8FDB ".....WF.W^Zh...3"
        .byte $AC,$9A,$6B,$64,$BE,$85,$C1,$F9,$0D,$91,$AC,$6B,$2A,$25,$A3,$5A  ; 8FEB "..kd.......k*%.Z"
        .byte $1B,$7B,$EA,$E9,$A4,$FA,$AA,$AA,$7A,$DE,$DE,$AD,$F4,$AB,$AA,$BE  ; 8FFB ".{......z......."
        .byte $95,$78,$F4,$B0,$64,$59,$A5,$AB,$6E,$E3,$ED,$F7,$6E,$2D,$2D,$3F  ; 900B ".x..dY..n...n--?"
        .byte $EA,$6A,$AA,$A6,$66,$EA,$EA,$DA,$FD,$BD,$89,$F9,$BD,$AF,$FB,$B3  ; 901B ".j..f..........."
        .byte $CC,$F3,$FC,$3F,$FF,$3F,$3F,$3F,$AA,$AA,$AA,$BB,$81,$A0,$11,$31  ; 902B "...?.???.......1"
        .byte $A5,$A9,$A9,$AA,$EE,$FF,$FE,$FF,$FF,$BB,$7E,$6F,$5E,$5B,$9A,$5B  ; 903B "..........~o^[.["
        .byte $FD,$F7,$75,$75,$56,$56,$56,$56,$D6,$EB,$FD,$CB,$3C,$FF,$FD,$D5  ; 904B "..uuVVVV....<..."
        .byte $FF,$3A,$EE,$3A,$EA,$A5,$44,$15,$FF,$57,$D7,$57,$EA,$2A,$AA,$AA  ; 905B ".:.:..D..W.W.*.."
        .byte $AB,$80,$AC,$11,$81,$A0,$02,$18,$CC,$FF,$0E,$FF,$AD,$A6,$58,$56  ; 906B "..............XV"
        .byte $E9,$0E,$8E,$4A,$CE,$5A,$17,$50,$76,$7E,$7E,$7B,$5F,$5B,$5F,$5F  ; 907B "...J.Z.Pv~~{_[__"
        .byte $C0,$58,$C0,$D2,$14,$68,$FB,$88,$A2,$AA,$A0,$8F,$95,$55,$55,$44  ; 908B ".X...h.......UUD"
        .byte $11,$45,$11,$05,$C5,$95,$B5,$CF,$3F,$84,$C0,$06,$81,$2F,$01,$81  ; 909B ".E......?..../.."
        .byte $86,$0F,$C0,$06,$23,$AE,$77,$FF,$7F,$AA,$6A,$AA,$AA,$AE,$B6,$E1  ; 90AB "....#.w...j....."
        .byte $D1,$AA,$AA,$EA,$BB,$FF,$FD,$F5,$AE,$AF,$BF,$FE,$F1,$D1,$C1,$84  ; 90BB "................"
        .byte $41,$C0,$00,$00,$03,$C3,$03,$0C,$C5,$06,$01,$0F,$80,$9C,$03,$80  ; 90CB "A..............."
        .byte $5A,$03,$87,$C2,$02,$43,$0A,$0D,$0D,$0D,$09,$09,$09,$03,$0B,$03  ; 90DB "Z....C.........."
        .byte $12,$12,$18,$18,$9C,$18,$EA,$7A,$FE,$7A,$EE,$7F,$DF,$BF,$99,$A5  ; 90EB ".......z.z......"
        .byte $99,$A6,$AA,$BA,$FF,$FF,$96,$6A,$A5,$6A,$D5,$F7,$FD,$FF,$19,$29  ; 90FB ".......j.j.....)"
        .byte $67,$B6,$99,$FC,$F0,$6F,$33,$63,$C3,$63,$D7,$3E,$19,$79,$AD,$E7  ; 910B "g....o3c.c.>.y.."
        .byte $0E,$7A,$EA,$A9,$A4,$B0,$EA,$AB,$AC,$82,$91,$17,$01,$AF,$C1,$53  ; 911B ".z.............S"
        .byte $04,$01,$45,$15,$CF,$81,$08,$05,$C0,$94,$01,$FA,$83,$98,$0C,$3C  ; 912B "..E............<"
        .byte $10,$CB,$8B,$FE,$12,$03,$03,$00,$10,$EE,$BE,$5E,$F6,$B5,$E5,$3B  ; 913B "...........^...;"
        .byte $16,$59,$DF,$3D,$BD,$6D,$A6,$DE,$73,$55,$15,$45,$41,$C5,$E1,$75  ; 914B ".Y.=.m..sU.EA..u"
        .byte $E9,$AC,$A6,$A6,$A7,$A7,$A7,$AB,$AB,$FF,$7F,$6F,$2F,$5B,$16,$45  ; 915B "...........o/[.E"
        .byte $96,$DA,$DA,$DA,$D6,$E6,$E6,$E5,$F5,$56,$57,$54,$82,$A1,$05,$0D  ; 916B ".........VWT...."
        .byte $FF,$3E,$ED,$FE,$F9,$69,$55,$55,$FE,$AA,$95,$95,$A5,$C0,$10,$01  ; 917B ".>...iUU........"
        .byte $EA,$C0,$5C,$C1,$F9,$C1,$04,$04,$95,$95,$5D,$7D,$C1,$24,$08,$A5  ; 918B "..\.......]}.$.."
        .byte $A5,$A9,$B9,$6F,$A7,$5E,$69,$C1,$0C,$7F,$EE,$EA,$AA,$BB,$EB,$BB  ; 919B "...o.^i........."
        .byte $95,$55,$FD,$BD,$BD,$F5,$B5,$F5,$E5,$56,$5D,$77,$6E,$76,$FE,$FE  ; 91AB ".U.......V]wnv.."
        .byte $EA,$BA,$E5,$F5,$F5,$F5,$D5,$55,$55,$55,$EE,$AB,$AF,$BB,$EE,$BA  ; 91BB ".......UUU......"
        .byte $EA,$BA,$DF,$FF,$FF,$FF,$7F,$BE,$6A,$AA,$AF,$BF,$99,$40,$44,$11  ; 91CB "........j....@D."
        .byte $54,$55,$C1,$41,$04,$01,$41,$15,$15,$55,$AD,$BE,$A8,$A2,$8A,$8A  ; 91DB "TU.A..A..U......"
        .byte $AA,$AA,$0C,$3C,$3C,$33,$CC,$3F,$FF,$FF,$08,$22,$8A,$AA,$A8,$AA  ; 91EB "...<<3.?..."...."
        .byte $AA,$A6,$CC,$FF,$FC,$3F,$FC,$FF,$FF,$FB,$80,$00,$88,$2A,$A8,$AA  ; 91FB ".....?.......*.."
        .byte $9D,$BF,$88,$22,$88,$2A,$A6,$AA,$E9,$F7,$82,$22,$80,$2A,$AA,$AA  ; 920B "...".*.....".*.."
        .byte $EA,$F6,$38,$14,$44,$11,$44,$55,$44,$04,$01,$0D,$09,$82,$81,$02  ; 921B "..8.D.DUD......."
        .byte $01,$20,$20,$FE,$EA,$8A,$47,$46,$11,$45,$11,$FD,$BF,$D9,$F6,$FD  ; 922B ".  ...GF.E......"
        .byte $3F,$AF,$2A,$AE,$9F,$CF,$49,$04,$5F,$A6,$96,$9E,$7A,$E9,$EC,$A4  ; 923B "?.*...I._...z..."
        .byte $B0,$90,$86,$A1,$0A,$81,$9A,$01,$81,$90,$01,$20,$45,$10,$40,$00  ; 924B "........... E.@."
        .byte $00,$01,$02,$07,$AA,$02,$00,$2B,$B5,$D7,$7E,$E8,$A8,$AA,$FF,$5F  ; 925B ".......+..~...._"
        .byte $FF,$AA,$88,$00,$28,$0A,$78,$F7,$AF,$AB,$0A,$2A,$C0,$54,$31,$02  ; 926B "....(.x....*.T1."
        .byte $62,$FE,$BF,$2A,$0D,$39,$0A,$06,$43,$50,$44,$75,$FD,$FE,$5F,$E7  ; 927B "b..*.9..CPDu.._."
        .byte $E9,$E6,$79,$19,$AD,$AB,$AB,$EB,$FB,$FB,$FF,$FF,$BE,$BE,$8F,$73  ; 928B "..y............s"
        .byte $7E,$63,$6F,$63,$95,$F5,$B5,$B7,$B5,$AF,$A9,$A2,$6A,$56,$55,$55  ; 929B "~coc........jVUU"
        .byte $81,$8A,$12,$C0,$9C,$06,$7A,$DE,$76,$5D,$5B,$AA,$C3,$01,$06,$A9  ; 92AB "......z.v][....."
        .byte $56,$56,$5A,$5A,$6A,$80,$9C,$03,$30,$BE,$BB,$DB,$DD,$5D,$7D,$5D  ; 92BB "VVZZj...0....]}]"
        .byte $55,$FE,$7E,$D6,$56,$DA,$5A,$6A,$6A,$AA,$A9,$A9,$A5,$A5,$A7,$97  ; 92CB "U.~.V.Zjj......."
        .byte $97,$AA,$BB,$FB,$FF,$7D,$7D,$75,$75,$D7,$D7,$D7,$B7,$97,$97,$9E  ; 92DB ".....}}uu......."
        .byte $DE,$55,$6B,$6B,$67,$87,$6F,$9F,$AF,$C3,$3F,$02,$FE,$55,$84,$3F  ; 92EB ".Ukkg.o...?..U.?"
        .byte $09,$01,$6A,$C0,$0D,$30,$A7,$A9,$AA,$AA,$FA,$AA,$AA,$AE,$A7,$6F  ; 92FB "..j..0.........o"
        .byte $A7,$9D,$97,$AA,$AA,$A9,$77,$FF,$7F,$FF,$FF,$A9,$A7,$5F,$FF,$F7  ; 930B "......w......_.."
        .byte $F7,$F7,$FF,$56,$56,$99,$AA,$AA,$AA,$FF,$AF,$8A,$AF,$BF,$AF,$AD  ; 931B "...VV..........."
        .byte $BF,$FF,$FF,$99,$95,$AA,$C1,$38,$0C,$EE,$AE,$BB,$BF,$FD,$F8,$F5  ; 932B ".......8........"
        .byte $95,$65,$EE,$FA,$79,$81,$20,$05,$01,$55,$80,$70,$05,$82,$CB,$02  ; 933B ".e..y. ..U.p...."
        .byte $04,$C0,$3F,$CC,$33,$C1,$21,$21,$44,$11,$44,$15,$14,$55,$55,$57  ; 934B "..?.3.!!D.D..UUW"
        .byte $44,$11,$05,$55,$55,$55,$E9,$EA,$8A,$A2,$AA,$AA,$99,$B6,$BE,$FF  ; 935B "D..UUU.........."
        .byte $CE,$DB,$79,$38,$EC,$A4,$E0,$B0,$80,$8F,$C4,$08,$46,$02,$03,$0B  ; 936B "..y8........F..."
        .byte $2E,$3A,$0F,$3E,$BC,$F2,$E8,$A2,$AD,$D5,$E8,$82,$80,$29,$B5,$57  ; 937B ".:.>.........).W"
        .byte $7A,$E0,$08,$2D,$D5,$5F,$E9,$A5,$96,$D8,$D5,$55,$D5,$5E,$68,$AA  ; 938B "z..-._.....U.^h."
        .byte $80,$02,$F5,$55,$EF,$AB,$80,$0A,$08,$00,$55,$5A,$96,$BE,$FF,$3F  ; 939B "...U......UZ...?"
        .byte $CC,$03,$5A,$55,$AA,$BF,$FC,$FF,$0F,$03,$FE,$6B,$56,$EA,$FE,$FF  ; 93AB "..ZU.......kV..."
        .byte $F9,$55,$E5,$C1,$01,$18,$35,$F8,$F9,$59,$67,$59,$5F,$9F,$AB,$A9  ; 93BB ".U....5..YgY_..."
        .byte $27,$D5,$F9,$E9,$55,$AA,$F9,$E5,$A5,$5A,$56,$56,$56,$55,$C0,$90  ; 93CB "'...U....ZVVVU.."
        .byte $18,$96,$6A,$6A,$AA,$AA,$AB,$BB,$BF,$BF,$BF,$F5,$F5,$F4,$F5,$D4  ; 93DB "..jj............"
        .byte $55,$FC,$FF,$FE,$FE,$3D,$F5,$E5,$E6,$C0,$E5,$40,$A9,$A9,$65,$A7  ; 93EB "U....=.....@..e."
        .byte $97,$AF,$AF,$AD,$BF,$BD,$BD,$F5,$F5,$B8,$BA,$AB,$81,$89,$0D,$8D  ; 93FB "................"
        .byte $25,$AB,$AF,$AC,$BF,$BF,$B3,$FD,$FD,$2F,$3A,$FE,$ED,$CA,$80,$00  ; 940B "%......../:....."
        .byte $20,$FF,$AA,$AA,$7A,$57,$25,$01,$02,$A9,$FF,$CF,$03,$FC,$6C,$57  ; 941B " ...zW%.......lW"
        .byte $59,$59,$AA,$E6,$FB,$CF,$03,$C0,$70,$EB,$5E,$55,$C0,$1B,$63,$A8  ; 942B "YY......p.^U..c."
        .byte $00,$FF,$2F,$C2,$58,$B7,$A9,$02,$02,$EE,$FF,$5F,$01,$00,$C0,$F0  ; 943B "../.X......_...."
        .byte $7C,$EF,$BF,$FE,$B7,$0B,$00,$00,$00,$EE,$AE,$AE,$AA,$EA,$BF,$1F  ; 944B "|..............."
        .byte $02,$D5,$AA,$5A,$AA,$EA,$BA,$AE,$FF,$55,$55,$99,$AA,$BE,$BF,$FF  ; 945B "...Z.....UU....."
        .byte $FF,$55,$56,$A9,$A6,$AA,$AB,$EF,$FB,$59,$6A,$5F,$5B,$9B,$AF,$FF  ; 946B ".UV......Yj_[..."
        .byte $FE,$A9,$F9,$F9,$FA,$FE,$FB,$BF,$BB,$5A,$5B,$5B,$AB,$BF,$BF,$EE  ; 947B ".........Z[[...."
        .byte $EA,$EE,$FE,$FA,$EA,$A9,$A5,$95,$55,$EA,$AA,$A6,$95,$55,$55,$45  ; 948B "........U....UUE"
        .byte $55,$D0,$81,$D6,$0C,$88,$16,$09,$80,$A8,$17,$10,$03,$0D,$37,$DE  ; 949B "U.............7."
        .byte $7E,$B9,$B5,$D6,$7A,$EA,$A0,$80,$00,$5F,$FE,$A8,$C0,$06,$0C,$00  ; 94AB "~...z...._......"
        .byte $03,$82,$01,$0F,$26,$18,$F8,$E8,$A0,$60,$A0,$88,$6A,$01,$03,$02  ; 94BB "....&....`..j..."
        .byte $08,$2B,$C0,$06,$50,$20,$82,$2F,$DC,$E0,$00,$00,$0A,$2B,$E9,$25  ; 94CB ".+..P ./.....+.%"
        .byte $17,$DE,$25,$15,$56,$5A,$6A,$E3,$8D,$25,$7B,$A9,$A5,$95,$5D,$5D  ; 94DB "..%.VZj..%{...]]"
        .byte $7D,$B5,$57,$5B,$6E,$73,$B3,$80,$C3,$03,$57,$17,$5F,$DF,$CF,$97  ; 94EB "}.W[ns....W._..."
        .byte $97,$95,$E9,$A9,$AA,$BA,$EA,$FB,$FF,$FF,$55,$57,$57,$7F,$FE,$FA  ; 94FB "..........UWW..."
        .byte $EA,$AA,$FD,$F6,$F5,$7E,$56,$AA,$AA,$A2,$FF,$FF,$FE,$F2,$FD,$F9  ; 950B ".....~V........."
        .byte $C9,$25,$96,$56,$55,$C1,$01,$21,$7F,$5A,$5B,$5E,$6B,$AF,$BF,$FC  ; 951B ".%.VU..!.Z[^k..."
        .byte $B0,$E8,$EA,$E8,$AA,$AA,$A1,$A9,$25,$27,$17,$DE,$DE,$D8,$7A,$E8  ; 952B "........%'....z."
        .byte $AA,$8D,$AC,$B4,$B0,$B0,$BD,$FF,$D7,$C3,$81,$02,$E0,$F8,$C5,$8B  ; 953B "................"
        .byte $02,$25,$09,$83,$F2,$17,$11,$A4,$F9,$9E,$BB,$AE,$6B,$39,$1B,$08  ; 954B ".%..........k9.."
        .byte $00,$80,$60,$F0,$FC,$E6,$E9,$0C,$C4,$20,$03,$AD,$29,$0A,$83,$C1  ; 955B "..`...... ..)..."
        .byte $11,$06,$C0,$60,$90,$BC,$A6,$AD,$86,$98,$10,$02,$D5,$2D,$83,$CE  ; 956B "...`.........-.."
        .byte $1A,$C0,$80,$30,$7F,$1B,$12,$00,$00,$FE,$BA,$AA,$AA,$AA,$EA,$BA  ; 957B "...0............"
        .byte $5E,$EE,$AB,$AF,$AA,$AA,$AA,$A9,$A5,$FA,$EA,$E6,$AA,$9A,$65,$95  ; 958B "^.............e."
        .byte $55,$E9,$A9,$99,$55,$95,$55,$55,$55,$FF,$F3,$FC,$F3,$CC,$33,$CC  ; 959B "U...U.UUU.....3."
        .byte $F3,$0C,$33,$CC,$C2,$02,$C2,$46,$10,$02,$0B,$0A,$06,$0A,$19,$65  ; 95AB "..3....F.......e"
        .byte $A5,$91,$50,$10,$E8,$A0,$E0,$80,$80,$88,$64,$0E,$08,$0B,$0E,$2D  ; 95BB "..P.......d....-"
        .byte $34,$A4,$A4,$90,$50,$8A,$A2,$1A,$66,$03,$0F,$0F,$2B,$2E,$AC,$A0  ; 95CB "4...P...f...+..."
        .byte $A0,$A0,$80,$00,$41,$03,$07,$0F,$1E,$39,$74,$A4,$AC,$B0,$D0,$41  ; 95DB "....A....9t....A"
        .byte $41,$02,$06,$1E,$36,$15,$D9,$5A,$6C,$AB,$99,$AA,$AB,$B9,$E8,$E8  ; 95EB "A...6..Zl......."
        .byte $EC,$A0,$A0,$B0,$01,$01,$01,$01,$09,$0B,$0B,$0B,$95,$95,$95,$B1  ; 95FB "................"
        .byte $F5,$F5,$D4,$F5,$7D,$9D,$AF,$A7,$A7,$A9,$AA,$AA,$6A,$6A,$6A,$62  ; 960B "....}.......jjjb"
        .byte $6A,$AB,$AB,$AF,$8E,$A9,$AD,$B7,$DC,$DA,$F8,$7A,$AF,$97,$55,$15  ; 961B "j..........z..U."
        .byte $55,$15,$55,$11,$5F,$7F,$FE,$FA,$EA,$AA,$A8,$AA,$15,$14,$14,$C0  ; 962B "U.U._..........."
        .byte $03,$06,$14,$00,$50,$14,$14,$50,$C1,$73,$C1,$10,$01,$15,$C4,$10  ; 963B "....P..P.s......"
        .byte $03,$40,$50,$14,$C1,$10,$C1,$03,$01,$00,$80,$69,$11,$C0,$20,$06  ; 964B ".@P........i.. ."
        .byte $54,$00,$05,$14,$14,$05,$C0,$26,$C0,$10,$C2,$33,$CE,$10,$CD,$01  ; 965B "T......&...3...."
        .byte $C4,$60,$C1,$40,$C2,$1D,$02,$05,$01,$C1,$01,$04,$05,$00,$50,$40  ; 966B ".`.@..........P@"
        .byte $C1,$01,$01,$50,$DE,$70,$03,$CC,$33,$C3,$81,$31,$04,$08,$FF,$2E  ; 967B "...P.p..3..1...."
        .byte $2A,$A8,$A0,$88,$20,$80,$8D,$3C,$09,$0C,$02,$0F,$0E,$2C,$3A,$B8  ; 968B "*... ..<.....,:."
        .byte $A2,$E8,$A2,$C0,$30,$C0,$CA,$1C,$04,$0F,$0C,$0C,$30,$C0,$14,$81  ; 969B "....0.......0..."
        .byte $47,$11,$20,$0B,$0A,$0A,$28,$28,$D4,$C0,$40,$40,$00,$01,$05,$02  ; 96AB "G. ...((..@@...."
        .byte $1B,$1B,$6D,$6F,$64,$B7,$8E,$DB,$E7,$B6,$2F,$39,$D9,$79,$CD,$85  ; 96BB "..mod...../9.y.."
        .byte $B0,$90,$80,$82,$DA,$02,$48,$0B,$0B,$09,$01,$01,$02,$00,$02,$AF  ; 96CB "......H........."
        .byte $A7,$9F,$97,$9F,$7F,$DF,$3F,$FF,$FF,$FF,$F3,$FF,$FF,$C3,$33,$BD  ; 96DB "......?.......3."
        .byte $2F,$AE,$AB,$82,$BB,$AF,$2B,$FA,$FA,$F0,$FA,$FE,$BF,$FD,$F5,$AA  ; 96EB "/.....+........."
        .byte $AB,$A2,$BB,$AF,$ED,$55,$57,$C3,$3F,$F5,$56,$59,$56,$58,$0A,$D5  ; 96FB ".....UW.?.VYVX.."
        .byte $56,$5A,$62,$42,$A2,$A8,$20,$BC,$FF,$F0,$F0,$FC,$F3,$CC,$30,$81  ; 970B "VZbB.. .......0."
        .byte $DE,$09,$C3,$8A,$85,$0A,$0E,$C3,$08,$80,$85,$09,$06,$3F,$0F,$03  ; 971B ".............?.."
        .byte $0C,$03,$FC,$C1,$5A,$03,$FF,$30,$3F,$C2,$28,$04,$F0,$CC,$30,$27  ; 972B "....Z..0?.(...0'"
        .byte $80,$70,$15,$81,$34,$14,$10,$5A,$AA,$8E,$A2,$F0,$78,$EC,$73,$80  ; 973B ".p..4..Z....x.s."
        .byte $90,$B0,$F0,$E4,$7C,$CD,$9F,$C6,$C8,$C4,$08,$08,$A0,$B8,$AC,$2A  ; 974B "....|..........*"
        .byte $0A,$22,$08,$02,$C1,$0C,$03,$CC,$C3,$C0,$8E,$C8,$1A,$02,$0A,$02  ; 975B ".".............."
        .byte $C3,$08,$04,$EA,$BA,$AA,$2A,$C1,$0C,$01,$BF,$82,$6E,$12,$C0,$76  ; 976B "......*.....n..v"
        .byte $C4,$01,$00,$10,$12,$12,$12,$27,$27,$26,$67,$67,$27,$27,$68,$78  ; 977B ".......''&gg''hx"
        .byte $67,$16,$16,$12,$D6,$01,$0C,$89,$27,$27,$27,$26,$27,$79,$89,$89  ; 978B "g.......'''&'y.."
        .byte $9B,$4B,$27,$CB,$29,$06,$17,$17,$79,$17,$79,$19,$C4,$0E,$10,$12  ; 979B ".K'.)...y.y....."
        .byte $79,$27,$27,$78,$27,$78,$29,$9B,$BC,$69,$9B,$69,$27,$67,$36,$C8  ; 97AB "y''x'x)..i.i'g6."
        .byte $43,$06,$12,$78,$78,$78,$79,$18,$C4,$0C,$C0,$4E,$C0,$54,$0B,$28  ; 97BB "C..xxxy....N.T.("
        .byte $89,$89,$89,$27,$27,$89,$7A,$7A,$67,$6E,$C2,$49,$C0,$3E,$08,$17  ; 97CB "...''.zzgn.I.>.."
        .byte $17,$17,$1A,$17,$1A,$78,$12,$C0,$08,$02,$12,$12,$C0,$11,$10,$12  ; 97DB ".....x.........."
        .byte $28,$89,$78,$28,$28,$89,$17,$17,$7A,$7A,$27,$8B,$9A,$47,$17,$C0  ; 97EB "(.x((...zz'..G.."
        .byte $7A,$06,$89,$79,$78,$17,$59,$27,$C0,$76,$10,$17,$79,$79,$79,$17  ; 97FB "z..yx.Y'.v..yyy."
        .byte $18,$17,$78,$17,$17,$78,$26,$12,$78,$27,$89,$C0,$2B,$C0,$37,$10  ; 980B "..x..x&.x'..+.7."
        .byte $7A,$7A,$79,$89,$6B,$47,$16,$16,$12,$89,$78,$79,$78,$79,$27,$79  ; 981B "zzy.kG....xyxy'y"
        .byte $C0,$07,$C0,$06,$08,$79,$27,$78,$79,$17,$78,$78,$27,$C0,$7A,$C0  ; 982B ".....y'xy.xx'.z."
        .byte $28,$01,$27,$C0,$26,$C0,$01,$07,$9B,$6B,$12,$12,$13,$6D,$12,$C1  ; 983B "(.'.&....k...m.."
        .byte $1F,$01,$12,$C0,$55,$03,$17,$7A,$17,$C1,$33,$0A,$79,$18,$17,$18  ; 984B "....U..z..3.y..."
        .byte $27,$67,$78,$27,$27,$28,$C0,$A6,$C1,$F8,$02,$79,$69,$C0,$28,$02  ; 985B "'gx''(.....yi.(."
        .byte $36,$36,$C0,$C1,$01,$18,$C0,$90,$01,$17,$C0,$2A,$C0,$7D,$04,$58  ; 986B "66.........*.}.X"
        .byte $12,$78,$79,$C0,$C8,$04,$67,$16,$89,$89,$C0,$F4,$02,$12,$78,$C0  ; 987B ".xy...g.......x."
        .byte $2E,$03,$78,$26,$16,$C0,$27,$C0,$E9,$03,$12,$12,$19,$C0,$26,$02  ; 988B "..x&..'.......&."
        .byte $79,$9A,$C0,$04,$06,$7A,$7A,$18,$18,$17,$1A,$C0,$76,$04,$16,$69  ; 989B "y....zz.....v..i"
        .byte $78,$27,$C0,$A9,$C0,$63,$04,$7A,$7A,$12,$36,$C0,$27,$C0,$29,$C0  ; 98AB "x'...c.zz.6.'.)."
        .byte $2B,$C0,$45,$C0,$EA,$01,$17,$C1,$01,$03,$27,$78,$17,$C0,$28,$03  ; 98BB "+.E.......'x..(."
        .byte $12,$6E,$6E,$C0,$28,$C0,$7E,$08,$78,$7A,$7C,$12,$6A,$67,$17,$27  ; 98CB ".nn.(.~.xz|.jg.'"
        .byte $C0,$52,$C0,$68,$C0,$C6,$11,$57,$89,$1A,$18,$79,$78,$79,$78,$78  ; 98DB ".R.h...W...yxyxx"
        .byte $17,$79,$12,$27,$26,$12,$12,$6E,$C1,$F9,$C0,$A4,$01,$7A,$80,$BF  ; 98EB ".y.'&..n.....z.."
        .byte $01,$06,$79,$17,$9A,$9C,$27,$12,$C0,$C5,$C2,$C2,$C1,$41,$20,$79  ; 98FB "..y...'......A y"
        .byte $79,$78,$27,$78,$12,$27,$6E,$16,$12,$12,$6B,$27,$17,$28,$28,$27  ; 990B "yx'x.'n...k'.(('"
        .byte $78,$7B,$6C,$67,$78,$8A,$36,$3B,$3B,$67,$12,$12,$78,$89,$12,$80  ; 991B "x{lgx.6;;g..x..."
        .byte $10,$01,$C1,$67,$C0,$4D,$1B,$17,$7A,$78,$12,$67,$16,$67,$67,$67  ; 992B "...g.M..zx.g.ggg"
        .byte $67,$69,$89,$78,$78,$7A,$7A,$7C,$12,$12,$7A,$13,$13,$36,$13,$67  ; 993B "gi.xxzz|..z..6.g"
        .byte $12,$67,$C1,$9B,$01,$78,$C0,$BF,$08,$12,$12,$46,$46,$68,$79,$19  ; 994B ".g...x.....FFhy."
        .byte $79,$C1,$09,$02,$12,$78,$C0,$2A,$80,$B9,$01,$06,$BC,$16,$16,$68  ; 995B "y....x.*.......h"
        .byte $67,$13,$C0,$01,$01,$7A,$C0,$CE,$85,$E9,$01,$03,$16,$1E,$1E,$82  ; 996B "g....z.........."
        .byte $1C,$02,$10,$27,$67,$67,$16,$16,$67,$27,$7A,$6E,$69,$BC,$3C,$13  ; 997B "...'gg..g'zni.<."
        .byte $36,$36,$57,$C2,$28,$04,$12,$12,$36,$13,$C1,$29,$16,$46,$6E,$46  ; 998B "66W.(...6..).FnF"
        .byte $1E,$16,$1C,$1E,$46,$12,$14,$12,$67,$16,$6E,$16,$16,$16,$26,$79  ; 999B "....F...g.n...&y"
        .byte $7A,$16,$3B,$C0,$1B,$C3,$50,$02,$67,$16,$C0,$05,$C2,$4E,$03,$6E  ; 99AB "z.;...P.g....N.n"
        .byte $6E,$14,$C0,$51,$06,$6E,$6E,$46,$14,$67,$46,$C0,$A0,$C0,$E8,$10  ; 99BB "n..Q.nnF.gF....."
        .byte $27,$6C,$6B,$13,$13,$36,$36,$37,$13,$17,$18,$13,$37,$13,$13,$16  ; 99CB "'lk..667....7..."
        .byte $C2,$9A,$03,$46,$6E,$1E,$C0,$46,$03,$1E,$1E,$46,$C0,$28,$C0,$23  ; 99DB "...Fn..F...F.(.#"
        .byte $01,$27,$C0,$04,$01,$17,$C1,$BD,$0D,$13,$37,$57,$57,$15,$37,$35  ; 99EB ".'........7WW.75"
        .byte $57,$36,$56,$16,$67,$14,$C2,$26,$C1,$A3,$C0,$2A,$03,$4E,$46,$27  ; 99FB "W6V.g..&...*.NF'"
        .byte $80,$61,$01,$C1,$F4,$0C,$27,$79,$6E,$36,$28,$13,$37,$35,$35,$13  ; 9A0B ".a....'yn6(.755."
        .byte $13,$37,$C0,$04,$04,$78,$67,$16,$46,$C0,$6F,$03,$12,$46,$14,$C1  ; 9A1B ".7...xg.F.o..F.."
        .byte $56,$03,$16,$6E,$46,$81,$A7,$02,$C0,$5C,$14,$36,$36,$67,$6C,$36  ; 9A2B "V..nF....\.66gl6"
        .byte $78,$18,$13,$13,$13,$37,$27,$23,$13,$27,$12,$89,$36,$13,$46,$C3  ; 9A3B "x....7'#.'..6.F."
        .byte $78,$C1,$2E,$01,$6E,$C0,$28,$C0,$58,$C1,$01,$C1,$BB,$02,$9A,$89  ; 9A4B "x...n.(.X......."
        .byte $C0,$7A,$02,$27,$13,$C0,$27,$01,$37,$C1,$10,$02,$16,$16,$C0,$27  ; 9A5B ".z.'..'.7......'"
        .byte $C5,$01,$01,$27,$C4,$27,$13,$36,$16,$16,$7E,$17,$27,$17,$78,$89  ; 9A6B "...'.'.6..~.'.x."
        .byte $13,$13,$17,$39,$18,$69,$16,$12,$17,$67,$82,$3C,$02,$01,$16,$C2  ; 9A7B "...9.i...g.<...."
        .byte $26,$C0,$4D,$03,$6E,$16,$1E,$C1,$07,$0C,$6E,$67,$7A,$27,$79,$27  ; 9A8B "&.M.n.....ngz'y'"
        .byte $89,$89,$39,$25,$79,$77,$D0,$01,$02,$12,$16,$C0,$50,$C0,$D4,$80  ; 9A9B "..9%yw......P..."
        .byte $8A,$01,$81,$00,$03,$06,$12,$59,$59,$39,$36,$36,$82,$3C,$01,$81  ; 9AAB ".......YY966.<.."
        .byte $0C,$02,$80,$E9,$01,$C2,$1D,$03,$46,$14,$12,$00,$04,$03,$03,$03  ; 9ABB "........F......."
        .byte $0A,$C3,$01,$06,$09,$0A,$0F,$0E,$0E,$03,$D3,$01,$C7,$26,$06,$0B  ; 9ACB ".............&.."
        .byte $0A,$0C,$0C,$0A,$0A,$CA,$29,$02,$09,$09,$C1,$14,$C5,$28,$C3,$4C  ; 9ADB "......)......(.L"
        .byte $06,$0F,$0C,$0F,$0B,$0C,$0B,$C0,$29,$01,$03,$C9,$29,$C1,$1B,$C7  ; 9AEB "........)...)..."
        .byte $27,$C0,$38,$01,$09,$C4,$55,$03,$0B,$0F,$0F,$C1,$13,$01,$08,$C0  ; 9AFB "'.8...U........."
        .byte $15,$C0,$04,$0E,$0F,$0A,$0F,$0F,$03,$09,$08,$08,$07,$0A,$08,$03  ; 9B0B "................"
        .byte $0A,$03,$C0,$26,$C0,$2A,$C0,$16,$02,$0F,$0A,$C0,$52,$01,$0E,$C0  ; 9B1B "...&.*......R..."
        .byte $29,$C1,$AC,$C3,$04,$01,$0C,$C1,$6B,$C1,$0A,$03,$09,$07,$03,$C3  ; 9B2B ").......k......."
        .byte $13,$C3,$29,$C0,$7C,$02,$0F,$0E,$C0,$B3,$C7,$01,$C6,$1E,$01,$06  ; 9B3B "..).|..........."
        .byte $C0,$0A,$C2,$4F,$C0,$01,$06,$0F,$0C,$0E,$03,$06,$06,$C0,$29,$C5  ; 9B4B "...O..........)."
        .byte $1E,$02,$0F,$09,$C5,$2C,$C8,$06,$C1,$68,$01,$0E,$C0,$27,$C1,$28  ; 9B5B ".....,...h...'.("
        .byte $C2,$8D,$C0,$77,$03,$08,$0C,$08,$C1,$1E,$C0,$8C,$02,$08,$0E,$C7  ; 9B6B "...w............"
        .byte $63,$C0,$0D,$08,$06,$0E,$0E,$06,$03,$0A,$09,$03,$C0,$CC,$C0,$28  ; 9B7B "c..............("
        .byte $C0,$04,$C0,$8B,$C0,$58,$01,$03,$81,$34,$01,$C3,$9E,$C0,$03,$03  ; 9B8B ".....X...4......"
        .byte $0B,$09,$0E,$C0,$27,$C0,$29,$03,$03,$03,$0C,$C0,$1C,$C8,$74,$C0  ; 9B9B "....'.).......t."
        .byte $3B,$02,$06,$0F,$C0,$23,$C4,$C9,$02,$06,$0E,$C2,$08,$C0,$29,$C4  ; 9BAB ";....#........)."
        .byte $88,$C2,$69,$C1,$28,$06,$0A,$07,$06,$06,$0F,$0E,$C4,$28,$C0,$17  ; 9BBB "..i.(........(.."
        .byte $C0,$92,$03,$0D,$0C,$06,$C6,$F3,$C7,$28,$01,$0F,$C0,$BB,$C5,$28  ; 9BCB ".........(.....("
        .byte $08,$0F,$08,$0A,$0B,$0B,$0D,$0F,$0A,$C0,$28,$C0,$1A,$C1,$35,$C2  ; 9BDB "..........(...5."
        .byte $04,$02,$09,$0C,$C0,$0E,$03,$0C,$0F,$0F,$C0,$E7,$C1,$26,$0C,$0B  ; 9BEB ".............&.."
        .byte $0F,$06,$06,$0C,$06,$0D,$0E,$06,$08,$06,$08,$C3,$28,$03,$0C,$03  ; 9BFB "............(..."
        .byte $03,$C0,$D8,$84,$BE,$01,$02,$0B,$06,$C1,$CC,$C2,$4F,$C0,$07,$02  ; 9C0B "............O..."
        .byte $06,$06,$C0,$5F,$C0,$01,$C2,$CD,$C1,$27,$01,$0F,$C0,$71,$C1,$B0  ; 9C1B "..._.....'...q.."
        .byte $C1,$25,$C0,$04,$C0,$4E,$04,$0F,$06,$0D,$0C,$C2,$28,$01,$0B,$C2  ; 9C2B ".%...N......(..."
        .byte $2B,$C2,$25,$C0,$27,$C2,$29,$02,$06,$09,$C0,$0C,$06,$0E,$0E,$09  ; 9C3B "+.%.'.)........."
        .byte $0A,$0E,$0B,$C1,$44,$01,$0B,$C2,$28,$81,$6E,$01,$C0,$44,$C0,$04  ; 9C4B "....D...(.n..D.."
        .byte $C0,$25,$C4,$2A,$02,$0A,$0E,$C0,$E5,$C0,$76,$C2,$D0,$C1,$78,$02  ; 9C5B ".%.*......v...x."
        .byte $0D,$0D,$C1,$2D,$01,$0E,$C3,$7F,$C4,$28,$C0,$42,$01,$0F,$C6,$FB  ; 9C6B "...-.....(.B...."
        .byte $C0,$A7,$C1,$F9,$04,$07,$0A,$08,$08,$C1,$22,$01,$06,$C2,$26,$C2  ; 9C7B ".........."...&."
        .byte $5F,$01,$0C,$C0,$2A,$C2,$FE,$80,$64,$02,$C0,$51,$01,$07,$C0,$0A  ; 9C8B "_...*...d..Q...."
        .byte $03,$0B,$0B,$05,$C1,$2F,$C1,$DB,$C1,$C2,$C0,$0A,$C1,$34,$01,$0C  ; 9C9B "...../.......4.."
        .byte $C2,$28,$02,$06,$0F,$C1,$E0,$C0,$0C,$80,$A1,$01,$02,$0D,$0D,$C3  ; 9CAB ".(.............."
        .byte $5D,$81,$BF,$01,$C1,$78,$C3,$9D,$C1,$50,$C0,$D6,$C1,$01,$C1,$91  ; 9CBB "]....x...P......"
        .byte $01,$0D,$C0,$76,$81,$93,$02,$03,$0A,$0C,$08,$C0,$10,$C1,$79,$C7  ; 9CCB "...v..........y."
        .byte $01,$01,$0A,$C0,$59,$C2,$F3,$C0,$B1,$C0,$7D,$C2,$27,$82,$79,$03  ; 9CDB "....Y.....}.'.y."
        .byte $01,$08,$C0,$9D,$C3,$53,$C2,$A7,$C0,$20,$C1,$07,$C1,$2B,$83,$22  ; 9CEB ".....S... ...+.""
        .byte $03,$03,$07,$0A,$07,$D0,$01,$C0,$A9,$C0,$63,$C1,$7C,$C2,$4C,$02  ; 9CFB "..........c.|.L."
        .byte $09,$0B,$C1,$01,$83,$3C,$01,$C0,$CC,$C1,$95,$C0,$0D,$C1,$85,$00  ; 9D0B ".....<.........."
        .byte $7F,$2C,$9F,$AA,$4C,$57,$61,$70,$B3,$00,$17,$57,$48,$D0,$D4,$6C  ; 9D1B ".,..LWap...WH..l"
        .byte $13,$2F,$12,$7F,$D6,$D9,$DC,$77,$C5,$C1,$39,$C1,$55,$DE,$6B,$7C  ; 9D2B "./.....w..9.U.k|"
        .byte $01,$00,$C9,$01,$08,$00,$03,$03,$00,$00,$0F,$3F,$FF,$C0,$01,$04  ; 9D3B "...........?...."
        .byte $00,$00,$F0,$FC,$C3,$08,$C1,$12,$C1,$08,$C3,$12,$C3,$28,$12,$C0  ; 9D4B ".............(.."
        .byte $C0,$FF,$D5,$D5,$D6,$D9,$D9,$D6,$AA,$FF,$55,$56,$96,$56,$56,$96  ; 9D5B "..........UV.VV."
        .byte $AA,$C2,$3D,$01,$0F,$C0,$01,$C0,$3F,$C9,$01,$01,$F0,$C0,$47,$C1  ; 9D6B "..=.....?.....G."
        .byte $48,$C2,$35,$03,$F0,$F0,$F0,$C1,$38,$C0,$03,$C1,$38,$06,$96,$5A  ; 9D7B "H.5.....8...8..Z"
        .byte $5A,$9A,$AA,$3F,$C0,$01,$C1,$36,$03,$FF,$FF,$FC,$C2,$29,$C0,$08  ; 9D8B "Z..?...6.....).."
        .byte $03,$3C,$03,$03,$C0,$0E,$C0,$01,$01,$F0,$C0,$01,$04,$15,$6A,$6E  ; 9D9B ".<............jn"
        .byte $7F,$C1,$01,$04,$54,$A9,$B9,$FD,$C1,$01,$04,$3F,$D5,$F5,$DF,$C1  ; 9DAB "....T......?...."
        .byte $01,$04,$FC,$57,$5F,$FB,$C1,$01,$04,$D7,$D7,$55,$AA,$C1,$04,$12  ; 9DBB "...W_......U...."
        .byte $3F,$F5,$D5,$D6,$D9,$DA,$D5,$D6,$FC,$5F,$57,$97,$57,$A7,$67,$97  ; 9DCB "?........_W.W.g."
        .byte $0F,$03,$C0,$CC,$C0,$01,$C5,$7D,$04,$F0,$C0,$C0,$C0,$C1,$10,$10  ; 9DDB ".......}........"
        .byte $7F,$6F,$6F,$6B,$6B,$6A,$6A,$15,$FD,$F9,$F9,$E9,$E9,$A9,$A9,$54  ; 9DEB ".ookkjj........T"
        .byte $C2,$4D,$03,$FA,$EA,$3F,$C2,$4D,$03,$AF,$AB,$FC,$C1,$44,$04,$D5  ; 9DFB ".M...?.M.....D.."
        .byte $F5,$FF,$3F,$C1,$44,$03,$57,$5F,$FF,$C0,$94,$01,$56,$C1,$01,$04  ; 9E0B "..?.D.W_....V..."
        .byte $AA,$FF,$FF,$55,$C0,$01,$06,$55,$AA,$03,$03,$02,$03,$C1,$01,$01  ; 9E1B "...U...U........"
        .byte $C0,$C4,$01,$10,$FF,$D5,$D7,$DD,$D7,$D5,$D5,$AA,$FF,$D5,$56,$5A  ; 9E2B "..............VZ"
        .byte $D6,$D6,$76,$BA,$82,$46,$01,$80,$04,$01,$C0,$7A,$C6,$7B,$C3,$D9  ; 9E3B "..v..F.....z.{.."
        .byte $06,$55,$AA,$5A,$6A,$AA,$AA,$C1,$08,$04,$A5,$A9,$AA,$AA,$85,$71  ; 9E4B ".U.Zj..........q"
        .byte $01,$C3,$30,$04,$F5,$D5,$00,$00,$C0,$05,$C0,$61,$C0,$2F,$02,$5F  ; 9E5B "..0........a./._"
        .byte $57,$C0,$08,$82,$66,$01,$C0,$0B,$C0,$28,$C2,$0B,$C0,$7F,$C2,$80  ; 9E6B "W...f....(......"
        .byte $C0,$8F,$C2,$90,$C1,$10,$04,$57,$5F,$7E,$FB,$C1,$10,$03,$EF,$BF  ; 9E7B ".......W_~......"
        .byte $FF,$C2,$20,$04,$FB,$EF,$BF,$03,$C1,$10,$04,$D6,$F6,$EE,$BF,$81  ; 9E8B ".. ............."
        .byte $8D,$01,$08,$0F,$0E,$0F,$0F,$C0,$C0,$B0,$F0,$C1,$01,$12,$FF,$D7  ; 9E9B "................"
        .byte $DD,$F5,$DD,$D7,$DD,$BA,$FF,$55,$57,$BE,$DA,$5A,$9A,$AA,$00,$03  ; 9EAB ".......UW..Z...."
        .byte $83,$AF,$01,$08,$F0,$FC,$FC,$FC,$FB,$EE,$FB,$EE,$C2,$66,$03,$0F  ; 9EBB ".............f.."
        .byte $3D,$F5,$C0,$8E,$02,$3D,$F5,$C0,$4C,$01,$3D,$C0,$8E,$CD,$01,$04  ; 9ECB "=....=..L.=....."
        .byte $6A,$6F,$6F,$6F,$C0,$08,$06,$55,$A9,$F9,$F9,$F9,$7C,$C1,$A6,$C2  ; 9EDB "jooo...U....|..."
        .byte $A8,$03,$C0,$7C,$5F,$C4,$B0,$0C,$00,$F0,$7C,$5F,$56,$D6,$D6,$F6  ; 9EEB "...|_.....|_V..."
        .byte $E6,$BE,$3E,$3E,$C4,$33,$02,$AA,$56,$C4,$B0,$0C,$55,$57,$56,$5B  ; 9EFB "..>>.3..V...UWV["
        .byte $5F,$7F,$7C,$BC,$EC,$B0,$F0,$C0,$C1,$2B,$03,$3F,$0E,$0B,$C2,$FC  ; 9F0B "_.|......+.?...."
        .byte $01,$0B,$C0,$84,$81,$04,$02,$08,$F0,$F0,$E0,$F0,$FC,$B8,$FC,$F8  ; 9F1B "................"
        .byte $C1,$E3,$C1,$01,$C0,$88,$C1,$18,$01,$FF,$C1,$9C,$04,$BB,$EF,$BB  ; 9F2B "................"
        .byte $EF,$81,$0F,$01,$C1,$AC,$01,$00,$84,$31,$01,$C1,$05,$01,$3D,$C0  ; 9F3B ".........1....=."
        .byte $A3,$C0,$05,$C2,$69,$02,$6F,$6A,$C3,$71,$02,$F9,$A9,$C3,$08,$02  ; 9F4B "....i.oj.q......"
        .byte $F0,$7C,$C6,$A0,$C0,$0B,$C0,$A0,$84,$51,$01,$C0,$5B,$01,$AA,$C1  ; 9F5B ".|.......Q..[..."
        .byte $98,$01,$3B,$C0,$78,$81,$CA,$01,$C0,$9D,$C0,$B3,$02,$D6,$EA,$C1  ; 9F6B "..;.x..........."
        .byte $2C,$06,$57,$57,$57,$AB,$F8,$E0,$C0,$A1,$03,$C0,$C0,$80,$C0,$27  ; 9F7B ",.WWW..........'"
        .byte $C2,$B8,$C0,$2F,$C2,$C8,$20,$F5,$DF,$DD,$DD,$DF,$F5,$FD,$F5,$5F  ; 9F8B ".../.. ........_"
        .byte $F7,$77,$77,$F7,$5F,$7F,$5F,$3E,$3F,$3F,$3B,$3F,$3F,$2F,$FF,$FC  ; 9F9B ".ww._._>??;??/.."
        .byte $F8,$F8,$F8,$FC,$E8,$FC,$FB,$C2,$B5,$C1,$B1,$C0,$B2,$0C,$BB,$FE  ; 9FAB "................"
        .byte $FB,$EE,$BF,$EF,$BB,$EE,$BB,$EE,$BF,$FF,$C1,$BE,$01,$BF,$C1,$1C  ; 9FBB "................"
        .byte $0A,$FE,$FB,$FE,$FB,$FE,$F8,$EC,$FF,$55,$5A,$C0,$01,$C0,$E5,$02  ; 9FCB ".........UZ....."
        .byte $55,$95,$C0,$01,$03,$55,$AA,$F7,$C4,$01,$01,$DE,$C4,$01,$01,$03  ; 9FDB "U....U.........."
        .byte $84,$F1,$01,$11,$95,$D5,$F5,$F5,$E5,$B5,$F5,$FA,$56,$57,$5F,$5F  ; 9FEB "............VW__"
        .byte $5F,$5E,$5B,$AF,$C0,$C4,$18,$C3,$DE,$01,$FF,$84,$07,$02,$81,$96  ; 9FFB "_^[............."
        .byte $02,$C2,$BA,$01,$AB,$C3,$10,$02,$D7,$EB,$C3,$10,$06,$D5,$EA,$FF  ; A00B "................"
        .byte $BF,$FF,$FE,$C0,$8C,$03,$FF,$BE,$FA,$C0,$77,$C0,$04,$01,$0F,$C4  ; A01B "..........w....."
        .byte $59,$C0,$88,$01,$0E,$C2,$08,$C0,$9E,$01,$FF,$C0,$14,$C1,$9E,$01  ; A02B "Y..............."
        .byte $AA,$C0,$01,$C0,$18,$01,$C2,$C3,$20,$02,$BB,$EC,$C1,$08,$03,$B8  ; A03B "........ ......."
        .byte $E0,$80,$C2,$30,$01,$96,$C3,$01,$02,$AA,$95,$C3,$01,$04,$AA,$FF  ; A04B "...0............"
        .byte $EF,$FF,$C2,$5B,$04,$EE,$FA,$FE,$BB,$C1,$58,$03,$9A,$9A,$A6,$C2  ; A05B "...[......X....."
        .byte $01,$C1,$8A,$C0,$E7,$C1,$73,$C1,$23,$08,$BF,$FA,$FA,$FE,$EB,$FE  ; A06B "......s.#......."
        .byte $FA,$BE,$C0,$20,$C0,$01,$C0,$24,$C3,$B2,$C1,$21,$C3,$C0,$02,$D7  ; A07B "... ...$...!...."
        .byte $D7,$C3,$B0,$02,$57,$57,$C1,$08,$04,$57,$AB,$D6,$D6,$C1,$08,$02  ; A08B "....WW...W......"
        .byte $D6,$EA,$C0,$B6,$C2,$43,$01,$FE,$C2,$B8,$02,$EE,$FB,$C1,$5C,$C1  ; A09B ".....C........\."
        .byte $42,$01,$FF,$C4,$D1,$02,$FE,$BA,$C0,$1A,$10,$FA,$FA,$FB,$7D,$7D  ; A0AB "B.............}}"
        .byte $7D,$55,$AA,$7D,$7D,$7D,$9F,$9F,$9F,$55,$AA,$C0,$05,$01,$FF,$C4  ; A0BB "}U.}}}...U......"
        .byte $99,$04,$FE,$EA,$FE,$FB,$C1,$F4,$C3,$58,$04,$56,$AA,$D5,$D5,$83  ; A0CB ".........X.V...."
        .byte $38,$03,$C5,$99,$C1,$58,$C1,$BC,$03,$55,$7F,$6A,$82,$0A,$04,$03  ; A0DB "8....X...U.j...."
        .byte $55,$FD,$A9,$81,$0A,$04,$01,$E9,$81,$E6,$04,$80,$F3,$02,$81,$70  ; A0EB "U..............p"
        .byte $03,$06,$C3,$FF,$5F,$55,$D5,$AA,$81,$29,$02,$C0,$38,$C0,$76,$82  ; A0FB "...._U...)..8.v."
        .byte $20,$01,$C1,$38,$C1,$08,$18,$6A,$6A,$6B,$6B,$6F,$7F,$55,$AA,$E9  ; A10B " ..8...jjkko.U.."
        .byte $A9,$A9,$E9,$F9,$FD,$55,$AA,$5F,$57,$55,$95,$59,$55,$96,$AA,$C0  ; A11B ".....U._WU.YU..."
        .byte $3C,$04,$56,$65,$55,$5A,$81,$98,$03,$04,$AA,$59,$59,$59,$81,$E0  ; A12B "<.VeUZ.....YYY.."
        .byte $04,$81,$68,$02,$C2,$47,$80,$5A,$04,$04,$AA,$FE,$FE,$FE,$C3,$53  ; A13B "..h..G.Z.......S"
        .byte $C4,$20,$C0,$9C,$C2,$0C,$00,$01,$00,$C9,$01,$01,$0C,$C1,$05,$19  ; A14B ". .............."
        .byte $30,$30,$30,$00,$00,$00,$55,$6A,$65,$65,$67,$67,$65,$6A,$55,$A9  ; A15B "000...UjeeggejU."
        .byte $56,$59,$D9,$D9,$59,$A9,$55,$AA,$66,$C0,$01,$06,$55,$AA,$FF,$FF  ; A16B "VY..Y.U.f...U..."
        .byte $AA,$55,$C1,$01,$C0,$08,$01,$5A,$C0,$01,$06,$5A,$55,$6B,$6D,$67  ; A17B ".U.....Z...ZUkmg"
        .byte $65,$C0,$28,$01,$D5,$C1,$28,$14,$F9,$79,$E9,$3F,$F5,$D5,$D6,$D9  ; A18B "e.(...(..y.?...."
        .byte $DA,$D5,$D6,$FC,$5F,$57,$97,$57,$A7,$67,$97,$55,$C3,$01,$03,$56  ; A19B "...._W.W.g.U...V"
        .byte $55,$A9,$C0,$01,$C0,$46,$03,$55,$A9,$BD,$C0,$01,$03,$55,$AA,$56  ; A1AB "U....F.U.....U.V"
        .byte $C4,$01,$01,$5A,$C3,$01,$11,$9A,$57,$AE,$6D,$67,$66,$67,$5D,$BA  ; A1BB "...Z....W.mgfg]."
        .byte $57,$AE,$9E,$BA,$E6,$9E,$57,$AA,$C1,$44,$04,$D5,$F5,$FF,$3F,$C0  ; A1CB "W.....W..D....?."
        .byte $44,$06,$97,$57,$5F,$FF,$FC,$5A,$C4,$01,$04,$3F,$D5,$F5,$DF,$C1  ; A1DB "D..W_..Z...?...."
        .byte $01,$04,$FC,$57,$5F,$FB,$C0,$01,$08,$FB,$FF,$FF,$55,$AA,$99,$99  ; A1EB "...W_.......U..."
        .byte $AA,$C0,$90,$C1,$A2,$02,$AA,$55,$C2,$1D,$03,$FA,$EA,$3F,$C2,$1D  ; A1FB ".......U.....?.."
        .byte $04,$AF,$AB,$FC,$57,$C0,$81,$C2,$B0,$C2,$80,$C0,$08,$C3,$80,$02  ; A20B "....W..........."
        .byte $55,$DA,$C4,$50,$04,$15,$6A,$6E,$7F,$C1,$01,$04,$54,$A9,$B9,$FD  ; A21B "U..P..jn....T..."
        .byte $C1,$01,$08,$FF,$EE,$BB,$FF,$AE,$BA,$FF,$AA,$C1,$08,$18,$BA,$EB  ; A22B "................"
        .byte $FF,$AA,$7F,$6F,$6F,$6B,$6B,$6A,$6A,$15,$FD,$F9,$F9,$E9,$E9,$A9  ; A23B "...ookkjj......."
        .byte $A9,$54,$5F,$57,$5F,$9F,$C1,$04,$04,$F5,$D5,$F5,$F6,$C1,$04,$02  ; A24B ".T_W_..........."
        .byte $FF,$EA,$C2,$01,$06,$EA,$FF,$AA,$AA,$AA,$BF,$C4,$08,$06,$AA,$EA  ; A25B "................"
        .byte $AA,$AA,$FF,$AB,$C3,$01,$C1,$10,$04,$AE,$BF,$EE,$AE,$C0,$18,$C2  ; A26B "................"
        .byte $19,$01,$EA,$C5,$01,$01,$BF,$C0,$2F,$04,$FF,$EA,$BF,$EA,$C4,$18  ; A27B "......../......."
        .byte $01,$AB,$C4,$01,$06,$AE,$AE,$AA,$FF,$EA,$EE,$C1,$47,$C3,$2B,$0D  ; A28B "............G.+."
        .byte $7D,$7D,$7D,$55,$AA,$7D,$7D,$7D,$9F,$9F,$9F,$55,$AA,$C0,$05,$01  ; A29B "}}}U.}}}...U...."
        .byte $AA,$C2,$63,$C4,$1E,$C1,$3D,$02,$BB,$EE,$C0,$02,$C3,$5C,$C1,$0F  ; A2AB "..c...=......\.."
        .byte $C1,$E0,$01,$FF,$C0,$01,$81,$5C,$01,$C0,$08,$C0,$2C,$C3,$01,$01  ; A2BB ".......\....,..."
        .byte $55,$C5,$01,$84,$08,$01,$83,$88,$01,$C0,$08,$C4,$30,$03,$55,$7F  ; A2CB "U...........0.U."
        .byte $6A,$C2,$EA,$03,$55,$FD,$A9,$C1,$EA,$02,$E9,$FF,$C3,$01,$C3,$DF  ; A2DB "j...U..........."
        .byte $C5,$74,$C8,$D7,$10,$6A,$6A,$6B,$6B,$6F,$7F,$55,$AA,$E9,$A9,$A9  ; A2EB ".t...jjkko.U...."
        .byte $E9,$F9,$FD,$55,$AA,$C1,$6B,$81,$34,$02,$C2,$08,$0C,$A9,$59,$59  ; A2FB "...U..k.4.....YY"
        .byte $6A,$55,$AA,$59,$59,$59,$59,$AA,$A9,$C4,$08,$02,$AA,$95,$C1,$01  ; A30B "jU.YYYY........."
        .byte $02,$AA,$59,$83,$F9,$01,$02,$AA,$59,$81,$69,$02,$04,$0C,$C3,$33  ; A31B "..Y.....Y.i....3"
        .byte $0F,$C0,$08,$06,$0C,$30,$C3,$CC,$F0,$00,$DE,$01,$FF,$01,$FF,$01  ; A32B ".....0.........."
        .byte $FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01,$FF,$01  ; A33B "................"
        .byte $FF,$01,$00,$09,$00,$00,$00,$01,$55,$40,$07,$FF,$D0,$C1,$03,$02  ; A34B "........U@......"
        .byte $5D,$50,$C1,$03,$23,$F7,$D0,$01,$DD,$40,$00,$55,$00,$05,$7D,$40  ; A35B "]P..#....@.U..}@"
        .byte $1D,$D7,$74,$1D,$7D,$74,$1D,$D7,$77,$04,$7D,$1F,$00,$7D,$04,$01  ; A36B "..t.}t..w.}..}.."
        .byte $D7,$40,$01,$D1,$D0,$07,$40,$74,$C1,$03,$06,$D0,$7D,$01,$50,$15  ; A37B ".@....@t....}.P."
        .byte $00,$EA,$40,$03,$00,$7D,$00,$C1,$03,$02,$77,$40,$C0,$03,$06,$00  ; A38B "..@..}....w@...."
        .byte $7F,$D0,$00,$15,$50,$CA,$40,$02,$05,$75,$C0,$03,$06,$D0,$07,$DF  ; A39B "....P.@..u......"
        .byte $D0,$01,$77,$C1,$40,$03,$01,$7D,$50,$C3,$40,$09,$DD,$D7,$74,$F4  ; A3AB "..w.@..}P.@...t."
        .byte $7D,$10,$10,$7D,$00,$C0,$80,$06,$07,$47,$40,$1D,$01,$D0,$C0,$03  ; A3BB "}..}.....G@....."
        .byte $06,$7D,$07,$D0,$54,$05,$40,$EB,$40,$C3,$80,$02,$01,$DD,$C0,$03  ; A3CB ".}..T.@.@......."
        .byte $20,$00,$07,$FD,$00,$05,$54,$00,$00,$40,$00,$01,$D0,$14,$07,$B4  ; A3DB " .....T..@......"
        .byte $69,$1E,$AD,$7D,$7A,$6B,$7D,$E9,$1A,$55,$A4,$05,$EB,$50,$01,$BE  ; A3EB "i..}zk}..U...P.."
        .byte $40,$C0,$03,$02,$00,$69,$C2,$2E,$03,$C3,$40,$01,$C0,$26,$D6,$01  ; A3FB "@....i....@..&.."
        .byte $02,$14,$00,$C3,$28,$12,$15,$7D,$54,$7A,$55,$AD,$E9,$EB,$6B,$A5  ; A40B "....(..}TzU...k."
        .byte $BE,$5A,$91,$BE,$46,$40,$69,$01,$E0,$3D,$E2,$80,$FF,$80,$F4,$01  ; A41B ".Z..F@i..=......"
        .byte $23,$05,$50,$00,$1A,$E4,$00,$1A,$69,$00,$1A,$A9,$00,$06,$9F,$00  ; A42B "#.P.....i......."
        .byte $1A,$D0,$00,$6B,$40,$51,$AD,$00,$65,$AD,$54,$69,$AB,$E9,$1A,$A6  ; A43B "...k@Q..e.Ti...."
        .byte $A9,$05,$51,$54,$E5,$4C,$18,$00,$01,$54,$00,$06,$B9,$15,$46,$99  ; A44B "..QT.L...T....F."
        .byte $6A,$96,$AB,$6F,$AA,$55,$69,$1A,$F4,$69,$06,$A4,$14,$01,$50,$DC  ; A45B "j..o.Ui..i....P."
        .byte $7F,$21,$1B,$A4,$00,$69,$A4,$00,$6A,$A4,$00,$F6,$90,$00,$07,$A4  ; A46B ".!...i..j......."
        .byte $00,$01,$E9,$00,$00,$7A,$45,$15,$7A,$59,$6B,$EA,$69,$6A,$9A,$A4  ; A47B ".....zE.zYk.ij.."
        .byte $15,$45,$50,$E5,$7F,$58,$15,$40,$00,$6E,$90,$00,$66,$91,$54,$EA  ; A48B ".EP..X.@.n..f.T."
        .byte $96,$A9,$55,$AA,$F9,$1F,$A4,$69,$1A,$90,$69,$05,$40,$14,$00,$01  ; A49B "..U....i..i.@..."
        .byte $55,$00,$07,$FF,$40,$07,$AE,$40,$07,$77,$40,$07,$FE,$40,$01,$F9  ; A4AB "U...@..@.w@..@.."
        .byte $00,$05,$FD,$55,$1E,$FF,$FD,$1F,$FB,$55,$1D,$FE,$40,$1D,$EF,$40  ; A4BB "...U.....U..@..@"
        .byte $1D,$FE,$40,$15,$EF,$40,$07,$EF,$90,$07,$BF,$90,$07,$BE,$D0,$1F  ; A4CB "..@..@.........."
        .byte $BE,$E4,$15,$55,$54,$6A,$AA,$A9,$7F,$FF,$FD,$55,$55,$55,$C7,$40  ; A4DB "...UTj.....UUU.@"
        .byte $02,$06,$66,$C9,$40,$01,$FB,$E5,$40,$21,$00,$55,$40,$01,$FF,$D0  ; A4EB "..f.@...@!.U@..."
        .byte $01,$BA,$D0,$01,$DD,$D0,$01,$BF,$D0,$00,$6F,$40,$55,$7F,$50,$7F  ; A4FB "..........o@U.P."
        .byte $FF,$B4,$55,$EF,$F4,$01,$BF,$74,$01,$FB,$74,$C1,$06,$08,$FB,$54  ; A50B "..U....t..t....T"
        .byte $06,$FB,$D0,$06,$FE,$D0,$C0,$40,$03,$1B,$BE,$F4,$D4,$40,$02,$99  ; A51B ".......@.....@.."
        .byte $90,$C6,$40,$01,$EF,$E7,$40,$61,$10,$3C,$04,$74,$7D,$1D,$1D,$7D  ; A52B "..@...@a.<.t}..}"
        .byte $74,$07,$FF,$D0,$15,$55,$54,$1A,$7D,$A4,$69,$FF,$69,$69,$77,$69  ; A53B "t....UT.}.i.iiwi"
        .byte $69,$FF,$D9,$6A,$7F,$69,$6A,$5D,$A9,$14,$6A,$44,$05,$BE,$53,$1A  ; A54B "i..j.ij]..jD..S."
        .byte $EB,$A4,$6A,$96,$AD,$6A,$6E,$6D,$79,$AE,$94,$75,$AE,$94,$11,$55  ; A55B "..j..jnmy..u...U"
        .byte $50,$01,$FF,$40,$06,$AA,$90,$00,$06,$BA,$90,$1A,$BA,$A4,$1A,$FA  ; A56B "P..@............"
        .byte $A9,$6A,$BA,$A9,$6B,$AA,$E9,$6A,$AB,$A9,$6A,$EA,$B9,$6A,$AA,$AA  ; A57B ".j..k..j..j..j.."
        .byte $6B,$AB,$A9,$6A,$AA,$A9,$7B,$BB,$B9,$C0,$55,$98,$99,$01,$D2,$80  ; A58B "k..j..{...U....."
        .byte $1E,$69,$E5,$DD,$69,$F5,$FF,$D7,$7D,$77,$5F,$1F,$7F,$7D,$1A,$55  ; A59B ".i..i...}w_..}.U"
        .byte $69,$06,$BE,$A4,$01,$EB,$90,$01,$A6,$90,$01,$BB,$90,$01,$AE,$C2  ; A5AB "i..............."
        .byte $03,$C4,$80,$FF,$80,$2A,$50,$00,$44,$65,$01,$99,$69,$41,$A9,$1A  ; A5BB ".....*P.De..iA.."
        .byte $A5,$DA,$1A,$69,$AA,$06,$9A,$5F,$05,$AA,$69,$41,$6A,$F4,$50,$6A  ; A5CB "...i..._..iAj.Pj"
        .byte $F4,$65,$AA,$F4,$1A,$AA,$D0,$05,$6A,$64,$00,$64,$64,$00,$50,$14  ; A5DB ".e......jd.dd.P."
        .byte $D5,$42,$23,$44,$00,$01,$99,$00,$01,$A9,$01,$55,$DA,$06,$A9,$AA  ; A5EB ".B#D.......U...."
        .byte $1A,$A6,$9F,$69,$A5,$69,$59,$A6,$B4,$46,$96,$F4,$56,$6A,$B4,$65  ; A5FB "...i.iY..F..Vj.e"
        .byte $AA,$B4,$1A,$9A,$40,$05,$D8,$40,$2A,$11,$00,$05,$66,$40,$59,$6A  ; A60B "....@..@*...f@Yj"
        .byte $41,$69,$A7,$5A,$A4,$AA,$69,$A4,$F5,$A6,$90,$69,$AA,$50,$1F,$A9  ; A61B "Ai.Z..i....i.P.."
        .byte $41,$1F,$A9,$05,$1F,$AA,$59,$07,$AA,$A4,$19,$A9,$50,$19,$19,$00  ; A62B "A.....Y.....P..."
        .byte $14,$05,$00,$D4,$40,$26,$00,$00,$66,$40,$00,$6A,$40,$00,$A7,$55  ; A63B "....@&..f@.j@..U"
        .byte $40,$AA,$6A,$90,$F6,$9A,$A4,$69,$5A,$69,$1E,$9A,$65,$1F,$96,$91  ; A64B "@.j....iZi..e..."
        .byte $1E,$A9,$95,$1E,$AA,$59,$01,$A6,$A4,$19,$19,$50,$D6,$40,$00,$01  ; A65B ".....Y.....P.@.."
        .byte $00,$C4,$01,$36,$00,$01,$55,$00,$06,$AA,$40,$1A,$95,$50,$19,$FF  ; A66B "...6..U...@..P.."
        .byte $D0,$17,$DD,$D0,$07,$FF,$D0,$05,$FF,$40,$1A,$55,$54,$6B,$A9,$AB  ; A67B ".........@.UTk.."
        .byte $6F,$96,$FB,$6A,$96,$A9,$1A,$A6,$FB,$05,$F6,$A9,$01,$FD,$54,$07  ; A68B "o..j..........T."
        .byte $DF,$40,$07,$47,$40,$03,$03,$00,$0C,$0C,$C0,$3E,$EF,$40,$0A,$01  ; A69B ".@.G@......>.@.."
        .byte $FF,$40,$01,$D7,$40,$00,$C3,$00,$03,$C9,$40,$36,$00,$55,$40,$01  ; A6AB ".@..@.....@6.U@."
        .byte $AA,$90,$05,$56,$A4,$07,$FF,$64,$07,$77,$D4,$07,$FF,$D0,$01,$FF  ; A6BB "...V...d.w......"
        .byte $50,$15,$55,$A4,$EA,$6A,$E9,$EF,$96,$F9,$6A,$96,$A9,$EF,$9A,$A4  ; A6CB "P.U..j....j....."
        .byte $6A,$9F,$50,$15,$7F,$40,$01,$F7,$D0,$01,$D1,$D0,$00,$C0,$C0,$00  ; A6DB "j.P..@.........."
        .byte $30,$30,$F1,$40,$C6,$80,$0A,$00,$30,$C0,$00,$50,$00,$05,$65,$00  ; A6EB "00.@....0..P..e."
        .byte $59,$C0,$9F,$06,$1A,$BE,$A4,$06,$BE,$90,$C3,$1C,$0C,$00,$7D,$00  ; A6FB "Y.............}."
        .byte $00,$69,$00,$01,$A6,$40,$00,$41,$00,$DD,$01,$02,$55,$00,$C3,$34  ; A70B ".i...@.A....U..4"
        .byte $12,$15,$7D,$54,$6A,$69,$A9,$69,$69,$69,$64,$69,$19,$50,$69,$45  ; A71B "..}Tji.iiidi.PiE"
        .byte $00,$14,$00,$E1,$01,$DA,$80,$01,$9A,$F5,$80,$03,$51,$69,$05,$C6  ; A72B "............Qi.."
        .byte $80,$FF,$01,$1C,$11,$50,$00,$66,$64,$05,$AA,$69,$5A,$AE,$1A,$AA  ; A73B ".....P.fd..iZ..."
        .byte $AA,$06,$AA,$A5,$06,$AE,$A4,$06,$95,$A4,$1A,$40,$69,$1D,$00,$1D  ; A74B "...........@i..."
        .byte $E4,$43,$10,$11,$00,$00,$66,$40,$15,$AA,$55,$6A,$AE,$6A,$AA,$AA  ; A75B ".C....f@..Uj.j.."
        .byte $1A,$AE,$A7,$C0,$40,$04,$19,$00,$69,$74,$E1,$40,$1E,$44,$00,$00  ; A76B "....@...it.@.D.."
        .byte $99,$00,$05,$AA,$50,$19,$BA,$A5,$69,$AA,$AA,$A4,$5A,$AA,$90,$1A  ; A77B "....P...i...Z..."
        .byte $BA,$90,$1A,$56,$90,$69,$01,$A4,$74,$00,$74,$C0,$7E,$E4,$43,$0D  ; A78B "...V.i..t.t.~.C."
        .byte $00,$AA,$54,$01,$BA,$A9,$55,$AA,$AA,$A9,$DA,$BA,$A4,$C1,$40,$02  ; A79B "..T...U.......@."
        .byte $00,$64,$CB,$80,$10,$0C,$00,$03,$2A,$30,$00,$BE,$00,$02,$BE,$80  ; A7AB ".d......*0......"
        .byte $01,$55,$40,$06,$AA,$81,$8C,$01,$80,$86,$01,$C0,$03,$08,$01,$E9  ; A7BB ".U@............."
        .byte $40,$07,$AA,$90,$07,$96,$C2,$03,$C0,$18,$01,$EA,$C1,$18,$C0,$06  ; A7CB "@..............."
        .byte $03,$05,$55,$50,$C7,$3F,$01,$03,$C0,$04,$06,$28,$30,$02,$AE,$00  ; A7DB "..UP.?.....(0..."
        .byte $00,$F3,$40,$06,$00,$30,$00,$0C,$A8,$C0,$D3,$80,$01,$6B,$C0,$0F  ; A7EB "..@..0.......k.."
        .byte $03,$D0,$06,$96,$C1,$03,$C0,$09,$02,$01,$AB,$C1,$40,$C0,$06,$CA  ; A7FB "............@..."
        .byte $40,$0C,$00,$00,$C0,$0C,$28,$00,$00,$BA,$80,$02,$BE,$00,$E8,$40  ; A80B "@.....(........@"
        .byte $18,$00,$82,$00,$08,$A2,$20,$0A,$BA,$A0,$02,$FF,$80,$05,$55,$50  ; A81B "...... .......UP"
        .byte $1F,$FF,$F4,$15,$55,$54,$07,$5D,$50,$82,$C0,$03,$1A,$50,$07,$55  ; A82B "....UT.]P....P.U"
        .byte $D0,$17,$FF,$D4,$69,$FF,$69,$6A,$7D,$A9,$7A,$BE,$AD,$79,$AA,$6D  ; A83B "....i.ij}.z..y.m"
        .byte $75,$AA,$5D,$11,$FF,$44,$01,$82,$6D,$03,$C0,$64,$22,$00,$06,$BA  ; A84B "u.]..D..m..d"..."
        .byte $90,$1A,$BA,$A4,$1A,$FA,$A9,$6A,$BA,$A9,$6B,$AA,$E9,$6A,$AB,$A9  ; A85B ".......j..k..j.."
        .byte $6A,$EA,$B9,$6A,$AA,$AA,$6B,$AB,$A9,$6A,$AA,$A9,$7B,$BB,$B9,$C0  ; A86B "j..j..k..j..{..."
        .byte $4F,$99,$9C,$01,$06,$08,$82,$80,$28,$A2,$28,$CC,$80,$0E,$17,$5D  ; A87B "O.......(.(....]"
        .byte $54,$E7,$FF,$DB,$F5,$D7,$5F,$79,$D7,$6D,$1A,$7D,$82,$18,$03,$02  ; A88B "T....._y.m.}...."
        .byte $BE,$40,$C1,$03,$01,$AA,$C1,$03,$C0,$D8,$EB,$80,$9B,$80,$03,$28  ; A89B ".@.............("
        .byte $44,$65,$01,$99,$69,$41,$A9,$1A,$A5,$DA,$1A,$69,$AA,$06,$9A,$5F  ; A8AB "De..iA.....i..._"
        .byte $05,$AA,$69,$41,$6A,$F4,$50,$6A,$F4,$65,$AA,$F4,$1A,$AA,$D0,$05  ; A8BB "..iAj.Pj.e......"
        .byte $6A,$64,$00,$64,$64,$00,$50,$14,$97,$5E,$02,$21,$01,$99,$00,$01  ; A8CB "jd.dd.P..^.!...."
        .byte $A9,$01,$55,$DA,$06,$A9,$AA,$1A,$A6,$9F,$69,$A5,$69,$59,$A6,$B4  ; A8DB "..U.......i.iY.."
        .byte $46,$96,$F4,$56,$6A,$B4,$65,$AA,$B4,$1A,$9A,$40,$05,$D8,$40,$29  ; A8EB "F..Vj.e....@..@)"
        .byte $11,$00,$05,$66,$40,$59,$6A,$41,$69,$A7,$5A,$A4,$AA,$69,$A4,$F5  ; A8FB "...f@YjAi.Z..i.."
        .byte $A6,$90,$69,$AA,$50,$1F,$A9,$41,$1F,$A9,$05,$1F,$AA,$59,$07,$AA  ; A90B "..i.P..A.....Y.."
        .byte $A4,$19,$A9,$50,$19,$19,$00,$14,$05,$99,$5A,$03,$22,$00,$6A,$40  ; A91B "...P......Z.".j@"
        .byte $00,$A7,$55,$40,$AA,$6A,$90,$F6,$9A,$A4,$69,$5A,$69,$1E,$9A,$65  ; A92B "..U@.j....iZi..e"
        .byte $1F,$96,$91,$1E,$A9,$95,$1E,$AA,$59,$01,$A6,$A4,$19,$19,$50,$D6  ; A93B "........Y.....P."
        .byte $40,$00,$01,$00,$C3,$01,$04,$10,$00,$00,$74,$C1,$06,$0C,$05,$55  ; A94B "@.........t....U"
        .byte $50,$1A,$AA,$A9,$19,$55,$59,$19,$F7,$D9,$C0,$06,$C0,$0C,$C0,$12  ; A95B "P....UY........."
        .byte $18,$1E,$A6,$B4,$67,$A6,$D9,$66,$9A,$99,$76,$FF,$9D,$16,$AA,$94  ; A96B "....g..f..v....."
        .byte $05,$55,$50,$1D,$DD,$D4,$65,$55,$59,$C0,$06,$01,$00,$F3,$40,$03  ; A97B ".UP...eUY.....@."
        .byte $17,$77,$74,$C0,$40,$C0,$06,$C5,$40,$04,$04,$00,$00,$1D,$C0,$06  ; A98B ".wt.@...@......."
        .byte $C1,$40,$09,$6A,$AA,$A4,$65,$55,$64,$67,$DF,$64,$C0,$06,$C0,$0C  ; A99B ".@.j..eUdg.d...."
        .byte $C0,$40,$08,$1E,$9A,$B4,$67,$9A,$D9,$66,$A6,$FD,$40,$D1,$C0,$12  ; A9AB ".@....g..f..@..."
        .byte $FF,$C3,$FF,$04,$00,$10,$15,$55,$54,$6A,$96,$A9,$69,$7D,$69,$69  ; A9BB ".......UTj..i}ii"
        .byte $D7,$69,$C0,$06,$C2,$B7,$08,$50,$01,$00,$40,$03,$00,$C0,$00,$DB  ; A9CB ".i.....P..@....."
        .byte $01,$03,$0F,$C3,$F0,$C6,$40,$06,$69,$55,$69,$69,$FF,$69,$C0,$06  ; A9DB "......@.iUii.i.."
        .byte $C6,$40,$03,$0C,$00,$30,$DB,$40,$D3,$80,$C0,$B7,$F9,$80,$C1,$40  ; A9EB ".@...0.@.......@"
        .byte $C7,$80,$FD,$01,$10,$55,$00,$05,$A9,$50,$1A,$FA,$A4,$1B,$EA,$A4  ; A9FB ".....U...P......"
        .byte $6A,$79,$E9,$6A,$59,$C0,$5E,$01,$AA,$C0,$67,$C3,$E4,$DC,$3A,$20  ; AA0B "jy.jY.^...g...: "
        .byte $01,$AA,$90,$06,$BE,$90,$06,$FA,$90,$06,$9E,$70,$06,$96,$50,$06  ; AA1B "...........p..P."
        .byte $AA,$90,$06,$7D,$90,$06,$AA,$A4,$01,$AA,$40,$04,$69,$10,$00,$14  ; AA2B "...}......@.i..."
        .byte $E4,$80,$11,$6A,$50,$1A,$AF,$A4,$1A,$AB,$E4,$6B,$6D,$A9,$69,$65  ; AA3B "...jP......km.ie"
        .byte $A9,$AA,$AA,$A9,$C0,$80,$C0,$E4,$DF,$80,$03,$06,$AA,$40,$C1,$80  ; AA4B ".............@.."
        .byte $08,$AF,$90,$0D,$B6,$90,$05,$96,$90,$C3,$80,$03,$1A,$AA,$90,$DF  ; AA5B "................"
        .byte $80,$03,$01,$55,$40,$C0,$A8,$06,$1A,$FA,$95,$1B,$5E,$FD,$C0,$03  ; AA6B "...U@.......^..."
        .byte $C0,$09,$C0,$B7,$C0,$15,$0F,$00,$7D,$00,$05,$7D,$50,$1B,$AA,$A4  ; AA7B "........}..}P..."
        .byte $6E,$AA,$A9,$55,$55,$55,$DC,$40,$06,$1A,$5A,$95,$19,$F6,$FF,$C0  ; AA8B "n..UUU.@..Z....."
        .byte $03,$C0,$09,$EE,$40,$C0,$A8,$06,$56,$AF,$A4,$7F,$B5,$E4,$C0,$03  ; AA9B "....@...V......."
        .byte $C0,$09,$C0,$B7,$C6,$40,$06,$1A,$AA,$E4,$6A,$AA,$B9,$DF,$40,$06  ; AAAB ".....@....j...@."
        .byte $56,$A5,$A4,$FF,$9F,$64,$C0,$03,$C0,$09,$D4,$40,$01,$30,$82,$A8  ; AABB "V....d.....@.0.."
        .byte $01,$83,$28,$01,$08,$FF,$90,$15,$55,$54,$1F,$FF,$F4,$C0,$06,$1E  ; AACB "..(.....UT......"
        .byte $07,$FF,$D0,$07,$55,$D0,$01,$FF,$40,$15,$55,$54,$7E,$7D,$BD,$79  ; AADB "....U...@.UT~}.y"
        .byte $EB,$6D,$69,$EB,$69,$66,$7D,$99,$74,$69,$1D,$11,$69,$44,$C0,$18  ; AAEB ".mi.if}.ti..iD.."
        .byte $81,$DB,$01,$24,$AA,$90,$00,$06,$BA,$90,$1A,$BA,$A4,$1A,$FA,$A9  ; AAFB "...$............"
        .byte $6A,$BA,$A9,$6B,$AA,$E9,$6A,$AB,$A9,$6A,$EA,$B9,$6A,$AA,$AA,$6B  ; AB0B "j..k..j..j..j..k"
        .byte $AB,$A9,$6A,$AA,$A9,$7B,$BB,$B9,$C0,$40,$98,$A5,$01,$D0,$80,$18  ; AB1B "..j..{...@......"
        .byte $1B,$BB,$B4,$15,$55,$54,$C7,$FF,$D3,$E7,$7D,$DB,$79,$7D,$6D,$1A  ; AB2B "....UT....}.y}m."
        .byte $55,$A4,$06,$96,$90,$01,$EB,$40,$C0,$03,$C0,$BD,$06,$00,$69,$00  ; AB3B "U......@......i."
        .byte $01,$69,$40,$C5,$80,$FF,$80,$29,$50,$00,$44,$65,$01,$99,$69,$41  ; AB4B ".i@....)P.De..iA"
        .byte $A9,$1A,$A5,$DA,$1A,$69,$AA,$06,$9A,$5F,$05,$AA,$69,$41,$6A,$F4  ; AB5B ".....i..._..iAj."
        .byte $50,$6A,$F4,$65,$AA,$F4,$1A,$AA,$D0,$05,$6A,$64,$00,$64,$64,$00  ; AB6B "Pj.e......jd.dd."
        .byte $50,$96,$2C,$02,$23,$44,$00,$01,$99,$00,$01,$A9,$01,$55,$DA,$06  ; AB7B "P.,.#D.......U.."
        .byte $A9,$AA,$1A,$A6,$9F,$69,$A5,$69,$59,$A6,$B4,$46,$96,$F4,$56,$6A  ; AB8B ".....i.iY..F..Vj"
        .byte $B4,$65,$AA,$B4,$1A,$9A,$40,$05,$D8,$40,$2A,$11,$00,$05,$66,$40  ; AB9B ".e....@..@*...f@"
        .byte $59,$6A,$41,$69,$A7,$5A,$A4,$AA,$69,$A4,$F5,$A6,$90,$69,$AA,$50  ; ABAB "YjAi.Z..i....i.P"
        .byte $1F,$A9,$41,$1F,$A9,$05,$1F,$AA,$59,$07,$AA,$A4,$19,$A9,$50,$19  ; ABBB "..A.....Y.....P."
        .byte $19,$00,$14,$05,$00,$D4,$40,$26,$00,$00,$66,$40,$00,$6A,$40,$00  ; ABCB "......@&..f@.j@."
        .byte $A7,$55,$40,$AA,$6A,$90,$F6,$9A,$A4,$69,$5A,$69,$1E,$9A,$65,$1F  ; ABDB ".U@.j....iZi..e."
        .byte $96,$91,$1E,$A9,$95,$1E,$AA,$59,$01,$A6,$A4,$19,$19,$50,$D6,$40  ; ABEB ".......Y.....P.@"
        .byte $00,$04,$55,$55,$FF,$A5,$C6,$01,$03,$AF,$F5,$F5,$C0,$10,$03,$55  ; ABFB "..UU...........U"
        .byte $55,$6A,$C2,$01,$C2,$0B,$C0,$05,$01,$57,$C6,$01,$C0,$0B,$C0,$10  ; AC0B "Uj.......W......"
        .byte $01,$AA,$C7,$01,$02,$FF,$FF,$C2,$10,$06,$AA,$BF,$BA,$BA,$BA,$BF  ; AC1B "................"
        .byte $C8,$10,$C2,$04,$C9,$10,$03,$AB,$AB,$AB,$C3,$10,$CD,$40,$01,$00  ; AC2B ".............@.."
        .byte $C2,$01,$FF,$01,$FF,$01,$08,$01,$03,$07,$6F,$FF,$FF,$EF,$FF,$C1  ; AC3B "..........o....."
        .byte $01,$C3,$98,$06,$00,$07,$0F,$1F,$7F,$FF,$C4,$01,$C8,$18,$08,$00  ; AC4B "................"
        .byte $C1,$ED,$ED,$EC,$ED,$FD,$FD,$CE,$18,$04,$E0,$F0,$FC,$FE,$C0,$31  ; AC5B "...............1"
        .byte $04,$7F,$7F,$BF,$DF,$C3,$18,$C9,$E0,$06,$80,$C0,$E0,$F0,$F8,$FE  ; AC6B "................"
        .byte $C5,$18,$C9,$78,$C0,$67,$01,$3F,$CE,$18,$09,$F0,$F8,$FC,$EE,$FF  ; AC7B "...x.g.?........"
        .byte $FF,$FB,$FB,$FD,$C7,$30,$C9,$4C,$02,$F1,$FB,$C3,$18,$FD,$F6,$C0  ; AC8B ".....0.L........"
        .byte $43,$02,$CF,$06,$C0,$EA,$C0,$83,$04,$2F,$1D,$0F,$07,$C9,$1B,$01  ; AC9B "C......../......"
        .byte $A5,$C4,$93,$03,$F9,$30,$00,$81,$06,$01,$06,$FF,$7B,$EF,$BD,$F7  ; ACAB ".....0......{..."
        .byte $0C,$C9,$01,$01,$AD,$C2,$1F,$02,$8C,$80,$C0,$90,$08,$F8,$FC,$FE  ; ACBB "................"
        .byte $FF,$DF,$7A,$EC,$B8,$C9,$40,$02,$02,$4B,$C2,$20,$01,$63,$C2,$0D  ; ACCB "..z...@..K. .c.."
        .byte $08,$10,$18,$10,$3C,$34,$3C,$76,$7C,$C8,$02,$01,$7E,$84,$0D,$01  ; ACDB "....<4<v|...~..."
        .byte $02,$1F,$08,$82,$07,$01,$08,$0F,$3F,$7F,$7F,$7B,$6F,$3D,$0F,$C7  ; ACEB "........?..{o=.."
        .byte $41,$01,$94,$C3,$20,$02,$FE,$C0,$C1,$0D,$01,$F8,$C0,$0B,$06,$FF  ; ACFB "A... ..........."
        .byte $DE,$7B,$EF,$BF,$60,$C5,$01,$01,$65,$83,$AC,$01,$01,$B1,$C4,$2F  ; AD0B ".{..`...e....../"
        .byte $08,$00,$C0,$E0,$E1,$E1,$E1,$C3,$03,$C6,$01,$02,$2B,$FB,$C3,$A0  ; AD1B "............+..."
        .byte $C5,$1F,$C0,$01,$04,$E0,$C0,$F0,$D0,$C7,$02,$01,$FA,$C0,$1E,$00  ; AD2B "................"
