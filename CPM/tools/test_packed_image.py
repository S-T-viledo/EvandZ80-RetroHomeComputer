#!/usr/bin/env python3
"""test_packed_image.py -- boot the real packed software image in the emulator.

Unlike test_boot.py (which builds a tiny in-memory disk), this loads the actual
build/cpm_software.img produced by pack_software.py and checks that the enlarged
volume boots and that the CCP directory lists the packed software.

Usage:
    python test_packed_image.py [image]
"""
from pathlib import Path
import sys

CPM = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(CPM.parent))

from emulator.core.machine import Machine
from emulator.devices.ps2 import PS2
from emulator.backends.serial_backend import ScriptedBackend

# A spread of names across the manifest, chosen to exercise the first, middle
# and last directory slots as well as multi-extent files.
EXPECT = ["PIP", "DDT", "SUBMIT", "STAT", "OTHELLO", "ZSID", "MAKEF"]


def run_until_prompt(machine, serial, command, max_ticks=60_000_000,
                     chunk=500_000):
    """Send a command, then tick until the CCP prompt returns (or we give up)."""
    before = len(serial.text())
    if command:
        serial.push(command.encode("ascii") + b"\r")
    spent = 0
    while spent < max_ticks:
        machine.run_ticks(chunk)
        spent += chunk
        if serial.text()[before:].rstrip().endswith("A>"):
            break
    return serial.text()[before:]


def main():
    image_path = Path(sys.argv[1]) if len(sys.argv) > 1 else \
        CPM / "build" / "cpm_software.img"
    if not image_path.is_file():
        raise SystemExit("no such image: %s" % image_path)

    rom = CPM.parent / "rom/bin/bootrom.bin"
    machine = Machine(rom=rom.read_bytes(), cf_image=image_path.read_bytes())
    keyboard = PS2(machine)
    serial = ScriptedBackend()
    machine.set_serial_backend(serial)

    try:
        out = run_until_prompt(machine, serial, "")
        if not out.rstrip().endswith("A>"):
            raise AssertionError("boot did not reach the A> prompt: %r" % out[-400:])
        print("PASS boot (%s)" % image_path.name)

        out = run_until_prompt(machine, serial, "DIR")
        missing = [n for n in EXPECT if n not in out]
        if missing:
            raise AssertionError("DIR missing %s; tail=%r" % (missing, out[-400:]))
        print("PASS DIR lists packed software (%d bytes of directory output)"
              % len(out))
        for n in EXPECT:
            print("       found", n)
    finally:
        machine.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
