"""Serial backends: the host side of the SIO console link.

The SIO device only knows "a byte arrived" / "a byte is ready to send".  These
backends provide the actual host-side transport so the emulator stays
hardware-only.  The backends are:

* :class:`SerialPortBackend` -- a real serial port (``pyserial``), e.g. a USB
  UART on the dev machine.
* :class:`StdioBackend` -- the host's stdin/stdout (for running the emulator
  interactively in a terminal).
* :class:`FileBackend` -- a file (for scripted / CI runs).
"""

from __future__ import annotations

from typing import Optional


class SerialPortBackend:
    """A real serial port via ``pyserial``."""

    def __init__(self, port: str, baud: int = 115200) -> None:
        import serial  # imported lazily so the dep is optional
        self._ser = serial.Serial(port, baud, bytesize=8, parity="N",
                                  stopbits=1, timeout=0)

    def read_byte(self) -> Optional[int]:
        n = self._ser.in_waiting
        if n:
            b = self._ser.read(1)
            return b[0] if b else None
        return None

    def write_byte(self, b: int) -> None:
        self._ser.write(bytes((b,)))

    def close(self) -> None:
        self._ser.close()


class StdioBackend:
    """The host's stdin/stdout."""

    def __init__(self) -> None:
        import sys
        self._stdin = sys.stdin
        self._stdout = sys.stdout
        self._buf = bytearray()

    def read_byte(self) -> Optional[int]:
        if self._buf:
            return self._buf.pop(0)
        # Non-blocking peek: only return a byte if one is already available.
        import select
        try:
            r, _, _ = select.select([self._stdin], [], [], 0)
        except OSError:
            return None
        if r:
            data = self._stdin.buffer.read(1) if hasattr(self._stdin, "buffer") \
                else self._stdin.read(1)
            if isinstance(data, str):
                data = data.encode()
            if data:
                return data[0]
        return None

    def write_byte(self, b: int) -> None:
        self._stdout.buffer.write(bytes((b,)))
        self._stdout.buffer.flush()

    def close(self) -> None:
        pass


class FileBackend:
    """A file-backed serial link (input file + output file)."""

    def __init__(self, in_path: Optional[str] = None,
                 out_path: Optional[str] = None) -> None:
        self._in = open(in_path, "rb") if in_path else None
        self._out = open(out_path, "wb") if out_path else None

    def read_byte(self) -> Optional[int]:
        if self._in is None:
            return None
        b = self._in.read(1)
        return b[0] if b else None

    def write_byte(self, b: int) -> None:
        if self._out is not None:
            self._out.write(bytes((b,)))

    def close(self) -> None:
        if self._in:
            self._in.close()
        if self._out:
            self._out.close()


class ScriptedBackend:
    """A scriptable serial link for automated / interactive testing.

    Input bytes are fed from a queue.  The caller can ``push()`` bytes at any
    time (e.g. in response to output), and the SIO's ``tick()`` pulls them into
    the RX FIFO.  This models a virtual serial port: the host "types" bytes and
    the Z80 receives them on SIO A, exactly as a real terminal would.

    Because the OS treats SIO A and PS/2 as peer console inputs (see
    ``keyboard.asm``), bytes pushed here are seen by the shell / apps as
    keyboard input.
    """

    def __init__(self, initial: Optional[bytes] = None) -> None:
        from collections import deque
        self._rx = deque()
        if initial:
            self._rx.extend(initial)
        self._tx = bytearray()

    def push(self, data: bytes) -> None:
        """Queue bytes to be delivered to the Z80 (host -> device)."""
        self._rx.extend(data)

    def push_line(self, text: str) -> None:
        """Queue a line of text plus a CRLF (terminal-style Enter)."""
        self._rx.extend(text.encode("ascii", "replace"))
        self._rx.extend(b"\r\n")

    def read_byte(self) -> Optional[int]:
        if self._rx:
            return self._rx.popleft()
        return None

    def write_byte(self, b: int) -> None:
        self._tx.append(b)

    def text(self) -> str:
        return bytes(self._tx).decode("ascii", "replace")

    def close(self) -> None:
        pass


__all__ = ["SerialPortBackend", "StdioBackend", "FileBackend", "ScriptedBackend"]
