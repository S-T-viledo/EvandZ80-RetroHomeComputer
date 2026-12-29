; PS/2 Set-2 receive path. The CH2 ISR only samples PA0 into a raw ring; frame
; assembly, parity, prefixes, and scan-to-ASCII conversion stay in main context.

PS2_RAW_BUFFER          equ 0xFD00     ; aligned 256-byte producer ring
PS2_STATE               equ 0xFF10
PS2_SHIFT_BYTE          equ 0xFF11
PS2_PARITY              equ 0xFF12
PS2_RAW_TAIL            equ 0xFF13
PS2_RAW_HEAD            equ 0xFF14
PS2_BREAK_PREFIX        equ 0xFF15
PS2_EXT_PREFIX          equ 0xFF16
PS2_LAST_TICK           equ 0xFF17
PS2_ERRORS              equ 0xFF18     ; 16-bit
PS2_SHIFT_DOWN          equ 0xFF1A     ; bit0=left, bit1=right
PS2_CAPS_LOCK           equ 0xFF1B
PS2_SHIFT_TAP           equ 0xFF1C     ; 1 = Shift pressed, no key used yet (tap => toggle IME)
WARM_PENDING           equ 0xFF05
WARM_EXT               equ 0xFF06
WARM_BREAK             equ 0xFF07
WARM_MOD               equ 0xFF08     ; LCtrl,RCtrl,LAlt,RAlt in bits 0..3
WARM_LAST_TICK         equ 0xFF09
WARM_PAUSE             equ 0xFF0A
WARM_HEAD              equ 0xFF0B
WARM_TAIL              equ 0xFF0C
WARM_OVERRUN           equ 0xFF0D

keyboard_init:
        xor     a
        ld      (PS2_STATE), a
        ld      (PS2_SHIFT_BYTE), a
        ld      (PS2_PARITY), a
        ld      (PS2_RAW_TAIL), a
        ld      (PS2_RAW_HEAD), a
        ld      (PS2_BREAK_PREFIX), a
        ld      (PS2_EXT_PREFIX), a
        ld      (PS2_LAST_TICK), a
        ld      (PS2_ERRORS + 0), a
        ld      (PS2_ERRORS + 1), a
        ld      (PS2_SHIFT_DOWN), a
        ld      (PS2_CAPS_LOCK), a
        ld      (PS2_SHIFT_TAP), a
        ld      (WARM_PENDING), a
        ld      (WARM_EXT), a
        ld      (WARM_BREAK), a
        ld      (WARM_MOD), a
        ld      (WARM_LAST_TICK), a
        ld      (WARM_PAUSE), a
        ld      (WARM_HEAD), a
        ld      (WARM_TAIL), a
        ld      (WARM_OVERRUN), a

        ; HL' is exclusively owned by the CH2 ISR: H'=FDh and L'=head.
        exx
        ld      hl, PS2_RAW_BUFFER
        ld      bc, 0                  ; B'=frame state, C'=scan byte
        ld      de, 0                  ; D'=parity, E'=sampled bit
        exx

        ; PA0/PA1 inputs; PA2/PA3 outputs high release the open-drain drivers.
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ld      a, 0xCF
        out     (PIO_A_CTRL), a
        ld      a, 0xF3
        out     (PIO_A_CTRL), a
        ld      a, 0x07
        out     (PIO_A_CTRL), a
        ld      a, 0xFF
        out     (PIO_A_DATA), a
        ret

; Blocking keyboard character input. Carry is clear and A is ASCII on return.
keyboard_getc:
keyboard_getc_loop:
        call    ps2_raw_dequeue
        jr      c, keyboard_getc_idle
        call    ps2_process_bit
        jr      nc, keyboard_getc_loop
        call    ps2_translate_scan
        jr      nc, keyboard_getc_loop
        or      a                       ; character return uses carry clear
        ret
