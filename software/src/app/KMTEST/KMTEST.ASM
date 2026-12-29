        include "ABI.INC"
        include "HW.INC"
        org APP_LOAD_BASE
        ld hl,banner
        call puts
        call errors
        ld a,SYS_MOUSE_OPEN
        rst 8
        jr c,failed
poll:
        ld a,SYS_MOUSE_POLL
        rst 8
        jr c,failed
        ld a,b
        ld (mouse_flags),a
        ld a,l
        ld (mouse_x),a
        ld a,e
        ld (mouse_y),a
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
        ld a,SYS_CONSOLE_POLL
        rst 8
        or a
        jr z,delay
        ld a,l
        cp 27
        jr z,quit
        push af
        ld hl,keymsg
        call puts
        pop af
        call hex
        call errors
        jr key
delay:
        ld bc,1800
idle:
        dec bc
        ld a,b
        or c
        jr nz,idle
        jr poll
failed:
        push af
        ld hl,error_msg
        call puts
        pop af
        call hex
quit:
        ld a,SYS_MOUSE_CLOSE
        rst 8
        call errors
        ld a,SYS_APP_EXIT
        rst 8
errors:
        ld hl,errcount
        call puts
        ld a,SYS_GET_KBD_ERRORS
        rst 8
        push hl
        ld a,h
        call hex
        pop hl
        ld a,l
        call hex
        ld hl,newline
        jp puts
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
mouse_flags: db 0
mouse_x: db 0
mouse_y: db 0
banner: db "KMTEST  ESC exit  FLAGS X Y",13,10,0
keymsg: db "KEY ",0
errcount: db "KERR ",0
error_msg: db "MERR ",0
newline: db 13,10,0
