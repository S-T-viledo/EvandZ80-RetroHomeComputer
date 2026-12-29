; Binary32 code generation; target runtime is /SRC/C80/LIB/FLOAT.ASM.
cg_use:
        ld a,1
        ld (cg_used),a
        ret
cg_to_float:
        ld a,(ct_expr+1)
        or a
        jp nz,c80_syntax
        ld a,(ct_expr)
        cp 5
        ret z
        call cg_use
        ld a,(ct_expr)
        ld hl,cg_i2f
        or a
        jr z,cg_convert_emit
        cp 3
        ld hl,cg_l2f
        jr z,cg_convert_emit
        ld hl,cg_u2f
cg_convert_emit:
        call c80_puts
        ret c
        ld a,5
        ld (ct_expr),a
        xor a
        ret
cg_expression:
        ld a,(c80_unsigned_mode)
        push af
cg_expression_parse:
        call c80_parse_lor
        pop bc
        ret c
        ld a,b
        cp 5
        jp z,cg_to_float
        ret
cg_long_expression:
        ld a,(c80_token)
        cp '-'
        jp z,c80_emit_long_literal
        cp '+'
        jp z,c80_emit_long_literal
        cp '0'
        jr c,cg_long_parse
        cp '9'+1
        jp c,c80_emit_long_literal
cg_long_parse:
        xor a
        ld (c80_unsigned_mode),a
        call c80_parse_additive
        ret c
        ld a,(ct_expr)
        cp 3
        ret z
        ld hl,ce_cast_signed_long
        or a
        jp z,c80_puts
        ld hl,ce_cast_unsigned_long
        jp c80_puts
cg_push:
        ld hl,cg_push_text
        jp c80_puts
cg_binary:
        ; operator in A; type stack holds left, ct_expr holds right.
        cp '&'
        jr z,cg_word_binary
        cp '|'
        jr z,cg_word_binary
        cp '^'
        jr z,cg_word_binary
        cp 'L'
        jr z,cg_word_binary
        cp 'R'
        jr z,cg_word_binary
        cp '%'
        jr z,cg_word_binary
        cp 7
        jp nc,cg_arithmetic_binary
        push af
        call ct_save_binary_types
        jp cg_binary_types_ready
cg_word_binary:
        push af
        call ct_save_binary_types
        call cg_promote_word
        jp c,cg_binary_error
        ld a,(ct_expr)
        push af
        ld hl,ct_right
        call cg_promote_word_at_hl
        pop bc
        jp c,cg_binary_error
        pop af
        cp '%'
        jr z,cg_word_remainder
        cp 'R'
        jr z,cg_word_right_shift
        ld hl,c80_shl_call
        cp 'L'
        jp z,cg_integer_emit
        ld hl,c80_band_call
        cp '&'
        jr z,cg_word_result
        ld hl,c80_bor_call
        cp '|'
        jr z,cg_word_result
        ld hl,c80_bxor_call
cg_word_result:
        ld a,(ct_right)
        or b
        ld (ct_expr),a
        jp cg_integer_emit
cg_word_remainder:
        call cg_word_divide
        ret c
        ld hl,c80_remainder_result
        jp c80_puts
cg_word_divide:
        ld a,(ct_right)
        or b
        ld (ct_expr),a
        ld hl,c80_div_call
        jp z,cg_integer_emit
        ld hl,c80_udiv_call
        jp cg_integer_emit
cg_word_right_shift:
        ld hl,c80_sar_call
        bit 0,b
        jp z,cg_integer_emit
        ld hl,c80_shr_call
        jp cg_integer_emit

; Word bitwise operators accept int/short and promote the 8-bit char types.
cg_promote_word:
        ld hl,ct_expr
cg_promote_word_at_hl:
        inc hl
        ld a,(hl)               ; pointer depth
        inc hl
        inc hl
        or (hl)                 ; array rank
        jp nz,c80_syntax
        dec hl
        dec hl
        dec hl
        ld a,(hl)
        cp 2
        jr z,cg_promote_byte
        cp 6
        jr z,cg_promote_byte
        cp 2
        jp nc,c80_syntax
        or a
        ret
cg_promote_byte:
        ld (hl),0
        or a
        ret

cg_arithmetic_binary:
        push af
        call ct_binary_pointer_scale
        jp c,cg_binary_error
cg_binary_types_ready:
        ld a,(ct_expr+1)
        ld b,a
        ld a,(ct_right+1)
        or b
        jr nz,cg_binary_integer
        ld a,(ct_expr)
        cp 5
        jr z,cg_binary_float
        ld a,(ct_right)
        cp 5
        jr nz,cg_binary_integer
