; MARIO -- Stage G14 Phase B: single-screen SMB1-style Mario.  The boot
; path uploads every asset block from mario_gfx.inc to the staging
; window and composes the whole tile world on BOTH pages; the game loop
; then runs the classic rules on top: platforms at two heights, two
; pits, a step and a stair, a patrolling Goomba (stomp = +100, side hit
; = death), five coins (+100 each), three ? blocks (+200 + coin pop,
; flip to used), a flagpole win (+1000, COURSE CLEAR), TIME 300, three
; lives with respawn, GAME OVER with R (full restart) / Q (exit).
; The draw primitives (m_gpucmd/m_upload/m_compose/m_cellblit) and the
; 2-shot repaint are the permanent renderer base.
;
; Every GPU2 command goes through the kernel syscall face (42-46); the
; only direct port writes are the boot FLUSH/CLRERR handshake (no syscall
; exists for it) and the status polling reads -- same split as GBLIT2.
; The compose loop draws the world twice (page B while A shows, then
; page A while B shows), waiting for CMD_DONE before each flip so the
; engine can never execute a draw after its target page became visible.
;
; Serial markers: 1..8 then OK on the success path (fingerprint
; "12345678OK"; GBLIT2 is "1234567OK", GCURS "123456OK").  Failure
; letters abort early:
;   N  40h signature wrong (GPU absent)
;   S  flush_ack timeout (47h bit3 never set)
;   P  packer byte phase nonzero after flush
;   E  FIFO_ERROR latched where it was NOT expected (handshake, room
;      poll or WAIT_IDLE)
;   F  free-word readout incoherent after flush
;   T  room / CMD_DONE poll timed out (engine never drained)
;   M  mode/page change never went active (44h/45h)
;   W  retired counter mismatch (expected +MG_BOOT_RETIRED)
;   R  40h error flag set at boot
; Every exit path restores text mode before APP_EXIT (Stage 12 lesson).
;
; Emulator contract: probe_mario.py runs this under the REAL kernel with
; breakpoint interception of SYS_CONSOLE_POLL/SYS_DEBUG_PUTC/SYS_APP_EXIT
; only; GET_TICKS and the GPU2 calls execute real kernel code.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

; Boot draw budget: 30 STREAM blocks + CLEAR per page + one BLIT per
; non-sky tile per page.  mario_gfx.inc's map has 137 non-sky tiles,
; so retired grows by exactly 306 over the boot (probe_mario derives
; the same number from the map; keep the two in sync).
MG_BOOT_RETIRED equ     306

m_entry:
        ld      e, '1'
        call    m_dbg
        ; 1: 40h signature; error flag must be clear (44h untouched yet).
        in      a, (GPU_STATUS)
        and     GPU_STATUS_SIGNATURE
        jp      z, m_nosig
        in      a, (GPU_STATUS)
        and     GPU_STATUS_ERROR
        jp      nz, m_statuserr

        ld      e, '2'
        call    m_dbg
        ; 2: flush + clear sticky errors, wait for the ack, then verify a
        ; clean packer (phase zero, no sticky error, ring empty) and take
        ; the retired-count baseline.  Direct ports: no FLUSH syscall.
        ld      a, GPU_CMDCTL_FLUSH | GPU_CMDCTL_CLRERR
        out     (GPU_CMDCTL_REG), a
        ld      a, 25
        call    m_wt
m_fpoll:
        in      a, (GPU_CMDCTL_REG)
        bit     3, a                            ; FLUSH_ACK
        jr      nz, m_fdone
        call    m_left
        jp      z, m_flushstuck
        jr      m_fpoll
m_fdone:
        in      a, (GPU_CMDCTL_REG)
        and     GPU_STATC_PHASE_MASK
        jp      nz, m_dirtyphase
        in      a, (GPU_CMDCTL_REG)
        and     GPU_STATC_FIFO_ERROR
        jp      nz, m_errlatched
        in      a, (GPU_CMDDATA_REG)            ; free_lo must read 0
        or      a
        jp      nz, m_badfree
        in      a, (GPU_CMDCTL_REG)
        bit     4, a                            ; free >= 256
        jp      z, m_badfree
        in      a, (GPU_RETIRED_REG0)
        ld      (m_base_lo), a
        in      a, (GPU_RETIRED_REG1)
        ld      (m_base_hi), a

        ld      e, '3'
        call    m_dbg
        ; 3: graphics mode on via SYS_GPU2_MODE (kernel pre-validates E,
        ; then polls 44h until mode_active).
        ld      a, SYS_GPU2_MODE
        ld      e, GPU_MODE_GRAPHICS
        rst     0x08
        or      a
        jp      nz, m_modestuck
        ld      a, 10
        call    m_wt
m_mpoll:
        in      a, (GPU_MODE_REG)
        bit     0, a                            ; mode_active
        jr      nz, m_mdone
        call    m_left
        jp      z, m_modestuck
        jr      m_mpoll
m_mdone:
        ; Seed m_page from the hardware's live display page.  page_fill
        ; (45h bit0) is carry-over state on the FPGA: it survives app
        ; exits and soft reboots (GBLIT2 leaves page B active), and
        ; blit_engine.v paints ~page_fill.  Blindly assuming A here
        ; composes into the page the hardware calls visible and leaves
        ; the other page stale forever -- the whole-screen flicker of
        ; the first board bring-up (root cause #2, beside the cmd_done
        ; race).  Wait out any stale flip request first so the seed
        ; cannot desync mid-boot.
        ld      a, 25
        call    m_wt
m_pseed:
        in      a, (GPU_PAGE_REG)
        and     0x03                    ; {pending, active}
        bit     1, a                    ; stale flip request pending?
        jr      nz, m_pwait
        ld      (m_page), a             ; bit1 clear: a == active page
        jr      m_pseeded
m_pwait:
        call    m_left
        jp      z, m_modestuck
        jr      m_pseed
m_pseeded:

        ld      e, '4'
        call    m_dbg
        ; 4: upload all 30 staging blocks (STREAM every 2nd block waits
        ; for CMD_DONE so the ring can never back up).
        call    m_upload
        ; World tilemap into RAM: the game mutates it (? -> used) and the
        ; pristine payload copy restores it on restart (m_reset).
        call    m_mapcp

        ld      e, '5'
        call    m_dbg
        ; 5: compose the hidden page (B while A shows) and flip to it.
        call    m_compose

        ld      e, '6'
        call    m_dbg
        ; 6: compose the other page (A while B shows) and flip back.
        call    m_compose

        ld      e, '7'
        call    m_dbg
        ; 7: everything drained, and the boot must have retired exactly
        ; MG_BOOT_RETIRED commands (30 STREAM + 2 CLEAR + 2x137 BLIT).
        ld      a, SYS_GPU2_WAIT_IDLE
        ld      b, 100
        rst     0x08
        or      a
        jp      nz, m_waifail
        in      a, (GPU_RETIRED_REG0)
        ld      hl, m_base_lo
        sub     (hl)
        ld      e, a
        inc     hl
        in      a, (GPU_RETIRED_REG1)
        sbc     a, (hl)
        ld      d, a
        ld      a, e
        cp      MG_BOOT_RETIRED % 256           ; 306 = 0x0132
        jp      nz, m_cntmis
        ld      a, d
        cp      MG_BOOT_RETIRED / 256
        jp      nz, m_cntmis

        ld      e, '8'
        call    m_dbg
        ; 8: game init, then the game loop (step 9 entities/rules on top
        ; of the step-8 input/physics/renderer).
        call    m_ginit
        ld      e, 'V'                  ; version marker: every older
        call    m_dbg                   ; MARIO.ZE printed plain "OK",
        ld      e, 'O'                  ; so the boot line tells which
        call    m_dbg                   ; binary the board is running
        ld      e, 'K'
        call    m_dbg
m_gloop:
        call    m_tick
        jp      m_gloop

m_exit:
        ld      a, SYS_APP_EXIT
        rst     0x08
        jp      m_exit

; ------------------------------------------------------------------
; m_gpucmd: send one command via SYS_GPU2_CMD with room retry.
;   A = opcode, B = len_words, HL = param buffer (3 + 5*B bytes).
;   Clobbers A/BC/DE/HL.  The kernel rejects with ERR_GPU_ROOM when
;   FREE_HI is clear (nothing pushed) -- poll SYS_GPU2_STATUS under a
;   25-tick deadline and retry.  A latched FIFO_ERROR (ERR_GPU_FAULT)
;   is policy-fatal: bail (plan risk 5: no mid-game recovery).
; ------------------------------------------------------------------
m_gpucmd:
        ld      (m_op), a
        ld      a, b
        ld      (m_len), a
        ld      (m_p), hl
        ld      a, 25
        call    m_wt
m_gc_try:
        ld      a, (m_op)
        ld      b, a
        ld      a, (m_len)
        ld      c, a
        ld      hl, (m_p)
        push    de
        ld      a, SYS_GPU2_CMD
        rst     0x08
        pop     de
        or      a
        ret     z                               ; success
        cp      ERR_GPU_FAULT
        jp      z, m_errlatched
        ; ERR_GPU_ROOM: wait for FREE_HI, then retry the whole send.
m_gc_room:
        call    m_left
        jp      z, m_timeout
        push    de
        ld      a, SYS_GPU2_STATUS
        rst     0x08
        pop     de
        bit     2, l                            ; sticky error: fatal
        jp      nz, m_errlatched
        bit     4, l                            ; FREE_HI
        jr      z, m_gc_room
        jr      m_gc_try

; ------------------------------------------------------------------
; m_upload: walk mg_st_tab (dw buffer, dw len_words; 0,0 terminated),
; STREAMing each block through m_gpucmd.  After every 2nd block,
; SYS_GPU2_WAIT_IDLE keeps the ring far below the room gate.
; ------------------------------------------------------------------
m_upload:
        xor     a
        ld      (m_blk), a
        ld      hl, mg_st_tab
