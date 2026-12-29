; C80X: bounded C lexer. Writes tokens as length byte + ASCII bytes; zero ends.
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        org APP_LOAD_BASE

CX_ERR_ARGS      equ 0x70
CX_SYNTAX        equ 0x74
CX_RANGE         equ 0x76
CX_ERR_TOKEN     equ 0x75
CX_EOF_COMMENT   equ 0x78
NS_ERR_SHORT_WRITE equ 0x73

c80x_entry:
        xor a
        ld hl,cx_state
        ld bc,CX_STATE_SIZE
cx_clear:
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr z,cx_clear_done
        xor a
        jr cx_clear
cx_clear_done:
        ld hl,1
        ld (cx_line),hl
        ld a,1
        ld (cx_path_dirty),a
        ld a,SYS_FS_GET_CWD
        rst 8
        jp c,cx_fail
        ld (ns_cwd),hl
        ld hl,ns_args
        ld bc,64
        ld a,SYS_APP_GET_ARGS
        rst 8
        jp c,cx_fail
        call cx_args
        jp c,cx_fail
        call cp_init
        jp c,cx_fail
        call ns_create_output
        jp c,cx_fail
        call ns_open_input
        jp c,cx_fail
cx_token_loop:
        call cx_next_token
        jp c,cx_token_error
        ld a,(cx_token_len)
        or a
        jr z,cx_end_tokens
        call cx_emit_position
        jp c,cx_fail
        call cx_expand_macro
        jp c,cx_fail
        ld e,a
        call ns_write_byte
        jp c,cx_fail
        ld hl,cx_token
cx_emit_loop:
        ld a,(hl)
        call ns_write_byte
        jp c,cx_fail
        inc hl
        dec e
        jr nz,cx_emit_loop
        jr cx_token_loop
cx_end_tokens:
        ld a,(cx_pp_depth)
        or a
        jr z,cx_end_balanced
        ld a,CX_SYNTAX
        jp cx_fail
cx_end_balanced:
        xor a
        call ns_write_byte
        jp c,cx_fail
        call ns_close_input
        jp c,cx_fail
        call ns_finish_output
        jp c,cx_fail
        ld e,0
        jr cx_exit
cx_token_error:
        cp 0
        jr nz,cx_fail
        xor a
        ld (cx_token_len),a
        jr cx_end_tokens
cx_fail:
        or a
        jr nz,cx_fail_code
        ld a,CX_SYNTAX
cx_fail_code:
        ld (ns_error),a
        call ns_abort
        ld hl,cx_error_text
        ld a,SYS_CONSOLE_PUTS
        rst 8
        ld a,(ns_error)
        call cx_put_hex_byte
        ld e,':'
        ld a,SYS_CONSOLE_PUTC
        rst 8
        ld a,(cx_line+1)
        call cx_put_hex_byte
        ld a,(cx_line)
        call cx_put_hex_byte
        ld e,' '
        ld a,SYS_CONSOLE_PUTC
        rst 8
        ld hl,cp_path
        ld a,SYS_CONSOLE_PUTS
        rst 8
        ld hl,te_sep
        ld a,SYS_CONSOLE_PUTS
        rst 8
        ld a,(ns_error)
        call te_print_reason
        ld hl,cx_crlf
        ld a,SYS_CONSOLE_PUTS
        rst 8
        ld a,(ns_error)
        ld e,a
cx_exit:
        ld a,SYS_APP_EXIT_STATUS
        rst 8
        jp cx_exit

cx_args:
        ld hl,ns_args
        call cx_arg
        jr c,cx_bad_args
        ld (ns_input_path),de
        call cx_arg
        jr c,cx_bad_args
        ld (ns_output_path),de
        call cx_arg
        jr nc,cx_bad_args
        xor a
        ret
cx_bad_args:
        ld a,CX_ERR_ARGS
        scf
        ret
cx_arg:
        ld a,(hl)
        or a
        jr z,cx_arg_end
        cp ' '
        jr z,cx_arg_skip
        cp 9
        jr nz,cx_arg_start
