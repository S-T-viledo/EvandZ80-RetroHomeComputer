; FLTEST -- exercise fontload.inc's fl_put_chunk encoding without a real FS.
; Fills a 1020-byte buffer with i&0xFF, FONT_LOADs it at dst 0, then fills 212
; bytes with (3*i)&0xFF and FONT_LOADs at dst 1020 (proves dst advance and a
; non-255-word tail).  probe_fltest.py decodes the 46h stream and checks that
; the two FONT_LOAD commands carry exactly those bytes at those dsts.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

fltest_entry:
        ld      e, '1'
        call    fltest_dbg
        in      a, (GPU_STATUS)
        and     GPU_STATUS_SIGNATURE
        jp      z, fltest_fail
        ld      e, '2'
        call    fltest_dbg
        ld      a, GPU_CMDCTL_FLUSH | GPU_CMDCTL_CLRERR
        out     (GPU_CMDCTL_REG), a
        ld      a, 25
        call    fl_wt
fltest_fl:
        in      a, (GPU_CMDCTL_REG)
        bit     3, a
        jr      nz, fltest_flok
        call    fl_left
        jr      nz, fltest_fl
        jp      fltest_fail
fltest_flok:
        ; pattern 1: 1020 bytes = i & 0xFF
        ld      hl, fl_filebuf
        ld      bc, 1020
        ld      d, 0
fltest_f1:
        ld      a, d
        ld      (hl), a
        inc     hl
        inc     d
        dec     bc
        ld      a, b
        or      c
        jr      nz, fltest_f1
        xor     a
        ld      (fl_dst + 0), a
        ld      (fl_dst + 1), a
        ld      (fl_dst + 2), a
        ld      hl, fl_filebuf
        ld      bc, 1020
        call    fl_put_chunk
        ld      e, '3'
        call    fltest_dbg
        ; pattern 2: 212 bytes = (3*i) & 0xFF
        ld      hl, fl_filebuf
        ld      bc, 212
        ld      d, 0
fltest_f2:
        ld      a, d
        add     a, d
        add     a, d
        ld      (hl), a
        inc     hl
        inc     d
        dec     bc
        ld      a, b
        or      c
        jr      nz, fltest_f2
        ld      hl, fl_filebuf
        ld      bc, 212
        call    fl_put_chunk
        ld      e, '4'
        call    fltest_dbg
        ; drain
        ld      a, 100
        call    fl_wt
fltest_wd:
        in      a, (GPU_CMDCTL_REG)
        bit     2, a
        jp      nz, fltest_fail
        bit     1, a
        jr      nz, fltest_wdok
        call    fl_left
        jr      nz, fltest_wd
        jp      fltest_fail
fltest_wdok:
        ld      e, '5'
        call    fltest_dbg
        ld      e, 'O'
        call    fltest_dbg
        ld      e, 'K'
        call    fltest_dbg
        jp      fltest_exit
fltest_fail:
        ld      e, 'E'
        call    fltest_dbg
fltest_exit:
        ld      a, SYS_APP_EXIT
        rst     0x08
        jp      fltest_exit

fltest_dbg:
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

        include "fontload.inc"
