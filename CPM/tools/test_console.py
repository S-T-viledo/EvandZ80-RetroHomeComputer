#!/usr/bin/env python3
"""P2 smoke test: run console_test.bin in the emulator and verify the CBIOS console.

The test ROM (CPM/bios/console_test.asm, which includes the very same
console.inc as the shipping BIOS) prints a banner over SIO A and then echoes
every received character.  We inject "HELLO\\r\\n" and assert that both the
banner and the echo show up in the captured serial output.  This exercises
sio_a_init + CONOUT (output) + CONIN (input) against the emulator's SIO model.

Run from the repo root:
    python CPM/tools/test_console.py
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

ROM = os.path.join(ROOT, "CPM", "build", "console_test.bin")
BANNER = "CPM CBIOS CONSOLE TEST"
INJECTED = b"HELLO\r\n"


def main():
    with open(ROM, "rb") as f:
        rom = f.read()

    m = Machine(rom=rom)
    sb = ScriptedBackend(initial=INJECTED)
    m.set_serial_backend(sb)
    m.run_ticks(20_000_000)
    out = sb.text()
    m.close()

    print("captured output: %r" % out)
    failures = []
    if BANNER not in out:
        failures.append("banner %r missing" % BANNER)
    if "HELLO" not in out:
        failures.append("echo 'HELLO' missing (CONIN/sio_getc failed?)")
    if failures:
        for f in failures:
            print("FAIL:", f)
        return 1
    print("PASS: CBIOS console works in the emulator "
          "(SIO init + CONOUT + CONIN/sio_getc)")
    return 0


if __name__ == "__main__":
    sys.exit(main())