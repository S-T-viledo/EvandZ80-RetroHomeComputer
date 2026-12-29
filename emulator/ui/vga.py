"""VGA display backend: renders the GPU framebuffer to a host window.

The GPU device holds the framebuffer (text VRAM or the 640x480x8 graphics
pages).  This backend turns those bytes into pixels and shows them.  It is
optional -- if no display backend is attached the emulator still runs, the GPU
just has nowhere to show its output.

Two renderers are provided:

* :class:`PILRenderer` -- uses Pillow to draw into a Tk window (no external
  deps beyond Pillow, which is commonly available).
* :class:`HeadlessRenderer` -- writes PPM/PNG snapshots to disk (for CI).
"""

from __future__ import annotations

from .screen import snapshot, render_snapshot

from ..devices.gpu import GPU, FB_W, FB_H


class HeadlessRenderer:
    """Writes framebuffer snapshots to disk as PPM files."""

    def __init__(self, out_dir: str = ".") -> None:
        self.out_dir = out_dir
        self._frame = 0

    def render(self, gpu: GPU) -> None:
        self._frame += 1
        img = render_snapshot(snapshot(gpu, False))
        img.save(f"{self.out_dir}/gpu_{self._frame:05d}.ppm")

    def close(self) -> None:
        pass


class PILRenderer:
    """Renders the framebuffer into a Tk window via Pillow."""

    def __init__(self) -> None:
        try:
            from PIL import Image, ImageTk
            import tkinter as tk
        except ImportError as exc:
            raise SystemExit(
                "PILRenderer needs Pillow + tkinter: "
                "python -m pip install Pillow"
            ) from exc
        self._Image = Image
        self._ImageTk = ImageTk
        self._tk = tk
        self._root = tk.Tk()
        self._root.title("8-bits Z80 GPU")
        self._canvas = tk.Canvas(self._root, width=FB_W, height=FB_H,
                                 bg="black", highlightthickness=0)
        self._canvas.pack()
        self._photo = None

    def render(self, gpu: GPU) -> None:
        img = render_snapshot(snapshot(gpu, False))
        self._photo = self._ImageTk.PhotoImage(img)
        self._canvas.create_image(0, 0, anchor=self._tk.NW, image=self._photo)
        self._root.update_idletasks()

    def close(self) -> None:
        try:
            self._root.destroy()
        except Exception:
            pass


__all__ = ["HeadlessRenderer", "PILRenderer"]
