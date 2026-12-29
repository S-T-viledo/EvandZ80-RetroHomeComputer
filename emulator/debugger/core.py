"""Debugger core shared by the CLI and GUI front-ends.

This module knows how to drive a :class:`~emulator.core.machine.Machine` in a
debugging session: single-step, continue-to-breakpoint, inspect registers and
memory, disassemble, set/clear breakpoints, and evaluate simple expressions.

It is deliberately front-end agnostic: the CLI (:mod:`emulator.debugger.cli`)
and the GUI (:mod:`emulator.ui.window`) both call into this same core, so the
debugging behaviour is identical whether you are in a terminal or a window.

Everything here is hardware-level.  The debugger never assumes anything about
the operating system, the shell, or the system-call ABI -- it just reads the
Z80's registers, the 64 KiB memory map, and the I/O ports, exactly as a logic
analyzer would.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import List, Optional, Tuple

from ..core.machine import Machine
from ..core.bus import ROM_SIZE

# --------------------------------------------------------------------------- #
# Register / flag helpers
# --------------------------------------------------------------------------- #
_FLAG_NAMES = ["S", "Z", "5", "H", "3", "P", "1", "F"]  # bit 7..0 of F


def flag_bits(f: int) -> List[bool]:
    """Return the 8 flag bits (bit7..bit0) of the F register as booleans."""
    return [bool((f >> b) & 1) for b in range(7, -1, -1)]


def flag_string(f: int) -> str:
    """Human-readable flag string, e.g. ``S-0H-0-0`` (``-`` = clear)."""
    out = []
    for name, bit in zip(_FLAG_NAMES, flag_bits(f)):
        out.append(name if bit else "-")
    return "".join(out)


@dataclass
class RegisterView:
    """A snapshot of the Z80 register file for display."""
    a: int
    f: int
    b: int
    c: int
    d: int
    e: int
    h: int
    l: int
    ix: int
    iy: int
    sp: int
    pc: int
    i: int
    r: int
    alt_a: int
    alt_f: int
    alt_b: int
    alt_c: int
    alt_d: int
    alt_e: int
    alt_h: int
    alt_l: int
    iff1: bool
    iff2: bool
    halted: bool

    @classmethod
    def from_cpu(cls, cpu) -> "RegisterView":
        return cls(
            a=cpu.a, f=cpu.f, b=cpu.b, c=cpu.c, d=cpu.d, e=cpu.e,
            h=cpu.h, l=cpu.l, ix=cpu.ix, iy=cpu.iy, sp=cpu.sp, pc=cpu.pc,
            i=cpu.i, r=cpu.r,
            alt_a=cpu.alt_a, alt_f=cpu.alt_f, alt_b=cpu.alt_b, alt_c=cpu.alt_c,
            alt_d=cpu.alt_d, alt_e=cpu.alt_e, alt_h=cpu.alt_h, alt_l=cpu.alt_l,
            iff1=bool(cpu.iff1), iff2=bool(cpu.iff2), halted=bool(cpu.halted),
        )

    def main_pairs(self) -> List[Tuple[str, int]]:
        return [
            ("AF", (self.a << 8) | self.f),
            ("BC", (self.b << 8) | self.c),
            ("DE", (self.d << 8) | self.e),
            ("HL", (self.h << 8) | self.l),
            ("IX", self.ix),
            ("IY", self.iy),
            ("SP", self.sp),
            ("PC", self.pc),
        ]

    def alt_pairs(self) -> List[Tuple[str, int]]:
        return [
            ("AF'", (self.alt_a << 8) | self.alt_f),
            ("BC'", (self.alt_b << 8) | self.alt_c),
            ("DE'", (self.alt_d << 8) | self.alt_e),
            ("HL'", (self.alt_h << 8) | self.alt_l),
        ]


# --------------------------------------------------------------------------- #
# Disassembly
# --------------------------------------------------------------------------- #
def disasm_line(cpu, addr: int, data: bytes) -> Optional[Tuple[str, int]]:
    """Disassemble one instruction at ``addr`` from ``data``.

    Returns ``(text, size)`` or ``None`` if the bytes are not a valid
    instruction.
    """
    try:
        text, size = cpu._machine._disasm(data)
        return (text, size)
    except Exception:
        return None


def disasm_block(machine: Machine, addr: int, count: int) -> List[Tuple[int, str, int]]:
    """Disassemble up to ``count`` instructions starting at ``addr``.

    Returns a list of ``(address, text, size)``.  Stops early if the bytes are
    not valid instructions.
    """
    out: List[Tuple[int, str, int]] = []
    cur = addr & 0xFFFF
    for _ in range(count):
        chunk = bytes(machine.read_memory(cur + i) for i in range(8))
        res = disasm_line(machine.cpu, cur, chunk)
        if res is None:
            break
        text, size = res
        if size <= 0:
            break
        out.append((cur, text, size))
        cur = (cur + size) & 0xFFFF
    return out


# --------------------------------------------------------------------------- #
# Memory dump
# --------------------------------------------------------------------------- #
def hex_dump(machine: Machine, addr: int, count: int) -> str:
    """Classic 16-bytes-per-line hex dump with an ASCII gutter."""
    addr &= 0xFFFF
    lines = []
    for row in range((count + 15) // 16):
        base = (addr + row * 16) & 0xFFFF
        hexs = []
        asc = []
        for i in range(16):
            b = machine.read_memory(base + i)
            hexs.append("%02X" % b)
            asc.append(chr(b) if 32 <= b < 127 else ".")
        lines.append("%04X:  %s  %s" % (base, " ".join(hexs), "".join(asc)))
    return "\n".join(lines)


# --------------------------------------------------------------------------- #
# Expression evaluation (for the ``print`` command)
# --------------------------------------------------------------------------- #
def _reg_value(reg: str, cpu) -> Optional[int]:
    reg = reg.upper()
    table = {
        "A": cpu.a, "F": cpu.f, "B": cpu.b, "C": cpu.c, "D": cpu.d, "E": cpu.e,
        "H": cpu.h, "L": cpu.l, "IX": cpu.ix, "IY": cpu.iy, "SP": cpu.sp,
        "PC": cpu.pc, "I": cpu.i, "R": cpu.r,
        "AF": (cpu.a << 8) | cpu.f, "BC": (cpu.b << 8) | cpu.c,
        "DE": (cpu.d << 8) | cpu.e, "HL": (cpu.h << 8) | cpu.l,
        "A'": cpu.alt_a, "F'": cpu.alt_f, "B'": cpu.alt_b, "C'": cpu.alt_c,
        "D'": cpu.alt_d, "E'": cpu.alt_e, "H'": cpu.alt_h, "L'": cpu.alt_l,
        "AF'": (cpu.alt_a << 8) | cpu.alt_f,
        "BC'": (cpu.alt_b << 8) | cpu.alt_c,
        "DE'": (cpu.alt_d << 8) | cpu.alt_e,
        "HL'": (cpu.alt_h << 8) | cpu.alt_l,
    }
    return table.get(reg)


def eval_expr(machine: Machine, expr: str) -> Optional[str]:
    """Evaluate a simple expression and return a formatted result.

    Supports register names, ``[addr]`` memory reads, integer literals (dec,
    0x-hex), and the operators ``+ - * / & | ^ << >>``.  Anything unsupported
    returns ``None``.
    """
    expr = expr.strip()
    if not expr:
        return None

    def _mem_sub(m):
        a = m.group(1)
        val = int(a, 0) if a.lower().startswith("0x") else int(a)
        return str(machine.read_memory(val & 0xFFFF))

    expr = re.sub(r"\[\s*([0-9a-fA-Fx]+)\s*\]", _mem_sub, expr)
    # Register names (longest first to avoid A matching AF).
    for reg in ("AF'", "BC'", "DE'", "HL'", "AF", "BC", "DE", "HL",
                "IX", "IY", "SP", "PC", "A'", "F'", "B'", "C'", "D'", "E'",
                "H'", "L'", "A", "F", "B", "C", "D", "E", "H", "L", "I", "R"):
        v = _reg_value(reg, machine.cpu)
        if v is None:
            continue
        expr = re.sub(r"\b%s\b" % re.escape(reg), str(v), expr)
    if not re.fullmatch(r"[0-9xXa-fA-F+\-*/&|^<>()\s]+", expr):
        return None
    try:
        value = eval(expr, {"__builtins__": {}}, {})
        if isinstance(value, bool):
            return "true" if value else "false"
        if isinstance(value, int):
            return "0x%04X (%d)" % (value & 0xFFFF, value)
        return str(value)
    except Exception:
        return None


# --------------------------------------------------------------------------- #
# Debug session
# --------------------------------------------------------------------------- #
@dataclass
class DebugSession:
    """Holds the mutable state of a debugging session."""
    machine: Machine
    breakpoints: List[int] = field(default_factory=list)

    # -- execution --------------------------------------------------------- #
    def step(self) -> None:
        """Execute exactly one instruction."""
        self.machine.cpu.step()

    def step_over(self) -> None:
        """Execute one instruction; if it is a CALL, stop on the return."""
        cpu = self.machine.cpu
        b0 = self.machine.read_memory(cpu.pc)
        if b0 == 0xCD:  # CALL nn
            ret_addr = (cpu.pc + 3) & 0xFFFF
            temporary = ret_addr not in self.breakpoints
            if temporary:
                self.add_breakpoint(ret_addr)
            try:
                cpu.run_ticks(1 << 20)
            finally:
                if temporary:
                    self.remove_breakpoint(ret_addr)
        else:
            self.step()

    def continue_(self, ticks: int = 0) -> None:
        """Run until a breakpoint or ``ticks`` T-states (0 = until breakpoint)."""
        if ticks > 0:
            self.machine.cpu.run_ticks(ticks)
            return
        # Run in bounded chunks, stopping when the PC lands on a breakpoint or
        # the CPU halts with no pending interrupt.
        CHUNK = 1 << 20
        while True:
            self.machine.cpu.run_ticks(CHUNK)
            pc = self.machine.cpu.pc
            if pc in self.breakpoints or self.machine.cpu.halted:
                break

    # -- breakpoints ------------------------------------------------------- #
    def add_breakpoint(self, addr: int) -> None:
        addr &= 0xFFFF
        if addr not in self.breakpoints:
            self.breakpoints.append(addr)
            self.machine.cpu._machine.set_breakpoint(addr)

    def remove_breakpoint(self, addr: int) -> None:
        addr &= 0xFFFF
        if addr in self.breakpoints:
            self.breakpoints.remove(addr)
            self.machine.cpu._machine.clear_breakpoint(addr)

    def clear_breakpoints(self) -> None:
        for addr in self.breakpoints:
            self.machine.cpu._machine.clear_breakpoint(addr)
        self.breakpoints.clear()

    # -- convenience ------------------------------------------------------- #
    def registers(self) -> RegisterView:
        return RegisterView.from_cpu(self.machine.cpu)

    def disasm(self, addr: int, count: int) -> List[Tuple[int, str, int]]:
        return disasm_block(self.machine, addr, count)

    def dump(self, addr: int, count: int) -> str:
        return hex_dump(self.machine, addr, count)

    def reset(self) -> None:
        self.clear_breakpoints()
        self.machine.reset()


__all__ = [
    "RegisterView", "flag_bits", "flag_string", "disasm_line", "disasm_block",
    "hex_dump", "eval_expr", "DebugSession", "ROM_SIZE",
]
