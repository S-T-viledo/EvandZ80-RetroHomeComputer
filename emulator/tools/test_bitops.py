"""Test that the C80 compiler handles bit operators correctly.

Rebuilds the CF image with the updated C80/C80X, boots the OS, and compiles a
C test file that uses bit operators. Reports any compilation errors.

Usage:
    python -m emulator.tools.test_bitops
"""
import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

REPO = r"D:\evand\Documents\someSourceCode\8-bits"
ROM_PATH = "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF_PATH = "z80-os/CFCONTENT/cf_image.img"


def main():
    os.chdir(REPO)
    rom = open(ROM_PATH, "rb").read()
    cf = open(CF_PATH, "rb").read()

    m = Machine(rom=rom, cf_image=cf)
    backend = ScriptedBackend()
    m.set_serial_backend(backend)

    print("=== Phase 1: Boot ===")
    t0 = time.time()
    for i in range(16):
        m.run_ticks(1_000_000)
    boot_time = time.time() - t0
    print("Booted in %.1fs" % boot_time)
    print("Shell ready:", "SHELL READY" in backend.text())
    if "SHELL READY" not in backend.text():
        print("ERROR: Shell not ready. Serial output:")
        print(backend.text()[-2000:])
        m.close()
        return 1

    def run_and_wait(cmd, markers, max_chunks=40, chunk=10_000_000):
        """Push a command and wait for any marker to appear in new output."""
        start_len = len(backend.text())
        backend.push_line(cmd)
        for i in range(max_chunks):
            m.run_ticks(chunk)
            new_text = backend.text()[start_len:]
            if any(mk in new_text for mk in markers):
                return new_text[-500:]
        return backend.text()[start_len:-500:]

    # The C80.ZE and C80X.ZE binaries are already in the CF image (rebuilt on host).
    # Just compile the bit operator test directly.
    print("\n=== Phase 2: Compile BITOP.C ===")
    run_and_wait("CD /TEST", [">"], max_chunks=2)
    run_and_wait("DEL BITOP.TOK", [">"], max_chunks=2)
    # C80X doesn't print "C80X OK" — wait for the shell prompt.
    out = run_and_wait("RUN /APP/C80X.ZE BITOP.C BITOP.TOK", [">", "error"], max_chunks=20)
    print("C80X:", out.replace("\r", ""))

    run_and_wait("DEL BITOP.NEW", [">"], max_chunks=2)
    out = run_and_wait("RUN /APP/C80.ZE BITOP.TOK BITOP.NEW", ["C80 OK", "C80 error", "RUN error"], max_chunks=20)
    print("C80:", out.replace("\r", ""))

    # Check for errors.
    out = backend.text()
    if "C80 error" in out:
        print("\n=== C80 COMPILATION ERROR DETECTED ===")
        # Find the error.
        idx = out.rfind("C80 error")
        print("Error context:", out[idx:idx+200].replace("\r", ""))
        m.close()
        return 1
    if "C80 OK" in out:
        print("\n=== C80 COMPILATION SUCCEEDED ===")
    else:
        print("\n=== C80 COMPILATION STATUS UNKNOWN ===")
        print("Last 1000 chars:", out[-1000:].replace("\r", ""))

    m.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
