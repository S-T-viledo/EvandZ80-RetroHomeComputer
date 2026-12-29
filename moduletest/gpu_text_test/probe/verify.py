"""Image checks; --emulate executes the read-only probe with z80==1.2.0."""
import argparse
import binascii
from pathlib import Path
import struct

root = Path(__file__).resolve().parent
args = argparse.ArgumentParser(description=__doc__)
args.add_argument('--emulate', action='store_true')
args = args.parse_args()
image = (root / 'OS.BIN').read_bytes()
payload = (root / 'probe.bin').read_bytes()
magic, version, hsize, flags, size, bss, entry, crc = struct.unpack('<4sBB5H', image[:16])
assert (magic, version, hsize, flags, bss, entry) == (b'Z8OS', 1, 16, 0, 0, 0)
assert image[16:] == payload and len(payload) == size and 0 < size <= 0x2B00
assert binascii.crc_hqx(payload, 0xFFFF) == crc
assert payload[:3] == b'\xc3\x09\xd0' and payload[8] == 0xC9
print(f'PASS: image={len(image)}, payload={size:04X}, CRC16={crc:04X}')
if args.emulate:
    from z80 import Z80Machine
    for status in (0x81, 0xC1, 0xFF, 0x00):
        cpu = Z80Machine()
        cpu.set_memory_block(0xD000, payload)
        cpu.pc = 0xD000
        output = bytearray()
        reads = [0, 0, 0, 0]

        def read(port):
            if port & 255 == 1:
                return 4
            assert 0x0040 <= port <= 0x0043, hex(port)
            reads[port - 0x40] += 1
            return status if port == 0x40 else 0

        def write(port, value):
            port &= 255
            assert port in (0, 1, 3), f'unexpected OUT {port:02X}'
            if port == 0:
                output.append(value)

        cpu.set_input_callback(read)
        cpu.set_output_callback(write)
        expected = f'RAW 40/41/42/43: {status:02X} 00 00 00 \r\n'.encode()
        for _ in range(1000):
            cpu.ticks_to_stop = 100_000
            cpu.run()
            if output.count(expected) >= 3:
                break
        else:
            raise AssertionError('probe stopped or output missing')
        assert min(reads) >= 3 * 4096 and max(reads) - min(reads) <= 1
        assert not cpu.iff1
        print(f'PASS: status={status:02X}, repeated reads={reads}, no GPU/CF writes')
