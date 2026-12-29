; SNAKE ? classic snake on a 60x26 board (screen columns 10-69, rows 2-27,
; centered on the 80x30 GPU screen). Arrow keys or WASD steer, P pauses,
; Q quits. Board state lives in one 60*26 buffer; segments live in a ring
; buffer sized for the whole interior, so filling the board wins. The game
; never touches the filesystem.
;
; Board coordinates are 0..59 x 0..25 within SN_BUF; cell (x,y) is at
; SN_BUF + y*60 + x. Screen cell = (BOARD_X + x, BOARD_Y + y).

BOARD_X                 equ 10
BOARD_Y                 equ 2
BOARD_W                 equ 60
BOARD_H                 equ 26
INTERIOR_W              equ BOARD_W - 2         ; 38
INTERIOR_H              equ BOARD_H - 2         ; 18
SNAKE_MAX               equ INTERIOR_W * INTERIOR_H     ; 684

SNAKE_START_LEN         equ 4
SNAKE_START_DELAY       equ 9                   ; ticks per horizontal move at 100 Hz
SNAKE_MIN_DELAY         equ 3
SNAKE_SPEEDUP_FOODS     equ 5                   ; delay-- per this many foods

        include "/COMMON/ABI.INC"
        include "/COMMON/ERRORS.INC"
        include "/COMMON/HW.INC"

        org     APP_LOAD_BASE

snake_main:
        call    g_boot
        call    sn_init
        ld      a, 'I'                  ; debug: state initialised
        call    g_dbg
        call    sn_draw_all
        ld      a, 'D'                  ; debug: full board drawn
        call    g_dbg
        call    sn_hud
        ld      hl, sn_text_ready
        call    sn_msg
        ld      a, 'L'                  ; debug: entering main loop
        call    g_dbg
sn_loop:
        call    sn_poll_keys
        ld      a, 1
        call    g_wait
        ld      hl, SN_COUNT
        dec     (hl)
        jr      nz, sn_loop
        ld      a, (SN_DELAY)
        ld      (hl), a
        call    sn_move
        ; The text cells are 8x16: a vertical step crosses twice the pixels
        ; of a horizontal one, so hold vertical steps twice as long to keep
        ; the visual speed even on both axes. SN_DIR is the direction of the
        ; move just made.
        ld      a, (SN_DIR)
        cp      GAME_DIR_LEFT           ; 3=LEFT, 4=RIGHT: horizontal
        ld      a, (SN_DELAY)           ; flags survive ld a, n
        jr      nc, sn_pace_store
        add     a, a                    ; UP/DOWN: twice the wait
sn_pace_store:
        ld      (SN_COUNT), a
        jp      sn_loop

; ---- input ---------------------------------------------------------------

; Drain the key queue. Movement keys are queued as directions, P toggles the
; pause (blocking inside until unpaused), Q exits the application.
sn_poll_keys:
        call    g_key
        ret     nc
        cp      GAME_DIR_RIGHT + 1
        jr      c, sn_poll_dir
        cp      'q'
        jp      z, g_exit
        cp      'Q'
        jp      z, g_exit
        cp      'p'
        jp      z, sn_pause_toggle
        cp      'P'
        jp      z, sn_pause_toggle
        ret
sn_poll_dir:
        jp      sn_dir_push

; A = direction. Reject no-ops and reversals against the last queued (or
; current) direction, then enqueue if a slot is free.
sn_dir_push:
        ld      c, a                    ; C = new direction
        ld      a, (SN_DIRQ0)
        or      a
        jr      nz, sn_dir_last
        ld      a, (SN_DIR)
sn_dir_last:
        ld      b, a                    ; B = last direction
        ld      a, c
        cp      b
        ret     z
        push    bc
        call    sn_oppo                 ; A = opposite of C
        cp      b
        pop     bc
        ret     z
        ld      a, (SN_DIRQ0)
        or      a
        jr      nz, sn_dir_second
        ld      a, c
        ld      (SN_DIRQ0), a
        ret
