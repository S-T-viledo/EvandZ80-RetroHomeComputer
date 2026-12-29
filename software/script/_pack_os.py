import struct, binascii, shutil
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
pay = (REPO/"tmp/kbuild/os.bin").read_bytes()
crc = binascii.crc_hqx(pay, 0xFFFF)
hdr = struct.pack("<4sBB5H", b"Z8OS", 1, 16, 0, len(pay), 0, 0, crc)
osbin = hdr + pay
dst = REPO/"software/bin/OS.BIN"
old = dst.read_bytes() if dst.exists() else b""
print("old OS.BIN size", len(old), "hdr", old[:16].hex() if old else "-")
print("old payload first8", old[16:24].hex() if old else "-")
print("new payload first8", pay[:8].hex())
print("new crc", hex(crc), "new OS.BIN size", len(osbin), "hdr", hdr.hex())
# sanity: first payload bytes should look like a jp (0xC3) to kernel_entry
assert pay[0] == 0xC3, f"unexpected first byte {pay[0]:02x}"
if not (REPO/"tmp/kbuild/OS.BIN.orig").exists() and old:
    (REPO/"tmp/kbuild/OS.BIN.orig").write_bytes(old)
dst.write_bytes(osbin)
print("wrote", dst)
