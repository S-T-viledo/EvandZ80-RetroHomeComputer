"""GUI window for the 8-bits Z80 emulator.

Opens a single window that mirrors the physical machine:

* **Screen** -- the GPU output (80x30 text or 640x480x8 graphics), rendered
  live.  This is the "monitor" you would wire to the board.
* **Console** -- the serial console (SIO A).  Type here to send bytes to the
  Z80 (the OS treats serial input as a keyboard); the shell's output appears.
* **Debug** -- registers, flags, PC/SP, single-step / continue / breakpoints,
  a memory viewer and a disassembly window.  An in-window command entry runs
  the same debugger commands as the CLI.

The emulator runs in a background thread; the GUI polls it (via ``after``) and
re-renders the screen, console and debug panels.  This keeps the Tk main loop
responsive while the Z80 runs at full speed.

Usage::

    python -m emulator.ui.window --rom <rom.bin> [--cf <image.img>]
"""

from __future__ import annotations

import queue
import sys
import threading
import time

import tkinter as tk
from tkinter import scrolledtext

from ..core.machine import Machine
from ..debugger.core import DebugSession, flag_string, eval_expr
from ..devices.ps2 import PS2
from ..devices import raster
from ..devices.media import PHOTO, MOVIE, MUSIC, WIDE
from ..devices.psg import Mixer, RATE
from ..core.bus import SYSTEM_CLOCK_HZ
from .screen import snapshot, render_snapshot

# How often (ms) the GUI polls the emulator thread.
POLL_MS = 15
# Ticks to run per poll while "running" (0 = run until breakpoint).
RUN_TICKS_PER_POLL = SYSTEM_CLOCK_HZ // 200


class EmuThread(threading.Thread):
    """Runs the machine in the background.

    The GUI posts commands (step / continue / reset / breakpoint) to a queue;
    the thread services them between render polls.  A ``_lock`` guards the
    machine so the GUI can read registers / memory safely.
    """

    def __init__(self, machine: Machine) -> None:
        super().__init__(daemon=True)
        self.machine = machine
        self.session = DebugSession(machine)
        self.cmd_q: "queue.Queue" = queue.Queue()
        self._lock = threading.RLock()
        self._running = False
        self._shutdown = threading.Event()

    def post(self, fn, *args) -> None:
        self.cmd_q.put((fn, args))

    def start_running(self) -> None:
        self._running = True
        if self.ident is None:
            self.start()

    def stop_running(self) -> None:
        self._running = False

    def run(self) -> None:
        deadline = time.monotonic()
        while not self._shutdown.is_set():
            try:
                while True:
                    fn, args = self.cmd_q.get_nowait()
                    with self._lock:
                        fn(*args)
            except queue.Empty:
                pass
            if self._running:
                with self._lock:
                    self.machine.enable_flat_ram(self.session.breakpoints)
                    self.session.continue_(RUN_TICKS_PER_POLL)
                    if self.machine.cpu.pc in self.session.breakpoints:
                        self.stop_running()
                now = time.monotonic()
                deadline = max(deadline + RUN_TICKS_PER_POLL / SYSTEM_CLOCK_HZ, now - .02)
                time.sleep(max(0, deadline - now))
            else:
                time.sleep(.005)
                deadline = time.monotonic()

    def stop(self) -> None:
        self._shutdown.set()
        if self.ident is not None:
            self.join()


