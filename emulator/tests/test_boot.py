"""Boot smoke test: load the real ROM and verify the CPU starts executing it.

This test does NOT assume anything about the OS.  It only checks the hardware
contract: after reset the Z80 fetches its first instruction from 0000h, which
is the ROM.  If the ROM is the real frozen boot image, the CPU will begin
running it.
"""

from __future__ import annotations

import unittest
from pathlib import Path

from emulator import Machine

ROM_PATH = Path(__file__).resolve().parents[2] / "z80-os" / "rom" / "bin" / \
    "z80_os_boot_rom_v2.bin"


if not ROM_PATH.exists():
    ROM_PATH = Path(__file__).resolve().parents[2] / "rom" / "bin" / "bootrom.bin"


class TestBoot(unittest.TestCase):
    def setUp(self) -> None:
        if not ROM_PATH.exists():
            self.skipTest(f"ROM not found: {ROM_PATH}")
        rom = ROM_PATH.read_bytes()
        self.assertEqual(len(rom), 16384, "ROM must be 16 KiB")
        self.m = Machine(rom=rom)
        self.m.reset()

    def test_cpu_starts_at_rom(self) -> None:
        # After reset, PC must be 0000h (the ROM's reset vector).
        self.assertEqual(self.m.cpu.pc, 0x0000)

    def test_first_instruction_is_from_rom(self) -> None:
        # The byte at 0000h the CPU fetches must equal the ROM's first byte.
        first = self.m.read_memory(0x0000)
        self.assertEqual(first, self.m.read_rom(0x0000))

    def test_cpu_executes_rom_instructions(self) -> None:
        # Run a few hundred T-states; PC should move (the ROM is executing).
        start_pc = self.m.cpu.pc
        self.m.run_ticks(500)
        # The PC should have advanced (unless the ROM is an infinite loop at
        # 0000h, which the real boot ROM is not).
        self.assertNotEqual(self.m.cpu.pc, start_pc,
                            "CPU did not advance -- ROM may be all NOPs/loops")

    def test_rom_disabled_after_boot_write(self) -> None:
        # Simulate the trampoline's ROM-disable write and confirm the bus
        # re-maps 0000h to RAM.
        self.assertFalse(self.m.rom_disabled())
        # Write to the ROM-disable port via the bus I/O path.
        self.m.bus._io_write(0xF0, 0x01)
        self.assertTrue(self.m.rom_disabled())
        # 0000h is now RAM.
        self.m.bus._mem_write(0x0000, 0x55)
        self.assertEqual(self.m.read_memory(0x0000), 0x55)


if __name__ == "__main__":
    unittest.main()
