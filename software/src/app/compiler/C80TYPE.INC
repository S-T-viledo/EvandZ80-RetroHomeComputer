; Type record (16 bytes): base, pointer depth, tag, dimensions,
; total size u16, four u16 dimensions, flags, reserved.
ct_read_pushed:
        xor a
        ld (ct_push_valid),a
        ld hl,ct_push_token
        ld de,c80_token
        ld bc,33
        ldir
        ld a,(ct_push_length)
        ld (c80_token_len),a
        xor a
        ret
ct_push_current:
        ld hl,c80_token
        ld de,ct_push_token
        ld bc,33
        ldir
        ld a,(c80_token_len)
        ld (ct_push_length),a
        ld a,1
        ld (ct_push_valid),a
        ret
ct_restore_name:
        ld hl,ct_name
        ld de,c80_token
        ld bc,33
        ldir
        ld hl,c80_token
        ld b,0
ct_name_length_loop:
        ld a,(hl)
        or a
        jr z,ct_name_length_done
        inc hl
        inc b
        jr ct_name_length_loop
ct_name_length_done:
        ld a,b
        ld (c80_token_len),a
        xor a
        ret

ct_declarator:
        ld hl,ct_decl
        ld b,16
        xor a
ct_decl_clear:
        ld (hl),a
        inc hl
        djnz ct_decl_clear
        ld a,(c80_unsigned_mode)
        ld (ct_decl),a
        ld a,(c80_decl_flags)
        and 0x80
        jr z,ce_decl_mutable
        ld a,1
        ld (ct_decl+14),a
ce_decl_mutable:
        ld a,(ct_tag_id)
        ld (ct_decl+2),a
        call c80_next_token
        ret c
ct_decl_pointer_loop:
        ld a,(c80_token)
        cp '('
        jp z,ce_function_pointer_decl
        cp '*'
        jr nz,ct_decl_name
        ld a,(ct_decl+1)
        inc a
        cp 9
        jp nc,c80_range_error
        ld (ct_decl+1),a
        call c80_next_token
        ret c
        ld hl,c80_const_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,ce_pointer_not_const
        ld a,(ct_decl+1)
        cp 8
        jp nc,c80_range_error
        call ce_const_mask
        ld b,a
        ld a,(ct_decl+14)
        or b
        ld (ct_decl+14),a
        call c80_next_token
        ret c
ce_pointer_not_const:
        jr ct_decl_pointer_loop
ct_decl_name:
        call ce_decl_object_const
        ld a,(c80_token)
        call ct_identifier_start
        jr c,ct_decl_named
        ld a,(c80_param_decl)
        or a
        jp z,c80_syntax
        ld a,(c80_token)
        cp ','
        jr z,ct_decl_unnamed
        cp ')'
        jp nz,c80_syntax
ct_decl_unnamed:
        ld a,3
        ld (c80_param_decl),a
        xor a
        ld (ct_name),a
        jr ct_decl_done
ct_decl_named:
        ld hl,c80_token
        ld de,ct_name
        ld bc,33
        ldir
        call c80_next_token
        ret c
ct_decl_array_loop:
        ld a,(c80_token)
        cp '['
        jr nz,ct_decl_done
        ld a,(ct_decl+3)
        cp 4
        jp nc,c80_range_error
        call c80_next_token
        ret c
        call c80_parse_case_value
        ret c
        ld hl,(c80_value)
        ld a,h
        or l
        jp z,c80_syntax
        ld a,(ct_decl+3)
        add a,a
        ld e,a
        ld d,0
        ld hl,ct_decl+6
        add hl,de
        ld de,(c80_value)
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,(ct_decl+3)
        inc a
        ld (ct_decl+3),a
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp ']'
        jp nz,c80_syntax
        call c80_next_token
        ret c
        jr ct_decl_array_loop
ct_decl_done:
        call ct_push_current
        ld hl,ct_decl
        call ct_base_size
        ret c
        ld (ct_size),hl
        xor a
        ld (ct_dim_index),a
ct_decl_size_loop:
        ld a,(ct_decl+3)
        ld b,a
        ld a,(ct_dim_index)
        cp b
        jr z,ct_decl_size_ready
        add a,a
        ld e,a
        ld d,0
        ld hl,ct_decl+6
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(ct_size)
        call ct_multiply_size
        ret c
        ld (ct_size),hl
        ld a,(ct_dim_index)
        inc a
        ld (ct_dim_index),a
        jr ct_decl_size_loop
