from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from emulator.__main__ import main
from emulator.devices.sd import lookup, open_card
from emulator.tools.make_sd_image import build


class TestSDImage(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory(dir=Path(__file__).parent)
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)/"TF"
        self.folder.mkdir()
        self.out = self.folder.parent/"sd.img"

    def test_round_trip(self):
        payload = bytes(range(256))*35
        (self.folder/"data.bin").write_bytes(payload)
        (self.folder/"EMPTY").touch()
        count, size = build(self.folder, self.out)
        self.assertEqual((count, size), (2, self.out.stat().st_size))
        with closing(open_card(self.out)) as card:
            start, n = lookup(card, b"DATA    BIN")
            self.assertEqual(card[start:start+n], payload)
            self.assertEqual(card[510:512], bytes([85,170]))
            base = 2048*512
            self.assertEqual(card[base:base+1024],card[base+3072:base+4096])
        with self.assertRaises(FileExistsError):
            build(self.folder, self.out)
        with self.assertRaises(ValueError):
            build(self.folder, self.folder/"BAD.IMG")
        (self.folder/"invalid-long.bin").touch()
        with self.assertRaises(ValueError):
            build(self.folder, self.out, force=True)
        self.assertEqual(size, self.out.stat().st_size)

    def test_explicit_mount_only(self):
        rom = self.folder.parent/"rom.bin"
        rom.write_bytes(bytes(16384))
        args = ["--gui", "--no-cf", "--rom", str(rom)]
        states = []
        def inspect(machine, mute):
            states.append(machine.gpu.read(10))
            machine.close()
        with patch("emulator.ui.window.run_window", inspect):
            main(args)
            main(args + ["--sd", str(self.folder)])
        self.assertEqual(states, [0, 8])
