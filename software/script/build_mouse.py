"""Build MSDIAG.ZE (default) or KMTEST.ZE with python -m pip install pyz80."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from build_host import SW, pack

src = SW / "src"
name = sys.argv[1] if len(sys.argv) > 1 else "MSDIAG"
if name not in ("MSDIAG", "KMTEST"):
    raise SystemExit("Usage: build_mouse.py [MSDIAG|KMTEST]")
app = (src / f"app/{name}/{name}.ASM").read_text()
driver = (src / "common/MOUSE.INC").read_text()
app = app.replace('include "MOUSE.INC"', driver)
for include in ("ABI.INC", "HW.INC"):
    defs = (src / "common" / include).read_text(encoding="utf-8")
    used = [f"{key}: equ {value}" for key, value in
            re.findall(r"^(\w+)\s+equ\s+(\w+)", defs, re.M)
            if re.search(rf"\b{key}\b", app)]
    app = app.replace(f'        include "{include}"', "\n".join(used))
app = re.sub(r"'(.)'", lambda m: str(ord(m[1])), app)
app = re.sub(r'"([^"]*)"', lambda m: ",".join(map(str, m[1].encode())), app)
with tempfile.TemporaryDirectory(dir=SW) as work:
    path = Path(work)
    (path / "ms.asm").write_text(app)
    subprocess.run([sys.executable, "-m", "pyz80.pyz80", "--obj=ms.bin",
                    "ms.asm"], cwd=work, check=True)
    pack((path / "ms.bin").read_bytes(), 0, SW / f"bin/{name}.ZE")
