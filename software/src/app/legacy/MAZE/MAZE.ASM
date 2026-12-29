; MAZE ? walk a randomly generated maze to the exit. The layout is carved by
; an iterative recursive-backtracker (own explicit stack), grows every level
; (31x15, then +4 columns and +2 rows, capped at 61x27), and is centered on
; the 80x30 GPU screen at run time (MZ_X0V/MZ_Y0V = (80-W)/2, (30-H)/2). The
; exit '>' is an opening carved INTO the right outer wall at (W-1, H-2): the
; player wins by stepping through it. Arrow keys or WASD move with keyboard
; auto-repeat, R regenerates, Q quits. No filesystem access anywhere.
;
; Grid coordinates are 0..W-1 x 0..H-1 within MZ_GRID; cell (x,y) is at
; MZ_GRID + y*W + x. Screen cell = (MZ_X0V + x, MZ_Y0V + y).

MZ_GRID_MAX_W           equ 61
MZ_GRID_MAX_H           equ 27
MZ_STACK_MAX            equ ((MZ_GRID_MAX_W - 1) / 2) * ((MZ_GRID_MAX_H - 1) / 2) + 1

        include "/COMMON/ABI.INC"
        include "/COMMON/ERRORS.INC"
        include "/COMMON/HW.INC"

        org     APP_LOAD_BASE

maze_main:
        call    g_boot
        ld      a, 1
        ld      (MZ_LEVEL), a
        call    mz_start_level
        ld      a, 'I'                  ; debug: maze generated and drawn
        call    g_dbg
        ld      a, 'L'                  ; debug: entering main loop
        call    g_dbg
mz_loop:
        call    mz_tick
        ld      a, 1
        call    g_wait
        jp      mz_loop

; ---- input ---------------------------------------------------------------

; One key per tick: PS/2 typematic repeat keeps a held arrow moving.
mz_tick:
        call    g_key
        ret     nc
        cp      GAME_DIR_RIGHT + 1
        jr      c, mz_tick_dir
        cp      'q'
        jp      z, g_exit
        cp      'Q'
        jp      z, g_exit
        cp      'r'
        jp      z, mz_start_level
        cp      'R'
        jp      z, mz_start_level
        ret
mz_tick_dir:
        ; Target cell one step in the given direction.
        ld      c, a
        ld      b, 0
        ld      hl, mz_hdx
        add     hl, bc
        ld      a, (MZ_PX)
        add     a, (hl)
        ld      (MZ_NX), a
        ld      hl, mz_hdy
        add     hl, bc
        ld      a, (MZ_PY)
        add     a, (hl)
        ld      (MZ_NY), a
        ld      a, (MZ_NY)
        ld      b, a
        ld      a, (MZ_NX)
        call    mz_celladdr
        ld      a, (hl)
        cp      '#'
        ret     z
        ld      (MZ_TERR), a
        ; Trail at the old cell.
        call    mz_style_trail
        ld      a, (MZ_PY)
        ld      b, a
        ld      a, (MZ_PX)
        call    mz_celladdr
        ld      (hl), '.'
        ld      a, (MZ_PY)
        ld      b, a
        ld      a, (MZ_PX)
        ld      e, '.'
        call    mz_paint
        ; Move and count the step.
        ld      a, (MZ_NX)
        ld      (MZ_PX), a
        ld      a, (MZ_NY)
        ld      (MZ_PY), a
        ld      hl, (MZ_STEPS)
        inc     hl
        ld      (MZ_STEPS), hl
        call    mz_style_player
        ld      a, (MZ_PY)
        ld      b, a
        ld      a, (MZ_PX)
        ld      e, '@'
        call    mz_paint
        call    mz_hud
        ld      a, (MZ_TERR)
        cp      '>'
        jp      z, mz_win
        ret

; ---- generation ----------------------------------------------------------

mz_start_level:
        push    af
        ld      a, 'N'                  ; debug: generating a new level
        call    g_dbg
        pop     af
        xor     a
        ld      (MZ_STEPS), a
        ld      (MZ_STEPS + 1), a
        ld      de, GAME_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      hl, (GAME_TICKS)
        ld      (MZ_T0), hl             ; timer reference for this level
        call    mz_generate
        ; Center the board: MZ_X0V = (80-W)/2, MZ_Y0V = (30-H)/2. Z80 has no
        ; sub (nn), so the size goes through E first.
        ld      a, (MZ_W)
        ld      e, a
        ld      a, GPU_COLUMNS
        sub     e
        srl     a
        ld      (MZ_X0V), a
        ld      a, (MZ_H)
        ld      e, a
        ld      a, GPU_ROWS
        sub     e
        srl     a
        ld      (MZ_Y0V), a
        ld      a, 1
        ld      (MZ_PX), a
        ld      a, 1
        ld      (MZ_PY), a
        call    mz_draw_board
        call    mz_hud
        ret

