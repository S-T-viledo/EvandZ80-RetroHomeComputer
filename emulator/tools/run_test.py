"""Run the 8-bits emulator against the real ROM + CF image.

Two modes:
  1. ROM boot test: load the frozen boot ROM + CF image, run, capture serial.
  2. Module test: load a bare-metal .bin as ROM, run, capture serial.

Usage:
    python -m emulator.tools.run_test --rom <rom.bin> [--cf <image.img>]
    python -m emulator.tools.run_test --module <test.bin> [--ticks N]
"""

from __future__ import annotations

import argparse
import os
import sys
import time

from emulator.core.machine import Machine
from emulator.backends.serial_backend import FileBackend


class _Capture:
    """Serial backend that captures output to a list and optionally a file."""

    def __init__(self, out_path=None):
        self._out = open(out_path, "wb") if out_path else None
        self._buf = bytearray()

    def read_byte(self):
        return None  # no keyboard input for automated tests

    def write_byte(self, b):
        self._buf.append(b)
        if self._out:
            self._out.write(bytes((b,)))

    def close(self):
        if self._out:
            self._out.close()

    def text(self):
        return bytes(self._buf).decode("ascii", "replace")


def run_rom(rom_path, cf_path, max_ticks, out_path=None):
    with open(rom_path, "rb") as f:
        rom = f.read()
    print("ROM: %s (%d bytes)" % (rom_path, len(rom)))
    if cf_path:
        print("CF:  %s (%d bytes)" % (cf_path, os.path.getsize(cf_path)))

    m = Machine(rom=rom, cf_image_path=cf_path)
    cap = _Capture(out_path)
    m.set_serial_backend(cap)

    t0 = time.time()
    m.run_ticks(max_ticks)
    dt = time.time() - t0

    out = cap.text()
    cap.close()
    m.close()
    print("Ran %d ticks in %.2fs" % (max_ticks, dt))
    print("=== Serial output (%d bytes) ===" % len(out))
    print(out)
    return out


def run_module(bin_path, max_ticks, out_path=None):
    """Load a bare-metal .bin as ROM (starts at 0x0000)."""
    with open(bin_path, "rb") as f:
        rom = f.read()
    # Pad to 16 KB (ROM size).
    rom = rom + b"\xFF" * (0x4000 - len(rom))
    print("Module: %s (%d bytes)" % (bin_path, os.path.getsize(bin_path)))

    m = Machine(rom=rom)
    cap = _Capture(out_path)
    m.set_serial_backend(cap)

    t0 = time.time()
    m.run_ticks(max_ticks)
    dt = time.time() - t0

    out = cap.text()
    cap.close()
    m.close()
    print("Ran %d ticks in %.2fs" % (max_ticks, dt))
    print("=== Serial output (%d bytes) ===" % len(out))
    print(out)
    return out


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", help="Boot ROM .bin")
    ap.add_argument("--cf", help="CF image .img")
    ap.add_argument("--module", help="Bare-metal module test .bin")
    ap.add_argument("--ticks", type=int, default=100_000_000,
                    help="Max T-states (default 100M)")
    ap.add_argument("--out", help="Write serial output to file")
    args = ap.parse_args()

    repo = os.path.dirname(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__))))

    if args.module:
        run_module(args.module, args.ticks, args.out)
    elif args.rom:
        run_rom(args.rom, args.cf, args.ticks, args.out)
    else:
        # Default: boot the real ROM with the CF image.
        rom = os.path.join(repo, "z80-os", "rom", "bin", "z80_os_boot_rom_v2.bin")
        cf = os.path.join(repo, "z80-os", "CFCONTENT", "cf_image.img")
        if not os.path.exists(rom):
            print("ROM not found: %s" % rom)
            sys.exit(1)
        if not os.path.exists(cf):
            print("CF image not found: %s (run make_cf_image first)" % cf)
            sys.exit(1)
        run_rom(rom, cf, args.ticks, args.out)
