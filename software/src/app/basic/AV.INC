; Device statements, shared by direct mode, RUN and inline IF.
; Each argument descriptor is an inclusive bound, zero means a variable.
av_words:
        db "SCREEN",0
        dw av_screen
        db 1
        dw 1
        db "CLS",0
        dw av_cls
        db 1
        dw 255
        db "FLIP",0
        dw av_flip
        db 0
        db "LINE",0
        dw av_line
        db 5
        dw 639,479,639,479,255
        db "PLOT",0
        dw av_plot
        db 3
        dw 639,479,255
        db "RECT",0
        dw av_rect
        db 5
        dw 639,479,640,480,255
        db "FILL",0
        dw av_fill
        db 5
        dw 639,479,640,480,255
        db "TRI",0
        dw av_tri
        db 7
        dw 640,480,640,480,640,480,255
        db "DRAW",0
        dw av_draw
        db 3
        dw 632,464,255
        db "CURSOR",0
        dw av_cursor
        db 3
        dw 639,479,1
        db "SCROLL",0
        dw av_scroll
        db 2
        dw 639,479
        db "NOTE",0
        dw av_note
        db 4
        dw 7,108,15,16
        db "SOUND",0
        dw av_sound
        db 4
        dw 7,1023,15,16
        db "NOISE",0
        dw av_noise
        db 2
        dw 7,15
        db "SILENCE",0
        dw av_silence
        db 0
        db "WAIT",0
        dw av_wait
        db 1
        dw 65535
        db "INKEY",0
        dw av_inkey
        db 1
        dw 0
        db "GETKEY",0
        dw av_getkey
        db 1
        dw 0
        db "TICKS",0
        dw av_ticks
        db 2
        dw 0,0
        db "MOUSEON",0
        dw av_mouseon
        db 0
        db "MOUSEOFF",0
        dw av_mouseoff
        db 0
        db "MOUSE",0
        dw av_mouse
        db 3
        dw 0,0,0
        db "COLOR",0
        dw av_color
        db 2
        dw 255,255
        db "LOCATE",0
        dw av_locate
        db 2
        dw 79,29

        db 0
av_lookup:
        ld (av_src),hl
        ld de,av_words
av_next:
        ld hl,(av_src)
        ld a,(de)
        or a
        jr z,av_miss
        push de
        call basic_match_prefix
        pop bc
        jr c,av_skip
        ld a,(hl)
        or a
        jr z,av_found
        cp 32
        jr z,av_found
        cp 9
        jr z,av_found
av_skip:
        ld d,b
        ld e,c
av_skipname:
        ld a,(de)
        inc de
        or a
        jr nz,av_skipname
        inc de
        inc de
        ld a,(de)
        inc de
        add a,a
        add a,e
        ld e,a
        jr nc,av_next
        inc d
        jr av_next
av_miss:
        ld a,(hl)
        call basic_upper
        scf
        ret
av_found:
        inc de
        ld a,(de)
        ld (av_handler),a
        inc de
        ld a,(de)
        ld (av_handler+1),a
        inc de
        ld a,(de)
        ld (av_count),a
        inc de
        ld (av_limit),de
        ld de,av_buf
        ld (av_dst),de
        call basic_skip
        ld a,(av_count)
        or a
        jr z,av_invoke
av_arg:
        ld de,(av_limit)
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        ld b,a
        inc de
        ld (av_limit),de
        or c
        jr nz,av_numeric
        call basic_variable
        jp c,av_bad
        ld e,a
        ld d,0
        jr av_write
av_numeric:
        push bc
        call av_expr
        pop bc
        jp c,av_bad
        ld a,c
        sub e
        ld a,b
        sbc a,d
        jp c,av_bad
av_write:
        push hl
        ld hl,(av_dst)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (av_dst),hl
        ld hl,av_count
        dec (hl)
        pop hl
        jr z,av_invoke
        call av_comma
        jp c,av_bad
        jr av_arg
av_invoke:
        call basic_skip
        ld de,(av_handler)
        push hl
        ld hl,av_draw
        or a
        sbc hl,de
        pop hl
        jr z,av_call
        ld a,(hl)
        or a
        jp nz,av_bad
av_call:
        ld de,(av_handler)
        push de
        ret
av_comma:
        call basic_skip
        ld a,(hl)
        cp ','
        scf
        ret nz
        inc hl
        or a
        ret

