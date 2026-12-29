"""Test the emulator GPU CJK path: FONT_LOAD + CJK_CHAR (+ CJK_TEXT).

Drives the device models directly (no OS): push the exact 46h byte stream,
service the engine, and check the 16x16 glyph renders bit-exactly into the
hidden page.  Uses the directly-loaded GB2312 blob (no TF/FAT32 needed).
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from emulator.devices.gpu import GPU, FB_W, OP_CJK, OP_FONT, OP_CJKT  # noqa


def push_word(g, w):
    for b in w:
        g.write(0x06, b)


def service(g, n=4000):
    for _ in range(n):
        g.read(0x07)


def font_load_bytes(dst, glyph):
    b = [OP_FONT, 8, dst & 0xFF, (dst >> 8) & 0xFF, (dst >> 16) & 0xFF]
    for w in range(8):
        b += [glyph[4 * w], glyph[4 * w + 1], glyph[4 * w + 2], glyph[4 * w + 3], 0]
    return b


def cjk_char_bytes(x, y, idx, color):
    return [OP_CJK, 1, x & 0xFF, (x >> 8) & 0xFF, y & 0xFF,
            (y >> 8) & 0xFF, idx & 0xFF, (idx >> 8) & 0xFF, color, 0]


def cjk_text_bytes(x, y, color, idxs):
    n = len(idxs)
    b = [OP_CJKT, n, x & 0xFF, (x >> 8) & 0xFF, y & 0xFF,
         (y >> 8) & 0xFF, color, n, idxs[0] & 0xFF, (idxs[0] >> 8) & 0xFF]
    rest = idxs[1:]
    for i in range(0, len(rest), 2):
        pair = rest[i:i + 2]
        row = [pair[0] & 0xFF, (pair[0] >> 8) & 0xFF]
        if len(pair) > 1:
            row += [pair[1] & 0xFF, (pair[1] >> 8) & 0xFF]
        else:
            row += [0, 0]
        row += [0]
        b += row
    return b


def pixels(g):
    return g.pages[1 - g.page_fill]


def check_glyph(g, x0, y0, glyph, color, tag):
    errs = 0
    nset = 0
    for r in range(16):
        row = (glyph[2 * r] << 8) | glyph[2 * r + 1]
        for c in range(16):
            v = pixels(g)[(y0 + r) * FB_W + x0 + c]
            want = color if (row & (1 << (15 - c))) else 0x00
            if want:
                nset += 1
            if v != want:
                if errs < 8:
                    print(f"  {tag} mismatch ({c},{r}): {v:02x}!={want:02x}")
                errs += 1
    print(f"  {tag}: {nset} set px, {errs} mismatches")
    return errs


def main():
    g = GPU()
    zhong = bytes(g.cjk_mem[5029 * 32: 5029 * 32 + 32])   # ??from blob
    assert any(zhong), "GB2312 blob not loaded (assets/cjk/hzk16_gb2312.bin)"

    # 1) FONT_LOAD ??-> grid idx 1234
    for b in font_load_bytes(1234 * 32, zhong):
        g.write(0x06, b)
    service(g)
    assert bytes(g.cjk_mem[1234 * 32:1234 * 32 + 32]) == zhong, "FONT_LOAD write wrong"

    # 2) CJK_CHAR idx1234 at (16,16)
    for b in cjk_char_bytes(16, 16, 1234, 0xFF):
        g.write(0x06, b)
    service(g)
    e1 = check_glyph(g, 16, 16, zhong, 0xFF, "CJK_CHAR@(16,16)")

    # 3) CJK_TEXT [1234,1234] at (64,64)
    for b in cjk_text_bytes(64, 64, 0xFC, [1234, 1234]):
        g.write(0x06, b)
    service(g)
    e2 = check_glyph(g, 64, 64, zhong, 0xFC, "CJK_TEXT[0]@(64,64)")
    e3 = check_glyph(g, 80, 64, zhong, 0xFC, "CJK_TEXT[1]@(80,64)")

    errs = e1 + e2 + e3
    # untouched background
    if pixels(g)[16 * FB_W + 0] != 0x00:
        print("  unexpected bg write"); errs += 1
    assert not g.fifo_error, "FIFO error"
    assert not g.engine_err, "engine_err"
    assert errs == 0, f"{errs} pixel errors"
    print("PASS: emulator GPU CJK (FONT_LOAD + CJK_CHAR + CJK_TEXT) bit-exact")
    print("test_cjk: ALL PASS")


if __name__ == "__main__":
    main()

