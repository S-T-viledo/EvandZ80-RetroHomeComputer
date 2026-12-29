;==============================================================================
; Z80 SIO/PIO Serial Test - polling mode
;
; Target hardware, from project note "Z80项目进度与SIO-PIO串口测试规划.docx":
;   CPU:  Z84C0008
;   ROM:  AT28C256, mapped at 0000h
;   RAM:  AS6C1008, mapped at 4000h-FFFFh
;   SIO:  Z84C40 SIO/0, I/O ports 00h-03h
;   PIO:  Z84C20 PIO,   I/O ports 04h-07h
;
; First serial bring-up goal:
;   - Start at 0000h after reset.
;   - Initialize SIO channel A as asynchronous 8N1.
;   - Use external COM_CLK = 1.8432 MHz on TXCA/RXCA.
;   - Use SIO x64 clock mode: 1.8432 MHz / 64 = 28800 baud.
;   - Poll SIO status, send "HELLO Z80 SIO" plus CR/LF repeatedly.
;   - Do not use interrupts yet.
;   - Put stack at FFFEh, inside RAM.
;
; Assemble later with z88dk's z80asm:
;   ..\..\z88dk\bin\z80asm.exe -b -o=sio_pio_serial_test.bin sio_pio_serial_test.asm
;
; Notes:
;   1. The document warns that board wiring may swap SIO data/control or A/B
;      channel selects. Keep the port constants below in one place so that the
;      first hardware correction is only a constant change.
;   2. This program only depends on SIO A transmit. Receive/echo code is included
;      as a small optional routine, but the main loop keeps the first test simple.
;==============================================================================

        org 0x0000

;------------------------------------------------------------------------------
; I/O port map
;------------------------------------------------------------------------------
SIO_A_DATA      equ 0x00        ; Channel A data register
SIO_A_CTRL      equ 0x01        ; Channel A control/status register
SIO_B_DATA      equ 0x02        ; Channel B data register, reserved for later
SIO_B_CTRL      equ 0x03        ; Channel B control/status register

PIO_A_DATA      equ 0x04        ; PIO port A data register, not used in this test
PIO_A_CTRL      equ 0x05        ; PIO port A control register
PIO_B_DATA      equ 0x06        ; PIO port B data register, not used in this test
PIO_B_CTRL      equ 0x07        ; PIO port B control register

STACK_TOP       equ 0xFFFE      ; RAM top area; avoids ROM and leaves room below

; SIO RR0 status bits. RR0 is read by IN A,(SIO_A_CTRL) when WR0 selects RR0.
RR0_RX_AVAIL    equ 0x01        ; Receive character available
RR0_TX_EMPTY    equ 0x04        ; Transmit buffer empty

; Delay between repeated messages. Increase if the terminal scrolls too quickly.
DELAY_OUTER     equ 0x20

;------------------------------------------------------------------------------
; 0000h reset entry
;------------------------------------------------------------------------------
reset:
        di                      ; No interrupt bring-up yet. Keep /INT out of it.
        ld      sp, STACK_TOP

        call    sio_a_init_28800_8n1
        call    pio_init_all_inputs

        ld      hl, banner
        call    sio_a_puts

main_loop:
        ld      hl, hello_msg
        call    sio_a_puts
        call    delay_visible
        jp      main_loop

;------------------------------------------------------------------------------
; Interrupt vectors kept harmless. Interrupts are disabled, but these make the
; ROM image predictable if a line glitches during early hardware tests.
;------------------------------------------------------------------------------
        defs    0x0038 - $, 0xFF
rst38_handler:
        reti

        defs    0x0066 - $, 0xFF
nmi_handler:
        retn

