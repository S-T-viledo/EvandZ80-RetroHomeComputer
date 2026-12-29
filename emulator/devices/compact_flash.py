"""CompactFlash (ATA/PIF, 8-bit PIO) -- ports 10h-1Fh.

The board drives a CompactFlash card through the standard ATA primary register
set on the CS0 window (10h-17h) and the control register on the CS1 window
(18h-1Fh).  The ROM reads ``OS.BIN`` from the CF at boot, so this device must
present a real, readable FAT16 volume.

The physical media is a *backend* (a raw disk image file, a host directory, or
an in-memory buffer).  The CF device only implements the ATA register protocol;
it never assumes anything about the file system or the OS.

ATA register map (CS0, A2:A0):
  0 -> DATA / FEATURES / ERROR
  1 -> SECTOR COUNT
  2 -> LBA0
  3 -> LBA1
  4 -> LBA2
  5 -> DRIVE/HEAD
  6 -> STATUS / COMMAND
  7 -> reserved
CS1 (18h-1Fh):
  0 -> DEVICE CONTROL (1Eh)
  1 -> ALT STATUS   (1Fh)
"""

from __future__ import annotations

from typing import Optional

from .base import Peripheral

# Status bits.
STA_BSY = 0x80
STA_DRDY = 0x40
STA_DF = 0x20
STA_DRQ = 0x08
STA_ERR = 0x01

# Commands.
CMD_READ_SECTORS = 0x20
CMD_WRITE_SECTORS = 0x30
CMD_FLUSH_CACHE = 0xE7
CMD_IDENTIFY = 0xEC
CMD_SET_FEATURES = 0xEF

SECTOR_SIZE = 512


