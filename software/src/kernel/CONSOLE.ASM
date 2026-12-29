; Dual system console. SIO remains authoritative; the optional GPU mirrors a
; terminal with an 80x30 character shadow so line feed can scroll predictably.
; Input is multiplexed in keyboard_getc between SIO RX and PS/2.

GPU_CONSOLE_COLUMN:     defb 0
GPU_CONSOLE_ROW:        defb 0

console_putc:
        push    af
        push    bc
        push    de
        push    hl
        call    sio_putc
        ld      e, a
        ld      a, (GPU_AVAILABLE)
        or      a
        jr      z, console_putc_done
        ld      a, e
        call    gpu_console_putc
        jr      nc, console_putc_done
        call    gpu_console_disable
console_putc_done:
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

console_puts:
        ld      a, (hl)
        or      a
        ret     z
        call    console_putc
        inc     hl
        jr      console_puts

; Public clear affects both visible consoles. Serial ANSI is sent directly so
; its control bytes are not interpreted as VGA glyphs.
console_clear:
        push    bc
        push    de
        push    hl
        ld      hl, console_ansi_clear
        call    sio_puts
        ld      a, (GPU_AVAILABLE)
        or      a
        jr      z, console_clear_done
        call    gpu_console_init
        jr      nc, console_clear_done
        call    gpu_console_disable
console_clear_done:
        pop     hl
        pop     de
        pop     bc
        xor     a
        ret

gpu_console_disable:
        xor     a
        ld      (GPU_AVAILABLE), a
        ld      (GPU_CONSOLE_ESC), a
        ret

; Clear the FPGA's power-up diagnostic and initialize the terminal shadow.
gpu_console_init:
        ld      d, 0xFF                 ; white on black, normal
        ld      e, 0x00
        ld      c, GPU_ATTR_NORMAL
        call    gpu_set_style
        ret     c
        call    gpu_clear
        ret     c
        ld      hl, GPU_CONSOLE_BUFFER
        ld      (hl), ' '
        ld      de, GPU_CONSOLE_BUFFER + 1
        ld      bc, (GPU_COLUMNS * GPU_ROWS) - 1
        ldir
        xor     a
        ld      (GPU_CONSOLE_COLUMN), a
        ld      (GPU_CONSOLE_ROW), a
        ld      (GPU_CONSOLE_ESC), a
        ld      d, a
        ld      e, a
        jp      gpu_set_cursor