sn_dir_second:
        ld      a, (SN_DIRQ1)
        or      a
        ret     nz
        ld      a, c
        ld      (SN_DIRQ1), a
        ret

; A = direction (1-4), returns A = opposite. Clobbers A and C.
sn_oppo:
        ld      c, a
        cp      3
        ld      a, 3
        jr      c, sn_oppo_sub
        ld      a, 7
sn_oppo_sub:
        sub     c
        ret

; Pause blocks here until P or Q.
sn_pause_toggle:
        ld      a, (SN_PAUSED)
        xor     1
        ld      (SN_PAUSED), a
        or      a
        jr      z, sn_pause_clear
        ld      hl, sn_text_paused
        call    sn_msg
sn_pause_wait:
        call    g_key
        jr      nc, sn_pause_idle
        cp      'q'
        jp      z, g_exit
        cp      'Q'
        jp      z, g_exit
        cp      'p'
        jr      z, sn_pause_resume
        cp      'P'
        jr      z, sn_pause_resume
sn_pause_idle:
        ld      a, 1
        call    g_wait
        jr      sn_pause_wait
sn_pause_resume:
        xor     a
        ld      (SN_PAUSED), a
sn_pause_clear:
        ld      hl, sn_spaces
        ld      b, BOARD_X
        ld      c, 29
        ld      de, BOARD_W
        call    g_cells
        ret

; ---- one game step -------------------------------------------------------

sn_move:
        push    af
        ld      a, '.'                  ; debug: one move step
        call    g_dbg
        pop     af
        ; Apply one queued direction.
        ld      a, (SN_DIRQ0)
        or      a
        jr      z, sn_mv_dir
        ld      (SN_DIR), a
        ld      a, (SN_DIRQ1)
        ld      (SN_DIRQ0), a
        xor     a
        ld      (SN_DIRQ1), a
sn_mv_dir:
        ; Delta tables, index = direction.
        ld      a, (SN_DIR)
        ld      c, a
        ld      b, 0
        ld      hl, sn_dx
        add     hl, bc
        ld      a, (hl)
        ld      (SN_TMPX), a
        ld      hl, sn_dy
        add     hl, bc
        ld      a, (hl)
        ld      (SN_TMPY), a
        ; New head position.
        ld      hl, SN_TMPX
        ld      a, (SN_HX)
        add     a, (hl)
        ld      (SN_NX), a
        ld      hl, SN_TMPY
        ld      a, (SN_HY)
        add     a, (hl)
        ld      (SN_NY), a
        ; Wall check.
        ld      a, (SN_NX)
        or      a
        jp      z, sn_dead
        cp      BOARD_W - 1
        jp      nc, sn_dead
        ld      a, (SN_NY)
        or      a
        jp      z, sn_dead
        cp      BOARD_H - 1
        jp      nc, sn_dead
        ; Food?
        ld      a, (SN_NX)
        ld      hl, SN_FX
        cp      (hl)
        jr      nz, sn_mv_nogrow
        ld      a, (SN_NY)
        ld      hl, SN_FY
        cp      (hl)
        jr      nz, sn_mv_nogrow
        ld      a, 1
        jr      sn_mv_grow
sn_mv_nogrow:
        xor     a