class CF(Peripheral):
    """ATA/PIF CompactFlash on ports 10h-1Fh."""

    def __init__(self) -> None:
        super().__init__("CF", 0x10, 16)
        self._media: Optional[bytearray] = None
        self._media_path: Optional[str] = None
        self._dirty = False
        # Task-file registers (written by the CPU, read back for verification).
        self._features = 0
        self._count = 0
        self._lba = 0
        self._drive_head = 0xE0
        # Command / data-transfer state.
        self._data = bytearray(SECTOR_SIZE)   # current sector data buffer
        self._data_idx = 0                    # read/write pointer into _data
        self._drq = False                     # data-request flag (status bit 3)
        self._err_reg = 0
        self._reset_pending = False
        self._writing = False                 # True while a WRITE SECTORS transfer is in progress

    # ------------------------------------------------------------------ #
    # Media backend
    # ------------------------------------------------------------------ #
    def load_image(self, data: bytes) -> None:
        self._media = bytearray(data)
        self._media_path = None
        self._dirty = False

    def load_image_file(self, path: str) -> None:
        self._media_path = path
        with open(path, "rb") as fh:
            self._media = bytearray(fh.read())
        self._dirty = False

    def _flush_media(self) -> None:
        if self._media_path and self._dirty and self._media is not None:
            with open(self._media_path, "wb") as fh:
                fh.write(self._media)
            self._dirty = False

    # ------------------------------------------------------------------ #
    # Port interface
    # ------------------------------------------------------------------ #
    def read(self, offset: int) -> int:
        if offset < 8:
            return self._read_cs0(offset)
        # 0x1E = offset 14 = ALT_STATUS; 0x1F = offset 15 = reserved
        if offset == 14:
            return self._status()
        return 0xFF

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        if offset < 8:
            self._write_cs0(offset, value)
        elif offset == 14:  # 0x1E = DEV_CONTROL
            if value & 0x04:  # SRST
                self._reset_pending = True
                self._drq = False
                self._err_reg = 0
                self._data_idx = 0

    def _status(self) -> int:
        s = STA_DRDY
        if self._drq:
            s |= STA_DRQ
        if self._err_reg:
            s |= STA_ERR
        return s

    def _read_cs0(self, reg: int) -> int:
        if reg == 0:  # DATA (read) / ERROR / FEATURES
            if self._drq:
                b = self._data[self._data_idx]
                self._data_idx += 1
                if self._data_idx >= SECTOR_SIZE:
                    self._drq = False
                return b
            return self._err_reg
        if reg == 1:  # ERROR / FEATURES (read: ERROR)
            return self._err_reg
        if reg == 2:  # SECTOR COUNT
            return self._count
        if reg == 3:  # LBA0
            return self._lba & 0xFF
        if reg == 4:  # LBA1
            return (self._lba >> 8) & 0xFF
        if reg == 5:  # LBA2
            return (self._lba >> 16) & 0xFF
        if reg == 6:  # DRIVE/HEAD
            return self._drive_head
        if reg == 7:  # STATUS
            return self._status()
        return 0xFF

    def _write_cs0(self, reg: int, value: int) -> None:
        if reg == 0:  # DATA (write) / FEATURES
            if self._drq:
                self._data[self._data_idx] = value
                self._data_idx += 1
                if self._data_idx >= SECTOR_SIZE:
                    self._drq = False
                    if self._writing:
                        self._commit_write()
            else:
                self._features = value
        elif reg == 1:  # FEATURES
            self._features = value
        elif reg == 2:  # SECTOR COUNT
            self._count = value
        elif reg == 3:  # LBA0 (bits 0-7)
            self._lba = (self._lba & 0xFFFFFF00) | value
        elif reg == 4:  # LBA1 (bits 8-15)
            self._lba = (self._lba & 0xFFFF00FF) | (value << 8)
        elif reg == 5:  # LBA2 (bits 16-23)
            self._lba = (self._lba & 0xFF00FFFF) | (value << 16)
        elif reg == 6:  # DRIVE/HEAD
            self._drive_head = value
        elif reg == 7:  # COMMAND
            self._execute_command(value)

    def _read_cs1(self, reg: int) -> int:
        if reg == 0:
            return 0x00
        if reg == 1:
            return self._status()
        return 0xFF

    def _write_cs1(self, reg: int, value: int) -> None:
        if reg == 0 and (value & 0x04):  # SRST
            self._reset_pending = True
            self._drq = False
            self._err_reg = 0
            self._data_idx = 0

    # ------------------------------------------------------------------ #
    # Command execution
    # ------------------------------------------------------------------ #
    def _execute_command(self, cmd: int) -> None:
        self._drq = False
        self._err_reg = 0
        self._data_idx = 0
        if cmd == CMD_IDENTIFY:
            self._data = self._identify_data()
            self._drq = True
        elif cmd == CMD_READ_SECTORS:
            self._read_sectors()
        elif cmd == CMD_WRITE_SECTORS:
            self._writing = True
            self._data_idx = 0
            self._drq = True  # CPU now writes sector data
        elif cmd == CMD_FLUSH_CACHE:
            self._flush_media()

    def _read_sectors(self) -> None:
        if self._media is None:
            self._err_reg = 0x04
            return
        off = self._lba * SECTOR_SIZE
        if off + SECTOR_SIZE > len(self._media):
            self._err_reg = 0x04
            return
        self._data = self._media[off:off + SECTOR_SIZE]
        self._drq = True

    def _write_sectors(self) -> None:
        pass  # data is captured byte-by-byte in _write_cs0 while DRQ

    def _commit_write(self) -> None:
        """Commit the just-received sector to the media buffer.

        Called when the 512th byte of a WRITE SECTORS transfer arrives.  The
        ATA protocol writes one sector per DRQ cycle; the LBA register holds the
        target for the first sector (multi-sector writes advance it, but the
        kernel issues one sector at a time).
        """
        if self._media is not None:
            off = self._lba * SECTOR_SIZE
            if off + SECTOR_SIZE <= len(self._media):
                self._media[off:off + SECTOR_SIZE] = self._data
                self._dirty = True
            # Advance LBA for potential multi-sector writes (kernel uses 1).
            self._lba += 1
        self._writing = False

    def _identify_data(self) -> bytearray:
        data = bytearray(SECTOR_SIZE)
        data[0:2] = b"\x40\x00"  # fixed device
        if self._media:
            nsectors = len(self._media) // SECTOR_SIZE
            data[6:8] = nsectors.to_bytes(2, "little")
            data[8:10] = (nsectors >> 16).to_bytes(2, "little")
        data[54:70] = b"8BITS-CF        "
        data[102:126] = b"8-BITS Z80 CF CARD            "
        return data

    def reset(self) -> None:
        self._drq = False
        self._err_reg = 0
        self._features = 0
        self._drive_head = 0xE0
        self._lba = 0
        self._count = 0
        self._data_idx = 0
        self._data = bytearray(SECTOR_SIZE)
        self._reset_pending = False
        self._writing = False


__all__ = ["CF"]
