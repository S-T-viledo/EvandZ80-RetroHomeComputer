"""Build PLAYER. Precompute static RGB332 drawing commands off the Z80."""
import math
import os
from pathlib import Path
import sys
import tempfile

import build_host


def platter():
    commands = []

    def emit(op, *args):
        # The FIFO gate reads 13 parameter bytes for two-word commands.
        commands.append([op, *args, 0, 0])

    def disc(x, y, radius, color):
        for b in range(0, radius, 2):
            a = 4 * round(math.sqrt(radius**2 - (b+1)**2) / 4)
            if a:
                for yy in (y+b, y-b-2):
                    emit(4, x-a, yy, 2*a, 2, color)

    disc(324, 238, 144, 0)
    disc(320, 232, 144, 146)
    disc(320, 232, 140, 0)
    for r in range(60, 140, 8):
        points = [(320 + round(r * math.cos(i*math.pi/24)),
                   232 + round(r * math.sin(i*math.pi/24))) for i in range(49)]
        for i in range(48):
            shade = {4: 73, 5: 109, 6: 146, 7: 109, 8: 73}.get(i % 24, 37)
            emit(5, *points[i], *points[i+1], shade)
    disc(320, 232, 52, 248)
    disc(320, 232, 48, 232)
    disc(320, 232, 12, 219)
    emit(4, 316, 228, 8, 8, 0)
    disc(500, 128, 20, 146)
    disc(500, 128, 12, 1)
    for i in range(6):
        emit(5, 500+i, 128, 476+i, 264, 219)
        emit(5, 476+i, 264, 424+i, 300, 219)
    emit(4, 412, 294, 24, 16, 248)
    emit(4, 416, 306, 12, 8, 219)
    return ",\n".join(",".join(map(str, row)) for row in commands)


if __name__ == "__main__":
    sw = build_host.SW
    with tempfile.TemporaryDirectory(dir=sw) as work:
        os.environ.update(TEMP=work, TMP=work, TMPDIR=work)
        source = (sw / "src/app/player/PLAYER.C").read_text(encoding="ascii")
        app = Path(work) / "PLAYER.C"
        app.write_text(source.replace("/* PLATTER */", platter()), encoding="ascii")
        binary = Path(work) / "PLAYER.ZE"
        sys.argv[1:] = [str(app), str(binary)]
        build_host.main({"HOSTGLUE", "HOSTGPU", "GPU", "STRING"})
        data = binary.read_bytes()
        if len(data)-16 + int.from_bytes(data[10:12], "little") > 0xb400:
            raise SystemExit("PLAYER exceeds the application memory limit")
        (sw / "bin/PLAYER.ZE").write_bytes(data)
