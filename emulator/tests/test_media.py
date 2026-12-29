"""SD sector reads, media commands and real UNIFIED.ZE keyboard regression."""
from array import array
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from emulator import Machine
from emulator.core.bus import SYSTEM_CLOCK_HZ
from emulator.devices.gpu import GPU
from emulator.devices.media import MOVIE, PHOTO, MUSIC, WIDE
from emulator.devices.ps2 import PS2
from emulator.devices.sd import ROOT, UNIFIED, lookup, open_card, board_card
from emulator.tools.make_cf_image import software_card
from emulator.ui.screen import snapshot, render_snapshot


def command(g, op, args=b""):
    for b in args:
        g.write(11, b)
    g.write(10, op)


class TestMedia(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory(dir=Path(__file__).parent)
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        (root/"PHOTO.RGB").write_bytes(bytes([224])*307200)
        (root/"PHOTO.565").write_bytes(bytes([224, 7])*307200)
        (root/"HZK16.FNT").write_bytes(bytes([17])*282752)
        (root/"MUSIC.PCM").write_bytes(bytes(4096))
        # Two solid frames with distinguishable boundary samples and nonzero padding.
        (root/"MOVIE.AV").write_bytes(b"".join(
            bytes([c])*76800 + array("h", [v]*3200).tobytes() + bytes([99])*256
            for c, v in [(3, -1024), (224, 1024)]))
        self.card = open_card(root)
        self.addCleanup(self.card.close)
        self.g = GPU()
        self.g.mount_sd(self.card)

    def test_raw_and_font(self):
        g = self.g
        self.assertEqual(g.read(10), 72)
        self.assertEqual(g.cjk_mem[-1], 17)
        offset, _ = lookup(self.card, b"PHOTO   RGB")
        command(g, 22, (offset//512).to_bytes(4, "little"))
        self.assertEqual(bytes(g.read(12) for _ in range(513)), bytes([224])*512 + bytes(1))
        command(g, 22, bytes([255])*4)
        self.assertTrue(g.read(10)&4)
        command(g, MUSIC, b"MISSING PCM")
        self.assertTrue(g.read(10)&4)
        # Break the cluster chain. The media engine only accepts contiguous files.
        first = (offset-self.card.data)//4096+2
        pos = (2048+32)*512+first*4
        self.card.header[pos:pos+4] = bytes(4)
        command(g, PHOTO, b"PHOTO   RGB")
        self.assertTrue(g.read(10)&4)

    def test_stills_and_page_banks(self):
        g = self.g
        g.pages[0][0] = 123
        for op, name, rgb in ((PHOTO,b"PHOTO   RGB",(255,0,0)), (WIDE,b"PHOTO   565",(0,255,0))):
            command(g, op, name)
            self.assertEqual(render_snapshot(snapshot(g, False)).getpixel((639,479)), rgb)
            self.assertEqual(bool(g.read(10)&128), op==WIDE)
            g.tick(SYSTEM_CLOCK_HZ//60)
            command(g, 31)
            self.assertEqual(g.read(13)&192,128)
            self.assertIsNone(g.media.frame)
        command(g, 20)
        g.tick(SYSTEM_CLOCK_HZ//60)
        self.assertEqual(g.pages[0][0], 0)
        command(g, 21)
        g.tick(SYSTEM_CLOCK_HZ//60)
        self.assertEqual(g.pages[0][0], 123)

    def test_movie_clock(self):
        g = self.g
        command(g, MOVIE, b"MOVIE   AV ")
        g.media.external_clock = True
        g.tick(SYSTEM_CLOCK_HZ)
        self.assertEqual(g.media.position, 0)
        g.media.advance(3199)
        out = g.media.mix(array("h", [1,1]).tobytes())
        self.assertEqual(list(array("h",out)), [-511,513])
        img = render_snapshot(snapshot(g, False))
        self.assertEqual(img.getpixel((639,479)),(255,0,0))
        g.media.advance(3199)
        self.assertEqual(g.read(10),72)
        command(g, MUSIC, b"MUSIC   PCM")
        g.media.external_clock = False
        g.tick(SYSTEM_CLOCK_HZ)
        self.assertEqual(g.read(10),72)


BIN = ROOT/"software/bin"
ROM = ROOT/"rom/bin/bootrom.bin"


@unittest.skipUnless(all(f.exists() for f in (ROM, BIN/"OS.BIN", BIN/"SHELL.BIN", UNIFIED)),
                     "requires local board test binaries")
class TestBoardDemo(unittest.TestCase):
    def test_unified(self):
        try:
            card = board_card()
        except FileNotFoundError as exc:
            self.skipTest(str(exc))
        self.addCleanup(card.close)
        m = Machine(rom=ROM.read_bytes(), cf_image=software_card(BIN, [UNIFIED]))
        self.addCleanup(m.close)
        g = m.gpu
        g.mount_sd(card)
        p = PS2(m)
        serial = bytearray()
        m.sio.set_tx_sink(serial.append)
        m.reset()
        for _ in range(140):
            m.run_ticks(100000)
            m.enable_flat_ram()
        self.assertIsInstance(m.bus.ram, memoryview)

        def key(k):
            k = {" ":"space", "/":"slash", ".":"period", chr(13):"Return"}.get(k, k)
            p.key(k, True)
            p.key(k, False)

        for k in "run /bin/unified.ze" + chr(13):
            key(k)
        m.run_ticks(15_000_000)
        self.assertIn(b"RGB565", serial)
        for k, mode in zip("1s5s2s34sq", [PHOTO,None,WIDE,None,MOVIE,None,MUSIC,MUSIC,None,None]):
            key(k)
            m.run_ticks(1_200_000)
            self.assertEqual(g.media.mode, mode, k)
            self.assertFalse(g.read(10)&36)
            if k == "2":
                self.assertGreater(g.media.position, 6400)
            if k == "4":
                self.assertTrue(all(g.psg.gain[:4]))
        self.assertGreaterEqual(serial.count(b"Frame check: OK"), 3)
        self.assertTrue(serial.rstrip().endswith(b"/>"))
        m.reset()
        self.assertFalse(m.rom_disabled())
        self.assertEqual(m.read_memory(0), ROM.read_bytes()[0])
