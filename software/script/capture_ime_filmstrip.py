"""Capture IME demo frames from the emulator running EDITCJK.ZE.

Drives one keystroke at a time and snapshots the GPU framebuffer at chosen
points so the Pinyin candidate bar (typing letters -> numbered candidates ->
commit -> Chinese appears) is visible.  Writes tmp/ime_frames/NN_*.png and a
montage tmp/ime_filmstrip.png.
"""
import sys
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"
OUTDIR = REPO / "tmp/ime_frames"
FB_W = 640

# (key, snapshot_name after processing) -- spaces commit a syllable
SEQ = [
    ("n", None), ("i", "01_ni_composing"),
    (" ", "02_ni_commit"),
    ("h", None), ("a", None), ("o", "03_hao_composing"),
    (" ", "04_hao_commit"),
    ("z", None), ("h", None), ("o", None), ("n", None), ("g", "05_zhong_composing"),
    (" ", None),
    ("w", None), ("e", None), ("n", "06_wen_composing"),
    (" ", "07_final"),
]


def rgb332(v):
    return (((v >> 5) & 7) * 255 // 7, ((v >> 2) & 7) * 255 // 7, (v & 3) * 255 // 3)


def save_page(m, path):
    pg = bytes(m.gpu.pages[m.gpu.page_fill])
    im = Image.new("RGB", (FB_W, 480))
    px = im.load()
    for i, v in enumerate(pg):
        px[i % FB_W, i // FB_W] = rgb332(v)
    im.save(path)
    return im


def main():
    OUTDIR.mkdir(parents=True, exist_ok=True)
    rom = ROM.read_bytes(); cf = CF.read_bytes()
    m = Machine(rom=rom, cf_image=cf)
    b = ScriptedBackend(); m.set_serial_backend(b)
    m.run_ticks(14_000_000)
    b.push_line("RUN /BIN/EDITCJK.ZE")
    m.run_ticks(30_000_000)
    tiles = []
    for key, snap in SEQ:
        b.push(key.encode("ascii"))
        m.run_ticks(6_000_000)
        if snap:
            im = save_page(m, OUTDIR / f"{snap}.png")
            tiles.append((snap, im.copy()))
            print("snapshot", snap)
    # ESC to exit cleanly
    b.push(b"\x1b"); m.run_ticks(6_000_000)
    m.close()

    # montage (2 cols)
    sc = 0.6; tw, th = int(640 * sc), int(480 * sc)
    cols = 2; rows = (len(tiles) + cols - 1) // cols
    M = Image.new("RGB", (tw * cols, th * rows + rows * 2), (30, 30, 30))
    for i, (name, im) in enumerate(tiles):
        M.paste(im.resize((tw, th)), ((i % cols) * tw, (i // cols) * (th + 2)))
    out = REPO / "tmp/ime_filmstrip.png"
    M.save(out)
    print("wrote", out, M.size, "frames:", [n for n, _ in tiles])


if __name__ == "__main__":
    main()
