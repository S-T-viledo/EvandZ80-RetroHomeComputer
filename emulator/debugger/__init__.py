"""Debugger package: shared core + CLI front-end.

* :mod:`emulator.debugger.core` -- front-end agnostic debug session (step,
  continue, breakpoints, registers, memory, disasm, expressions).
* :mod:`emulator.debugger.cli` -- interactive terminal debugger.

The GUI window (:mod:`emulator.ui.window`) reuses the same core, so debugging
behaviour is identical in the terminal and in the window.
"""

from .core import (
    DebugSession,
    RegisterView,
    flag_bits,
    flag_string,
    disasm_line,
    disasm_block,
    hex_dump,
    eval_expr,
)

__all__ = [
    "DebugSession",
    "RegisterView",
    "flag_bits",
    "flag_string",
    "disasm_line",
    "disasm_block",
    "hex_dump",
    "eval_expr",
]
