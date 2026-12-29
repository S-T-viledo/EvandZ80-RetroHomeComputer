; lib80 system-call bridge for the C80 ABI.
; C80 pushes arguments left to right, so the lowest stack slot (IX+4) is the
; last declared argument.  A 2-byte slot is used per argument.
;   int l80_syscall(int service, int a, int b, int c)
; maps to A=service, HL=a, DE=b, BC=c and executes RST 08h.
PUBLIC l80_syscall
l80_syscall:
        PUSH IX
        LD IX,0
        ADD IX,SP
        LD L,(IX+10)
        LD H,(IX+11)          ; service
        LD A,L
        LD E,(IX+6)
        LD D,(IX+7)           ; b -> DE
        LD C,(IX+4)
        LD B,(IX+5)           ; c -> BC
        LD L,(IX+8)
        LD H,(IX+9)           ; a -> HL
        RST 8
        JR C,L80_SYSCALL_ERROR
        POP IX
        RET
L80_SYSCALL_ERROR:
        LD HL,0xFFFF
        POP IX
        RET

; ------------------------------------------------------------------
; C80 ABI export table.
; C80 mangles an external C name 'name' to 'C'+hex(name); these are
; the only mangled names in this file.  Real code uses readable names.
; ------------------------------------------------------------------
PUBLIC C6C38305F73797363616C6C          ; C name: l80_syscall
C6C38305F73797363616C6C:
        JP l80_syscall
