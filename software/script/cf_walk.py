"""Walk the FAT16 CF image and list a directory tree (host-side, read-only).

Usage:
    python software/script/cf_walk.py [path]
"""
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
IMG = REPO / "software/cf_image.img"


def load(img):
    data = bytearray(Path(img).read_bytes())
    pt = data[0x1BE:0x1BE + 16]
    start = struct.unpack("<I", pt[8:12])[0]
    vbr = data[start * 512:(start + 1) * 512]
    spc = vbr[13]
    res = struct.unpack("<H", vbr[14:16])[0]
    fats = vbr[16]
    roote = struct.unpack("<H", vbr[17:19])[0]
    spf = struct.unpack("<H", vbr[22:24])[0]
    first_fat = start + res
    root_lba = start + res + fats * spf
    data_lba = root_lba + (roote * 32 + 511) // 512
    fat = data[first_fat * 512:(first_fat + spf) * 512]
    return data, fat, root_lba, data_lba, spc


def read_cluster(data, data_lba, spc, clu):
    lba = data_lba + (clu - 2) * spc
    out = bytearray()
    for i in range(spc):
        out += data[(lba + i) * 512:(lba + i + 1) * 512]
    return bytes(out)


def next_cluster(fat, clu):
    v = struct.unpack("<H", fat[clu * 2:clu * 2 + 2])[0]
    return v


def read_file(data, fat, data_lba, spc, clu, size):
    out = bytearray()
    c = clu
    while c < 0xFFF0 and len(out) < size:
        out += read_cluster(data, data_lba, spc, c)
        c = next_cluster(fat, c)
    return bytes(out[:size])


def list_dir(data, fat, data_lba, spc, entries):
    for i in range(0, len(entries), 32):
        e = entries[i:i + 32]
        if not e or e[0] == 0:
            continue
        name = e[0:8].rstrip().decode("latin1")
        ext = e[8:11].rstrip().decode("latin1")
        attr = e[11]
        clu = struct.unpack("<H", e[26:28])[0]
        size = struct.unpack("<I", e[28:32])[0]
        yield name, ext, attr, clu, size


def walk(data, fat, data_lba, spc, clu, prefix, depth=0):
    if depth > 8:
        return
    entries = read_cluster(data, data_lba, spc, clu)
    # A directory spans a chain; gather all clusters.
    full = bytearray()
    c = clu
    while c < 0xFFF0:
        full += read_cluster(data, data_lba, spc, c)
        c = next_cluster(fat, c)
    for name, ext, attr, c2, size in list_dir(data, fat, data_lba, spc, bytes(full)):
        label = f"{name}.{ext}" if ext else name
        if attr & 0x0F == 0x0F:
            continue
        if attr & 0x10:
            print(f"{prefix}{label}/")
            walk(data, fat, data_lba, spc, c2, prefix + "  ", depth + 1)
        else:
            print(f"{prefix}{label:16s} {size}")


def main():
    data, fat, root_lba, data_lba, spc = load(IMG)
    root = data[root_lba * 512:(root_lba + 1) * 512]
    print("ROOT:")
    for name, ext, attr, clu, size in list_dir(data, fat, data_lba, spc, root):
        label = f"{name}.{ext}" if ext else name
        if attr & 0x0F == 0x0F:
            continue
        if attr & 0x10:
            print(f"  {label}/")
            walk(data, fat, data_lba, spc, clu, "    ")
        else:
            print(f"  {label:16s} {size}")


if __name__ == "__main__":
    main()
