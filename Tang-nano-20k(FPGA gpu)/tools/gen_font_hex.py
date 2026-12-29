#!/usr/bin/env python3
"""Regenerate the GPU font ROM hex files from the Terminus BDF sources.

The shipped font8x16_terminus_*.hex files cover printable ASCII 0x20-0x7E
(96 glyphs x 16 rows = 1536 lines). This script extends both banks (normal
and bold) with the CP437 box-drawing block 0xB0-0xDF -- single/double lines,
junctions, shades and half blocks -- taken from the same Terminus BDF glyphs
(U+2500-U+256C, U+2580-U+2593), so the new glyphs match the existing font
style exactly.

Safety rails:
  1. The regenerated ASCII range must byte-match the previously shipped hex
     files (proves the BDF parser and row order before anything is
     overwritten). Both the original 1536-line hex and an already
     regenerated 2304-line one are accepted, so the script is idempotent.
  2. Every CP437 codepoint must exist in both BDF files with BBX 8 16.
  3. The sudoku-critical glyphs are structurally asserted (line rows/cols,
     junction connectivity, corner geometry).
  4. A preview PNG (both banks, ASCII range + box block) is written next to
     the hex files for eyeball verification.

Outputs:
  - font8x16_terminus_normal.hex / font8x16_terminus_bold.hex
    (2304 lines per bank; kept as reference data and for diffing)
  - font_rom_8x16.v with BOTH banks inlined as initial-block assignments,
    so the Gowin project needs exactly one .v and no external hex files
  - font_preview.png

ROM layout: 144 glyphs x 16 rows = 2304 entries per bank.
  index 0-95   : ASCII 0x20-0x7E
  index 96-143 : CP437 0xB0-0xDF  (index = 0x60 + code & 0x1F)
"""
import sys
from pathlib import Path

RTL = Path(__file__).resolve().parents[1] / "rtl"
BDF_DIR = RTL.parent.parent / "tmp" / "terminus"

BANKS = {
    "normal": ("ter-u16n.bdf", RTL / "font8x16_terminus_normal.hex"),
    "bold": ("ter-u16b.bdf", RTL / "font8x16_terminus_bold.hex"),
}

# CP437 0xB0-0xDF -> Unicode codepoint (standard IBM PC mapping).
CP437_BOX = {
    0xB0: 0x2591, 0xB1: 0x2592, 0xB2: 0x2593, 0xB3: 0x2502, 0xB4: 0x2524,
    0xB5: 0x2561, 0xB6: 0x2562, 0xB7: 0x2556, 0xB8: 0x2555, 0xB9: 0x2563,
    0xBA: 0x2551, 0xBB: 0x2557, 0xBC: 0x255D, 0xBD: 0x255C, 0xBE: 0x255B,
    0xBF: 0x2510, 0xC0: 0x2514, 0xC1: 0x2534, 0xC2: 0x252C, 0xC3: 0x251C,
    0xC4: 0x2500, 0xC5: 0x253C, 0xC6: 0x255E, 0xC7: 0x255F, 0xC8: 0x255A,
    0xC9: 0x2554, 0xCA: 0x2569, 0xCB: 0x2566, 0xCC: 0x2560, 0xCD: 0x2550,
    0xCE: 0x256C, 0xCF: 0x2567, 0xD0: 0x2568, 0xD1: 0x2564, 0xD2: 0x2565,
    0xD3: 0x2559, 0xD4: 0x2558, 0xD5: 0x2552, 0xD6: 0x2553, 0xD7: 0x256B,
    0xD8: 0x256A, 0xD9: 0x2518, 0xDA: 0x250C, 0xDB: 0x2588, 0xDC: 0x2584,
    0xDD: 0x258C, 0xDE: 0x2590, 0xDF: 0x2580,
}


def parse_bdf(path):
    """Return {unicode_codepoint: [16 row bytes, top to bottom]}."""
    glyphs = {}
    cp = None
    rows = None
    in_bitmap = False
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.startswith("ENCODING"):
            cp = int(line.split()[1])
        elif line.startswith("BBX"):
            parts = [int(p) for p in line.split()[1:]]
            if parts != [8, 16, 0, -4]:
                raise AssertionError(f"{path.name} cp {cp}: BBX {parts} != 8 16 0 -4")
        elif line == "BITMAP":
            in_bitmap = True
            rows = []
        elif line == "ENDCHAR":
            in_bitmap = False
            assert len(rows) == 16, f"{path.name} cp {cp}: {len(rows)} rows"
            glyphs[cp] = rows
            cp = None
            rows = None
        elif in_bitmap:
            assert len(line) == 2, f"{path.name} cp {cp}: row width {line!r}"
            rows.append(int(line, 16))
    return glyphs


