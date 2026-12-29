;==============================================================================
; PS/2 keyboard receive validation using CTC CH2 interrupts
;
; Actual board path:
;   Keyboard CLK -> 74HCT14 inverter -> CTC TRG2
;   Keyboard DATA --------------------> PIO PA0
;
; Timing design for a 1.8432 MHz CPU:
;   The CH2 ISR ONLY samples PA0 and appends one raw bit to a 256-byte queue.
;   It does not parse a frame, update counters, or print serial text.  The hot
;   path is 73 T-states from the first ISR instruction through RETI.  Including
;   the Z80 IM2 acknowledge/vector fetch, it is about 50 us at 1.8432 MHz.
;   Frame assembly, parity checking, timeout recovery and printing run in main.
;==============================================================================

        org     0x0000
        include "hardware.inc"

reset:
        jp      start

        defs    0x0038 - $, 0xFF
rst38_handler:
        reti

        defs    0x0066 - $, 0xFF
nmi_handler:
        retn

PS2_STATE       equ 0xFB00      ; 0 idle, 1..8 data, 9 parity, 10 stop
PS2_SHIFT       equ 0xFB01
PS2_PARITY      equ 0xFB02      ; XOR of 8 data bits and parity bit
PS2_RAW_TAIL    equ 0xFB03
PS2_FRAMES      equ 0xFB04
PS2_ERRORS      equ 0xFB06
PS2_IDLE_COUNT  equ 0xFB08      ; main-loop partial-frame timeout counter
PS2_RAW_HEAD    equ 0xFB09      ; published producer index from CH2 ISR
PS2_SCAN_HEAD   equ 0xFB0A      ; decoded scan-code queue producer
PS2_SCAN_TAIL   equ 0xFB0B      ; decoded scan-code queue consumer
PS2_PRINTED     equ 0xFB0C      ; number of scan codes printed
PS2_SCAN_BUFFER equ 0xFA00      ; 256 decoded bytes, main-context only
PS2_RAW_BUFFER  equ 0xFC00      ; 256 raw samples; safely below FDF0h stack

start:
        di
        ld      sp, STACK_TOP
        call    ctc_stop_all
        call    pio_all_inputs_no_irq
        call    pio_keyboard_receive_idle
        call    sio_a_init_poll

        xor     a
        ld      (PS2_STATE), a
        ld      (PS2_SHIFT), a
        ld      (PS2_PARITY), a
        ld      (PS2_RAW_TAIL), a
        ld      (PS2_FRAMES), a
        ld      (PS2_FRAMES + 1), a
        ld      (PS2_ERRORS), a
        ld      (PS2_ERRORS + 1), a
        ld      (PS2_IDLE_COUNT), a
        ld      (PS2_RAW_HEAD), a
        ld      (PS2_SCAN_HEAD), a
        ld      (PS2_SCAN_TAIL), a
        ld      (PS2_PRINTED), a
        ld      (PS2_PRINTED + 1), a

        ; Only HL' is owned by the CH2 ISR.  H'=FCh stays fixed and L' wraps,
        ; so it is both the raw-ring write pointer and producer-head index.
        exx
        ld      hl, PS2_RAW_BUFFER
        exx

        ld      a, CTC_VECTOR + 4      ; CH2 = keyboard clock raw sampler
        ld      de, ps2_raw_bit_isr
        call    im2_set_entry
        ld      a, IM2_PAGE
        ld      i, a
        im      2

        ld      hl, banner
        call    sio_a_puts

        ; One shared CTC base vector, written through CH0.
        ld      a, CTC_VECTOR
        out     (CTC_CH0), a

        ; HCT14 converts the keyboard CLK falling edge into a TRG2 rising edge.
        ld      a, CTC_COUNTER_INT_RISING
        out     (CTC_CH2), a
        ld      a, 1
        out     (CTC_CH2), a
        ei
        jp      main_loop

;------------------------------------------------------------------------------
; Receive-only PS/2 idle configuration for PIO A.
; PA0=keyboard DATA input, PA1=keyboard CLK input.
; PA2/PA3 drive the 74HCT07 keyboard DATA/CLK pull-down controls.  Driving
; both high releases the open-drain outputs instead of relying only on the
; external 10k pull-ups at those control inputs.  Mode 3 direction: 1=input.
;------------------------------------------------------------------------------
pio_keyboard_receive_idle:
        ld      a, 0xFF
        out     (PIO_A_DATA), a        ; preload PA2/PA3 output latches high
        ld      a, 0xCF                ; PIO A Mode 3
        out     (PIO_A_CTRL), a
        ld      a, 0xF3                ; PA2/PA3 outputs; all other PA pins input
        out     (PIO_A_CTRL), a
        ld      a, 0x07                ; PIO A interrupt disabled
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_DATA), a        ; enforce released state after mode change
        ret

