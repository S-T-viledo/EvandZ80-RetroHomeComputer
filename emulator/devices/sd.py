"""Read-only SD block devices and the unified FPGA's FAT32 root lookup."""
from bisect import bisect_right
from mmap import mmap, ACCESS_READ
from pathlib import Path
from struct import pack_into, unpack_from


def mapped(path):
    with Path(path).open("rb") as f:
        return mmap(f.fileno(), 0, access=ACCESS_READ)


def short_name(name):
    if not name.isascii() or name.endswith(".") or any(
            ord(ch) < 33 or ch in '"*+,/:;<=>?[\\]|' for ch in name):
        raise ValueError(name)
    base, _, ext = name.upper().partition(".")
    if not 1 <= len(base) <= 8 or len(ext) > 3 or "." in ext or " " in name:
        raise ValueError(name)
    return (base.ljust(8) + ext.ljust(3)).encode("ascii")


class FolderCard:
    """Sparse FAT32 partition. Only metadata and currently accessed data use RAM."""
    cluster = 4096

    def __init__(self, files):
        self.maps = []
        self.starts = []
        entries = []
        self.names = set()
        cluster = 3
        for name, path in sorted(files.items()):
            key = short_name(name)
            if key in self.names:
                raise ValueError(f"duplicate SD name: {name}")
            self.names.add(key)
            size = path.stat().st_size
            if size > 0xffffffff or len(entries) >= 127:
                raise ValueError("SD folder exceeds 127 root files or FAT32 file size")
            entries.append((key, cluster if size else 0, size))
            if size:
                self.starts.append((cluster-2)*self.cluster)
                self.maps.append(mapped(path))
                cluster += (size+self.cluster-1)//self.cluster
        count = max(65538, cluster)
        fat_size = (count+127)//128
        start = 2048
        sectors = 32 + fat_size*2 + (count-2)*8
        self.size = (start + sectors)*512
        self.data = (start + 32 + 2*fat_size)*512
        self.header = h = bytearray(self.data + self.cluster)
        h[450] = 12
        pack_into("<II", h, 454, start, sectors)
        h[510:512] = b"\x55\xaa"
        b = start*512
        h[b:b+11] = b"\xeb\x58\x90Z80SD   "
        pack_into("<HBHB", h, b+11, 512, 8, 32, 2)
        h[b+21] = 248
        pack_into("<IIII", h, b+28, start, sectors, fat_size, 0)
        pack_into("<I", h, b+44, 2)
        pack_into("<HH", h, b+24, 63, 255)
        pack_into("<HH", h, b+48, 1, 6)
        pack_into("<BBBI", h, b+64, 128, 0, 41, 0x5a383053)
        h[b+71:b+82] = b"NO NAME    "
        h[b+82:b+90] = b"FAT32   "
        h[b+510:b+512] = b"\x55\xaa"
        # Standard FAT32 FSInfo and backup boot/FSInfo sectors.
        info = b+512
        pack_into("<I", h, info, 0x41615252)
        pack_into("<IIII", h, info+484, 0x61417272, count-cluster,
                  cluster if cluster < count else 0xffffffff, 0xaa550000)
        h[b+3072:b+4096] = h[b:b+1024]
        fat = bytearray(fat_size*512)
        pack_into("<III", fat, 0, 0xffffff8, 0xfffffff, 0xfffffff)
        for i, (name, first, length) in enumerate(entries):
            pos = self.data + i*32
            pack_into("<11sB", h, pos, name, 32)
            pack_into("<H", h, pos+20, first>>16)
            pack_into("<HI", h, pos+26, first&65535, length)
            end = first+(length+self.cluster-1)//self.cluster
            for n in range(first, end):
                pack_into("<I", fat, n*4, n+1 if n+1 < end else 0xfffffff)
        h[b+32*512:self.data] = fat*2

    def __len__(self):
        return self.size

    def __getitem__(self, section):
        start, end, step = section.indices(self.size)
        if step != 1:
            raise ValueError("SD reads must be contiguous")
        if end <= start:
            return b""
        if end <= len(self.header):
            return self.header[start:end]
        offset = start - self.data
        i = bisect_right(self.starts, offset)-1
        if i < 0:
            return self.header[start:] + self[len(self.header):end]
        rel = offset-self.starts[i]
        limit = self.data+self.starts[i+1] if i+1 < len(self.starts) else self.size
        length = min(end,limit)-start
        chunk = self.maps[i][rel:rel+length].ljust(length, b"\0")
        return chunk if end <= limit else chunk + self[limit:end]

    def close(self):
        for f in self.maps:
            f.close()


