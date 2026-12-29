; SUDOKU ? text-mode sudoku for the V1 console/GPU.
;
; Two menus (board size 4x4 / 9x9, then difficulty TERRA / SOLAR / GALAXY =
; easy / medium / hard), then a DOS-style board drawn from the GPU's CP437
; box-drawing glyphs (0xB0-0xDF): double lines around 3x3 or 2x2 blocks,
; single lines inside, per-cell ASCII fallback on the serial console.
;
; Rendering rules: every digit 1-9 has its own RGB332 color; puzzle givens
; use the font's bold bank (GPU_ATTR_BOLD) and user entries the normal bank;
; the cursor cell is shown by swapping fg/bg (a solid white block on an
; empty cell). Menus highlight the selection the same way plus a '>' mark.
;
; Puzzles are generated on device: a random full grid by backtracking with
; a shuffled candidate order, then cells are dug out in shuffled order,
; keeping every intermediate puzzle uniquely solvable (a solution counter
; aborts at two). Difficulty is the clue count the digger stops at:
; 9x9 40/31/25, 4x4 8/6/5 clues.
;
; Keys: arrows/WASD move, 1-9 write, 0/space/backspace erase, R generates
; a fresh puzzle with the same size and difficulty, Q returns to the Shell.
; The kernel translates no Esc, so Q is the exit key.

        include "/COMMON/ABI.INC"
        include "/COMMON/ERRORS.INC"
        include "/COMMON/HW.INC"

        org     APP_LOAD_BASE

; ---------------------------------------------------------------- entry --
app_sudoku:
        call    g_boot
        call    sd_menu_size
        call    sd_menu_diff

; --- sd_play: generate and run one game (R re-enters here) ---------------
sd_play:
        call    sd_generate
        call    sd_draw_all
        xor     a
        ld      (SD_LFLAG), a           ; main-loop marker emitted once

sd_loop:
        ld      a, (SD_LFLAG)
        or      a
        jr      nz, sd_loop_poll
        ld      a, 'L'
        call    g_dbg
        ld      a, 1
        ld      (SD_LFLAG), a
sd_loop_poll:
        call    g_key
        jr      nc, sd_loop_poll
        ld      (SD_TK), a              ; dir 1-4 or raw byte
        cp      GAME_DIR_UP
        jr      z, sd_k_up
        cp      GAME_DIR_DOWN
        jr      z, sd_k_down
        cp      GAME_DIR_LEFT
        jr      z, sd_k_left
        cp      GAME_DIR_RIGHT
        jr      z, sd_k_right
        ld      a, (SD_TK)
        cp      'R'
        jr      z, sd_k_new
        cp      'r'
        jr      z, sd_k_new
        cp      'Q'
        jr      z, sd_k_quit
        cp      'q'
        jr      z, sd_k_quit
        cp      '0'
        jr      z, sd_k_erase
        cp      8                       ; backspace
        jr      z, sd_k_erase
        cp      ' '                     ; space
        jr      z, sd_k_erase
        cp      '1'
        jr      c, sd_loop_poll         ; below '1': not for us
        cp      '9' + 1
        jr      c, sd_k_digit           ; '1'-'9'
        jr      sd_loop_poll

sd_k_quit:
        jp      g_exit
sd_k_new:
        jp      sd_play

sd_k_up:
        ld      hl, SD_CURY
        ld      a, (hl)
        or      a
        jr      z, sd_loop_poll
        dec     a
        jr      sd_k_moved
sd_k_down:
        ld      hl, SD_CURY
        ld      a, (SD_SZ)
        dec     a                       ; SZ-1: last row index
        ld      e, a
        ld      a, (hl)
        cp      e
        jr      nc, sd_loop_poll        ; cury >= SZ-1: on the bottom row
        inc     a
        jr      sd_k_moved
sd_k_left:
        ld      hl, SD_CURX
        ld      a, (hl)
        or      a
        jr      z, sd_loop_poll
        dec     a
        jr      sd_k_moved
sd_k_right:
        ld      hl, SD_CURX
        ld      a, (SD_SZ)
        dec     a                       ; SZ-1: last column index
        ld      e, a
        ld      a, (hl)
        cp      e
        jr      nc, sd_loop_poll        ; curx >= SZ-1: on the right edge
        inc     a
sd_k_moved:
        push    af
        ld      a, (SD_CURX)
        ld      (SD_PX), a
        ld      a, (SD_CURY)
        ld      (SD_PY), a
        pop     af
        ld      (hl), a                 ; HL still points at the axis cell
        call    sd_cursor_redraw
        jp      sd_loop_poll

sd_k_erase:
        xor     a
        jr      sd_k_write
sd_k_digit:
        ld      a, (SD_TK)
        sub     '0'                     ; v = 1..9
        ; reject values above the board size
        ld      hl, SD_SZ
        cp      (hl)
        jr      c, sd_k_write           ; v < SZ: fine
        jr      z, sd_k_write           ; v == SZ: fine
        ld      hl, sd_s_range
        call    sd_msg
        jp      sd_loop_poll
sd_k_write:
        ld      (SD_TV), a              ; value to store (0 = erase)
        ; pos = CURY*SZ + CURX
        ld      a, (SD_CURY)
        ld      e, a
        ld      a, (SD_SZ)
        ld      c, a
        ld      b, 0
        ld      hl, 0
sd_kw_mul:
        ld      a, e
        or      a
        jr      z, sd_kw_mul_done
        add     hl, bc
        dec     e
        jr      sd_kw_mul
sd_kw_mul_done:
        ld      a, (SD_CURX)
        ld      e, a
        ld      d, 0
        add     hl, de                  ; HL = pos = CURY*SZ + CURX
        push    hl                      ; pos survives the given check
        ld      de, SD_GIVEN
        add     hl, de
        ld      a, (hl)
        or      a
        pop     hl
        jr      z, sd_kw_free
        ld      hl, sd_s_fixed
        call    sd_msg
        jp      sd_loop_poll
sd_kw_free:
        push    hl
        ld      de, SD_GRID
        add     hl, de
        ld      a, (SD_TV)
        ld      (hl), a
        pop     hl
        call    sd_cursor_redraw        ; redraws the current cell
        call    sd_clear_msg
        call    sd_check_win
        jp      sd_loop_poll

; ----------------------------------------------------------------- menus --
; Menu helper state: SD_MSEL = highlighted option; options are drawn at
; fixed rows with reverse-video + '>' on the selection.
sd_menu_size:
        xor     a
        ld      (SD_MSEL), a
        ld      hl, sd_s_mtitle
        ld      b, 37
        ld      c, 6
        call    sd_title_at
        ld      hl, sd_s_mhelp
        ld      b, 32
        ld      c, 18
        call    g_puts_at
        ld      hl, sd_opt_size
        ld      a, 2                    ; two options
        call    sd_menu_draw
sd_ms_loop:
        call    g_key
        jr      nc, sd_ms_loop
        cp      GAME_DIR_UP
        jr      z, sd_ms_flip
        cp      GAME_DIR_DOWN
        jr      z, sd_ms_flip
        cp      13                      ; Enter
        jr      z, sd_ms_go
        cp      'Q'
        jr      z, sd_ms_quit
        cp      'q'
        jr      z, sd_ms_quit
        jr      sd_ms_loop
