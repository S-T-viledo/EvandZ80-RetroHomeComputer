#!/usr/bin/env python3
"""Inspect a raw 8-inch CP/M floppy image (77 tracks x 26 sectors x 128 bytes).

Used in P0 to understand the reference CP/M 2.2 source disk (22srcimg) and to
locate the system modules (boot track / CCP / BDOS) and the directory, so the
assembled bdos/ccp can be compared byte-for-byte.

Usage:
    python inspect_cpm_disk.py <image.img>
"""
import sys

TRACKS = 77
SECTORS = 26
SEC_SIZE = 128
DISK_SIZE = TRACKS * SECTORS * SEC_SIZE  # 256256


def sec(data, track, sector):
    """Return the 128-byte data sector (sector is 1-based)."""
    off = (track * SECTORS + (sector - 1)) * SEC_SIZE
    return data[off:off + SEC_SIZE]


def is_dir_entry(b):
    """Heuristic: a CP/M directory entry. Byte0 is a device code (E5h=empty)."""
    if len(b) < 32:
        return False
    dev = b[0]
    if dev == 0xE5:
        return True  # empty slot
    if dev == 0x00 or dev > 0xF0:
        return False
    name = b[1:9]
    ext = b[9:12]
    for c in name + ext:
        if c != 0x20 and not (0x20 <= c <= 0x7E):
            return False
    return True


def scan_directory(data):
    """Scan the whole image for a run of directory-like 32-byte entries."""
    best = None
    for off in range(0, len(data) - 32, 32):
        run = 0
        o = off
        while o < len(data) - 32 and is_dir_entry(data[o:o + 32]):
            run += 1
            o += 32
        if run >= 4 and (best is None or run > best[1]):
            best = (off, run)
    return best


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    path = sys.argv[1]
    with open(path, "rb") as f:
        data = bytearray(f.read())
    print("image: %s  size=%d (expected %d)" % (path, len(data), DISK_SIZE))

    boot = sec(data, 0, 1)
    print("\n== track0/sec1 (boot) first 64 bytes ==")
    print(boot[:64].hex(" "))

    best = scan_directory(data)
    if best:
        off, run = best
        track, rem = divmod(off, SECTORS * SEC_SIZE)
        sector = rem // SEC_SIZE + 1
        print("\n== probable directory at byte %d (track %d, sector %d), %d entries =="
              % (off, track, sector, run))
        for i in range(min(run, 20)):
            e = data[off + i * 32: off + i * 32 + 32]
            if e[0] == 0xE5:
                print("  [%2d] <empty>" % i)
                continue
            name = e[1:9].decode("latin1").rstrip()
            ext = e[9:12].decode("latin1").rstrip()
            print("  [%2d] %s.%s EX=%02X RC=%02X map=%s"
                  % (i, name, ext, e[12], e[15], e[16:32].hex(" ")))
    else:
        print("\nno directory run found")

    print("\n== ASCII strings (len>=6) sample ==")
    cur = bytearray()
    shown = 0
    for i, c in enumerate(data):
        if 0x20 <= c <= 0x7E:
            cur.append(c)
        else:
            if len(cur) >= 6 and shown < 30:
                print("  @%06X: %s" % (i - len(cur), cur.decode("latin1")))
                shown += 1
            cur = bytearray()
    return 0


if __name__ == "__main__":
    sys.exit(main())