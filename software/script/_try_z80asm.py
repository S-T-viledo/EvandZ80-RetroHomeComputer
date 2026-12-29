import subprocess, shutil, struct, binascii, sys, os
from pathlib import Path
REPO = Path(r"D:\evand\Documents\someSourceCode\8-bits")
STAGE = REPO / "tmp" / "kbuild"
if STAGE.exists(): shutil.rmtree(STAGE)
STAGE.mkdir(parents=True)
# copy SRC tree
shutil.copytree(REPO/"software/src/common", STAGE/"SRC/COMMON")
shutil.copytree(REPO/"software/src/kernel", STAGE/"SRC/KERNEL")
# rewrite absolute includes -> relative to SRC dir
for p in STAGE.rglob("*"):
    if p.suffix.lower() in (".asm",".inc"):
        t = p.read_text(encoding="utf-8", errors="replace")
        if '"/SRC/' in t:
            p.write_text(t.replace('"/SRC/', '"'), encoding="utf-8")
z80asm = REPO/"z88dk/bin/z80asm.exe"
out = STAGE/"os.bin"
cmd = [str(z80asm), "-b", "-o=" + str(out), "-I=" + str(STAGE/"SRC"), str(STAGE/"SRC/KERNEL/KERNEL.ASM")]
print("RUN:", " ".join(cmd))
r = subprocess.run(cmd, capture_output=True, text=True, cwd=str(STAGE))
print("rc", r.returncode)
print((r.stdout or "")[-2000:])
print("---stderr---")
print((r.stderr or "")[-2000:])
if out.exists():
    print("output size", out.stat().st_size)