sd_ms_flip:
        ld      a, (SD_MSEL)
        xor     1
        ld      (SD_MSEL), a
        ld      hl, sd_opt_size
        ld      a, 2
        call    sd_menu_draw
        jr      sd_ms_loop
sd_ms_quit:
        jp      g_exit
sd_ms_go:
        ld      a, (SD_MSEL)
        or      a
        jr      nz, sd_ms_9
        ld      a, 4
        ld      (SD_SZ), a
        ld      a, 2
        jr      sd_ms_bw
sd_ms_9:
        ld      a, 9
        ld      (SD_SZ), a
        ld      a, 3
sd_ms_bw:
        ld      (SD_BW), a
        ret

sd_menu_diff:
        xor     a
        ld      (SD_MSEL), a
        ld      hl, sd_s_dtitle
        ld      b, 33
        ld      c, 6
        call    sd_title_at
        ld      hl, sd_s_mhelp
        ld      b, 32
        ld      c, 18
        call    g_puts_at
        ld      hl, sd_opt_diff
        ld      a, 3
        call    sd_menu_draw
sd_md_loop:
        call    g_key
        jr      nc, sd_md_loop
        cp      GAME_DIR_UP
        jr      z, sd_md_up
        cp      GAME_DIR_DOWN
        jr      z, sd_md_down
        cp      13
        jr      z, sd_md_go
        cp      'Q'
        jr      z, sd_md_quit
        cp      'q'
        jr      z, sd_md_quit
        jr      sd_md_loop
sd_md_up:
        ld      a, (SD_MSEL)
        or      a
        jr      nz, sd_md_up2
        ld      a, 3
sd_md_up2:
        dec     a
        jr      sd_md_set
sd_md_down:
        ld      a, (SD_MSEL)
        inc     a
        cp      3
        jr      c, sd_md_set
        xor     a
sd_md_set:
        ld      (SD_MSEL), a
        ld      hl, sd_opt_diff
        ld      a, 3
        call    sd_menu_draw
        jr      sd_md_loop
sd_md_quit:
        jp      g_exit
sd_md_go:
        ld      a, (SD_MSEL)
        ld      (SD_DIFF), a
        ; target = sd_targets[diff + (SZ==9 ? 3 : 0)]
        ld      a, (SD_SZ)
        cp      9
        jr      nz, sd_md_i4
        ld      a, 3
        ld      hl, SD_DIFF
        add     a, (hl)                 ; 9x9: 3 + diff
        jr      sd_md_idx
sd_md_i4:
        ld      a, (SD_DIFF)            ; 4x4: diff ? NOT the SZ left in A
sd_md_idx:
        ld      e, a
        ld      d, 0
        ld      hl, sd_targets
        add     hl, de
        ld      a, (hl)
        ld      (SD_TARGET), a
        ; board placement: W = 4*SZ + 1 columns, BX = (80-W)/2 = 39 - 2*SZ
        ld      a, (SD_SZ)
        add     a, a
        ld      e, a
        ld      a, 39
        sub     e
        ld      (SD_BX), a
        ld      a, 1
        ld      (SD_BY), a
        ; pick the glyph table once
        ld      hl, sd_glyph_ser
        ld      a, (GAME_GPU)
        or      a
        jr      z, sd_md_gly
        ld      hl, sd_glyph_gpu
sd_md_gly:
        ld      (SD_GLYPHP), hl
        ret

; ------------------------------------------------------------ menu paint --
; sd_title_at: HL=string, B=col, C=row. Draws in bold white, restores normal.
sd_title_at:
        push    bc
        push    hl
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_BOLD
        call    g_style
        pop     hl
        pop     bc
        call    g_puts_at
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        jp      g_style

; sd_menu_draw: HL=option string pointer table, A=option count. Option i is
; drawn at row 11+2i, col 36 with a '>' mark at col 34; the selection is
; reverse video. Restores white on black.
sd_menu_draw:
        ld      (SD_MN), a
        ld      (SD_MTAB), hl
        xor     a
        ld      (SD_T3), a
sd_mn_loop:
        ld      a, (SD_T3)
        ld      hl, SD_MN
        cp      (hl)
        ret     z
        ld      hl, SD_MSEL
        cp      (hl)
        ld      a, 0
        jr      nz, sd_mn_unsel
        ld      a, 1
sd_mn_unsel:
        ld      (SD_T4), a
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        or      a
        jr      z, sd_mn_st
        ld      d, GAME_COLOR_BLACK
        ld      e, GAME_COLOR_WHITE
sd_mn_st:
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        ld      a, (SD_T3)
        add     a, a
        add     a, 11
        ld      (SD_T5), a              ; option row
        ld      e, ' '
        ld      a, (SD_T4)
        or      a
        jr      z, sd_mn_mark
        ld      e, '>'
sd_mn_mark:
        ld      b, 34
        ld      a, (SD_T5)
        ld      c, a
        call    g_cell
        ld      a, (SD_T3)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, (SD_MTAB)
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        ld      b, 36
        ld      a, (SD_T5)
        ld      c, a
        call    g_puts_at
        ld      a, (SD_T3)
        inc     a
        ld      (SD_T3), a
        jr      sd_mn_loop

; ----------------------------------------------------------------- board --
; Geometry: cells are three columns wide (" d "), digit rows every second
; screen row. The block width divides the board size, so the border grid is
; uniform: W = 4*SZ+1, grid column of separator/digit i is
; 4*BW*(i/BW) + 4*(i%BW), digits two columns right of their separator.
sd_draw_all:
        ld      a, SYS_CONSOLE_CLEAR
        rst     0x08
        xor     a
        ld      (SD_CURX), a
        ld      (SD_CURY), a
        ld      (SD_STATE), a
        ld      hl, sd_s_board
        ld      b, 1
        ld      c, 0
        call    sd_title_at
        ld      a, (SD_SZ)
        add     a, '0'
        ld      e, a
        ld      b, 8
        ld      c, 0
        call    g_cell
        ld      e, 'X'
        ld      b, 9
        ld      c, 0
        call    g_cell
        ld      a, (SD_SZ)
        add     a, '0'
        ld      e, a
        ld      b, 10
        ld      c, 0
        call    g_cell
        ld      a, (SD_DIFF)
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, sd_dnames
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        ld      b, 13
        ld      c, 0
        call    g_puts_at
        ld      hl, sd_s_clues
        ld      b, 29
        ld      c, 0
        call    g_puts_at
        ld      a, (SD_NCLUES)
        ld      b, 37
        ld      c, 0
        call    sd_put2
        xor     a
        ld      (SD_S), a               ; separator row s ? NOT SD_T1: seprow
sd_da_row:                              ; and digitrow run their column cursors
        ld      a, (SD_S)               ; through T1 and leave it clobbered
        ld      hl, SD_SZ
        cp      (hl)
        jp      nz, sd_da_sep
        jp      sd_da_last
sd_da_sep:
        ld      a, (SD_S)
        call    sd_draw_seprow
        ld      a, (SD_S)
        call    sd_draw_digitrow
        ld      a, (SD_S)
        inc     a
        ld      (SD_S), a
        jr      sd_da_row
sd_da_last:
        ld      a, (SD_S)
        call    sd_draw_seprow
        ld      hl, sd_s_help
        ld      b, 16
        ld      c, 21
        call    g_puts_at
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        jp      g_style