mz_generate:
        ; Odd sizes by level: 31+4*(lv-1) x 15+2*(lv-1), capped at 61x27.
        ld      a, (MZ_LEVEL)
        dec     a
        ld      e, a
        add     a, a                    ; 2*(lv-1)
        add     a, 15
        ld      (MZ_H), a
        ld      a, e
        add     a, a
        add     a, a                    ; 4*(lv-1)
        add     a, 31
        ld      (MZ_W), a
        ld      a, (MZ_W)
        cp      MZ_GRID_MAX_W
        jp      c, mz_gen_wok
        ld      a, MZ_GRID_MAX_W
        ld      (MZ_W), a
mz_gen_wok:
        ld      a, (MZ_H)
        cp      MZ_GRID_MAX_H
        jp      c, mz_gen_hok
        ld      a, MZ_GRID_MAX_H
        ld      (MZ_H), a
mz_gen_hok:
        ; Fill with walls.
        ld      a, (MZ_W)
        ld      e, a
        ld      d, 0
        ld      a, (MZ_H)
        ld      b, a
        ld      hl, 0
mz_gen_cnt:
        add     hl, de
        djnz    mz_gen_cnt
        push    hl
        pop     bc
        ld      a, '#'
        ld      hl, MZ_GRID
mz_gen_fill:
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        ld      a, '#'
        jr      nz, mz_gen_fill
        ; Backtracker from (1,1).
        xor     a
        ld      (MZ_SP), a
        ld      a, 1
        ld      (MZ_TMPX), a
        ld      a, 1
        ld      (MZ_TMPY), a
        call    mz_push
        ld      a, 1
        ld      b, 1
        call    mz_celladdr
        ld      (hl), ' '
mz_gen_loop:
        call    mz_peek
        or      a
        jr      z, mz_gen_done
        call    mz_neighbors
        ld      a, (MZ_MASK)
        or      a
        jr      nz, mz_gen_pick
        call    mz_pop
        jr      mz_gen_loop
mz_gen_pick:
        call    mz_pick_bit
        ld      c, a
        ld      b, 0
        ld      hl, mz_hdx
        add     hl, bc
        ld      a, (MZ_TMPX)
        add     a, (hl)
        ld      (MZ_WX), a              ; wall between current and target
        ld      hl, mz_hdy
        add     hl, bc
        ld      a, (MZ_TMPY)
        add     a, (hl)
        ld      (MZ_WY), a
        ld      hl, mz_mdx
        add     hl, bc
        ld      a, (MZ_TMPX)
        add     a, (hl)
        ld      (MZ_NX), a              ; target two cells away
        ld      hl, mz_mdy
        add     hl, bc
        ld      a, (MZ_TMPY)
        add     a, (hl)
        ld      (MZ_NY), a
        ld      a, (MZ_WY)
        ld      b, a
        ld      a, (MZ_WX)
        call    mz_celladdr
        ld      (hl), ' '
        ld      a, (MZ_NY)
        ld      b, a
        ld      a, (MZ_NX)
        call    mz_celladdr
        ld      (hl), ' '
        ld      a, (MZ_NX)
        ld      (MZ_TMPX), a
        ld      a, (MZ_NY)
        ld      (MZ_TMPY), a
        call    mz_push
        jr      mz_gen_loop
mz_gen_done:
        ; Exit '>' is an opening in the RIGHT OUTER WALL at (W-1, H-2). The
        ; cell it replaces is a wall, so the '>' overwrites it; mz_tick only
        ; blocks '#' cells, so walking through the opening wins. The cell the
        ; player comes from, (W-2, H-2), is always floor (both coordinates
        ; odd, so the backtracker always carves it).
        ld      a, (MZ_W)
        dec     a
        ld      (MZ_EX), a
        ld      a, (MZ_H)
        sub     2
        ld      (MZ_EY), a
        ld      b, a
        ld      a, (MZ_EX)
        call    mz_celladdr
        ld      (hl), '>'
        ret

; Mask of unvisited two-step neighbors of (MZ_TMPX, MZ_TMPY).
mz_neighbors:
        xor     a
        ld      (MZ_MASK), a
        ld      c, 1