cg_binary_float:
        call cg_use
        ld a,(ct_expr)
        push af
        ld hl,ct_right
        ld de,ct_expr
        ld bc,16
        ldir
        call cg_to_float
        pop bc
        jp c,cg_binary_error
        ld a,b
        cp 5
        jr z,cg_binary_float_ready
        ld hl,cg_left_i
        or a
        jr z,cg_binary_left_emit
        cp 3
        ld hl,cg_left_l
        jr z,cg_binary_left_emit
        ld hl,cg_left_u
cg_binary_left_emit:
        call c80_puts
        jp c,cg_binary_error
cg_binary_float_ready:
        pop af
        cp '+'
        ld hl,cg_add
        jp z,c80_puts
        cp '-'
        ld hl,cg_sub
        jp z,c80_puts
        cp '*'
        ld hl,cg_mul
        jp z,c80_puts
        cp '/'
        ld hl,cg_div
        jp z,c80_puts
        cp 7
        jp nc,c80_syntax
        ld hl,cg_compare
        jp cg_comparison_emit
cg_binary_integer:
        pop af
        cp '+'
        ld hl,c80_add_hl_de
        jr z,cg_word_arithmetic
        cp '-'
        ld hl,c80_sub_hl_de
        jr z,cg_word_arithmetic
        cp '*'
        ld hl,c80_mul_call
        jr z,cg_word_arithmetic
        cp '/'
        jp z,cg_integer_divide
        cp 7
        jp nc,c80_syntax
        push af
        call cg_unsigned_words
        ld hl,c80_compare_hl_de
        cp 2
        jr z,cg_cmp_wide
        or a
        jr nz,cg_emit_word_cmp
        ld hl,c80_compare_signed
cg_emit_word_cmp:
        call cg_integer_emit
        jp cg_comparison_flags
cg_cmp_wide:
        call cg_compare_long
        jp cg_comparison_flags
cg_word_arithmetic:
        call cg_unsigned_words
        cp 2
        jp z,cg_integer_emit
        ld (ct_expr),a
        jp cg_integer_emit
; A=0 for signed word arithmetic, 1 for unsigned, 2 for other types.
; Both 8-bit char types promote to signed int. HL is preserved.
cg_unsigned_words:
        ld a,(ct_expr+1)
        ld b,a
        ld a,(ct_right+1)
        or b
        ld b,a
        ld a,(ct_expr+3)
        or b
        ld b,a
        ld a,(ct_right+3)
        or b
        jr nz,cg_nonword
        ld a,(ct_expr)
        call cg_word_sign
        ld b,a
        ld a,(ct_right)
        call cg_word_sign
        or b
        bit 1,a
        jr nz,cg_nonword
        or a
        ret
cg_nonword:
        ld a,2
        or a
        ret
cg_word_sign:
        cp 2
        ret c
        jr z,cg_signed_byte
        cp 6
        jr z,cg_signed_byte
        ld a,2
        ret
cg_signed_byte:
        xor a
        ret
cg_compare_long:
        ld a,(ct_expr+1)
        ld b,a
        ld a,(ct_right+1)
        or b
        ld hl,c80_compare_hl_de
        jr nz,cg_integer_emit
        ld a,(ct_expr)
        cp 3
        jr z,cg_long_cmp_rhs
        ld a,(ct_right)
        cp 3
        jr nz,cg_integer_emit
cg_long_cmp_rhs:
        ld a,(ct_right)
        cp 3
        jr z,cg_long_cmp_pair
        call cg_word_sign
        ld hl,ce_cast_signed_long
        or a
        jr z,cg_long_extend_rhs
        ld hl,ce_cast_unsigned_long
cg_long_extend_rhs:
        call c80_puts
        ret c
cg_long_cmp_pair:
        ld hl,c80_cmp_long_pair
        call c80_puts
        ret c
        ld a,(ct_expr)
        cp 3
        jr z,cg_long_cmp_emit
        call cg_word_sign
        ld hl,c80_cmp_long_left_u
        or a
        jr nz,cg_long_extend_lhs
        ld hl,c80_cmp_long_left_i
cg_long_extend_lhs:
        call c80_puts
        ret c
cg_long_cmp_emit:
        ld hl,c80_cmp_long_call
        jp c80_puts
cg_comparison_emit:
        push af
        call c80_puts
cg_comparison_flags:
        pop bc
        ret c
        ld a,b
        call c80_emit_comparison_boolean
        ret c
        jp ct_literal_type
cg_integer_emit:
        call c80_puts
        ret c
        ld hl,c80_pop_bc
        jp c80_puts
cg_binary_error:
        pop bc
        scf
        ret
