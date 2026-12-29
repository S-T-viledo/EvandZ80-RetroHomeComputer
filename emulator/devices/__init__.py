"""Peripheral device models (one module per chip).

Each device models a single physical chip exactly as wired on the boards.  The
devices are pure hardware: they implement the chip's register/protocol
interface and expose an ``int_pending()``/``int_vector()`` for the ``/INT``
daisy chain.  They never assume anything about the operating system, the
shell, or any system-call ABI.
"""

from .base import Peripheral
from .ctc import CTC
from .sio import SIO
from .pio import PIO
from .compact_flash import CF
from .gpu import GPU
from .w5100s import W5100S

__all__ = [
    "Peripheral", "CTC", "SIO", "PIO", "CF", "GPU", "W5100S",
]

