; FOR frames contain the scalar address, body PC, limit and step.
loop_ptr: dw 0
loop_for: db "FOR",0
loop_next: db "NEXT",0
loop_frame:
        ld hl,vm_frames
        ld de,14
        or a
        jr z,loop_here
loop_add:
        add hl,de
        dec a
        jr nz,loop_add
loop_here:
        ld (loop_ptr),hl
        ret
basic_stmt_for:
        ld a,(vm_running)
        or a
        jp z,vm_error
        ld de,loop_for
        call basic_match_prefix
        jp c,vm_error
        call basic_variable
        jp c,vm_error
        call vm_scalar
        push de
        call basic_skip
        ld a,(hl)
        cp '='
        jp nz,vm_error
        inc hl
        call basic_expr
        pop de
        push hl
        ld a,(vm_depth)
        cp 12
        jp nc,vm_full
        push de
        call loop_frame
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld bc,(basic_pc)
        ld (hl),c
        inc hl
        ld (hl),b
        ld hl,num
        ld bc,5
        ldir
        pop hl
        ld de,basic_kw_to
        call basic_match_prefix
        jp c,vm_error
        call basic_expr
        push hl
        ld hl,(loop_ptr)
        ld de,4
        add hl,de
        ex de,hl
        ld hl,num
        ld bc,5
        ldir
        pop hl
        push de
        ld a,(hl)
        or a
        jr z,loop_default
        ld de,loop_step
        call basic_match_prefix
        jp c,vm_error
        call basic_expr
        ld a,(hl)
        or a
        jp nz,vm_error
        jr loop_setup
loop_step: db "STEP",0
loop_default:
        ld hl,1
        ld (num),hl
        dec hl
        ld (num+2),hl
        xor a
        ld (num+4),a
loop_setup:
        ld hl,(num)
        ld de,(num+2)
        ld a,d
        and 127
        or e
        or h
        or l
        jp z,vm_error
        pop de
        ld hl,num
        ld bc,5
        ldir
        call loop_test
        jr z,loop_skip
        ld hl,vm_depth
        inc (hl)
        xor a
        ret
loop_skip:
        ld b,1
loop_scan:
        ld hl,(basic_pc)
        call vm_atend
        jp z,vm_error
        push hl
        call vm_next
        ld (basic_pc),hl
        pop hl
        inc hl
        inc hl
        inc hl
        push bc
        push hl
        ld de,loop_for
        call basic_match_prefix
        pop hl
        pop bc
        jr c,loop_checknext
        inc b
        jr loop_scan
loop_checknext:
        push bc
        ld de,loop_next
        call basic_match_prefix
        pop bc
        jr c,loop_scan
        djnz loop_scan
        xor a
        ret
basic_stmt_next:
        ld a,(vm_running)
        or a
        jp z,vm_error
        ld de,loop_next
        call basic_match_prefix
        jp c,vm_error
        push hl
        ld a,(vm_depth)
        or a
        jp z,vm_error
        dec a
        call loop_frame
        pop hl
        call basic_skip
        ld a,(hl)
        or a
        jr z,loop_inc
        call basic_variable
        jp c,vm_error
        call vm_scalar
        ld hl,(loop_ptr)
        ld a,(hl)
        cp e
        jp nz,vm_error
        inc hl
        ld a,(hl)
        cp d
        jp nz,vm_error
loop_inc:
        call loop_load
        push hl
        ld hl,(loop_ptr)
        ld de,9
        add hl,de
        ld de,num
        ld bc,5
        ldir
        ld a,'+'
        call num_calc
        pop de
        push de
        ld hl,(loop_ptr)
        ld de,12
        add hl,de
        ld a,(hl)
        ld b,a
        ld a,(leftval+3)
        xor b
        bit 7,a
        pop de
        jr nz,loop_write
        ld a,(num+3)
        xor b
        bit 7,a
        jr nz,loop_stop
loop_write:
        ld hl,num
        ld bc,5
        ldir
        call loop_test
        jr z,loop_stop
        ld hl,(loop_ptr)
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (basic_pc),de
        xor a
        ret
loop_stop:
        ld hl,vm_depth
        dec (hl)
        xor a
        ret
loop_load:
        ld hl,(loop_ptr)
        ld e,(hl)
        inc hl
        ld d,(hl)
        push de
        ex de,hl
        ld de,leftval
        ld bc,5
        ldir
        pop hl
        ret
loop_test:
        call loop_load
        ld hl,(loop_ptr)
        ld de,4
        add hl,de
        ld de,num
        ld bc,5
        ldir
        call num_compare
        ld b,a
        ld hl,(loop_ptr)
        ld de,12
        add hl,de
        bit 7,(hl)
        ld a,1
        jr z,loop_check
        inc a
loop_check:
        cp b
        ret