def build_bank(bdf_glyphs):
    """Assemble the 144-glyph ROM image as a list of 16-row lists."""
    image = []
    for code in range(0x20, 0x80):                      # ASCII 0x20-0x7E
        image.append(bdf_glyphs.get(code, [0] * 16))    # 0x7F stays blank
    for code in range(0xB0, 0xE0):                      # CP437 box block
        u = CP437_BOX[code]
        assert u in bdf_glyphs, f"codepoint U+{u:04X} missing from BDF"
        image.append(bdf_glyphs[u])
    assert len(image) == 144
    return image


def write_hex(image, path):
    path.write_text("".join(f"{b:02x}\n" for rows in image for b in rows))


# ---- font_rom_8x16.v emitter ------------------------------------------------
# The glyph data is written INLINE into the Verilog source as initial-block
# assignments, so the Gowin project needs exactly one .v file and no external
# .hex files ($readmemh paths are fragile across Gowin's synth/place&route
# working directories anyway). Everything outside the two data blocks is
# byte-identical to the hand-written module this replaces.

FONT_V_HEADER = """\
`timescale 1ns / 1ps

// Native Terminus 8x16 character generator with normal and bold banks.
// Printable ASCII 0x20-0x7e is implemented; 0x7f is intentionally blank.
// 0xB0-0xDF map the CP437 box-drawing block (single/double lines, junctions,
// shades, half blocks) onto the Terminus U+2500-259F glyphs.
//
// GENERATED FILE -- both glyph banks are inlined below as initial-block
// assignments; this module does NOT read any external .hex file, so the
// Gowin project needs only this one source file. Regenerate with:
//     python tools/gen_font_hex.py
module font_rom_8x16 (
    input  wire       clk,
    input  wire       pixel_ce,
    input  wire [7:0] char_code,
    input  wire       bold,
    input  wire [3:0] glyph_y,
    output wire [7:0] font_row
);

    reg [7:0] font_normal [0:2303];
    reg [7:0] font_bold   [0:2303];
    wire printable;
    wire [7:0] font_index;
    wire [11:0] font_address;
    reg [7:0] normal_row;
    reg [7:0] bold_row;
    reg       bold_d;
    reg [7:0] selected_row;

    assign printable = ((char_code >= 8'h20) && (char_code <= 8'h7e)) ||
                       ((char_code >= 8'hb0) && (char_code <= 8'hdf));
    // ASCII keeps its 0x20-based index; the box block packs 0xB0-0xDF onto
    // indices 0x60-0x8F (char_code[6:0] is code-0x80, so code 0xB0 -> 0x30).
    assign font_index = char_code[7]
        ? (8'd96 + (char_code[6:0] - 7'h30))
        : {1'b0, char_code[6:0] - 7'h20};
    assign font_address = {font_index, 4'b0000} + {8'h00, glyph_y};

    // Glyph data inlined by gen_font_hex.py: index 0-95 = ASCII 0x20-0x7E,
    // 96-143 = CP437 0xB0-0xDF, 16 rows per glyph, MSB = leftmost pixel.
    initial begin
@@NORMAL@@
    end

    initial begin
@@BOLD@@
    end

    always @(posedge clk) begin
        if (pixel_ce) begin
            if (printable) begin
                normal_row <= font_normal[font_address];
                bold_row   <= font_bold[font_address];
            end else begin
                normal_row <= 8'h00;
                bold_row   <= 8'h00;
            end
            bold_d <= bold;
        end

        // The style mux is isolated from the following glyph-bit mux. There
        // are five system clocks per pixel, so this register adds timing
        // margin without changing the external pixel cadence.
        selected_row <= bold_d ? bold_row : normal_row;
    end

    assign font_row = selected_row;

endmodule
"""