ct_decl_size_ready:
        ld hl,(ct_size)
        ld (ct_decl+4),hl
        jp ct_restore_name
ct_base_size:
        push hl
        inc hl
        ld a,(hl)
        or a
        jr nz,ct_base_word_pop
        pop hl
        ld a,(hl)
        cp 2
        jr z,ct_base_byte
        cp 6
        jr z,ct_base_byte
        cp 3
        jr z,ct_base_long
        cp 5
        jr z,ct_base_long
        cp 7
        jr z,ct_base_struct
        ld hl,2
        or a
        ret
ct_base_word_pop:
        pop hl
        ld hl,2
        or a
        ret
ct_base_byte:
        ld hl,1
        or a
        ret
ct_base_long:
        ld hl,4
        or a
        ret
ct_base_struct:
        inc hl
        inc hl
        ld a,(hl)
        call ct_tag_ptr
        ld de,32
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,h
        or l
        jp z,c80_syntax
        or a
        ret
ct_multiply_size:
        ld b,h
        ld c,l
        ld hl,0
ct_size_mult_loop:
        ld a,d
        or e
        ret z
        add hl,bc
        jp c,c80_range_error
        bit 7,h
        jp nz,c80_range_error
        dec de
        jr ct_size_mult_loop

ct_record_ptr:
        ld a,(c80_current_scope)
        or a
        jr z,ct_record_local
        ld a,(c80_global_index)
        ld de,ct_globals
        jr ct_record_offset
ct_record_local:
        ld a,(c80_current_index)
        ld de,ct_locals
ct_record_offset:
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        ret
ct_save_global:
        ld a,(c80_global_index)
        ld de,ct_globals
        call ct_record_offset
        ex de,hl
        ld hl,ct_decl
        ld bc,16
        ldir
        xor a
        ret
ct_save_local:
        ld a,(c80_current_index)
        ld de,ct_locals
        call ct_record_offset
        ex de,hl
        ld hl,ct_decl
        ld bc,16
        ldir
        call cf_allocate
        ret c
        ld a,(ct_decl)
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_global_size:
        ld a,(c80_global_index)
        ld de,ct_globals
        call ct_record_offset
        ld de,4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ct_size),de
        ld hl,ct_ds_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,ct_ds_suffix
        jp c80_puts
ct_emit_size_hex:
        xor a
        ld (c80_expr_line_len),a
        ld hl,(ct_size)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld hl,(ct_size)
        ld a,l
        jp c80_emit_hex_byte
ct_store_pointer_local:
        ld hl,c80_store_word_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_store_word_suffix
        jp c80_puts

ct_param_mode:
        push af
        call ct_record_ptr
        inc hl
        ld a,(hl)
        or a
        jr z,ct_param_original_mode
        pop af
        xor a
        ret
ct_param_original_mode:
        pop af
        ret
ct_check_parameter:
        ld a,(ct_decl+3)
        or a
        jp nz,c80_syntax
        ld a,(ct_decl+1)
        or a
        ret nz
        ld a,(ct_decl)
        cp 7
        jp z,c80_syntax
        xor a
        ret

ct_global_pointer_init:
        ld a,(c80_global_index)
        ld (ct_init_global_index),a
        ld hl,c80_data_section
        call c80_puts
        ret c
        call c80_emit_global_public
        ret c
        call c80_emit_global_label
        ret c
        ld hl,c80_global_colon
        call c80_puts
        ret c
        ld hl,c80_data_word
        call c80_puts
        ret c
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '0'
        jr z,ct_global_null
        cp '&'
        jr nz,ct_global_array_address
        call c80_next_token
        ret c
        jr ct_global_address
ct_global_array_address:
        call c80_find_global
        jp c,c80_syntax
        call ct_record_ptr
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        or a
        jp z,c80_syntax
ct_global_address:
        call c80_find_global
        jp c,c80_syntax
        call c80_emit_global_label
        ret c
        jr ct_global_pointer_tail
ct_global_null:
        call c80_parse_word
        ret c
        ld hl,(c80_value)
        ld a,h
        or l
        jp nz,c80_syntax
        ld hl,c80_token
        call c80_puts
        ret c
ct_global_pointer_tail:
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        ld a,(ct_init_global_index)
        ld (c80_global_index),a
        ld hl,c80_data_end
        jp c80_puts
ct_initializer_type:
        call ct_record_ptr
        inc hl
        ld a,(hl)
        or a
        jr z,ct_initializer_non_pointer
        xor a
        ld (c80_unsigned_mode),a
        ret
