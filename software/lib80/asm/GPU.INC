GS_SYS_GET_TICKS         EQU 3
GS_SYS_GPU_CONSOLE_RESET EQU 35
GS_SYS_GPU2_CMD          EQU 42
GS_SYS_GPU2_STATUS       EQU 43
GS_SYS_GPU2_WAIT_IDLE    EQU 44
GS_SYS_GPU2_PAGE_FLIP    EQU 45
GS_SYS_GPU2_MODE         EQU 46
GS_GPU_OP_STREAM         EQU 8
GS_GPU_STATUS            EQU $40
GS_GPU_MODE              EQU $44
GS_GPU_PAGE              EQU $45
GS_GPU_CMDCTL            EQU $47

; Ordinary assembly interface: HL=status (0 success), Carry on failure.
; Draw primitives take HL=packed GPU parameters including zero padding.
GFX_INIT:
        CALL gpu_sys_init
        JP GS_ASM_STATUS
GFX_SHUTDOWN:
        CALL gpu_sys_shutdown
        JP GS_ASM_STATUS
GFX_PRESENT:
        CALL gpu_sys_present
        JP GS_ASM_STATUS
GFX_CLEAR:
        LD A,3
        LD C,0
        JP GFX_COMMAND
GFX_FILL:
        LD A,4
        LD C,2
        JP GFX_COMMAND
GFX_LINE:
        LD A,5
        LD C,2
        JP GFX_COMMAND
GFX_CHAR:
        LD A,9
        LD C,1
        JP GFX_COMMAND
GFX_BLIT:
        LD A,6
        LD C,2
        JP GFX_COMMAND
GFX_BLIT_T:
        LD A,7
        LD C,2
        JP GFX_COMMAND
GFX_STREAM:
        PUSH HL
        CALL gpu_sys_stream
        POP BC
        JP GS_ASM_STATUS
GFX_COMMAND:
        LD E,A
        LD D,0
        PUSH DE
        LD B,0
        PUSH BC
        PUSH HL
        CALL gpu_sys_command
        POP BC
        POP BC
        POP BC
GS_ASM_STATUS:
        LD A,H
        OR L
        RET Z
        SCF
        RET

; Probe GPU, flush FIFO, enable graphics, seed active page.
gpu_sys_init:
        XOR A
        LD (GS_ERROR),A
        LD (GS_ENTERED),A
        IN A,(GS_GPU_STATUS)
        AND $80
        JP NZ,GS_PRESENT
        LD A,83
        JP GS_FAIL
GS_PRESENT:
        LD A,3
        OUT (GS_GPU_CMDCTL),A
        CALL GS_TIMER
GS_FLUSH:
        IN A,(GS_GPU_CMDCTL)
        BIT 3,A
        JP NZ,GS_FLUSHED
        CALL GS_TIMEOUT
        JP NZ,GS_FLUSH
        LD A,81
        JP GS_FAIL
GS_FLUSHED:
        XOR A
        OUT ($4D),A
        LD E,1
        LD A,GS_SYS_GPU2_MODE
        RST 8
        JP NC,GS_INIT_MODE_OK
        JP GS_STATUS_ERROR
GS_INIT_MODE_OK:
        LD A,1
        LD (GS_ENTERED),A
        CALL GS_TIMER
GS_MODE_WAIT:
        IN A,(GS_GPU_MODE)
        BIT 0,A
        JP NZ,GS_MODE_ACTIVE
        CALL GS_TIMEOUT
        JP NZ,GS_MODE_WAIT
        LD A,81
        JP GS_FAIL
GS_MODE_ACTIVE:
        CALL GS_TIMER
GS_PAGE_WAIT:
        IN A,(GS_GPU_PAGE)
        BIT 1,A
        JP Z,GS_PAGE_SEED
        CALL GS_TIMEOUT
        JP NZ,GS_PAGE_WAIT
        LD A,81
        JP GS_FAIL
GS_PAGE_SEED:
        IN A,(GS_GPU_PAGE)
        AND 1
        LD (GS_PAGE),A
        JP GS_OK

; Return the FPGA and console shadow to text mode.
gpu_sys_shutdown:
        LD A,(GS_ENTERED)
        OR A
        JP NZ,GS_SD_ACTIVE
        JP GS_OK
