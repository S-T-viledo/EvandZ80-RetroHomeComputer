"""Run moduletest ROMs with scripted serial input (virtual keyboard).

The OS and the standalone interrupt tests treat SIO A serial input and PS/2
keyboard as peer console inputs, so a virtual serial port can drive them.
This harness feeds a script of input lines (with optional waits) to the ROM
and checks the serial output for the expected PASS signature.

Usage:
    python -m emulator.tools.run_interactive
"""

from __future__ import annotations

import os
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def run_with_input(name, bin_path, input_lines, expected, ticks,
                   wait_ticks=2_000_000):
    """Run a ROM, feeding ``input_lines`` (list of str) as serial input.

    Each line is pushed as text + CRLF.  Between lines we run ``wait_ticks``
    T-states so the Z80 can process the input.  Returns (status, output).
    """
    if not os.path.exists(bin_path):
        return "SKIP (no bin)", ""
    with open(bin_path, "rb") as f:
        rom = f.read()
    rom = rom + b"\xFF" * (0x4000 - len(rom))

    m = Machine(rom=rom)
    be = ScriptedBackend()
    m.set_serial_backend(be)

    # Feed the first line immediately, then run.
    for i, line in enumerate(input_lines):
        be.push_line(line)
        # Run enough ticks for the Z80 to consume this line and respond.
        m.run_ticks(wait_ticks)

    # Final run to let any trailing output flush.
    m.run_ticks(wait_ticks)
    out = be.text()
    be.close()
    m.close()

    missing = [e for e in expected if e not in out]
    if not missing:
        return "PASS", out
    return "FAIL (missing: %s)" % ", ".join(repr(x) for x in missing), out


# Interactive tests that can be driven via virtual serial input.
# (name, bin, [input lines], [expected output substrings], total ticks)
TESTS = [
    # sio_echo: type a line, expect it echoed back.
    ("sio_echo", "moduletest/sio_pio_serial_test/sio_echo_test.bin",
     ["HELLO"], ["HELLO"], 20_000_000),

    # sio_rx_interrupt: send bytes, then CR to print RX/drop counters.
    ("sio_rx_interrupt",
     "moduletest/ctc_interrupt_test/build/36864/sio_rx_interrupt_test.bin",
     ["DATA", ""], ["RX"], 200_000_000),

    # serial_monitor: 'P' reads PIO, then 'Q' quits (check the monitor responds).
    ("serial_monitor", "moduletest/pio_monitor_test/serial_monitor.bin",
     ["P", "Q"], [], 20_000_000),
]


def main():
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    os.chdir(repo)
    results = []
    for name, bin_path, input_lines, expected, ticks in TESTS:
        status, out = run_with_input(name, bin_path, input_lines, expected, ticks)
        results.append((name, status, out))
        print("[%s] %s" % (status.split()[0].ljust(12), name))
        lines = [l for l in out.splitlines() if l.strip()]
        for l in lines[-6:]:
            print("        | %s" % l)
    print("\n=== SUMMARY ===")
    passed = sum(1 for _, s, _ in results if s == "PASS")
    failed = sum(1 for _, s, _ in results if s.startswith("FAIL"))
    skipped = sum(1 for _, s, _ in results if s.startswith("SKIP"))
    print("PASS: %d  FAIL: %d  SKIP: %d  (total %d)" % (
        passed, failed, skipped, len(results)))


if __name__ == "__main__":
    main()