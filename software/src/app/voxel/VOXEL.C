/* Sunwell: 64x64x8 wrapping terrain, 16x16x8 DDA view. Build with build_host.py.
 * East is +x; north is +y. px/py are Q8.8 relative to the current view. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MOUSE.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int gpu_sys_command(int, int, char *);
extern int l80_syscall(int, int, int, int);
extern int h_in(unsigned int) __z88dk_fastcall;

#define VOXSET 0x25
#define VOX 0x26
#define EYE_OFFSET 24 /* Q4.4, 1.5 blocks above feet */
#define HEIGHT 28     /* 1.75 blocks; head above camera */
static unsigned char world[2048];
/* Each layer has 64 rows of 32 packed bytes plus an 8-byte wrap guard.
 * Keep the camera window aligned to even X so each row is contiguous. */
static unsigned char atlas[20480];
static int base_x, base_y, row_index;
static unsigned int seed;
static char camera[13];
static int px, py, yaw, pitch, brush;
static int feet, velocity, airborne;
static unsigned int last_tick;
static int sine[128] = {
    0,3,6,9,12,16,19,22,24,27,30,33,36,38,41,43,
    45,47,49,51,53,55,56,58,59,60,61,62,63,63,64,64,
    64,64,64,63,63,62,61,60,59,58,56,55,53,51,49,47,
    45,43,41,38,36,33,30,27,24,22,19,16,12,9,6,3,
    0,-3,-6,-9,-12,-16,-19,-22,-24,-27,-30,-33,-36,-38,-41,-43,
    -45,-47,-49,-51,-53,-55,-56,-58,-59,-60,-61,-62,-63,-63,-64,-64,
    -64,-64,-64,-63,-63,-62,-61,-60,-59,-58,-56,-55,-53,-51,-49,-47,
    -45,-43,-41,-38,-36,-33,-30,-27,-24,-22,-19,-16,-12,-9,-6,-3
};
static int fx, fy, fz;
static unsigned char swatch[8] = {0,0x78,0xb6,0xad,0x34,0xc8,0x1f,0xf5};
static char fps_label[] = "AVG 00.0 FPS";
static int show_fps;
static char *fault;

static int upload(int i)
{
    char p[3];
    p[0] = i;
    p[1] = i >> 8;
    p[2] = world[i];
    return gpu_sys_command(VOXSET, 0, p);
}

static int packed_index(int x, int y, int z)
{
    return ((z<<6)+(y&63))*40 + ((x&63)>>1);
}

static void put_cell(int x, int y, int z, int mat)
{
    int i;
    i = packed_index(x,y,z);
    if (x&1) atlas[i] = (atlas[i]&15) | (mat<<4);
    else atlas[i] = (atlas[i]&240) | mat;
    if ((x&63)<16) atlas[i+32] = atlas[i];
}

static int commit(int i)
{
    put_cell(base_x+(i&15),base_y+((i>>4)&15),i>>8,world[i]);
    return upload(i);
}

/* Synchronize 16 cells. HL points at the packed row on entry, BC is the
 * local GPU index (B=z,C=y:x). Check 47h before each changed 5-byte word.
 * No EXX, no interrupt masking: the keyboard ISR owns the alternate bank. */
static int sync_row(unsigned char *src) __z88dk_fastcall __naked
{
    __asm
        ex de,hl
        ld bc,(_row_index)
        ld hl,_world
        add hl,bc
    sw_pair:
        ld a,(de)
        and 15
        cp (hl)
        call nz,sw_write
        jr c,sw_fail
        inc hl
        inc c
        ld a,(de)
        rrca
        rrca
        rrca
        rrca
        and 15
        cp (hl)
        call nz,sw_write
        jr c,sw_fail
        inc hl
        inc de
        inc c
        ld a,c
        and 15
        jr nz,sw_pair
        ld hl,0
        ret
    sw_write:
        ld (hl),a
        in a,(0x47)
        and 0x14
        cp 0x10
        jr nz,sw_busy
        ld a,0x25
        out (0x46),a
        xor a
        out (0x46),a
        ld a,c
        out (0x46),a
        ld a,b
        out (0x46),a
        ld a,(hl)
        out (0x46),a
        ret
    sw_busy:
        scf
        ret
    sw_fail:
        ld hl,1
        ret
    __endasm;
}

