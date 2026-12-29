; Values are little-endian signed longs or binary32, followed by tag 0/1.
; HL is the parser cursor. Save operands on the app stack during recursion.
num: ds 5,0
leftval: ds 5,0
work32: ds 4,0
num_op: db 0
num_sign: db 0
num_math: db "?DIVISION BY ZERO",13,10,0
num_range: db "?RANGE",13,10,0
num_stack: db "?EXPRESSION TOO DEEP",13,10,0
num_guard:
        push hl
        ld hl,0
        add hl,sp
        ld de,APP_STACK_BASE+160
        or a
        sbc hl,de
        pop hl
        ret nc
        ld hl,num_stack
        jp vm_fail
basic_expr:
        call num_guard
        call num_term
num_addloop:
        call basic_skip
        ld a,(hl)
        cp '+'
        jr z,num_plus
        cp '-'
        jr nz,num_done
num_plus:
        inc hl
        push af
        ld de,(num)
        push de
        ld de,(num+2)
        push de
        ld a,(num+4)
        push af
        call num_term
        pop af
        ld (leftval+4),a
        pop de
        ld (leftval+2),de
        pop de
        ld (leftval),de
        pop af
        push hl
        call num_calc
        pop hl
        jr num_addloop
num_done:
        or a
        ret
num_term:
        call num_atom
num_mulloop:
        call basic_skip
        ld a,(hl)
        cp '*'
        jr z,num_times
        cp '/'
        ret nz
num_times:
        inc hl
        push af
        ld de,(num)
        push de
        ld de,(num+2)
        push de
        ld a,(num+4)
        push af
        call num_atom
        pop af
        ld (leftval+4),a
        pop de
        ld (leftval+2),de
        pop de
        ld (leftval),de
        pop af
        push hl
        call num_calc
        pop hl
        jr num_mulloop
num_atom:
        call num_guard
        call basic_skip
        ld a,(hl)
        cp '+'
        jr nz,num_minus
        inc hl
        jr num_atom
num_minus:
        cp '-'
        jr nz,num_group
        inc hl
        call num_atom
        push hl
        call num_neg
        pop hl
        ret
num_group:
        cp '('
        jr nz,num_name
        inc hl
        call basic_expr
        jp vm_close
num_name:
        cp '.'
        jp z,num_literal
        cp '0'
        jp c,vm_error
        cp '9'+1
        jp c,num_literal
        push hl
        ld de,num_intname
        call basic_match_prefix
        jr nc,num_intfn
        pop hl
        push hl
        ld de,num_realname
        call basic_match_prefix
        jr nc,num_floatfn
        pop hl
        push hl
        ld de,num_free
        call basic_match_prefix
        jr c,num_var
        pop de
        push hl
        ld hl,(vm_heap)
        ld de,(vm_end)
        or a
        sbc hl,de
        ld (num),hl
        ld hl,0
        ld (num+2),hl
        xor a
        ld (num+4),a
        pop hl
        ret
num_var:
        pop hl
        call vm_ref
        push hl
        ex de,hl
        ld de,num
        ld bc,5
        ldir
        pop hl
        ret
num_intname: db "INT(",0
num_realname: db "FLOAT(",0
num_intfn:
        pop de
        call basic_expr
        call vm_close
        ld a,(num+4)
        or a
        ret z
        push hl
        ld hl,(num)
        ld de,(num+2)
        ld a,d
        and 127
        cp 79
        jr c,num_tolong
        ld a,d
        cp 0xCF
        jp nz,num_over
        ld a,e
        or h
        or l
        jp nz,num_over
num_tolong:
        call C80_F2L
        ld (num),hl
        ld (num+2),de
        xor a
        ld (num+4),a
        pop hl
        ret
num_floatfn:
        pop de
        call basic_expr
        call vm_close
        ld a,(num+4)
        or a
        ret nz
        push hl
        ld hl,(num)
        ld de,(num+2)
        call C80_L2F
        call num_float
        pop hl
        ret
num_free: db "FRE",0
num_digit:
        ld a,(hl)
        sub 48
        cp 10
        ret
num_literal:
        push hl
        ld bc,0
num_scan:
        call num_digit
        jr nc,num_dot
        inc b
        inc hl
        jr num_scan
num_dot:
        ld a,(hl)
        cp '.'
        jr nz,num_exp
        inc c
        inc hl
num_frac:
        call num_digit
        jr nc,num_exp
        inc hl
        inc b
        jr num_frac
num_exp:
        ld a,b
        or a
        jp z,vm_error
        ld a,(hl)
        call basic_upper
        cp 'E'
        jr nz,num_scanned
        inc c
        inc hl
        ld a,(hl)
        cp '+'
        jr z,num_esign
        cp '-'
        jr nz,num_exponent
num_esign:
        inc hl
num_exponent:
        call num_digit
        jp nc,vm_error
        inc hl
        call num_digit
        jr nc,num_scanned
        inc hl
        call num_digit
        jp c,num_over
