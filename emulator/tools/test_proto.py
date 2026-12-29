"""Test that the C80 compiler handles the existing prototype test (regression check).

Usage:
    python -m emulator.tools.test_proto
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
    for i in range(16):
        m.run_ticks(1_000_000)
    if "SHELL READY" not in backend.text():
        print("ERROR: Shell not ready")
        m.close()
        return 1
    print("Shell ready")

    def run_and_wait(cmd, markers, max_chunks=20, chunk=10_000_000):
        start_len = len(backend.text())
        backend.push_line(cmd)
        for i in range(max_chunks):
            m.run_ticks(chunk)
            new_text = backend.text()[start_len:]
            if any(mk in new_text for mk in markers):
                return new_text[-500:]
        return backend.text()[start_len:-500:]

    print("\n=== Phase 2: Compile PROTO test ===")
    run_and_wait("CD /TEST", [">"], max_chunks=2)
    run_and_wait("DEL MAIN.TOK", [">"], max_chunks=2)
    out = run_and_wait("RUN /APP/C80X.ZE MAIN.C MAIN.TOK", [">", "error"])
    print("C80X:", out.replace("\r", ""))

    run_and_wait("DEL MAIN.NEW", [">"], max_chunks=2)
    out = run_and_wait("RUN /APP/C80.ZE MAIN.TOK MAIN.NEW", ["C80 OK", "C80 error", "RUN error"])
    print("C80:", out.replace("\r", ""))

    out = backend.text()
    if "C80 error" in out:
        print("\n=== REGRESSION: C80 COMPILATION ERROR ===")
        idx = out.rfind("C80 error")
        print("Error context:", out[idx:idx+200].replace("\r", ""))
        m.close()
        return 1
    if "C80 OK" in out:
        print("\n=== REGRESSION CHECK PASSED ===")
    m.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