static int sync_view(void)
{
    int y,z;
    unsigned char *src;
    row_index = 0;
    for (z=0;z<8;++z) {
        src = atlas+packed_index(base_x,base_y,z);
        for (y=0;y<16;++y) {
            if (sync_row(src)) return 1;
            row_index += 16;
            if (base_y+y==63) src -= 2520;
            else if (y!=15) src += 40;
        }
    }
    return 0;
}

/* Shift by four cells only outside the middle band. The extra half-cell
 * on both sides prevents repeated uploads when reversing near a seam. */
static int follow(void)
{
    int dx,dy;
    dx = px<1472 ? -4 : px>=2624 ? 4 : 0;
    dy = py<1472 ? -4 : py>=2624 ? 4 : 0;
    if (!dx && !dy) return 0;
    base_x = (base_x+dx)&63; base_y = (base_y+dy)&63;
    px -= dx*256; py -= dy*256;
    return sync_view();
}

static int random_byte(void)
{
    seed ^= seed<<7;
    seed ^= seed>>9;
    seed ^= seed<<8;
    return seed>>8;
}

/* Default to a repeatable landscape; RUN /BIN/VOXEL.ZE 42 selects another. */
static void read_seed(void)
{
    char arg[16];
    int i;
    arg[0] = 0;
    l80_syscall(37,(int)arg,0,16);
    seed = 0;
    for (i=0;arg[i]>='0' && arg[i]<='9';++i) seed = seed*10 + arg[i]-'0';
    if (!seed) seed = 2073;
}

/* Rounded terraces. Keep the two crossing trails and the spawn clearing
 * level. All coordinates wrap, including the edges of hills and crowns. */
static void hill(int cx, int cy, int radius)
{
    int dx,dy,x,y,d,r2;
    r2 = radius*radius;
    for (dy=-radius;dy<=radius;++dy) {
        y = (cy+dy)&63;
        if (y==32) continue;
        for (dx=-radius;dx<=radius;++dx) {
            x = (cx+dx)&63;
            if (x==31 || x==32) continue;
            if (x>=29 && x<=35 && y>=30 && y<=40) continue;
            d = dx*dx+dy*dy;
            if (d>r2) continue;
            put_cell(x,y,1,1);
            if (d<=r2/3) put_cell(x,y,2,1);
            if (radius>=5 && d<=2) put_cell(x,y,3,2);
        }
    }
}

static void tree(int x, int y)
{
    int dx,dy,z,i;
    if ((x>=30 && x<=33) || (y>=31 && y<=33)) return;
    i = packed_index(x,y,1);
    z = 1;
    while (z<=3 && (atlas[i] & ((x&1) ? 240 : 15))) { ++z; i+=2560; }
    if (z>3) return;
    for (i=0;i<3;++i) put_cell(x,y,z+i,3);
    for (dy=-1;dy<=1;++dy)
        for (dx=-1;dx<=1;++dx) put_cell(x+dx,y+dy,z+3,4);
    put_cell(x,y,z+4,4);
}

static void generate_world(void)
{
    int x,y,i;
    read_seed();
    for (i=0;i<2560;++i) atlas[i]=0x11;
    for (i=0;i<64;++i) {
        put_cell(31,i,0,7); put_cell(32,i,0,7); put_cell(i,32,0,7);
    }
    for (i=0;i<32;++i) {
        x = random_byte()&63; y = random_byte()&63;
        hill(x,y,3+(random_byte()&3));
    }
    /* Jittered 4x4 plots leave space between trunks. */
    for (y=0;y<64;y+=4) for (x=0;x<64;x+=4) {
        i = random_byte();
        if (x>=28 && x<=36 && y>=28 && y<=40) continue;
        if (i<112) tree(x+1+(i&1),y+1+((i>>1)&1));
    }
    /* Two trail markers frame the starting clearing, off the walkable path. */
    tree(29,37); tree(35,37);
    /* A single open arch and the crystal remain as navigation landmarks. */
    for (i=1;i<=3;++i) {
        put_cell(30,39,i,5); put_cell(34,39,i,5);
    }
    for (x=30;x<=34;++x) put_cell(x,39,4,2);
    put_cell(32,39,5,6);
    put_cell(32,36,1,2); put_cell(32,36,2,6);
    for (i=0;i<2048;++i) world[i]=255; /* force first upload including air */
}

/* Already clipped and word-aligned. Avoid the general library's repeated
 * subtraction alignment checks on each of these constant HUD rectangles. */
