"""Tang Nano 20K GPU (SLOT0) -- ports 40h-4Fh.

Models the Z80-facing host-bus interface of the FPGA GPU exactly as
``Tang-nano-20k(FPGA gpu)/rtl/host_bus_interface.v`` and
``z80-os/common/hw.inc`` specify:

* **Text mode** (80x30): command/status/data ports 40h-43h, a 32-bit VRAM cell
  per character ``{attr[7:0], bg[7:0], fg[7:0], char[7:0]}``, cursor, fg/bg/attr.
* **Graphics mode** (640x480x8, RGB332): two 307200-byte SDRAM pages (A/B),
  the 40-bit command FIFO (46h/47h), and the hardware cursor (48h-4Fh).

The register map is frozen in ``hw.inc``; the emulator implements it verbatim
so any kernel/shell/driver change keeps working against the same hardware.
"""

from __future__ import annotations

from .base import Peripheral
from ..core.bus import SYSTEM_CLOCK_HZ
from .psg import PSG
from .media import Media
from . import raster
from .voxel import render_voxels

# Text-mode commands (40h).
CMD_NONE = 0x00
CMD_CLEAR = 0x01
CMD_SET_CURSOR = 0x02
CMD_SET_FG = 0x03
CMD_SET_BG = 0x04
CMD_SET_ATTR = 0x05
CMD_WRITE_CHAR = 0x06
CMD_WRITE_STRING = 0x07
CMD_SCROLL = 0x08

# Status (40h read).
ST_READY = 0x01
ST_BUSY = 0x02
ST_PENDING = 0x04
ST_ERROR = 0x40
ST_SIGNATURE = 0x80

# Command FIFO (47h).
CTL_FLUSH = 0x01
CTL_CLRERR = 0x02
STC_VBLANK = 0x01
STC_CMD_DONE = 0x02
STC_FIFO_ERROR = 0x04
STC_FLUSH_ACK = 0x08
STC_FREE_HI = 0x10
STC_PHASE_MASK = 0xE0

# Graphics draw opcodes (Stage 11/12 + GPU3D stage 0).  See hw.inc and
# tests/probe_gblit.py for the frozen dispatch contract.
OP_NOP = 0x00
OP_TAG = 0x01
OP_BULK = 0x02
OP_CLEAR = 0x03
OP_FILL = 0x04
OP_LINE = 0x05
OP_BLIT = 0x06
OP_BLIT_T = 0x07
OP_STREAM = 0x08
OP_CHAR = 0x09
OP_TEXT = 0x0A
OP_SPRITE = 0x12
OP_SCROLL = 0x13
OP_TRI = 0x27
OP_MESH = 0x2b
OP_TILE0, OP_TILE1 = 0x2c, 0x2d
OP_TEXTRI, OP_TEXEL, OP_MIRROR = 0x28, 0x29, 0x2a
OP_RECT = 0x0D
OP_CJK = 0x0E
OP_FONT = 0x0F
OP_CJKT = 0x10
OP_RAY_COLUMN = 0x20
OP_RAY_CLEAR = 0x24
OP_VOXSET = 0x25
OP_VOX = 0x26

RING_WORDS = 512
RING_USABLE = 511
STAGING_BYTES = 1 << 20  # 1 MB staging window (0x100000)

# Engine cost per command, in 46h/47h reads (mirrors probe_gblit.py).
ENGINE_COST = {
    OP_CLEAR: 30, OP_FILL: 8, OP_LINE: 4,
    OP_BLIT: 4, OP_BLIT_T: 4, OP_STREAM: 2,
    OP_CHAR: 4, OP_TEXT: 4, OP_RECT: 8,
    OP_CJK: 40, OP_FONT: 8, OP_CJKT: 24,
    OP_RAY_COLUMN: 4, OP_RAY_CLEAR: 30,
    OP_VOXSET: 1, OP_VOX: 64,
}

TEXT_COLS = 80
TEXT_ROWS = 30
FB_W = 640
FB_H = 480
FB_SIZE = FB_W * FB_H  # 307200 bytes per page
FIFO_WORDS = 512