m_up_next:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, d
        or      e
        ret     z                               ; terminator
        ld      c, (hl)                         ; len words (B stays 0)
        inc     hl
        ld      b, (hl)
        inc     hl
        push    hl                              ; table cursor
        ex      de, hl                          ; HL = block buffer
        ld      a, GPU_OP_STREAM
        ld      b, c
        call    m_gpucmd
        pop     hl
        ld      a, (m_blk)
        inc     a
        ld      (m_blk), a
        and     1
        jr      nz, m_up_next                   ; odd count: keep going
        push    hl
        ld      a, SYS_GPU2_WAIT_IDLE
        ld      b, 25
        rst     0x08
        pop     hl
        or      a
        jp      nz, m_waifail
        jp      m_up_next

m_mapcp:                                ; pristine map payload -> m_mapram
        ld      hl, mg_map
        ld      de, m_mapram
        ld      bc, MG_MAP_ROWS * MG_MAP_COLS
m_mcp1:
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        dec     bc
        ld      a, b
        or      c
        jr      nz, m_mcp1
        ret

; ------------------------------------------------------------------
; m_compose: draw the whole world on the hidden page, then flip.
;   A = page to flip to afterwards (1 = B, 0 = A).  The caller keeps
;   the invariant that the page being composed is the hidden one.
;   Sequence: CLEAR -> 1200 map cells (non-sky: one 4-aligned BLIT
;   each; sky is already the CLEAR color) -> WAIT_IDLE (the engine
;   must finish before the flip so no draw lands on the freshly
;   visible page) -> PAGE_FLIP -> poll 45h until active==page and no
;   longer pending.  Clobbers everything; scratch is on the heap vars.
; ------------------------------------------------------------------
m_compose:
        ; argless: repaint the HIDDEN page (m_page^1) with CLEAR + the
        ; current map, then flip it active.  Two calls in a row repaint
        ; both pages whatever the entry parity is (boot and R-restart).
        ld      a, GPU_OP_CLEAR
        ld      b, 0
        ld      hl, m_clr
        call    m_gpucmd
        xor     a
        ld      (m_ri), a                       ; row index
        ld      hl, m_mapram
        ld      (m_mapptr), hl
        ld      a, MG_MAP_ROWS
        ld      (m_row), a
m_c_row:
        xor     a
        ld      (m_ci), a                       ; col index
        ld      a, MG_MAP_COLS
        ld      (m_col), a
m_c_cell:
        ld      hl, (m_mapptr)
        ld      a, (hl)
        inc     hl
        ld      (m_mapptr), hl
        or      a
        jp      z, m_c_adv                      ; sky: CLEAR painted it
        ld      (m_blit_src1), a                ; src_off mid byte = id
        ; dx = col*16 -> DE, dy = row*16 -> BC (16<<4 fits a byte shift;
        ; the >>4 half is the high byte).  add a,a / srl a only.
        ld      a, (m_ci)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      e, a
        ld      a, (m_ci)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      d, a
        ld      a, (m_ri)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      c, a
        ld      a, (m_ri)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      b, a
        ld      hl, m_blit
        ld      (hl), e                         ; dx lo
        inc     hl
        ld      (hl), d                         ; dx hi
        inc     hl
        ld      (hl), c                         ; dy lo
        inc     hl
        ld      (hl), b                         ; dy hi
        ld      a, GPU_OP_BLIT
        ld      b, 2
        ld      hl, m_blit
        call    m_gpucmd
m_c_adv:
        ld      hl, m_ci
        inc     (hl)
        ld      a, (m_col)
        dec     a
        ld      (m_col), a
        jp      nz, m_c_cell
        ld      hl, m_ri
        inc     (hl)
        ld      a, (m_row)
        dec     a
        ld      (m_row), a
        jp      nz, m_c_row
        ; engine drain, then flip the painted page active and wait.
        ld      a, SYS_GPU2_WAIT_IDLE
        ld      b, 100
        rst     0x08
        or      a
        jp      nz, m_waifail
        ld      a, (m_page)
        xor     1
        ld      (m_page), a
        ld      e, a
        ld      a, SYS_GPU2_PAGE_FLIP
        rst     0x08
        or      a
        jp      nz, m_modestuck
        ld      a, 10
        call    m_wt
m_c_ppoll:
        in      a, (GPU_PAGE_REG)
        and     0x03                            ; {pending, active}
        ld      hl, m_page
        cp      (hl)                            ; active==page, pending clear
        jp      z, m_c_done
        call    m_left
        jp      z, m_modestuck
        jr      m_c_ppoll
m_c_done:
        ret

; ==================================================================
; Step 8: game loop -- input, physics, renderer.
;
; Pacing: display-locked.  A frame runs whenever >= 1 tick (10 ms) has
; passed since the previous frame started, and m_flipw's poll for the
; flip application (the tick-479 apply edge, one every 16.73 ms) makes
; each frame consume exactly one display period -- so the display is
; the master clock (~59.9 fps) and the frame period cannot jitter.
; That lock is load-bearing: any slower gate beats against the
; 16.73 ms apply-edge grid (the old 2-tick/20 ms schedule drifts
; 3.25 ms per frame and sweeps the whole 0..16.7 ms poll window every
; ~5 frames), the varying poll wait lands inside the 20 ms budget as
; frame-period jitter, overshoot frames leave delta >= 2 and the next
; frame runs with no wait -- the board's "TIME fast-then-slow, Mario
; stutters then speeds up".  delta >= 8 still resyncs (skip) after
; long stalls (compose frames).  Input: SYS_CONSOLE_POLL returns one
; translated make per call -- arrows via the extended-code table come
; out as Left 0x14 / Right 0x13, space as 0x20.  Held = a make for
; that key within the last M_HOLD ticks (typematic re-makes ~every 9
; ticks; the 64-tick window sits well past the ~50-tick repeat delay).
; Space is edge-gated: the make itself queues one jump, typematic
; repeats are consumed harmlessly while airborne.
;
; Physics: vx = +-2 px/f with the most recent held direction winning;
; vy in 8.8 fixed point (jump -12.0, gravity +1.0/f, terminal +7.0),
; axis-separated with <=4 px sub-steps so no tile edge is skipped.
; Hitbox is 12x16 at sprite+2 (hb x = mx+2 .. mx+13).  m_gnd
; re-establishes itself every frame through the 1 px gravity probe.
; Falling below y=480 respawns at the start point (step 9 replaces
; this with the death sequence); once the sprite bottom would pass
; y=480 the BLIT_T would be geometry-rejected, so m_nodrw suppresses
; the draw while the sprite sinks out of the pit.
;
; Renderer (P_REP 2-shot): per frame, erase the old sprite rect by
; re-blitting the <=4 world tiles it covers, draw the sprite with
; BLIT_T, flip, then run the IDENTICAL command sequence again on the
; freshly hidden page -- both pages end every frame identical, so the
; next frame's erase rect matches what both pages show.  m_flipw
; waits for the engine to drain AND for the flip to apply (45h
; pending clear) before the second shot: blit_engine.v draws to
; ~page_fill (the live scanout page), so commands issued through an
; unapplied flip request would repaint the wrong page.
; ==================================================================

K_LEFT          equ     0x14            ; kernel translate of PS/2 E0 6B
K_RIGHT         equ     0x13            ; kernel translate of PS/2 E0 74
K_JUMP          equ     0x20            ; space
K_QUIT          equ     0x71            ; 'q'
K_RESET         equ     0x72            ; 'r'
M_HOLD          equ     64              ; typematic-hold window in ticks
M_SPAWN_X       equ     32
M_SPAWN_Y       equ     432             ; 28*16-16: feet on the row-28 ground
M_GOOMBA_X      equ     336             ; patrol spawn (col 21, on the ground)
M_GOOMBA_Y      equ     432
M_TIME0         equ     300             ; level timer, -1 per M_TSUB frames
M_TSUB          equ     60              ; display-locked ~59.9 fps: 60 frames
                                                ; is ~1.002 s per unit, matching
                                                ; the 50-frame/19.98 ms rate this
                                                ; had under the old 50 fps pacing
M_DT            equ     60              ; death animation frames
M_SQUASH        equ     30              ; goomba squash frames
M_POP_T         equ     24              ; coin pop animation frames

