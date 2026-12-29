"""8-bits Z80 SBC hardware emulator.

This package models the *hardware* of the 8-bits Z80 single-board computer:
the Z80 CPU, the GAL bus decode (GAL_MEM / GAL_IO), and every peripheral
chip (CTC, PIO, SIO, CompactFlash, W5100S NIC, Tang Nano GPU) exactly as
wired on the boards.  It does NOT model the operating system, shell, or any
system-call ABI -- those are software that runs *on top of* this hardware.

Quick start::

    from emulator import Machine
    rom = open("z80-os/rom/bin/z80_os_boot_rom_v2.bin", "rb").read()
    cf  = open("cf_image.img", "rb").read()
    m = Machine(rom=rom, cf_image=cf)
    m.reset()
    m.run()
"""

from .core.machine import Machine
from .core.bus import Bus, Device
from .core.z80cpu import Z80CPU
from .devices import CTC, SIO, PIO, CF, GPU, W5100S, Peripheral

__version__ = "0.1.0"

__all__ = [
    "Machine", "Bus", "Device", "Z80CPU",
    "CTC", "SIO", "PIO", "CF", "GPU", "W5100S", "Peripheral",
]

