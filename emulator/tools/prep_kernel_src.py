"""Prepare the current kernel/shell/common source in the CF image so the
on-board ASM.ZE can build them.

The on-board assembler resolves INCLUDE paths against the CF root (absolute
paths like /COMMON/HW.INC). The host source tree uses relative paths
(../../common/hw.inc). This script copies the current source into CFCONTENT
with the include paths rewritten to absolute CF-root paths, then the CF image
is rebuilt.

Layout in CFCONTENT:
  /COMMON/        <- z80-os/common/*
  /KERNEL/        <- z80-os/kernel/src/*  (KERNEL.ASM, SHELL.ASM, FAT16/*)
"""
import os
import re
import shutil

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CFCONTENT = os.path.join(REPO, "z80-os", "CFCONTENT")
COMMON_SRC = os.path.join(REPO, "z80-os", "common")
KERNEL_SRC = os.path.join(REPO, "z80-os", "kernel", "src")

# Map of relative include prefix -> absolute CF-root prefix.
# The source uses "../../common/x" and "fat16/x" and bare "x.asm".
# Files whose base name exceeds 8 chars are renamed to fit 8.3 FAT16.
LONG_NAME_RENAMES = {
    "cf_pio_write.asm": "cfpio_wr.asm",
    "sio_format.asm": "sio_fmt.asm",
    "interrupts.asm": "irq.asm",
    "shell_loader.asm": "shld.asm",
    "cf_write_diag.asm": "cfdiag.asm",
}

def rewrite_include(match):
    path = match.group(1)
    # Normalize: strip quotes, handle relative forms.
    p = path.strip()
    if p.startswith("../../common/"):
        base = p[len("../../common/"):]
        base = LONG_NAME_RENAMES.get(base, base)
        return 'include "/COMMON/%s"' % base
    if p.startswith("common/"):
        base = p[len("common/"):]
        base = LONG_NAME_RENAMES.get(base, base)
        return 'include "/COMMON/%s"' % base
    if p.startswith("fat16/"):
        return 'include "/KERNEL/FAT16/%s"' % p[len("fat16/"):]
    # Bare filename (same dir as kernel.asm) -> /KERNEL/
    if "/" not in p:
        base = LONG_NAME_RENAMES.get(p, p)
        return 'include "/KERNEL/%s"' % base
    return match.group(0)


def copy_tree(src_dir, dst_dir, rewrite=True):
    os.makedirs(dst_dir, exist_ok=True)
    for fn in sorted(os.listdir(src_dir)):
        s = os.path.join(src_dir, fn)
        d = os.path.join(dst_dir, fn)
        if os.path.isdir(s):
            copy_tree(s, d, rewrite)
        elif os.path.isfile(s):
            with open(s, "r", encoding="utf-8", errors="replace") as f:
                content = f.read()
            if rewrite and (fn.lower().endswith((".asm", ".inc"))):
                # Rewrite include "..." paths.
                content = re.sub(r'include\s+"([^"]+)"', rewrite_include, content)
            # Uppercase the filename to match the CF convention, applying
            # 8.3 renames for long base names.
            lower = fn.lower()
            if lower in LONG_NAME_RENAMES:
                dname = LONG_NAME_RENAMES[lower].upper()
            else:
                dname = fn.upper()
            d = os.path.join(os.path.dirname(d), dname)
            with open(d, "w", encoding="utf-8", newline="\r\n") as f:
                f.write(content)
            print("  wrote %s" % os.path.relpath(d, CFCONTENT))


def main():
    # Clean previous build source.
    for d in ("COMMON", "KERNEL"):
        p = os.path.join(CFCONTENT, d)
        if os.path.isdir(p):
            shutil.rmtree(p)
    print("Copying /COMMON from z80-os/common:")
    copy_tree(COMMON_SRC, os.path.join(CFCONTENT, "COMMON"))
    print("Copying /KERNEL from z80-os/kernel/src:")
    copy_tree(KERNEL_SRC, os.path.join(CFCONTENT, "KERNEL"))
    print("Done. Rebuild the CF image with: python -m emulator.tools.make_cf_image")


if __name__ == "__main__":
    main()
