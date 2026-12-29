;==============================================================================
; Z80 CTC CH0 100 Hz tick / IM 2 validation ROM
;
; Expected result with the matching clock build:
;   - 1.8432 MHz: terminal 28800 8N1.
;   - 3.6864 MHz: terminal 57600 8N1.
;   - One "seconds=xxxx ticks=xxxx" line appears approximately once per second.
;   - ticks advances by 0064h (100 decimal) per report.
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

TICK_COUNT      equ 0xFC00
SECOND_COUNT    equ 0xFC02
TICK_DIVIDER    equ 0xFC04
SECOND_FLAG     equ 0xFC05

start:
        di
        ld      sp, STACK_TOP
        call    ctc_stop_all
        call    sio_a_init_poll

        xor     a
        ld      (TICK_COUNT), a
        ld      (TICK_COUNT + 1), a
        ld      (SECOND_COUNT), a
        ld      (SECOND_COUNT + 1), a
        ld      (SECOND_FLAG), a
        ld      a, 100
        ld      (TICK_DIVIDER), a

        ld      a, CTC_VECTOR
        ld      de, ctc_ch0_isr
        call    im2_set_entry
        ld      a, IM2_PAGE
        ld      i, a
        im      2

        ld      hl, banner
        call    sio_a_puts

        ; The vector word must be written to CH0 before enabling a channel IRQ.
        ld      a, CTC_VECTOR
        out     (CTC_CH0), a
        ld      a, CTC_TIMER_INT
        out     (CTC_CH0), a
        ld      a, CTC_TIME_CONSTANT
        out     (CTC_CH0), a

        ei

main_loop:
        halt                            ; wake on each tick
        ld      a, (SECOND_FLAG)
        or      a
        jr      z, main_loop

        di
        xor     a
        ld      (SECOND_FLAG), a
        ld      hl, (SECOND_COUNT)
        ld      de, (TICK_COUNT)
        ei

        push    de
        push    hl
        ld      hl, seconds_text
        call    sio_a_puts
        pop     hl
        call    sio_a_put_hex16
        ld      hl, ticks_text
        call    sio_a_puts
        pop     hl
        call    sio_a_put_hex16
        call    sio_a_crlf
        jr      main_loop

;------------------------------------------------------------------------------
; Keep the ISR short.  EI is deliberately immediately before RETI: because EI
; is delayed by one instruction, this restores maskable interrupts only after
; RETI and does not permit nesting inside this ISR.
;------------------------------------------------------------------------------
ctc_ch0_isr:
        push    af
        push    hl

        ld      hl, (TICK_COUNT)
        inc     hl
        ld      (TICK_COUNT), hl

        ld      a, (TICK_DIVIDER)
        dec     a
        ld      (TICK_DIVIDER), a
        jr      nz, ctc_isr_done

        ld      a, 100
        ld      (TICK_DIVIDER), a
        ld      hl, (SECOND_COUNT)
        inc     hl
        ld      (SECOND_COUNT), hl
        ld      a, 1
        ld      (SECOND_FLAG), a

ctc_isr_done:
        pop     hl
        pop     af
        ei
        reti

banner:
        defb    13, 10, "Z80 CTC CH0 IM2 TICK TEST", 13, 10
IFDEF CLOCK_36864
        defb    "clock=3.6864MHz prescale=256 TC=144 target=100Hz", 13, 10
ELSE
        defb    "clock=1.8432MHz prescale=256 TC=72 target=100Hz", 13, 10
ENDIF
        defb    "expect one report per second", 13, 10, 13, 10, 0
seconds_text:
        defb    "seconds=", 0
ticks_text:
        defb    " ticks=", 0

        include "common_routines.inc"
