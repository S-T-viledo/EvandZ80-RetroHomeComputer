"""Launch PULSE on a private CF and export completed projects on GUI exit."""
import argparse
from contextlib import closing, nullcontext
from pathlib import Path
import re
import shutil
import struct
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from emulator import Machine
from emulator.backends.serial_backend import ScriptedBackend
from emulator.devices.sd import open_card
from emulator.tools.make_cf_image import build, SECTOR, SPC, FAT_SIZE, ROOT_ENTRIES

BIN = ROOT / "software/bin"


def boot(folder, card=None):
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        root = Path(temp)
        (root / "BIN").mkdir()
        for f in ("OS.BIN", "SHELL.BIN"):
            shutil.copyfile(BIN / f, root / f)
        shutil.copyfile(BIN / "PULSE.ZE", root / "BIN/PULSE.ZE")
        for path in folder.glob("PULSE[0-9][0-9].PLS"):
            shutil.copyfile(path, root / path.name)
        cf = build(str(root), None)
    m = Machine(rom=(ROOT / "rom/bin/bootrom.bin").read_bytes(), cf_image=cf)
    if card is not None:
        m.gpu.mount_sd(card)
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    m.enable_flat_ram()
    serial.push_line("RUN /BIN/PULSE.ZE")
    # Allow Shell to consume RUN, then attach the GUI PS/2 before mouse_open.
    m.run_ticks(4_000_000)
    return m


def export(disk, folder):
    # The private make_cf_image volume has an MBR, BPB, two FATs and
    # 4096-byte clusters. A PLS v2 project spans three FAT entries.
    root = (2 + 2 * FAT_SIZE) * SECTOR
    start = root + ROOT_ENTRIES * 32
    for i in range(root, start, 32):
        key = bytes(disk[i:i+11])
        if not re.fullmatch(rb"PULSE[0-9]{2} PLS", key) or disk[i+11] & 24:
            continue
        cluster, size = struct.unpack_from("<HI", disk, i+26)
        if size not in (2080, 8224):
            continue
        data = bytearray()
        seen = set()
        while len(data) < size and 2 <= cluster < FAT_SIZE*SECTOR//2 and cluster not in seen:
            seen.add(cluster)
            offset = start + (cluster-2)*SPC*SECTOR
            data.extend(disk[offset:offset+min(SPC*SECTOR, size-len(data))])
            cluster = struct.unpack_from("<H", disk, 2*SECTOR + 2*cluster)[0]
        magic = b"PLS\x01" if size == 2080 else b"PLS\x02"
        if len(data) != size or data[:4] != magic:
            continue
        check = 0
        for value in data[:30]+data[32:]:
            check = ((check << 5) + (check >> 11) + value) & 65535
        if check != int.from_bytes(data[30:32], "little"):
            continue
        target = folder / (key[:7].decode() + ".PLS")
        if target.exists() and target.read_bytes() == data:
            continue
        with tempfile.NamedTemporaryFile(dir=folder, delete=False) as temp:
            temp.write(data)
        Path(temp.name).replace(target)
        print("Saved", target)


if __name__ == "__main__":
    from emulator.ui.window import run_window
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--projects", type=Path, default=ROOT/"pulse-projects")
    parser.add_argument("--sd", help="FAT32 image or flat 8.3 folder")
    parser.add_argument("--mute", action="store_true")
    args = parser.parse_args()
    disk = None
    try:
        with closing(open_card(args.sd)) if args.sd else nullcontext() as card:
            with closing(boot(args.projects, card)) as machine:
                disk = machine.cf._media
                run_window(machine, args.mute)
    finally:
        if disk is not None:
            export(disk, args.projects)
