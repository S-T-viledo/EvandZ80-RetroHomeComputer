;==============================================================================
; Z80 SIO A receive interrupt / 256-byte ring-buffer validation ROM
;
; Terminal: 28800 at 1.8432 MHz or 57600 at 3.6864 MHz, 8N1/no flow control.
; Every received byte is queued by the ISR and echoed by the main loop.
; Send CR to print the total receive and overflow counters.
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

RX_HEAD         equ 0xFB00
RX_TAIL         equ 0xFB01
RX_TOTAL        equ 0xFB02
RX_DROPPED      equ 0xFB04
RX_BUFFER       equ 0xFC00      ; FC00h-FCFFh, capacity 255 bytes

start:
        di
        ld      sp, STACK_TOP
        call    ctc_stop_all
        call    pio_all_inputs_no_irq
        call    sio_a_init_poll

        xor     a
        ld      (RX_HEAD), a
        ld      (RX_TAIL), a
        ld      (RX_TOTAL), a
        ld      (RX_TOTAL + 1), a
        ld      (RX_DROPPED), a

        ld      a, SIO_VECTOR
        ld      de, sio_rx_isr
        call    im2_set_entry
        ld      a, IM2_PAGE
        ld      i, a
        im      2

        ld      hl, banner
        call    sio_a_puts
        call    sio_a_enable_rx_irq
        ei

main_loop:
        call    rx_dequeue
        jr      c, no_rx_byte
        call    sio_a_putc
        cp      13
        call    z, print_stats
        jr      main_loop

no_rx_byte:
        halt
        jr      main_loop

;------------------------------------------------------------------------------
; Carry clear: A contains a byte.  Carry set: buffer empty.
; Interrupts are masked only while head/tail and the selected byte are updated.
;------------------------------------------------------------------------------
rx_dequeue:
        di
        ld      a, (RX_TAIL)
        ld      c, a
        ld      a, (RX_HEAD)
        cp      c
        jr      z, rx_dequeue_empty
        ld      h, RX_BUFFER / 256
        ld      l, c
        ld      a, (hl)
        ld      b, a
        inc     c
        ld      a, c
        ld      (RX_TAIL), a
        ld      a, b
        ei
        or      a                       ; clear carry
        ret
rx_dequeue_empty:
        ei
        scf
        ret

print_stats:
        push    af
        ld      hl, stats_text
        call    sio_a_puts
        di
        ld      hl, (RX_TOTAL)
        ld      a, (RX_DROPPED)
        ei
        push    af
        call    sio_a_put_hex16
        ld      hl, dropped_text
        call    sio_a_puts
        pop     af
        call    sio_a_put_hex8
        call    sio_a_crlf
        pop     af
        ret

;------------------------------------------------------------------------------
; Read the data register immediately, then enqueue without any serial printing.
; A full ring drops the new byte and increments the saturating drop counter.
;------------------------------------------------------------------------------
sio_rx_isr:
        push    af
        push    bc
        push    hl

        in      a, (SIO_A_DATA)
        ld      c, a

        ld      hl, (RX_TOTAL)
        inc     hl
        ld      (RX_TOTAL), hl

        ld      a, (RX_HEAD)
        ld      l, a
        inc     a
        ld      b, a
        ld      a, (RX_TAIL)
        cp      b
        jr      z, sio_rx_overflow

        ld      h, RX_BUFFER / 256
        ld      (hl), c
        ld      a, b
        ld      (RX_HEAD), a
        jr      sio_rx_isr_done

sio_rx_overflow:
        ld      a, (RX_DROPPED)
        cp      0xFF
        jr      z, sio_rx_isr_done
        inc     a
        ld      (RX_DROPPED), a

sio_rx_isr_done:
        pop     hl
        pop     bc
        pop     af
        ei
        reti

banner:
        defb    13, 10, "Z80 SIO A IM2 RX TEST", 13, 10
IFDEF CLOCK_36864
        defb    "57600 8N1; clock=3.6864MHz", 13, 10
ELSE
        defb    "28800 8N1; clock=1.8432MHz", 13, 10
ENDIF
        defb    "bytes are IRQ-buffered then echoed", 13, 10
        defb    "send 256-1024 bytes; CR prints RX/drop counters", 13, 10
        defb    13, 10, 0
stats_text:
        defb    10, "[rx=", 0
dropped_text:
        defb    " dropped=", 0

        include "common_routines.inc"
