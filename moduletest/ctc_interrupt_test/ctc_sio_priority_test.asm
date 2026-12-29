;==============================================================================
; Actual-board interrupt priority test: CTC CH2 > SIO A
;
; PIO provides PS/2 DATA but does not request interrupts in the keyboard path.
; This test makes an SIO Rx request pending while DI, then gives the user a
; short window to press a keyboard key and make CTC CH2 pending.  EI should
; service CTC first and SIO second because CTC precedes SIO in the daisy chain.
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

LOG_COUNT       equ 0xFC00
LOG_DATA        equ 0xFC01
SIO_LAST_CHAR   equ 0xFC03

start:
        di
        ld      sp, STACK_TOP
        call    sio_a_init_poll
        call    ctc_stop_all
        call    pio_all_inputs_no_irq

        ld      a, CTC_VECTOR + 4
        ld      de, priority_ctc2_isr
        call    im2_set_entry
        ld      a, SIO_VECTOR
        ld      de, priority_sio_isr
        call    im2_set_entry
        ld      a, IM2_PAGE
        ld      i, a
        im      2

test_again:
        di
        call    ctc_stop_all
        call    sio_a_disable_irqs

drain_rx:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        jr      z, drain_done
        in      a, (SIO_A_DATA)
        jr      drain_rx
drain_done:
        ld      hl, instructions
        call    sio_a_puts
        xor     a
        ld      (LOG_COUNT), a
        ld      (LOG_DATA), a
        ld      (LOG_DATA + 1), a

        call    sio_a_enable_rx_irq
        ld      a, CTC_VECTOR
        out     (CTC_CH0), a
        ld      a, CTC_COUNTER_INT_RISING
        out     (CTC_CH2), a
        ld      a, 1
        out     (CTC_CH2), a

        ; Wait for the SIO byte without consuming it.  The user then has a
        ; clock-adjusted delay window to press a keyboard key while CPU IRQs
        ; remain disabled, leaving both requests pending before EI.
wait_sio_pending:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        jr      z, wait_sio_pending
        call    trigger_window_delay

        ei
        nop

wait_for_log:
        halt
        ld      a, (LOG_COUNT)
        cp      2
        jr      c, wait_for_log

        di
        call    ctc_stop_all
        call    sio_a_disable_irqs
        ld      hl, log_text
        call    sio_a_puts
        ld      a, (LOG_DATA)
        call    sio_a_put_hex8
        ld      a, ','
        call    sio_a_putc
        ld      a, (LOG_DATA + 1)
        call    sio_a_put_hex8

        ld      a, (LOG_DATA)
        cp      1
        jr      nz, priority_fail
        ld      a, (LOG_DATA + 1)
        cp      2
        jr      nz, priority_fail
        ld      hl, pass_text
        call    sio_a_puts
        jp      test_again
priority_fail:
        ld      hl, fail_text
        call    sio_a_puts
        jp      test_again

log_event:
        push    bc
        push    hl
        push    de
        ld      c, a
        ld      a, (LOG_COUNT)
        cp      2
        jr      nc, log_done
        ld      l, a
        ld      h, 0
        ld      de, LOG_DATA
        add     hl, de
        ld      a, c
        ld      (hl), a
        ld      a, (LOG_COUNT)
        inc     a
        ld      (LOG_COUNT), a
log_done:
        pop     de
        pop     hl
        pop     bc
        ret

priority_ctc2_isr:
        push    af
        ld      a, CTC_RESET            ; one CTC event is enough for this test
        out     (CTC_CH2), a
        ld      a, 1
        call    log_event
        pop     af
        ei
        reti

priority_sio_isr:
        push    af
        in      a, (SIO_A_DATA)
        ld      (SIO_LAST_CHAR), a
        ld      a, 2
        call    log_event
        pop     af
        ei
        reti

; Approximately 2.8 seconds for either supported system clock.
trigger_window_delay:
        ld      b, PRIORITY_DELAY_OUTER
trigger_delay_outer:
        ld      de, 0xFFFF
trigger_delay_inner:
        dec     de
        ld      a, d
        or      e
        jr      nz, trigger_delay_inner
        djnz    trigger_delay_outer
        ret

instructions:
        defb    13, 10, "CTC CH2 > SIO PRIORITY TEST", 13, 10
IFDEF CLOCK_36864
        defb    "terminal=57600 8N1", 13, 10
ELSE
        defb    "terminal=28800 8N1", 13, 10
ENDIF
        defb    "Send one serial byte, then immediately press a keyboard key.", 13, 10
        defb    "Expected ISR log: 01,02 (CTC then SIO).", 13, 10, 0
log_text:
        defb    "ISR log=", 0
pass_text:
        defb    " PASS", 13, 10, 0
fail_text:
        defb    " FAIL; repeat and check CTC_IEO -> SIO_IEI", 13, 10, 0

        include "common_routines.inc"

