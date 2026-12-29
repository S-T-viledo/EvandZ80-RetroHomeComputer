"""Exercise simultaneous PS/2 Set 2 input through the IM2 sampler."""
import struct
import run_riviera as race
from test_voxel_jump import scan


def verify(m, serial):
    ram = m.bus.ram
    grid = bytes(ram).find(struct.pack('<8H',0,0,36,36,72,72,108,108),0x1000)
    assert grid >= 0x1000
    m.pio.a.int_enable = m.pio.b.int_enable = False
    serial.push(b'2 ')
    m.run_ticks(2000000)

    def check(codes, expected, ticks=2000000):
        for code in codes:
            scan(m,code)
        m.run_ticks(ticks)
        # held follows 5 arrays of 14 words, place/order, sequence and coast.
        actual = struct.unpack_from('<2H',bytes(ram),grid+178)
        assert actual == expected, (actual,expected)
        assert not m.gpu.fifo_error

    check([0x1d,0x1c,0xe0,0x75,0xe0,0x74],(5,9),16000000)
    race.snap(m,'dual')
    # Deliberately inject a parity failure between two good frames.
    head = ram[0xff14]
    for i, bit in enumerate([0]*10+[1]):
        ram[0xfd00+((head+i)&255)] = bit
    ram[0xff14] = (head+11)&255
    m.cpu.alt_hl = 0xfd00+ram[0xff14]
    check([], (5,9))
    race.snap(m,'diagnostic')
    check([0xe0,0x74]*5,(5,9))
    check([0xf0,0x1c],(1,9))
    check([0xe0,0xf0,0x75],(1,8))
    check([0xf0,0x1d,0xe0,0xf0,0x74],(0,0))
    serial.push(b'r1')
    check([], (0,0), 6000000)
    assert min(struct.unpack_from('<2H',bytes(ram),grid+28)) > 0
    print('Dual PS/2 hold, repeat and release OK')


if __name__ == '__main__':
    machine, backend = race.boot()
    try:
        verify(machine,backend)
    finally:
        machine.close()
