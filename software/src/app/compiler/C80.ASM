; C80 parser/code generator. C80X writes the length-prefixed token input.
; Output is ZASM source for ASM.ZE; no C runtime or C compiler is used.
        include "/SRC/APP/COMPILER/C80ABI.INC"
        org APP_LOAD_BASE

C80_ERR_ARGS           equ 0x70
C80_ERR_IO             equ 0x22
C80_ERR_SYNTAX         equ 0x74
C80_ERR_TOKEN          equ 0x75
C80_ERR_RANGE          equ 0x76
C80_ERR_LINEBUF        equ 0x77
C80_ERR_EOF_COMMENT    equ 0x78
NS_ERR_SHORT_WRITE    equ 0x73
; stream_io.inc only needs this shared status. Keep the native ASM symbol
; table within budget by using C80's existing FS I/O error constant.
ERR_FS_IO             equ C80_ERR_IO

c80_entry:
        xor a
        ld hl,c80_state
        ld bc,C80_STATE_SIZE
c80_clear_state:
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr z,c80_state_cleared
        xor a
        jr c80_clear_state
c80_state_cleared:
        ld hl,1
        ld (c80_line),hl
        ld a,SYS_FS_GET_CWD
        rst 0x08
        jp c,c80_fail
        ld (ns_cwd),hl
        ld hl,ns_args
        ld bc,64
        ld a,SYS_APP_GET_ARGS
        rst 0x08
        jp c,c80_fail
        call c80_parse_args
        jp c,c80_fail
        call ns_create_output
        jp c,c80_fail
        call ns_open_input
        jp c,c80_fail

        call c80_next_token
        jp c,c80_fail
        jp c80_top_level

c80_top_level:
        ld hl,c80_const_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_top_static
        ld a,(c80_decl_flags)
        or 0x80
        ld (c80_decl_flags),a
        call c80_next_token
        jp c,c80_fail
        jr c80_top_level
c80_top_static:
        ld hl,c80_static_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_top_extern
        ld a,(c80_decl_flags)
        or 0x40
        ld (c80_decl_flags),a
        call c80_next_token
        jp c,c80_fail
        jr c80_top_level
c80_top_extern:
        ld hl,c80_extern_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_top_type
        ld a,(c80_decl_flags)
        or 0x20
        ld (c80_decl_flags),a
        call c80_next_token
        jp c,c80_fail
c80_top_type:
        ld hl,ct_struct_word
        ld (c80_expected),hl
        call c80_token_equals
        jp z,ct_top_struct
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_int
        ld hl,c80_double_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_double
        ld hl,c80_long_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_long
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_short
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_char
        ld hl,c80_float_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_float
        ld hl,c80_unsigned
        ld (c80_expected),hl
        call c80_token_equals
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_uchar
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_uint
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_top_uint
        jp c80_syntax
c80_top_int:
        xor a
        ld (c80_return_type),a
        jr c80_top_name
c80_top_double:
        ld a,5
        ld (c80_return_type),a
        jr c80_top_name
c80_top_long:
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_int
        call c80_expect
        jp c,c80_fail
        ld a,3
        ld (c80_return_type),a
        jr c80_top_name
c80_top_short:
        ld a,0
        ld (c80_return_type),a
        jr c80_top_name
c80_top_char:
        ld a,2
        ld (c80_return_type),a
        jr c80_top_name
c80_top_float:
        ld a,5
        ld (c80_return_type),a
        jr c80_top_name
c80_top_uchar:
        ld a,6
        ld (c80_return_type),a
        jr c80_top_name
c80_top_uint:
        ld a,1
        ld (c80_return_type),a
c80_top_name:
        ld a,(c80_return_type)
        ld (c80_unsigned_mode),a
        call ct_declarator
        jp c,c80_fail
        ld hl,c80_function_name
        ld de,c80_token
c80_save_function_name:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,c80_save_function_name
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '('
        jp z,c80_function_start
        ld a,(c80_token)
        ld (c80_global_delim),a
        ld hl,c80_function_name
        ld de,c80_token
c80_restore_global_identifier:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,c80_restore_global_identifier
        call c80_emit_global
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        jp c80_top_level

c80_function_start:
        ld a,(c80_decl_flags)
        and 0x60
        ld (c80_fn_storage),a
        ld a,(ct_decl+1)
        or a
        jr z,ct_function_return_ready
        xor a
        ld (c80_return_type),a
ct_function_return_ready:
        call ce_register_function
        jp c,c80_fail
        ld a,(c80_function_index)
        inc a
        ld (c80_function_index),a
        call c80_emit_function_frame
        jp c,c80_fail
        xor a
        ld (c80_decl_flags),a
        ld (c80_param_mask),a
        ld (c80_var_count),a
        ld (c80_param_count),a
        ld (c80_current_scope),a
        inc a
        ld (c80_param_decl),a
        ld (c80_scope_depth),a
        ld a,(c80_return_type)
        ld (c80_function_type),a
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_void
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_function_void_arg
        ld a,(c80_token)
        cp ')'
        jp nz,c80_function_param_type
        jp c80_function_args_done
c80_function_void_arg:
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        jp c80_function_args_done
c80_function_param_type:
        ld hl,c80_double_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,cg_param_float
        ld hl,c80_float_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,cg_param_other
cg_param_float:
        ld a,5
        jp c80_param_type_ready
cg_param_other:
        ld hl,ct_struct_word
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,ct_param_nonstruct
        call c80_next_token
        jp c,c80_fail
        call ct_lookup_tag
        jp c,c80_syntax
        ld a,7
        jp c80_param_type_ready
ct_param_nonstruct:
        ld a,(c80_token)
        cp 'i'
        jr z,c80_param_int
        cp 's'
        jr z,c80_param_short
        cp 'c'
        jr z,c80_param_char
        cp 'u'
        jp nz,c80_function_param_bad
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_param_uchar
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_param_uint
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_function_param_bad
c80_param_uint:
        ld a,1
        jr c80_param_type_ready
c80_param_uchar:
        ld a,6
        jr c80_param_type_ready
c80_param_int:
        ld hl,c80_int
        call c80_expect
        jp c,c80_fail
        xor a
        jr c80_param_type_ready
c80_param_short:
        ld hl,c80_short_kw
        call c80_expect
        jp c,c80_fail
        xor a
        jr c80_param_type_ready
c80_param_char:
        ld hl,c80_char_kw
        call c80_expect
        jp c,c80_fail
        ld a,2
c80_param_type_ready:
        ld (c80_unsigned_mode),a
        call ct_declarator
        jp c,c80_fail
        call ct_check_parameter
        jp c,c80_fail
        call cg_param_register
        jp c,c80_fail
        ld a,(c80_token_len)
        or a
        jr z,c80_param_delimiter
        call c80_declare_local
        jp c,c80_fail
        call c80_emit_local_bss
        jp c,c80_fail
        call c80_set_local_initialized
c80_param_delimiter:
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ','
        jr z,c80_param_next
        cp ')'
        jp nz,c80_syntax
        jr c80_function_args_done
c80_param_next:
        call c80_next_token
        jp c,c80_fail
        jp c80_function_param_type
c80_function_param_bad:
        jp c80_syntax
c80_function_args_done:
        call c80_function_is_main
        jr nz,c80_function_args_allowed
        ld a,(c80_param_count)
        or a
        jp nz,c80_syntax
c80_function_args_allowed:
        call ce_signature
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp z,c80_function_prototype_done
        cp '{'
        jp nz,c80_syntax
        ld a,(c80_param_decl)
        cp 1
        jp nz,c80_syntax
        xor a
        ld (c80_param_decl),a
        call ce_define_function
        jp c,c80_fail
        ld a,1
        ld (c80_body_seen),a
        ld hl,c80_header
        call c80_puts
        jp c,c80_fail
        call c80_emit_function_label
        jp c,c80_fail
        call c80_emit_save_frame
        jp c,c80_fail
        ld hl,c80_code_section
        call c80_puts
        jp c,c80_fail
        call c80_emit_param_prologue
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        jp c80_body_next
c80_function_prototype_done:
        xor a
        ld (c80_param_decl),a
        ld (c80_decl_flags),a
        ld a,(c80_function_index)
        dec a
        ld (c80_function_index),a
        call c80_next_token
        jp c,c80_fail
        jp c80_top_level
c80_body_next:
        ld a,(c80_token)
        cp '}'
        jp z,c80_close_scope
        ld hl,c80_case_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_switch_case
        ld hl,c80_default_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_switch_default
        ld a,(c80_token)
        cp '{'
        jr nz,c80_body_statement
        jp z,c80_enter_block
c80_body_statement:
        ld hl,c80_return
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_return
        ld hl,c80_if_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_body_while
        call c80_parse_if
        jp c,c80_fail
        jp c80_body_next
c80_body_while:
        ld hl,c80_while_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_body_for
        call c80_parse_while
        jp c,c80_fail
        jp c80_body_next
c80_body_for:
        ld hl,c80_for_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_body_break
        call c80_parse_for
        jp c,c80_fail
        jp c80_body_next
c80_body_break:
        ld hl,c80_switch_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_switch
        ld hl,c80_break_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_break
        ld hl,c80_continue_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_continue
c80_body_qualifier:
        ld hl,ct_struct_word
        ld (c80_expected),hl
        call c80_token_equals
        jp z,ct_local_struct
        ld hl,c80_const_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_local_const_qualifier
        ld hl,c80_static_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_local_static_qualifier
        ld hl,c80_extern_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_syntax
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_local_signed
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_local_signed
        ld hl,c80_unsigned
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_try_char
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_int
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_unsigned_word
        ld hl,c80_short_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_unsigned_word
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp nz,c80_syntax
        ld a,6
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_unsigned_word:
        ld a,1
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_try_char:
        ld hl,c80_char_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_try_long
        ld a,2
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_try_long:
        ld hl,c80_long_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_try_double
        call c80_next_token
        jp c,c80_fail
        ld hl,c80_int
        call c80_expect
        jp c,c80_fail
        ld a,3
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_try_double:
        ld hl,c80_double_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_try_float
        ld a,5
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_try_float:
        ld hl,c80_float_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp nz,c80_assign_local
        ld a,5
        ld (c80_unsigned_mode),a
        jp c80_local_declaration
c80_local_const_qualifier:
        ld a,(c80_decl_flags)
        or 0x80
        ld (c80_decl_flags),a
        call c80_next_token
        jp c,c80_fail
        jp c80_body_qualifier
c80_local_static_qualifier:
        ld a,(c80_decl_flags)
        or 0x40
        ld (c80_decl_flags),a
        call c80_next_token
        jp c,c80_fail
        jp c80_body_qualifier
c80_local_signed:
        xor a
        ld (c80_unsigned_mode),a
        jp c80_local_declaration

c80_local_declaration:
        call ct_declarator
        jp c,c80_fail
        call c80_declare_local
        jp c,c80_fail
        call c80_emit_local_bss
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jr nz,c80_local_initializer
        call c80_local_flag_ptr
        ld a,(hl)
        and 0x80
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_branch_mode)
        cp 2
        jp z,c80_body_next
        cp 3
        jp z,c80_body_next
        or a
        ret nz
        jp c80_body_next
c80_local_initializer:
        cp '='
        jp nz,c80_syntax
        call c80_save_local_target
        call c80_emit_static_guard
        jp c,c80_fail
        call ct_initializer_type
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_emit_expression
        jp c,c80_fail
        call ce_decl_check_init
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_restore_local_target
        call c80_emit_store_local
        jp c,c80_fail
        call c80_emit_static_guard_end
        jp c,c80_fail
        ld a,1
        call c80_set_local_initialized
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_branch_mode)
        cp 1
        jp z,c80_branch_return
        jp c80_body_next

c80_parse_if:
        ld a,(c80_if_depth)
        cp 8
        jp nc,c80_token_long
        ld e,a
        ld d,0
        ld hl,c80_if_parent
        add hl,de
        ld a,(c80_branch_mode)
        ld (hl),a
        ld a,(c80_if_depth)
        ld e,a
        ld d,0
        ld hl,c80_if_ids
        add hl,de
        ld a,(c80_if_counter)
        cp 100
        jp nc,c80_token_long
        ld (hl),a
        inc a
        ld (c80_if_counter),a
        ld a,(c80_if_depth)
        inc a
        ld (c80_if_depth),a
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,')'
        ld (c80_condition_delim),a
        call c80_parse_condition
        jp c,c80_fail
        call c80_emit_if_test
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_parse_branch
        jp c,c80_fail
        ld a,(c80_token)
        cp 'e'
        jr nz,c80_if_no_else
        ld hl,c80_else_kw
        ld (c80_expected),hl
        call c80_token_equals
        jr nz,c80_if_no_else
        call c80_emit_if_jump_end
        jp c,c80_fail
        call c80_emit_if_else_label
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_parse_branch
        jp c,c80_fail
        call c80_emit_if_end_label
        jp c,c80_fail
        jr c80_if_restore_mode
c80_if_no_else:
        call c80_emit_if_else_label
        jp c,c80_fail
c80_if_restore_mode:
        ld a,(c80_if_depth)
        dec a
        ld (c80_if_depth),a
        ld e,a
        ld d,0
        ld hl,c80_if_parent
        add hl,de
        ld a,(hl)
        ld (c80_branch_mode),a
        cp 2
        jp z,c80_branch_return
        or a
        ret nz
        jp c80_body_next

c80_parse_branch:
        ld a,(c80_branch_depth)
        cp 8
        jp nc,c80_token_long
        ld e,a
        ld d,0
        ld hl,c80_branch_parents
        add hl,de
        ld a,(c80_branch_mode)
        ld (hl),a
        ld a,(c80_branch_depth)
        ld e,a
        ld d,0
        ld hl,c80_branch_scope_base
        add hl,de
        ld a,(c80_scope_depth)
        ld (hl),a
        ld a,(c80_branch_depth)
        inc a
        ld (c80_branch_depth),a
        ld a,2
        ld (c80_branch_mode),a
        ld hl,c80_return
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_return
        ld hl,c80_if_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_if
        ld hl,c80_while_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_while
        ld hl,c80_for_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_for
        ld hl,c80_switch_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_switch
        ld hl,c80_break_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_break
        ld hl,c80_continue_kw
        ld (c80_expected),hl
        call c80_token_equals
        jp z,c80_parse_continue
        ld a,(c80_token)
        cp '{'
        jr nz,c80_branch_simple
        jp c80_enter_block
