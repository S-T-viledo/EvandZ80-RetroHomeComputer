"""Compare native rendering and direct RAM with the functional models."""
from statistics import median
from struct import pack
from time import perf_counter
from unittest.mock import patch

from ..core.machine import Machine
from ..core.bus import SYSTEM_CLOCK_HZ
from ..devices import raster
from ..devices.gpu import OP_TRI
from ..devices.voxel import render_voxels


def measure(fn):
    timings = []
    for _ in range(3):
        then = perf_counter()
        fn()
        timings.append(1000*(perf_counter()-then))
    return median(timings)


def run(native):
    m = Machine(rom=bytes([0x3e,1,0xd3,0xf0])+bytes(16380))
    m.bus.ram[4:8] = bytes([0x23,0xc3,4,0])  # INC HL / JP 4
    m.run_ticks(4096)
    if native:
        m.enable_flat_ram()
    g = m.gpu
    g.staging[:307200] = bytes(range(256))*1200
    cells = bytearray(2048)
    cells[:512] = bytes([5])*512
    pose = pack("<HHB8b",2112,1600,56,11,58,-24,63,-12,4,23,59)
    tri = ([(0,0),(640,0),(0,480)],43,OP_TRI,(1,5,233))

    def draw_triangle():
        g.zbuffer[:] = bytes(307200)
        g._execute("TRI", tri)

    times = {
        "CPU 7.37M ticks": measure(lambda: m.run_ticks(SYSTEM_CLOCK_HZ)),
        "Keyed blit": measure(lambda: g._execute("BLIT",(0,0,640,480,0,0,640))),
        "Depth triangle": measure(draw_triangle),
        "Voxel frame": measure(lambda: render_voxels(g.pages[0],cells,pose)),
    }
    m.close()
    return times, g.pages + [g.zbuffer]


if __name__ == "__main__":
    with patch.object(raster, "native", None):
        reference, expected = run(False)
    fast, actual = run(True)
    if actual != expected:
        raise RuntimeError("Raster results differ")
    print("Median ms             Python    Accelerated    Speedup")
    for key, ms in fast.items():
        print(f"{key:20} {reference[key]:8.2f} {ms:13.2f} {reference[key]/ms:9.1f}x")
    if not raster.native:
        print("Native rasterizer unavailable. Only direct RAM was accelerated.")
