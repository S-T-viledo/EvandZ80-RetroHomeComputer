; Expanded preprocessor: 64 macro records, four arguments, eight includes.
cp_init:
        ld hl,(ns_input_path)
        ld de,cp_path
        call cp_copy_string
        ret c
        ld hl,cp_path
        ld (ns_input_path),hl
        xor a
        ret
cp_copy_string:
        ld b,63
cp_copy_string_loop:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        ret z
        djnz cp_copy_string_loop
        jp cx_macro_overflow

cp_macro_ptr:
        ld h,a
        ld l,0
        add hl,hl
        ld de,cp_macros
        add hl,de
        ret
cp_frame_ptr:
        ld a,(cp_expand_depth)
        dec a
        ld h,a
        ld l,0
        ld de,cp_frames
        add hl,de
        ret
cp_read_char:
        ld a,(cp_expand_depth)
        or a
        jr z,cp_read_physical
        call cp_frame_ptr
        ld (cp_frame),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        or a
        jr z,cp_expansion_end
        ld (cp_char),a
        inc de
        ld (hl),d
        dec hl
        ld (hl),e
        ld a,(cp_char)
        or a
        ret
cp_expansion_end:
        inc hl
        inc hl
        ld a,(hl)
        or a
        jr z,cp_expansion_no_push
        inc hl
        ld a,(hl)
        ld (cp_char),a
        ld a,(cp_expand_depth)
        dec a
        ld (cp_expand_depth),a
        ld a,(cp_char)
        or a
        ret
cp_expansion_no_push:
        ld a,(cp_expand_depth)
        dec a
        ld (cp_expand_depth),a
        jr cp_read_char
cp_read_physical:
        call ns_read_byte
        jr c,cp_physical_end
        ld (cp_char),a
        cp 10
        jr nz,cp_physical_nl_done
        ld hl,(cx_line)
        inc hl
        ld (cx_line),hl
cp_physical_nl_done:
        ld hl,(cp_offset)
        inc hl
        ld (cp_offset),hl
        ld a,h
        or l
        jr nz,cp_physical_byte
        ld hl,(cp_offset+2)
        inc hl
        ld (cp_offset+2),hl
cp_physical_byte:
        ld a,(cp_char)
        or a
        ret
cp_physical_end:
        or a
        jr z,cp_physical_eof
        scf
        ret
cp_physical_eof:
        ld a,(cp_include_depth)
        or a
        jr z,cp_root_eof
        call cp_pop_include
        ret c
        ld a,10
        or a
        ret
cp_root_eof:
        xor a
        scf
        ret

cp_name_from_token:
        ld hl,cx_token
        ld de,cp_name
        ld bc,32
        ldir
        ret
cp_lookup:
        xor a
        ld (cp_scan),a
cp_lookup_loop:
        ld a,(cp_scan)
        cp 64
        jr nc,cp_lookup_missing
        call cp_macro_ptr
        ld (cp_record),hl
        ld a,(hl)
        or a
        jr z,cp_lookup_next
        ld de,cp_name
cp_lookup_compare:
        ld a,(de)
        cp (hl)
        jr nz,cp_lookup_next
        or a
        jr z,cp_lookup_found
        inc hl
        inc de
        jr cp_lookup_compare
cp_lookup_next:
        ld a,(cp_scan)
        inc a
        ld (cp_scan),a
        jr cp_lookup_loop
cp_lookup_found:
        ld a,(cp_scan)
        or a
        ret
cp_lookup_missing:
        scf
        ret

cp_expand:
        call cp_name_from_token
        call cp_lookup
        jp c,cp_expand_none
        ld (cp_index),a
        ld a,(cp_expand_depth)
        ld b,a
        or a
        jr z,cp_expand_enabled
        ld hl,cp_frames+2
cp_disabled_loop:
        ld a,(cp_index)
        cp (hl)
        jr nz,cp_disabled_next
        push bc
        call cp_macro_ptr
        ld de,417
        add hl,de
        ld a,(hl)
        pop bc
        or a
        jp z,cp_expand_none
        jp cp_expand_enabled