c80_branch_simple:
        jp c80_assign_local

c80_enter_block:
        ld a,(c80_branch_mode)
        cp 2
        jr nz,c80_enter_block_scope
        ld a,3
        ld (c80_branch_mode),a
c80_enter_block_scope:
        ld a,(c80_scope_depth)
        cp 8
        jp nc,c80_token_long
        inc a
        ld (c80_scope_depth),a
        add a,a
        ld e,a
        ld d,0
        ld hl,cf_scope_used
        add hl,de
        ld de,(cf_used)
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,(c80_token)
        cp '{'
        jr nz,c80_enter_block_after_open
        call c80_next_token
        jp c,c80_fail
c80_enter_block_after_open:
        jp c80_body_next

c80_close_scope:
        ld a,(c80_scope_depth)
        or a
        jp z,c80_syntax
        ld (c80_scope_temp),a
        ld a,(c80_var_count)
        ld b,a
        ld c,0
        ld hl,c80_var_scopes
        ld a,b
        or a
        jr z,c80_hide_scope_done
c80_hide_scope_loop:
        ld a,(hl)
        ld d,a
        ld a,(c80_scope_temp)
        cp d
        jr nz,c80_hide_scope_next
        ld a,c
        ld (c80_current_index),a
        push hl
        call c80_local_flag_ptr
        ld a,(hl)
        or 0x10
        ld (hl),a
        pop hl
c80_hide_scope_next:
        inc hl
        inc c
        djnz c80_hide_scope_loop
c80_hide_scope_done:
        ld a,(c80_scope_depth)
        cp 1
        jr z,cf_close_function_scope
        add a,a
        ld e,a
        ld d,0
        ld hl,cf_scope_used
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (cf_used),de
cf_close_function_scope:
        ld a,(c80_scope_depth)
        dec a
        ld (c80_scope_depth),a
        call c80_next_token
        jr nc,c80_close_have_token
        or a
        jp nz,c80_fail
        ld a,(c80_scope_depth)
        or a
        jp nz,c80_syntax
        ld hl,c80_ld_zero
        call c80_puts
        jp c,c80_fail
        ld hl,c80_ld_de_zero
        call c80_puts
        jp c,c80_fail
        call c80_emit_return_epilogue
        jp c,c80_fail
        call c80_emit_restore_routine
        jp c,c80_fail
        jp c80_compile_finish
c80_close_have_token:
        ld a,(c80_switch_active)
        or a
        jr z,c80_close_not_switch
        ld a,(c80_scope_temp)
        ld b,a
        ld a,(c80_switch_scope)
        cp b
        jp z,c80_finish_switch
c80_close_not_switch:
        ld a,(c80_branch_mode)
        cp 2
        jr nz,c80_close_check_compound
        jp c80_branch_return