ct_initializer_non_pointer:
        inc hl
        inc hl
        ld a,(hl)
        or a
        jp nz,c80_syntax
        call ct_record_ptr
        ld a,(hl)
        cp 7
        jp z,c80_syntax
        xor a
        ret
ct_static_bss:
        call ct_record_ptr
        ld de,4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ct_size),de
        ld hl,c80_bss_section
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,ct_static_colon
        call c80_puts
        ret c
        ld hl,ct_ds_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,ct_ds_suffix
        jp c80_puts

ct_save_binary_types:
        ld hl,ct_expr
        ld de,ct_right
        ld bc,16
        ldir
        jp ct_pop_expression_type
ct_binary_pointer_scale:
        call ct_save_binary_types
        ld a,(ct_right+1)
        ld b,a
        ld a,(ct_right+3)
        or b
        jp nz,c80_syntax
        ld a,(ct_expr+1)
        ld b,a
        ld a,(ct_expr+3)
        or b
        ret z
        ld a,(ct_expr+3)
        or a
        jr z,ct_binary_stride_ready
        dec a
        ld (ct_expr+3),a
        ld hl,ct_expr+8
        ld de,ct_expr+6
        ld bc,6
        ldir
        ld a,(ct_expr+1)
        inc a
        ld (ct_expr+1),a
ct_binary_stride_ready:
        ld a,(ct_expr+1)
        ld (ct_arith_ptr),a
        dec a
        ld (ct_expr+1),a
        call ct_stride
        ret c
        ld a,(ct_arith_ptr)
        ld (ct_expr+1),a
        ld (ct_size),hl
        ld hl,ct_index_scale_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,ct_pointer_scale_suffix
        jp c80_puts

ct_identifier_start:
        cp '_'
        jr z,ct_identifier_yes
        cp 'A'
        jr c,ct_identifier_no
        cp 'Z'+1
        jr c,ct_identifier_yes
        cp 'a'
        jr c,ct_identifier_no
        cp 'z'+1
        jr c,ct_identifier_yes
ct_identifier_no:
        or a
        ret
ct_identifier_yes:
        scf
        ret

; Eight packed struct tags, sixteen members each. Record stride 1024.
ct_tag_ptr:
        ld h,a
        ld l,0
        add hl,hl
        add hl,hl
        ld de,ct_tags
        add hl,de
        ret
ct_lookup_tag:
        xor a
        ld (ct_tag_scan),a
ct_tag_scan_loop:
        ld a,(ct_tag_scan)
        cp 8
        jr nc,ct_tag_missing
        call ct_tag_ptr
        push hl
        ld de,c80_token
ct_tag_compare:
        ld a,(de)
        cp (hl)
        jr nz,ct_tag_compare_next
        or a
        jr z,ct_tag_found
        inc de
        inc hl
        jr ct_tag_compare
ct_tag_compare_next:
        pop hl
        ld a,(ct_tag_scan)
        inc a
        ld (ct_tag_scan),a
        jr ct_tag_scan_loop
ct_tag_found:
        pop hl
        ld a,(ct_tag_scan)
        ld (ct_tag_id),a
        or a
        ret
ct_tag_missing:
        scf
        ret
ct_local_struct:
        call c80_next_token
        ret c
        call ct_lookup_tag
        jp c,c80_syntax
        ld a,7
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
ct_top_struct:
        call c80_next_token
        jp c,c80_fail
        call ct_lookup_tag
        jr nc,ct_top_tag_known
        ld a,(ct_tag_count)
        cp 8
        jp nc,c80_range_error
        ld (ct_tag_id),a
        call ct_tag_ptr
        ld de,c80_token
ct_top_tag_copy:
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        or a
        jr nz,ct_top_tag_copy
        ld a,(ct_tag_count)
        inc a
        ld (ct_tag_count),a
ct_top_tag_known:
        ld a,(ct_tag_id)
        ld (ct_build_tag),a
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '{'
        jr z,ct_struct_define
        call ct_push_current
        ld a,7
        ld (c80_return_type),a
        jp c80_top_name
ct_struct_define:
        ld a,(ct_build_tag)
        call ct_tag_ptr
        ld de,34
        add hl,de
        ld a,(hl)
        or a
        jp nz,c80_syntax
        xor a
        ld (ct_member_count),a
        ld hl,0
        ld (ct_struct_size),hl
        call c80_next_token
        jp c,c80_fail
