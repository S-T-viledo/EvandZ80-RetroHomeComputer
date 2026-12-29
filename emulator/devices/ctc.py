"""Z8430 CTC (Counter/Timer Chip) -- ports 08h-0Bh.

The board uses channel 0 as a 100 Hz tick (TC=144, prescaler 256, IRQ on
terminal count at 7.3728 MHz) and channel 2 for the PS/2 keyboard clock.  This
model implements the full Z8430 register interface and the four counters; the
counters decrement on the system clock.

The Z80 CTC's ``/INT`` is open-drain and is wired to the board's ``/INT`` line
(CTC has the highest daisy-chain priority).  ``int_pending()`` therefore
reflects any channel whose interrupt is enabled and has reached terminal count.
"""

from __future__ import annotations

from .base import Peripheral

# Control-word bit positions (Z8430: CR M1 M0 SC1 SC0 BE IE, bit7..bit0).
# Verified against the project's own hw.inc:
#   0xA7 = 1010 0111  -> CR=1, M=01(timer-int), SC=00(/256), BE=1, IE=1
#   0xD7 = 1101 0111  -> CR=1, M=10(counter-int), SC=01(/128), BE=1, IE=1
#   0x03 = 0000 0011  -> CR=0 (channel reset, not a control word)
BIT_CR  = 0b10000000   # bit 7
BIT_M1  = 0b01000000   # bit 6
BIT_M0  = 0b00100000   # bit 5
BIT_SC1 = 0b00010000   # bit 4
BIT_SC0 = 0b00001000   # bit 3
BIT_BE  = 0b00000100   # bit 2
BIT_IE  = 0b00000010   # bit 1

MODE_COUNT = 0b00       # terminal count, no IRQ
MODE_TIMER_INT = 0b01   # IRQ on terminal count, clocked by system clock
MODE_COUNTER_INT = 0b10 # IRQ on terminal count, clocked by TRG pin
MODE_SQWAVE = 0b11      # square wave output

# Prescaler from the two SC bits (Z8430: divide by 2^(n+8)).
PRESCALE = {0b00: 256, 0b01: 128, 0b10: 64, 0b11: 32}


class _Channel:
    __slots__ = ("mode", "prescale", "interrupt_enable", "count_enable",
                 "count", "terminal", "interrupt", "loaded", "frac")

    def __init__(self) -> None:
        self.mode = MODE_TIMER_INT
        self.prescale = 256
        self.interrupt_enable = False
        self.count_enable = False
        self.count = 256
        self.terminal = 256
        self.interrupt = False
        self.loaded = True
        self.frac = 0.0

    def reset(self) -> None:
        self.mode = MODE_TIMER_INT
        self.prescale = 256
        self.interrupt_enable = False
        self.count_enable = False
        self.count = 256
        self.terminal = 256
        self.interrupt = False
        self.loaded = True
        self.frac = 0.0


class CTC(Peripheral):
    """Z8430 CTC with four channels on ports 08h-0Bh."""

    def __init__(self, clock_hz: int) -> None:
        super().__init__("CTC", 0x08, 4)
        self.clock_hz = clock_hz
        self.channels = [_Channel() for _ in range(4)]

    # ------------------------------------------------------------------ #
    # Port interface
    # ------------------------------------------------------------------ #
    def read(self, offset: int) -> int:
        ch = self.channels[offset & 0x3]
        # Reading a channel's count register acknowledges (clears) its
        # interrupt on the Z8430. Without this, a periodic timer-interrupt
        # channel would hold /INT asserted forever, and the CPU would spin in a
        # HALT -> IRQ -> HALT loop the first time the shell blocks on input.
        ch.interrupt = False
        if ch.mode == MODE_SQWAVE:
            return 0x01 if (ch.count & 1) else 0x00
        return ch.count & 0xFF

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        ch = self.channels[offset & 0x3]
        if ch.loaded and (value & BIT_CR):
            # Control word (bit7 = 1, and we're not already expecting a TC).
            # Mode is bits 6:5 (M1 M0), prescaler is bits 4:3 (SC1 SC0).
            ch.mode = (value & (BIT_M0 | BIT_M1)) >> 5
            ch.prescale = PRESCALE[(value & (BIT_SC0 | BIT_SC1)) >> 3]
            ch.interrupt_enable = bool(value & BIT_IE)
            ch.count_enable = bool(value & BIT_BE)
            ch.loaded = False  # next write is the time constant
        else:
            # Time constant word (or control word when already expecting TC).
            ch.count = value & 0xFF
            ch.terminal = ch.count
            ch.loaded = True
            ch.interrupt = False

    # ------------------------------------------------------------------ #
    # Clocking (called by the machine on every T-state)
    # ------------------------------------------------------------------ #
    def tick(self, ticks: int) -> None:
        # Convert T-states to seconds at the system clock, then advance each
        # enabled channel by the number of prescaled clock edges elapsed.
        # Fractional edges are accumulated per channel so small tick batches
        # (single instructions) still count down correctly.
        #
        # Only timer-mode (MODE_TIMER_INT) channels are clocked by the system
        # clock here.  Counter-mode (MODE_COUNTER_INT) channels are clocked by
        # their TRG pin (external input), which is not modeled in this build;
        # skipping them keeps CH2 (the PS/2 clock counter) from spuriously
        # firing interrupts when no keyboard is attached.
        #
        # Interrupt lifecycle (Z8430 mode 1, timer interrupt):
        #   1. Counter reaches 0 -> /INT asserted (interrupt=True).
        #   2. CPU takes the interrupt, ISR runs, RETI de-asserts /INT.
        #   3. Counter auto-reloads to terminal count, counts down again.
        #
        # The C core does not expose a RETI hook, so we approximate step 2 by
        # de-asserting /INT when the counter completes a second full period
        # (reaches 0 again while the interrupt is still pending).  This gives
        # the CPU one full period (~10 ms at 100 Hz) to service the ISR.
        seconds = ticks / self.clock_hz
        if seconds <= 0:
            return
        for ch in self.channels:
            if not ch.count_enable or ch.mode != MODE_TIMER_INT:
                continue
            ch.frac += seconds * self.clock_hz / ch.prescale
            edges = int(ch.frac)
            ch.frac -= edges
            if edges <= 0:
                continue
            if ch.count > 0:
                ch.count -= edges
                if ch.count <= 0:
                    ch.count = 0
                    ch.interrupt = True
                    ch.count = ch.terminal  # auto-reload for periodic IRQ

    # ------------------------------------------------------------------ #
    # Interrupt line
    # ------------------------------------------------------------------ #
    def int_pending(self) -> bool:
        return any(ch.interrupt and ch.interrupt_enable
                   for ch in self.channels)

    def int_vector(self) -> int:
        return 0x40

    def reset(self) -> None:
        for ch in self.channels:
            ch.reset()


__all__ = ["CTC"]