mz_nb_loop:
        push    bc
        ld      hl, mz_mdx
        ld      b, 0
        add     hl, bc
        ld      a, (MZ_TMPX)
        add     a, (hl)
        ld      (MZ_NX), a
        ld      hl, mz_mdy
        add     hl, bc
        ld      a, (MZ_TMPY)
        add     a, (hl)
        ld      (MZ_NY), a
        ; The cell grid is the odd coordinates 1..W-2 (1..H-2), so a target
        ; is inside while NX <= W-2: reject only NX >= W-1. Comparing
        ; against W-2 here locked out the last cell row and column ? the
        ; backtracker never carved (W-2,H-2), which is where the exit's
        ; approach floor lives, and the '>' sat unreachable inside solid
        ; wall ("???????").
        ld      a, (MZ_NX)
        or      a
        jr      z, mz_nb_next
        ld      a, (MZ_W)
        dec     a
        ld      e, a
        ld      a, (MZ_NX)
        cp      e
        jr      nc, mz_nb_next
        ld      a, (MZ_NY)
        or      a
        jr      z, mz_nb_next
        ld      a, (MZ_H)
        dec     a
        ld      e, a
        ld      a, (MZ_NY)
        cp      e
        jr      nc, mz_nb_next
        push    bc
        ld      a, (MZ_NY)
        ld      b, a
        ld      a, (MZ_NX)
        call    mz_celladdr
        ld      a, (hl)
        pop     bc
        cp      '#'
        jr      nz, mz_nb_next
        push    bc
        ld      hl, mz_bit
        ld      b, 0
        add     hl, bc
        pop     bc
        ld      a, (hl)
        ld      e, a
        ld      a, (MZ_MASK)
        or      e
        ld      (MZ_MASK), a
mz_nb_next:
        pop     bc
        inc     c
        ld      a, c
        cp      5
        jr      nz, mz_nb_loop
        ret

; A = direction bitmask, returns A = one of its set directions.
mz_pick_bit:
        ld      (MZ_BITS), a
        xor     a
        ld      (MZ_CNT), a
        ld      c, 1
mz_pk_c1:
        push    bc
        ld      hl, mz_bit
        ld      b, 0
        add     hl, bc
        ld      a, (MZ_BITS)
        and     (hl)
        pop     bc
        jr      z, mz_pk_c2
        ld      a, (MZ_CNT)
        inc     a
        ld      (MZ_CNT), a
mz_pk_c2:
        inc     c
        ld      a, c
        cp      5
        jr      nz, mz_pk_c1
        call    g_rand
        ld      e, a
        ld      a, (MZ_CNT)
        ld      c, a
        ld      a, e
        call    mz_mod
        ld      (MZ_CNT), a
        ld      c, 1
mz_pk_p1:
        push    bc
        ld      hl, mz_bit
        ld      b, 0
        add     hl, bc
        ld      a, (MZ_BITS)
        and     (hl)
        pop     bc
        jr      z, mz_pk_p3
        ld      a, (MZ_CNT)
        or      a
        jr      z, mz_pk_ret
        dec     a
        ld      (MZ_CNT), a
        jr      mz_pk_p3
mz_pk_ret:
        ld      a, c
        ret
mz_pk_p3:
        inc     c
        ld      a, c
        cp      5
        jr      nz, mz_pk_p1
        ld      a, 1
        ret

mz_push:
        ld      a, (MZ_SP)
        ld      e, a
        ld      d, 0
        ld      hl, MZ_STACK
        add     hl, de
        add     hl, de
        ld      a, (MZ_TMPX)
        ld      (hl), a
        inc     hl
        ld      a, (MZ_TMPY)
        ld      (hl), a
        ld      a, (MZ_SP)
        inc     a
        ld      (MZ_SP), a
        ret

; A = 1 and (MZ_TMPX,MZ_TMPY) = top entry, or A = 0 when empty.
mz_peek:
        ld      a, (MZ_SP)
        or      a
        ret     z
        ld      e, a
        dec     e
        ld      d, 0
        ld      hl, MZ_STACK
        add     hl, de
        add     hl, de
        ld      a, (hl)
        ld      (MZ_TMPX), a
        inc     hl
        ld      a, (hl)
        ld      (MZ_TMPY), a
        ld      a, 1
        ret

mz_pop:
        ld      a, (MZ_SP)
        or      a
        ret     z
        dec     a
        ld      (MZ_SP), a
        ld      e, a
        ld      d, 0
        ld      hl, MZ_STACK
        add     hl, de
        add     hl, de
        ld      a, (hl)
        ld      (MZ_TMPX), a
        inc     hl
        ld      a, (hl)
        ld      (MZ_TMPY), a
        ret

