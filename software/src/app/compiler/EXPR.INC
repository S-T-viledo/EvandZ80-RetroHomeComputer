; Iterative shunting-yard evaluation. Two bounded BSS stacks, no recursion.
; nf_cursor=input; NC/nf_value=result; C/A=error. Absolute 32-bit values
; Absolute arithmetic or typed metadata is selected by the including tool.
nf_eval:
        xor     a
        ld      (nf_value_count), a
        ld      (nf_operator_count), a
        inc     a
        ld      (nf_expected), a
nf_eval_next:
        call    nf_lex
        ret     c
        ld      (nf_incoming), a
        ld      a, (nf_expected)
        or      a
        jp      z, nf_eval_after_value
        ld      a, (nf_incoming)
        cp      NF_TOKEN_VALUE
        jr      z, nf_eval_value
        cp      NF_TOKEN_NAME
        jr      z, nf_eval_name
        cp      NF_OPEN
        jr      z, nf_eval_push_operator
        cp      NF_ADD
        ld      a, NF_POS
        jr      z, nf_eval_unary
        ld      a, (nf_incoming)
        cp      NF_SUB
        ld      a, NF_NEG
        jr      z, nf_eval_unary
        ld      a, (nf_incoming)
        cp      NF_LOW
        jr      z, nf_eval_unary
        cp      NF_HIGH
        jr      z, nf_eval_unary
        cp      NF_NOT
        jp      nz, nf_syntax_error
nf_eval_unary:
        ld      (nf_incoming), a
nf_eval_push_operator:
        call    nf_push_operator
        ret     c
        jr      nf_eval_next
nf_eval_name:
        call    nf_lookup
        ret     c
        ld      de, nf_value
        ld      bc, 4
        ldir
nf_eval_value:
        call    nf_push_value
        ret     c
        xor     a
        ld      (nf_expected), a
        jr      nf_eval_next

nf_eval_after_value:
        ld      a, (nf_incoming)
        or      a
        jr      z, nf_eval_finish
        cp      NF_CLOSE
        jr      z, nf_eval_close
        cp      NF_OPEN
        jp      nc, nf_syntax_error
nf_eval_reduce:
        ld      a, (nf_operator_count)
        or      a
        jr      z, nf_eval_binary_push
        call    nf_peek_operator
        cp      NF_OPEN
        jr      z, nf_eval_binary_push
        ld      e, a
        ld      d, 0
        ld      hl, nf_precedence
        add     hl, de
        ld      b, (hl)
        ld      a, (nf_incoming)
        ld      e, a
        ld      hl, nf_precedence
        add     hl, de
        ld      a, b
        cp      (hl)
        jr      c, nf_eval_binary_push
        call    nf_reduce_one
        ret     c
        jr      nf_eval_reduce
nf_eval_binary_push:
        call    nf_push_operator
        ret     c
        ld      a, 1
        ld      (nf_expected), a
        jp      nf_eval_next
nf_eval_close:
        ld      a, (nf_operator_count)
        or      a
        jp      z, nf_syntax_error
        call    nf_peek_operator
        cp      NF_OPEN
        jr      z, nf_eval_pop_open
        call    nf_reduce_one
        ret     c
        jr      nf_eval_close
nf_eval_pop_open:
        ld      a, (nf_operator_count)
        dec     a
        ld      (nf_operator_count), a
        jp      nf_eval_next
nf_eval_finish:
        ld      a, (nf_operator_count)
        or      a
        jr      z, nf_eval_done
        call    nf_peek_operator
        cp      NF_OPEN
        jp      z, nf_syntax_error
        call    nf_reduce_one
        ret     c
        jr      nf_eval_finish
nf_eval_done:
        ld      a, (nf_value_count)
        cp      1
        jp      nz, nf_syntax_error
        ld      de, nf_value
        jp      nf_pop_value

nf_push_operator:
        ld      a, (nf_operator_count)
        cp      NF_STACK_SIZE
        jp      nc, nf_stack_error
        ld      e, a
        ld      d, 0
        ld      hl, nf_operators
        add     hl, de
        ld      a, (nf_incoming)
        ld      (hl), a
        ld      a, e
        inc     a
        ld      (nf_operator_count), a
        xor     a
        ret
nf_peek_operator:
        ld      a, (nf_operator_count)
        dec     a
        ld      e, a
        ld      d, 0
        ld      hl, nf_operators
        add     hl, de
        ld      a, (hl)
        ret
nf_push_value:
        ld      a, (nf_value_count)
        cp      NF_STACK_SIZE
        jr      nc, nf_stack_error
        call    NF_META_PUSH
        inc     a
        ld      (nf_value_count), a
        dec     a
        add     a, a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, nf_values
        add     hl, de
        ex      de, hl
        ld      hl, nf_value
        ld      bc, 4
        ldir
        xor     a
        ret
; DE=destination, top value copied and popped.
nf_pop_value:
        ld      a, (nf_value_count)
        or      a
        jr      z, nf_syntax_error
        dec     a
        ld      (nf_value_count), a
        call    NF_META_POP
        add     a, a
        add     a, a
        ld      c, a
        ld      b, 0
        ld      hl, nf_values
        add     hl, bc
        ld      bc, 4
        ldir
        xor     a
        ret
nf_reduce_one:
        call    nf_peek_operator
        ld      (nf_apply_op), a
        ld      a, (nf_operator_count)
        dec     a
        ld      (nf_operator_count), a
        ld      de, nf_rhs
        call    nf_pop_value
        ret     c
        ld      a, (nf_apply_op)
        cp      NF_POS
        jr      nc, nf_reduce_apply
        ld      de, nf_lhs
        call    nf_pop_value
        ret     c
nf_reduce_apply:
        call    NF_APPLY_ROUTINE
        ret     c
        ld      hl, nf_result
        ld      de, nf_value
        ld      bc, 4
        ldir
        call    NF_META_RESULT
        jp      nf_push_value
nf_stack_error:
        ld      a, NF_ERR_STACK
        scf
        ret
nf_syntax_error:
        ld      a, NF_ERR_SYNTAX
        scf
        ret

; Larger number means tighter binding. Comparisons below bit shifts/add.
nf_precedence:
        defb    0, 1, 2, 3, 4, 4, 4, 4, 4, 4
        defb    5, 5, 6, 6, 7, 7, 7, 0, 8, 8, 8, 8, 8