; A=console byte. Carry reports GPU protocol failure only.
gpu_console_putc:
        ld      e, a
        ld      a, (GPU_CONSOLE_ESC)
        or      a
        jr      z, gpu_console_normal
        cp      1
        jr      z, gpu_console_after_escape

        ; Minimal CSI support needed by Shell backspace: ESC [ D.
        xor     a
        ld      (GPU_CONSOLE_ESC), a
        ld      a, e
        cp      'D'
        jp      z, gpu_console_left
        or      a
        ret

gpu_console_after_escape:
        ld      a, e
        cp      '['
        jr      nz, gpu_console_escape_reset
        ld      a, 2
        ld      (GPU_CONSOLE_ESC), a
        xor     a
        ret
gpu_console_escape_reset:
        xor     a
        ld      (GPU_CONSOLE_ESC), a
        ret

gpu_console_normal:
        ld      a, e
        cp      27
        jr      z, gpu_console_escape_start
        cp      13
        jp      z, gpu_console_carriage_return
        cp      10
        jp      z, gpu_console_line_feed
        cp      8
        jp      z, gpu_console_left
        ; Pass only glyphs the font ROM carries: ASCII 20h-7Eh plus the CP437
        ; box/block bank B0h-DFh (the Shell's 0xDB block cursor lives there).
        ; Anything else is dropped WITHOUT touching either cursor, so a dropped
        ; byte must never be one the caller counted as printed.
        cp      0x20
        jr      c, gpu_console_ignore
        cp      0x7F
        jr      c, gpu_console_printable
        cp      0xB0
        jr      c, gpu_console_ignore
        cp      0xE0
        jr      c, gpu_console_printable
        jr      gpu_console_ignore
gpu_console_escape_start:
        ld      a, 1
        ld      (GPU_CONSOLE_ESC), a
gpu_console_ignore:
        xor     a
        ret

gpu_console_printable:
        ld      (GPU_ARG0), a
        call    gpu_console_cell_address
        ld      a, (GPU_ARG0)
        ld      (hl), a
        ld      e, a
        call    gpu_putc
        ret     c
        ld      a, (GPU_CONSOLE_COLUMN)
        inc     a
        cp      GPU_COLUMNS
        jr      c, gpu_console_store_column
        xor     a
        ld      (GPU_CONSOLE_COLUMN), a
        ld      a, (GPU_CONSOLE_ROW)
        inc     a
        cp      GPU_ROWS
        jp      nc, gpu_console_scroll
        ld      (GPU_CONSOLE_ROW), a
        xor     a
        ret
gpu_console_store_column:
        ld      (GPU_CONSOLE_COLUMN), a
        xor     a
        ret

gpu_console_carriage_return:
        xor     a
        ld      (GPU_CONSOLE_COLUMN), a
        ld      d, a
        ld      a, (GPU_CONSOLE_ROW)
        ld      e, a
        jp      gpu_set_cursor

gpu_console_line_feed:
        ld      a, (GPU_CONSOLE_ROW)
        inc     a
        cp      GPU_ROWS
        jp      nc, gpu_console_scroll
        ld      (GPU_CONSOLE_ROW), a
        ld      e, a
        ld      a, (GPU_CONSOLE_COLUMN)
        ld      d, a
        jp      gpu_set_cursor

gpu_console_left:
        ld      a, (GPU_CONSOLE_COLUMN)
        or      a
        jr      z, gpu_console_ignore
        dec     a
        ld      (GPU_CONSOLE_COLUMN), a
        ld      d, a
        ld      a, (GPU_CONSOLE_ROW)
        ld      e, a
        jp      gpu_set_cursor

; Move rows 1..29 over rows 0..28, blank row 29, then flush the whole shadow
; to the FPGA. The shadow is the back buffer: it is edited off-screen first and
; then streamed over the live screen IN PLACE -- no CMD_CLEAR, so the display
; never shows a blank frame and scroll flicker is gone. The FPGA cursor is
; homed explicitly because the stream relies on the hardware auto-advance
; (CMD_CLEAR used to home it implicitly). The FPGA has no VRAM read path, so
; the Kernel shadow is authoritative.
gpu_console_scroll:
        ld      hl, GPU_CONSOLE_BUFFER + GPU_COLUMNS
        ld      de, GPU_CONSOLE_BUFFER
        ld      bc, GPU_COLUMNS * (GPU_ROWS - 1)
        ldir
        ld      hl, GPU_CONSOLE_BUFFER + GPU_COLUMNS * (GPU_ROWS - 1)
        ld      (hl), ' '
        ld      de, GPU_CONSOLE_BUFFER + GPU_COLUMNS * (GPU_ROWS - 1) + 1
        ld      bc, GPU_COLUMNS - 1
        ldir
        ld      a, GPU_ROWS - 1
        ld      (GPU_CONSOLE_ROW), a

        ; Reassert console style in case a raw GPU ABI client changed it.
        ld      d, 0xFF
        ld      e, 0x00
        ld      c, GPU_ATTR_NORMAL
        call    gpu_set_style
        ret     c
        ld      d, 0
        ld      e, 0
        call    gpu_set_cursor
        ret     c
        ld      hl, GPU_CONSOLE_BUFFER
        ld      bc, GPU_COLUMNS * GPU_ROWS
        call    gpu_write
        ret     c
        ld      a, (GPU_CONSOLE_COLUMN)
        ld      d, a
        ld      a, (GPU_CONSOLE_ROW)
        ld      e, a
        jp      gpu_set_cursor

; Return HL=&shadow[row*80+column]. Clobbers DE and AF.
gpu_console_cell_address:
        ld      a, (GPU_CONSOLE_ROW)
        ld      l, a
        ld      h, 0
        add     hl, hl                  ; row*2
        add     hl, hl                  ; row*4
        add     hl, hl                  ; row*8
        add     hl, hl                  ; row*16
        ld      d, h
        ld      e, l
        add     hl, hl                  ; row*32
        add     hl, hl                  ; row*64
        add     hl, de                  ; row*80
        ld      a, (GPU_CONSOLE_COLUMN)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      de, GPU_CONSOLE_BUFFER
        add     hl, de
        ret

console_ansi_clear:
        defb    27, '[', '2', 'J', 27, '[', 'H', 0

; Initialized as part of OS.BIN and normalized to spaces by gpu_console_init.
; Keeping it below FAFFh preserves the frozen FB00h-FFFFh runtime region.
GPU_CONSOLE_BUFFER:
        defs    GPU_COLUMNS * GPU_ROWS, 0
