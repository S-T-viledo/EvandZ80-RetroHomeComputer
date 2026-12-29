; Fixed-size 32-bit arithmetic. +,-,* and bitwise ops wrap modulo 2^32;
; /,% use signed two's-complement division toward zero. Right shift logical.
; No alternate registers, no filesystem calls, no recursive arithmetic.
nf_apply:
        ld      a, (nf_apply_op)
        dec     a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, nf_apply_table
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        jp      (hl)

nf_math_add:
        ld      hl, (nf_lhs)
        ld      de, (nf_rhs)
        add     hl, de
        ld      (nf_result), hl
        ld      hl, (nf_lhs + 2)
        ld      de, (nf_rhs + 2)
        adc     hl, de
        ld      (nf_result + 2), hl
        xor     a
        ret
nf_math_sub:
        ld      hl, (nf_lhs)
        ld      de, (nf_rhs)
        or      a
        sbc     hl, de
        ld      (nf_result), hl
        ld      hl, (nf_lhs + 2)
        ld      de, (nf_rhs + 2)
        sbc     hl, de
        ld      (nf_result + 2), hl
        xor     a
        ret
nf_math_positive:
        ld      hl, nf_rhs
        ld      de, nf_result
        ld      bc, 4
        ldir
        xor     a
        ret
nf_math_negative:
        call    nf_math_positive
        ld      hl, nf_result
        call    nf_negate
        xor     a
        ret
nf_negate:
        ld      b, 4
        xor     a
nf_negate_byte:
        ld      a, 0
        sbc     a, (hl)
        ld      (hl), a
        inc     hl
        djnz    nf_negate_byte
        ret
nf_math_not:
        ld      hl, nf_rhs
        ld      de, nf_result
        ld      b, 4
nf_not_byte:
        ld      a, (hl)
        cpl
        ld      (de), a
        inc     hl
        inc     de
        djnz    nf_not_byte
        xor     a
        ret
nf_math_low:
        ld      a, (nf_rhs)
        jr      nf_math_extract_byte
nf_math_high:
        ld      a, (nf_rhs + 1)
nf_math_extract_byte:
        ld      (nf_result), a
        xor     a
        ld      (nf_result + 1), a
        ld      (nf_result + 2), a
        ld      (nf_result + 3), a
        ret

nf_math_bitwise:
        ld      hl, nf_rhs
        ld      de, nf_lhs
        ld      bc, nf_result
        ld      a, 4
        ld      (nf_bits), a
nf_bitwise_byte:
        ld      a, (nf_apply_op)
        cp      NF_OR
        jr      z, nf_bit_or
        cp      NF_XOR
        jr      z, nf_bit_xor
        ld      a, (de)
        and     (hl)
        jr      nf_bit_store
nf_bit_or:
        ld      a, (de)
        or      (hl)
        jr      nf_bit_store
nf_bit_xor:
        ld      a, (de)
        xor     (hl)
nf_bit_store:
        ld      (bc), a
        inc     hl
        inc     de
        inc     bc
        ld      a, (nf_bits)
        dec     a
        ld      (nf_bits), a
        jr      nz, nf_bitwise_byte
        xor     a
        ret

nf_zero_result:
        ld      hl, 0
        ld      (nf_result), hl
        ld      (nf_result + 2), hl
        ret
nf_math_multiply:
        call    nf_zero_result
        ld      a, 32
        ld      (nf_bits), a
nf_multiply_bit:
        ld      a, (nf_rhs)
        and     1
        jr      z, nf_multiply_shift
        ld      hl, (nf_result)
        ld      de, (nf_lhs)
        add     hl, de
        ld      (nf_result), hl
        ld      hl, (nf_result + 2)
        ld      de, (nf_lhs + 2)
        adc     hl, de
        ld      (nf_result + 2), hl
nf_multiply_shift:
        ld      hl, nf_lhs
        or      a
        call    nf_shift_left
        ld      hl, nf_rhs + 3
        or      a
        call    nf_shift_right
        ld      a, (nf_bits)
        dec     a
        ld      (nf_bits), a
        jr      nz, nf_multiply_bit
        xor     a
        ret

; Four-byte shifts preserve the final carry, used by long division.
nf_shift_left:
        ld      b, 4
nf_shift_left_byte:
        rl      (hl)
        inc     hl
        djnz    nf_shift_left_byte
        ret
nf_shift_right:
        ld      b, 4
nf_shift_right_byte:
        rr      (hl)
        dec     hl
        djnz    nf_shift_right_byte
        ret
nf_math_shift:
        ld      a, (nf_rhs + 1)
        ld      b, a
        ld      a, (nf_rhs + 2)
        or      b
        ld      b, a
        ld      a, (nf_rhs + 3)
        or      b
        jp      nz, nf_number_error
        ld      a, (nf_rhs)
        cp      32
        jp      nc, nf_number_error
        ld      (nf_bits), a
        ld      hl, nf_lhs
        ld      de, nf_result
        ld      bc, 4
        ldir
        ld      a, (nf_bits)
        or      a
        ret     z
