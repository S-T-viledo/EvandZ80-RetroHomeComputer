"""Measure 30 page flips per scene using a disposable emulated CF.
Only this benchmark seeds race positions and speeds in paused guest RAM.
"""
import struct
import run_riviera as race
from emulator.core.bus import SYSTEM_CLOCK_HZ


def benchmark(m, serial):
    ram = m.bus.ram
    address = bytes(ram).find(struct.pack('<8H', 0, 0, 36, 36, 72, 72, 108, 108), 0x1000)
    assert address >= 0x1000
    for zone, distance in [('grid', 0), ('hill', 1200), ('bridge', 5520), ('gate', 7260)]:
        serial.push(b'r')
        m.run_ticks(6000000)
        serial.push(b'p')
        m.run_ticks(6000000)
        for j in range(8):
            # dist[14] and speed[14] are contiguous Z80 words.
            ram[address+28+2*j] = 112
            value = distance + (j//2)*36
            ram[address+2*j] = value & 255
            ram[address+2*j+1] = value >> 8
        page = m.gpu.page_active
        serial.push(b'p'+bytes([129, 145]))
        flips = []
        for i in range(2500):
            m.run_ticks(20000)
            if page != m.gpu.page_active:
                page = m.gpu.page_active
                flips.append(i+1)
                if len(flips)==31:
                    break
        assert len(flips)==31 and not m.gpu.fifo_error
        fps = SYSTEM_CLOCK_HZ * 30 / ((flips[-1]-flips[0])*20000)
        print(zone, round(fps, 2))
        race.snap(m, 'perf'+zone)


if __name__ == '__main__':
    machine, backend = race.boot()
    try:
        benchmark(machine, backend)
    finally:
        machine.close()
