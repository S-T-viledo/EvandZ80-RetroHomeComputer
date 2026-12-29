; C80 ABI: numeric C<hex-name> labels, args left-to-right, caller cleanup.
; All IX/IY and alternate registers remain untouched. OS ABI: common/abi.inc,
; GPU wire format: common/hw.inc. Local constants keep this CF project portable.
SYS_GET_TICKS           EQU 3
SYS_CONSOLE_POLL         EQU 33
SYS_GPU_CONSOLE_RESET    EQU 35
SYS_GPU2_CMD             EQU 42
SYS_GPU2_WAIT_IDLE       EQU 44
SYS_GPU2_PAGE_FLIP       EQU 45
SYS_GPU2_MODE            EQU 46
GPU_STATUS              EQU $40
GPU_MODE                EQU $44
GPU_PAGE                EQU $45
GPU_CTL                 EQU $47
GPU_CURSOR_CTL          EQU $4D
ERR_TIMEOUT             EQU $51
ERR_ROOM                EQU $55

; int gpu_start(void)
C6770755F7374617274:
        XOR A
        LD (DG_ERROR),A
        LD (DG_ENTERED),A
        IN A,(GPU_STATUS)
        AND $80
        JR NZ,DG_PRESENT
        LD A,$53
        JP DG_FAILED
DG_PRESENT:
        LD A,3
        OUT (GPU_CTL),A                  ; FLUSH + CLRERR; no syscall for these
        LD C,GPU_CTL
        LD D,8
        LD E,8
        CALL DG_POLL_REG
        LD A,L
        OR A
        RET NZ
        XOR A
        OUT (GPU_CURSOR_CTL),A
        LD E,1
        LD A,SYS_GPU2_MODE
        RST 8
        JP C,DG_FAILED
        LD A,1
        LD (DG_ENTERED),A
        LD C,GPU_MODE
        LD D,3
        LD E,1
        CALL DG_POLL_REG
        LD A,L
        OR A
        RET NZ
        LD C,GPU_PAGE
        LD D,2
        LD E,0
        CALL DG_POLL_REG                 ; settle a flip left by another app
        LD A,L
        OR A
        RET NZ
        IN A,(GPU_PAGE)
        AND 1
        LD (DG_PAGE),A
        JP DG_OK

; int gpu_clear(void): white background on the hidden page.
C6770755F636C656172:
        LD B,3
        LD C,0
        LD HL,DG_CLEAR
        JP DG_SEND

; int gpu_fill(struct Rect *rect): packed x,y,w,h words and color byte.
C6770755F66696C6C:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        INC HL
        LD D,(HL)
        EX DE,HL
        LD DE,DG_FILL
        LD BC,9
        LDIR
        LD B,4
        LD C,2
        LD HL,DG_FILL
        JP DG_SEND

; int gpu_char(struct Glyph *glyph): packed x,y words and glyph,color bytes.
C6770755F63686172:
        LD HL,2
        ADD HL,SP
        LD E,(HL)
        INC HL
        LD D,(HL)
        EX DE,HL
        LD DE,DG_CHAR
        LD BC,6
        LDIR
        LD B,9
        LD C,1
        LD HL,DG_CHAR
        JP DG_SEND

DG_SEND:
        LD A,(DG_ERROR)
        OR A
        JP NZ,DG_RESULT
        LD (DG_BUFFER),HL
        LD (DG_COMMAND),BC
        CALL DG_TIMER
DG_RETRY:
        LD HL,(DG_BUFFER)
        LD BC,(DG_COMMAND)
        LD A,SYS_GPU2_CMD
        RST 8
        JP NC,DG_OK
        CP ERR_ROOM
        JP NZ,DG_FAILED
        CALL DG_LEFT
        JR NZ,DG_RETRY
        LD A,ERR_TIMEOUT
        JP DG_FAILED

; int gpu_flip(void): finish drawing, flip, wait until the page is active.
C6770755F666C6970:
        LD A,(DG_ERROR)
        OR A
        JP NZ,DG_RESULT
        LD B,100
        LD A,SYS_GPU2_WAIT_IDLE
        RST 8
        JP C,DG_FAILED
        LD A,(DG_PAGE)
        XOR 1
        LD (DG_PAGE),A
        LD E,A
        LD A,SYS_GPU2_PAGE_FLIP
        RST 8
        JP C,DG_FAILED
        LD A,(DG_PAGE)
        LD E,A
        LD C,GPU_PAGE
        LD D,3
        JP DG_POLL_REG

; int gpu_ticks(void): low 16 tick bits; C uses unsigned modulo subtraction.
C6770755F7469636B73:
        LD DE,DG_TICKS
        LD A,SYS_GET_TICKS
        RST 8
        LD HL,(DG_TICKS)
        RET

; int gpu_poll(void): zero when empty, translated ASCII/arrow otherwise.
C6770755F706F6C6C:
        LD A,SYS_CONSOLE_POLL
        RST 8
        OR A
        JP Z,DG_OK
        LD H,0
        RET

; int gpu_close(void): every main return restores graphics/text and console.
C6770755F636C6F7365:
_C_GPU_CLOSE:
        LD A,(DG_ENTERED)
        OR A
        JP Z,DG_OK
        LD B,100
        LD A,SYS_GPU2_WAIT_IDLE
        RST 8
        LD E,0
        LD A,SYS_GPU2_MODE
        RST 8
        LD C,GPU_MODE
        LD D,3
        LD E,0
        CALL DG_POLL_REG
        PUSH HL
        LD A,SYS_GPU_CONSOLE_RESET
        RST 8
        POP HL
        RET

; C=port D=mask E=expected. Time out after 25 ticks, including tick wrap.
DG_POLL_REG:
        LD A,C
        LD (DG_PORT),A
        LD A,D
        LD (DG_MASK),A
        LD A,E
        LD (DG_EXPECT),A
        CALL DG_TIMER
DG_POLL_NEXT:
        LD A,(DG_PORT)
        LD C,A
        IN A,(C)
        LD HL,DG_MASK
        AND (HL)
        LD HL,DG_EXPECT
        CP (HL)
        JP Z,DG_OK
        CALL DG_LEFT
        JR NZ,DG_POLL_NEXT
        LD A,ERR_TIMEOUT
        JP DG_FAILED

DG_TIMER:
        PUSH BC
        PUSH DE
        PUSH HL
        LD DE,DG_TICKS
        LD A,SYS_GET_TICKS
        RST 8
        LD A,(DG_TICKS)
        LD (DG_START),A
        POP HL
        POP DE
        POP BC
        RET
DG_LEFT:
        LD DE,DG_TICKS
        LD A,SYS_GET_TICKS
        RST 8
        LD A,(DG_TICKS)
        LD HL,DG_START
        SUB (HL)
        CP 25
        JR NC,DG_EXPIRED
        LD A,1
        OR A
        RET
DG_EXPIRED:
        XOR A
        RET

DG_FAILED:
        LD (DG_ERROR),A
DG_RESULT:
        LD L,A
        LD H,0
        RET
DG_OK:
        LD HL,0
        RET

DG_CLEAR:       DB 255,0,0
DG_FILL:        DS 13,0
DG_CHAR:        DS 8,0
DG_TICKS:       DS 4,0
DG_ERROR:       DB 0
DG_ENTERED:     DB 0
DG_PAGE:        DB 0
DG_START:       DB 0
DG_PORT:        DB 0
DG_MASK:        DB 0
DG_EXPECT:      DB 0
DG_BUFFER:      DW 0
DG_COMMAND:     DW 0