m_ginit:                                ; boot init: full game state
        ; m_page is NOT touched here: it was seeded from 45h in m_boot
        ; (m_pseed) and m_compose/m_flipw have kept it equal to the live
        ; display page ever since.  Blind-resetting it to A desynced the
        ; app from page_fill and gave the first board bring-up its
        ; whole-screen flicker (root cause #2).
        ; Full variable reset WITHOUT m_reset's composes: boot just painted
        ; both pages from the pristine world, so the game must start with
        ; lives=3, TIME=300, all five coins alive (RAM is zero -- without
        ; this the first death is GAME OVER and no coin is ever visible).
        call    m_rstv
        ret

m_tick:                                 ; one frame attempt (ret if not due)
        call    m_tnow
        ld      a, (m_now)
        ld      hl, m_tlast
        sub     (hl)                            ; delta mod 256
        cp      1                               ; >= 1 tick: the gate is BELOW
        ret     c                               ; the 16.73 ms display period, so
                                                ; the flip poll (one apply edge
                                                ; per frame) is the real pacer
                                                ; (display lock, see header)
        cp      8
        jr      c, m_tk1
        ld      a, (m_now)                      ; >= 8: resync, skip ahead
        ld      (m_tlast), a
        ret
m_tk1:  ld      a, (m_now)                      ; last = now: no 20 ms schedule
        ld      (m_tlast), a                    ; to beat against the display
        ld      hl, m_fno
        inc     (hl)
        ; drain <= 8 make events (each syscall yields one translated key)
        ld      b, 8
m_in:   push    bc
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        ld      (m_key), a                      ; A = 1 key / 0 empty
        ld      a, l
        ld      (m_keyv), a
        pop     bc
        ld      a, (m_key)
        or      a
        jr      z, m_tk2
        ld      a, (m_keyv)
        cp      K_LEFT
        jr      nz, m_in1
        ld      hl, (m_now)
        ld      (m_kL), hl
        jr      m_innext
m_in1:  cp      K_RIGHT
        jr      nz, m_in2
        ld      hl, (m_now)                     ; 16-bit stamp: an 8-bit stamp
        ld      (m_kR), hl                      ; hits k=0 at tick 256 and the
        jr      m_innext                        ; sentinel eats the make
m_in2:  cp      K_JUMP
        jr      nz, m_in3
        ld      hl, (m_now)
        ld      (m_kJ), hl
        ld      a, 1
        ld      (m_jedge), a
        jr      m_innext
m_in3:  cp      K_QUIT
        jr      nz, m_in4
        ld      a, 1
        ld      (m_quit), a
        jr      m_innext
m_in4:  cp      K_RESET
        jr      nz, m_innext
        ld      a, 1
        ld      (m_rst), a
m_innext:
        djnz    m_in
m_tk2:  ld      a, (m_quit)
        or      a
        jp      nz, m_exitp                     ; Q anywhere: clean exit
        ld      a, (m_state)
        or      a
        jr      nz, m_tkst
        xor     a
        ld      (m_rst), a                      ; stale R ignored during play
        call    m_phys
        call    m_rules
        jr      m_tkr
m_tkst: cp      1
        jr      z, m_tkdy
        cp      3
        jr      z, m_tkwin
        cp      2
        jr      nz, m_tkr                       ; unknown: just repaint
        ld      a, (m_rst)                      ; GAME OVER: R restarts
        or      a
        jp      nz, m_reset
        jr      m_tkr                           ; else banner stays up
m_tkwin:
        ld      a, (m_rst)                      ; WIN: R also restarts
        or      a
        jp      nz, m_reset
        call    m_slide                         ; descend to the base
m_tkr:  call    m_render
        ret
m_tkdy: call    m_dying
        jr      m_tkr

m_phys:                                 ; save old pos, move, pick frame
        ld      hl, (m_mx)
        ld      (m_ox), hl
        ld      hl, (m_my)
        ld      (m_oy), hl
        ld      hl, m_kR
        call    m_held
        ld      (m_hR), a
        ld      hl, m_kL
        call    m_held
        ld      (m_hL), a
        ld      a, (m_hR)
        or      a
        jr      z, m_dirL
        ld      a, (m_hL)
        or      a
        jr      z, m_dirR
        ld      a, (m_kR)                       ; both held: later make wins
        ld      hl, m_kL
        sub     (hl)                            ; (kR-kL) mod 256 < 128 => R
        cp      128
        jr      c, m_dirR
        jr      m_dirL
m_dirR: ld      a, 2
        ld      (m_vx), a
        jr      m_hmv
m_dirL: ld      a, (m_hL)
        or      a
        jr      z, m_dir0
        ld      a, 0xFE
        ld      (m_vx), a
        jr      m_hmv
m_dir0: xor     a
        ld      (m_vx), a
m_hmv:  call    m_hmove
        call    m_vmove
        ld      a, (m_gnd)                      ; frame: 0 idle / 1,2 walk /
        or      a                               ; 3 air
        jr      z, m_frj
        ld      a, (m_vx)
        or      a
        jr      z, m_frs
        ld      hl, m_anim
        inc     (hl)
        ld      a, (m_anim)
        srl     a
        srl     a
        srl     a
        and     1
        inc     a
        jr      m_frset
m_frs:  xor     a
        jr      m_frset
m_frj:  ld      a, 3
m_frset:
        ld      (m_frame), a
        ret

m_held:                                 ; HL = key-tick var -> A=1 held/0 not
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = k16 (0 = never pressed)
        ld      a, e
        or      d
        ret     z
        ld      hl, (m_now)             ; 16-bit age: mod-256 aging would
        or      a                       ; falsely re-arm a key 256+ ticks
        sbc     hl, de                  ; after its release
        ld      a, h
        or      a
        jr      nz, m_held0
        ld      a, l
        cp      M_HOLD
        jr      c, m_held1
m_held0: xor     a
        ret
m_held1:
        ld      a, 1
        ret

m_tnow:                                 ; refresh m_now (low byte is enough)
        push    af
        push    bc
        push    de
        push    hl
        ld      de, m_now
        ld      a, SYS_GET_TICKS
        rst     0x08
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

m_srl4:                                 ; HL = coord (< 1024) -> HL >>= 4
        ld      a, h
        add     a, a
        add     a, a
        add     a, a
        add     a, a                            ; h<<4 (h <= 3)
        ld      c, a
        ld      a, l
        srl     a
        srl     a
        srl     a
        srl     a
        or      c
        ld      l, a
        ld      h, 0
        ret

m_taddr:                                ; D=row, E=col -> HL=&cell, A=tile
        push    bc
        ld      l, d
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl                          ; row*8
        ld      b, h
        ld      c, l
        add     hl, hl
        add     hl, hl                          ; row*32
        add     hl, bc                          ; row*40
        ld      b, 0
        ld      c, e
        add     hl, bc
        ld      bc, m_mapram
        add     hl, bc
        pop     bc
        ld      a, (hl)
        ret

m_solidq:                               ; A = tile id -> NZ iff solid
        push    de
        ld      e, a
        ld      d, 0
        ld      hl, mg_solid
        add     hl, de
        ld      a, (hl)
        pop     de
        or      a
        ret

m_wcol:                                 ; E = col, rows of m_my -> A=1 blocked
        ld      a, (m_my)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      c, a
        ld      a, (m_my+1)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        or      c
        ld      d, a                            ; row0 = my>>4
        cp      30
        jr      nc, m_wcno                      ; below the map: nothing blocks
        call    m_taddr
        call    m_solidq
        jr      nz, m_wcs
        ld      hl, (m_my)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        ld      a, l
        cp      30
        jr      nc, m_wcno
        ld      d, l
        call    m_taddr
        call    m_solidq
        jr      nz, m_wcs
m_wcno: xor     a
        ret
m_wcs:  ld      a, 1
        ret

m_hmove:                                ; m_mx += m_vx with wall clamp
        ld      a, (m_vx)
        or      a
        ret     z
        cp      2
        jr      z, m_hmR
        ; left: candidate = mx-2; its left edge (cand+2) is col(mx)
        ld      hl, (m_mx)
        push    hl
        call    m_srl4
        ld      e, l
        call    m_wcol
        pop     hl
        or      a
        jr      nz, m_hmLb
        dec     hl
        dec     hl                              ; free: candidate = mx-2
        jr      m_hmCl
m_hmLb: ld      l, e
        ld      h, 0                            ; col*16 + 14 (16-bit)
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      bc, 14
        add     hl, bc
        jr      m_hmCl
m_hmR:                                  ; candidate = mx+2; right edge mx+15
        ld      hl, (m_mx)
        inc     hl
        inc     hl
        push    hl
        ld      bc, 13
        add     hl, bc
        call    m_srl4
        ld      e, l
        call    m_wcol
        pop     hl
        or      a
        jr      z, m_hmCl
        ld      l, e
        ld      h, 0                            ; col*16 - 14 (16-bit)
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      bc, 0xFFF2                      ; -14
        add     hl, bc
m_hmCl:                                 ; clamp x to [0, 624]
        bit     7, h
        jr      z, m_hmC1
        ld      hl, 0
        jr      m_hmC3
m_hmC1: ld      a, h
        cp      2
        jr      c, m_hmC3                       ; x <= 511: in range
        jr      nz, m_hmC6                      ; x >= 768: over
        ld      a, l
        cp      0x71                            ; x > 624 (0x270) -> clamp
        jr      c, m_hmC3
m_hmC6: ld      l, 0x70                         ; 624
        ld      h, 0x02
m_hmC3: ld      (m_mx), hl
        ret

m_vmove:                                ; jump, gravity, vertical sweep
        ld      a, (m_jedge)
        or      a
        jr      z, m_vg
        xor     a
        ld      (m_jedge), a
        ld      a, (m_gnd)
        or      a
        jr      z, m_vg
        ld      a, 0xF4                         ; vy = -12.0 (8.8)
        ld      (m_vy+1), a
        xor     a
        ld      (m_vy), a
        xor     a
        ld      (m_gnd), a
m_vg:   ld      hl, (m_vy)
        inc     h                               ; vy += 1.0 (8.8: +0x0100 raw)
        bit     7, h
        jr      nz, m_vok                       ; rising: no terminal clamp
        ld      a, h
        cp      7
        jr      c, m_vok
        jr      nz, m_vcl
        ld      a, l
        or      a
        jr      z, m_vok
m_vcl:  ld      hl, 0x0700                      ; terminal 7.0
m_vok:  ld      (m_vy), hl
        xor     a
        ld      (m_gnd), a
        ld      a, h
        ld      (m_dy), a                       ; signed integer part
m_vstep:
        ld      a, (m_dy)
        or      a
        jp      z, m_vdone
        bit     7, a
        jr      nz, m_vup
        cp      4                               ; falling: step = min(dy, 4)
        jr      c, m_vd1
        ld      a, 4
m_vd1:  ld      (m_stp), a
        ld      a, (m_dy)
        ld      hl, m_stp
        sub     (hl)                            ; dy -= step
        ld      (m_dy), a
        ld      hl, (m_my)
        ld      a, (m_stp)
        ld      c, a
        ld      b, 0
        add     hl, bc                          ; candidate my2
        push    hl
        ld      bc, 15
        add     hl, bc
        call    m_srl4                          ; row under the new feet
        ld      a, l
        cp      30
        jr      nc, m_vdgo                      ; below the map: keep falling
        ld      d, l
        ld      hl, (m_mx)
        inc     hl
        inc     hl
        call    m_srl4
        ld      e, l
        call    m_taddr
        call    m_solidq
        jr      nz, m_vland
        ld      hl, (m_mx)
        ld      bc, 13
        add     hl, bc
        call    m_srl4
        ld      e, l
        call    m_taddr
        call    m_solidq
        jr      nz, m_vland
m_vdgo: pop     hl
        ld      (m_my), hl
        jr      m_vstep
m_vland:
        pop     hl
        ld      l, d
        ld      h, 0                            ; row*16 - 16 (16-bit)
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      bc, 0xFFF0                      ; -16
        add     hl, bc
        ld      (m_my), hl
        ld      hl, 0
        ld      (m_vy), hl
        ld      a, 1
        ld      (m_gnd), a
        ret
m_vup:                                  ; rising: step = min(-dy, 4)
        ld      a, (m_dy)
        cpl
        inc     a
        cp      4
        jr      c, m_vu1
        ld      a, 4
m_vu1:  ld      (m_stp), a
        ld      a, (m_dy)
        ld      hl, m_stp
        add     a, (hl)                         ; dy += step (toward 0)
        ld      (m_dy), a
        ld      hl, (m_my)
        ld      a, (m_stp)
        ld      c, a
        ld      a, l
        sub     c
        ld      l, a
        jr      nc, m_vu2
        dec     h
m_vu2:  push    hl                              ; candidate my2 (NOT the
        call    m_srl4                          ; old my -- pop must yield
        ld      d, l                            ; the moved position)
        ld      hl, (m_mx)
        inc     hl
        inc     hl
        call    m_srl4
        ld      e, l
        call    m_taddr
        call    m_solidq
        jr      nz, m_vbump
        ld      hl, (m_mx)
        ld      bc, 13
        add     hl, bc
        call    m_srl4
        ld      e, l
        call    m_taddr
        call    m_solidq
        jr      nz, m_vbump
        pop     hl
        ld      (m_my), hl
        jp      m_vstep
m_vbump:
        pop     hl
        ld      l, d
        ld      h, 0                            ; (row+1)*16 (16-bit)
        inc     hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      (m_my), hl
        ld      hl, 0
        ld      (m_vy), hl
        call    m_bumph                         ; D still = bumped row
        ret
m_vdone:                                ; dy consumed: pit check
        ld      a, (m_my+1)
        cp      1
        jr      c, m_vr2                        ; y < 256: fine
        jr      nz, m_vresp                     ; y >= 512: gone
        ld      a, (m_my)
        cp      0xE0                            ; y >= 480 (0x01E0): pit
        jr      c, m_vr2
m_vresp:
        jp      m_die                           ; pit: death sequence (step 9)
m_vr2:  ret

; ==================================================================
; Step 9: entities and rules.
;
; State machine (m_state): 0 PLAY -- m_phys + m_rules each frame;
; 1 DYING -- 60-frame death hop/fall, then respawn or GAME OVER;
; 2 GAME OVER -- banner, R restarts; 3 WIN -- slide down the pole,
; COURSE CLEAR banner, R restarts.  Q exits from any state.
;
; Goomba: 2 px/f patrol on the ground (m_gd = 0xFE/0x02, sign-extended),
; turns on walls (no gravity -- the patrol lane is flat).  Contact:
; stomp iff mario is falling and
; his PREVIOUS feet were at most goomba-top+4 (the +4 slack covers the
; 2 px/f fall granularity), squash 30 frames then vanish, mario bounces
; vy=-6.0; any other overlap is a side hit = death.
;
; Coins: alive mask bit per coin; pickup = hitbox overlap with the
; coin cell, +100, +1 coin, the cell rect queued for the erase union.
; ? blocks: the vertical bump handler (m_vbump) calls m_bumph with the
; bumped row; the QMARK under mx+2 or mx+13 flips to USED in map RAM,
; queues a one-cell repaint, spawns the rising 8x8 coin pop, +200.
;
; All rect unions land in m_rebuild via m_mrg; every sprite owns its
; own BLIT_T param template so draws can never corrupt each other.
; ==================================================================

m_die:                                  ; enter DYING (called mid-frame)
        ld      a, 1
        ld      (m_state), a
        ld      a, M_DT
        ld      (m_dt), a
        ld      a, 4                    ; dead pose (staging frame 4)
        ld      (m_frame), a
        ld      hl, 0xF800              ; vy = -8.0 hop
        ld      (m_vy), hl
        xor     a
        ld      (m_gnd), a
        ld      (m_jedge), a
        ret

m_dying:                                ; one DYING frame (m_phys idle)
        ld      hl, (m_mx)
        ld      (m_ox), hl              ; erase rect follows the fall
        ld      hl, (m_my)
        ld      (m_oy), hl
        ld      hl, (m_vy)
        inc     h                       ; gravity +1.0 (8.8)
        ld      (m_vy), hl
        ld      a, (m_vy+1)
        ld      e, a
        ld      d, 0
        bit     7, a
        jr      z, m_dy1
        ld      d, 0xFF
m_dy1:  ld      hl, (m_my)
        add     hl, de
        ld      (m_my), hl
        ld      hl, m_dt
        dec     (hl)
        ret     nz
        ld      hl, m_lives
        dec     (hl)
        jp      z, m_gameover
        call    m_grst                  ; goomba back on patrol
        jp      m_pginit                ; respawn, state = PLAY

m_gameover:
        ld      a, 2
        ld      (m_state), a
        ld      a, 2                    ; banner id 2: GAME OVER
        ld      (m_bn), a
        ret

m_pginit:                               ; play-state reset (boot/respawn;
        xor     a                       ; never touches m_page or the map)
        ld      (m_tlast), a
        ld      (m_kL), a
        ld      (m_kL+1), a
        ld      (m_kR), a
        ld      (m_kR+1), a
        ld      (m_kJ), a
        ld      (m_kJ+1), a
        ld      (m_jedge), a
        ld      (m_vy), a
        ld      (m_vy+1), a
        ld      (m_mx+1), a
        ld      (m_my+1), a
        ld      (m_gnd), a
        ld      (m_anim), a
        ld      (m_fno), a
        ld      (m_nodrw), a
        ld      (m_vx), a
        ld      (m_state), a
        ld      (m_bn), a
        ld      (m_quit), a
        ld      (m_rst), a
        ld      (m_penf), a
        ld      (m_popT), a
        ld      (m_popw), a
        ld      (m_dt), a
        ld      a, M_SPAWN_X
        ld      (m_mx), a
        ld      a, M_SPAWN_Y % 256
        ld      (m_my), a
        ld      a, M_SPAWN_Y / 256
        ld      (m_my+1), a
        ; (m_ox/m_oy deliberately NOT touched: boot starts them at 0 --
        ; a harmless one-cell sky redraw -- and a respawn keeps the dying
        ; position so the corpse's last pose gets erased.)
        ld      a, 0xFF
        ld      (m_fixr), a             ; no ? -> used repaint pending
        ret

m_grst:                                 ; goomba patrol reset
        ld      hl, (m_gx)
        ld      (m_gxo), hl             ; erase anchor = where it was drawn
        ld      hl, M_GOOMBA_X          ; last (the dying-frozen pose), so
        ld      (m_gx), hl              ; the respawn frame's gx-union
        ld      hl, M_GOOMBA_Y          ; erase covers it (the old literal
        ld      (m_gy), hl              ; gxo = M_GOOMBA_Y pointed 80px
        xor     a                       ; away from any real pose and
        ld      (m_gt), a               ; left the old walk frame's outline
        ld      a, 0xFE                 ; pixels on the page)
        ld      (m_gd), a               ; walking left
        ld      a, 1
        ld      (m_ga), a
        ret
        ; NOTE: m_gpw is deliberately NOT cleared here.  The respawn
        ; frame must still erase the goomba's dying-frozen pose (gpw =
        ; "present last shot" is still true); with gxo = the old gx the
        ; respawn frame's gx-union erase cleans it in one pass.  Clearing
        ; gpw used to skip that erase entirely (the probe carried a
        ; goom[0] ghost for exactly that).

m_reset:                                ; R in GAME OVER/WIN: full restart
        xor     a
        ld      (m_rst), a
        call    m_rstv                  ; game variables + map + entities
        ; repaint both pages from the restored world (2 CLEAR, ~20ms)
        call    m_compose
        call    m_compose
        ret

m_rstv:                                 ; full game-variable reset, no repaint
        xor     a
        ld      (m_score), a
        ld      (m_coins), a
        ld      (m_tsub), a
        ld      a, 3
        ld      (m_lives), a
        ld      a, M_TIME0 % 256
        ld      (m_time), a
        ld      a, M_TIME0 / 256
        ld      (m_time+1), a
        ld      a, 0x1F
        ld      (m_coinM), a            ; all five coins back
        call    m_mapcp                 ; pristine map (? blocks restored)
        call    m_grst
        jp      m_pginit

m_win:                                  ; pole reached (from m_rules)
        ld      a, 3
        ld      (m_state), a
        ld      a, 1                    ; banner id 1: COURSE CLEAR!
        ld      (m_bn), a
        ld      a, (m_score)
        add     a, 10                   ; +1000 = +10 hundreds
        ld      (m_score), a
        ld      hl, MG_WIN_COL * 16 - 14        ; 514: hitbox at the pole
        ld      (m_mx), hl
        ld      hl, 0
        ld      (m_vy), hl
        xor     a
        ld      (m_vx), a
        ld      a, 1                    ; grip pose
        ld      (m_frame), a
        ret

m_slide:                                ; one WIN frame: descend to base
        ld      hl, (m_mx)
        ld      (m_ox), hl
        ld      hl, (m_my)
        ld      (m_oy), hl
        ld      hl, (m_my)
        ld      de, 4
        add     hl, de
        push    hl
        or      a
        ld      de, 432
        sbc     hl, de
        pop     hl
        jr      c, m_sl1
        ld      hl, 432
m_sl1:  ld      (m_my), hl
        ret

m_rules:                                ; PLAY-frame rules (after m_phys)
        call    m_goom                  ; patrol + mario contact
        ld      a, (m_state)
        or      a
        ret     nz                      ; died this frame: stop here
        call    m_coing
        call    m_popmv
        ; win: hitbox right edge (mx+13) reaches the pole column -- EVERY
        ; play frame.  This check used to sit behind the TIME block's
        ; ret nz below, so the grab only ran on TIME-decrement frames
        ; (every M_TSUB frames) and lagged up to M_TSUB-1 frames past
        ; first contact; the frozen probe script happened to land its win
        ; frame on a decrement frame and hid that for two board rounds.
        ld      hl, (m_mx)
        ld      bc, 13
        add     hl, bc
        ld      bc, MG_WIN_COL * 16
        or      a
        sbc     hl, bc
        jp      nc, m_win
        ; TIME: one unit per M_TSUB frames, 0 = death
        ld      hl, m_tsub
        inc     (hl)
        ld      a, (hl)
        cp      M_TSUB
        ret     nz
        xor     a
        ld      (m_tsub), a
        call    m_tdec
        call    m_ovlog                 ; '.' + 2 hex digits per TIME unit:
        ld      a, (m_state)            ; the window's flip-overrun tally
        or      a
        ret     nz                      ; timed out this frame
        ret

m_tdec:                                 ; m_time -= 1 (16-bit); 0 -> m_die
        ld      hl, m_time
        ld      a, (hl)
        or      a
        jr      nz, m_td1
        inc     hl
        ld      a, (hl)
        or      a
        ret     z                       ; already 0: keep dying state
        dec     (hl)
        ld      a, 0xFF
        dec     hl
        ld      (hl), a                 ; borrow: lo 0x00 -> 0xFF
        ret
m_td1:  dec     (hl)
        ret     nz                      ; not zero yet
        inc     hl
        ld      a, (hl)
        or      a
        ret     nz                      ; hi byte still counting
        jp      m_die

m_goom:                                 ; goomba tick + mario contact
        ld      a, (m_ga)
        or      a
        ret     z                       ; gone
        cp      2
        jr      nz, m_go1
        ld      hl, m_gt                ; squashed: countdown, then gone
        dec     (hl)
        ret     nz
        xor     a
        ld      (m_ga), a
        ret
m_go1:                                  ; walking: save pre-move x, step 2px
        ld      hl, (m_gx)
        ld      (m_gxo), hl
        ld      a, (m_gd)
        ld      e, a
        ld      d, 0
        bit     7, a
        jr      z, m_go2
        ld      d, 0xFF
m_go2:  add     hl, de                  ; candidate gx
        ld      (m_gx), hl
        ; wall probe on the leading edge at the goomba's body row
        ld      a, (m_gd)
        and     0x80
        ld      hl, (m_gx)
        jr      nz, m_goL
        ld      bc, 13
        add     hl, bc                  ; moving right: edge gx+13
        jr      m_go3
m_goL:  inc     hl
        inc     hl                      ; moving left: edge gx+2
m_go3:  call    m_srl4
        ld      e, l
        ld      a, (m_gy)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      c, a
        ld      a, (m_gy+1)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        or      c
        ld      d, a                    ; row = gy>>4 (432 -> 27)
        call    m_taddr
        call    m_solidq
        jp      z, m_goom2              ; free: keep the step (check contact)
        ld      hl, (m_gxo)             ; blocked: undo the step, flip
        ld      (m_gx), hl
        ld      a, (m_gd)
        cpl
        inc     a
        ld      (m_gd), a
        ; (fall through: contact still checked on turn frames)
m_goom2:                                ; mario vs goomba (both live)
        ld      a, (m_ga)
        cp      1
        ret     nz                      ; squashed/gone: harmless
        ld      hl, (m_gx)
        ld      de, (m_mx)
        or      a
        sbc     hl, de                  ; gx - mx; overlap iff |diff| <= 11
        ld      a, h
        or      a
        jr      z, m_gxP                ; 0..255: positive small
        inc     a
        jr      nz, m_gxno              ; not 0x00/0xFF: far apart
        ld      a, l                    ; -255..-1: overlap iff >= -11
        cp      245                     ; -11 => 0xF5
        jr      c, m_gxno
        jr      m_gyck
m_gxP:  ld      a, l
        cp      12
        jr      nc, m_gxno
m_gyck: ld      hl, (m_gy)
        ld      de, (m_my)
        or      a
        sbc     hl, de                  ; gy - my; overlap iff |diff| <= 15
        ld      a, h
        or      a
        jr      z, m_gyP                ; 0..255: positive small
        inc     a
        jr      nz, m_gxno              ; not 0x00/0xFF: far apart
        ld      a, l                    ; -255..-1: overlap iff >= -15
        cp      241                     ; -15 => 0xF1
        jr      c, m_gxno
        jr      m_gchk
m_gyP:  ld      a, l
        cp      16
        jr      nc, m_gxno
m_gchk: ; contact: stomp iff falling and prev feet <= goomba top + 4
        ld      a, (m_vy+1)
        and     0x80
        jr      nz, m_gside             ; rising: side hit
        ld      a, (m_vy+1)
        or      a
        jr      nz, m_gfall
        ld      a, (m_vy)
        or      a
        jr      z, m_gside              ; vy == 0: walked into it
m_gfall:
        ld      hl, (m_oy)              ; prev feet = m_oy + 16
        ld      de, (m_gy)
        or      a
        sbc     hl, de                  ; oy - gy
        ld      de, 0xFFF4              ; -12: oy+16 <= gy+4
        add     hl, de
        ld      a, h
        inc     a
        jr      z, m_gstk               ; 1..256 px above: stomp
        ld      a, h
        or      a
        jr      nz, m_gside             ; >= 256 below: side hit
        ld      a, l
        or      a
        jr      z, m_gstk
        jr      m_gside
m_gstk:                                 ; STOMP: squash + bounce + +100
        ld      a, 2
        ld      (m_ga), a
        ld      a, M_SQUASH
        ld      (m_gt), a
        ld      hl, (m_gx)
        ld      (m_gxo), hl             ; the squash freezes THIS pose: the
                                        ; erase anchor must follow it (the
                                        ; walk refreshed gxo to the pre-move
                                        ; x, so it is gx+2 right now -- a
                                        ; stale anchor drops the leading 2
                                        ; cols from every later erase)
        ld      hl, 0xFA00              ; vy = -6.0 bounce
        ld      (m_vy), hl
        xor     a
        ld      (m_gnd), a
        ld      a, (m_score)
        inc     a
        ld      (m_score), a
        ret
m_gside:
        jp      m_die
m_gxno:
        ret

m_coing:                                ; coin pickup (row MG_COIN_ROW)
        ld      hl, mg_coin_cols
        ld      b, 0x01                 ; alive bit for coin 0
        ld      c, MG_N_COINS
m_cg1:  ld      a, (m_coinM)
        and     b
        jp      z, m_cgnext
        ld      a, (hl)
        ld      (m_cgc), a
        and     0x0F
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      (m_cx), a               ; cx lo = (col&15)*16
        ld      a, (m_cgc)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      (m_cx+1), a             ; cx hi = col>>4
        ; y overlap: my in [353, 383] (mario 16 tall on the coin row)
        ld      hl, (m_my)
        ld      de, 353
        or      a
        sbc     hl, de
        ld      a, h
        or      a
        jp      nz, m_cgnext
        ld      a, l
        cp      31
        jp      nc, m_cgnext
        ; x overlap: |mx - cx| <= 13 (hitbox 12 wide, coin cell 16 wide)
        ld      hl, (m_mx)
        ld      de, (m_cx)
        or      a
        sbc     hl, de
        ld      a, h
        or      a
        jr      z, m_cgP                ; 0..255: positive small
        inc     a
        jp      nz, m_cgnext            ; not 0x00/0xFF: far apart
        ld      a, l                    ; -255..-1: overlap iff >= -13
        cp      243                     ; -13 => 0xF3
        jp      c, m_cgnext
        jr      m_cgY
m_cgP:  ld      a, l
        cp      14                      ; 0..13
        jp      nc, m_cgnext
m_cgY:                                  ; collect: +100, +1 coin, erase cell
        ld      a, (m_coinM)
        xor     b
        ld      (m_coinM), a
        ld      a, (m_score)
        inc     a
        ld      (m_score), a
        ld      hl, m_coins
        inc     (hl)
        ld      a, MG_COIN_ROW
        ld      (m_penr), a
        ld      a, (m_cgc)
        ld      (m_penc), a
        ld      a, 1
        ld      (m_penf), a
m_cgnext:
        inc     hl
        sla     b
        dec     c
        jr      nz, m_cg1
        ret

m_popmv:                                ; pop animation tick (from m_rules)
        ld      a, (m_popT)
        or      a
        ret     z
        ld      hl, (m_popY)
        ld      (m_popYo), hl           ; erase rect source
        dec     hl                      ; rise 1 px/frame
        ld      (m_popY), hl
        ld      hl, m_popT
        dec     (hl)
        ret     nz
        ld      a, 1
        ld      (m_popw), a             ; one last erase after the vanish
        ret

; ?-block bump (from m_vbump, D = bumped row): flip the QMARK under the
; hitbox (mx+2 column first, then mx+13) to USED in map RAM, queue the
; one-cell repaint, spawn the rising coin pop, bank +200 and +1 coin.
m_bumph:                                ; D = row (preserved through calls)
        ld      hl, (m_mx)
        inc     hl
        inc     hl
        call    m_srl4
        ld      e, l
        call    m_bqtry
        ret     c
        ld      hl, (m_mx)
        ld      bc, 13
        add     hl, bc
        call    m_srl4
        ld      e, l
m_bqtry:                                ; D = row, E = col; CY = handled
        call    m_taddr                 ; HL = &cell, A = tile id
        cp      MG_TILE_QMARK
        jr      z, m_bq1
        or      a                       ; CY = 0: not a ? (or used block)
        ret
m_bq1:  ld      a, MG_TILE_USED
        ld      (hl), a
        ld      a, d
        ld      (m_fixr), a
        ld      a, e
        ld      (m_fixc), a
        ld      a, e                    ; pop x = col*16+4 (split nibble)
        and     0x0F
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        add     a, 4
        ld      (m_popX), a
        ld      a, e
        srl     a
        srl     a
        srl     a
        srl     a
        ld      (m_popX+1), a
        ld      l, d                    ; pop y = row*16-8 (16-bit)
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      bc, 0xFFF8              ; -8
        add     hl, bc
        ld      (m_popY), hl
        ld      (m_popYo), hl
        ld      a, M_POP_T
        ld      (m_popT), a
        xor     a
        ld      (m_popw), a
        ld      a, (m_score)
        add     a, 2                    ; +200 = +2 hundreds
        ld      (m_score), a
        ld      hl, m_coins
        inc     (hl)
        scf
        ret

m_cellblit:                             ; D = row, E = col -> BLIT map cell
        call    m_taddr                 ; A = tile id (DE preserved)
        ld      (m_blit_src1), a
        ld      a, e                    ; dx = col*16 (split nibble: the
        and     0x0F                    ; 8-bit x16 trick wraps for col>=16)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      (m_blit), a
        ld      a, e
        srl     a
        srl     a
        srl     a
        srl     a
        ld      (m_blit+1), a
        ld      a, d
        and     0x0F
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      (m_blit+2), a
        ld      a, d
        srl     a
        srl     a
        srl     a
        srl     a
        ld      (m_blit+3), a
        ld      a, GPU_OP_BLIT
        ld      b, 2
        ld      hl, m_blit
        call    m_gpucmd
        ret

m_mrg:                                  ; merge m_mr0/mr1/mc0/mc1 into the
        ld      a, (m_er0)              ; erase rect (min rows/cols 0,
        ld      hl, m_mr0               ; max rows/cols 1).  er0/ec0 load
        cp      (hl)                    ; the CURRENT value first: keep it
        jr      c, m_mg1                ; when smaller (union top edge).
        ld      a, (m_mr0)              ; (mr0-first here once computed MAX
        ld      (m_er0), a              ; -- airborne ghosts, caught f10.)
m_mg1:  ld      a, (m_er1)
        ld      hl, m_mr1
        cp      (hl)
        jr      nc, m_mg2
        ld      a, (m_mr1)
        ld      (m_er1), a
m_mg2:  ld      a, (m_ec0)
        ld      hl, m_mc0
        cp      (hl)
        jr      c, m_mg3
        ld      a, (m_mc0)
        ld      (m_ec0), a
m_mg3:  ld      a, (m_ec1)
        ld      hl, m_mc1
        cp      (hl)
        jr      nc, m_mg4
        ld      a, (m_mc1)
        ld      (m_ec1), a
m_mg4:  ret

; ------------------------------------------------------------------
; m_fmt2: A = value 0..99, HL = tens-digit buffer address -> two ASCII
; digits written (subtract loop; no division opcodes needed).
; ------------------------------------------------------------------
m_fmt2:
        ld      c, '0'
m_fm1:  cp      10
        jr      c, m_fm2
        sub     10
        inc     c
        jr      m_fm1
m_fm2:  add     a, '0'
        ld      b, a
        ld      a, c
        ld      (hl), a
        inc     hl
        ld      a, b
        ld      (hl), a
        ret

m_hud:                                  ; patch HUD digits, send TEXT(s)
        ld      a, (m_hudd)             ; digits only on a change frame: the
        or      a                       ; FILL+TEXT pair is ~5 ms of engine
        jr      z, m_hdbn               ; tail per frame otherwise, and the
        ld      a, (m_score)            ; display-locked frame must fit the
        ld      hl, mg_hud_buf + MG_HUD_SCORE0  ; 16.7 ms period with room
        call    m_fmt2                  ; to spare (root cause #5)
        ld      a, (m_coins)            ; coins into "x00"
        ld      hl, mg_hud_buf + MG_HUD_COIN0
        call    m_fmt2
        ld      hl, (m_time)            ; hundreds digit of TIME
        ld      c, '0'
m_hd1:  ld      de, 100
        or      a
        sbc     hl, de
        jr      c, m_hd2
        inc     c
        jr      m_hd1
m_hd2:  add     hl, de                  ; restore t%100 (h = 0 again)
        ld      a, c
        ld      (mg_hud_buf + MG_HUD_TIME0), a
        ld      a, l
        ld      hl, mg_hud_buf + MG_HUD_TIME0 + 1
        call    m_fmt2
        ; Erase the 48-char line's band before re-texting it: TEXT glyphs
        ; are transparent, so without a FILL every update overprints the
        ; previous digits' strokes and TIME blurs into a smear (both
        ; pages alike -- the step-10 board symptom).  Map row 0 is pure
        ; sky (tile 0 = 0x2B) from x=0 through the line's end, so one
        ; FILL restores exactly the pre-text background.  x=0 and w=384
        ; satisfy the FILL 4-alignment.
        ld      a, GPU_OP_FILL
        ld      b, 2
        ld      hl, m_hudfill
        call    m_gpucmd
        ld      a, GPU_OP_TEXT
        ld      b, MG_HUD_LEN_WORDS
        ld      hl, mg_hud_buf
        call    m_gpucmd
m_hdbn:                                 ; banner rides every shot while
        ld      a, (m_bn)               ; active (static strokes, no
        or      a                       ; accumulation) -- not dirty-gated
        ret     z
        cp      1
        jr      nz, m_hd3
        ld      a, GPU_OP_TEXT
        ld      b, MG_BANNER_CLEAR_LEN
        ld      hl, mg_bn_clear
        call    m_gpucmd
        ret
m_hd3:  ld      a, GPU_OP_TEXT
        ld      b, MG_BANNER_OVER_LEN
        ld      hl, mg_bn_over
        call    m_gpucmd
        ret


m_rebuild:                              ; erase rect from m_ox/m_oy + sprite
        ld      hl, (m_oy)
        call    m_srl4
        ld      a, l
        ld      (m_er0), a
        ld      hl, (m_oy)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        ld      a, l
        cp      30
        jr      c, m_rb1
        ld      a, 29
m_rb1:  ld      (m_er1), a
        ; (no "rect fully below the map" sentinel: the walk skips an empty
        ; range by borrow, and er1 = er0 - 1 is NOT merge-safe -- with
        ; er0 > 30 the sentinel lands on row 30 and the goomba merge then
        ; walks the erase off-screen, which the engine rejects.  The clamp
        ; above plus the borrow skip is the whole empty case.)
m_rb2:  ld      hl, (m_ox)
        call    m_srl4
        ld      a, l
        ld      (m_ec0), a
        ld      hl, (m_ox)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        ld      a, l
        cp      40
        jr      c, m_rb3
        ld      a, 39
m_rb3:  ld      (m_ec1), a
        ; --- step 9: union in the other moving/changed rects ----------
        ; pending one-cell rect (coin collect)
        ld      a, (m_penf)
        or      a
        jr      z, m_rbu1
        ld      a, (m_penr)
        ld      (m_mr0), a
        ld      (m_mr1), a
        ld      a, (m_penc)
        ld      (m_mc0), a
        ld      (m_mc1), a
        call    m_mrg
m_rbu1: ; goomba: the erase cols must cover BOTH poses -- gxo (drawn
        ; last shot) and gx (drawn this shot).  WIN/DYING freeze the
        ; patrol mid-step, leaving gxo stale, while m_sh_goom keeps
        ; redrawing the frozen goomba with the walk frame flipping every
        ; 16 fno ticks; an erase keyed to gxo alone then misses the cells
        ; gx has stepped into, and the old frame's outline pixels stay on
        ; the page and flicker with each frame flip (the stomp re-syncs
        ; gxo to the frozen gx, so squash/removal are covered either way).
        ld      a, (m_gpw)
        or      a
        jr      z, m_rbu2
        ld      hl, (m_gxo)
        call    m_srl4
        ld      d, l                    ; D = gxo cell lo
        ld      hl, (m_gx)
        call    m_srl4
        ld      a, d
        cp      l
        jr      c, m_rbu1c              ; gxo lo smaller: keep it
        ld      a, l
m_rbu1c:
        ld      (m_mc0), a
        ld      hl, (m_gxo)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        ld      d, l                    ; D = gxo cell hi
        ld      hl, (m_gx)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        ld      a, d
        cp      l
        jr      nc, m_rbu1d             ; gxo hi bigger: keep it
        ld      a, l
m_rbu1d:
        cp      40
        jr      c, m_rbu1e
        ld      a, 39
m_rbu1e:
        ld      (m_mc1), a
        ld      hl, (m_gy)
        call    m_srl4
        ld      a, l
        ld      (m_mr0), a
        ld      hl, (m_gy)
        ld      bc, 15
        add     hl, bc
        call    m_srl4
        cp      30
        jr      c, m_rbu1b
        ld      a, 29
m_rbu1b:
        ld      (m_mr1), a
        call    m_mrg
m_rbu2: ; keep the was-present flags in step with this frame's draws
        ld      a, (m_ga)
        or      a
        jr      z, m_rbu3
        ld      a, 1
m_rbu3: ld      (m_gpw), a
        ; pop (cols from m_popX -- the pop's x; rows from m_popYo, which
        ; m_popmv refreshes every live frame)
        ld      a, (m_popw)
        or      a
        jr      z, m_rbu5
        ld      hl, (m_popX)
        call    m_srl4
        ld      a, l
        ld      (m_mc0), a
        ld      hl, (m_popX)
        ld      bc, 7
        add     hl, bc
        call    m_srl4
        cp      40
        jr      c, m_rbu4
        ld      a, 39
m_rbu4: ld      (m_mc1), a
        ld      hl, (m_popYo)
        call    m_srl4
        ld      a, l
        ld      (m_mr0), a
        ld      hl, (m_popYo)
        ld      bc, 7
        add     hl, bc
        call    m_srl4
        cp      30
        jr      c, m_rbu4a
        ld      a, 29
m_rbu4a:
        ld      (m_mr1), a
        call    m_mrg
m_rbu5: ld      a, (m_popT)
        or      a
        jr      z, m_rbu6
        ld      a, 1
m_rbu6: ld      (m_popw), a
        ; sprite draw is suppressed once its bottom edge would pass the
        ; 480 boundary (dy+h <= 480 is engine law; falling into the pit
        ; crosses it before the respawn fires)
        xor     a
        ld      (m_nodrw), a
        ld      a, (m_my+1)
        or      a
        jr      z, m_rb4                        ; y < 256: always drawable
        ld      a, (m_my)
        cp      465 % 256                       ; 0x1D1 = 465
        jr      nc, m_rb5
        ld      a, (m_my+1)
        cp      1
        jr      z, m_rb4
m_rb5:  ld      a, 1
        ld      (m_nodrw), a
m_rb4:  ld      hl, (m_mx)                      ; sprite BLIT_T params
        ld      (m_blitt), hl
        ld      hl, (m_my)
        ld      (m_blitt+2), hl
        ld      a, (m_frame)
        add     a, MG_OFF_MARIO / 256           ; staging mid byte, frame 0
        ld      (m_blitt_src1), a
        ret

m_shot:                                 ; one 2-shot pass on the hidden page
        ld      a, (m_er0)
        ld      (m_ri), a
        ld      a, (m_er1)
        ld      hl, m_ri
        sub     (hl)                            ; carry => empty row range
        jr      c, m_sh_spr
        inc     a
        ld      (m_row), a
m_sh_r: ld      a, (m_ec0)
        ld      (m_ci), a
        ld      a, (m_ec1)
        ld      hl, m_ci
        sub     (hl)
        inc     a
        ld      (m_col), a
m_sh_c: ld      a, (m_ri)
        ld      d, a
        ld      a, (m_ci)
        ld      e, a
        call    m_cellblit
        ld      hl, m_ci
        inc     (hl)
        ld      a, (m_col)
        dec     a
        ld      (m_col), a
        jr      nz, m_sh_c
        ld      hl, m_ri
        inc     (hl)
        ld      a, (m_row)
        dec     a
        ld      (m_row), a
        jr      nz, m_sh_r
m_sh_spr:
        ; one-cell fixup (? -> used) before the sprites
        ld      a, (m_fixr)
        inc     a
        jr      z, m_sh_co                      ; 0xFF: none pending
        dec     a                               ; (the inc was only the 0xFF
        ld      d, a                            ; test -- D takes fixr itself)
        ld      a, (m_fixc)
        ld      e, a
        call    m_cellblit
m_sh_co:                                ; alive coins, 2-frame blink
        ; Loop state lives in RAM: m_gpucmd clobbers BC/DE/HL (RST 08h
        ; discipline -- the kernel's own word loop drains C to 0, which
        ; once turned this into a 255-iteration walk past the table).
        ; m_col/m_row are the erase walk's scratch, already consumed and
        ; re-initialized by m_shot before this point.
        ld      hl, mg_coin_cols
        ld      a, 0x01
        ld      (m_col), a              ; bit mask
        ld      a, MG_N_COINS
        ld      (m_row), a              ; iterations left
m_sc1:  push    hl
        ld      a, (m_coinM)
        ld      b, a
        ld      a, (m_col)
        and     b
        jr      z, m_sc2
        ld      a, (hl)
        and     0x0F
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        ld      e, a                            ; dx lo
        ld      a, (hl)
        srl     a
        srl     a
        srl     a
        srl     a
        ld      d, a                            ; dx hi
        ld      hl, m_blittc
        ld      (hl), e
        inc     hl
        ld      (hl), d
        inc     hl
        ld      a, MG_COIN_ROW * 16 % 256
        ld      (hl), a                         ; dy lo = 368
        inc     hl
        ld      a, MG_COIN_ROW * 16 / 256
        ld      (hl), a                         ; dy hi
        ld      a, (m_fno)
        srl     a
        srl     a
        srl     a
        srl     a
        and     1
        add     a, MG_OFF_COIN / 256
        ld      (m_blittc_src1), a
        ld      a, GPU_OP_BLIT_T
        ld      b, 2
        ld      hl, m_blittc
        call    m_gpucmd
m_sc2:  pop     hl
        inc     hl
        ld      a, (m_col)
        sla     a
        ld      (m_col), a
        ld      a, (m_row)
        dec     a
        ld      (m_row), a
        jr      nz, m_sc1
        call    m_sh_goom
        call    m_sh_pop
        call    m_hud
        ld      a, (m_nodrw)                    ; mario: suppressed while
        or      a                               ; sinking out of the pit
        ret     nz
        ld      a, GPU_OP_BLIT_T
        ld      b, 2
        ld      hl, m_blitt
        call    m_gpucmd
        ret

m_sh_goom:                              ; goomba: walk 2-frame / squash
        ld      a, (m_ga)
        or      a
        ret     z
        ld      hl, (m_gx)
        ld      (m_blittg), hl
        ld      hl, (m_gy)
        ld      (m_blittg+2), hl
        cp      2
        jr      z, m_sgd
        ld      a, (m_fno)
        srl     a
        srl     a
        srl     a
        srl     a
        and     1
        add     a, MG_OFF_GOOMBA / 256
        jr      m_sgs
m_sgd:  ld      a, MG_OFF_GOOMBA / 256 + 2      ; squash pose
m_sgs:  ld      (m_blittg_src1), a
        ld      a, GPU_OP_BLIT_T
        ld      b, 2
        ld      hl, m_blittg
        call    m_gpucmd
        ret

m_sh_pop:                               ; coin pop 8x8, 3 frames rising
        ld      a, (m_popT)
        or      a
        ret     z
        ld      a, (m_popX)
        ld      (m_blittp), a
        ld      a, (m_popX+1)
        ld      (m_blittp+1), a
        ld      hl, (m_popY)
        ld      (m_blittp+2), hl
        ld      a, (m_popT)
        dec     a
        srl     a
        srl     a
        srl     a                               ; (T-1)>>3 = 0..2
        ld      c, a
        ld      a, 2
        sub     c                               ; reverse: spawn = frame 0
        add     a, MG_OFF_POP / 256
        ld      (m_blittp_src1), a
        ld      a, GPU_OP_BLIT_T
        ld      b, 2
        ld      hl, m_blittp
        call    m_gpucmd
        ret

m_flipw:                                ; drain, flip, wait until applied
        push    af
        push    bc
        push    de
        push    hl
        ld      a, SYS_GPU2_WAIT_IDLE
        ld      b, 100
        rst     0x08
        or      a
        jp      nz, m_waifail
        ld      a, (m_page)
        xor     1
        ld      (m_page), a
        ld      e, a
        ld      a, SYS_GPU2_PAGE_FLIP
        rst     0x08
        or      a
        jp      nz, m_modestuck
        ld      a, 10
        call    m_wt
        ld      c, 0                            ; overrun flag for this poll
m_fw_p: in      a, (GPU_PAGE_REG)
        and     0x03                            ; {pending, active}
        ld      hl, m_page
        cp      (hl)                            ; active==page, pending clear
        jr      z, m_fw_d
        call    m_left
        jp      z, m_modestuck
        cp      8                               ; >= 8 ticks left: the poll is
        jr      nc, m_fw_p                      ; <= 2 ticks old and caught the
        ld      c, 1                            ; first apply edge; 1..7 left =
        jr      m_fw_p                          ; 3..9 ticks = missed it (frame
m_fw_d: ld      a, c                            ; overrun) -- tally for the '.'
        or      a                               ; serial telemetry (board
        jr      z, m_fw_d2                      ; evidence for root cause #5)
        ld      hl, m_ovct
        inc     (hl)
m_fw_d2:pop     hl
        pop     de
        pop     bc
        pop     af
        ret

m_render:
        call    m_hudck                 ; once per frame, BEFORE shot 1: a
        call    m_rebuild               ; digit change must repaint on both
        call    m_shot                  ; pages (2-shot discipline), so the
        call    m_flipw                 ; dirty flag survives until shot 2
        call    m_shot
        xor     a
        ld      (m_hudd), a             ; both shots consumed the digit-band
        ld      (m_penf), a             ; flag / one-shot erase-repaint rects
        ld      a, 0xFF
        ld      (m_fixr), a
        ret

m_hudck:                                ; digits changed since last drawn?
        ld      a, (m_time)             ; compares the bytes m_hud formats;
        ld      hl, m_hudt              ; runs before shot 1 so BOTH pages
        cp      (hl)                    ; get the update (2-shot rule)
        jr      nz, m_hudck1
        ld      a, (m_time+1)
        ld      hl, m_hudt+1
        cp      (hl)
        jr      nz, m_hudck1
        ld      a, (m_score)
        ld      hl, m_huds
        cp      (hl)
        jr      nz, m_hudck1
        ld      a, (m_coins)
        ld      hl, m_hudc
        cp      (hl)
        jr      z, m_hudck2
m_hudck1:
        ld      a, (m_time)
        ld      hl, m_hudt
        ld      (hl), a
        ld      a, (m_time+1)
        ld      hl, m_hudt+1
        ld      (hl), a
        ld      a, (m_score)
        ld      hl, m_huds
        ld      (hl), a
        ld      a, (m_coins)
        ld      hl, m_hudc
        ld      (hl), a
        ld      a, 1
        ld      (m_hudd), a
        ret
m_hudck2:
        xor     a
        ld      (m_hudd), a
        ret

; ------------------------------------------------------------------
; Deadline helpers (gb2_wt idiom) via the real SYS_GET_TICKS: the
; handler copies 4 LE bytes of TICK_COUNT to (DE) -- the low byte is
; all the mod-256 deadlines need.
; ------------------------------------------------------------------
m_wt:                                   ; A = deadline ticks from now
        ld      (m_delay), a
        push    de
        ld      de, m_now
        ld      a, SYS_GET_TICKS
        rst     0x08
        pop     de
        ld      a, (m_now)
        ld      hl, m_delay
        add     a, (hl)
        ld      (m_target), a
        ret

m_left:
        push    de
        ld      de, m_now
        ld      a, SYS_GET_TICKS
        rst     0x08
        pop     de
        ld      a, (m_target)
        ld      hl, m_now
        sub     (hl)
        ret

m_ovlog:                                ; '.' + 2 hex digits per TIME unit:
        push    af                      ; frames whose flip missed its
        push    bc                      ; first apply edge in that window
        push    de                      ; (a healthy cadence prints ".00"
        push    hl                      ; once per second on the serial)
        ld      a, (m_ovct)
        ld      hl, m_ovct
        ld      (hl), 0
        ld      d, a
        ld      e, '.'
        call    m_dbg
        ld      a, d
        and     0xF0
        srl     a
        srl     a
        srl     a
        srl     a
        call    m_ovhx
        ld      a, d
        and     0x0F
        call    m_ovhx
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

m_ovhx:                                 ; A = nibble -> its hex char
        add     a, '0'
        cp      '9' + 1
        jr      c, m_ovhx1
        add     a, 'A' - '9' - 1
m_ovhx1:
        ld      e, a
        jp      m_dbg

; Serial marker helper: preserves everything.
m_dbg:
        push    de
        push    af
        push    bc
        push    hl
        ld      a, SYS_DEBUG_PUTC
        rst     0x08
        pop     hl
        pop     bc
        pop     af
        pop     de
        ret

; Failure exits.  Letters match the header table.
m_nosig:                ld      e, 'N'
        jp      m_fail
m_flushstuck:           ld      e, 'S'
        jp      m_fail
m_dirtyphase:           ld      e, 'P'
        jp      m_fail
m_errlatched:           ld      e, 'E'
        jp      m_fail
m_badfree:              ld      e, 'F'
        jp      m_fail
m_timeout:              ld      e, 'T'
        jp      m_fail
m_modestuck:            ld      e, 'M'
        jp      m_fail
m_cntmis:               ld      e, 'W'
        jp      m_fail
m_statuserr:            ld      e, 'R'
        jp      m_fail
m_waifail:              ; WAIT_IDLE error code: FAULT -> E, else T
        cp      ERR_GPU_FAULT
        jp      z, m_errlatched
        jp      m_timeout

m_fail:
        call    m_dbg
        ; Every exit path restores text mode (Stage 12 lesson), best
        ; effort: on timeout the letter is already on the wire.
        push    af
        ld      a, SYS_GPU2_MODE
        ld      e, 0
        rst     0x08
        ld      a, 10
        call    m_wt
m_frest:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jp      z, m_exit
        call    m_left
        jr      nz, m_frest
        pop     af
        jp      m_exit

m_exitp:                                ; Q: restore text mode, exit clean
        push    af
        ld      a, SYS_GPU2_MODE
        ld      e, 0
        rst     0x08
        ld      a, 10
        call    m_wt
m_qrest:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jp      z, m_exit
        call    m_left
        jr      nz, m_qrest
        pop     af
        jp      m_exit

; ------------------------------------------------------------------
; Data.  mario_gfx.inc carries byte blobs only (equates + db/dw); it
; MUST be included after the code: an include before the org would
; assemble it at address 0 and the later org would overlap it.
; ------------------------------------------------------------------
        include "mario_gfx.inc"

m_clr:          db      0x2B, 0x00, 0x00        ; CLEAR sky = tile 0 color

; HUD erase (m_hud): FILL the 48-char text line's band (x 0..383,
; y 0..15) back to sky before the TEXT redraws it.  x=0 and w=384 are
; 4-aligned as FILL requires; color = tile-0 sky.
m_hudfill:      db      0x00, 0x00              ; x = 0
                db      0x00, 0x00              ; y = 0
                db      0x80, 0x01              ; w = 384
                db      0x10, 0x00              ; h = 16
                db      0x2B                    ; color = sky
                db      0x00                    ; pad

; BLIT param template for one map cell (13 bytes: 3 header payload +
; 2 words with pads).  dx/dy and the src_off middle byte are patched
; per cell; w/h = 16 and src_off lo/hi = 0 are constants.
m_blit:         db      0x00, 0x00              ; dx u16 (patched)
                db      0x00, 0x00              ; dy u16 (patched)
                db      0x10, 0x00              ; w = 16
                db      0x10, 0x00              ; h = 16
                db      0x00                    ; src_off lo = 0
m_blit_src1:    db      0x00                    ; src_off mid = tile id
                db      0x00                    ; src_off hi = 0
                db      0x00, 0x00              ; word-2 pad

; BLIT_T template for the sprite (12 params + 1 pad: key byte after
; src_off).
m_blitt:        db      0x00, 0x00              ; dx u16 (patched)
                db      0x00, 0x00              ; dy u16 (patched)
                db      0x10, 0x00              ; w = 16
                db      0x10, 0x00              ; h = 16
                db      0x00                    ; src_off lo = 0
m_blitt_src1:   db      0x00                    ; src_off mid = base+frame
                db      0x00                    ; src_off hi = 0
                db      0x00                    ; key = 0x00 (transparent)
                db      0x00                    ; pad

; BLIT_T twins for the other sprites.  m_blitt belongs to Mario and is
; patched by m_rebuild; every draw owns its template so a later draw
; can never corrupt an earlier patch within the same shot.
m_blittg:       db      0x00, 0x00              ; dx u16 (patched)
                db      0x00, 0x00              ; dy u16 (patched)
                db      0x10, 0x00              ; w = 16
                db      0x10, 0x00              ; h = 16
                db      0x00                    ; src_off lo = 0
m_blittg_src1:  db      0x00                    ; src_off mid (patched)
                db      0x00                    ; src_off hi = 0
                db      0x00                    ; key = 0x00 (transparent)
                db      0x00                    ; pad

m_blittc:       db      0x00, 0x00              ; dx u16 (patched)
                db      0x00, 0x00              ; dy u16 = 368
                db      0x10, 0x00              ; w = 16
                db      0x10, 0x00              ; h = 16
                db      0x00                    ; src_off lo = 0
m_blittc_src1:  db      0x00                    ; src_off mid (patched)
                db      0x00                    ; src_off hi = 0
                db      0x00                    ; key = 0x00 (transparent)
                db      0x00                    ; pad

; 8x8 BLIT_T for the coin pop.
m_blittp:       db      0x00, 0x00              ; dx u16 (patched)
                db      0x00, 0x00              ; dy u16 (patched)
                db      0x08, 0x00              ; w = 8
                db      0x08, 0x00              ; h = 8
                db      0x00                    ; src_off lo = 0
m_blittp_src1:  db      0x00                    ; src_off mid (patched)
                db      0x00                    ; src_off hi = 0
                db      0x00                    ; key = 0x00 (transparent)
                db      0x00                    ; pad

; Scratch (payload RAM; carried as zeros inside the ZE image).
m_op:           defs    1
m_len:          defs    1
m_p:            defs    2
m_delay:        defs    1
m_target:       defs    1
m_now:          defs    4
m_base_lo:      defs    1
m_base_hi:      defs    1
m_blk:          defs    1
m_mapptr:       defs    2
m_row:          defs    1
m_col:          defs    1
m_ri:           defs    1
m_ci:           defs    1
m_page:         defs    1
; --- step 8 game state ---
m_tlast:        defs    1                       ; last frame tick (lo byte)
m_key:          defs    1                       ; poll result staging
m_keyv:         defs    1
m_kL:           defs    2                       ; tick16 of last LEFT make
m_kR:           defs    2                       ; RIGHT
m_kJ:           defs    2                       ; SPACE
m_jedge:        defs    1                       ; jump make pending
m_vx:           defs    1                       ; signed: -2 / 0 / +2
m_dy:           defs    1                       ; signed sub-step remainder
m_stp:          defs    1
m_vy:           defs    2                       ; 8.8 signed (lo, hi)
m_mx:           defs    2                       ; sprite x (lo, hi)
m_my:           defs    2                       ; sprite y
m_ox:           defs    2                       ; frame-start x (erase rect)
m_oy:           defs    2
m_gnd:          defs    1
m_anim:         defs    1
m_frame:        defs    1                       ; staging frame id 0..3
m_fno:          defs    1                       ; total frame counter
m_nodrw:        defs    1                       ; sprite below y=465: skip draw
m_hR:           defs    1
m_hL:           defs    1
m_er0:          defs    1                       ; erase rect rows/cols (incl)
m_er1:          defs    1
m_ec0:          defs    1
m_ec1:          defs    1
; --- step 9 entities / rules ---
m_state:        defs    1                       ; 0 PLAY, 1 DYING, 2 OVER, 3 WIN
m_lives:        defs    1
m_score:        defs    1                       ; bonus hundreds, binary 0..26
m_coins:        defs    1                       ; 0..99 binary
m_time:         defs    2                       ; 300 down to 0
m_tsub:         defs    1                       ; frames toward next TIME unit
m_hudd:         defs    1                       ; HUD digits dirty (both shots)
m_hudt:         defs    2                       ; last drawn TIME (dirty test)
m_huds:         defs    1                       ; last drawn score
m_hudc:         defs    1                       ; last drawn coins
m_ovct:         defs    1                       ; flip missed-edge tally (serial)
m_quit:         defs    1
m_rst:          defs    1
m_bn:           defs    1                       ; banner: 1 CLEAR, 2 GAME OVER
m_dt:           defs    1                       ; death animation frames left
m_gx:           defs    2
m_gy:           defs    2
m_gxo:          defs    2                       ; goomba pre-move x (erase rect)
m_gd:           defs    1                       ; patrol velocity (0xFE / 0x02)
m_ga:           defs    1                       ; 0 gone, 1 walking, 2 squashed
m_gt:           defs    1                       ; squash countdown
m_gpw:          defs    1                       ; goomba present last shot (erase)
m_coinM:        defs    1                       ; alive mask, bit i = coin i
m_cx:           defs    2                       ; coin x scratch
m_cgc:          defs    1                       ; coin column scratch
m_penr:         defs    1                       ; pending one-cell erase rect
m_penc:         defs    1
m_penf:         defs    1
m_fixr:         defs    1                       ; ? -> used repaint (0xFF none)
m_fixc:         defs    1
m_popX:         defs    2
m_popY:         defs    2
m_popYo:        defs    2                       ; pop position last shot (erase)
m_popT:         defs    1
m_popw:         defs    1                       ; pop present last shot (erase)
m_mr0:          defs    1                       ; m_mrg merge rect (rows/cols)
m_mr1:          defs    1
m_mc0:          defs    1
m_mc1:          defs    1
m_mapram:       defs    MG_MAP_ROWS * MG_MAP_COLS
