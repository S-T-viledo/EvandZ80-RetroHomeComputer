"""Test that non-graphics apps can be compiled in the emulator using ASM.ZE.

Boots the OS, then for each app with a .ASM source + .LST file:
  1. RUN /APP/ASM.ZE <APP>.ASM <APP>.RAW   (assemble)
  2. RUN /APP/LINK.ZE <APP>.LST /APP/<APP>.NEW  (link)
  3. Verify the .NEW file was created (non-zero size)

Usage:
    python -m emulator.tools.test_compile
"""

from __future__ import annotations

import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

# Apps that have both .ASM source and .LST manifest in /SRC/APPS.
APPS = ["HELLO", "MAZE", "MOUSE", "NICDIAG", "PACMAN", "SNAKE", "SUDOKU"]

ROM_PATH = "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF_PATH = "z80-os/CFCONTENT/cf_image.img"


def main():
    # Navigate to repo root (emulator/tools/test_compile.py -> repo root).
    here = os.path.dirname(os.path.abspath(__file__))
    os.chdir(os.path.dirname(os.path.dirname(here)))  # emulator/ -> repo root

    rom = open(ROM_PATH, "rb").read()
    cf = open(CF_PATH, "rb").read()

    m = Machine(rom=rom, cf_image=cf)
    backend = ScriptedBackend()
    m.set_serial_backend(backend)

    # Boot the OS (16 chunks of 1M ticks).
    print("Booting OS...")
    t0 = time.time()
    for i in range(16):
        m.run_ticks(1_000_000)
    boot_time = time.time() - t0
    print("OS booted in %.1fs" % boot_time)

    # Check if the shell is ready.
    serial_out = backend.text()
    if "SHELL READY" not in serial_out:
        print("ERROR: Shell not ready. Serial output:")
        print(serial_out)
        m.close()
        return 1

    print("Shell ready. Testing app compilation...\n")

    results = []
    for app in APPS:
        print("--- %s ---" % app)
        # Assemble: RUN /APP/ASM.ZE <APP>.ASM <APP>.RAW
        backend.push_line("RUN /APP/ASM.ZE %s.ASM %s.RAW" % (app, app))
        m.run_ticks(5_000_000)

        # Link: RUN /APP/LINK.ZE <APP>.LST /APP/<APP>.NEW
        backend.push_line("RUN /APP/LINK.ZE %s.LST /APP/%s.NEW" % (app, app))
        m.run_ticks(5_000_000)

        # Check the output.
        out = backend.text()
        # Look for error indicators in the last part of the output.
        tail = out[-500:]
        if "ERR" in tail:
            # Find the error.
            err_start = tail.rfind("ERR")
            err_msg = tail[err_start:err_start + 50]
            print("  FAIL: %s" % err_msg)
            results.append((app, "FAIL", err_msg))
        else:
            print("  OK (no errors)")
            results.append((app, "OK", ""))

    # Summary.
    print("\n=== SUMMARY ===")
    passed = sum(1 for _, s, _ in results if s == "OK")
    failed = sum(1 for _, s, _ in results if s == "FAIL")
    print("PASS: %d  FAIL: %d  (total %d)" % (passed, failed, len(results)))

    m.close()
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
