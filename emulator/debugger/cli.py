"""Interactive terminal debugger for the 8-bits Z80 emulator.

Usage::

    python -m emulator.debugger.cli --rom <rom.bin> [--cf <image.img>] [options]

This is the debugging front-end for *non-graphical* programs (compilers,
interpreters, daemons, ...).  It drives the same :class:`DebugSession` core the
GUI uses, so breakpoints, stepping, register/memory views and disassembly are
identical in both.

Commands (type ``help`` at the prompt):

    s / step            single-step one instruction
    n / next            step over (a CALL returns in one step)
    c / continue        run until a breakpoint (or Ctrl-C)
    run [ticks]         run N T-states (default: until breakpoint)
    b [addr]            set a breakpoint (no addr = list)
    d addr              delete a breakpoint
    db                  delete all breakpoints
    r / registers       show the register file
    x [addr] [count]    hex dump memory (default: PC, 16 bytes)
    dis [addr] [count]  disassemble (default: PC, 8 instructions)
    p expr              evaluate an expression (regs, [mem], + - * / & | ^)
    io                  show recent I/O port activity
    rom                 show ROM-enable / RAM state
    reset               hardware reset
    help                this help
    q / quit            exit
"""

from __future__ import annotations

import sys

from ..core.machine import Machine
from .core import DebugSession, flag_string, eval_expr


class CliDebugger:
    def __init__(self, machine: Machine) -> None:
        self.session = DebugSession(machine)
        self.machine = machine
        # Keep a rolling log of the last I/O operations for the ``io`` command.
        machine.bus.io_trace = []

    # -- rendering --------------------------------------------------------- #
    def _print_state(self) -> None:
        rv = self.session.registers()
        regs = "  ".join("%s=%04X" % (n, v) for n, v in rv.main_pairs())
        print("  %s" % regs)
        ctrl = "IFF1=%d IFF2=%d I=%02X R=%02X %s%s" % (
            rv.iff1, rv.iff2, rv.i, rv.r, flag_string(rv.f),
            "  [HALT]" if rv.halted else "")
        print("  %s" % ctrl)
        for addr, text, size in self.session.disasm(rv.pc, 4):
            marker = "=>" if addr == rv.pc else "  "
            print("  %s %04X:  %-24s ; %d byte%s" % (
                marker, addr, text, size, "s" if size != 1 else ""))
        if self.session.breakpoints:
            bps = "  ".join("%04X" % b for b in sorted(self.session.breakpoints))
            print("  BP: %s" % bps)
    # -- command handlers -------------------------------------------------- #
    def _cmd(self, line: str) -> bool:
        parts = line.split()
        if not parts:
            return True
        cmd, args = parts[0].lower(), parts[1:]

        if cmd in ("q", "quit", "exit"):
            return False
        elif cmd in ("s", "step"):
            self.session.step()
        elif cmd in ("n", "next"):
            self.session.step_over()
        elif cmd in ("c", "continue", "cont"):
            self.session.continue_()
        elif cmd == "run":
            ticks = int(args[0], 0) if args else 0
            self.session.continue_(ticks)
        elif cmd in ("b", "break", "bp"):
            if not args:
                if self.session.breakpoints:
                    print("  breakpoints: " +
                          "  ".join("%04X" % b for b in sorted(self.session.breakpoints)))
                else:
                    print("  (no breakpoints)")
            else:
                self.session.add_breakpoint(int(args[0], 0))
                print("  breakpoint set at %04X" % (int(args[0], 0) & 0xFFFF))
        elif cmd in ("d", "delete"):
            if args:
                self.session.remove_breakpoint(int(args[0], 0))
                print("  breakpoint deleted")
        elif cmd in ("db", "delete-all", "dall"):
            self.session.clear_breakpoints()
            print("  all breakpoints deleted")
        elif cmd in ("r", "registers", "reg"):
            rv = self.session.registers()
            for n, v in rv.main_pairs():
                print("  %-4s = %04X" % (n, v))
            for n, v in rv.alt_pairs():
                print("  %-4s = %04X" % (n, v))
            print("  I=%02X  R=%02X  IFF1=%d IFF2=%d  flags=%s%s" % (
                rv.i, rv.r, rv.iff1, rv.iff2, flag_string(rv.f),
                "  [HALT]" if rv.halted else ""))
        elif cmd in ("x", "memory", "mem", "dump"):
            addr = int(args[0], 0) if args else self.session.registers().pc
            count = int(args[1], 0) if len(args) > 1 else 16
            print(self.session.dump(addr, count))
        elif cmd in ("dis", "disasm"):
            addr = int(args[0], 0) if args else self.session.registers().pc
            count = int(args[1], 0) if len(args) > 1 else 8
            for a, text, size in self.session.disasm(addr, count):
                print("  %04X:  %-24s ; %d" % (a, text, size))
        elif cmd in ("p", "print", "eval"):
            expr = " ".join(args)
            result = eval_expr(self.machine, expr) if expr else None
            print("  = %s" % (result if result is not None else "(empty)"))
        elif cmd == "io":
            trace = self.machine.bus.io_trace or []
            for pc, rw, port, val in trace[-16:]:
                if rw == "R":
                    print("  IN  %02X  <- %02X   (pc %04X)" % (port, val, pc))
                else:
                    print("  OUT %02X  -> %02X   (pc %04X)" % (port, val, pc))
            if not trace:
                print("  (no I/O yet)")
        elif cmd == "rom":
            print("  ROM disabled: %s" % self.machine.rom_disabled())
        elif cmd == "reset":
            self.session.reset()
            print("  reset")
        elif cmd in ("h", "help", "?"):
            print(__doc__)
        else:
            print("  unknown command '%s' (try 'help')" % cmd)
        return True

    # -- main loop --------------------------------------------------------- #
    def run(self) -> None:
        print("8-bits Z80 debugger  (type 'help' for commands)")
        self._print_state()
        while True:
            try:
                line = input("(z80) ").strip()
            except (EOFError, KeyboardInterrupt):
                print()
                break
            if not self._cmd(line):
                break
            self._print_state()
        self.machine.close()


def main(argv=None):
    from ..__main__ import main as launch
    return launch(["--debug", *(sys.argv[1:] if argv is None else argv)])


if __name__ == "__main__":
    sys.exit(main())
