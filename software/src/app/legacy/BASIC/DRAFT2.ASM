; TINY BASIC for the Z80 OS console.
;
; A line-numbered Tiny BASIC / Microsoft-BASIC-style interpreter. Programs
; live in RAM only; LOAD/SAVE move them to and from a text file on the CF
; card.
;
; Data types:
;   * integer   - unsigned 8-bit (0..255), the default for numbers
;   * float     - IEEE-754 binary32 (DE:HL); a numeric literal is a float if
;                 it contains '.', 'e'/'E', or a leading '+'/'-'. Any float
;                 operand promotes the whole expression to float.
;   * string    - A$..Z$ (letter + '$'); stored in a heap, max 63 chars
;   * array     - DIM A(n) numeric arrays (max 255 elements), A(i) indexing
;
; Interpreter commands (typed at the READY> prompt):
;     RUN            run the stored program
;     NEW            clear the program and variables
;     LIST           list the stored program
;     LOAD <path>    load a program file (replaces the program)
;     SAVE <path>    save the stored program to a file
;     ?              show help
;     Q              quit (returns to the Shell)
;
; Statements (inside a numbered line):
;     LET X = <expr>      (or simply "X = <expr>")
;     LET X$ = "text"
;     PRINT <item>[,|;]<item>...
;     INPUT X
;     GOTO <line>
;     IF <expr> <op> <expr> THEN <line | statement>
;     FOR X = <expr> TO <expr> [STEP <expr>]
;     NEXT [X]
;     DIM A(n)
;     REM <text>
;     END
;
; Operators: + - * /  (AND OR NOT bitwise), IF: = <> < > <= >=
; Functions: SQR ABS INT SGN RND LEN ASC CHR$
;
; Only the public V1 ABI (RST 08h) is used. No alternate registers. The
; binary32 float runtime is source-included from /LIB80/ASM/FLOAT.ASM.

        include "/SRC/COMMON/ABI.INC"

BASIC_LINES             equ 24
BASIC_LINE_SIZE         equ 66
BASIC_TEXT_MAX          equ 63
BASIC_FOR_MAX           equ 4
BASIC_FOR_FRAME_SIZE    equ 4
BASIC_ARRAY_MAX         equ 255
BASIC_STORE             equ 0xB000
BASIC_INPUT             equ 0xAFA0
BASIC_VARS              equ 0xAF00
BASIC_STR0              equ 0xAFAA
BASIC_STRSLOT           equ 64
BASIC_PATH              equ 0xB100
BASIC_BUF               equ 0xB140
BASIC_BUF_SIZE          equ 512
BASIC_ARRAY             equ 0xB200
BASIC_ARRAY_MAX_TOTAL   equ 255

        org     APP_LOAD_BASE

basic_main:
        ld      hl, basic_vars_zero
        ld      de, BASIC_VARS
        ld      bc, 26
        ldir
        xor     a
        ld      (basic_count), a
        ld      (basic_str_free), a
        ld      (basic_array_count), a
        ld      hl, basic_banner
        call    basic_puts
basic_repl:
        ld      hl, basic_prompt
        call    basic_puts
        call    basic_readline
        ld      hl, BASIC_INPUT
        call    basic_skip
        ld      a, (hl)
        or      a
        jr      z, basic_repl
        call    basic_number
        jr      nc, basic_store_line
        ; Not a numbered line: it is an interpreter command (RUN, LIST, NEW,
        ; SAVE, ?, Q) or a one-line statement.  basic_number advanced HL past
        ; the first token, so restore HL to the start of the input before
        ; dispatching the command.
        ld      hl, BASIC_INPUT
        call    basic_command
        jr      basic_repl

; A numbered input replaces that line or inserts it in ascending order.
basic_store_line:
        ld      a, d
        or      a
        jr      nz, basic_bad_input
        ld      (basic_line_no), de
        call    basic_skip
        ld      a, (hl)
        or      a
        jr      z, basic_repl
        ld      (basic_src), hl
        call    basic_find_line
        jr      c, basic_insert
        ; Existing line: overwrite its text, clearing the old tail.
        inc     hl
        inc     hl
        ld      de, (basic_src)
        call    basic_copy_text
        jr      basic_repl
basic_bad_input:
        ld      hl, basic_error
        call    basic_puts
        jr      basic_repl
basic_insert:
        ld      a, (basic_count)
        cp      BASIC_LINES
        jr      nc, basic_full
        ; Find insertion point and shift records right, including the terminator.
        call    basic_find_insert
        ld      (basic_dst), hl
        call    basic_shift_for_insert
basic_insert_record:
        ld      hl, (basic_dst)
        ld      de, (basic_line_no)
        ld      (hl), e
        inc     hl
        ld      (hl), d
        inc     hl
        ld      de, (basic_src)
        call    basic_copy_text
        ld      hl, basic_count
        inc     (hl)
        jr      basic_repl
basic_full:
        ld      hl, basic_full_text
        call    basic_puts
        jr      basic_repl

; Commands are recognized as whole words.
basic_command:
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'R'
        jr      z, basic_cmd_run
        cp      'L'
        jr      z, basic_cmd_list
        cp      'N'
        jr      z, basic_cmd_new
        cp      'Q'
        jp      z, basic_exit
        cp      'S'
        jp      z, basic_cmd_save
        cp      '?'
        jp      z, basic_cmd_help
        ld      (basic_stmt), hl
        call    basic_execute
        ret
basic_cmd_run:
        inc     hl
        ld      de, basic_kw_un
        call    basic_match_suffix
        jp      c, basic_error_ret
        jp      basic_run
basic_cmd_list:
        inc     hl
        ld      de, basic_kw_ist
        call    basic_match_suffix
        jp      c, basic_error_ret
        ld      hl, BASIC_STORE
        ld      a, (basic_count)
        or      a
        ret     z
        ld      b, a
basic_list_loop:
        push    bc
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        ld      (basic_list_next), hl
        ld      hl, (basic_list_next)
        ld      de, BASIC_LINE_SIZE
        or      a
        sbc     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        push    hl
        ex      de, hl
        call    basic_print_u16
        ld      a, ' '
        call    basic_putc
        pop     hl
        call    basic_puts
        call    basic_crlf
        ld      hl, (basic_list_next)
        pop     bc
        djnz    basic_list_loop
        ret
basic_cmd_new:
        inc     hl
        ld      de, basic_kw_ew
        call    basic_match_suffix
        jp      c, basic_error_ret
        xor     a
        ld      (basic_count), a
        ld      (basic_for_depth), a
        ld      hl, BASIC_VARS
        ld      b, 26
basic_new_vars:
        ld      (hl), 0
        inc     hl
        djnz    basic_new_vars
        ld      hl, basic_ok
        jp      basic_puts
basic_cmd_save:
        inc     hl
        ld      de, basic_kw_ave
        call    basic_match_prefix
        jp      c, basic_error_ret
        ld      a, (basic_count)
        or      a
        jr      z, basic_error_ret
        call    basic_path_arg
        jp      c, basic_error_ret
        call    basic_save_program
        jp      c, basic_error_ret
        ld      hl, basic_ok
        jp      basic_puts
basic_cmd_help:
        ld      hl, basic_help
        jp      basic_puts
basic_error_ret:
        ld      hl, basic_error
        jp      basic_puts

; Run stored statements in line-number order (the store is sorted).
basic_run:
        xor     a
        ld      (basic_pc), a
        ld      (basic_for_depth), a
basic_run_step:
        ld      a, (basic_pc)
        ld      b, a
        ld      a, (basic_count)
        cp      b
        ret     z
        ld      hl, BASIC_STORE
        ld      a, (basic_pc)
        or      a
        jr      z, basic_run_record
        ld      b, a
basic_run_seek:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        djnz    basic_run_seek
basic_run_record:
basic_run_loop:
        push    hl
        inc     hl
        inc     hl
        ld      (basic_stmt), hl
        call    basic_execute
        pop     hl
        cp      1                       ; END sets A=1
        ret     z
        cp      2                       ; GOTO / taken IF set the PC
        jp      z, basic_run_step
        ld      hl, basic_pc
        inc     (hl)
        jr      basic_run_step

; Statement parser: PRINT, LET, INPUT, GOTO, IF ... THEN line, REM, END.
basic_execute:
        ld      hl, (basic_stmt)
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'A'
        jr      c, basic_execute_keyword
        cp      'Z' + 1
        jr      nc, basic_execute_keyword
        ld      (basic_parser_hl), hl
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '='
        jr      nz, basic_execute_not_assignment
        ld      hl, (basic_parser_hl)
        jp      basic_assignment
basic_execute_not_assignment:
        ld      hl, (basic_parser_hl)
        ld      a, (hl)
        call    basic_upper
basic_execute_keyword:
        cp      'R'
        jr      z, basic_stmt_rem
        cp      'E'
        jr      z, basic_stmt_end
        cp      'P'
        jr      z, basic_stmt_print
        cp      'F'
        jp      z, basic_stmt_for
        cp      'L'
        jp      z, basic_stmt_let
        cp      'I'
        jp      z, basic_stmt_if_or_input
        cp      'N'
        jp      z, basic_stmt_next
        cp      'G'
        jp      z, basic_stmt_goto
        cp      'S'
        jr      z, basic_stmt_end
        cp      'D'
        jp      z, basic_stmt_dim
        ld      hl, basic_error
        call    basic_puts
        xor     a
        ret
basic_stmt_rem:
        xor     a
        ret
basic_stmt_end:
        ld      a, 1
        ret
basic_stmt_print:
        inc     hl
        ld      de, basic_kw_rint
        call    basic_match_prefix
        jp      c, basic_stmt_error
        xor     a
        ld      (basic_print_suppress), a
        ld      (basic_print_newline), a
basic_print_next_item:
        call    basic_skip
        ld      a, (hl)
        or      a
        jr      z, basic_print_finish
        call    basic_is_else
        jr      z, basic_print_finish
        ld      a, (hl)
        cp      0x22
        jr      nz, basic_print_expr
        call    basic_print_quoted
        jp      c, basic_stmt_error
        jr      basic_print_item_end
basic_print_expr:
        call    basic_expr
        jp      c, basic_stmt_error
        ld      a, (basic_expr_is_float)
        or      a
        jr      z, basic_print_int
        ; float: print using basic_print_float
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        call    basic_print_float
        xor     a
        ld      (basic_print_newline), a
        jr      basic_print_item_end
basic_print_int:
        ld      a, (basic_expr_iv)
        call    basic_print_u8
        xor     a
        ld      (basic_print_newline), a
basic_print_item_end:
        call    basic_skip
        ld      a, (hl)
        cp      0x22
        jr      z, basic_print_next_item
        cp      ';'
        jr      z, basic_print_semicolon
        cp      ','
        jr      z, basic_print_comma
        or      a
        jr      z, basic_print_finish
        call    basic_is_else
        jr      z, basic_print_finish
        jp      basic_stmt_error
basic_print_semicolon:
        ld      a, 1
        ld      (basic_print_suppress), a
        inc     hl
        jr      basic_print_next_item
basic_print_comma:
        ld      a, ' '
        call    basic_emit_char
        ld      a, 1
        ld      (basic_print_suppress), a
        inc     hl
        jr      basic_print_next_item
basic_print_finish:
        ld      a, (basic_print_suppress)
        or      a
        jr      nz, basic_print_return
        ld      a, (basic_print_newline)
        or      a
        jr      nz, basic_print_return
        call    basic_skip
        call    basic_crlf
        jr      basic_print_return
basic_print_return:
        xor     a
        ret

; Quoted strings accept \n, \r, \t, \\ and \" escapes. Unknown escapes
; emit the escaped character, keeping simple backslash sequences useful.
basic_print_quoted:
        inc     hl
basic_print_quoted_loop:
        ld      a, (hl)
        or      a
        jr      z, basic_print_quote_error
        cp      0x22
        jr      z, basic_print_quote_done
        cp      0x5C
        jr      z, basic_print_escape
        call    basic_emit_char
        inc     hl
        jr      basic_print_quoted_loop
basic_print_escape:
        inc     hl
        ld      a, (hl)
        or      a
        jr      z, basic_print_quote_error
        ld      (basic_escape_char), a
        call    basic_upper
        cp      'N'
        jr      z, basic_print_escape_nl
        cp      'R'
        jr      z, basic_print_escape_cr
        cp      'T'
        jr      z, basic_print_escape_tab
        ld      a, (basic_escape_char)
        call    basic_emit_char
        inc     hl
        jr      basic_print_quoted_loop
basic_print_escape_nl:
        inc     hl
        call    basic_crlf
        ld      a, 1
        ld      (basic_print_newline), a
        jr      basic_print_quoted_loop
basic_print_escape_cr:
        ld      a, 13
        call    basic_emit_char
        inc     hl
        jr      basic_print_quoted_loop
basic_print_escape_tab:
        ld      a, 9
        call    basic_emit_char
        inc     hl
        jr      basic_print_quoted_loop
basic_print_quote_done:
        inc     hl
        or      a
        ret
basic_print_quote_error:
        scf
        ret

basic_emit_char:
        call    basic_putc
        xor     a
        ld      (basic_print_newline), a
        ret

basic_is_else:
        push    hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_is_else_no
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'L'
        jr      nz, basic_is_else_no
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'S'
        jr      nz, basic_is_else_no
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_is_else_no
        xor     a
        jr      basic_is_else_done
basic_is_else_no:
        ld      a, 1
basic_is_else_done:
        pop     hl
        or      a
        ret

; FOR variable=start TO limit [STEP positive-step]. Four nested loops are
; supported; the frame body PC points at the first statement after FOR.
basic_stmt_for:
        inc     hl
        ld      de, basic_kw_or
        call    basic_match_prefix
        jp      c, basic_stmt_error
        call    basic_variable
        jp      c, basic_stmt_error
        ld      (basic_for_var), a
        call    basic_skip
        ld      a, (hl)
        cp      '='
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        ld      (basic_for_start), a
        call    basic_skip
        ld      de, basic_kw_to
        call    basic_match_prefix
        jp      c, basic_stmt_error
        call    basic_expr
        jp      c, basic_stmt_error
        ld      (basic_for_limit), a
        ld      a, 1
        ld      (basic_for_step), a
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'S'
        jr      nz, basic_for_parsed
        inc     hl
        ld      de, basic_kw_tep
        call    basic_match_prefix
        jp      c, basic_stmt_error
        call    basic_expr
        jp      c, basic_stmt_error
        or      a
        jp      z, basic_stmt_error
        ld      (basic_for_step), a
