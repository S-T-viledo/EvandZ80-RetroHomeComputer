"""Rebuild OS.BIN from software/src/kernel on-board (ASM.ZE + LINK.ZE) and
write the updated CF image back, verifying it still boots to SHELL READY.

The on-board assembler prints no 'ASM OK' marker and takes a long time, so we
detect success by the OUTPUT FILE existing with non-zero size (LSDIR), not by a
message.  Only overwrites software/cf_image.img after a successful re-boot.
"""
import sys, re
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend
ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"

def boot_ready(b, m, ticks=40):
    for i in range(ticks): m.run_ticks(1_000_000)
    return "SHELL READY" in b.text()

def fsize(b, name):
    # run LSDIR and find last 'NAME  size=XXXXXXXX'
    b.push_line("LSDIR"); bm = len(b.text()); 
    import time
    # LSDIR is quick
    return None

def main():
    rom = ROM.read_bytes(); cf = CF.read_bytes()
    m = Machine(rom=rom, cf_image=cf); b = ScriptedBackend(); m.set_serial_backend(b)
    print("boot...", flush=True)
    if not boot_ready(b, m):
        print("BOOT FAIL"); return 1
    print("shell ready", flush=True)
    b.push_line("CD /SRC/KERNEL"); m.run_ticks(3_000_000)
    b.push_line("DEL OS.RAW"); m.run_ticks(1_500_000)
    b.push_line("DEL OS.NEW"); m.run_ticks(1_500_000)

    print("assemble KERNEL.ASM (long)...", flush=True)
    b.push_line("RUN /BIN/ASM.ZE KERNEL.ASM OS.RAW")
    for i in range(90): m.run_ticks(10_000_000)   # up to 900M ticks
    mm = len(b.text()); b.push_line("LSDIR"); m.run_ticks(4_000_000)
    listing = b.text()[mm:]
    sz = re.search(r"OS\.RAW\s+size=([0-9A-Fa-f]{8})", listing)
    print("OS.RAW:", sz.group(1) if sz else "MISSING", flush=True)
    if not sz or int(sz.group(1), 16) == 0:
        print("ASSEMBLE FAILED"); print(listing[-500:]); return 1

    print("link OS.LST ...", flush=True)
    b.push_line("RUN /BIN/LINK.ZE OS.LST OS.NEW")
    for i in range(60): m.run_ticks(10_000_000)   # up to 600M ticks
    mm = len(b.text()); b.push_line("LSDIR"); m.run_ticks(4_000_000)
    listing = b.text()[mm:]
    sz = re.search(r"OS\.NEW\s+size=([0-9A-Fa-f]{8})", listing)
    print("OS.NEW:", sz.group(1) if sz else "MISSING", flush=True)
    if not sz or int(sz.group(1), 16) == 0:
        print("LINK FAILED"); print(listing[-500:]); return 1

    print("replace /OS.BIN ...", flush=True)
    b.push_line("DEL /OS.BIN"); m.run_ticks(2_000_000)
    b.push_line("COPY OS.NEW /OS.BIN"); m.run_ticks(8_000_000)

    print("reset + verify boot ...", flush=True)
    b.push_line("RESET"); m.run_ticks(5_000_000)
    ok = False
    for i in range(40):
        m.run_ticks(1_000_000)
        if "SHELL READY" in b.text().split("RESET")[-1]:
            ok = True; break
    print("boot after reset:", ok, flush=True)
    if not ok:
        print("NEW OS DID NOT BOOT — cf_image.img left unchanged"); return 1

    CF.write_bytes(bytes(m.cf._media))
    print("OK: wrote rebuilt", CF, flush=True)
    m.close(); return 0

if __name__ == "__main__":
    sys.exit(main())