main_loop:
        call    ps2_raw_dequeue
        jr      c, no_raw_bit

        call    ps2_process_bit         ; carry set only when A is a valid byte
        jr      nc, main_loop
        call    ps2_scan_enqueue
        jr      main_loop               ; raw input always has first priority

no_raw_bit:
        ; Only print after every currently queued raw bit has been assembled.
        ; Thus raw input can accumulate for at most one serial output line.
        call    ps2_check_timeout
        call    ps2_scan_dequeue
        jr      c, main_loop

ps2_print_scan:
        push    af
        ld      hl, scan_text
        call    sio_a_puts
        pop     af
        call    sio_a_put_hex8

        ld      hl, (PS2_PRINTED)
        inc     hl
        ld      (PS2_PRINTED), hl
        ld      de, (PS2_ERRORS)
        push    de
        push    hl
        ld      hl, frames_text
        call    sio_a_puts
        pop     hl
        call    sio_a_put_hex16
        ld      hl, errors_text
        call    sio_a_puts
        pop     hl
        call    sio_a_put_hex16
        call    sio_a_crlf
        jr      main_loop

;------------------------------------------------------------------------------
; Decoded scan-code queue.  Both producer and consumer run in main context.
; It decouples fast raw-frame assembly from slow human-readable serial output.
;------------------------------------------------------------------------------
ps2_scan_enqueue:
        ld      b, a
        ld      a, (PS2_SCAN_HEAD)
        ld      c, a
        inc     a
        ld      d, a
        ld      a, (PS2_SCAN_TAIL)
        cp      d
        jr      z, ps2_scan_full
        ld      l, c
        ld      h, PS2_SCAN_BUFFER / 256
        ld      (hl), b
        ld      a, d
        ld      (PS2_SCAN_HEAD), a
        ret
ps2_scan_full:
        ; This requires over 255 valid scan codes to outrun the serial output.
        ; Count it as an error rather than corrupting unread scan codes.
        call    ps2_increment_error
        ret

ps2_scan_dequeue:
        ld      a, (PS2_SCAN_HEAD)
        ld      c, a
        ld      a, (PS2_SCAN_TAIL)
        cp      c
        jr      z, ps2_scan_empty
        ld      l, a
        ld      h, PS2_SCAN_BUFFER / 256
        ld      b, (hl)
        inc     a
        ld      (PS2_SCAN_TAIL), a
        ld      a, b
        or      a
        ret
ps2_scan_empty:
        scf
        ret

;------------------------------------------------------------------------------
; Raw-bit queue consumer.
; Carry clear: A=raw PIO A sample.  Carry set: queue empty.
;
; CH2 publishes L' to PS2_RAW_HEAD only after writing the raw byte.  Therefore
; main can inspect the queue without ever masking the timing-critical IRQ.
; The queue can hold 255 pending edges (over 23 PS/2 frames).
;------------------------------------------------------------------------------
ps2_raw_dequeue:
        ld      a, (PS2_RAW_HEAD)
        ld      c, a
        ld      a, (PS2_RAW_TAIL)
        cp      c
        jr      z, ps2_raw_empty
        ld      l, a
        ld      h, PS2_RAW_BUFFER / 256
        ld      b, (hl)
        inc     a
        ld      (PS2_RAW_TAIL), a
        ld      a, b
        or      a                      ; clear carry; preserve raw sample
        ret
ps2_raw_empty:
        scf
        ret

;------------------------------------------------------------------------------
; Main-context PS/2 frame state machine.
; Input: A=sampled DATA bit.  Carry set on valid completed byte (A=scan byte),
; otherwise carry clear.  No timing-critical work occurs here.
;------------------------------------------------------------------------------
ps2_process_bit:
        and     0x01
        ld      c, a
        xor     a
        ld      (PS2_IDLE_COUNT), a

        ld      a, (PS2_STATE)
        or      a
        jr      z, ps2_process_start
        cp      9
        jr      c, ps2_process_data    ; states 1..8
        jr      z, ps2_process_parity  ; state 9
        jr      ps2_process_stop       ; state 10

