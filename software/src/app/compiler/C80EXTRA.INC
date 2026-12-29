; const bit i describes the object at indirection depth i.
ce_const_mask:
        cp 8
        jr c,ce_mask_in_range
        xor a
        ret
ce_mask_in_range:
        ld b,a
        ld a,1
        inc b
ce_mask_loop:
        djnz ce_mask_shift
        ret
ce_mask_shift:
        add a,a
        jr ce_mask_loop
ce_decl_object_const:
        ld a,(ct_decl+1)
        call ce_const_mask
        ld b,a
        ld a,(ct_decl+14)
        and b
        jr z,ce_decl_writable
        ld a,(c80_decl_flags)
        or 0x80
        ld (c80_decl_flags),a
        ret
ce_decl_writable:
        ld a,(c80_decl_flags)
        and 0x7F
        ld (c80_decl_flags),a
        ret
ce_expr_readonly:
        ld a,(ct_expr+1)
        call ce_const_mask
        ld b,a
        ld a,(ct_expr+14)
        and b
        ret
ce_deref_const:
        ; Higher const bits describe discarded pointer objects.
        ld a,(ct_expr+1)
        inc a
        call ce_const_mask
        dec a
        ld b,a
        ld a,(ct_expr+14)
        and b
        ld (ct_expr+14),a
        xor a
        ret
ce_check_pointer_assignment:
        ld a,(ct_target+1)
        or a
        ret z
        ld a,(ct_expr+1)
        or a
        ret z
        ld a,(ct_target+15)
        bit 7,a
        jr z,ce_pointer_qualifiers
        ld b,a
        ld a,(ct_expr+15)
        cp b
        jp nz,c80_syntax
        ld a,(ct_target)
        ld b,a
        ld a,(ct_expr)
        cp b
        jp nz,c80_syntax
        ld a,(ct_target+12)
        ld b,a
        ld a,(ct_expr+12)
        cp b
        jp nz,c80_syntax
ce_pointer_qualifiers:
        ld a,(ct_target+1)
        call ce_const_mask
        dec a
        ld b,a
        ld a,(ct_target+14)
        cpl
        ld c,a
        ld a,(ct_expr+14)
        and b
        and c
        jp nz,c80_syntax
        xor a
        ret

ce_function_pointer_decl:
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '*'
        jp nz,c80_syntax
        ld a,1
        ld (ct_decl+1),a
        call c80_next_token
        ret c
        ld hl,c80_const_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,ce_fp_name
        ld a,(ct_decl+14)
        or 2
        ld (ct_decl+14),a
        call c80_next_token
        ret c
ce_fp_name:
        call ce_decl_object_const
        ld a,(c80_token)
        call ct_identifier_start
        jp nc,c80_syntax
        ld hl,c80_token
        ld de,ct_name
        ld bc,33
        ldir
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        xor a
        ld (ce_argc),a
        ld (ct_decl+12),a
        call c80_next_token
        ret c
        ld hl,c80_void
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,ce_fp_param_loop
        call c80_next_token
        ret c
ce_fp_param_loop:
        ld a,(c80_token)
        cp ')'
        jr z,ce_fp_params_done
        call ct_member_type
        ret c
        ld a,(c80_unsigned_mode)
        cp 5
        jr nz,ce_fp_not_float
        ld a,(ce_argc)
        call ce_const_mask
        ld b,a
        ld a,(ct_decl+12)
        or b
        ld (ct_decl+12),a
ce_fp_not_float:
        ld a,(c80_unsigned_mode)
        cp 3
        jp z,c80_syntax
        call c80_next_token
        ret c
        ld a,(ce_argc)
        inc a
        cp 9
        jp nc,c80_range_error
        ld (ce_argc),a
        ld a,(c80_token)
        cp ','
        jr nz,ce_fp_param_end
        call c80_next_token
        ret c
        jr ce_fp_param_loop
ce_fp_param_end:
        cp ')'
        jp nz,c80_syntax
ce_fp_params_done:
        ld a,(ce_argc)
        or 0x80
        ld (ct_decl+15),a
        call c80_next_token
        ret c
        jp ct_decl_array_loop

ce_register_function:
        ld hl,c80_function_name
        call ce_lookup_function_name
        ret nc
        ld a,(ce_fn_count)
        cp 32
        jp nc,c80_range_error
        ld (ce_fn_index),a
        call ce_fn_ptr
        ld de,c80_function_name
ce_fn_copy:
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        or a
        jr nz,ce_fn_copy
        ld a,(ce_fn_count)
        inc a
        ld (ce_fn_count),a
        ld a,(ce_fn_index)
        call cg_fn_meta
        ld a,(c80_return_type)
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        xor a
        ret

; Function metadata is return type, arity and flags, binary32 parameter mask.
ce_signature:
        ld a,(ce_fn_index)
        call cg_fn_meta
        ld a,(c80_return_type)
        cp (hl)
        jp nz,c80_syntax
        inc hl
        ld a,(c80_param_count)
        ld b,a
        bit 4,(hl)
        jr z,ce_new_signature
        ld a,(hl)
        and 15
        cp b
        jp nz,c80_syntax
        inc hl
        ld a,(c80_param_mask)
        cp (hl)
        jp nz,c80_syntax
        dec hl
        jr ce_signature_storage
ce_new_signature:
        ld a,b
        or 0x10
        ld (hl),a
        inc hl
        ld a,(c80_param_mask)
        ld (hl),a
        dec hl
ce_signature_storage:
        ld a,(c80_fn_storage)
        cp 0x60
        jp z,c80_syntax
        bit 5,a
        jr z,ce_signature_ready
        set 7,(hl)
ce_signature_ready:
        xor a
        ret
ce_define_function:
        ld a,(ce_fn_index)
        call cg_fn_meta
        inc hl
        bit 6,(hl)
        jp nz,c80_syntax
        set 6,(hl)
        xor a
        ret
ce_emit_imports:
        xor a
ce_import_loop:
        ld (ce_fn_index),a
        ld hl,ce_fn_count
        cp (hl)
        ret z
        call cg_fn_meta
        inc hl
        ld a,(hl)
        and 0xE0
        cp 0xA0                ; referenced extern without a local definition
        jr nz,ce_import_next
        call ce_fn_ptr
        ld de,c80_function_name
        ld bc,33
        ldir
        ld hl,c80_extern_out
        call c80_puts
        ret c
        call c80_function_is_main
        jr nz,ce_import_encoded
        ld hl,ce_main_name
        call c80_puts
        jr ce_import_end
ce_import_encoded:
        call c80_emit_encoded_name
ce_import_end:
        ret c
        ld hl,c80_newline
        call c80_puts
        ret c
ce_import_next:
        ld a,(ce_fn_index)
        inc a
        jr ce_import_loop
ce_decl_check_init:
        call c80_restore_local_target
        call ct_record_ptr
        ld de,ct_target
        ld bc,16
        ldir
        call ce_check_pointer_assignment
        ret c
        ld a,(ct_target+1)
        or a
        ret nz
        ld a,(ct_target)
        cp 5
        jp z,cg_to_float
        xor a
        ret
ce_fn_ptr:
        ld a,(ce_fn_index)
        ld h,0
        ld l,a
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        ld de,ce_fn_names
        add hl,de
        ret
ce_lookup_function:
        ld hl,c80_token
ce_lookup_function_name:
        push hl
        xor a
        ld (ce_fn_index),a
ce_fn_lookup_loop:
        ld a,(ce_fn_count)
        ld b,a
        ld a,(ce_fn_index)
        cp b
        jr nc,ce_fn_missing
        call ce_fn_ptr
        pop de
        push de
        call c80_token_compare
        jr z,ce_fn_found
        ld a,(ce_fn_index)
        inc a
        ld (ce_fn_index),a
        jr ce_fn_lookup_loop
ce_fn_found:
        pop hl
        xor a
        ret
ce_fn_missing:
        pop hl
        scf
        ret
ce_function_identifier:
        call ce_lookup_function
        jp c,c80_primary_function_call
        ld hl,c80_token
        ld de,c80_function_name
        ld bc,33
        ldir
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '('
        jr z,ce_direct_known_call
        call ct_push_current
        call ce_emit_function_address
        ret c
        call ct_literal_type
        ld a,1
        ld (ct_expr+1),a
        call ce_function_type
        jp c80_next_token
ce_direct_known_call:
        call ct_push_current
        ld hl,c80_function_name
        ld de,c80_token
        ld bc,33
        ldir
        jp c80_primary_function_call
ce_address_lvalue:
        call c80_find_local
        jp nc,ct_parse_lvalue
        call ce_lookup_function
        jp c,c80_syntax
        ld hl,c80_token
        ld de,c80_function_name
        ld bc,33
        ldir
        call ce_emit_function_address
        ret c
        call ct_literal_type
        call ce_function_type
        jp c80_next_token
ce_function_type:
        ld a,(ce_fn_index)
        call cg_fn_meta
        ld a,(hl)
        ld (ct_expr),a
        inc hl
        ld a,(hl)
        and 15
        or 0x80
        ld (ct_expr+15),a
        inc hl
        ld a,(hl)
        ld (ct_expr+12),a
        ret
ce_emit_function_address:
        ld a,(ce_fn_index)
        call cg_fn_meta
        inc hl
        set 5,(hl)
        ld hl,ce_address_prefix
        call c80_puts
        ret c
        call c80_function_is_main
        jr nz,ce_address_encoded
        ld hl,ce_main_name
        call c80_puts
        ret c
        ld hl,c80_newline
        jp c80_puts
ce_address_encoded:
        call c80_emit_encoded_name
        ret c
        ld hl,c80_newline
        jp c80_puts

ce_prepare_direct:
        ld a,(c80_call_depth)
        ld e,a
        ld d,0
        ld hl,ce_call_kinds
        add hl,de
        ld (hl),0
        call cg_prepare_call
        xor a
        ret
ce_indirect_call:
        ld a,(c80_token)
        cp '('
        jp nz,ct_load_value
        ld hl,ct_load_word_text
        call c80_puts
        ret c
        ld hl,c80_push_hl
        call c80_puts
        ret c
        ld a,(c80_call_depth)
        ld e,a
        ld d,0
        ld hl,ce_call_kinds
        add hl,de
        ld (hl),1
        ld a,(ct_expr+15)
        and 15
        ld hl,ce_call_arity
        add hl,de
        ld (hl),a
        ld hl,cg_call_returns
        add hl,de
        ld a,(ct_expr)
        ld (hl),a
        ld hl,cg_call_masks
        add hl,de
        ld a,(ct_expr+12)
        ld (hl),a
        ld hl,cg_call_words
        add hl,de
        ld (hl),0
        call ct_push_current
        ld hl,ce_dummy_name
        ld de,c80_token
        ld bc,33
        ldir
        jp ce_call_name_entry
ce_emit_call:
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,ce_call_arity
        add hl,de
        ld b,(hl)
        inc b
        jr z,ce_arity_ready
        dec b
        call c80_call_count_ptr
        ld a,(hl)
        cp b
        jp nz,c80_syntax
ce_arity_ready:
        ld hl,ce_call_kinds
        add hl,de
        ld a,(hl)
        or a
        jp z,c80_emit_function_call
        ld hl,cg_call_words
        add hl,de
        ld a,(hl)
        add a,a
        ld (ce_call_offset),a
        ld hl,ce_indirect_prefix
        call c80_puts
        ret c
        ld a,(ce_call_offset)
        call c80_emit_decimal_byte
        ret c
        ld hl,ce_indirect_suffix
        call c80_puts
        ret c
        ld a,1
        ld (ce_used_indirect),a
        xor a
        ret
ce_call_return_type:
        ; One saved function-address word below the caller's arguments.
        ld a,(c80_call_depth)
        ld e,a
        ld d,0
        ld hl,cg_call_returns
        add hl,de
        ld a,(hl)
        ld (ct_expr),a
        ld hl,ce_call_kinds
        add hl,de
        ld a,(hl)
        or a
        ret z
        ld hl,c80_pop_bc
        jp c80_puts

ce_parenthesized:
        call c80_next_token
        ret c
        ld hl,c80_float_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_double_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_unsigned
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        ld hl,c80_long_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ce_cast_type
        call c80_parse_lor
        ret c
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        jp c80_next_token
ce_cast_type:
        call ct_member_type
        ret c
        ld a,(c80_unsigned_mode)
        ld (ce_cast_base),a
        xor a
        ld (ce_cast_ptr),a
        call c80_next_token
        ret c
ce_cast_pointer_loop:
        ld a,(c80_token)
        cp '*'
        jr nz,ce_cast_close
        ld a,(ce_cast_ptr)
        inc a
        ld (ce_cast_ptr),a
        call c80_next_token
        ret c
        jr ce_cast_pointer_loop
ce_cast_close:
        cp ')'
        jp nz,c80_syntax
        ld a,(ce_cast_base)
        push af
        ld a,(ce_cast_ptr)
        push af
        xor a
        ld (c80_unsigned_mode),a
        call c80_next_token
        jp c,ce_cast_pop_error
        call c80_parse_unary
        jp c,ce_cast_pop_error
        pop bc
        ld a,b
        ld (ct_expr+1),a
        pop bc
        ld a,b
        ld (ce_cast_base),a
        ld a,(ct_expr+1)
        or a
        jr nz,ce_cast_metadata
        ld a,(ce_cast_base)
        cp 5
        jr z,ce_cast_float
        ld a,(ct_expr)
        cp 5
        jr nz,ce_cast_integer
        call cg_use
        ld hl,ce_float_to_int
        ld a,(ce_cast_base)
        cp 3
        jr nz,ce_float_cast_emit
        ld hl,ce_float_to_long
ce_float_cast_emit:
        call c80_puts
        ret c
        ld a,(ce_cast_base)
        ld (ct_expr),a
ce_cast_integer:
        ld a,(ce_cast_base)
        cp 2
        jr z,ce_cast_byte
        cp 6
        jr z,ce_cast_byte
        cp 3
        jr z,ce_cast_long
        jr ce_cast_metadata
ce_cast_float:
        call cg_to_float
        ret c
        jr ce_cast_metadata
ce_cast_byte:
        ld hl,ce_cast_byte_text
        call c80_puts
        ret c
        jr ce_cast_metadata
ce_cast_long:
        ld a,(ct_expr)
        cp 3
        jr z,ce_cast_metadata
        cp 1
        ld hl,ce_cast_unsigned_long
        jr z,ce_cast_long_emit
        ld hl,ce_cast_signed_long
ce_cast_long_emit:
        call c80_puts
        ret c
ce_cast_metadata:
        ld a,(ce_cast_base)
        ld (ct_expr),a
        xor a
        ld (ct_expr+3),a
        ld (ct_expr+14),a
        ret
ce_cast_pop_error:
        pop bc
        pop bc
        scf
        ret

ce_address_prefix: defm 10,"    LD HL,",0
ce_main_name: defm "_C_MAIN",0
ce_dummy_name: defm "indirect",0
        DS 24,0
ce_indirect_prefix: defm 10,"    LD HL,",0
ce_indirect_suffix: defm 10,"    ADD HL,SP",10,"    LD E,(HL)",10,"    INC HL",10,"    LD D,(HL)",10,"    EX DE,HL",10,"    CALL C80_INDIRECT",10,0
ce_runtime_indirect: defm 10,"C80_INDIRECT: JP (HL)",10,0
ce_cast_byte_text: defm 10,"    LD H,0",10,0
ce_float_to_int: defm 10,"    CALL C80_F2I",10,0
ce_float_to_long: defm 10,"    CALL C80_F2L",10,0
ce_cast_unsigned_long: defm 10,"    LD DE,0",10,0
ce_cast_signed_long: defm 10,"    LD A,H",10,"    ADD A,A",10,"    SBC A,A",10,"    LD D,A",10,"    LD E,A",10,0
ce_argc          equ ce_state
ce_fn_count      equ ce_state+1
ce_fn_index      equ ce_state+2
ce_fn_names      equ ce_state+3
ce_call_kinds    equ ce_state+1059
ce_call_arity    equ ce_state+1067
ce_call_offset   equ ce_state+1075
ce_used_indirect equ ce_state+1076
ce_cast_base     equ ce_state+1077
ce_cast_ptr      equ ce_state+1078
ce_end           equ ce_state+1079
