; Shared error-reason strings and lookup for the native tools.
; Included by ASM, LINK, C80X and C80.  Each tool defines its own `te_table`
; after including this file, because a few numeric codes mean different
; things in different tools (for example 75h is "line too long" in ASM but
; "bad token" in C80).  te_reason: A = code, returns HL = reason string.
; te_print_reason: A = code, prints it.  Unknown codes use te_generic.
;
; A table is [code byte][message word]... terminated by a zero code.

te_reason:
        ld      b, a
        ld      hl, te_table
te_reason_scan:
        ld      a, (hl)
        or      a
        jr      z, te_reason_default
        cp      b
        jr      z, te_reason_hit
        inc     hl
        inc     hl
        inc     hl
        jr      te_reason_scan
te_reason_hit:
        inc     hl
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        ret
te_reason_default:
        ld      hl, te_generic
        ret

te_print_reason:
        call    te_reason
        ld      a, SYS_CONSOLE_PUTS
        rst     0x08
        ret

te_sep:         defm ": "
                defb 0

te_generic:     defm "error"
                defb 0
te_args:        defm "arguments"
                defb 0
te_size:        defm "too big"
                defb 0
te_write:       defm "write error"
                defb 0
te_syntax:      defm "syntax"
                defb 0
te_line:        defm "long line"
                defb 0
te_number:      defm "number"
                defb 0
te_stack:       defm "stack full"
                defb 0
te_undef:       defm "undefined"
                defb 0
te_duplicate:   defm "duplicate"
                defb 0
te_space:       defm "symbols full"
                defb 0
te_divzero:     defm "div by zero"
                defb 0
te_ascii:       defm "bad char"
                defb 0
te_name:        defm "bad name"
                defb 0
te_range:       defm "out of range"
                defb 0
te_unsupported: defm "unsupported"
                defb 0
te_phase:       defm "phase"
                defb 0
te_path:        defm "bad path"
                defb 0
te_depth:       defm "too deep"
                defb 0
te_object:      defm "bad object"
                defb 0
te_crc:         defm "bad crc"
                defb 0
te_notfound:    defm "not found"
                defb 0
te_io:          defm "I/O error"
                defb 0
te_exists:      defm "exists"
                defb 0
te_full:        defm "disk full"
                defb 0
te_toolarge:    defm "too large"
                defb 0
