#!/usr/bin/env python3
"""make_cpm_cf.py -- build the CP/M boot CF image for the 8-bits Z80 host.

Packages the OS.BIN bootstrap loader (Z8AP/Z8OS header) and assembles the whole
boot CF image the frozen boot ROM expects:

    LBA 0            MBR (one FAT16 partition, LBA 1..16383)
    LBA 1   - 16383  FAT16 partition (8 MiB); OS.BIN lives at its root
    LBA 16384 - 24575  raw CP/M volume (4 MiB), built by make_cpm_volume.py
    LBA 24576+       unused

The frozen boot ROM (rom/src/boot.asm) validates the MBR/BPB, finds OS.BIN in
the FAT16 root, loads its payload to D000h, checks the CRC-16/CCITT-FALSE, then
a trampoline disables the ROM and jumps to D000h + entry_offset (= D000h, since
the loader's entry is its first byte).  OS.BIN then reads the CP/M volume system
tracks by raw LBA and brings up BIOS/BDOS/CCP.

Z8AP/Z8OS header (16 bytes, little-endian; see FORMATS.INC / build_kernel_host.py):
    <4sBB5H  magic, version=1, hdrlen=16, flags=0, payload_size, bss=0,
             entry_offset=0, crc16>   with crc16 = CRC-16/CCITT-FALSE(payload)

Usage:
    python make_cpm_cf.py --loader ..\\build\\loader.bin --bios ..\\build\\cbios.bin \
        --bdos ..\\build\\bdos.bin --ccp ..\\build\\ccp.bin -o ..\\build\\cpm_cf.img
"""
import argparse
import binascii
import struct

import make_cpm_volume as vol

# --- CF image geometry (must match CPMCONF.INC) ---
SECTOR = 512
FAT_START_LBA = 1            # first LBA of the FAT16 partition
CPM_VOL_LBA = vol.CONF["CPM_VOL_LBA"]
FAT_SECTORS = CPM_VOL_LBA - FAT_START_LBA
CPM_VOL_SECTORS = vol.VOL_SECTORS
TOTAL_SECTORS = CPM_VOL_LBA + CPM_VOL_SECTORS   # 24576 -> 12 MiB image

# --- FAT16 partition geometry (chosen so the ROM's BPB checks pass) ---
RESERVED_SECTORS = 1         # boot sector
NUM_FATS = 2
ROOT_ENTRIES = 32            # root directory = 2 sectors
FAT_SECTORS_16 = 32          # 32*512 = 16 KiB FAT -> 8192 clusters
SECTORS_PER_CLUSTER = 4      # 2 KiB clusters
ROOT_SECTORS = (ROOT_ENTRIES * 32 + SECTOR - 1) // SECTOR
DATA_SECTORS = FAT_SECTORS - RESERVED_SECTORS - NUM_FATS * FAT_SECTORS_16 - ROOT_SECTORS
CLUSTERS = DATA_SECTORS // SECTORS_PER_CLUSTER
PART_SECTORS = RESERVED_SECTORS + NUM_FATS * FAT_SECTORS_16 + ROOT_SECTORS + DATA_SECTORS
ROOT_DIR_LBA = FAT_START_LBA + RESERVED_SECTORS + NUM_FATS * FAT_SECTORS_16
DATA_LBA = ROOT_DIR_LBA + ROOT_SECTORS

OS_NAME = "OS.BIN"
OS_CLUSTER = 2               # first data cluster (cluster 1 is reserved)


def z8os_header(payload, entry_offset=0, bss=0):
    """Build the 16-byte Z8OS header for a payload (CRC-16/CCITT-FALSE)."""
    crc = binascii.crc_hqx(payload, 0xFFFF)
    return struct.pack("<4sBB5H", b"Z8OS", 1, 16, 0,
                       len(payload), bss, entry_offset, crc)


def _bpb():
    """FAT16 BIOS parameter block (boot sector bytes 11..61)."""
    b = bytearray(512)
    b[11:13] = struct.pack("<H", SECTOR)                 # bytes per sector
    b[13] = SECTORS_PER_CLUSTER                          # sectors per cluster
    b[14:16] = struct.pack("<H", RESERVED_SECTORS)       # reserved sectors
    b[16] = NUM_FATS                                     # number of FATs
    b[17:19] = struct.pack("<H", ROOT_ENTRIES)           # root entries
    b[19:21] = struct.pack("<H", PART_SECTORS)           # total sectors16
    b[21] = 0xF8                                         # media descriptor
    b[22:24] = struct.pack("<H", FAT_SECTORS_16)         # sectors per FAT16
    b[24:26] = struct.pack("<H", 63)                     # sectors per track
    b[26:28] = struct.pack("<H", 16)                     # number of heads
    b[36] = 0x80                                         # drive number (HD)
    b[38] = 0x29                                         # extended boot signature
    b[39:43] = struct.pack("<I", 0x12345678)             # volume ID
    b[43:54] = b"NO NAME    "                            # volume label
    b[54:62] = b"FAT16   "                               # file system type
    b[510:512] = b"\x55\xAA"
    return bytes(b)


def _mbr():
    """MBR with one FAT16 partition (LBA 1..16383), boot flag 0x80, type 0x06."""
    m = bytearray(512)
    e = 0x1BE
    m[e + 0] = 0x80                       # bootable
    m[e + 1:4] = b"\x01\x01\x00"          # start CHS (LBA-CHS ignored)
    m[e + 4] = 0x06                       # FAT16
    m[e + 5:8] = b"\xFE\xFF\xFF"          # end CHS
    m[e + 8:12] = struct.pack("<I", FAT_START_LBA)
    m[e + 12:16] = struct.pack("<I", FAT_SECTORS)
    m[510:512] = b"\x55\xAA"
    return bytes(m)


