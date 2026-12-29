"""Host-side build helper for lib80h (z88dk/sccz80).

Usage:
    python software/script/build_host.py <SOURCE.C> <OUT.ZE> [more .C ...]

The host library lives in software/hostlib and is never copied into the CF
image.  This script compiles the app plus hostlib with zcc, links the classic
z80 library, and packs the result into a Z8AP image that the emulator / Shell
can run directly.
"""
import binascii
import os
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SW = REPO / "software"
HOST = SW / "hostlib"
ZCC = REPO / "z88dk/bin/zcc.exe"
STAGE = SW / ".hostbuild"


def rewrite(text):
    inc = (HOST / "include").as_posix()
    src = (HOST / "src").as_posix()
    text = text.replace('"/LIB80/INCLUDE/', '"' + inc + '/')
    text = text.replace('"/LIB80/SRC/', '"' + src + '/')
    return text


def pack(payload, bss, out):
    crc = binascii.crc_hqx(payload, 0xFFFF)
    header = struct.pack("<4sBB5H", b"Z8AP", 1, 16, 0, len(payload), bss, 0, crc)
    out.write_bytes(header + payload)


def main(modules=None):
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    out = Path(sys.argv[2]).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    shutil.rmtree(STAGE, ignore_errors=True)
    STAGE.mkdir(parents=True)
    staged = []
    for i, arg in enumerate(sys.argv[1:]):
        if i == 1:
            continue
        src = Path(arg)
        if src.suffix.upper() != ".C":
            continue
        dst = STAGE / (f"app{i}.c")
        dst.write_text(rewrite(src.read_text(encoding="utf-8")), encoding="ascii", newline="\n")
        if i == 0:
            staged.insert(0, str(dst))
        else:
            staged.append(str(dst))
    # first source is the app; extra .C args are additional app modules
    app_src = Path(sys.argv[1])
    app_dst = STAGE / "app0.c"
    app_dst.write_text(rewrite(app_src.read_text(encoding="utf-8")), encoding="ascii", newline="\n")

    env = dict(os.environ)
    env["ZCCCFG"] = str(REPO / "z88dk/lib/config")
    env["PATH"] = str(REPO / "z88dk/bin") + os.pathsep + env.get("PATH", "")
    lib_c = []
    for src in sorted(HOST.joinpath("src").glob("*.C")):
        if modules is not None and src.stem.upper() not in modules:
            continue
        if src.name == "FLOAT.C":
            continue
        dst = STAGE / ("lib_" + src.stem.lower() + ".c")
        dst.write_text(rewrite(src.read_text(encoding="utf-8")), encoding="ascii", newline="\n")
        lib_c.append(str(dst))
    gate = STAGE / "gate.asm"
    gate.write_text((HOST / "asm/GATE.ASM").read_text(), newline="\n")
    cmd = [str(ZCC), "+z80", "-clib=classic", "-compiler=sccz80", "-Cc-noaltreg",
           "-O2", f"-crt0={(HOST/'asm/crt0.asm').as_posix()}",
           f"-I{(HOST/'include').as_posix()}", "-m", "-s",
           "-o", str(STAGE / "out.bin"), str(app_dst)] + staged[1:] + lib_c + [
           str(gate), "-lmath48"]
    r = subprocess.run(cmd, env=env, capture_output=True, text=True)
    if r.returncode != 0:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit("host build failed")
    payload = (STAGE / "out.bin").read_bytes()
    maps = sorted(STAGE.glob("*.map"))
    if not maps:
        raise SystemExit("no zcc map file")
    mtext = maps[0].read_text()
    def sym(name):
        m = re.search(rf'^{name}\s*=\s*\$([0-9A-Fa-f]+)', mtext, re.M)
        if not m:
            raise SystemExit(f"missing map symbol {name}")
        return int(m.group(1), 16)
    data_end = sym("__DATA_END_tail")
    bss_end = sym("__BSS_END_tail")
    want = data_end - 0x1000
    if len(payload) < want:
        raise SystemExit(f"payload {len(payload)} shorter than DATA_END span {want}")
    payload = payload[:want]
    bss = bss_end - data_end
    pack(payload, bss, out)
    shutil.rmtree(STAGE, ignore_errors=True)
    print(f"HOST BUILD OK payload={len(payload)} bss={bss} ze={out.stat().st_size} -> {out}")


if __name__ == "__main__":
    main()
