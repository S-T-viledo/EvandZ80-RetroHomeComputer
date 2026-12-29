"""Launch the SD player with the board's existing media, or a supplied SD."""
import argparse
from contextlib import closing
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from emulator import Machine
from emulator.backends.serial_backend import ScriptedBackend
from emulator.devices.sd import board_card, open_card
from emulator.tools.make_cf_image import software_card


def boot(card):
    machine = Machine(rom=(ROOT / "rom/bin/bootrom.bin").read_bytes(),
                      cf_image=software_card(ROOT / "software/bin"))
    machine.gpu.mount_sd(card)
    serial = ScriptedBackend()
    machine.set_serial_backend(serial)
    machine.reset()
    machine.run_ticks(14_000_000)
    machine.enable_flat_ram()
    serial.push_line("RUN /BIN/PLAYER.ZE")
    machine.run_ticks(55_000_000)
    if not machine.gpu.mode_active:
        machine.close()
        raise RuntimeError(serial.text()[-240:])
    return machine, serial


if __name__ == "__main__":
    from emulator.ui.window import run_window

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sd", help="FAT32 image or flat 8.3 folder")
    parser.add_argument("--mute", action="store_true")
    args = parser.parse_args()
    with closing(open_card(args.sd) if args.sd else board_card()) as card:
        machine, _ = boot(card)
        with closing(machine):
            run_window(machine, args.mute)
