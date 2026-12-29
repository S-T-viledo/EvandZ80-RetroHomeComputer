"""Check the CF image; optionally execute its Z80 machine code against a GPU model.

python verify.py
python verify.py --emulate   # optional dependency: z80==1.2.0
The model checks protocol/software behavior, not FPGA electrical/CDC timing.
"""

import argparse
import binascii
from pathlib import Path
import re
import struct


ROOT = Path(__file__).resolve().parent


def check_image():
    image = (ROOT / "OS.BIN").read_bytes()
    payload = (ROOT / "gpu_text_test.bin").read_bytes()
    magic, version, header_size, flags, size, bss, entry, crc = struct.unpack(
        "<4sBB5H", image[:16]
    )
    assert (magic, version, header_size, flags) == (b"Z8OS", 1, 16, 0)
    assert size == len(payload) and image[16:] == payload
    assert bss == entry == 0
    assert 0 < size <= 0x2B00
    assert binascii.crc_hqx(payload, 0xFFFF) == crc
    symbols = {
        name: int(value, 16)
        for name, value in re.findall(
            r"^(\w+)\s*=\s*\$([0-9A-Fa-f]+)",
            (ROOT / "gpu_text_test.map").read_text(),
            re.MULTILINE,
        )
    }
    assert payload[:3] == b"\xc3" + struct.pack("<H", symbols["start"])
    assert symbols["start"] == 0xD009 and payload[8] == 0xC9
    assert symbols["payload_end"] == 0xD000 + size
    print(f"PASS: Z8OS header, D000 entry, bounds, CRC16={crc:04X}; {len(image)} bytes")
    return payload, symbols


class GPU:
    """Behavioral Stage 3B registers, 2400 cells, and deliberately delayed Busy."""

    def __init__(self, fault=None):
        self.fault = fault
        self.column = self.row = self.pending = 0
        self.fg, self.bg, self.attr = 255, 0, 0
        self.error = False
        self.args = []
        self.remaining = None
        self.busy_reads = 8
        self.busy_samples = 0
        self.writes = 0
        self.characters = 0
        self.cells = [None] * 2400
        if fault == "recover":
            self.pending, self.error = 2, True

    def read(self, port):
        if self.fault == "absent_ff":
            return 255
        if self.fault == "absent_00":
            return 0
        if port == 0x40:
            busy = self.busy_reads > 0 or self.fault == "busy"
            if self.busy_reads:
                self.busy_reads -= 1
            self.busy_samples += int(busy)
            return 0x80 | (0x40 if self.error else 0) | (
                4 if self.pending else 0
            ) | (2 if busy else 1)
        return {0x41: self.pending, 0x42: self.column, 0x43: self.row}[port]

    def put(self, value):
        self.characters += 1
        if self.fault == "drop_char" and self.characters == 1:
            return
        if self.fault == "sticky" and self.characters == 1:
            self.error = True
            return
        addr = self.row * 80 + self.column
        self.cells[addr] = (value, self.fg, self.bg, self.attr)
        addr = (addr + 1) % 2400
        self.row, self.column = divmod(addr, 80)

    def write(self, port, value):
        # The test must never try to write while the modeled device is busy.
        assert not self.busy_reads and self.fault != "busy"
        self.writes += 1
        if port == 0x42:
            self.put(value)
        elif port == 0x40:
            assert value in range(8), f"unknown command {value:02X}"
            self.pending = value
            self.args = []
            self.remaining = None
            if value == 0:
                self.error = False
            elif value == 1:
                self.cells = [(32, self.fg, self.bg, self.attr)] * 2400
                self.column = self.row = self.pending = 0
                self.busy_reads = 16
        elif port == 0x41:
            assert self.pending in range(2, 8), "parameter without a command"
            if self.pending == 2:
                self.args.append(value)
                if len(self.args) == 2:
                    self.column, self.row = min(self.args[0], 79), min(value, 29)
                    self.pending = 0
            elif self.pending in (3, 4, 5):
                setattr(self, {3: "fg", 4: "bg", 5: "attr"}[self.pending], value)
                self.pending = 0
            elif self.pending == 6:
                self.put(value)
                self.pending = 0
            else:
                if self.remaining is None:
                    self.remaining = value
                else:
                    self.put(value)
                    self.remaining -= 1
                if self.remaining == 0:
                    self.pending = 0
        else:
            raise AssertionError(f"write to reserved port {port:02X}")