sn_mv_grow:
        ld      (SN_GROW), a
        ; Collision against the buffer (tail exclusion inside).
        call    sn_hit_body
        jp      c, sn_dead
        call    sn_style_body
        ; Old head becomes a body cell (screen and buffer).
        ld      a, (SN_HY)
        ld      b, a
        ld      a, (SN_HX)
        ld      e, 'o'
        call    sn_paint
        ld      a, (SN_HY)
        ld      b, a
        ld      a, (SN_HX)
        call    sn_celladdr
        ld      (hl), 'o'
        ; Push the new head into the ring.
        ld      a, (SN_NX)
        ld      (SN_TMPX), a
        ld      a, (SN_NY)
        ld      (SN_TMPY), a
        call    sn_seg_push
        ; New head on screen and in the buffer.
        ld      a, (SN_NY)
        ld      b, a
        ld      a, (SN_NX)
        call    sn_celladdr
        ld      (hl), '@'
        ld      a, (SN_NY)
        ld      b, a
        ld      a, (SN_NX)
        ld      e, '@'
        call    sn_paint
        ld      a, (SN_NX)
        ld      (SN_HX), a
        ld      a, (SN_NY)
        ld      (SN_HY), a
        ; Food grows the snake; otherwise the tail pops.
        ld      a, (SN_GROW)
        or      a
        jr      z, sn_mv_pop
        ld      hl, (SN_SCORE)
        ld      de, 10
        add     hl, de
        ld      (SN_SCORE), hl
        ld      hl, (SN_LEN)
        inc     hl
        ld      (SN_LEN), hl          ; grow: tail index is head - len
        ld      hl, (SN_LEN)
        ld      de, SNAKE_MAX
        or      a
        sbc     hl, de
        jp      z, sn_win
        ld      a, (SN_FOODS)
        inc     a
        ld      (SN_FOODS), a
        cp      SNAKE_SPEEDUP_FOODS
        jr      nz, sn_mv_spawn
        xor     a
        ld      (SN_FOODS), a
        ld      a, (SN_DELAY)
        cp      SNAKE_MIN_DELAY
        jr      z, sn_mv_spawn
        dec     a
        ld      (SN_DELAY), a
        ld      (SN_COUNT), a
sn_mv_spawn:
        call    sn_spawn_food
        call    sn_hud
        ret
sn_mv_pop:
        ; Tail index = head - len (mod SNAKE_MAX).
        ld      hl, (SN_HEAD)
        ld      de, (SN_LEN)
        or      a
        sbc     hl, de
        jr      nc, sn_mv_tw
        ld      de, SNAKE_MAX
        add     hl, de
sn_mv_tw:
        ; sn_seg_push has already advanced the head pointer, so (H - LEN)
        ; is the CURRENT tail, which stays on the snake. The cell that
        ; just left the snake is one slot older: (H - LEN - 1) mod MAX.
        ; Erasing (H - LEN) instead left every vacated cell painted ('o'
        ; pen trail) and blanked the live tail.
        ld      a, h
        or      l
        jr      nz, sn_mv_pdec
        ld      hl, SNAKE_MAX
sn_mv_pdec:
        dec     hl
        add     hl, hl
        ld      de, SN_SEGS
        add     hl, de
        ld      e, (hl)                 ; vacated cell x
        inc     hl
        ld      d, (hl)                 ; vacated cell y
        ; Length is unchanged by a pop: head and tail both advance one cell.
        ; It grows only in the eat path, which skips this pop.
        push    de
        ld      a, d
        ld      b, a
        ld      a, e
        call    sn_celladdr
        ld      (hl), ' '
        pop     de
        ; DE carries the vacated cell ACROSS the style call: sn_style loads
        ; the style colours into D/E and g_style returns through RST 08h
        ; without restoring them, so the paint coordinates must be kept on
        ; the stack, not in D/E (that was the invisible blank: it painted
        ; ' ' at (0,146) ? the colour pair read as coordinates).
        push    de
        call    sn_style_wall
        pop     de
        ld      a, d
        ld      b, a
        ld      a, e
        ld      e, ' '
        call    sn_paint
        ret

; ---- helpers -------------------------------------------------------------

; Carry set if (SN_NX,SN_NY) kills the snake. Body chars in the buffer are
; deadly except the current tail cell, which vacates this same move (the
; growing case never lands on a body cell because food never spawns there).
sn_hit_body:
        ld      a, (SN_NY)
        ld      b, a
        ld      a, (SN_NX)
        call    sn_celladdr
        ld      a, (hl)
        cp      ' '
        ret     z
        cp      '*'
        ret     z
        ld      hl, (SN_HEAD)
        ld      de, (SN_LEN)
        or      a
        sbc     hl, de
        jr      nc, sn_hit_tw
        ld      de, SNAKE_MAX
        add     hl, de
sn_hit_tw:
        add     hl, hl
        ld      de, SN_SEGS
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      a, (SN_NX)
        cp      e
        jr      nz, sn_hit_yes
        ld      a, (SN_NY)
        cp      d
        ret     z
