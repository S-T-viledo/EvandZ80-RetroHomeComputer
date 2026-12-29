; Assembly-native assembler: raw or relocatable Z8OB.
; RUN ASM.ZE source.asm output.bin
; RUN ASM.ZE source.asm output.obj -o
;
; Pass 1 reads the source sequentially, assigns labels and counts bytes.
; Pass 2 closes/reopens the input, encodes the same source and streams raw
; bytes/records to output. Independent LINK owns Z8AP/Z8OS headers and CRCs.
;
; Supported in this stage:
;   ORG, DB/DW/DM/DS and DEF aliases, labels, known EQU
;   documented base/CB/ED instruction families, DD/FD pair and displacement
;   forms (including indexed CB); no macros or undocumented registers.
; INCLUDE/PHASE/IF and -o relocatable Z8OB output are supported.
;
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        org     APP_LOAD_BASE

NA_ERR_ARGS             equ 0x70
NA_ERR_SIZE             equ 0x71
NA_ERR_SHORT_WRITE      equ 0x73
NA_ERR_SYNTAX           equ 0x74
NA_ERR_LINE             equ 0x75
NA_ERR_NUMBER           equ 0x76
NA_ERR_STACK            equ 0x77
NA_ERR_UNDEFINED        equ 0x78
NA_ERR_DUPLICATE        equ 0x79
NA_ERR_SYMBOL_SPACE     equ 0x7A
NA_ERR_RANGE            equ 0x7E
NA_ERR_UNSUPPORTED      equ 0x7F
NA_ERR_PHASE            equ 0x80

NF_OR                   equ 1
NF_XOR                  equ 2
NF_AND                  equ 3
NF_EQ                   equ 4
NF_NE                   equ 5
NF_LT                   equ 6
NF_LE                   equ 7
NF_GT                   equ 8
NF_GE                   equ 9
NF_SHL                  equ 10
NF_SHR                  equ 11
NF_ADD                  equ 12
NF_SUB                  equ 13
NF_MUL                  equ 14
NF_DIV                  equ 15
NF_MOD                  equ 16
NF_OPEN                 equ 17
NF_POS                  equ 18
NF_NEG                  equ 19
NF_NOT                  equ 20
NF_TOKEN_VALUE          equ 32
NF_TOKEN_NAME           equ 33
NF_CLOSE                equ 34
NF_STACK_SIZE           equ 32
NF_SYMBOL_BYTES         equ 32512
NF_APPLY_ROUTINE        equ asm_apply_expression
NF_PC_UPPER             equ asm_pc_upper
NF_READ_ROUTINE         equ asm_source_byte
NF_LEX_META_CLEAR       equ ao_clear_meta
NF_PC_META              equ ao_pc_meta
NF_META_PUSH            equ ao_push_meta
NF_META_POP             equ ao_pop_meta
NF_META_RESULT          equ ao_result_meta
NF_LOW                  equ 21
NF_HIGH                 equ 22
NS_ERR_ARGS             equ NA_ERR_ARGS
NS_ERR_SIZE             equ NA_ERR_SIZE
NS_ERR_SHORT_WRITE      equ NA_ERR_SHORT_WRITE
NF_ERR_SYNTAX           equ NA_ERR_SYNTAX
NF_ERR_LINE             equ NA_ERR_LINE
NF_ERR_NUMBER           equ NA_ERR_NUMBER
NF_ERR_STACK            equ NA_ERR_STACK
NF_ERR_UNDEFINED        equ NA_ERR_UNDEFINED
NF_ERR_DIV_ZERO         equ 0x7B
NF_ERR_ASCII            equ 0x7C
NF_ERR_NAME             equ 0x7D

asm_entry:
        xor     a
        ld      hl, ns_code_end
        ld      (hl), a
        ld      de, ns_code_end + 1
        ld      bc, ns_bss_end - ns_code_end - 1
        ldir
        ld      hl, nf_symbols
        ld      (nf_symbol_end), hl
        ld      hl, APP_LOAD_BASE
        ld      (nf_pc), hl
        ld      a, SYS_FS_GET_CWD
        rst     0x08
        jp      c, asm_failed
        ld      (ns_cwd), hl
        ld      hl, ns_args
        ld      bc, 64
        ld      a, SYS_APP_GET_ARGS
        rst     0x08
        jp      c, asm_failed
        call    asm_parse_args
        jp      c, asm_failed

        xor     a
        ld      (asm_pass), a
        ld      a, 16
        ld      (asm_sweeps_left), a
asm_scan_again:
        call    asm_reset_pass
        call    asm_source_open_root
        jp      c, asm_failed
asm_pass1_line:
        call    asm_read_source_line
        jr      c, asm_pass1_end
        call    asm_process_line
        jp      c, asm_failed
        jr      asm_pass1_line
