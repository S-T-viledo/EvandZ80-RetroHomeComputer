; TINY BASIC for the Z80 OS console. Inspired by the line-numbered
; Tiny BASIC / Microsoft BASIC family. Device and file statements are
; shared with the direct prompt. Program grows up and arrays grow down.
        include "/SRC/COMMON/ABI.INC"
BASIC_TEXT_MAX equ 120
BASIC_INPUT equ 0xC380
        org APP_LOAD_BASE
basic_main:
        ld (vm_stack),sp
        call vm_new
        ld hl,basic_banner
        call basic_puts
basic_repl:
        ld sp,(vm_stack)
        xor a
        ld (vm_running),a
        call vm_prompt
        ld hl,BASIC_INPUT
        call basic_skip
        ld a,(hl)
        or a
        jr z,basic_repl
        cp '0'
        jp c,vm_direct
        cp '9'+1
        jp nc,vm_direct
        call basic_number
        jp c,vm_error
        ld (basic_target),de
        call basic_skip
        ld (vm_source),hl
        ld b,0
vm_length:
        ld a,(hl)
        or a
        jr z,vm_size
        inc hl
        inc b
        jr vm_length
vm_size:
        ld a,b
        or a
        jr z,vm_empty
        cp BASIC_TEXT_MAX+1
        jp nc,vm_error
        add a,4
vm_empty:
        ld (vm_sizebyte),a
        call vm_find
        ld (vm_pos),hl
        ld b,0
        jr nz,vm_notfound
        ld b,(hl)
vm_notfound:
        ld a,(vm_sizebyte)
        ld c,a
        sub b
        ld e,a
        sbc a,a
        ld d,a
        push bc
        ld hl,(vm_end)
        add hl,de
        ld (vm_newend),hl
        ex de,hl
        ld hl,(vm_heap)
        or a
        sbc hl,de
        jp c,vm_full
        pop bc
        ld hl,(vm_pos)
        ld e,b
        ld d,0
        add hl,de
        push hl
        ex de,hl
        ld hl,(vm_end)
        or a
        sbc hl,de
        ld a,h
        or l
        ld b,h
        ld c,l
        pop hl
        jr z,vm_copy
        push hl
        ld hl,(vm_newend)
        ld de,(vm_end)
        or a
        sbc hl,de
        pop hl
        jr c,vm_shrink
        ld hl,(vm_end)
        ld de,(vm_newend)
        dec hl
        dec de
        lddr
        jr vm_copy
vm_shrink:
        ex de,hl
        ld hl,(vm_pos)
        ld a,(vm_sizebyte)
        push bc
        ld b,0
        ld c,a
        add hl,bc
        pop bc
        ex de,hl
        ldir
vm_copy:
        ld hl,(vm_newend)
        ld (vm_end),hl
        ld a,(vm_sizebyte)
        or a
        jp z,basic_repl
        ld hl,(vm_pos)
        ld de,(basic_target)
        ld (hl),a
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        ld hl,(vm_source)
        sub 3
        ld c,a
        ld b,0
        ldir
        jp basic_repl
vm_prompt:
        ld hl,basic_prompt
        call basic_puts
        jp basic_readline
vm_direct:
        call basic_command
        jp basic_repl
vm_full:
        ld hl,basic_full_text
        jr vm_fail
vm_error:
        ld hl,basic_error
vm_fail:
        ld sp,(vm_stack)
        push hl
        call av_release
        pop hl
        call basic_puts
        jp basic_repl
vm_new:
        ld hl,BASIC_STORE
        ld (vm_end),hl
vm_clear:
        ld hl,BASIC_INPUT
        ld (vm_heap),hl
        ld hl,vm_data
        ld de,vm_data+1
        ld bc,vm_data_end-vm_data-1
        ld (hl),0
        ldir
        ret
; A length byte precedes each line number and NUL-terminated body.
vm_next:
        ld e,(hl)
        ld d,0
        add hl,de
        ret
vm_atend:
        ld de,(vm_end)
        or a
        sbc hl,de
        add hl,de
        ret
vm_find:
        ld hl,BASIC_STORE
vm_seek:
        call vm_atend
        jr z,vm_missing
        push hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,(basic_target)
        or a
        sbc hl,de
        pop hl
        ret nc
        call vm_next
        jr vm_seek
vm_missing:
        ld a,1
        or a
        ret