sn_hit_yes:
        scf
        ret

; Append (SN_TMPX,SN_TMPY) at the head pointer and advance it (mod 684).
sn_seg_push:
        ld      hl, (SN_HEAD)
        add     hl, hl
        ld      de, SN_SEGS
        add     hl, de
        ld      a, (SN_TMPX)
        ld      (hl), a
        inc     hl
        ld      a, (SN_TMPY)
        ld      (hl), a
        ld      hl, (SN_HEAD)
        inc     hl
        ld      de, SNAKE_MAX
        or      a
        sbc     hl, de
        jr      nc, sn_seg_wrap
        add     hl, de                  ; keep head+1
        jr      sn_seg_store
sn_seg_wrap:
        ld      hl, 0                   ; head+1 was exactly SNAKE_MAX
sn_seg_store:
        ld      (SN_HEAD), hl
        ret

; Random free interior cell: SN_FX/SN_FY, buffer '*', screen '*'.
sn_spawn_food:
        call    g_rand
        ld      c, INTERIOR_W
        call    sn_mod
        inc     a
        ld      (SN_TMPX), a
        call    g_rand
        ld      c, INTERIOR_H
        call    sn_mod
        inc     a
        ld      (SN_TMPY), a
        ld      a, (SN_TMPY)
        ld      b, a
        ld      a, (SN_TMPX)
        call    sn_celladdr
        ld      a, (hl)
        cp      ' '
        jr      nz, sn_spawn_food
        ld      a, (SN_TMPX)
        ld      (SN_FX), a
        ld      a, (SN_TMPY)
        ld      (SN_FY), a
        call    sn_style_food
        ld      a, (SN_FY)
        ld      b, a
        ld      a, (SN_FX)
        call    sn_celladdr
        ld      (hl), '*'
        ld      a, (SN_FY)
        ld      b, a
        ld      a, (SN_FX)
        ld      e, '*'
        call    sn_paint
        ret

; A = A mod C (C <= 255). Clobbers A and B.
sn_mod:
        ld      b, a
sn_mod_loop:
        ld      a, b
        cp      c
        ret     c
        sub     c
        ld      b, a
        jr      sn_mod_loop

; ---- presentation --------------------------------------------------------

sn_init:
        ld      hl, SN_BUF
        ld      bc, BOARD_W * BOARD_H
        ld      a, ' '
sn_init_fill:
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        ld      a, ' '
        jr      nz, sn_init_fill
        ld      a, '#'
        ld      hl, SN_BUF
        ld      c, BOARD_W
sn_init_top:
        ld      (hl), a
        inc     hl
        dec     c
        jr      nz, sn_init_top
        ld      hl, SN_BUF + (BOARD_H - 1) * BOARD_W
        ld      c, BOARD_W
sn_init_bot:
        ld      (hl), a
        inc     hl
        dec     c
        jr      nz, sn_init_bot
        ld      hl, SN_BUF + BOARD_W
        ld      b, BOARD_H - 2
        ld      de, BOARD_W - 1
sn_init_sides:
        ld      (hl), a
        add     hl, de
        ld      (hl), a
        inc     hl
        dec     b
        jr      nz, sn_init_sides
        xor     a
        ld      (SN_HEAD), a
        ld      (SN_HEAD + 1), a
        ld      a, SNAKE_START_LEN
        ld      (SN_LEN), a
        xor     a
        ld      (SN_LEN + 1), a
        ld      a, GAME_DIR_RIGHT
        ld      (SN_DIR), a
        xor     a
        ld      (SN_DIRQ0), a
        ld      (SN_DIRQ1), a
        ld      (SN_FOODS), a
        ld      (SN_PAUSED), a
        ld      (SN_SCORE), a
        ld      (SN_SCORE + 1), a
        ld      a, SNAKE_START_DELAY
        ld      (SN_DELAY), a
        ld      (SN_COUNT), a
        ld      a, 8
        ld      (SN_HX), a
        ld      a, 10
        ld      (SN_HY), a
        ld      b, 5
