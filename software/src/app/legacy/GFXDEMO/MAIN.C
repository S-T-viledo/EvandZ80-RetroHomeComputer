#include "/SRC/C80/LIB/Z8.H"
#include "/SRC/C80/LIB/GFX.H"
#include "/SRC/C80/LIB/MEMORY.C"
#include "/SRC/C80/LIB/Z8.C"
#include "/SRC/C80/LIB/GFX.C"

int main(void)
{
    char original[80];
    char copy[8];
    char overlap[8];
    char pixels[64];
    unsigned int span;
    struct z8_row rows;
    struct gfx_stream upload;
    unsigned int status;
    char *memory_result;
    int i;
    original[0] = 72;
    original[1] = 73;
    original[2] = 0;
    memory_result = memset(copy, 0, 8);
    memory_result = strcpy(copy, original);
    if (strlen(copy) != 2) { return 1; }
    if (strcmp(copy, original) != 0) { return 2; }
    memory_result = memcpy(overlap, original, 3);
    memory_result = memmove(overlap+1, overlap, 2);
    if (overlap[1] != 72) { return 3; }

    rows.saved = original;
    rows.data = original;
    if (z8_diff80(&rows) != 0) { return 4; }
    span = 1;
    status = z8_write_at(0, 0, original, span);
    if (status) { return 5; }

    status = gfx_init();
    if (status) { return 6; }
    status = gfx_clear(GFX_BLACK);
    if (status) { return 7; }
    status = gfx_fill_rect(40, 40, 80, 40, GFX_CYAN);
    if (status) { return 8; }
    status = gfx_line(40, 80, 120, 40, GFX_YELLOW);
    if (status) { return 9; }
    status = gfx_pixel(639, 479, GFX_WHITE);
    if (status) { return 9; }
    status = gfx_char(40, 96, 65, GFX_WHITE);
    if (status) { return 10; }
    status = gfx_text(56, 96, original, GFX_WHITE);
    if (status) { return 11; }
    status = gfx_outline_rect(160, 40, 64, 48, GFX_GREEN);
    if (status) { return 12; }
    status = gfx_diamond(256, 64, 24, GFX_MAGENTA);
    if (status) { return 13; }
    i = 0;
    while (i < 64) {
        pixels[i] = GFX_CYAN;
        i = i + 1;
    }
    pixels[0] = 0;
    pixels[7] = 0;
    upload.offset_low = 0;
    upload.offset_high = 0;
    upload.pixels = pixels;
    upload.words = 16;
    status = gfx_stream(&upload);
    if (status) { return 14; }
    status = gfx_blit(320, 40, 8, 8, 0, 0);
    if (status) { return 15; }
    status = gfx_fill_rect(352, 40, 8, 8, GFX_RED);
    if (status) { return 16; }
    status = gfx_blit_keyed(352, 40, 8, 8, 0, 0, 0);
    if (status) { return 17; }
    status = gfx_fill_rect(41, 40, 8, 8, GFX_RED);
    if (status != GFX_ERR_ALIGN) { return 18; }
    status = gfx_present();
    if (status) { return 19; }
    status = gfx_shutdown();
    if (status) { return 20; }
    return 0;
}