; Commands are recognized as whole words.
basic_command:
        call    basic_skip
        ld (basic_stmt),hl
        inc hl
        call basic_skip
        ld a,(hl)
        ld hl,(basic_stmt)
        cp '='
        jp z,basic_assignment
        cp '('
        jp z,basic_assignment
        call bf_commands
        ret nc
        call    av_lookup
        ret     nc
        ld      a, (hl)
        call    basic_upper
        cp      'R'
        jp z, basic_cmd_run
        cp      'L'
        jp z, basic_cmd_list
        cp      'N'
        jp z, basic_cmd_new
        cp      'Q'
        jp      z, basic_exit
        cp      '?'
        jp z, basic_cmd_help
        ld      (basic_stmt), hl
        call    basic_execute
        ret
basic_cmd_run:
        inc     hl
        ld      de, basic_kw_un
        call    basic_match_suffix
        jp c, basic_error_ret
        xor     a
        ld      (av_pending), a
        call    basic_run
        jp      av_release
basic_cmd_list:
        inc     hl
        ld      de, basic_kw_ist
        call    basic_match_suffix
        jp c, basic_error_ret
        ld hl,BASIC_STORE
basic_list_loop:
        call vm_atend
        ret z
        push hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ex de,hl
        call basic_print_u16
        ld a,32
        call basic_putc
        pop hl
        call basic_puts
        call basic_crlf
        pop hl
        call vm_next
        jr basic_list_loop
basic_cmd_new:
        inc hl
        ld de,basic_kw_ew
        call basic_match_suffix
        jp c,basic_error_ret
        call vm_new
        jp bf_ok
basic_cmd_help:
        ld      hl, basic_help
        jp      basic_puts
basic_error_ret:
        ld      hl, basic_error
        jp      basic_puts

; Run stored statements in line-number order (the store is sorted).
basic_run:
        ld a,1
        ld (vm_running),a
        call vm_clear
        ld hl,BASIC_STORE
        ld (basic_pc),hl
basic_run_step:
        call av_break
        ret c
        ld hl,(basic_pc)
        call vm_atend
        ret z
        push hl
        call vm_next
        ld (basic_pc),hl
        pop hl
        inc hl
        inc hl
        inc hl
        ld (basic_stmt),hl
        call basic_execute
        cp 1
        jr nz,basic_run_step
        ret
basic_goto:
        call vm_find
        jp nz,vm_error
        ld (basic_pc),hl
        xor a
        ret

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
        cp '('
        jr z,vm_assign
        cp '='
        jr nz,basic_execute_not_assignment
vm_assign:
        ld      hl, (basic_parser_hl)
        jp      basic_assignment
basic_execute_not_assignment:
        ld      hl, (basic_parser_hl)
        ld      a, (hl)
        call    basic_upper
basic_execute_keyword:
        call    av_lookup
        ret     nc
        cp 'D'
        jp z,vm_dim
        cp 'R'
        jr z,basic_stmt_rem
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
        cp      '"'
        jr      nz, basic_print_expr
        call    basic_print_quoted
        jp      c, basic_stmt_error
        jr      basic_print_item_end
basic_print_expr:
        call    basic_expr
        jp      c, basic_stmt_error
        push hl
        call num_print
        pop hl
        xor     a
        ld      (basic_print_newline), a
basic_print_item_end:
        xor a
        ld (basic_print_suppress),a
        call    basic_skip
        ld      a, (hl)
        cp      '"'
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
        cp      '"'
        jr      z, basic_print_quote_done
        cp      92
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
        include "LOOP.INC"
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
        call vm_ref
        push de
        call basic_skip
        ld a,(hl)
        cp '='
        jp nz,vm_error
        inc hl
        jr vm_assign_value
basic_stmt_input:
        inc hl
        ld de,basic_kw_nput
        call basic_match_prefix
        jp c,vm_error
        call vm_ref
        push de
        ld hl,basic_input_prompt
        call basic_puts
        call basic_readline
        ld hl,BASIC_INPUT
vm_assign_value:
        call basic_expr
        call basic_is_else
        jr z,vm_store
        ld a,(hl)
        or a
        jp nz,vm_error
