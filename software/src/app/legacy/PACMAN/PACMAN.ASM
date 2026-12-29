; PACMAN -?maze chase on a 56x27 layout (screen columns 12-67, rows 1-27,
; centered on the 80x30 GPU screen). Arrow keys or WASD steer, P pauses,
; Q quits. Four ghosts leave the house on staggered timers, chase
; with a 25% random factor, and turn frightened for 400 ticks when a power
; pellet is eaten. No filesystem access anywhere.
;
; Maze coordinates are 0..55 x 0..26 within MAZE; cell (x,y) is at
; MAZE + y*56 + x. Screen cell = (PM_X0 + x, PM_Y0 + y).

PM_X0                   equ 12
PM_Y0                   equ 1
PM_MW                   equ 56
PM_MH                   equ 27

; Speeds are per horizontal step; the text cells are 8x16, so vertical steps
; take twice the interval (see the aspect pacing in pm_loop / pm_ghosts_move).
PAC_DELAY               equ 4                   ; pac moves every 4 ticks
GH_DELAY_BASE           equ 5                   ; ghosts move every 5+ ticks
FR_TICKS                equ 400                 ; frightened duration

ST_HIDDEN               equ 0
ST_NORMAL               equ 1
ST_FRIGHT               equ 2
ST_EXITING              equ 3

        include "/COMMON/ABI.INC"
        include "/COMMON/ERRORS.INC"
        include "/COMMON/HW.INC"

        org     APP_LOAD_BASE

pacman_main:
        call    g_boot
        call    pm_start_game
        ld      a, 'I'                  ; debug: level loaded
        call    g_dbg
        ld      a, 'L'                  ; debug: entering main loop
        call    g_dbg
pm_loop:
        call    pm_poll_keys
        ld      a, 1
        call    g_wait
        call    pm_release_tick
        ld      hl, PM_PCNT
        dec     (hl)
        jr      nz, pm_ghost_tick
        ld      a, PAC_DELAY
        ld      (hl), a
        call    pm_pac_move
        ; Aspect pacing: the text cells are 8x16, so a vertical step covers
        ; twice the pixels of a horizontal one ? hold vertical steps twice
        ; as long to keep pac's visual speed even on both axes. PM_DIR is
        ; the direction of the move just made.
        ld      a, (PM_DIR)
        cp      GAME_DIR_LEFT           ; 3=LEFT, 4=RIGHT: horizontal
        ld      a, PAC_DELAY            ; flags survive ld a, n
        jr      nc, pm_pac_pace
        add     a, a                    ; UP/DOWN: twice the interval
pm_pac_pace:
        ld      (PM_PCNT), a
        call    pm_check_collision
        jp      c, pm_dead
pm_ghost_tick:
        ld      hl, PM_GCNT
        dec     (hl)
        jr      nz, pm_fright_tick
        ld      a, (PM_GDELAY)
        ld      (hl), a
        call    pm_ghosts_move
        call    pm_check_collision
        jp      c, pm_dead
pm_fright_tick:
        ld      a, (PM_FRT)
        or      a
        jr      z, pm_loop
        ld      hl, PM_FRT
        dec     (hl)
        jr      nz, pm_loop
        call    pm_unfrighten
        jp      pm_loop

; ---- input ---------------------------------------------------------------

pm_poll_keys:
        call    g_key
        ret     nc
        cp      GAME_DIR_RIGHT + 1
        jr      c, pm_poll_dir
        cp      'q'
        jp      z, g_exit
        cp      'Q'
        jp      z, g_exit
        cp      'p'
        jr      z, pm_poll_pause
        cp      'P'
        jr      z, pm_poll_pause
        ret
pm_poll_dir:
        ld      (PM_QDIR), a
        ret
pm_poll_pause:
        ld      a, 1
        ld      (PM_PAUSED), a
        ld      hl, pm_text_paused
        call    pm_msg
pm_poll_wait:
        call    g_key
        jr      nc, pm_poll_idle
        cp      'q'
        jp      z, g_exit
        cp      'Q'
        jp      z, g_exit
        cp      'p'
        jr      z, pm_poll_resume
        cp      'P'
        jr      z, pm_poll_resume
pm_poll_idle:
        ld      a, 1
        call    g_wait
        jr      pm_poll_wait
pm_poll_resume:
        xor     a
        ld      (PM_PAUSED), a
        ld      hl, pm_spaces
        ld      b, PM_X0
        ld      c, 29
        ld      de, PM_MW
        call    g_cells
        ret

; ---- pac -----------------------------------------------------------------

pm_pac_move:
        push    af
        ld      a, '.'                  ; debug: one pac step
        call    g_dbg
        pop     af
        ld      a, (PM_QDIR)
        or      a
        jr      z, pm_pac_current
        ld      a, (PM_DIR)
        ld      (PM_SAVED), a
        ld      a, (PM_QDIR)
        ld      (PM_DIR), a
        call    pm_pac_try
        jr      c, pm_pac_eat
        ld      a, (PM_SAVED)
        ld      (PM_DIR), a
pm_pac_current:
        ld      a, (PM_DIR)
        or      a
        ret     z
        call    pm_pac_try
        ret     nc
pm_pac_eat:
        ld      a, (PM_PY)
        ld      b, a
        ld      a, (PM_PX)
        call    pm_celladdr
        ld      a, (hl)
        cp      '.'
        jr      z, pm_eat_dot
        cp      'o'
        jr      z, pm_eat_pellet
        ret