def run_machine(payload, symbols, fault=None):
    from z80 import Z80Machine

    cpu = Z80Machine()
    cpu.set_memory_block(0xD000, payload)
    cpu.pc = 0xD000
    gpu = GPU(fault)
    serial = bytearray()

    def read(port):
        port &= 255  # mainboard decodes A7..A0, not the high I/O address byte
        if port == 1:
            return 4  # SIO transmitter empty
        assert 0x40 <= port <= 0x43, f"unexpected IN {port:02X}"
        return gpu.read(port)

    def write(port, value):
        port &= 255
        if port == 0:
            serial.append(value)
        elif port in (1, 3):
            pass  # SIO initialization
        else:
            # In particular, this excludes CF commands and the ROM-disable port.
            assert 0x40 <= port <= 0x43, f"unexpected OUT {port:02X}"
            gpu.write(port, value)

    cpu.set_input_callback(read)
    cpu.set_output_callback(write)
    stops = {symbols["test_done"], symbols["test_failed"]}
    for address in stops:
        cpu.set_breakpoint(address)
    for _ in range(4000):
        cpu.ticks_to_stop = 100_000
        cpu.run()
        if cpu.pc in stops:
            break
    else:
        raise AssertionError(f"program did not finish; PC={cpu.pc:04X}")
    return cpu, gpu, serial.decode("ascii")


def check_screen(gpu):
    assert all(cell is not None for cell in gpu.cells)

    def text(column, row, count):
        start = row * 80 + column
        return bytes(cell[0] for cell in gpu.cells[start:start + count]).decode("ascii")

    title = "Z80 -> FPGA TEXT VRAM OK"
    assert text(2, 1, len(title)) == title
    for row in range(29):
        assert text(0, row, 1) == text(79, row, 1) == "|"
    assert text(0, 29, 1) == "@" and text(79, 29, 1) == "#"
    for row, color in enumerate((255, 224, 28, 252, 3, 227, 31, 146), 8):
        assert gpu.cells[row * 80 + 4][1:] == (color, 0, row & 1)
    assert gpu.cells[18 * 80 + 2][1:] == (255, 0, 0)
    assert gpu.cells[19 * 80 + 2][1:] == (255, 0, 1)
    assert gpu.cells[22 * 80 + 2][1:] == (255, 3, 1)
    assert (gpu.column, gpu.row, gpu.pending, gpu.error) == (0, 0, 0, False)


def check_emulation(payload, symbols):
    for fault in (None, "recover"):
        cpu, gpu, output = run_machine(payload, symbols, fault)
        assert cpu.pc == symbols["test_done"], output
        assert "GPU BUS TEST PASS" in output and "GPU FAIL" not in output
        assert gpu.busy_samples == 40  # initialization + two clear operations
        assert cpu.sp == 0xD000 and not cpu.iff1
        check_screen(gpu)
        print(f"PASS: machine-code run ({fault or 'normal'}), 8 stages, VRAM/attributes/borders")

    for fault, error, stage in (
        ("absent_ff", 0xE1, 1),
        ("absent_00", 0xE1, 1),
        ("busy", 0xE2, 1),
        ("sticky", 0xE3, 5),
        ("drop_char", 0xE5, 5),
    ):
        cpu, gpu, output = run_machine(payload, symbols, fault)
        assert cpu.pc == symbols["test_failed"], output
        assert f"GPU FAIL stage={stage:02X} error={error:02X}" in output, output
        assert "GPU BUS TEST PASS" not in output
        if stage == 1:
            assert gpu.writes == 0
        print(f"PASS: fault {fault} stops with stage={stage:02X}, error={error:02X}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--emulate", action="store_true")
    args = parser.parse_args()
    payload, symbols = check_image()
    if args.emulate:
        check_emulation(payload, symbols)
