"""Tang Nano unified_media, functional SD/PCM and media scanout model."""
from array import array
from threading import RLock
import zlib

from ..core.bus import SYSTEM_CLOCK_HZ
from .psg import RATE
from .sd import lookup

PHOTO, MOVIE, MUSIC, WIDE = range(16, 20)
BLOCK = {PHOTO: 307200, WIDE: 614400, MOVIE: 163*512, MUSIC: 4096}


class Media:
    def __init__(self, card, font):
        self.card = card
        self.lock = RLock()
        self.args = bytearray()
        self.sector = iter(())
        self.loaded = self.error = self.late = False
        self.request16 = self.host16 = False
        self.external_clock = False
        self.check = 0
        self.pending_check = False
        self.stop()
        if card is not None:
            try:
                offset, length = lookup(card, b"HZK16   FNT")
                if length == len(font):
                    content = card[offset:offset+length]
                    if len(content) == length:
                        font[:] = content
                        self.loaded = True
            except ValueError:
                pass

    def stop(self):
        self.mode = None
        self.frame = None
        self.position = self.fraction = 0

    @property
    def wide(self):
        return self.mode == WIDE or (self.frame is None and self.host16)

    @property
    def playing(self):
        return self.mode in (MOVIE, MUSIC)

    def status(self):
        return (int(self.mode is not None) | self.playing << 1 | self.error << 2
                | (self.card is not None) << 3 | (self.frame is not None) << 4
                | self.late << 5 | self.loaded << 6 | self.wide << 7)

    def read(self, port):
        with self.lock:
            if port == 10:
                return self.status()
            if port == 11:
                return len(self.args)
            if port == 12:
                return next(self.sector, 0)
            return self.check | (self.status() & 63)

    def write(self, port, value):
        if port == 11:
            if len(self.args) < 11:
                self.args.append(value)
            return
        if port != 10:
            return
        if value in (20, 21):
            self.request16 = value == 20
            return
        args, self.args = self.args, bytearray()
        with self.lock:
            self.sector = iter(())
            self.error = False
            if value == 31:
                self.stop()
                return
            if value == 0:
                return
            if self.mode is not None or self.card is None:
                self.error = True
                return
            self.late = False
            if value == 22 and len(args) == 4:
                start = int.from_bytes(args, "little") * 512
                if start+512 <= len(self.card):
                    self.sector = iter(self.card[start:start+512])
                else:
                    self.error = True
                return
            if value not in BLOCK or len(args) != 11:
                self.error = True
                return
            try:
                self.offset, size = lookup(self.card, args)
            except ValueError:
                self.error = True
                return
            if size < BLOCK[value] or (value in (MOVIE, MUSIC) and size % BLOCK[value]):
                self.error = True
                return
            if value != MUSIC:
                self.check = 0
            self.mode = value
            if value in (PHOTO, WIDE):
                self._show(self.card[self.offset:self.offset+BLOCK[value]])
            else:
                self.length = size//BLOCK[value] * (3200 if value == MOVIE else 2048)
                if value == MOVIE:
                    self._movie_frame()

    def _show(self, pixels):
        self.expected = zlib.crc32(pixels)
        self.frame = bytes(pixels)
        self.pending_check = True

    def _movie_frame(self):
        start = self.offset + self.position//3200 * BLOCK[MOVIE]
        self._show(self.card[start:start+76800])

    def vblank(self):
        with self.lock:
            self.host16 = self.request16
            if self.frame is not None and self.pending_check:
                # Compare the stored scanout with the bytes accepted at load.
                self.pending_check = False
                self.check |= 128 | ((zlib.crc32(self.frame) != self.expected) << 6)

    def tick(self, cycles):
        if self.playing and not self.external_clock:
            count, self.fraction = divmod(self.fraction+cycles*RATE, SYSTEM_CLOCK_HZ)
            self.advance(count)

    def advance(self, frames, samples=None):
        """One clock owns playback. The audio callback drives both tracks in GUI mode."""
        with self.lock:
            pos = 0
            while self.playing and pos < frames:
                movie = self.mode == MOVIE
                count = min(frames-pos, self.length-self.position)
                if movie:
                    count = min(count, 3200-self.position%3200)
                if samples is not None:
                    if movie:
                        block, sample = divmod(self.position, 3200)
                        start = self.offset+block*BLOCK[MOVIE]+76800+sample*2
                    else:
                        start = self.offset+self.position*2
                    pcm = array("h", self.card[start:start+count*2])
                    for i, level in enumerate(pcm):
                        samples[pos+i] += level >> 1
                self.position += count
                pos += count
                if self.position == self.length:
                    self.stop()
                elif movie and self.position%3200 == 0:
                    self._movie_frame()

    def mix(self, psg, underrun=False):
        if not self.playing:
            return psg
        self.late |= bool(underrun)
        samples = array("h", psg)
        self.advance(len(samples), samples)
        return samples.tobytes()
