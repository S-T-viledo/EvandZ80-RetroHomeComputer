"""Wrap an address-zero test payload in the boot ROM's Z8OS header."""
from pathlib import Path
from binascii import crc_hqx
import struct
import sys

if __name__ == "__main__":
    payload = Path(sys.argv[1]).read_bytes()
    header = struct.pack("<4sBB5H", b"Z8OS", 1, 16, 0, len(payload), 0, 0,
                         crc_hqx(payload, 0xffff))
    Path(sys.argv[2]).write_bytes(header + payload)