nf_math_shift_loop:
        ld      a, (nf_apply_op)
        cp      NF_SHL
        jr      z, nf_math_shift_left
        ld      hl, nf_result + 3
        or      a
        call    nf_shift_right
        jr      nf_math_shift_next
nf_math_shift_left:
        ld      hl, nf_result
        or      a
        call    nf_shift_left
nf_math_shift_next:
        ld      a, (nf_bits)
        dec     a
        ld      (nf_bits), a
        jr      nz, nf_math_shift_loop
        xor     a
        ret

nf_math_divide:
        ld      hl, (nf_rhs)
        ld      de, (nf_rhs + 2)
        ld      a, h
        or      l
        or      d
        or      e
        jp      z, nf_divide_zero
        ld      a, (nf_lhs + 3)
        and     0x80
        ld      (nf_sign), a
        jr      z, nf_divide_rhs_sign
        ld      hl, nf_lhs
        call    nf_negate
nf_divide_rhs_sign:
        ld      a, (nf_rhs + 3)
        and     0x80
        jr      z, nf_divide_select_sign
        ld      hl, nf_rhs
        call    nf_negate
        ld      a, (nf_sign)
        or      1
        ld      (nf_sign), a
nf_divide_select_sign:
        ; bit7=dividend sign, bit0=divisor sign. Sign restored after
        ; unsigned division; remainder takes the dividend's sign.
        call    nf_zero_result
        ld      a, 32
        ld      (nf_bits), a
nf_divide_bit:
        ld      hl, nf_lhs
        or      a
        call    nf_shift_left          ; quotient high bit becomes carry
        ld      hl, nf_result
        call    nf_shift_left          ; remainder includes that carry
        jr      c, nf_divide_subtract  ; remainder had a 33rd bit
        ld      hl, (nf_result)
        ld      de, (nf_rhs)
        or      a
        sbc     hl, de
        ld      hl, (nf_result + 2)
        ld      de, (nf_rhs + 2)
        sbc     hl, de
        jr      c, nf_divide_next
nf_divide_subtract:
        ld      hl, (nf_result)
        ld      de, (nf_rhs)
        or      a
        sbc     hl, de
        ld      (nf_result), hl
        ld      hl, (nf_result + 2)
        ld      de, (nf_rhs + 2)
        sbc     hl, de
        ld      (nf_result + 2), hl
        ld      hl, nf_lhs
        set     0, (hl)
nf_divide_next:
        ld      a, (nf_bits)
        dec     a
        ld      (nf_bits), a
        jr      nz, nf_divide_bit
        ld      a, (nf_apply_op)
        cp      NF_MOD
        jr      z, nf_divide_remainder
        ld      hl, nf_lhs
        ld      de, nf_result
        ld      bc, 4
        ldir
        ld      a, (nf_sign)
        ld      b, a
        and     1
        rrca
        xor     b
        and     0x80
        jr      nf_divide_finish
nf_divide_remainder:
        ld      a, (nf_sign)
        and     0x80
nf_divide_finish:
        jr      z, nf_divide_positive
        ld      hl, nf_result
        call    nf_negate
nf_divide_positive:
        xor     a
        ret
nf_divide_zero:
        ld      a, NF_ERR_DIV_ZERO
        scf
        ret

; Signed comparison: A=0 equal, 1 less, 2 greater.
nf_compare:
        ld      a, (nf_lhs + 3)
        ld      b, a
        ld      a, (nf_rhs + 3)
        xor     b
        and     0x80
        jr      z, nf_compare_same_sign
        ld      a, b
        and     0x80
        jr      nz, nf_compare_less
        jr      nf_compare_greater
nf_compare_same_sign:
        ld      hl, nf_lhs + 3
        ld      de, nf_rhs + 3
        ld      b, 4
nf_compare_byte:
        ld      a, (de)
        cp      (hl)
        jr      c, nf_compare_greater
        jr      nz, nf_compare_less
        dec     hl
        dec     de
        djnz    nf_compare_byte
        xor     a
        ret
nf_compare_less:
        ld      a, 1
        ret
nf_compare_greater:
        ld      a, 2
        ret
nf_math_compare:
        call    nf_compare
        ld      c, a
        ld      a, (nf_apply_op)
        sub     NF_EQ
        ld      e, a
        add     a, a
        add     a, e
        add     a, c
        ld      e, a
        ld      d, 0
        ld      hl, nf_compare_truth
        add     hl, de
        ld      e, (hl)
        call    nf_zero_result
        ld      a, e
        ld      (nf_result), a
        xor     a
        ret

nf_apply_table:
        defw    nf_math_bitwise, nf_math_bitwise, nf_math_bitwise
        defw    nf_math_compare, nf_math_compare, nf_math_compare
        defw    nf_math_compare, nf_math_compare, nf_math_compare
        defw    nf_math_shift, nf_math_shift, nf_math_add, nf_math_sub
        defw    nf_math_multiply, nf_math_divide, nf_math_divide
        defw    nf_syntax_error, nf_math_positive, nf_math_negative, nf_math_not
        defw    nf_math_low, nf_math_high
nf_compare_truth:
        defb    1, 0, 0, 0, 1, 1, 0, 1, 0
        defb    1, 1, 0, 0, 0, 1, 1, 0, 1