num_scanned:
        pop de
        ld a,c
        or a
        jr z,num_intlit
        ld a,(hl)
        push hl
        push af
        ld (hl),0
        ex de,hl
        call C80_FLIT
        pop af
        pop bc
        ld (bc),a
        push bc
        call num_float
        pop hl
        ret
num_intlit:
        push hl
        ex de,hl
        ld de,0
        ld (num),de
        ld (num+2),de
        xor a
        ld (num+4),a
num_idigit:
        call num_digit
        jr nc,num_iend
        push hl
        ld l,a
        ld h,0
        ld de,0
        ld b,10
num_ten:
        ld a,(num)
        add a,l
        ld l,a
        ld a,(num+1)
        adc a,h
        ld h,a
        ld a,(num+2)
        adc a,e
        ld e,a
        ld a,(num+3)
        adc a,d
        jp c,num_over
        ld d,a
        djnz num_ten
        ld (num),hl
        ld (num+2),de
        pop hl
        inc hl
        jr num_idigit
num_iend:
        pop hl
        ret
num_over:
        ld hl,num_range
        jp vm_fail
num_word:
        ld de,(num+2)
        ld a,(num+4)
        or a
        jr z,num_whole
        push hl
        ld hl,(num)
        ld a,d
        and 127
        cp 72
        jp nc,num_over
        call C80_F2L
        ld (num),hl
        pop hl
num_whole:
        ld a,d
        or e
        jp nz,num_over
        ld de,(num)
        ret
num_neg:
        ld a,(num+4)
        or a
        jr z,num_negint
        ld hl,num+3
        ld a,(hl)
        xor 128
        ld (hl),a
        ret
num_negint:
        ld hl,num
neg_four:
        ld b,4
        or a
neg_byte:
        ld a,0
        sbc a,(hl)
        ld (hl),a
        inc hl
        djnz neg_byte
        ret
num_promote:
        ld a,(num+4)
        ld b,a
        ld a,(leftval+4)
        or b
        ret z
        ld a,(leftval+4)
        or a
        jr nz,num_right
        ld hl,(leftval)
        ld de,(leftval+2)
        call C80_L2F
        ld (leftval),hl
        ld (leftval+2),de
num_right:
        ld a,(num+4)
        or a
        ret nz
        ld hl,(num)
        ld de,(num+2)
        call C80_L2F
num_float:
        ld a,d
        and 127
        cp 127
        jr nz,num_finite
        bit 7,e
        jp nz,num_over
num_finite:
        ld (num),hl
        ld (num+2),de
        ld a,1
        ld (num+4),a
        or a
        ret
num_calc:
        ld (num_op),a
        cp '/'
        jr nz,num_both
        ld hl,(num)
        ld de,(num+2)
        ld a,(num+4)
        or a
        ld a,d
        jr z,num_divisor
        and 127
num_divisor:
        or e
        or h
        or l
        jr nz,num_both
        ld hl,num_math
        jp vm_fail
num_both:
        call num_promote
        jp z,num_integer
        call num_binary
        jp num_float
num_binary:
        ld de,(leftval+2)
        ld hl,(leftval)
        push de
        push hl
        ld de,(num+2)
        ld hl,(num)
        ld a,(num_op)
        cp '+'
        jr nz,num_afterADD
        call C80_FADD
        ret
num_afterADD:
        cp '-'
        jr nz,num_afterSUB
        call C80_FSUB
        ret
num_afterSUB:
        cp '*'
        jr nz,num_afterMUL
        call C80_FMUL
        ret
num_afterMUL:
        cp '/'
        jr nz,num_afterDIV
        call C80_FDIV
        ret
num_afterDIV:
        call C80_FCMP
        ret
; Result is 0 equal, 1 greater, 2 less.
num_compare:
        call num_promote
        jr z,num_signed
        xor a
        ld (num_op),a
        call num_binary
        jr num_order
num_signed:
        ld hl,leftval+3
        ld de,num+3
        ld a,(de)
        xor (hl)
        jp p,num_same
        bit 7,(hl)
        jr nz,num_less
        ld a,1
        ret
num_same:
        ld b,4
num_cmpbyte:
        ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        jr nz,num_order
        dec hl
        dec de
        djnz num_cmpbyte
num_order:
        ld a,0
        ret z
        jr c,num_less
        inc a
        ret
num_less:
        ld a,2
        ret
num_integer:
        ld a,(num_op)
        cp '*'
        jr z,num_mul
        cp '/'
        jp z,num_div
        cp '-'
        call z,num_negint
        ld hl,num
        ld de,leftval
        call add_four
        ret
add_four:
        ld b,4
        or a
add_bytes:
        ld a,(de)
        adc a,(hl)
        ld (hl),a
        inc de
        inc hl
        djnz add_bytes
        ret
work_clear:
        ld hl,0
        ld (work32),hl
        ld (work32+2),hl
        ld c,32
        ret
num_mul:
        call work_clear
num_mloop:
        ld hl,num+3
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        jr nc,num_shift
        ld hl,work32
        ld de,leftval
        call add_four
