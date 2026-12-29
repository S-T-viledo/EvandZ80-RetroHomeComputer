"""Revert the 5 expression-evaluator fixes in BASIC.ASM to reconstruct the
original (buggy) source, for diagnostic comparison. Writes BASIC.ORIG.ASM."""
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parents[2] / "software/src/app/basic/BASIC.ASM"
text = SRC.read_text()

def replace_once(text, old, new):
    assert text.count(old) == 1, f"expected exactly 1 match, got {text.count(old)}:\n{old[:80]}"
    return text.replace(old, new)

# 1. basic_factor: remove the jp basic_factor_loop
text = replace_once(
    text,
    "basic_factor:\n        call    basic_primary\n        ret     c\n        jp      basic_factor_loop\nbasic_factor_loop:",
    "basic_factor:\n        call    basic_primary\n        ret     c\nbasic_factor_loop:",
)

# 2. basic_number: restore the DE-return stub
text = replace_once(
    text,
    "basic_number:\n        call    basic_parse_number\n        ret     c\n        ; basic_parse_number returns the integer value in (basic_expr_iv) with\n        ; the high byte guaranteed zero (it rejects values above 255).  Reject\n        ; float literals (which set basic_expr_is_float); otherwise publish the\n        ; parsed value into DE, which is what the callers (line numbers, DIM,\n        ; INPUT, GOTO) read.\n        ld      a, (basic_expr_is_float)\n        or      a\n        jp      nz, basic_num_bad\n        ld      a, (basic_expr_iv)\n        ld      e, a\n        ld      d, 0\n        ret",
    "basic_number:\n        call    basic_parse_number\n        ret     c\n        ; basic_parse_number returns the integer value in DE.  Reject float\n        ; literals (which set basic_expr_is_float); otherwise DE is already\n        ; the parsed value, so return it unchanged.\n        ld      a, (basic_expr_is_float)\n        or      a\n        jp      nz, basic_num_bad\n        ret",
)

# 3. basic_parse_float: restore the stub (replace the whole implementation)
start = text.index("basic_parse_float:")
end = text.index("basic_parse_u8:")
stub = (
    "basic_parse_float:\n"
    "        ld      a, 1\n"
    "        ld      (basic_expr_is_float), a\n"
    "        ; C80_FLIT expects the decimal text to be inline after the CALL\n"
    "        ; instruction (it POPs the return address as the text pointer).\n"
    "        ; The BASIC interpreter's text lives in a RAM buffer, so we cannot use\n"
    "        ; C80_FLIT directly.  Reject float literals for now; integer parsing\n"
    "        ; (the common case for line numbers) is handled by basic_parse_number.\n"
    "        scf\n"
    "        ret\n\n"
)
text = text[:start] + stub + text[end:]

# 4. arrays: restore the original basic_array_get / basic_array_dim
start = text.index("; Array support: DIM A(n) and A(i).")
end = text.index("basic_match_suffix:")
orig_arrays = (
    "; Array support: DIM A(n) and A(i).\n"
    "; basic_array_get: A = array index (0-25), (basic_array_index) = letter.\n"
    "; Returns A = element value. Carry = error.\n"
    "basic_array_get:\n"
    "        ld      a, (basic_array_count)\n"
    "        or      a\n"
    "        jr      z, basic_array_err\n"
    "        ld      b, a\n"
    "        ld      a, (basic_array_index)\n"
    "        ld      c, a\n"
    "        ld      hl, BASIC_ARRAY\n"
    "basic_array_scan:\n"
    "        ld      a, (hl)\n"
    "        cp      c\n"
    "        jr      z, basic_array_found\n"
    "        inc     hl\n"
    "        inc     hl\n"
    "        inc     hl\n"
    "        dec     b\n"
    "        jr      nz, basic_array_scan\n"
    "basic_array_err:\n"
    "        scf\n"
    "        ret\n"
    "basic_array_found:\n"
    "        inc     hl\n"
    "        inc     hl\n"
    "        ld      a, (basic_array_index)\n"
    "        ld      l, a\n"
    "        ld      h, 0\n"
    "        add     hl, hl\n"
    "        ld      de, BASIC_ARRAY\n"
    "        add     hl, de\n"
    "        ld      a, (hl)\n"
    "        or      a\n"
    "        ret\n"
    "\n"
    "; basic_array_dim: A = array index, (basic_array_index) = letter,\n"
    "; (basic_array_size) = size. Sets up the array. Carry = error.\n"
    "basic_array_dim:\n"
    "        ld      a, (basic_array_count)\n"
    "        cp      BASIC_ARRAY_MAX\n"
    "        jr      nc, basic_array_err\n"
    "        ld      a, (basic_array_index)\n"
    "        ld      l, a\n"
    "        ld      h, 0\n"
    "        ld      de, BASIC_ARRAY\n"
    "        add     hl, de\n"
    "        ld      a, (basic_array_size)\n"
    "        ld      (hl), a\n"
    "        inc     hl\n"
    "        ld      a, (basic_array_index)\n"
    "        ld      (hl), a\n"
    "        inc     hl\n"
    "        ld      a, 0\n"
    "        ld      (hl), a\n"
    "        ld      hl, basic_array_count\n"
    "        inc     (hl)\n"
    "        xor     a\n"
    "        ret\n"
    "\n"
)
text = text[:start] + orig_arrays + text[end:]

# 5. BSS: remove the added slots
text = replace_once(text, "basic_num_ptr:      defw 0\nbasic_flit_ptr:     defw 0\nbasic_flit_neg:     defb 0\nbasic_flit_dot:     defb 0\nbasic_flit_digit:   defb 0\n", "basic_num_ptr:      defw 0\n")
text = replace_once(text, "basic_array_count:  defb 0\nbasic_array_base:   defb 0\n", "basic_array_count:  defb 0\n")

# Optional: revert ONLY the float edit (for bisection).
if "--float-only" in sys.argv:
    pass  # (float already reverted above in step 3)

out = SRC.parent / "BASIC.ORIG.ASM"
out.write_text(text)
print(f"wrote {out} ({len(text.splitlines())} lines)")
