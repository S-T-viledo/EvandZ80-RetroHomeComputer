"""Run the on-target C80 and assembler in a disposable FAT16 volume."""
from run_voxel import ROOT, Machine, ScriptedBackend, build
from pathlib import Path
from emulator.devices.ps2 import PS2
import shutil, tempfile, sys

sw = ROOT / "software"
with tempfile.TemporaryDirectory(dir=sw) as tmp:
    base = Path(tmp)
    for name in ("OS.BIN", "SHELL.BIN"):
        shutil.copy(sw / "bin" / name, base / name)
    for name in ["lib80", "sh", "bin", "src/app/basic", "src/common", "src/app/demo"]:
        shutil.copytree(sw / name, base / name)
    (base / "lib80/obj").mkdir(exist_ok=True)
    cf = build(str(base), None)
m = Machine(rom=(ROOT / "rom/bin/bootrom.bin").read_bytes(), cf_image=cf)
ps = PS2(m)
b = ScriptedBackend()
m.set_serial_backend(b)
m.run_ticks(14000000)
m.enable_flat_ram()
commands = [
    "CD /LIB80/OBJ",
    "RUN /BIN/ASM.ZE /LIB80/ASM/DEVICE.ASM DEVICE.OBJ -o",
    "RUN /BIN/ASM.ZE /LIB80/ASM/GFXPLUS.ASM GFXPLUS.OBJ -o",
    "RUN /BIN/ASM.ZE /LIB80/ASM/START.ASM START.OBJ -o",
    "RUN /BIN/ASM.ZE /LIB80/ASM/GPU.ASM GPUDRV.OBJ -o",
    "RUN /BIN/C80X.ZE /SRC/APP/DEMO/DEVTEST.C DEVTEST.TOK",
    "RUN /BIN/C80.ZE DEVTEST.TOK DEVTEST.ASM",
    "RUN /BIN/ASM.ZE DEVTEST.ASM DEVTEST.OBJ -o",
    "RUN /BIN/C80X.ZE /SRC/APP/DEMO/AVTEST.C AVTEST.TOK",
    "RUN /BIN/C80.ZE AVTEST.TOK AVTEST.ASM",
    "RUN /BIN/ASM.ZE AVTEST.ASM AVTEST.OBJ -o",
    "RUN /BIN/C80X.ZE /LIB80/SRC/GPU.C GPU.TOK",
    "RUN /BIN/C80.ZE GPU.TOK GPU.ASM",
    "RUN /BIN/ASM.ZE GPU.ASM GPU.OBJ -o",
    "RUN /BIN/LINK.ZE /SRC/APP/DEMO/AVTEST.LST AVTEST.ZE",
    "RUN AVTEST.ZE",
    "CD /SRC/APP/BASIC",
    "RUN /BIN/ASM.ZE BASIC.ASM BASIC1.RAW",
    "RUN /BIN/LINK.ZE BASIC.LST TEST.ZE",
    "RUN TEST.ZE",
]
g = m.gpu
seen = False
for command in sys.argv[1:] or commands:
    start = len(b.text())
    print(command, flush=True)
    b.push_line(command)
    for j in range(2400):
        m.run_ticks(200000 if command == "RUN AVTEST.ZE" else 1000000)
        if command == "RUN AVTEST.ZE" and g.psg.gain[4]:
            assert g.mode_active and not g.fifo_error
            assert g.psg.period[4] == 254 and g.psg.shape[4] == 16
            assert (g.curs_x, g.curs_y) == (300, 240)
            assert g.display_frame()[40 * 640 + 40] == 28
            assert g.display_frame()[250 * 640 + 330] == 248
            seen = True
        msg = b.text()[start:]
        if j > 1 and msg.rstrip().endswith(">"):
            break
    print(j, msg[-520:], flush=True)
    assert "error" not in msg.lower(), msg
    if command == "RUN AVTEST.ZE":
        assert seen and not any(g.psg.gain) and not g.mode_active
    if command == "RUN TEST.ZE":
        assert "TINY BASIC" in msg
        b.push_line("PRINT 6*7")
        m.run_ticks(2000000)
        assert "42" in b.text()[-100:]
        for cmd in ["DIM A(10,20)", "A(10,20)=70000*30000", "PRINT A(10,20)", "PRINT 1.5*2.25"]:
            b.push_line(cmd)
            m.run_ticks(2000000)
        assert "2100000000" in b.text()[-200:] and "3.375" in b.text()[-200:], b.text()[-300:]
    if j == 2399:
        raise RuntimeError("no prompt")
m.close()