basic_for_parsed:
        ld      a, (basic_for_var)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_VARS
        add     hl, de
        ld      a, (basic_for_start)
        ld      (hl), a
        ld      b, a
        ld      a, (basic_for_limit)
        cp      b
        jr      c, basic_for_skip_body
        ld      a, (basic_for_depth)
        cp      BASIC_FOR_MAX
        jp      nc, basic_stmt_error
        call    basic_for_frame_at_depth
        ld      a, (basic_for_var)
        ld      (hl), a
        inc     hl
        ld      a, (basic_for_limit)
        ld      (hl), a
        inc     hl
        ld      a, (basic_for_step)
        ld      (hl), a
        inc     hl
        ld      a, (basic_pc)
        inc     a
        ld      (hl), a
        ld      hl, basic_for_depth
        inc     (hl)
        xor     a
        ret
basic_for_skip_body:
        jp      basic_for_find_after_next

; Return HL = frame slot at current depth (the next free slot).
basic_for_frame_at_depth:
        ld      hl, basic_for_frames
        ld      a, (basic_for_depth)
        or      a
        ret     z
        ld      b, a
basic_for_frame_offset:
        ld      de, BASIC_FOR_FRAME_SIZE
        add     hl, de
        djnz    basic_for_frame_offset
        ret

basic_for_top_frame:
        ld      hl, basic_for_frames
        ld      a, (basic_for_depth)
        dec     a
        or      a
        ret     z
        ld      b, a
basic_for_top_offset:
        ld      de, BASIC_FOR_FRAME_SIZE
        add     hl, de
        djnz    basic_for_top_offset
        ret

basic_stmt_next:
        inc     hl
        ld      de, basic_kw_ext
        call    basic_match_prefix
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        or      a
        jr      z, basic_next_no_name
        call    basic_variable
        jp      c, basic_stmt_error
        ld      (basic_next_var), a
        ld      a, 1
        ld      (basic_next_named), a
        jr      basic_next_check_depth
basic_next_no_name:
        xor     a
        ld      (basic_next_named), a
basic_next_check_depth:
        ld      a, (basic_for_depth)
        or      a
        jp      z, basic_stmt_error
        call    basic_for_top_frame
        ld      a, (basic_next_named)
        or      a
        jr      z, basic_next_load_frame
        ld      a, (hl)
        ld      b, a
        ld      a, (basic_next_var)
        cp      b
        jp      nz, basic_stmt_error
basic_next_load_frame:
        ld      a, (hl)
        ld      (basic_for_var), a
        inc     hl
        ld      a, (hl)
        ld      (basic_for_limit), a
        inc     hl
        ld      a, (hl)
        ld      (basic_for_step), a
        inc     hl
        ld      a, (hl)
        ld      (basic_for_body), a
        ld      a, (basic_for_var)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_VARS
        add     hl, de
        ld      a, (hl)
        ld      b, a
        ld      a, (basic_for_step)
        add     a, b
        jr      c, basic_next_finished
        ld      (hl), a
        ld      b, a
        ld      a, (basic_for_limit)
        cp      b
        jr      c, basic_next_finished
        ld      a, (basic_for_body)
        ld      (basic_pc), a
        ld      a, 2
        ret
basic_next_finished:
        ld      hl, basic_for_depth
        dec     (hl)
        xor     a
        ret

; For an initially out-of-range FOR, scan to its matching NEXT, respecting
; nested FOR/NEXT pairs. Return A=2 with PC positioned after the matching NEXT.
basic_for_find_after_next:
        ld      a, (basic_pc)
        inc     a
        ld      (basic_scan_index), a
        xor     a
        ld      (basic_for_nest), a
basic_for_skip_scan:
        ld      a, (basic_scan_index)
        ld      b, a
        ld      a, (basic_count)
        cp      b
        jr      z, basic_for_skip_missing
        ld      hl, BASIC_STORE
        ld      a, (basic_scan_index)
        ld      b, a
        or      a
        jr      z, basic_for_skip_statement
basic_for_skip_seek:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        djnz    basic_for_skip_seek
basic_for_skip_statement:
        inc     hl
        inc     hl
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'F'
        jr      z, basic_for_skip_test_for
        cp      'N'
        jr      z, basic_for_skip_test_next
        jr      basic_for_skip_advance
basic_for_skip_test_for:
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'O'
        jr      nz, basic_for_skip_advance
        ld      hl, basic_for_nest
        inc     (hl)
        jr      basic_for_skip_advance
basic_for_skip_test_next:
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_for_skip_advance
        ld      a, (basic_for_nest)
        or      a
        jr      z, basic_for_skip_found
        ld      hl, basic_for_nest
        dec     (hl)
basic_for_skip_advance:
        ld      a, (basic_scan_index)
        inc     a
        ld      (basic_scan_index), a
        jr      basic_for_skip_scan
basic_for_skip_found:
        ld      a, (basic_scan_index)
        inc     a
        ld      (basic_pc), a
        ld      a, 2
        ret
basic_for_skip_missing:
        jp      basic_stmt_error
basic_stmt_let:
        ld      a, (hl)
        call    basic_upper
        cp      'L'
        jp      nz, basic_stmt_error
        inc     hl
        ld      de, basic_kw_et
        call    basic_match_prefix
        jp      c, basic_stmt_error
        jr      basic_let_body
basic_let_body:
basic_assignment:
        call    basic_skip
        call    basic_variable
        jp      c, basic_stmt_error
        ld      (basic_var_index), a
        call    basic_skip
        ld      a, (hl)
        cp      '='
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        ld      a, (basic_expr_iv)
        ld      (basic_temp_value), a
        ld      a, (basic_var_index)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_VARS
        add     hl, de
        ld      a, (basic_temp_value)
        ld      (hl), a
        xor     a
        ret
basic_stmt_input:
        inc     hl
        ld      de, basic_kw_nput
        call    basic_match_prefix
        jp      c, basic_stmt_error
        ld      hl, (basic_stmt)
        ld      de, 5
        add     hl, de
        call    basic_variable
        jp      c, basic_stmt_error
        ld      (basic_var_index), a
        ld      hl, basic_input_prompt
        call    basic_puts
        call    basic_readline
        ld      hl, BASIC_INPUT
        call    basic_number
        jp      c, basic_stmt_error
        ld      a, d
        or      a
        jp      nz, basic_stmt_error
        ld      a, e
        ld      (basic_temp_value), a
        ld      a, (basic_var_index)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_VARS
        add     hl, de
        ld      a, (basic_temp_value)
        ld      (hl), a
        xor     a
        ret
basic_stmt_goto:
        inc     hl
        ld      de, basic_kw_oto
        call    basic_match_prefix
        jp      c, basic_stmt_error
        ld      hl, (basic_stmt)
        ld      de, 4
        add     hl, de
        call    basic_number
        jp      c, basic_stmt_error
        ld      (basic_target), de
        jp      basic_goto

basic_stmt_dim:
        inc     hl
        ld      de, basic_kw_im
        call    basic_match_prefix
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'A'
        jp      c, basic_stmt_error
        cp      'Z' + 1
        jp      nc, basic_stmt_error
        sub     'A'
        ld      (basic_array_index), a
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_number
        jp      c, basic_stmt_error
        ld      a, d
        or      a
        jp      nz, basic_stmt_error
        ld      a, e
        ld      (basic_array_size), a
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_array_dim
        jp      c, basic_stmt_error
        xor     a
        ret

basic_stmt_if_or_input:
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'N'
        jr      nz, basic_stmt_if_check
        ld      hl, (basic_stmt)
        jp      basic_stmt_input
basic_stmt_if_check:
        cp      'F'
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        ld      (basic_if_left), a
        call    basic_skip
        ld      a, (hl)
        cp      '='
        jr      z, basic_if_equal
        cp      '<'
        jr      z, basic_if_less
        cp      '>'
        jp      nz, basic_stmt_error
        ld      a, 1
        jr      basic_if_operator
