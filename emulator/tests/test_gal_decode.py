"""Tests for the GAL_MEM / GAL_IO bus decode.

These tests exercise the bus *directly* (not through the CPU) so the GAL
equations can be verified against the ``.pld`` source and the truth tables in
``ATF22V10C/verify_logic.ps1``.  They are pure hardware tests: no ROM, no OS,
no shell.
"""

from __future__ import annotations

import unittest

from emulator.core.z80cpu import Z80CPU
from emulator.core.bus import Bus


class TestGALMem(unittest.TestCase):
    """GAL_MEM: ROM/RAM decode and the sticky ROM-disable bit."""

    def setUp(self) -> None:
        self.cpu = Z80CPU()
        self.bus = Bus(self.cpu)
        # A full 16 KiB ROM pattern: byte at address A is A & 0xFF.
        self.bus.load_rom(bytes((a & 0xFF) for a in range(0x4000)))

    def test_rom_enabled_low_16k_is_rom(self) -> None:
        # Before disable: 0000h-3FFFh is ROM.  Pattern: byte at A is A & 0xFF.
        self.assertEqual(self.bus._mem_read(0x0000), 0x00)
        self.assertEqual(self.bus._mem_read(0x0003), 0x03)
        self.assertEqual(self.bus._mem_read(0x3FFF), 0xFF)
        # ROM is write-protected.
        self.bus._mem_write(0x0000, 0xAA)
        self.assertEqual(self.bus._mem_read(0x0000), 0x00)

    def test_ram_enabled_high_48k_is_ram(self) -> None:
        # Before disable: 4000h-FFFFh is RAM.
        self.bus._mem_write(0x4000, 0x12)
        self.assertEqual(self.bus._mem_read(0x4000), 0x12)
        self.bus._mem_write(0xFFFF, 0x34)
        self.assertEqual(self.bus._mem_read(0xFFFF), 0x34)

    def test_rom_disable_sticky(self) -> None:
        # A normal I/O write to C0h-FFh with D0=1 disables the ROM.
        self.assertFalse(self.bus._rom_disabled)
        self.bus._io_write(0xF0, 0x01)
        self.assertTrue(self.bus._rom_disabled)
        # Now the whole 64 KiB is RAM, including the former ROM window.
        self.bus._mem_write(0x0000, 0x77)
        self.assertEqual(self.bus._mem_read(0x0000), 0x77)
        self.bus._mem_write(0x2000, 0x88)
        self.assertEqual(self.bus._mem_read(0x2000), 0x88)

    def test_rom_disable_requires_d0(self) -> None:
        # D0=0 must NOT disable the ROM.
        self.bus._io_write(0xF0, 0x00)
        self.assertFalse(self.bus._rom_disabled)
        # A port below C0h must NOT disable the ROM even with D0=1.
        self.bus._io_write(0x00, 0x01)
        self.assertFalse(self.bus._rom_disabled)

    def test_reset_reenables_rom(self) -> None:
        self.bus._io_write(0xF0, 0x01)
        self.assertTrue(self.bus._rom_disabled)
        self.bus.reset()
        self.assertFalse(self.bus._rom_disabled)
        # ROM is back at 0000h.
        self.assertEqual(self.bus._mem_read(0x0000), 0x00)

    def test_rom_ram_never_both_selected(self) -> None:
        # For every address, ROM and RAM chip-selects are mutually exclusive.
        for addr in range(0x0000, 0x10000, 0x100):
            rom = self.bus._rom_ce_n(addr)
            ram = self.bus._ram_ce_n(addr)
            self.assertFalse(rom == 0 and ram == 0,
                             f"ROM and RAM both selected at {addr:04X}")


class TestGALIO(unittest.TestCase):
    """GAL_IO: port decode and the ROM-disable window."""

    def setUp(self) -> None:
        self.cpu = Z80CPU()
        self.bus = Bus(self.cpu)
        # A probe device that records the last write it saw.
        from emulator.core.bus import Device

        class Probe(Device):
            def __init__(self, name, base, size):
                super().__init__(name, base, size)
                self.last = None

            def read(self, offset):
                return 0x5A

            def write(self, offset, value):
                self.last = (offset, value)

        self.probe = Probe("PROBE", 0x40, 0x40)  # EXT window
        self.bus.add_device(self.probe)

    def test_ext_window_selects_device(self) -> None:
        self.bus._io_write(0x50, 0xAB)
        self.assertEqual(self.probe.last, (0x10, 0xAB))  # 0x50 - 0x40

    def test_unselected_port_is_open_bus(self) -> None:
        # 0x20-0x2F selects no device -> open bus reads 0xFF.
        self.assertEqual(self.bus._io_read(0x20), 0xFF)
        # 0x0C-0x0F selects no device.
        self.assertEqual(self.bus._io_read(0x0C), 0xFF)

    def test_rom_disable_window_selects_no_device(self) -> None:
        # C0h-FFh must not select any peripheral.
        self.assertEqual(self.bus._io_read(0xF0), 0xFF)
        self.assertEqual(self.bus._io_read(0xC0), 0xFF)


if __name__ == "__main__":
    unittest.main()
