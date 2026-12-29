"""Launch BASIC on a private CF and export completed projects on GUI exit."""
import argparse
from contextlib import closing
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

from emulator.tools.make_cf_image import build, SECTOR, SPC, FAT_SIZE, ROOT_ENTRIES

BIN = ROOT / "software/bin"


def boot(folder, demo=False):
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        root = Path(temp)
        (root / "BIN").mkdir()
        for f in ("OS.BIN", "SHELL.BIN"):
            shutil.copyfile(BIN / f, root / f)
        shutil.copyfile(BIN / "BASIC.ZE", root / "BIN/BASIC.ZE")
        shutil.copyfile(BIN.parent / "src/app/basic/AVDEMO.BAS", root / "AVDEMO.BAS")
        shutil.copyfile(BIN.parent / "src/app/basic/ARRAY.BAS", root / "BIN/ARRAY.BAS")
        for path in folder.iterdir():
            name = path.name.upper()
            if (
                path.is_file()
                and re.fullmatch(r"[A-Z0-9_-]{1,8}\.BAS", name)
                and name != "AVDEMO.BAS"
            ):
                shutil.copyfile(path, root / name)
        cf = build(str(root), None)
    m = Machine(rom=(ROOT / "rom/bin/bootrom.bin").read_bytes(), cf_image=cf)
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    m.enable_flat_ram()
    serial.push_line("RUN /BIN/BASIC.ZE")
    m.run_ticks(20_000_000)
    if demo:
        serial.push_line("LOAD /AVDEMO.BAS")
        m.run_ticks(12_000_000)
    return m


def export(disk, folder):
    # Only new root-level BASIC files from the private FAT16 volume.
    root = (2 + 2 * FAT_SIZE) * SECTOR
    start = root + ROOT_ENTRIES * 32
    for i in range(root, start, 32):
        key = bytes(disk[i : i + 11])
        if not re.fullmatch(rb"[A-Z0-9_-]{1,8} *BAS", key) or disk[i + 11] & 24:
            continue
        cluster, size = struct.unpack_from("<HI", disk, i + 26)
        if size > 65535:
            continue
        data = bytearray()
        seen = set()
        while (
            len(data) < size
            and 2 <= cluster < FAT_SIZE * SECTOR // 2
            and cluster not in seen
        ):
            seen.add(cluster)
            offset = start + (cluster - 2) * SPC * SECTOR
            data.extend(disk[offset : offset + min(SPC * SECTOR, size - len(data))])
            cluster = struct.unpack_from("<H", disk, 2 * SECTOR + 2 * cluster)[0]
        name = key[:8].decode().rstrip() + ".BAS"
        if name == "AVDEMO.BAS" or len(data) != size:
            continue
        try:
            with (folder / name).open("xb") as f:
                f.write(data)
            print("Saved", folder / name)
        except FileExistsError:
            pass


if __name__ == "__main__":
    from emulator.ui.window import run_window

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--projects", type=Path, default=ROOT / "basic-projects")
    parser.add_argument(
        "--demo", action="store_true", help="Preload AVDEMO.BAS, type RUN to start"
    )
    parser.add_argument("--mute", action="store_true")
    args = parser.parse_args()
    with closing(boot(args.projects, args.demo)) as machine:
        try:
            run_window(machine, args.mute)
        finally:
            export(machine.cf._media, args.projects)
