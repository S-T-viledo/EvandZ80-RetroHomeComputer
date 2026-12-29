"""Boot Sunwell using a private CF image. --test drives the same app over SIO."""
import argparse
import hashlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from emulator import Machine
from emulator.backends.serial_backend import ScriptedBackend
from emulator.tools.make_cf_image import build
from emulator.ui.screen import render_graphics

OUT = ROOT / 'tmp/voxel'
BIN = ROOT / 'software/bin'
ROM = 'z80_os_boot_rom_v2.bin'
FROZEN = '0f9fc6c57b70936d383f698e0f1165cafa74b427068dafcde94ff307d8b61d5c'


def read_rom():
    for path in (ROOT / 'z80-os/rom/bin' / ROM, ROOT / 'rom/bin/bootrom.bin', OUT / 'rom' / ROM):
        if path.exists():
            data = path.read_bytes()
            break
    else:
        # Some checkouts removed z80-os. Assemble only the frozen sources
        # in a scratch directory, never restore files to the working tree.
        with tempfile.TemporaryDirectory(dir=OUT) as tmp:
            work = Path(tmp)
            for name in ('boot.asm', 'serial.asm', 'cf.asm', 'frozen_boot_contract.inc'):
                (work / name).write_bytes(subprocess.check_output(
                    ['git', 'show', '11c05e3:z80-os/rom/src/' + name], cwd=ROOT))
            subprocess.run([ROOT / 'z88dk/bin/z80asm.exe', '-b', '-o=' + ROM,
                            'boot.asm'], cwd=work, check=True)
            data = (work / ROM).read_bytes()
    if hashlib.sha256(data).hexdigest() != FROZEN:
        raise ValueError('Expected the frozen 7.3728 MHz boot ROM (V2)')
    return data


def boot(seed=None):
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        root = Path(tmp)
        (root / 'BIN').mkdir()
        for name in ('OS.BIN', 'SHELL.BIN'):
            shutil.copyfile(BIN / name, root / name)
        shutil.copyfile(BIN / 'VOXEL.ZE', root / 'BIN/VOXEL.ZE')
        build(str(root), str(OUT / 'cf.img'))
    m = Machine(rom=read_rom(), cf_image=(OUT / 'cf.img').read_bytes())
    backend = ScriptedBackend()
    m.set_serial_backend(backend)
    m.run_ticks(14_000_000)
    command = 'RUN /BIN/VOXEL.ZE'
    if seed is not None:
        if not 1 <= seed <= 65535:
            raise ValueError('seed must be in 1..65535')
        command += ' ' + str(seed)
    backend.push_line(command)
    # Generation time depends on the number and size of the hills.
    for _ in range(90):
        m.run_ticks(1_000_000)
        if m.gpu.page_active or m.gpu.fifo_error:
            break
    if not m.gpu.mode_active or m.gpu.fifo_error or not m.gpu.page_active:
        raise RuntimeError(backend.text())
    return m, backend


def play(m, serial):
    import tkinter as tk
    from PIL import ImageTk
    root = tk.Tk()
    root.title('Sunwell 320 | WASD | arrows | Space jump | F dig | G build | 1-7 | B test | Q exit')
    view = tk.Label(root, bg='black')
    view.pack()
    arrows = {'Up': b'\x11', 'Down': b'\x12', 'Right': b'\x13', 'Left': b'\x14'}
    pending = []

    def key(event):
        data = arrows.get(event.keysym, event.char.encode('ascii', 'ignore'))
        # Bound typematic backlog when Python rendering is slower than the OS.
        if data and (len(pending) < 2 or data.lower() == b'q'):
            pending.append(data)

    def refresh():
        if pending:
            serial.push(pending.pop(0))
        # Never advance more than one 60 Hz boundary before showing a page.
        m.run_ticks(120_000)
        if not m.gpu.mode_active:
            root.destroy()
            return
        if m.gpu.page_active != view.page:
            view.page = m.gpu.page_active
            view.photo = ImageTk.PhotoImage(render_graphics(m.gpu.pages[view.page]))
            view.configure(image=view.photo)
        root.after(10, refresh)

    view.page = None
    root.bind('<KeyPress>', key)
    refresh()
    root.mainloop()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--test', action='store_true')
    parser.add_argument('--seed', type=int, help='world seed, 1..65535 (default 2073)')
    args = parser.parse_args()
    m, serial = boot(args.seed)
    try:
        if args.test:
            from test_voxel_emulator import verify
            verify(m, serial, OUT)
        else:
            play(m, serial)
    finally:
        m.close()


if __name__ == '__main__':
    main()
