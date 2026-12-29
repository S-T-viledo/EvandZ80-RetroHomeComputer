"""Regression coverage for the same devices used by the Tk front end."""
from pathlib import Path
import unittest

from emulator import Machine
from emulator.debugger.core import DebugSession
from emulator.devices.gpu import GPU, OP_TAG
from emulator.devices.ps2 import PS2, frame
from emulator.devices.psg import Mixer
from emulator.tools.make_cf_image import software_card
from emulator.ui.screen import render_text, render_graphics

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / "software/bin"
ROM = ROOT / "rom/bin/bootrom.bin"


class Unified(unittest.TestCase):
    def test_text(self):
        g = GPU()
        g.fg, g.bg, g.attr = 224, 3, 1
        g.cursor_row = 1
        g.write(2, 65)
        g.write(0, 8)
        self.assertEqual(g.vram[:4], bytes([65, 224, 3, 1]))
        self.assertEqual(g.vram[-4:], bytes([32, 224, 3, 1]))
        img = render_text(g.vram, cursor=(0, 0))
        self.assertEqual(img.size, (640, 480))
        self.assertEqual(img.getpixel((0, 15)), (255, 0, 0))
        self.assertEqual(img.getpixel((0, 0)), (0, 0, 255))
        self.assertEqual(render_graphics(bytes([128]), 1, 1).getpixel((0, 0)), (146, 0, 0))

    def test_ports(self):
        g = GPU()
        for b in (OP_TAG, 0, 1, 2, 3):
            g.write(6, b)
        g.write(15, 0)
        g.write(14, 123)
        self.assertEqual(g.read(15), 5)
        self.assertEqual([g.read(14) for _ in range(5)], [3, 2, 1, 1, 0])
        self.assertEqual(g.read(15), 0)
        self.assertEqual(g.curs_img[0], 123)
        for bank in range(2):
            g.write(9, 248 + bank)
            for i in range(4):
                g.write(8, 128 + i*32 + 5)
                g.write(9, 3)
                g.write(8, 144 + i*32 + 7)
                if bank or i != 3:
                    g.write(9, 176)
        self.assertEqual(g.psg.period, [53]*3 + [0] + [53]*4)
        self.assertEqual(g.psg.gain, [8]*8)
        self.assertEqual(g.psg.noise, 3)
        self.assertEqual(g.psg.shape[7], 16)
        self.assertEqual((g.read(8), g.read(9)), (1, 176))
        self.assertFalse(g.error_flag or g.curs_x)
        self.assertTrue(any(Mixer(g.psg).render(128)))
        g.reset()
        self.assertEqual(Mixer(g.psg).render(128), bytes(256))

    def test_input(self):
        p = PS2(Machine())
        p.key("Up", False)
        self.assertEqual(list(p.keys), frame(224) + frame(240) + frame(117))
        p.move(300, -10, 2)
        p.move(0, 0, 0)
        self.assertEqual(p.packet(), [42, 255, 246])
        self.assertEqual(p.packet(), [10, 45, 0])
        self.assertEqual(p.packet(), [8, 0, 0])

    def test_debug(self):
        m = Machine(rom=bytes([205, 5, 0, 0, 0, 201]) + bytes(16378))
        d = DebugSession(m)
        d.reset()
        d.step_over()
        self.assertEqual(m.cpu.pc, 3)
        d.add_breakpoint(5)
        d.continue_(4096)
        self.assertEqual(m.cpu.pc, 5)

    @unittest.skipUnless(all(f.exists() for f in (ROM, BIN/"OS.BIN", BIN/"SHELL.BIN", BIN/"PIXEL3.ZE")),
                         "requires baseline binaries")
    def test_keyboard_to_desktop(self):
        m = Machine(rom=ROM.read_bytes(), cf_image=software_card(BIN))
        self.addCleanup(m.close)
        serial = bytearray()
        m.sio.set_tx_sink(serial.append)
        p = PS2(m)
        m.reset()
        m.run_ticks(14_000_000)
        p.move(80, 60, 0)  # desktop reset discards old shell motion
        for key in "run /bin/pixel3.ze" + chr(13):
            name = {" ": "space", "/": "slash", ".": "period", chr(13): "Return"}.get(key, key)
            p.key(name, True)
            p.key(name, False)
        for _ in range(160):
            m.run_ticks(500_000)
            if p.calls >= 4:
                break
        g = m.gpu
        self.assertTrue(g.mode_active and g.curs_enable)
        self.assertEqual((g.curs_x, g.curs_y), (304, 192))
        p.move(0, 0, 1)
        p.move(40, -32, 1)
        p.move(0, 0, 0)
        m.run_ticks(7_000_000)
        self.assertEqual((g.curs_x, g.curs_y), (344, 224))
        p.key("q", True)
        p.key("q", False)
        m.run_ticks(9_000_000)
        self.assertFalse(g.mode_active or g.curs_enable)
        self.assertTrue(serial.rstrip().endswith(b"/>"))
