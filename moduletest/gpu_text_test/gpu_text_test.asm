; Standalone RAM test loaded as CF-root OS.BIN by the frozen Z8OS boot ROM.
; The payload starts at D000h, not at the reset address of the older ROM tests.
        include "hardware.inc"
        org     0x0000
        phase   KERNEL_BASE
        jp      start
        defs    KERNEL_SYSCALL_GATE - $, 0
        ret                             ; harmless unused RST 08h target at D008h

start:
        di
        ld      sp, APP_STACK_TOP       ; grows below D000h, outside the payload
        call    sio_a_init
        ld      hl, banner
        call    sio_puts

        ld      a, 1
        ld      (test_stage), a
        call    gpu_init
        jp      c, fatal_stop
        call    check_idle_registers
        ld      hl, pass_init
        call    sio_puts

        ; Pending is independent of Ready. Intentionally stop after an opcode,
        ; then prove CANCEL recovers without needing a hardware reset.
        ld      a, 2
        ld      (test_stage), a
        ld      a, GPU_CMD_CURSOR
        ld      (gpu_expected_command), a
        call    gpu_begin
        jp      c, fatal_stop
        call    gpu_wait_pending
        jp      c, fatal_stop
        call    gpu_read_status
        cp      0x85
        jp      nz, readback_failed
        in      a, (GPU_PENDING)
        cp      GPU_CMD_CURSOR
        jp      nz, readback_failed
        call    gpu_cancel
        jp      c, fatal_stop
        call    check_idle_registers
        ld      hl, pass_cancel
        call    sio_puts

        ld      a, 3
        ld      (test_stage), a
        ld      a, 0xFF
        call    gpu_set_foreground
        jp      c, fatal_stop
        xor     a
        call    gpu_set_background
        jp      c, fatal_stop
        xor     a
        call    gpu_set_attributes
        jp      c, fatal_stop
        call    gpu_clear
        jp      c, fatal_stop
        ld      de, 0x0000
        call    check_cursor
        ld      hl, pass_clear
        call    sio_puts

        ld      a, 4
        ld      (test_stage), a
        ld      de, 0xFFFF
        call    gpu_set_cursor
        jp      c, fatal_stop
        ld      d, GPU_COLUMNS - 1
        ld      e, GPU_ROWS - 1
        call    check_cursor
        ld      hl, pass_clamp
        call    sio_puts

        ld      a, 5
        ld      (test_stage), a
        ld      a, '#'
        call    gpu_putc                 ; (79,29) -> (0,0)
        jp      c, fatal_stop
        ld      de, 0x0000
        call    check_cursor
        ld      a, 'A'
        call    gpu_command_char         ; (0,0) -> (1,0)
        jp      c, fatal_stop
        ld      de, 0x0100
        call    check_cursor
        ld      hl, pass_char
        call    sio_puts

        ld      a, 6
        ld      (test_stage), a
        ld      hl, string_abc
        ld      b, 0
        call    gpu_write_string
        jp      c, fatal_stop
        call    check_cursor             ; zero length must not move (1,0)
        call    check_idle_registers
        ld      b, 3
        call    gpu_write_string
        jp      c, fatal_stop
        ld      de, 0x0400
        call    check_cursor
        ld      hl, long_string
        ld      b, 255
        call    gpu_write_string
        jp      c, fatal_stop
        ld      de, 0x1303               ; 4 + 255 = 3 * 80 + 19
        call    check_cursor
        call    check_idle_registers
        ld      hl, pass_string
        call    sio_puts

        ld      a, 7
        ld      (test_stage), a
        ld      hl, long_string
        ld      bc, 0
        call    gpu_write
        jp      c, fatal_stop
        call    check_cursor
        ld      bc, 256
        call    gpu_write
        jp      c, fatal_stop
        ld      de, 0x2306               ; 259 + 256 = 6 * 80 + 35
        call    check_cursor
        ld      hl, pass_buffer
        call    sio_puts

        ld      a, 8
        ld      (test_stage), a
        call    show_test_screen
        call    check_idle_registers
        ld      hl, pass_screen
        call    sio_puts
        ld      hl, pass_all
        call    sio_puts
test_done:
        jp      test_done               ; retain VGA image until system reset

