"""Drive BASICV02 in the emulator: test arrays and LOAD "file".

Boots the real ROM + CF image, runs the BASICV02 app from the TEST directory,
feeds BASIC statements over the virtual serial port, and checks the output.

Usage:
    python -m emulator.tools.test_basic_v02
"""
from __future__ import annotations

import os
import sys

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def main():
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    os.chdir(repo)

    rom = open("z80-os/rom/bin/z80_os_boot_rom_v2.bin", "rb").read()
    cf = open("z80-os/CFCONTENT/cf_image.img", "rb").read()
    m = Machine(rom=rom, cf_image=cf)
    sb = ScriptedBackend()
    m.set_serial_backend(sb)

    # Boot to the shell.
    for _ in range(16):
        m.run_ticks(1_000_000)
    print("=== BOOT ===")
    print(sb.text())

    # Move to the TEST directory and launch BASICV02.
    sb.push_line("CD TEST")
    for _ in range(8):
        m.run_ticks(1_000_000)
    sb.push_line("RUN BASICV02.ZE")
    for _ in range(12):
        m.run_ticks(1_000_000)
    print("=== BASIC STARTED ===")
    print(sb.text())

    # Feed BASIC statements.  Each is a single line; the interpreter echoes
    # nothing for stored lines, so we check the printed results.
    lines = [
        "DIM X(3)",
        "10 X(0)=4",
        "20 X(1)=9",
        "30 X(2)=16",
        "40 X(3)=25",
        "50 PRINT X(0),X(1),X(2),X(3)",
        "60 PRINT X(0)+X(1)+X(2)+X(3)",
        "RUN",
    ]
    for ln in lines:
        sb.push_line(ln)
        for _ in range(10):
            m.run_ticks(1_000_000)

    print("=== AFTER ARRAY TEST ===")
    out = sb.text()
    print(out)

    # Now test LOAD: load the ARRTEST.BAS program file and run it.
    sb.push_line("LOAD \"ARRTEST.BAS\"")
    for _ in range(16):
        m.run_ticks(1_000_000)
    sb.push_line("RUN")
    for _ in range(16):
        m.run_ticks(1_000_000)

    print("=== AFTER LOAD TEST ===")
    out = sb.text()
    print(out)

    # Check expected results.
    checks = {
        "array values 4 9 16 25": "4 9 16 25" in out or "4 9 16 25" in out.replace("\r", ""),
        "array sum 54": "54" in out,
        "loaded program prints ARRAY TEST": "ARRAY TEST" in out,
        "loaded program squares 0 1 4 9": "0 1 4 9" in out,
        "loaded program A+B=300": "300" in out,
    }
    print("=== CHECKS ===")
    ok = True
    for name, passed in checks.items():
        print(("PASS" if passed else "FAIL"), name)
        ok = ok and passed
    print("=== RESULT:", "PASS" if ok else "FAIL", "===")
    m.close()
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
