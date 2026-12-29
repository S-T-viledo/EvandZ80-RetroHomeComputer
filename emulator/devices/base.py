"""Base class shared by every peripheral on the I/O bus."""

from __future__ import annotations

from ..core.bus import Device


class Peripheral(Device):
    """A :class:`Device` that knows how to reset itself."""

    def reset(self) -> None:  # pragma: no cover - overridden
        pass


__all__ = ["Peripheral"]
