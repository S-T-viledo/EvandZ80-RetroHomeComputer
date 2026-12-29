from pathlib import Path
import binascii
import re
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SW = ROOT / 'software'


def expand(path):
    return re.sub(r'(?im)^\s*include\s+"/([^"]+)"',
                  lambda m: expand(SW / m[1]), path.read_text(encoding='utf8'))


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(dir=SW) as tmp:
        stage = Path(tmp)
        (stage / 'kernel.asm').write_text(expand(SW / 'src/kernel/KERNEL.ASM'), encoding='utf8')
        subprocess.run([ROOT / 'z88dk/bin/z80asm.exe', '-b', '-m', 'kernel.asm'],
                       cwd=stage, check=True)
        data = (stage / 'kernel.bin').read_bytes()
        print('Payload', hex(len(data)))
        if not data or len(data) > 0x2b00:
            raise ValueError('Kernel overlaps runtime area')
        crc = binascii.crc_hqx(data, 65535)
        header = struct.pack('<4sBB5H', b'Z8OS', 1, 16, 0, len(data), 0, 0, crc)
        (SW / 'bin/OS.BIN').write_bytes(header + data)
