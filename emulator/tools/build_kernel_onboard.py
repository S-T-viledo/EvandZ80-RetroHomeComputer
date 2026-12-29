"""Build the kernel and shell on-board using ASM.ZE + LINK.ZE, then replace
OS.BIN/SHELL.BIN in the CF image and boot to verify.

Steps:
  1. Boot the OS (with the OLD OS.BIN/SHELL.BIN still in place).
  2. Assemble /KERNEL/KERNEL.ASM -> /KERNEL/OS.RAW
  3. Link /KERNEL/OS.LST -> /KERNEL/OS.NEW  (FORMAT OS, ORIGIN $D000)
  4. Assemble /KERNEL/SHELL.ASM -> /KERNEL/SHELL.RAW
  5. Link /KERNEL/SHELL.LST -> /KERNEL/SHELL.NEW  (FORMAT RAW, ORIGIN $0100)
  6. Replace /OS.BIN and /SHELL.BIN with the new builds.
  7. Reboot and verify the new kernel+shell start.
"""
import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend
from emulator.devices.gpu import TEXT_COLS, TEXT_ROWS

REPO = r"D:\evand\Documents\someSourceCode\8-bits"


def gpu_text(m):
    lines = []
    for row in range(TEXT_ROWS):
        line = ""
        for col in range(TEXT_COLS):
            cell = m.gpu.vram[(row * TEXT_COLS + col) * 4:(row * TEXT_COLS + col) * 4 + 4]
            ch = cell[0]
            line += chr(ch) if 0x20 <= ch < 0x7F else " "
        lines.append(line.rstrip())
    return "\n".join(l for l in lines if l.strip())


def wait_for(backend, m, markers, max_chunks=2000, chunk=1_000_000):
    """Wait for any marker to appear in NEW output (after the current text length)."""
    start_len = len(backend.text())
    t0 = time.time()
    for i in range(max_chunks):
        m.run_ticks(chunk)
        new_text = backend.text()[start_len:]
        if any(mk in new_text for mk in markers):
            return i + 1, new_text[-300:]
    return max_chunks, backend.text()[start_len:-300:]


def main():
    os.chdir(REPO)
    rom = open("z80-os/rom/bin/z80_os_boot_rom_v2.bin", "rb").read()
    cf = open("z80-os/CFCONTENT/cf_image.img", "rb").read()
    m = Machine(rom=rom, cf_image=cf)
    backend = ScriptedBackend()
    m.set_serial_backend(backend)

    print("=== Phase 1: Boot (old OS) ===")
    for i in range(16):
        m.run_ticks(1_000_000)
    print("Booted:", "SHELL READY" in backend.text())

    # Create the OS.LST and SHELL.LST in /KERNEL if not present.
    # They should already be in the image from prep. Verify via LSDIR.
    backend.push_line("CD /KERNEL")
    m.run_ticks(5_000_000)
    backend.push_line("LSDIR")
    m.run_ticks(5_000_000)
    print("--- /KERNEL contents ---")
    print(backend.text()[-600:])

    print("\n=== Phase 2: Assemble KERNEL.ASM -> OS.RAW ===")
    backend.push_line("DEL OS.RAW")
    m.run_ticks(5_000_000)
    backend.push_line("RUN /APP/ASM.ZE KERNEL.ASM OS.RAW")
    n, tail = wait_for(backend, m, ["ASM OK", "ASM error", "ASM:"])
    print("ASM KERNEL done at %dM ticks" % n)
    print(tail.replace("\r", ""))

    print("\n=== Phase 3: Link OS.RAW -> OS.NEW ===")
    backend.push_line("DEL OS.NEW")
    m.run_ticks(5_000_000)
    backend.push_line("RUN /APP/LINK.ZE OS.LST OS.NEW")
    n, tail = wait_for(backend, m, ["LINK OK", "LINK error", "LINK:"])
    print("LINK OS done at %dM ticks" % n)
    print(tail.replace("\r", ""))

    print("\n=== Phase 4: Assemble SHELL.ASM -> SHELL.RAW ===")
    backend.push_line("DEL SHELL.RAW")
    m.run_ticks(5_000_000)
    backend.push_line("RUN /APP/ASM.ZE SHELL.ASM SHELL.RAW")
    n, tail = wait_for(backend, m, ["ASM OK", "ASM error", "ASM:"])
    print("ASM SHELL done at %dM ticks" % n)
    print(tail.replace("\r", ""))

    print("\n=== Phase 5: Link SHELL.RAW -> SHELL.NEW ===")
    backend.push_line("DEL SHELL.NEW")
    m.run_ticks(5_000_000)
    backend.push_line("RUN /APP/LINK.ZE SHELL.LST SHELL.NEW")
    n, tail = wait_for(backend, m, ["LINK OK", "LINK error", "LINK:"])
    print("LINK SHELL done at %dM ticks" % n)
    print(tail.replace("\r", ""))

    print("\n=== Phase 6: Replace OS.BIN and SHELL.BIN ===")
    # Copy the new builds over the old ones.
    backend.push_line("DEL /OS.BIN")
    m.run_ticks(5_000_000)
    backend.push_line("COPY OS.NEW /OS.BIN")
    m.run_ticks(10_000_000)
    backend.push_line("DEL /SHELL.BIN")
    m.run_ticks(5_000_000)
    backend.push_line("COPY SHELL.NEW /SHELL.BIN")
    m.run_ticks(10_000_000)
    print("--- After copy ---")
    print(backend.text()[-300:].replace("\r", ""))

    print("\n=== Phase 7: Reboot and verify new OS ===")
    # Trigger a soft reset.
    backend.push_line("RESET")
    m.run_ticks(5_000_000)
    # The ROM should now load the NEW OS.BIN.
    n, tail = wait_for(backend, m, ["SHELL READY", "OS CRC", "RAM PASS", "BOOT FAIL"], max_chunks=60)
    print("After reset (%dM ticks):" % n)
    print(tail.replace("\r", ""))
    print("\n--- GPU screen ---")
    print(gpu_text(m))

    m.close()


if __name__ == "__main__":
    main()
