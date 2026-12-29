import sys, re
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits"); sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend
ROM=REPO/"z80-os/rom/bin/z80_os_boot_rom_v2.bin"; CF=REPO/"software/cf_image.img"
m=Machine(rom=ROM.read_bytes(), cf_image=CF.read_bytes()); b=ScriptedBackend(); m.set_serial_backend(b)
m.run_ticks(14_000_000); b.push_line("RUN /BIN/EDITCJK.ZE"); m.run_ticks(80_000_000)
for ch in b".,?!":   # Chinese mode punctuation
    b.push(bytes([ch])); m.run_ticks(3_000_000)
b.push(b"\x1b"); m.run_ticks(30_000_000)
t=b.text(); m.close()
print("dump:", re.findall(r"B:([0-9A-Fa-f]+)", t))
