; EDCJK -- mixed CJK/English graphical text editor (assembly, direct 46h/47h path).
;
; 16 lines x 38 u16 cells (editdoc.inc): cell 0 blank, high byte 0 => ASCII,
; else GB2312 two-byte code.  Each redraw: CLEAR hidden page, draw cells
; (ASCII 8px via CHAR, CJK 16px via CJK_CHAR), draw cursor underline, then
; toggle page (double buffer).  Keys: printable ASCII insert, Backspace,
; arrows, ESC exit, and '`' enters GB 区位码 hex input (4 hex digits =
; 0xD6D0 style GB code -> insert CJK cell).  Arbitrary glyphs need the full
; font loaded (CF path); embedded subset covers the demo document + 中.
;
;   Build: z80asm -b -o=build/edcjk_payload.bin src/edcjk.asm ; pack_app.ps1
;   Probe: tests/probe_edit.py

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

ed_entry:
        in      a, (GPU_STATUS)
        and     GPU_STATUS_SIGNATURE
        jp      z, ed_fail
        ld      a, GPU_CMDCTL_FLUSH | GPU_CMDCTL_CLRERR
        out     (GPU_CMDCTL_REG), a
        ld      a, 25
        call    ed_wt
ed_fl:
        in      a, (GPU_CMDCTL_REG)
        bit     3, a
        jr      nz, ed_flok
        call    ed_left
        jr      nz, ed_fl
        jp      ed_fail
ed_flok:
        ld      a, GPU_MODE_GRAPHICS
        out     (GPU_MODE_REG), a
        ld      a, 10
        call    ed_wt
ed_mp:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jr      nz, ed_mpok
        call    ed_left
        jr      nz, ed_mp
        jp      ed_fail
ed_mpok:
        ld      a, CJK_NGEN
        ld      (ed_gcnt), a
        ld      hl, cjk_font_blobs
ed_load:
        push    hl
        ld      a, GPU_OP_FONT_LOAD
        ld      b, 8
        call    ed_snd
        pop     hl
        ld      de, 43
        add     hl, de
        ld      a, (ed_gcnt)
        dec     a
        ld      (ed_gcnt), a
        jr      nz, ed_load
        xor     a
        ld      (ed_rl), a
        ld      (ed_cl), a
        call    ed_redraw

ed_keyloop:
        ld      a, SYS_CONSOLE_POLL
        rst     0x08
        or      a
        jr      z, ed_keyloop
        ld      a, l
        ld      (ed_key), a
        ld      a, (ed_mode)
        or      a
        jp      nz, ed_hexkey
        ld      a, (ed_key)
        cp      0x60
        jp      z, ed_enterhex
        cp      0x1B
        jp      z, ed_exit
        cp      0x08
        jp      z, ed_h_bs
        cp      0x11
        jp      z, ed_h_up
        cp      0x12
        jp      z, ed_h_dn
        cp      0x13
        jp      z, ed_h_rt
        cp      0x14
        jp      z, ed_h_lf
        cp      0x20
        jr      c, ed_keyloop
        cp      0x7F
        jr      nc, ed_keyloop
        call    ed_ins
        jp      ed_after
ed_h_bs:                call    ed_bs
        jp      ed_after
ed_h_up:                call    ed_up
        jp      ed_after
ed_h_dn:                call    ed_dn
        jp      ed_after
ed_h_rt:                call    ed_rt
        jp      ed_after
ed_h_lf:                call    ed_lf
        jp      ed_after
ed_after:
        call    ed_redraw
        jp      ed_keyloop

; ---- GB hex input mode -------------------------------------------
ed_enterhex:
        ld      a, 1
        ld      (ed_mode), a
        xor     a
        ld      (ed_hc), a
        ld      (ed_hv), a
        ld      (ed_hv+1), a
        jp      ed_keyloop
ed_hexkey:
        ld      a, (ed_key)
        cp      0x1B
        jr      nz, ed_hex_digit
        xor     a
        ld      (ed_mode), a
        jp      ed_keyloop