av_expr:
        call basic_expr
        call num_word
        or a
        ret
av_bad:
        call av_release
        ld hl,av_err
        call basic_puts
        ld a,1
        or a
        ret
av_ok:
        xor a
        ret
av_check:
        ld a,h
        or l
        jp nz,av_bad
        ret
av_screen:
        ld a,(av_buf)
        or a
        jr z,av_text
        call GFX_INIT
        jp av_check
av_text:
        call av_hide
        call GFX_SHUTDOWN
        jp av_check
av_hide:
        ld a,(GS_ENTERED)
        or a
        ret z
        ld hl,av_zero
        ld a,17
        ld c,0
        jp GFX_COMMAND
av_release:
        call psg_silence
        call mouse_close
        call av_hide
        jp GFX_SHUTDOWN
av_cls:
        ld a,(GS_ENTERED)
        or a
        jr nz,av_clear
        ld a,SYS_CONSOLE_CLEAR
        rst 8
        jp av_ok
av_clear:
        xor a
        ld (av_buf+2),a
        ld a,3
        ld c,0
        jp av_packet
av_flip:
        ld a,(GS_ENTERED)
        or a
        jp z,av_bad
        call GFX_PRESENT
        jp av_check
av_plot:
        ld hl,(av_buf+4)
        ld (av_buf+8),hl
        ld hl,(av_buf)
        ld (av_buf+4),hl
        ld hl,(av_buf+2)
        ld (av_buf+6),hl
av_line:
        ld a,5
        jr av_pair
av_rect:
        ld a,13
        jr av_box
av_fill:
        ld a,(av_buf)
        ld hl,av_buf+4
        or (hl)
        and 3
        jp nz,av_bad
        ld a,4
av_box:
        ld (av_opbyte),a
        ld hl,(av_buf+4)
        ld a,h
        or l
        jp z,av_bad
        ld de,(av_buf)
        add hl,de
        ld de,641
        or a
        sbc hl,de
        jp nc,av_bad
        ld hl,(av_buf+6)
        ld a,h
        or l
        jp z,av_bad
        ld de,(av_buf+2)
        add hl,de
        ld de,481
        or a
        sbc hl,de
        jp nc,av_bad
        ld a,(av_opbyte)
        jr av_pair
av_tri:
        ld a,39
av_pair:
        ld c,2
av_packet:
        ld hl,GS_ENTERED
        bit 0,(hl)
        jp z,av_bad
        ld hl,av_buf
        call GFX_COMMAND
        jp av_check
av_cursor:
        ld a,(av_buf+4)
        add a,a
        ld hl,av_buf+3
        or (hl)
        add a,a
        add a,a
        ld hl,av_buf+1
        or (hl)
        ld (av_buf+4),a
        ld a,(av_buf+2)
        ld (hl),a
        ld a,(av_buf+4)
        ld (av_buf+2),a
        ld a,17
        ld c,0
        jp av_packet
av_scroll:
        ld hl,(av_buf)
        ld a,l
        and 3
        jp nz,av_bad
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (av_buf),a
        ld hl,(av_buf+2)
        ld (av_buf+1),hl
        ld a,19
        ld c,0
        jp av_packet
av_draw:
        call av_comma
        jp c,av_bad
        call basic_skip
        ld a,(hl)
        cp 34
        jp nz,av_bad
        ld a,(av_buf)
        and 3
        jp nz,av_bad
        ld a,(av_buf+4)
        ld (av_buf+5),a
        ld de,0
        ld (av_buf+6),de
av_chars:
        inc hl
        ld a,(hl)
        cp 34
        jp z,av_ok
        cp 32
        jp c,av_bad
        cp 127
        jp nc,av_bad
        ld (av_buf+4),a
        push hl
        ld hl,(av_buf)
        ld de,633
        or a
        sbc hl,de
        pop hl
        jp nc,av_bad
        push hl
        ld c,1
        ld a,9
        call av_packet
        pop hl
        or a
        ret nz
        push hl
        ld hl,(av_buf)
        ld de,8
        add hl,de
        ld (av_buf),hl
        pop hl
        jr av_chars

