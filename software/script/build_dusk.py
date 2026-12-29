"""Build DUSK and embed its actual RAM footprint into System Info."""
import os
import struct
import sys
import tempfile
from pathlib import Path

import build_host

sw = build_host.SW
with tempfile.TemporaryDirectory(dir=sw) as work:
    os.environ.update(TEMP=work, TMP=work, TMPDIR=work)
    binary = Path(work) / 'DUSK.ZE'
    app = sw / 'src/app/dusk/DUSK.C'
    sys.argv[1:] = [str(app), str(binary)]
    build_host.main({'HOSTGLUE', 'HOSTGPU', 'STRING', 'MOUSE'})
    data = binary.read_bytes()
    size, bss = struct.unpack_from('<HH', data, 8)
    used = size + bss
    room = 0xb400 - used
    print(f'DUSK uses {used} bytes, headroom {room}')
    if room < 0:
        raise SystemExit('Too large for the application slot')
    payload = data[16:]
    for marker, value in [(b'@USED@', used), (b'@FREE@', room)]:
        assert payload.count(marker) == 1
        payload = payload.replace(marker, str(value).encode().ljust(6, b'\0'))
    build_host.pack(payload, bss, sw/'bin/DUSK.ZE')