vm_store:
        pop de
        ld hl,num
        ld bc,5
        ldir
        xor a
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
        ld de,(num)
        push de
        ld de,(num+2)
        push de
        ld a,(num+4)
        push af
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
        pop af
        ld (leftval+4),a
        pop de
        ld (leftval+2),de
        pop de
        ld (leftval),de
        push hl
        call num_compare
        ld (vm_cmp),a
        pop hl
        call    basic_skip
        ld      a, (hl)
        call    basic_upper
        cp      'T'
        jp      nz, basic_stmt_error
        inc     hl
        ld      de, basic_kw_hen
        call    basic_match_prefix
        jp      c, basic_stmt_error
        ld a,(vm_cmp)
        ld b,a
        ld a,(basic_if_op)
        cp b
        jr nz,basic_if_not_taken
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
        cp      '"'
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
        call    av_release
        ld      hl, basic_error
        call    basic_puts
        ld      a, 1
        ret

        include "NUMBER.INC"
        include "ARRAY.INC"
basic_number:
        call    basic_skip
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
        ; DE = DE*10 + digit; reject overflow beyond 65535.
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
        or      a
        ret
basic_num_bad:
        scf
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
        ld a,(vm_cr)
        ld b,a
        xor a
        ld (vm_cr),a
        ld a,l
        cp 10
        jr nz,vm_getcr
        ld a,b
        or a
        jr nz,basic_read_loop
        jr basic_read_done
vm_getcr:
        cp 13
        jr nz,vm_getchar
        ld (vm_cr),a
        jr basic_read_done
vm_getchar:
        cp      8
        jr      z, basic_read_back
        cp      127
        jr      z, basic_read_back
        ld      c, a
        ld      a, (basic_read_count)
        cp      BASIC_TEXT_MAX+6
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
        ld de,bf_num
        call bf_decimal
        xor a
        ld (de),a
        ld hl,bf_num
        jp basic_puts
bf_num: ds 6,0


basic_exit:
        call    av_release
        ld      a, SYS_APP_EXIT
        rst     0x08
        ret

basic_banner:       defb "TINY BASIC 3.0 / GPU + PSG",13,10,"Type ? for help.",13,10,0
basic_prompt:       defb "READY> ",0
basic_help:
        db "RUN LIST NEW LOAD SAVE Q",13,10
        db "LET PRINT INPUT FOR NEXT IF GOTO END REM DIM FRE INT FLOAT",13,10
        db "SCREEN CLS PLOT LINE RECT FILL TRI DRAW FLIP SCROLL CURSOR",13,10
        db "SOUND NOTE NOISE SILENCE WAIT TICKS INKEY GETKEY COLOR LOCATE",13,10
        db "MOUSEON MOUSE MOUSEOFF",13,10,0
basic_error:        defb "?SYNTAX",13,10,0
basic_full_text:    defb "?PROGRAM FULL",13,10,0
basic_ok:           defb "OK",13,10,0
basic_input_prompt: defb "? ",0
basic_kw_un:        defb "UN",0
basic_kw_rint:      defb "RINT",0
basic_kw_ist:       defb "IST",0
basic_kw_ew:        defb "EW",0
basic_kw_et:        defb "ET",0
basic_kw_nput:      defb "NPUT",0
basic_kw_ext:       defb "EXT",0
basic_kw_hen:       defb "HEN",0
basic_kw_oto:       defb "OTO",0
basic_kw_or:        defb "OR",0
basic_kw_to:        defb "TO",0
basic_kw_tep:       defb "TEP",0
basic_stmt: dw 0
basic_target: dw 0
basic_parser_hl: dw 0
basic_read_count: db 0
basic_pc: dw 0
basic_if_op: db 0
basic_if_quote: db 0
basic_num_acc: dw 0
basic_num_ptr: dw 0
basic_print_suppress: db 0
basic_print_newline: db 0
basic_escape_char: db 0
basic_print_value: db 0
basic_print_started: db 0
vm_running: db 0
vm_cr: db 0
vm_stack: dw 0
vm_end: dw 0
vm_heap: dw 0
vm_cmp: db 0
vm_newend: dw 0
vm_source: dw 0
vm_pos: dw 0
vm_sizebyte: db 0
vm_data:
vm_depth: db 0
vm_frames: ds 14*12,0
vm_vars: ds 26*5,0
vm_arrays: ds 26*6,0
vm_data_end:
        include "FLOAT.ASM"
        include "FILES.INC"
        include "AV.INC"
        include "/LIB80/ASM/DEVICE.INC"
        include "/LIB80/ASM/GPU.INC"

BASIC_STORE:
