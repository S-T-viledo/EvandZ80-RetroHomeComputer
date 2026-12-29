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
#define GPU_OP_SPRITE 18
#define GPU_OP_SCROLL 19
#define GPU_OP_TRI 39
#define GPU_OP_TEXTRI 40
#define GPU_OP_TEXEL 41
#define GPU_OP_MIRROR 42
#define GPU_OP_TILE0 44
#define GPU_OP_TILE1 45
#define GPU_ERR_GPU 83
#define GPU_ERR_ALIGN 84
#define GPU_ERR_ARGUMENT 112

extern int gpu_sys_init(void);
extern int gpu_sys_shutdown(void);
extern int gpu_sys_present(void);
extern int gpu_sys_command(int, int, char *);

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


int gpu_word(int offset, int value)
{
    gpu_packet.data[offset] = value;
    gpu_packet.data[offset+1] = (unsigned int)value >> 8;
    return 0;
}

static int clip_l, clip_t, clip_r = 640, clip_b = 480;

int gpu_clip(int l, int t, int r, int b)
{
    if (l < 0 || t < 0 || r > 640 || b > 480 || l > r || t > b)
        return GPU_ERR_ARGUMENT;
    clip_l = l; clip_t = t; clip_r = r; clip_b = b;
    return 0;
}

int gpu_scroll(int x, int y)
{
    if (x < 0 || x >= 640 || y < 0 || y >= 480) return GPU_ERR_ARGUMENT;
    if (x & 3) return GPU_ERR_ALIGN;
    gpu_packet.data[0] = x >> 2;
    gpu_packet.data[1] = y;
    gpu_packet.data[2] = y >> 8;
    return gpu_sys_command(GPU_OP_SCROLL, 0, &gpu_packet);
}

int gpu_cursor(int x, int y, int enable)
{
    if (x < 0 || x >= 640 || y < 0 || y >= 480) return GPU_ERR_ARGUMENT;
    gpu_packet.data[0] = x;
    gpu_packet.data[1] = y;
    gpu_packet.data[2] = (x >> 8) | ((y >> 8) << 2) | (enable ? 8 : 0);
    return gpu_sys_command(17, 0, &gpu_packet);
}

int gpu_sprite(int x, int y, int w, int h, unsigned int low,
               unsigned char high, unsigned char key)
{
    int pitch, skip;
    /* The PS/2 ISR owns HL'. Avoid z88dk long helpers using EXX. */
    unsigned int end, rows, part;
    int bank;
    if (w <= 0 || w > 1023 || h <= 0 || h > 1024 || high >= 16)
        return GPU_ERR_ARGUMENT;
    if (x >= clip_r || y >= clip_b || x <= clip_l-w || y <= clip_t-h)
        return 0;
    pitch = w;
    if (y < clip_t) {
        skip = clip_t-y;
        for (rows=skip; rows; --rows) {
            low += pitch;
            if (low < pitch) ++high;
        }
        h -= skip;
        y = clip_t;
    }
    if (x < clip_l) {
        low += clip_l-x;
        if (low < clip_l-x) ++high;
        w -= clip_l-x;
        x = clip_l;
    }
    if (x+w > clip_r) w = clip_r-x;
    if (y+h > clip_b) h = clip_b-y;
    if (!w || !h) return 0;
    /* Last pixel, in chunks of at most 64 * 1023 bytes. */
    bank=high;
    end=low+w-1;
    if (end<low) ++bank;
    for (rows=h-1; rows; rows-=part) {
        part=rows>64 ? 64 : rows;
        skip=part*pitch;
        end+=(unsigned int)skip;
        if (end<(unsigned int)skip) ++bank;
    }
    if (bank>=16) return GPU_ERR_ARGUMENT;
    gpu_word(0,x); gpu_word(2,y); gpu_word(4,w); gpu_word(6,h);
    gpu_word(8,low);
    gpu_packet.data[10] = high | ((pitch >> 8) << 4);
    gpu_packet.data[11] = key;
    gpu_packet.data[12] = pitch;
    return gpu_sys_command(GPU_OP_SPRITE, 2, &gpu_packet);
}

