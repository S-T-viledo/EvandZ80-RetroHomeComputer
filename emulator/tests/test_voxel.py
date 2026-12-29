"""GPU register, voxel command validation and RGB332 display checks."""
import unittest

from emulator.core.bus import SYSTEM_CLOCK_HZ
from emulator.devices.gpu import GPU, OP_VOX, OP_VOXSET
from emulator.devices.voxel import _texel, _trace, render_voxels
from emulator.ui.screen import render_graphics


class TestVoxel(unittest.TestCase):
    def test_oblique_brick(self):
        # Independent ray/box slab oracle for the near brick and its seams.
        # The camera is above the brick, looking down and slightly right.
        cells = bytearray(2048)
        cells[2*256 + 7*16 + 8] = 5
        for row in range(70, 240):
            for col in range(320):
                dx = 256*11 + (col-160)*63 + (120-row)*4
                dy = 256*58 - (col-160)*12 + (120-row)*23
                dz = -256*24 + (120-row)*59
                # Camera relative to the box: (64,-192,128) from the
                # low X, low Y, high Z corner. Entry is via Y or Z.
                top = 128*dy >= 192*(-dz)
                t, normal = (128,-dz) if top else (192,dy)
                x = 64*normal + t*dx
                y = -192*normal + t*dy
                z = 384*normal + t*dz
                size = 256*normal
                expected = 0
                if 0 <= x < size and y < size and z > 0:
                    u = x//(32*normal)
                    v = y//(32*normal) if top else 7 - z//(32*normal)
                    expected = _texel(5, u, v, 2 if top else 0)
                got = _trace(cells, 2112, 1600, 896, dx, dy, dz, 0)
                self.assertEqual(got, expected, (col,row))

    def test_grid_ties_and_parallel_rays(self):
        cells = bytearray(2048)
        cells[0x111] = 6
        cells[0x112] = cells[0x121] = 5
        self.assertEqual(_trace(cells, 512,512,384,-1,-1,0,0), _texel(6,7,3,1))
        self.assertEqual(_trace(cells, 0,384,384,1,0,0,0), _texel(6,4,3,1))
        self.assertEqual(_trace(cells, 0,384,384,-1,0,0,0), 0)
        self.assertEqual(_trace(cells, 0,384,384,0,0,0,0), 0)

    def test_320_samples(self):
        # Close brick wall, straight ahead. The two halves of a packed word
        # must be independent, both horizontally and between logical rows.
        from struct import pack
        cells = bytearray(2048)
        for z in range(8):
            start = z*256 + 8*16
            cells[start:start+16] = bytes([5])*16
        page = bytearray(640*480)
        render_voxels(page, cells, pack('<HHB8b', 2176, 896, 40, 0,64,0,64,0,0,0,64))
        self.assertEqual(page[0::2], page[1::2])
        self.assertNotEqual(page[0::4], page[2::4])
        rows = [page[i:i+640] for i in range(0, len(page), 640)]
        self.assertEqual(rows[0::2], rows[1::2])
        self.assertNotEqual(rows[0::4], rows[2::4])

    def test_frame_latch(self):
        g = GPU()
        g.write(4, 1)
        g.write(5, 1)
        g.tick(SYSTEM_CLOCK_HZ // 60 - 1)
        self.assertEqual((g.read(4), g.read(5)), (2, 2))
        g.tick(1)
        self.assertEqual((g.read(4), g.read(5), g.page_active), (1, 1, 1))

    def test_invalid_commands_do_not_draw_or_corrupt_map(self):
        for packet in ([OP_VOXSET, 0, 255, 8, 7], [OP_VOXSET, 0, 0, 0, 8],
                       [OP_VOXSET, 1] + [0]*8, [OP_VOX, 1] + [0]*8,
                       [OP_VOX, 2, 0, 16] + [0]*11):
            g = GPU()
            for b in packet + [OP_VOXSET, 0, 255, 7, 6]:
                g.write(6, b)
            self.assertTrue(g.read(7) & 4)
            self.assertEqual(g.voxels, bytes(2047) + b'\x06')
            self.assertFalse(any(g.pages[1]))
            self.assertTrue(g.cmd_done)

    def test_rgb332(self):
        img = render_graphics(b'\x00\xe0\x1c\x03\xff', 5, 1)
        self.assertEqual(img.tobytes(), bytes.fromhex('000000 ff0000 00ff00 0000ff ffffff'))