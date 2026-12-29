"""GPU screen renderer for the GUI window.

Turns the GPU device's state (text VRAM or the 640x480x8 graphics pages) into a
PIL image the window can display.  Text mode uses a real 8x16 bitmap font so the
shell's 80x30 screen looks like the physical machine; graphics mode maps the
RGB332 framebuffer to colour.

This is display-only: it never writes back to the GPU, so it is safe to call
from the GUI thread while the emulator thread is running (it reads a snapshot
of the VRAM / page bytes).
"""

from __future__ import annotations

from ..devices.gpu import TEXT_COLS, TEXT_ROWS, FB_W, FB_H

def expand3(v):
    return (v << 5) | (v << 2) | (v >> 1)


PALETTE = bytes(c for v in range(256) for c in (
    expand3(v >> 5), expand3((v >> 2) & 7), (v & 3) * 85))


def render_text(vram: bytes, cols=TEXT_COLS, rows=TEXT_ROWS, scale=1, cursor=None):
    from ..devices.font import FONT, BOLD
    from PIL import Image
    width = cols * 8
    pixels = bytearray(width * rows * 16)
    vram = bytes(vram)
    tiles = {}
    for i in range(min(cols * rows, len(vram) // 4)):
        cell = vram[i*4:i*4+4]
        code, fg, bg, attr = cell
        if cell not in tiles:
            glyph = (BOLD if attr & 1 else FONT).get(code, [0]*16)
            tiles[cell] = [bytes(fg if bits & (128 >> x) else bg for x in range(8))
                           for bits in glyph]
        row, col = divmod(i, cols)
        offset = row * 16 * width + col * 8
        for y, line in enumerate(tiles[cell]):
            pixels[offset:offset+8] = bytes([fg])*8 if y >= 14 and cursor == (col, row) else line
            offset += width
    img = render_graphics(pixels, width, rows*16)
    return img if scale == 1 else img.resize((width*scale, rows*16*scale), Image.Resampling.NEAREST)


def render_graphics(fb: bytes, w: int = FB_W, h: int = FB_H):
    """Render an RGB332 framebuffer (1 byte/px) to a PIL image."""
    from PIL import Image
    img = Image.frombytes("P", (w, h), bytes(fb))
    img.putpalette(PALETTE)
    return img.convert("RGB")


def snapshot(gpu, blink):
    media = gpu.media
    with media.lock:
        if media.frame is not None:
            return media.mode, media.frame, None
    if gpu.mode_active:
        return "graphics", gpu.display_frame(), None
    cursor = (gpu.cursor_col, gpu.cursor_row) if blink else None
    return "text", bytes(gpu.vram), cursor


def render_snapshot(frame):
    from PIL import Image
    from ..devices.media import WIDE, MOVIE
    mode, data, cursor = frame
    if mode == "text":
        return render_text(data, cursor=cursor)
    if mode == WIDE:
        return Image.frombytes("RGB", (640, 480), data, "raw", "BGR;16")
    if mode == MOVIE:
        return render_graphics(data, 320, 240).resize((640, 480), Image.Resampling.NEAREST)
    return render_graphics(data)


__all__ = ["render_text", "render_graphics"]
