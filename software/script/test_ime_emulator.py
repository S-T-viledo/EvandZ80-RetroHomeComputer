"""Boot the OS in the emulator, RUN /BIN/IME.ZE, type pinyin, verify output.

Injects keys through SIO (kernel treats SIO as peer keyboard input).  The app
prints each committed character as "C:" + GB2312 hex.  Asserts the reference
expectations (same as software/script/pinyin_ime_ref.py).
"""
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend

ROM = REPO / "z80-os/rom/bin/z80_os_boot_rom_v2.bin"
CF = REPO / "software/cf_image.img"


def gb_hex(s):
    return s.encode("gb2312").hex().upper()


# keys typed AFTER the app starts (letters/space/backspace/esc)
SEQ = "nihao zhongwen shi2 nih" + "\b \x1b"

EXPECT = [
    gb_hex("你") + gb_hex("好"),      # nihao<space> -> 你好
    gb_hex("中") + gb_hex("文"),      # zhongwen<space> -> 中文
    gb_hex("时"),                     # shi2 -> 时
    gb_hex("你"),                     # nih<bs><space> -> 你
]


def main():
    rom = ROM.read_bytes()
    cf = CF.read_bytes()
    m = Machine(rom=rom, cf_image=cf)
    b = ScriptedBackend()
    m.set_serial_backend(b)

    m.run_ticks(14_000_000)                 # boot to Shell prompt
    b.push_line("RUN /BIN/IME.ZE")
    m.run_ticks(90_000_000)                 # load (big IME table) + idle at getchar
    for ch in SEQ.encode("ascii"):          # feed keys paced to avoid buffer loss
        b.push(bytes([ch])); m.run_ticks(800_000)
    m.run_ticks(40_000_000)                 # process remaining + ESC exit
    text = b.text()
    m.close()

    lines = [ln for ln in text.replace("\r", "\n").split("\n")]
    import re
    cout = re.findall(r"C:([0-9A-Fa-f]+)", text)   # hex GB stream after each C:
    print("--- C: committed GB codes ---")
    for hx in cout:
        try:
            print(f"  C:{hx}  -> {bytes.fromhex(hx).decode('gb2312')}")
        except Exception:
            print(f"  C:{hx}  -> (decode?)")
    print("--- BYE present:", "BYE" in text)

    ok = True
    stream = "".join(h.upper() for h in cout)
    for want in EXPECT:
        if want not in stream:
            print(f"MISSING committed GB {want} (解码 {bytes.fromhex(want).decode('gb2312')})")
            ok = False
    if "BYE" not in text:
        print("app did not exit (no BYE)")
        ok = False
    print("\nRESULT:", "PASS" if ok else "FAIL")
    print("test_ime_emulator:", "ALL PASS" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
