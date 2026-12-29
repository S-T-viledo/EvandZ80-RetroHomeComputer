"""Z8431 PIO (Parallel I/O) -- ports 04h-07h.

Two ports (A and B), each 8 bits.  The OS uses the PIO for the PS/2 keyboard
(data + clock) and other parallel signals.

Port map (A1:A0):
  0 -> port A data
  1 -> port A control
  2 -> port B data
  3 -> port B control

Control-word layout (write to the control port):
  bit0  = interrupt enable for this port
  bit1  = interrupt mode (0 = edge, 1 = level)
  bit2  = interrupt mask mode
  bit3  = interrupt sense (0 = low, 1 = high)
  bit4  = port direction (0 = input, 1 = output)

The ``/INT`` line is driven by either port whose interrupt is enabled and whose
trigger condition is met.
"""

from __future__ import annotations

from typing import Optional

from .base import Peripheral


class _PIOPort:
    def __init__(self) -> None:
        self.direction = 0x00   # 1 = output, 0 = input
        self.output = 0x00
        self.input = 0xFF
        self.int_enable = False
        self.int_mode = False   # False = edge, True = level
        self.int_sense = False
        self.pending = False
        self._last_input = 0xFF

    def reset(self) -> None:
        self.direction = 0x00
        self.output = 0x00
        self.input = 0xFF
        self.int_enable = False
        self.int_mode = False
        self.int_sense = False
        self.pending = False
        self._last_input = 0xFF

    def read(self) -> int:
        # Input bits read the input latch; output bits read the output latch.
        return (self.input & ~self.direction) | (self.output & self.direction)

    def write(self, value: int) -> None:
        self.output = (value & self.direction) | (self.output & ~self.direction)

    def set_input(self, value: int) -> None:
        value &= 0xFF
        # Edge-triggered: latch a pending flag on any change of an input bit.
        if self.int_enable and not self.int_mode:
            if value != self._last_input:
                self.pending = True
        self._last_input = value
        self.input = value

    def int_pending(self) -> bool:
        if not self.int_enable:
            return False
        if self.int_mode:  # level
            active = self.input if self.int_sense else (~self.input & 0xFF)
            return bool(active & ~self.direction)
        return self.pending

    def clear_pending(self) -> None:
        self.pending = False


class PIO(Peripheral):
    """Z8431 PIO with two ports on ports 04h-07h."""

    def __init__(self) -> None:
        super().__init__("PIO", 0x04, 4)
        self.ps2 = None
        self.a = _PIOPort()
        self.b = _PIOPort()
        self._input_source: Optional[callable] = None  # -> (a_val, b_val)

    def set_input_source(self, fn) -> None:
        """``fn`` returns ``(port_a, port_b)`` input byte values."""
        self._input_source = fn

    def _port(self, offset: int) -> _PIOPort:
        return self.b if offset >= 2 else self.a

    def read(self, offset: int) -> int:
        port = self._port(offset)
        reg = offset & 0x1
        if reg == 0:
            if self.ps2 and offset == 0:
                return self.ps2.read()
            return port.read()
        # status: bit0 = this port's interrupt pending
        return 0x01 if port.int_pending() else 0x00

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        port = self._port(offset)
        reg = offset & 0x1
        if reg == 0:
            if self.ps2 and offset == 0:
                self.ps2.write(value)
            port.write(value)
        else:
            port.int_enable = bool(value & 0x01)
            port.int_mode = bool(value & 0x02)
            port.int_sense = bool(value & 0x08)
            port.direction = 0xFF if (value & 0x10) else 0x00

    def tick(self, ticks: int) -> None:
        if self.ps2:
            self.ps2.tick()
        if self._input_source:
            a_val, b_val = self._input_source()
            self.a.set_input(a_val)
            self.b.set_input(b_val)

    def int_pending(self) -> bool:
        return self.a.int_pending() or self.b.int_pending()

    def int_vector(self) -> int:
        return 0x60

    def reset(self) -> None:
        if self.ps2:
            self.ps2.reset()
        self.a.reset()
        self.b.reset()


__all__ = ["PIO"]