pm_eat_dot:
        ld      (hl), ' '
        ld      hl, (PM_DOTS)
        dec     hl
        ld      (PM_DOTS), hl
        ld      hl, (PM_SCORE)
        ld      de, 10
        add     hl, de
        ld      (PM_SCORE), hl
        call    pm_hud
        jp      pm_check_clear
pm_eat_pellet:
        ld      (hl), ' '
        ld      hl, (PM_DOTS)
        dec     hl
        ld      (PM_DOTS), hl
        ld      hl, (PM_SCORE)
        ld      de, 50
        add     hl, de
        ld      (PM_SCORE), hl
        ld      hl, FR_TICKS
        ld      (PM_FRT), hl
        xor     a
        ld      (PM_CHAIN), a
        ld      b, 0
pm_eat_scare:
        ld      e, b
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        cp      ST_NORMAL
        jr      nz, pm_eat_next
        ld      a, ST_FRIGHT
        ld      (hl), a
pm_eat_next:
        inc     b
        ld      a, b
        cp      4
        jr      c, pm_eat_scare
        call    pm_hud
        jp      pm_check_clear

; Try one step in PM_DIR. Carry set = moved; PM_POLDIR tracks the heading
; shown on screen.
pm_pac_try:
        ld      a, (PM_DIR)
        ld      (PM_POLDIR), a
        ld      c, a
        ld      b, 0
        ld      hl, pm_dx
        add     hl, bc
        ld      a, (hl)
        ld      (PM_TMPX), a
        ld      hl, pm_dy
        add     hl, bc
        ld      a, (hl)
        ld      (PM_TMPY), a
        ld      a, (PM_PX)
        ld      hl, PM_TMPX
        add     a, (hl)
        ld      (PM_NX), a
        ld      a, (PM_PY)
        ld      hl, PM_TMPY
        add     a, (hl)
        ld      (PM_NY), a
        ld      a, (PM_NY)
        ld      b, a
        ld      a, (PM_NX)
        call    pm_passable
        ret     nc
        ; Move pac's logical position FIRST, then repaint both cells.
        ; pm_draw_cell picks the glyph from PM_PX/PM_PY, so repainting the
        ; old cell while pac is still logically there draws pac onto its
        ; own previous cell ? the pac trail. With the move done first, the
        ; old-cell redraw falls through to the underlying maze character.
        ld      a, (PM_PX)
        ld      (PM_TMPX), a            ; old x (TMPX is free: delta already consumed)
        ld      a, (PM_PY)
        ld      (PM_SAVED), a           ; old y (SAVED is free past direction logic)
        ld      a, (PM_NX)
        ld      (PM_PX), a
        ld      a, (PM_NY)
        ld      (PM_PY), a
        ld      a, (PM_SAVED)
        ld      b, a
        ld      a, (PM_TMPX)
        call    pm_draw_cell            ; old cell: underlying char now
        ld      a, (PM_PY)
        ld      b, a
        ld      a, (PM_PX)
        call    pm_draw_cell            ; new cell: pac
        scf
        ret

; ---- ghosts --------------------------------------------------------------

pm_ghosts_move:
        xor     a
        ld      (PM_GIDX), a
pm_gm_loop:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, pm_gm_next
        ; Aspect pacing: the cells are 8x16, so a vertical step covers
        ; twice the pixels of a horizontal one. All ghosts share one clock,
        ; so while a ghost travels vertically it moves only on every other
        ; fire, via its own PM_GSKIP toggle.
        push    hl
        ld      hl, PM_GDIR
        add     hl, de
        ld      a, (hl)
        cp      GAME_DIR_LEFT           ; 3=LEFT, 4=RIGHT: horizontal
        pop     hl
        jr      nc, pm_gm_go
        push    hl
        ld      hl, PM_GSKIP
        add     hl, de
        ld      a, (hl)
        xor     1
        ld      (hl), a
        pop     hl
        or      a
        jr      nz, pm_gm_next          ; odd fire: this ghost stands still
pm_gm_go:
        ld      a, (hl)
        cp      ST_EXITING
        jr      z, pm_gm_exit
        cp      ST_FRIGHT
        jr      z, pm_gm_fright
        xor     a
        ld      (PM_MODE), a            ; chase
        call    pm_ghost_step
        jr      pm_gm_next
pm_gm_fright:
        ld      a, (PM_FRT)
        rrca
        jr      c, pm_gm_next           ; frightened ghosts move every other turn
        ld      a, 1
        ld      (PM_MODE), a            ; flee
        call    pm_ghost_step
        jr      pm_gm_next
pm_gm_exit:
        call    pm_ghost_exit
pm_gm_next:
        ld      a, (PM_GIDX)
        inc     a
        ld      (PM_GIDX), a
        cp      4
        jr      c, pm_gm_loop
        ret

; One normal/frightened move for the ghost indexed by PM_GIDX.
pm_ghost_step:
        call    pm_ghost_load
        xor     a
        ld      (PM_BITS), a
        ld      c, 1
pm_gs_scan:
        push    bc
        call    pm_ghost_cand
        pop     bc
        jr      nc, pm_gs_next
        push    bc
        ld      hl, pm_bit
        ld      b, 0
        add     hl, bc
        pop     bc
        ld      a, (hl)
        ld      e, a
        ld      a, (PM_BITS)
        or      e
        ld      (PM_BITS), a
