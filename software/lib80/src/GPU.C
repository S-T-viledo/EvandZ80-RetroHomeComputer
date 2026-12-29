/* lib80 GPU2 2D API (640x480 RGB332, double buffered).
 * Parameter packing is in C; the GPU.ASM gateway owns the FPGA handshake,
 * FIFO-room retry and page/mode sequencing. */

#define GPU_WIDTH 640
#define GPU_HEIGHT 480
#define GPU_OP_CLEAR 3
#define GPU_OP_FILL 4
#define GPU_OP_LINE 5
#define GPU_OP_BLIT 6
#define GPU_OP_BLIT_T 7
#define GPU_OP_CHAR 9
#define GPU_OP_TEXT 10
#define GPU_OP_COPYFB 11
#define GPU_OP_AFILL 12
#define GPU_OP_RECT 13
#define GPU_OP_CJK 14
#define GPU_ERR_GPU 83
#define GPU_ERR_ALIGN 84
#define GPU_ERR_ARGUMENT 112

extern int gpu_sys_init(void);
extern int gpu_sys_shutdown(void);
extern int gpu_sys_present(void);
extern int gpu_sys_command(int, int, char *);
extern int gpu_sys_stream(char *);

struct gpu_params {
    unsigned char data[13];
};
struct gpu_params gpu_packet;

struct gpu_stream {
    unsigned int offset_low;
    unsigned char offset_high;
    char *pixels;
    unsigned int words;
};


int gpu_word(int offset, unsigned int value)
{
    int high = 0;
    while (value >= 256) {
        value = value - 256;
        high = high + 1;
    }
    gpu_packet.data[offset] = value;
    gpu_packet.data[offset+1] = high;
    return 0;
}

int gpu_init(void)
{
    int status = gpu_sys_init();
    return status;
}

int gpu_shutdown(void)
{
    int status = gpu_sys_shutdown();
    return status;
}

int gpu_clear(unsigned char color)
{
    gpu_packet.data[0] = color;
    gpu_packet.data[1] = 0;
    gpu_packet.data[2] = 0;
    int status = gpu_sys_command(GPU_OP_CLEAR, 0, &gpu_packet);
    return status;
}