GS_SD_ACTIVE:
        LD A,(GS_ERROR)
        LD (GS_CLOSE_ERROR),A
        LD B,100
        LD A,GS_SYS_GPU2_WAIT_IDLE
        RST 8
        JP NC,GS_SD_IDLE
        LD (GS_CLOSE_ERROR),A
GS_SD_IDLE:
        LD E,0
        LD A,GS_SYS_GPU2_MODE
        RST 8
        JP NC,GS_SD_MODE
        JP GS_STATUS_ERROR
GS_SD_MODE:
        CALL GS_TIMER
GS_TEXT_WAIT:
        IN A,(GS_GPU_MODE)
        BIT 0,A
        JP Z,GS_TEXT_ACTIVE
        CALL GS_TIMEOUT
        JP NZ,GS_TEXT_WAIT
        LD A,81
        JP GS_FAIL
GS_TEXT_ACTIVE:
        XOR A
        LD (GS_ENTERED),A
        LD A,GS_SYS_GPU_CONSOLE_RESET
        RST 8
        JP NC,GS_CLOSE_DONE
        LD (GS_CLOSE_ERROR),A
GS_CLOSE_DONE:
        LD A,(GS_CLOSE_ERROR)
        LD (GS_ERROR),A
        LD L,A
        LD H,0
        RET

; int gfx_sys_command(int op,int words,unsigned char *params)
gpu_sys_command:
        PUSH IX
        LD IX,0
        ADD IX,SP
        LD A,(GS_ERROR)
        OR A
        JP NZ,GS_COMMAND_ERROR
        LD A,(IX+8)
        LD (GS_OP),A
        LD A,(IX+6)
        LD (GS_WORDS),A
        LD L,(IX+4)
        LD H,(IX+5)
        LD (GS_BUFFER),HL
        LD A,(GS_OP)
        CP 6
        JP Z,GS_COMMAND_CHECK_BLIT
        CP 7
        JP NZ,GS_COMMAND_READY
GS_COMMAND_CHECK_BLIT:
        CALL GS_CHECK_SOURCE
        LD A,H
        OR L
        JP NZ,GS_COMMAND_INVALID
GS_COMMAND_READY:
        CALL GS_TIMER
GS_COMMAND_RETRY:
        LD A,(GS_OP)
        LD B,A
        LD A,(GS_WORDS)
        LD C,A
        LD HL,(GS_BUFFER)
        LD A,GS_SYS_GPU2_CMD
        RST 8
        JP NC,GS_COMMAND_OK
        CP $55
        JP NZ,GS_COMMAND_FAILED
        LD A,GS_SYS_GPU2_STATUS
        RST 8
        BIT 2,L
        JP Z,GS_COMMAND_ROOM
        LD A,83
        JP GS_COMMAND_FAILED
GS_COMMAND_ROOM:
        CALL GS_TIMEOUT
        JP NZ,GS_COMMAND_RETRY
        LD A,81
        JP GS_COMMAND_FAILED
GS_COMMAND_OK:
        LD HL,0
        POP IX
        RET
GS_COMMAND_FAILED:
        LD (GS_ERROR),A
GS_COMMAND_ERROR:
        LD A,(GS_ERROR)
        LD L,A
        LD H,0
        POP IX
        RET
GS_COMMAND_INVALID:
        POP IX
        RET

; BLIT source must be aligned and its whole flat image stay below 0x100000.
GS_CHECK_SOURCE:
        LD A,(GS_OP)
        CP 7
        JP Z,GS_SOURCE_HEADER_OK
        LD HL,(GS_BUFFER)
        LD DE,11
        ADD HL,DE
        XOR A
        LD (HL),A
GS_SOURCE_HEADER_OK:
        LD HL,(GS_BUFFER)
        LD DE,8
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD A,E
        AND 3
        LD BC,84
        JP NZ,GS_SOURCE_INVALID
        INC HL
        LD A,(HL)
        CP 16
        LD BC,112
        JP NC,GS_SOURCE_INVALID
        LD (GS_SOURCE_HIGH),A
        LD (GS_SOURCE_LOW),DE
        LD HL,(GS_BUFFER)
        LD DE,4
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (GS_SOURCE_WIDTH),DE
        INC HL
        LD C,(HL)
        INC HL
        LD B,(HL)
