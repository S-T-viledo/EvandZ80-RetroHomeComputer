;==============================================================================
; Shared routines for the standalone CTC / interrupt test ROMs.
; Include this file once, after the program-specific code and data.
;==============================================================================

;------------------------------------------------------------------------------
; Install one little-endian ISR address in the FE00h IM 2 table.
; Input: A = interrupt vector, DE = ISR address.
; Clobbers: HL.
;------------------------------------------------------------------------------
im2_set_entry:
        ld      h, IM2_PAGE
        ld      l, a
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret

;------------------------------------------------------------------------------
; Initialize SIO A for polling, asynchronous 8N1 in x64 clock mode.
; Baud is 28800 at 1.8432 MHz or 57600 at 3.6864 MHz.
; Both SIO channels are reset and all SIO interrupts remain disabled.
;------------------------------------------------------------------------------
sio_a_init_poll:
        ld      a, 0x18                ; WR0: reset channel B
        out     (SIO_B_CTRL), a
        ld      a, 0x18                ; WR0: reset channel A
        out     (SIO_A_CTRL), a

        ld      a, 0x01                ; select WR1
        out     (SIO_A_CTRL), a
        xor     a                      ; no interrupts
        out     (SIO_A_CTRL), a

        ld      a, 0x04                ; select WR4
        out     (SIO_A_CTRL), a
        ld      a, 0xC4                ; x64, async, 1 stop, no parity
        out     (SIO_A_CTRL), a

        ld      a, 0x03                ; select WR3
        out     (SIO_A_CTRL), a
        ld      a, 0xC1                ; Rx enable, 8-bit receive
        out     (SIO_A_CTRL), a

        ld      a, 0x05                ; select WR5
        out     (SIO_A_CTRL), a
        ld      a, 0xEA                ; DTR, 8-bit Tx, Tx enable, RTS
        out     (SIO_A_CTRL), a
        ret

;------------------------------------------------------------------------------
; Enable only SIO A receive interrupts, using the fixed vector SIO_VECTOR.
; Call after sio_a_init_poll and after installing the IM 2 table entry.
;------------------------------------------------------------------------------
sio_a_enable_rx_irq:
        ld      a, 0x02                ; Channel B WR2 owns the SIO vector
        out     (SIO_B_CTRL), a
        ld      a, SIO_VECTOR
        out     (SIO_B_CTRL), a

        ld      a, 0x01                ; Channel B WR1
        out     (SIO_B_CTRL), a
        xor     a                      ; Status Affects Vector = 0
        out     (SIO_B_CTRL), a

        ld      a, 0x01                ; Channel A WR1
        out     (SIO_A_CTRL), a
        ld      a, 0x18                ; IRQ on every Rx char; no Tx/ext IRQ
        out     (SIO_A_CTRL), a
        ret

sio_a_disable_irqs:
        ld      a, 0x01
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a
        ret

;------------------------------------------------------------------------------
; Polling serial output helpers.
;------------------------------------------------------------------------------
sio_a_putc:
        push    af
sio_a_putc_wait:
        in      a, (SIO_A_CTRL)
        and     RR0_TX_EMPTY
        jr      z, sio_a_putc_wait
        pop     af
        out     (SIO_A_DATA), a
        ret

sio_a_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    sio_a_putc
        inc     hl
        jr      sio_a_puts

sio_a_crlf:
        ld      a, 13
        call    sio_a_putc
        ld      a, 10
        jp      sio_a_putc

sio_a_put_hex16:
        ld      a, h
        call    sio_a_put_hex8
        ld      a, l
        jp      sio_a_put_hex8

sio_a_put_hex8:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    sio_a_put_hex_nibble
        pop     af
        and     0x0F
        jp      sio_a_put_hex_nibble

sio_a_put_hex_nibble:
        and     0x0F
        cp      0x0A
        jr      c, sio_a_put_hex_digit
        add     a, 0x37
        jp      sio_a_putc
sio_a_put_hex_digit:
        add     a, 0x30
        jp      sio_a_putc

;------------------------------------------------------------------------------
; Stop all CTC channels and cancel any running timer/counter operation.
;------------------------------------------------------------------------------
ctc_stop_all:
        ld      a, CTC_RESET
        out     (CTC_CH0), a
        out     (CTC_CH1), a
        out     (CTC_CH2), a
        out     (CTC_CH3), a
        ret

;------------------------------------------------------------------------------
; Safe default for the PIO: Mode 3, all pins input, interrupts disabled.
;------------------------------------------------------------------------------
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
