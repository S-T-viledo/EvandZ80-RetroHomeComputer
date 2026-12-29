        include "ABI.INC"
        include "HW.INC"
        org APP_LOAD_BASE
retry:
        ld hl,banner
        call puts
        call mouse_open
        jr c,failed
        ld hl,ready
        call puts
poll:
        call mouse_poll
        jr c,failed
        ld hl,(mouse_x)
        ld a,h
        or l
        jr nz,show
        ld a,(old_flags)
        ld hl,mouse_flags
        cp (hl)
        jr z,key
show:
        ld a,(mouse_flags)
        ld (old_flags),a
        call hex
        ld a,(mouse_x)
        call hex
        ld a,(mouse_y)
        call hex
        ld hl,newline
        call puts
key:
        call getkey
        jr z,quit
        ld bc,1400
idle:
        dec bc
        ld a,b
        or c
        jr nz,idle
        jr poll
        jr quit
failed:
        push af
        call mouse_close
        ld hl,error_msg
        call puts
        pop af
        call hex
        ld a,(mouse_cmd)
        call hex
        ld a,(mouse_last)
        call hex
        in a,(PIO_A_DATA)
        and 0x30
        call hex
        ld hl,newline
        call puts
waitkey:
        call getkey
        jr nz,waitkey
quit:
        call mouse_close
        ld a,SYS_APP_EXIT
        rst 8
getkey:
        ld a,SYS_CONSOLE_POLL
        rst 8
        ld a,l
        and 0xdf
        cp 'R'
        jr nz,check_q
        pop hl
        jp retry
check_q:
        cp 'Q'
        ret
puts:
        ld a,SYS_CONSOLE_PUTS
        rst 8
        ret
hex:
        push af
        srl a
        srl a
        srl a
        srl a
        call digit
        pop af
        and 15
        call digit
        ld a,32
        jr put
digit:
        cp 10
        jr c,numeric
        add a,7
numeric:
        add a,48
put:
        ld e,a
        ld a,SYS_CONSOLE_PUTC
        rst 8
        ret
old_flags: db 0
banner: db "PS/2 remote   R reset   Q quit",13,10,0
ready: db "OK  FLAGS DX DY (hex)",13,10,0
error_msg: db "ERR code cmd last lines: ",0
newline: db 13,10,0
        include "MOUSE.INC"
