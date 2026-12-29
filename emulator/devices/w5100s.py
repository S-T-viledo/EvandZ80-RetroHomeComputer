"""WisIOE W5100S NIC (SLOT1) -- ports 50h-53h.

The card presents the W5100S's 8-bit *indirect* bus window (module M2 pulled
high): four registers selected by CPU A1:A0.  The on-card 74HCT32 gates the
strokes (``RDN=/RD|/SLOT1_CS``, ``WRN=/WR|/SLOT1_CS``), which is transparent to
the Z80 I/O model.  The chip is polled (no ``/INT`` in v1).

Register window (A1:A0):
  00 -> MR        (mode; bit7 = SWR soft reset, self-clearing)
  01 -> IDM_ARH   (indirect address high byte)
  10 -> IDM_ARL   (indirect address low byte)
  11 -> IDM_DR    (indirect data; offset auto-increments after each access)

The chip's internal register file is backed by a *backend* that supplies the
raw memory-mapped contents (a real W5100S model, a loopback, or a file).  The
device only implements the indirect-bus protocol; it never assumes anything
about the network stack.
"""

from __future__ import annotations

from typing import Optional

from .base import Peripheral

# Common-register offsets (inside the indirect window).
REG_MR = 0x0000
REG_SHAR = 0x0009
REG_PHYSR = 0x003C
REG_VERR = 0x0080
REG_TCNTR = 0x0082

MR_RESET = 0x03
MR_SWR = 0x80
VERR_VALUE = 0x51

PHYSR_LNK = 0x01
PHYSR_FSPD = 0x02
PHYSR_FDPX = 0x04
PHYSR_CABOFF = 0x80


class W5100S(Peripheral):
    """W5100S NIC on ports 50h-53h (SLOT1)."""

    def __init__(self) -> None:
        super().__init__("W5100S", 0x50, 4)
        self._mem = bytearray(0x10000)  # 64 KiB register/buffer space
        self._ar = 0
        self._mr = MR_RESET
        self._reset()
        self._tcounter = 0
        self._link_up = False
        self._mac = bytearray(6)

    def _reset(self) -> None:
        self._mem = bytearray(0x10000)
        self._ar = 0
        self._mr = MR_RESET
        self._mac = bytearray(6)
        self._tcounter = 0
        self._link_up = False
        # VERR always reads 0x51.
        self._mem[REG_VERR] = VERR_VALUE

    # ------------------------------------------------------------------ #
    # Host-side wiring
    # ------------------------------------------------------------------ #
    def set_link(self, up: bool, duplex: bool = False,
                 speed_10m: bool = False) -> None:
        """Update the PHY link status (driven by the network backend)."""
        self._link_up = up
        physr = 0
        if up:
            physr |= PHYSR_LNK
            if speed_10m:
                physr |= PHYSR_FSPD
            if duplex:
                physr |= PHYSR_FDPX
        else:
            physr |= PHYSR_CABOFF
        self._mem[REG_PHYSR] = physr

    def set_mac(self, mac: bytes) -> None:
        self._mac = bytearray(mac[:6])
        for i in range(6):
            self._mem[REG_SHAR + i] = self._mac[i]

    # ------------------------------------------------------------------ #
    # Port interface
    # ------------------------------------------------------------------ #
    def read(self, offset: int) -> int:
        reg = offset & 0x03
        if reg == 0x00:  # MR
            return self._mr
        if reg == 0x01:  # ARH
            return (self._ar >> 8) & 0xFF
        if reg == 0x02:  # ARL
            return self._ar & 0xFF
        # IDM_DR
        val = self._mem[self._ar & 0xFFFF]
        self._ar = (self._ar + 1) & 0xFFFF
        return val

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        reg = offset & 0x03
        if reg == 0x00:  # MR
            if value & MR_SWR:
                self._mr = MR_RESET
                self._reset()
            else:
                self._mr = value
        elif reg == 0x01:  # ARH
            self._ar = ((value << 8) | (self._ar & 0xFF)) & 0xFFFF
        elif reg == 0x02:  # ARL
            self._ar = ((self._ar & 0xFF00) | value) & 0xFFFF
        else:  # IDM_DR
            self._mem[self._ar & 0xFFFF] = value
            self._ar = (self._ar + 1) & 0xFFFF

    def tick(self, ticks: int) -> None:
        # Advance the 100us free-run ticker (REG_TCNTR).
        self._tcounter = (self._tcounter + ticks) & 0xFFFF
        self._mem[REG_TCNTR] = self._tcounter & 0xFF
        self._mem[REG_TCNTR + 1] = (self._tcounter >> 8) & 0xFF

    def reset(self) -> None:
        self._reset()


__all__ = ["W5100S"]
