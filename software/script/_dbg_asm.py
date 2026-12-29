import sys
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend
ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"
m = Machine(rom=ROM.read_bytes(), cf_image=CF.read_bytes()); b = ScriptedBackend(); m.set_serial_backend(b)
for i in range(40): m.run_ticks(1_000_000)
print("shell?", "SHELL READY" in b.text())
print("=== /BIN listing (grep ASM) ===")
b.push_line("LSDIR /BIN"); m.run_ticks(4_000_000)
t=b.text(); 
for ln in t.split("\n"):
    if "ASM" in ln or "LINK" in ln: print("  ",ln.strip())
print("=== try assemble a tiny app: HELLO.ASM ===")
b.push_line("CD /SRC/APPS"); m.run_ticks(2_000_000)
b.push_line("LSDIR"); m.run_ticks(3_000_000)
t=b.text()
print("has HELLO.ASM:", "HELLO.ASM" in t)
mark=len(b.text())
b.push_line("RUN /BIN/ASM.ZE HELLO.ASM T.ASM.RAW"); 
for i in range(60): m.run_ticks(1_000_000)
print("--- new output after ASM HELLO ---")
print(b.text()[mark:][-600:].replace("\r",""))
m.close()
