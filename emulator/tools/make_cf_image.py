"""Build a FAT16 CompactFlash image from the CFCONTENT directory.

The 8-bits board boots by reading ``OS.BIN`` from the CF root via the ATA/PIF
driver, which walks a standard FAT16 volume.  This tool lays out a minimal but
correct FAT16 image (BPB + reserved + FAT + root dir + data) from the files in
``z80-os/CFCONTENT`` so the emulator (or a real board) can boot from it.

Usage:
    python -m emulator.tools.make_cf_image [src_dir] [out_img]
"""

from __future__ import annotations

import os
import struct
import sys

SECTOR = 512
SPC = 8                 # sectors per cluster
TOTAL = 131072          # total sectors (64 MB)
FAT_SIZE = 128          # FAT sectors
ROOT_ENTRIES = 512
HIDDEN = 63
MEDIA = 0xF8


def _pad(data: bytes, size: int) -> bytes:
    return data[:size] if len(data) >= size else data + b"\x00" * (size - len(data))


def _lfn(name: str) -> bytes:
    base, _, ext = name.partition(".")
    return ((base[:8] or " ").upper().ljust(8) + (ext[:3] or " ").upper().ljust(3)).encode("ascii", "replace")


def _direntry(name, size, cluster, is_dir):
    attr = 0x10 if is_dir else 0x20
    if is_dir:
        size = 0  # directory size is meaningless; keep the real cluster
    e = bytearray(32)
    e[0:11] = _lfn(name)
    e[11] = attr
    e[26:28] = struct.pack("<H", cluster)
    e[28:32] = struct.pack("<I", size)
    return bytes(e)


def build(src_dir, out_img):
    # Build a FAT16 image from the CFCONTENT directory tree.
    #
    # The assembler uses absolute include paths that resolve against the CF
    # root: some files include "/COMMON/ABI.INC" (no SRC prefix) while others
    # include "/SRC/APPS/GAMELIB.ASM" (with SRC prefix).  The real CF card
    # therefore carries the source tree BOTH under /SRC/ and mirrored at the
    # root (so /COMMON/, /APPS/, etc. also resolve).  We reproduce that layout:
    #   * the original CFCONTENT tree (SRC/APPS, SRC/COMMON, ...) is kept intact
    #   * every immediate child directory of SRC/ is also mirrored at the root,
    #     pointing at the SAME cluster as its /SRC/ counterpart (no extra data)
    # This is a property of the *disk image*, not of the emulator, so the
    # kernel's path resolution (real-board-tested) works unchanged.
    skip_files = {"cf_image.img"}
    skip_exts = set()  # include all source files (.LST, .RAW, .ASM, .INC, etc.)

    # Walk the tree and collect every file with its relative path.
    all_files = []   # (relpath, fullpath)
    all_dirs = set()  # relpath directories (original tree only)

    for dirpath, dirnames, filenames in os.walk(src_dir):
        rel_dir = os.path.relpath(dirpath, src_dir)
        if rel_dir != ".":
            all_dirs.add(rel_dir.replace(os.sep, "/"))
        for fn in sorted(filenames):
            if fn in skip_files:
                continue
            if any(fn.endswith(ext) for ext in skip_exts):
                continue
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, src_dir).replace(os.sep, "/")
            all_files.append((rel, full))

    return _assemble(all_files, all_dirs, out_img)


def software_card(source, extra=()):
    """Create an in-memory CF from the baseline software/bin layout."""
    files = [(n, source / n) for n in ("OS.BIN", "SHELL.BIN")]
    files.extend(("BIN/" + f.name, f) for f in sorted(source.iterdir())
                 if f.is_file() and f.suffix.upper() in {".ZE", ".DAT"})
    for path in extra:
        if path.is_file() and not (source / path.name).exists():
            files.append(("BIN/" + path.name, path))
    return _assemble(files, {"BIN"}, None)