; sd_gx: A = separator/digit index i; HL = grid x offset (relative to BX).
sd_gx:
        ld      c, a
        ld      hl, 0
sd_gx_blk:
        ld      a, (SD_BW)
        cp      c
        jr      z, sd_gx_rem
        jr      c, sd_gx_rem
        ld      d, a                    ; D = BW
        ld      a, c
        sub     d
        ld      c, a
        ld      a, (SD_BW)
        add     a, a
        add     a, a                    ; 4*BW
        ld      e, a
        ld      d, 0
        add     hl, de
        jr      sd_gx_blk
sd_gx_rem:
        ld      a, c
        add     a, a
        add     a, a                    ; 4*(i%BW)
        ld      e, a
        ld      d, 0
        add     hl, de
        ret

; sd_hline: A = count, B = col, C = row, E = character.
sd_hline:
        ld      (SD_T2), a
        ld      a, e
        ld      (SD_T6), a              ; g_cell clobbers DE (leaves the GPU
sd_hl_loop:                             ; cursor there) ? re-arm E every char
        ld      a, (SD_T2)
        or      a
        ret     z
        dec     a
        ld      (SD_T2), a
        ld      a, (SD_T6)
        ld      e, a
        call    g_cell
        inc     b
        jr      sd_hl_loop

; sd_sep_glyph: D = horizontal kind (1 top, 2 bottom, 3 block double,
; 4 single), A = column index i; A = glyph table index on return.
sd_sep_glyph:
        or      a
        jr      z, sd_sg_left
        ld      hl, SD_SZ
        cp      (hl)
        jr      z, sd_sg_right
        ld      c, a
        ld      a, (SD_BW)
        ld      b, a
sd_sg_mod:
        ld      a, c
        sub     b
        jr      c, sd_sg_mdone
        ld      c, a
        jr      sd_sg_mod
sd_sg_mdone:
        ld      a, d
        cp      1
        jr      z, sd_sg_top
        cp      2
        jr      z, sd_sg_bot
        cp      3
        jr      z, sd_sg_id
        ld      a, 2                    ; cross
        ld      a, d
        cp      3
        jr      z, sd_sg_id
        ; single horizontal row: cross, or half cross at a block column
        xor     a
        cp      c
        ld      a, 2
        jr      nz, sd_sg_ret
        ld      a, 18
        ret
sd_sg_id:
        ; double horizontal row: pi, or full cross at a block column
        xor     a
        cp      c
        ld      a, 17
        jr      nz, sd_sg_ret
        ld      a, 19
        ret
sd_sg_top:
        xor     a
        cp      c
        ld      a, 11
        jr      nz, sd_sg_ret
        ld      a, 12
        ret
sd_sg_bot:
        xor     a
        cp      c
        ld      a, 13
        jr      nz, sd_sg_ret
        ld      a, 14
        ret
sd_sg_left:
        ld      a, d
        cp      1
        ld      a, 5
        jr      z, sd_sg_ret
        cp      2
        ld      a, 7
        jr      z, sd_sg_ret
        cp      3
        ld      a, 9
        jr      z, sd_sg_ret
        ld      a, 15
        ret
sd_sg_right:
        ld      a, d
        cp      1
        ld      a, 6
        jr      z, sd_sg_ret
        cp      2
        ld      a, 8
        jr      z, sd_sg_ret
        cp      3
        ld      a, 10
        jr      z, sd_sg_ret
        ld      a, 16
sd_sg_ret:
        ret

; sd_draw_seprow: A = separator row s (0..SZ). Junctions at every grid
; separator column, horizontal fills between them.
sd_draw_seprow:
        ld      (SD_TS), a
        ; Frame cells must not inherit the previous digit cell's style: an
        ; empty cell leaves black-on-black (invisible frame row ? which rows
        ; vanish then varies with the dealt puzzle) and a digit leaves its
        ; color (multicolored frame). Force white-on-black for the whole row.
        push    af
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     af
        or      a
        ld      a, 1
        jr      z, sd_ds_hk
        ld      a, (SD_TS)
        ld      hl, SD_SZ
        cp      (hl)
        ld      a, 2
        jr      z, sd_ds_hk
        ld      a, (SD_TS)
        ld      c, a
        ld      a, (SD_BW)
        ld      b, a
sd_ds_mod:
        ld      a, c
        sub     b
        jr      c, sd_ds_mdone
        ld      c, a
        jr      sd_ds_mod
sd_ds_mdone:
        ld      a, c
        or      a
        ld      a, 3
        jr      z, sd_ds_hk
        ld      a, 4
sd_ds_hk:
        ld      (SD_TH), a
        xor     a
        ld      (SD_T1), a
sd_ds_i:
        ld      a, (SD_T1)
        ld      hl, SD_SZ
        cp      (hl)
        jr      z, sd_ds_junc
        jr      c, sd_ds_junc
        ret
sd_ds_junc:
        ld      a, (SD_TH)
        ld      d, a
        ld      a, (SD_T1)
        call    sd_sep_glyph
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GLYPHP)
        add     hl, de
        ld      a, (hl)
        push    af
        ld      a, (SD_T1)
        call    sd_gx
        ld      a, (SD_BX)
        add     a, l
        ld      (SD_T5), a
        ld      a, (SD_TS)
        add     a, a
        ld      hl, SD_BY
        add     a, (hl)
        ld      c, a
        ld      a, (SD_T5)
        ld      b, a
        pop     af
        ld      e, a
        call    g_cell
        ld      a, (SD_T1)
        ld      hl, SD_SZ
        cp      (hl)
        ret     z
        ld      a, (SD_TH)
        cp      4
        ld      a, 3
        jr      nz, sd_ds_f1
        ld      a, 0
sd_ds_f1:
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GLYPHP)
        add     hl, de
        ld      a, (hl)
        ld      e, a
        ld      a, (SD_T5)
        inc     a
        ld      b, a
        ld      a, (SD_TS)
        add     a, a
        ld      hl, SD_BY
        add     a, (hl)
        ld      c, a
        ld      a, 3
        call    sd_hline
        ld      a, (SD_T1)
        inc     a
        ld      (SD_T1), a
        jp      sd_ds_i

; sd_draw_digitrow: A = puzzle row r. Verticals at the separators, then the
; three cell columns (pad, digit via sd_draw_cell, pad).
sd_draw_digitrow:
        ld      (SD_TS), a
        ; Same style-inheritance hazard as sd_draw_seprow: the vertical bars
        ; are frame glyphs and must be drawn white-on-black, not in whatever
        ; style the previous row's last cell left behind.
        push    af
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     af
        xor     a
        ld      (SD_T1), a
sd_dr_i:
        ld      a, (SD_T1)
        ld      hl, SD_SZ
        cp      (hl)
        jr      z, sd_dr_v
        jr      c, sd_dr_v
        jr      sd_dr_cells
sd_dr_v:
        ld      a, (SD_T1)
        or      a
        jr      z, sd_dr_dbl
        ld      hl, SD_SZ
        ld      a, (SD_T1)
        cp      (hl)
        jr      z, sd_dr_dbl
        ld      c, a
        ld      a, (SD_BW)
        ld      b, a
sd_dr_mod:
        ld      a, c
        sub     b
        jr      c, sd_dr_mdone
        ld      c, a
        jr      sd_dr_mod