cx_arg_skip:
        inc hl
        jr cx_arg
cx_arg_start:
        ld d,h
        ld e,l
cx_arg_scan:
        ld a,(hl)
        or a
        ret z
        cp ' '
        jr z,cx_arg_split
        cp 9
        jr z,cx_arg_split
        inc hl
        jr cx_arg_scan
cx_arg_split:
        xor a
        ld (hl),a
        inc hl
        ret
cx_arg_end:
        scf
        ret

cx_char:
        ld a,(cx_push_valid)
        or a
        jr z,cx_char_read
        xor a
        ld (cx_push_valid),a
        ld a,(cx_push_char)
        cp 10
        jr nz,cx_char_push_ret
        push hl
        ld hl,(cx_line)
        inc hl
        ld (cx_line),hl
        pop hl
        ld a,10
cx_char_push_ret:
        or a
        ret
cx_char_read:
        push bc
        push de
        push hl
        call cp_read_char
        pop hl
        pop de
        pop bc
        ret c
        or a
        ret
; A newline that is pushed back was already counted when the physical byte
; was read (cp_read_physical).  Undo that count until it is actually consumed.
cx_unget:
        ld (cx_push_char),a
        cp 10
        jr nz,cx_unget_stored
        push hl
        ld hl,(cx_line)
        dec hl
        ld (cx_line),hl
        pop hl
cx_unget_stored:
        ld a,1
        ld (cx_push_valid),a
        xor a
        ret

cx_next_token:
        xor a
        ld (cx_token_len),a
cx_skip:
        call cx_char
        ret c
        cp '#'
        jp z,cx_preprocessor
        ld (cx_char_save),a
        ld a,(cx_pp_skip)
        or a
        jr nz,cx_skip
        ld a,(cx_char_save)
        cp ' '
        jr z,cx_skip
        cp 9
        jr z,cx_skip
        cp 10
        jr z,cx_skip
        cp 13
        jr z,cx_skip
        cp '/'
        jr nz,cx_start
        call cx_char
        jr c,cx_slash
        cp '/'
        jr z,cx_line_comment
        cp '*'
        jr z,cx_block_comment
        call cx_unget
        ld a,'/'
        jr cx_punct
cx_slash:
        ld a,'/'
        jr cx_punct
cx_line_comment:
        call cx_char
        jr c,cx_comment_eof_line
        cp 10
        jr z,cx_skip
        cp 13
        jr nz,cx_line_comment
        jr cx_skip
cx_comment_eof_line:
        jp cx_eof
cx_block_comment:
        call cx_char
        jr c,cx_bad_comment
        cp '*'
        jr nz,cx_block_comment
cx_block_star:
        call cx_char
        jr c,cx_bad_comment
        cp '/'
        jr z,cx_skip
        cp '*'
        jr z,cx_block_star
        jr cx_block_comment
cx_bad_comment:
        ld a,CX_EOF_COMMENT
        scf
        ret

cx_start:
        cp 'A'
        jr c,cx_lower_test
        cp 'Z'+1
        jp c,cx_identifier
cx_lower_test:
        cp 'a'
        jr c,cx_digit_test
        cp 'z'+1
        jp c,cx_identifier
cx_digit_test:
        cp '.'
        jr z,cx_decimal_dot
        cp '_'
        jp z,cx_identifier
        cp '0'
        jp c,cx_punct
        cp '9'+1
        jp c,cx_number
        jr cx_punct
cx_decimal_dot:
        call cx_char
        jr c,cx_decimal_dot_only
        cp '0'
        jr c,cx_decimal_dot_unget
        cp '9'+1
        jr nc,cx_decimal_dot_unget
        call cx_unget
        ld a,'.'
        jp cx_number
cx_decimal_dot_unget:
        call cx_unget
cx_decimal_dot_only:
        ld a,'.'
        jp cx_single_punct
