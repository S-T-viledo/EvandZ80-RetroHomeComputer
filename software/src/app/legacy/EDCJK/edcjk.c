/* EDCJK: mixed CJK/English graphical text editor -- MVP core (C80/sccz80).
 *
 * Shadow buffer of 16 lines x 38 u16 cells (cell: 0x0000 blank, high byte 0 =
 * ASCII, else a GB2312 2-byte code).  Renderer draws each cell half-width
 * (ASCII, 8px, gfx_char) or full-width (CJK, 16px, gfx_cjk) into the hidden
 * page and gfx_present() flips -> flicker-free double buffer.  Cursor is an
 * underline bar.  Glyphs are embedded and FONT_LOADed at start (27 chars);
 * the full-font-from-CF path reuses the same FONT_LOAD transport later.
 *
 * Keys: printable ASCII insert, Backspace, arrows, Enter(next line), ESC exit.
 * Chinese input (GB/pinyin) is the next milestone.
 */
#include "z8.h"
#include "editdoc_c.h"
#define GFX_OP_FONT_LOAD 15

static unsigned int rl;
static unsigned int cl;

unsigned int cell_hi(unsigned int cell)
{
    return cell / 256;
}

unsigned int cell_lo(unsigned int cell)
{
    unsigned int hi;
    hi = cell / 256;
    return cell - hi * 256;
}

void load_glyphs(void)
{
    unsigned int n;
    for (n = 0; n < CJK_NGEN; n = n + 1) {
        gfx_sys_command(GFX_OP_FONT_LOAD, 8, &cjk_fl[n * 43]);
    }
}

void clamp_col(void)
{
    if (cl > edit_init_len[rl]) cl = edit_init_len[rl];
}

void draw(void)
{
    unsigned int r, c, x, y, cell, hi, lo, idx, cx, c2, w;
    gfx_clear(3);
    for (r = 0; r < EDIT_LINES; r = r + 1) {
        y = 16 + r * 18;
        x = 8;
        for (c = 0; c < edit_init_len[r]; c = c + 1) {
            cell = edit_init_buf[r * EDIT_COLS + c];
            hi = cell_hi(cell);
            lo = cell_lo(cell);
            if (hi == 0) {
                gfx_char(x, y, lo, 255);
                x = x + 8;
            } else {
                idx = (hi - 161) * 94 + (lo - 161);
                gfx_cjk(x, y, idx, 255);
                x = x + 16;
            }
        }
    }
    y = 16 + rl * 18 + 14;
    cx = 8;
    c2 = 0;
    while (c2 < cl) {
        cell = edit_init_buf[rl * EDIT_COLS + c2];
        if (cell_hi(cell) == 0) cx = cx + 8; else cx = cx + 16;
        c2 = c2 + 1;
    }
    w = 8;
    if (cl < edit_init_len[rl]) {
        cell = edit_init_buf[rl * EDIT_COLS + cl];
        if (cell_hi(cell) != 0) w = 16;
    }
    gfx_fill_rect(cx, y, w, 2, 31);
    gfx_present();
}

void insert_ascii(unsigned int k)
{
    unsigned int r, n, c;
    r = rl;
    n = edit_init_len[r];
    if (n >= EDIT_COLS) return;
    c = n;
    while (c > cl) {
        edit_init_buf[r * EDIT_COLS + c] = edit_init_buf[r * EDIT_COLS + c - 1];
        c = c - 1;
    }
    edit_init_buf[r * EDIT_COLS + cl] = k;
    edit_init_len[r] = n + 1;
    cl = cl + 1;
}

void backspace(void)
{
    unsigned int r, n, c;
    r = rl;
    if (cl == 0) return;
    n = edit_init_len[r];
    c = cl - 1;
    while (c + 1 < n) {
        edit_init_buf[r * EDIT_COLS + c] = edit_init_buf[r * EDIT_COLS + c + 1];
        c = c + 1;
    }
    edit_init_len[r] = n - 1;
    cl = cl - 1;
}

void handle(unsigned int key)
{
    if (key == Z8_ESC) { gfx_shutdown(); z8_exit(); }
    else if (key == 8) { backspace(); }
    else if (key == Z8_LEFT) { if (cl > 0) cl = cl - 1; }
    else if (key == Z8_RIGHT) { if (cl < edit_init_len[rl]) cl = cl + 1; }
    else if (key == Z8_UP) { if (rl > 0) { rl = rl - 1; clamp_col(); } }
    else if (key == Z8_DOWN) { if (rl < EDIT_LINES - 1) { rl = rl + 1; clamp_col(); } }
    else if (key == 13) { if (rl < EDIT_LINES - 1) { rl = rl + 1; cl = 0; } }
    else if (key >= 32 && key <= 126) { insert_ascii(key); }
}

void main(void)
{
    unsigned int key;
    rl = 0;
    cl = 0;
    if (gfx_init()) { z8_exit(); }
    load_glyphs();
    draw();
    for (;;) {
        key = z8_pollkey();
        if (key) {
            handle(key);
            draw();
        }
    }
}