ed_hex_digit:
        call    ed_hexval
        jp      c, ed_keyloop
        ld      (ed_nib), a
        ld      hl, (ed_hv)
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      a, (ed_nib)
        or      l
        ld      l, a
        ld      (ed_hv), hl
        ld      a, (ed_hc)
        inc     a
        ld      (ed_hc), a
        cp      4
        jp      nz, ed_keyloop
        call    ed_inscjk
        xor     a
        ld      (ed_mode), a
        ld      (ed_hc), a
        jp      ed_after
ed_hexval:
        cp      0x30
        jr      c, ehv_bad
        cp      0x3A
        jr      c, ehv_num
        cp      0x41
        jr      c, ehv_bad
        cp      0x47
        jr      c, ehv_upper
        cp      0x61
        jr      c, ehv_bad
        cp      0x67
        jr      c, ehv_lower
ehv_bad:
        scf
        ret
ehv_num:
        sub     0x30
        or      a
        ret
ehv_upper:
        sub     0x37
        or      a
        ret
ehv_lower:
        sub     0x57
        or      a
        ret

; ---- redraw -------------------------------------------------------
ed_redraw:
        ld      a, GPU_OP_CLEAR
        ld      b, 0
        ld      hl, ed_clr
        call    ed_snd
        xor     a
        ld      (ed_rr), a
ed_rloop:
        ld      a, (ed_rr)
        cp      EDIT_LINES
        jp      nc, ed_rdone
        ld      a, (ed_rr)
        call    ed_rowy
        ld      (ed_y), hl
        ld      a, 8
        ld      (ed_x), a
        xor     a
        ld      (ed_x+1), a
        xor     a
        ld      (ed_cc), a
ed_cloop:
        ld      a, (ed_rr)
        ld      hl, edit_init_len
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      hl, ed_cc
        cp      (hl)
        jp      z, ed_lend
        jp      c, ed_lend
        call    ed_celladdr
        ld      a, (hl)
        ld      (ed_clo), a
        inc     hl
        ld      a, (hl)
        ld      (ed_chi), a
        or      a
        jr      nz, ed_cjkdraw
        ld      a, (ed_x)
        ld      (ed_cb+0), a
        ld      a, (ed_x+1)
        ld      (ed_cb+1), a
        ld      a, (ed_y)
        ld      (ed_cb+2), a
        ld      a, (ed_y+1)
        ld      (ed_cb+3), a
        ld      a, (ed_clo)
        ld      (ed_cb+4), a
        ld      a, 0xFF
        ld      (ed_cb+5), a
        xor     a
        ld      (ed_cb+6), a
        ld      (ed_cb+7), a
        ld      a, GPU_OP_CHAR
        ld      b, 1
        ld      hl, ed_cb
        call    ed_snd
        ld      hl, (ed_x)
        ld      de, 8
        add     hl, de
        ld      (ed_x), hl
        jr      ed_cnext
ed_cjkdraw:
        call    ed_idxcalc
        ld      a, (ed_x)
        ld      (ed_jb+0), a
        ld      a, (ed_x+1)
        ld      (ed_jb+1), a
        ld      a, (ed_y)
        ld      (ed_jb+2), a
        ld      a, (ed_y+1)
        ld      (ed_jb+3), a
        ld      a, (ed_idx)
        ld      (ed_jb+4), a
        ld      a, (ed_idx+1)
        ld      (ed_jb+5), a
        ld      a, 0xFF
        ld      (ed_jb+6), a
        xor     a
        ld      (ed_jb+7), a
        ld      a, GPU_OP_CJK
        ld      b, 1
        ld      hl, ed_jb
        call    ed_snd
        ld      hl, (ed_x)
        ld      de, 16
        add     hl, de
        ld      (ed_x), hl
ed_cnext:
        ld      a, (ed_cc)
        inc     a
        ld      (ed_cc), a
        jp      ed_cloop
ed_lend:
        ld      a, (ed_rr)
        inc     a
        ld      (ed_rr), a
        jp      ed_rloop
ed_rdone:
        call    ed_cursor
        ld      a, 220
        call    ed_wd
        call    ed_page
        ret

; ---- cursor underline --------------------------------------------
ed_cursor:
        ld      a, 8
        ld      (ed_x), a
        xor     a
        ld      (ed_x+1), a
        xor     a
        ld      (ed_c2), a