cx_punct:
        ld (cx_char_save),a
        cp '-'
        jp z,ct_lex_arrow
        cp '#'
        jp z,cx_preprocessor
        cp '='
        jr z,cx_pair_equal_only
        cp '!'
        jr z,cx_pair_equal_only
        cp '<'
        jr z,cx_pair_relational
        cp '>'
        jr z,cx_pair_relational
        cp '&'
        jr z,cx_pair_repeat
        cp '|'
        jr z,cx_pair_repeat
        cp 0x27
        jp z,cx_char_const
        cp '"'
        jp z,cx_string_const
        jp cx_single_punct
cx_pair_equal_only:
        call cx_char
        jr c,cx_single_punct_restore
        cp '='
        jr z,cx_pair_emit
        jr cx_pair_unget
cx_pair_relational:
        call cx_char
        jr c,cx_single_punct_restore
        cp '='
        jr z,cx_pair_emit
        jr cx_pair_check_repeat
cx_pair_repeat:
        call cx_char
        jr c,cx_single_punct_restore
cx_pair_check_repeat:
        ld hl,cx_char_save
        cp (hl)
        jr nz,cx_pair_unget
cx_pair_emit:
        push af
        ld a,(cx_char_save)
        call cx_start_token
        pop bc
        ret c
        ld a,b
        jp cx_store_char
cx_pair_unget:
        call cx_unget
cx_single_punct_restore:
        ld a,(cx_char_save)
cx_single_punct:
        ld (cx_token),a
        ld hl,cx_token+1
        ld (hl),0
        ld a,1
        ld (cx_token_len),a
        xor a
        ret
ct_lex_arrow:
        call cx_char
        jr c,ct_arrow_single
        cp '>'
        jr z,ct_arrow_pair
        call cx_unget
ct_arrow_single:
        ld a,'-'
        jp cx_single_punct
ct_arrow_pair:
        ld a,'-'
        call cx_start_token
        ret c
        ld a,'>'
        jp cx_store_char
cx_start_token:
        ld (cx_char_save),a
        ld hl,cx_token
        ld (cx_token_dst),hl
        xor a
        ld (cx_token_len),a
        ld a,(cx_char_save)
        call cx_store_char
        ret c
        xor a
        ret

cx_identifier:
        ld (cx_char_save),a
        ld hl,cx_token
        ld (cx_token_dst),hl
        xor a
        ld (cx_token_len),a
cx_id_loop:
        ld a,(cx_char_save)
        call cx_store_char
        ret c
        call cx_char
        jr c,cx_token_done
        ld (cx_char_save),a
        cp 'A'
        jr c,cx_id_low
        cp 'Z'+1
        jr c,cx_id_loop
cx_id_low:
        cp 'a'
        jr c,cx_id_under
        cp 'z'+1
        jr c,cx_id_loop
cx_id_under:
        cp '_'
        jr z,cx_id_loop
        cp '0'
        jr c,cx_id_delimiter
        cp '9'+1
        jr c,cx_id_loop
cx_id_delimiter:
        call cx_unget
cx_token_done:
        ld hl,(cx_token_dst)
        ld (hl),0
        xor a
        ret

cx_number:
        ld (cx_char_save),a
        ld hl,cx_token
        ld (cx_token_dst),hl
        xor a
        ld (cx_token_len),a
cx_num_loop:
        ld a,(cx_char_save)
        call cx_store_char
        ret c
        call cx_char
        jr c,cx_token_done
        ld b,a
        or 0x20
        cp 'x'
        ld a,b
        jr z,cx_hex_prefix
        cp '.'
        jr z,cx_num_keep
        cp 'e'
        jr z,cx_num_exponent
        cp 'E'
        jr z,cx_num_exponent
        cp '0'
        jr c,cx_num_delimiter
        cp '9'+1
        jr nc,cx_num_delimiter
cx_num_keep:
        ld (cx_char_save),a
        jr cx_num_loop
cx_num_exponent:
        call cx_store_char
        ret c
        call cx_char
        jr c,cx_token_done
        cp '+'
        jr z,cx_num_keep
        cp '-'
        jr z,cx_num_keep
        cp '0'
        jr c,cx_num_delimiter
        cp '9'+1
        jr c,cx_num_keep
