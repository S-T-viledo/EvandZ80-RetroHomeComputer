"""The 8-bits machine: wires the CPU, bus, devices and backends together.

This is the top-level object the user (or the CLI / debugger) drives.  It
builds the Z80, the GAL bus, every peripheral, and the host backends, then
provides :meth:`run`, :meth:`step`, :meth:`reset` and the register/memory views
the debugger needs.

The machine is deliberately hardware-only: it knows how to wire chips and move
bytes, never what the operating system is doing.  The same machine boots the
real ROM, runs the real kernel/shell/apps, and keeps working when any of that
software changes.
"""

from __future__ import annotations

from typing import Optional

from .z80cpu import Z80CPU
from .bus import Bus, SYSTEM_CLOCK_HZ
from ..devices import CTC, SIO, PIO, CF, GPU, W5100S


class Machine:
    """The complete 8-bits Z80 single-board computer."""

    def __init__(self, rom: Optional[bytes] = None,
                 cf_image: Optional[bytes] = None,
                 cf_image_path: Optional[str] = None) -> None:
        self.cpu = Z80CPU(on_tick=self._on_tick)
        self.bus = Bus(self.cpu)

        # Devices (one per physical chip, at its GAL_IO window).
        self.ctc = CTC(SYSTEM_CLOCK_HZ)
        self.sio = SIO()
        self.pio = PIO()
        self.cf = CF()
        self.gpu = GPU()
        self.nic = W5100S()

        for dev in (self.sio, self.pio, self.ctc, self.cf, self.gpu, self.nic):
            self.bus.add_device(dev)
        # /INT daisy chain, highest priority first: CTC > SIO > PIO.
        self.bus.add_int_source(self.ctc)
        self.bus.add_int_source(self.sio)
        self.bus.add_int_source(self.pio)

        if rom is not None:
            self.bus.load_rom(rom)
        if cf_image is not None:
            self.cf.load_image(cf_image)
        elif cf_image_path is not None:
            self.cf.load_image_file(cf_image_path)

        # The Z8430 CTC de-asserts /INT when its interrupt is acknowledged. The
        # kernel's tick ISR does not read the channel count register (it relies
        # on the auto-reload), so we clear the pending CTC interrupt on RETI to
        # avoid an infinite interrupt loop.
        self.cpu.set_reti_callback(self._on_reti)
        self.cpu.set_clear_ctc_interrupt(self._on_reti)

        self.bus.attach()

        # Host backends (set by the caller).
        self._serial_backend = None
        self._display_backend = None
        self._keyboard_source = None

    # ------------------------------------------------------------------ #
    # Backend wiring
    # ------------------------------------------------------------------ #
    def set_serial_backend(self, backend) -> None:
        """``backend`` must have ``read_byte()`` and ``write_byte(b)``."""
        self._serial_backend = backend
        self.sio.set_rx_source(backend.read_byte)
        self.sio.set_tx_sink(backend.write_byte)

    def set_display_backend(self, backend) -> None:
        """``backend`` must have ``render(gpu)``."""
        self._display_backend = backend

    def set_keyboard_source(self, fn) -> None:
        """``fn`` returns ``(pio_a, pio_b)`` input bytes (PS/2 data/clock)."""
        self._keyboard_source = fn
        self.pio.set_input_source(fn)

    # ------------------------------------------------------------------ #
    # Clocking
    # ------------------------------------------------------------------ #
    def _on_tick(self, ticks: int) -> None:
        # Advance every clocked device on each T-state batch.
        self.ctc.tick(ticks)
        self.sio.tick(ticks)
        self.pio.tick(ticks)
        self.gpu.tick(ticks)
        self.nic.tick(ticks)

    def _on_reti(self) -> None:
        # Acknowledge the CTC interrupt on RETI. The kernel's tick ISR does not
        # read the channel count register (it relies on the auto-reload), so
        # without this the CTC would hold /INT asserted forever and the CPU
        # would spin in an infinite interrupt loop.
        for ch in self.ctc.channels:
            ch.interrupt = False

    # ------------------------------------------------------------------ #
    # Control
    # ------------------------------------------------------------------ #
    def reset(self) -> None:
        self.bus.reset()
        self.cpu.set_reti_callback(self._on_reti)

    def enable_flat_ram(self, breakpoints=()):
        """GUI fast path. Preserve decoded memory for tracing and boot ROM."""
        bus = self.bus
        if (not bus._rom_disabled or self.cpu.flat_ram
                or bus.mem_trace is not None or bus.pc_trace is not None):
            return
        bus.ram = self.cpu.direct_memory(bus.ram, breakpoints)
        self.cpu.set_input_callback(bus._io_read)
        self.cpu.set_output_callback(bus._io_write)
        self.cpu.set_reti_callback(self._on_reti)

    def step(self) -> None:
        """Execute one instruction."""
        self.cpu.step()
        self._render()

    def run_ticks(self, ticks: int) -> None:
        """Execute until ``ticks`` T-states have been consumed."""
        self.cpu.run_ticks(ticks)
        self._render()

    def run(self, max_ticks: int = 10 ** 9) -> None:
        """Execute until ``max_ticks`` T-states or a stop condition."""
        self.cpu.run_ticks(max_ticks)
        self._render()

    def _render(self) -> None:
        if self._display_backend is not None:
            self._display_backend.render(self.gpu)

    # ------------------------------------------------------------------ #
    # Views for the debugger / tests
    # ------------------------------------------------------------------ #
    def read_memory(self, addr: int) -> int:
        return self.bus._mem_read(addr & 0xFFFF)

    def read_ram(self, addr: int) -> int:
        return self.bus.ram[addr & 0xFFFF]

    def read_rom(self, addr: int) -> int:
        return self.bus.rom[addr & 0xFFFF]

    def rom_disabled(self) -> bool:
        return self.bus._rom_disabled

    def close(self) -> None:
        if self._serial_backend is not None:
            self._serial_backend.close()
        if self._display_backend is not None:
            self._display_backend.close()


__all__ = ["Machine"]
