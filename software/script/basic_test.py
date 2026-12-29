"""Targeted BASIC interpreter test harness.

Boots the CF image, launches the BASIC app, and feeds a list of BASIC lines,
waiting for the READY> prompt before each line so timing is robust.

Usage:
    python software/script/basic_test.py "PRINT 2+3" "PRINT 10*4" ...
"""
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def run_script(script, boot_ticks=14_000_000, line_ticks=40_000_000,
               final_ticks=8_000_000, ticks=None):
    """Boot, feed each line of ``script`` (one shell command per line), print.

    ``script`` items are strings, or ``(text, ticks)`` tuples to give a line a
    custom T-state budget (e.g. the slow on-target assembler/linker).
    """
    rom = (REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin").read_bytes()
    cf = (REPO / "software/cf_image.img").read_bytes()
    m = Machine(rom=rom, cf_image=cf)
    b = ScriptedBackend()
    m.set_serial_backend(b)
    m.run_ticks(boot_ticks)
    for i, item in enumerate(script):
        if isinstance(item, tuple):
            text, lt = item
        else:
            text, lt = item, line_ticks
        if ticks is not None:
            lt = ticks
        b.push_line(text)
        m.run_ticks(lt)
    m.run_ticks(final_ticks)
    sys.stdout.write(b.text())
    m.close()


def run_commands(commands, boot_ticks=14_000_000, line_ticks=40_000_000):
    run_script(["RUN /SH/RUNBASIC.SH"] + list(commands) + ["Q"],
               boot_ticks=boot_ticks, line_ticks=line_ticks)


def run_script_file(path, line_ticks=40_000_000):
    lines = Path(path).read_text().splitlines()
    lines = [ln.rstrip("\r") for ln in lines if ln.strip()]
    run_script(lines, line_ticks=line_ticks)


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "@":
        lt = int(sys.argv[3]) if len(sys.argv) >= 4 else 40_000_000
        run_script_file(sys.argv[2], line_ticks=lt)
    else:
        run_commands(sys.argv[1:])