ed_cur_l:
        ld      a, (ed_c2)
        ld      hl, ed_cl
        cp      (hl)
        jr      nc, ed_cur_done
        ld      a, (ed_rl)
        ld      (ed_rr), a
        ld      a, (ed_c2)
        ld      (ed_cc), a
        call    ed_celladdr
        inc     hl
        ld      a, (hl)
        or      a
        jr      nz, ed_cur_16
        ld      hl, (ed_x)
        ld      de, 8
        add     hl, de
        ld      (ed_x), hl
        jr      ed_cur_next
ed_cur_16:
        ld      hl, (ed_x)
        ld      de, 16
        add     hl, de
        ld      (ed_x), hl
ed_cur_next:
        ld      a, (ed_c2)
        inc     a
        ld      (ed_c2), a
        jr      ed_cur_l
ed_cur_done:
        ld      a, (ed_rl)
        ld      hl, edit_init_len
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      hl, ed_cl
        cp      (hl)
        jr      z, ed_cur_w8
        jr      c, ed_cur_w8
        ld      a, (ed_rl)
        ld      (ed_rr), a
        ld      a, (ed_cl)
        ld      (ed_cc), a
        call    ed_celladdr
        inc     hl
        ld      a, (hl)
        or      a
        jr      nz, ed_cur_w16
ed_cur_w8:
        ld      a, 8
        jr      ed_cur_wset
ed_cur_w16:
        ld      a, 16
ed_cur_wset:
        ld      (ed_wlo), a
        xor     a
        ld      (ed_whi), a
        ld      a, (ed_rl)
        call    ed_rowy
        ld      de, 14
        add     hl, de
        ld      (ed_y), hl
        ld      a, (ed_x)
        ld      (ed_fb+0), a
        ld      a, (ed_x+1)
        ld      (ed_fb+1), a
        ld      a, (ed_y)
        ld      (ed_fb+2), a
        ld      a, (ed_y+1)
        ld      (ed_fb+3), a
        ld      a, (ed_wlo)
        ld      (ed_fb+4), a
        ld      a, (ed_whi)
        ld      (ed_fb+5), a
        ld      a, 2
        ld      (ed_fb+6), a
        xor     a
        ld      (ed_fb+7), a
        ld      a, 0x1F
        ld      (ed_fb+8), a
        xor     a
        ld      (ed_fb+9), a
        ld      (ed_fb+10), a
        ld      (ed_fb+11), a
        ld      (ed_fb+12), a
        ld      a, GPU_OP_FILL
        ld      b, 2
        ld      hl, ed_fb
        call    ed_snd
        ret

; ---- helpers ------------------------------------------------------
ed_rowy:                ; A=row -> HL=16+18*row
        ld      l, a
        ld      h, 0
        add     hl, hl
        ld      d, h
        ld      e, l
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, de
        ld      de, 16
        add     hl, de
        ret

ed_celladdr:            ; (ed_rr,ed_cc) -> HL=&edit_init_buf[r*38+c]
        ld      a, (ed_rr)
        ld      b, a
        ld      hl, 0
        ld      de, 76
eca_l:  ld      a, b
        or      a
        jr      z, eca_d
        add     hl, de
        dec     b
        jr      eca_l
eca_d:
        ld      a, (ed_cc)
        add     a, a
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      de, edit_init_buf
        add     hl, de
        ret

ed_idxcalc:             ; (ed_chi,ed_clo) -> ed_idx
        ld      a, (ed_chi)
        sub     0xA1
        ld      b, a
        ld      hl, 0
        ld      de, 94
edi_l:  ld      a, b
        or      a
        jr      z, edi_d
        add     hl, de
        dec     b
        jr      edi_l
edi_d:
        ld      a, (ed_clo)
        sub     0xA1
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      (ed_idx), hl
        ret

; ---- edit ops -----------------------------------------------------
ed_ins:
        ld      a, (ed_rl)
        ld      (ed_rr), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      (ed_n), a
        cp      EDIT_COLS
        ret     nc
        ld      a, (ed_n)
        ld      (ed_c3), a