pm_gs_next:
        inc     c
        ld      a, c
        cp      5
        jr      nz, pm_gs_scan
        ld      a, (PM_BITS)
        or      a
        jr      nz, pm_gs_have
        ld      a, (PM_GCD)             ; dead end: reverse
        call    pm_oppo
        ld      (PM_NDIR), a
        jp pm_gs_apply
pm_gs_have:
        call    g_rand
        and     3
        jr      z, pm_gs_random
        jr      pm_gs_best
pm_gs_random:
        xor     a
        ld      (PM_CNT), a
        ld      c, 1
pm_gs_r1:
        push    bc
        ld      hl, pm_bit
        ld      b, 0
        add     hl, bc
        ld      a, (PM_BITS)
        and     (hl)
        pop     bc
        jr      z, pm_gs_r2
        ld      a, (PM_CNT)
        inc     a
        ld      (PM_CNT), a
pm_gs_r2:
        inc     c
        ld      a, c
        cp      5
        jr      nz, pm_gs_r1
        call    g_rand
        ld      e, a
        ld      a, (PM_CNT)
        ld      c, a
        ld      a, e
        call    pm_mod
        ld      (PM_CNT), a             ; candidates still to skip
        ld      c, 1
pm_gs_r3:
        push    bc
        ld      hl, pm_bit
        ld      b, 0
        add     hl, bc
        ld      a, (PM_BITS)
        and     (hl)
        pop     bc
        jr      z, pm_gs_r5
        ld      a, (PM_CNT)
        or      a
        jr      z, pm_gs_rpick
        dec     a
        ld      (PM_CNT), a
        jr      pm_gs_r5
pm_gs_rpick:
        ld      a, c
        ld      (PM_NDIR), a
        jp pm_gs_apply
pm_gs_r5:
        inc     c
        ld      a, c
        cp      5
        jr      nz, pm_gs_r3
        ld      a, 1
        ld      (PM_NDIR), a
        jp pm_gs_apply
pm_gs_best:
        ld      a, 200
        ld      (PM_BESTD), a
        xor     a
        ld      (PM_HAVE), a
        ld      c, 1
pm_gs_b1:
        push    bc
        ld      hl, pm_bit
        ld      b, 0
        add     hl, bc
        ld      a, (PM_BITS)
        and     (hl)
        pop     bc
        jr      z, pm_gs_b4
        push    bc
        ld      hl, pm_dx
        ld      b, 0
        add     hl, bc
        ld      a, (PM_GCX)
        add     a, (hl)
        ld      (PM_NX), a
        ld      hl, pm_dy
        add     hl, bc
        ld      a, (PM_GCY)
        add     a, (hl)
        ld      (PM_NY), a
        call    pm_dist_to_pac
        pop     bc
        ld      e, a
        ld      a, (PM_MODE)
        or      a
        jr      z, pm_gs_chase
        ld      a, (PM_HAVE)
        or      a
        jr      z, pm_gs_btake
        ld      a, (PM_BESTD)
        cp      e
        jr      c, pm_gs_btake          ; found a farther cell
        jr      pm_gs_b4
pm_gs_chase:
        ld      a, (PM_HAVE)
        or      a
        jr      z, pm_gs_btake
        ld      a, e
        ld      hl, PM_BESTD
        cp      (hl)
        jr      nc, pm_gs_b4            ; not closer than the best
pm_gs_btake:
        ld      a, e
        ld      (PM_BESTD), a
        ld      a, 1
        ld      (PM_HAVE), a
        ld      a, c
        ld      (PM_NDIR), a
pm_gs_b4:
        inc     c
        ld      a, c
        cp      5
        jr      nz, pm_gs_b1
pm_gs_apply:
        call    pm_ghost_apply
        ret

; C = candidate direction. Carry set when the cell ahead is open and the
; direction is not the reverse heading.
pm_ghost_cand:
        push    bc
        ld      a, c
        call    pm_oppo
        ld      b, a
        ld      a, (PM_GCD)
        cp      b
        pop     bc
        ret     z
        push    bc
        ld      hl, pm_dx
        ld      b, 0
        add     hl, bc
        ld      a, (PM_GCX)
        add     a, (hl)
        ld      (PM_NX), a
        ld      hl, pm_dy
        add     hl, bc
        ld      a, (PM_GCY)
        add     a, (hl)
        ld      (PM_NY), a
        pop     bc
        ld      a, (PM_NY)
        ld      b, a
        ld      a, (PM_NX)
        call    pm_passable
        ret

; Redraw the old cell, apply PM_NDIR, redraw the new one. The ghost's
; logical position moves FIRST (same rule as pm_pac_try): repainting the
; old cell while the ghost is still logically there would draw the ghost
; onto its own previous cell ? the ghost trail.
pm_ghost_apply:
        ld      a, (PM_GCX)
        ld      (PM_NX), a              ; old x (NX/NY are free past the candidate scan)
        ld      a, (PM_GCY)
        ld      (PM_NY), a              ; old y
        ld      a, (PM_NDIR)
        ld      c, a
        ld      b, 0
        ld      hl, pm_dx
        add     hl, bc
        ld      a, (PM_GCX)
        add     a, (hl)
        ld      (PM_GCX), a
        ld      hl, pm_dy
        add     hl, bc
        ld      a, (PM_GCY)
        add     a, (hl)
        ld      (PM_GCY), a
        ld      a, (PM_NDIR)
        ld      (PM_GCD), a             ; remember the heading actually taken:
        call    pm_ghost_store          ; GDIR feeds the no-reverse filter
        ld      a, (PM_NY)
        ld      b, a
        ld      a, (PM_NX)
        call    pm_draw_cell            ; old cell: underlying char now
        ld      a, (PM_GCY)
        ld      b, a
        ld      a, (PM_GCX)
        call    pm_draw_cell            ; new cell: ghost
        ret

