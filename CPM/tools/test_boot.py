"""Boot the frozen ROM with a fresh, in-memory CP/M test disk."""
from pathlib import Path
import sys

from make_cpm_cf import build_cf_image

CPM = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(CPM.parent))

from emulator.core.machine import Machine
from emulator.devices.ps2 import PS2
from emulator.backends.serial_backend import ScriptedBackend


def main():
    def binary(name):
        return (CPM / "build" / (name + ".bin")).read_bytes()

    # JP 4100h crosses the first 16 KiB extent. Destroy the CCP entry and
    # the CALL 5 vector, then JP 0. Only a real warm boot can recover.
    warm = bytes.fromhex("C3 00 41").ljust(16384, b"\0")
    warm += bytes.fromhex("3E 76 32 00 D8 32 05 00 C3 00 00")
    files = [
        ("HELLO", "COM", binary("hello")),
        ("ECHO", "COM", binary("echo")),
        ("NOTE", "TXT", (CPM / "testapps" / "note.txt").read_bytes()),
        ("WARM", "COM", warm),
    ]
    image, _, _ = build_cf_image(binary("loader"), binary("cbios"),
                                 binary("bdos"), binary("ccp"), files)
    rom = CPM.parent / "rom/bin/bootrom.bin"
    machine = Machine(rom=rom.read_bytes(), cf_image=image)
    keyboard = PS2(machine)
    serial = ScriptedBackend()
    machine.set_serial_backend(serial)

    def check(command, *expected, prompt=True, keys=None):
        before = len(serial.text())
        if keys:
            for key in keys:
                keyboard.key(key, True)
                keyboard.key(key, False)
        elif command:
            # A pending LF from push_line() aborts CCP DIR and TYPE output.
            serial.push(command.encode("ascii") + b"\r")
        machine.run_ticks(10_000_000 if command in ("", "WARM") else 3_000_000)
        output = serial.text()[before:]
        if (prompt and not output.endswith("A>")) or any(
                part not in output for part in expected):
            raise AssertionError(f"{command or 'boot'}: {output[-500:]!r}")
        screen = bytes(machine.gpu.vram[::4]).rstrip()
        if machine.gpu.error_flag or (prompt and not screen.endswith(b"A>")) or any(
                part.encode("ascii") not in screen for part in expected):
            raise AssertionError(f"{command or 'boot'}: GPU {screen[-400:]!r}")
        print("PASS", command or "boot")
        return output

    try:
        banner = "HELLO FROM CP/M 2.2 ON 8-BITS Z80"
        check("")
        check("DIR", "HELLO", "ECHO", "NOTE", "WARM")
        check("TYPE NOTE.TXT", "HELLO FROM THE CP/M VOLUME ON 8-BITS Z80")
        check("HELLO", banner)
        check("SAVE 1 COPY.COM")
        check("WARM")
        check("COPY", banner)
        check("ECHO", prompt=False)
        check("xyz", "xxyyzz")
        check("ERA COPY.COM")
        if "COPY" in check("DIR", "HELLO", "ECHO", "NOTE", "WARM"):
            raise AssertionError("COPY.COM survived ERA")
        check("keyboard DIR", "dir", "NOTE", keys=[*"dir", "Return"])
        check("keyboard HELLO", banner, keys=[*"hello", "Return"])
        check("ECHO", prompt=False)
        keyboard.key("Shift_L", True)
        keyboard.key("a", True)
        keyboard.key("a", False)
        keyboard.key("Shift_L", False)
        check("keyboard Shift", "AAbb", keys=["b", "Return"])
        for _ in range(4):
            check("HELLO", banner)
        if machine.gpu.cursor_row != 29:
            raise AssertionError("expected hardware scrolling on the last row")
    finally:
        machine.close()


if __name__ == "__main__":
    main()