def _assemble(all_files, all_dirs, out_img):
    # Immediate children of SRC/ that get mirrored at the root (dirs only).
    mirrored_dirs = set()
    for d in all_dirs:
        if d.startswith("SRC/") and "/" not in d[len("SRC/"):]:
            mirrored_dirs.add(d[len("SRC/"):])

    reserved, num_fats = 1, 2
    root_sec = (ROOT_ENTRIES * 32 + SECTOR - 1) // SECTOR
    data_start = reserved + num_fats * FAT_SIZE + root_sec

    bpb = bytearray(SECTOR)
    bpb[0:3] = b"\xEB\x3C\x90"
    bpb[3:11] = b"MSDOS5.0"
    struct.pack_into("<H", bpb, 11, SECTOR)       # bytes/sector (11-12)
    bpb[13] = SPC                                  # sectors/cluster (13)
    struct.pack_into("<H", bpb, 14, reserved)     # reserved sectors (14-15)
    bpb[16] = num_fats                             # number of FATs (16)
    struct.pack_into("<H", bpb, 17, ROOT_ENTRIES) # root dir entries (17-18)
    struct.pack_into("<H", bpb, 19, 0)            # total sectors 16-bit (19-20)
    bpb[21] = MEDIA                                # media type (21)
    struct.pack_into("<H", bpb, 22, FAT_SIZE)     # FAT size (22-23)
    struct.pack_into("<H", bpb, 24, 63)           # sectors/track (24-25)
    struct.pack_into("<H", bpb, 26, 255)          # number of heads (26-27)
    struct.pack_into("<I", bpb, 28, HIDDEN)       # hidden sectors (28-31)
    struct.pack_into("<I", bpb, 32, TOTAL)        # total sectors 32-bit (32-35)
    bpb[36] = 0x80                                 # boot signature (36)
    struct.pack_into("<I", bpb, 37, 1)            # volume serial (37-40)
    bpb[43:54] = b"8BITS CF   "           # volume label (43-53, exactly 11 bytes)
    bpb[58:66] = b"FAT16   "                      # FS type (58-65)
    bpb[510:512] = b"\x55\xAA"

    nxt = 2

    def alloc(n):
        nonlocal nxt
        ch = list(range(nxt, nxt + n))
        nxt += n
        return ch

    # Allocate clusters for all files.
    fc = {}  # relpath -> [clusters]
    for rel, full in all_files:
        s = os.path.getsize(full)
        fc[rel] = alloc(max(1, (s + SPC * SECTOR - 1) // (SPC * SECTOR)))

    # Allocate clusters for all directories.  A directory holds one 32-byte
    # entry per immediate sub-item; 16 entries fit in one cluster (SPC*SECTOR/32).
    # Directories with more than 16 entries need multiple clusters, chained in
    # the FAT.  (The root directory is fixed-size and handled separately.)
    ENTRIES_PER_CLUSTER = (SPC * SECTOR) // 32  # 16 for SPC=8

    def dir_entry_count(d):
        """Number of immediate sub-entries in directory ``d`` ('' = root)."""
        if d == "":
            sub_dirs = [x for x in all_dirs if "/" not in x]
            sub_files = [f for f in all_files if "/" not in f[0]]
            # Mirrored SRC children (directories only) added to the root.
            mirrored = [x for x in sorted(mirrored_dirs) if x not in sub_dirs]
            return len(sub_dirs) + len(sub_files) + len(mirrored)
        prefix = d + "/"
        sub_dirs = [x for x in all_dirs
                    if x.startswith(prefix) and "/" not in x[len(prefix):]]
        sub_files = [f for f in all_files
                     if f[0].startswith(prefix) and "/" not in f[0][len(prefix):]]
        return len(sub_dirs) + len(sub_files)

    dir_fc = {}  # relpath -> [clusters]
    for d in sorted(all_dirs):
        n = dir_entry_count(d)
        dir_fc[d] = alloc(max(1, (n + ENTRIES_PER_CLUSTER - 1) // ENTRIES_PER_CLUSTER))

    # Build FAT entries.  The FAT must have entry N at position N (cluster N's
    # 16-bit value lives at byte offset N*2).  We allocate a full-size array and
    # write each cluster's value at its correct index, rather than appending in
    # allocation order (which would misalign entries when cluster numbers are not
    # contiguous with the append sequence).
    max_cluster = 2
    for cl in fc.values():
        if cl:
            max_cluster = max(max_cluster, cl[-1])
    for cl in dir_fc.values():
        if cl:
            max_cluster = max(max_cluster, cl[-1])
    fat = bytearray((max_cluster + 2) * 2)
    struct.pack_into("<H", fat, 0 * 2, 0xFFFF)  # cluster 0
    struct.pack_into("<H", fat, 1 * 2, 0xFFF8)  # cluster 1
    for _, cl in fc.items():
        for i in range(len(cl)):
            val = cl[i + 1] if i < len(cl) - 1 else 0xFFFF
            struct.pack_into("<H", fat, cl[i] * 2, val)
    for _, cl in dir_fc.items():
        for i in range(len(cl)):
            val = cl[i + 1] if i < len(cl) - 1 else 0xFFFF
            struct.pack_into("<H", fat, cl[i] * 2, val)
    fat = _pad(bytes(fat), FAT_SIZE * SECTOR)

    # ---- Directory entry construction ------------------------------------- #
    # A directory's entries are its immediate sub-directories and sub-files.
    # For the root we additionally add the mirrored SRC children (pointing at
    # the same cluster as their /SRC/ counterpart, so no extra data is stored).
    def dir_entries(d):
        """Return the (unpadded) entry bytes for directory ``d`` ('' = root)."""
        entries = bytearray()
        if d == "":
            sub_dirs = [x for x in all_dirs if "/" not in x]
            sub_files = [f for f in all_files if "/" not in f[0]]
            # Mirrored SRC children (directories only), same cluster as /SRC/<x>.
            for x in sorted(mirrored_dirs):
                if x not in sub_dirs:
                    entries += _direntry(x, 0, dir_fc["SRC/" + x][0], True)
        else:
            prefix = d + "/"
            sub_dirs = [x for x in all_dirs
                        if x.startswith(prefix) and "/" not in x[len(prefix):]]
            sub_files = [f for f in all_files
                         if f[0].startswith(prefix) and "/" not in f[0][len(prefix):]]
        for sd in sorted(sub_dirs):
            name = sd[len(d) + 1:] if d else sd
            entries += _direntry(name, 0, dir_fc[sd][0], True)
        for rel, full in sub_files:
            name = rel[len(d) + 1:] if d else rel
            entries += _direntry(name, os.path.getsize(full), fc[rel][0], False)
        return entries

    # Root directory (fixed size, ROOT_ENTRIES slots).
    rdir = _pad(bytes(dir_entries("")), root_sec * SECTOR)

    # Data area: clusters in cluster-number order.
    # Cluster N is at data_off + (N - 2) * SPC * SECTOR.
    # We need to place each file's data at its assigned cluster positions.
    data = bytearray()

    def addfile(full, cl):
        nonlocal data
        with open(full, "rb") as fh:
            content = fh.read()
        for _ in cl:
            data += _pad(content[:SPC * SECTOR], SPC * SECTOR)
            content = content[SPC * SECTOR:]

    # Build a map: cluster_number -> (type, key)
    # type = 'file' or 'dir'
    cluster_map = {}
    for rel, cl in fc.items():
        for i, c in enumerate(cl):
            cluster_map[c] = ('file', rel, i)
    for d, cl in dir_fc.items():
        for i, c in enumerate(cl):
            cluster_map[c] = ('dir', d, i)

    # Find the max cluster number.
    max_cluster = max(cluster_map.keys()) if cluster_map else 2

    # Build the data area in cluster order.
    # For each cluster, determine what data goes there.
    # File clusters: the file's content (split across clusters).
    # Dir clusters: the directory's entries.

    # Pre-compute directory entries for each directory, split into cluster-sized
    # chunks (a directory may span multiple clusters when it has >16 entries).
    dir_chunks = {}
    for d in sorted(all_dirs):
        entries = bytes(dir_entries(d))
        nclusters = len(dir_fc[d])
        chunks = []
        for i in range(nclusters):
            off = i * SPC * SECTOR
            chunks.append(_pad(entries[off:off + SPC * SECTOR], SPC * SECTOR))
        dir_chunks[d] = chunks

    # Pre-compute file content split into cluster-sized chunks.
    file_chunks = {}
    for rel, full in all_files:
        with open(full, "rb") as fh:
            content = fh.read()
        chunks = []
        for i in range(len(fc[rel])):
            off = i * SPC * SECTOR
            chunks.append(_pad(content[off:off + SPC * SECTOR], SPC * SECTOR))
        file_chunks[rel] = chunks

    # Build data area in cluster order.
    for c in range(2, max_cluster + 1):
        if c not in cluster_map:
            # Unallocated cluster: fill with zeros.
            data += b"\x00" * (SPC * SECTOR)
            continue
        typ, key, idx = cluster_map[c]
        if typ == 'file':
            data += file_chunks[key][idx]
        else:  # dir
            data += dir_chunks[key][idx]

    img = _pad(bytes(bpb) + fat + fat + rdir + data, TOTAL * SECTOR)

    # Wrap in an MBR so the ROM's partition scan finds a FAT16 volume.
    # The partition's "first sector" (LBA of the BPB) is 1 (0-based), so the
    # partition's LBA0 (as seen by the OS) maps to physical LBA 1.
    mbr = bytearray(SECTOR)
    # Partition 1 entry at offset 446.
    mbr[446] = 0x00          # status
    mbr[447] = 0x00          # CHS start (unused, LBA mode)
    mbr[448] = 0x00
    mbr[449] = 0x00
    mbr[450] = 0x06          # type: FAT16
    mbr[451] = 0x00          # CHS end
    mbr[452] = 0xFF
    mbr[453] = 0xFF
    struct.pack_into("<I", mbr, 454, 1)             # first LBA (0-based) = 1
    struct.pack_into("<I", mbr, 458, TOTAL)         # sector count
    mbr[510:512] = b"\x55\xAA"

    full = bytes(mbr) + img   # MBR + FAT16 volume
    if out_img is None:
        return full
    with open(out_img, "wb") as fh:
        fh.write(full)
    print("Wrote %s (%d bytes, MBR + %d-sector FAT16)" % (out_img, len(full), TOTAL))
    print("  %d files, %d dirs" % (len(all_files), len(all_dirs)))


if __name__ == "__main__":
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(repo, "z80-os", "CFCONTENT")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(src, "cf_image.img")
    build(src, out)