keyboard_getc_idle:
        call    ps2_check_timeout
        ; Serial and PS/2 are peer console inputs. Prefer already queued PS/2
        ; bits above, then consume SIO A when available before sleeping.
        in      a, (SIO_A_CTRL)
        and     SIO_RR0_RX_AVAIL
        jr      z, keyboard_getc_sleep
        in      a, (SIO_A_DATA)
        cp      10                      ; accept LF-only terminal Enter
        jr      nz, keyboard_getc_serial_ready
        ld      a, 13
keyboard_getc_serial_ready:
        or      a
        ret
keyboard_getc_sleep:
        halt
        jr      keyboard_getc_loop

; Discard all pending console input: drain the SIO receive FIFO, drop any
; buffered PS/2 raw bits, and reset partial-frame state. SYS_APP_EXEC calls
; this before entering an application so a stale byte left by the Shell
; command line (for example the LF that a terminal sends after the CR that
; readline consumed) can never be swallowed as the application's first key.
keyboard_flush:
        ld      a, (PS2_RAW_HEAD)
        ld      (PS2_RAW_TAIL), a
        xor     a
        ld      (PS2_STATE), a
        ld      (PS2_BREAK_PREFIX), a
        ld      (PS2_EXT_PREFIX), a
        ld      b, 64                   ; the SIO FIFO is 4 deep; 64 is generous
keyboard_flush_sio:
        in      a, (SIO_A_CTRL)
        and     SIO_RR0_RX_AVAIL
        jr      z, keyboard_flush_done
        in      a, (SIO_A_DATA)
        djnz    keyboard_flush_sio
keyboard_flush_done:
        ret

; Non-blocking console poll for applications (SYS_CONSOLE_POLL). Returns
; A=1 with L=key byte when input is ready, A=0 with L=0 and carry clear when
; both queues are empty. Same multiplexing and normalization as keyboard_getc
; minus the HALT wait. A stale partial PS/2 frame older than 30 ms is
; discarded here just as in the blocking path, so a glitched frame can never
; wedge the state machine while a game is polling.
keyboard_poll:
keyboard_poll_loop:
        call    ps2_raw_dequeue
        jr      c, keyboard_poll_idle
        call    ps2_process_bit
        jr      nc, keyboard_poll_loop
        call    ps2_translate_scan
        jr      nc, keyboard_poll_loop
        ld      l, a
        ld      h, 0
        ld      a, 1
        or      a
        ret
keyboard_poll_idle:
        call    ps2_check_timeout
        in      a, (SIO_A_CTRL)
        and     SIO_RR0_RX_AVAIL
        jr      z, keyboard_poll_empty
        in      a, (SIO_A_DATA)
        cp      10
        jr      nz, keyboard_poll_serial_ready
        ld      a, 13
keyboard_poll_serial_ready:
        ld      l, a
        ld      h, 0
        ld      a, 1
        or      a
        ret
keyboard_poll_empty:
        ld      l, 0
        ld      h, 0
        xor     a
        ret

ps2_raw_dequeue:
        ld      a, (PS2_RAW_HEAD)
        ld      c, a
        ld      a, (PS2_RAW_TAIL)
        cp      c
        jr      z, ps2_raw_empty
        ld      l, a
        ld      h, PS2_RAW_BUFFER / 256
        ld      b, (hl)
        inc     a
        ld      (PS2_RAW_TAIL), a
        ld      a, b
        or      a
        ret
ps2_raw_empty:
        scf
        ret

ps2_process_bit:
        and     0x01
        ld      c, a
        ld      a, (TICK_COUNT)
        ld      (PS2_LAST_TICK), a
        ld      a, (PS2_STATE)
        or      a
        jr      z, ps2_process_start
        cp      9
        jr      c, ps2_process_data
        jr      z, ps2_process_parity
        jr      ps2_process_stop

ps2_process_start:
        ld      a, c
        or      a
        ret     nz
        xor     a
        ld      (PS2_SHIFT_BYTE), a
        ld      (PS2_PARITY), a
        inc     a
        ld      (PS2_STATE), a
        or      a
        ret

