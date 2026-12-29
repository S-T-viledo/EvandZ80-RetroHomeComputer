"""Build the simulator library with the LIBRARY variant of disk.inc."""
from collections import defaultdict
from pathlib import Path
import csv
import re
import subprocess

import make_cpm_cf as cf

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
SIZE = 8 << 20
BLOCK = 8192
OFF = 16384
DRIVES = "ABCDEFGHIJKL"
TITLES = ("SamaruX", "Games", "Manuals", "Languages I", "Languages II",
          "Utilities", "Word processing + business", "Systems I", "Systems II",
          "Systems III", "Systems IV", "Nevada EDIT manual")


def groups():
    folders = defaultdict(list)
    for root in ("software", "samarux"):
        for path in sorted((ROOT / root).rglob("*")):
            if any(s.lower() in ("_originals", ".git") for s in path.parts):
                continue
            if path.is_file():
                parent = path.parent.relative_to(ROOT).as_posix().removeprefix("software/")
                folders[parent].append(path)
    disks = {letter: [] for letter in DRIVES}
    for name, files in sorted(folders.items()):
        if name == "samarux":
            source = [p for p in files if p.suffix.lower() in (".c", ".h", ".bat", ".md")
                      or p.name.lower().startswith(("mk_", "."))]
            disks["A"].append(("samarux (source + build)", source))
            files = [p for p in files if p not in source]
        if name == "docs":
            big = [p for p in files if p.stat().st_size > SIZE // 2]
            disks["L"].append(("docs (Nevada EDIT)", big))
            files = [p for p in files if p not in big]
        category = name.split("/")[0]
        target = dict(samarux="A", games="B", docs="C", languages="DE",
                      utilities="F", wordproc="G", business="G", systems="HIJK")[category]
        if name.endswith("nemesis/manual"):
            target = "C"
        if name == "systems/cpm22":
            target = "A"
        if category == "systems" and target != "A":
            target = target[min(3, sum(len(disks[d]) for d in target) // 13)]
        elif target == "DE":
            target = "D" if len(disks["D"]) < 10 else "E"
        disks[target].append((name, files))
    for letter, first in {"A":"samarux", "B":"games/ladder", "C":"docs", "D":"languages",
                          "F":"utilities", "G":"wordproc/wordstar33"}.items():
        disks[letter].sort(key=lambda item: item[0] != first)
    return disks


def short_name(path, used):
    def clean(s):
        return re.sub(r"[^A-Z0-9_$#!%&'()+@^~-]", "_", s.upper())
    base = clean(path.stem) or "FILE"
    ext = clean(path.suffix[1:])[:3]
    name = base[:8]
    i = 0
    while (name, ext) in used:
        i += 1
        suffix = "~" + str(i)
        name = base[:8-len(suffix)] + suffix
    used.add((name, ext))
    return name, ext


def text(lines):
    return ("\r\n".join(lines) + "\r\n").encode("ascii") + b"\x1a"


def pack(image, letter, folders, manifest):
    if len(folders) > 16:
        raise ValueError(letter + " too many user areas")
    start = (DRIVES.index(letter) + 1) * SIZE + OFF
    image[start:start+2*BLOCK] = b"\xe5" * (2*BLOCK)
    index = text([letter + ":   USER n  then DIR"] +
                 [f"{n:2}  {name}" for n, (name, _) in enumerate(folders)])
    menu = text(["CP/M library   SX starts SamaruX on A: USER 0",
                 "Select drive (e.g. B:), USER 0, TYPE INDEX.TXT, then USER n and DIR."] +
                [f"{d}: {title}" for d, title in zip(DRIVES, TITLES)])
    slot, block = 0, 2
    for user, (_, paths) in enumerate(folders):
        used = set()
        entries = []
        if user == 0:
            entries.append(("INDEX", "TXT", index))
            if letter == "A":
                entries.append(("START", "TXT", menu))
            used.update((n, e) for n, e, _ in entries)
        for path in paths:
            name, ext = short_name(path, used)
            data = path.read_bytes()
            manifest.append((letter, user, (name+"."+ext).rstrip("."), len(data),
                             path.relative_to(ROOT).as_posix()))
            entries.append((name, ext, data))
        for name, ext, data in entries:
            for pos in range(0, max(1, len(data)), 65536):
                chunk = data[pos:pos+65536]
                count = (len(chunk)+BLOCK-1)//BLOCK
                if slot >= 512 or block+count > 1022:
                    raise ValueError(f"{letter}: full at {name}.{ext}, {slot=} {block=}")
                # EXM=3: store the LAST 16K logical extent and its record count.
                last = max(0, len(chunk)-1)
                ex = pos//16384 + last//16384
                ent = bytearray(32)
                ent[0] = user
                ent[1:12] = f"{name:8}{ext:3}".encode("ascii")
                ent[12], ent[14] = ex & 31, ex >> 5
                ent[15] = (last % 16384)//128 + 1 if chunk else 0
                for j in range(count):
                    ent[16+2*j:18+2*j] = (block+j).to_bytes(2, "little")
                loc = start + slot*32
                image[loc:loc+32] = ent
                loc = start + block*BLOCK
                image[loc:loc+len(chunk)] = chunk
                block += count
                slot += 1
    print(f"{letter}: {len(folders)} areas, {slot} entries, {block} blocks")


def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--prebuilt", action="store_true", help="Use bundled library BIOS")
    if not parser.parse_args().prebuilt:
        tools = BUILD / "asw/bin"
        subprocess.run([tools/"asl.exe", "-D", "LIBRARY=1", "-i", ROOT/"bios",
                        "-o", BUILD/"library.p", ROOT/"bios/cbios.asm"], check=True)
        subprocess.run([tools/"p2bin.exe", "-l", "$00", "-o", BUILD/"library.bin",
                        BUILD/"library.p"], check=True)
    parts = [(BUILD/(n+".bin")).read_bytes() for n in ("loader","library","bdos","ccp")]
    if len(parts[1]) > 0xF700 - 0xEE00:
        raise ValueError("BIOS overlaps allocation vectors")
    boot, _, _ = cf.build_cf_image(*parts)
    image = bytearray(SIZE*(len(DRIVES)+1))
    image[:len(boot)] = boot
    manifest = []
    for letter, folders in groups().items():
        pack(image, letter, folders, manifest)
    (BUILD/"library.img").write_bytes(image)
    with (BUILD/"library.csv").open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(("Drive","User","Name","Bytes","Source"))
        writer.writerows(manifest)
    print(len(manifest), "source files")


if __name__ == "__main__":
    main()