; House exit steering: line up on column 27, climb through the door
; (row 12), then switch to normal with a random horizontal heading on
; row 11.
pm_ghost_exit:
        call    pm_ghost_load
        ld      a, (PM_GCY)
        cp      12
        jr      c, pm_ge_door
        ld      a, (PM_GCX)
        cp      27
        jr      z, pm_ge_up
        jr      c, pm_ge_right
        ld      a, GAME_DIR_LEFT
        jr      pm_ge_go
pm_ge_right:
        ld      a, GAME_DIR_RIGHT
        jr      pm_ge_go
pm_ge_up:
        ld      a, GAME_DIR_UP
pm_ge_go:
        ld      (PM_NDIR), a
        jr      pm_ghost_apply
pm_ge_door:
        ld      a, (PM_GCY)
        cp      11
        jr      nz, pm_ge_up
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, ST_NORMAL
        ld      (hl), a
        call    g_rand
        and     1
        jr      z, pm_ge_left0
        ld      a, GAME_DIR_RIGHT
        jr      pm_ge_set0
pm_ge_left0:
        ld      a, GAME_DIR_LEFT
pm_ge_set0:
        ld      (PM_GCD), a
        call    pm_ghost_store
        ret

pm_ghost_load:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        ld      (PM_GCX), a
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        ld      (PM_GCY), a
        ld      hl, PM_GDIR
        add     hl, de
        ld      a, (hl)
        ld      (PM_GCD), a
        ret

pm_ghost_store:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GX
        add     hl, de
        ld      a, (PM_GCX)
        ld      (hl), a
        ld      hl, PM_GY
        add     hl, de
        ld      a, (PM_GCY)
        ld      (hl), a
        ld      hl, PM_GDIR
        add     hl, de
        ld      a, (PM_GCD)
        ld      (hl), a
        ret

pm_release_tick:
        xor     a
        ld      (PM_GIDX), a
pm_rt_loop:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        or      a
        jr      nz, pm_rt_next
        ld      hl, PM_GREL
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, pm_rt_next
        dec     a
        ld      (hl), a
        jr      nz, pm_rt_next
        ld      hl, PM_GST
        add     hl, de
        ld      a, ST_EXITING
        ld      (hl), a
pm_rt_next:
        ld      a, (PM_GIDX)
        inc     a
        ld      (PM_GIDX), a
        cp      4
        jr      c, pm_rt_loop
        ret

pm_unfrighten:
        xor     a
        ld      (PM_GIDX), a
pm_uf_loop:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        cp      ST_FRIGHT
        jr      nz, pm_uf_next
        ld      a, ST_NORMAL
        ld      (hl), a
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        ld      b, a
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        call    pm_draw_cell
pm_uf_next:
        ld      a, (PM_GIDX)
        inc     a
        ld      (PM_GIDX), a
        cp      4
        jr      c, pm_uf_loop
        ret

; Carry set on a deadly overlap; eating a frightened ghost resolves it here.
pm_check_collision:
        xor     a
        ld      (PM_GIDX), a
pm_cc_loop:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, pm_cc_next
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        ld      hl, PM_PX
        cp      (hl)
        jr      nz, pm_cc_next
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        ld      hl, PM_PY
        cp      (hl)
        jr      nz, pm_cc_next
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        cp      ST_FRIGHT
        jr      z, pm_cc_eat
        scf
        ret
pm_cc_eat:
        ld      a, (PM_CHAIN)
        ld      e, a
        ld      d, 0
        ld      hl, pm_eat_scores
        add     hl, de
        add     hl, de                  ; word table indexed by chain
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ld      hl, (PM_SCORE)
        add     hl, de
        ld      (PM_SCORE), hl
        ld      a, (PM_CHAIN)
        cp      3
        jr      nc, pm_cc_nochain
        inc     a
        ld      (PM_CHAIN), a