av_note:
        ld a,(av_buf+2)
        sub 45
        jp c,av_bad
        add a,a
        ld e,a
        ld d,0
        ld hl,av_periods
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (av_buf+2),de
av_sound:
        ld hl,(av_buf)
        push hl
        ld hl,(av_buf+2)
        push hl
        call psg_period
        pop bc
        pop bc
        ld a,h
        or l
        jp nz,av_bad
        ld hl,(av_buf)
        push hl
        ld hl,15
        ld de,(av_buf+4)
        or a
        sbc hl,de
        push hl
        ld hl,(av_buf+6)
        push hl
        call psg_shape
        pop bc
        pop bc
        pop bc
        jp av_check
av_noise:
        ld hl,(av_buf)
        push hl
        ld hl,15
        ld de,(av_buf+2)
        or a
        sbc hl,de
        push hl
        call psg_noise
        pop bc
        pop bc
        jp av_check
av_silence:
        call psg_silence
        jp av_ok
av_wait:
        call l80_ticks
        ld (av_start),hl
av_waitloop:
        call av_break
        jr nc,av_waittime
        call av_release
        ld a,1
        or a
        ret
av_waittime:
        call l80_ticks
        ld de,(av_start)
        or a
        sbc hl,de
        ld de,(av_buf)
        or a
        sbc hl,de
        jr c,av_waitloop
        jp av_ok
av_break:
        ld a,(GS_ENTERED)
        or a
        ret z
        call l80_key
        ld a,l
        or a
        ret z
        cp 27
        jr z,av_cancel
        cp 3
        jr z,av_cancel
        cp 10
        jr z,av_nokey
        ld hl,av_pending
        ld b,a
        ld a,(hl)
        or a
        ret nz
        ld (hl),b
av_nokey:
        or a
        ret
av_cancel:
        scf
        ret
av_inkey:
        ld a,(av_pending)
        or a
        jr nz,av_cached
        call l80_key
        jr av_key
av_getkey:
        ld a,(av_pending)
        or a
        jr nz,av_cached
av_block:
        ld a,SYS_CONSOLE_GETC
        rst 8
        ld a,l
        cp 10
        jr z,av_block
        jr av_key
av_cached:
        ld l,a
        xor a
        ld (av_pending),a
av_key:
        ld a,l
        ld hl,(av_buf)
        call av_set
        jp av_ok
av_ticks:
        call l80_ticks
        push hl
        ld a,l
        ld hl,(av_buf)
        call av_set
        pop hl
        ld a,h
        ld hl,(av_buf+2)
        call av_set
        jp av_ok
av_set:
        push af
        ld a,l
        call vm_scalar
        ex de,hl
        pop af
        ld (hl),a
        ld b,4
av_set_zero:
        inc hl
        ld (hl),0
        djnz av_set_zero
        ret
av_mouseon:
        call mouse_open
        ld a,l
        or a
        jp z,av_bad
        jp av_ok
av_mouseoff:
        call mouse_close
        jp av_ok
av_mouse:
        call mouse_poll
        ld a,(ms_active)
        or a
        jp z,av_bad
        ld a,(ms_dx)
        ld hl,(av_buf)
        call av_set
        ld a,(ms_dy)
        ld hl,(av_buf+2)
        call av_set
        ld a,(ms_down)
        ld hl,(av_buf+4)
        call av_set
        jp av_ok
av_color:
        ld a,SYS_GPU_SET_STYLE
        jr av_console
av_locate:
        ld a,SYS_GPU_SET_CURSOR
av_console:
        ld hl,av_buf
        ld d,(hl)
        inc hl
        inc hl
        ld e,(hl)
        ld c,0
        rst 8
        jp c,av_bad
        jp av_ok
av_src: dw 0
av_start: dw 0
av_handler: dw 0
av_dst: dw 0
av_limit: dw 0
av_count: db 0
av_pending: db 0
av_opbyte: db 0
av_zero: db 0,0,0
av_buf: ds 16,0
av_err: db "?DEVICE OR ARGUMENT",13,10,0

; Equal temperament, nearest PSG divider, A4=440 Hz.
av_periods:
        dw 1017,960,906,855
        dw 807,762,719,679,641,605,571,539
        dw 509,480,453,428,404,381,360,339
        dw 320,302,285,269,254,240,227,214
        dw 202,191,180,170,160,151,143,135
        dw 127,120,113,107,101,95,90,85
        dw 80,76,71,67,64,60,57,53
        dw 50,48,45,42,40,38,36,34
        dw 32,30,28,27