ct_struct_member_loop:
        ld a,(c80_token)
        cp '}'
        jr z,ct_struct_define_done
        call ct_member_type
        jp c,c80_fail
        call ct_declarator
        jp c,c80_fail
        call ct_store_member
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        jr ct_struct_member_loop
ct_struct_define_done:
        ld hl,(ct_struct_size)
        ld a,h
        or l
        jp z,c80_syntax
        ld a,(ct_build_tag)
        call ct_tag_ptr
        ld de,32
        add hl,de
        ld de,(ct_struct_size)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(ct_member_count)
        ld (hl),a
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        jp c80_top_level
ct_member_type:
        ld hl,c80_float_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_float
        ld hl,c80_double_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_float
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_int
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_int
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_char
        ld hl,c80_long_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_long
        ld hl,c80_unsigned
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_unsigned
        ld hl,ct_struct_word
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_struct
        jp c80_syntax
ct_member_int:
        xor a
        ld (c80_unsigned_mode),a
        ret
ct_member_float:
        ld a,5
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_char:
        ld a,2
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_long:
        call c80_next_token
        ret c
        ld hl,c80_int
        call c80_expect
        ret c
        ld a,3
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_unsigned:
        call c80_next_token
        ret c
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,ct_member_uint
        ld a,6
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_uint:
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_member_unsigned_ready
        ld hl,c80_short_kw
        call c80_expect
        ret c
ct_member_unsigned_ready:
        ld a,1
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_struct:
        call c80_next_token
        ret c
        call ct_lookup_tag
        jp c,c80_syntax
        ld a,7
        ld (c80_unsigned_mode),a
        xor a
        ret
ct_member_ptr:
        ld a,(ct_build_tag)
        call ct_tag_ptr
        ld de,64
        add hl,de
        ld a,(ct_member_count)
        or a
        ret z
        ld b,a
ct_member_seek:
        ld de,50
        add hl,de
        djnz ct_member_seek
        ret
ct_store_member:
        ld a,(ct_member_count)
        or a
        jr z,ct_member_unique
        ld b,a
        ld a,(ct_build_tag)
        push bc
        call ct_tag_ptr
        pop bc
        ld de,64
        add hl,de
ct_duplicate_member_loop:
        push hl
        ld (c80_expected),hl
        call c80_token_equals
        pop hl
        jp z,c80_syntax
        ld de,50
        add hl,de
        djnz ct_duplicate_member_loop
ct_member_unique:
        ld a,(ct_member_count)
        cp 16
        jp nc,c80_range_error
        call ct_member_ptr
        ld (ct_member_dst),hl
        ex de,hl
        ld hl,ct_name
        ld bc,32
        ldir
        ld hl,ct_decl
        ld bc,16
        ldir
        ld hl,(ct_struct_size)
        ld a,l
        ld (de),a
        inc de
        ld a,h
        ld (de),a
        ld de,(ct_decl+4)
        add hl,de
        jp c,c80_range_error
        bit 7,h
        jp nz,c80_range_error
        ld (ct_struct_size),hl
        ld a,(ct_member_count)
        inc a
        ld (ct_member_count),a
        xor a
        ret

ct_literal_type:
        ld hl,ct_expr
        ld b,16
        xor a
ct_literal_clear:
        ld (hl),a
        inc hl
        djnz ct_literal_clear
        ret
ct_expr_from_record:
        call ct_record_ptr
        ld de,ct_expr
        ld bc,16
        ldir
        ret
ct_emit_address:
        call cf_is_auto
        jp z,cf_address
cf_old_emit_address:
        ld hl,c80_ld
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_newline
        jp c80_puts
ct_primary_identifier:
        call c80_find_local
        jp c,ce_function_identifier
        call c80_get_local_initialized
        or a
        jr nz,ct_primary_initialized
        call ct_record_ptr
        ld a,(hl)
        cp 7
        jr z,ct_primary_initialized
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        or a
        jp z,c80_syntax
ct_primary_initialized:
        call ct_expr_from_record
        call ct_emit_address
        ret c
        call c80_next_token
        ret c
        call ct_postfix
        ret c
        ld a,(ct_expr+15)
        bit 7,a
        jp nz,ce_indirect_call
        jp ct_load_value