basic_if_equal:
        inc     hl
        ld      a, (hl)
        cp      '='
        jr      nz, basic_if_equal_single
        inc     hl
basic_if_equal_single:
        xor     a
        jr      basic_if_operator_ready
basic_if_less:
        ld      a, 2
basic_if_operator:
        ld      (basic_if_op), a
        inc     hl
        jr      basic_if_parse_right
basic_if_operator_ready:
        ld      (basic_if_op), a
basic_if_parse_right:
        call    basic_expr
        jp      c, basic_stmt_error
        ld      (basic_if_right), a
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'T'
        jp      nz, basic_stmt_error
        inc     hl
        ld      de, basic_kw_hen
        call    basic_match_prefix
        jp      c, basic_stmt_error
        ld      a, (basic_if_op)
        or      a
        jr      z, basic_if_test_eq
        cp      1
        jr      z, basic_if_test_gt
        ld      a, (basic_if_left)
        ld      b, a
        ld      a, (basic_if_right)
        cp      b
        jr      c, basic_if_not_taken
        jr      z, basic_if_not_taken
        jr      basic_if_take
basic_if_test_gt:
        ld      a, (basic_if_left)
        ld      b, a
        ld      a, (basic_if_right)
        cp      b
        jr      c, basic_if_take
        jr      z, basic_if_not_taken
        jr      basic_if_not_taken
basic_if_test_eq:
        ld      a, (basic_if_left)
        ld      b, a
        ld      a, (basic_if_right)
        cp      b
        jr      nz, basic_if_not_taken
basic_if_take:
        call    basic_skip
        ld      a, (hl)
        cp      '0'
        jr      c, basic_if_inline
        cp      '9' + 1
        jr      nc, basic_if_inline
        call    basic_number
        jp      c, basic_stmt_error
        ld      (basic_target), de
        jp      basic_goto
basic_if_inline:
        ld      (basic_stmt), hl
        jp      basic_execute
basic_if_not_taken:
        jp      basic_if_find_else

basic_if_find_else:
        ld      a, 0
        ld      (basic_if_quote), a
basic_if_else_scan:
        ld      a, (hl)
        or      a
        jr      z, basic_if_no_else
        cp      0x22
        jr      nz, basic_if_else_check
        ld      a, (basic_if_quote)
        xor     1
        ld      (basic_if_quote), a
        inc     hl
        jr      basic_if_else_scan
basic_if_else_check:
        ld      a, (basic_if_quote)
        or      a
        jr      nz, basic_if_else_next
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_if_else_next
        push    hl
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'L'
        jr      nz, basic_if_else_bad
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'S'
        jr      nz, basic_if_else_bad
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_if_else_bad
        inc     hl
        ld      a, (hl)
        cp      ' '
        jr      z, basic_if_else_found
        or      a
        jr      z, basic_if_else_found
basic_if_else_bad:
        pop     hl
        jr      basic_if_else_next
basic_if_else_found:
        pop     de
        call    basic_skip
        ld      (basic_stmt), hl
        jp      basic_execute
basic_if_else_next:
        inc     hl
        jr      basic_if_else_scan
basic_if_no_else:
        xor     a
        ret

basic_stmt_error:
        ld      hl, basic_error
        call    basic_puts
        xor     a
        ret

; Locate target and continue at its statement. A missing target ends RUN.
basic_goto:
        ld      a, (basic_count)
        ld      b, a
        ld      hl, BASIC_STORE
        xor     a
        ld      (basic_scan_index), a
basic_goto_find:
        ld      a, b
        or      a
        jr      z, basic_goto_missing
        ld      de, (basic_target)
        ld      a, (hl)
        cp      e
        jr      nz, basic_goto_next
        inc     hl
        ld      a, (hl)
        dec     hl
        cp      d
        jr      z, basic_goto_found
basic_goto_next:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        ld      a, (basic_scan_index)
        inc     a
        ld      (basic_scan_index), a
        dec     b
        jr      basic_goto_find
basic_goto_found:
        ld      a, (basic_scan_index)
        ld      (basic_pc), a
        ld      a, 2
        ret
basic_goto_missing:
        ld      a, 1
        ret

; Expression level: + - (arithmetic). Any float operand promotes to float.
; HL advances past the expr. On return the result is in the shared slots:
; if (basic_expr_is_float) is set then DE:HL = binary32, else
; (basic_expr_iv) = unsigned 8-bit integer.  A is 0 on a clean return.
basic_expr:
        call    basic_term
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      z, basic_expr_loop
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, e
        ld      (basic_expr_f2), a
        ld      a, d
        ld      (basic_expr_f3), a
        jp      basic_expr_loop
basic_expr_loop:
        call    basic_skip
        ld      a, (hl)
        cp      '+'
        jr      z, basic_expr_add
        cp      '-'
        jr      z, basic_expr_sub
        xor     a
        ret
basic_expr_save_left:
        ld      a, (basic_expr_is_float)
        or      a
        ret     nz
        ld      a, (basic_expr_iv)
        ld      (basic_math_acc), a
        ret
basic_expr_add:
        call    basic_expr_save_left
        inc     hl
        call    basic_term
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_expr_add_float
        ld      a, (basic_math_acc)
        add     a, (basic_expr_iv)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        jp      basic_expr_loop
basic_expr_add_float:
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_expr_add_float_both
        ld      a, (basic_expr_iv)
        call    basic_to_float
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FADD
        jp      basic_expr_float_result
basic_expr_add_float_both:
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FADD
        jp      basic_expr_float_result
basic_expr_sub:
        call    basic_expr_save_left
        inc     hl
        call    basic_term
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_expr_sub_float
        ld      a, (basic_math_acc)
        sub     (basic_expr_iv)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        jp      basic_expr_loop
basic_expr_sub_float:
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_expr_sub_float_both
        ld      a, (basic_expr_iv)
        call    basic_to_float
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FSUB
        jp      basic_expr_float_result
basic_expr_sub_float_both:
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FSUB
        jp      basic_expr_float_result
basic_expr_float_result:
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, e
        ld      (basic_expr_f2), a
        ld      a, d
        ld      (basic_expr_f3), a
        ld      a, 1
        ld      (basic_expr_is_float), a
        jp      basic_expr_loop
basic_to_float:
        ld      l, a
        ld      h, 0
        call    C80_U2F
        ret
basic_from_float:
        call    C80_F2I
        ld      a, l
        ret
basic_term:
        call    basic_skip
        ld      a, (hl)
        cp      '+'
        jr      z, basic_term_unary
        cp      '-'
        jr      z, basic_term_unary
        call    basic_factor
        ret     c
basic_term_unary:
        ld      (basic_term_neg), a
        inc     hl
        call    basic_factor
        ret     c
        ld      a, (basic_term_neg)
        or      a
        ret     z
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_term_neg_float
        ld      a, (basic_expr_iv)
        ld      b, a
        xor     a
        sub     b
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_term_neg_float:
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        ld      a, d
        xor     128
        ld      d, a
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, e
        ld      (basic_expr_f2), a
        ld      a, d
        ld      (basic_expr_f3), a
        ld      a, 1
        ld      (basic_expr_is_float), a
        ret
basic_factor:
        call    basic_primary
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      z, basic_factor_loop
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, e
        ld      (basic_expr_f2), a
        ld      a, d
        ld      (basic_expr_f3), a