extern int h_out(unsigned int) __z88dk_fastcall;
static int crosshair(void)
{
    int x,y,a,b,c;
    h_out(0x4f00);
    for(y=-16;y<16;++y) for(x=-16;x<16;++x) {
        a=x<0 ? -x : x; b=y<0 ? -y : y;
        c=0;
        if((a<=1 && b>=2 && b<=10) || (b<=1 && a>=2 && a<=10)) c=32;
        if((a==0 && b>=3 && b<=9) || (b==0 && a>=3 && a<=9)) c=255;
        h_out(0x4e00|c);
    }
    return gpu_cursor(304,224,1);
}

static int hud(void)
{
    static unsigned int rects[10][7] = {
        {308,238,12,8,0}, {324,238,12,8,0}, {316,230,12,10,0}, {316,244,12,10,0},
        {312,240,8,4,255}, {324,240,8,4,255}, {320,232,4,8,255}, {320,244,4,8,255},
        {300,444,40,24,0}, {304,448,16,16,0}
    };
    static char number[8] = {68,1,192,1,0,255,0,0}; /* (324,448) */
    static unsigned int panel[7] = {12,12,112,24,0};
    static char glyph[8] = {20,0,16,0,0,255,0,0};
    int i;
    rects[9][4] = swatch[brush];
    number[4] = '0'+brush;
    for (i=mouse_active ? 8 : 0; i<10; ++i)
        if (gpu_sys_command(GPU_OP_FILL,2,(char *)rects[i])) return 1;
    if (gpu_sys_command(GPU_OP_CHAR,1,number)) return 1;
    if (show_fps) {
        if (gpu_sys_command(GPU_OP_FILL,2,(char *)panel)) return 1;
        for (i=0; fps_label[i]; ++i) {
            if (fps_label[i]==' ') continue;
            glyph[0] = 20+i*8;
            glyph[4] = fps_label[i];
            if (gpu_sys_command(GPU_OP_CHAR,1,glyph)) return 1;
        }
    }
    return 0;
}

/* The normal WAIT_IDLE deadline depends on the same CTC as the jump.
 * Keep an independent bound and don't flip until the engine has drained. */
static int present_frame(void)
{
    unsigned int left;
    int status, page;
    for (left=20000; left; --left) {
        status = h_in(0x47);
        if (status & 4) { fault = "FIFO error"; return 1; }
        if (status & 2) break;
    }
    if (!left) { fault = "render timeout"; return 1; }
    page = 1-(h_in(0x45)&1);
    if (l80_syscall(45,0,page,0)==-1) { fault = "flip rejected"; return 1; }
    for (left=20000; left; --left)
        if ((h_in(0x45)&3)==page) return 0;
    fault = "flip timeout";
    return 1;
}

static void orient(void)
{
    int s,c,cp;
    s = sine[yaw]; c = sine[(yaw+32)&127];
    cp = sine[pitch+32];
    fz = sine[(pitch+128)&127];
    fx = s*cp/64; fy = c*cp/64;
    camera[0] = px; camera[1] = px >> 8;
    camera[2] = py; camera[3] = py >> 8;
    camera[4] = feet + EYE_OFFSET;
    camera[5] = fx; camera[6] = fy; camera[7] = fz;
    camera[8] = c; camera[9] = -s;
    camera[10] = -s*fz/64; camera[11] = -c*fz/64; camera[12] = cp;
}

static int frame(void)
{
    orient();
    if (gpu_sys_command(VOX, 2, camera)) return 1;
    if (hud()) return 1;
    return present_frame();
}

/* Test the four footprint corners only on the layers the body occupies.
 * A vertical move needs to check only its leading face (delta < one cell). */
static int free_layer(int x, int y, int layer)
{
    int left,right,front,back;
    if (layer < 1 || layer >= 8) return 0;
    left = (x-40)>>8; right = (x+40)>>8;
    front = (layer<<8) + (((y-40)>>8)<<4);
    back = (layer<<8) + (((y+40)>>8)<<4);
    return !world[front+left] && !world[front+right] &&
           !world[back+left] && !world[back+right];
}

static int fits(int x, int y)
{
    int z;
    if (x<296 || x>=3800 || y<296 || y>=3800) return 0;
    for (z=feet>>4; z<=((feet+HEIGHT-1)>>4); ++z)
        if (!free_layer(x,y,z)) return 0;
    return 1;
}

static unsigned int ticks(void)
{
    unsigned int clock[2];
    l80_syscall(3,0,(int)clock,0);
    return clock[0];
}

