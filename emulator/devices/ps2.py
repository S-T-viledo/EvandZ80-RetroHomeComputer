"""Set-2 keyboard and remote-mode mouse on the unified board's PIO A."""
from collections import deque

KEYS = dict(zip("abcdefghijklmnopqrstuvwxyz1234567890", bytes.fromhex(
    "1c 32 21 23 24 2b 34 33 43 3b 42 4b 3a 31 44 4d 15 2d 1b 2c 3c 2a 1d 22 35 1a "
    "16 1e 26 25 2e 36 3d 3e 46 45")))
KEYS.update(Return=90, Escape=118, BackSpace=102, space=41, Tab=13,
            Shift_L=18, Shift_R=89, Control_L=20, Alt_L=17, Caps_Lock=88)
for names, code in zip(("minus underscore", "equal plus", "bracketleft braceleft",
                        "bracketright braceright", "backslash bar", "semicolon colon",
                        "apostrophe quotedbl", "comma less", "period greater",
                        "slash question", "grave asciitilde"),
                       bytes.fromhex("4e 55 54 5b 5d 4c 52 41 49 4a 0e")):
    KEYS.update(dict.fromkeys(names.split(), code))
for digit, name in enumerate("parenright exclam at numbersign dollar percent asciicircum ampersand asterisk parenleft".split()):
    KEYS[name] = KEYS[str(digit)]
KEYS.update({f"F{i}": v for i, v in enumerate(bytes.fromhex("05 06 04 0c 03 0b 83 0a 01 09 78 07"), 1)})
EXT = dict(Left=107, Right=116, Up=117, Down=114, Delete=113, Insert=112,
           Home=108, End=105, Prior=125, Next=122, Control_R=20, Alt_R=17, KP_Enter=90)


def frame(value):
    return [0, *((value >> i) & 1 for i in range(8)), 1 ^ (value.bit_count() & 1), 1]


class PS2:
    def __init__(self, machine):
        self.machine = machine
        machine.pio.ps2 = self
        self.reset()

    def reset(self):
        self.machine.cpu.batch_limit = 4096
        self.keys = deque()
        self.moves = deque()
        self.buttons = 0
        self.latch = 255
        self.start = None
        self.bit = 1
        self.next_bit = 0
        self.calls = 0

    def key(self, name, down):
        name = name.lower() if len(name) == 1 else name
        code = EXT.get(name, KEYS.get(name))
        if code is None:
            return
        if name in EXT:
            self.keys.extend(frame(224))
        if not down:
            self.keys.extend(frame(240))
        self.keys.extend(frame(code))
        self.machine.cpu.batch_limit = 590

    def tick(self):
        cpu = self.machine.cpu
        if (not self.keys or self.latch != 255 or cpu.cycles < self.next_bit
                or not cpu.iff1 or cpu.int_disabled or self.machine.ctc.int_pending()):
            return
        # One external TRG2 edge per bit. Hold PA0 until the ISR samples it.
        self.bit = self.keys[0]
        cpu.set_int_vector_source(lambda: 0x44)
        try:
            if cpu.on_handle_active_int():
                self.keys.popleft()
                if not self.keys:
                    cpu.batch_limit = 4096
                self.next_bit = cpu.cycles + 590
        finally:
            cpu.set_int_vector_source(self.machine.bus._int_vector)

    def move(self, dx, dy, buttons):
        if not self.moves or self.moves[-1][2] != buttons:
            self.moves.append([0, 0, buttons])
        self.moves[-1][0] += dx
        self.moves[-1][1] += dy

    def packet(self):
        if not self.moves:
            return [8 | self.buttons, 0, 0]
        move = self.moves[0]
        self.buttons = move[2]
        x, y = (max(-255, min(255, d)) for d in move[:2])
        move[0] -= x
        move[1] -= y
        if not any(move[:2]):
            self.moves.popleft()
        return [8 | self.buttons | (16 if x < 0 else 0) | (32 if y < 0 else 0), x & 255, y & 255]

    def write(self, value):
        now = self.machine.cpu.now()
        if self.latch == 55 and value == 183:
            self.start = now + 3000
            self.command = 0
            self.reply = []
        elif self.start is not None:
            n = (now - self.start) // 738
            if 0 <= n < 8:
                self.command |= ((value >> 6) & 1) << n
        self.latch = value

    def read(self):
        idle = (254 if self.latch & 8 else 252) | self.bit
        if self.start is None:
            return idle
        n, phase = divmod(self.machine.cpu.now() - self.start, 738)
        if n < 0:
            return idle
        if n < 11:
            data = 0 if n == 10 else (self.latch >> 6) & 1
        else:
            if not self.reply:
                self.calls += 1
                if self.command == 0xFF:
                    # A new application resets the mouse. Discard motion and
                    # clicks from the shell, retaining only held buttons.
                    if self.moves:
                        self.buttons = self.moves[-1][2]
                        self.moves.clear()
                    payload = [170, 0]
                elif self.command == 0xEB:
                    payload = self.packet()
                else:
                    payload = []
                for byte in [250] + payload:
                    self.reply.extend(frame(byte) + [1])
            i = n - 13
            if i >= len(self.reply):
                self.start = None
                return idle
            if i < 0 or i % 12 == 11:
                return idle
            data = self.reply[i]
        return 207 | data << 4 | int(phase >= 369) << 5