;==============================================================================
; SIO A initialization
;==============================================================================
; Z80 SIO programming model:
;   - Write to control port first with WR0 register-select bits.
;   - The next write to the same control port writes the selected WRn.
;   - WR0 command 18h resets the selected channel.
;
; Register setup used here:
;   WR0 = 18h : Channel reset.
;   WR1 = 00h : No transmit/receive/status interrupts.
;   WR4 = C4h : x64 clock, async mode, 1 stop bit, no parity.
;   WR3 = C1h : Receiver enable, 8-bit receive characters.
;   WR5 = EAh : DTR active, 8-bit transmit, transmit enable, RTS active.
;
; With TXCA/RXCA = 1.8432 MHz and WR4 x64, terminal setting should be:
;   28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
;==============================================================================
sio_a_init_28800_8n1:
        ; Reset channel A. This also puts SIO register pointer back to WR0.
        ld      a, 0x18
        out     (SIO_A_CTRL), a

        ; WR1: all interrupts disabled. This is important for first bring-up
        ; because IEI/IEO, IM2 vectors, and /INT wiring are intentionally avoided.
        ld      a, 0x01
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a

        ; WR4: asynchronous format and baud-rate divider.
        ;   bits 7..6 = 11  -> x64 clock mode
        ;   bits 3..2 = 01  -> 1 stop bit
        ;   bit  0    = 0   -> parity disabled
        ld      a, 0x04
        out     (SIO_A_CTRL), a
        ld      a, 0xC4
        out     (SIO_A_CTRL), a

        ; WR3: receive parameters. Receive is enabled so the optional echo
        ; routine can be used later without reinitializing the chip.
        ;   bits 7..6 = 11  -> 8-bit receive
        ;   bit  0    = 1   -> receiver enable
        ld      a, 0x03
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a

        ; WR5: transmit parameters.
        ;   bit  7    = 1   -> DTR active
        ;   bits 6..5 = 11  -> 8-bit transmit
        ;   bit  3    = 1   -> transmitter enable
        ;   bit  1    = 1   -> RTS active
        ld      a, 0x05
        out     (SIO_A_CTRL), a
        ld      a, 0xEA
        out     (SIO_A_CTRL), a

        ret

;==============================================================================
; PIO initialization
;==============================================================================
; The first serial test does not require PIO. This routine leaves both PIO ports
; in bit-control mode with all pins configured as inputs, which is the least
; aggressive default for a not-yet-used keyboard/GPIO connector.
;
; Z80 PIO mode 3 sequence:
;   control = CFh  -> select bit-control mode
;   control = FFh  -> I/O select register, 1=input for every bit
;==============================================================================
pio_init_all_inputs:
        ld      a, 0xCF
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_CTRL), a

        ld      a, 0xCF
        out     (PIO_B_CTRL), a
        ld      a, 0xFF
        out     (PIO_B_CTRL), a
        ret

;==============================================================================
; SIO A transmit helpers
;==============================================================================
; sio_a_putc
;   Input: A = byte to transmit.
;   Clobbers: A.
;   Behavior: poll RR0 bit 2 until transmit buffer is empty, then write data.
;==============================================================================
sio_a_putc:
        push    af
wait_tx_empty:
        in      a, (SIO_A_CTRL)         ; RR0 status because no other RR selected
        and     RR0_TX_EMPTY
        jr      z, wait_tx_empty
        pop     af
        out     (SIO_A_DATA), a
        ret

;------------------------------------------------------------------------------
; sio_a_puts
;   Input: HL = address of zero-terminated string.
;   Clobbers: A, HL.
;------------------------------------------------------------------------------
sio_a_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    sio_a_putc
        inc     hl
        jr      sio_a_puts

;------------------------------------------------------------------------------
; Optional receive/echo helper for the next test stage.
;   If a character is waiting on SIO A, echo it back.
;   Not called by main_loop yet; keep first test transmit-only.
;------------------------------------------------------------------------------
sio_a_echo_if_available:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        ret     z
        in      a, (SIO_A_DATA)
        call    sio_a_putc
        ret

;==============================================================================
; Delay
;==============================================================================
; A coarse software delay to separate repeated HELLO lines. This is not timing
; critical; it only makes terminal output easier to read.
;==============================================================================
delay_visible:
        ld      b, DELAY_OUTER
delay_outer:
        ld      de, 0xFFFF
delay_inner:
        dec     de
        ld      a, d
        or      e
        jr      nz, delay_inner
        djnz    delay_outer
        ret

;==============================================================================
; Strings
;==============================================================================
banner:
        defb    "Z80 SIO A POLLING TEST", 13, 10
        defb    "28800 8N1, COM_CLK=1.8432MHz, SIO x64", 13, 10
        defb    13, 10, 0

hello_msg:
        defb    "HELLO Z80 SIO", 13, 10, 0

; End of ROM image source
