"""Emulator test for EDITCJK.ZE: graphical editor + full Pinyin IME.

Verifies:
  * Chinese: typing "nihao zhongwen " (paced) commits 你好中文 (C4E3BAC3D6D0CEC4)
    into the document dump, and '你' is actually rendered at (8,16).
  * English toggle: after TAB (mode -> EN), typing "hao " must insert ASCII and
    commit NO extra CJK -- so the dump stays exactly 你好中文 (no second 好/BAC3).
    This proves 中英切换 works.
  * Candidate paging: after typing "shi" then '.', selecting "1" picks a
    candidate from page 1 (not the page-0 first candidate).

Keys are fed one at a time with ticks in between because the full IME makes the
app slower per key; a single burst would overflow the OS keyboard buffer.
"""
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

sys.path.insert(0, str(REPO / "software" / "script"))
from pinyin_ime_ref import TABLE  # noqa: E402

ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"
BLOB = REPO / "Tang-nano-20k(FPGA gpu)/assets/cjk/hzk16_gb2312.bin"
FB_W = 640
KEY_TICKS = 3_000_000


def gb_index(ch):
    b = ch.encode("gb2312")
    return (b[0] - 0xA1) * 94 + (b[1] - 0xA1)


def check_glyph(page, x0, y0, ch, color, blob):
    idx = gb_index(ch)
    g = blob[idx * 32: idx * 32 + 32]
    nset = 0
    bad = 0
    for r in range(16):
        row = (g[2 * r] << 8) | g[2 * r + 1]
        for c in range(16):
            if row & (1 << (15 - c)):
                nset += 1
                if page[(y0 + r) * FB_W + x0 + c] != color:
                    bad += 1
    return nset, bad


def feed(b, m, keys):
    for ch in keys:
        b.push(bytes([ch]))
        m.run_ticks(KEY_TICKS)


def main():
    rom = ROM.read_bytes(); cf = CF.read_bytes(); blob = BLOB.read_bytes()
    m = Machine(rom=rom, cf_image=cf)
    b = ScriptedBackend(); m.set_serial_backend(b)
    m.run_ticks(14_000_000)
    b.push_line("RUN /BIN/EDITCJK.ZE")
    m.run_ticks(80_000_000)

    # 1) Chinese: 你好中文
    feed(b, m, b"nihao zhongwen ")
    # 2) Shift(0x1A) -> English, type "hao " -> must add ASCII only (no CJK)
    feed(b, m, b"\x1a")
    feed(b, m, b"hao ")
    # 3) F2(0x1E) -> Chinese; candidate paging: "shi" then RIGHT arrow then '1'
    feed(b, m, b"\x1e")
    feed(b, m, b"shi")
    feed(b, m, b"\x131")
    # 4) Chinese punctuation (still Chinese mode): . , ? !  ->  。 ， ？ ！
    feed(b, m, b".,?!")
    b.push(b"\x1b")
    m.run_ticks(40_000_000)

    text = b.text()
    pages = [bytes(p) for p in m.gpu.pages]
    m.close()

    import re
    bm = re.findall(r"B:([0-9A-Fa-f]+)", text)
    stream = "".join(bm).upper()
    print("B: dump =", stream)

    ok = True
    want_cn = ("你".encode("gb2312") + "好".encode("gb2312")
               + "中".encode("gb2312") + "文".encode("gb2312")).hex().upper()
    if want_cn not in stream:
        print(f"MISSING {want_cn} (你好中文)"); ok = False
    # 中英切换: exactly one 好 (BAC3) -> the EN-mode "hao " added no CJK
    if stream.count("BAC3") != 1:
        print(f"EN-toggle FAILED: BAC3(好) appears {stream.count('BAC3')}x (want 1)"); ok = False
    else:
        print("EN toggle OK: 'hao ' in English mode added no CJK")
    # candidate paging: page-1 candidate #1 of "shi" = TABLE['shi'][9]
    pg_char = TABLE["shi"][9]
    pg_hex = pg_char.encode("gb2312").hex().upper()
    if pg_hex in stream and pg_hex != "BAC3":
        print(f"PAGING OK: right-arrow+'1' selected page-1 candidate {ascii(pg_char)} ({pg_hex})")
    else:
        print(f"PAGING FAILED: expected {pg_hex} ({ascii(pg_char)}) not in dump"); ok = False
    # Chinese punctuation: 。 ， ？ ！ present
    punct_want = ["A1A3", "A3AC", "A3BF", "A3A1"]
    got_p = [h for h in punct_want if h in stream]
    if len(got_p) == len(punct_want):
        print(f"PUNCT OK: Chinese punctuation 。，？！ present ({got_p})")
    else:
        print(f"PUNCT FAILED: missing {[h for h in punct_want if h not in stream]}"); ok = False
    print(f"total CJK chars = {len(stream)//4}")

    # framebuffer: 你 at (8,16)
    rendered = any((lambda pg: (lambda r: r[0] > 30 and r[1] == 0)(
        check_glyph(pg, 8, 16, "你", 255, blob)))(pg) for pg in pages)
    for name, pg in (("A", pages[0]), ("B", pages[1])):
        nset, bad = check_glyph(pg, 8, 16, "你", 255, blob)
        print(f"page {name}: 你 glyph set={nset} mismatches={bad}")
    if not rendered:
        print("framebuffer did not render 你 at (8,16)"); ok = False

    print("\nRESULT:", "PASS" if ok else "FAIL")
    print("test_editcjk_emulator:", "ALL PASS" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
