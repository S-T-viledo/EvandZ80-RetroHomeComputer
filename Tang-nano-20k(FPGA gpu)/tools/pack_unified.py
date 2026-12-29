"""Encode FAT32 root files for z80_gpu_unified_top with the bundled ffmpeg."""
import argparse
from pathlib import Path
import subprocess
import tempfile

FFMPEG = Path(__file__).resolve().parent / "ffmpeg" / "ffmpeg.exe"


def rgb332_from_rgb(raw: bytes) -> bytes:
    """raw 是 w*h*3 的 RGB24，返回 w*h 的 RGB332。"""
    out = bytearray(len(raw) // 3)
    j = 0
    for i in range(0, len(raw), 3):
        r, g, b = raw[i], raw[i + 1], raw[i + 2]
        out[j] = ((r >> 5) << 5) | ((g >> 5) << 2) | (b >> 6)
        j += 1
    return bytes(out)


def rgb565_from_rgb(raw: bytes) -> bytes:
    """RGB24 to little-endian R5 G6 B5, without dithering."""
    out = bytearray(2 * (len(raw) // 3))
    for j, i in enumerate(range(0, len(raw), 3)):
        r, g, b = raw[i:i+3]
        out[2*j] = ((g & 28) << 3) | (b >> 3)
        out[2*j+1] = (r & 248) | (g >> 5)
    return bytes(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=["picture", "picture565", "movie", "audio"])
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seconds", type=float)
    parser.add_argument("--silent", action="store_true", help="movie without audio track")
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        parser.error("choose a separate output file")
    if args.silent and args.kind != "movie":
        parser.error("--silent is for movies only")
    base = [str(FFMPEG), "-nostdin", "-v", "error", "-i", str(args.source)]
    if args.seconds is not None:
        base.extend(["-t", str(args.seconds)])
    picture = args.kind in ("picture", "picture565")
    encode = rgb565_from_rgb if args.kind == "picture565" else rgb332_from_rgb
    with tempfile.TemporaryDirectory() as folder:
        sound = Path(folder) / "audio.raw"
        if picture or args.silent:
            sound.touch()
        else:
            subprocess.run(base + ["-vn", "-ac", "1", "-ar", "48000",
                                   "-f", "s16le", str(sound)], check=True)
        with sound.open("rb") as audio, args.output.open("wb") as out:
            if args.kind == "audio":
                while block := audio.read(4096):
                    out.write(block.ljust(4096, b"\0"))
            else:
                width, height = (640, 480) if picture else (320, 240)
                filters = ("" if picture else "fps=15,") + (
                    f"scale={width}:{height}:force_original_aspect_ratio=decrease,"
                    f"pad={width}:{height}:(ow-iw)/2:(oh-ih)/2")
                cmd = base + ["-an", "-vf", filters, "-pix_fmt", "rgb24"]
                if picture:
                    cmd += ["-frames:v", "1"]
                with subprocess.Popen(cmd + ["-f", "rawvideo", "-"], stdout=subprocess.PIPE) as video:
                    length = width * height * 3
                    while frame := video.stdout.read(length):
                        if len(frame) != length:
                            raise ValueError("short video frame")
                        out.write(encode(frame))
                        if not picture:
                            out.write(audio.read(6400).ljust(6400, b"\0"))
                            # Align to 163 sectors without playing padding.
                            out.write(bytes(256))
                    if video.wait():
                        raise RuntimeError("ffmpeg video conversion failed")
            if not 0 < out.tell() < 2**32:
                raise ValueError("empty or too large for FAT32")
            print(args.output, out.tell(), "bytes")


if __name__ == "__main__":
    main()
