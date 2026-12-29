"""Build the self-hosted CompactFlash image from software/.

The image mirrors software/ at the CF root:
    /BIN  /SRC  /LIB80  /DOC  /SH
OS.BIN and SHELL.BIN are also placed at the root because the frozen boot ROM
loads OS.BIN from the root, and the kernel loads SHELL.BIN from the root.

Excluded from the image: software/script (host tooling) and
software/src/app/legacy (host-only reference archive with long filenames).
"""
import shutil
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SW = REPO / "software"
sys.path.insert(0, str(REPO))
from emulator.tools.make_cf_image import build as build_image


def is83(name):
    stem, dot, ext = name.partition('.')
    if dot:
        return 1 <= len(stem) <= 8 and 1 <= len(ext) <= 3
    return 1 <= len(name) <= 8


def copy_tree(src, dst):
    if not src.is_dir():
        return
    dst.mkdir(parents=True, exist_ok=True)
    for p in src.iterdir():
        if p.is_dir():
            copy_tree(p, dst / p.name)
        elif p.is_file():
            shutil.copyfile(p, dst / p.name)


def main():
    out = SW / "cf_image.img"
    stage = SW / ".stage" / "root"
    shutil.rmtree(SW / ".stage", ignore_errors=True)
    stage.mkdir(parents=True)
    copy_tree(SW / "bin", stage / "BIN")
    for n in ("OS.BIN", "SHELL.BIN"):
        shutil.copyfile(SW / "bin" / n, stage / n)
    copy_tree(SW / "src/common", stage / "SRC/COMMON")
    copy_tree(SW / "src/kernel", stage / "SRC/KERNEL")
    copy_tree(SW / "src/app/compiler", stage / "SRC/APP/COMPILER")
    copy_tree(SW / "src/app/KMTEST", stage / "SRC/APP/KMTEST")
    copy_tree(SW / "src/app/MSDIAG", stage / "SRC/APP/MSDIAG")
    copy_tree(SW / "src/app/hello", stage / "SRC/APP/HELLO")
    copy_tree(SW / "src/app/basic", stage / "SRC/APP/BASIC")
    copy_tree(SW / "src/app/template", stage / "SRC/APP/TEMPLATE")
    copy_tree(SW / "src/app/demo", stage / "SRC/APP/DEMO")
    copy_tree(SW / "src/app/voxel", stage / "SRC/APP/VOXEL")
    copy_tree(SW / "lib80", stage / "LIB80")
    (stage / "LIB80/OBJ").mkdir(exist_ok=True)
    # C80 emits INCLUDE "/SRC/C80/LIB/FLOAT.ASM" for float code; provide the
    # runtime at that fixed compatibility path.
    fdir = stage / "SRC/C80/LIB"
    fdir.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(SW / "lib80/asm/FLOAT.ASM", fdir / "FLOAT.ASM")
    copy_tree(SW / "doc", stage / "DOC")
    copy_tree(SW / "sh", stage / "SH")

    bad = []
    for p in stage.rglob("*"):
        for part in p.relative_to(stage).parts:
            if not is83(part):
                bad.append(p.relative_to(stage).as_posix())
                break
    if bad:
        raise SystemExit("Non-8.3 paths in CF tree:\n  " + "\n  ".join(sorted(set(bad))[:40]))
    build_image(str(stage), str(out))
    shutil.rmtree(SW / ".stage", ignore_errors=True)
    print(f"CF image: {out}")


if __name__ == "__main__":
    main()
