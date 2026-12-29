"""Compare the native kernels to the executable integer reference."""
from random import Random
from struct import pack
import unittest
from unittest.mock import patch

from emulator.devices import raster
from emulator.devices.gpu import GPU, OP_TRI, OP_TEXTRI, OP_MIRROR, OP_TILE0, OP_TILE1
from emulator.devices.voxel import render_voxels


@unittest.skipUnless(raster.native, "no native rasterizer")
class TestRaster(unittest.TestCase):
    def test_triangles(self):
        rand = Random(114)
        a, b = GPU(), GPU()
        a.texture[:] = b.texture[:] = bytes(rand.randrange(5) for _ in range(256))
        for op in (OP_TRI, OP_TEXTRI, OP_MIRROR, OP_TILE0, OP_TILE1):
            for i in range(24):
                points = [(rand.randrange(96), rand.randrange(96)) for _ in range(3)]
                zs = tuple(rand.randrange(256) for _ in range(3)) if i%2 else None
                args = (points, rand.randrange(256), op, zs)
                a._execute("TRI",args)
                with patch.object(raster,"native",None):
                    b._execute("TRI",args)
                self.assertEqual(a.pages[1], b.pages[1])
                self.assertEqual(a.zbuffer, b.zbuffer)

    def test_keyed_blit(self):
        a, b = GPU(), GPU()
        a.staging[:] = b.staging[:] = bytes(range(256))*4096
        for key in (0, 128, 255):
            args = (17, 50, 311, 123, 0xfffe0, key, 521)
            a._execute("BLIT", args)
            with patch.object(raster, "native", None):
                b._execute("BLIT", args)
            self.assertEqual(a.pages[1], b.pages[1])

    def test_voxels(self):
        rand = Random(17)
        vox = bytearray(rand.randrange(8) if rand.random()<.15 else 0 for _ in range(2048))
        a, b = bytearray(307200), bytearray(307200)
        params = pack("<HHB8b",2112,1600,56,11,58,-24,63,-12,4,23,59)
        render_voxels(a,vox,params)
        with patch.object(raster,"native",None):
            render_voxels(b,vox,params)
        self.assertEqual(a,b)