cp_disabled_next:
        inc h
        djnz cp_disabled_loop
cp_expand_enabled:
        ld a,(cp_index)
        call cp_macro_ptr
        ld (cp_record),hl
        ld de,417
        add hl,de
        ld a,(hl)
        or a
        jr z,cp_expand_object
        call cx_char
        ret c
        cp ' '
        jr z,cp_expand_function_space
        cp 9
        jr z,cp_expand_function_space
        cp '('
        jr z,cp_expand_function
        call cx_unget
        jp cp_expand_none
cp_expand_function_space:
        call cx_skip_line_space
        ret c
        cp '('
        jr z,cp_expand_function
        call cx_unget
        jp cp_expand_none
cp_expand_function:
        call cp_collect_arguments
        ret c
        call cp_allocate_expansion
        ret c
        call cp_substitute
        ret c
        jr cp_expand_again
cp_expand_object:
        call cp_allocate_expansion
        ret c
        ld hl,(cp_frame)
        ld de,(cp_record)
        push hl
        ld hl,160
        add hl,de
        ex de,hl
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
cp_expand_again:
        call cx_next_token
        ret c
        jp cp_expand
cp_expand_none:
        ld a,(cx_token_len)
        or a
        ret
cp_allocate_expansion:
        ld a,(cp_expand_depth)
        cp 8
        jp nc,cx_macro_overflow
        inc a
        ld (cp_expand_depth),a
        call cp_frame_ptr
        ld (cp_frame),hl
        inc hl
        inc hl
        ld a,(cp_index)
        ld (hl),a
        inc hl
        ld a,(cx_push_valid)
        ld (hl),a
        inc hl
        ld a,(cx_push_char)
        ld (hl),a
        xor a
        ld (cx_push_valid),a
        ret

cp_collect_arguments:
        xor a
        ld (cp_arg_index),a
        ld (cp_arg_nesting),a
        ld (cp_arg_length),a
        ld hl,cp_arguments
        ld (cp_arg_dst),hl
cp_collect_arg_loop:
        call cx_char
        ret c
        cp '('
        jr z,cp_arg_open
        cp ')'
        jr z,cp_arg_close
        cp ','
        jr z,cp_arg_comma
cp_arg_store:
        ld (cp_char),a
        ld a,(cp_arg_length)
        cp 63
        jp nc,cx_macro_overflow
        inc a
        ld (cp_arg_length),a
        ld hl,(cp_arg_dst)
        ld a,(cp_char)
        ld (hl),a
        inc hl
        ld (cp_arg_dst),hl
        jr cp_collect_arg_loop
cp_arg_open:
        ld a,(cp_arg_nesting)
        inc a
        cp 9
        jp nc,cx_macro_overflow
        ld (cp_arg_nesting),a
        ld a,'('
        jr cp_arg_store
cp_arg_close:
        ld a,(cp_arg_nesting)
        or a
        jr z,cp_args_done
        dec a
        ld (cp_arg_nesting),a
        ld a,')'
        jr cp_arg_store
cp_arg_comma:
        ld a,(cp_arg_nesting)
        or a
        ld a,','
        jr nz,cp_arg_store
        call cp_terminate_argument
        ret c
        ld a,(cp_arg_index)
        inc a
        cp 4
        jp nc,cx_macro_overflow
        ld (cp_arg_index),a
        call cp_argument_ptr
        ld (cp_arg_dst),hl
        xor a
        ld (cp_arg_length),a
        jr cp_collect_arg_loop
cp_args_done:
        call cp_terminate_argument
        ret c
        ld a,(cp_index)
        call cp_macro_ptr
        ld de,416
        add hl,de
        ld b,(hl)
        ld a,b
        or a
        jr nz,cp_args_nonempty_count
        ld hl,cp_arguments
cp_args_empty_space:
        ld a,(hl)
        or a
        ret z
        cp ' '
        jr z,cp_args_empty_next
        cp 9
        jp nz,cx_bad_directive