GS_SOURCE_ROWS:
        LD A,B
        OR C
        JP Z,GS_OK
        LD HL,(GS_SOURCE_LOW)
        LD DE,(GS_SOURCE_WIDTH)
        ADD HL,DE
        LD (GS_SOURCE_LOW),HL
        JP NC,GS_SOURCE_ADVANCED
        LD A,(GS_SOURCE_HIGH)
        INC A
        LD (GS_SOURCE_HIGH),A
        CP 16
        LD DE,112
        JP NC,GS_SOURCE_RANGE
GS_SOURCE_ADVANCED:
        DEC BC
        JP GS_SOURCE_ROWS
GS_SOURCE_INVALID:
        LD H,B
        LD L,C
        RET
GS_SOURCE_RANGE:
        LD H,D
        LD L,E
        RET

; Upload RGB332 staging pixels in packets of at most 64 four-byte words.
gpu_sys_stream:
        PUSH IX
        LD IX,0
        ADD IX,SP
        LD L,(IX+4)
        LD H,(IX+5)
        LD (GS_STREAM_REQ),HL
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (GS_DST_LOW),DE
        LD A,E
        AND 3
        JP NZ,GS_STREAM_ALIGN
        INC HL
        LD A,(HL)
        CP 16
        JP NC,GS_STREAM_BAD
        LD (GS_DST_HIGH),A
        INC HL
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (GS_STREAM_SRC),DE
        INC HL
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (GS_STREAM_LEFT),DE
        LD A,D
        CP 64
        JP NC,GS_STREAM_BAD
        ; Preflight the full 20-bit staging extent before the first packet.
        LD HL,(GS_STREAM_LEFT)
        ADD HL,HL
        ADD HL,HL
        LD DE,(GS_DST_LOW)
        ADD HL,DE
        LD A,(GS_DST_HIGH)
        JP NC,GS_STREAM_BOUND_OK
        INC A
GS_STREAM_BOUND_OK:
        CP 16
        JP NC,GS_STREAM_BAD
        CALL GS_TIMER
GS_STREAM_NEXT:
        LD HL,(GS_STREAM_LEFT)
        LD A,H
        OR L
        JP Z,GS_STREAM_OK
        LD A,H
        OR A
        JP NZ,GS_STREAM_64
        LD A,L
        CP 64
        JP C,GS_STREAM_SMALL
GS_STREAM_64:
        LD A,64
        JP GS_STREAM_BATCH
GS_STREAM_SMALL:
        LD A,L
GS_STREAM_BATCH:
        LD (GS_STREAM_COUNT),A
        LD (GS_STREAM_LEFT_BYTE),A
        LD HL,(GS_DST_LOW)
        LD (GS_STREAM_BUF),HL
        LD A,(GS_DST_HIGH)
        LD (GS_STREAM_BUF+2),A
        LD HL,GS_STREAM_BUF+3
        LD (GS_STREAM_OUT),HL
GS_STREAM_WORD:
        LD HL,(GS_STREAM_SRC)
        LD A,(HL)
        CALL GS_STREAM_PUT
        INC HL
        LD A,(HL)
        CALL GS_STREAM_PUT
        INC HL
        LD A,(HL)
        CALL GS_STREAM_PUT
        INC HL
        LD A,(HL)
        CALL GS_STREAM_PUT
        INC HL
        LD (GS_STREAM_SRC),HL
        XOR A
        CALL GS_STREAM_PUT
        LD HL,(GS_DST_LOW)
        LD DE,4
        ADD HL,DE
        LD (GS_DST_LOW),HL
        JP NC,GS_STREAM_DST_OK
        LD A,(GS_DST_HIGH)
        INC A
        CP 16
        JP NC,GS_STREAM_BAD
        LD (GS_DST_HIGH),A