; D=expected column, E=expected row. Also retain useful failure diagnostics.
check_cursor:
        ld      a, d
        ld      (expected_column), a
        ld      a, e
        ld      (expected_row), a
        in      a, (GPU_COLUMN)
        cp      d
        jp      nz, readback_failed
        in      a, (GPU_ROW)
        cp      e
        jp      nz, readback_failed
        ret

check_idle_registers:
        call    gpu_wait_idle
        jp      c, fatal_stop
        in      a, (GPU_PENDING)
        or      a
        jp      nz, readback_failed
        ret

; Draw 30 complete rows (2400 direct writes), then overlay labels and colors.
; This tests back-to-back output without a status read after every glyph.
show_test_screen:
        call    gpu_clear
        jp      c, fatal_stop
        ld      a, 0x92
        call    gpu_set_foreground
        jp      c, fatal_stop
        ld      hl, grid_row
        ld      bc, GPU_COLUMNS
        ld      de, 0
screen_grid_loop:
        call    gpu_write
        jp      c, fatal_stop
        inc     e
        ld      a, e
        cp      GPU_ROWS
        jr      z, screen_grid_done
        call    check_cursor
        jr      screen_grid_loop
screen_grid_done:
        ld      de, 0
        call    check_cursor

        ld      de, 0x0201
        ld      a, 0x1F
        ld      c, GPU_ATTR_BOLD
        ld      hl, title_text
        call    draw_text
        ld      de, 0x0203
        ld      a, 0xFF
        ld      c, GPU_ATTR_NORMAL
        ld      hl, geometry_text
        call    draw_text
        ld      de, 0x0204
        ld      hl, ports_text
        ld      a, 0xFF
        call    draw_text
        ld      de, 0x0206
        ld      hl, colors_text
        ld      a, 0xFC
        call    draw_text

        ld      hl, color_table
        ld      de, 0x0408
        ld      b, 8
screen_color_loop:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      c, GPU_ATTR_NORMAL
        bit     0, e
        jr      z, screen_color_attr
        inc     c
screen_color_attr:
        call    draw_text
        pop     hl
screen_next_color:
        ld      a, (hl)
        inc     hl
        or      a
        jr      nz, screen_next_color
        inc     e
        djnz    screen_color_loop

        ld      de, 0x0212
        ld      a, 0xFF
        ld      c, GPU_ATTR_NORMAL
        ld      hl, normal_text
        call    draw_text
        ld      de, 0x0213
        ld      a, 0xFF
        ld      c, GPU_ATTR_BOLD
        ld      hl, bold_text
        call    draw_text

        ld      a, 0x03
        call    gpu_set_background
        jp      c, fatal_stop
        ld      de, 0x0216
        ld      a, 0xFF
        ld      hl, background_text
        call    draw_text
        xor     a
        call    gpu_set_background
        jp      c, fatal_stop
        ld      de, 0x0219
        ld      a, 0xFC
        ld      c, GPU_ATTR_NORMAL
        ld      hl, boundary_text
        call    draw_text
        ld      de, 0x021B
        ld      a, 0x1C
        ld      c, GPU_ATTR_BOLD
        ld      hl, result_text
        call    draw_text

        ; Mark bottom corners. The final byte at (79,29) must wrap to (0,0).
        ld      a, 0xFF
        call    gpu_set_foreground
        jp      c, fatal_stop
        ld      de, 0x001D
        call    gpu_set_cursor
        jp      c, fatal_stop
        ld      a, '@'
        call    gpu_putc
        jp      c, fatal_stop
        ld      de, 0x4F1D
        call    gpu_set_cursor
        jp      c, fatal_stop
        ld      a, '#'
        call    gpu_putc
        jp      c, fatal_stop
        ld      de, 0
        jp      check_cursor

; HL=text, D=column, E=row, A=foreground, C=attribute. Preserve BC/DE/HL.
draw_text:
        push    af
        call    gpu_set_cursor
        jp      c, fatal_stop
        pop     af
        call    gpu_set_foreground
        jp      c, fatal_stop
        ld      a, c
        call    gpu_set_attributes
        jp      c, fatal_stop
        call    gpu_puts
        jp      c, fatal_stop
        ret

readback_failed:
        ld      a, GPU_ERR_READBACK
        ld      (gpu_last_error), a