cp_args_empty_next:
        inc hl
        jr cp_args_empty_space
cp_args_nonempty_count:
        ld a,(cp_arg_index)
        inc a
        cp b
        jp nz,cx_bad_directive
        xor a
        ret
cp_terminate_argument:
        ld hl,(cp_arg_dst)
        ld (hl),0
        xor a
        ret
cp_argument_ptr:
        ld a,(cp_arg_index)
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,cp_arguments
        add hl,de
        ret

cp_substitute:
        ld hl,(cp_frame)
        ld de,8
        add hl,de
        ld (cp_sub_dst),hl
        ld (cp_sub_start),hl
        xor a
        ld (cp_sub_length),a
        ld hl,(cp_record)
        ld de,160
        add hl,de
        ld (cp_sub_src),hl
cp_sub_loop:
        ld hl,(cp_sub_src)
        ld a,(hl)
        or a
        jr z,cp_sub_done
        call cp_is_identifier_start
        jr nc,cp_sub_plain
        ld de,cp_name
        ld b,31
cp_sub_name_loop:
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        djnz cp_sub_name_test
        jp cx_macro_overflow
cp_sub_name_test:
        ld a,(hl)
        call cp_is_identifier_char
        jr c,cp_sub_name_loop
        xor a
        ld (de),a
        ld (cp_sub_src),hl
        xor a
        ld (cp_param_index),a
cp_sub_param_loop:
        ld hl,(cp_record)
        ld de,416
        add hl,de
        ld b,(hl)
        ld a,(cp_param_index)
        cp b
        jr nc,cp_sub_original_name
        ld hl,(cp_record)
        ld de,32
        add hl,de
        ld a,(cp_param_index)
        or a
        jr z,cp_sub_param_ready
        ld b,a
cp_sub_param_seek:
        ld de,32
        add hl,de
        djnz cp_sub_param_seek
cp_sub_param_ready:
        ld de,cp_name
cp_sub_param_compare:
        ld a,(de)
        cp (hl)
        jr nz,cp_sub_param_next
        or a
        jr z,cp_sub_argument
        inc de
        inc hl
        jr cp_sub_param_compare
cp_sub_param_next:
        ld a,(cp_param_index)
        inc a
        ld (cp_param_index),a
        jr cp_sub_param_loop
cp_sub_argument:
        ld a,(cp_param_index)
        ld (cp_arg_index),a
        call cp_argument_ptr
        call cp_sub_copy_text
        ret c
        jr cp_sub_loop
cp_sub_original_name:
        ld hl,cp_name
        call cp_sub_copy_text
        ret c
        jp cp_sub_loop
cp_sub_plain:
        inc hl
        ld (cp_sub_src),hl
        call cp_sub_write
        ret c
        jp cp_sub_loop
cp_sub_done:
        ld hl,(cp_sub_dst)
        ld (hl),0
        ld de,(cp_sub_start)
        ld hl,(cp_frame)
        ld (hl),e
        inc hl
        ld (hl),d
        xor a
        ret
cp_sub_copy_text:
        ld a,(hl)
        or a
        ret z
        push hl
        call cp_sub_write
        pop hl
        ret c
        inc hl
        jr cp_sub_copy_text
cp_sub_write:
        ld (cp_char),a
        ld a,(cp_sub_length)
        cp 248
        jp nc,cx_macro_overflow
        inc a
        ld (cp_sub_length),a
        ld hl,(cp_sub_dst)
        ld a,(cp_char)
        ld (hl),a
        inc hl
        ld (cp_sub_dst),hl
        xor a
        ret
cp_is_identifier_start:
        cp '_'
        jr z,cp_identifier_yes
        cp 'A'
        jr c,cp_identifier_no
        cp 'Z'+1
        jr c,cp_identifier_yes
        cp 'a'
        jr c,cp_identifier_no
        cp 'z'+1
        jr c,cp_identifier_yes
cp_identifier_no:
        or a
        ret
cp_identifier_yes:
        scf
        ret
cp_is_identifier_char:
        cp '0'
        jr c,cp_is_identifier_start
        cp '9'+1
        jr c,cp_identifier_yes
        jr cp_is_identifier_start

cp_directive:
        call cx_skip_line_space
        ret c
        call cx_identifier
        ret c
        ld hl,cp_include_word
        call cx_word_equals
        jr nz,cp_directive_ifdef
        ld a,(cx_pp_skip)
        or a
        jp z,cp_include
        call cx_skip_to_eol
        jp cx_next_token
cp_directive_ifdef:
        ld hl,cx_ifdef_word
        call cx_word_equals
        jp z,cp_ifdef
        ld hl,cx_ifndef_word
        call cx_word_equals
        jp z,cp_ifndef
        ld hl,cx_if_word
        call cx_word_equals
        jp z,cp_if
        ld hl,cx_else_word
        call cx_word_equals
        jp z,cx_pp_else
        ld hl,cx_endif_word
        call cx_word_equals
        jp z,cx_pp_endif
        ld a,(cx_pp_skip)
        or a
        jr z,cp_active_directive
        call cx_skip_to_eol
        jp cx_next_token
cp_active_directive:
        ld hl,cp_undef_word
        call cx_word_equals
        jp z,cp_undef
        ld hl,cx_define_word
        call cx_word_equals
        jp nz,cx_bad_directive
        jp cp_define
cp_ifndef:
        ld a,1
        ld (cp_inverse),a
        jr cp_defined_test
cp_ifdef:
        xor a
        ld (cp_inverse),a
cp_defined_test:
        call cx_skip_line_space
        ret c
        call cx_identifier
        ret c
        call cp_name_from_token
        call cp_lookup
        ld a,0
        jr c,cp_defined_result
        inc a
cp_defined_result:
        ld b,a
        ld a,(cp_inverse)
        xor b
        jp cx_pp_push

cp_if:
        xor a
        ld (cp_inverse),a
        call cx_skip_line_space
        ret c
        cp '!'
        jr nz,cp_if_operand
        ld a,1
        ld (cp_inverse),a
        call cx_skip_line_space
        ret c
cp_if_operand:
        cp '0'
        jr c,cp_if_name
        cp '9'+1
        jr nc,cp_if_name
        call cx_number
        ret c
        ld hl,cx_token
        jr cp_if_numeric
cp_if_name:
        call cp_is_identifier_start
        jp nc,cx_bad_directive
        call cx_identifier
        ret c
        ld hl,cp_defined_word
        call cx_word_equals
        jr z,cp_if_defined
        call cp_name_from_token
        call cp_lookup
        jp c,cp_if_zero
        ld hl,(cp_record)
        ld de,160
        add hl,de
cp_if_numeric:
        xor a
        ld b,a
        ld c,a
        ld a,(hl)
        cp '0'
        jr nz,cp_if_digit_loop
        inc hl
        ld a,(hl)
        or 0x20
        cp 'x'
        jr nz,cp_if_leading_zero
        inc hl
        ld a,(hl)
        call cx_hex_digit
        jp c,cx_bad_directive
        inc c
        jr cp_if_digit_loop
cp_if_leading_zero:
        dec hl
cp_if_digit_loop:
        ld a,(hl)
        cp 10
        jr z,cp_if_digits_end
        cp ' '
        jr z,cp_if_digits_end
        or a
        jr z,cp_if_digits_end
        bit 0,c
        jr nz,cp_if_hex_digit
        cp '0'
        jp c,cx_bad_directive
        cp '9'+1
        jp nc,cx_bad_directive
        sub '0'
        jr cp_if_digit_value
cp_if_hex_digit:
        call cx_hex_digit
        jp c,cx_bad_directive
cp_if_digit_value:
        or a
        jr z,cp_if_digit_next
        ld b,1
cp_if_digit_next:
        inc hl
        jr cp_if_digit_loop
cp_if_digits_end:
        ld a,b
        jr cp_if_result
cp_if_defined:
        call cx_skip_line_space
        ret c
        ld (cp_body_length),a
        cp '('
        jr nz,cp_if_defined_bare
        ld a,1
        ld (cp_quote),a
        call cx_skip_line_space
        ret c
        jr cp_if_defined_name
cp_if_defined_bare:
        xor a
        ld (cp_quote),a
        ld a,(cp_body_length)
cp_if_defined_name:
        call cx_identifier
        ret c
        call cp_name_from_token
        call cp_lookup
        ld a,0
        jr c,cp_if_defined_found
        inc a
cp_if_defined_found:
        ld (cp_char),a
        ld a,(cp_quote)
        or a
        jr z,cp_if_defined_done
        call cx_skip_line_space
        ret c
        cp ')'
        jp nz,cx_bad_directive
cp_if_defined_done:
        ld a,(cp_char)
        jr cp_if_result
cp_if_zero:
        xor a
cp_if_result:
        ld b,a
        ld a,(cp_inverse)
        xor b
        jp cx_pp_push
cp_undef:
        call cx_skip_line_space
        ret c
        call cx_identifier
        ret c
        call cp_name_from_token
        call cp_lookup
        jr c,cp_undef_tail
        ld hl,(cp_record)
        ld (hl),0
cp_undef_tail:
        call cx_directive_tail
        ret c
        jp cx_next_token

cp_define:
        call cx_skip_line_space
        ret c
        call cp_is_identifier_start
        jp nc,cx_bad_directive
        call cx_identifier
        ret c
        call cp_name_from_token
        call cp_lookup
        jr nc,cp_define_slot
        xor a
        ld (cp_scan),a
cp_find_free:
        ld a,(cp_scan)
        cp 64
        jp nc,cx_macro_overflow
        call cp_macro_ptr
        ld a,(hl)
        or a
        jr z,cp_define_free
        ld a,(cp_scan)
        inc a
        ld (cp_scan),a
        jr cp_find_free
cp_define_free:
        ld a,(cp_scan)
cp_define_slot:
        ld (cp_index),a
        call cp_macro_ptr
        ld (cp_record),hl
        ld de,cp_name
cp_define_copy_name:
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        or a
        jr nz,cp_define_copy_name
        ld hl,(cp_record)
        ld de,416
        add hl,de
        ld (hl),0
        inc hl
        ld (hl),0
        call cx_char
        jp c,cp_define_empty
        cp '('
        jr z,cp_define_function
        cp ' '
        jr z,cp_define_body_space
        cp 9
        jr z,cp_define_body_space
        cp 10
        jp z,cp_define_empty
        cp 13
        jp z,cp_define_empty
        jp cx_bad_directive
cp_define_function:
        ld hl,(cp_record)
        ld de,417
        add hl,de
        ld (hl),1
        xor a
        ld (cp_param_index),a
        call cx_skip_line_space
        ret c
        cp ')'
        jr z,cp_define_body_space
cp_define_param_loop:
        call cp_is_identifier_start
        jp nc,cx_bad_directive
        call cx_identifier
        ret c
        ld a,(cp_param_index)
        cp 4
        jp nc,cx_macro_overflow
        ld hl,(cp_record)
        ld de,32
        add hl,de
        or a
        jr z,cp_define_param_ptr
        ld b,a
cp_define_param_seek:
        ld de,32
        add hl,de
        djnz cp_define_param_seek
cp_define_param_ptr:
        ld de,cx_token
cp_define_param_copy:
        ld a,(de)
        ld (hl),a
        inc hl
        inc de
        or a
        jr nz,cp_define_param_copy
        ld a,(cp_param_index)
        inc a
        ld (cp_param_index),a
        ld hl,(cp_record)
        ld de,416
        add hl,de
        ld (hl),a
        call cx_skip_line_space
        ret c
        cp ')'
        jr z,cp_define_body_space
        cp ','
        jp nz,cx_bad_directive
        call cx_skip_line_space
        ret c
        jr cp_define_param_loop
cp_define_body_space:
        call cx_skip_line_space
        jr c,cp_define_empty
        jr cp_define_body_start
cp_define_empty:
        ld a,10
cp_define_body_start:
        ld (cp_char),a
        ld hl,(cp_record)
        ld de,160
        add hl,de
        ld (cp_body_ptr),hl
        xor a
        ld (cp_body_length),a
        ld a,(cp_char)
cp_define_body_loop:
        cp 10
        jr z,cp_define_body_end
        cp 13
        jr z,cp_define_body_end
        cp '#'
        jp z,cx_bad_directive
        ld (cp_char),a
        ld a,(cp_body_length)
        cp 250
        jp nc,cx_macro_overflow
        inc a
        ld (cp_body_length),a
        ld hl,(cp_body_ptr)
        ld a,(cp_char)
        ld (hl),a
        inc hl
        ld (cp_body_ptr),hl
        call cx_char
        jr nc,cp_define_body_loop
        or a
        ret nz
cp_define_body_end:
        ld hl,(cp_body_ptr)
        ld (hl),10
        inc hl
        ld (hl),0
        jp cx_next_token

cp_include:
        ld a,(cp_include_depth)
        cp 8
        jp nc,cx_macro_overflow
        call cx_skip_line_space
        ret c
        cp '"'
        jr z,cp_include_quote
        cp '<'
        jp nz,cx_bad_directive
        ld a,'>'
        jr cp_include_delimiter
cp_include_quote:
        ld a,'"'
cp_include_delimiter:
        ld (cp_quote),a
        ld hl,cp_filename
        ld (cp_name_dst),hl
        xor a
        ld (cp_name_length),a
cp_include_name_loop:
        call cx_char
        ret c
        ld b,a
        ld a,(cp_quote)
        cp b
        jr z,cp_include_name_done
        ld a,b
        cp 10
        jp z,cx_bad_directive
        cp 13
        jp z,cx_bad_directive
        ld (cp_char),a
        ld a,(cp_name_length)
        cp 63
        jp nc,cx_macro_overflow
        inc a
        ld (cp_name_length),a
        ld hl,(cp_name_dst)
        ld a,(cp_char)
        ld (hl),a
        inc hl
        ld (cp_name_dst),hl
        jr cp_include_name_loop
cp_include_name_done:
        ld hl,(cp_name_dst)
        ld (hl),0
        call cx_directive_tail
        ret c
        call cp_build_include_path
        ret c
        ld a,(cp_include_depth)
        call cp_include_ptr
        ld (cp_include_frame),hl
        ex de,hl
        ld hl,cp_path
        ld bc,64
        ldir
        ld hl,cp_offset
        ld bc,4
        ldir
        ld a,(cx_pp_depth)
        ld (de),a
        inc de
        ld hl,(cx_line)
        ld a,l
        ld (de),a
        inc de
        ld a,h
        ld (de),a
        call ns_close_input
        ret c
        ld a,(cp_include_depth)
        inc a
        ld (cp_include_depth),a
        ld hl,cp_child_path
        ld de,cp_path
        ld bc,64
        ldir
        ld hl,0
        ld (cp_offset),hl
        ld (cp_offset+2),hl
        xor a
        ld (cx_push_valid),a
        ld hl,1
        ld (cx_line),hl
        ld a,1
        ld (cx_path_dirty),a
        call ns_open_input
        ret c
        jp cx_next_token
cp_include_ptr:
        ld hl,cp_includes
        or a
        ret z
        ld b,a
cp_include_ptr_loop:
        ld de,72
        add hl,de
        djnz cp_include_ptr_loop
        ret
cp_build_include_path:
        xor a
        ld (cp_parent_length),a
        ld hl,cp_child_path
        ld (hl),0
        ld a,(cp_filename)
        cp '/'
        jr z,cp_include_absolute
        ld hl,cp_path
        ld de,cp_child_path
        ld bc,64
        ldir
        ld hl,cp_child_path
        ld de,cp_child_path