sd_dr_mdone:
        ld      a, c
        or      a
        jr      nz, sd_dr_sgl
sd_dr_dbl:
        ld      a, 4
        jr      sd_dr_g
sd_dr_sgl:
        ld      a, 1
sd_dr_g:
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GLYPHP)
        add     hl, de
        ld      a, (hl)
        push    af
        ld      a, (SD_T1)
        call    sd_gx
        ld      a, (SD_BX)
        add     a, l
        ld      (SD_T5), a
        ld      a, (SD_TS)
        add     a, a
        inc     a
        ld      hl, SD_BY
        add     a, (hl)
        ld      c, a
        ld      a, (SD_T5)
        ld      b, a
        pop     af
        ld      e, a
        call    g_cell
        jp      sd_dr_inc
; Write one board pad cell (E = glyph, B = column, C = row) in the fixed
; frame style. sd_draw_cell leaves the cursor's white background or a digit's
; color in force, and pads written with an inherited style paint wide white
; or colored bars beside the cursor cell. g_style clobbers AF/BC/DE/HL, so
; the coordinates and glyph cross the call on the stack.
sd_pad:
        push    bc
        push    de
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     de
        pop     bc
        jp      g_cell
sd_dr_cells:
        xor     a
        ld      (SD_T3), a
sd_dr_c:
        ld      a, (SD_T3)
        ld      hl, SD_SZ
        cp      (hl)
        ret     z
        ld      a, (SD_TS)
        add     a, a
        inc     a
        ld      hl, SD_BY
        add     a, (hl)
        ld      (SD_TH), a
        ld      a, (SD_T3)
        call    sd_gx
        ld      a, (SD_BX)
        add     a, l
        inc     a
        ld      b, a
        ld      a, (SD_TH)
        ld      c, a
        ld      e, ' '
        call    sd_pad
        call    sd_draw_cell
        ld      a, (SD_T3)
        call    sd_gx
        ld      a, (SD_BX)
        add     a, l
        add     a, 3
        ld      b, a
        ld      a, (SD_TH)
        ld      c, a
        ld      e, ' '
        call    sd_pad
        ld      a, (SD_T3)
        inc     a
        ld      (SD_T3), a
        jr      sd_dr_c
sd_dr_inc:
        ld      a, (SD_T1)
        inc     a
        ld      (SD_T1), a
        jp      sd_dr_i

; sd_draw_cell: inputs SD_TS = row r, SD_T3 = col c. Styles and writes the
; cell: digit color per value, bold on givens, reverse on the cursor.
sd_draw_cell:
        ld      a, (SD_SZ)
        ld      c, a
        ld      b, 0
        ld      a, (SD_TS)
        ld      e, a
        ld      hl, 0
sd_dc_mul:
        ld      a, e
        or      a
        jr      z, sd_dc_mul_done
        add     hl, bc
        dec     e
        jr      sd_dc_mul
sd_dc_mul_done:
        ld      a, (SD_T3)
        ld      e, a
        ld      d, 0
        add     hl, de
        push    hl
        ld      de, SD_GRID
        add     hl, de
        ld      a, (hl)
        ld      (SD_TV), a
        pop     hl
        push    hl
        ld      de, SD_GIVEN
        add     hl, de
        ld      a, (hl)
        ld      (SD_T2), a
        pop     hl
        xor     a
        ld      (SD_T4), a
        ld      a, (SD_CURX)
        ld      e, a
        ld      a, (SD_T3)
        cp      e
        jr      nz, sd_dc_nc
        ld      a, (SD_CURY)
        ld      e, a
        ld      a, (SD_TS)
        cp      e
        jr      nz, sd_dc_nc
        ld      a, 1
        ld      (SD_T4), a
sd_dc_nc:
        ld      a, (SD_TV)
        or      a
        jr      z, sd_dc_empty
        ld      hl, sd_dcolor - 1
        ld      a, (SD_TV)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      (SD_T7), a
        ld      a, GAME_COLOR_BLACK
        ld      (SD_T8), a
        ld      a, (SD_T2)
        or      a
        ld      a, GPU_ATTR_NORMAL
        jr      z, sd_dc_at
        ld      a, GPU_ATTR_BOLD
sd_dc_at:
        ld      (SD_T9), a
        ld      a, (SD_TV)
        add     a, '0'
        ld      (SD_T10), a
        ld      a, (SD_T4)
        or      a
        jr      z, sd_dc_emit
        ld      a, (SD_T7)
        ld      (SD_T8), a
        ld      a, GAME_COLOR_BLACK
        ld      (SD_T7), a
        jr      sd_dc_emit
sd_dc_empty:
        ld      a, (SD_T4)
        or      a
        jr      z, sd_dc_blank
        ld      a, (GAME_GPU)
        or      a
        jr      z, sd_dc_hash
        ld      a, ' '
        jr      sd_dc_ch
sd_dc_hash:
        ld      a, '#'
        jr      sd_dc_ch
sd_dc_blank:
        ld      a, ' '
sd_dc_ch:
        ld      (SD_T10), a
        ld      a, GAME_COLOR_BLACK
        ld      (SD_T7), a
        ld      a, GAME_COLOR_BLACK
        ld      (SD_T8), a
        ld      a, (SD_T4)
        or      a
        jr      z, sd_dc_at0
        ld      a, GAME_COLOR_WHITE
        ld      (SD_T8), a
sd_dc_at0:
        xor     a
        ld      (SD_T9), a
sd_dc_emit:
        ld      a, (SD_T3)
        call    sd_gx
        ld      a, (SD_BX)
        add     a, l
        add     a, 2
        ld      (SD_T5), a
        ld      a, (SD_TS)
        add     a, a
        inc     a
        ld      hl, SD_BY
        add     a, (hl)
        ld      (SD_T6), a
        ld      a, (SD_T7)
        ld      d, a
        ld      a, (SD_T8)
        ld      e, a
        ld      a, (SD_T9)
        ld      c, a
        call    g_style
        ld      a, (SD_T5)
        ld      b, a
        ld      a, (SD_T6)
        ld      c, a
        ld      a, (SD_T10)
        ld      e, a
        jp      g_cell

; sd_cursor_redraw: repaint the previous cursor cell and the current one.
sd_cursor_redraw:
        ld      a, (SD_PY)
        ld      (SD_TS), a
        ld      a, (SD_PX)
        ld      (SD_T3), a
        call    sd_draw_cell
        ld      a, (SD_CURY)
        ld      (SD_TS), a
        ld      a, (SD_CURX)
        ld      (SD_T3), a
        jp      sd_draw_cell

sd_msg:
        push    hl
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     hl
        ld      b, 10
        ld      c, 23
        jp      g_puts_at

sd_clear_msg:
        push    de
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     de
        ld      b, 10
        ld      c, 23
        ld      e, ' '
        ld      a, 40
        jp      sd_hline

sd_put2:                                ; A = 0..99, B = col, C = row
        ld      e, '0'
        ld      d, a
sd_p2_loop:
        ld      a, d
        sub     10
        jr      c, sd_p2_out
        ld      d, a
        inc     e
        jr      sd_p2_loop
sd_p2_out:
        push    de
        call    g_cell
        pop     de
        inc     b
        ld      a, d
        add     a, '0'
        ld      e, a
        jp      g_cell