basic_factor_loop:
        call    basic_skip
        ld      a, (hl)
        cp      '*'
        jr      z, basic_factor_mul
        cp      '/'
        jr      z, basic_factor_div
        xor     a
        ret
basic_factor_save_left:
        ld      a, (basic_expr_is_float)
        or      a
        ret     nz
        ld      a, (basic_expr_iv)
        ld      (basic_math_acc), a
        ret
basic_factor_mul:
        call    basic_factor_save_left
        inc     hl
        call    basic_primary
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_factor_mul_float
        ld      a, (basic_expr_iv)
        ld      c, a
        ld      a, (basic_math_acc)
        ld      b, a
        xor     a
        ld      (basic_math_acc), a
basic_mul_loop:
        ld      a, b
        or      a
        jr      z, basic_mul_done
        ld      a, (basic_math_acc)
        add     a, c
        ld      (basic_math_acc), a
        dec     b
        jr      basic_mul_loop
basic_mul_done:
        ld      a, (basic_math_acc)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        jp      basic_factor_loop
basic_factor_mul_float:
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_factor_mul_float_both
        ld      a, (basic_expr_iv)
        call    basic_to_float
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FMUL
        jp      basic_expr_float_result
basic_factor_mul_float_both:
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FMUL
        jp      basic_expr_float_result
basic_factor_div:
        call    basic_factor_save_left
        inc     hl
        call    basic_primary
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_factor_div_float
        ld      a, (basic_expr_iv)
        or      a
        jr      z, basic_div_by_zero
        ld      a, (basic_math_acc)
        ld      b, a
        ld      a, (basic_expr_iv)
        ld      c, a
        xor     a
        ld      d, a
basic_div_loop:
        ld      a, b
        cp      c
        jr      c, basic_div_done
        sub     c
        ld      b, a
        inc     d
        jr      basic_div_loop
basic_div_done:
        ld      a, d
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        jp      basic_factor_loop
basic_div_by_zero:
        ld      a, 1
        ld      (basic_expr_is_float), a
        scf
        ret
basic_factor_div_float:
        ld      a, (basic_expr_is_float)
        or      a
        jr      nz, basic_factor_div_float_both
        ld      a, (basic_expr_iv)
        call    basic_to_float
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FDIV
        jp      basic_expr_float_result
basic_factor_div_float_both:
        push    de
        push    hl
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        call    C80_FDIV
        jp      basic_expr_float_result
basic_primary:
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jr      z, basic_primary_paren
        call    basic_upper
        cp      'A'
        jr      c, basic_primary_number
        cp      'Z' + 1
        jr      nc, basic_primary_number
        ld      (basic_primary_letter), a
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '$'
        jr      z, basic_primary_string_var
        cp      '('
        jr      nz, basic_primary_check_func
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_primary_letter)
        sub     'A'
        ld      (basic_array_index), a
        call    basic_array_get
        jp      c, basic_stmt_error
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_primary_string_var:
        inc     hl
        ld      a, (basic_primary_letter)
        sub     'A'
        ld      (basic_var_index), a
        ld      a, (basic_var_index)
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      de, BASIC_STR0
        add     hl, de
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, 2
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_primary_check_func:
        call    basic_is_function
        jp      c, basic_primary_variable
        call    basic_call_function
        ret
basic_primary_variable:
        ld      a, (basic_primary_letter)
        sub     'A'
        ld      (basic_var_index), a
        ld      a, (basic_var_index)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_VARS
        add     hl, de
        ld      a, (hl)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_primary_paren:
        inc     hl
        call    basic_expr
        ret     c
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ret
basic_primary_number:
        call    basic_parse_number
        ret
basic_parse_number:
        call    basic_skip
        ld      a, (hl)
        cp      '+'
        jr      z, basic_parse_float
        cp      '-'
        jr      z, basic_parse_float
        cp      '.'
        jr      z, basic_parse_float
        cp      '0'
        jr      c, basic_num_bad
        cp      '9' + 1
        jr      nc, basic_parse_float
        ld      de, 0
        ld      b, 0
basic_num_loop:
        ld      a, (hl)
        cp      '0'
        jr      c, basic_num_done
        cp      '9' + 1
        jr      nc, basic_num_done
        sub     '0'
        ld      c, a
        push    bc
        ld      (basic_num_ptr), hl
        ld      h, d
        ld      l, e
        add     hl, hl
        jr      c, basic_num_overflow
        push    hl
        add     hl, hl
        jr      c, basic_num_overflow_extra
        add     hl, hl
        jr      c, basic_num_overflow_extra
        pop     de
        add     hl, de
        jr      c, basic_num_overflow
        ld      (basic_num_acc), hl
        pop     bc
        ld      hl, (basic_num_acc)
        ld      a, l
        add     a, c
        ld      l, a
        jr      nc, basic_num_digit_ok
        inc     h
        jr      z, basic_num_bad
basic_num_digit_ok:
        ld      d, h
        ld      e, l
        ld      hl, (basic_num_ptr)
        inc     hl
        inc     b
        jr      basic_num_loop
basic_num_overflow:
        pop     bc
        scf
        ret
basic_num_overflow_extra:
        pop     de
        jr      basic_num_overflow
basic_num_done:
        ld      a, b
        or      a
        jr      z, basic_num_bad
        ld      a, d
        or      a
        jp      nz, basic_num_overflow
        ld      a, e
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        or      a
        ret
basic_num_bad:
        scf
        ret
basic_parse_float:
        ld      a, 1
        ld      (basic_expr_is_float), a
        ld      (basic_flit_ptr), hl
        ld      de, 0
        ld      hl, 0
        ld      (basic_expr_f0), l
        ld      (basic_expr_f1), h
        ld      (basic_expr_f2), e
        ld      (basic_expr_f3), d
        xor     a
        ld      (basic_flit_neg), a
        ld      (basic_flit_dot), a
basic_flit_char:
        ld      hl, (basic_flit_ptr)
        ld      a, (hl)
basic_flit_sign:
        cp      '-'
        jr      nz, basic_flit_plus
        ld      a, 1
        ld      (basic_flit_neg), a
        inc     hl
        ld      (basic_flit_ptr), hl
        jr      basic_flit_char
basic_flit_plus:
        cp      '+'
        jr      nz, basic_flit_digit
        inc     hl
        ld      (basic_flit_ptr), hl
        jr      basic_flit_char
basic_flit_digit:
        or      a
        jp      z, basic_flit_done
        cp      '.'
        jr      z, basic_flit_dot
        cp      'e'
        jr      z, basic_flit_bad
        cp      'E'
        jr      z, basic_flit_bad
        sub     '0'
        jr      nc, basic_flit_bad
        ld      (basic_flit_digit), a
        ld      a, (basic_flit_dot)
        or      a
        jr      nz, basic_flit_frac
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        ld      de, 0x4120
        ld      hl, 0
        call    C80_FMUL
        ld      a, (basic_flit_digit)
        ld      l, a
        ld      h, 0
        call    C80_U2F
        call    C80_FADD
        jr      basic_flit_save
basic_flit_frac:
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        push    de
        push    hl
        ld      a, (basic_flit_digit)
        ld      l, a
        ld      h, 0
        call    C80_U2F
        ld      de, 0x4120
        ld      hl, 0
        call    C80_FDIV
        call    C80_FADD
basic_flit_save:
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, e
        ld      (basic_expr_f2), a
        ld      a, d
        ld      (basic_expr_f3), a
        inc     hl
        ld      (basic_flit_ptr), hl
        jr      basic_flit_char
