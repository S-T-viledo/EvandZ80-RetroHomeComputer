"""Run the full OS boot and save serial output to a file."""
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from emulator.core.machine import Machine
from emulator.backends.serial_backend import FileBackend

rom = open("z80-os/rom/bin/z80_os_boot_rom_v2.bin", "rb").read()
cf = open("z80-os/CFCONTENT/cf_image.img", "rb").read()

m = Machine(rom=rom, cf_image=cf)
m.set_serial_backend(FileBackend(out_path="tmp_os_boot_full.txt"))

ticks = int(sys.argv[1]) if len(sys.argv) > 1 else 100_000_000
m.run_ticks(ticks)
m.close()

print("Done. Output saved to tmp_os_boot_full.txt")
print(open("tmp_os_boot_full.txt").read())