/* Keep the previous result out of the timed sweep, even on a repeat run. */
static int benchmark(void)
{
    int i;
    unsigned int begin, elapsed, rate;
    show_fps = 0;
    if (frame()) return 1; /* align start to the applied page */
    begin = ticks();
    for (i=0; i<32; ++i) {
        yaw = (yaw+4)&127;
        if (frame()) return 1;
    }
    elapsed = ticks()-begin;
    if (!elapsed) return 1;
    rate = 32000u/elapsed;
    fps_label[4] = rate < 100 ? ' ' : '0'+rate/100;
    fps_label[5] = '0'+(rate/10)%10;
    fps_label[7] = '0'+rate%10;
    show_fps = 1;
    return frame(); /* Publish immediately, before blocking for another key. */
}

/* 50 Hz fixed steps from the kernel clock, independent of render time.
 * Vertical speed in 1/256 block per step. Fractional height is retained. */
static int fraction;
static int physics(void)
{
    static unsigned int idle_polls;
    unsigned int now, elapsed;
    int next, layer;
    now = ticks();
    elapsed = now-last_tick; /* unsigned subtraction also covers tick wrap */
    if (elapsed < 2) {
        if (++idle_polls > 1024) { fault = "jump clock stalled"; return 1; }
        return 0;
    }
    idle_polls = 0;
    /* Avoid unbounded catch-up after a delayed frame or a clock reset. */
    if (elapsed > 12) last_tick = now-12;
    while (airborne && (unsigned int)(now-last_tick) >= 2) {
        last_tick += 2;
        if (velocity > -64) velocity -= 2;
        fraction += velocity;
        next = feet + (fraction >> 4);
        fraction &= 15;
        if (next == feet) continue;
        if (velocity > 0) {
            layer = (next+HEIGHT-1)>>4;
            if (layer != ((feet+HEIGHT-1)>>4) && !free_layer(px,py,layer)) {
                next = (layer<<4)-HEIGHT;
                velocity = fraction = 0;
            }
        } else {
            layer = next>>4;
            if (layer != (feet>>4) && !free_layer(px,py,layer)) {
                next = (layer+1)<<4;
                velocity = fraction = airborne = 0;
            }
        }
        feet = next;
    }
    return 0;
}

/* The PS/2 bit ISR owns HL'/DE'/BC'. Even with -Cc-noaltreg the z88dk
 * long multiply/compare helpers use EXX. Compare only in-range crossings:
 * a <= 20*da and b <= 20*db; orthogonal components of the Q6 forward
 * vector give 20*da*db <= 40960, so unsigned 16-bit products suffice. */
static int first_plane(unsigned int a, unsigned int da, unsigned int b, unsigned int db)
{
    return !db || b>20*db || a*db <= b*da;
}

/* Match the GPU's grid crossings for the centre ray, up to five blocks.
 * Tied axes advance together; the starting cell contains the player. */
static int edit(int place)
{
    int x,y,z,i,j,mx,my,mz,tx,ty,tz,ax,ay,az;
    x = px>>8; y = py>>8; z = (feet+EYE_OFFSET)>>4;
    ax = fx<0 ? -fx : fx; ay = fy<0 ? -fy : fy; az = fz<0 ? -fz : fz;
    tx = px & 255; ty = py & 255; tz = ((feet+EYE_OFFSET)&15)<<4;
    if (fx>=0) tx = 256-tx;
    if (fy>=0) ty = 256-ty;
    if (fz>=0) tz = 256-tz;
    j = -1;
    while (1) {
        mx = ax && tx<=20*ax && first_plane(tx,ax,ty,ay) && first_plane(tx,ax,tz,az);
        my = ay && ty<=20*ay && first_plane(ty,ay,tx,ax) && first_plane(ty,ay,tz,az);
        mz = az && tz<=20*az && first_plane(tz,az,tx,ax) && first_plane(tz,az,ty,ay);
        if (!(mx || my || mz)) break;
        if (mx) { x += fx<0 ? -1 : 1; tx += 256; }
        if (my) { y += fy<0 ? -1 : 1; ty += 256; }
        if (mz) { z += fz<0 ? -1 : 1; tz += 256; }
        if (x<0 || y<0 || z<0 || x>=16 || y>=16 || z>=8) break;
        i = x + (y<<4) + (z<<8);
        if (world[i]) {
            if (place) {
                if (j<256) break;
                world[j] = brush;
                if (fits(px,py)) return commit(j);
                world[j] = 0;
            } else if (i>=256) {
                world[i] = 0;
                return commit(i);
            }
            break;
        }
        j = i;
    }
    return 0;
}