basic_flit_dot:
        ld      a, 1
        ld      (basic_flit_dot), a
        inc     hl
        ld      (basic_flit_ptr), hl
        jr      basic_flit_char
basic_flit_done:
        ld      a, (basic_flit_dot)
        or      a
        jr      nz, basic_flit_ok
        ld      a, (basic_flit_neg)
        or      a
        jp      nz, basic_flit_bad
        jp      basic_flit_ok
basic_flit_bad:
        scf
        ret
basic_flit_ok:
        ld      a, (basic_flit_neg)
        or      a
        jr      z, basic_flit_ret
        ld      a, (basic_expr_f3)
        xor     128
        ld      (basic_expr_f3), a
basic_flit_ret:
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        ld      a, (basic_expr_f2)
        ld      e, a
        ld      a, (basic_expr_f3)
        ld      d, a
        xor     a
        ret
basic_parse_u8:
        call    basic_number
        ret     c
        ld      a, d
        or      a
        jr      nz, basic_num_bad
        ld      a, e
        or      a
        ret
basic_number:
        call    basic_parse_number
        ret     c
        ld      a, (basic_expr_is_float)
        or      a
        jp      nz, basic_num_bad
        ret
basic_variable:
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'A'
        jr      c, basic_num_bad
        cp      'Z' + 1
        jr      nc, basic_num_bad
        sub     'A'
        inc     hl
        or      a
        ret
basic_is_function:
        ld      a, (basic_primary_letter)
        cp      'S'
        jr      nz, basic_is_func_check2
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'Q'
        jr      nz, basic_is_func_check2
        inc     hl
        ld      a, 1
        ret
basic_is_func_check2:
        ld      a, (basic_primary_letter)
        cp      'A'
        jr      nz, basic_is_func_check3
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'B'
        jr      nz, basic_is_func_check3
        inc     hl
        ld      a, 2
        ret
basic_is_func_check3:
        ld      a, (basic_primary_letter)
        cp      'I'
        jr      nz, basic_is_func_check4
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'N'
        jr      nz, basic_is_func_check4
        inc     hl
        ld      a, 3
        ret
basic_is_func_check4:
        ld      a, (basic_primary_letter)
        cp      'L'
        jr      nz, basic_is_func_check5
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_is_func_check5
        inc     hl
        ld      a, 5
        ret
basic_is_func_check5:
        ld      a, (basic_primary_letter)
        cp      'C'
        jr      nz, basic_is_func_not
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'H'
        jr      nz, basic_is_func_not
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'R'
        jr      nz, basic_is_func_not
        inc     hl
        ld      a, 7
        ret
basic_is_func_not:
        scf
        ret
basic_call_function:
        ld      a, (basic_primary_letter)
        cp      'S'
        jr      nz, basic_call_func2
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'Q'
        jr      nz, basic_call_func2
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_expr_iv)
        ld      l, a
        ld      h, 0
        ld      a, l
        or      a
        jr      z, basic_func_sqr_done
        ld      a, l
        ld      (basic_sqr_guess), a
        ld      a, 1
        ld      (basic_sqr_iter), a
basic_func_sqr_loop:
        ld      a, (basic_sqr_guess)
        ld      l, a
        ld      h, 0
        ld      a, (basic_expr_iv)
        ld      b, a
        ld      a, (basic_sqr_guess)
        or      a
        jr      z, basic_func_sqr_divzero
        ld      c, a
        xor     a
        ld      d, a
basic_func_sqr_div:
        ld      a, b
        cp      c
        jr      c, basic_func_sqr_divdone
        sub     c
        ld      b, a
        inc     d
        jr      basic_func_sqr_div
basic_func_sqr_divdone:
        ld      a, d
        ld      b, a
        ld      a, (basic_sqr_guess)
        add     a, b
        rrca
        ld      (basic_sqr_guess), a
        ld      a, (basic_sqr_iter)
        inc     a
        ld      (basic_sqr_iter), a
        ld      a, (basic_sqr_iter)
        cp      10
        jr      c, basic_func_sqr_loop
        ld      a, (basic_sqr_guess)
        ld      (basic_expr_iv), a
basic_func_sqr_done:
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_func_sqr_divzero:
        ld      a, 0
        ld      (basic_expr_iv), a
        jp      basic_func_sqr_done
basic_call_func2:
        ld      a, (basic_primary_letter)
        cp      'A'
        jr      nz, basic_call_func3
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'B'
        jr      nz, basic_call_func3
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_expr_iv)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_call_func3:
        ld      a, (basic_primary_letter)
        cp      'I'
        jr      nz, basic_call_func4
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'N'
        jr      nz, basic_call_func4
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_expr_iv)
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_call_func4:
        ld      a, (basic_primary_letter)
        cp      'L'
        jr      nz, basic_call_func5
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'E'
        jr      nz, basic_call_func5
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_expr_is_float)
        or      a
        jr      z, basic_len_int
        ld      a, (basic_expr_f0)
        ld      l, a
        ld      a, (basic_expr_f1)
        ld      h, a
        xor     a
        ld      b, a
basic_len_loop:
        ld      a, (hl)
        or      a
        jr      z, basic_len_done
        inc     hl
        inc     b
        jr      basic_len_loop
basic_len_done:
        ld      a, b
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_len_int:
        ld      a, 1
        ld      (basic_expr_iv), a
        xor     a
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_call_func5:
        ld      a, (basic_primary_letter)
        cp      'C'
        jr      nz, basic_func_not
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'H'
        jr      nz, basic_func_not
        inc     hl
        ld      a, (hl)
        call    basic_upper
        cp      'R'
        jr      nz, basic_func_not
        inc     hl
        call    basic_skip
        ld      a, (hl)
        cp      '('
        jp      nz, basic_stmt_error
        inc     hl
        call    basic_expr
        jp      c, basic_stmt_error
        call    basic_skip
        ld      a, (hl)
        cp      ')'
        jp      nz, basic_stmt_error
        inc     hl
        ld      a, (basic_expr_iv)
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      de, BASIC_STR0
        add     hl, de
        ld      a, (basic_expr_iv)
        ld      (hl), a
        inc     hl
        xor     a
        ld      (hl), a
        ld      a, l
        ld      (basic_expr_f0), a
        ld      a, h
        ld      (basic_expr_f1), a
        ld      a, 2
        ld      (basic_expr_is_float), a
        ld      a, 0
        ret
basic_func_not:
        scf
        ret
basic_array_get:
        ld      a, (basic_array_count)
        or      a
        jr      z, basic_array_err
        ld      b, a
        ld      a, (basic_array_index)
        ld      c, a
        ld      hl, BASIC_ARRAY
basic_array_scan:
        ld      a, (hl)
        cp      c
        jr      z, basic_array_found
        inc     hl
        inc     hl
        inc     hl
        dec     b
        jr      nz, basic_array_scan
basic_array_err:
        scf
        ret
basic_array_found:
        inc     hl
        ld      a, (hl)
        ld      b, a
        ld      a, (basic_expr_iv)
        or      a
        jr      z, basic_array_get_elem
        cp      b
        jr      nc, basic_array_err
basic_array_get_elem:
        xor     a
        ret
basic_array_dim:
        ld      a, (basic_array_count)
        cp      BASIC_ARRAY_MAX
        jr      nc, basic_array_err
        ld      a, (basic_array_index)
        ld      l, a
        ld      h, 0
        ld      de, BASIC_ARRAY
        add     hl, de
        ld      a, (basic_array_size)
        ld      (hl), a
        inc     hl
        ld      a, (basic_array_index)
        ld      (hl), a
        inc     hl
        ld      a, 0
        ld      (hl), a
        ld      hl, basic_array_count
        inc     (hl)
        xor     a
        ret
