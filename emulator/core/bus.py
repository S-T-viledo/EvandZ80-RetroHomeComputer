"""The 8-bits system bus: memory decoder, I/O decoder and interrupt line.

This module is a direct, line-for-line model of the two ATF22V10C GALs that
physically sit on the main board:

* **GAL_MEM** (U18) -- ``ATF22V10C/GAL_MEM.pld`` revision 04.
* **GAL_IO**  (U19) -- ``ATF22V10C/GAL_IO.pld``  revision 03.

It is deliberately written against the *hardware* (the ``.pld`` source and the
``doc/Schemetic`` boards), not against the operating system.  The same bus
therefore keeps working no matter how the kernel, the shell, or the system-call
ABI change: they all still talk to this exact chip-select / ROM-disable logic.

Memory model
------------
The Z80 has a 64 KiB address space.  A single 128 KiB RAM part is present but
``GAL_IO`` drives its A16 (``RAM_BANK``) permanently low, so only the lower 64
KiB of RAM is addressable -- which is exactly the Z80's whole space.  The ROM
(AT28C256) is mapped at ``0000h-3FFFh`` and is disabled by a sticky bit in
GAL_MEM, after which RAM occupies the entire 64 KiB.  To let the emulator
*see* both the ROM and the RAM in the same 64 KiB window we keep two backing
stores and select between them with the decoded ``ROM_CE_N`` / ``RAM_CE_N``:

* ``RAM_CE_N`` low  -> read/write RAM
* ``ROM_CE_N`` low  -> read ROM (writes are dropped, as on real ROM)
* both high         -> unselected; reads return 0xFF (open bus), writes dropped

I/O model
---------
``GAL_IO`` decodes the full A0-A7 port address.  Each device is attached to the
bus through a :class:`Device`; the bus asserts that device's chip-select for
the decoded window and forwards the strobe and data.  The ROM-disable window
``C0h-FFh`` selects no peripheral -- it is handled by GAL_MEM.

Interrupts
----------
The board uses IM2 with a hard-wired daisy chain **CTC > SIO > PIO**.  When
``/INT`` is asserted the Z80 performs an interrupt-acknowledge cycle and reads
the 8-bit vector from the data bus; the bus returns the highest-priority
asserting device's vector (``0x40`` / ``0x50`` / ``0x60``).  The vector *table*
lives in RAM at ``FE00h`` and is filled by software, so the emulator never
assumes anything about it.
"""

from __future__ import annotations

from typing import Dict, List, Optional

from .z80cpu import Z80CPU

# --------------------------------------------------------------------------- #
# Hardware constants (from z80-os/common/hw.inc and the GAL .pld files)
# --------------------------------------------------------------------------- #
SYSTEM_CLOCK_HZ = 7_372_800  # 2026-09-30 crystal upgrade

ROM_BASE = 0x0000
ROM_SIZE = 0x4000            # 16 KiB
RAM_SIZE = 0x10000           # lower 64 KiB (A16 tied low)

# GAL_IO port windows (full A0-A7 decode, no 80h mirror).
SIO_WINDOW = (0x00, 0x03)
PIO_WINDOW = (0x04, 0x07)
CTC_WINDOW = (0x08, 0x0B)
CF_CS0_WINDOW = (0x10, 0x17)
CF_CS1_WINDOW = (0x18, 0x1F)
EXT_WINDOW = (0x40, 0x7F)    # SLOT0 = GPU, SLOT1 = W5100S
# 0xC0-0xFF selects no peripheral; GAL_MEM uses it for ROM disable.

# IM2 interrupt vectors (daisy chain, highest priority first).
VEC_CTC = 0x40
VEC_SIO = 0x50
VEC_PIO = 0x60

# z80 package address marks.
READ_MARK = 2
WRITE_MARK = 4


class Device:
    """A peripheral attached to the I/O bus.

    A device owns a contiguous port window ``[base, base+size)`` and is
    selected whenever an I/O access falls inside it.  ``offset`` is the port
    address minus ``base`` (i.e. the A1:A0 -- or A2:A0 -- register select).
    """

    def __init__(self, name: str, base: int, size: int) -> None:
        self.name = name
        self.base = base
        self.size = size

    def read(self, offset: int) -> int:  # pragma: no cover - interface
        raise NotImplementedError

    def write(self, offset: int, value: int) -> None:  # pragma: no cover
        raise NotImplementedError

    # Optional: whether this device is currently asserting /INT.
    def int_pending(self) -> bool:
        return False

