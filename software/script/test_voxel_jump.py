"""Exercise the actual keyboard bit ISR, including key releases during jumps.

Unlike SIO tests, this catches accidental use of the alternate register bank.
Run with the same Python environment as run_voxel.py. Only the expensive pixel
shader is skipped; the real Z80 OS, game, FIFO and page latches still run.
"""
from pathlib import Path
import tempfile

import run_voxel as game


def scan(m, code):
    # The emulator has no CTC external TRG2 pin. Supply an IM2 acknowledge
    # at each bit, with PA0 carrying the PS/2 Set-2 data (odd parity).
    bits = [(code >> i) & 1 for i in range(8)]
    for bit in [0, *bits, 1 - (sum(bits) & 1), 1]:
        m.pio.a.input = 0xfe | bit
        for _ in range(80):
            if m.cpu.iff1 and not m.cpu.int_disabled and not m.ctc.int_pending():
                break
            m.run_ticks(64)
        else:
            raise AssertionError('PS/2 interrupt not accepted')
        m.cpu.set_int_vector_source(lambda: 0x44)
        try:
            assert m.cpu.on_handle_active_int()
        finally:
            m.cpu.set_int_vector_source(m.bus._int_vector)
        m.run_ticks(590)


def exercise(m, serial):
    # The kernel configures the PIO for input with no PIO interrupts;
    # the simplified PIO model otherwise interprets the data as an IRQ.
    m.pio.a.int_enable = m.pio.b.int_enable = False
    gpu = m.gpu
    execute = gpu._execute
    poses = []

    def trace(kind, args):
        if kind == 'VOX':
            poses.append(args)
        else:
            execute(kind, args)

    gpu._execute = trace

    def press(code, delay=350_000):
        head = m.cpu.alt_hl
        assert head >> 8 == 0xfd
        scan(m, code)
        m.run_ticks(delay)
        assert m.cpu.alt_hl == 0xfd00 + ((head+11) & 255), (code, hex(m.cpu.alt_hl))
        scan(m, 0xf0)
        scan(m, code)
        m.run_ticks(160_000)
        assert m.cpu.alt_hl == 0xfd00 + ((head+33) & 255)

    def jump(turn=False):
        poses.clear()
        press(0x29)  # space make and break
        if turn:
            press(0x4b)  # L, yaw right in flight
        m.run_ticks(6_300_000)
        heights = [pose[4] for pose in poses]
        assert heights and max(heights) == 61 and heights[-1] == 40, heights
        assert not turn or poses[0][5:7] != poses[-1][5:7]
        assert gpu.mode_active and gpu.cmd_done and not gpu.fifo_error

    jump()
    press(0x42)  # K, non-axis-aligned ray (pitch down)
    press(0x2b)  # F, dig the pedestal
    assert not gpu.voxels[256 + 12*16 + 8]
    press(0x42)  # K again: the ray now reaches the floor
    press(0x34)  # G, build one block on it
    assert gpu.voxels[256 + 12*16 + 8] == 5
    m.bus.ram[0xff00:0xff02] = b'\xf8\xff'  # wrap the low word in flight
    for _ in range(6):
        jump(turn=True)
    press(0x15)  # Q
    m.run_ticks(3_000_000)
    assert not gpu.mode_active and serial.text().rstrip().endswith('/>')
    print('PASS: PS/2 press/release, angled edit, repeated jumps, air turns, exit')


def check_timeout(m, serial, reason):
    gpu = m.gpu
    serial.push(b' ')
    m.run_ticks(500_000)
    read = gpu.read
    if reason == 'jump clock stalled':
        m.ctc.channels[0].count_enable = False
        m.ctc.channels[0].interrupt = False
    elif reason == 'render timeout':
        gpu.read = lambda port: read(port) & ~2 if port == 7 else read(port)
    elif reason == 'flip timeout':
        gpu.read = lambda port: 2 if port == 5 else read(port)
    m.run_ticks(18_000_000)
    assert not gpu.mode_active and reason.encode() in bytes(gpu.vram[::4]), reason
    assert serial.text().rstrip().endswith('/>')
    print('PASS: on-screen diagnostic:', reason)


if __name__ == '__main__':
    game.OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=game.OUT) as work:
        game.OUT = Path(work)
        for failure in (None, 'jump clock stalled', 'render timeout', 'flip timeout'):
            machine, backend = game.boot()
            try:
                if failure:
                    check_timeout(machine, backend, failure)
                else:
                    exercise(machine, backend)
            finally:
                machine.close()