cx_num_delimiter:
        call cx_unget
        jr cx_token_done
cx_hex_prefix:
        ld a,(cx_token_len)
        cp 1
        ld a,b
        jr nz,cx_num_delimiter
        ld hl,cx_token
        ld a,(hl)
        cp '0'
        ld a,b
        jr nz,cx_num_delimiter
cx_hex_store:
        call cx_store_char
        ret c
        call cx_char
        jr c,cx_token_done
        ld b,a
        call cx_hex_digit
        ld a,b
        jr nc,cx_hex_store
        jr cx_num_delimiter
cx_hex_digit:
        sub '0'
        ret c
        cp 10
        jr c,cx_hex_digit_ok
        and 0xDF
        sub 'A'-'0'
        jr c,cx_hex_digit_bad
        cp 6
        jr nc,cx_hex_digit_bad
        add a,10
cx_hex_digit_ok:
        or a
        ret
cx_hex_digit_bad:
        scf
        ret

; Initial preprocessor subset: #define NAME decimal-integer-token.
cx_preprocessor:
        jp cp_directive
cx_preprocessor_old:
        call cx_skip_line_space
        jp c,cx_bad_directive
        call cx_identifier
        ret c
        ld hl,cx_if_word
        call cx_word_equals
        jp z,cx_pp_if
        ld hl,cx_ifdef_word
        call cx_word_equals
        jp z,cx_pp_ifdef
        ld hl,cx_ifndef_word
        call cx_word_equals
        jp z,cx_pp_ifndef
        ld hl,cx_else_word
        call cx_word_equals
        jp z,cx_pp_else
        ld hl,cx_endif_word
        call cx_word_equals
        jp z,cx_pp_endif
        ld a,(cx_pp_skip)
        or a
        jr z,cx_pp_active_directive
        call cx_skip_to_eol
        jp cx_next_token
cx_pp_active_directive:
        ld hl,cx_define_word
        call cx_word_equals
        jp nz,cx_bad_directive
cx_define_word_done:
        call cx_skip_line_space
        jp c,cx_bad_directive
        cp '_'
        jr z,cx_macro_name_first_ok
        cp 'A'
        jp c,cx_bad_directive
        cp 'Z'+1
        jr c,cx_macro_name_first_ok
        cp 'a'
        jp c,cx_bad_directive
        cp 'z'+1
        jp nc,cx_bad_directive
cx_macro_name_first_ok:
        ld (cx_char_save),a
        ld hl,cx_token
        ld (cx_token_dst),hl
        xor a
        ld (cx_token_len),a
        ld a,(cx_char_save)
cx_define_name_loop:
        call cx_store_char
        jp c,cx_preprocess_error
        call cx_char
        jp c,cx_bad_directive
        cp ' '
        jr z,cx_define_name_end
        cp 9
        jr z,cx_define_name_end
        cp 10
        jp z,cx_bad_directive
        cp 13
        jp z,cx_bad_directive
        cp '_'
        jr z,cx_define_name_loop
        cp '0'
        jp c,cx_bad_directive
        cp '9'+1
        jr c,cx_define_name_loop
        cp 'A'
        jp c,cx_bad_directive
        cp 'Z'+1
        jr c,cx_define_name_loop
        cp 'a'
        jp c,cx_bad_directive
        cp 'z'+1
        jp nc,cx_bad_directive
        jr cx_define_name_loop
cx_define_name_end:
        ld hl,(cx_token_dst)
        ld (hl),0
        call cx_macro_exists
        or a
        jp nz,cx_bad_directive
        call cx_skip_line_space
        jp c,cx_bad_directive
        cp '0'
        jp c,cx_bad_directive
        cp '9'+1
        jp nc,cx_bad_directive
        ld (cx_macro_char),a
        ld a,(cx_macro_count)
        cp 4
        jp nc,cx_macro_overflow
        ld (cx_macro_index),a
        ld b,a
        ld hl,cx_macro_names
        ld a,b
        or a
        jr z,cx_define_name_slot