sn_init_segs:
        ld      a, b
        ld      (SN_TMPX), a
        ld      a, 10
        ld      (SN_TMPY), a
        push    bc
        call    sn_seg_push
        pop     bc
        inc     b
        ld      a, b
        cp      9
        jr      c, sn_init_segs
        ld      a, 5
sn_init_body:
        ld      (SN_TMPX), a
        cp      8
        jr      nz, sn_init_body_o
        ld      e, '@'
        jr      sn_init_body_put
sn_init_body_o:
        ld      e, 'o'
sn_init_body_put:
        ld      a, 10
        ld      b, a
        ld      a, (SN_TMPX)
        push    de
        call    sn_celladdr
        pop     de
        ld      (hl), e
        ld      a, (SN_TMPX)
        inc     a
        cp      9
        jr      c, sn_init_body
        call    sn_spawn_food
        ret

sn_draw_all:
        call    sn_style_wall
        ld      b, 0
sn_dr_row:
        push    bc
        ld      a, b
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl                  ; 4y
        push    hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl                  ; 64y
        pop     de                      ; de = 4y (sbc needs 64y-4y, not 4y-64y)
        or      a
        sbc     hl, de                  ; 60y
        ld      de, SN_BUF
        add     hl, de
        pop     bc
        push    bc
        ld      a, b
        add     a, BOARD_Y
        ld      c, a
        ld      b, BOARD_X
        ld      de, BOARD_W
        call    g_cells
        pop     bc
        inc     b
        ld      a, b
        cp      BOARD_H
        jr      c, sn_dr_row
        call    sn_style_body
        ld      hl, (SN_HEAD)
        ld      de, (SN_LEN)
        or      a
        sbc     hl, de
        jr      nc, sn_dr_tw
        ld      de, SNAKE_MAX
        add     hl, de
sn_dr_tw:
        ld      (SN_IT), hl
        ld      bc, (SN_LEN)
sn_dr_seg:
        push    bc
        ld      hl, (SN_IT)
        add     hl, hl
        ld      de, SN_SEGS
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      a, d
        ld      b, a
        ld      a, e
        ld      e, 'o'
        call    sn_paint
        ld      hl, (SN_IT)
        inc     hl
        ld      de, SNAKE_MAX
        or      a
        sbc     hl, de
        jr      nc, sn_dr_wrap
        add     hl, de
        jr      sn_dr_iw
sn_dr_wrap:
        ld      hl, 0
sn_dr_iw:
        ld      (SN_IT), hl
        pop     bc
        dec     bc
        ld      a, b
        or      c
        jr      nz, sn_dr_seg
        ld      a, (SN_HY)
        ld      b, a
        ld      a, (SN_HX)
        ld      e, '@'
        call    sn_paint
        call    sn_style_food
        ld      a, (SN_FY)
        ld      b, a
        ld      a, (SN_FX)
        ld      e, '*'
        call    sn_paint
        call    sn_style_hud
        ret

sn_hud:
        call    sn_style_hud
        ld      hl, sn_text_score
        ld      b, 14
        ld      c, 0
        call    g_puts_at
        ld      hl, (SN_SCORE)
        ld      b, 20
        ld      c, 0
        call    g_dec16
        ld      hl, sn_text_len
        ld      b, 28
        ld      c, 0
        call    g_puts_at
        ld      hl, (SN_LEN)
        ld      b, 32
        ld      c, 0
        call    g_dec16
        ld      hl, sn_text_keys
        ld      b, 40
        ld      c, 0
        call    g_puts_at
        ret

; HL = message text: wipe row 23 under the board, then print.
sn_msg:
        push    hl
        ld      hl, sn_spaces
        ld      b, BOARD_X
        ld      c, 29
        ld      de, BOARD_W
        call    g_cells
        pop     hl
        ld      b, BOARD_X
        ld      c, 29
        jp      g_puts_at

