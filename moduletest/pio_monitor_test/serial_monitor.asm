;==============================================================================
; Z80 Serial Monitor - first usable version
;
; Hardware:
;   ROM 0000h-3FFFh, RAM 4000h-FFFFh
;   SIO A data/control: 00h/01h
;   PIO A data/control: 10h/11h
;   PIO B data/control: 12h/13h
;
; PIO address note:
;   This version assumes 74HCT138 A<-A4, B<-A3, C<-A2 and PIO /CE on Y1.
;   Because the 138 A input is the least-significant select bit, Y1 selects
;   ports 10h-13h.
;
; Terminal:
;   28800 baud, 8 data bits, no parity, 1 stop bit, no flow control.
;
; Commands, hex only:
;   H or ?          help
;   D AAAA [LL]    dump memory from address AAAA, length LL bytes
;                  default LL is 80h when omitted
;   M AAAA BB...   modify memory, writing one or more bytes
;   I PP           read I/O port PP
;   O PP BB        write BB to I/O port PP
;   P              read PIO ports A and B once
;
; Examples:
;   D 4000 40
;   M 8000 12 34 56
;   I 10
;   O 11 CF
;   P
;
; RAM use:
;   8000h-8040h line input buffer.
;==============================================================================

        org 0x0000

SIO_A_DATA      equ 0x00
SIO_A_CTRL      equ 0x01
PIO_A_DATA      equ 0x10
PIO_A_CTRL      equ 0x11
PIO_B_DATA      equ 0x12
PIO_B_CTRL      equ 0x13

STACK_TOP       equ 0xFFFE
LINE_BUF        equ 0x8000
LINE_MAX        equ 0x40

RR0_RX_AVAIL    equ 0x01
RR0_TX_EMPTY    equ 0x04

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

        call    sio_a_init_28800_8n1
        call    pio_init_all_inputs

        ld      hl, banner
        call    sio_a_puts
        call    print_help

main_loop:
        ld      hl, prompt
        call    sio_a_puts
        call    read_line

        ld      hl, LINE_BUF
        call    skip_spaces
        ld      a, (hl)
        or      a
        jr      z, main_loop
        call    to_upper
        inc     hl

        cp      'H'
        jp      z, cmd_help
        cp      '?'
        jp      z, cmd_help
        cp      'D'
        jp      z, cmd_dump
        cp      'M'
        jp      z, cmd_modify
        cp      'I'
        jp      z, cmd_in
        cp      'O'
        jp      z, cmd_out
        cp      'P'
        jp      z, cmd_pio

        ld      hl, err_text
        call    sio_a_puts
        jp      main_loop

;==============================================================================
; Commands
;==============================================================================
cmd_help:
        call    print_help
        jp      main_loop

cmd_dump:
        call    parse_hex16             ; DE = start address
        jp      c, bad_arg
        push    de
        call    skip_spaces
        ld      a, (hl)
        or      a
        jr      nz, dump_has_len
        pop     de
        ld      c, 0x80                 ; default length
        jr      dump_go
dump_has_len:
        call    parse_hex8              ; A = length
        jr      c, dump_bad_arg
        ld      c, a
        pop     de
dump_go:
        call    dump_memory
        jp      main_loop
dump_bad_arg:
        pop     de
        jp      bad_arg

cmd_modify:
        call    parse_hex16             ; DE = address
        jp      c, bad_arg
        push    de
        pop     ix
modify_loop:
        call    skip_spaces
        ld      a, (hl)
        or      a
        jr      z, modify_done
        call    parse_hex8
        jp      c, bad_arg
        ld      (ix+0), a
        inc     ix
        jr      modify_loop
modify_done:
        ld      hl, ok_text
        call    sio_a_puts
        jp      main_loop

cmd_in:
        call    parse_hex8
        jp      c, bad_arg
        ld      c, a
        in      a, (c)
        push    af
        ld      hl, value_text
        call    sio_a_puts
        pop     af
        call    sio_a_put_hex8
        call    sio_a_crlf
        jp      main_loop

cmd_out:
        call    parse_hex8
        jp      c, bad_arg
        push    af
        call    parse_hex8
        jr      c, out_bad_arg
        ld      d, a
        pop     af
        ld      c, a
        ld      a, d
        out     (c), a
        ld      hl, ok_text
        call    sio_a_puts
        jp      main_loop
out_bad_arg:
        pop     af
        jp      bad_arg

cmd_pio:
        ld      hl, pa_text
        call    sio_a_puts
        in      a, (PIO_A_DATA)
        call    sio_a_put_hex8
        ld      hl, pb_text
        call    sio_a_puts
        in      a, (PIO_B_DATA)
        call    sio_a_put_hex8
        call    sio_a_crlf
        jp      main_loop

bad_arg:
        ld      hl, bad_arg_text
        call    sio_a_puts
        jp      main_loop

print_help:
        ld      hl, help_text
        jp      sio_a_puts

;==============================================================================
; Memory dump
;   Input: DE = start address, C = byte count
;==============================================================================
dump_memory:
dump_line:
        ld      a, c
        or      a
        ret     z

        push    bc
        push    de
        ld      h, d
        ld      l, e
        call    sio_a_put_hex16
        ld      hl, colon_space
        call    sio_a_puts
        pop     de
        pop     bc

        ld      b, 16
dump_byte:
        ld      a, c
        or      a
        jr      z, dump_line_done
        ld      a, (de)
        call    sio_a_put_hex8
        ld      a, ' '
        call    sio_a_putc
        inc     de
        dec     c
        djnz    dump_byte