class EmulatorWindow:
    """The main GUI window: screen + console + debug panels."""

    def __init__(self, machine: Machine, emu: EmuThread, mute=False) -> None:
        self.machine = machine
        self.emu = emu
        self.session = emu.session

        self.root = tk.Tk()
        self.root.title("8-bits Z80 Emulator")
        self.root.geometry("1180x820")
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)

        top = tk.Frame(self.root)
        top.pack(side=tk.TOP, fill=tk.BOTH, expand=True)

        self.screen_frame = tk.LabelFrame(top, text="Screen (GPU)")
        self.screen_frame.pack(side=tk.LEFT, fill=tk.BOTH, expand=True, padx=4, pady=4)
        self.status = tk.Label(self.screen_frame, anchor="w", font=("Consolas", 10))
        self.status.pack(side=tk.BOTTOM, fill=tk.X)
        self._stats_at = time.monotonic()
        self._stats_cycles = self._updates = 0
        self.screen_label = tk.Label(self.screen_frame, bg="black", takefocus=True,
                                     highlightthickness=2, highlightcolor="#39a8cd")
        self.screen_label.pack(fill=tk.BOTH, expand=True)
        self._photo = None
        self._last_frame = None
        self._next_debug = 0
        self.ps2 = PS2(machine)
        self.held = {}
        self.buttons = 0
        self.captured = False
        self.results = queue.Queue()
        self.screen_frame.configure(text="GPU  |  Click for keyboard and mouse  |  F12 releases")
        screen = self.screen_label
        screen.bind("<KeyPress>", lambda e: self._key(e, True))
        screen.bind("<KeyRelease>", lambda e: self._key(e, False))
        screen.bind("<FocusOut>", self._release)
        screen.bind("<Motion>", self._motion)
        screen.bind("<ButtonPress>", lambda e: self._button(e, True))
        screen.bind("<ButtonRelease>", lambda e: self._button(e, False))
        screen.after_idle(screen.focus_set)
        self.stream = None
        if not mute:
            try:
                import sounddevice as sd
                self.mixer = Mixer(machine.gpu.psg)
                self.stream = sd.RawOutputStream(samplerate=RATE, channels=1, dtype="int16",
                                                 blocksize=512, callback=self._audio)
                self.stream.start()
                machine.gpu.media.external_clock = True
            except Exception as exc:
                self.root.title("8-bits Z80 Emulator | Audio unavailable")
                print("PSG audio unavailable:", exc, file=sys.stderr)

        self.debug_frame = tk.LabelFrame(top, text="Debug")
        self.debug_frame.pack(side=tk.RIGHT, fill=tk.BOTH, expand=True, padx=4, pady=4)
        self._build_debug_panel()

        self.console_frame = tk.LabelFrame(self.root, text="Console (SIO A)")
        self.console_frame.pack(side=tk.BOTTOM, fill=tk.X, padx=4, pady=4)
        self.console_text = scrolledtext.ScrolledText(
            self.console_frame, height=6, state=tk.DISABLED,
            font=("Consolas", 10), bg="#101010", fg="#00ff00")
        self.console_text.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        self.console_entry = tk.Entry(self.console_frame, font=("Consolas", 10))
        self.console_entry.pack(side=tk.LEFT, fill=tk.Y, padx=(4, 0))
        self.console_entry.bind("<Return>", self._on_console_send)

        self.console_q: "queue.Queue" = queue.Queue()
        machine.set_serial_backend(_GuiSerialBackend(self.console_q))

        self._poll()

    def _audio(self, output, frames, timing, status):
        if self.mixer.psg is not self.machine.gpu.psg:
            self.mixer = Mixer(self.machine.gpu.psg)
        if self.emu._running:
            output[:] = self.machine.gpu.media.mix(self.mixer.render(frames), status.output_underflow)
        else:
            output[:] = bytes(frames * 2)

    def _key(self, event, down):
        if event.keysym == "F12":
            self._release()
            self.cmd_entry.focus_set()
        elif down:
            name = self.held.setdefault(event.keycode, event.keysym)
            self.emu.post(self.ps2.key, name, True)
        elif event.keycode in self.held:
            self.emu.post(self.ps2.key, self.held.pop(event.keycode), False)
        return "break"

    def _release(self, event=None):
        for name in self.held.values():
            self.emu.post(self.ps2.key, name, False)
        self.held.clear()
        if self.buttons:
            self.emu.post(self.ps2.move, 0, 0, 0)
        self.buttons = 0
        self.captured = False
        self.screen_label.configure(cursor="")

    def _button(self, event, down):
        if event.num not in (1, 2, 3):
            return
        if not self.captured:
            if down:
                self.screen_label.focus_set()
                self.screen_label.configure(cursor="none")
                self.captured = True
                self._center()
            return
        mask = {1: 1, 2: 4, 3: 2}[event.num]
        self.buttons = self.buttons | mask if down else self.buttons & ~mask
        self.emu.post(self.ps2.move, 0, 0, self.buttons)

    def _center(self):
        w = self.screen_label
        self.center = w.winfo_width() // 2, w.winfo_height() // 2
        w.event_generate("<Motion>", warp=True, x=self.center[0], y=self.center[1])

    def _motion(self, event):
        if self.captured:
            dx, dy = event.x - self.center[0], self.center[1] - event.y
            if dx or dy:
                self.emu.post(self.ps2.move, dx, dy, self.buttons)
                self._center()

    def _build_debug_panel(self) -> None:
        btns = tk.Frame(self.debug_frame)
        btns.pack(fill=tk.X, pady=2)
        tk.Button(btns, text="Run", command=self._on_run).pack(side=tk.LEFT, padx=2)
        tk.Button(btns, text="Step", command=self._on_step).pack(side=tk.LEFT, padx=2)
        tk.Button(btns, text="StepOver", command=self._on_step_over).pack(side=tk.LEFT, padx=2)
        tk.Button(btns, text="Reset", command=self._on_reset).pack(side=tk.LEFT, padx=2)
        tk.Button(btns, text="Break", command=self._on_break).pack(side=tk.LEFT, padx=2)

        self.reg_text = scrolledtext.ScrolledText(
            self.debug_frame, height=8, state=tk.DISABLED,
            font=("Consolas", 9), width=52)
        self.reg_text.pack(fill=tk.X, pady=2)

        self.dis_text = scrolledtext.ScrolledText(
            self.debug_frame, height=8, state=tk.DISABLED,
            font=("Consolas", 9), width=52)
        self.dis_text.pack(fill=tk.X, pady=2)

        memrow = tk.Frame(self.debug_frame)
        memrow.pack(fill=tk.X, pady=2)
        tk.Label(memrow, text="Mem addr:").pack(side=tk.LEFT)
        self.mem_addr = tk.Entry(memrow, width=8, font=("Consolas", 9))
        self.mem_addr.pack(side=tk.LEFT, padx=2)
        self.mem_addr.insert(0, "0000")
        tk.Button(memrow, text="Dump", command=self._on_mem_dump).pack(side=tk.LEFT, padx=2)
        self.mem_text = scrolledtext.ScrolledText(
            self.debug_frame, height=8, state=tk.DISABLED,
            font=("Consolas", 9), width=52)
        self.mem_text.pack(fill=tk.X, pady=2)

        cmdrow = tk.Frame(self.debug_frame)
        cmdrow.pack(fill=tk.X, pady=2)
        tk.Label(cmdrow, text="(dbg)").pack(side=tk.LEFT)
        self.cmd_entry = tk.Entry(cmdrow, font=("Consolas", 9))
        self.cmd_entry.pack(side=tk.LEFT, fill=tk.X, expand=True, padx=2)
        self.cmd_entry.bind("<Return>", self._on_cmd)
        self.cmd_out = scrolledtext.ScrolledText(
            self.debug_frame, height=4, state=tk.DISABLED,
            font=("Consolas", 9), width=52)
        self.cmd_out.pack(fill=tk.X, pady=2)

    def _on_run(self) -> None:
        self.emu.start_running()

    def _on_step(self) -> None:
        self.emu.stop_running()
        self.emu.post(self.session.step)

    def _on_step_over(self) -> None:
        self.emu.stop_running()
        self.emu.post(self.session.step_over)

    def _on_reset(self) -> None:
        self.emu.stop_running()
        self.emu.post(self.session.reset)

    def _on_break(self) -> None:
        self.emu.stop_running()
        self.emu.post(self._do_cmd, "b")

    def _on_mem_dump(self) -> None:
        try:
            addr = int(self.mem_addr.get(), 0)
        except ValueError:
            addr = 0
        self.emu.post(lambda: self._do_mem_dump(addr))

    def _do_mem_dump(self, addr: int) -> None:
        dump = self.session.dump(addr, 64)
        self.results.put((self.mem_text, dump))

    def _on_cmd(self, _event=None) -> None:
        line = self.cmd_entry.get().strip()
        self.cmd_entry.delete(0, tk.END)
        if not line:
            return
        self.emu.post(lambda: self._do_cmd(line))


    def _do_cmd(self, line: str) -> None:
        parts = line.split()
        cmd, args = parts[0].lower(), parts[1:]
        out = []
        try:
            if cmd in ("s", "step", "n", "next", "reset"):
                self.emu.stop_running()
            if cmd in ("s", "step"):
                self.session.step()
            elif cmd in ("n", "next"):
                self.session.step_over()
            elif cmd in ("c", "continue", "cont"):
                self.emu.start_running()
            elif cmd == "run":
                if args:
                    self.emu.stop_running()
                    self.session.continue_(max(1, int(args[0], 0)))
                else:
                    self.emu.start_running()
            elif cmd in ("b", "break", "bp"):
                if not args:
                    out.append("BP: " + " ".join("%04X" % b for b in sorted(self.session.breakpoints)))
                else:
                    self.session.add_breakpoint(int(args[0], 0))
                    out.append("breakpoint at %04X" % (int(args[0], 0) & 0xFFFF))
            elif cmd in ("d", "delete"):
                if args:
                    self.session.remove_breakpoint(int(args[0], 0))
                    out.append("deleted")
            elif cmd in ("db", "dall"):
                self.session.clear_breakpoints()
                out.append("all deleted")
            elif cmd in ("r", "registers", "reg"):
                rv = self.session.registers()
                for n, v in rv.main_pairs():
                    out.append("%s = %04X" % (n, v))
                out.append("I=%02X R=%02X IFF1=%d flags=%s" % (
                    rv.i, rv.r, rv.iff1, flag_string(rv.f)))
            elif cmd in ("x", "memory", "mem", "dump"):
                addr = int(args[0], 0) if args else self.session.registers().pc
                count = int(args[1], 0) if len(args) > 1 else 16
                out.append(self.session.dump(addr, count))
            elif cmd in ("dis", "disasm"):
                addr = int(args[0], 0) if args else self.session.registers().pc
                count = int(args[1], 0) if len(args) > 1 else 8
                for a, t, s in self.session.disasm(addr, count):
                    out.append("%04X:  %-20s ; %d" % (a, t, s))
            elif cmd in ("p", "print", "eval"):
                expr = " ".join(args)
                res = eval_expr(self.machine, expr) if expr else None
                out.append("= %s" % (res if res is not None else "(empty)"))
            elif cmd == "reset":
                self.session.reset()
                out.append("reset")
            else:
                out.append("unknown '%s'" % cmd)
        except Exception as exc:
            out.append("error: %s" % exc)
        self.results.put((self.cmd_out, "\n".join(out)))

    def _on_console_send(self, _event=None) -> None:
        text = self.console_entry.get()
        self.console_entry.delete(0, tk.END)
        if not text:
            return
        for b in (text + "\r").encode("ascii", "replace"):
            self._serial_rx(b)


    def _serial_rx(self, b: int) -> None:
        backend = self.machine._serial_backend
        if hasattr(backend, "push"):
            backend.push(b)

    def _console_append(self, text: str) -> None:
        self.console_text.configure(state=tk.NORMAL)
        self.console_text.insert(tk.END, text)
        self.console_text.see(tk.END)
        self.console_text.configure(state=tk.DISABLED)

    def _set_text(self, widget, text: str) -> None:
        widget.configure(state=tk.NORMAL)
        widget.delete("1.0", tk.END)
        widget.insert("1.0", text)
        widget.configure(state=tk.DISABLED)


    def _poll(self) -> None:
        began = time.monotonic()
        data = bytearray()
        while len(data) < 8192 and not self.console_q.empty():
            data.extend(self.console_q.get_nowait())
        if data:
            self._console_append(data.decode("ascii", "replace").replace("\r", ""))

        while not self.results.empty():
            self._set_text(*self.results.get_nowait())
        with self.emu._lock:
            gpu = self.machine.gpu
            now = time.monotonic()
            frame = snapshot(gpu, int(now*2) % 2)
            if now >= self._next_debug:
                self._refresh_debug()
                self._next_debug = now + .2
        if frame != self._last_frame:
            from PIL import ImageTk
            img = render_snapshot(frame)
            self._photo = ImageTk.PhotoImage(img)
            self.screen_label.configure(image=self._photo)
            self._last_frame = frame
            self._updates += 1
        if now - self._stats_at >= 1:
            self._update_status(now)
        elapsed = int((time.monotonic()-began)*1000)
        self.root.after(max(1, POLL_MS-elapsed), self._poll)

    def _update_status(self, now):
        elapsed = now - self._stats_at
        cpu, gpu = self.machine.cpu, self.machine.gpu
        speed = max(0, cpu.cycles - self._stats_cycles) / (SYSTEM_CLOCK_HZ * elapsed)
        self._stats_cycles, self._stats_at = cpu.cycles, now
        run = f"CPU {speed:.0%}" if self.emu._running else "Paused"
        backend = "native" if raster.native else "Python"
        media = gpu.media
        with media.lock:
            name = {PHOTO: "RGB332", WIDE: "RGB565", MOVIE: "Movie", MUSIC: "PCM"}.get(media.mode)
            sd = "SD ready" if media.card is not None else "No SD"
            if name:
                sd = name
                if media.playing:
                    sd += f" {media.position/RATE:.1f}/{media.length/RATE:.1f}s"
            if media.error:
                sd += " SD error"
            if media.late:
                sd += " Underrun"
        audio = "Audio" if media.external_clock else "Muted"
        self.status.configure(text=f"{run}  |  {self._updates/elapsed:.0f} updates/s  |  {backend}  |  {sd}  |  {audio}")
        self._updates = 0

    def _refresh_debug(self) -> None:
        rv = self.session.registers()
        regs = "\n".join("%-4s = %04X" % (n, v) for n, v in rv.main_pairs())
        regs += "\n%-4s = %04X  %-4s = %04X" % ("I", rv.i, "R", rv.r)
        regs += "\nIFF1=%d IFF2=%d  flags=%s%s" % (
            rv.iff1, rv.iff2, flag_string(rv.f),
            "  [HALT]" if rv.halted else "")
        self._set_text(self.reg_text, regs)

        dis = "\n".join(
            ("=>" if a == rv.pc else "  ") + "%04X:  %-20s ; %d" % (a, t, s)
            for a, t, s in self.session.disasm(rv.pc, 10))
        if self.session.breakpoints:
            dis += "\nBP: " + " ".join("%04X" % b for b in sorted(self.session.breakpoints))
        self._set_text(self.dis_text, dis)

    def _on_close(self) -> None:
        if self.stream is not None:
            self.stream.close()
        self.emu.stop()
        self.machine.close()
        self.root.destroy()

    def run(self) -> None:
        self.root.mainloop()


class _GuiSerialBackend:
    """Serial backend that feeds console output to the GUI and accepts typed input."""

    def __init__(self, out_q: "queue.Queue") -> None:
        self._out_q = out_q
        self._rx = bytearray()

    def read_byte(self):
        if self._rx:
            return self._rx.pop(0)
        return None

    def write_byte(self, b: int) -> None:
        self._out_q.put(bytes((b,)))

    def push(self, b: int) -> None:
        self._rx.append(b & 0xFF)

    def close(self) -> None:
        pass


def run_window(machine, mute=False):
    emu = EmuThread(machine)
    win = EmulatorWindow(machine, emu, mute)
    emu.start_running()
    try:
        win.run()
    finally:
        emu.stop()


def main(argv=None):
    from ..__main__ import main as launch
    return launch(["--gui", *(sys.argv[1:] if argv is None else argv)])


if __name__ == "__main__":
    sys.exit(main())
