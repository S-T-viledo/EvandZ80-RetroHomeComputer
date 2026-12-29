;==============================================================================
; CompactFlash INTRQ -> 2N7002 -> PIO PB4 -> IM 2 validation ROM
;
; This test is non-destructive.  It issues IDENTIFY DEVICE 32 times.  IDENTIFY
; asserts CF INTRQ when its PIO data block is ready.  The PIO watches only PB4
; for a low level; PB0..PB3 and PB5..PB7 may float while no expansion board is
; fitted and are deliberately masked from the interrupt condition.
;
; The ISR reads normal CF Status to clear INTRQ.  All command waiting outside
; the ISR uses Alternate Status, which does not clear a pending CF interrupt.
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

start:
        di
        ld      sp, STACK_TOP
        call    sio_a_init
        ld      hl, banner
        call    sio_puts

        xor     a
        ld      (IRQ_FLAG), a
        ld      (IRQ_COUNT), a
        ld      (ISR_PIO_B), a
        ld      (ISR_STATUS), a

        ; Initialize CF with CPU interrupts still disabled.  Ordinary Status
        ; is read after SET FEATURES to clear any initialization interrupt.
        call    cf_soft_reset
        ld      a, CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        call    cf_wait_not_busy_alt
        jp      c, cf_init_fail

        ld      a, 0x01                ; enable CompactFlash 8-bit PIO mode
        out     (CF_FEATURES), a
        ld      a, CMD_SET_FEATURE
        out     (CF_COMMAND), a
        call    cf_wait_not_busy_alt
        jp      c, cf_init_fail
        in      a, (CF_STATUS)         ; clear SET FEATURES completion INTRQ
        bit     0, a
        jp      nz, cf_init_status_fail
        bit     5, a
        jp      nz, cf_init_status_fail

        ; Install the PIO B vector before enabling its interrupt function.
        ld      a, PIO_VECTOR
        ld      de, pio_b_isr
        call    im2_set_entry
        ld      a, IM2_PAGE
        ld      i, a
        im      2

        call    pio_b_init_cf_irq

        ; With no pending CF interrupt, the inverter output/PB4 must be high.
        in      a, (PIO_B_DATA)
        bit     CF_IRQ_BIT, a
        jp      z, idle_low_fail

        ld      hl, init_pass_text
        call    sio_puts
        ei

        ld      b, TEST_CYCLES
test_cycle_loop:
        push    bc
        xor     a
        ld      (IRQ_FLAG), a
        ld      (ISR_PIO_B), a
        ld      (ISR_STATUS), a

        ; Wait for a legal command boundary using Alternate Status only.
        call    cf_wait_not_busy_alt
        jp      c, cycle_command_fail_pop
        ld      a, CF_DRIVE_BASE
        out     (CF_DRIVE_HEAD), a
        ld      a, CMD_IDENTIFY
        out     (CF_COMMAND), a

        call    wait_irq_flag
        jp      c, irq_timeout_pop

        ; The ISR must have observed PB4 low at entry.
        ld      a, (ISR_PIO_B)
        bit     CF_IRQ_BIT, a
        jp      nz, isr_level_fail_pop

        ; IDENTIFY completion must present DRQ without BSY/DF/ERR.
        ld      a, (ISR_STATUS)
        bit     7, a
        jp      nz, isr_status_fail_pop
        bit     5, a
        jp      nz, isr_status_fail_pop
        bit     0, a
        jp      nz, isr_status_fail_pop
        bit     3, a
        jp      z, isr_status_fail_pop

        ; Drain exactly one 512-byte IDENTIFY block in byte-wide mode.
        ld      hl, IDENTIFY_BUFFER
        call    cf_read_512
        call    cf_wait_not_busy_alt
        jp      c, cycle_command_fail_pop

        ; Reading Status in the ISR must release INTRQ, so PB4 returns high.
        in      a, (PIO_B_DATA)
        bit     CF_IRQ_BIT, a
        jp      z, release_fail_pop

        ; Exactly one PIO interrupt is expected per command.
        pop     bc
        ld      a, TEST_CYCLES
        sub     b
        inc     a                      ; expected IRQ count for this cycle
        ld      c, a
        ld      a, (IRQ_COUNT)
        cp      c
        jp      nz, irq_count_fail

        push    bc
        ld      hl, cycle_text
        call    sio_puts
        ld      a, (IRQ_COUNT)
        call    sio_hex8
        ld      hl, pb_text
        call    sio_puts
        ld      a, (ISR_PIO_B)
        call    sio_hex8
        ld      hl, status_text
        call    sio_puts
        ld      a, (ISR_STATUS)
        call    sio_hex8
        ld      hl, pass_text
        call    sio_puts
        pop     bc

        dec     b
        jp      nz, test_cycle_loop

        di
        call    pio_b_disable_irq
        ld      hl, final_pass_text
        call    sio_puts
