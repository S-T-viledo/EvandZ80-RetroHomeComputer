#!/usr/bin/env python3
r"""pack_software.py -- pack the collected CP/M software tree into a boot CF image.

Reads the manifest produced by tools/collect_software.ps1 and places every
listed file on the CP/M volume of a freshly built boot image (MBR + FAT16 with
OS.BIN + CP/M volume).  Geometry comes from bios/CPMCONF.INC via cpm_conf, so
enlarging the volume there is all that is needed to fit more software.

Manifest format (tab separated, '#' lines are comments):
    name<TAB>ext<TAB>size<TAB>blocks<TAB>extents<TAB>path

Usage:
    python pack_software.py --manifest ..\build\software_manifest.txt \
        -o ..\build\cpm_software.img
"""
import argparse
import os
import sys

import make_cpm_cf as cf

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.normpath(os.path.join(HERE, "..", "build"))


def read_manifest(path):
    """Return [(name, ext, path), ...] plus totals, skipping '#' comments."""
    entries = []
    totals = {}
    with open(path, "r", encoding="utf-8-sig") as f:
        for line in f:
            line = line.rstrip("\n").rstrip("\r")
            if not line:
                continue
            if line.startswith("#"):
                # capture "# key : value" summary lines
                body = line.lstrip("#").strip()
                if ":" in body:
                    k, _, v = body.partition(":")
                    totals[k.strip().lower()] = v.strip()
                continue
            parts = line.split("\t")
            if len(parts) < 6:
                raise SystemExit("malformed manifest line: %r" % line)
            name, ext, size, blocks, extents, fpath = parts[0:6]
            entries.append((name, ext, int(size), int(blocks),
                            int(extents), fpath))
    return entries, totals


def main():
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--manifest", default=os.path.join(BUILD, "software_manifest.txt"))
    ap.add_argument("--loader", default=os.path.join(BUILD, "loader.bin"))
    ap.add_argument("--bios", default=os.path.join(BUILD, "cbios.bin"))
    ap.add_argument("--bdos", default=os.path.join(BUILD, "bdos.bin"))
    ap.add_argument("--ccp", default=os.path.join(BUILD, "ccp.bin"))
    ap.add_argument("-o", "--out", default=os.path.join(BUILD, "cpm_software.img"))
    ap.add_argument("--quiet", action="store_true", help="do not list every file")
    a = ap.parse_args()

    entries, totals = read_manifest(a.manifest)
    if not entries:
        raise SystemExit("manifest %s contains no files" % a.manifest)

    loader = open(a.loader, "rb").read()
    bios = open(a.bios, "rb").read()
    bdos = open(a.bdos, "rb").read()
    ccp = open(a.ccp, "rb").read()

    # Load file contents, checking each against the manifest's size/block counts.
    files = []
    need_blocks = 0
    need_entries = 0
    for name, ext, size, blocks, extents, fpath in entries:
        if not os.path.isfile(fpath):
            raise SystemExit("manifest path missing: %s" % fpath)
        data = open(fpath, "rb").read()
        if len(data) != size:
            raise SystemExit("size drift for %s: manifest %d, file %d"
                             % (fpath, size, len(data)))
        real_blocks = (len(data) + 2047) // 2048
        if real_blocks != blocks:
            raise SystemExit("block drift for %s: manifest %d, computed %d"
                             % (fpath, blocks, real_blocks))
        files.append((name, ext, data))
        need_blocks += blocks
        need_entries += extents

    print("manifest : %s" % a.manifest)
    print("  files=%d  bytes=%d  blocks=%d  directory-entries=%d"
          % (len(files), sum(len(d) for _, _, d in files),
             need_blocks, need_entries))
    print("  manifest summary: %s" % totals)

    image, osbin_size, placed = cf.build_cf_image(loader, bios, bdos, ccp, files)

    with open(a.out, "wb") as f:
        f.write(image)

    print("\nwrote %s (%d bytes = %d CF sectors = %d MiB)"
          % (a.out, len(image), len(image) // 512, len(image) // (1024 * 1024)))
    print("  OS.BIN      : %d bytes (16 B Z8OS header + %d B loader)"
          % (osbin_size, len(loader)))
    print("  volume files: %d placed, %d directory slots used of %d"
          % (len(placed), len(placed), cf.vol.DRM + 1))
    print("  volume data : %d blocks used of %d"
          % (need_blocks, cf.vol.DSM + 1 - cf.vol.RESERVED_BLOCKS))
    if not a.quiet:
        for name, ext, slot, blocks, rc in placed:
            print("    [%3d] %-8s %-3s RC=%3d blocks=%s"
                  % (slot, name, ext, rc, blocks))
    return 0


if __name__ == "__main__":
    sys.exit(main())