cg_integer_divide:
        call cg_promote_word
        ret c
        ld a,(ct_expr)
        push af
        ld hl,ct_right
        call cg_promote_word_at_hl
        pop bc
        ret c
        jp cg_word_divide
cg_number:
        call c80_hex_start
        jr z,cg_integer_number
        ld hl,c80_token
cg_number_scan:
        ld a,(hl)
        or a
        jr z,cg_integer_number
        cp '.'
        jr z,cg_float_number
        cp 'e'
        jr z,cg_float_number
        cp 'E'
        jr z,cg_float_number
        inc hl
        jr cg_number_scan
cg_integer_number:
        ld a,(c80_unsigned_mode)
        cp 5
        jr nz,cg_word_literal
        ld (ct_expr),a
        jp c80_emit_long_literal
cg_word_literal:
        call c80_emit_number
        ret c
        jp c80_next_token
cg_float_number:
        call cg_validate_number
        ret c
        call cg_use
        ld hl,cg_literal_prefix
        call c80_puts
        ret c
        ld hl,c80_token
cg_literal_loop:
        ld a,(hl)
        or a
        jr z,cg_literal_done
        push hl
        push af
        ld hl,cg_hex_prefix
        call c80_puts
        pop af
        call c80_emit_hex_byte
        pop hl
        ret c
        push hl
        ld a,','
        call ns_write_byte
        pop hl
        ret c
        inc hl
        jr cg_literal_loop
cg_literal_done:
        ld hl,cg_literal_suffix
        call c80_puts
        ret c
        call ct_literal_type
        ld a,5
        ld (ct_expr),a
        jp c80_next_token
cg_validate_number:
        ld hl,c80_token
        ld b,0
        ld c,0
cg_validate_digits:
        ld a,(hl)
        inc hl
        or a
        jr z,cg_validate_done
        cp '.'
        jr z,cg_validate_dot
        cp 'e'
        jr z,cg_validate_exp
        cp 'E'
        jr z,cg_validate_exp
        cp '0'
        jp c,c80_syntax
        cp '9'+1
        jp nc,c80_syntax
        inc b
        jr cg_validate_digits
cg_validate_dot:
        ld a,c
        or a
        jp nz,c80_syntax
        inc c
        jr cg_validate_digits
cg_validate_done:
        ld a,b
        or a
        jp z,c80_syntax
        xor a
        ret
cg_validate_exp:
        ld a,b
        or a
        jp z,c80_syntax
        ld a,(hl)
        cp '+'
        jr z,cg_validate_exp_sign
        cp '-'
        jr nz,cg_validate_exp_start
cg_validate_exp_sign:
        inc hl
cg_validate_exp_start:
        ld b,0
        ld c,0
cg_validate_exp_loop:
        ld a,(hl)
        inc hl
        or a
        jr z,cg_validate_done
        cp '0'
        jp c,c80_syntax
        cp '9'+1
        jp nc,c80_syntax
        sub '0'
        ld e,a
        ld a,c
        cp 4
        jp nc,c80_range_error
        add a,a
        ld d,a
        add a,a
        add a,a
        add a,d
        add a,e
        cp 39
        jp nc,c80_range_error
        ld c,a
        inc b
        jr cg_validate_exp_loop
cg_negate:
        ld a,(ct_expr)
        cp 5
        ld hl,cg_negate_text
        jp z,c80_puts
        ld hl,c80_negate_hl
        jp c80_puts
cg_runtime:
        ld a,(cg_used)
        or a
        ret z
        ld hl,cg_include
        jp c80_puts
cg_truth:
        ld a,(ct_expr+1)
        or a
        ret nz
        ld a,(ct_expr)
        cp 5
        jr z,cg_truth_float
        xor a
        ret
cg_truth_float:
        call cg_use
        ld hl,cg_truth_text
        jp c80_puts
cg_fn_meta:
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,c80_func_names
        add hl,de
        ret
cg_param_register:
        ld a,(c80_param_count)
        cp 8
        jp nc,c80_range_error
        inc a
        ld (c80_param_count),a
        ld a,(ct_decl+1)
        or a
        ret nz
        ld a,(ct_decl)
        cp 5
        jr nz,cg_param_word
        ld a,(c80_param_count)
        dec a
        call ce_const_mask
        ld hl,c80_param_mask
        or (hl)
        ld (hl),a
cg_param_word:
        xor a
        ret