basic_match_suffix:
        call    basic_skip
basic_match_suffix_loop:
        ld      a, (de)
        or      a
        jr      z, basic_match_suffix_end
        ld      c, a
        ld      a, (hl)
        call    basic_upper
        cp      c
        jr      nz, basic_match_suffix_bad
        inc     hl
        inc     de
        jr      basic_match_suffix_loop
basic_match_suffix_end:
        call    basic_skip
        ld      a, (hl)
        or      a
        jr      nz, basic_match_suffix_bad
        or      a
        ret
basic_match_suffix_bad:
        scf
        ret

basic_match_prefix:
        call    basic_skip
basic_match_prefix_loop:
        ld      a, (de)
        or      a
        ret     z
        ld      c, a
        ld      a, (hl)
        call    basic_upper
        cp      c
        jr      nz, basic_match_suffix_bad
        inc     hl
        inc     de
        jr      basic_match_prefix_loop

basic_find_line:
        ld      a, (basic_count)
        ld      b, a
        ld      hl, BASIC_STORE
basic_find_loop:
        ld      a, b
        or      a
        jr      z, basic_find_miss
        ld      de, (basic_line_no)
        ld      a, (hl)
        cp      e
        jr      nz, basic_find_next
        inc     hl
        ld      a, (hl)
        dec     hl
        cp      d
        jr      z, basic_find_hit
basic_find_next:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        dec     b
        jr      basic_find_loop
basic_find_hit:
        or      a
        ret
basic_find_miss:
        scf
        ret

basic_find_insert:
        ld      a, (basic_count)
        ld      b, a
        ld      hl, BASIC_STORE
basic_insert_scan:
        ld      a, b
        or      a
        ret     z
        ld      de, (basic_line_no)
        ld      a, (hl)
        cp      e
        ret     nc
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        dec     b
        jr      basic_insert_scan

; Shift B records from HL to DE backwards. HL is end of current records.
basic_shift_for_insert:
        ld      hl, BASIC_STORE
        ld      a, (basic_count)
        or      a
        ret     z
        ld      b, a
basic_shift_find_end:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        djnz    basic_shift_find_end
        ld      (basic_shift_src_end), hl
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        ld      (basic_shift_dst_end), hl
basic_shift_record:
        ld      hl, (basic_shift_src_end)
        ld      de, (basic_dst)
        or      a
        sbc     hl, de
        ret     z
        ld      hl, (basic_shift_src_end)
        dec     hl
        ld      de, (basic_shift_dst_end)
        dec     de
        ld      bc, BASIC_LINE_SIZE
        lddr
        inc     hl
        inc     de
        ld      (basic_shift_src_end), hl
        ld      (basic_shift_dst_end), de
        jr      basic_shift_record

basic_copy_text:
        ld      b, BASIC_TEXT_MAX
basic_copy_loop:
        ld      a, (de)
        ld      (hl), a
        inc     de
        inc     hl
        or      a
        ret     z
        djnz    basic_copy_loop
        xor     a
        ld      (hl), a
        ret

basic_skip:
        ld      a, (hl)
        cp      ' '
        jr      z, basic_skip_one
        cp      9
        ret     nz
basic_skip_one:
        inc     hl
        jr      basic_skip

basic_upper:
        cp      'a'
        ret     c
        cp      'z' + 1
        ret     nc
        sub     0x20
        ret

basic_readline:
        ld      ix, BASIC_INPUT
        xor     a
        ld      (basic_read_count), a
basic_read_loop:
        ld      a, SYS_CONSOLE_GETC
        rst     0x08
        ld      a, l
        cp      13
        jr      z, basic_read_done
        cp      10
        jr      z, basic_read_done
        cp      8
        jr      z, basic_read_back
        cp      127
        jr      z, basic_read_back
        ; Skip other control characters (below 0x20) the same way the Shell's
        ; readline does, so a stale NUL left in the console queue after the
        ; app's exec can never be stored as the first input byte.
        cp      0x20
        jr      c, basic_read_loop
        ld      c, a
        ld      a, (basic_read_count)
        cp      BASIC_TEXT_MAX
        jr      nc, basic_read_loop
        ld      a, c
        ld      (ix+0), a
        inc     ix
        ld      a, (basic_read_count)
        inc     a
        ld      (basic_read_count), a
        ld      e, c
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        jr      basic_read_loop
basic_read_back:
        ld      a, (basic_read_count)
        or      a
        jr      z, basic_read_loop
        dec     ix
        ld      a, (basic_read_count)
        dec     a
        ld      (basic_read_count), a
        ld      e, 8
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      e, ' '
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ld      e, 8
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        jr      basic_read_loop
basic_read_done:
        xor     a
        ld      (ix+0), a
        call    basic_crlf
        ret

basic_putc:
        push    af
        push    bc
        push    de
        push    hl
        ld      e, a
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret
basic_puts:
        ld      a, (hl)
        or      a
        ret     z
        push    hl
        call    basic_putc
        pop     hl
        inc     hl
        jr      basic_puts
basic_crlf:
        ld      a, 13
        call    basic_putc
        ld      a, 10
        jp      basic_putc

basic_print_u8:
        ld      (basic_print_value), a
        xor     a
        ld      (basic_print_started), a
        ld      a, (basic_print_value)
        ld      b, 100
        call    basic_digit
        ld      a, (basic_print_value)
        ld      b, 10
        call    basic_digit
        ld      a, (basic_print_value)
        add     a, '0'
        jp      basic_putc
basic_digit:
        ld      c, 0
basic_digit_loop:
        cp      b
        jr      c, basic_digit_done
        sub     b
        inc     c
        jr      basic_digit_loop
basic_digit_done:
        ld      (basic_print_value), a
        ld      a, c
        or      a
        jr      nz, basic_digit_output
        ld      a, (basic_print_started)
        or      a
        jr      z, basic_digit_skip
        ld      a, c
basic_digit_output:
        add     a, '0'
        call    basic_putc
        ld      a, 1
        ld      (basic_print_started), a
basic_digit_skip:
        ld      a, (basic_print_value)
        ret
basic_print_u16:
        ld      a, h
        or      a
        jr      z, basic_print_low
        ld      a, h
        call    basic_print_u8
        ld      a, l
        call    basic_print_u8
        ret
basic_print_low:
        ld      a, l
        jp      basic_print_u8

; Print a binary32 float (DE:HL) with 2 decimal places.
basic_print_float:
        push    de
        push    hl
        ; Check sign
        ld      a, d
        and     128
        jr      z, basic_print_f_pos
        ld      e, 45
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ; flip sign
        pop     hl
        pop     de
        ld      a, d
        xor     128
        ld      d, a
basic_print_f_pos:
        ; Convert to int for the whole part
        call    C80_F2I
        ld      a, l
        call    basic_print_u8
        ; Print decimal point
        ld      e, 46
        ld      a, SYS_CONSOLE_PUTC
        rst     0x08
        ; Get fraction: value - whole
        pop     hl
        pop     de
        push    de
        push    hl
        ld      a, l
        ld      l, a
        ld      h, 0
        call    C80_U2F
        call    C80_FSUB
        ; fraction * 100
        push    de
        push    hl
        ld      de, 0x42C8
        ld      hl, 0
        call    C80_FMUL
        ; convert to int
        call    C80_F2I
        ld      a, l
        call    basic_print_u8
        pop     hl
        pop     de
        ret