ct_parse_lvalue:
        ld a,(c80_token)
        cp '*'
        jr z,ct_lvalue_deref
        cp '('
        jr z,ct_lvalue_paren
        call c80_find_local
        ret c
        call ct_expr_from_record
        call ct_emit_address
        ret c
        call c80_next_token
        ret c
        jp ct_postfix
ct_lvalue_deref:
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '('
        jr z,ct_lvalue_deref_expression
        call ct_parse_lvalue
        ret c
        ld a,(ct_expr+1)
        or a
        jp z,c80_syntax
        dec a
        ld (ct_expr+1),a
        ld hl,ct_load_word_text
        call c80_puts
        ret c
        call ce_deref_const
        ret
ct_lvalue_deref_expression:
        call c80_parse_unary
        ret c
        ld a,(ct_expr+1)
        or a
        jp z,c80_syntax
        dec a
        ld (ct_expr+1),a
        call ce_deref_const
        jp ct_postfix
ct_lvalue_paren:
        call c80_next_token
        ret c
        call ct_parse_lvalue
        ret c
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        call c80_next_token
        ret c
        jp ct_postfix
ct_unary_address:
        call c80_next_token
        ret c
        call ce_address_lvalue
        ret c
        ld a,(ct_expr+1)
        inc a
        cp 9
        jp nc,c80_range_error
        ld (ct_expr+1),a
        xor a
        ret

ct_sizeof:
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        call c80_next_token
        ret c
        call c80_find_local
        jr c,ct_sizeof_type
        call ct_record_ptr
        ld de,4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ct_size),de
        call c80_next_token
        ret c
        jr ct_sizeof_emit
ct_sizeof_type:
        call ct_member_type
        ret c
        ld hl,ct_decl
        ld b,16
        xor a
ct_sizeof_clear:
        ld (hl),a
        inc hl
        djnz ct_sizeof_clear
        ld a,(c80_unsigned_mode)
        ld (ct_decl),a
        ld a,(ct_tag_id)
        ld (ct_decl+2),a
        call c80_next_token
        ret c
ct_sizeof_pointer_loop:
        ld a,(c80_token)
        cp '*'
        jr nz,ct_sizeof_base_ready
        ld a,(ct_decl+1)
        inc a
        cp 9
        jp nc,c80_range_error
        ld (ct_decl+1),a
        call c80_next_token
        ret c
        jr ct_sizeof_pointer_loop
ct_sizeof_base_ready:
        ld hl,ct_decl
        call ct_base_size
        ret c
        ld (ct_size),hl
ct_sizeof_emit:
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        ld hl,ct_index_hl_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,c80_newline
        call c80_puts
        ret c
        call ct_literal_type
        jp c80_next_token
ct_unary_deref:
        call c80_next_token
        ret c
        call c80_parse_unary
        ret c
        ld a,(ct_expr+1)
        or a
        jp z,c80_syntax
        dec a
        ld (ct_expr+1),a
        call ce_deref_const
        jp ct_load_value
ct_postfix:
        ld a,(c80_token)
        cp '['
        jp z,ct_post_index
        cp '.'
        jp z,ct_post_member
        cp '-'
        jr nz,ct_post_done
        ld a,(c80_token_len)
        cp 2
        jr nz,ct_post_done
        ld a,(c80_token+1)
        cp '>'
        jr nz,ct_post_done
        ld a,(ct_expr+1)
        cp 1
        jp nz,c80_syntax
        xor a
        ld (ct_expr+1),a
        call ce_deref_const
        ld hl,ct_load_word_text
        call c80_puts
        ret c
        jp ct_post_member
ct_post_done:
        xor a
        ret
ct_post_index:
        ld a,(ct_expr+3)
        or a
        jr nz,ct_index_array
        ld a,(ct_expr+1)
        or a
        jp z,c80_syntax
        dec a
        ld (ct_expr+1),a
        call ce_deref_const
        ld hl,ct_load_word_text
        call c80_puts
        ret c
        jr ct_index_type_ready
ct_index_array:
        dec a
        ld (ct_expr+3),a
        ld hl,ct_expr+8
        ld de,ct_expr+6
        ld bc,6
        ldir
ct_index_type_ready:
        call ct_push_expression_type
        ret c
        ld hl,c80_push_hl
        call c80_puts
        ret c
        call c80_next_token
        ret c
        call c80_parse_lor
        ret c
        ld a,(c80_token)
        cp ']'
        jp nz,c80_syntax
        call ct_pop_expression_type
        call ct_stride
        ret c
        ld (ct_size),hl
        ld hl,ct_index_scale_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,ct_index_scale_suffix
        call c80_puts
        ret c
        call c80_next_token
        ret c
        jp ct_postfix
