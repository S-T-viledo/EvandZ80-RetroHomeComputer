; C80 ABI. PSG channel 3 is noise. Always restore bank zero.
psg_period:
        push ix
        ld ix,0
        add ix,sp
        ld a,(ix+7)
        or a
        jp nz,psg_bad
        ld a,(ix+5)
        cp 4
        jp nc,psg_bad
        ld a,(ix+6)
        call psg_select
        jp c,psg_bad
        or 128
        ld b,a
        ld a,(ix+4)
        and 15
        or b
        out (72),a
        ld a,(ix+4)
        and 240
        ld b,a
        ld a,(ix+5)
        or b
        rrca
        rrca
        rrca
        rrca
        out (73),a
        jr psg_done
psg_shape:
        push ix
        ld ix,0
        add ix,sp
        ld a,(ix+9)
        or (ix+7)
        or (ix+5)
        jr nz,psg_bad
        ld a,(ix+6)
        cp 16
        jr nc,psg_bad
        ld a,(ix+4)
        cp 17
        jr nc,psg_bad
        ld a,(ix+8)
        call psg_select
        jr c,psg_bad
        or 144
        or (ix+6)
        out (72),a
        ld a,(ix+4)
        or 160
        out (73),a
psg_done:
        pop ix
psg_bank0:
        ld a,248
        out (73),a
        ld hl,0
        ret
psg_bad:
        pop ix
        ld hl,112
        ret
psg_select:
        cp 8
        jr nc,psg_invalid
        cp 3
        jr z,psg_invalid
        ld b,a
        ld a,248
        bit 2,b
        jr z,psg_bank
        inc a
psg_bank:
        out (73),a
        ld a,b
        and 3
        rrca
        rrca
        rrca
        or a
        ret
psg_invalid:
        scf
        ret
psg_noise:
        push ix
        ld ix,0
        add ix,sp
        ld a,(ix+7)
        or (ix+5)
        jr nz,psg_bad
        ld a,(ix+6)
        cp 8
        jr nc,psg_bad
        ld a,(ix+4)
        cp 16
        jr nc,psg_bad
        call psg_bank0
        ld a,(ix+6)
        or 224
        out (72),a
        ld a,(ix+4)
        or 240
        out (72),a
        jr psg_done
psg_silence:
        ld a,248
        call psg_mute_bank
        ld a,249
        call psg_mute_bank
        jp psg_bank0
psg_mutebank: db 0
psg_mute_bank:
        ld (psg_mutebank),a
        out (73),a
        ld b,4
        ld c,159
psg_mute_loop:
        ld a,c
        out (72),a
        cp 255
        jr nz,psg_zero
        ; The noise latch must not be reset when muting channel 3.
        ld a,(psg_mutebank)
        cp 248
        jr z,psg_muted
psg_zero:
        ld a,c
        and 224
        out (72),a
        xor a
        out (73),a
psg_muted:
        ld a,c
        add a,32
        ld c,a
        djnz psg_mute_loop
        ret
l80_ticks:
        ld de,l80_time
        ld a,3
        rst 8
        ld hl,(l80_time)
        ret
l80_time: dw 0,0
l80_key:
        ld a,33
        rst 8
        ld h,0
        ret
mouse_open:
        call mouse_reset
        ld a,47
        rst 8
        ld hl,0
        ret c
        call mouse_stamp
        ld hl,1
        ld (ms_active),hl
        ret
mouse_close:
        ld a,(ms_active)
        or a
        jr z,mouse_reset
        ld a,49
        rst 8
mouse_reset:
        ld hl,0
        ld (ms_active),hl
        ld (ms_down),hl
mouse_clear:
        ld (ms_dx),hl
        ld (ms_dy),hl
        ld (ms_press),hl
        ret
mouse_stamp:
        call l80_ticks
        ld (ms_stamp),hl
        ret
mouse_poll:
        ld hl,0
        call mouse_clear
        ld a,(ms_active)
        or a
        ret z
        call l80_ticks
        ld de,(ms_stamp)
        or a
        sbc hl,de
        ld de,2
        or a
        sbc hl,de
        ld hl,0
        ret c
        ld a,48
        rst 8
        jr c,mouse_close
        bit 6,b
        jr nz,mouse_y
        ld (ms_dx),hl
mouse_y:
        bit 7,b
        jr nz,mouse_buttons
        ld (ms_dy),de
mouse_buttons:
        ld b,a
        ld a,(ms_down)
        cpl
        and b
        ld (ms_press),a
        ld a,b
        ld (ms_down),a
        call mouse_stamp
        ld hl,1
        ret
ms_stamp: dw 0
ms_active: dw 0
mouse_get_active:
        ld hl,(ms_active)
        ret
ms_dx: dw 0
mouse_get_dx:
        ld hl,(ms_dx)
        ret
ms_dy: dw 0
mouse_get_dy:
        ld hl,(ms_dy)
        ret
ms_down: dw 0
mouse_get_down:
        ld hl,(ms_down)
        ret
ms_press: dw 0
mouse_get_press:
        ld hl,(ms_press)
        ret

