"""Run all moduletest bare-metal tests and report pass/fail.

Each test is a pre-built .bin loaded as ROM (starts at 0x0000). The runner
captures serial output and checks for the expected PASS signature from the
test's README.

Usage:
    python -m emulator.tools.run_moduletests
"""

from __future__ import annotations

import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import FileBackend


class _Capture:
    def __init__(self):
        self._buf = bytearray()

    def read_byte(self):
        return None

    def write_byte(self, b):
        self._buf.append(b)

    def close(self):
        pass

    def text(self):
        return bytes(self._buf).decode("ascii", "replace")


# (test name, bin path, [expected substrings], ticks, interactive?)
# Ticks are sized so the test has time to complete (at 7.3728 MHz or 3.6864 MHz).
# interactive=True means the test needs keyboard/serial input and can't pass
# in fully automated mode (it will be reported as INTERACTIVE, not FAIL).
TESTS = [
    ("rom_disable", "moduletest/rom_disable_test/rom_disable_test.bin",
     ["PASS: RAM works at 0000/2000/4000/8000"], 20_000_000, False),
    ("sio_pio_serial", "moduletest/sio_pio_serial_test/sio_pio_serial_test.bin",
     ["HELLO Z80 SIO"], 10_000_000, False),
    ("sio_echo", "moduletest/sio_pio_serial_test/sio_echo_test.bin",
     ["HELLO"], 10_000_000, True),
    ("sio_tx_counter", "moduletest/sio_pio_serial_test/sio_tx_counter_test.bin",
     ["TX"], 10_000_000, False),
    ("ctc_tick_36864", "moduletest/ctc_interrupt_test/build/36864/ctc_tick_test.bin",
     ["seconds="], 200_000_000, True),
    ("sio_rx_interrupt_36864", "moduletest/ctc_interrupt_test/build/36864/sio_rx_interrupt_test.bin",
     ["rx"], 200_000_000, True),
    ("ctc_sio_priority_36864", "moduletest/ctc_interrupt_test/build/36864/ctc_sio_priority_test.bin",
     ["PASS"], 200_000_000, True),
    ("ps2_keyboard_36864", "moduletest/ctc_interrupt_test/build/36864/ps2_keyboard_ctc_test.bin",
     ["PASS"], 200_000_000, True),
    ("cf_card", "moduletest/cf_card_test/cf_card_test.bin",
     ["8-bit PIO mode PASS", "IDENTIFY PASS"], 50_000_000, False),
    ("cf_interrupt", "moduletest/cf_interrupt_test/cf_interrupt_test.bin",
     ["CF INT HARDWARE TEST COMPLETE"], 50_000_000, True),
    ("pio_input", "moduletest/pio_monitor_test/pio_input_test.bin",
     ["PASS"], 10_000_000, True),
    ("serial_monitor", "moduletest/pio_monitor_test/serial_monitor.bin",
     ["PASS"], 10_000_000, True),
    ("memtest", "moduletest/rom_ram_test/memtest.bin",
     ["__PC__"], 20_000_000, True),
]


def run_one(name, bin_path, expected, ticks, interactive):
    if not os.path.exists(bin_path):
        return "SKIP (no bin)", ""
    with open(bin_path, "rb") as f:
        rom = f.read()
    rom = rom + b"\xFF" * (0x4000 - len(rom))

    m = Machine(rom=rom)
    cap = _Capture()
    m.set_serial_backend(cap)
    t0 = time.time()
    m.run_ticks(ticks)
    dt = time.time() - t0
    out = cap.text()
    pc = m.cpu.pc
    cap.close()
    m.close()

    # Special case: __PC__ means check the final PC (for LED-based tests).
    if "__PC__" in expected:
        # memtest passes by looping at 0x0003 (JP pass)
        if pc == 0x0003:
            return "PASS", "PC=0x%04X (pass loop)" % pc
        if interactive:
            return "INTERACTIVE (LED test, PC=0x%04X)" % pc, out
        return "FAIL (PC=0x%04X, expected 0x0003)" % pc, out

    missing = [e for e in expected if e not in out]
    if not missing:
        return "PASS", out
    if interactive:
        return "INTERACTIVE (needs input)", out
    return "FAIL (missing: %s)" % ", ".join(repr(x) for x in missing), out


def main():
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    os.chdir(repo)
    results = []
    for name, bin_path, expected, ticks, interactive in TESTS:
        status, out = run_one(name, bin_path, expected, ticks, interactive)
        results.append((name, status, out))
        tag = status.split()[0].ljust(12)
        print("[%s] %s" % (tag, name))
        lines = [l for l in out.splitlines() if l.strip()]
        for l in lines[-5:]:
            print("        | %s" % l)
    print("\n=== SUMMARY ===")
    passed = sum(1 for _, s, _ in results if s == "PASS")
    failed = sum(1 for _, s, _ in results if s.startswith("FAIL"))
    inter = sum(1 for _, s, _ in results if s.startswith("INTERACTIVE"))
    skipped = sum(1 for _, s, _ in results if s.startswith("SKIP"))
    print("PASS: %d  FAIL: %d  INTERACTIVE: %d  SKIP: %d  (total %d)" % (
        passed, failed, inter, skipped, len(results)))


if __name__ == "__main__":
    main()
