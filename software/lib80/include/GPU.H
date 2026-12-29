#ifndef LIB80_GPU_H
#define LIB80_GPU_H 1

/* lib80 GPU2 2D API for the Tang Nano 20K FPGA GPU.
 * 640x480 RGB332, double buffered. All drawing goes to the hidden page;
 * gpu_present() waits and flips. Include this header only if the program
 * uses graphics (C80 has a 32-entry function table per translation unit). */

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

/* RGB332 colours */
#define GPU_BLACK 0
#define GPU_WHITE 255
#define GPU_RED 224
#define GPU_ORANGE 240
#define GPU_YELLOW 252
#define GPU_GREEN 28
#define GPU_CYAN 31
#define GPU_BLUE 3
#define GPU_MAGENTA 227
#define GPU_GRAY 146

#define GPU_ERR_GPU 83
#define GPU_ERR_ALIGN 84
#define GPU_ERR_ARGUMENT 112

struct gpu_stream {
    unsigned int offset_low;
    unsigned char offset_high;
    char *pixels;
    unsigned int words;
};

extern int gpu_init(void);
extern int gpu_shutdown(void);
extern int gpu_present(void);
extern int gpu_clear(unsigned char);
extern int gpu_fill_rect(int, int, int, int, unsigned char);
extern int gpu_line(int, int, int, int, unsigned char);
extern int gpu_pixel(int, int, unsigned char);
extern int gpu_hline(int, int, int, unsigned char);
extern int gpu_vline(int, int, int, unsigned char);
extern int gpu_rect(int, int, int, int, unsigned char);
extern int gpu_outline_rect(int, int, int, int, unsigned char);
extern int gpu_diamond(int, int, int, unsigned char);
extern int gpu_triangle(int, int, int, int, int, int, unsigned char);
/* Clockwise solid triangle, pixel-center coverage. Coordinates include 640/480. */
extern int gpu_tri_fill(int, int, int, int, int, int, unsigned char);
extern int gpu_tri_tex(int, int, int, int, int, int, unsigned char, int);
extern int gpu_texture16(unsigned char *);
/* Center and screen vector from center to midpoint of right edge. Key is zero. */
extern int gpu_sprite16_transform(int cx,int cy,int dx,int dy);
extern int gpu_char(int, int, unsigned char, unsigned char);
extern int gpu_text(int, int, char *, unsigned char);
extern int gpu_blit(int, int, int, int, unsigned int, unsigned char);
extern int gpu_blit_keyed(int, int, int, int, unsigned int, unsigned char, unsigned char);
extern int gpu_cjk(int, int, unsigned int, unsigned char);
extern int gpu_stream(struct gpu_stream *);
/* RGB332 hidden page origin, x multiple of four. */
extern int gpu_scroll(int x, int y);
/* Half-open screen clip. Pass 0,0,640,480 to restore the full screen. */
extern int gpu_clip(int left, int top, int right, int bottom);
extern int gpu_sprite(int x, int y, int w, int h, unsigned int low,
                      unsigned char high, unsigned char key);
extern int gpu_cursor(int x, int y, int enable);

#endif
