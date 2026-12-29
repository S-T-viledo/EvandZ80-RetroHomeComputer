"""Read back the CP/M library and exercise its actual boot image."""
from pathlib import Path
import csv
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parent))
from emulator.core.machine import Machine
from emulator.backends.serial_backend import ScriptedBackend


def verify(image):
    sources = {p.relative_to(ROOT).as_posix() for folder in ("software", "samarux")
               for p in (ROOT/folder).rglob("*") if p.is_file()
               and not {".git", "_originals"}.intersection(s.lower() for s in p.parts)}
    files = {}
    for drive in range(12):
        base = (drive+1)*8388608 + 16384
        used = {0, 1}
        for i in range(512):
            pos = base + i*32
            ent = image[pos:pos+32]
            if ent[0] == 229:
                continue
            name = (ent[1:9].decode().strip()+"."+ent[9:12].decode().strip()).rstrip(".")
            key = (chr(65+drive), str(ent[0]), name)
            data = files.setdefault(key, bytearray())
            ex = ent[14]*32 + ent[12]
            assert len(data) == (ex//4)*65536, key
            records = (ex%4)*128 + ent[15]
            for j in range(16, 32, 2):
                block = int.from_bytes(ent[j:j+2], "little")
                if not block:
                    continue
                assert block not in used and block < 1022 and records > 0, key
                used.add(block)
                loc = base + block*8192
                data.extend(image[loc:loc+min(64, records)*128])
                records -= min(64, records)
            assert not records, key
    count = len(sources)
    with (ROOT/"build/library.csv").open(encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            path = row["Source"]
            sources.remove(path)
            original = (ROOT/path).read_bytes()
            data = files.pop((row["Drive"], row["User"], row["Name"]))
            assert data[:len(original)] == original and len(data)-len(original) < 128, path
    assert not sources and len(files) == 13
    print("Verified", count, "source files")


def main():
    image = (ROOT/"build/library.img").read_bytes()
    verify(image)
    m = Machine(rom=(ROOT.parent/"rom/bin/bootrom.bin").read_bytes(), cf_image=image)
    s = ScriptedBackend()
    m.set_serial_backend(s)

    def run(cmd, end, expected=""):
        before = len(s.text())
        if cmd:
            s.push(cmd.encode()+b"\r")
        for _ in range(120):
            m.run_ticks(500000)
            out = s.text()[before:]
            if out.endswith(end) and expected in out:
                return
        raise AssertionError((cmd, out[-300:]))

    try:
        run("", "A>")
        run("SX", "login: ", "SamaruX")
        run("evan", "$ ", "welcome")
        run("ls", "$ ", "robots")
        run("exit", "A>")
        for drive in "ABCDEFGHIJKL":
            run(drive+":", drive+">")
            run("TYPE INDEX.TXT", drive+">", "USER n")
        run("A:", "A>")
        run("USER 2", "A>")
        run("DIR", "A>", "PIP")
        run("USER 0", "A>")
        run("D:", "D>")
        run("MBASIC", "Ok\r\n", "BASIC-80")
        run("PRINT 6*7", "Ok\r\n", "42")
        run("SYSTEM", "D>")
        print("PASS SamaruX, A-L, USER, MBASIC")
    finally:
        m.close()


if __name__ == "__main__":
    main()