def write_font_v(images, path):
    def bank(key, reg):
        flat = [b for rows in images[key] for b in rows]
        assert len(flat) == 2304, len(flat)
        return "\n".join(f"        {reg}[{i}] = 8'h{b:02x};"
                         for i, b in enumerate(flat))
    text = (FONT_V_HEADER
            .replace("@@NORMAL@@", bank("normal", "font_normal"))
            .replace("@@BOLD@@", bank("bold", "font_bold")))
    path.write_text(text)


# ---- structural assertions on the sudoku-critical glyphs -------------------
# Regression pins for the 20 box glyphs the sudoku board is built from, one
# exact 16-row bitmap per bank. Terminus geometry: 1px strokes in the normal
# bank (single vertical col 3, single horizontal row 7, doubles straddling at
# cols 2+4 / rows 6+8), 2px strokes in the bold bank. Stub stubs merge into
# crossings; a double vertical's gap channel stays clear on every row it
# spans (the 0xEF/0x6F-style rows).

def pin(rows16):
    assert len(rows16) == 32, rows16
    return {r: int(rows16[r * 2:r * 2 + 2], 16) for r in range(16)}


B3N, B3B = "10" * 16, "18" * 16
BAN, BAB = "28" * 16, "6c" * 16
SUDOKU_PINS = {
    "normal": {
        0xB3: pin(B3N), 0xC4: pin("00000000000000" + "ff" + "00" * 8),
        0xC5: pin("10" * 7 + "ff" + "10" * 8),
        0xBA: pin(BAN), 0xCD: pin("00" * 6 + "ff" + "00" + "ff" + "00" * 7),
        0xCE: pin("28" * 6 + "ef" + "00" + "ef" + "28" * 7),
        0xC9: pin("00" * 6 + "3f" + "20" + "2f" + "28" * 7),
        0xBB: pin("00" * 6 + "f8" + "08" + "e8" + "28" * 7),
        0xC8: pin("28" * 6 + "2f" + "20" + "3f" + "00" * 7),
        0xBC: pin("28" * 6 + "e8" + "08" + "f8" + "00" * 7),
        0xC7: pin("28" * 7 + "2f" + "28" * 8),
        0xB6: pin("28" * 7 + "e8" + "28" * 8),
        0xCC: pin("28" * 6 + "2f" + "20" + "2f" + "28" * 7),
        0xB9: pin("28" * 6 + "e8" + "08" + "e8" + "28" * 7),
        0xD1: pin("00" * 6 + "ff" + "00" + "ff" + "10" * 7),
        0xCB: pin("00" * 6 + "ff" + "00" + "ef" + "28" * 7),
        0xCF: pin("10" * 6 + "ff" + "00" + "ff" + "00" * 7),
        0xCA: pin("28" * 6 + "ef" + "00" + "ff" + "00" * 7),
        0xD8: pin("10" * 6 + "ff" + "10" + "ff" + "10" * 7),
        0xD7: pin("28" * 7 + "ff" + "28" * 8),
    },
    "bold": {
        0xB3: pin(B3B), 0xC4: pin("00" * 7 + "ffff" + "00" * 7),
        0xC5: pin("18" * 7 + "ffff" + "18" * 7),
        0xBA: pin(BAB), 0xCD: pin("00" * 5 + "ffff" + "00" + "ffff" + "00" * 6),
        0xCE: pin("6c" * 5 + "efef" + "00" + "efef" + "6c" * 6),
        0xC9: pin("00" * 5 + "7f7f" + "60" + "6f6f" + "6c" * 6),
        0xBB: pin("00" * 5 + "fcfc" + "0c" + "ecec" + "6c" * 6),
        0xC8: pin("6c" * 5 + "6f6f" + "60" + "7f7f" + "00" * 6),
        0xBC: pin("6c" * 5 + "ecec" + "0c" + "fcfc" + "00" * 6),
        0xC7: pin("6c" * 7 + "6f6f" + "6c" * 7),
        0xB6: pin("6c" * 7 + "ecec" + "6c" * 7),
        0xCC: pin("6c" * 5 + "6f6f" + "60" + "6f6f" + "6c" * 6),
        0xB9: pin("6c" * 5 + "ecec" + "0c" + "ecec" + "6c" * 6),
        0xD1: pin("00" * 5 + "ffff" + "00" + "ffff" + "18" * 6),
        0xCB: pin("00" * 5 + "ffff" + "00" + "efef" + "6c" * 6),
        0xCF: pin("18" * 5 + "ffff" + "00" + "ffff" + "00" * 6),
        0xCA: pin("6c" * 5 + "efef" + "00" + "ffff" + "00" * 6),
        0xD8: pin("18" * 5 + "ffff" + "18" + "ffff" + "18" * 6),
        0xD7: pin("6c" * 7 + "ffff" + "6c" * 7),
    },
}