/* FILL x/width alignment is part of the frozen FPGA engine contract. */
int gpu_fill_rect(int x, int y, int w, int h, unsigned char color)
{
    int right;
    int bottom;
    int check_x;
    int check_w;
    int ignored;
    unsigned int ux;
    unsigned int uy;
    unsigned int uw;
    unsigned int uh;
    ux = x;
    uy = y;
    uw = w;
    uh = h;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uw == 0) { return GPU_ERR_ARGUMENT; }
    if (uw >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uh == 0) { return GPU_ERR_ARGUMENT; }
    if (uh >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (y >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    if (w >= GPU_WIDTH - x) { right = GPU_WIDTH; }
    else { right = x + w; }
    if (h >= GPU_HEIGHT - y) { bottom = GPU_HEIGHT; }
    else { bottom = y + h; }
    if (right > GPU_WIDTH) { right = GPU_WIDTH; }
    if (bottom > GPU_HEIGHT) { bottom = GPU_HEIGHT; }
    if (x >= right) { return GPU_ERR_ARGUMENT; }
    if (y >= bottom) { return GPU_ERR_ARGUMENT; }
    w = right - x;
    h = bottom - y;
    check_x = x;
    while (check_x >= 4) { check_x = check_x - 4; }
    if (check_x != 0) { return GPU_ERR_ALIGN; }
    check_w = w;
    while (check_w >= 4) { check_w = check_w - 4; }
    if (check_w != 0) { return GPU_ERR_ALIGN; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    ignored = gpu_word(4, w);
    ignored = gpu_word(6, h);
    gpu_packet.data[8] = color;
    gpu_packet.data[9] = 0;
    gpu_packet.data[10] = 0;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    int status = gpu_sys_command(GPU_OP_FILL, 2, &gpu_packet);
    return status;
}

/* Hardware rectangle outline (GPU_OP_RECT 0x0D), 1px border, no fill. */
int gpu_rect(int x, int y, int w, int h, unsigned char color)
{
    int ignored;
    if (x < 0) { return GPU_ERR_ARGUMENT; }
    if (y < 0) { return GPU_ERR_ARGUMENT; }
    if (w <= 0) { return GPU_ERR_ARGUMENT; }
    if (h <= 0) { return GPU_ERR_ARGUMENT; }
    if (x + w > 640) { return GPU_ERR_ARGUMENT; }
    if (y + h > 480) { return GPU_ERR_ARGUMENT; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    ignored = gpu_word(4, w);
    ignored = gpu_word(6, h);
    gpu_packet.data[8] = color;
    gpu_packet.data[9] = 0;
    gpu_packet.data[10] = 0;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    return gpu_sys_command(GPU_OP_RECT, 2, &gpu_packet);
}

int gpu_line(int x0, int y0, int x1, int y1, unsigned char color)
{
    unsigned int ux0 = x0;
    unsigned int uy0 = y0;
    unsigned int ux1 = x1;
    unsigned int uy1 = y1;
    int status;
    int ignored;
    if (ux0 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy0 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (ux1 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy1 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x0 >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (x1 >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (y0 >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    if (y1 >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    ignored = gpu_word(0, x0);
    ignored = gpu_word(2, y0);
    ignored = gpu_word(4, x1);
    ignored = gpu_word(6, y1);
    gpu_packet.data[8] = color;
    gpu_packet.data[9] = 0;
    gpu_packet.data[10] = 0;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    status = gpu_sys_command(GPU_OP_LINE, 2, &gpu_packet);
    return status;
}

int gpu_char(int x, int y, unsigned char value, unsigned char color)
{
    unsigned int ux = x;
    unsigned int uy = y;
    int ignored;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x > 632) { return GPU_ERR_ARGUMENT; }
    if (y > 464) { return GPU_ERR_ARGUMENT; }
    while (ux >= 4) { ux = ux - 4; }
    if (ux != 0) { return GPU_ERR_ALIGN; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    gpu_packet.data[4] = value;
    gpu_packet.data[5] = color;
    gpu_packet.data[6] = 0;
    gpu_packet.data[7] = 0;
    gpu_packet.data[8] = 0;
    gpu_packet.data[9] = 0;
    gpu_packet.data[10] = 0;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    int status = gpu_sys_command(GPU_OP_CHAR, 1, &gpu_packet);
    return status;
}

/* CJK_CHAR 0x0E: draw one 16x16 GB2312 glyph from the SDRAM font (idx =
   (qu-1)*94+(wei-1)).  x must be 4-aligned and <=624; y<=464. */
int gpu_cjk(int x, int y, unsigned int index, unsigned char color)
{
    unsigned int ux = x;
    unsigned int uy = y;
    unsigned int hi = 0;
    int ignored;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x > 624) { return GPU_ERR_ARGUMENT; }
    if (y > 464) { return GPU_ERR_ARGUMENT; }
    while (ux >= 4) { ux = ux - 4; }
    if (ux != 0) { return GPU_ERR_ALIGN; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    while (index >= 256) { index = index - 256; hi = hi + 1; }
    gpu_packet.data[4] = index;
    gpu_packet.data[5] = hi;
    gpu_packet.data[6] = color;
    gpu_packet.data[7] = 0;
    gpu_packet.data[8] = 0;
    gpu_packet.data[9] = 0;
    gpu_packet.data[10] = 0;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    int status = gpu_sys_command(GPU_OP_CJK, 1, &gpu_packet);
    return status;
}

/* A one-pixel LINE has no FILL alignment requirement. */
int gpu_pixel(int x, int y, unsigned char color)
{
    int status = gpu_line(x, y, x, y, color);
    return status;
}

int gpu_blit(int x, int y, int w, int h, unsigned int source_low,
             unsigned char source_high)
{
    unsigned int ux = x;
    unsigned int uy = y;
    unsigned int uw = w;
    unsigned int uh = h;
    int ignored;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uw == 0) { return GPU_ERR_ARGUMENT; }
    if (uh == 0) { return GPU_ERR_ARGUMENT; }
    if (x >= 640) { return GPU_ERR_ARGUMENT; }
    if (y >= 480) { return GPU_ERR_ARGUMENT; }
    if (w > 640-x) { return GPU_ERR_ARGUMENT; }
    if (h > 480-y) { return GPU_ERR_ARGUMENT; }
    if (source_high >= 16) { return GPU_ERR_ARGUMENT; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    ignored = gpu_word(4, w);
    ignored = gpu_word(6, h);
    ignored = gpu_word(8, source_low);
    gpu_packet.data[10] = source_high;
    gpu_packet.data[11] = 0;
    gpu_packet.data[12] = 0;
    int status = gpu_sys_command(GPU_OP_BLIT, 2, &gpu_packet);
    return status;
}

int gpu_blit_keyed(int x, int y, int w, int h, unsigned int source_low,
                   unsigned char source_high, unsigned char key)
{
    unsigned int ux = x;
    unsigned int uy = y;
    unsigned int uw = w;
    unsigned int uh = h;
    int ignored;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uw == 0) { return GPU_ERR_ARGUMENT; }
    if (uh == 0) { return GPU_ERR_ARGUMENT; }
    if (x >= 640) { return GPU_ERR_ARGUMENT; }
    if (y >= 480) { return GPU_ERR_ARGUMENT; }
    if (w > 640-x) { return GPU_ERR_ARGUMENT; }
    if (h > 480-y) { return GPU_ERR_ARGUMENT; }
    if (source_high >= 16) { return GPU_ERR_ARGUMENT; }
    ignored = gpu_word(0, x);
    ignored = gpu_word(2, y);
    ignored = gpu_word(4, w);
    ignored = gpu_word(6, h);
    ignored = gpu_word(8, source_low);
    gpu_packet.data[10] = source_high;
    gpu_packet.data[11] = key;
    gpu_packet.data[12] = 0;
    int status = gpu_sys_command(GPU_OP_BLIT_T, 2, &gpu_packet);
    return status;
}

/* request.words counts groups of four row-major pixels. */
int gpu_stream(struct gpu_stream *request)
{
    int status;
    status = gpu_sys_stream(request);
    return status;
}

int gpu_text(int x, int y, char *text, unsigned char color)
{
    int index = 0;
    int status = 0;
    while (text[index] != 0) {
        if (x > 632) { return GPU_ERR_ARGUMENT; }
        status = gpu_char(x, y, text[index], color);
        if (status != 0) { return status; }
        x = x + 8;
        index = index + 1;
    }
    return 0;
}

int gpu_outline_rect(int x, int y, int w, int h, unsigned char color)
{
    int right;
    int bottom;
    int status;
    if (x >= 640) { return GPU_ERR_ARGUMENT; }
    if (y >= 480) { return GPU_ERR_ARGUMENT; }
    if (w == 0) { return GPU_ERR_ARGUMENT; }
    if (h == 0) { return GPU_ERR_ARGUMENT; }
    if (w > 640-x) { return GPU_ERR_ARGUMENT; }
    if (h > 480-y) { return GPU_ERR_ARGUMENT; }
    right = x + w - 1;
    bottom = y + h - 1;
    status = gpu_line(x, y, right, y, color);
    if (status != 0) { return status; }
    status = gpu_line(right, y, right, bottom, color);
    if (status != 0) { return status; }
    status = gpu_line(right, bottom, x, bottom, color);
    if (status != 0) { return status; }
    status = gpu_line(x, bottom, x, y, color);
    return status;
}

int gpu_diamond(int cx, int cy, int radius, unsigned char color)
{
    int left;
    int right;
    int top;
    int bottom;
    int status;
    if (cx >= 640) { return GPU_ERR_ARGUMENT; }
    if (cy >= 480) { return GPU_ERR_ARGUMENT; }
    if (radius > cx) { return GPU_ERR_ARGUMENT; }
    if (radius > cy) { return GPU_ERR_ARGUMENT; }
    if (radius > 639-cx) { return GPU_ERR_ARGUMENT; }
    if (radius > 479-cy) { return GPU_ERR_ARGUMENT; }
    if (radius == 0) { return GPU_ERR_ARGUMENT; }
    left = cx - radius;
    right = cx + radius;
    top = cy - radius;
    bottom = cy + radius;
    status = gpu_line(cx, top, right, cy, color);
    if (status != 0) { return status; }
    status = gpu_line(right, cy, cx, bottom, color);
    if (status != 0) { return status; }
    status = gpu_line(cx, bottom, left, cy, color);
    if (status != 0) { return status; }
    status = gpu_line(left, cy, cx, top, color);
    return status;
}

int gpu_hline(int x0, int x1, int y, unsigned char color)
{
    int t;
    unsigned int ux0 = x0;
    unsigned int ux1 = x1;
    unsigned int uy = y;
    if (ux0 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (ux1 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x0 >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (x1 >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (y >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    if (x1 < x0) { t = x0; x0 = x1; x1 = t; }
    return gpu_line(x0, y, x1, y, color);
}

int gpu_vline(int x, int y0, int y1, unsigned char color)
{
    int t;
    unsigned int ux = x;
    unsigned int uy0 = y0;
    unsigned int uy1 = y1;
    if (ux >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy0 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (uy1 >= 32768) { return GPU_ERR_ARGUMENT; }
    if (x >= GPU_WIDTH) { return GPU_ERR_ARGUMENT; }
    if (y0 >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    if (y1 >= GPU_HEIGHT) { return GPU_ERR_ARGUMENT; }
    if (y1 < y0) { t = y0; y0 = y1; y1 = t; }
    return gpu_line(x, y0, x, y1, color);
}

int gpu_triangle(int x0, int y0, int x1, int y1, int x2, int y2,
                unsigned char color)
{
    int status;
    status = gpu_line(x0, y0, x1, y1, color);
    if (status != 0) { return status; }
    status = gpu_line(x1, y1, x2, y2, color);
    if (status != 0) { return status; }
    return gpu_line(x2, y2, x0, y0, color);
}

int gpu_present(void)
{
    int status = gpu_sys_present();
    return status;
}