cx_define_name_seek:
        ld de,32
        add hl,de
        djnz cx_define_name_seek
cx_define_name_slot:
        ld de,cx_token
cx_define_copy_name:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,cx_define_copy_name
        ld a,(cx_macro_index)
        ld e,a
        ld d,0
        ld hl,cx_macro_lengths
        add hl,de
        xor a
        ld (hl),a
        ld a,(cx_macro_index)
        call cx_macro_value_offset
        ld e,a
        ld d,0
        ld hl,cx_macro_values
        add hl,de
        ld (cx_macro_value_ptr),hl
        ld a,(cx_macro_char)
cx_define_value_loop:
        ld hl,(cx_macro_value_ptr)
        ld (hl),a
        inc hl
        ld (cx_macro_value_ptr),hl
        ld a,(cx_macro_index)
        ld e,a
        ld d,0
        ld hl,cx_macro_lengths
        add hl,de
        inc (hl)
        call cx_char
        jr c,cx_define_value_done
        cp '0'
        jr c,cx_define_value_end
        cp '9'+1
        jr nc,cx_define_value_end
        ld (cx_macro_char),a
        ld a,(cx_macro_index)
        ld e,a
        ld d,0
        ld hl,cx_macro_lengths
        add hl,de
        ld a,(hl)
        cp 15
        jp nc,cx_macro_overflow
        ld a,(cx_macro_char)
        jr cx_define_value_loop
cx_define_value_end:
        cp 10
        jr z,cx_define_value_done
        cp 13
        jr z,cx_define_value_done
        cp ' '
        jr z,cx_define_value_tail
        cp 9
        jp nz,cx_bad_directive
cx_define_value_tail:
        call cx_skip_line_space
        jr c,cx_define_value_done
        cp 10
        jr z,cx_define_value_done
        cp 13
        jp nz,cx_bad_directive
cx_define_value_done:
        ld a,(cx_macro_count)
        inc a
        ld (cx_macro_count),a
        jp cx_next_token

cx_skip_line_space:
        call cx_char
        ret c
        cp ' '
        jr z,cx_skip_line_space
        cp 9
        jr z,cx_skip_line_space
        ret
cx_skip_to_eol:
        call cx_char
        ret c
        cp 10
        ret z
        cp 13
        ret z
        jr cx_skip_to_eol
cx_bad_directive:
        ld a,CX_SYNTAX
        scf
        ret
cx_macro_overflow:
        ld a,CX_RANGE
        scf
        ret
cx_preprocess_error:
        ret

cx_expand_macro:
        jp cp_expand
cx_expand_scan:
        ld a,(cx_macro_count)
        or a
        jr z,cx_expand_none
        ld b,a
        ld c,0
        ld hl,cx_macro_names
cx_expand_loop:
        ld (cx_macro_ptr),hl
        ld de,cx_token
cx_expand_compare:
        ld a,(de)
        cp (hl)
        jr nz,cx_expand_next
        or a
        jr z,cx_expand_found
        inc de
        inc hl
        jr cx_expand_compare
cx_expand_next:
        ld hl,(cx_macro_ptr)
        ld de,32
        add hl,de
        inc c
        djnz cx_expand_loop
cx_expand_none:
        ld a,(cx_token_len)
        or a
        ret
cx_expand_found:
        ld a,c
        ld e,a
        ld d,0
        ld hl,cx_macro_lengths
        add hl,de
        ld a,(hl)
        ld (cx_token_len),a
        ld b,a
        ld a,c
        call cx_macro_value_offset
        ld e,a
        ld d,0
        ld hl,cx_macro_values
        add hl,de
        ld de,cx_token
cx_expand_copy:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz cx_expand_copy
        xor a
        ld (de),a
        ld a,(cx_token_len)
        or a
        ret
cx_macro_value_offset:
        add a,a
        add a,a
        add a,a
        add a,a
        ret

cx_word_equals:
        ld de,cx_token
cx_word_compare:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc de
        inc hl
        jr cx_word_compare