GS_STREAM_DST_OK:
        LD HL,GS_STREAM_LEFT_BYTE
        DEC (HL)
        JP NZ,GS_STREAM_WORD

        ; C80 op, words, packet arguments are pushed left to right.
        LD HL,GS_GPU_OP_STREAM
        PUSH HL
        LD A,(GS_STREAM_COUNT)
        LD L,A
        LD H,0
        PUSH HL
        LD HL,GS_STREAM_BUF
        PUSH HL
        CALL gpu_sys_command
        POP BC
        POP BC
        POP BC
        LD A,H
        OR L
        JP NZ,GS_STREAM_RETURN
        LD HL,(GS_STREAM_LEFT)
        LD A,(GS_STREAM_COUNT)
        LD E,A
        LD D,0
        OR A
        SBC HL,DE
        LD (GS_STREAM_LEFT),HL
        JP GS_STREAM_NEXT
GS_STREAM_PUT:
        PUSH HL
        LD HL,(GS_STREAM_OUT)
        LD (HL),A
        INC HL
        LD (GS_STREAM_OUT),HL
        POP HL
        RET
GS_STREAM_BAD:
        LD HL,112
        JP GS_STREAM_RETURN
GS_STREAM_ALIGN:
        LD HL,84
GS_STREAM_RETURN:
        POP IX
        RET
GS_STREAM_OK:
        LD HL,0
        POP IX
        RET

; Drain, flip page, wait for frame-boundary latch.
gpu_sys_present:
        LD A,(GS_ERROR)
        OR A
        JP NZ,GS_RESULT
        LD B,100
        LD A,GS_SYS_GPU2_WAIT_IDLE
        RST 8
        JP C,GS_STATUS_ERROR
        LD A,(GS_PAGE)
        XOR 1
        LD (GS_PAGE),A
        LD E,A
        LD A,GS_SYS_GPU2_PAGE_FLIP
        RST 8
        JP C,GS_STATUS_ERROR
        CALL GS_TIMER
GS_PRESENT_WAIT:
        IN A,(GS_GPU_PAGE)
        AND 3
        LD E,A
        LD A,(GS_PAGE)
        CP E
        JP Z,GS_OK
        CALL GS_TIMEOUT
        JP NZ,GS_PRESENT_WAIT
        LD A,81
        JP GS_FAIL

; Return low alignment bits without C bitwise operators.
gfx_sys_aligned:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD A,E
GS_ALIGN_LOOP:
        CP 4
        JP C,GS_ALIGN_DONE
        SUB 4
        JP GS_ALIGN_LOOP
GS_ALIGN_DONE:
        LD L,A
        LD H,0
        RET

GS_STATUS_ERROR:
        LD (GS_ERROR),A
GS_RESULT:
        LD A,(GS_ERROR)
        LD L,A
        LD H,0
        RET
GS_FAIL:
        LD (GS_ERROR),A
        LD L,A
        LD H,0
        RET
GS_OK:
        LD HL,0
        RET

; 100 Hz poll deadline, with modulo-256 tick wrap.
GS_TIMER:
        PUSH DE
        PUSH HL
        LD DE,GS_TICKS
        LD A,GS_SYS_GET_TICKS
        RST 8
        LD A,(GS_TICKS)
        LD (GS_START),A
        POP HL
        POP DE
        RET
GS_TIMEOUT:
        PUSH DE
        PUSH HL
        LD DE,GS_TICKS
        LD A,GS_SYS_GET_TICKS
        RST 8
        LD A,(GS_TICKS)
        LD HL,GS_START
        SUB (HL)
        CP 25
        POP HL
        POP DE
        JP NC,GS_TIMED_OUT
        LD A,1
        OR A
        RET
GS_TIMED_OUT:
        XOR A
        RET

GS_TICKS:       DS 4,0
GS_START:       DB 0
GS_ERROR:       DB 0
GS_ENTERED:     DB 0
GS_PAGE:        DB 0
GS_OP:          DB 0
GS_WORDS:       DB 0
GS_BUFFER:      DW 0
GS_SOURCE_HIGH: DB 0
GS_SOURCE_LOW: DW 0
GS_SOURCE_WIDTH: DW 0
GS_CLOSE_ERROR: DB 0
GS_STREAM_REQ:  DW 0
GS_STREAM_SRC:  DW 0
GS_STREAM_OUT:  DW 0
GS_STREAM_LEFT: DW 0
GS_DST_LOW:     DW 0
GS_DST_HIGH:    DB 0
GS_STREAM_COUNT: DB 0
GS_STREAM_LEFT_BYTE: DB 0
GS_STREAM_BUF:  DS 323,0