cp_include_parent_scan:
        ld a,(hl)
        or a
        jr z,cp_include_parent_end
        inc hl
        cp '/'
        jr nz,cp_include_parent_scan
        ld d,h
        ld e,l
        push hl
        ld bc,cp_child_path
        or a
        sbc hl,bc
        ld a,l
        ld (cp_parent_length),a
        pop hl
        jr cp_include_parent_scan
cp_include_parent_end:
        ld a,(cp_name_length)
        ld b,a
        ld a,(cp_parent_length)
        add a,b
        cp 64
        jp nc,cx_macro_overflow
        ld hl,cp_filename
        call cp_copy_string
        ret c
        ld hl,cp_child_path
        ld b,64
cp_include_path_length:
        ld a,(hl)
        or a
        ret z
        inc hl
        djnz cp_include_path_length
        jp cx_macro_overflow
cp_include_absolute:
        ld hl,cp_filename
        ld de,cp_child_path
        jp cp_copy_string
cp_pop_include:
        ld a,(cp_include_depth)
        dec a
        ld (cp_include_depth),a
        call cp_include_ptr
        ld (cp_include_frame),hl
        ld de,68
        add hl,de
        ld a,(cx_pp_depth)
        cp (hl)
        jp nz,cx_bad_directive
        call ns_close_input
        ret c
        ld hl,(cp_include_frame)
        ld de,cp_path
        ld bc,64
        ldir
        ld de,cp_offset
        ld bc,4
        ldir
        inc hl
        ld a,(hl)
        ld e,a
        inc hl
        ld a,(hl)
        ld d,a
        ld (cx_line),de
        ld a,1
        ld (cx_path_dirty),a
        ld hl,(cp_offset)
        ld (cp_replay),hl
        ld hl,(cp_offset+2)
        ld (cp_replay+2),hl
        call ns_open_input
        ret c
cp_replay_loop:
        ld hl,cp_replay
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        jr z,cp_replay_done
        call ns_read_byte
        ret c
        ld hl,(cp_replay)
        ld a,h
        or l
        jr nz,cp_replay_low
        ld hl,(cp_replay+2)
        dec hl
        ld (cp_replay+2),hl
        ld hl,0
cp_replay_low:
        dec hl
        ld (cp_replay),hl
        jr cp_replay_loop
cp_replay_done:
        xor a
        ld (cx_push_valid),a
        ret

cp_include_word: defm "include",0
cp_defined_word: defm "defined",0
cp_undef_word: defm "undef",0
cp_parent_length   equ cp_state+1
cp_path            equ cp_state+2
cp_offset          equ cp_state+66
cp_include_depth   equ cp_state+70
cp_expand_depth    equ cp_state+71
cp_frame           equ cp_state+72
cp_record          equ cp_state+74
cp_char            equ cp_state+76
cp_scan            equ cp_state+77
cp_index           equ cp_state+78
cp_name            equ cp_state+79
cp_arg_index       equ cp_state+111
cp_arg_length      equ cp_state+112
cp_arg_nesting     equ cp_state+113
cp_arg_dst         equ cp_state+114
cp_param_index     equ cp_state+116
cp_sub_src         equ cp_state+117
cp_sub_dst         equ cp_state+119
cp_sub_start       equ cp_state+121
cp_sub_length      equ cp_state+123
cp_inverse         equ cp_state+124
cp_body_ptr        equ cp_state+125
cp_body_length     equ cp_state+127
cp_quote           equ cp_state+128
cp_name_dst        equ cp_state+129
cp_name_length     equ cp_state+131
cp_filename        equ cp_state+132
cp_child_path      equ cp_state+196
cp_include_frame   equ cp_state+260
cp_replay          equ cp_state+262
cp_arguments       equ cp_state+266
cp_includes        equ cp_state+522
cp_frames          equ cp_state+1098
cp_macros          equ cp_state+3146
cp_end             equ cp_macros+32768