def lookup(card, name):
    """Return byte offset and size. Media must occupy consecutive clusters."""
    def sector(lba):
        if (lba+1)*512 > len(card):
            raise ValueError("LBA outside card")
        return card[lba*512:(lba+1)*512]

    def u32(data, offset):
        return unpack_from("<I", data, offset)[0]

    boot = sector(0)
    base = 0
    if boot[11:13] != b"\x00\x02" or not boot[13]:
        base = u32(boot, 454)
        boot = sector(base)
    spc = boot[13]
    if (boot[510:512] != b"\x55\xaa" or boot[11:13] != b"\x00\x02"
            or not spc or spc & (spc-1) or not boot[16]):
        raise ValueError("invalid FAT32 boot sector")
    fat = base+int.from_bytes(boot[14:16], "little")
    fat_size = u32(boot, 36)
    data = fat+boot[16]*fat_size
    root = u32(boot, 44)
    if root < 2 or not fat_size:
        raise ValueError("invalid FAT32 root")
    for j in range(spc):
        directory = sector(data + (root-2)*spc + j)
        for i in range(0,512,32):
            if not directory[i]:
                raise ValueError("missing file")
            if directory[i:i+11] != name or directory[i+11] & 0x18:
                continue
            first = (int.from_bytes(directory[i+20:i+22],"little")<<16
                     | int.from_bytes(directory[i+26:i+28],"little"))
            size = u32(directory, i+28)
            offset = (data + (first-2)*spc)*512
            count = (size+512*spc-1)//(512*spc)
            if first < 2 or not size or offset+size > len(card) or first+count > fat_size*128:
                raise ValueError("invalid file extent")
            # Check a FAT sector at a time without copying the file.
            for n in range(first, first+count):
                if n == first or n%128 == 0:
                    block = sector(fat+n//128)
                link = u32(block, (n%128)*4) & 0xfffffff
                if (link != n+1 if n+1 < first+count else link < 0xffffff8):
                    raise ValueError("fragmented or truncated media")
            return offset, size
    raise ValueError("file outside first root cluster")


ROOT = Path(__file__).resolve().parents[2]
FPGA = ROOT / "Tang-nano-20k(FPGA gpu)"
UNIFIED = FPGA / "impl/gpu-v2-rgb565/CF/UNIFIED.ZE"


def open_card(path=None):
    """No implicit media. A directory is a flat read-only 8.3 volume."""
    if path is None:
        return None
    source = Path(path)
    if source.is_file():
        return mapped(source)
    files = {}
    for f in source.iterdir():
        if not f.is_file() or f.is_symlink():
            raise ValueError(f"expected a flat folder of regular 8.3 files: {f}")
        files[f.name] = f
    return FolderCard(files)


def board_card():
    files = {name: FPGA / "impl/board320/TF" / name
             for name in ("PHOTO.RGB", "MOVIE.AV", "MUSIC.PCM")}
    files["PHOTO.565"] = FPGA / "impl/gpu-v2-rgb565/TF/PHOTO.565"
    files["HZK16.FNT"] = FPGA / "assets/cjk/hzk16_gb2312.bin"
    return FolderCard(files)
