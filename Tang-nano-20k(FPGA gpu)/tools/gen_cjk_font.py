#!/usr/bin/env python3
"""Generate the GPU CJK (GB2312) 16x16 bitmap font blob.

======================================================================
Output format (documented; deliberately HZK16-compatible)
======================================================================
The whole GB2312 94x94 grid is emitted, indexed by:
    index = (qu - 1) * 94 + (wei - 1)          qu, wei in 1..94
    byte_offset = index * 32
so the blob is exactly 8836 * 32 = 282,752 bytes.  A glyph is 32 bytes:
16 rows top-to-bottom, each row 2 bytes BIG-ENDIAN, bit15 = leftmost pixel.
Undefined grid cells are all-zero (blank).  This is a superset of the
classic DOS HZK16 file (which only fills qu 16..87), so a standard HZK16
image can be dropped in unchanged, and the Z80 maps a GB2312 2-byte code
{A1+qu-1, A1+wei-1} to an offset with plain arithmetic (no lookup table).

======================================================================
Glyph sources
======================================================================
--unifont PATH : GNU Unifont .hex (crisp hand-designed 16x16, OFL-1.1 with
                 font-embedding exception).  PREFERRED for the shipped font.
--ttf PATH     : any TrueType/OpenType font, rasterised to 16x16.  Used as an
                 offline fallback (e.g. NotoSansSC-VF.ttf, also OFL).  A
                 vector font hinted for print is not as crisp as Unifont at
                 16px, so prefer --unifont when available.

======================================================================
Outputs (into --out, default assets/cjk)
======================================================================
  hzk16_gb2312.bin         full 282,752-byte grid blob (flash master copy)
  hzk16_gb2312.subset.bin  first --subset N hanzi, same grid layout but
                           truncated at the last needed index (sim/BSRAM use)
  font_preview.png         contact sheet for eyeball verification
  font_stats.json          counts, source, crc32, sha256

Usage:
    python tools/gen_cjk_font.py --unifont tmp/unifont/unifont-16.0.01.hex
    python tools/gen_cjk_font.py --ttf C:/Windows/Fonts/NotoSansSC-VF.ttf
    python tools/gen_cjk_font.py --ttf simhei.ttf --size 16 --threshold 110
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import zlib
from pathlib import Path

GRID = 94                      # 94 zones x 94 positions
GLYPH_BYTES = 32               # 16 rows x 2 bytes
TOTAL = GRID * GRID * GLYPH_BYTES   # 282,752


# --------------------------------------------------------------------------
# GB2312 <-> grid index
# --------------------------------------------------------------------------
def build_gb2312_map() -> dict[int, str]:
    """Map grid index -> the single Unicode char GB2312 assigns there."""
    table: dict[int, str] = {}
    for qu in range(1, GRID + 1):
        hi = 0xA0 + qu
        for wei in range(1, GRID + 1):
            lo = 0xA0 + wei
            try:
                s = bytes((hi, lo)).decode("gb2312")
            except UnicodeDecodeError:
                continue
            if len(s) == 1:
                table[(qu - 1) * GRID + (wei - 1)] = s
    return table


def is_hanzi(ch: str) -> bool:
    return "\u3400" <= ch <= "\u4dbf" or "\u4e00" <= ch <= "\u9fff"


# --------------------------------------------------------------------------
# Source: GNU Unifont .hex
# --------------------------------------------------------------------------
def parse_unifont(path: Path) -> dict[int, bytes]:
    """Return {codepoint: 32-byte 16x16 big-endian, bit15=leftmost} glyph map.

    Unifont .hex line:  CODEPOINT:HEXDATA
      - 16x16 glyph: 64 hex digits = 32 bytes = 16 rows x 2 bytes (already the
        exact layout we store, big-endian, MSB left) -> use verbatim.
      - 8x16 glyph (32 hex digits = 16 bytes): left half of a 16-wide cell; we
        widen it into the high byte of each 16-bit row (left-aligned).
    """
    glyphs: dict[int, bytes] = {}
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        raw = raw.strip()
        if not raw or raw.startswith("#") or ":" not in raw:
            continue
        cps, hexdata = raw.split(":", 1)
        cps = cps.strip()
        hexdata = hexdata.strip()
        try:
            cp = int(cps, 16)
            data = bytes.fromhex(hexdata)
        except ValueError:
            continue
        if len(data) == GLYPH_BYTES:
            glyphs[cp] = data
        elif len(data) == 16:            # 8-wide: widen into high byte
            out = bytearray(GLYPH_BYTES)
            for r in range(16):
                out[2 * r] = data[r]
            glyphs[cp] = bytes(out)
    return glyphs


# --------------------------------------------------------------------------
# Source: rasterise a TTF/OTF
# --------------------------------------------------------------------------
def raster_ttf(ttf_path: Path, size: int, threshold: int):
    from PIL import Image, ImageDraw, ImageFont

    font = ImageFont.truetype(str(ttf_path), size)

    def render(ch: str) -> bytes:
        pad = size
        big = Image.new("L", (size * 2 + pad, size * 2 + pad), 0)
        ImageDraw.Draw(big).text(
            (big.width // 2, big.height // 2), ch, font=font,
            fill=255, anchor="mm")
        bbox = big.getbbox()
        if not bbox:
            return bytes(GLYPH_BYTES)
        ink = big.crop(bbox)

        if is_hanzi(ch):
            # Hanzi are full-em: fit ink to the 16x16 cell, keep aspect.
            scale = min(16.0 / ink.width, 16.0 / ink.height)
            nw = max(1, min(16, round(ink.width * scale)))
            nh = max(1, min(16, round(ink.height * scale)))
            ink = ink.resize((nw, nh), Image.LANCZOS)
            cell = Image.new("L", (16, 16), 0)
            cell.paste(ink, ((16 - nw) // 2, (16 - nh) // 2))
        else:
            # Punctuation/latin: place at natural em size, do not blow up.
            cell = Image.new("L", (16, 16), 0)
            bx = (16 - ink.width) // 2
            by = (16 - ink.height) // 2
            cell.paste(ink, (bx, by))

        px = cell.load()
        out = bytearray(GLYPH_BYTES)
        for y in range(16):
            hi = lo = 0
            for x in range(16):
                if px[x, y] >= threshold:
                    if x < 8:
                        hi |= 1 << (7 - x)
                    else:
                        lo |= 1 << (15 - x)
            out[2 * y] = hi
            out[2 * y + 1] = lo
        return bytes(out)

    return render


# --------------------------------------------------------------------------
# Assemble the grid blob
# --------------------------------------------------------------------------
def assemble(gbmap: dict[int, str], get_glyph, verbose=True) -> tuple[bytearray, dict]:
    blob = bytearray(TOTAL)
    hanzi_idx: list[int] = []
    missing = 0
    for idx, ch in gbmap.items():
        data = get_glyph(ch)
        if data is None:
            missing += 1
            data = bytes(GLYPH_BYTES)
        blob[idx * GLYPH_BYTES:(idx + 1) * GLYPH_BYTES] = data
        if is_hanzi(ch):
            hanzi_idx.append(idx)
    hanzi_idx.sort()
    stats = {
        "defined_cells": len(gbmap),
        "hanzi": len(hanzi_idx),
        "missing_glyphs": missing,
        "blob_bytes": TOTAL,
    }
    return blob, stats, hanzi_idx


def write_preview(blob: bytes, gbmap: dict[int, str], hanzi_idx: list[int],
                  out: Path):
    from PIL import Image, ImageDraw

    scale = 4
    cell = 16 * scale
    gap = 6
    cols = 16
    # Sample: a readable phrase if present, else first hanzi; plus a spread.
    phrase = "中文图形显示测试你好世界欢迎使用八位计算机图形处理器"
    sample = [ch for ch in phrase if is_hanzi(ch)]
    # add evenly spaced hanzi across the table for coverage
    for k in range(0, len(hanzi_idx), max(1, len(hanzi_idx) // 96)):
        sample.append(gbmap[hanzi_idx[k]])
    seen = set()
    sample = [c for c in sample if not (c in seen or seen.add(c))]

    per_row = cols
    rows = (len(sample) + per_row - 1) // per_row
    img = Image.new("RGB", (per_row * (cell + gap), rows * (cell + gap)), "black")
    d = ImageDraw.Draw(img)

    def idx_of(ch):
        for i, c in gbmap.items():
            if c == ch:
                return i
        return None

    for n, ch in enumerate(sample):
        i = idx_of(ch)
        if i is None:
            continue
        g = blob[i * GLYPH_BYTES:(i + 1) * GLYPH_BYTES]
        ox = (n % per_row) * (cell + gap)
        oy = (n // per_row) * (cell + gap)
        for r in range(16):
            row = (g[2 * r] << 8) | g[2 * r + 1]
            for x in range(16):
                if row & (1 << (15 - x)):
                    d.rectangle((ox + x * scale, oy + r * scale,
                                 ox + x * scale + scale - 1,
                                 oy + r * scale + scale - 1), fill="white")
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out)


# --------------------------------------------------------------------------
# main
# --------------------------------------------------------------------------
def main() -> int:
    here = Path(__file__).resolve().parent
    default_out = here.parent / "assets" / "cjk"
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    src = ap.add_mutually_exclusive_group()
    src.add_argument("--unifont", type=Path, help="GNU Unifont .hex file")
    src.add_argument("--ttf", type=Path, help="TTF/OTF/TTC font to rasterise")
    ap.add_argument("--size", type=int, default=16, help="ttf pixel size (16)")
    ap.add_argument("--threshold", type=int, default=110,
                    help="ttf binarisation threshold 0..255 (110)")
    ap.add_argument("--out", type=Path, default=default_out)
    ap.add_argument("--subset", type=int, default=64,
                    help="emit first N hanzi as a truncated grid blob (64)")
    args = ap.parse_args()

    if not args.unifont and not args.ttf:
        # auto-detect a Unifont .hex next to tmp/
        for cand in (here.parent / "tmp" / "unifont").glob("*.hex"):
            args.unifont = cand
            print(f"auto-detected unifont: {cand}")
            break
    if not args.unifont and not args.ttf:
        default_ttf = Path(r"C:\Windows\Fonts\NotoSansSC-VF.ttf")
        if default_ttf.exists():
            args.ttf = default_ttf
            print(f"no source given; using fallback {default_ttf}")

    gbmap = build_gb2312_map()
    print(f"GB2312 defined cells: {len(gbmap)}")

    if args.unifont:
        print(f"source: Unifont {args.unifont}")
        umap = parse_unifont(args.unifont)
        print(f"unifont glyphs parsed: {len(umap)}")

        def get(ch):
            return umap.get(ord(ch))
        source_desc = f"unifont:{args.unifont.name}"
    else:
        if not args.ttf or not Path(args.ttf).exists():
            print("ERROR: no usable font source", file=sys.stderr)
            return 2
        print(f"source: TTF {args.ttf} size={args.size} threshold={args.threshold}")
        render = raster_ttf(Path(args.ttf), args.size, args.threshold)

        def get(ch):
            return render(ch)
        source_desc = f"ttf:{Path(args.ttf).name}@{args.size}"

    blob, stats, hanzi_idx = assemble(gbmap, get)
    assert stats["hanzi"] == 6763, f"expected 6763 hanzi, got {stats['hanzi']}"

    args.out.mkdir(parents=True, exist_ok=True)
    full = args.out / "hzk16_gb2312.bin"
    full.write_bytes(blob)

    # truncated grid subset for sim / small memories
    n = max(0, min(args.subset, len(hanzi_idx)))
    trunc_idx = (hanzi_idx[n - 1] + 1) if n else 0
    sub = blob[:trunc_idx * GLYPH_BYTES]
    (args.out / "hzk16_gb2312.subset.bin").write_bytes(sub)

    write_preview(blob, gbmap, hanzi_idx, args.out / "font_preview.png")

    stats.update({
        "source": source_desc,
        "grid": f"{GRID}x{GRID}",
        "glyph_bytes": GLYPH_BYTES,
        "row_endian": "big, bit15=leftmost",
        "subset_hanzi": n,
        "subset_bytes": len(sub),
        "crc32": f"{zlib.crc32(blob) & 0xFFFFFFFF:08x}",
        "sha256": hashlib.sha256(blob).hexdigest(),
    })
    (args.out / "font_stats.json").write_text(
        json.dumps(stats, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print("----")
    for k, v in stats.items():
        print(f"{k:16}: {v}")
    print(f"\nwrote:\n  {full}\n  {args.out/'hzk16_gb2312.subset.bin'}"
          f"\n  {args.out/'font_preview.png'}\n  {args.out/'font_stats.json'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
