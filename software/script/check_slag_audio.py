"""Render the Z80 program's own PSG writes with the emulator's mixer."""
import wave
from run_slag import boot, OUT
from emulator.devices.psg import Mixer, RATE


def check(m, serial):
    p = m.gpu.psg
    mix = Mixer(p)
    pcm = bytearray()
    notes = set()
    heard = set()

    def run(blocks):
        for _ in range(blocks):
            m.run_ticks(36864)  # 5 ms at 7.3728 MHz
            pcm.extend(mix.render(RATE // 200))
            if p.gain[0]:
                notes.add(p.period[0])
            heard.update(i for i, level in enumerate(p.gain) if level)
            assert not m.gpu.fifo_error

    serial.push(b'\r')
    run(1800)  # Leave the sentry alive until its first attack.
    assert 5 in heard and len(notes) >= 3, (notes, heard)
    serial.push(bytes([144]))
    run(360)
    serial.push(bytes([128]))
    run(240)
    assert {0, 1, 2, 3, 4, 5, 6} <= heard
    assert any(pcm)
    with wave.open(str(OUT/'slag-psg.wav'), 'wb') as audio:
        audio.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        audio.writeframes(pcm)
    serial.push(b'b')
    run(120)
    assert not any(p.gain)
    serial.push(b'b')
    run(120)
    assert any(p.gain)
    serial.push(b'q')
    run(100)
    assert not any(p.gain)
    print('PSG OK', sorted(heard), len(notes), 'bass periods')


if __name__ == '__main__':
    machine, backend = boot()
    try:
        check(machine, backend)
    finally:
        machine.close()