sd_check_win:
        ld      a, (SD_N)
        ld      c, a
        ld      b, 0
        ld      hl, SD_GRID
        ld      de, SD_SOL
sd_cw_loop:
        ld      a, (de)
        cp      (hl)
        ret     nz
        inc     hl
        inc     de
        dec     c
        jr      nz, sd_cw_loop
        ld      a, 1
        ld      (SD_STATE), a
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        ; The banner is shorter than the help line it replaces; wipe the row
        ; first or the help's tail stays visible after "PUZZLE".
        ld      b, 10
        ld      c, 21
        ld      e, ' '
        ld      a, 64
        call    sd_hline
        ld      d, GAME_COLOR_BLACK
        ld      e, GAME_COLOR_WHITE
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        ld      hl, sd_s_solved
        ld      b, 16
        ld      c, 21
        jp      g_puts_at

; ------------------------------------------------------------- generator --
sd_generate:
        ld      a, SYS_CONSOLE_CLEAR
        rst     0x08
        ld      hl, sd_s_gen
        ld      b, 33
        ld      c, 14
        call    g_puts_at
        ; re-seed the RNG with the current tick counter so restarting with R
        ; deals a different puzzle
        ld      de, GAME_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      hl, (GAME_RAND)
        ld      a, h
        ld      e, a
        ld      a, (GAME_TICKS + 1)
        xor     e
        ld      h, a
        ld      a, l
        ld      e, a
        ld      a, (GAME_TICKS + 2)
        xor     e
        ld      l, a
        ld      a, h
        or      l
        jr      nz, sd_gen_seed
        inc     hl
sd_gen_seed:
        ld      (GAME_RAND), hl
        ; N = SZ * SZ
        ld      a, (SD_SZ)
        ld      e, a
        ld      c, a
        ld      b, 0
        ld      hl, 0
sd_gen_n:
        ld      a, e
        or      a
        jr      z, sd_gen_n_done
        add     hl, bc
        dec     e
        jr      sd_gen_n
sd_gen_n_done:
        ld      a, l
        ld      (SD_N), a
        ; PR9[i] = 9*i for i = 0..8
        ld      hl, SD_PR9
        xor     a
        ld      (hl), a
        ld      e, 8
sd_gen_pr9:
        add     a, 9
        inc     hl
        ld      (hl), a
        dec     e
        jr      nz, sd_gen_pr9
        ; PROW/PCOL/PBLK per cell index
        xor     a
        ld      (SD_T1), a
sd_gen_tb:
        ld      a, (SD_T1)
        ld      hl, SD_N
        cp      (hl)
        jp      z, sd_gen_cp
        ; r = idx / SZ, c = idx % SZ
        ld      c, a
        ld      a, (SD_SZ)
        ld      e, a
        ld      d, 0
sd_gen_div:
        ld      a, c
        sub     e
        jr      c, sd_gen_dvd
        ld      c, a
        inc     d
        jr      sd_gen_div
sd_gen_dvd:
        ld      a, d
        ld      (SD_TR), a
        ld      a, c
        ld      (SD_TC), a
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, SD_PROW
        add     hl, de
        ld      a, (SD_TR)
        ld      (hl), a
        ld      hl, SD_PCOL
        add     hl, de
        ld      a, (SD_TC)
        ld      (hl), a
        ; blk = r - (r % BW) + (c / BW)
        ld      a, (SD_BW)
        ld      e, a
        ld      a, (SD_TR)
sd_gen_rmod:
        sub     e
        jr      nc, sd_gen_rmod
        add     a, e
        ld      (SD_T2), a
        ld      a, (SD_TR)
        ld      hl, SD_T2
        sub     (hl)
        ld      (SD_T2), a
        ld      a, (SD_TC)
        ld      e, a
        ld      a, (SD_BW)
        ld      c, a
        ld      d, 0
sd_gen_cdiv:
        ld      a, e
        sub     c
        jr      c, sd_gen_cdiv_done
        ld      e, a
        inc     d
        jr      sd_gen_cdiv
sd_gen_cdiv_done:
        ld      a, d
        ld      hl, SD_T2
        add     a, (hl)
        ld      (SD_T3), a
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, SD_PBLK
        add     hl, de
        ld      a, (SD_T3)
        ld      (hl), a
        ld      a, (SD_T1)
        inc     a
        ld      (SD_T1), a
        jp      sd_gen_tb

; sd_gen_cp: build SD_CP, the per-cell table of the three flag addresses
; (&RUSE[2*row], &CUSE[2*col], &BUSE[2*blk]). The bit flags are words: bit
; (v-1) of line's word = value v used. Built once per game; sd_bt reads the
; addresses through IX instead of re-walking PROW/PR9 chains per candidate.
sd_gen_cp:
        xor     a
        ld      (SD_T1), a
sd_gen_cp1:
        ld      a, (SD_T1)
        ld      hl, SD_N
        cp      (hl)
        jr      z, sd_gen_fill
        ld      e, a
        ld      d, 0
        ld      hl, SD_PROW
        add     hl, de
        ld      e, (hl)
        ld      l, e
        ld      h, 0
        add     hl, hl
        ld      de, SD_RUSE
        add     hl, de
        push    hl
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, SD_PCOL
        add     hl, de
        ld      e, (hl)
        ld      l, e
        ld      h, 0
        add     hl, hl
        ld      de, SD_CUSE
        add     hl, de
        push    hl
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, SD_PBLK
        add     hl, de
        ld      e, (hl)
        ld      l, e
        ld      h, 0
        add     hl, hl
        ld      de, SD_BUSE
        add     hl, de
        push    hl                      ; stack: &RUSE, &CUSE, &BUSE
        ; store the three words into CP[i*6 .. i*6+5]
        ld      a, (SD_T1)
        ld      l, a
        ld      h, 0
        add     hl, hl
        push    hl
        add     hl, hl
        pop     de
        add     hl, de
        ld      de, SD_CP
        add     hl, de
        push    hl
        pop     ix
        pop     de
        ld      (ix+4), e
        ld      (ix+5), d               ; &BUSE[blk]
        pop     de
        ld      (ix+2), e
        ld      (ix+3), d               ; &CUSE[col]
        pop     de
        ld      (ix+0), e
        ld      (ix+1), d               ; &RUSE[row]
        ld      a, (SD_T1)
        inc     a
        ld      (SD_T1), a
        jr      sd_gen_cp1

sd_gen_fill:
        ; candidate order = 1..SZ, then fill SD_SOL with a complete grid.
        ; The search is bounded by a node budget: up to three shuffled
        ; attempts, then one natural-order attempt with no budget (a plain
        ; first-solution search; always terminates for these sizes).
        ld      a, (SD_SZ)
        ld      b, a
        ld      hl, SD_ORD
        ld      a, 1
sd_gen_of:
        ld      (hl), a
        inc     a
        inc     hl
        djnz    sd_gen_of
        xor     a
        ld      (SD_MODE), a
        ld      hl, SD_SOL
        ld      (SD_GRIDP), hl
        ld      hl, SD_ORD
        ld      (SD_ORDP), hl
        ld      hl, SD_FILL_NODES
        ld      (SD_NLIMIT), hl
        ld      a, 3
        ld      (SD_GFTRY), a