num_shift:
        ld hl,leftval
        sla (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        dec c
        jr nz,num_mloop
        ld hl,work32
num_copy:
        ld de,num
        ld bc,4
        ldir
        ret
num_div:
        ld a,(leftval+3)
        ld b,a
        ld a,(num+3)
        xor b
        ld (num_sign),a
        bit 7,b
        ld hl,leftval
        call nz,neg_four
        ld a,(num+3)
        bit 7,a
        call nz,num_negint
        call num_udiv
        ld hl,leftval
        call num_copy
        ld a,(num_sign)
        bit 7,a
        ret z
        jp num_negint
; Unsigned long division. Quotient replaces leftval, remainder in work32.
num_udiv:
        call work_clear
num_dloop:
        ld hl,leftval
        or a
        ld b,4
num_dshift:
        rl (hl)
        inc hl
        djnz num_dshift
        ld hl,work32
        ld b,4
num_rshift:
        rl (hl)
        inc hl
        djnz num_rshift
        ld hl,num
        ld de,work32
        ld b,4
        or a
num_trial:
        ld a,(de)
        sbc a,(hl)
        ld (de),a
        inc de
        inc hl
        djnz num_trial
        jr nc,num_exact
        ld hl,work32
        ld de,num
        call add_four
        jr num_dnext
num_exact:
        ld hl,leftval
        inc (hl)
num_dnext:
        dec c
        jr nz,num_dloop
        ret
; Decimal output uses a backwards digit buffer and six significant
; digits for binary32. Normalize before conversion to avoid long overflow.
num_buf: ds 11,0
num_end: db 0
num_power: db 0
num_print:
        ld a,(num+3)
        bit 7,a
        jr z,num_abs
        ld a,45
        call basic_putc
        call num_neg
num_abs:
        ld a,(num+4)
        or a
        jr nz,num_real
        call num_digits
        jp basic_puts
num_digits:
        ld hl,(num)
        ld (leftval),hl
        ld hl,(num+2)
        ld (leftval+2),hl
        ld hl,10
        ld (num),hl
        ld hl,0
        ld (num+2),hl
        ld hl,num_end
num_digitloop:
        push hl
        call num_udiv
        pop hl
        dec hl
        ld a,(work32)
        add a,48
        ld (hl),a
        ld de,(leftval)
        ld bc,(leftval+2)
        ld a,d
        or e
        or b
        or c
        jr nz,num_digitloop
        ret
num_real:
        xor a
        ld (num_power),a
        ld de,(num+2)
        ld hl,(num)
        ld a,d
        or e
        or h
        or l
        jr nz,num_norm
        ld a,48
        jp basic_putc
num_norm:
        ld a,d
        cp 63
        jr c,num_up
        jr nz,num_high
        bit 7,e
        jr z,num_up
num_high:
        ld a,d
        cp 65
        jr c,num_round
        jr nz,num_down
        ld a,e
        cp 32
        jr c,num_round
num_down:
        ld a,(num_power)
        inc a
        ld (num_power),a
        push de
        push hl
        ld de,0x4120
        ld hl,0
        call C80_FDIV
        jr num_norm
num_up:
        ld a,(num_power)
        dec a
        ld (num_power),a
        push de
        push hl
        ld de,0x4120
        ld hl,0
        call C80_FMUL
        jr num_norm
num_round:
        push de
        push hl
        ld de,0x47C3
        ld hl,0x5000
        call C80_FMUL
        push de
        push hl
        ld de,0x3F00
        ld hl,0
        call C80_FADD
        call C80_F2L
        ld (num),hl
        ld (num+2),de
        call num_digits
        ld de,num_end-7
        or a
        sbc hl,de
        add hl,de
        jr nz,num_trim
        ld a,(num_power)
        inc a
        ld (num_power),a
num_trim:
        ld de,num_end-1
num_trimloop:
        ld a,(de)
        cp 48
        jr nz,num_format
        xor a
        ld (de),a
        dec de
        jr num_trimloop
num_format:
        ld a,(num_power)
        cp 6
        jr c,num_fixed
        cp 252
        jr nc,num_leading
        ld b,1
        call num_decimal
        ld a,69
        call basic_putc
        ld a,(num_power)
        bit 7,a
        jp z,basic_print_u8
        ld a,45
        call basic_putc
        ld a,(num_power)
        neg
        jp basic_print_u8
num_leading:
        neg
        ld b,a
        ld a,48
        call basic_putc
        ld a,46
        call basic_putc
        dec b
        jp z,basic_puts
num_zeros:
        ld a,48
        call basic_putc
        djnz num_zeros
        jp basic_puts
num_fixed:
        ld b,a
        inc b
num_decimal:
        ld a,(hl)
        or a
        jr z,num_pad
        inc hl
        jr num_emit
num_pad:
        ld a,48
num_emit:
        call basic_putc
        djnz num_decimal
        ld a,(hl)
        or a
        ret z
        ld a,46
        call basic_putc
        jp basic_puts