ct_stride:
        ld hl,ct_expr
        call ct_base_size
        ret c
        ld (ct_size),hl
        xor a
        ld (ct_dim_index),a
ct_stride_loop:
        ld a,(ct_expr+3)
        ld b,a
        ld a,(ct_dim_index)
        cp b
        jr z,ct_stride_ready
        add a,a
        ld e,a
        ld d,0
        ld hl,ct_expr+6
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(ct_size)
        call ct_multiply_size
        ret c
        ld (ct_size),hl
        ld a,(ct_dim_index)
        inc a
        ld (ct_dim_index),a
        jr ct_stride_loop
ct_stride_ready:
        ld hl,(ct_size)
        xor a
        ret
ct_push_expression_type:
        ld a,(ct_expr_depth)
        cp 8
        jp nc,c80_range_error
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ct_expr_stack
        add hl,de
        ex de,hl
        ld hl,ct_expr
        ld bc,16
        ldir
        ld a,(ct_expr_depth)
        inc a
        ld (ct_expr_depth),a
        xor a
        ret
ct_pop_expression_type:
        ld a,(ct_expr_depth)
        dec a
        ld (ct_expr_depth),a
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ct_expr_stack
        add hl,de
        ld de,ct_expr
        ld bc,16
        ldir
        ret
ct_post_member:
        ld a,(ct_expr+1)
        or a
        jp nz,c80_syntax
        ld a,(ct_expr)
        cp 7
        jp nz,c80_syntax
        ld a,(ct_expr+3)
        or a
        jp nz,c80_syntax
        call c80_next_token
        ret c
        ld a,(ct_expr+2)
        call ct_tag_ptr
        ld de,34
        add hl,de
        ld a,(hl)
        ld (ct_field_limit),a
        or a
        jp z,c80_syntax
        xor a
        ld (ct_field_index),a
        ld a,(ct_expr+2)
        call ct_tag_ptr
        ld de,64
        add hl,de
ct_field_scan:
        ld (ct_field_ptr),hl
        ld (c80_expected),hl
        call c80_token_equals
        jr z,ct_field_found
        ld a,(ct_field_index)
        inc a
        ld (ct_field_index),a
        ld b,a
        ld a,(ct_field_limit)
        cp b
        jp z,c80_syntax
        ld hl,(ct_field_ptr)
        ld de,50
        add hl,de
        jr ct_field_scan
ct_field_found:
        ld a,(ct_expr+14)
        ld (ct_field_flags),a
        ld hl,(ct_field_ptr)
        ld de,32
        add hl,de
        ld de,ct_expr
        ld bc,16
        ldir
        ld a,(ct_field_flags)
        and 1
        jr z,ce_field_const_done
        ld a,(ct_expr+1)
        call ce_const_mask
        ld b,a
        ld a,(ct_expr+14)
        or b
        ld (ct_expr+14),a
ce_field_const_done:
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ct_size),de
        ld hl,ct_member_add_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,ct_member_add_suffix
        call c80_puts
        ret c
        call c80_next_token
        ret c
        jp ct_postfix
ct_load_value:
        ld a,(ct_expr+3)
        or a
        ret nz
        ld a,(ct_expr+1)
        or a
        jr nz,ct_load_word
        ld a,(ct_expr)
        cp 2
        jr z,ct_load_byte
        cp 6
        jr z,ct_load_byte
        cp 7
        jp z,c80_syntax
        cp 3
        jr z,ct_load_wide
        cp 5
        jr z,ct_load_wide
ct_load_word:
        ld hl,ct_load_word_text
        jp c80_puts
ct_load_byte:
        ld hl,ct_load_byte_text
        jp c80_puts
ct_load_wide:
        ld hl,cf_load_long_text
        jp c80_puts

ct_assignment:
        call ct_parse_lvalue
        jp c,c80_fail
        call ce_expr_readonly
        jp nz,c80_syntax
        ld a,(ct_expr+3)
        or a
        jp nz,c80_syntax
        ld a,(ct_expr+1)
        or a
        jr nz,ct_assignment_type_ok
        ld a,(ct_expr)
        cp 7
        jp z,c80_syntax
ct_assignment_type_ok:
        ld a,(c80_token)
        cp '='
        jp nz,c80_syntax
        ld hl,ct_expr
        ld de,ct_target
        ld bc,16
        ldir
        call c80_save_local_target
        ld hl,c80_push_hl
        call c80_puts
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(ct_target+1)
        or a
        jr z,ct_assignment_emit
        xor a
        ld (c80_unsigned_mode),a