class Bus:
    """GAL_MEM + GAL_IO + the Z80 data bus, as wired on the board."""

    def __init__(self, cpu: Z80CPU) -> None:
        self.cpu = cpu
        self.rom = bytearray(ROM_SIZE)
        self.ram = bytearray(RAM_SIZE)
        self._rom_disabled = False
        self._devices: Dict[int, Device] = {}
        self._ports = [None] * 256
        # Devices that can drive /INT, in daisy-chain priority order.
        self._int_sources: List[Device] = []
        # Optional I/O trace log (list of (pc, 'R'/'W', port, value)).
        self.io_trace = None
        # Optional memory-write trace (list of (pc, addr, value)) for debugging.
        self.mem_trace = None
        self.pc_trace = None

    # ------------------------------------------------------------------ #
    # Construction
    # ------------------------------------------------------------------ #
    def load_rom(self, data: bytes) -> None:
        """Program the AT28C256 (padded / truncated to 16 KiB)."""
        self.rom = bytearray(data[:ROM_SIZE])
        if len(self.rom) < ROM_SIZE:
            self.rom.extend(b"\xff" * (ROM_SIZE - len(self.rom)))

    def add_device(self, device: Device) -> None:
        self._devices[device.base] = device
        for port in range(device.base, device.base + device.size):
            self._ports[port] = device

    def add_int_source(self, device: Device) -> None:
        """Register a device on the /INT daisy chain (priority = order)."""
        self._int_sources.append(device)

    def _find_device(self, port: int) -> Optional[Device]:
        return self._ports[port]

    # ------------------------------------------------------------------ #
    # GAL_MEM: memory decode
    # ------------------------------------------------------------------ #
    def _rom_ce_n(self, addr: int) -> int:
        # ROM_CE_N = MREQ_N # A15 # A14 # ROM_DISABLED   (MREQ_N = 0 here)
        a15 = (addr >> 15) & 1
        a14 = (addr >> 14) & 1
        return a15 | a14 | self._rom_disabled

    def _ram_ce_n(self, addr: int) -> int:
        # RAM_CE_N = MREQ_N # (!ROM_DISABLED & !A15 & !A14)
        a15 = (addr >> 15) & 1
        a14 = (addr >> 14) & 1
        return (not self._rom_disabled) and not a15 and not a14

    # ------------------------------------------------------------------ #
    # Z80 memory callbacks (only invoked for marked addresses)
    # ------------------------------------------------------------------ #
    def _mem_read(self, addr: int) -> int:
        return self.ram[addr] if self._rom_disabled or addr >= ROM_SIZE else self.rom[addr]

    def _mem_write(self, addr: int, value: int) -> None:
        if self._ram_ce_n(addr) == 0:
            self.ram[addr] = value
            # TEMP DEBUG: trace writes into the BASIC array pool (0xA800-AFFF).
            if self.mem_trace is not None and 0xA800 <= addr < 0xB000:
                self.mem_trace.append((self.cpu.pc, addr, value))
            # TEMP DEBUG: log every PC that performs a memory write (in app space).
            if self.pc_trace is not None and 0x1000 <= self.cpu.pc < 0xC400:
                self.pc_trace.append((self.cpu.pc, addr, value))
        # ROM is write-protected; unselected space is a no-op.

    # ------------------------------------------------------------------ #
    # Z80 I/O callbacks
    # ------------------------------------------------------------------ #
    def _io_read(self, port: int) -> int:
        port &= 0xFF  # GAL_IO decodes only A0-A7
        device = self._find_device(port)
        if device is not None:
            val = device.read(port - device.base) & 0xFF
        else:
            val = 0xFF  # no chip-select asserted: open bus
        if self.io_trace is not None:
            self.io_trace.append((self.cpu.pc, "R", port, val))
        return val

    def _io_write(self, port: int, value: int) -> None:
        value &= 0xFF
        port &= 0xFF  # GAL_IO decodes only A0-A7
        # GAL_MEM ROM-disable: a normal I/O write to C0h-FFh with D0=1.
        # (GAL_MEM only sees A7,A6,D0 and M1=1, so the whole C0h-FFh window
        #  with bit0 set disables the ROM.  The OS uses 0xF0.)
        if port >= 0xC0 and (value & 0x01):
            self._rom_disabled = True
        if self.io_trace is not None:
            self.io_trace.append((self.cpu.pc, "W", port, value))
        device = self._find_device(port)
        if device is not None:
            device.write(port - device.base, value)

    # ------------------------------------------------------------------ #
    # Interrupt line
    # ------------------------------------------------------------------ #
    def _int_vector(self) -> int:
        # Highest-priority asserting device wins (CTC > SIO > PIO).
        for device in self._int_sources:
            if device.int_pending():
                return device.int_vector()
        return 0xFF

    # ------------------------------------------------------------------ #
    # Wiring
    # ------------------------------------------------------------------ #
    def attach(self) -> None:
        """Connect the bus to the CPU core."""
        # Memory: mark the whole 64 KiB so every access goes through the
        # decoder (ROM/RAM selection).
        self.cpu.set_read_callback(self._mem_read)
        self.cpu.set_write_callback(self._mem_write)
        self.cpu.mark_addrs(0x0000, 0x10000, READ_MARK | WRITE_MARK)
        # I/O: always routed through the decoder.
        self.cpu.set_input_callback(self._io_read)
        self.cpu.set_output_callback(self._io_write)
        # IM2 vector source (the /INT acknowledge data).
        self.cpu.set_int_vector_source(self._int_vector)
        # Memory access for the interrupt handler (reads/writes through the bus).
        self.cpu.set_mem_read(self._mem_read)
        self.cpu.set_mem_write(self._mem_write)

    # ------------------------------------------------------------------ #
    # Reset / state
    # ------------------------------------------------------------------ #
    def reset(self) -> None:
        """Hardware reset: ROM re-enabled, devices reset, CPU re-armed."""
        self._rom_disabled = False
        for device in self._devices.values():
            if hasattr(device, "reset"):
                device.reset()
        for device in self._int_sources:
            if hasattr(device, "reset"):
                device.reset()
        if self.cpu.flat_ram:
            self.ram = bytearray(self.ram)
        self.cpu.reset()
        self.attach()


__all__ = [
    "Bus", "Device", "SYSTEM_CLOCK_HZ", "ROM_BASE", "ROM_SIZE", "RAM_SIZE",
    "SIO_WINDOW", "PIO_WINDOW", "CTC_WINDOW", "CF_CS0_WINDOW", "CF_CS1_WINDOW",
    "EXT_WINDOW", "VEC_CTC", "VEC_SIO", "VEC_PIO", "READ_MARK", "WRITE_MARK",
]