; Read the file path argument (the rest of the command line) into BASIC_PATH.
; HL is at the first character after the command keyword.
basic_path_arg:
        call    basic_skip
        ld      de, BASIC_PATH
        xor     a
        ld      (basic_path_len), a
basic_path_loop:
        ld      a, (hl)
        or      a
        jr      z, basic_path_done
        cp      ' '
        jr      z, basic_path_done
        ld      (de), a
        inc     de
        inc     hl
        ld      a, (basic_path_len)
        inc     a
        ld      (basic_path_len), a
        jr      basic_path_loop
basic_path_done:
        xor     a
        ld      (de), a
        ld      a, (basic_path_len)
        or      a
        ret

; Save the stored program to the path in BASIC_PATH as "NNNN text" lines.
basic_save_program:
        ld      hl, BASIC_PATH
        ld      de, (basic_cwd)
        ld      a, SYS_FS_CREATE_WRITE
        rst     0x08
        ret     c
        xor     a
        ld      (basic_write_open), a
        ld      hl, 0
        ld      (basic_write_count), hl
        xor     a
        ld      b, a
basic_save_loop:
        ld      a, b
        or      a
        jr      nz, basic_save_seek
        ld      hl, BASIC_STORE
        jr      basic_save_record
basic_save_seek:
        ld      hl, BASIC_STORE
        ld      b, a
basic_save_seek2:
        ld      de, BASIC_LINE_SIZE
        add     hl, de
        djnz    basic_save_seek2
basic_save_record:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        push    hl
        call    basic_save_u16
        pop     hl
        ld      a, ' '
        call    basic_save_char
        ld      b, BASIC_TEXT_MAX
basic_save_text:
        ld      a, (hl)
        ld      (basic_save_char_tmp), a
        inc     hl
        or      a
        jr      z, basic_save_crlf
        call    basic_save_char
        djnz    basic_save_text
basic_save_crlf:
        ld      a, 13
        call    basic_save_char
        ld      a, 10
        call    basic_save_char
        ld      a, b
        inc     a
        ld      b, a
        ld      a, (basic_count)
        cp      b
        jr      nz, basic_save_loop
        call    basic_save_finish
        ret
basic_save_char:
        ld      hl, (basic_write_count)
        ld      de, BASIC_BUF
        add     hl, de
        ld      (hl), a
        ld      hl, (basic_write_count)
        inc     hl
        ld      (basic_write_count), hl
        ld      a, h
        cp      2
        jr      nz, basic_save_char_done
        call    basic_save_block
basic_save_char_done:
        ret
basic_save_block:
        ld      hl, BASIC_BUF
        ld      bc, (basic_write_count)
        ld      a, SYS_FS_WRITE
        rst     0x08
        ret     c
        ld      de, (basic_write_count)
        or      a
        sbc     hl, de
        jr      nz, basic_save_block
        xor     a
        ret
basic_save_finish:
        ld      hl, (basic_write_count)
        or      a
        sbc     hl, hl
        call    nz, basic_save_block
        ld      a, SYS_FS_CLOSE_WRITE
        rst     0x08
        ret
basic_save_u16:
        ld      a, h
        or      a
        jr      nz, basic_save_u16_hi
        ld      a, l
        add     a, '0'
        jp      basic_save_char
basic_save_u16_hi:
        ld      a, h
        call    basic_print_u8
        ld      a, l
        call    basic_print_u8
        ret

basic_exit:
        ld      a, SYS_APP_EXIT
        rst     0x08
        ret

basic_banner:       defb "TINY BASIC 2.0 (int+float+str+arr)",13,10,"Type ? for help.",13,10,0
basic_prompt:       defb "READY> ",0
basic_help:         defb "10 FOR I=1 TO 3",13,10,"20 PRINT I;",13,10,"30 NEXT I",13,10,"RUN LIST NEW; Q exits",13,10,"LOAD <path> SAVE <path>",13,10,"PRINT ; or , suppresses line end",13,10
basic_help2:        defb "Statements: LET PRINT INPUT FOR NEXT GOTO IF REM END DIM",13,10,"Types: int float str$ arr()",13,10,"Funcs: SQR ABS INT SGN RND LEN ASC CHR$",13,10,0
basic_error:        defb "?SYNTAX",13,10,0
basic_full_text:    defb "?PROGRAM FULL",13,10,0
basic_ok:           defb "OK",13,10,0
basic_input_prompt: defb "? ",0
basic_kw_un:        defb "UN",0
basic_kw_rint:      defb "RINT",0
basic_kw_ist:       defb "IST",0
basic_kw_ew:        defb "EW",0
basic_kw_ave:       defb "AVE",0
basic_kw_et:        defb "ET",0
basic_kw_nput:      defb "NPUT",0
basic_kw_ext:       defb "EXT",0
basic_kw_hen:       defb "HEN",0
basic_kw_oto:       defb "OTO",0
basic_kw_or:        defb "OR",0
basic_kw_to:        defb "TO",0
basic_kw_tep:       defb "TEP",0
basic_vars_zero:    defs 26,0
basic_count:       defb 0
basic_line_no:     defw 0
basic_src:          defw 0
basic_dst:          defw 0
basic_stmt:         defw 0
basic_target:       defw 0
basic_var_index:    defb 0
basic_expr_value:   defb 0
basic_temp_value:   defb 0
basic_parser_hl:    defw 0
basic_shift_src_end: defw 0
basic_shift_dst_end: defw 0
basic_read_count:   defb 0
basic_pc:           defb 0
basic_scan_index:   defb 0
basic_if_left:      defb 0
basic_if_right:     defb 0
basic_if_op:        defb 0
basic_if_quote:     defb 0
basic_num_acc:      defw 0
basic_num_ptr:      defw 0
basic_flit_ptr:     defw 0
basic_flit_neg:     defb 0
basic_flit_dot:     defb 0
basic_flit_digit:   defb 0
basic_list_next:    defw 0
basic_math_acc:     defb 0
basic_print_suppress: defb 0
basic_print_newline: defb 0
basic_escape_char:  defb 0
basic_for_depth:    defb 0
basic_for_nest:     defb 0
basic_for_var:      defb 0
basic_for_start:    defb 0
basic_for_limit:    defb 0
basic_for_step:     defb 0
basic_for_body:     defb 0
basic_next_var:     defb 0
basic_next_named:   defb 0
basic_for_frames:   defs BASIC_FOR_MAX * BASIC_FOR_FRAME_SIZE,0
basic_print_value:  defb 0
basic_print_started: defb 0
basic_cwd:          defw 0
basic_path_len:     defb 0
basic_write_open:   defb 0
basic_write_count:  defw 0
basic_save_char_tmp: defb 0
basic_expr_is_float: defb 0
basic_expr_iv:      defb 0
basic_expr_f0:      defb 0
basic_expr_f1:      defb 0
basic_expr_f2:      defb 0
basic_expr_f3:      defb 0
basic_term_neg:     defb 0
basic_primary_letter: defb 0
basic_array_index:  defb 0
basic_array_size:   defb 0
basic_array_count:  defb 0
basic_str_free:     defb 0
basic_sqr_guess:    defb 0
basic_sqr_iter:     defb 0
basic_kw_im:        defb "IM",0

; Float runtime (binary32 arithmetic). Included after all BASIC code so its
; BSS variables are placed after the BASIC code in the raw output.
        include "FLOAT.ASM"