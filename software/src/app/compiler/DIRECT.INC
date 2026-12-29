; IF stack is explicit BSS: bit0=parent skipping, bit1=condition false,
; bit2=ELSE already seen. Expressions affecting layout must be known.
asm_conditional_line:
        ld      hl, ai_if
        call    asm_name_match
        jp      z, asm_do_if
        ld      hl, ai_else
        call    asm_name_match
        jp      z, asm_do_else
        ld      hl, ai_endif
        call    asm_name_match
        jp      z, asm_do_endif
        ld      a, (asm_if_skipping)
        or      a
        ret

asm_do_if:
        ld      a, (asm_if_skipping)
        or      a
        ld      c, 3
        jr      nz, asm_if_push
        call    asm_eval_operand
        ret     c
        call    asm_require_known
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      hl, (nf_value)
        ld      de, (nf_value + 2)
        ld      a, h
        or      l
        or      d
        or      e
        ld      c, 0
        jr      nz, asm_if_push
        ld      c, 2
asm_if_push:
        ld      a, (asm_if_depth)
        cp      16
        jp      nc, nf_stack_error
        ld      e, a
        ld      d, 0
        ld      hl, asm_if_stack
        add     hl, de
        ld      (hl), c
        inc     a
        ld      (asm_if_depth), a
        ld      a, c
        and     3
        ld      (asm_if_skipping), a
        ld      a, 1
        or      a
        ret
asm_if_top:
        ld      a, (asm_if_depth)
        or      a
        jp      z, asm_syntax
        dec     a
        ld      e, a
        ld      d, 0
        ld      hl, asm_if_stack
        add     hl, de
        xor     a
        ret
asm_do_else:
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_if_top
        ret     c
        bit     2, (hl)
        jp      nz, asm_syntax
        set     2, (hl)
        ld      a, (hl)
        xor     2
        ld      (hl), a
        and     3
        ld      (asm_if_skipping), a
        ld      a, 1
        or      a
        ret
asm_do_endif:
        call    asm_at_end
        jp      nz, asm_syntax
        call    asm_if_top
        ret     c
        ld      a, (hl)
        and     1
        ld      (asm_if_skipping), a
        ld      a, (asm_if_depth)
        dec     a
        ld      (asm_if_depth), a
        ld      a, 1
        or      a
        ret

asm_do_phase:
        ld      a, (ao_mode)
        or      a
        jp      nz, asm_syntax
        ld      a, (asm_phase_active)
        or      a
        jp      nz, asm_syntax
        call    asm_eval_operand
        ret     c
        call    asm_require_known
        ret     c
        call    asm_range_address
        ret     c
        call    asm_at_end
        jp      nz, asm_syntax
        ld      hl, (nf_pc)
        ld      (asm_physical_pc), hl
        ld      hl, (asm_pc_upper)
        ld      (asm_physical_pc + 2), hl
        ld      hl, (nf_value)
        ld      (nf_pc), hl
        ld      hl, 0
        ld      (asm_pc_upper), hl
        ld      (asm_phase_delta), hl
        ld      a, 1
        ld      (asm_phase_active), a
        xor     a
        ret
asm_do_dephase:
        call    asm_at_end
        jp      nz, asm_syntax
        ld      a, (asm_phase_active)
        or      a
        jp      z, asm_syntax
        ld      hl, (asm_physical_pc)
        ld      de, (asm_phase_delta)
        add     hl, de
        ld      (nf_pc), hl
        ld      hl, (asm_physical_pc + 2)
        ld      de, 0
        adc     hl, de
        ld      (asm_pc_upper), hl
        xor     a
        ld      (asm_phase_active), a
        ret
asm_check_structure:
        ld      a, (asm_phase_active)
        ld      b, a
        ld      a, (asm_if_depth)
        or      b
        jp      nz, asm_syntax
        xor     a
        ret