ct_assignment_emit:
        call c80_emit_expression
        jp c,c80_fail
        call ce_check_pointer_assignment
        jp c,c80_fail
        ld a,(ct_target+1)
        or a
        jr nz,cg_assignment_converted
        ld a,(ct_target)
        cp 5
        jr nz,cg_assignment_converted
        call cg_to_float
        jp c,c80_fail
cg_assignment_converted:
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        ld a,(ct_target+1)
        or a
        jr nz,ct_assignment_store_word
        ld a,(ct_target)
        cp 2
        jr z,ct_assignment_store_byte
        cp 6
        jr z,ct_assignment_store_byte
        cp 3
        jr z,ct_assignment_store_long
        cp 5
        jr z,ct_assignment_store_long
ct_assignment_store_word:
        ld hl,ct_store_word_text
        jr ct_assignment_store
ct_assignment_store_byte:
        ld hl,ct_store_byte_text
        jr ct_assignment_store
ct_assignment_store_long:
        ld hl,ct_store_long_text
ct_assignment_store:
        call c80_puts
        jp c,c80_fail
        call c80_restore_local_target
        call c80_set_local_initialized
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_branch_mode)
        cp 2
        jp z,c80_branch_return
        jp c80_body_next

ct_struct_word: defm "struct",0
cf_is_auto:
        ld a,(c80_current_scope)
        or a
        ret nz
        call c80_local_flag_ptr
        ld a,(hl)
        and 0x40
        ret
cf_offset_ptr:
        ld a,(c80_current_index)
        add a,a
        ld e,a
        ld d,0
        ld hl,cf_offsets
        add hl,de
        ret
cf_allocate:
        call cf_is_auto
        jr z,cf_allocate_auto
        xor a
        ret
cf_allocate_auto:
        ld hl,(ct_decl+4)
cf_allocate_size:
        inc hl
        res 0,l
        ld de,(cf_used)
        add hl,de
        jp c,c80_range_error
        ld de,513
        push hl
        or a
        sbc hl,de
        pop hl
        jp nc,c80_range_error
        ld (cf_used),hl
        push hl
        ld de,(cf_bytes)
        or a
        sbc hl,de
        pop hl
        jr c,cf_high_water_ready
        ld (cf_bytes),hl
cf_high_water_ready:
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld (cf_address_temp),hl
        call cf_offset_ptr
        ld de,(cf_address_temp)
        ld (hl),e
        inc hl
        ld (hl),d
        xor a
        ret
cf_address:
        call cf_offset_ptr
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (ct_size),de
        ld hl,ct_index_hl_prefix
        call c80_puts
        ret c
        call ct_emit_size_hex
        ret c
        ld hl,cf_address_tail
        jp c80_puts
cf_store:
        ld hl,cf_store_save
        call c80_puts
        ret c
        call cf_address
        ret c
        call ct_record_ptr
        inc hl
        ld a,(hl)
        or a
        jr nz,cf_store_word
        call ct_record_ptr
        ld a,(hl)
        cp 2
        jr z,cf_store_byte
        cp 6
        jr z,cf_store_byte
        cp 3
        jr z,cf_store_long
        cp 5
        jr z,cf_store_long
cf_store_word:
        ld hl,cf_store_word_text
        jp c80_puts
cf_store_byte:
        ld hl,cf_store_byte_text
        jp c80_puts
cf_store_long:
        ld hl,cf_store_long_text
        jp c80_puts
cf_load:
        call ct_expr_from_record
        call cf_address
        ret c
        jp ct_load_value
cf_load_return:
        call cf_address
        ret c
        ld a,(c80_return_type)
        cp 3
        jr z,cf_load_wide
        cp 5
        jr z,cf_load_wide
        call ct_expr_from_record
        jp ct_load_value
cf_load_wide:
        ld hl,cf_load_long_text
        jp c80_puts

