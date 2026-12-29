"""Boot the OS, drive the shell over the virtual serial port, and report.

Usage:
    python -m emulator.tools.run_os_shell [ticks_per_chunk] [num_chunks]

Boots the real ROM + CF image, then lets you send shell commands through the
virtual serial port (SIO A). Because the OS treats SIO A and PS/2 as peer
console inputs, bytes pushed here are seen by the shell as keyboard input.
"""
from __future__ import annotations

import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def boot(machine, chunks, chunk_ticks, sb):
    for _ in range(chunks):
        machine.run_ticks(chunk_ticks)


def main():
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    os.chdir(repo)
    chunk_ticks = int(sys.argv[1]) if len(sys.argv) > 1 else 1_000_000
    boot_chunks = int(sys.argv[2]) if len(sys.argv) > 2 else 16

    rom = open("z80-os/rom/bin/z80_os_boot_rom_v2.bin", "rb").read()
    cf = open("z80-os/CFCONTENT/cf_image.img", "rb").read()
    m = Machine(rom=rom, cf_image=cf)
    sb = ScriptedBackend()
    m.set_serial_backend(sb)

    # Boot the OS to the shell.
    boot(m, boot_chunks, chunk_ticks, sb)
    print("=== BOOT (PC=0x%04X) ===" % m.cpu.pc)
    print(sb.text())

    # Drive the shell: send a few commands, letting it run between each.
    commands = ["LSDIR", "PWD", "VER", "HELP", "CD APP", "LSDIR"]
    for cmd in commands:
        sb.push_line(cmd)
        # Let the shell read the line and run the command.
        for _ in range(6):
            m.run_ticks(chunk_ticks)
        print("=== AFTER '%s' (PC=0x%04X) ===" % (cmd, m.cpu.pc))
        # Show only new output.
        print(sb.text())

    m.close()


if __name__ == "__main__":
    main()