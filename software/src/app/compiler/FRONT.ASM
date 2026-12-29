; Stage 2: streaming front-end probe, not yet instruction assembly.
; RUN FRONT.ZE source output
; Each expression line emits a 32-bit LE value; NAME EQU expr defines an
; absolute symbol and emits nothing. Errors abort the new output file.
        include "/SRC/COMMON/ABI.INC"
        include "/SRC/COMMON/ERRORS.INC"
        org     APP_LOAD_BASE

NS_ERR_ARGS             equ 0x70
NS_ERR_SIZE             equ 0x71
NS_ERR_SHORT_WRITE      equ 0x73
NF_ERR_SYNTAX           equ 0x74
NF_ERR_LINE             equ 0x75
NF_ERR_NUMBER           equ 0x76
NF_ERR_STACK            equ 0x77
NF_ERR_UNDEFINED        equ 0x78
NF_ERR_DUPLICATE        equ 0x79
NF_ERR_SYMBOL_SPACE     equ 0x7A
NF_ERR_DIV_ZERO         equ 0x7B
NF_ERR_ASCII            equ 0x7C
NF_ERR_NAME             equ 0x7D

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
NF_SYMBOL_BYTES         equ 4096
NF_APPLY_ROUTINE        equ nf_apply
NF_PC_UPPER             equ nf_pc_zero_upper
NF_READ_ROUTINE         equ ns_read_byte
NF_LEX_META_CLEAR       equ nf_noop
NF_PC_META              equ nf_noop
NF_META_PUSH            equ nf_noop
NF_META_POP             equ nf_noop
NF_META_RESULT          equ nf_noop
NF_LOW                  equ 21
NF_HIGH                 equ 22

ns_entry:
        xor     a
        ld      hl, ns_state
        ld      b, NS_STATE_BYTES
nf_init_stream:
        ld      (hl), a
        inc     hl
        djnz    nf_init_stream
        ld      hl, nf_state
        ld      b, NF_STATE_BYTES
nf_init_front:
        ld      (hl), a
        inc     hl
        djnz    nf_init_front
        ld      hl, nf_symbols
        ld      (nf_symbol_end), hl
        ld      hl, APP_LOAD_BASE
        ld      (nf_pc), hl
        ld      a, SYS_FS_GET_CWD
        rst     0x08
        jp      c, nf_failed
        ld      (ns_cwd), hl
        ld      hl, ns_args
        ld      bc, 64
        ld      a, SYS_APP_GET_ARGS
        rst     0x08
        jp      c, nf_failed
        ld      hl, ns_args
        call    nf_arg_token
        jp      c, nf_args_error
        ld      (ns_input_path), de
        call    nf_arg_token
        jp      c, nf_args_error
        ld      (ns_output_path), de
        call    nf_arg_token
        jp      nc, nf_args_error
        call    ns_create_output
        jp      c, nf_failed
        call    ns_open_input
        jp      c, nf_failed
nf_next_line:
        call    nf_read_line
        jr      c, nf_input_end
        call    nf_statement
        jp      c, nf_failed
        jr      nf_next_line
nf_input_end:
        or      a
        jp      nz, nf_failed
        call    ns_close_input
        jp      c, nf_failed
        call    ns_finish_output
        jp      c, nf_failed
        ld      hl, nf_ok_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      e, 0
        jp      nf_exit
nf_args_error:
        ld      a, NS_ERR_ARGS
nf_failed:
        ld      (ns_error), a
        call    ns_abort
        ld      hl, nf_error_text
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        call    nf_hex_byte
        ld      e, ':'
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      a, (nf_line_number + 1)
        call    nf_hex_byte
        ld      a, (nf_line_number)
        call    nf_hex_byte
        ld      hl, nf_crlf
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ld      a, (ns_error)
        ld      e, a
nf_exit:
        ld      a, SYS_APP_EXIT_STATUS
        rst     0x08
        jp      nf_exit

nf_hex_byte:
        push    af
        rrca
        rrca
        rrca
        rrca
        and     15
        call    nf_hex_digit
        pop     af
        and     15
nf_hex_digit:
        add     a, '0'
        cp      '9' + 1
        jr      c, nf_hex_emit
        add     a, 7
nf_hex_emit:
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ret

nf_arg_token:
        ld      a, (hl)
        or      a
        jr      z, nf_arg_end
        cp      ' '
        jr      z, nf_arg_skip
        cp      9
        jr      nz, nf_arg_start
nf_arg_skip:
        inc     hl
        jr      nf_arg_token
nf_arg_start:
        ld      d, h
        ld      e, l
nf_arg_scan:
        ld      a, (hl)
        or      a
        ret     z
        cp      ' '
        jr      z, nf_arg_split
        cp      9
        jr      z, nf_arg_split
        inc     hl
        jr      nf_arg_scan
nf_arg_split:
        xor     a
        ld      (hl), a
        inc     hl
        ret
nf_arg_end:
        scf
        ret

        include "/SRC/APP/COMPILER/IO.INC"
        include "/SRC/APP/COMPILER/LINE.INC"
        include "/SRC/APP/COMPILER/LEX.INC"
        include "/SRC/APP/COMPILER/EXPR.INC"
        include "/SRC/APP/COMPILER/MATH.INC"
        include "/SRC/APP/COMPILER/FRSYM.INC"

nf_ok_text:
        defm    "FRONT OK"
        defb    13, 10, 0
nf_error_text:
        defm    "FRONT error $"
        defb    0
nf_crlf:
        defb    13, 10, 0
nf_pc_zero_upper:
        defw    0
nf_noop:
        ret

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
ns_bss_end              equ nf_symbols + NF_SYMBOL_BYTES
