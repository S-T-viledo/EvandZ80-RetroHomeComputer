"""Assemble the target BASIC sources and package a Z8AP executable."""
import re
import tempfile
import subprocess
from pathlib import Path
from build_host import SW, pack


def expand(path):
    def include(m):
        p = m[1]
        return expand(SW / p[1:] if p.startswith("/") else path.parent / p)

    return re.sub(r'(?im)^\s*include\s+"([^"]+)"', include, path.read_text())


with tempfile.TemporaryDirectory(dir=SW) as tmp:
    root = Path(tmp)
    src = expand(SW / "src/app/basic/BASIC.ASM")
    (root / "basic.asm").write_text(src)
    subprocess.run(
        [SW.parent / "z88dk/bin/z80asm.exe", "-b", "-m", "basic.asm"],
        cwd=root,
        check=True,
    )
    data = (root / "basic.bin").read_bytes()
    print(len(data))
    if 0x1000 + len(data) + 500 > 0xC380:
        raise ValueError("BASIC overlaps workspace")
    pack(data, 500, SW / "bin/BASIC.ZE")
