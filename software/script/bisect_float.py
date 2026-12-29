"""Revert ONLY the float-parsing edit in BASIC.ASM (keep the other 4 fixes),
to isolate whether the float code causes the assembler error.
Writes BASIC.ASM in place; the original is preserved in BASIC.FIXED.ASM.bak."""
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parents[2] / "software/src/app/basic/BASIC.ASM"
text = SRC.read_text()

def replace_once(text, old, new):
    assert text.count(old) == 1, f"expected 1 match, got {text.count(old)}:\n{old[:80]}"
    return text.replace(old, new)

# Revert the float implementation back to the stub.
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

# Remove the float BSS slots.
text = replace_once(text, "basic_num_ptr:      defw 0\nbasic_flit_ptr:     defw 0\nbasic_flit_neg:     defb 0\nbasic_flit_dot:     defb 0\nbasic_flit_digit:   defb 0\n", "basic_num_ptr:      defw 0\n")

SRC.write_text(text)
print(f"wrote {SRC} ({len(text.splitlines())} lines) [float reverted]")