cx_pp_if:
        call cx_skip_line_space
        ret c
        cp '0'
        jr z,cx_pp_false
        cp '1'
        jp nz,cx_bad_directive
        ld a,1
        jr cx_pp_push
cx_pp_false:
        xor a
        jr cx_pp_push
cx_pp_ifndef:
        ld a,1
        ld (cx_macro_length_temp),a
        jr cx_pp_defined
cx_pp_ifdef:
        xor a
        ld (cx_macro_length_temp),a
cx_pp_defined:
        call cx_skip_line_space
        ret c
        call cx_identifier
        ret c
        call cx_macro_exists
        ld b,a
        ld a,(cx_macro_length_temp)
        xor b
cx_pp_push:
        ld (cx_macro_char),a
        ld a,(cx_pp_depth)
        cp 8
        jp nc,cx_macro_overflow
        ld e,a
        ld d,0
        ld hl,cx_pp_parent
        add hl,de
        ld a,(cx_pp_skip)
        ld (hl),a
        ld hl,cx_pp_truth
        add hl,de
        ld a,(cx_macro_char)
        ld (hl),a
        xor 1
        ld b,a
        ld a,(cx_pp_skip)
        or b
        ld (cx_pp_skip),a
        ld hl,cx_pp_else_seen
        add hl,de
        ld (hl),0
        ld a,(cx_pp_depth)
        inc a
        ld (cx_pp_depth),a
        call cx_directive_tail
        ret c
        jp cx_next_token
cx_pp_top:
        ld a,(cx_pp_depth)
        or a
        jp z,cx_bad_directive
        dec a
        ld e,a
        ld d,0
        or a
        ret
cx_pp_else:
        call cx_pp_top
        ret c
        ld hl,cx_pp_else_seen
        add hl,de
        ld a,(hl)
        or a
        jp nz,cx_bad_directive
        ld (hl),1
        ld hl,cx_pp_truth
        add hl,de
        ld b,(hl)
        ld hl,cx_pp_parent
        add hl,de
        ld a,(hl)
        or b
        ld (cx_pp_skip),a
        call cx_directive_tail
        ret c
        jp cx_next_token
cx_pp_endif:
        call cx_pp_top
        ret c
        ld a,e
        ld (cx_pp_depth),a
        ld hl,cx_pp_parent
        add hl,de
        ld a,(hl)
        ld (cx_pp_skip),a
        call cx_directive_tail
        ret c
        jp cx_next_token

cx_directive_tail:
        call cx_skip_line_space
        jr c,cx_directive_tail_eof
        cp 10
        jr z,cx_directive_tail_ok
        cp 13
        jp nz,cx_bad_directive
cx_directive_tail_ok:
        xor a
        ret
cx_directive_tail_eof:
        or a
        ret

cx_macro_exists:
        ld a,(cx_macro_count)
        or a
        ret z
        ld b,a
        ld hl,cx_macro_names
cx_macro_exists_loop:
        push hl
        call cx_word_equals
        pop hl
        jr z,cx_macro_exists_yes
        ld de,32
        add hl,de
        djnz cx_macro_exists_loop
        xor a
        ret
cx_macro_exists_yes:
        ld a,1
        ret

cx_store_char:
        ld (cx_char_save),a
        ld a,(cx_token_len)
        cp 120
        jr nc,cx_token_overflow
        inc a
        ld (cx_token_len),a
        ld hl,(cx_token_dst)
        ld a,(cx_char_save)
        ld (hl),a
        inc hl
        ld (cx_token_dst),hl
        xor a
        ret
cx_token_overflow:
        ld a,CX_ERR_TOKEN
        scf
        ret
cx_eof:
        xor a
        ld (cx_token_len),a
        ret

cx_char_const:
        call cx_char
        ret c
        cp 0x5C
        jp z,cx_char_escape
        cp 0
        jp z,cx_char_bad
        cp 0x27
        jp z,cx_char_bad
        push af
        ld a,0xFF
        ld (cx_token),a
        pop af
        ld hl,cx_token+1
        ld (hl),a
        ld hl,cx_token+2
        ld (hl),0
        ld a,2
        ld (cx_token_len),a
        call cx_char
        ret c
        cp 0x27
        jp nz,cx_char_bad
        xor a
        ret