sd_gf_try:
        call    sd_gf_clear
        ld      hl, SD_ORD
        ld      a, (SD_SZ)
        call    sd_shuffle
        xor     a
        ld      b, a
        call    sd_bt
        jr      c, sd_gf_ok             ; carry = a full grid exists: done
        ld      a, (SD_GFTRY)
        dec     a
        ld      (SD_GFTRY), a
        jr      nz, sd_gf_try
        ; last resort: natural candidate order, unlimited nodes
        call    sd_gf_clear
        ld      hl, SD_NAT
        ld      (SD_ORDP), hl
        ld      hl, 0xFFFF
        ld      (SD_NLIMIT), hl
        xor     a
        ld      b, a
        call    sd_bt
sd_gf_ok:
        call    sd_dig
        ret

; sd_gf_clear: reset everything a fill attempt mutates. The flag area covers
; all three word arrays, and the grid is cleared to its full 81 bytes so N
; need not be reloaded.
sd_gf_clear:
        ld      hl, SD_RUSE
        ld      de, SD_RUSE + 1
        ld      bc, SD_USE_END - SD_RUSE - 1
        ld      (hl), 0
        ldir
        ld      hl, SD_SOL
        ld      de, SD_SOL + 1
        ld      bc, 80
        ld      (hl), 0
        ldir
        ld      hl, 0
        ld      (SD_BTNT), hl
        xor     a
        ld      (SD_ABORT), a
        ret

; sd_shuffle: Fisher-Yates over the A bytes at HL.
sd_shuffle:
        ld      (SD_MTAB), hl
        dec     a
        ld      (SD_T1), a
sd_sh_loop:
        ld      a, (SD_T1)
        or      a
        ret     z
        ld      b, a
        call    sd_rand_mod
        ld      (SD_T2), a
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, (SD_MTAB)
        add     hl, de
        ld      a, (hl)
        ld      (SD_T3), a              ; T[i]
        ld      a, (SD_T2)
        ld      e, a
        ld      d, 0
        ld      hl, (SD_MTAB)
        add     hl, de
        ld      a, (hl)
        ld      (SD_T4), a              ; T[j]
        push    hl
        ld      a, (SD_T1)
        ld      e, a
        ld      d, 0
        ld      hl, (SD_MTAB)
        add     hl, de
        ld      a, (SD_T4)
        ld      (hl), a                 ; T[i] = T[j]
        pop     hl
        ld      a, (SD_T3)
        ld      (hl), a                 ; T[j] = T[i]
        ld      a, (SD_T1)
        dec     a
        ld      (SD_T1), a
        jr      sd_sh_loop

; sd_rand_mod: A = g_rand() % (B+1). Clobbers AF/DE.
sd_rand_mod:
        push    bc
        push    de
        ld      e, b
        inc     e
        push    de                      ; divisor survives g_rand (clobbers DE)
        call    g_rand
        pop     de
        ld      d, 0
sd_rm_div:
        sub     e
        jr      c, sd_rm_done
        inc     d
        jr      sd_rm_div
sd_rm_done:
        add     a, e
        pop     de
        pop     bc
        ret

sd_dig:
        ; GRID = SOL, GIVEN = 1 everywhere, then dig to the clue target
        ld      hl, SD_SOL
        ld      de, SD_GRID
        ld      a, (SD_N)
        ld      c, a
        ld      b, 0
        ldir
        ld      hl, SD_GIVEN
        ld      a, (SD_N)
        ld      c, a
        ld      b, 0
        ld      a, 1
sd_dg_g:
        ld      (hl), a
        inc     hl
        dec     c
        jr      nz, sd_dg_g
        ld      a, (SD_N)
        ld      (SD_NCLUES), a
        ld      hl, SD_POS
        ld      a, (SD_N)
        ld      c, a
        ld      b, 0
        xor     a
sd_dg_pi:
        ld      (hl), a
        inc     a
        inc     hl
        dec     c
        jr      nz, sd_dg_pi
        ld      hl, SD_POS
        ld      a, (SD_N)
        call    sd_shuffle
        ; dig deadline: stop digging after SD_DIG_TICKS 100 Hz ticks and keep
        ; the (still unique) puzzle dug so far. SD_DLIM lives in BSS so a
        ; probe can tighten it to exercise the early-stop path.
        ld      de, GAME_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      hl, (GAME_TICKS)
        ld      (SD_T0), hl
        ld      hl, SD_DIG_TICKS
        ld      (SD_DLIM), hl
        xor     a
        ld      (SD_T4), a
sd_dg_loop:
        ld      a, (SD_NCLUES)
        ld      hl, SD_TARGET
        cp      (hl)
        ret     z
        ret     c
        ld      a, (SD_T4)
        ld      hl, SD_N
        cp      (hl)
        ret     z
        ld      de, GAME_TICKS
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      hl, (GAME_TICKS)
        ld      de, (SD_T0)
        or      a
        sbc     hl, de                  ; ticks elapsed (wrap-safe)
        ld      de, (SD_DLIM)
        or      a
        sbc     hl, de
        ret     nc                      ; past the deadline: dig what we have
        ld      a, (SD_T4)
        ld      e, a
        ld      d, 0
        ld      hl, SD_POS
        add     hl, de
        ld      a, (hl)
        ; Keep the cell index and value in TR/TC, NOT T1/TV: sd_count_sols
        ; runs its scan and search through T1 and TV and leaves them clobbered.
        ld      (SD_TR), a
        ld      e, a
        ld      d, 0
        ld      hl, SD_GRID
        add     hl, de
        ld      a, (hl)
        ld      (SD_TC), a
        ld      (hl), 0
        call    sd_count_sols
        ld      a, (SD_ABORT)
        or      a
        jr      nz, sd_dg_restore
        ld      a, (SD_SCOUNT)
        dec     a
        jr      z, sd_dg_keep           ; exactly one solution: keep the removal
sd_dg_restore:
        ; two or more solutions, or a budget abort (unproven removal): put
        ; the value back
        ld      a, (SD_TR)
        ld      e, a
        ld      d, 0
        ld      hl, SD_GRID
        add     hl, de
        ld      a, (SD_TC)
        ld      (hl), a
        jr      sd_dg_next
sd_dg_keep:
        ld      a, (SD_NCLUES)
        dec     a
        ld      (SD_NCLUES), a
        ld      a, (SD_TR)
        ld      e, a
        ld      d, 0
        ld      hl, SD_GIVEN
        add     hl, de
        ld      (hl), 0
sd_dg_next:
        ld      a, (SD_T4)
        inc     a
        ld      (SD_T4), a
        jr      sd_dg_loop

; sd_count_sols: count the solutions of SD_GRID, stopping at two. SD_GRID is
; untouched: the search runs on the SD_WGRID copy.
sd_count_sols:
        ld      hl, SD_RUSE
        ld      de, SD_RUSE + 1
        ld      bc, SD_USE_END - SD_RUSE - 1
        ld      (hl), 0
        ldir
        ld      hl, SD_COUNT_NODES
        ld      (SD_NLIMIT), hl
        ld      hl, 0
        ld      (SD_BTNT), hl
        xor     a
        ld      (SD_ABORT), a
        ld      hl, SD_GRID
        ld      de, SD_WGRID
        ld      a, (SD_N)
        ld      c, a
        ld      b, 0
        ldir
        xor     a
        ld      (SD_T1), a
