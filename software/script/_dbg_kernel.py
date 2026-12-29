import sys
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend
ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"
rom = ROM.read_bytes(); cf = CF.read_bytes()
m = Machine(rom=rom, cf_image=cf); b = ScriptedBackend(); m.set_serial_backend(b)
for i in range(40): m.run_ticks(1_000_000)
print("shell?", "SHELL READY" in b.text())
b.push_line("CD /SRC/KERNEL"); m.run_ticks(3_000_000)
b.push_line("LSDIR"); m.run_ticks(3_000_000)
print("=== LSDIR /SRC/KERNEL tail ===")
print(b.text()[-800:].replace("\r",""))
b.push_line("RUN /BIN/ASM.ZE KERNEL.ASM OS.RAW")
for i in range(120): m.run_ticks(1_000_000)
print("=== after ASM full tail ===")
print(b.text()[-1500:].replace("\r",""))
b.push_line("LSDIR"); m.run_ticks(3_000_000)
print("=== LSDIR after ASM ===")
print(b.text()[-800:].replace("\r",""))
m.close()