c80_close_check_compound:
        cp 3
        jr nz,c80_close_check_normal
        ld a,(c80_branch_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_branch_scope_base
        add hl,de
        ld a,(hl)
        inc a
        ld b,a
        ld a,(c80_scope_temp)
        cp b
        jp z,c80_branch_return
        jp c80_body_next
c80_close_check_normal:
        or a
        ret nz
        ld a,(c80_scope_depth)
        or a
        jr nz,c80_close_nested_scope
        ld hl,c80_ld_zero
        call c80_puts
        jp c,c80_fail
        call c80_emit_return_epilogue
        jp c,c80_fail
        call c80_emit_restore_routine
        jp c,c80_fail
        jp c80_top_level
c80_close_nested_scope:
        ld a,(c80_switch_active)
        or a
        jr z,c80_close_nested_body
        ld a,(c80_scope_temp)
        ld b,a
        ld a,(c80_switch_scope)
        cp b
        jp z,c80_finish_switch
c80_close_nested_body:
        jp c80_body_next

c80_compile_finish:
        ld a,(c80_body_seen)
        or a
        jp z,c80_syntax
        call ce_emit_imports
        jp c,c80_fail
        ld hl,c80_runtime_mul
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_div
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_band
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_bor
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_bxor
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_bnot
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_lnot
        call c80_puts
        jp c,c80_fail
        ld hl,c80_cmp_runtime
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_shl
        call c80_puts
        jp c,c80_fail
        ld hl,c80_runtime_shr
        call c80_puts
        jp c,c80_fail
        ld hl,ce_runtime_indirect
        call c80_puts
        jp c,c80_fail
        call cg_runtime
        jp c,c80_fail
        call ns_close_input
        jp c,c80_fail
        call ns_finish_output
        jp c,c80_fail
        ld hl,c80_ok
        ld a,SYS_CONSOLE_PUTS
        rst 0x08
        ld e,0
        jp c80_exit

c80_parse_while:
        ld a,(c80_loop_depth)
        cp 8
        jp nc,c80_token_long
        ld e,a
        ld d,0
        ld hl,c80_loop_parent
        add hl,de
        ld a,(c80_branch_mode)
        ld (hl),a
        ld a,(c80_loop_depth)
        ld e,a
        ld d,0
        ld hl,c80_loop_ids
        add hl,de
        ld a,(c80_loop_counter)
        cp 100
        jp nc,c80_token_long
        ld (hl),a
        inc a
        ld (c80_loop_counter),a
        ld a,(c80_loop_depth)
        inc a
        ld (c80_loop_depth),a
        call c80_loop_type_ptr
        xor a
        ld (hl),a
        call c80_emit_loop_test_label
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,')'
        ld (c80_condition_delim),a
        call c80_parse_condition
        jp c,c80_fail
        call c80_loop_mode_ptr
        ld a,(c80_if_invert)
        ld (hl),a
        call c80_emit_loop_false_jump
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_parse_branch
        jp c,c80_fail
        call c80_emit_loop_jump
        jp c,c80_fail
        call c80_emit_loop_end_label
        jp c,c80_fail
        jp c80_loop_restore

c80_parse_for:
        ld a,(c80_loop_depth)
        cp 8
        jp nc,c80_token_long
        ld e,a
        ld d,0
        ld hl,c80_loop_parent
        add hl,de
        ld a,(c80_branch_mode)
        ld (hl),a
        ld a,(c80_loop_depth)
        ld e,a
        ld d,0
        ld hl,c80_loop_ids
        add hl,de
        ld a,(c80_loop_counter)
        cp 100
        jp nc,c80_token_long
        ld (hl),a
        inc a
        ld (c80_loop_counter),a
        ld a,(c80_loop_depth)
        inc a
        ld (c80_loop_depth),a
        call c80_loop_type_ptr
        ld a,1
        ld (hl),a
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jr z,c80_for_init_done
        ld a,';'
        ld (c80_for_delim),a
        call c80_parse_for_assignment
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
c80_for_init_done:
        call c80_emit_loop_test_label
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jr nz,c80_for_condition
        ld hl,c80_for_true
        call c80_puts
        jp c,c80_fail
        xor a
        ld (c80_if_invert),a
        jr c80_for_condition_done
c80_for_condition:
        ld a,';'
        ld (c80_condition_delim),a
        call c80_parse_condition
        jp c,c80_fail
c80_for_condition_done:
        call c80_loop_mode_ptr
        ld a,(c80_if_invert)
        ld (hl),a
        call c80_emit_loop_false_jump
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_emit_loop_body_jump
        jp c,c80_fail
        call c80_emit_loop_increment_label
        jp c,c80_fail
        ld a,(c80_token)
        cp ')'
        jr z,c80_for_increment_done
        ld a,')'
        ld (c80_for_delim),a
        call c80_parse_for_assignment
        jp c,c80_fail
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
c80_for_increment_done:
        call c80_emit_loop_test_jump
        jp c,c80_fail
        call c80_emit_loop_body_label
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        call c80_parse_branch
        jp c,c80_fail
        call c80_emit_loop_increment_jump
        jp c,c80_fail
        call c80_emit_loop_end_label
        jp c,c80_fail
        jp c80_loop_restore

c80_parse_for_assignment:
        call c80_find_local
        ret c
        call c80_check_local_writable
        ret c
        call c80_save_local_target
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '='
        jp nz,c80_syntax
        call c80_next_token
        ret c
        call c80_emit_expression
        ret c
        ld a,(c80_token)
        ld b,a
        ld a,(c80_for_delim)
        cp b
        jp nz,c80_syntax
        call c80_restore_local_target
        jp c80_emit_store_local

c80_parse_switch:
        ld a,(c80_switch_active)
        or a
        jp nz,c80_syntax
        ld a,(c80_switch_counter)
        cp 10
        jp nc,c80_token_long
        ld (c80_switch_id),a
        inc a
        ld (c80_switch_counter),a
        xor a
        ld (c80_switch_case_count),a
        ld (c80_switch_has_default),a
        ld a,(c80_loop_depth)
        ld (c80_switch_loop_base),a
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '('
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        xor a
        ld (c80_unsigned_mode),a
        call c80_emit_expression
        jp c,c80_fail
        ld a,(c80_var_count)
        ld (c80_switch_depth),a
        cp 64
        jp nc,c80_range_error
        ld b,a
        ld hl,c80_var_names
        or a
        jr z,c80_selector_slot_ready
c80_selector_slot_seek:
        ld de,33
        add hl,de
        djnz c80_selector_slot_seek
c80_selector_slot_ready:
        ld (hl),0
        ld a,(c80_switch_depth)
        inc a
        ld (c80_var_count),a
        ld a,(c80_switch_depth)
        ld (c80_current_index),a
        ld hl,2
        call cf_allocate_size
        jp c,c80_fail
        ld a,(c80_token)
        cp ')'
        jp nz,c80_syntax
        call c80_emit_switch_store
        jp c,c80_fail
        call c80_emit_switch_dispatch_jump
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp '{'
        jp nz,c80_syntax
        ld a,(c80_scope_depth)
        inc a
        ld (c80_switch_scope),a
        ld a,1
        ld (c80_switch_active),a
        jp c80_enter_block

c80_switch_case:
        ld a,(c80_switch_active)
        or a
        jp z,c80_syntax
        ld a,(c80_switch_case_count)
        cp 8
        jp nc,c80_token_long
        ld (c80_switch_case_index),a
        call c80_next_token
        jp c,c80_fail
        call c80_parse_case_value
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ':'
        jp nz,c80_syntax
        call c80_store_switch_case_value
        jp c,c80_fail
        ld hl,c80_switch_case_label_prefix
        call c80_puts
        jp c,c80_fail
        call c80_emit_switch_id
        jp c,c80_fail
        ld hl,c80_switch_case_label_mid
        call c80_puts
        jp c,c80_fail
        ld a,(c80_switch_case_index)
        call c80_emit_decimal_digit
        jp c,c80_fail
        ld hl,c80_switch_label_end
        call c80_puts
        jp c,c80_fail
        ld a,(c80_switch_case_count)
        inc a
        ld (c80_switch_case_count),a
        call c80_next_token
        jp c,c80_fail
        jp c80_body_next

c80_switch_default:
        ld a,(c80_switch_active)
        or a
        jp z,c80_syntax
        ld a,(c80_switch_has_default)
        or a
        jp nz,c80_syntax
        ld a,1
        ld (c80_switch_has_default),a
        ld hl,c80_switch_default_label_prefix
        call c80_puts
        jp c,c80_fail
        call c80_emit_switch_id
        jp c,c80_fail
        ld hl,c80_switch_default_label_suffix
        call c80_puts
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ':'
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        jp c80_body_next

c80_parse_case_value:
        xor a
        ld (c80_case_negative),a
        ld a,(c80_token)
        cp '-'
        jr nz,c80_case_sign_ready
        ld a,1
        ld (c80_case_negative),a
        call c80_next_token
        ret c
c80_case_sign_ready:
        call c80_parse_word
        ret c
        ld a,(c80_case_negative)
        or a
        ret z
        ld hl,0
        ld de,(c80_value)
        sbc hl,de
        ld (c80_value),hl
        xor a
        ret

c80_parse_word:
        call c80_hex_start
        jr nz,c80_word_decimal
        call c80_parse_hex
        ret c
        ld a,d
        or e
        jp nz,c80_range_error
        ret
c80_word_decimal:
        ld a,(c80_token_len)
        or a
        jp z,c80_syntax
        ld hl,0
        ld (c80_value),hl
        ld hl,c80_token
c80_case_digit_loop:
        ld a,(hl)
        or a
        ret z
        cp '0'
        jp c,c80_syntax
        cp '9'+1
        jp nc,c80_syntax
        sub '0'
        ld (c80_digit),a
        push hl
        ld hl,(c80_value)
        ld de,6553
        or a
        sbc hl,de
        jr c,c80_case_multiply
        jr nz,c80_case_range_pop
        ld a,(c80_digit)
        cp 6
        jr nc,c80_case_range_pop
c80_case_multiply:
        ld hl,(c80_value)
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        jr c,c80_case_range_pop
        ld a,(c80_digit)
        ld e,a
        ld d,0
        add hl,de
        jr c,c80_case_range_pop
        ld (c80_value),hl
        pop hl
        inc hl
        jr c80_case_digit_loop
c80_case_range_pop:
        pop hl
        jp c80_range_error

c80_store_switch_case_value:
        ld a,(c80_switch_case_count)
        or a
        jr z,c80_switch_case_unique
        ld b,a
        ld hl,c80_switch_case_values
        ld de,(c80_value)
c80_check_case_duplicate:
        ld a,(hl)
        inc hl
        cp e
        jr nz,c80_check_case_next
        ld a,(hl)
        cp d
        jp z,c80_syntax
c80_check_case_next:
        inc hl
        djnz c80_check_case_duplicate
c80_switch_case_unique:
        ld a,(c80_switch_case_index)
        add a,a
        ld e,a
        ld d,0
        ld hl,c80_switch_case_values
        add hl,de
        ld de,(c80_value)
        ld (hl),e
        inc hl
        ld (hl),d
        xor a
        ret

c80_emit_switch_id:
        ld a,(c80_switch_id)
        jp c80_emit_decimal_digit

c80_emit_switch_store:
        ld hl,cf_store_save
        call c80_puts
        ret c
        ld a,(c80_current_index)
        push af
        ld a,(c80_switch_depth)
        ld (c80_current_index),a
        call cf_address
        pop bc
        ld a,b
        ld (c80_current_index),a
        ret c
        ld hl,cf_store_word_text
        jp c80_puts

c80_emit_switch_dispatch_jump:
        ld hl,c80_switch_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_dispatch_suffix
        jp c80_puts

c80_finish_switch:
        ld hl,c80_switch_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_end_jump_suffix
        call c80_puts
        ret c
        ld hl,c80_switch_dispatch_label_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_dispatch_label_suffix
        call c80_puts
        ret c
        xor a
        ld (c80_switch_case_index),a
c80_switch_dispatch_loop:
        ld a,(c80_switch_case_index)
        ld b,a
        ld a,(c80_switch_case_count)
        cp b
        jr z,c80_switch_dispatch_default
        call c80_emit_switch_load
        ret c
        ld hl,c80_switch_case_value_prefix
        call c80_puts
        ret c
        ld a,(c80_switch_case_index)
        add a,a
        ld e,a
        ld d,0
        ld hl,c80_switch_case_values
        add hl,de
        ld a,(hl)
        ld (c80_switch_temp_value),a
        inc hl
        ld a,(hl)
        ld (c80_switch_temp_value+1),a
        ld a,(c80_switch_temp_value+1)
        call c80_emit_hex_byte
        ret c
        ld a,(c80_switch_temp_value)
        call c80_emit_hex_byte
        ret c
        ld hl,c80_switch_subtract
        call c80_puts
        ret c
        ld hl,c80_switch_case_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_case_label_mid
        call c80_puts
        ret c
        ld a,(c80_switch_case_index)
        call c80_emit_decimal_digit
        ret c
        ld a,10
        call ns_write_byte
        ret c
        ld a,(c80_switch_case_index)
        inc a
        ld (c80_switch_case_index),a
        jp c80_switch_dispatch_loop
c80_switch_dispatch_default:
        ld a,(c80_switch_has_default)
        or a
        jr z,c80_switch_no_default
        ld hl,c80_switch_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_default_jump_suffix
        call c80_puts
        ret c
c80_switch_no_default:
        ld hl,c80_switch_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_end_jump_suffix
        call c80_puts
        ret c
        ld hl,c80_switch_end_label_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_end_label_suffix
        call c80_puts
        ret c
        ld a,0
        ld (c80_switch_active),a
        ld a,(c80_branch_mode)
        cp 2
        jp z,c80_branch_return
        cp 3
        jr nz,c80_switch_resume_body
        ld a,(c80_branch_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_branch_scope_base
        add hl,de
        ld a,(c80_scope_depth)
        cp (hl)
        jp z,c80_branch_return
c80_switch_resume_body:
        jp c80_body_next

c80_emit_switch_load:
        ld a,(c80_current_index)
        push af
        ld a,(c80_switch_depth)
        ld (c80_current_index),a
        call cf_address
        pop bc
        ld a,b
        ld (c80_current_index),a
        ret c
        ld hl,ct_load_word_text
        jp c80_puts

c80_parse_break:
        ld a,(c80_switch_active)
        or a
        jr z,c80_break_loop
        ld a,(c80_loop_depth)
        ld b,a
        ld a,(c80_switch_loop_base)
        cp b
        jr z,c80_switch_break
c80_break_loop:
        ld a,(c80_loop_depth)
        or a
        jp z,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_emit_loop_break_jump
        ret c
        call c80_next_token
        ret c
        jp c80_branch_done
c80_switch_break:
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        ld hl,c80_switch_jump_prefix
        call c80_puts
        ret c
        call c80_emit_switch_id
        ret c
        ld hl,c80_switch_end_jump_suffix
        call c80_puts
        ret c
        call c80_next_token
        ret c
        jp c80_branch_done

c80_parse_continue:
        ld a,(c80_loop_depth)
        or a
        jp z,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        call c80_emit_loop_jump
        ret c
        call c80_next_token
        ret c
c80_branch_done:
        ld a,(c80_branch_mode)
        cp 1
        jp z,c80_branch_return
        cp 2
        jp z,c80_branch_return
        jp c80_body_next

c80_branch_return:
        ld a,(c80_branch_depth)
        dec a
        ld (c80_branch_depth),a
        ld e,a
        ld d,0
        ld hl,c80_branch_parents
        add hl,de
        ld a,(hl)
        ld (c80_branch_mode),a
        xor a
        ret

c80_loop_restore:
        ld a,(c80_loop_depth)
        dec a
        ld (c80_loop_depth),a
        ld e,a
        ld d,0
        ld hl,c80_loop_parent
        add hl,de
        ld a,(hl)
        ld (c80_branch_mode),a
        or a
        ret nz
        jp c80_body_next

c80_parse_condition:
        xor a
        ld (c80_unsigned_mode),a
        ld (c80_if_invert),a
        call c80_emit_expression
        ret c
        call cg_truth
        ret c
        ld a,(c80_token)
        ld b,a
        ld a,(c80_condition_delim)
        cp b
        jp nz,c80_syntax
        xor a
        ret

c80_emit_comparison_boolean:
        ld (c80_compare_kind),a
        call c80_new_condition_id
        ld hl,c80_bool_zero
        call c80_puts
        ret c
        ld a,(c80_compare_kind)
        cp 1
        jr z,c80_bool_eq
        cp 2
        jr z,c80_bool_ne
        cp 3
        jr z,c80_bool_lt
        cp 4
        jr z,c80_bool_le
        cp 5
        jr z,c80_bool_gt
        cp 6
        jr z,c80_bool_ge
        ld hl,c80_bool_jp_nz
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        jr c80_bool_finish
c80_bool_eq:
        ld hl,c80_bool_jp_z
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        jr c80_bool_finish
c80_bool_ne:
        ld hl,c80_bool_jp_nz
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        jr c80_bool_finish
c80_bool_lt:
        ld hl,c80_bool_jp_c
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        jr c80_bool_finish
c80_bool_ge:
        ld hl,c80_bool_jp_nc
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        jr c80_bool_finish
c80_bool_le:
        ld hl,c80_bool_jp_c
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
        ld hl,c80_bool_jp_z
        call c80_puts
        ret c
        call c80_emit_condition_true_target
        ret c
c80_bool_finish:
        ld hl,c80_bool_jp
        call c80_puts
        ret c
        call c80_emit_condition_end_target
        ret c
        call c80_emit_condition_true_label
        ret c
        ld hl,c80_bool_inc
        call c80_puts
        ret c
        call c80_emit_condition_end_label
        ret
c80_bool_gt:
        ld hl,c80_bool_jp_c
        call c80_puts
        ret c
        call c80_emit_condition_end_target
        ret c
        ld hl,c80_bool_jp_z
        call c80_puts
        ret c
        call c80_emit_condition_end_target
        ret c
        ld hl,c80_bool_inc
        call c80_puts
        ret c
        call c80_emit_condition_end_label
        ret
c80_new_condition_id:
        ld hl,(c80_cond_counter)
        ld (c80_cond_id),hl
        inc hl
        ld (c80_cond_counter),hl
        ret
c80_emit_condition_id:
        ld hl,c80_bool_label_prefix
        call c80_puts
        ret c
        ld a,(c80_cond_id+1)
        call c80_emit_hex_byte
        ret c
        ld a,(c80_cond_id)
        jp c80_emit_hex_byte
c80_emit_condition_true_target:
        call c80_emit_condition_id
        ret c
        ld hl,c80_cond_true_suffix
        call c80_puts
        ret c
        ld a,10
        jp ns_write_byte
c80_emit_condition_end_target:
        call c80_emit_condition_id
        ret c
        ld hl,c80_cond_end_suffix
        call c80_puts
        ret c
        ld a,10
        jp ns_write_byte
c80_emit_condition_true_label:
        call c80_emit_condition_id
        ret c
        ld hl,c80_cond_true_label_suffix
        jp c80_puts
c80_emit_condition_end_label:
        call c80_emit_condition_id
        ret c
        ld hl,c80_bool_label_suffix
        jp c80_puts

c80_emit_loop_id:
        ld a,(c80_loop_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_loop_ids
        add hl,de
        ld a,(hl)
        jp c80_emit_decimal_digit
c80_emit_loop_test_label:
        ld hl,c80_loop_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_test_suffix
        jp c80_puts
c80_emit_loop_end_label:
        ld hl,c80_loop_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_end_label_suffix
        jp c80_puts
c80_emit_loop_false_jump:
        call c80_loop_mode_ptr
        ld a,(hl)
        or a
        ld hl,c80_loop_false_z
        jr z,c80_loop_false_emit
        ld hl,c80_loop_false_nz
c80_loop_false_emit:
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_end_suffix
        jp c80_puts
c80_loop_mode_ptr:
        ld a,(c80_loop_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_loop_inverts
        add hl,de
        ret
c80_loop_type_ptr:
        ld a,(c80_loop_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_loop_types
        add hl,de
        ret
c80_emit_loop_jump:
        call c80_loop_type_ptr
        ld a,(hl)
        or a
        jr nz,c80_emit_loop_jump_increment
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_test_jump_suffix
        jp c80_puts
c80_emit_loop_jump_increment:
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_increment_jump_suffix
        jp c80_puts
c80_emit_loop_test_jump:
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_test_jump_suffix
        jp c80_puts
c80_emit_loop_body_jump:
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_body_jump_suffix
        jp c80_puts
c80_emit_loop_increment_label:
        ld hl,c80_loop_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_increment_label_suffix
        jp c80_puts
c80_emit_loop_body_label:
        ld hl,c80_loop_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_body_label_suffix
        jp c80_puts
c80_emit_loop_increment_jump:
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_increment_jump_suffix
        jp c80_puts
c80_emit_loop_break_jump:
        ld hl,c80_loop_jump_prefix
        call c80_puts
        ret c
        call c80_emit_loop_id
        ret c
        ld hl,c80_loop_end_suffix
        jp c80_puts

c80_if_emit_id:
        ld a,(c80_if_depth)
        dec a
        ld e,a
        ld d,0
        ld hl,c80_if_ids
        add hl,de
        ld a,(hl)
        jp c80_emit_decimal_digit
c80_emit_if_test:
        ld a,(c80_if_invert)
        or a
        ld hl,c80_if_test_text
        jr z,c80_if_test_emit
        ld hl,c80_if_test_not_equal_text
c80_if_test_emit:
        call c80_puts
        ret c
        call c80_if_emit_id
        ret c
        ld hl,c80_if_else_suffix
        jp c80_puts
c80_emit_if_else_label:
        ld hl,c80_if_label_prefix
        call c80_puts
        ret c
        call c80_if_emit_id
        ret c
        ld hl,c80_if_else_label_suffix
        jp c80_puts
c80_emit_if_jump_end:
        ld hl,c80_if_jump_prefix
        call c80_puts
        ret c
        call c80_if_emit_id
        ret c
        ld hl,c80_if_end_suffix
        jp c80_puts
c80_emit_if_end_label:
        ld hl,c80_if_label_prefix
        call c80_puts
        ret c
        call c80_if_emit_id
        ret c
        ld hl,c80_if_end_label_suffix
        jp c80_puts

c80_assign_local:
        jp ct_assignment

c80_parse_return:
        ld hl,c80_return
        ld (c80_expected),hl
        call c80_token_equals
        jp nz,c80_syntax
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_return_type)
        cp 3
        jr z,c80_return_find_wide_local
        jp c80_return_constant
c80_return_find_wide_local:
        call c80_find_local
        jr nz,c80_return_constant
        call c80_get_local_initialized
        or a
        jp z,c80_syntax
        ld a,(c80_return_type)
        cp 5
        jr z,c80_return_local_double
        cp 3
        jr z,c80_return_local_long
        ld a,(c80_unsigned_mode)
        cp 5
        jp z,c80_syntax
        jr c80_return_local_type_ok
c80_return_local_double:
        ld a,(c80_unsigned_mode)
        cp 5
        jp nz,c80_syntax
        jr c80_return_local_type_ok
c80_return_local_long:
        ld a,(c80_unsigned_mode)
        cp 3
        jp nz,c80_syntax
c80_return_local_type_ok:
        call c80_emit_load_local
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
        jr c80_finish_return
c80_return_constant:
        ld a,(c80_return_type)
        ld (c80_unsigned_mode),a
c80_return_expression:
        call c80_emit_expression
        jp c,c80_fail
        ld a,(c80_token)
        cp ';'
        jp nz,c80_syntax
c80_finish_return:
        call c80_emit_return_epilogue
        jp c,c80_fail
        call c80_next_token
        jp c,c80_fail
        ld a,(c80_branch_mode)
        cp 1
        jp z,c80_branch_return
        cp 2
        jp z,c80_branch_return
        jp c80_body_next

c80_syntax:
        ld a,C80_ERR_SYNTAX
        jr c80_fail
c80_fail:
        or a
        jr nz,c80_fail_code
        ld a,C80_ERR_SYNTAX
c80_fail_code:
        ld (ns_error),a
        call ns_abort
        ld hl,c80_error
        ld a,SYS_CONSOLE_PUTS
        rst 0x08
        ld a,(ns_error)
        call c80_put_hex_byte
        ld e,':'
        ld a,SYS_CONSOLE_PUTC
        rst 0x08
        ld a,(c80_line+1)
        call c80_put_hex_byte
        ld a,(c80_line)
        call c80_put_hex_byte
        ld e,' '
        ld a,SYS_CONSOLE_PUTC
        rst 0x08
        ld hl,c80_path
        ld a,SYS_CONSOLE_PUTS
        rst 0x08
        ld a,(ns_error)
        call c80_reason
        ld hl,c80_crlf
        ld a,SYS_CONSOLE_PUTS
        rst 0x08
        ld a,(ns_error)
        ld e,a
c80_exit:
        ld a,SYS_APP_EXIT_STATUS
        rst 0x08
        jp c80_exit

c80_function_is_main:
        ld hl,c80_function_name
        ld de,c80_main
c80_function_name_compare:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc de
        inc hl
        jr c80_function_name_compare

c80_emit_function_label:
        call c80_function_is_main
        jr nz,c80_function_public
        ld hl,c80_main_function_label
        jp c80_puts
c80_function_public:
        ld a,(c80_fn_storage)
        bit 6,a
        jr nz,c80_function_label
        ld hl,c80_public_out
        call c80_puts
        ret c
        call c80_emit_encoded_name
        ret c
        ld hl,c80_newline
        call c80_puts
        ret c
c80_function_label:
        call c80_emit_encoded_name
        ret c
        ld a,':'
        call ns_write_byte
        ret c
        ld a,10
        jp ns_write_byte
c80_emit_encoded_name:
        xor a
        ld (c80_expr_line_len),a
        ld a,'C'
        call ns_write_byte
        ret c
        ld hl,c80_function_name
c80_function_hex_loop:
        ld a,(hl)
        or a
        ret z
        push hl
        call c80_emit_hex_byte
        pop hl
        ret c
        inc hl
        jr c80_function_hex_loop

c80_emit_function_frame:
        ld hl,0
        ld (cf_bytes),hl
        ld (cf_used),hl
        xor a
        ret

c80_emit_save_frame:
        ld hl,cf_prologue
        call c80_puts
        ret c
        ld a,(c80_function_index)
        call c80_emit_decimal_digit
        ret c
        ld hl,cf_prologue_tail
        jp c80_puts

c80_emit_return_epilogue:
        ld hl,cf_epilogue
        jp c80_puts

c80_emit_restore_routine:
        ld hl,cf_size_prefix
        call c80_puts
        ret c
        ld a,(c80_function_index)
        call c80_emit_decimal_digit
        ret c
        ld hl,cf_size_equ
        call c80_puts
        ret c
        ld hl,(cf_bytes)
        ld (ct_size),hl
        call ct_emit_size_hex
        ret c
        ld hl,c80_newline
        jp c80_puts

c80_emit_decimal_byte:
        ld b,0
c80_decimal_tens:
        cp 10
        jr c,c80_decimal_digit_out
        sub 10
        inc b
        jr c80_decimal_tens
c80_decimal_digit_out:
        ld c,a
        ld a,b
        or a
        jr z,c80_decimal_units
        add a,'0'
        call ns_write_byte
        ret c
c80_decimal_units:
        ld a,c
        add a,'0'
        jp ns_write_byte

c80_emit_function_call:
        call c80_function_is_main
        jr nz,c80_emit_encoded_function_call
        ld hl,c80_main_call
        jp c80_puts
c80_emit_encoded_function_call:
        ld hl,c80_call_prefix
        call c80_puts
        ret c
        call c80_emit_encoded_name
        ret c
        ld hl,c80_newline
        jp c80_puts

c80_emit_param_prologue:
        ld a,(c80_param_count)
        or a
        ret z
        xor a
        ld (c80_param_loop_index),a
c80_param_prologue_loop:
        ld a,(c80_param_loop_index)
        ld b,a
        ld a,(c80_param_count)
        cp b
        jr z,c80_param_prologue_done
        ld a,(c80_param_loop_index)
        ld (c80_current_index),a
        ld hl,c80_param_address_prefix
        call c80_puts
        ret c
        call cg_param_offset
        ret c
        ld hl,c80_param_ix_suffix
        call c80_puts
        ret c
        ld a,(c80_param_loop_index)
        ld (c80_current_index),a
        ld e,a
        ld d,0
        ld hl,c80_var_types
        add hl,de
        ld a,(hl)
        ld (c80_unsigned_mode),a
        call ct_param_mode
        cp 5
        jr z,cg_param_load_float
        cp 2
        jr z,c80_param_load_char
        cp 6
        jr z,c80_param_load_char
        ld hl,c80_param_word_load
        call c80_puts
        ret c
        jr c80_param_store
c80_param_load_char:
        ld hl,c80_param_char_load
        call c80_puts
        ret c
        jr c80_param_store
cg_param_load_float:
        ld hl,cf_load_long_text
        call c80_puts
        ret c
c80_param_store:
        call c80_emit_store_local
        ret c
        ld a,(c80_param_loop_index)
        inc a
        ld (c80_param_loop_index),a
        jr c80_param_prologue_loop
c80_param_prologue_done:
        xor a
        ret

c80_range_error:
        ld a,C80_ERR_RANGE
        scf
        ret

c80_emit_global:
        ld hl,c80_function_name
        ld de,c80_token
c80_global_lookup_name:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,c80_global_lookup_name
        call c80_declare_global
        ret c
        ld a,(c80_global_delim)
        ld (c80_token),a
        ld hl,c80_token+1
        ld (hl),0
        ld a,1
        ld (c80_token_len),a
        ld a,(c80_global_redecl_only)
        or a
        jr nz,c80_global_redeclared
        call c80_get_global_flags
        and 0x20
        jr z,c80_global_definition
        ld hl,c80_extern_out
        call c80_puts
        ret c
        call c80_emit_global_label
        ret c
        ld hl,c80_newline
        call c80_puts
        ret c
        ld a,(c80_token)
        cp ';'
        jp nz,c80_global_error
        xor a
        ret
c80_global_redeclared:
        ld a,(c80_token)
        cp ';'
        jp nz,c80_global_error
        xor a
        ret

c80_global_definition:
        ld a,(c80_token)
        cp '='
        jr z,c80_global_initializer
        cp ';'
        jp nz,c80_global_error
        call c80_get_global_flags
        and 0x80
        jp nz,c80_global_error
        ld hl,c80_bss_section
        call c80_puts
        ret c
        call c80_emit_global_public
        ret c
        call c80_emit_global_label
        ret c
        ld hl,c80_global_colon
        call c80_puts
        ret c
        call c80_emit_global_width
        ret

c80_global_initializer:
        call ct_record_ptr
        ld de,3
        add hl,de
        ld a,(hl)
        or a
        jp nz,c80_syntax
        call ct_record_ptr
        inc hl
        ld a,(hl)
        or a
        jp nz,ct_global_pointer_init
        call c80_get_global_type
        cp 0
        jr z,c80_global_init_word
        cp 1
        jr z,c80_global_init_word
        cp 2
        jr z,c80_global_init_byte
        cp 6
        jr z,c80_global_init_byte
        jp c80_global_error
c80_global_init_word:
        ld hl,c80_data_word
        jr c80_global_init_begin
c80_global_init_byte:
        ld hl,c80_data_byte
c80_global_init_begin:
        push hl
        call c80_get_global_flags
        and 0x80
        jr nz,c80_global_init_const
        pop hl
        jr c80_global_init_emit
c80_global_init_const:
        pop hl
c80_global_init_emit:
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
        ld a,(c80_return_type)
        cp 2
        jr z,c80_global_init_byte_label
        cp 6
        jr z,c80_global_init_byte_label
        ld hl,c80_data_word
        jr c80_global_init_directive
c80_global_init_byte_label:
        ld hl,c80_data_byte
c80_global_init_directive:
        call c80_puts
        ret c
        ld a,4
        ld (c80_expr_line_len),a
        ld a,1
        ld (c80_expect_value),a
        xor a
        ld (c80_expr_depth),a
        call c80_next_token
        ret c
c80_global_expr_loop:
        ld a,(c80_token)
        cp ';'
        jp z,c80_global_expr_end
        cp '(' 
        jr z,c80_global_expr_open
        cp ')'
        jr z,c80_global_expr_close
        cp '+'
        jr z,c80_global_expr_add
        cp '-'
        jr z,c80_global_expr_add
        cp '*'
        jr z,c80_global_expr_mul
        cp '0'
        jp c,c80_global_error
        cp '9'+1
        jp nc,c80_global_error
        ld a,(c80_expect_value)
        or a
        jp z,c80_global_error
        call c80_hex_start
        jr nz,c80_global_value_ready
        call c80_parse_word
        ret c
c80_global_value_ready:
        xor a
        ld (c80_expect_value),a
        jr c80_global_expr_emit
c80_global_expr_open:
        ld a,(c80_expect_value)
        or a
        jp z,c80_global_error
        ld a,(c80_expr_depth)
        cp 8
        jp nc,c80_token_long
        inc a
        ld (c80_expr_depth),a
        jr c80_global_expr_emit
c80_global_expr_close:
        ld a,(c80_expect_value)
        or a
        jp nz,c80_global_error
        ld a,(c80_expr_depth)
        or a
        jp z,c80_global_error
        dec a
        ld (c80_expr_depth),a
        jr c80_global_expr_emit
c80_global_expr_add:
        ld a,(c80_expect_value)
        or a
        jr nz,c80_global_expr_emit
        ld a,1
        ld (c80_expect_value),a
        jr c80_global_expr_emit
c80_global_expr_mul:
        ld a,(c80_expect_value)
        or a
        jp nz,c80_global_error
        ld a,1
        ld (c80_expect_value),a
c80_global_expr_emit:
        ld a,(c80_expr_line_len)
        ld b,a
        ld a,(c80_token_len)
        add a,b
        jr c,c80_global_line_overflow
        inc a
        jr z,c80_global_line_overflow
        ld (c80_expr_line_len),a
        ld hl,c80_token
        call c80_puts
        ret c
        ld a,' '
        call ns_write_byte
        ret c
        call c80_next_token
        ret c
        jp c80_global_expr_loop
c80_global_line_overflow:
        ld a,C80_ERR_LINEBUF
        scf
        ret
c80_global_expr_end:
        ld a,(c80_expect_value)
        or a
        jp nz,c80_global_error
        ld a,(c80_expr_depth)
        or a
        jp nz,c80_global_error
        ld hl,c80_data_end
        jp c80_puts

c80_emit_global_public:
        call c80_get_global_flags
        and 0x40
        jr nz,c80_global_public_done
        ld hl,c80_public_out
        call c80_puts
        ret c
        call c80_emit_global_label
        ret c
        ld hl,c80_newline
        jp c80_puts
c80_global_public_done:
        xor a
        ret

c80_emit_global_width:
        call ct_global_size
        ret
c80_global_error:
        ld a,C80_ERR_SYNTAX
        scf
        ret

c80_declare_global:
        xor a
        ld (c80_global_redecl_only),a
        call c80_find_global
        jr c,c80_global_name_new
        call c80_get_global_type
        ld b,a
        ld a,(c80_return_type)
        cp b
        jr nz,c80_global_error
        ld a,(c80_decl_flags)
        and 0x20
        jr z,c80_global_redeclaration_definition
        call c80_get_global_flags
        and 0x20
        jr z,c80_global_mark_redeclared
        jr c80_global_mark_redeclared
c80_global_redeclaration_definition:
        call c80_get_global_flags
        and 0x20
        jp z,c80_global_error
        ld a,(c80_global_index)
        ld e,a
        ld d,0
        ld hl,c80_global_flags
        add hl,de
        ld a,(c80_decl_flags)
        or 1
        ld (hl),a
        xor a
        ld (c80_decl_flags),a
        ret
c80_global_mark_redeclared:
        ld a,1
        ld (c80_global_redecl_only),a
        xor a
        ret
c80_global_name_new:
        ld a,(c80_global_count)
        cp 8
        jr c,c80_global_slot_available
        ld a,C80_ERR_RANGE
        scf
        ret
c80_global_slot_available:
        ld (c80_global_index),a
        ld b,a
        ld hl,c80_global_names
        ld a,b
        or a
        jr z,c80_global_slot_ready
c80_global_slot_seek:
        ld de,33
        add hl,de
        djnz c80_global_slot_seek
c80_global_slot_ready:
        ld (c80_global_ptr),hl
        ld de,c80_function_name
c80_global_name_store:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,c80_global_name_store
        ld a,(c80_global_index)
        ld e,a
        ld d,0
        ld hl,c80_global_types
        add hl,de
        ld a,(c80_return_type)
        ld (hl),a
        ld hl,c80_global_flags
        add hl,de
        ld a,(c80_decl_flags)
        or 1
        ld (hl),a
        call ct_save_global
        ld a,(c80_global_count)
        inc a
        ld (c80_global_count),a
        ld a,1
        ld (c80_current_scope),a
        xor a
        ld (c80_decl_flags),a
        ret

c80_global_table_ptr:
        ld a,(c80_global_index)
        ld e,a
        ld d,0
        ld hl,c80_global_types
        add hl,de
        ret
c80_get_global_type:
        call c80_global_table_ptr
        ld a,(hl)
        ret
c80_get_global_flags:
        call c80_global_table_ptr
        ld de,c80_global_flags-c80_global_types
        add hl,de
        ld a,(hl)
        ret
c80_emit_global_label:
        call c80_get_global_flags
        and 0x40
        jr nz,c80_emit_static_global_label
        ld a,'_'
        call ns_write_byte
        ret c
        ld a,(c80_global_index)
        ld b,a
        ld hl,c80_global_names
        or a
        jr z,c80_global_name_ptr_ready
c80_global_name_ptr_seek:
        ld de,33
        add hl,de
        djnz c80_global_name_ptr_seek
c80_global_name_ptr_ready:
        jp c80_puts
c80_emit_static_global_label:
        ld hl,c80_static_global_prefix
        call c80_puts
        ret c
        ld a,(c80_global_index)
        add a,'0'
        jp ns_write_byte

c80_declare_local:
        call c80_find_local
        jr c,c80_local_name_new
        ld a,(c80_current_scope)
        or a
        jr nz,c80_local_name_new
        ld a,(c80_current_index)
        ld e,a
        ld d,0
        ld hl,c80_var_scopes
        add hl,de
        ld a,(c80_scope_depth)
        cp (hl)
        jr nz,c80_local_name_new
        ld a,C80_ERR_SYNTAX
        scf
        ret
c80_local_name_new:
        ld a,(c80_var_count)
        cp 64
        jr c,c80_local_slot_ok
        ld a,C80_ERR_RANGE
        scf
        ret
c80_local_slot_ok:
        ld (c80_current_index),a
        ld b,a
        xor a
        ld (c80_current_scope),a
        ld hl,c80_var_names
        ld a,b
        or a
        jr z,c80_local_slot_found
c80_local_slot_seek:
        ld de,33
        add hl,de
        djnz c80_local_slot_seek
c80_local_slot_found:
        ld (c80_var_ptr),hl
        ld de,c80_token
c80_local_name_copy:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,c80_local_name_copy
        ld a,(c80_current_index)
        ld e,a
        ld d,0
        ld hl,c80_var_types
        add hl,de
        ld a,(c80_unsigned_mode)
        ld (hl),a
        ld a,(c80_current_index)
        ld e,a
        ld d,0
        ld hl,c80_var_scopes
        add hl,de
        ld a,(c80_scope_depth)
        ld (hl),a
        ld hl,c80_var_flags
        add hl,de
        ld a,(c80_decl_flags)
        ld (hl),a
        xor a
        ld (c80_decl_flags),a
        ld a,(c80_var_count)
        inc a
        ld (c80_var_count),a
        call ct_save_local
        ret c
        xor a
        ret

c80_find_local:
        ld a,(c80_var_count)
        or a
        jr z,c80_local_not_found
        dec a
        ld c,a
        ld b,a
        ld hl,c80_var_names
        ld a,b
        or a
        jr z,c80_find_local_loop
c80_find_local_seek:
        ld de,33
        add hl,de
        djnz c80_find_local_seek
c80_find_local_loop:
        ld (c80_var_ptr),hl
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_check_local_visible
        jr c80_find_local_previous
c80_check_local_visible:
        ld a,c
        ld e,a
        ld d,0
        ld hl,c80_var_flags
        add hl,de
        ld a,(hl)
        and 0x10
        jr nz,c80_find_local_previous
        ld hl,c80_var_scopes
        add hl,de
        ld a,(c80_scope_depth)
        cp (hl)
        jr c,c80_find_local_previous
        jr c80_local_found
c80_find_local_previous:
        ld a,c
        or a
        jr z,c80_local_not_found
        dec c
        ld hl,(c80_var_ptr)
        ld de,-33
        add hl,de
        jr c80_find_local_loop
c80_local_not_found:
        jp c80_find_global

c80_find_global:
        ld a,(c80_global_count)
        or a
        jr z,c80_global_not_found
        ld b,a
        ld c,0
        ld hl,c80_global_names
c80_find_global_loop:
        ld (c80_global_ptr),hl
        ld (c80_expected),hl
        call c80_token_equals
        jr z,c80_global_found
        ld hl,(c80_global_ptr)
        ld de,33
        add hl,de
        inc c
        djnz c80_find_global_loop
c80_global_not_found:
        ld a,C80_ERR_SYNTAX
        or a
        scf
        ret
c80_local_found:
        ld a,c
        ld (c80_current_index),a
        xor a
        ld (c80_current_scope),a
        ld e,c
        ld d,0
        ld hl,c80_var_types
        add hl,de
        ld a,(hl)
        ld (c80_unsigned_mode),a
        xor a
        ret
c80_global_found:
        ld a,c
        ld (c80_global_index),a
        ld a,1
        ld (c80_current_scope),a
        ld a,c
        ld e,a
        ld d,0
        ld hl,c80_global_types
        add hl,de
        ld a,(hl)
        ld (c80_unsigned_mode),a
        xor a
        ret

c80_local_flag_ptr:
        ld a,(c80_current_scope)
        or a
        jr nz,c80_global_flag_ptr
        ld a,(c80_current_index)
        ld e,a
        ld d,0
        ld hl,c80_var_flags
        add hl,de
        ret
c80_global_flag_ptr:
        ld a,(c80_global_index)
        ld e,a
        ld d,0
        ld hl,c80_global_flags
        add hl,de
        ret
c80_save_local_target:
        ld a,(c80_current_index)
        ld (c80_lvalue_index),a
        ld a,(c80_current_scope)
        ld (c80_lvalue_scope),a
        ld a,(c80_global_index)
        ld (c80_lvalue_global),a
        ld a,(c80_unsigned_mode)
        ld (c80_lvalue_mode),a
        ret
c80_restore_local_target:
        ld a,(c80_lvalue_index)
        ld (c80_current_index),a
        ld a,(c80_lvalue_scope)
        ld (c80_current_scope),a
        ld a,(c80_lvalue_global)
        ld (c80_global_index),a
        ld a,(c80_lvalue_mode)
        ld (c80_unsigned_mode),a
        ret
c80_set_local_initialized:
        call c80_local_flag_ptr
        ld a,(hl)
        or 1
        ld (hl),a
        ret
c80_get_local_initialized:
        call c80_local_flag_ptr
        ld a,(hl)
        and 1
        ret
c80_check_local_writable:
        call c80_local_flag_ptr
        ld a,(hl)
        and 0x80
        jr nz,c80_local_const_error
        xor a
        ret
c80_local_const_error:
        ld a,C80_ERR_SYNTAX
        scf
        ret

c80_emit_local_label:
        ld a,(c80_current_scope)
        or a
        jp nz,c80_emit_global_label
        ld hl,c80_local_label_prefix
        call c80_puts
        ret c
        ld a,(c80_function_index)
        call c80_emit_decimal_digit
        ret c
        ld hl,c80_local_label_middle
        call c80_puts
        ret c
        ld a,(c80_current_index)
        jp c80_emit_decimal_digit

c80_emit_decimal_digit:
        push bc
        call c80_emit_decimal_byte
        pop bc
        ret

c80_emit_local_bss:
        call cf_is_auto
        ret z
        jp ct_static_bss

c80_emit_static_guard:
        call c80_local_flag_ptr
        ld a,(hl)
        and 0x40
        ret z
        ld hl,c80_static_guard_bss
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_static_guard_alloc
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_static_guard_test
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_static_guard_skip
        jp c80_puts
c80_emit_static_guard_end:
        call c80_local_flag_ptr
        ld a,(hl)
        and 0x40
        ret z
        ld hl,c80_static_guard_set
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_static_guard_store
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_static_guard_label
        jp c80_puts

c80_emit_store_local:
        call cf_is_auto
        jp z,cf_store
cf_old_store_local:
        call ct_record_ptr
        inc hl
        ld a,(hl)
        or a
        jp nz,ct_store_pointer_local
        ld a,(c80_unsigned_mode)
        cp 2
        jr z,c80_emit_store_char
        cp 6
        jr z,c80_emit_store_char
        cp 3
        jr z,c80_emit_store_long
        cp 5
        jr z,c80_emit_store_long
        ld hl,c80_store_word_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_store_word_suffix
        jp c80_puts
c80_emit_store_char:
        ld hl,c80_store_char_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_store_char_suffix
        jp c80_puts
c80_emit_store_long:
        ld hl,c80_store_word_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_store_word_suffix
        call c80_puts
        ret c
        ld hl,c80_store_high_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_store_high_suffix
        jp c80_puts

c80_emit_load_local:
        call cf_is_auto
        jp z,cf_load_return
cf_old_load_local:
        ld a,(c80_return_type)
        cp 3
        jr z,c80_emit_load_long
        cp 5
        jr z,c80_emit_load_long
        ld a,(c80_unsigned_mode)
        cp 2
        jr z,c80_emit_load_char
        cp 6
        jr z,c80_emit_load_char
        ld hl,c80_load_word_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_load_word_suffix
        jp c80_puts
c80_emit_load_char:
        ld hl,c80_load_char_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_load_char_suffix
        jp c80_puts
c80_emit_load_long:
        ld hl,c80_load_high_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_load_high_suffix
        call c80_puts
        ret c
        ld hl,c80_load_word_prefix
        call c80_puts
        ret c
        call c80_emit_local_label
        ret c
        ld hl,c80_load_word_suffix
        jp c80_puts

c80_parse_args:
        ld hl,ns_args
        call c80_arg
        jr c,c80_args_bad
        ld (ns_input_path),de
        call c80_arg
        jr c,c80_args_bad
        ld (ns_output_path),de
        call c80_arg
        jr nc,c80_args_bad
        xor a
        ret
c80_args_bad:
        ld a,C80_ERR_ARGS
        scf
        ret
c80_arg:
        ld a,(hl)
        or a
        jr z,c80_arg_end
        cp ' '
        jr z,c80_arg_skip
        cp 9
        jr nz,c80_arg_start
c80_arg_skip:
        inc hl
        jr c80_arg
c80_arg_start:
        ld d,h
        ld e,l
c80_arg_scan:
        ld a,(hl)
        or a
        ret z
        cp ' '
        jr z,c80_arg_split
        cp 9
        jr z,c80_arg_split
        inc hl
        jr c80_arg_scan
c80_arg_split:
        xor a
        ld (hl),a
        inc hl
        ret
c80_arg_end:
        scf
        ret

; Token format: exact ASCII bytes, NUL terminated. Number tokens are decimal
; digits only. C punctuation need not be separated by whitespace.
c80_next_token:
        ld a,(ct_push_valid)
        or a
        jp nz,ct_read_pushed
ct_read_stream_token:
        call ns_read_byte
        ret c
        or a
        jr z,c80_eof_token
        cp 0x7F
        jr z,ct_read_line_marker
        cp 0x7E
        jr z,ct_read_path_marker
        cp 33
        jp nc,c80_token_long
        ld (c80_token_len),a
        ld b,a
        ld hl,c80_token
c80_token_read_loop:
        push bc
        push hl
        call ns_read_byte
        pop hl
        pop bc
        ret c
        ld (hl),a
        inc hl
        djnz c80_token_read_loop
        ld (hl),0
        xor a
        ret
ct_read_line_marker:
        call ns_read_byte
        ret c
        ld e,a
        call ns_read_byte
        ret c
        ld d,a
        ld (c80_line),de
        jp ct_read_stream_token
ct_read_path_marker:
        call ns_read_byte
        ret c
        ld b,a
        ld hl,c80_path
ct_read_path_loop:
        push bc
        push hl
        call ns_read_byte
        jr c,ct_read_path_err
        pop hl
        pop bc
        ld (hl),a
        inc hl
        djnz ct_read_path_loop
        ld (hl),0
        jp ct_read_stream_token
ct_read_path_err:
        pop hl
        pop bc
        ret
c80_eof_token:
        xor a
        ld (c80_token_len),a
        scf
        ret
c80_token_long:
        ld a,C80_ERR_TOKEN
        scf
        ret

c80_expect:
        ld (c80_expected),hl
        call c80_token_equals
        ret z
        ld a,C80_ERR_SYNTAX
        scf
        ret
c80_token_equals:
        ld hl,c80_token
        ld de,(c80_expected)
c80_token_compare:
        ld a,(de)
        cp (hl)
        ret nz
        or a
        ret z
        inc de
        inc hl
        jr c80_token_compare

; Runtime expressions, from logical OR down to unary and primary operands.
c80_emit_expression:
        ld a,(c80_unsigned_mode)
        cp 3
        jp z,cg_long_expression
        cp 5
        jp z,cg_expression
        xor a
        ld (c80_expr_depth),a
        jp c80_parse_lor

c80_parse_additive:
        call c80_parse_multiplicative
        ret c
c80_additive_loop:
        ld a,(c80_token)
        cp '+'
        jr z,c80_additive_plus
        cp '-'
        jr z,c80_additive_minus
        xor a
        ret
c80_additive_plus:
        call cg_push
        ret c
        call ct_push_expression_type
        ret c
        call c80_next_token
        ret c
        call c80_parse_multiplicative
        ret c
        ld a,'+'
        call cg_binary
        ret c
        jr c80_additive_loop
c80_additive_minus:
        call cg_push
        ret c
        call ct_push_expression_type
        ret c
        call c80_next_token
        ret c
        call c80_parse_multiplicative
        ret c
        ld a,'-'
        call cg_binary
        ret c
        jr c80_additive_loop

c80_parse_relational:
        call c80_parse_shift
        ret c
c80_relational_loop:
        ld a,(c80_token)
        cp '<'
        ld a,3
        jr z,c80_relational_check_equal
        ld a,(c80_token)
        cp '>'
        jr nz,c80_relational_done
        ld a,5
c80_relational_check_equal:
        ld b,a
        ld a,(c80_token+1)
        cp '='
        ld a,b
        jr nz,c80_relational_op
        inc a
c80_relational_op:
        ld hl,c80_parse_shift
        call c80_parse_binary_rhs
        ret c
        jr c80_relational_loop
c80_relational_done:
        xor a
        ret

c80_parse_equality:
        call c80_parse_relational
        ret c
c80_equality_loop:
        ld a,(c80_token_len)
        cp 2
        jr nz,c80_equality_done
        ld a,(c80_token)
        cp '='
        ld a,1
        jr z,c80_equality_op
        ld a,(c80_token)
        cp '!'
        jr nz,c80_equality_done
        ld a,2
c80_equality_op:
        ld hl,c80_parse_relational
        call c80_parse_binary_rhs
        ret c
        jr c80_equality_loop
c80_equality_done:
        xor a
        ret

c80_parse_shift:
        call c80_parse_additive
        ret c
c80_shift_loop:
        ld hl,(c80_token)
        ld a,l
        cp '<'
        jr z,c80_shift_left
        cp '>'
        jr nz,c80_shift_done
        cp h
        jr nz,c80_shift_done
        ld a,'R'
        jr c80_shift_op_ready
c80_shift_left:
        cp h
        jr nz,c80_shift_done
        ld a,'L'
c80_shift_op_ready:
        ld hl,c80_parse_additive
        call c80_parse_binary_rhs
        ret c
        jr c80_shift_loop
c80_shift_done:
        xor a
        ret

c80_parse_bitand:
        call c80_parse_equality
        ret c
c80_bitand_loop:
        ld a,(c80_token)
        cp '&'
        jr nz,c80_bitand_done
        ld a,(c80_token_len)
        cp 1
        jr nz,c80_bitand_done
        ld a,'&'
        ld hl,c80_parse_equality
        call c80_parse_binary_rhs
        ret c
        jr c80_bitand_loop
c80_bitand_done:
        xor a
        ret

c80_parse_bitxor:
        call c80_parse_bitand
        ret c
c80_bitxor_loop:
        ld a,(c80_token)
        cp '^'
        jr nz,c80_bitxor_done
        ld hl,c80_parse_bitand
        call c80_parse_binary_rhs
        ret c
        jr c80_bitxor_loop
c80_bitxor_done:
        xor a
        ret

c80_parse_bitor:
        call c80_parse_bitxor
        ret c
c80_bitor_loop:
        ld a,(c80_token)
        cp '|'
        jr nz,c80_bitor_done
        ld a,(c80_token_len)
        cp 1
        jr nz,c80_bitor_done
        ld a,'|'
        ld hl,c80_parse_bitxor
        call c80_parse_binary_rhs
        ret c
        jr c80_bitor_loop
c80_bitor_done:
        xor a
        ret

c80_parse_land:
        call c80_parse_bitor
        ret c
c80_land_loop:
        ld a,(c80_token)
        cp '&'
        jr nz,c80_land_done
        ld a,(c80_token_len)
        cp 2
        jr nz,c80_land_done
        ld hl,c80_parse_bitor
        ld de,c80_logical_jp_z
        call c80_parse_logical_rhs
        ret c
        jr c80_land_loop
c80_land_done:
        xor a
        ret

c80_parse_lor:
        call c80_parse_land
        ret c
c80_lor_loop:
        ld a,(c80_token)
        cp '|'
        jr nz,c80_lor_done
        ld a,(c80_token_len)
        cp 2
        jr nz,c80_lor_done
        ld hl,c80_parse_land
        ld de,c80_logical_jp_nz
        call c80_parse_logical_rhs
        ret c
        jr c80_lor_loop
c80_lor_done:
        xor a
        ret

; HL parses the right operand, A identifies the operator for code generation.
c80_parse_binary_rhs:
        push af
        push hl
        call cg_push
        jr c,c80_binary_rhs_skip
        call ct_push_expression_type
        jr c,c80_binary_rhs_skip
        call c80_next_token
c80_binary_rhs_skip:
        pop hl
        call nc,c80_call_hl
        pop bc
        ret c
        ld a,b
        jp cg_binary
c80_call_hl:
        jp (hl)

; HL parses the right operand, DE emits a jump when the left decides the result.
c80_parse_logical_rhs:
        push hl
        push de
        call c80_emit_truth_value
        pop hl
        call nc,c80_puts
        call nc,c80_new_condition_id
        call nc,c80_emit_condition_end_target
        pop hl
        ret c
        ld de,(c80_cond_id)
        push de
        push hl
        call c80_next_token
        pop hl
        call nc,c80_call_hl
        call nc,c80_emit_truth_value
        pop hl
        ret c
        ld (c80_cond_id),hl
        jp c80_emit_condition_end_label
c80_emit_truth_value:
        call cg_truth
        ret c
        ld hl,c80_truth_call
        jr c80_emit_int_unary

c80_parse_multiplicative:
        call c80_parse_unary
        ret c
c80_multiplicative_loop:
        ld a,(c80_token)
        cp '*'
        jr z,cg_multiply_operator
        cp '/'
        jr z,cg_divide_operator
        cp '%'
        jr nz,c80_multiplicative_done
cg_divide_operator:
cg_multiply_operator:
        ld hl,c80_parse_unary
        call c80_parse_binary_rhs
        ret c
        jr c80_multiplicative_loop
c80_multiplicative_done:
        xor a
        ret

c80_parse_unary:
        ld hl,ct_sizeof_word
        ld (c80_expected),hl
        call c80_token_equals
        jp z,ct_sizeof
        ld a,(c80_token)
        cp '*'
        jp z,ct_unary_deref
        cp '&'
        jr nz,c80_unary_sign
        ld a,(c80_token_len)
        cp 1
        jp z,ct_unary_address
        jp c80_primary_identifier
c80_unary_sign:
        cp '-'
        jr z,c80_unary_minus
        cp '+'
        jr z,c80_unary_plus
        cp '!'
        jr z,c80_unary_not
        cp '~'
        jr z,c80_unary_bnot
        jr c80_parse_primary
c80_unary_bnot:
        call c80_next_token
        ret c
        call c80_parse_unary
        ret c
        call cg_promote_word
        ret c
        ld hl,c80_bnot_call
        jp c80_puts
c80_unary_not:
        call c80_next_token
        ret c
        call c80_parse_unary
        ret c
        call cg_truth
        ret c
        ld hl,c80_lnot_call
c80_emit_int_unary:
        call c80_puts
        ret c
        jp ct_literal_type
c80_unary_plus:
        call c80_next_token
        ret c
        jp c80_parse_unary
c80_unary_minus:
        ld a,(c80_expr_depth)
        cp 8
        jp nc,c80_token_long
        inc a
        ld (c80_expr_depth),a
        call c80_next_token
        ret c
        ld a,(c80_token)
        sub '0'
        cp 10
        jr nc,c80_minus_operand
        ld a,1
        ld (c80_negative_literal),a
c80_minus_operand:
        call c80_parse_unary
        ret c
        xor a
        ld (c80_negative_literal),a
        call cg_negate
        ret c
        ld a,(c80_expr_depth)
        dec a
        ld (c80_expr_depth),a
        xor a
        ret

c80_parse_primary:
        ld a,(c80_token)
        cp 0xFF
        jp z,c80_primary_char
        cp 0xFE
        jp z,c80_primary_string
        cp '.'
        jp z,c80_primary_number
        cp '('
        jp z,c80_primary_parenthesized
        cp '0'
        jr c,c80_primary_identifier
        cp '9'+1
        jp c,c80_primary_number
c80_primary_identifier:
        jp ct_primary_identifier
c80_primary_char:
        ld a,(c80_token+1)
        ld hl,c80_char_value
        ld (hl),a
        call c80_next_token
        ret c
        ld hl,c80_char_value
        call c80_emit_constant
        ret c
        xor a
        ret
c80_primary_string:
        ld hl,c80_token+1
        ld de,c80_string_buffer
c80_copy_string:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,c80_copy_string
        call c80_next_token
        ret c
        ld hl,c80_string_label
        call c80_puts
        ret c
        xor a
        ret
c80_primary_function_call:
        call ce_prepare_direct
        ret c
ce_call_name_entry:
        ld hl,c80_function_name
        ld de,c80_token
c80_save_call_name:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,c80_save_call_name
        ld a,(c80_call_depth)
        cp 8
        jp nc,c80_token_long
        ld (c80_call_frame),a
        inc a
        ld (c80_call_depth),a
        call c80_call_name_ptr
        ld de,c80_function_name
c80_store_call_name_frame:
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        or a
        jr nz,c80_store_call_name_frame
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp '('
        jp nz,c80_primary_bad_type
        call c80_next_token
        ret c
        ld a,(c80_token)
        cp ')'
        jr z,c80_call_no_arguments
        call c80_call_count_ptr
        xor a
        ld (hl),a
c80_call_argument_loop:
        xor a
        ld (c80_unsigned_mode),a
        call c80_emit_expression
        ret c
        call cg_argument
        ret c
        call c80_call_count_ptr
        ld a,(hl)
        cp 8
        jp nc,c80_token_long
        inc a
        ld (hl),a
        ld a,(c80_token)
        cp ')'
        jr z,c80_call_arguments_done
        cp ','
        jp nz,c80_primary_bad_type
        call c80_next_token
        ret c
        jr c80_call_argument_loop
c80_call_arguments_done:
        call c80_restore_call_name
        call ce_emit_call
        ret c
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,cg_call_words
        add hl,de
        ld a,(hl)
        ld b,a
        or a
        jr z,c80_call_cleanup_done
c80_call_cleanup_loop:
        push bc
        ld hl,c80_pop_bc
        call c80_puts
        pop bc
        ret c
        djnz c80_call_cleanup_loop
 c80_call_cleanup_done:
        call c80_leave_call
        jp c,c80_fail
        jr c80_call_next_token
c80_call_no_arguments:
        call c80_call_count_ptr
        xor a
        ld (hl),a
        call c80_restore_call_name
        call ce_emit_call
        ret c
        call c80_leave_call
        ret c
c80_call_next_token:
        call ct_literal_type
        call ce_call_return_type
        jp c80_next_token

c80_call_name_ptr:
        ld a,(c80_call_frame)
        ld b,a
        ld hl,c80_call_names
        or a
        ret z
c80_call_name_seek:
        ld de,33
        add hl,de
        djnz c80_call_name_seek
        ret
c80_call_count_ptr:
        ld a,(c80_call_frame)
        ld e,a
        ld d,0
        ld hl,c80_call_counts
        add hl,de
        ret
c80_restore_call_name:
        call c80_call_name_ptr
        ld de,c80_function_name
c80_restore_call_name_loop:
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,c80_restore_call_name_loop
        ret
c80_leave_call:
        ld a,(c80_call_depth)
        dec a
        ld (c80_call_depth),a
        or a
        ret z
        dec a
        ld (c80_call_frame),a
        jp c80_restore_call_name
c80_primary_bad_type:
        ld a,C80_ERR_SYNTAX
        scf
        ret
c80_primary_number:
        call ct_literal_type
        jp cg_number
c80_primary_parenthesized:
        jp ce_parenthesized

c80_emit_long_literal:
        xor a
        ld (c80_long_negative),a
        ld a,(c80_token)
        cp '-'
        jr nz,c80_long_check_plus
        ld a,1
        ld (c80_long_negative),a
        call c80_next_token
        ret c
        jr c80_long_sign_ready
c80_long_check_plus:
        cp '+'
        jr nz,c80_long_sign_ready
        call c80_next_token
        ret c
c80_long_sign_ready:
        call c80_hex_start
        jr nz,c80_long_dec_init
        call c80_parse_hex
        ret c
        ld (c80_u32_high),de
        jp c80_long_decimal_done
c80_long_dec_init:
        ld a,(c80_token_len)
        or a
        jp z,c80_syntax
        ld hl,c80_token
        ld (c80_number_ptr),hl
        ld hl,0
        ld (c80_value),hl
        ld (c80_u32_high),hl
c80_long_decimal_loop:
        ld hl,(c80_number_ptr)
        ld a,(hl)
        or a
        jp z,c80_long_decimal_done
        cp '0'
        jp c,c80_syntax
        cp '9'+1
        jp nc,c80_syntax
        sub '0'
        ld (c80_digit),a
        push hl
        ld hl,(c80_value)
        add hl,hl
        ld (c80_u32_twice),hl
        ld hl,(c80_u32_high)
        adc hl,hl
        jr c,c80_long_overflow_pop
        ld (c80_u32_twice+2),hl
        ld hl,(c80_u32_twice)
        add hl,hl
        ld (c80_u32_four),hl
        ld hl,(c80_u32_twice+2)
        adc hl,hl
        jr c,c80_long_overflow_pop
        ld (c80_u32_four+2),hl
        ld hl,(c80_u32_four)
        add hl,hl
        ld (c80_value),hl
        ld hl,(c80_u32_four+2)
        adc hl,hl
        jr c,c80_long_overflow_pop
        ld (c80_u32_high),hl
        ld hl,(c80_value)
        ld bc,(c80_u32_twice)
        add hl,bc
        ld (c80_value),hl
        ld hl,(c80_u32_high)
        ld bc,(c80_u32_twice+2)
        adc hl,bc
        jr c,c80_long_overflow_pop
        ld (c80_u32_high),hl
        ld hl,(c80_value)
        ld a,(c80_digit)
        ld e,a
        ld d,0
        add hl,de
        ld (c80_value),hl
        ld hl,(c80_u32_high)
        ld de,0
        adc hl,de
        jr c,c80_long_overflow_pop
        ld (c80_u32_high),hl
        pop hl
        inc hl
        ld (c80_number_ptr),hl
        jp c80_long_decimal_loop
c80_long_overflow_pop:
        pop hl
        jp c80_long_overflow
c80_long_decimal_done:
        ld hl,(c80_u32_high)
        ld a,h
        cp 0x80
        jr c,c80_long_in_range
        jp nz,c80_long_overflow
        ld a,(c80_long_negative)
        or a
        jp z,c80_long_overflow
        ld hl,(c80_value)
        ld a,h
        or l
        jp nz,c80_long_overflow
c80_long_in_range:
        ld a,(c80_unsigned_mode)
        cp 5
        jp z,c80_long_to_float
        ld a,(c80_long_negative)
        or a
        jr z,c80_long_emit
        ld hl,0
        ld bc,(c80_value)
        or a
        sbc hl,bc
        ld (c80_value),hl
        ld hl,0
        ld bc,(c80_u32_high)
        sbc hl,bc
        ld (c80_u32_high),hl
c80_long_emit:
        ld hl,c80_long_de_prefix
        call c80_puts
        ret c
        ld a,10
        ld (c80_expr_line_len),a
        ld hl,(c80_u32_high)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld a,l
        call c80_emit_hex_byte
        ret c
        ld hl,c80_long_hl_prefix
        call c80_puts
        ret c
        ld a,10
        ld (c80_expr_line_len),a
        ld hl,(c80_value)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld a,l
        call c80_emit_hex_byte
        ret c
        jp c80_next_token

c80_long_to_float:
        ld hl,(c80_u32_high)
        ld a,h
        or l
        jr nz,c80_float_normalize
        ld hl,(c80_value)
        ld a,h
        or l
        jr nz,c80_float_normalize
        ld hl,0
        ld a,(c80_long_negative)
        or a
        jr z,c80_float_zero_store
        set 7,h
c80_float_zero_store:
        ld (c80_float_high),hl
        jp c80_float_emit

c80_float_normalize:
        ld a,23
        ld (c80_float_exp),a
c80_float_shift:
        ld hl,(c80_u32_high)
        ld a,h
        or a
        jr z,c80_float_shift_left_test
        ld hl,(c80_value)
        ld a,l
        and 1
        jp nz,c80_long_overflow
        ld hl,(c80_u32_high)
        srl h
        rr l
        ld (c80_u32_high),hl
        ld hl,(c80_value)
        rr h
        rr l
        ld (c80_value),hl
        ld a,(c80_float_exp)
        inc a
        ld (c80_float_exp),a
        jp c80_float_shift
c80_float_shift_left_test:
        ld a,l
        cp 0x80
        jr nc,c80_float_normalized
        ld hl,(c80_value)
        add hl,hl
        ld (c80_value),hl
        ld hl,(c80_u32_high)
        adc hl,hl
        ld (c80_u32_high),hl
        ld a,(c80_float_exp)
        dec a
        ld (c80_float_exp),a
        jp c80_float_shift
c80_float_normalized:
        ld a,(c80_float_exp)
        add a,127
        ld h,0
        ld l,a
        ld b,7
c80_float_exp_shift:
        add hl,hl
        djnz c80_float_exp_shift
        ld a,(c80_u32_high)
        and 0x7F
        ld e,a
        ld d,0
        add hl,de
        ld a,(c80_long_negative)
        or a
        jr z,c80_float_high_store
        set 7,h
c80_float_high_store:
        ld (c80_float_high),hl
c80_float_emit:
        ld hl,c80_long_de_prefix
        call c80_puts
        ret c
        ld a,10
        ld (c80_expr_line_len),a
        ld hl,(c80_float_high)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld a,l
        call c80_emit_hex_byte
        ret c
        ld hl,c80_long_hl_prefix
        call c80_puts
        ret c
        ld a,10
        ld (c80_expr_line_len),a
        ld hl,(c80_value)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld a,l
        call c80_emit_hex_byte
        ret c
        jp c80_next_token
c80_long_overflow:
        ld a,C80_ERR_RANGE
        scf
        ret

c80_emit_constant:
        ld a,(hl)
        ld (c80_char_value),a
        ld hl,c80_ld_char_prefix
        call c80_puts
        ret c
        ld a,(c80_char_value)
        call c80_emit_decimal_byte
        ret c
        ld hl,c80_ld_char_suffix
        call c80_puts
        ret c
        xor a
        ret
c80_ld_char_prefix: defb 10
                defm "    LD HL,0"
                defb 10
                defm "    LD L,"
                defb 0
c80_ld_char_suffix: defb 10,0
c80_emit_number:
        call c80_parse_word
        ret c
        ld hl,(c80_value)
        ld a,(c80_unsigned_mode)
        cp 2
        jr z,c80_byte_literal
        cp 6
        jr nz,c80_word_literal
c80_byte_literal:
        ld a,h
        or a
        jp nz,c80_range_error
        jr c80_emit_word
c80_word_literal:
        bit 7,h
        jr z,c80_emit_word
        cp 1
        jr z,c80_unsigned_literal
        call c80_hex_start
        jr nz,c80_signed_literal_limit
c80_unsigned_literal:
        ld a,1
        ld (ct_expr),a
        jr c80_emit_word
c80_signed_literal_limit:
        ld hl,(c80_value)
        ld a,h
        xor 0x80
        or l
        jp nz,c80_range_error
        ld a,(c80_negative_literal)
        or a
        jp z,c80_range_error
c80_emit_word:
        ld hl,c80_ld
        call c80_puts
        ret c
        ld a,10
        ld (c80_expr_line_len),a
        ld a,'0'
        call c80_expr_putc
        ret c
        ld a,'x'
        call c80_expr_putc
        ret c
        ld hl,(c80_value)
        ld a,h
        call c80_emit_hex_byte
        ret c
        ld a,l
        call c80_emit_hex_byte
        ret c
        xor a
        ret

; Z with HL pointing to the digits of a 0x/0X token.
c80_hex_start:
        ld hl,c80_token
        ld a,(hl)
        cp '0'
        ret nz
        inc hl
        ld a,(hl)
        or 0x20
        cp 'x'
        inc hl
        ret
; Return the magnitude in DE:HL and save the low word.
c80_parse_hex:
        ld a,(hl)
        or a
        jp z,c80_syntax
        ld (c80_number_ptr),hl
        ld hl,0
        ld de,0
c80_hex_parse_loop:
        push hl
        ld hl,(c80_number_ptr)
        ld a,(hl)
        inc hl
        ld (c80_number_ptr),hl
        pop hl
        or a
        jr z,c80_hex_parsed
        sub '0'
        jp c,c80_syntax
        cp 10
        jr c,c80_hex_nibble
        and 0xDF
        sub 'A'-'0'-10
        cp 10
        jp c,c80_syntax
        cp 16
        jp nc,c80_syntax
c80_hex_nibble:
        ld b,a
        ld a,d
        and 0xF0
        jp nz,c80_range_error
        ld c,4
c80_hex_scale:
        add hl,hl
        rl e
        rl d
        dec c
        jr nz,c80_hex_scale
        ld a,l
        or b
        ld l,a
        jr c80_hex_parse_loop
c80_hex_parsed:
        ld (c80_value),hl
        ret

c80_puts:
        ld a,(hl)
        or a
        ret z
        push hl
        call ns_write_byte
        pop hl
        ret c
        inc hl
        jr c80_puts
c80_emit_hex_byte:
        push af
        rrca
        rrca
        rrca
        rrca
        and 15
        call c80_emit_hex_digit
        jr c,c80_hex_error
        pop af
        and 15
        jp c80_emit_hex_digit
c80_hex_error:
        pop af
        scf
        ret
c80_emit_hex_digit:
        add a,'0'
        cp '9'+1
        jr c,c80_hex_out
        add a,7
c80_hex_out:
        jp c80_expr_putc

c80_expr_putc:
        ld (c80_char),a
        ld a,(c80_expr_line_len)
        inc a
        jr z,c80_line_overflow
        ld (c80_expr_line_len),a
        ld a,(c80_char)
        jp ns_write_byte
c80_line_overflow:
        ld a,C80_ERR_LINEBUF
        scf
        ret

c80_put_hex_byte:
        push af
        rrca
        rrca
        rrca
        rrca
        call c80_put_hex_nibble
        pop af
        and 15
c80_put_hex_nibble:
        and 15
        add a,'0'
        cp '9'+1
        jr c,c80_put_hex_out
        add a,7
c80_put_hex_out:
        ld e,a
        ld a,SYS_CONSOLE_PUTC
        rst 0x08
        ret

        include "/SRC/APP/COMPILER/IO.INC"
        include "/SRC/APP/COMPILER/C80TYPE.INC"
        include "/SRC/APP/COMPILER/C80EXTRA.INC"
        include "/SRC/APP/COMPILER/C80FLOAT.INC"

; Compact reason printer: one message blob plus a byte-offset table indexed by
; code-70h. Kept small (few symbols) so self-assembling C80 stays within ASM's
; symbol pool.  Each string already begins with ": ".
c80_reason:                     ; A = error code, prints ": reason"
        cp 0x22
        jr z,c80_rz_io
        sub 0x70
        cp 9
        jr nc,c80_rz_generic
        ld hl,c80_off
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        jr c80_rz_have
c80_rz_generic:
        xor a
        jr c80_rz_have
c80_rz_io:
        ld a,95
c80_rz_have:
        ld l,a
        ld h,0
        ld de,c80_msgs
        add hl,de
        ld a,SYS_CONSOLE_PUTS
        rst 0x08
        ret
c80_off:
        defb 8,0,0,0,20,29,41,56,72
c80_msgs:
        defm ": error"
        defb 0
        defm ": arguments"
        defb 0
        defm ": syntax"
        defb 0
        defm ": bad token"
        defb 0
        defm ": out of range"
        defb 0
        defm ": line too long"
        defb 0
        defm ": unterminated comment"
        defb 0
        defm ": I/O error"
        defb 0

c80_int:        defb 'i','n','t',0
c80_main:       defb 'm','a','i','n',0
c80_if_kw:      defb 'i','f',0
c80_for_kw:     defb 'f','o','r',0
c80_else_kw:    defb 'e','l','s','e',0
c80_while_kw:   defb 'w','h','i','l','e',0
c80_break_kw:   defb 'b','r','e','a','k',0
c80_continue_kw: defb 'c','o','n','t','i','n','u','e',0
c80_void:       defb 'v','o','i','d',0
c80_return:     defb 'r','e','t','u','r','n',0
c80_unsigned:   defb 'u','n','s','i','g','n','e','d',0
c80_char_kw:    defb 'c','h','a','r',0
c80_long_kw:    defb 'l','o','n','g',0
c80_double_kw:  defb 'd','o','u','b','l','e',0
c80_float_kw:   defb 'f','l','o','a','t',0
c80_short_kw:   defb 's','h','o','r','t',0
c80_const_kw:   defb 'c','o','n','s','t',0
c80_static_kw:  defb 's','t','a','t','i','c',0
c80_extern_kw:  defb 'e','x','t','e','r','n',0
c80_long_de_prefix: defb 10
                defm "    LD DE,0x"
                defb 0
c80_long_hl_prefix: defb 10
                defm "    LD HL,0x"
                defb 0
c80_bss_section: defb 10
                defm "SECTION BSS"
                defb 10,0
c80_local_label_prefix: defm "C80_F",0
c80_local_label_middle: defm "_L",0
c80_switch_kw: defb 's','w','i','t','c','h',0
c80_case_kw:   defb 'c','a','s','e',0
c80_default_kw: defb 'd','e','f','a','u','l','t',0
c80_static_global_prefix: defm "C80_G",0
c80_static_guard_bss: defm 10,"SECTION BSS",10,0
c80_static_guard_alloc: defm "_INIT: DS 1",10,"SECTION CODE",10,"    LD A,(",0
c80_static_guard_test: defm "_INIT)",10,"    OR A",10,"    JP NZ,",0
c80_static_guard_skip: defm "_READY",10,0
c80_static_guard_set: defm 10,"    LD A,1",10,"    LD (",0
c80_static_guard_store: defm "_INIT),A",10,0
c80_static_guard_label: defm "_READY:",10,0
c80_store_word_prefix: defb 10
                defm "    LD ("
                defb 0
c80_store_word_suffix: defm "),HL",10,0
c80_store_char_prefix: defb 10
                defm "    LD A,L"
                defb 10
                defm "    LD ("
                defb 0
c80_store_char_suffix: defm "),A",10,0
c80_store_high_prefix: defb 10
                defm "    LD ("
                defb 0
c80_store_high_suffix: defm "+2),DE",10,0
c80_load_word_prefix: defb 10
                defm "    LD HL,("
                defb 0
c80_load_word_suffix: defm ")",10,0
c80_load_char_prefix: defb 10
                defm "    LD A,("
                defb 0
c80_load_char_suffix: defm ")",10,"    LD L,A",10,"    LD H,0",10,0
c80_load_high_prefix: defb 10
                defm "    LD DE,("
                defb 0
c80_load_high_suffix: defm "+2)",10,0
c80_extern_out: defm "EXTERN ",0
c80_public_out: defm "PUBLIC ",0
c80_newline: defb 10,0
c80_global_colon: defb ':',0
c80_data_section: defm "SECTION DATA",10,0
c80_data_word:  defm " DW ",0
c80_data_byte:  defm " DB ",0
c80_data_end:   defb 10
                defm "SECTION CODE"
                defb 10,0
c80_push_hl:    defb 10
                defm "    PUSH HL"
                defb 10,0
c80_compare_hl_de: defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    OR A"
                defb 10
                defm "    SBC HL,DE"
                defb 10,0
c80_compare_signed: defm 10,"    EX DE,HL",10,"    POP HL",10,"    CALL C80_CMPS16",10,0
c80_cmp_long_pair: defm 10,"    POP BC",10,"    EX (SP),HL",10,0
c80_cmp_long_left_i: defm "    LD A,B",10,"    ADD A,A",10,"    SBC A,A",10,"    LD H,A",10,"    LD L,A",10,0
c80_cmp_long_left_u: defm "    LD HL,0",10,0
c80_cmp_long_call: defm "    CALL C80_CMPS16",10,"    POP HL",10,"    CALL Z,C80_CMPLOW",10,0
c80_cmp_runtime: defm 10,"C80_CMPS16:",10
                defm "    LD A,H",10,"    XOR 128",10,"    LD H,A",10
                defm "    LD A,D",10,"    XOR 128",10,"    LD D,A",10
                defm "C80_CMPU16:",10,"    OR A",10,"    SBC HL,DE",10,"    RET",10
                defm "C80_CMPLOW:",10,"    EX DE,HL",10,"    LD H,B",10,"    LD L,C",10
                defm "    JR C80_CMPU16",10,0
c80_add_hl_de:  defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    ADD HL,DE"
                defb 10,0
c80_sub_hl_de:  defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    OR A"
                defb 10
                defm "    SBC HL,DE"
                defb 10,0
c80_mul_call:   defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_MUL16"
                defb 10,0
c80_div_call:   defm 10,"    EX DE,HL",10,"    POP HL",10,"    CALL C80_DIV16",10,0
c80_udiv_call:  defm 10,"    EX DE,HL",10,"    POP HL",10,"    CALL C80_UDIV16",10,0
c80_remainder_result: defm "    EX DE,HL",10,0
c80_band_call:  defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_BAND16"
                defb 10,0
c80_bor_call:   defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_BOR16"
                defb 10,0
c80_bxor_call:  defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_BXOR16"
                defb 10,0
c80_bnot_call:  defb 10
                defm "    CALL C80_BNOT16"
                defb 10,0
c80_logical_jp_z:  defm "    JP Z,",0
c80_logical_jp_nz: defm "    JP NZ,",0
c80_shl_call:   defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_SHL16"
                defb 10,0
c80_shr_call:   defb 10
                defm "    EX DE,HL"
                defb 10
                defm "    POP HL"
                defb 10
                defm "    CALL C80_SHR16"
                defb 10,0
c80_sar_call:   defm 10,"    EX DE,HL",10,"    POP HL",10,"    CALL C80_SAR16",10,0
c80_lnot_call:  defm 10,"    CALL C80_LNOT16",10,0
c80_truth_call: defm 10,"    CALL C80_TRUTH16",10,0
c80_negate_hl:  defb 10
                defm "    XOR A"
                defb 10
                defm "    SUB L"
                defb 10
                defm "    LD L,A"
                defb 10
                defm "    LD A,0"
                defb 10
                defm "    SBC A,H"
                defb 10
                defm "    LD H,A"
                defb 10,0
c80_runtime_mul: defb 10
                defm "C80_MUL16:"
                defb 10
                defm "    PUSH BC"
                defb 10
                defm "    PUSH HL"
                defb 10
                defm "    POP BC"
                defb 10
                defm "    LD HL,0"
                defb 10
                defm "    LD A,16"
                defb 10
                defm "C80_MUL16_LOOP:"
                defb 10
                defm "    BIT 0,E"
                defb 10
                defm "    JR Z,C80_MUL16_SKIP"
                defb 10
                defm "    ADD HL,BC"
                defb 10
                defm "C80_MUL16_SKIP:"
                defb 10
                defm "    SRL D"
                defb 10
                defm "    RR E"
                defb 10
                defm "    SLA C"
                defb 10
                defm "    RL B"
                defb 10
                defm "    DEC A"
                defb 10
                defm "    JR NZ,C80_MUL16_LOOP"
                defb 10
                defm "    POP BC"
                defb 10
                defm "    RET"
                defb 10,0
; Dividend HL, divisor DE. Return quotient HL and remainder DE.
c80_runtime_div: defm 10,"C80_DIV16:",10
                defm "    LD A,H",10,"    PUSH AF",10,"    XOR D",10,"    PUSH AF",10
                defm "    BIT 7,D",10,"    JR Z,C80_DIV_LEFT",10
                defm "    EX DE,HL",10,"    CALL C80_DIV_NEG",10,"    EX DE,HL",10
                defm "C80_DIV_LEFT:",10,"    BIT 7,H",10,"    CALL NZ,C80_DIV_NEG",10
                defm "    CALL C80_UDIV16",10,"    POP AF",10,"    CALL M,C80_DIV_NEG",10
                defm "    POP AF",10,"    OR A",10,"    RET P",10
                defm "    EX DE,HL",10,"    CALL C80_DIV_NEG",10,"    EX DE,HL",10,"    RET",10
                defm "C80_DIV_NEG:",10,"    XOR A",10,"    SUB L",10,"    LD L,A",10
                defm "    LD A,0",10,"    SBC A,H",10,"    LD H,A",10,"    RET",10
                defm "C80_UDIV16:",10,"    LD A,D",10,"    OR E",10,"    JR Z,C80_DIV_ZERO",10
                defm "    LD BC,0",10,"    LD A,16",10
                defm "C80_DIV_LOOP:",10,"    ADD HL,HL",10,"    RL C",10,"    RL B",10
                defm "    PUSH HL",10,"    LD H,B",10,"    LD L,C",10,"    OR A",10
                defm "    SBC HL,DE",10,"    JR C,C80_DIV_SKIP",10
                defm "    LD B,H",10,"    LD C,L",10,"    POP HL",10,"    INC HL",10
                defm "    JR C80_DIV_NEXT",10
                defm "C80_DIV_SKIP:",10,"    POP HL",10
                defm "C80_DIV_NEXT:",10,"    DEC A",10,"    JR NZ,C80_DIV_LOOP",10
                defm "    LD D,B",10,"    LD E,C",10,"    RET",10
                defm "C80_DIV_ZERO:",10,"    LD HL,0",10,"    RET",10,0
c80_runtime_band: defb 10
                defm "C80_BAND16:"
                defb 10
                defm "    LD A,L"
                defb 10
                defm "    AND E"
                defb 10
                defm "    LD L,A"
                defb 10
                defm "    LD A,H"
                defb 10
                defm "    AND D"
                defb 10
                defm "    LD H,A"
                defb 10
                defm "    RET"
                defb 10,0
c80_runtime_bor: defb 10
                defm "C80_BOR16:"
                defb 10
                defm "    LD A,L"
                defb 10
                defm "    OR E"
                defb 10
                defm "    LD L,A"
                defb 10
                defm "    LD A,H"
                defb 10
                defm "    OR D"
                defb 10
                defm "    LD H,A"
                defb 10
                defm "    RET"
                defb 10,0
c80_runtime_bxor: defb 10
                defm "C80_BXOR16:"
                defb 10
                defm "    LD A,L"
                defb 10
                defm "    XOR E"
                defb 10
                defm "    LD L,A"
                defb 10
                defm "    LD A,H"
                defb 10
                defm "    XOR D"
                defb 10
                defm "    LD H,A"
                defb 10
                defm "    RET"
                defb 10,0
c80_runtime_bnot: defb 10
                defm "C80_BNOT16:"
                defb 10
                defm "    LD A,L"
                defb 10
                defm "    CPL"
                defb 10
                defm "    LD L,A"
                defb 10
                defm "    LD A,H"
                defb 10
                defm "    CPL"
                defb 10
                defm "    LD H,A"
                defb 10
                defm "    RET"
                defb 10,0
c80_runtime_lnot: defm 10,"C80_LNOT16:",10
                defm "    LD A,H",10,"    OR L",10,"    LD HL,0",10
                defm "    RET NZ",10,"    INC HL",10,"    RET",10
                defm "C80_TRUTH16:",10
                defm "    LD A,H",10,"    OR L",10,"    LD HL,0",10
                defm "    RET Z",10,"    INC HL",10,"    RET",10,0
; Shift helpers take the value in HL and the full 16-bit count in DE.
c80_runtime_shl: defm 10,"C80_SHL16:",10
                defm "    LD A,D",10,"    OR A",10,"    JR NZ,C80_SHIFT_ZERO",10
                defm "    LD A,E",10,"    CP 16",10,"    JR NC,C80_SHIFT_ZERO",10
                defm "    OR A",10,"    RET Z",10
                defm "C80_SHL_LOOP:",10,"    ADD HL,HL",10
                defm "    DEC E",10,"    JR NZ,C80_SHL_LOOP",10,"    RET",10,0
c80_runtime_shr: defm 10,"C80_SAR16:",10
                defm "    LD A,H",10,"    AND 0x80",10,"    JR C80_SHR_CHECK",10
                defm "C80_SHR16:",10,"    XOR A",10
                defm "C80_SHR_CHECK:",10,"    PUSH BC",10,"    LD B,A",10
                defm "    LD A,D",10,"    OR A",10,"    JR NZ,C80_SHR_ZERO",10
                defm "    LD A,E",10,"    CP 16",10,"    JR NC,C80_SHR_ZERO",10
                defm "    OR A",10,"    JR Z,C80_SHR_DONE",10
                defm "C80_SHR_LOOP:",10,"    SRL H",10,"    RR L",10
                defm "    LD A,H",10,"    OR B",10,"    LD H,A",10
                defm "    DEC E",10,"    JR NZ,C80_SHR_LOOP",10
                defm "C80_SHR_DONE:",10,"    POP BC",10,"    RET",10
                defm "C80_SHR_ZERO:",10,"    POP BC",10
                defm "C80_SHIFT_ZERO:",10,"    LD HL,0",10,"    RET",10,0
c80_header:     defm "SECTION CODE",10,0
c80_main_function_label: defm "PUBLIC _C_MAIN",10,"_C_MAIN:",10,0
c80_main_call:  defm "    CALL _C_MAIN",10,0
c80_if_test_text: defb 10
                defm "    LD A,H",10,"    OR L",10,"    JP Z,C80_I",0
c80_if_test_not_equal_text: defb 10
                defm "    LD A,H",10,"    OR L",10,"    JP NZ,C80_I",0
c80_if_else_suffix: defm "_ELSE",10,0
c80_if_label_prefix: defm "C80_I",0
c80_if_else_label_suffix: defm "_ELSE:",10,0
c80_if_jump_prefix: defm "    JP C80_I",0
c80_if_end_suffix: defm "_END",10,0
c80_if_end_label_suffix: defm "_END:",10,0
c80_bool_zero: defm "    LD HL,0",10,0
c80_bool_inc: defm "    INC HL",10,0
c80_bool_jp_nz: defm "    JP NZ,",0
c80_bool_jp_z: defm "    JP Z,",0
c80_bool_jp_nc: defm "    JP NC,",0
c80_bool_jp_c: defm "    JP C,",0
c80_bool_label_prefix: defm "C80_B",0
c80_bool_label_suffix: defm "_END:",10,0
c80_cond_true_suffix: defm "_TRUE",0
c80_cond_true_label_suffix: defm "_TRUE:",10,0
c80_cond_end_suffix: defm "_END",0
c80_bool_jp: defm "    JP ",0
c80_loop_prefix: defm "C80_W",0
c80_loop_test_suffix: defm "_TEST:",10,0
c80_loop_test_jump_suffix: defm "_TEST",10,0
c80_loop_end_label_suffix: defm "_END:",10,0
c80_loop_increment_label_suffix: defm "_INC:",10,0
c80_loop_body_label_suffix: defm "_BODY:",10,0
c80_loop_body_jump_suffix: defm "_BODY",10,0
c80_loop_increment_jump_suffix: defm "_INC",10,0
c80_loop_false_z: defb 10
                defm "    LD A,H",10,"    OR L",10
                defm "    JP Z,C80_W"
                defb 0
c80_loop_false_nz: defb 10
                defm "    LD A,H",10,"    OR L",10
                defm "    JP NZ,C80_W"
                defb 0
c80_loop_end_suffix: defm "_END",10,0
c80_loop_jump_prefix: defm "    JP C80_W",0
c80_switch_jump_prefix: defb 10
                defm "    JP C80_SW"
                defb 0
c80_switch_dispatch_suffix: defm "_DISP",10,0
c80_switch_dispatch_label_prefix: defb 10
                defm "C80_SW"
                defb 0
c80_switch_dispatch_label_suffix: defm "_DISP:",10,0
c80_switch_label_end: defm ":",10,0
c80_switch_end_jump_suffix: defm "_END",10,0
c80_switch_end_label_prefix: defm "C80_SW",0
c80_switch_end_label_suffix: defm "_END:",10,0
c80_switch_case_label_prefix: defb 10
                defm "C80_SW"
                defb 0
c80_switch_case_label_mid: defm "_CASE",0
c80_switch_default_label_prefix: defm "C80_SW",0
c80_switch_default_label_suffix: defm "_DEFAULT:",10,0
c80_switch_case_jump_prefix: defm "    JP Z,C80_SW",0
c80_switch_default_jump_suffix: defm "_DEFAULT",10,0
c80_switch_case_value_prefix: defm "    LD DE,0x",0
c80_switch_subtract: defm 10,"    OR A",10,"    SBC HL,DE",10,0
c80_call_prefix: defm "    CALL ",0
c80_for_true:   defb 10
                defm "    LD HL,1"
                defb 10,0
c80_code_section: defm "SECTION CODE",10,0
c80_param_address_prefix: defm "    LD HL,",0
c80_param_address_suffix: defm 10,"    ADD HL,SP",10,0
c80_param_ix_suffix: defm 10,"    PUSH IX",10,"    POP DE",10,"    ADD HL,DE",10,0
c80_param_word_load: defm "    LD E,(HL)",10,"    INC HL",10,"    LD D,(HL)",10,"    EX DE,HL",10,0
c80_param_char_load: defm "    LD A,(HL)",10,"    LD L,A",10,"    LD H,0",10,0
c80_pop_bc:     defm "    POP BC",10,0
c80_ld:         defb 10,' ',' ',' ',' ','L','D',' ','H','L',',',0
c80_ld_zero:    defb 10
                defm "    LD HL,0"
                defb 10,0
c80_ld_de_zero: defb 10
                defm "    LD DE,0"
                defb 10,0
c80_ok:         defb 'C','8','0',' ','O','K',13,10,0
c80_error:      defb 'C','8','0',' ','e','r','r','o','r',' ','$',0
c80_crlf:       defb 13,10,0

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
ns_args                 equ ns_state+NS_STATE_BYTES
ns_input_buffer         equ ns_args+64
ns_output_buffer        equ ns_input_buffer+512
c80_state               equ ns_output_buffer+512
c80_fn_storage          equ c80_state
c80_param_decl          equ c80_state+1
c80_token_len           equ c80_state+2
c80_param_mask          equ c80_state+3
c80_digit               equ c80_state+4
c80_token               equ c80_state+5
c80_expected            equ c80_state+125
c80_value               equ c80_state+127
c80_number_ptr          equ c80_state+129
c80_negative_literal    equ c80_state+131
c80_char                equ c80_state+133
c80_expect_value        equ c80_state+135
c80_expr_depth          equ c80_state+136
c80_expr_line_len       equ c80_state+137
c80_unsigned_mode       equ c80_state+174
c80_u32_high            equ c80_state+175
c80_u32_twice           equ c80_state+177
c80_u32_four            equ c80_state+181
c80_long_negative       equ c80_state+185
c80_float_exp           equ c80_state+186
c80_float_high          equ c80_state+187
c80_return_type         equ c80_state+189
c80_var_count           equ c80_state+190
c80_current_index       equ c80_state+191
c80_var_types           equ c80_var_types_new
c80_var_flags           equ c80_var_flags_new
c80_var_names           equ c80_var_names_new
c80_var_ptr             equ c80_state+752
c80_lvalue_index        equ c80_state+754
c80_lvalue_mode         equ c80_state+755
c80_decl_flags          equ c80_state+756
c80_global_count        equ c80_state+790
c80_global_index        equ c80_state+791
c80_global_types        equ c80_state+792
c80_global_flags        equ c80_state+800
c80_global_names        equ c80_state+808
c80_global_ptr          equ c80_state+1072
c80_current_scope       equ c80_state+1074
c80_lvalue_scope        equ c80_state+1075
c80_global_redecl_only  equ c80_state+1076
c80_function_index      equ c80_state+1077
c80_function_type       equ c80_state+1078
c80_function_name       equ c80_state+1080
c80_global_delim        equ c80_state+1113
c80_body_seen           equ c80_state+1114
c80_branch_mode         equ c80_state+1115
c80_if_depth            equ c80_state+1116
c80_if_counter          equ c80_state+1117
c80_if_ids              equ c80_state+1118
c80_if_parent           equ c80_state+1126
c80_if_invert           equ c80_state+1134
c80_param_count         equ c80_state+1135
c80_param_loop_index    equ c80_state+1136
c80_call_frame          equ c80_state+1137
c80_call_depth          equ c80_state+1138
c80_call_counts         equ c80_state+1139
c80_call_names          equ c80_state+1147
c80_func_names          equ c80_state+1435
c80_loop_depth          equ c80_state+1715
c80_loop_counter        equ c80_state+1716
c80_loop_ids            equ c80_state+1717
c80_loop_parent         equ c80_state+1725
c80_loop_inverts        equ c80_state+1733
c80_loop_types          equ c80_state+1741
c80_for_delim           equ c80_state+1749
c80_condition_delim     equ c80_state+1750
c80_var_scopes          equ c80_var_scopes_new
c80_scope_depth         equ c80_state+1767
c80_scope_temp          equ c80_state+1768
c80_branch_depth        equ c80_state+1769
c80_branch_parents      equ c80_state+1770
c80_branch_scope_base   equ c80_state+1778
c80_compare_kind        equ c80_state+1786
c80_cond_counter        equ c80_state+1751
c80_cond_id             equ c80_state+1753
c80_switch_active       equ c80_state+1789
c80_switch_counter      equ c80_state+1790
c80_switch_id           equ c80_state+1791
c80_switch_depth        equ c80_state+1792
c80_switch_loop_base    equ c80_state+1793
c80_switch_scope        equ c80_state+1794
c80_switch_case_count   equ c80_state+1795
c80_switch_case_index   equ c80_state+1796
c80_switch_has_default  equ c80_state+1797
c80_switch_case_values  equ c80_state+1798
c80_switch_temp_value   equ c80_state+1814
c80_case_negative       equ c80_state+1816
c80_lvalue_global       equ c80_state+1817
c80_char_value          equ c80_state+1818
c80_string_buffer       equ c80_state+1819
c80_string_label        equ c80_state+1852
ct_state                equ c80_state+1853
ce_state                equ ct_end
c80_line                equ cg_end
c80_path                equ c80_line + 2
ns_bss_end              equ c80_path + 64
C80_STATE_SIZE          equ ns_bss_end-c80_state