cf_prologue: defm 10,"    PUSH IX",10,"    LD IX,0",10,"    ADD IX,SP",10,"    LD HL,-C80_SIZE",0
cf_prologue_tail: defm 10,"    ADD HL,SP",10,"    LD SP,HL",10,0
cf_epilogue: defm 10,"    LD SP,IX",10,"    POP IX",10,"    RET",10,0
cf_size_prefix: defm 10,"C80_SIZE",0
cf_size_equ: defm " EQU 0x",0
cf_address_tail: defm 10,"    PUSH IX",10,"    POP BC",10,"    ADD HL,BC",10,0
cf_store_save: defm 10,"    PUSH DE",10,"    PUSH HL",10,0
cf_store_byte_text: defm "    POP DE",10,"    LD (HL),E",10,"    POP DE",10,0
cf_store_word_text: defm "    POP DE",10,"    LD (HL),E",10,"    INC HL",10,"    LD (HL),D",10,"    POP DE",10,0
cf_store_long_text: defm "    POP DE",10,"    LD (HL),E",10,"    INC HL",10,"    LD (HL),D",10,"    INC HL",10,"    POP DE",10,"    LD (HL),E",10,"    INC HL",10,"    LD (HL),D",10,0
cf_load_long_text: defm "    LD C,(HL)",10,"    INC HL",10,"    LD B,(HL)",10,"    INC HL",10,"    LD E,(HL)",10,"    INC HL",10,"    LD D,(HL)",10,"    LD H,B",10,"    LD L,C",10,0
ct_sizeof_word: defm "sizeof",0
ct_ds_prefix: defm " DS 0x",0
ct_static_colon: defm ":",0
ct_ds_suffix: defm 10,"SECTION CODE",10,0
ct_load_word_text: defm 10,"    LD E,(HL)",10,"    INC HL",10,"    LD D,(HL)",10,"    EX DE,HL",10,0
ct_load_byte_text: defm 10,"    LD A,(HL)",10,"    LD L,A",10,"    LD H,0",10,0
ct_index_scale_prefix: defm 10,"    LD DE,0x",0
ct_index_hl_prefix: defm 10,"    LD HL,0x",0
ct_index_scale_suffix: defm 10,"    CALL C80_MUL16",10,"    POP DE",10,"    ADD HL,DE",10,0
ct_pointer_scale_suffix: defm 10,"    CALL C80_MUL16",10,0
ct_member_add_prefix: defm 10,"    LD DE,0x",0
ct_member_add_suffix: defm 10,"    ADD HL,DE",10,0
ct_store_byte_text: defm 10,"    POP BC",10,"    LD A,L",10,"    LD (BC),A",10,0
ct_store_word_text: defm 10,"    POP BC",10,"    LD A,L",10,"    LD (BC),A",10,"    INC BC",10,"    LD A,H",10,"    LD (BC),A",10,0
ct_store_long_text: defm 10,"    POP BC",10,"    LD A,L",10,"    LD (BC),A",10,"    INC BC",10,"    LD A,H",10,"    LD (BC),A",10,"    INC BC",10,"    LD A,E",10,"    LD (BC),A",10,"    INC BC",10,"    LD A,D",10,"    LD (BC),A",10,0

ct_push_valid     equ ct_state
ct_push_length    equ ct_state+1
ct_push_token     equ ct_state+2
ct_name           equ ct_state+35
ct_decl           equ ct_state+68
ct_size           equ ct_state+84
ct_dim_index      equ ct_state+86
ct_tag_id         equ ct_state+87
ct_ghost_index    equ ct_state+88
ct_tag_count      equ ct_state+89
ct_tag_scan       equ ct_state+90
ct_build_tag      equ ct_state+91
ct_member_count   equ ct_state+92
ct_struct_size    equ ct_state+93
ct_member_dst     equ ct_state+95
ct_expr           equ ct_state+97
ct_expr_depth     equ ct_state+113
ct_target         equ ct_state+114
ct_field_limit    equ ct_state+130
ct_field_index    equ ct_state+131
ct_field_ptr      equ ct_state+132
ct_field_flags    equ ct_state+134
ct_locals         equ ct_state+8857
ct_globals        equ ct_state+391
ct_expr_stack     equ ct_state+519
ct_tags           equ ct_state+647
ct_right          equ ct_state+8839
ct_arith_ptr      equ ct_state+8855
ct_init_global_index equ ct_state+8856
cf_bytes          equ ct_state+9881
cf_offsets        equ ct_state+9883
cf_address_temp   equ ct_state+10011
c80_var_types_new equ ct_state+10013
c80_var_flags_new equ ct_state+10077
c80_var_names_new equ ct_state+10141
c80_var_scopes_new equ ct_state+12253
cf_used           equ ct_state+12317
cf_scope_used     equ ct_state+12319
ct_end            equ ct_state+12337
