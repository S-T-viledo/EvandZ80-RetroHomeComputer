"""Inject PS/2 make/break bits into the IM2 keyboard ISR, not SIO."""
from test_pixel import DEST, Machine, ScriptedBackend, read_rom, LargeCard
from test_voxel_jump import scan


def verify(m):
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    m.gpu.mount_sd(LargeCard())
    m.run_ticks(14_000_000)
    serial.push_line('RUN /BIN/PIXEL3.ZE')
    m.run_ticks(52_000_000)
    m.pio.a.int_enable = m.pio.b.int_enable = False
    gpu = m.gpu
    assert gpu.mode_active and gpu.curs_enable
    desk = gpu.display_frame()

    def press(code, ticks=2_500_000):
        head = m.cpu.alt_hl
        assert head >> 8 == 0xfd
        scan(m, code)
        m.run_ticks(80_000)
        scan(m, 0xf0)
        scan(m, code)
        m.run_ticks(ticks)
        assert m.cpu.alt_hl == 0xfd00 + ((head+33) & 255), (code, hex(m.cpu.alt_hl))
        assert not gpu.fifo_error
        return gpu.display_frame()

    for key, code in [('CF',0x16), ('SD',0x1e), ('clip',0x21), ('game',0x34)]:
        view = press(code, 7_000_000)
        assert view != desk and not gpu.curs_enable, key
        if key in ('CF', 'SD'):
            assert press(0x5a, 5_000_000) != view, key  # Enter directory
            assert press(0x66, 7_000_000) == view, key  # Backspace
        else:
            assert press(0x23) != view, key  # D: scroll or run
        assert press(0x15, 4_000_000) == desk, key  # Q
        print(key, 'PS/2 PASS')
    press(0x15)
    assert not gpu.mode_active


if __name__ == '__main__':
    machine = Machine(rom=read_rom(), cf_image=(DEST/'cf.img').read_bytes())
    try:
        verify(machine)
    finally:
        machine.close()
