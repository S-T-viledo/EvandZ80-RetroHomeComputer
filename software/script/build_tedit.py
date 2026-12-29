"""Build TEDIT using the generated EDITCJK tables and a minimal host library."""
from pathlib import Path
import os
import struct
import sys
import tempfile

import build_host

sw = build_host.SW
ime = (sw / 'src/app/editcjk/EDITCJK.C').read_text(encoding='utf8')
source = (sw / 'src/app/tedit/TEDIT.C').read_text(encoding='ascii')
tables = '\n'.join(line for line in ime.splitlines()
                   if line.startswith(('static const unsigned', '#define IME_NSYL')))
lookup = ime[ime.index('unsigned int cn_punct'):ime.index('void redraw_row')]
with tempfile.TemporaryDirectory(dir=sw) as folder:
    app = Path(folder) / 'TEDIT.C'
    app.write_text(source.replace('/* IME */', tables + '\n' + lookup), encoding='ascii')
    os.environ.update(TEMP=folder, TMP=folder, TMPDIR=folder)
    binary = Path(folder) / 'TEDIT.ZE'
    sys.argv[1:] = [str(app), str(binary)]
    build_host.main({'HOSTGLUE', 'HOSTGPU', 'FS', 'STRING'})
    data = binary.read_bytes()
    payload, bss = struct.unpack_from('<HH', data, 8)
    if payload + bss > 0xb400:
        raise SystemExit(f'TEDIT exceeds app memory by {payload + bss - 0xb400} bytes')
    (sw / 'bin/TEDIT.ZE').write_bytes(data)