class GPU(Peripheral):
    """Tang Nano 20K GPU on ports 40h-4Fh (SLOT0)."""

    def __init__(self) -> None:
        super().__init__("GPU", 0x40, 16)
        self.psg = PSG()
        # Text mode state.
        self.cursor_col = 0
        self.cursor_row = 0
        self.fg = 0xFF
        self.bg = 0x00
        self.attr = 0x00
        self.current_cmd = CMD_NONE
        self.param_index = 0
        self.string_remaining = 0
        self.pending_col = 0
        self.error_flag = False
        self.vram = bytearray(TEXT_COLS * TEXT_ROWS * 4)
        # Graphics mode state.
        self.frame_ticks = 0
        self.mode_req = 0
        self.mode_active = 0
        self.page_req = 0
        self.page_fill = 0
        self.fb_ready = True
        self.pages = [bytearray(FB_SIZE) for _ in range(2)]
        # Command FIFO (46h/47h) + blit engine.
        self.fifo_acc = []          # byte accumulator (0..4 bytes)
        self.fifo_ring = []         # completed 5-byte words
        self.fifo_phase = 0         # 0..4 byte phase
        self.fifo_error = False
        self.fifo_flush_ack = False
        self.parse_state = 0        # 0 = idle, 1 = skip
        self.skip_left = 0
        self.retired = 0
        self.last_tag = 0
        self.response = bytearray(5)
        # Engine.
        self.engine_queue = []      # (kind, cost, args)
        self.texture = bytearray(256)
        self.zbuffer = bytearray(FB_SIZE)
        self.vertices = [(0,0,0)]*256
        self.faces = [(0,0,0,0)]*256
        self.matrix = (64,0,0,0,64,0,0,0,64)
        self.engine_budget = 0
        self.engine_err = False
        self.staging = bytearray(STAGING_BYTES)
        self.voxels = bytearray(2048)
        # 8x16 font for CHAR/TEXT (ASCII 0x20-0x7E + 0xB0-0xDF).
        self._font = self._build_font()
        # GB2312 16x16 font for CJK_CHAR/CJK_TEXT/FONT_LOAD (94x94 grid, 32B/glyph);
        # loaded directly from the blob (no TF/FAT32 emulation needed).
        self.cjk_mem = self._build_cjk_font()
        # Hardware cursor.
        self.origins = [(0, 0)] * 2
        self.curs_x = 0
        self.curs_y = 0
        self.curs_enable = False
        self.curs_ptr = 0
        self.curs_img = bytearray(1024)
        self.other_pages = None
        self.mount_sd(None)

    def mount_sd(self, image):
        """Mount a read-only card. Keep the GUI clock selection across resets."""
        clock = hasattr(self, "media") and self.media.external_clock
        self.sd_image = image
        self.media = Media(image, self.cjk_mem)
        self.media.external_clock = clock

    # ------------------------------------------------------------------ #
    # Port interface
    # ------------------------------------------------------------------ #
    @property
    def page_active(self) -> int:
        return self.page_fill

    def display_frame(self):
        """Apply the RGB332 scanout origin, then composite the screen cursor."""
        raw = self.pages[self.page_fill]
        x, y = self.origins[self.page_fill]
        if not (x or y or self.curs_enable):
            return bytes(raw)
        if x or y:
            out = bytearray()
            for line in range(FB_H):
                start = (line + y) % FB_H * FB_W
                out.extend(raw[start+x:start+FB_W])
                out.extend(raw[start:start+x])
        else:
            out = bytearray(raw)
        if self.curs_enable:
            for i, color in enumerate(self.curs_img):
                u, v = self.curs_x + i % 32, self.curs_y + i // 32
                if color and u < FB_W and v < FB_H:
                    out[v*FB_W+u] = color
        return bytes(out)

    def tick(self, ticks: int) -> None:
        if self.engine_queue:
            self._service_engine(max(1, ticks // 64))
        self.media.tick(ticks)
        # 25.2 MHz / (800 * 525) = 60 Hz.  Requests latch at frame start.
        self.frame_ticks += ticks
        if self.frame_ticks >= SYSTEM_CLOCK_HZ // 60:
            self.frame_ticks %= SYSTEM_CLOCK_HZ // 60
            if self.media.request16 != self.media.host16:
                # The bridge stores expanded RGB332 in a separate pair of pages.
                if self.other_pages is None:
                    self.other_pages = [bytearray(FB_SIZE), bytearray(FB_SIZE)]
                self.pages, self.other_pages = self.other_pages, self.pages
            self.media.vblank()
            self.mode_active = self.mode_req
            self.page_fill = self.page_req
            if not self.mode_active:
                self.origins = [(0, 0)] * 2

    def read(self, offset: int) -> int:
        addr = offset & 0x0F
        if 10 <= addr <= 13:
            return self.media.read(addr)
        if addr == 0x00:
            s = ST_SIGNATURE | ST_READY
            if self.error_flag:
                s |= ST_ERROR
            if self.current_cmd != CMD_NONE:
                s |= ST_PENDING
            return s
        if addr == 0x01:
            return self.current_cmd
        if addr == 0x02:
            return self.cursor_col & 0x7F
        if addr == 0x03:
            return self.cursor_row & 0x1F
        if addr == 0x04:
            return (self.mode_active & 0x01) | \
                   ((1 if self.mode_req != self.mode_active else 0) << 1)
        if addr == 0x05:
            return (self.page_fill & 0x01) | \
                   ((1 if self.page_req != self.page_fill else 0) << 1)
        if addr == 0x06:
            return (RING_WORDS - len(self.fifo_ring)) & 0xFF
        if addr == 0x07:
            self._service_engine()
            s = (self.cmd_done and STC_CMD_DONE) | \
                (self.fifo_error and STC_FIFO_ERROR) | \
                (self.fifo_flush_ack and STC_FLUSH_ACK)
            if (RING_WORDS - len(self.fifo_ring)) >= 256:
                s |= STC_FREE_HI
            s |= (self.fifo_phase & 0x07) << 5
            return s
        if addr == 0x08:
            return 1
        if addr == 0x09:
            return self.psg.echo
        if addr == 0x0E:
            return self.response.pop(0) if self.response else 0
        if addr == 0x0F:
            return len(self.response)
        return 0x00

    def write(self, offset: int, value: int) -> None:
        value &= 0xFF
        addr = offset & 0x0F
        if addr == 0x04:  # mode
            if value & 0xFE:
                self.error_flag = True
            elif value & 0x01:
                if self.fb_ready:
                    self.mode_req = 1
                else:
                    self.error_flag = True
            else:
                self.mode_req = 0
        elif addr == 0x05:  # page
            if value & 0xFE:
                self.error_flag = True
            else:
                self.page_req = value & 0x01
        elif addr == 0x06:  # FIFO byte push
            self._push_fifo_byte(value)
        elif addr == 0x07:  # FIFO control
            if value & CTL_FLUSH:
                self.fifo_acc = []
                self.fifo_ring = []
                self.fifo_phase = 0
                self.parse_state = 0
                self.skip_left = 0
                self.fifo_flush_ack = True
            if value & CTL_CLRERR:
                self.fifo_error = False
                self.engine_err = False
        elif addr == 0x00:  # text command
            self._text_command(value)
        elif addr == 0x01:  # text data
            self._text_data(value)
        elif addr == 0x02:  # fast char
            self._write_char(value)
        elif addr in (8, 9):
            self.psg.write(addr, value)
        elif addr in (10, 11, 12, 13):
            self.media.write(addr, value)
        elif addr == 0x0E:
            self.curs_img[self.curs_ptr % 1024] = value
            self.curs_ptr = (self.curs_ptr + 1) % 1024
        elif addr == 0x0F:
            self.curs_ptr = 0
        else:
            self.error_flag = True

    # ------------------------------------------------------------------ #
    # Text-mode helpers
    # ------------------------------------------------------------------ #
    def _text_command(self, cmd: int) -> None:
        self.param_index = 0
        self.string_remaining = 0
        if cmd == CMD_NONE:
            self.current_cmd = CMD_NONE
            self.error_flag = False
        elif cmd == CMD_SCROLL:
            self.current_cmd = CMD_NONE
            stride = TEXT_COLS * 4
            self.vram[:-stride] = self.vram[stride:]
            self.vram[-stride:] = bytes((32, self.fg, self.bg, self.attr & 1)) * TEXT_COLS
        elif cmd == CMD_CLEAR:
            self.current_cmd = CMD_NONE
            cell = (self.attr << 24) | (self.bg << 16) | (self.fg << 8) | 0x20
            for i in range(TEXT_COLS * TEXT_ROWS):
                self.vram[i * 4:i * 4 + 4] = cell.to_bytes(4, "little")
            self.cursor_col = 0
            self.cursor_row = 0
        elif cmd in (CMD_SET_CURSOR, CMD_SET_FG, CMD_SET_BG, CMD_SET_ATTR,
                     CMD_WRITE_CHAR, CMD_WRITE_STRING):
            self.current_cmd = cmd
        else:
            self.current_cmd = CMD_NONE
            self.error_flag = True

    def _text_data(self, value: int) -> None:
        cmd = self.current_cmd
        if cmd == CMD_SET_CURSOR:
            if not self.param_index:
                self.pending_col = value if value <= 79 else 79
                self.param_index = 1
            else:
                self.cursor_col = self.pending_col
                self.cursor_row = value if value <= 29 else 29
                self.current_cmd = CMD_NONE
                self.param_index = 0
        elif cmd == CMD_SET_FG:
            self.fg = value
            self.current_cmd = CMD_NONE
        elif cmd == CMD_SET_BG:
            self.bg = value
            self.current_cmd = CMD_NONE
        elif cmd == CMD_SET_ATTR:
            self.attr = value
            self.current_cmd = CMD_NONE
        elif cmd == CMD_WRITE_CHAR:
            self._write_char(value)
            self.current_cmd = CMD_NONE
        elif cmd == CMD_WRITE_STRING:
            if not self.param_index:
                self.string_remaining = value
                self.param_index = (value != 0)
                if value == 0:
                    self.current_cmd = CMD_NONE
            else:
                self._write_char(value)
                self.string_remaining -= 1
                if self.string_remaining == 1:
                    self.current_cmd = CMD_NONE
                    self.param_index = 0
        else:
            self.error_flag = True

    def _write_char(self, value: int) -> None:
        addr = (self.cursor_row * TEXT_COLS + self.cursor_col) * 4
        cell = (self.attr << 24) | (self.bg << 16) | (self.fg << 8) | value
        self.vram[addr:addr + 4] = cell.to_bytes(4, "little")
        if self.cursor_col == 79:
            self.cursor_col = 0
            self.cursor_row = 0 if self.cursor_row == 29 else self.cursor_row + 1
        else:
            self.cursor_col += 1

    # ------------------------------------------------------------------ #
    # Command FIFO packer + parse FSM + blit engine
    # ------------------------------------------------------------------ #
    @property
    def cmd_done(self) -> bool:
        return (self.parse_state == 0 and self.fifo_phase == 0
                and not self.fifo_ring and not self.engine_queue)

    def _push_fifo_byte(self, b: int) -> None:
        if len(self.fifo_acc) == 4:
            word = bytes(self.fifo_acc + [b])
            self.fifo_acc = []
            self.fifo_phase = 0
            if len(self.fifo_ring) >= RING_USABLE:
                self.fifo_error = True
            else:
                self.fifo_ring.append(word)
                self._drain_fifo()
                self._snapshot_if_done()
        else:
            self.fifo_acc.append(b)
            self.fifo_phase += 1

    def _drain_fifo(self) -> None:
        while self.fifo_ring:
            if self.parse_state == 1:
                self.fifo_ring.pop(0)
                self.skip_left -= 1
                if self.skip_left == 0:
                    self.retired += 1
                    self.parse_state = 0
                continue
            w = self.fifo_ring[0]
            op, ln = w[0], w[1]
            if op == OP_NOP:
                if ln != 0:
                    self.fifo_error = True
                    self.parse_state = 1
                    self.skip_left = ln
                else:
                    self.fifo_ring.pop(0)
                    self.retired += 1
            elif op == OP_TAG:
                if ln != 0:
                    self.fifo_error = True
                    self.parse_state = 1
                    self.skip_left = ln
                else:
                    self.fifo_ring.pop(0)
                    self.last_tag = (w[2] << 16) | (w[3] << 8) | w[4]
                    self.retired += 1
            elif op == OP_BULK:
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                for _ in range(ln):
                    self.fifo_ring.pop(0)
                self.retired += 1
            elif op == OP_CLEAR:
                self.fifo_ring.pop(0)
                self.retired += 1
                self.engine_queue.append(("CLEAR", ENGINE_COST[OP_CLEAR], w[2]))
            elif OP_FILL <= op <= OP_TEXT and ln == 0:
                self.fifo_ring.pop(0)
                self.retired += 1
            elif op in (0x11, OP_SCROLL, OP_SPRITE, OP_TRI, OP_TEXTRI, OP_MIRROR,
                        OP_TEXEL, OP_MESH, OP_TILE0, OP_TILE1):
                if ln + 1 > len(self.fifo_ring):
                    break
                del self.fifo_ring[0]
                params = bytes(w[2:5]) + b"".join(self.fifo_ring[:ln])
                del self.fifo_ring[:ln]
                if op == 0x11 and ln == 0:
                    self.curs_x = params[0] + ((params[2] & 3) << 8)
                    self.curs_y = params[1] + ((params[2] & 4) << 6)
                    self.curs_enable = bool(params[2] & 8)
                    continue
                self.retired += 1
                x, y = params[0]*4, int.from_bytes(params[1:3], 'little')
                if op == OP_MESH and ln == 2 and params[0]<=4:
                    self.engine_queue.append(("MESH",8,params))
                elif op == OP_TEXEL and ln == 0:
                    self.engine_queue.append(("TEXEL", 1, params[:2]))
                elif op in (OP_TRI, OP_TEXTRI, OP_MIRROR, OP_TILE0, OP_TILE1) and ln == 2:
                    from struct import iter_unpack
                    vertices = list(iter_unpack('<HH', params[:12]))
                    if any(u > FB_W or v > FB_H for u,v in vertices):
                        self._engine_reject()
                    else:
                        self.engine_queue.append(("TRI", 8, (vertices, params[12], op)))
                elif op == OP_SCROLL and not ln and x < FB_W and y < FB_H:
                    self.engine_queue.append(("SCROLL", 1, (x, y)))
                elif op == OP_SPRITE and ln == 2:
                    self._dispatch_draw(op, params[:3], [params[3:]])
                else:
                    self._engine_reject()
            elif op == OP_RECT:
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                words = [self.fifo_ring.pop(0) for _ in range(ln)]
                self.retired += 1
                self._dispatch_draw(op, w[2:5], words)
                continue
            elif OP_FILL <= op <= OP_TEXT:
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                words = [self.fifo_ring.pop(0) for _ in range(ln)]
                self.retired += 1
                self._dispatch_draw(op, w[2:5], words)
                continue
            elif op in (OP_VOXSET, OP_VOX):
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                params = bytes(w[2:5]) + b"".join(self.fifo_ring[:ln])
                del self.fifo_ring[:ln]
                self.retired += 1
                if op == OP_VOXSET and ln == 0 and max(params[1:]) < 8:
                    self.engine_queue.append(("VOXSET", ENGINE_COST[op], params))
                elif (op == OP_VOX and ln == 2 and params[1] < 16
                      and params[3] < 16 and params[4] < 128):
                    self.engine_queue.append(("VOX", ENGINE_COST[op], params))
                else:
                    self._engine_reject()
            elif op == OP_RAY_CLEAR:
                self.fifo_ring.pop(0)
                self.retired += 1
                self.engine_queue.append(("RAY_CLEAR", ENGINE_COST[OP_RAY_CLEAR], None))
            elif op in (OP_CJK, OP_FONT, OP_CJKT):
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                words = [self.fifo_ring.pop(0) for _ in range(ln)]
                self.retired += 1
                self._dispatch_draw(op, w[2:5], words)
                continue
            elif op == OP_RAY_COLUMN:
                if ln + 1 > len(self.fifo_ring):
                    break
                self.fifo_ring.pop(0)
                words = [self.fifo_ring.pop(0) for _ in range(ln)]
                self.retired += 1
                self._dispatch_ray(words)
                continue
            else:
                self.fifo_error = True
                if ln == 0:
                    self.fifo_ring.pop(0)
                    self.retired += 1
                else:
                    self.parse_state = 1
                    self.skip_left = ln
            if self.parse_state == 1 and not self.fifo_ring:
                break

    def _engine_reject(self) -> None:
        self.engine_err = True
        self.fifo_error = True

    def _dispatch_draw(self, op: int, hdr3: bytes, words: list) -> None:
        pbuf = bytes(hdr3) + b"".join(words)
        if op == OP_FONT:
            dst = pbuf[0] | (pbuf[1] << 8) | (pbuf[2] << 16)
            if dst + 4 * len(words) > len(self.cjk_mem):
                self._engine_reject()
                return
            self.engine_queue.append(("FONT", ENGINE_COST[OP_FONT],
                                      (dst, [w[0:4] for w in words])))
            return
        if op == OP_CJK:
            x = pbuf[0] | (pbuf[1] << 8)
            y = pbuf[2] | (pbuf[3] << 8)
            idx = pbuf[4] | (pbuf[5] << 8)
            color = pbuf[6]
            if (x & 3) != 0 or x > 624 or y > 464 or idx > 8835:
                self._engine_reject()
            else:
                self.engine_queue.append(("CJK", ENGINE_COST[OP_CJK],
                                          (x, y, idx, color)))
            return
        if op == OP_CJKT:
            x = pbuf[0] | (pbuf[1] << 8)
            y = pbuf[2] | (pbuf[3] << 8)
            color = pbuf[4]
            count = pbuf[5]
            idxs = pbuf[6:6 + 2 * count]
            if (x & 3) != 0 or x + 16 * count > 640 or y > 464:
                self._engine_reject()
            else:
                self.engine_queue.append(("CJKT", ENGINE_COST[OP_CJKT],
                                          (x, y, color, count, bytes(idxs))))
            return
        if op == OP_STREAM:
            off = pbuf[0] | (pbuf[1] << 8) | (pbuf[2] << 16)
            if (off >> 20) != 0 or (off & 3) != 0:
                self._engine_reject()
                return
            self.engine_queue.append(("STREAM", ENGINE_COST[OP_STREAM],
                                      (off, [w[0:4] for w in words])))
            return
        a = pbuf[0] | (pbuf[1] << 8)
        b = pbuf[2] | (pbuf[3] << 8)
        c = pbuf[4] | (pbuf[5] << 8)
        d = pbuf[6] | (pbuf[7] << 8)
        ac_sum = (a & 0x3FF) + (c & 0x3FF)
        bd_sum = (b & 0x3FF) + (d & 0x3FF)
        if op == OP_FILL:
            fill_bad = (a > 640 or c > 640 or b > 480 or d > 480 or
                        c == 0 or d == 0 or ac_sum > 640 or bd_sum > 480 or
                        (a & 3) != 0 or (c & 3) != 0)
            if fill_bad:
                self._engine_reject()
            else:
                self.engine_queue.append(("FILL", ENGINE_COST[OP_FILL],
                                          (a, b, c, d, pbuf[8])))
        elif op == OP_LINE:
            if a > 639 or b > 479 or c > 639 or d > 479:
                self._engine_reject()
            else:
                self.engine_queue.append(("LINE", ENGINE_COST[OP_LINE],
                                          (a, b, c, d, pbuf[8])))
        elif op in (OP_BLIT, OP_BLIT_T, OP_SPRITE):
            bounds_bad = (a > 640 or c > 640 or b > 480 or d > 480 or
                          c == 0 or d == 0 or ac_sum > 640 or bd_sum > 480)
            e = pbuf[8] | (pbuf[9] << 8) | (pbuf[10] << 16)
            pitch = c
            if op == OP_SPRITE:
                pitch = (e >> 20)*256 + pbuf[12]
                e &= 0xfffff
                bounds_bad |= not c <= pitch <= 1023
            elif e >> 20 or e & 3:
                bounds_bad = True
            if bounds_bad:
                self._engine_reject()
            else:
                key = None if op == OP_BLIT else pbuf[11]
                self.engine_queue.append(("BLIT", ENGINE_COST[OP_BLIT],
                                          (a, b, c, d, e, key, pitch)))
        elif op == OP_RECT:
            if a > 640 or c > 640 or b > 480 or d > 480 or c == 0 or d == 0 or ac_sum > 640 or bd_sum > 480:
                self._engine_reject()
            else:
                self.engine_queue.append(("RECT", ENGINE_COST[OP_RECT], (a, b, c, d, pbuf[8])))
        elif op == OP_CHAR:
            x = pbuf[0] | (pbuf[1] << 8)
            y = pbuf[2] | (pbuf[3] << 8)
            ch = pbuf[4]
            color = pbuf[5]
            if (x & 3) != 0 or x > 632 or y > 464 or not self._printable(ch):
                self._engine_reject()
            else:
                self.engine_queue.append(("CHAR", ENGINE_COST[OP_CHAR],
                                          (x, y, ch, color)))
        elif op == OP_TEXT:
            x = pbuf[0] | (pbuf[1] << 8)
            y = pbuf[2] | (pbuf[3] << 8)
            color = pbuf[4]
            count = pbuf[5]
            # Two pad bytes finish the parameter word before the text words.
            chars = pbuf[8:8 + count]
            if (x & 3) != 0 or x + 8 * count > 640 or y > 464:
                self._engine_reject()
            else:
                self.engine_queue.append(("TEXT", ENGINE_COST[OP_TEXT],
                                          (x, y, color, count, chars)))

    def _dispatch_ray(self, words: list) -> None:
        w0 = words[0] if words else b"\x00\x00\x00\x00\x00"
        col, top, bottom, color, depth = w0[0], w0[1], w0[2], w0[3], w0[4]
        self.engine_queue.append(("RAY_COLUMN", ENGINE_COST[OP_RAY_COLUMN],
                                  (col, top, bottom, color, depth)))

    def _snapshot_if_done(self):
        if self.cmd_done:
            self.response[:] = self.last_tag.to_bytes(3, "little") + (self.retired & 65535).to_bytes(2, "little")

    def _service_engine(self, budget=1) -> None:
        if not self.engine_queue:
            return
        self.engine_budget += budget
        while self.engine_queue:
            kind, cost, args = self.engine_queue[0]
            if self.engine_budget < cost:
                break
            self.engine_budget -= cost
            self.engine_queue.pop(0)
            self._execute(kind, args)
        if not self.engine_queue:
            self.engine_budget = 0
            self._snapshot_if_done()

    def _mesh(self, data):
        from struct import unpack_from
        cmd,slot=data[:2]
        if cmd==0:
            self.vertices[slot]=unpack_from('3b',data,2)
        elif cmd==1:
            self.faces[slot]=tuple(data[2:6])
        elif cmd==2:
            self.matrix=unpack_from('9b',data,1)
        elif cmd==4:
            self.zbuffer[:]=bytes(FB_SIZE)
        else:
            nv,first,nf,tx,ty,tz,wide,tint,base=unpack_from('<3B3h3B',data,1)
            screen={}
            depths={}
            def signed13(n):
                return ((n+4096)&8191)-4096
            def project(n,f):
                return (-1 if n<0 else 1)*(abs(n)*f//z)
            for i in range(nv):
                idx=(base+i)&255
                v=self.vertices[idx]
                x,y,z=[signed13(t+sum(a*b for a,b in zip(v,self.matrix[j:j+3]))//64)
                       for j,t in zip((0,3,6),(tx,ty,tz))]
                if z>=16:
                    u=320+project(x,192 if wide&1 else 256)
                    w=240+project(y,256)
                    if 0<=u<=640 and 0<=w<=480:
                        screen[idx]=(u,w)
                        depths[idx]=min(255,16320//z)
            for i in range(nf):
                a,b,c,col=self.faces[(first+i)&255]
                if a in screen and b in screen and c in screen:
                    zs=(depths[a],depths[b],depths[c]) if wide&2 else None
                    self._execute("TRI",([screen[a],screen[b],screen[c]],tint or col,OP_TRI,zs))

    def _execute(self, kind: str, args) -> None:
        page = self.pages[1 - self.page_fill]
        if kind == "CLEAR":
            page[:] = bytes([args]) * FB_SIZE
        elif kind == "VOXSET":
            self.voxels[args[0] + 256 * args[1]] = args[2]
        elif kind == "VOX":
            render_voxels(page, self.voxels, args)
        elif kind == "FILL":
            x, y, w, h, color = args
            row = bytes([color]) * w
            for r in range(y, y + h):
                base = r * FB_W + x
                page[base:base + w] = row
        elif kind == "RECT":
            x, y, w, h, color = args
            for xx in range(x, x + w):
                if 0 <= xx < FB_W:
                    if 0 <= y < FB_H: page[y * FB_W + xx] = color
                    if 0 <= y + h - 1 < FB_H: page[(y + h - 1) * FB_W + xx] = color
            for yy in range(y, y + h):
                if 0 <= yy < FB_H:
                    if 0 <= x < FB_W: page[yy * FB_W + x] = color
                    if 0 <= x + w - 1 < FB_W: page[yy * FB_W + x + w - 1] = color
        elif kind == "LINE":
            x0, y0, x1, y1, color = args
            dx = abs(x1 - x0)
            dy = abs(y1 - y0)
            err = dx - dy
            sx = 1 if x1 >= x0 else -1
            sy = 1 if y1 >= y0 else -1
            x, y = x0, y0
            while True:
                if 0 <= x < FB_W and 0 <= y < FB_H:
                    page[y * FB_W + x] = color
                if x == x1 and y == y1:
                    break
                e2 = err * 2
                if e2 > -dy:
                    err -= dy
                    x += sx
                if e2 < dx:
                    err += dx
                    y += sy
        elif kind == "MESH":
            self._mesh(args)
        elif kind == "TEXEL":
            self.texture[args[0]] = args[1]
        elif kind == "TRI":
            vertices, color, op = args[:3]
            zs=args[3] if len(args)>3 else None
            if raster.native:
                flags = int(op != OP_TRI) | (2 if op in (OP_MIRROR, OP_TILE1) else 0)
                if op in (OP_TILE0, OP_TILE1):
                    flags |= 4
                params = raster.Params(*vertices[0], *vertices[1], *vertices[2],
                                       color, flags, *(zs or (-1, 0, 0)))
                raster.native.triangle(raster.buffer(page, FB_SIZE), raster.buffer(self.zbuffer, FB_SIZE),
                                       raster.buffer(self.texture, 256), params)
                return
            xs, ys = zip(*vertices)
            area = 2 * ((xs[1]-xs[0])*(ys[2]-ys[0])-(ys[1]-ys[0])*(xs[2]-xs[0]))
            if area <= 0:
                return
            edges = [(x,y,u-x,v-y) for (x,y),(u,v) in
                     zip(vertices, vertices[1:]+vertices[:1])]
            for y in range(min(ys),max(ys)):
                for x in range(min(xs),max(xs)):
                    for a,b,dx,dy in edges:
                        d = dx*(2*(y-b)+1)-dy*(2*(x-a)+1)
                        if d < 0 or (d == 0 and not (dy < 0 or (dy == 0 and dx > 0))):
                            break
                    else:
                        ink = color
                        if zs:
                            a,b,dx,dy=edges[0]
                            v=dx*(2*(y-b)+1)-dy*(2*(x-a)+1)
                            u,v=256*d//area,256*v//area
                            depth=((256-u-v)*zs[0]+u*zs[1]+v*zs[2])//256
                            if depth<=self.zbuffer[y*FB_W+x]:
                                continue
                            self.zbuffer[y*FB_W+x]=depth
                        if op != OP_TRI:
                            a,b,dx,dy = edges[0]
                            v = dx*(2*(y-b)+1)-dy*(2*(x-a)+1)
                            addr = min(15,16*v//area)*16 + min(15,16*d//area)
                            if op in (OP_MIRROR, OP_TILE1):
                                addr ^= 255
                            if op in (OP_TILE0, OP_TILE1) and not self.texture[addr]:
                                continue
                            ink = self.texture[addr] or color
                        page[y*FB_W+x] = ink
        elif kind == "SCROLL":
            self.origins[1-self.page_fill] = args
        elif kind == "BLIT":
            dx, dy, w, h, src, key, pitch = args
            if raster.native and key is not None:
                raster.native.blit(raster.buffer(page, FB_SIZE), raster.buffer(self.staging, STAGING_BYTES),
                                   raster.Params(*args))
                return
            for r in range(h):
                srow = src + r * pitch
                drow = (dy + r) * FB_W + dx
                if key is None and 0 <= srow <= STAGING_BYTES-w and 0 <= drow <= FB_SIZE-w:
                    page[drow:drow+w] = self.staging[srow:srow+w]
                    continue
                for j in range(w):
                    if drow + j < FB_SIZE:
                        v = self.staging[(srow + j) & 0xfffff]
                        if key is None or v != key:
                            page[drow + j] = v
        elif kind == "STREAM":
            off, words = args
            o = off
            for pix in words:
                if o + 4 <= STAGING_BYTES:
                    self.staging[o:o + 4] = pix
                o += 4
        elif kind == "CHAR":
            x, y, ch, color = args
            self._draw_glyph(page, x, y, ch, color)
        elif kind == "TEXT":
            x, y, color, count, chars = args
            for i, ch in enumerate(chars):
                self._draw_glyph(page, x + i * 8, y, ch, color)
        elif kind == "FONT":
            dst, words = args
            o = dst
            for w in words:
                if o + 4 <= len(self.cjk_mem):
                    self.cjk_mem[o:o + 4] = w
                o += 4
        elif kind == "CJK":
            x, y, idx, color = args
            self._draw_cjk(page, x, y, idx, color)
        elif kind == "CJKT":
            x, y, color, count, idxs = args
            for i in range(count):
                idx = idxs[2 * i] | (idxs[2 * i + 1] << 8)
                self._draw_cjk(page, x + 16 * i, y, idx, color)
        elif kind == "RAY_CLEAR":
            pass
        elif kind == "RAY_COLUMN":
            col, top, bottom, color, depth = args
            x0 = col * 4
            for r in range(top, bottom):
                if 0 <= r < FB_H:
                    for dx in range(4):
                        if x0 + dx < FB_W:
                            page[r * FB_W + x0 + dx] = color

    def _draw_glyph(self, page, x, y, ch, color) -> None:
        if not self._printable(ch):
            return
        glyph = self._font.get(ch)
        if glyph is None:
            return
        for gy in range(16):
            bits = glyph[gy]
            for gx in range(8):
                if (bits >> (7 - gx)) & 1:
                    px = x + gx
                    py = y + gy
                    if 0 <= px < FB_W and 0 <= py < FB_H:
                        page[py * FB_W + px] = color

    @staticmethod
    def _printable(ch: int) -> bool:
        return (0x20 <= ch <= 0x7E) or (0xB0 <= ch <= 0xDF)

    def _draw_cjk(self, page, x, y, idx, color) -> None:
        """Draw one 16x16 GB2312 glyph from cjk_mem at grid idx (transparent)."""
        base = idx * 32
        if base + 32 > len(self.cjk_mem):
            return
        g = self.cjk_mem[base:base + 32]
        for r in range(16):
            row = (g[2 * r] << 8) | g[2 * r + 1]
            for c in range(16):
                if row & (1 << (15 - c)):
                    px = x + c
                    py = y + r
                    if 0 <= px < FB_W and 0 <= py < FB_H:
                        page[py * FB_W + px] = color

    @staticmethod
    def _build_font() -> dict:
        from .font import FONT
        return FONT

    @staticmethod
    def _build_cjk_font() -> bytearray:
        """Load the GB2312 94x94 16x16 blob (32B/glyph); blank if unavailable."""
        mem = bytearray(94 * 94 * 32)
        try:
            from pathlib import Path
            p = (Path(__file__).resolve().parents[2]
                 / "Tang-nano-20k(FPGA gpu)" / "assets" / "cjk"
                 / "hzk16_gb2312.bin")
            data = p.read_bytes()
            n = min(len(mem), len(data))
            mem[:n] = data[:n]
        except OSError:
            pass
        return mem

    def reset(self) -> None:
        self.psg = PSG()
        if self.media.host16:
            self.pages, self.other_pages = self.other_pages, self.pages
        self.mount_sd(self.sd_image)
        self.frame_ticks = 0
        self.cursor_col = 0
        self.cursor_row = 0
        self.fg = 0xFF
        self.bg = 0x00
        self.attr = 0x00
        self.current_cmd = CMD_NONE
        self.param_index = 0
        self.string_remaining = 0
        self.pending_col = 0
        self.error_flag = False
        self.vram = bytearray(TEXT_COLS * TEXT_ROWS * 4)
        self.mode_req = 0
        self.mode_active = 0
        self.page_req = 0
        self.page_fill = 0
        self.fifo_acc = []
        self.fifo_ring = []
        self.fifo_phase = 0
        self.fifo_error = False
        self.fifo_flush_ack = False
        self.parse_state = 0
        self.skip_left = 0
        self.retired = 0
        self.last_tag = 0
        self.response = bytearray(5)
        self.engine_queue = []
        self.engine_budget = 0
        self.engine_err = False
        self.staging = bytearray(STAGING_BYTES)
        self.voxels = bytearray(2048)
        self.origins = [(0, 0)] * 2
        self.curs_x = 0
        self.curs_y = 0
        self.curs_enable = False
        self.curs_ptr = 0
        self.curs_img = bytearray(1024)


__all__ = ["GPU"]