ps2_process_data:
        ld      a, c
        or      a
        jr      z, ps2_process_zero
        scf
        jr      ps2_process_rotate
ps2_process_zero:
        or      a
ps2_process_rotate:
        ld      a, (PS2_SHIFT_BYTE)
        rra
        ld      (PS2_SHIFT_BYTE), a
        ld      a, (PS2_PARITY)
        xor     c
        ld      (PS2_PARITY), a
        ld      a, (PS2_STATE)
        inc     a
        ld      (PS2_STATE), a
        or      a
        ret

ps2_process_parity:
        ld      a, (PS2_PARITY)
        xor     c
        ld      (PS2_PARITY), a
        ld      a, 10
        ld      (PS2_STATE), a
        or      a
        ret

ps2_process_stop:
        xor     a
        ld      (PS2_STATE), a
        ld      a, c
        cp      1
        jr      nz, ps2_process_error
        ld      a, (PS2_PARITY)
        cp      1
        jr      nz, ps2_process_error
        ld      a, (PS2_SHIFT_BYTE)
        scf
        ret
ps2_process_error:
        call    ps2_increment_error
        or      a
        ret

; A partial frame older than 30 ms is discarded. Tick subtraction wraps safely.
ps2_check_timeout:
        ld      a, (PS2_STATE)
        or      a
        ret     z
        ld      a, (PS2_LAST_TICK)
        ld      b, a
        ld      a, (TICK_COUNT)
        sub     b
        cp      3
        ret     c
        xor     a
        ld      (PS2_STATE), a
        call    ps2_increment_error
        ret

ps2_increment_error:
        ld      hl, (PS2_ERRORS)
        inc     hl
        ld      (PS2_ERRORS), hl
        ret

; Carry set with ASCII in A; carry clear for prefixes/releases/unsupported keys.
ps2_translate_scan:
        ld      b, a
        cp      0xF0
        jp      z, ps2_set_break
        cp      0xE0
        jp      z, ps2_set_extended

        ld      a, (PS2_BREAK_PREFIX)
        or      a
        jr      z, ps2_translate_make
        xor     a
        ld      (PS2_BREAK_PREFIX), a
        ld      (PS2_EXT_PREFIX), a
        ld      a, b
        cp      0x12
        jp      z, ps2_clear_shift
        cp      0x59
        jp      z, ps2_clear_shift
        or      a
        ret

ps2_translate_make:
        ld      a, (PS2_EXT_PREFIX)
        or      a
        jr      z, ps2_translate_plain
        ; Extended make codes. Navigation arrows are translated to private-use
        ; control codes so text applications can read them; the Shell drops
        ; bytes below 20h, so command input behavior is unchanged.
        ; EDIT navigation uses 15h-19h; existing arrow codes stay stable.
        xor     a
        ld      (PS2_EXT_PREFIX), a
        ld      a, b
        cp      0x75                    ; Up
        jr      z, ps2_arrow_up
        cp      0x72                    ; Down
        jr      z, ps2_arrow_down
        cp      0x74                    ; Right
        jr      z, ps2_arrow_right
        cp      0x6B                    ; Left
        jr      z, ps2_arrow_left
        cp      0x6C                    ; Home
        jr      z, ps2_home
        cp      0x69                    ; End
        jr      z, ps2_end
        cp      0x7D                    ; Page Up
        jr      z, ps2_page_up
        cp      0x7A                    ; Page Down
        jr      z, ps2_page_down
        cp      0x71                    ; Delete
        jr      z, ps2_delete
        or      a
        ret
ps2_arrow_up:
        ld      a, 0x11
        scf
        ret
ps2_arrow_down:
        ld      a, 0x12
        scf
        ret
ps2_arrow_right:
        ld      a, 0x13
        scf
        ret
ps2_arrow_left:
        ld      a, 0x14
        scf
        ret
ps2_home:
        ld      a, 0x15
        scf
        ret
ps2_end:
        ld      a, 0x16
        scf
        ret