sd_cs_scan:
        ld      a, (SD_T1)
        ld      hl, SD_N
        cp      (hl)
        jr      z, sd_cs_go
        ld      e, a
        ld      d, 0
        ld      hl, SD_GRID
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, sd_cs_next
        ld      (SD_TV), a
        call    sd_set_flags
sd_cs_next:
        ld      a, (SD_T1)
        inc     a
        ld      (SD_T1), a
        jr      sd_cs_scan
sd_cs_go:
        xor     a
        ld      (SD_SCOUNT), a
        ld      a, 1
        ld      (SD_MODE), a
        ld      hl, SD_WGRID
        ld      (SD_GRIDP), hl
        ld      hl, SD_NAT
        ld      (SD_ORDP), hl
        xor     a
        ld      b, a
        jp      sd_bt

; sd_set_flags: mark value SD_TV used for the row/col/block of SD_T1.
sd_set_flags:
        ld      a, (SD_T1)
        call    sd_cp_ix
        ld      a, (SD_TV)
        dec     a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, SD_BIT
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = bit mask of the value
        ; OR the mask into the three flag words the entry points at
        ld      a, (ix+0)
        ld      l, a
        ld      a, (ix+1)
        ld      h, a                    ; HL = &row word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ld      a, (ix+2)
        ld      l, a
        ld      a, (ix+3)
        ld      h, a                    ; HL = &col word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ld      a, (ix+4)
        ld      l, a
        ld      a, (ix+5)
        ld      h, a                    ; HL = &block word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ret

; sd_cp_ix: IX = SD_CP + 6*A, the per-cell triple of flag addresses.
sd_cp_ix:
        ld      l, a
        ld      h, 0
        add     hl, hl
        push    hl
        add     hl, hl
        pop     de
        add     hl, de
        ld      de, SD_CP
        add     hl, de
        push    hl
        pop     ix
        ret

; --- backtracking core -----------------------------------------------------
; B = cell index. Candidates come from (SD_ORDP) and placements go into
; (SD_GRIDP). Flags are words addressed through the per-cell SD_CP table in
; IX: DE carries the candidate's bit mask, so a test is one AND per flag byte
; and the undo is an XOR. Carry set = stop recursing (fill mode: a complete
; grid exists or the node budget ran out; count mode: two solutions found or
; the budget ran out -- SD_ABORT says which). SD_MODE picks the completion
; behavior; flag/grid undo is skipped on the stop path (the count-mode caller
; only reads SD_SCOUNT/SD_ABORT, and the fill caller wants the finished grid
; kept or will clear everything on retry).
sd_bt:
        ; node budget: bound the worst case of a pathological search
        ld      hl, (SD_BTNT)
        inc     hl
        ld      (SD_BTNT), hl
        ld      de, (SD_NLIMIT)
        or      a
        sbc     hl, de
        jp      nc, sd_bt_nod
        ld      a, (SD_N)
        cp      b
        jp      z, sd_bt_full
        ; A pre-filled cell (a puzzle given in count mode) is fixed: its flags
        ; were marked by the scan, so just descend past it. In fill mode the
        ; grid starts empty and this never triggers.
        ld      a, b
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GRIDP)
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, sd_bt_open
        push    bc
        inc     b
        call    sd_bt
        pop     bc
        ret                             ; carry propagates unchanged
sd_bt_open:
        ld      a, b
        call    sd_cp_ix                ; IX = &CP[cell] (flag addresses)
        ld      c, 0
sd_bt_cand:
        ld      a, c
        ld      hl, SD_SZ
        cp      (hl)
        jp      nc, sd_bt_fail
        ld      e, a
        ld      d, 0
        ld      hl, (SD_ORDP)
        add     hl, de
        ld      a, (hl)
        ld      (SD_TV), a
        dec     a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, SD_BIT
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = bit mask of the candidate value
        ; test row, col, block: each entry word is an ADDRESS; load it into
        ; HL and test the two flag bytes behind it. Any set bit = "used".
        ld      a, (ix+0)
        ld      l, a
        ld      a, (ix+1)
        ld      h, a                    ; HL = &row word
        ld      a, (hl)
        and     e
        jp      nz, sd_bt_next
        inc     hl
        ld      a, (hl)
        and     d
        jp      nz, sd_bt_next
        ld      a, (ix+2)
        ld      l, a
        ld      a, (ix+3)
        ld      h, a                    ; HL = &col word
        ld      a, (hl)
        and     e
        jp      nz, sd_bt_next
        inc     hl
        ld      a, (hl)
        and     d
        jp      nz, sd_bt_next
        ld      a, (ix+4)
        ld      l, a
        ld      a, (ix+5)
        ld      h, a                    ; HL = &block word
        ld      a, (hl)
        and     e
        jp      nz, sd_bt_next
        inc     hl
        ld      a, (hl)
        and     d
        jp      nz, sd_bt_next
        ; place: set the three flag bits and the grid cell. Uniform pattern:
        ; reload the word address from the entry, OR the low mask byte into
        ; the low flag byte, then the high mask byte into the high byte.
        ld      a, (ix+4)
        ld      l, a
        ld      a, (ix+5)
        ld      h, a                    ; HL = &block word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ld      a, (ix+2)
        ld      l, a
        ld      a, (ix+3)
        ld      h, a                    ; HL = &col word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ld      a, (ix+0)
        ld      l, a
        ld      a, (ix+1)
        ld      h, a                    ; HL = &row word
        ld      a, (hl)
        or      e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        or      d
        ld      (hl), a
        ld      a, (SD_TV)
        push    af
        ld      a, b
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GRIDP)
        add     hl, de
        pop     af
        ld      (hl), a
        push    af                      ; candidate: recursion clobbers SD_TV
        push    ix                      ; the callee reloads IX per node
        push    bc
        inc     b
        inc     c
        call    sd_bt
        pop     bc
        pop     ix
        jr      c, sd_bt_stop
        pop     af
        ld      (SD_TV), a              ; our candidate back for the undo
        dec     a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, SD_BIT
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; reload the mask: recursion clobbered DE
        ; undo: XOR clears exactly our bit (same uniform address dance,
        ; low mask byte on the low flag byte, then the high one)
        ld      a, (ix+0)
        ld      l, a
        ld      a, (ix+1)
        ld      h, a                    ; HL = &row word
        ld      a, (hl)
        xor     e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        xor     d
        ld      (hl), a
        ld      a, (ix+2)
        ld      l, a
        ld      a, (ix+3)
        ld      h, a                    ; HL = &col word
        ld      a, (hl)
        xor     e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        xor     d
        ld      (hl), a
        ld      a, (ix+4)
        ld      l, a
        ld      a, (ix+5)
        ld      h, a                    ; HL = &block word
        ld      a, (hl)
        xor     e
        ld      (hl), a
        inc     hl
        ld      a, (hl)
        xor     d
        ld      (hl), a
        ld      a, b
        ld      e, a
        ld      d, 0
        ld      hl, (SD_GRIDP)
        add     hl, de
        ld      (hl), 0
sd_bt_next:
        inc     c
        jp      sd_bt_cand
sd_bt_fail:
        or      a
        ret
sd_bt_stop:
        pop     af                      ; discard the saved candidate
        scf
        ret
sd_bt_nod:
        ld      a, 1
        ld      (SD_ABORT), a
        scf
        ret
