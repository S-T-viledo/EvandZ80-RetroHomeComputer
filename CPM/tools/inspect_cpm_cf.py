#!/usr/bin/env python3
r"""inspect_cpm_cf.py -- read back a packed CP/M volume from a boot CF image.

The boot images (build/port_test.img, build/cpm_cf.img) are laid out as:

    LBA 0            MBR (one FAT16 partition, LBA 1..16383)
    LBA 1   - 16383  FAT16 partition (8 MiB); OS.BIN at its root
    LBA 16384 - ...  raw CP/M volume (4 MiB by default, see CPMCONF.INC)

This tool parses the CP/M volume and reports the system tracks (BIOS/BDOS/CCP),
every directory entry (name, extent, record count, block map) and the free
allocation blocks, so a packed image can be verified without booting it.

Usage:
    python inspect_cpm_cf.py ..\build\port_test.img
    python inspect_cpm_cf.py ..\build\port_test.img --max-entries 40
"""
import argparse
import sys

from cpm_conf import CONF

SECTOR     = CONF["CF_SECTOR_SIZE"]        # 512
CPM_SECTOR = 128
SPT        = CONF["DSK_SPT"]               # 32
BSH        = CONF["DSK_BSH"]               # 4
OFF        = CONF["DSK_OFF"]               # 3
DRM        = CONF["DSK_DRM"]               # 127
DSM        = CONF["DSK_DSM"]               # 1017
VOL_LBA    = CONF["CPM_VOL_LBA"]           # 16384
VOL_SECT   = CONF["CPM_VOL_SECTORS"]       # 4096

BLOCK       = CPM_SECTOR << BSH            # 2048
DIR_OFF     = OFF * SPT * CPM_SECTOR       # 12288
DIR_BYTES   = (DRM + 1) * 32
RESERVED    = DIR_BYTES // BLOCK           # 2
TOTAL_BLOCK = DSM + 1


def main():
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("image")
    ap.add_argument("--max-entries", type=int, default=0,
                    help="print at most N directory entries (0 = all)")
    a = ap.parse_args()

    with open(a.image, "rb") as f:
        img = f.read()

    print("image      : %s  (%d bytes, %d CF sectors)"
          % (a.image, len(img), len(img) // SECTOR))

    # --- MBR ---
    mbr = img[0:SECTOR]
    e = 0x1BE
    print("\n== MBR ==")
    print("  signature      : %s" % mbr[510:512].hex(" "))
    print("  part0 type     : 0x%02X  start LBA %d  sectors %d"
          % (mbr[e + 4],
             int.from_bytes(mbr[e + 8:e + 12], "little"),
             int.from_bytes(mbr[e + 12:e + 16], "little")))

    # --- FAT16 boot sector ---
    bpb = img[SECTOR:2 * SECTOR]
    print("\n== FAT16 partition boot sector (LBA 1) ==")
    print("  bytes/sector   : %d" % int.from_bytes(bpb[11:13], "little"))
    print("  sectors/cluster: %d" % bpb[13])
    print("  total sectors16: %d" % int.from_bytes(bpb[19:21], "little"))
    print("  fs type        : %r" % bpb[54:62].decode("latin-1"))

    # --- CP/M volume ---
    base = VOL_LBA * SECTOR
    if base + VOL_SECT * SECTOR > len(img):
        raise SystemExit("image too small for the CP/M volume at LBA %d" % VOL_LBA)
    vol = img[base:base + VOL_SECT * SECTOR]

    print("\n== CP/M volume (LBA %d, %d bytes) ==" % (VOL_LBA, len(vol)))
    print("  geometry       : SPT=%d BSH=%d OFF=%d DRM=%d DSM=%d"
          % (SPT, BSH, OFF, DRM, DSM))
    print("  block size     : %d bytes, %d blocks total, %d reserved"
          % (BLOCK, TOTAL_BLOCK, RESERVED))

    # --- system tracks ---
    print("\n  system area (tracks 0..%d):" % (OFF - 1))
    bios_n = CONF["SYS_BIOS_COUNT"] * SECTOR
    bdos_n = CONF["SYS_BDOS_COUNT"] * SECTOR
    ccp_n  = CONF["SYS_CCP_COUNT"] * SECTOR
    for label, off, size in (("BIOS", 0, bios_n),
                             ("BDOS", bios_n, bdos_n),
                             ("CCP", bios_n + bdos_n, ccp_n)):
        chunk = vol[off:off + size]
        nonzero = sum(1 for b in chunk if b)
        print("    %-4s @ vol+%d  %d B  (%d non-zero bytes)"
              % (label, off, size, nonzero))

    # --- directory ---
    print("\n== directory (%d entries @ vol+%d) ==" % (DRM + 1, DIR_OFF))
    used = set()
    shown = 0
    for slot in range(DRM + 1):
        ent = vol[DIR_OFF + slot * 32: DIR_OFF + slot * 32 + 32]
        if ent[0] == 0xE5:
            continue
        name = ent[1:9].decode("latin-1").rstrip()
        ext  = ent[9:12].decode("latin-1").rstrip()
        extent = (ent[12] & 0x1F) | (((ent[14] >> 5) & 0x07) << 5)
        rc   = ent[15]
        blocks = [int.from_bytes(ent[16 + i * 2:18 + i * 2], "little")
                  for i in range(8)]
        blocks = [b for b in blocks if b]
        used.update(blocks)
        if a.max_entries == 0 or shown < a.max_entries:
            print("  [%3d] %-8s %-3s EX=%2d RC=%3d blocks=%s"
                  % (slot, name, ext, extent, rc, blocks))
        shown += 1
    print("  ... %d populated entries, %d empty" % (shown, DRM + 1 - shown))

    # --- allocation ---
    free = [b for b in range(RESERVED, TOTAL_BLOCK) if b not in used]
    print("\n== allocation ==")
    print("  blocks used    : %d" % len(used))
    print("  blocks free    : %d" % len(free))
    print("  utilisation    : %.1f%% of %d data blocks"
          % (100.0 * len(used) / (TOTAL_BLOCK - RESERVED), TOTAL_BLOCK - RESERVED))
    return 0


if __name__ == "__main__":
    sys.exit(main())
