"""Verify the CF write-trace image, optionally emulating with z80==1.2.0."""
import argparse
import binascii
import importlib.util
from pathlib import Path
import struct

root = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--emulate', action='store_true')
args = parser.parse_args()
image = (root / 'OS.BIN').read_bytes()
payload = (root / 'write_probe.bin').read_bytes()
magic, version, hsize, flags, size, bss, entry, crc = struct.unpack('<4sBB5H', image[:16])
assert (magic, version, hsize, flags, bss, entry) == (b'Z8OS', 1, 16, 0, 0, 0)
assert image[16:] == payload and len(payload) == size and 0 < size <= 0x2B00
assert binascii.crc_hqx(payload, 0xFFFF) == crc
assert payload[:3] == b'\xc3\x09\xd0' and payload[8] == 0xC9
print(f'PASS: image={len(image)}, payload={size:04X}, CRC16={crc:04X}')

if args.emulate:
    from z80 import Z80Machine
    spec = importlib.util.spec_from_file_location('gpu_model', root.parent / 'verify.py')
    model = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(model)
    for corrupt in (False, True):
        cpu = Z80Machine()
        cpu.set_memory_block(0xD000, payload)
        cpu.pc = 0xD000
        gpu = model.GPU()
        gpu.busy_reads = 0
        output = bytearray()
        trace = []
        injected = [False]

        def read(port):
            if port & 255 == 1:
                return 4
            assert 0x0040 <= port <= 0x0043, hex(port)
            return gpu.read(port)

        def write(port, value):
            if port & 255 in (0, 1, 3):
                if port & 255 == 0:
                    output.append(value)
                return
            assert port in (0x0040, 0x0041), hex(port)
            trace.append((port, value))
            if corrupt and not injected[0] and (port, value) == (0x40, 2):
                injected[0] = True
                gpu.error = True  # model a bad opcode captured by the FPGA
            elif port == 0x41 and gpu.pending == 0:
                gpu.error = True  # RTL sets sticky error on orphan parameters
            else:
                gpu.write(port, value)

        cpu.set_input_callback(read)
        cpu.set_output_callback(write)
        end = b'41<-FF FG DATA  : 81 00 25 0B \r\n'
        for _ in range(2000):
            cpu.ticks_to_stop = 100_000
            cpu.run()
            if output.count(end) >= 2:
                break
        else:
            raise AssertionError(output.decode())
        expected = [(0x40, 0), (0x40, 2), (0x41, 37), (0x41, 11),
                    (0x40, 0), (0x40, 3), (0x41, 255)]
        assert trace[:14] == expected * 2
        text = output.decode()
        if corrupt:
            assert '40<-02 CURSOR   : C1 00 00 00' in text
            assert '41<-0B ROW      : C1 00 00 00' in text
        else:
            assert '40<-02 CURSOR   : 85 02 00 00' in text
            assert '41<-25 COLUMN   : 85 02 00 00' in text
        assert '41<-0B ROW      : 81 00 25 0B' in text
        assert gpu.fg == 255 and gpu.characters == 0
        assert not cpu.iff1 and not gpu.error
        print(f'PASS: {"corrupt command + recovery" if corrupt else "normal write trace"}')
