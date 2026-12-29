/* Build with /SH/MKAV.SH after MKLIB1, MKLIB3 and MKLIB4. */
#include "/LIB80/INCLUDE/GPU.H"
extern int devices(void);
unsigned char tile[256];

int main(void)
{
    int s;
    int i;
    s = gpu_init();
    if (s != 0) { return 1; }
    s = gpu_clear(0);
    s = gpu_tri_fill(24,24,200,24,24,200,28);
    if (s != 0) { return gpu_shutdown(); }
    i = 0;
    while (i < 256) {
        tile[i] = 248;
        i = i + 1;
    }
    s = gpu_texture16(tile);
    s = gpu_sprite16_transform(320,240,40,0);
    s = gpu_clip(0,0,640,480);
    s = gpu_sprite(644,0,16,16,0,0,0);
    s = gpu_scroll(0,0);
    s = gpu_cursor(300,240,1);
    s = gpu_present();
    s = devices();
    i = gpu_cursor(0,0,0);
    i = gpu_shutdown();
    return s;
}
