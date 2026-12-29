; IM2 and CTC services. CH0 is the 100 Hz system tick (timer mode needs no TRG
; pin, which frees CH3/TRG3 for counter-mode PS/2 mouse use by applications);
; CH2 is the timing-critical PS/2 raw-bit sampler supplied by keyboard.asm.
; CTC channel priority is CH0 > CH1 > CH2 > CH3, so nothing can preempt the
; tick; the tick delays a keyboard bit sample by at most its ~60 T-state body
; (11.0 us at 7.3728 MHz), far inside the ~60 us PS/2 bit period.

TICK_COUNT              equ 0xFF00     ; 32-bit, little-endian
TICK_PHASE              equ 0xFF04     ; tick ISR divide-by-2 toggle

kernel_interrupts_init:
        di
        call    ctc_stop_all
        call    pio_all_inputs_no_irq
        call    keyboard_init
        xor     a
        ld      (TICK_COUNT + 0), a
        ld      (TICK_COUNT + 1), a
        ld      (TICK_COUNT + 2), a
        ld      (TICK_COUNT + 3), a
        ld      (TICK_PHASE), a

        ld      a, CTC_IM2_VECTOR + 0
        ld      de, ctc_ch0_tick_isr
        call    im2_set_entry
        ld      a, CTC_IM2_VECTOR + 4
        ld      de, ps2_raw_bit_isr
        call    im2_set_entry
        ld      a, IM2_TABLE_BASE / 256
        ld      i, a
        im      2

        ; The CTC has one shared base vector, programmed through CH0. This
        ; must precede the CH0 configuration below so the timer's first
        ; interrupt finds its vector already latched in every channel.
        ld      a, CTC_IM2_VECTOR
        out     (CTC_CH0), a
        ld      a, CTC_CH0_100HZ_CTRL
        out     (CTC_CH0), a
        ld      a, CTC_CH0_100HZ_TC
        out     (CTC_CH0), a

        ; HCT14 inversion turns the keyboard falling CLK edge into TRG2 rising.
        ld      a, CTC_CH2_PS2_CTRL
        out     (CTC_CH2), a
        ld      a, 1
        out     (CTC_CH2), a
        ei
        ret

im2_set_entry:
        ld      h, IM2_TABLE_BASE / 256
        ld      l, a
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret

ctc_stop_all:
        ld      a, CTC_CHANNEL_RESET
        out     (CTC_CH0), a
        out     (CTC_CH1), a
        out     (CTC_CH2), a
        out     (CTC_CH3), a
        ret

pio_all_inputs_no_irq:
        ld      a, 0xCF
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_CTRL), a
        ld      a, 0x07
        out     (PIO_A_CTRL), a
        ld      a, 0xCF
        out     (PIO_B_CTRL), a
        ld      a, 0xFF
        out     (PIO_B_CTRL), a
        ld      a, 0x07
        out     (PIO_B_CTRL), a
        ret

; EI after saving AF is harmless but kept so the ISR body stays byte-identical
; to the pre-migration CH3 version: with CH0 in service the daisy chain blocks
; CH1-CH3 from asserting /INT regardless, so no interrupt can preempt the tick.
; CH0 itself remains in-service until the final RETI.
ctc_ch0_tick_isr:
        push    af
        ei
        ; CH0 hardware fires at 200.16 Hz (TC=144, prescaler 256, 7.3728 MHz
        ; crystal). Toggle the phase and count only every second interrupt,
        ; keeping the system tick at 100.08 Hz -- the same rate the kernel
        ; delivered with TC=144 straight off the original 3.6864 MHz crystal,
        ; so GET_TICKS semantics and every game's speed are unchanged.
        ld      a, (TICK_PHASE)
        xor     1
        ld      (TICK_PHASE), a
        jr      nz, ctc_tick_done
        ld      a, (TICK_COUNT + 0)
        inc     a
        ld      (TICK_COUNT + 0), a
        jr      nz, ctc_tick_done
        ld      a, (TICK_COUNT + 1)
        inc     a
        ld      (TICK_COUNT + 1), a
        jr      nz, ctc_tick_done
        ld      a, (TICK_COUNT + 2)
        inc     a
        ld      (TICK_COUNT + 2), a
        jr      nz, ctc_tick_done
        ld      a, (TICK_COUNT + 3)
        inc     a
        ld      (TICK_COUNT + 3), a
ctc_tick_done:
        push    bc
        push    de
        push    hl
        ; Release CH0's daisy-chain priority before decoding a scan byte so
        ; the PS/2 sampler can preempt this work at the next clock edge.
        ld      hl, ctc_tick_background
        push    hl
        ei
        reti
ctc_tick_background:
        call    warm_poll
        pop     hl
        pop     de
        pop     bc
        ld      a, (WARM_PENDING)
        or      a
        jr      nz, ctc_warm_reboot
        pop     af
        ret

ctc_warm_reboot:
        di
        ; CH0 is already retired. Abandon the stuck application's frames and
        ; enter normal reset code on a fresh kernel stack.
        ld      sp, KERNEL_STACK_TOP
        jp      kernel_soft_reset
