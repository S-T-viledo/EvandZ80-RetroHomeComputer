#!/usr/bin/env python3
"""make_samarux_cf.py -- build the CP/M boot CF image with SamaruX installed.

Places the SamaruX shells (SX.COM / SX2.COM), their external commands (*.X
PRL files), startup profiles and data files from a SamaruX checkout onto the
CP/M volume, next to the standard CCP/BDOS/BIOS system images.  The image
layout (MBR + FAT16/OS.BIN + raw CP/M volume) is exactly the one built by
make_cpm_cf.py -- see that file for the geometry.

SamaruX (c) Miguel I. Garcia Lopez / FloppySoftware, GPL-2.0-or-later:
https://github.com/MiguelVis/samarux
The checkout is a third-party clone and is NOT part of this repository;
fetch it with:
    git clone https://github.com/MiguelVis/samarux CPM/samarux

Runtime files placed on the volume (relative to the checkout root):
    SX.COM SX2.COM            the two shell flavours (external / built-in)
    *.X                       SamaruX external commands (PRL, SX flavour)
    PROFILE.SX PROFCPM.SX     interactive / CP-M-mode start-up profiles
    samarux.man               on-line manual (man command)
    BANNER.TXT                shown by PROFILE.SX at login
    fortunes.txt              fortune command
    MANUAL.TXT                full manual (plain text)

Usage:
    python make_samarux_cf.py --loader ..\\build\\loader.bin --bios ..\\build\\cbios.bin \
        --bdos ..\\build\\bdos.bin --ccp ..\\build\\ccp.bin -o ..\\build\\samarux.img
"""
import argparse
from pathlib import Path

import make_cpm_cf as cf

# Shell binaries and plain data files, relative to the checkout root.
SHELLS = ("SX.COM", "SX2.COM")
DATA_FILES = ("PROFILE.SX", "PROFCPM.SX", "samarux.man", "BANNER.TXT",
              "fortunes.txt", "MANUAL.TXT")


def collect_files(samarux):
    """Return [(NAME, EXT, data), ...] for the SamaruX runtime files."""
    root = Path(samarux)
    if not (root / "SX2.COM").is_file():
        raise SystemExit(
            "SamaruX checkout not found at %s\n"
            "Fetch it with:  git clone https://github.com/MiguelVis/samarux %s"
            % (root, root))

    files = []
    for name in SHELLS + DATA_FILES:
        path = root / name
        if not path.is_file():
            raise SystemExit("missing SamaruX file: %s" % path)
        stem, ext = Path(name).stem, Path(name).suffix.lstrip(".")
        files.append((stem, ext, path.read_bytes()))

    # External commands: every *.X / *.x in the checkout root.
    for path in sorted(root.iterdir()):
        if path.is_file() and path.suffix.lower() == ".x":
            files.append((path.stem.upper(), "X", path.read_bytes()))
    return files


def build_samarux_image(samarux, loader=None, bios=None, bdos=None, ccp=None):
    """Build the full boot CF image with SamaruX placed on the volume.

    The system binaries default to CPM/build/{loader,cbios,bdos,ccp}.bin.
    Returns (image_bytes, osbin_size, placed) like make_cpm_cf.build_cf_image.
    """
    build = Path(__file__).resolve().parents[1] / "build"
    loader = loader or (build / "loader.bin").read_bytes()
    bios = bios or (build / "cbios.bin").read_bytes()
    bdos = bdos or (build / "bdos.bin").read_bytes()
    ccp = ccp or (build / "ccp.bin").read_bytes()
    return cf.build_cf_image(loader, bios, bdos, ccp, collect_files(samarux))


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--loader", help="OS.BIN payload (default build/loader.bin)")
    ap.add_argument("--bios", help="default build/cbios.bin")
    ap.add_argument("--bdos", help="default build/bdos.bin")
    ap.add_argument("--ccp", help="default build/ccp.bin")
    ap.add_argument("--samarux", default=str(Path(__file__).resolve().parents[1] / "samarux"),
                    help="SamaruX checkout directory (default CPM/samarux)")
    ap.add_argument("-o", "--out", required=True)
    a = ap.parse_args()

    image, osbin_size, placed = build_samarux_image(
        a.samarux,
        loader=Path(a.loader).read_bytes() if a.loader else None,
        bios=Path(a.bios).read_bytes() if a.bios else None,
        bdos=Path(a.bdos).read_bytes() if a.bdos else None,
        ccp=Path(a.ccp).read_bytes() if a.ccp else None)
    with open(a.out, "wb") as f:
        f.write(image)

    print("Wrote %s (%d bytes = %d CF sectors)" % (a.out, len(image), cf.TOTAL_SECTORS))
    for name, ext, slot, blocks, rc in placed:
        print("  volume file %s.%s: slot %d blocks %s RC %d" % (name, ext, slot, blocks, rc))
    print("  %d files placed; OS.BIN: %d bytes" % (len(placed), osbin_size))


if __name__ == "__main__":
    main()