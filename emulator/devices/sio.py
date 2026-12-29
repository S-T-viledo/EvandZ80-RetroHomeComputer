"""Z80 SIO (Serial I/O) -- ports 00h-03h.

Two channels (A and B).  The OS uses channel A as the console at 115200 8N1
with an external clock (``SIO_WR4_CONSOLE_8N1 = 0xC4``).  This model implements
the Z8430 SIO register set and a byte-accurate UART core:

* a 4-byte receive FIFO (the real Z8430 SIO has a 4-byte RX FIFO),
* a transmit FIFO,
* the standard status flags (RX available, TX empty, break, framing, parity),
* the ``/INT`` line driven by the enabled channel's interrupt conditions.

The host side of the serial link is provided by a *backend* (a real serial
port, a pipe, or a file) so the emulator stays hardware-only: the SIO only
knows "a byte arrived" / "a byte is ready to send", never what the OS does
with it.
"""

from __future__ import annotations

from collections import deque
from typing import Optional

from .base import Peripheral

# Status register (RR0) bits.
RR0_RX_AVAIL = 0x01
RR0_TX_EMPTY = 0x04
RR0_BREAK = 0x08
RR0_PARITY_ERR = 0x10
RR0_FRAME_ERR = 0x20
RR0_TX_INT = 0x40
RR0_RX_INT = 0x80

# Control register (CR) bits.
CR_RX_INT_EN = 0x01
CR_TX_INT_EN = 0x02
CR_BREAK = 0x04
CR_RX_EN = 0x08
CR_TX_EN = 0x10
CR_PARITY_EN = 0x20
CR_9BIT = 0x40
CR_RX_INT_LEVEL = 0x80


class _SIOChannel:
    def __init__(self) -> None:
        self.rx_fifo = deque(maxlen=4)
        self.tx_fifo = deque(maxlen=4)
        self.cr = 0x00          # WR1: interrupt control (0 = no interrupts)
        self.wr0 = 0x00
        self.wr1 = 0x00
        self.wr2 = 0x00
        self.wr3 = 0x00
        self.wr4 = 0x00
        self.wr5 = 0x00
        self._prog_reg = 0      # which WR register is selected (0-5)
        self._in_prog_mode = False
        self.break_flag = False
        self.parity_err = False
        self.frame_err = False

    def reset(self) -> None:
        self.rx_fifo.clear()
        self.tx_fifo.clear()
        self.cr = 0x00
        self.wr0 = self.wr1 = self.wr2 = self.wr3 = self.wr4 = self.wr5 = 0x00
        self._prog_reg = 0
        self._in_prog_mode = False
        self.break_flag = self.parity_err = self.frame_err = False

    @property
    def rx_available(self) -> bool:
        return len(self.rx_fifo) > 0

    @property
    def tx_empty(self) -> bool:
        return len(self.tx_fifo) == 0

    def status(self) -> int:
        s = 0
        if self.rx_available:
            s |= RR0_RX_AVAIL
        if self.tx_empty:
            s |= RR0_TX_EMPTY
        if self.break_flag:
            s |= RR0_BREAK
        if self.parity_err:
            s |= RR0_PARITY_ERR
        if self.frame_err:
            s |= RR0_FRAME_ERR
        # Interrupt-condition bits (always set when the condition holds).
        if self.rx_available and (self.cr & CR_RX_INT_EN):
            s |= RR0_RX_INT
        if self.tx_empty and (self.cr & CR_TX_INT_EN):
            s |= RR0_TX_INT
        return s

    def int_pending(self) -> bool:
        if self.cr & CR_RX_INT_EN and self.rx_available:
            return True
        if self.cr & CR_TX_INT_EN and self.tx_empty:
            return True
        return False


class SIO(Peripheral):
    """Z8430 SIO with two channels on ports 00h-03h.

    Port map (per channel, A1:A0):
      0 -> data (RX/TX)
      1 -> control (write) / status (read)
    Channel A is offsets 0-1, channel B is offsets 2-3.
    """

    def __init__(self) -> None:
        super().__init__("SIO", 0x00, 4)
        self.a = _SIOChannel()
        self.b = _SIOChannel()
        self._rx_source: Optional[callable] = None   # -> Optional[int]
        self._tx_sink: Optional[callable] = None     # (int) -> None

    # ------------------------------------------------------------------ #
    # Host-side wiring (set by the machine / backend)
    # ------------------------------------------------------------------ #
    def set_rx_source(self, fn) -> None:
        """``fn`` returns the next received byte or ``None`` if none."""
        self._rx_source = fn

    def set_tx_sink(self, fn) -> None:
        """``fn(byte)`` is called for each byte the SIO transmits."""
        self._tx_sink = fn

    def _channel(self, offset: int) -> _SIOChannel:
        return self.b if offset >= 2 else self.a

    # ------------------------------------------------------------------ #
    # Port interface
    # ------------------------------------------------------------------ #
    def read(self, offset: int) -> int:
        ch = self._channel(offset)
        reg = offset & 0x1
        if reg == 0:  # data
            if ch.rx_fifo:
                return ch.rx_fifo.popleft()
            return 0xFF
        # control/status
        return ch.status()

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        ch = self._channel(offset)
        reg = offset & 0x1
        if reg == 0:  # data (transmit)
            ch.tx_fifo.append(value)
            self._flush_tx()
        else:         # control / program
            # Z8430 program mode state machine:
            # - After reset or after a data write, the next control write is a
            #   SELECT (bit7=0, bits 2:0 = register number 0-5).
            # - After a select, the next control write is DATA to the selected
            #   register.
            # - This alternates: select, data, select, data, ...
            if not ch._in_prog_mode:
                # Expecting a select
                ch._prog_reg = value & 0x07
                ch._in_prog_mode = True
                if ch._prog_reg == 0:
                    ch.reset()
            else:
                # Expecting data to the selected register
                r = ch._prog_reg
                if r == 1:
                    ch.cr = value
                    ch.wr1 = value
                elif r == 2:
                    ch.wr2 = value
                elif r == 3:
                    ch.wr3 = value
                elif r == 4:
                    ch.wr4 = value
                elif r == 5:
                    ch.wr5 = value
                # WR0 data write is ignored (reset done on select)
                ch._in_prog_mode = False

    def _flush_tx(self) -> None:
        if not self._tx_sink:
            return
        for ch in (self.a, self.b):
            while ch.tx_fifo:
                self._tx_sink(ch.tx_fifo.popleft())

    # ------------------------------------------------------------------ #
    # Clocking / host input
    # ------------------------------------------------------------------ #
    def tick(self, ticks: int) -> None:
        # Pull any pending host bytes into the RX FIFOs (channel A is the
        # console; channel B is unused by the OS).
        # The RX source is only set up when the host wants to send bytes,
        # so we pull unconditionally (the RX enable is a hardware detail
        # already handled by the host).
        if self._rx_source:
            while len(self.a.rx_fifo) < self.a.rx_fifo.maxlen:
                b = self._rx_source()
                if b is None:
                    break
                self.a.rx_fifo.append(b)

    # ------------------------------------------------------------------ #
    # Interrupt line
    # ------------------------------------------------------------------ #
    def int_pending(self) -> bool:
        return self.a.int_pending() or self.b.int_pending()

    def int_vector(self) -> int:
        return 0x50

    def reset(self) -> None:
        self.a.reset()
        self.b.reset()


__all__ = ["SIO"]