ps2_process_start:
        ld      a, c
        or      a
        ret     nz                     ; idle/noise high: keep looking for start
        xor     a
        ld      (PS2_SHIFT), a
        ld      (PS2_PARITY), a
        inc     a
        ld      (PS2_STATE), a         ; next bit is data bit 0
        or      a                      ; clear carry
        ret

ps2_process_data:
        ; Shift LSB-first input into the final byte and accumulate XOR parity.
        ld      a, c
        or      a
        jr      z, ps2_process_zero
        scf
        jr      ps2_process_rotate
ps2_process_zero:
        or      a                      ; clear carry
ps2_process_rotate:
        ld      a, (PS2_SHIFT)
        rra
        ld      (PS2_SHIFT), a
        ld      a, (PS2_PARITY)
        xor     c
        ld      (PS2_PARITY), a
        ld      a, (PS2_STATE)
        inc     a
        ld      (PS2_STATE), a
        or      a                      ; clear carry
        ret

ps2_process_parity:
        ld      a, (PS2_PARITY)
        xor     c
        ld      (PS2_PARITY), a
        ld      a, 10
        ld      (PS2_STATE), a
        or      a
        ret

ps2_process_stop:
        xor     a
        ld      (PS2_STATE), a         ; always resynchronize at frame boundary
        ld      a, c
        cp      1
        jr      nz, ps2_process_error
        ld      a, (PS2_PARITY)
        cp      1                      ; data XOR parity must be odd
        jr      nz, ps2_process_error

        ld      hl, (PS2_FRAMES)
        inc     hl
        ld      (PS2_FRAMES), hl
        ld      a, (PS2_SHIFT)
        scf
        ret

ps2_process_error:
        call    ps2_increment_error
        or      a                      ; clear carry
        ret

;------------------------------------------------------------------------------
; Called when the raw queue is empty.  While a partial frame is active, 256
; empty polling passes cause a reset.  This is many PS/2
; bit periods at either supported CPU clock, but uses no competing timer IRQ.
;------------------------------------------------------------------------------
ps2_check_timeout:
        ld      a, (PS2_STATE)
        or      a
        jr      z, ps2_timeout_idle
        ld      a, (PS2_IDLE_COUNT)
        inc     a
        ld      (PS2_IDLE_COUNT), a
        ret     nz
        xor     a
        ld      (PS2_STATE), a
        call    ps2_increment_error
        ret
ps2_timeout_idle:
        ld      (PS2_IDLE_COUNT), a
        ret

ps2_increment_error:
        ld      hl, (PS2_ERRORS)
        inc     hl
        ld      (PS2_ERRORS), hl
        ret

;------------------------------------------------------------------------------
; CTC CH2 raw sampler ISR -- timing critical.
;
; Instruction path (not including IM2 acknowledge/vector fetch):
;   EX AF,AF' 4 + IN 11 + EXX 4 + LD(HL),A 7 + INC L 4 + LD A,L 4
;   + LD(nn),A 13 + EXX 4 + EX AF,AF' 4 + EI 4 + RETI 14 = 73 T-states.
; At 1.8432 MHz this body is 39.6 us.  With the 19T IM2 response included the
; complete service is 92T = 49.9 us, below the minimum 60 us PS/2 bit period.
; PA0 itself is sampled by the early IN, before the queue bookkeeping.
;------------------------------------------------------------------------------
ps2_raw_bit_isr:
        ex      af, af'
        in      a, (PIO_A_DATA)        ; sample as early as possible
        exx
        ld      (hl), a                ; H'=FCh, L'=producer head
        inc     l
        ld      a, l
        ld      (PS2_RAW_HEAD), a      ; publish only after sample is stored
        exx
        ex      af, af'
        ei
        reti

banner:
        defb    13, 10, "PS/2 KEYBOARD VIA CTC CH2 IM2", 13, 10
        defb    "TRG2=keyboard clock, PIO PA0=keyboard data", 13, 10
IFDEF CLOCK_36864
        defb    "serial=57600 8N1, system clock=3.6864MHz", 13, 10
ELSE
        defb    "serial=28800 8N1, system clock=1.8432MHz", 13, 10
ENDIF
        defb    "raw-first+scan queue; PA2/PA3 released; errors=0000", 13, 10
        defb    13, 10, 0
scan_text:
        defb    "scan=", 0
frames_text:
        defb    " frames=", 0
errors_text:
        defb    " errors=", 0

        include "common_routines.inc"