; ---- presentation --------------------------------------------------------

mz_draw_board:
        call    mz_style_wall
        xor     a
        ld      (MZ_ROWIDX), a
mz_db_loop:
        call    mz_row_walls
        ld      d, GAME_COLOR_BLUE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        ld      hl, MZ_ROW
        ld      a, (MZ_ROWIDX)
        ld      e, a                    ; row index through E: no add a,(nn)
        ld      a, (MZ_Y0V)
        add     a, e
        ld      c, a
        ld      a, (MZ_X0V)
        ld      b, a
        ld      a, (MZ_W)
        ld      e, a
        ld      d, 0
        call    g_cells
        ; One pass only. A second full-row pass (the old mz_row_path) repainted
        ; every non-trail cell as a space, erasing the walls it had just drawn
        ; ? the maze rendered with no visible walls. Trail, exit, and player
        ; cells are painted per cell here and during play instead.
        ld      a, (MZ_ROWIDX)
        inc     a
        ld      (MZ_ROWIDX), a
        ld      b, a
        ld      a, (MZ_H)
        cp      b
        jp      nz, mz_db_loop
        ; Exit and player on top.
        call    mz_style_trail
        ld      a, (MZ_EY)
        ld      b, a
        ld      a, (MZ_EX)
        ld      e, '>'
        call    mz_paint
        call    mz_style_player
        ld      a, (MZ_PY)
        ld      b, a
        ld      a, (MZ_PX)
        ld      e, '@'
        call    mz_paint
        ret

mz_row_walls:
        ld      hl, MZ_ROW
        ld      (MZ_ROWPTR), hl
        xor     a
        ld      (MZ_COLIDX), a
mz_rw_loop:
        ld      a, (MZ_ROWIDX)
        ld      b, a
        ld      a, (MZ_COLIDX)
        call    mz_celladdr
        ld      a, (hl)
        cp      '#'
        ld      a, ' '
        jr      nz, mz_rw_put
        ld      a, '#'
mz_rw_put:
        ld      hl, (MZ_ROWPTR)
        ld      (hl), a
        inc     hl
        ld      (MZ_ROWPTR), hl
        ld      a, (MZ_COLIDX)
        inc     a
        ld      (MZ_COLIDX), a
        ld      b, a
        ld      a, (MZ_W)
        cp      b
        jp      nz, mz_rw_loop
        ret

mz_hud:
        call    mz_style_hud
        ld      hl, mz_text_time
        ld      b, 0
        ld      c, 0
        call    g_puts_at
        ld      hl, mz_text_steps
        ld      b, 11
        ld      c, 0
        call    g_puts_at
        ld      de, GAME_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      hl, (GAME_TICKS)
        ld      de, (MZ_T0)
        or      a
        sbc     hl, de
        ld      bc, 0
mz_hud_div:
        ld      de, 100
        or      a
        sbc     hl, de
        jr      c, mz_hud_dend
        inc     bc
        jr      mz_hud_div
mz_hud_dend:
        push    bc
        pop     hl
        ld      b, 5
        ld      c, 0
        call    g_dec16
        ld      hl, (MZ_STEPS)
        ld      b, 17
        ld      c, 0
        call    g_dec16
        ld      hl, mz_text_lv
        ld      b, 24
        ld      c, 0
        call    g_puts_at
        ld      a, (MZ_LEVEL)
        add     a, '0'
        ld      e, a
        ld      b, 27
        ld      c, 0
        call    g_cell
        ld      hl, mz_text_keys
        ld      b, 30
        ld      c, 0
        call    g_puts_at
        ret

; HL = message text: wipe row 29 under the board with spaces, then print.
mz_msg:
        push    hl
        ld      a, (MZ_W)
        ld      e, a
        ld      d, 0
        ld      hl, MZ_ROW
        ld      (MZ_ROWPTR), hl
mz_msg_fill:
        ld      hl, (MZ_ROWPTR)
        ld      (hl), ' '
        inc     hl
        ld      (MZ_ROWPTR), hl
        dec     de
        ld      a, d
        or      e
        jr      nz, mz_msg_fill
        ld      hl, MZ_ROW
        ld      a, (MZ_X0V)
        ld      b, a
        ld      c, 29
        ld      a, (MZ_W)
        ld      e, a
        ld      d, 0
        call    g_cells
        pop     hl
        ld      a, (MZ_X0V)
        ld      b, a
        ld      c, 29
        jp      g_puts_at

