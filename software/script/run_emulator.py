"""Boot software/cf_image.img on the bundled emulator.

Usage:
    python software/script/run_emulator.py                 # boot, print console
    python software/script/run_emulator.py "LSDIR" "VER"   # boot + type lines
Options (before commands):
    --image PATH        CF image (default software/cf_image.img)
    --boot-ticks N      T-states for boot (default 14000000)
    --line-ticks N      T-states per typed command (default 20000000)
    --final-ticks N     T-states after the last command (default 5000000)
"""
import argparse
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", default=str(REPO / "software/cf_image.img"))
    ap.add_argument("--boot-ticks", type=int, default=14_000_000)
    ap.add_argument("--line-ticks", type=int, default=20_000_000)
    ap.add_argument("--final-ticks", type=int, default=5_000_000)
    ap.add_argument("commands", nargs="*")
    a = ap.parse_args()

    rom = (REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin").read_bytes()
    cf = Path(a.image).read_bytes()
    m = Machine(rom=rom, cf_image=cf)
    b = ScriptedBackend()
    m.set_serial_backend(b)
    m.run_ticks(a.boot_ticks)
    for line in a.commands:
        b.push_line(line)
        m.run_ticks(a.line_ticks)
    m.run_ticks(a.final_ticks)
    sys.stdout.write(b.text())
    m.close()


if __name__ == "__main__":
    main()