ps2_page_up:
        ld      a, 0x17
        scf
        ret
ps2_page_down:
        ld      a, 0x18
        scf
        ret
ps2_delete:
        ld      a, 0x19
        scf
        ret
ps2_translate_plain:
        ld      a, b
        cp      0x12
        jr      z, ps2_set_shift
        cp      0x59
        jr      z, ps2_set_shift
        cp      0x58
        jp      z, ps2_toggle_caps
        ld      hl, ps2_ascii_table
ps2_ascii_lookup:
        ld      a, (hl)
        or      a
        ret     z
        cp      b
        jr      z, ps2_ascii_found
        inc     hl
        inc     hl
        inc     hl
        jr      ps2_ascii_lookup
ps2_ascii_found:
        xor     a
        ld      (PS2_SHIFT_TAP), a     ; a real key was pressed: Shift was used, not a tap
        inc     hl
        ld      c, (hl)                 ; unshifted character
        inc     hl                      ; shifted character
        ld      a, c
        cp      'a'
        jr      c, ps2_ascii_nonletter
        cp      'z' + 1
        jr      nc, ps2_ascii_nonletter
        ld      a, (PS2_SHIFT_DOWN)
        or      a
        jr      z, ps2_ascii_shift_boolean_ready
        ld      a, 1                   ; either (or both) Shift keys = true
ps2_ascii_shift_boolean_ready:
        ld      d, a
        ld      a, (PS2_CAPS_LOCK)
        xor     d                       ; Shift XOR Caps selects uppercase
        jr      z, ps2_ascii_normal
        ld      a, c
        sub     'a' - 'A'
        scf
        ret
ps2_ascii_nonletter:
        ld      a, (PS2_SHIFT_DOWN)
        or      a
        jr      z, ps2_ascii_normal
        ld      a, (hl)
        scf
        ret
ps2_ascii_normal:
        ld      a, c
        scf
        ret

ps2_set_break:
        ld      a, 1
        ld      (PS2_BREAK_PREFIX), a
        or      a
        ret
ps2_set_extended:
        ld      a, 1
        ld      (PS2_EXT_PREFIX), a
        or      a
        ret
ps2_set_shift:
        ld      a, b
        cp      0x12
        ld      a, (PS2_SHIFT_DOWN)
        jr      nz, ps2_set_right_shift
        or      0x01
        jr      ps2_store_shift
ps2_set_right_shift:
        or      0x02
ps2_store_shift:
        ld      (PS2_SHIFT_DOWN), a
        ld      a, 1
        ld      (PS2_SHIFT_TAP), a     ; arm shift-tap: release with no key => toggle
        xor     a
        ret
ps2_clear_shift:
        ld      a, b
        cp      0x12
        ld      a, (PS2_SHIFT_DOWN)
        jr      nz, ps2_clear_right_shift
        and     0xFE
        jr      ps2_clear_store
ps2_clear_right_shift:
        and     0xFD
ps2_clear_store:
        ld      (PS2_SHIFT_DOWN), a
        or      a
        jr      nz, ps2_clear_none     ; the other Shift is still held: no toggle
        ld      a, (PS2_SHIFT_TAP)
        or      a
        jr      z, ps2_clear_none
        xor     a
        ld      (PS2_SHIFT_TAP), a
        ld      a, 0x1A                ; dedicated IME CN/EN toggle code for apps
        scf
        ret
ps2_clear_none:
        xor     a
        ld      (PS2_SHIFT_TAP), a
        or      a
        ret
ps2_toggle_caps:
        ld      a, (PS2_CAPS_LOCK)
        xor     1
        ld      (PS2_CAPS_LOCK), a
        or      a
        ret