asm_pass1_end:
        or      a
        jp      nz, asm_failed
        call    ns_close_input
        jp      c, asm_failed
        call    asm_check_structure
        jp      c, asm_failed
        ld      a, (asm_pass)
        or      a
        jr      z, asm_scan_first_crc
        ld      hl, (asm_source_crc)
        ld      de, (asm_saved_source_crc)
        or      a
        sbc     hl, de
        jp      nz, asm_phase_error
        ld      hl, (asm_changes)
        ld      a, h
        or      l
        jr      nz, asm_scan_resolve
        ld      hl, (asm_unknowns)
        ld      a, h
        or      l
        jp      nz, asm_undefined_failure
        jr      asm_scan_ready
asm_scan_first_crc:
        ld      hl, (asm_source_crc)
        ld      (asm_saved_source_crc), hl
asm_scan_resolve:
        ld      a, (asm_sweeps_left)
        dec     a
        ld      (asm_sweeps_left), a
        jp      z, asm_phase_error
        ld      a, 1
        ld      (asm_pass), a
        jr      asm_scan_again
asm_scan_ready:
        call    ao_save_sizes
        ld      hl, (nf_pc)
        ld      (asm_final_pc), hl
        ld      hl, (asm_pc_upper)
        ld      (asm_final_pc_upper), hl
        ld      hl, (asm_bytes)
        ld      (asm_final_bytes), hl
        ld      hl, (asm_source_crc)
        ld      (asm_saved_source_crc), hl
        ld      a, 2
        ld      (asm_pass), a
        call    asm_reset_pass
        call    ns_create_output
        jp      c, asm_failed
        call    ao_begin
        jp      c, asm_failed
        call    asm_source_open_root
        jp      c, asm_failed
asm_pass2_line:
        call    asm_read_source_line
        jr      c, asm_pass2_end
        call    asm_process_line
        jp      c, asm_failed
        jr      asm_pass2_line
asm_pass2_end:
        or      a
        jp      nz, asm_failed
        call    ns_close_input
        jp      c, asm_failed
        call    asm_check_structure
        jp      c, asm_failed
        ld      hl, (nf_pc)
        ld      de, (asm_final_pc)
        or      a
        sbc     hl, de
        jp      nz, asm_phase_error
        ld      hl, (asm_pc_upper)
        ld      de, (asm_final_pc_upper)
        or      a
        sbc     hl, de
        jp      nz, asm_phase_error
        ld      hl, (asm_bytes)
        ld      de, (asm_final_bytes)
        or      a
        sbc     hl, de
        jp      nz, asm_phase_error
        ld      hl, (asm_source_crc)
        ld      de, (asm_saved_source_crc)
        or      a
        sbc     hl, de
        jp      nz, asm_phase_error
        call    ao_end
        jp      c, asm_failed
        call    ns_finish_output
        jp      c, asm_failed
        ld      hl, asm_ok_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      e, 0
        jr      asm_exit
asm_phase_error:
        ld      a, NA_ERR_PHASE
        jr      asm_failed
asm_undefined_failure:
        ld      a, NA_ERR_UNDEFINED
asm_failed:
        ld      (ns_error), a
        call    ns_abort
        ld      hl, asm_error_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        call    asm_hex_byte
        ld      e, ':'
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      a, (nf_line_number + 1)
        call    asm_hex_byte
        ld      a, (nf_line_number)
        call    asm_hex_byte
        ld      e, ' '
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      hl, asm_source_path
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      hl, te_sep
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        call    te_print_reason
        ld      hl, asm_crlf
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        ld      e, a
asm_exit:
        ld      a, SYS_APP_EXIT_STATUS
        rst     0x08
        jp      asm_exit

asm_reset_pass:
        ld      hl, 0
        ld      (nf_line_number), hl
        ld      (asm_bytes), hl
        ld      (asm_pc_upper), hl
        ld      (asm_changes), hl
        ld      (asm_unknowns), hl
        ld      (asm_phase_active), hl
        ld      (asm_if_depth), hl
        xor     a
        ld      (nf_skip_lf), a
        ld      (asm_org_seen), a
        ld      (asm_if_skipping), a
        ld      hl, APP_LOAD_BASE
        ld      (nf_pc), hl
        ld      hl, 0xFFFF
        ld      (asm_source_crc), hl
        ld      (ns_crc), hl
        call    ao_reset
        call    asm_clear_seen
        ret

asm_hex_byte:
        push    af
        rrca
        rrca
        rrca
        rrca
        and     15
        call    asm_hex_digit
        pop     af
        and     15
asm_hex_digit:
        add     a, '0'
        cp      '9' + 1
        jr      c, asm_hex_emit
        add     a, 7
