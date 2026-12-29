"""Register model for rtl/mini_psg.v and host-rate scanout of guest writes."""
from array import array

RATE = 48000
TICKS = 126_000_000 / 563 / RATE


class PSG:
    def __init__(self):
        self.bank = self.latch = self.echo = self.noise = self.noise_reset = 0
        self.period = [0] * 8
        self.gain = [0] * 8
        self.shape = [0] * 8

    def write(self, port, value):
        self.echo = value
        if port == 9 and value in (248, 249):
            self.bank = value & 1
            return
        select = port == 8 and value & 128
        if select:
            self.latch = (value >> 4) & 7
        i = self.bank * 4 + self.latch // 2
        if self.latch & 1:
            if port == 9 and i != 3 and value >> 5 == 5:
                self.shape[i] = value & 31
            else:
                self.gain[i] = 15 - (value & 15)
        elif i == 3:
            self.noise = value & 7
            self.noise_reset += 1
        elif select:
            self.period[i] = (self.period[i] & 1008) | (value & 15)
        else:
            self.period[i] = (value & 63) * 16 | (self.period[i] & 15)


class Mixer:
    """Keep oscillator state on the audio thread across output blocks."""
    def __init__(self, psg):
        self.psg = psg
        self.phase = [0.0] * 8
        self.reset = -1

    def render(self, frames):
        p = self.psg
        gain, period, shape = p.gain[:], p.period[:], p.shape[:]
        out = array("h", [0]) * frames
        extended = False
        for i, length in enumerate(period):
            if not length or not gain[i]:
                continue
            extended |= i >= 4
            step = TICKS / (2 * length)
            phase = self.phase[i]
            duty = (shape[i] or 8) / 16
            level = gain[i] << 8
            for j in range(frames):
                if shape[i] & 16:
                    out[j] += (int(phase * 16)*2 - 15) * gain[i] * 16
                else:
                    out[j] += level if phase < duty else -level
                phase = (phase + step) % 1
            self.phase[i] = phase
        if self.reset != p.noise_reset:
            self.reset = p.noise_reset
            self.lfsr = 0x8000
            self.phase[3] = 0
        mode = p.noise & 3
        interval = 2 * period[2] if mode == 3 else 32 << mode
        if gain[3]:
            for j in range(frames):
                self.phase[3] += TICKS if interval else 0
                while interval and self.phase[3] >= interval:
                    self.phase[3] -= interval
                    feedback = self.lfsr ^ (self.lfsr >> 3 if p.noise & 4 else 0)
                    self.lfsr = (self.lfsr >> 1) | ((feedback & 1) << 15)
                out[j] += gain[3] * (256 if self.lfsr & 1 else -256)
        if extended:
            out = array("h", (v >> 1 for v in out))
        return out.tobytes()