; Set-2 triples: make code, unshifted ASCII, shifted ASCII.
ps2_ascii_table:
        defb 0x1C, 'a', 'A', 0x32, 'b', 'B', 0x21, 'c', 'C'
        defb 0x23, 'd', 'D', 0x24, 'e', 'E', 0x2B, 'f', 'F'
        defb 0x34, 'g', 'G', 0x33, 'h', 'H', 0x43, 'i', 'I'
        defb 0x3B, 'j', 'J', 0x42, 'k', 'K', 0x4B, 'l', 'L'
        defb 0x3A, 'm', 'M', 0x31, 'n', 'N', 0x44, 'o', 'O'
        defb 0x4D, 'p', 'P', 0x15, 'q', 'Q', 0x2D, 'r', 'R'
        defb 0x1B, 's', 'S', 0x2C, 't', 'T', 0x3C, 'u', 'U'
        defb 0x2A, 'v', 'V', 0x1D, 'w', 'W', 0x22, 'x', 'X'
        defb 0x35, 'y', 'Y', 0x1A, 'z', 'Z'
        defb 0x16, '1', '!', 0x1E, '2', '@', 0x26, '3', '#'
        defb 0x25, '4', '$', 0x2E, '5', '%', 0x36, '6', '^'
        defb 0x3D, '7', '&', 0x3E, '8', '*', 0x46, '9', '('
        defb 0x45, '0', ')'
        defb 0x29, ' ', ' ', 0x5A, 13, 13, 0x66, 8, 8
        defb 0x4E, '-', '_', 0x55, '=', '+', 0x41, ',', '<'
        defb 0x49, '.', '>', 0x4A, '/', '?', 0x4C, ';', ':'
        defb 0x52, 0x27, 0x22, 0x5D, 0x5C, '|'
        defb 0x76, 27, 27, 0x0D, 9, 9 ; Escape, Tab
        defb 0x04, 0x1C, 0x1C, 0x0C, 0x1D, 0x1D ; F3 Open, F4 New
        defb 0x06, 0x1E, 0x1E, 0x03, 0x1F, 0x1F ; F2 Save, F5 Save As
        defb 0x54, '[', '{', 0x5B, ']', '}', 0x0E, '`', '~'
        ; Keypad navigation without E0 (Num Lock off on Set-2 keyboards).
        ; Keep the same application codes as the dedicated navigation block.
        defb 0x75, 0x11, 0x11, 0x72, 0x12, 0x12
        defb 0x74, 0x13, 0x13, 0x6B, 0x14, 0x14
        defb 0x6C, 0x15, 0x15, 0x69, 0x16, 0x16
        defb 0x7D, 0x17, 0x17, 0x7A, 0x18, 0x18
        defb 0x71, 0x19, 0x19
        defb 0

; Timing-critical CH2 ISR: 73 T-states plus IM2 acknowledge on the tested path.
ps2_raw_bit_isr:
        ex      af, af'
        in      a, (PIO_A_DATA)
        exx
        ld      (hl), a
        and     1
        ld      e, a
        inc     l
        ld      a, l
        ld      (PS2_RAW_HEAD), a
        ; Independent emergency decoder: never consumes the main raw ring.
        ; Application code may loop forever without polling keyboard input.
        call    warm_process_bit
        exx
        ex      af, af'
        ei
        reti

; Alternate AF/BC/DE/HL are owned by this ISR. No application registers are
; touched; no filesystem work is performed here. CH0 performs the reset.
warm_process_bit:
        ld      a, (TICK_COUNT)
        ld      (WARM_LAST_TICK), a
        ld      a, b
        or      a
        jr      z, warm_start
        cp      9
        jr      c, warm_data
        jr      z, warm_parity
        ld      b, 0
        ld      a, e
        cp      1
        jr      nz, warm_bad_frame
        ld      a, d
        cp      1
        jr      nz, warm_bad_frame
        jp      warm_enqueue
warm_start:
        ld      a, e
        or      a
        ret     nz
        ld      b, 1
        ld      c, 0
        ld      d, 0
        ret
warm_data:
        ld      a, e
        rra
        rr      c
        ld      a, d
        xor     e
        ld      d, a
        inc     b
        ret