asm_hex_emit:
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ret

asm_parse_args:
        ld      hl, ns_args
        call    asm_arg_token
        jr      c, asm_bad_args
        ld      (ns_input_path), de
        call    asm_arg_token
        jr      c, asm_bad_args
        ld      (ns_output_path), de
        call    asm_arg_token
        jr      c, asm_args_done
        ld      a, (de)
        cp      '-'
        jr      nz, asm_bad_args
        inc     de
        ld      a, (de)
        and     0xDF
        cp      'O'
        jr      nz, asm_bad_args
        inc     de
        ld      a, (de)
        or      a
        jr      nz, asm_bad_args
        call    asm_arg_token
        jr      nc, asm_bad_args
        ld      a, 1
        ld      (ao_mode), a
asm_args_done:
        xor     a
        ret
asm_bad_args:
        ld      a, NA_ERR_ARGS
        scf
        ret
asm_arg_token:
        ld      a, (hl)
        or      a
        jr      z, asm_arg_end
        cp      ' '
        jr      z, asm_arg_skip
        cp      9
        jr      nz, asm_arg_start
asm_arg_skip:
        inc     hl
        jr      asm_arg_token
asm_arg_start:
        ld      d, h
        ld      e, l
asm_arg_scan:
        ld      a, (hl)
        or      a
        ret     z
        cp      ' '
        jr      z, asm_arg_split
        cp      9
        jr      z, asm_arg_split
        inc     hl
        jr      asm_arg_scan
asm_arg_split:
        xor     a
        ld      (hl), a
        inc     hl
        ret
asm_arg_end:
        scf
        ret

        include "/SRC/APP/COMPILER/IO.INC"
        include "/SRC/APP/COMPILER/LINE.INC"
        include "/SRC/APP/COMPILER/LEX.INC"
        include "/SRC/APP/COMPILER/EXPR.INC"
        include "/SRC/APP/COMPILER/MATH.INC"
        include "/SRC/APP/COMPILER/SYMBOLS.INC"
        include "/SRC/APP/COMPILER/ENCODE.INC"
        include "/SRC/APP/COMPILER/INSN.INC"
        include "/SRC/APP/COMPILER/OPERAND.INC"
        include "/SRC/APP/COMPILER/INDEXED.INC"
        include "/SRC/APP/COMPILER/TABLES.INC"
        include "/SRC/APP/COMPILER/SOURCE.INC"
        include "/SRC/APP/COMPILER/DIRECT.INC"
        include "/SRC/APP/COMPILER/OBJEXPR.INC"
        include "/SRC/APP/COMPILER/OBJWRITE.INC"
        include "/SRC/APP/COMPILER/ERRMSG.INC"

te_table:
        defb    0x70
        defw    te_args
        defb    0x71
        defw    te_size
        defb    0x73
        defw    te_write
        defb    0x74
        defw    te_syntax
        defb    0x75
        defw    te_line
        defb    0x76
        defw    te_number
        defb    0x77
        defw    te_stack
        defb    0x78
        defw    te_undef
        defb    0x79
        defw    te_duplicate
        defb    0x7A
        defw    te_space
        defb    0x7B
        defw    te_divzero
        defb    0x7C
        defw    te_ascii
        defb    0x7D
        defw    te_name
        defb    0x7E
        defw    te_range
        defb    0x7F
        defw    te_unsupported
        defb    0x80
        defw    te_phase
        defb    0x82
        defw    te_path
        defb    0x83
        defw    te_depth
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

asm_ok_text:
        defm    "ASM OK"
        defb    13, 10, 0
asm_error_text:
        defm    "ASM error $"
        defb    0
asm_crlf:
        defb    13, 10, 0

; Stream state required by stream_io.inc.
ns_code_end:
ns_state                equ ns_code_end
ns_cwd                  equ ns_state
ns_input_open           equ ns_state + 2
ns_output_open          equ ns_state + 3
ns_input_ptr            equ ns_state + 4
ns_input_left           equ ns_state + 6
ns_output_count         equ ns_state + 8
ns_input_path           equ ns_state + 10
ns_output_path          equ ns_state + 12
ns_error                equ ns_state + 14
ns_crc                  equ ns_state + 16
NS_STATE_BYTES          equ 18
ns_args                 equ ns_state + NS_STATE_BYTES
ns_input_buffer         equ ns_args + 64
ns_output_buffer        equ ns_input_buffer + 512