sn_dead:
        push    af
        ld      a, '!'                  ; debug: death path entered
        call    g_dbg
        pop     af
        call    sn_style_hud
        ld      hl, sn_text_over
        call    sn_msg
        ld      hl, (SN_SCORE)
        ld      b, 29
        ld      c, 29
        call    g_dec16
        ld      hl, sn_text_over2
        ld      b, 36
        ld      c, 29
        call    g_puts_at
        jr      sn_wait_any
sn_win:
        push    af
        ld      a, '+'                  ; debug: win path entered
        call    g_dbg
        pop     af
        call    sn_style_hud
        ld      hl, sn_text_win
        call    sn_msg
        ld      hl, (SN_SCORE)
        ld      b, 29
        ld      c, 29
        call    g_dec16
        ld      hl, sn_text_over2
        ld      b, 36
        ld      c, 29
        call    g_puts_at
sn_wait_any:
        call    g_key
        jr      nc, sn_wait_idle
        jp      g_exit
sn_wait_idle:
        ld      a, 1
        call    g_wait
        jr      sn_wait_any

; E = foreground color on black.
sn_style:
        ld      d, e
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        jp      g_style
sn_style_hud:
        ld      e, GAME_COLOR_WHITE
        jp      sn_style
sn_style_wall:
        ld      e, GAME_COLOR_GRAY
        jp      sn_style
sn_style_body:
        ld      e, GAME_COLOR_GREEN
        jp      sn_style
sn_style_food:
        ld      e, GAME_COLOR_RED
        jp      sn_style

; HL = SN_BUF + y*60 + x for A=x, B=y.
sn_celladdr:
        ld      h, 0
        ld      l, b
        add     hl, hl
        add     hl, hl                  ; 4y
        push    hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl                  ; 64y
        pop     de                      ; 4y
        or      a
        sbc     hl, de                  ; 60y
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      de, SN_BUF
        add     hl, de
        ret

; A=x, B=y (board), E=character: paint through g_cell at the screen position.
sn_paint:
        push    af
        push    bc
        push    de
        push    hl
        ld      c, b
        ld      b, a
        ld      a, b
        add     a, BOARD_X
        ld      b, a
        ld      a, c
        add     a, BOARD_Y
        ld      c, a
        call    g_cell
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; ---- data ----------------------------------------------------------------

sn_dx:          defb 0, 0, 0, -1, 1     ; index = direction
sn_dy:          defb 0, -1, 1, 0, 0

sn_text_score:  defm "SCORE"
        defb 0
sn_text_len:    defm "LEN"
        defb 0
sn_text_keys:   defm "Q=QUIT P=PAUSE"
        defb 0
sn_text_ready:  defm "ARROWS/WASD MOVE - EAT * - AVOID WALLS AND YOURSELF"
        defb 0
sn_text_paused: defm "PAUSED - P TO RESUME"
        defb 0
sn_text_over:   defm "GAME OVER - SCORE "
        defb 0
sn_text_win:    defm "YOU WIN! - SCORE "
        defb 0
sn_text_over2:  defm "press any key"
        defb 0
sn_spaces:      defs BOARD_W, ' '

SN_BUF:         defs BOARD_W * BOARD_H
SN_SEGS:        defs SNAKE_MAX * 2
SN_HEAD:        defw 0
SN_LEN:         defw 0
SN_DIR:         defb 0
SN_DIRQ0:       defb 0
SN_DIRQ1:       defb 0
SN_FX:          defb 0
SN_FY:          defb 0
SN_SCORE:       defw 0
SN_FOODS:       defb 0
SN_DELAY:       defb 0
SN_COUNT:       defb 0
SN_HX:          defb 0
SN_HY:          defb 0
SN_NX:          defb 0
SN_NY:          defb 0
SN_GROW:        defb 0
SN_PAUSED:      defb 0
SN_IT:          defw 0
SN_TMPX:        defb 0
SN_TMPY:        defb 0

        ; The library follows the application inside the same payload so the
        ; Z8AP entry (offset 0) is the app's own first instruction. z80asm
        ; ignores an org that comes after emitted code, which is why the
        ; library must not be included above the org either.
        include "/SRC/APPS/GAMELIB.ASM"