done_stop:
        jp      done_stop

;------------------------------------------------------------------------------
; PIO B Mode 3: all inputs, OR condition, active low, only PB4 unmasked.
;------------------------------------------------------------------------------
pio_b_init_cf_irq:
        ld      a, 0xCF                ; Mode 3 bit-control
        out     (PIO_B_CTRL), a
        ld      a, 0xFF                ; all eight bits are inputs
        out     (PIO_B_CTRL), a
        ld      a, PIO_VECTOR
        out     (PIO_B_CTRL), a
        ld      a, 0x97                ; enable, OR, active low, mask follows
        out     (PIO_B_CTRL), a
        ld      a, 0xEF                ; only PB4 has mask bit zero
        out     (PIO_B_CTRL), a
        ret

pio_b_disable_irq:
        ld      a, 0x07
        out     (PIO_B_CTRL), a
        ret

;------------------------------------------------------------------------------
; PB4 ISR.  Reading CF_STATUS is intentionally done here: it clears CF INTRQ
; and therefore returns /CF_INT and PB4 high before RETI releases the daisy
; chain.  No serial output or 512-byte transfer is performed in interrupt time.
;------------------------------------------------------------------------------
pio_b_isr:
        push    af
        in      a, (PIO_B_DATA)
        ld      (ISR_PIO_B), a
        in      a, (CF_STATUS)
        ld      (ISR_STATUS), a
        ld      a, (IRQ_COUNT)
        inc     a
        ld      (IRQ_COUNT), a
        ld      a, 1
        ld      (IRQ_FLAG), a
        pop     af
        ei
        reti

;------------------------------------------------------------------------------
; Install little-endian ISR address at FE00h + vector.
; A=vector, DE=ISR address.  Clobbers HL.
;------------------------------------------------------------------------------
im2_set_entry:
        ld      h, IM2_PAGE
        ld      l, a
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret

;------------------------------------------------------------------------------
; Finite waits.  Alternate Status never clears a pending device interrupt.
; Carry set on timeout, absent card (FFh), or command fault.
;------------------------------------------------------------------------------
cf_wait_not_busy_alt:
        ld      d, 16
cf_wnb_outer:
        ld      bc, 0
cf_wnb_loop:
        in      a, (CF_ALT_STATUS)
        cp      0xFF
        jr      z, cf_wait_fail
        bit     7, a
        jr      z, cf_wait_ok
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_wnb_loop
        dec     d
        jr      nz, cf_wnb_outer
cf_wait_fail:
        scf
        ret
cf_wait_ok:
        or      a
        ret

wait_irq_flag:
        ld      d, 16
wait_irq_outer:
        ld      bc, 0
wait_irq_inner:
        ld      a, (IRQ_FLAG)
        or      a
        ret     nz
        dec     bc
        ld      a, b
        or      c
        jr      nz, wait_irq_inner
        dec     d
        jr      nz, wait_irq_outer
        scf
        ret

cf_read_512:
        ld      bc, 512
cf_read_512_loop:
        in      a, (CF_DATA)
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, cf_read_512_loop
        ret

cf_soft_reset:
        ld      a, 0x04                ; SRST=1, nIEN=0
        out     (CF_DEV_CONTROL), a
        ld      b, 0
cf_reset_hold:
        djnz    cf_reset_hold
        xor     a                      ; SRST=0, nIEN=0 enables INTRQ
        out     (CF_DEV_CONTROL), a
        ret

;------------------------------------------------------------------------------
; Failure reports.  DI prevents a stuck active level from creating an IRQ storm
; while the diagnostic line is printed.
;------------------------------------------------------------------------------
cf_init_fail:
        di
        ld      hl, init_timeout_text
        call    sio_puts
        call    print_live_state
        jp      done_stop