mz_win:
        push    af
        ld      a, '+'                  ; debug: win path entered
        call    g_dbg
        pop     af
        call    mz_style_hud
        ld      hl, mz_text_win
        call    mz_msg
mz_win_wait:
        call    g_key
        jr      nc, mz_win_idle
        ld      a, (MZ_LEVEL)
        inc     a
        ld      (MZ_LEVEL), a
        jp      mz_start_level
mz_win_idle:
        ld      a, 1
        call    g_wait
        jr      mz_win_wait

; E = foreground color on black.
mz_style:
        ld      d, e
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        jp      g_style
mz_style_hud:
        ld      e, GAME_COLOR_WHITE
        jp      mz_style
mz_style_wall:
        ld      e, GAME_COLOR_WHITE
        jp      mz_style
mz_style_trail:
        ld      e, GAME_COLOR_GREEN
        jp      mz_style
mz_style_player:
        ld      e, GAME_COLOR_YELLOW
        jp      mz_style

; A=x, B=y (grid), E=character: paint through g_cell at the screen position.
mz_paint:
        push    af
        push    bc
        push    de
        push    hl
        push    de                      ; glyph survives the centering math
        ld      c, b
        ld      b, a
        ld      e, b                    ; x through E: no add a,(nn)
        ld      a, (MZ_X0V)
        add     a, e
        ld      b, a
        ld      e, c
        ld      a, (MZ_Y0V)
        add     a, e
        ld      c, a
        pop     de
        call    g_cell
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; A = x, B = y: HL = MZ_GRID + y*W + x. Preserves B; clobbers A, C, DE, HL.
mz_celladdr:
        ld      c, a
        ld      h, 0
        ld      l, 0
        ld      a, (MZ_W)
        ld      e, a
        ld      d, 0
        ld      a, b
        or      a
        jr      z, mz_ca_x
mz_ca_loop:
        add     hl, de
        dec     a
        jr      nz, mz_ca_loop
mz_ca_x:
        ld      e, c
        ld      d, 0
        add     hl, de
        ld      de, MZ_GRID
        add     hl, de
        ret

; A = A mod C. Clobbers A and B.
mz_mod:
        ld      b, a
mz_mod_loop:
        ld      a, b
        cp      c
        ret     c
        sub     c
        ld      b, a
        jr      mz_mod_loop

; ---- data ----------------------------------------------------------------

mz_mdx:         defb 0, 0, 0, -2, 2     ; two-step carve deltas
mz_mdy:         defb 0, -2, 2, 0, 0
mz_hdx:         defb 0, 0, 0, -1, 1     ; one-step deltas
mz_hdy:         defb 0, -1, 1, 0, 0
mz_bit:         defb 0, 1, 2, 4, 8

mz_text_time:   defm "TIME"
        defb 0
mz_text_steps:  defm "STEPS"
        defb 0
mz_text_lv:     defm "LV"
        defb 0
mz_text_keys:   defm "R=NEW Q=QUIT"
        defb 0
mz_text_win:    defm "LEVEL DONE - ANY KEY = NEXT"
        defb 0

MZ_GRID:        defs MZ_GRID_MAX_W * MZ_GRID_MAX_H
MZ_STACK:       defs MZ_STACK_MAX * 2
MZ_ROW:         defs MZ_GRID_MAX_W
MZ_W:           defb 0
MZ_H:           defb 0
MZ_SP:          defb 0
MZ_PX:          defb 0
MZ_PY:          defb 0
MZ_NX:          defb 0
MZ_NY:          defb 0
MZ_EX:          defb 0
MZ_EY:          defb 0
MZ_WX:          defb 0
MZ_WY:          defb 0
MZ_TERR:        defb 0
MZ_TMPX:        defb 0
MZ_TMPY:        defb 0
MZ_BITS:        defb 0
MZ_CNT:         defb 0
MZ_MASK:        defb 0
MZ_LEVEL:       defb 0
MZ_STEPS:       defw 0
MZ_T0:          defw 0
MZ_ROWIDX:      defb 0
MZ_COLIDX:      defb 0
MZ_ROWPTR:      defw 0
MZ_X0V:         defb 0                  ; board origin on screen, (80-W)/2
MZ_Y0V:         defb 0                  ; (30-H)/2 ? set per level

        ; The library follows the application inside the same payload so the
        ; Z8AP entry (offset 0) is the app's own first instruction. z80asm
        ; ignores an org that comes after emitted code, which is why the
        ; library must not be included above the org either.
        include "/SRC/APPS/GAMELIB.ASM"