def check_sudoku_glyphs(bank, image):
    for code, pattern in SUDOKU_PINS[bank].items():
        rows = image[96 + code - 0xB0]
        for r in range(16):
            want = pattern.get(r, 0)
            assert rows[r] == want, \
                f"{bank} {code:02X} row {r}: {rows[r]:02X} != {want:02X}"


# ---- preview ---------------------------------------------------------------

def render_preview(images, path):
    from PIL import Image, ImageDraw
    scale = 6
    cols = 24
    # Page 1: ASCII range, page 2: box block, per bank side by side. Each
    # page is stacked VERTICALLY below the previous one, so its height must
    # come from its own glyph count: rows = ceil(len(codes) / cols) — the
    # ASCII page is 4 bands tall, the box block 2. The old fixed
    # 2 * (16 * scale + 24) canvas only fit one band per page, so bands 2+
    # overprinted the next page's label and clipped at the bottom edge.
    pages = [("ASCII 20-7E", list(range(0x20, 0x7F))),
             ("CP437 B0-DF", list(range(0xB0, 0xE0)))]
    cell = 8 * scale + 14
    title_h = 16
    band_h = 16 * scale + 4
    page_hs = [title_h + -(-len(codes) // cols) * band_h + 8
               for _, codes in pages]
    w = cols * cell * len(images)
    h = sum(page_hs)
    img = Image.new("RGB", (w, h), "black")
    draw = ImageDraw.Draw(img)
    oy = 0
    for page_i, ((label, codes), page_h) in enumerate(zip(pages, page_hs)):
        for bank_i, (name, image) in enumerate(images.items()):
            ox = bank_i * cols * cell
            draw.text((ox + 4, oy + 2), f"{name}: {label}", fill="gray")
            for i, code in enumerate(codes):
                rows = image[code - 0x20] if page_i == 0 \
                    else image[96 + code - 0xB0]
                gx = ox + (i % cols) * cell + 4
                gy = oy + title_h + (i // cols) * band_h
                for r in range(16):
                    for c in range(8):
                        if rows[r] & (0x80 >> c):
                            draw.rectangle(
                                (gx + c * scale, gy + r * scale,
                                 gx + c * scale + scale - 1,
                                 gy + r * scale + scale - 1), fill="white")
        oy += page_h
    img.save(path)


def main():
    parsed = {name: parse_bdf(BDF_DIR / bdf) for name, (bdf, _) in BANKS.items()}
    images = {name: build_bank(g) for name, g in parsed.items()}

    # Rail 1: the ASCII range must reproduce the previously shipped bytes,
    # against the original 96-glyph hex or an already regenerated 144-glyph
    # one (so reruns stay idempotent).
    for name, (_, hexpath) in BANKS.items():
        old = hexpath.read_text().split()
        assert len(old) in (1536, 2304), f"{hexpath.name}: {len(old)} lines"
        new = [f"{b:02x}" for rows in images[name][:96] for b in rows]
        if old[:1536] != new:
            for i, (a, b) in enumerate(zip(old[:1536], new)):
                if a != b:
                    raise AssertionError(
                        f"{hexpath.name}: ASCII mismatch at line {i}: "
                        f"shipped {a} vs regenerated {b}")
            raise AssertionError(f"{hexpath.name}: length mismatch")

    for name, image in images.items():
        check_sudoku_glyphs(name, image)

    for name, (_, hexpath) in BANKS.items():
        write_hex(images[name], hexpath)
        print(f"{hexpath.name}: 2304 lines written")

    write_font_v(images, RTL / "font_rom_8x16.v")
    print("font_rom_8x16.v written: glyph data inlined, no external hex")

    render_preview(images, RTL / "font_preview.png")
    print("font_preview.png written")
    return 0


if __name__ == "__main__":
    sys.exit(main())
