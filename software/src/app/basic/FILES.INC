; Stream records through a small buffer. Validate size, ordering and
; syntax before re-opening the file to replace the current program.
bf_buffer: ds 512,0
bf_line: ds 128,0
bf_pathptr: dw 0
bf_rem: dw 0
bf_cursor: dw 0
bf_pass: db 0
bf_len: db 0
bf_eof: db 0
bf_size: db 0
bf_commands:
        ld (bf_ptr),hl
        ld de,bf_kwload
        call basic_match_prefix
        jr nc,bf_load
        ld hl,(bf_ptr)
        ld de,bf_kwsave
        call basic_match_prefix
        jp nc,bf_save
        ld hl,(bf_ptr)
        ld a,(hl)
        call basic_upper
        scf
        ret
bf_path:
        call basic_skip
        push hl
        ld a,SYS_FS_GET_CWD
        rst 8
        ex de,hl
        pop hl
        ret
bf_load:
        ld (bf_pathptr),hl
        xor a
        ld (bf_pass),a
bf_again:
        ld hl,(bf_pathptr)
        call bf_path
        ld a,SYS_FS_OPEN_READ
        rst 8
        jp c,bf_error
        ld hl,0
        ld (bf_rem),hl
        ld hl,BASIC_STORE
        ld (bf_dst),hl
        xor a
        ld (bf_eof),a
        ld (bf_len),a
bf_read:
        ld hl,(bf_rem)
        ld a,h
        or l
        jr nz,bf_have
        ld hl,bf_buffer
        ld bc,512
        ld a,SYS_FS_READ
        rst 8
        jp c,bf_invalid
        ld a,h
        or l
        jr nz,bf_fill
        inc a
        ld (bf_eof),a
        jr bf_eol
bf_fill:
        ld de,bf_buffer
        ld (bf_cursor),de
bf_have:
        dec hl
        ld (bf_rem),hl
        ld hl,(bf_cursor)
        ld a,(hl)
        inc hl
        ld (bf_cursor),hl
        cp 13
        jr z,bf_eol
        cp 10
        jr z,bf_eol
        or a
        jp z,bf_invalid
        ld c,a
        ld a,(bf_len)
        cp 126
        jp nc,bf_invalid
        ld e,a
        inc a
        ld (bf_len),a
        ld d,0
        ld hl,bf_line
        add hl,de
        ld (hl),c
        inc hl
        ld (hl),0
        jr bf_read
bf_eol:
        ld a,(bf_len)
        or a
        jp z,bf_done
        xor a
        ld (bf_len),a
        ld hl,bf_line
        call basic_skip
        ld a,(hl)
        or a
        jp z,bf_done
        call basic_number
        jp c,bf_invalid
        call basic_skip
        ld (bf_ptr),hl
        ld b,4
bf_length:
        ld a,(hl)
        or a
        jr z,bf_check
        inc hl
        inc b
        jr bf_length
bf_check:
        ld a,b
        cp 5
        jp c,bf_invalid
        cp BASIC_TEXT_MAX+5
        jp nc,bf_invalid
        ld (bf_size),a
        ld hl,(bf_dst)
        ld bc,BASIC_STORE
        or a
        sbc hl,bc
        jr z,bf_first
        ld hl,(bf_prev)
        or a
        sbc hl,de
        jp nc,bf_invalid
bf_first:
        ld (bf_prev),de
        ld hl,(bf_dst)
        ld a,(bf_size)
        ld c,a
        ld b,0
        add hl,bc
        jp c,bf_invalid
        ld bc,BASIC_INPUT
        or a
        sbc hl,bc
        jr c,bf_fit
        jp nz,bf_invalid
bf_fit:
        add hl,bc
        ld bc,(bf_dst)
        ld (bf_dst),hl
        ld a,(bf_pass)
        or a
        jr z,bf_done
        ld h,b
        ld l,c
        ld a,(bf_size)
        ld (hl),a
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        ld hl,(bf_ptr)
        sub 3
        ld c,a
        ld b,0
        ldir
bf_done:
        ld a,(bf_eof)
        or a
        jp z,bf_read
        ld a,SYS_FS_CLOSE
        rst 8
        ld a,(bf_pass)
        or a
        jr nz,bf_commit
        inc a
        ld (bf_pass),a
        jp bf_again
bf_commit:
        ld hl,(bf_dst)
        ld (vm_end),hl
        call vm_clear
        jp bf_ok
bf_invalid:
        ld a,SYS_FS_CLOSE
        rst 8
        ld a,(bf_pass)
        or a
        call nz,vm_new
bf_error:
        ld hl,bf_failed
        call basic_puts
        jp av_ok
bf_save:
        call bf_path
        ld a,SYS_FS_CREATE_WRITE
        rst 8
        jr c,bf_error
        ld hl,BASIC_STORE
bf_emit:
        call vm_atend
        jr z,bf_close
        push hl
        call vm_next
        ld (bf_dst),hl
        pop hl
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld h,b
        ld l,c
        ld de,bf_buffer
        call bf_decimal
        pop hl
        ld a,32
        ld (de),a
        inc de
bf_string:
        ld a,(hl)
        or a
        jr z,bf_newline
        ldi
        jr bf_string
bf_newline:
        ld a,13
        ld (de),a
        inc de
        ld a,10
        ld (de),a
        inc de
        ex de,hl
        ld de,bf_buffer
        or a
        sbc hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,bf_buffer
        ld a,SYS_FS_WRITE
        rst 8
        pop de
        jp c,bf_abort
        or a
        sbc hl,de
        jp nz,bf_abort
        ld hl,(bf_dst)
        jr bf_emit
bf_close:
        ld a,SYS_FS_CLOSE_WRITE
        rst 8
        jr c,bf_abort
bf_ok:
        ld hl,basic_ok
        call basic_puts
        jp av_ok
bf_abort:
        ld a,SYS_FS_ABORT_WRITE
        rst 8
        jp bf_error
bf_decimal:
        xor a
        ld (bf_started),a
        ld bc,10000
        call bf_digit
        ld bc,1000
        call bf_digit
        ld bc,100
        call bf_digit
        ld bc,10
        call bf_digit
        ld a,l
        add a,48
        ld (de),a
        inc de
        ret
bf_digit:
        ld a,47
bf_sub:
        inc a
        or a
        sbc hl,bc
        jr nc,bf_sub
        add hl,bc
        cp 48
        jr nz,bf_out
        ld a,(bf_started)
        or a
        ret z
        ld a,48
bf_out:
        ld (bf_started),a
        ld (de),a
        inc de
        ret
bf_started: db 0
bf_prev: dw 0
bf_dst: dw 0
bf_ptr: dw 0
bf_kwload: db "LOAD ",0
bf_kwsave: db "SAVE ",0
bf_failed: db "?FILE OR FORMAT",13,10,0