ed_ins_shift:
        ld      a, (ed_c3)
        ld      hl, ed_cl
        cp      (hl)
        jr      z, ed_ins_place
        jr      c, ed_ins_place
        ld      a, (ed_c3)
        ld      (ed_cc), a
        call    ed_celladdr
        push    hl
        ld      a, (ed_c3)
        dec     a
        ld      (ed_cc), a
        call    ed_celladdr
        pop     de
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        ld      a, (hl)
        ld      (de), a
        ld      a, (ed_c3)
        dec     a
        ld      (ed_c3), a
        jr      ed_ins_shift
ed_ins_place:
        ld      a, (ed_cl)
        ld      (ed_cc), a
        call    ed_celladdr
        ld      a, (ed_key)
        ld      (hl), a
        inc     hl
        xor     a
        ld      (hl), a
        ld      a, (ed_n)
        inc     a
        ld      (ed_n), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (ed_n)
        ld      (hl), a
        ld      a, (ed_cl)
        inc     a
        ld      (ed_cl), a
        ret

ed_inscjk:
        ld      a, (ed_rl)
        ld      (ed_rr), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      (ed_n), a
        cp      EDIT_COLS
        ret     nc
        ld      a, (ed_n)
        ld      (ed_c3), a
ed_ic_shift:
        ld      a, (ed_c3)
        ld      hl, ed_cl
        cp      (hl)
        jr      z, ed_ic_place
        jr      c, ed_ic_place
        ld      a, (ed_c3)
        ld      (ed_cc), a
        call    ed_celladdr
        push    hl
        ld      a, (ed_c3)
        dec     a
        ld      (ed_cc), a
        call    ed_celladdr
        pop     de
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        ld      a, (hl)
        ld      (de), a
        ld      a, (ed_c3)
        dec     a
        ld      (ed_c3), a
        jr      ed_ic_shift
ed_ic_place:
        ld      a, (ed_cl)
        ld      (ed_cc), a
        call    ed_celladdr
        ld      a, (ed_hv)
        ld      (hl), a
        inc     hl
        ld      a, (ed_hv+1)
        ld      (hl), a
        ld      a, (ed_n)
        inc     a
        ld      (ed_n), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (ed_n)
        ld      (hl), a
        ld      a, (ed_cl)
        inc     a
        ld      (ed_cl), a
        ret

ed_bs:
        ld      a, (ed_cl)
        or      a
        ret     z
        ld      a, (ed_rl)
        ld      (ed_rr), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      (ed_n), a
        ld      a, (ed_cl)
        dec     a
        ld      (ed_c3), a
ed_bs_shift:
        ld      a, (ed_c3)
        inc     a
        ld      hl, ed_n
        cp      (hl)
        jr      nc, ed_bs_done
        ld      a, (ed_c3)
        ld      (ed_cc), a
        call    ed_celladdr
        push    hl
        ld      a, (ed_c3)
        inc     a
        ld      (ed_cc), a
        call    ed_celladdr
        pop     de
        ld      a, (hl)
        ld      (de), a
        inc     hl
        inc     de
        ld      a, (hl)
        ld      (de), a
        ld      a, (ed_c3)
        inc     a
        ld      (ed_c3), a
        jr      ed_bs_shift
ed_bs_done:
        ld      a, (ed_n)
        dec     a
        ld      (ed_n), a
        ld      hl, edit_init_len
        ld      a, (ed_rl)
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (ed_n)
        ld      (hl), a
        ld      a, (ed_cl)
        dec     a
        ld      (ed_cl), a
        ret

ed_up:
        ld      a, (ed_rl)
        or      a
        ret     z
        dec     a
        ld      (ed_rl), a
        call    ed_clamp
        ret
ed_dn:
        ld      a, (ed_rl)
        cp      15
        ret     nc
        inc     a
        ld      (ed_rl), a
        call    ed_clamp
        ret
ed_clamp:
        ld      a, (ed_rl)
        ld      hl, edit_init_len
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      hl, ed_cl
        cp      (hl)
        ret     nc
        ld      a, (ed_rl)
        ld      hl, edit_init_len
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      (ed_cl), a
        ret