cf_init_status_fail:
        push    af
        di
        ld      hl, init_status_fail_text
        call    sio_puts
        pop     af
        call    sio_hex8
        call    sio_crlf
        jp      done_stop

idle_low_fail:
        ld      hl, idle_low_text
        call    sio_puts
        call    print_live_state
        jp      done_stop

irq_timeout_pop:
        pop     bc
        di
        ld      hl, timeout_text
        call    sio_puts
        call    print_live_state
        in      a, (CF_STATUS)         ; clear device request before stopping
        jp      done_stop

isr_level_fail_pop:
        pop     bc
        di
        ld      hl, isr_level_text
        call    sio_puts
        call    print_saved_state
        jp      done_stop

isr_status_fail_pop:
        pop     bc
        di
        ld      hl, isr_status_fail_text
        call    sio_puts
        call    print_saved_state
        jp      done_stop

release_fail_pop:
        pop     bc
        di
        ld      hl, release_fail_text
        call    sio_puts
        call    print_live_state
        jp      done_stop

cycle_command_fail_pop:
        pop     bc
        di
        ld      hl, command_fail_text
        call    sio_puts
        call    print_live_state
        jp      done_stop

irq_count_fail:
        di
        ld      hl, count_fail_text
        call    sio_puts
        ld      a, c
        call    sio_hex8
        ld      hl, actual_text
        call    sio_puts
        ld      a, (IRQ_COUNT)
        call    sio_hex8
        call    sio_crlf
        jp      done_stop

print_live_state:
        ld      hl, alt_text
        call    sio_puts
        in      a, (CF_ALT_STATUS)
        call    sio_hex8
        ld      hl, live_pb_text
        call    sio_puts
        in      a, (PIO_B_DATA)
        call    sio_hex8
        call    sio_crlf
        ret

print_saved_state:
        ld      hl, saved_pb_text
        call    sio_puts
        ld      a, (ISR_PIO_B)
        call    sio_hex8
        ld      hl, status_text
        call    sio_puts
        ld      a, (ISR_STATUS)
        call    sio_hex8
        call    sio_crlf
        ret

;------------------------------------------------------------------------------
; Text
;------------------------------------------------------------------------------
banner:
        defb    13,10,"CF INTRQ -> 2N7002 -> PIO PB4 IM2 TEST",13,10
        defb    "serial=57600 8N1, clock=3.6864MHz",13,10
        defb    "non-destructive: 20h IDENTIFY interrupt cycles",13,10
        defb    "PB4 only; active-low after inverter",13,10,13,10,0
init_pass_text:
        defb    "CF 8-bit mode and PB4 idle-high PASS",13,10,0
cycle_text:
        defb    "cycle=",0
pb_text:
        defb    " ISR_PB=",0
status_text:
        defb    " status=",0
pass_text:
        defb    " PASS",13,10,0
final_pass_text:
        defb    13,10,"PASS: 20h/20h CF interrupts received exactly once",13,10
        defb    "PASS: PB4 low in ISR and high after Status read",13,10
        defb    "CF INT HARDWARE TEST COMPLETE",13,10,0

init_timeout_text:
        defb    "FAIL: CF initialization timeout/absent card",13,10,0
init_status_fail_text:
        defb    "FAIL: SET FEATURES status=",0
idle_low_text:
        defb    "FAIL: PB4 is low while CF INTRQ should be idle",13,10
        defb    "check Q1 D/S/G, R31/R32 and H2-to-PB4 wiring",13,10,0
timeout_text:
        defb    "FAIL: CF command produced no PIO interrupt",13,10
        defb    "PB bit low means PIO/IM2/daisy issue; high means CF/Q1/wiring",13,10,0
isr_level_text:
        defb    "FAIL: ISR ran but PB4 was not low",13,10,0
isr_status_fail_text:
        defb    "FAIL: IDENTIFY IRQ status is not DRQ-ready",13,10,0
release_fail_text:
        defb    "FAIL: PB4 stayed low after ISR read CF Status",13,10,0
command_fail_text:
        defb    "FAIL: CF command did not complete",13,10,0
count_fail_text:
        defb    "FAIL: unexpected IRQ count expected=",0
actual_text:
        defb    " actual=",0
alt_text:
        defb    "alt_status=",0
live_pb_text:
        defb    " PIO_B=",0
saved_pb_text:
        defb    "ISR_PIO_B=",0

        include "serial.inc"