def _fat16_image(osbin):
    """Build the 8 MiB FAT16 partition image containing OS.BIN at its root."""
    img = bytearray(FAT_SECTORS * SECTOR)

    img[0:512] = _bpb()                                   # boot sector

    # FATs: media descriptor + reserved cluster chain for OS.BIN
    fat = bytearray(FAT_SECTORS_16 * SECTOR)
    struct.pack_into("<H", fat, 0, 0xFFF8)                # FAT[0] media/reserved
    struct.pack_into("<H", fat, 2, 0xFFFF)                # FAT[1] reserved (end)
    struct.pack_into("<H", fat, OS_CLUSTER * 2, 0xFFFF)   # FAT[2] end-of-chain
    for i in range(NUM_FATS):
        off = (RESERVED_SECTORS + i * FAT_SECTORS_16) * SECTOR
        img[off:off + len(fat)] = fat

    # root directory: one 32-byte entry for OS.BIN, then 0x00 padding
    root = bytearray(ROOT_SECTORS * SECTOR)
    ent = bytearray(32)
    ent[0:11] = b"OS      BIN"                           # 8.3: "OS" + 6 spaces + "BIN"
    ent[11] = 0x20                                        # attribute: ARCHIVE
    ent[26:28] = struct.pack("<H", OS_CLUSTER)            # first cluster
    ent[28:32] = struct.pack("<I", len(osbin))            # file size
    root[0:32] = ent
    off = (ROOT_DIR_LBA - FAT_START_LBA) * SECTOR
    img[off:off + len(root)] = root

    # OS.BIN data in cluster 2
    data_off = (DATA_LBA - FAT_START_LBA) * SECTOR
    img[data_off:data_off + len(osbin)] = osbin
    return bytes(img)


def build_cf_image(loader, bios, bdos, ccp, files=None):
    """Assemble the full boot CF image (MBR + FAT16/OS.BIN + CP/M volume)."""
    osbin = z8os_header(loader) + loader
    fat16 = _fat16_image(osbin)
    cpm, placed = vol.build_volume(bios, bdos, ccp, files)

    image = bytearray(TOTAL_SECTORS * SECTOR)
    # Fixed-length slice assignment: replacing a slice whose length differs from
    # the value would RESIZE the bytearray, so keep every slice exactly SECTOR
    # bytes wide and let the (SECTOR-sized) values fill it.
    image[0:SECTOR] = _mbr()[:SECTOR]                     # LBA 0
    image[FAT_START_LBA * SECTOR:
           FAT_START_LBA * SECTOR + SECTOR] = fat16[:SECTOR]   # boot sector
    # FAT16 region: copy in SECTOR-sized chunks to avoid bytearray resize.
    base = FAT_START_LBA * SECTOR
    for off in range(0, len(fat16), SECTOR):
        image[base + off:base + off + SECTOR] = fat16[off:off + SECTOR]
    image[CPM_VOL_LBA * SECTOR:
           CPM_VOL_LBA * SECTOR + SECTOR] = cpm[:SECTOR]  # first CP/M sector
    base = CPM_VOL_LBA * SECTOR
    for off in range(0, len(cpm), SECTOR):
        image[base + off:base + off + SECTOR] = cpm[off:off + SECTOR]
    return bytes(image), len(osbin), placed


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--loader", required=True, help="OS.BIN payload (loader.bin)")
    ap.add_argument("--bios", required=True)
    ap.add_argument("--bdos", required=True)
    ap.add_argument("--ccp", required=True)
    ap.add_argument("-o", "--out", required=True)
    ap.add_argument("--put", action="append", default=[], metavar="NAME.EXT=FILE",
                    help="place FILE on the CP/M volume as NAME.EXT (repeatable)")
    a = ap.parse_args()

    loader = open(a.loader, "rb").read()
    bios = open(a.bios, "rb").read()
    bdos = open(a.bdos, "rb").read()
    ccp = open(a.ccp, "rb").read()

    files = []
    for spec in a.put:
        if "=" not in spec:
            raise SystemExit("--put expects NAME.EXT=FILE, got %r" % spec)
        fname, fpath = spec.split("=", 1)
        if "." in fname:
            name, ext = fname.rsplit(".", 1)
        else:
            name, ext = fname, ""
        files.append((name, ext, open(fpath, "rb").read()))

    if len(loader) > 0xFD00 - 0xD000:
        raise SystemExit("loader %d bytes exceeds the D000h..FD00h load range"
                         % len(loader))

    image, osbin_size, placed = build_cf_image(loader, bios, bdos, ccp, files)
    with open(a.out, "wb") as f:
        f.write(image)

    print("Wrote %s (%d bytes = %d CF sectors)" % (a.out, len(image), TOTAL_SECTORS))
    for name, ext, slot, blocks, rc in placed:
        print("  volume file %s.%s: slot %d blocks %s RC %d" % (name, ext, slot, blocks, rc))
    print("  OS.BIN: %d bytes (16 B Z8OS header + %d B loader), entry D000h"
          % (osbin_size, len(loader)))
    print("  LBA 0 MBR | LBA 1-%d FAT16 (OS.BIN @ root) | LBA %d-%d CP/M volume"
          % (CPM_VOL_LBA - 1, CPM_VOL_LBA,
             CPM_VOL_LBA + CPM_VOL_SECTORS - 1))


if __name__ == "__main__":
    main()
