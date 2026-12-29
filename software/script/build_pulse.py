"""Build PULSE with the host PSG, FAT16 and graphics libraries."""
import os
import struct
import sys
import tempfile
from pathlib import Path
import build_host
import pulse_fugue

sw = build_host.SW
with tempfile.TemporaryDirectory(dir=sw) as work:
    os.environ.update(TEMP=work, TMP=work, TMPDIR=work)
    binary = Path(work) / 'PULSE.ZE'
    score = Path(work) / 'FUGUE.C'
    project = pulse_fugue.project()
    compact = project[:32] + pulse_fugue.score()
    score.write_text('unsigned char fugue[]={\n' + ''.join(
        ','.join(map(str, compact[i:i+16]))+',\n' for i in range(0,len(compact),16)
    )+'};\n', encoding='ascii')
    sys.argv[1:] = [str(sw / 'src/app/pulse/PULSE.C'), str(binary), str(score)]
    build_host.main({'HOSTGLUE', 'HOSTGPU', 'STRING', 'MOUSE', 'PSG', 'FS'})
    data = binary.read_bytes()
    size, bss = struct.unpack_from('<HH', data, 8)
    if size + bss > 0xb400:
        raise SystemExit('Too large for the application slot')
    print(f'PULSE uses {size+bss} bytes, headroom {0xb400-size-bss}')
    (sw / 'bin/PULSE.ZE').write_bytes(data)
    (sw / 'src/app/pulse/PULSE99.PLS').write_bytes(project)
