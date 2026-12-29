#!/usr/bin/env python3
"""make_cpm_volume.py -- build a CP/M 2.2 volume image for the 8-bits Z80 host.

The volume is a raw 4 MiB region (the CP/M "A:" drive) that the OS.BIN loader
reads by LBA and the CBIOS disk driver uses for files.  Layout (matches
CPMCONF.INC: SPT=32, BSH=4 -> 2 KiB blocks, DRM=511, OFF=3):

    CP/M track 0..2   reserved / system tracks (OFF=3).  The loader reads the
                      BIOS/BDOS/CCP images from here at fixed offsets:
                          +0     BIOS  (cbios.bin, 7 CF sectors)
                          +3584  BDOS  (bdos.bin,  7 CF sectors)
                          +7168  CCP   (ccp.bin,   4 CF sectors)
    CP/M track 3..6   directory: 512 entries (DRM=511) = 16 KiB = 8 blocks
    block 8 / track 7 onward   file data

Volume geometry: 1024 tracks x 32 sectors x 128 B = 4 MiB = 8192 CF sectors.
CP/M sector L (0-based) lives at volume byte offset L*128 = CF sector L//4.

Usage:
    python make_cpm_volume.py --bios ..\\build\\cbios.bin --bdos ..\\build\\bdos.bin \
        --ccp ..\\build\\ccp.bin -o ..\\build\\cpm_volume.img
"""
import argparse
from cpm_conf import CONF, volume_bytes

SECTOR = CONF["CF_SECTOR_SIZE"]
CPM_SECTOR = 128
SPT = CONF["DSK_SPT"]
OFF = CONF["DSK_OFF"]
DRM = CONF["DSK_DRM"]
DSM = CONF["DSK_DSM"]
VOL_SECTORS = CONF["CPM_VOL_SECTORS"]
VOL_BYTES = volume_bytes()

# System-area offsets within the volume (CF-sector aligned), shared with the
# loader (CPM/boot/loader.asm).  Each image is padded to a whole CF sector.
SYS_BIOS_OFF = 0
BIOS_SECTORS = CONF["SYS_BIOS_COUNT"]
BDOS_SECTORS = CONF["SYS_BDOS_COUNT"]
CCP_SECTORS = CONF["SYS_CCP_COUNT"]
SYS_BDOS_OFF = BIOS_SECTORS * SECTOR
SYS_CCP_OFF = SYS_BDOS_OFF + BDOS_SECTORS * SECTOR
assert SYS_CCP_OFF + CCP_SECTORS * SECTOR <= OFF * SPT * CPM_SECTOR

DIR_OFF = OFF * SPT * CPM_SECTOR        # 3*32*128 = 12288
DIR_BYTES = (DRM + 1) * 32              # 128 entries * 32 B = 4096
DATA_BLOCK_SIZE = CPM_SECTOR << CONF["DSK_BSH"]
RESERVED_BLOCKS = DIR_BYTES // DATA_BLOCK_SIZE
assert DIR_OFF + (DSM + 1) * DATA_BLOCK_SIZE == VOL_BYTES


def build_volume(bios, bdos, ccp, files=None):
    if len(bios) > BIOS_SECTORS * SECTOR:
        raise SystemExit("BIOS %d bytes exceeds %d CF sectors" % (len(bios), BIOS_SECTORS))
    if len(bdos) > BDOS_SECTORS * SECTOR:
        raise SystemExit("BDOS %d bytes exceeds %d CF sectors" % (len(bdos), BDOS_SECTORS))
    if len(ccp) > CCP_SECTORS * SECTOR:
        raise SystemExit("CCP %d bytes exceeds %d CF sectors" % (len(ccp), CCP_SECTORS))

    vol = bytearray(VOL_BYTES)

    # --- system area: BIOS / BDOS / CCP images (loader reads these) ---
    vol[SYS_BIOS_OFF:SYS_BIOS_OFF + len(bios)] = bios
    vol[SYS_BDOS_OFF:SYS_BDOS_OFF + len(bdos)] = bdos
    vol[SYS_CCP_OFF:SYS_CCP_OFF + len(ccp)] = ccp

    # --- directory: all entries empty (0xE5) ---
    vol[DIR_OFF:DIR_OFF + DIR_BYTES] = b"\xE5" * DIR_BYTES

    # BDOS rebuilds its RAM allocation vector from the directory at login.
    # Block zero starts after OFF tracks. Each EXM=0 extent has eight words.
    placed = []
    slot = 0
    next_block = RESERVED_BLOCKS
    extent_size = 8 * DATA_BLOCK_SIZE
    for name, ext, data in files or []:
        for extent, start in enumerate(range(0, max(1, len(data)), extent_size)):
            chunk = data[start:start + extent_size]
            count = (len(chunk) + DATA_BLOCK_SIZE - 1) // DATA_BLOCK_SIZE
            if slot > DRM or next_block + count > DSM + 1:
                raise SystemExit("directory or volume full: %s.%s" % (name, ext))
            blocks = list(range(next_block, next_block + count))
            pos = DIR_OFF + next_block * DATA_BLOCK_SIZE
            vol[pos:pos + len(chunk)] = chunk
            ent = bytearray(32)
            ent[1:9] = name.upper().encode("ascii")[:8].ljust(8)
            ent[9:12] = ext.upper().encode("ascii")[:3].ljust(3)
            ent[12], ent[14] = extent & 31, extent >> 5
            ent[15] = (len(chunk) + CPM_SECTOR - 1) // CPM_SECTOR
            for i, block in enumerate(blocks):
                ent[16 + i*2:18 + i*2] = block.to_bytes(2, "little")
            off = DIR_OFF + slot * 32
            vol[off:off + 32] = ent
            placed.append((name, ext, slot, blocks, ent[15]))
            next_block += count
            slot += 1

    return bytes(vol), placed


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bios", required=True)
    ap.add_argument("--bdos", required=True)
    ap.add_argument("--ccp", required=True)
    ap.add_argument("-o", "--out", required=True)
    ap.add_argument("--put", action="append", default=[], metavar="NAME.EXT=FILE",
                    help="place FILE on the volume as NAME.EXT (repeatable)")
    a = ap.parse_args()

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

    vol, placed = build_volume(bios, bdos, ccp, files)
    with open(a.out, "wb") as f:
        f.write(vol)
    for name, ext, slot, blocks, rc in placed:
        print("  placed %s.%s: dir slot %d, blocks %s, RC %d"
              % (name, ext, slot, blocks, rc))

    print("Wrote %s (%d bytes = %d CF sectors = %d KiB CP/M volume)"
          % (a.out, len(vol), VOL_SECTORS, VOL_BYTES // 1024))
    print("  system area: BIOS@+%d(%d B) BDOS@+%d(%d B) CCP@+%d(%d B)"
          % (SYS_BIOS_OFF, len(bios), SYS_BDOS_OFF, len(bdos), SYS_CCP_OFF, len(ccp)))
    print("  directory @+%d (%d entries)  data @+%d"
          % (DIR_OFF, DRM + 1, DIR_OFF + DIR_BYTES))


if __name__ == "__main__":
    main()
