"""Device-level tests: SIO, CTC, GPU, CF, W5100S register behavior.

These exercise each peripheral's register interface directly (the same way the
GAL decode tests exercise the bus), so the chip models can be verified against
the datasheets and ``hw.inc`` without involving the CPU or the OS.
"""

from __future__ import annotations

import unittest

from emulator.devices import SIO, CTC, GPU, CF, W5100S
from emulator.core.bus import SYSTEM_CLOCK_HZ


class TestSIO(unittest.TestCase):
    def test_tx_empty_and_rx_available(self) -> None:
        sio = SIO()
        # After reset, TX is empty and RX has no data.
        status = sio.read(1)  # channel A control/status
        self.assertTrue(status & 0x04)  # TX_EMPTY
        self.assertFalse(status & 0x01)  # no RX available

    def test_transmit_to_sink(self) -> None:
        sio = SIO()
        sent = bytearray()
        sio.set_tx_sink(sent.append)
        sio.write(0, 0x41)  # 'A' to channel A data
        self.assertEqual(bytes(sent), b"A")

    def test_receive_from_source(self) -> None:
        sio = SIO()
        sio.set_rx_source(lambda: None)
        # Inject a byte by calling tick with a source that returns one byte.
        queue = [0x42]
        sio.set_rx_source(lambda: queue.pop(0) if queue else None)
        sio.tick(1)
        self.assertEqual(sio.read(0), 0x42)  # channel A data


class TestCTC(unittest.TestCase):
    def test_terminal_count_interrupt(self) -> None:
        ctc = CTC(SYSTEM_CLOCK_HZ)
        # Channel 0: TC=144, /256 prescaler, IRQ on terminal count.
        # Uses the real control word from hw.inc:
        #   0xA7 = 1010 0111 -> CR=1, M=01(timer-int), SC=00(/256), BE=1, IE=1
        ctc.write(0, 0xA7)
        ctc.write(0, 144)  # load count (bit7 = 0 -> count word)
        self.assertFalse(ctc.int_pending())
        # 144 counts * 256 prescale / 7372800 Hz = ~5 ms.  Run 10 ms.
        ctc.tick(int(0.010 * SYSTEM_CLOCK_HZ))
        self.assertTrue(ctc.int_pending())
        self.assertEqual(ctc.int_vector(), 0x40)

    def test_channel_readback(self) -> None:
        ctc = CTC(SYSTEM_CLOCK_HZ)
        # 0xA7 = CR=1, M=01(timer-int), SC=00(/256), BE=1, IE=1
        ctc.write(0, 0xA7)
        ctc.write(0, 0x20)
        self.assertEqual(ctc.read(0), 0x20)


class TestGPU(unittest.TestCase):
    def test_status_signature(self) -> None:
        gpu = GPU()
        self.assertEqual(gpu.read(0) & 0x80, 0x80)  # signature bit

    def test_write_char_to_vram(self) -> None:
        gpu = GPU()
        # Fast char port (42h): write 'A' at cursor (0,0).
        gpu.write(2, 0x41)
        cell = gpu.vram[0:4]
        self.assertEqual(cell[0], 0x41)  # char byte
        # Cursor advanced to column 1.
        self.assertEqual(gpu.read(2), 1)  # cursor column

    def test_clear(self) -> None:
        gpu = GPU()
        gpu.write(2, 0x41)  # put an 'A'
        gpu.write(0, 0x01)  # CMD_CLEAR
        self.assertEqual(gpu.vram[0], 0x20)  # space

    def test_mode_register(self) -> None:
        gpu = GPU()
        gpu.write(4, 0x01)  # request graphics
        self.assertEqual(gpu.read(4) & 0x01, 0)  # not yet active
        self.assertEqual(gpu.read(4) & 0x02, 0x02)  # pending


class TestCF(unittest.TestCase):
    def test_identify(self) -> None:
        cf = CF()
        cf.load_image(b"\x00" * (512 * 100))
        # Issue IDENTIFY (0xEC) via the command port (offset 7).
        cf.write(7, 0xEC)
        # The identify data is in the sector buffer; read data port.
        # (The model returns byte 0 of the buffer on the data port.)
        self.assertEqual(cf.read(0), 0x40)  # fixed device, low byte

    def test_read_sector(self) -> None:
        cf = CF()
        media = bytearray(512)
        media[0] = 0xAB
        cf.load_image(bytes(media))
        cf.write(2, 1)      # SECTOR COUNT = 1
        cf.write(3, 0)      # LBA0 = 0
        cf.write(7, 0x20)   # READ SECTORS (command port)
        self.assertEqual(cf.read(0), 0xAB)


class TestW5100S(unittest.TestCase):
    def test_verr(self) -> None:
        nic = W5100S()
        # Read VERR (offset 0x0080) via the indirect window.
        nic.write(1, 0x00)  # ARH
        nic.write(2, 0x80)  # ARL
        self.assertEqual(nic.read(3), 0x51)  # VERR = 0x51

    def test_indirect_autoincrement(self) -> None:
        nic = W5100S()
        nic.write(1, 0x00)
        nic.write(2, 0x00)  # AR = 0
        nic.write(3, 0x11)  # write to offset 0
        nic.write(3, 0x22)  # auto-increment -> offset 1
        nic.write(1, 0x00)
        nic.write(2, 0x00)  # AR = 0
        self.assertEqual(nic.read(3), 0x11)
        self.assertEqual(nic.read(3), 0x22)  # offset 1


if __name__ == "__main__":
    unittest.main()
