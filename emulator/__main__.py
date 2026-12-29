"""Shared launcher for GUI, debugger and batch execution."""
from contextlib import ExitStack
import argparse
import sys
from pathlib import Path

from .core.machine import Machine
from .devices.sd import ROOT, UNIFIED, open_card
from .tools.make_cf_image import software_card
from .backends.serial_backend import SerialPortBackend, StdioBackend, FileBackend
from .ui.vga import HeadlessRenderer, PILRenderer


def _load(path: str) -> bytes:
    return Path(path).read_bytes()


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="emulator",
        description="8-bits Z80 SBC hardware emulator",
    )
    parser.add_argument("--rom", help="boot ROM image (16 KiB)")
    cf = parser.add_mutually_exclusive_group()
    cf.add_argument("--cf", help="CF image (default: build from software/bin)")
    cf.add_argument("--no-cf", action="store_true", help="start without a CF card")
    parser.add_argument("--serial", help="serial port for the console")
    parser.add_argument("--stdio", action="store_true",
                        help="use host stdin/stdout for the console")
    parser.add_argument("--serial-in", help="serial input file")
    parser.add_argument("--serial-out", help="serial output file")
    parser.add_argument("--display", choices=("none", "headless", "pil"),
                        default="none")
    parser.add_argument("--ticks", type=int, default=10 ** 9)
    parser.add_argument("--step", action="store_true",
                        help="single-step one instruction then exit")
    parser.add_argument("--dump-ppm", default=".",
                        help="PPM output dir for --display headless")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--gui", action="store_true",
                        help="open the GUI window (screen + console + debugger)")
    modes.add_argument("--debug", action="store_true",
                        help="open the interactive terminal debugger")
    parser.add_argument("--sd", help="read-only SD image or 8.3 folder (default: no card)")
    parser.add_argument("--mute", action="store_true", help="disable GUI audio")
    ns = parser.parse_args(argv)

    if ns.gui and (ns.serial or ns.stdio or ns.serial_in or ns.serial_out):
        parser.error("GUI mode uses its own serial console")
    if ns.mute and not ns.gui:
        parser.error("--mute requires --gui")
    if (ns.gui or ns.debug) and (ns.step or ns.display != "none"):
        parser.error("--step and --display are batch options")
    with ExitStack() as stack:
        try:
            rom = _load(ns.rom) if ns.rom else (ROOT/"rom/bin/bootrom.bin").read_bytes()
            cf_image = None
            if not ns.no_cf:
                cf_image = _load(ns.cf) if ns.cf else software_card(ROOT/"software/bin", [UNIFIED])
            card = open_card(ns.sd)
        except (OSError, ValueError) as exc:
            parser.error(str(exc))
        if card is not None:
            stack.callback(card.close)
        m = Machine(rom=rom, cf_image=cf_image)
        if card is not None:
            m.gpu.mount_sd(card)
        m.reset()
        if ns.gui:
            from .ui.window import run_window
            run_window(m, ns.mute)
            return 0

        if ns.serial:
            m.set_serial_backend(SerialPortBackend(ns.serial))
        elif ns.stdio:
            m.set_serial_backend(StdioBackend())
        elif ns.serial_in or ns.serial_out:
            m.set_serial_backend(FileBackend(ns.serial_in, ns.serial_out))
        else:
            m.sio.set_tx_sink(lambda b: None)
        if ns.debug:
            from .debugger.cli import CliDebugger
            CliDebugger(m).run()
            return 0
        stack.callback(m.close)
        if ns.display == "headless":
            m.set_display_backend(HeadlessRenderer(ns.dump_ppm))
        elif ns.display == "pil":
            m.set_display_backend(PILRenderer())
        if ns.step:
            m.step()
        else:
            m.run(ns.ticks)
    return 0


if __name__ == "__main__":
    sys.exit(main())