sd_bt_full:
        ld      a, (SD_MODE)
        or      a
        jr      nz, sd_bt_fc
        scf
        ret
sd_bt_fc:
        ld      hl, SD_SCOUNT
        inc     (hl)
        ld      a, (hl)
        cp      2
        jr      c, sd_bt_fm
        scf
        ret
sd_bt_fm:
        or      a
        ret

; ------------------------------------------------------------------ data --
sd_s_mtitle:    defm    "S U D O K U"
        defb    0
sd_s_dtitle:    defm    "DIFFICULTY"
        defb    0
sd_s_mhelp:     defm    "ARROWS + ENTER, Q QUITS"
        defb    0
sd_s_board:     defm    "SUDOKU"
        defb    0
sd_s_clues:     defm    "  CLUES"
        defb    0
sd_s_help:      defm    "ARROWS MOVE  1-9 SET  0 ERASE  R NEW  Q QUIT"
        defb    0
sd_s_solved:    defm    " SOLVED! PRESS R FOR A NEW PUZZLE "
        defb    0
sd_s_gen:       defm    "GENERATING..."
        defb    0
sd_s_fixed:     defm    "FIXED CELL - PICK AN EMPTY ONE"
        defb    0
sd_s_range:     defm    "OUT OF RANGE"
        defb    0

sd_opt_size:    defw    sd_os0, sd_os1
sd_os0:         defm    "4 X 4"
        defb    0
sd_os1:         defm    "9 X 9"
        defb    0
sd_opt_diff:    defw    sd_od0, sd_od1, sd_od2
sd_od0:         defm    "TERRA  - EASY"
        defb    0
sd_od1:         defm    "SOLAR  - MEDIUM"
        defb    0
sd_od2:         defm    "GALAXY - HARD"
        defb    0
sd_dnames:      defw    sd_dn0, sd_dn1, sd_dn2
sd_dn0:         defm    "TERRA"
        defb    0
sd_dn1:         defm    "SOLAR"
        defb    0
sd_dn2:         defm    "GALAXY"
        defb    0

; digit colors for values 1..9 (RGB332)
sd_dcolor:      defb    GAME_COLOR_BLUE, GAME_COLOR_GREEN, GAME_COLOR_CYAN
        defb    GAME_COLOR_RED, GAME_COLOR_MAGENTA, GAME_COLOR_ORANGE
        defb    GAME_COLOR_YELLOW, GAME_COLOR_GRAY, GAME_COLOR_WHITE

; clue targets: 4x4 easy/medium/hard, then 9x9
sd_targets:     defb    8, 6, 5, 40, 31, 25

; generator budgets. Node limits bound each search; SD_DIG_TICKS bounds the
; whole dig in 100 Hz ticks (6 s wall clock) as the last-resort stop: it ends
; the dig with a still-unique puzzle that carries a few extra clues.
SD_COUNT_NODES: equ     1500
SD_FILL_NODES:  equ     60000
SD_DIG_TICKS:   equ     800             ; dig deadline: 800 ticks = 8 s @ 100 Hz

; glyph tables. Index: 0 dash, 1 bar, 2 cross, 3 double dash, 4 double bar,
; 5-8 corners TL/TR/BL/BR, 9-14 tees, 15-16 half crosses, 17-19 crosses
sd_glyph_gpu:   defb    0xC4, 0xB3, 0xC5, 0xCD, 0xBA
        defb    0xC9, 0xBB, 0xC8, 0xBC
        defb    0xCC, 0xB9, 0xD1, 0xCB, 0xCF, 0xCA
        defb    0xC7, 0xB6
        defb    0xD8, 0xD7, 0xCE
sd_glyph_ser:   defb    '-', '|', '+', '-', '|'
        defb    '+', '+', '+', '+'
        defb    '+', '+', '+', '+', '+', '+'
        defb    '+', '+'
        defb    '+', '+', '+'

; natural candidate order for the dig solver
SD_NAT:         defb    1, 2, 3, 4, 5, 6, 7, 8, 9

; ------------------------------------------------------------- app state --
; Zeros at load; everything is re-initialized per game, so R restarts
; cleanly from any state.
SD_SZ:          defb    0               ; 4 or 9
SD_BW:          defb    0               ; block width: 2 or 3
SD_N:           defb    0               ; SZ*SZ
SD_DIFF:        defb    0               ; difficulty index 0..2
SD_TARGET:      defb    0               ; clue target
SD_NCLUES:      defb    0               ; clues in the current puzzle
SD_CURX:        defb    0
SD_CURY:        defb    0
SD_PX:          defb    0               ; previous cursor cell
SD_PY:          defb    0
SD_BX:          defb    0               ; board origin column
SD_BY:          defb    0               ; board origin row
SD_STATE:       defb    0               ; 0 playing, 1 solved
SD_MSEL:        defb    0
SD_MN:          defb    0               ; menu option count
SD_LFLAG:       defb    0
SD_TK:          defb    0               ; last key
SD_MODE:        defb    0               ; sd_bt: 0 fill, 1 count
SD_SCOUNT:      defb    0               ; solutions found (cap 2)
SD_TS:          defb    0               ; draw cell row in
SD_TH:          defb    0               ; hkind / cell screen row
SD_TV:          defb    0               ; candidate/current value
SD_TR:          defb    0
SD_TC:          defb    0
SD_S:           defb    0               ; draw_all separator row counter ? seprow
                                                ; and digitrow clobber T1 as their own
                                                ; column cursor, so s needs a home T1
                                                ; never touches
SD_T1:          defb    0
SD_T2:          defb    0
SD_T3:          defb    0               ; draw cell col in
SD_T4:          defb    0
SD_T5:          defb    0
SD_T6:          defb    0
SD_T7:          defb    0
SD_T8:          defb    0
SD_T9:          defb    0
SD_T10:         defb    0
SD_GLYPHP:      defw    0
SD_MTAB:        defw    0
SD_GRIDP:       defw    0
SD_ORDP:        defw    0
SD_GRID:        defs    81
SD_SOL:         defs    81
SD_GIVEN:       defs    81
SD_POS:         defs    81
SD_WGRID:       defs    81
SD_PR9:         defs    9
SD_PROW:        defs    81
SD_PCOL:        defs    81
SD_PBLK:        defs    81
SD_RUSE:        defs    18              ; 9 words: bit (v-1) = value v used in row
SD_CUSE:        defs    18              ;   ... in column
SD_BUSE:        defs    18              ;   ... in block
SD_USE_END:
SD_ORD:         defs    9
SD_BIT:         defw    1, 2, 4, 8, 16, 32, 64, 128, 256
SD_CP:          defs    81 * 6          ; per cell: &RUSE[row], &CUSE[col], &BUSE[blk]
SD_BTNT:        defs    2               ; search node counter (word)
SD_NLIMIT:      defs    2               ; node budget (word)
SD_ABORT:       defb    0               ; last search hit its node budget
SD_GFTRY:       defb    0               ; fill attempts left before fallback
SD_T0:          defs    2               ; dig deadline: start tick
SD_DLIM:        defs    2               ; dig deadline: allowed ticks

        ; The library follows the application inside the same payload so the
        ; Z8AP entry (offset 0) is the app's own first instruction.
        include "/SRC/APPS/GAMELIB.ASM"
