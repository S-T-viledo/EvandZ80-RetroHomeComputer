#!/usr/bin/env python3
"""Host-side mirror of CPM/bios/CPMCONF.INC (single source of truth).

Parses the `NAME equ value` lines out of the Z80 include so the P4 formatting
tool and the bootstrap-image packer never drift from the target constants.

Usage:
    from cpm_conf import CONF, cpm_sector_to_cf
    CONF["BIOS_ORIGIN"]          # 0xEE00
    lba, off = cpm_sector_to_cf(track, sector)
"""
import os
import re

_INC = os.path.join(os.path.dirname(__file__), "..", "bios", "CPMCONF.INC")

# `NAME  equ  value` -- value may be 0EE00h (Z80 hex) or plain decimal.
_EQU = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s+equ\s+(\S+)", re.IGNORECASE)


def _parse_value(tok):
    tok = tok.strip()
    if tok.lower().endswith("h"):
        return int(tok[:-1], 16)
    if tok.lower().startswith("0x"):
        return int(tok, 16)
    return int(tok, 0)


def load(path=_INC):
    conf = {}
    with open(path, "r", encoding="latin-1") as f:
        for line in f:
            # strip trailing comment
            code = line.split(";", 1)[0]
            m = _EQU.match(code)
            if m:
                conf[m.group(1).upper()] = _parse_value(m.group(2))
    return conf


CONF = load()


def cpm_sector_to_cf(track, sector):
    """Map a CP/M (track 0-based, sector 1-based) to (cf_lba, byte_offset)."""
    spt = CONF["DSK_SPT"]
    per = CONF["CF_PER_CPM_SECTOR"]
    linear = track * spt + (sector - 1)
    return CONF["CPM_VOL_LBA"] + linear // per, (linear % per) * 128


def cf_to_cpm_sector(lba):
    """Inverse of cpm_sector_to_cf -> (track, sector)."""
    linear = (lba - CONF["CPM_VOL_LBA"]) * CONF["CF_PER_CPM_SECTOR"]
    return linear // CONF["DSK_SPT"], (linear % CONF["DSK_SPT"]) + 1


def volume_bytes():
    return CONF["CPM_VOL_SECTORS"] * CONF["CF_SECTOR_SIZE"]


if __name__ == "__main__":
    print("Parsed %d constants from %s" % (len(CONF), os.path.normpath(_INC)))
    for k in ("TPA_BASE", "TPA_TOP", "CCP_ORIGIN", "BDOS_ORIGIN", "BIOS_ORIGIN",
              "DSK_SPT", "DSK_BSH", "DSK_DSM", "DSK_DRM", "DSK_OFF",
              "CPM_VOL_LBA", "CPM_VOL_SECTORS"):
        print("  %-16s = %d (0x%X)" % (k, CONF[k], CONF[k]))
    print("volume = %d bytes (%d KiB)" % (volume_bytes(), volume_bytes() // 1024))
    print("cpm(t=0,s=1)  -> cf_lba=%d off=%d" % cpm_sector_to_cf(0, 1))
    print("cpm(t=1,s=5)  -> cf_lba=%d off=%d" % cpm_sector_to_cf(1, 5))
    print("roundtrip t=3,s=17 ->", cf_to_cpm_sector(cpm_sector_to_cf(3, 17)[0]
          + (cpm_sector_to_cf(3, 17)[1] != 0)))