pm_cc_nochain:
        ld      a, (PM_GIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, ST_HIDDEN
        ld      (hl), a
        ld      hl, PM_GREL
        add     hl, de
        ld      a, 151
        ld      (hl), a
        ld      hl, PM_GX
        add     hl, de
        ld      a, 27
        ld      (hl), a
        ld      hl, PM_GY
        add     hl, de
        ld      a, 13
        ld      (hl), a
        ld      a, 13
        ld      b, a
        ld      a, 27
        call    pm_draw_cell
        call    pm_hud
        or      a
        ret
pm_cc_next:
        ld      a, (PM_GIDX)
        inc     a
        ld      (PM_GIDX), a
        cp      4
        jp      c, pm_cc_loop
        or      a
        ret

pm_dist_to_pac:
        ld      a, (PM_NX)
        ld      hl, PM_PX
        sub     (hl)
        jp      m, pm_d_neg
        ld      e, a
        jr      pm_d_y
pm_d_neg:
        neg
        ld      e, a
pm_d_y:
        ld      a, (PM_NY)
        ld      hl, PM_PY
        sub     (hl)
        jp      m, pm_d_neg2
        jr      pm_d_add
pm_d_neg2:
        neg
pm_d_add:
        add     a, e
        ret

; ---- presentation --------------------------------------------------------

; A = x, B = y (maze coords): entity overlay or the underlying maze char.
pm_draw_cell:
        push    af
        push    bc
        push    de
        push    hl
        ld      c, b
        ld      b, a
        ld      a, (PM_PX)
        cp      b
        jr      nz, pm_dc_ghosts
        ld      a, (PM_PY)
        cp      c
        jr      nz, pm_dc_ghosts
        ld      hl, pm_pac_ch
        ld      a, (PM_POLDIR)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      e, (hl)
        ld      d, GAME_COLOR_YELLOW
        call    pm_style_cell
        jr      pm_dc_done
pm_dc_ghosts:
        xor     a
        ld      (PM_DIDX), a
pm_dc_gl:
        ld      a, (PM_DIDX)
        ld      e, a
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, pm_dc_gnext
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        cp      b
        jr      nz, pm_dc_gnext
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        cp      c
        jr      nz, pm_dc_gnext
        push    de                      ; save the ghost index
        ld      hl, pm_gh_ch
        add     hl, de
        ld      a, (hl)
        ld      (PM_TMPX), a            ; glyph
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        cp      ST_FRIGHT
        jr      z, pm_dc_fright
        ld      hl, pm_gh_col
        add     hl, de
        ld      a, (hl)
        jr      pm_dc_havestyle
pm_dc_fright:
        ld      a, GAME_COLOR_WHITE
pm_dc_havestyle:
        pop     de
        ld      d, a                    ; D = color
        ld      a, (PM_TMPX)
        ld      e, a                    ; E = glyph
        call    pm_style_cell
        jr      pm_dc_done
pm_dc_gnext:
        ld      a, (PM_DIDX)
        inc     a
        ld      (PM_DIDX), a
        cp      4
        jr      c, pm_dc_gl
        push    bc
        ld      a, b
        ld      b, c
        call    pm_celladdr
        pop     bc
        ld      e, (hl)
        ld      d, GAME_COLOR_BLUE
        ld      a, e
        cp      '.'
        jr      z, pm_dc_dot
        cp      'o'
        jr      z, pm_dc_dot
        jr      pm_dc_under
pm_dc_dot:
        ld      d, GAME_COLOR_WHITE
pm_dc_under:
        call    pm_style_cell
pm_dc_done:
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; D = RGB332 color, E = character, B/C = maze x/y: style, then one cell.
pm_style_cell:
        push    bc
        push    de
        push    hl
        ld      a, e
        ld      (PM_TMPX), a            ; save the glyph
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        pop     hl
        pop     de
        pop     bc
        push    bc
        push    de
        push    hl
        ld      a, (PM_TMPX)
        ld      e, a
        ld      a, b
        add     a, PM_X0
        ld      b, a
        ld      a, c
        add     a, PM_Y0
        ld      c, a
        call    g_cell
        pop     hl
        pop     de
        pop     bc
        ret

pm_draw_board:
        ld      b, 0
pm_db_row:
        push    bc
        ld      a, b
        ld      (PM_TMPY), a
        call    pm_row_walls
        ld      d, GAME_COLOR_BLUE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        ld      hl, PM_ROW
        ld      a, (PM_TMPY)
        add     a, PM_Y0
        ld      c, a
        ld      b, PM_X0
        ld      de, PM_MW
        call    g_cells
        ld      d, GAME_COLOR_WHITE
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        call    g_style
        call    pm_row_dots
        pop     bc
        inc     b
        ld      a, b
        cp      PM_MH
        jr      c, pm_db_row
        ret

pm_row_walls:
        ld      hl, PM_ROW
        ld      c, 0
pm_rw_loop:
        push    hl
        push    bc
        ld      a, (PM_TMPY)
        ld      b, a
        ld      a, c
        call    pm_celladdr
        ld      a, (hl)
        pop     bc
        pop     hl
        cp      '#'
        jr      z, pm_rw_wall
        cp      '-'
        ld      a, ' '
        jr      nz, pm_rw_put
        ld      a, '-'                  ; the house door stays visible
        jr      pm_rw_put
pm_rw_wall:
        ld      a, '#'
pm_rw_put:
        ld      (hl), a
        inc     hl
        inc     c
        ld      a, c
        cp      PM_MW
        jr      c, pm_rw_loop
        ret

pm_row_dots:
        ld      c, 0
pm_rd_loop:
        push    bc
        ld      a, (PM_TMPY)
        ld      b, a
        ld      a, c
        call    pm_celladdr
        ld      a, (hl)
        pop     bc
        cp      '.'
        jr      z, pm_rd_dot
        cp      'o'
        jr      nz, pm_rd_next
        ld      e, 'o'
        jr      pm_rd_draw
pm_rd_dot:
        ld      e, '.'
pm_rd_draw:
        ; Paint only the dot cells; everything else keeps the wall pass's
        ; glyph (the old second g_cells row wrote spaces over the walls).
        push    bc
        ld      a, c
        add     a, PM_X0
        ld      b, a
        ld      a, (PM_TMPY)
        add     a, PM_Y0
        ld      c, a
        call    g_cell
        pop     bc
pm_rd_next:
        inc     c
        ld      a, c
        cp      PM_MW
        jr      c, pm_rd_loop
        ret

pm_hud:
        call    pm_style_hud
        ld      hl, (PM_SCORE)
        ld      de, (PM_HI)
        or      a
        sbc     hl, de
        jr      c, pm_hud_nohi
        ld      hl, (PM_SCORE)
        ld      (PM_HI), hl
pm_hud_nohi:
        ld      hl, pm_text_score
        ld      b, 0
        ld      c, 0
        call    g_puts_at
        ld      hl, (PM_SCORE)
        ld      b, 6
        ld      c, 0
        call    g_dec16
        ld      hl, pm_text_hi
        ld      b, 14
        ld      c, 0
        call    g_puts_at
        ld      hl, (PM_HI)
        ld      b, 17
        ld      c, 0
        call    g_dec16
        ld      hl, pm_text_lv
        ld      b, 24
        ld      c, 0
        call    g_puts_at
        ld      a, (PM_LEVEL)
        add     a, '0'
        ld      e, a
        ld      b, 27
        ld      c, 0
        call    g_cell
        ; Wipe the lives field first: drawing N glyphs over a wider past
        ; field leaves stale '@'s when the count drops (3 lives -> '@@ ').
        ld      b, 31
pm_hud_wipe:
        push    bc
        ld      e, ' '
        ld      c, 0
        call    g_cell
        pop     bc
        inc     b
        ld      a, b
        cp      34
        jr      c, pm_hud_wipe
        ld      a, (PM_LIVES)
        or      a
        ret     z                       ; 0 lives: draw none (dec wraps to 255)
        ld      (PM_TMPY), a
        ld      b, 31
        ld      c, 0
pm_hud_life:
        push    bc
        ld      e, '@'
        call    g_cell
        pop     bc
        inc     b
        ld      a, (PM_TMPY)
        dec     a
        ld      (PM_TMPY), a
        jr      nz, pm_hud_life
        ret

; HL = message text: wipe row 23 under the board, then print.
pm_msg:
        push    hl
        ld      hl, pm_spaces
        ld      b, PM_X0
        ld      c, 29
        ld      de, PM_MW
        call    g_cells
        pop     hl
        ld      b, PM_X0
        ld      c, 29
        jp      g_puts_at

pm_dead:
        push    af
        ld      a, '!'                  ; debug: death path entered
        call    g_dbg
        pop     af
        ; Scrub the death scene before anyone teleports. The killing ghost
        ; overlaps pac, so the shared cell shows a pac glyph, and every
        ; living ghost shows its glyph at its own cell; the respawn below
        ; teleports everyone without repainting where they came from, so
        ; those glyphs would sit on the board forever (the "pac tail").
        ; Save every vacated cell on the stack, hide everyone, then repaint
        ; each one: with pac parked at x=255 and all ghosts hidden,
        ; pm_draw_cell falls through to the underlying maze character.
        ld      a, (PM_PX)
        push    af                      ; death cell x (repainted last)
        ld      a, (PM_PY)
        push    af                      ; death cell y
        ld      a, 255
        ld      (PM_PX), a              ; park pac off-board
        ld      b, 0                    ; ghost index
        ld      c, 0                    ; saved ghost cells
pm_dead_gh:
        ld      e, b
        ld      d, 0
        ld      hl, PM_GST
        add     hl, de
        ld      a, (hl)
        or      a
        jr      z, pm_dead_ghn          ; already hidden: nothing on screen
        xor     a
        ld      (hl), a                 ; hide: its cell becomes scrubbable
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        push    af
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        push    af
        inc     c
pm_dead_ghn:
        inc     b
        ld      a, b
        cp      4
        jr      c, pm_dead_gh
pm_dead_rp:
        ld      a, c
        or      a
        jr      z, pm_dead_rpd
        dec     c
        pop     af
        ld      b, a                    ; y
        pop     af                      ; a = x: pm_draw_cell wants A=x, B=y
        call    pm_draw_cell
        jr      pm_dead_rp
pm_dead_rpd:
        pop     af
        ld      b, a                    ; death y
        pop     af                      ; death x
        call    pm_draw_cell
        ld      a, (PM_LIVES)
        dec     a
        ld      (PM_LIVES), a
        jr      nz, pm_dead_respawn
        call    pm_hud                  ; refresh lives (was stuck at @@@)
        ld      hl, pm_text_gover
        call    pm_msg
        ld      hl, (PM_SCORE)
        ld      b, 44
        ld      c, 29
        call    g_dec16
        ld      hl, pm_text_anykey
        ld      b, 50
        ld      c, 29
        call    g_puts_at
pm_dead_wait:
        call    g_key
        jr      nc, pm_dead_idle
        jp      g_exit
pm_dead_idle:
        ld      a, 1
        call    g_wait
        jr      pm_dead_wait
pm_dead_respawn:
        call    pm_style_hud
        ld      hl, pm_text_ouch
        call    pm_msg
        ld      a, 100
        call    g_wait
        call    pm_reset_entities
        jp      pm_loop                 ; pm_dead is jp-entered: no return
                                        ; address exists for a ret here

pm_check_clear:
        push    af
        ld      a, '+'                  ; debug: level-clear check reached
        call    g_dbg
        pop     af
        ld      hl, (PM_DOTS)
        ld      a, h
        or      l
        ret     nz
        call    pm_style_hud
        ld      hl, pm_text_clear
        call    pm_msg
        ld      a, 150
        call    g_wait
        ld      a, (PM_LEVEL)
        inc     a
        ld      (PM_LEVEL), a
        ld      a, (PM_GDELAY)
        cp      2
        jr      z, pm_clear_go
        dec     a
        ld      (PM_GDELAY), a
pm_clear_go:
        call    pm_load_level
        call    pm_reset_entities
        ret

; ---- setup ---------------------------------------------------------------

pm_start_game:
        xor     a
        ld      (PM_SCORE), a
        ld      (PM_SCORE + 1), a
        ld      (PM_HI), a
        ld      (PM_HI + 1), a
        ld      a, 1
        ld      (PM_LEVEL), a
        ld      a, 3
        ld      (PM_LIVES), a
        ld      a, GH_DELAY_BASE
        ld      (PM_GDELAY), a
        call    pm_load_level
        jp      pm_reset_entities

pm_load_level:
        ld      hl, pm_maze_text
        ld      de, MAZE
        ld      bc, PM_MW * PM_MH
        ldir
        xor     a
        ld      (PM_DOTS), a
        ld      (PM_DOTS + 1), a
        ld      hl, MAZE
        ld      bc, PM_MW * PM_MH
pm_ll_count:
        ld      a, (hl)
        cp      '.'
        jr      z, pm_ll_one
        cp      'o'
        jr      nz, pm_ll_next
pm_ll_one:
        ld      a, (PM_DOTS)
        inc     a
        ld      (PM_DOTS), a
        jr      nz, pm_ll_next
        ld      a, (PM_DOTS + 1)
        inc     a
        ld      (PM_DOTS + 1), a
pm_ll_next:
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, pm_ll_count
        ld      a, 27
        ld      b, 16
        call    pm_celladdr
        ld      (hl), ' '
        ld      hl, (PM_DOTS)
        dec     hl
        ld      (PM_DOTS), hl
        call    pm_draw_board
        call    pm_hud
        ret

pm_reset_entities:
        ld      a, 27
        ld      (PM_PX), a
        ld      a, 16
        ld      (PM_PY), a
        ld      a, GAME_DIR_LEFT
        ld      (PM_DIR), a
        ld      (PM_POLDIR), a
        xor     a
        ld      (PM_QDIR), a
        ld      (PM_MODE), a
        ld      (PM_CHAIN), a
        ld      (PM_FRT), a
        ld      (PM_FRT + 1), a
        ld      a, PAC_DELAY
        ld      (PM_PCNT), a
        ld      a, (PM_GDELAY)
        ld      (PM_GCNT), a
        ld      d, 0
        ld      b, 0
pm_re_gl:
        ld      e, b
        ld      hl, PM_GST
        add     hl, de
        ld      a, ST_HIDDEN
        ld      (hl), a
        ld      hl, pm_gh_x0
        add     hl, de
        ld      a, (hl)
        ld      hl, PM_GX
        add     hl, de
        ld      (hl), a
        ld      hl, pm_gh_y0
        add     hl, de
        ld      a, (hl)
        ld      hl, PM_GY
        add     hl, de
        ld      (hl), a
        xor     a
        ld      hl, PM_GDIR
        add     hl, de
        ld      (hl), a
        ld      hl, PM_GSKIP
        add     hl, de
        ld      (hl), a
        ld      hl, pm_gh_rel
        add     hl, de
        ld      a, (hl)
        ld      hl, PM_GREL
        add     hl, de
        ld      (hl), a
        inc     b
        ld      a, b
        cp      4
        jr      c, pm_re_gl
        call    pm_redraw_entities
        ld      hl, pm_text_ready
        call    pm_msg
        ret

pm_redraw_entities:
        ld      a, (PM_PY)
        ld      b, a
        ld      a, (PM_PX)
        call    pm_draw_cell
        ld      b, 0
pm_ra_gl:
        push    bc
        ld      a, b
        ld      (PM_GIDX), a
        ld      e, a
        ld      d, 0
        ld      hl, PM_GY
        add     hl, de
        ld      a, (hl)
        ld      b, a
        ld      hl, PM_GX
        add     hl, de
        ld      a, (hl)
        call    pm_draw_cell
        pop     bc
        inc     b
        ld      a, b
        cp      4
        jr      c, pm_ra_gl
        call    pm_hud
        ret

; ---- helpers -------------------------------------------------------------

pm_passable:
        call    pm_celladdr
        ld      a, (hl)
        cp      '#'
        ret     z
        cp      '-'
        scf
        ret     nz
        or      a
        ret

; A = x, B = y: HL = MAZE + y*56 + x.
pm_celladdr:
        ld      h, 0
        ld      l, b
        add     hl, hl
        add     hl, hl
        add     hl, hl          ; 8y
        push    hl
        add     hl, hl
        add     hl, hl
        add     hl, hl          ; 64y
        pop     de              ; 8y
        or      a
        sbc     hl, de          ; 56y
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      de, MAZE
        add     hl, de
        ret

; A = A mod C. Clobbers A and B.
pm_mod:
        ld      b, a
pm_mod_loop:
        ld      a, b
        cp      c
        ret     c
        sub     c
        ld      b, a
        jr      pm_mod_loop

; A = opposite direction. Clobbers A and E.
pm_oppo:
        ld      e, a
        cp      3
        ld      a, 3
        jr      c, pm_oppo_sub
        ld      a, 7
pm_oppo_sub:
        sub     e
        ret

; E = foreground color on black.
pm_style:
        ld      d, e
        ld      e, GAME_COLOR_BLACK
        ld      c, GPU_ATTR_NORMAL
        jp      g_style
pm_style_hud:
        ld      e, GAME_COLOR_WHITE
        jp      pm_style

; ---- data ----------------------------------------------------------------

pm_dx:          defb 0, 0, 0, -1, 1
pm_dy:          defb 0, -1, 1, 0, 0
pm_bit:         defb 0, 1, 2, 4, 8
pm_pac_ch:      defb '?', '^', 'v', '<', '>'
pm_gh_ch:       defm "BPIC"
pm_gh_col:      defb 0xE0, 0xE3, 0x1F, 0xF0
pm_gh_x0:       defb 26, 29, 27, 28
pm_gh_y0:       defb 13, 13, 14, 14
pm_gh_rel:      defb 1, 101, 201, 251
pm_eat_scores:  defw 200, 400, 800, 1600

pm_text_score:  defm "SCORE"
        defb 0
pm_text_hi:     defm "HI"
        defb 0
pm_text_lv:     defm "LV"
        defb 0
pm_text_ready:  defm "READY!"
        defb 0
pm_text_paused: defm "PAUSED - P TO RESUME"
        defb 0
pm_text_ouch:   defm "OUCH!"
        defb 0
pm_text_clear:  defm "LEVEL CLEAR!"
        defb 0
pm_text_gover:  defm "GAME OVER - SCORE "
        defb 0
pm_text_anykey: defm "press any key"
        defb 0
pm_spaces:      defs PM_MW, ' '

MAZE:           defs PM_MW * PM_MH
PM_ROW:         defs PM_MW
PM_PX:          defb 0
PM_PY:          defb 0
PM_DIR:         defb 0
PM_POLDIR:      defb 0
PM_QDIR:        defb 0
PM_SAVED:       defb 0
PM_PCNT:        defb 0
PM_GX:          defs 4
PM_GY:          defs 4
PM_GDIR:        defs 4
PM_GSKIP:       defs 4                  ; per-ghost vertical-pacing toggle
PM_GST:         defs 4
PM_GREL:        defs 4
PM_GIDX:        defb 0
PM_DIDX:        defb 0
PM_GCX:         defb 0
PM_GCY:         defb 0
PM_GCD:         defb 0
PM_NX:          defb 0
PM_NY:          defb 0
PM_NDIR:        defb 0
PM_BITS:        defb 0
PM_CNT:         defb 0
PM_BESTD:       defb 0
PM_HAVE:        defb 0
PM_MODE:        defb 0
PM_CHAIN:       defb 0
PM_FRT:         defw 0
PM_GDELAY:      defb 0
PM_GCNT:        defb 0
PM_DOTS:        defw 0
PM_SCORE:       defw 0
PM_HI:          defw 0
PM_LEVEL:       defb 0
PM_LIVES:       defb 0
PM_PAUSED:      defb 0
PM_TMPX:        defb 0
PM_TMPY:        defb 0

pm_maze_text:
        defm    "########################################################"
        defm    "#o....................................................o#"
        defm    "#.####.#####.##.#####.####.##.####.#####.##.#####.####.#"
        defm    "#.####.#####.##.#####.####.##.####.#####.##.#####.####.#"
        defm    "#......................................................#"
        defm    "#.####.##.########.##.####.##.####.##.########.##.####.#"
        defm    "#......##....##....##..............##....##....##......#"
        defm    "#########.##.##.##.##################.##.##.##.#########"
        defm    "#########......................................#########"
        defm    "#########.####.##.###.####.##.####.###.##.####.#########"
        defm    "#########.####.##.###.####.##.####.###.##.####.#########"
        defm    "#########......................................#########"
        defm    "#########.####.##.###.##.##--##.##.###.##.####.#########"
        defm    "#########.####.##.###.##.#    #.##.###.##.####.#########"
        defm    "#########.####.##.###.##.#    #.##.###.##.####.#########"
        defm    "#########.####.##.###.##.######.##.###.##.####.#########"
        defm    "#......##..........##..............##..........##......#"
        defm    "#.####.##.####.###.##.####.##.####.##.###.####.##.####.#"
        defm    "#.####.##.####.###.##.####.##.####.##.###.####.##.####.#"
        defm    "#......................................................#"
        defm    "#.####.#####.##.######.##.####.##.######.##.#####.####.#"
        defm    "#......##....##....##..............##....##....##......#"
        defm    "######.##.##.##.##.##.############.##.##.##.##.##.######"
        defm    "######.##.##.##.##.##.############.##.##.##.##.##.######"
        defm    "######.##.##.##.##.##.############.##.##.##.##.##.######"
        defm    "#o....................................................o#"
        defm    "########################################################"

        ; The library follows the application inside the same payload so the
        ; Z8AP entry (offset 0) is the app's own first instruction. z80asm
        ; ignores an org that comes after emitted code, which is why the
        ; library must not be included above the org either.
        include "/SRC/APPS/GAMELIB.ASM"