ed_rt:
        ld      a, (ed_rl)
        ld      hl, edit_init_len
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)
        ld      hl, ed_cl
        cp      (hl)
        ret     z
        ret     c
        ld      a, (ed_cl)
        inc     a
        ld      (ed_cl), a
        ret
ed_lf:
        ld      a, (ed_cl)
        or      a
        ret     z
        dec     a
        ld      (ed_cl), a
        ret

; ---- exit --------------------------------------------------------
ed_exit:
ed_fail:
        xor     a
        out     (GPU_MODE_REG), a
        ld      a, 10
        call    ed_wt
ed_tb:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jr      z, ed_exit2
        call    ed_left
        jr      nz, ed_tb
ed_exit2:
        ld      a, SYS_APP_EXIT
        rst     0x08
        jp      ed_exit2

; ---- transport (room-gated) --------------------------------------
ed_snd:
        ld      (ed_op), a
        ld      a, b
        ld      (ed_lenb), a
        ld      (ed_p), hl
        ld      a, 25
        call    ed_wt
ed_room:
        in      a, (GPU_CMDCTL_REG)
        bit     2, a
        jp      nz, ed_fail
        bit     4, a
        jr      nz, ed_roomok
        call    ed_left
        jp      z, ed_fail
        jr      ed_room
ed_roomok:
        ld      a, (ed_op)
        out     (GPU_CMDDATA_REG), a
        ld      a, (ed_lenb)
        out     (GPU_CMDDATA_REG), a
        ld      hl, (ed_p)
        ld      b, 3
ed_hdr:
        ld      a, (hl)
        out     (GPU_CMDDATA_REG), a
        inc     hl
        djnz    ed_hdr
        ld      a, (ed_lenb)
        or      a
        ret     z
        ld      b, a
ed_word:
        ld      c, 5
ed_wb:
        ld      a, (hl)
        out     (GPU_CMDDATA_REG), a
        inc     hl
        dec     c
        jr      nz, ed_wb
        djnz    ed_word
        ret

ed_wd:
        call    ed_wt
ed_wdl:
        in      a, (GPU_CMDCTL_REG)
        bit     2, a
        jp      nz, ed_fail
        bit     1, a
        jr      nz, ed_wdx
        call    ed_left
        jp      z, ed_fail
        jr      ed_wdl
ed_wdx:
        ret

ed_page:
        in      a, (GPU_PAGE_REG)
        xor     1
        and     1
        ld      (ed_pg), a
        out     (GPU_PAGE_REG), a
        ld      a, 10
        call    ed_wt
ed_pw:
        in      a, (GPU_PAGE_REG)
        and     1
        ld      b, a
        ld      a, (ed_pg)
        cp      b
        jr      z, ed_pwok
        call    ed_left
        jr      nz, ed_pw
ed_pwok:
        ret

ed_wt:
        ld      (ed_delay), a
        ld      de, ed_now
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (ed_now)
        ld      hl, ed_delay
        add     a, (hl)
        ld      (ed_target), a
        ret
ed_left:
        ld      de, ed_now
        ld      a, SYS_GET_TICKS
        rst     0x08
        ld      a, (ed_target)
        ld      hl, ed_now
        sub     (hl)
        ret

; ---- data ---------------------------------------------------------
ed_clr:         db      0x03, 0x00, 0x00

ed_rl:          defs    1
ed_cl:          defs    1
ed_rr:          defs    1
ed_cc:          defs    1
ed_c2:          defs    1
ed_c3:          defs    1
ed_n:           defs    1
ed_key:         defs    1
ed_gcnt:        defs    1
ed_pg:          defs    1
ed_mode:        defs    1
ed_hc:          defs    1
ed_nib:         defs    1
ed_hv:          defs    2
ed_wlo:         defs    1
ed_whi:         defs    1
ed_clo:         defs    1
ed_chi:         defs    1
ed_x:           defs    2
ed_y:           defs    2
ed_idx:         defs    2
ed_op:          defs    1
ed_lenb:        defs    1
ed_p:           defs    2
ed_delay:       defs    1
ed_target:      defs    1
ed_now:         defs    4
ed_cb:          defs    8
ed_jb:          defs    8
ed_fb:          defs    13

        include "editdoc.inc"