; Front-end state used by front_line/front_lex/front_expr/front_math.
nf_state                equ ns_output_buffer + 512
nf_line_number          equ nf_state
nf_line_length          equ nf_state + 2
nf_skip_lf              equ nf_state + 4
nf_cursor               equ nf_state + 5
nf_pc                   equ nf_state + 7
nf_name_length          equ nf_state + 9
nf_define_length        equ nf_state + 10
nf_define_flag          equ nf_state + 11
nf_symbol_end           equ nf_state + 12
nf_value_count          equ nf_state + 14
nf_operator_count       equ nf_state + 15
nf_expected             equ nf_state + 16
nf_incoming             equ nf_state + 17
nf_apply_op             equ nf_state + 18
nf_base                 equ nf_state + 19
nf_number_end           equ nf_state + 20
nf_digit                equ nf_state + 22
nf_bits                 equ nf_state + 23
nf_sign                 equ nf_state + 24
nf_output_bytes         equ nf_state + 25
NF_STATE_BYTES          equ 27
nf_line                 equ nf_state + NF_STATE_BYTES
nf_name                 equ nf_line + 256
nf_define_name          equ nf_name + 64
nf_value                equ nf_define_name + 64
nf_lhs                  equ nf_value + 4
nf_rhs                  equ nf_lhs + 4
nf_result               equ nf_rhs + 4
nf_values               equ nf_result + 4
nf_operators            equ nf_values + NF_STACK_SIZE * 4
nf_symbols              equ nf_operators + NF_STACK_SIZE

asm_symbol_limit        equ nf_symbols + NF_SYMBOL_BYTES
asm_hash_heads          equ asm_symbol_limit
asm_pending_name        equ asm_hash_heads + 256
asm_state               equ asm_pending_name + 64
asm_pass                equ asm_state
asm_final_pc            equ asm_state + 1
asm_pending_length      equ asm_state + 3
asm_opcode              equ asm_state + 4
asm_operand_kind        equ asm_state + 5
asm_reg1                equ asm_state + 6
asm_reg2                equ asm_state + 7
asm_value2              equ asm_state + 8
asm_bytes               equ asm_state + 12
asm_final_bytes         equ asm_state + 14
asm_source_crc          equ asm_state + 16
asm_saved_source_crc    equ asm_state + 18
asm_saved_cursor        equ asm_state + 20
asm_unresolved          equ asm_state + 22
asm_org_seen            equ asm_state + 23
asm_kind1               equ asm_state + 24
asm_kind2               equ asm_state + 25
asm_value1              equ asm_state + 26
asm_memclose            equ asm_state + 30
asm_memflag             equ asm_state + 32
asm_base_opcode         equ asm_state + 33
asm_memdepth            equ asm_state + 34
asm_quote               equ asm_state + 35
asm_fill                equ asm_state + 36
asm_index_cursor        equ asm_state + 37
asm_pc_upper            equ asm_state + 39
asm_final_pc_upper      equ asm_state + 41
asm_changes             equ asm_state + 43
asm_unknowns            equ asm_state + 45
asm_sweeps_left         equ asm_state + 47
asm_symbol_slot         equ asm_state + 48
asm_symbol_record       equ asm_state + 50
asm_definition_known    equ asm_state + 52
asm_phase_active        equ asm_state + 53
asm_phase_reserved      equ asm_state + 54
asm_phase_delta         equ asm_state + 55
asm_if_depth            equ asm_state + 57
asm_if_reserved         equ asm_state + 58
asm_if_skipping         equ asm_state + 59
asm_source_depth        equ asm_state + 60
asm_source_frame        equ asm_state + 61
asm_replay_remaining    equ asm_state + 63
asm_source_path         equ asm_state + 67
asm_child_path          equ asm_source_path + 64
asm_include_path        equ asm_child_path + 64
asm_if_stack            equ asm_include_path + 64
ASM_INCLUDE_DEPTH       equ 8
ASM_FRAME_BYTES         equ 72
asm_source_frames       equ asm_if_stack + 16
asm_physical_pc         equ asm_source_frames + ASM_FRAME_BYTES * ASM_INCLUDE_DEPTH
asm_outer_cursor        equ asm_physical_pc + 4
ao_mode                 equ asm_outer_cursor + 2
ao_section              equ ao_mode + 1
ao_pcs                  equ ao_section + 1
ao_sizes                equ ao_pcs + 6
ao_import_next          equ ao_sizes + 6
ao_crc                  equ ao_import_next + 2
ao_literal_count        equ ao_crc + 2
ao_iter                 equ ao_literal_count + 2
ao_meta                 equ ao_iter + 2
ao_lmeta                equ ao_meta + 4
ao_rmeta                equ ao_lmeta + 4
ao_result               equ ao_rmeta + 4
ao_first_meta           equ ao_result + 4
ao_meta_stack           equ ao_first_meta + 4
ao_literal              equ ao_meta_stack + 128
ao_file_count           equ ao_literal + 256
asm_bss_end             equ ao_file_count + 2
ASM_STATE_BYTES         equ 67
ns_bss_end              equ asm_bss_end