int gpu_init(void)
{
    int status = gpu_sys_init();
    gpu_clip(0,0,640,480);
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
    if ((x | w) & 3) { return GPU_ERR_ALIGN; }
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
    if (ux & 3) { return GPU_ERR_ALIGN; }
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
    /* Keep the packet off the Z80 stack. Each FIFO word has a pad byte. */
    static char packet[3 + 5*64];
    unsigned int low, high, left, count, i;
    char *src, *dst;
    int status;
    if (!request || !request->pixels) return GPU_ERR_ARGUMENT;
    low = request->offset_low;
    high = request->offset_high;
    left = request->words;
    src = request->pixels;
    if (low & 3) return GPU_ERR_ALIGN;
    if (!left || left > 16383 || high >= 16) return GPU_ERR_ARGUMENT;
    if (high == 15 && left > 16384 - (low >> 2)) return GPU_ERR_ARGUMENT;
    while (left) {
        count = left > 64 ? 64 : left;
        packet[0] = low;
        packet[1] = low >> 8;
        packet[2] = high;
        dst = packet + 3;
        for (i = 0; i < count; ++i) {
            *dst++ = *src++;
            *dst++ = *src++;
            *dst++ = *src++;
            *dst++ = *src++;
            *dst++ = 0;
        }
        status = gpu_sys_command(8, count, packet);
        if (status) return status;
        low += count * 4;
        if (low < count * 4) ++high;
        left -= count;
    }
    return 0;
}

int gpu_text(int x, int y, char *text, unsigned char color)
{
    static char packet[88];
    int n, words;
    if (!*text) return 0;
    if (x < 0 || x > 632 || y < 0 || y > 464) return GPU_ERR_ARGUMENT;
    if (x & 3) return GPU_ERR_ALIGN;
    for (n = 0; text[n]; ++n) {
        if (x + n*8 > 632) return GPU_ERR_ARGUMENT;
        packet[8+n] = text[n];
    }
    packet[0] = x;
    packet[1] = x >> 8;
    packet[2] = y;
    packet[3] = y >> 8;
    packet[4] = color;
    packet[5] = n;
    packet[6] = packet[7] = 0;
    words = (n+4)/5;
    while (n < words*5) packet[8+n++] = 0;
    return gpu_sys_command(GPU_OP_TEXT, 1+words, packet);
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

extern int gpu_tri_tex(int,int,int,int,int,int,unsigned char,int);
int gpu_tri_fill(int x0,int y0,int x1,int y1,int x2,int y2,unsigned char color)
{
    return gpu_tri_tex(x0,y0,x1,y1,x2,y2,color,-1);
}

int gpu_texture16(unsigned char *tile)
{
    int i,status;
    gpu_packet.data[2]=0;
    for(i=0;i<256;++i) {
        gpu_packet.data[0]=i;
        gpu_packet.data[1]=tile[i];
        status=gpu_sys_command(GPU_OP_TEXEL,0,&gpu_packet);
        if(status) return status;
    }
    return 0;
}

/* half 0 maps the upper left, 1 the opposite half, -1 disables sampling. */
static int submit_tri(int x0,int y0,int x1,int y1,int x2,int y2,unsigned char color,int opcode)
{
    if ((unsigned int)x0>640 || (unsigned int)x1>640 || (unsigned int)x2>640 ||
        (unsigned int)y0>480 || (unsigned int)y1>480 || (unsigned int)y2>480)
        return GPU_ERR_ARGUMENT;
    gpu_word(0,x0); gpu_word(2,y0);
    gpu_word(4,x1); gpu_word(6,y1);
    gpu_word(8,x2); gpu_word(10,y2);
    gpu_packet.data[12]=color;
    return gpu_sys_command(opcode,2,(char *)&gpu_packet);
}

int gpu_tri_tex(int x0,int y0,int x1,int y1,int x2,int y2,unsigned char color,int half)
{
    return submit_tri(x0,y0,x1,y1,x2,y2,color,
                      half<0 ? GPU_OP_TRI : (half ? GPU_OP_MIRROR : GPU_OP_TEXTRI));
}

int gpu_sprite16_transform(int cx,int cy,int dx,int dy)
{
    int r,a,b,err;
    if(dx < -240 || dx>240 || dy < -240 || dy>240) return GPU_ERR_ARGUMENT;
    r=(dx<0 ? -dx : dx)+(dy<0 ? -dy : dy);
    if(!r || cx<r || cy<r || cx>640-r || cy>480-r) return GPU_ERR_ARGUMENT;
    a=dx-dy; b=dx+dy;
    err=submit_tri(cx-a,cy-b,cx+b,cy-a,cx-b,cy+a,0,GPU_OP_TILE0);
    if(err) return err;
    return submit_tri(cx+a,cy+b,cx-b,cy+a,cx+b,cy-a,0,GPU_OP_TILE1);
}

int gpu_present(void)
{
    int status = gpu_sys_present();
    return status;
}
