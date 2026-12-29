; CJKCF -- like CJKDEMO but the glyphs come from the FULL GB2312 font loaded
; from CF (HZK16.FNT) at runtime via fontload.inc, not embedded.  Hardware
; test for the CF->SDRAM->render path (needs a real CF; not FS-emulatable).
; Same screen/commands as CJKDEMO, so the drawn frame must match
; assets/cjk/cjkdemo_preview.png.

        include "../../common/abi.inc"
        include "../../common/errors.inc"
        include "../../common/hw.inc"

        org     APP_LOAD_BASE

cjkcf_entry:
        in      a, (GPU_STATUS)
        and     GPU_STATUS_SIGNATURE
        jp      z, cjkcf_fail
        ld      a, GPU_CMDCTL_FLUSH | GPU_CMDCTL_CLRERR
        out     (GPU_CMDCTL_REG), a
        ld      a, 25
        call    fl_wt
cjkcf_fl:
        in      a, (GPU_CMDCTL_REG)
        bit     3, a
        jr      nz, cjkcf_flok
        call    fl_left
        jr      nz, cjkcf_fl
        jp      cjkcf_fail
cjkcf_flok:
        ld      a, GPU_MODE_GRAPHICS
        out     (GPU_MODE_REG), a
        ld      a, 10
        call    fl_wt
cjkcf_mp:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jr      nz, cjkcf_mok
        call    fl_left
        jr      nz, cjkcf_mp
        jp      cjkcf_fail
cjkcf_mok:
        ld      a, GPU_OP_CLEAR
        ld      b, 0
        ld      hl, cjkcf_clr
        call    snd_cmd
        ld      a, GPU_OP_FILL
        ld      b, 2
        ld      hl, cjkcf_band
        call    snd_cmd
        ld      a, GPU_OP_FILL
        ld      b, 2
        ld      hl, cjkcf_green
        call    snd_cmd

        call    fl_load_font                   ; CF HZK16.FNT -> SDRAM 0x200000

        ld      hl, cjk_draw_tab
cjkcf_dl:
        ld      a, (hl)
        or      a
        jr      z, cjkcf_dld
        push    hl
        inc     hl
        ld      b, 1
        call    snd_cmd
        pop     hl
        ld      de, 9
        add     hl, de
        jr      cjkcf_dl
cjkcf_dld:
        ld      a, 220
        call    fl_wt
cjkcf_wd:
        in      a, (GPU_CMDCTL_REG)
        bit     2, a
        jp      nz, cjkcf_fail
        bit     1, a
        jr      nz, cjkcf_wdok
        call    fl_left
        jr      nz, cjkcf_wd
        jp      cjkcf_fail
cjkcf_wdok:
        ld      a, GPU_PAGE_B
        out     (GPU_PAGE_REG), a
        ld      a, 10
        call    fl_wt
cjkcf_pp:
        in      a, (GPU_PAGE_REG)
        bit     0, a
        jr      nz, cjkcf_pd
        call    fl_left
        jr      nz, cjkcf_pp
        jp      cjkcf_fail
cjkcf_pd:
        ld      a, 250
        call    fl_wt
cjkcf_dwell:
        call    fl_left
        jr      nz, cjkcf_dwell
        jr      cjkcf_restore
cjkcf_fail:
cjkcf_restore:
        xor     a
        out     (GPU_MODE_REG), a
        ld      a, 10
        call    fl_wt
cjkcf_tb:
        in      a, (GPU_MODE_REG)
        bit     0, a
        jr      z, cjkcf_exit
        call    fl_left
        jr      nz, cjkcf_tb
cjkcf_exit:
        ld      a, SYS_APP_EXIT
        rst     0x08
        jp      cjkcf_exit

cjkcf_clr:      db      0x03, 0x00, 0x00
cjkcf_band:     db      0x00,0x00, 0x08,0x00, 0x80,0x02, 0x30,0x00, 0xE0, 0,0,0,0
cjkcf_green:    db      0x10,0x00, 0x04,0x01, 0x54,0x01, 0x2C,0x00, 0x1C, 0,0,0,0

        include "cjkdemo_data.inc"
        include "fontload.inc"