fatal_stop:
        ld      hl, fail_text
        call    sio_puts
        ld      a, (test_stage)
        call    sio_hex8
        ld      hl, error_text
        call    sio_puts
        ld      a, (gpu_last_error)
        call    sio_hex8
        ld      hl, status_text
        call    sio_puts
        ld      a, (gpu_last_status)
        call    sio_hex8
        ld      hl, pending_text
        call    sio_puts
        in      a, (GPU_PENDING)
        call    sio_hex8
        ld      hl, cursor_text
        call    sio_puts
        in      a, (GPU_COLUMN)
        call    sio_hex8
        ld      a, ','
        call    sio_putc
        in      a, (GPU_ROW)
        call    sio_hex8
        ld      hl, expected_text
        call    sio_puts
        ld      a, (expected_column)
        call    sio_hex8
        ld      a, ','
        call    sio_putc
        ld      a, (expected_row)
        call    sio_hex8
        call    sio_crlf
test_failed:
        jp      test_failed

        include "gpu.inc"
        include "serial.inc"

test_stage:       defb 0
expected_column:  defb 0
expected_row:     defb 0

banner:         defm 13,10,"[Z80 GPU TEXT TEST @ D000]",13,10
                defm "CF OS.BIN / 80x30 / ports 40-43 / polling",13,10,0
pass_init:      defm "01 PASS: signature, ready, idle command",13,10,0
pass_cancel:    defm "02 PASS: pending status 85 -> CANCEL -> 81",13,10,0
pass_clear:     defm "03 PASS: colors/attributes, clear, cursor 00,00",13,10,0
pass_clamp:     defm "04 PASS: cursor FF,FF clamps to 4F,1D",13,10,0
pass_char:      defm "05 PASS: direct/command character, bottom wrap",13,10,0
pass_string:    defm "06 PASS: command strings length 0,3,255",13,10,0
pass_buffer:    defm "07 PASS: direct buffers length 0,256",13,10,0
pass_screen:    defm "08 PASS: 2400-cell stream, demo, final cursor 00,00",13,10,0
pass_all:       defm "GPU BUS TEST PASS - STATUS=81 CMD=00 CURSOR=00,00",13,10
                defm "Check VGA colors, normal/bold, blue background and borders.",13,10
                defm "Reset to repeat. Restore the original CF OS.BIN to boot the OS.",13,10,0
fail_text:      defm "GPU FAIL stage=",0
error_text:     defm " error=",0
status_text:    defm " status=",0
pending_text:   defm " pending=",0
cursor_text:    defm " cursor=",0
expected_text:  defm " last_expected=",0

string_abc:     defm "ABC"
long_string:    defs 256, 'X'
grid_row:       defm "|"
                defs GPU_COLUMNS - 2, '.'
                defm "|"
title_text:     defm "Z80 -> FPGA TEXT VRAM OK",0
geometry_text:  defm "640x480  80 columns x 30 rows  Terminus 8x16",0
ports_text:     defm "40 CMD/STATUS  41 DATA  42 CHAR/COL  43 ROW",0
colors_text:    defm "RGB332 foreground colors / alternating NORMAL and BOLD",0
color_table:
                defb 0xFF
                defm "WHITE    FF   RGB332 BUS WRITE TEST",0
                defb 0xE0
                defm "RED      E0   RGB332 BUS WRITE TEST",0
                defb 0x1C
                defm "GREEN    1C   RGB332 BUS WRITE TEST",0
                defb 0xFC
                defm "YELLOW   FC   RGB332 BUS WRITE TEST",0
                defb 0x03
                defm "BLUE     03   RGB332 BUS WRITE TEST",0
                defb 0xE3
                defm "MAGENTA  E3   RGB332 BUS WRITE TEST",0
                defb 0x1F
                defm "CYAN     1F   RGB332 BUS WRITE TEST",0
                defb 0x92
                defm "GRAY     92   RGB332 BUS WRITE TEST",0
normal_text:    defm "NORMAL  ABCDEFGHIJKLMNOPQRSTUVWXYZ  0123456789  #@MWil",0
bold_text:      defm "BOLD    ABCDEFGHIJKLMNOPQRSTUVWXYZ  0123456789  #@MWil",0
background_text: defm " WHITE ON BLUE / BOLD / PER-CELL BACKGROUND ",0
boundary_text:  defm "Bottom row 29: @ at column 0, # at column 79; wrap to 0,0",0
result_text:    defm "BUS TEST PASS - verify VGA appearance; reset to repeat",0
payload_end:
        assert  payload_end <= KERNEL_IMAGE_LIMIT
        dephase