cx_char_escape:
        call cx_char
        ret c
        cp 'n'
        jp z,cx_char_esc_n
        cp 't'
        jp z,cx_char_esc_t
        cp '0'
        jp z,cx_char_esc_0
        cp 0x5C
        jp z,cx_char_esc_bs
        cp 0x27
        jp z,cx_char_esc_sq
        cp '"'
        jp z,cx_char_esc_dq
        jp cx_char_bad
cx_char_esc_n:
        ld a,10
        jp cx_char_esc_done
cx_char_esc_t:
        ld a,9
        jp cx_char_esc_done
cx_char_esc_0:
        xor a
        jp cx_char_esc_done
cx_char_esc_bs:
        ld a,0x5C
        jp cx_char_esc_done
cx_char_esc_sq:
        ld a,0x27
        jp cx_char_esc_done
cx_char_esc_dq:
        ld a,'"'
cx_char_esc_done:
        push af
        ld a,0xFF
        ld (cx_token),a
        pop af
        ld hl,cx_token+1
        ld (hl),a
        ld hl,cx_token+2
        ld (hl),0
        ld a,2
        ld (cx_token_len),a
        call cx_char
        ret c
        cp 0x27
        jp nz,cx_char_bad
        xor a
        ret
cx_char_bad:
        ld a,CX_ERR_TOKEN
        scf
        ret
cx_string_const:
        ld a,0xFE
        ld (cx_token),a
        ld hl,cx_token+1
        ld (cx_token_dst),hl
        xor a
        ld (cx_token_len),a
cx_string_loop:
        call cx_char
        ret c
        cp '"'
        jp z,cx_string_end
        cp 0
        jp z,cx_string_bad
        cp 0x5C
        jp z,cx_string_escape
        call cx_store_char
        ret c
        jp cx_string_loop
cx_string_escape:
        call cx_char
        ret c
        cp 'n'
        jp z,cx_string_esc_n
        cp 't'
        jp z,cx_string_esc_t
        cp '0'
        jp z,cx_string_esc_0
        cp 0x5C
        jp z,cx_string_esc_bs
        cp 0x27
        jp z,cx_string_esc_sq
        cp '"'
        jp z,cx_string_esc_dq
        jp cx_string_bad
cx_string_esc_n:
        ld a,10
        jp cx_string_esc_store
cx_string_esc_t:
        ld a,9
        jp cx_string_esc_store
cx_string_esc_0:
        xor a
        jp cx_string_esc_store
cx_string_esc_bs:
        ld a,0x5C
        jp cx_string_esc_store
cx_string_esc_sq:
        ld a,0x27
        jp cx_string_esc_store
cx_string_esc_dq:
        ld a,'"'
cx_string_esc_store:
        call cx_store_char
        ret c
        jp cx_string_loop
cx_string_end:
        call cx_store_char
        ret c
        ld hl,(cx_token_dst)
        ld (hl),0
        ld a,(cx_token_len)
        inc a
        ld (cx_token_len),a
        xor a
        ret
cx_string_bad:
        ld a,CX_ERR_TOKEN
        scf
        ret

; Emit a path marker (7Eh, length, bytes) when the current source file
; changes, and a line marker (7Fh, lo, hi) when the physical line changes.
; Written before each token so C80 can report the source position of an error.
cx_emit_position:
        ld a,(cx_path_dirty)
        or a
        jr z,cx_ep_line
        xor a
        ld (cx_path_dirty),a
        ld a,0x7E
        call ns_write_byte
        ret c
        ld hl,cp_path
        ld b,0
cx_ep_count:
        ld a,(hl)
        or a
        jr z,cx_ep_count_done
        inc hl
        inc b
        jr cx_ep_count
cx_ep_count_done:
        ld a,b
        call ns_write_byte
        ret c
        ld hl,cp_path
