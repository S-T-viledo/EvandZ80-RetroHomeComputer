"""Thin wrapper around the ``z80`` package's Z80 core.

The emulator models the *hardware* of the 8-bits Z80 single-board computer.
The CPU itself is a commodity Z80 (the datasheet in ``doc/Datasheet``), so we
use the well-tested ``z80`` package (kosarev/z80) as the CPU core and attach
the board's memory decoder, I/O decoder and peripherals to it through the
package's callbacks.  Nothing here is specific to the operating system, the
shell, or any system-call ABI -- those run on top of this hardware.

The wrapper exists to give the rest of the emulator one stable surface for:

* the machine registers (``a``, ``f``, ``pc``, ``sp``, ...),
* the interrupt mode (IM2 on this board),
* single-instruction stepping and bounded execution (for the debugger),
* resetting the core.

The Z80's ``/INT`` line is wired by the bus through
:meth:`Z80CPU.set_int_vector_source`, which returns the IM2 vector byte during
an interrupt-acknowledge cycle.  The daisy-chain priority (CTC > SIO > PIO)
lives in the bus, not here.
"""

from __future__ import annotations

from typing import Callable, Optional

try:
    from z80 import Z80Machine
except ImportError as exc:  # pragma: no cover - exercised only without the dep
    raise SystemExit(
        "The 'z80' package is required:  python -m pip install z80"
    ) from exc