cg_prepare_call:
        ld a,(c80_call_depth)
        ld e,a
        ld d,0
        ld hl,cg_call_returns
        add hl,de
        ld (hl),0
        ld hl,cg_call_masks
        add hl,de
        ld (hl),0
        ld hl,cg_call_words
        add hl,de
        ld (hl),0
        ld hl,ce_call_arity
        add hl,de
        ld (hl),0xFF
        call ce_lookup_function
        ret c
        ld a,(ce_fn_index)
        call cg_fn_meta
        ld b,(hl)
        inc hl
        set 5,(hl)
        ld a,(hl)
        and 15
        push af
        inc hl
        ld c,(hl)
        ld a,(c80_call_depth)
        ld e,a
        ld d,0
        ld hl,cg_call_returns
        add hl,de
        ld (hl),b
        ld hl,cg_call_masks
        add hl,de
        ld (hl),c
        pop af
        ld hl,ce_call_arity
        add hl,de
        ld (hl),a
        xor a
        ret
cg_argument:
        call c80_call_count_ptr
        ld a,(hl)
        call ce_const_mask
        ld b,a
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,cg_call_masks
        add hl,de
        ld a,(hl)
        and b
        jr z,cg_argument_word
        call cg_to_float
        ret c
        call cg_push
        ret c
        ld b,2
        jr cg_argument_count
cg_argument_word:
        ld a,(ct_expr)
        cp 5
        jp z,c80_syntax
        ld hl,c80_push_hl
        call c80_puts
        ret c
        ld b,1
cg_argument_count:
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,cg_call_words
        add hl,de
        ld a,(hl)
        add a,b
        ld (hl),a
        call cg_record_arg_type
        xor a
        ret
cg_record_arg_type:
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,cg_call_arg_types
        add hl,de
        ld a,(ct_expr)
        ld (hl),a
        ret
cg_param_offset:
        ld a,4
        ld (cg_offset),a
        ld a,(c80_param_loop_index)
        ld (cg_scan),a
cg_param_offset_loop:
        ld a,(cg_scan)
        ld e,a
        ld d,0
        ld hl,ct_locals
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ct_locals
        add hl,de
        ld b,(hl)
        inc hl
        ld a,(hl)
        or a
        ld a,2
        jr nz,cg_param_offset_add
        ld a,b
        cp 5
        ld a,2
        jr nz,cg_param_offset_add
        ld a,4
cg_param_offset_add:
        ld b,a
        ld a,(cg_offset)
        add a,b
        ld (cg_offset),a
        ld a,(cg_scan)
        inc a
        ld (cg_scan),a
        ld b,a
        ld a,(c80_param_count)
        cp b
        jr nz,cg_param_offset_loop
        ld a,(cg_offset)
        sub 2
        call ct_record_ptr
        ld b,(hl)
        inc hl
        ld a,(hl)
        or a
        jr nz,cg_param_offset_ready
        ld a,b
        cp 5
        jr nz,cg_param_offset_ready
        ld a,(cg_offset)
        sub 4
        jp c80_emit_decimal_byte
cg_param_offset_ready:
        ld a,(cg_offset)
        sub 2
        jp c80_emit_decimal_byte
cg_push_text: defm 10,"    PUSH DE",10,"    PUSH HL",10,0
cg_i2f: defm 10,"    CALL C80_I2F",10,0
cg_u2f: defm 10,"    CALL C80_U2F",10,0
cg_l2f: defm 10,"    CALL C80_L2F",10,0
cg_left_i: defm 10,"    CALL C80_LEFTI",10,0
cg_left_u: defm 10,"    CALL C80_LEFTU",10,0
cg_left_l: defm 10,"    CALL C80_LEFTL",10,0
cg_add: defm 10,"    CALL C80_FADD",10,0
cg_sub: defm 10,"    CALL C80_FSUB",10,0
cg_mul: defm 10,"    CALL C80_FMUL",10,0
cg_div: defm 10,"    CALL C80_FDIV",10,0
cg_compare: defm 10,"    CALL C80_FCMP",10,0
cg_truth_text: defm 10,"    CALL C80_FBOOL",10,0
cg_negate_text: defm 10,"    LD A,D",10,"    XOR 128",10,"    LD D,A",10,0
cg_literal_prefix: defm 10,"    CALL C80_FLIT",10,"    DB ",0
cg_literal_suffix: defm "0",10,0
cg_hex_prefix: defm "0x",0
cg_include: defm 10,"INCLUDE ",34,"/SRC/C80/LIB/FLOAT.ASM",34,10,0
cg_used equ ce_end
cg_end equ cg_used+9
cg_call_returns equ c80_state+105
cg_call_masks equ c80_state+113
cg_call_words equ c80_state+121
cg_offset equ c80_state+129
cg_scan equ c80_state+130
cg_call_arg_types equ cg_used+1