cx_ep_path:
        ld a,(hl)
        or a
        jr z,cx_ep_line
        call ns_write_byte
        ret c
        inc hl
        jr cx_ep_path
cx_ep_line:
        ld hl,(cx_line)
        ld de,(cx_emit_line)
        or a
        sbc hl,de
        ret z
        ld hl,(cx_line)
        ld (cx_emit_line),hl
        ld a,0x7F
        call ns_write_byte
        ret c
        ld a,(cx_line)
        call ns_write_byte
        ret c
        ld a,(cx_line+1)
        jp ns_write_byte

cx_put_hex_byte:
        push af
        rrca
        rrca
        rrca
        rrca
        call cx_put_hex_nibble
        pop af
        and 15
cx_put_hex_nibble:
        and 15
        add a,'0'
        cp '9'+1
        jr c,cx_put_hex_out
        add a,7
cx_put_hex_out:
        ld e,a
        ld a,SYS_CONSOLE_PUTC
        rst 8
        ret

        include "/SRC/APP/COMPILER/IO.INC"
        include "/SRC/APP/COMPILER/C80PP.INC"
        include "/SRC/APP/COMPILER/ERRMSG.INC"

cx_te_token:    defm "bad token"
                defb 0
cx_te_eofcomment: defm "unterminated comment"
                defb 0

te_table:
        defb    0x70
        defw    te_args
        defb    0x74
        defw    te_syntax
        defb    0x75
        defw    cx_te_token
        defb    0x76
        defw    te_range
        defb    0x78
        defw    cx_te_eofcomment
        defb    0x20
        defw    te_notfound
        defb    0x22
        defw    te_io
        defb    0x27
        defw    te_toolarge
        defb    0x28
        defw    te_full
        defb    0x29
        defw    te_exists
        defb    0

cx_error_text:  defm "C80X error $"
                defb 0
cx_crlf:        defb 13,10,0

cx_define_word: defb 'd','e','f','i','n','e',0
cx_if_word: defm "if",0
cx_ifdef_word: defm "ifdef",0
cx_ifndef_word: defm "ifndef",0
cx_else_word: defm "else",0
cx_endif_word: defm "endif",0
ns_code_end:
ns_state                equ ns_code_end
ns_cwd                  equ ns_state
ns_input_open           equ ns_state+2
ns_output_open          equ ns_state+3
ns_input_ptr            equ ns_state+4
ns_input_left           equ ns_state+6
ns_output_count         equ ns_state+8
ns_input_path           equ ns_state+10
ns_output_path          equ ns_state+12
ns_error                equ ns_state+14
ns_crc                  equ ns_state+16
NS_STATE_BYTES          equ 18
ns_args                 equ ns_state+18
ns_input_buffer         equ ns_args+64
ns_output_buffer        equ ns_input_buffer+512
cx_state                equ ns_output_buffer+512
cx_push_valid           equ cx_state
cx_push_char            equ cx_state+1
cx_token_len            equ cx_state+2
cx_char_save            equ cx_state+3
cx_token_dst            equ cx_state+4
cx_token                equ cx_state+6
cx_macro_count          equ cx_state+127
cx_macro_index          equ cx_state+128
cx_macro_char           equ cx_state+129
cx_macro_length_temp    equ cx_state+130
cx_macro_value_ptr      equ cx_state+131
cx_macro_ptr            equ cx_state+133
cx_macro_lengths        equ cx_state+135
cx_macro_names          equ cx_state+139
cx_macro_values         equ cx_state+267
cx_pp_depth             equ cx_state+395
cx_pp_skip              equ cx_state+396
cx_pp_parent            equ cx_state+397
cx_pp_truth             equ cx_state+405
cx_pp_else_seen         equ cx_state+413
cp_state                equ cx_state+421
cx_line                 equ cp_end
cx_emit_line            equ cx_line+2
cx_path_dirty           equ cx_emit_line+2
CX_STATE_SIZE           equ (cx_path_dirty+1)-cx_state
ns_bss_end              equ cx_path_dirty+1