class Z80CPU:
    """A Z80 core with the hooks the 8-bits board needs.

    Parameters
    ----------
    on_tick:
        Optional ``callable(ticks)`` invoked for every T-state the core
        consumes.  The machine uses this to advance the CTC / SIO clocks.
    """

    def __init__(self, on_tick: Optional[Callable[[int], None]] = None) -> None:
        self.flat_ram = False
        self.batch_limit = 4096
        self.cycles = self.budget = 0
        self._machine = Z80Machine()
        self._on_tick = on_tick
        self._clear_ctc_interrupt: Optional[Callable[[], None]] = None
        self._machine.set_get_int_vector_callback(self._int_vector)

    # ------------------------------------------------------------------ #
    # Interrupt wiring
    # ------------------------------------------------------------------ #
    def _int_vector(self) -> int:
        # Called by the core during an IM2 interrupt-acknowledge cycle.
        return self._int_source()

    def set_int_vector_source(self, source: Callable[[], int]) -> None:
        """Wire the board's ``/INT`` line.

        ``source`` returns the 8-bit IM2 vector byte that the device currently
        driving ``/INT`` places on the data bus during the acknowledge cycle.
        """
        self._int_source = source

    def set_clear_ctc_interrupt(self, cb: Callable[[], None]) -> None:
        """Wire the CTC interrupt-clear callback (called after INT acceptance)."""
        self._clear_ctc_interrupt = cb

    # ------------------------------------------------------------------ #
    # Memory / I/O callbacks (installed by the bus)
    # ------------------------------------------------------------------ #
    def set_read_callback(self, cb: Callable[[int], int]) -> None:
        self._machine.set_read_callback(cb)

    def set_write_callback(self, cb: Callable[[int, int], None]) -> None:
        self._machine.set_write_callback(cb)

    def set_input_callback(self, cb: Callable[[int], int]) -> None:
        self._machine.set_input_callback(cb)

    def set_output_callback(self, cb: Callable[[int, int], None]) -> None:
        self._machine.set_output_callback(cb)

    def set_reti_callback(self, cb: Callable[[], None]) -> None:
        self._machine.set_reti_callback(cb)

    def mark_addrs(self, addr: int, size: int, marks: int) -> None:
        self._machine.mark_addrs(addr, size, marks)

    def unmark_addrs(self, addr: int, size: int, marks: int) -> None:
        self._machine.unmark_addrs(addr, size, marks)

    # ------------------------------------------------------------------ #
    # Control
    # ------------------------------------------------------------------ #
    def reset(self) -> None:
        """Return the core to its power-on state (PC=0000, IM=0, IFF cleared)."""
        self.flat_ram = False
        self.batch_limit = 4096
        self.cycles = self.budget = 0
        self._machine = Z80Machine()
        self._machine.set_get_int_vector_callback(self._int_vector)

    def direct_memory(self, ram, breakpoints):
        """Move register state to a core using its built-in flat RAM.

        The z80 extension cannot unregister memory callbacks. Switch only
        between batches, after the one-way ROM disable and before resuming.
        """
        core = Z80Machine()
        core.get_state_view()[:] = self._machine.get_state_view()
        core.memory[:] = ram
        core.set_get_int_vector_callback(self._int_vector)
        for addr in breakpoints:
            core.set_breakpoint(addr)
        self._machine = core
        self.flat_ram = True
        return core.memory

    def step(self) -> None:
        """Execute exactly one instruction (or one machine cycle)."""
        self.run_ticks(1)

    def now(self):
        return self.cycles + (self.budget - self._machine.ticks_to_stop if self.budget else 0)

    def run_ticks(self, ticks: int) -> None:
        """Execute up to ``ticks`` T-states in short batches.

        The vector callback supplies the byte during acknowledge; it does
        not assert INT. Sample the line after clocking peripherals whether
        the CPU is halted or busy (e.g. polling a GPU fence).
        """
        if ticks <= 0:
            return
        remaining = ticks
        while remaining > 0:
            batch = min(self.batch_limit, remaining)
            self.budget = self._machine.ticks_to_stop = batch
            events = self._machine.run()
            # The core also yields on its internal frame boundary. Charge
            # only executed cycles in GUI mode and finish the unused budget.
            # External timing probes use the requested batch and subtract
            # ticks_to_stop in their own callback.
            used = batch - self._machine.ticks_to_stop
            self.cycles += used
            self.budget = 0
            if self.flat_ram:
                batch = used
            if self._on_tick:
                self._on_tick(batch)
            if events & self._machine._BREAKPOINT_HIT:
                return
            remaining -= batch
            if self._on_tick and (self._machine.halted or self._machine._Z80State__int_mode[0] == 2):
                self._service_int()

    def _service_int(self) -> bool:
        """Deliver a pending IM2 interrupt, waking a halted CPU if needed.

        Returns True if an interrupt was initiated (the CPU will resume on the
        next ``run()``), False otherwise.
        """
        m = self._machine
        if not m.iff1:
            return False
        if self._int_source() == 0xFF:
            return False  # no device asserting /INT
        # The C core's IM2 vector fetch reads (I:vector); make sure the internal
        # int_mode byte is 2 so the fetch uses the IM2 table (a quirk of this
        # build can leave it at 1 after the IM 2 instruction).
        im = m._Z80State__int_mode
        if im[0] != 2:
            im[0] = 2
        if not m.on_handle_active_int():
            return False
        # The Z8430 CTC de-asserts /INT on RETI.  The C core does not expose a
        # RETI hook, so we approximate by clearing the CTC interrupt here,
        # after the CPU has been woken and the ISR has started.  The ISR will
        # run to completion (including RETI) before the next tick() call.
        if self._clear_ctc_interrupt:
            self._clear_ctc_interrupt()
        return True

    # Memory access through the bus (set by the bus during attach).
    _mem_read: Callable[[int], int] = lambda self, addr: 0xFF
    _mem_write: Callable[[int, int], None] = lambda self, addr, val: None

    def set_mem_read(self, cb: Callable[[int], int]) -> None:
        self._mem_read = cb

    def set_mem_write(self, cb: Callable[[int, int], None]) -> None:
        self._mem_write = cb

    # ------------------------------------------------------------------ #
    # Register access (read-only view for the debugger / tests)
    # ------------------------------------------------------------------ #
    def __getattr__(self, name: str):
        # Forward register / flag / control attributes to the underlying core.
        machine = self.__dict__.get("_machine")
        if machine is None:
            raise AttributeError(name)
        return getattr(machine, name)


__all__ = ["Z80CPU"]