dump_line_done:
        call    sio_a_crlf
        jr      dump_line

;==============================================================================
; Line input
;==============================================================================
read_line:
        ld      hl, LINE_BUF
        ld      b, 0
read_loop:
        call    sio_a_getc
        cp      10
        jr      z, read_lf              ; LF-only terminals should also work
        cp      13
        jr      z, read_done
        cp      8
        jr      z, read_backspace
        cp      127
        jr      z, read_backspace

        ld      c, a
        ld      a, b
        cp      LINE_MAX - 1
        jr      nc, read_loop
        ld      a, c
        ld      (hl), a
        inc     hl
        inc     b
        call    sio_a_putc
        jr      read_loop

read_lf:
        ld      a, b
        or      a
        jr      z, read_loop            ; ignore the LF half of CR/LF on empty line
        jr      read_done

read_backspace:
        ld      a, b
        or      a
        jr      z, read_loop
        dec     hl
        dec     b
        ld      a, 8
        call    sio_a_putc
        ld      a, ' '
        call    sio_a_putc
        ld      a, 8
        call    sio_a_putc
        jr      read_loop

read_done:
        xor     a
        ld      (hl), a
        call    sio_a_crlf
        ret

;==============================================================================
; Hex parser
;==============================================================================
skip_spaces:
        ld      a, (hl)
        cp      ' '
        jr      z, skip_one
        cp      9
        ret     nz
skip_one:
        inc     hl
        jr      skip_spaces

parse_hex8:
        call    parse_hex16
        ret     c
        ld      a, d
        or      a
        jr      nz, parse_fail
        ld      a, e
        or      a
        ret

parse_hex16:
        call    skip_spaces
        ld      de, 0x0000
        ld      b, 0
parse_hex16_loop:
        ld      a, b
        cp      4
        jr      z, parse_hex16_done
        ld      a, (hl)
        call    to_upper
        call    hex_nibble
        jr      c, parse_hex16_done
        inc     hl
        inc     b
        ld      c, a

        sla     e
        rl      d
        sla     e
        rl      d
        sla     e
        rl      d
        sla     e
        rl      d
        ld      a, e
        or      c
        ld      e, a
        jr      parse_hex16_loop

parse_hex16_done:
        ld      a, b
        or      a
        jr      z, parse_fail
        or      a                       ; success: clear carry
        ret

parse_fail:
        scf
        ret

hex_nibble:
        cp      '0'
        jr      c, hex_bad
        cp      ':'
        jr      c, hex_num
        cp      'A'
        jr      c, hex_bad
        cp      'G'
        jr      nc, hex_bad
        sub     'A' - 10
        or      a
        ret
hex_num:
        sub     '0'
        or      a
        ret
hex_bad:
        scf
        ret

to_upper:
        cp      'a'
        ret     c
        cp      'z' + 1
        ret     nc
        sub     0x20
        ret

;==============================================================================
; SIO and PIO init
;==============================================================================
sio_a_init_28800_8n1:
        ld      a, 0x18
        out     (SIO_A_CTRL), a

        ld      a, 0x01
        out     (SIO_A_CTRL), a
        xor     a
        out     (SIO_A_CTRL), a

        ld      a, 0x04
        out     (SIO_A_CTRL), a
        ld      a, 0xC4
        out     (SIO_A_CTRL), a

        ld      a, 0x03
        out     (SIO_A_CTRL), a
        ld      a, 0xC1
        out     (SIO_A_CTRL), a

        ld      a, 0x05
        out     (SIO_A_CTRL), a
        ld      a, 0xEA
        out     (SIO_A_CTRL), a
        ret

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
; SIO helpers
;==============================================================================
sio_a_getc:
wait_rx_available:
        in      a, (SIO_A_CTRL)
        and     RR0_RX_AVAIL
        jr      z, wait_rx_available
        in      a, (SIO_A_DATA)
        ret

sio_a_putc:
        push    af
wait_tx_empty:
        in      a, (SIO_A_CTRL)
        and     RR0_TX_EMPTY
        jr      z, wait_tx_empty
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
        jr      c, put_hex_digit
        add     a, 0x37
        jp      sio_a_putc
put_hex_digit:
        add     a, 0x30
        jp      sio_a_putc

;==============================================================================
; Text
;==============================================================================
banner:
        defb    "Z80 SERIAL MONITOR", 13, 10
        defb    "SIO A 28800 8N1", 13, 10
        defb    13, 10, 0

help_text:
        defb    "Commands:", 13, 10
        defb    "  H or ?        Help", 13, 10
        defb    "  D AAAA [LL]   Dump memory", 13, 10
        defb    "  M AAAA BB...  Modify memory", 13, 10
        defb    "  I PP          Input from I/O port", 13, 10
        defb    "  O PP BB       Output to I/O port", 13, 10
        defb    "  P             Read PIO A/B at 10h/12h", 13, 10
        defb    13, 10, 0

prompt:
        defb    "> ", 0
err_text:
        defb    "ERR: unknown command", 13, 10, 0
bad_arg_text:
        defb    "ERR: bad hex argument", 13, 10, 0
ok_text:
        defb    "OK", 13, 10, 0
value_text:
        defb    "= ", 0
colon_space:
        defb    ": ", 0
pa_text:
        defb    "PA=", 0
pb_text:
        defb    " PB=", 0