/* Kernel PS/2 arrows and SIO ANSI CSI/SS3 arrows. Q always quits. */
static int key(void)
{
    static int esc;
    int k;
    /* Avoid sccz80's carry-based ternary after a logical OR. */
    if(mouse_active) k=l80_syscall(33,0,0,0)&255;
    else if(airborne) k=l80_syscall(33,0,0,0)&255;
    else k=getchar();
    if (!k) return 0;
    if (k == 27) { esc=1; return 0; }
    if (esc==1 && (k=='[' || k=='O')) { esc=2; return 0; }
    if (esc==2 && k>='A' && k<='D') { esc=0; return 17+k-'A'; }
    esc=0;
    if (k >= 'A' && k <= 'Z') k += 32;
    return k;
}

static int rx,ry;
static int look(void)
{
    int x,y,old;
    rx+=mouse_dx; ry+=mouse_dy;
    x=rx/6; y=ry/6;
    rx-=x*6; ry-=y*6;
    old=pitch;
    yaw=(yaw+x)&127;
    pitch+=y;
    if(pitch>24) pitch=24;
    if(pitch < -24) pitch=-24;
    return x || pitch!=old;
}

int main(void)
{
    int k,dir,dx,dy,err,old_feet,changed,click;
    base_x = base_y = 24;
    px = py = 8*256+128; brush = 5; feet = 16;
    puts("Sunwell: WASD / mouse look / left dig / right build / SPACE jump / Q quit\r\n");
    puts("Generating 64x64 landscape. A x4, then W to follow the trail.\r\n");
    generate_world();
    err = gpu_init() || sync_view();
    if(!err && mouse_open()) err=crosshair();
    if(!err) err=frame();
    while (!err) {
        k = key();
        if (k == 'q') break;
        if(k=='m') {
            mouse_close(); rx=ry=0;
            err=mouse_open() ? crosshair() : gpu_cursor(0,0,0);
            if(!err) err=frame();
            continue;
        }
        changed=click=0;
        if(mouse_active) {
            if(mouse_poll()) {
                changed=look();
                click=mouse_press&3;
            } else if(!mouse_active) { gpu_cursor(0,0,0); changed=1; }
        }
        if (k == 'b' && !airborne) { err = benchmark(); continue; }
        old_feet = feet;
        if (k == ' ' && !airborne) {
            airborne = 1; velocity = 38; fraction = 0;
            last_tick = ticks();
        }
        if (airborne && physics()) { err = 1; break; }
        if (k == 'w' || k == 's' || k == 'a' || k == 'd') {
            dir = yaw;
            if (k == 's') dir += 64;
            if (k == 'a') dir += 96;
            if (k == 'd') dir += 32;
            dx = sine[dir&127]; dy = sine[(dir+32)&127];
            if (dx && fits(px+dx,py)) px += dx;
            if (dy && fits(px,py+dy)) py += dy;
            if (follow()) { err = 1; break; }
        } else if (!mouse_active && (k == 19 || k == 'l')) yaw = (yaw+4)&127;
        else if (!mouse_active && (k == 20 || k == 'j')) yaw = (yaw+124)&127;
        else if (!mouse_active && (k == 17 || k == 'i')) { pitch+=4; if(pitch>24) pitch=24; }
        else if (!mouse_active && (k == 18 || k == 'k')) { pitch-=4; if(pitch < -24) pitch=-24; }
        else if (!mouse_active && (k == 'f' || k == 'g')) err = edit(k == 'g');
        else if (k >= '1' && k <= '7') brush = k-'0';
        else if (!changed && !click && feet == old_feet) continue;
        if(click==1 || click==2) {
            orient();
            err=edit(click==2);
        }
        /* Walking off or digging out a support starts a fall. */
        if (!airborne && feet>16 && free_layer(px,py,(feet-1)>>4)) {
            airborne = 1; velocity = fraction = 0; last_tick = ticks();
        }
        if (!err) err = frame();
    }
    mouse_close();
    if(!err) gpu_cursor(0,0,0);
    if (err) {
        /* Do not re-enter WAIT_IDLE on a failed fence. Text mode is
         * independent of the graphics FIFO on the HDMI host build. */
        l80_syscall(46,0,0,0);
        l80_syscall(35,0,0,0);
        puts("Sunwell: ");
        puts(fault ? fault : "GPU command failed");
        puts("\r\n");
    } else gpu_shutdown();
    return err;
}