warm_parity:
        ld      a, d
        xor     e
        ld      d, a
        inc     b
        ret
warm_bad_frame:
        xor     a
        ld      (WARM_EXT), a
        ld      (WARM_BREAK), a
        ld      (WARM_MOD), a
        ret
warm_scan:
        ld      c, a
        ld      a, (WARM_PAUSE)
        or      a
        jr      z, warm_scan_prefix
        dec     a
        ld      (WARM_PAUSE), a
        ret
warm_scan_prefix:
        ld      a, c
        cp      0xE1
        jr      z, warm_pause_prefix
        cp      0xE0
        jr      z, warm_extended
        cp      0xF0
        jr      z, warm_release
        cp      0x14
        jr      z, warm_ctrl
        cp      0x11
        jr      z, warm_alt
        cp      0x71
        jr      nz, warm_clear_prefix
        ld      a, (WARM_BREAK)
        or      a
        jr      nz, warm_clear_prefix
        ld      a, (WARM_EXT)
        or      a
        jr      z, warm_clear_prefix
        ld      a, (WARM_MOD)
        and     3
        jr      z, warm_clear_prefix
        ld      a, (WARM_MOD)
        and     12
        jr      z, warm_clear_prefix
        ld      a, 1
        ld      (WARM_PENDING), a
warm_clear_prefix:
        xor     a
        ld      (WARM_EXT), a
        ld      (WARM_BREAK), a
        ret
warm_extended:
        ld      a, 1
        ld      (WARM_EXT), a
        ret
warm_release:
        ld      a, 1
        ld      (WARM_BREAK), a
        ret
warm_pause_prefix:
        ld      a, 7                    ; swallow the remainder of Pause's E1 sequence
        ld      (WARM_PAUSE), a
        jr      warm_clear_prefix
warm_ctrl:
        ld      d, 1
        jr      warm_modifier
warm_alt:
        ld      d, 4
warm_modifier:
        ld      a, (WARM_EXT)
        or      a
        jr      z, warm_modifier_side
        sla     d
warm_modifier_side:
        ld      a, (WARM_BREAK)
        or      a
        ld      a, (WARM_MOD)
        jr      z, warm_modifier_make
        ld      c, a
        ld      a, d
        cpl
        and     c
        jr      warm_modifier_store
warm_modifier_make:
        or      d
warm_modifier_store:
        ld      (WARM_MOD), a
        jr      warm_clear_prefix

warm_enqueue:
        push    hl
        ld      a, (WARM_HEAD)
        ld      e, a
        inc     a
        and     31
        ld      d, a
        ld      a, (WARM_TAIL)
        cp      d
        jr      z, warm_queue_full
        ld      a, d
        ld      d, 0
        ld      hl, warm_scan_ring
        add     hl, de
        ld      (hl), c
        ld      (WARM_HEAD), a
        pop     hl
        ret
warm_queue_full:
        ld      a, 1
        ld      (WARM_OVERRUN), a
        pop     hl
        ret
warm_scan_ring:
        defs    32, 0

; Tick ISR calls this once per 5 ms, bounded to one scan byte. A separate
; scan queue keeps the timing-critical bit sampler below a PS/2 bit period.
warm_poll:
        ld      a, (WARM_OVERRUN)
        or      a
        jr      z, warm_poll_scan
        xor     a
        ld      (WARM_OVERRUN), a
        ld      (WARM_MOD), a
        ld      (WARM_EXT), a
        ld      (WARM_BREAK), a
        ld      (WARM_PAUSE), a
        ld      a, (WARM_HEAD)
        ld      (WARM_TAIL), a
        ret
warm_poll_scan:
        ld      a, (WARM_HEAD)
        ld      c, a
        ld      a, (WARM_TAIL)
        cp      c
        ret     z
        ld      e, a
        inc     a
        and     31
        ld      (WARM_TAIL), a
        ld      d, 0
        ld      hl, warm_scan_ring
        add     hl, de
        ld      a, (hl)
        jp      warm_scan
        ret
