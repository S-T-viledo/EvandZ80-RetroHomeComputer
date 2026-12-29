/* PIXEL3.ZE - RGB332 desktop and Sky Relay. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MOUSE.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int l80_syscall(int,int,int,int);
extern void files(int);

#define fill gpu_fill_rect
#define label gpu_text
#define INK 33
#define PAPER 255
#define SILVER 182
#define GOLD 252
#define NAVY 2

/* 12 x 12 masks at 2x. Zero is the transparent key. */
static char *bot =
    ".....33....."
    ".....1......"
    "..11111111.."
    ".1222222221."
    ".1211111111."
    ".1211411411."
    ".1211111111."
    "..13333331.."
    ".3112222113."
    ".3.122221.3."
    "...11..11..."
    "..111..111..";
static char *star =
    "............"
    ".....11....."
    "....1331...."
    "....1231...."
    "...122331..."
    ".1122233311."
    ".1133333311."
    "...133331..."
    "....1331...."
    "....1331...."
    ".....11....."
    "............";
static char *runner =
    "......33...."
    "......1....."
    "...11111111."
    "..1222222221"
    "..1211111111"
    "..1211411411"
    "..1211111111"
    "...13333331."
    ".3312222113."
    "...122221..."
    ".1111..11..."
    ".11.....111.";
static char *air =
    ".....33....."
    ".....1......"
    "..11111111.."
    ".1222222221."
    ".1211111111."
    ".1211411411."
    "312111111113"
    ".3133333313."
    "...122221..."
    "...111111..."
    "..111..111.."
    "....3..3....";
static char palette[] = {0,INK,PAPER,GOLD,31};
static char pixels[576];
static struct gpu_stream upload;
static int sprite(char *mask, int offset)
{
    int x,y,c;
    char *p;
    p = pixels;
    for (y=0;y<24;++y)
        for (x=0;x<24;++x) {
            c = mask[(y/2)*12+x/2];
            *p++ = c == '.' ? 0 : palette[c-'0'];
        }
    upload.offset_low = offset;
    upload.offset_high = 0;
    upload.pixels = pixels;
    upload.words = 144;
    return gpu_stream(&upload);
}

static int wx[2] = {48,240};
static int wy[2] = {64,180};
static int focus = 1;
static int moving;
static void window(int id)
{
    int x,y,i,u,j;
    x=wx[id];
    y=wy[id];
    fill(x+8,y+8,352,204,INK);
    fill(x,y,352,204,0);
    fill(x+4,y+2,344,200,PAPER);
    fill(x+8,y+6,336,192,SILVER);
    fill(x+8,y+6,336,22,id==focus ? NAVY : 73);
    fill(x+12,y+9,16,16,SILVER);
    fill(x+16,y+16,8,2,0);
    label(x+40,y+9,id ? "Accessories" : "Main",PAPER);
    label(x+296,y+9,"v  ^",PAPER);
    label(x+16,y+32,"File   Options   Window   Help",0);
    fill(x+8,y+52,336,142,0);
    fill(x+12,y+54,328,138,PAPER);
    for(i=0;i<3;++i) {
        u=x+40+i*104;
        if (!id) {
            fill(u,y+84,24,8,INK);
            fill(u,y+90,48,30,INK);
            fill(u+4,y+86,16,6,GOLD);
            fill(u+4,y+92,40,26,GOLD);
            fill(u+4,y+96,40,2,PAPER);
        } else if (!i) {
            fill(u,y+80,40,40,INK);
            fill(u+4,y+84,32,32,23);
            gpu_blit_keyed(u+8,y+88,24,24,0,0,0);
        } else if (i==1) {
            fill(u,y+80,36,40,0);
            fill(u+4,y+82,28,36,254);
            for (j=0;j<4;++j) fill(u+8,y+90+j*6,20,1,NAVY);

        } else {
            fill(u,y+80,40,40,INK);
            fill(u+4,y+84,32,32,PAPER);
            gpu_line(u+20,y+100,u+20,y+88,0);
            gpu_line(u+20,y+100,u+30,y+105,224);
        }
    }
    label(x+40,y+130,id ? "Relay        Notes        Clock" :
                             "Files        Setup        Fonts",0);
    if (id==focus) {
        fill(x+32,y+130,64,16,NAVY);
        label(x+40,y+130,id ? "Relay" : "Files",PAPER);
        if (moving) label(x+128,y+164,"[ MOVING ]",NAVY);
    }
}

static void desktop(void)
{
    gpu_clear(18);
    fill(0,0,640,28,SILVER);
    label(12,6,"Pixel Desk   F Files   G Game   L Legacy   B FPS   C Clip",0);
    label(516,6,"Z80  /  332",0);
    window(1-focus);
    window(focus);
    fill(0,450,640,30,SILVER);
    label(12,457,mouse_active ? "Left Drag / Open    Right Cycle    1 CF    2 SD    Q Quit" :
          "Arrows Move   Home/J Click   End/K Cycle   Space Grab   M Mouse   Q Quit",0);
}

/* Islands use half-open world coordinates. The hero stands at (px+12,py+24). */
static int top[] = {384,332,292,352,304,256,316,272};
static int px,py,dx,dy,ground,won,score;
static char taken[8];
static int last_cam[2], old_x[2], old_y[2], old_score[2], page;
static int collected,checkpoint,falls,fast;
static void reset_game(void)
{
    int i;
    px=40; py=360; dx=dy=won=score=0; ground=1;
    checkpoint=falls=0;
    last_cam[0]=last_cam[1]=-1;
    for(i=0;i<8;++i) taken[i]=0;
}

static void step(int key)
{
    int i,x,y,feet;
    if (key=='r') { reset_game(); return; }
    if (won) return;
    if (key=='d') dx=8;
    if (key=='a') dx=-8;
    if (key=='s') dx=0;
    if ((key==' ' || key=='w') && ground) dy=-22;
    px+=dx;
    if (px<0) px=0;
    if (px>2260) px=2260;
    feet=py+24;
    dy+=2;
    py+=dy;
    ground=0;
    for(i=0;i<8;++i) {
        x=i*288;
        y=top[i];
        if (px+24>x && px<x+224 && feet<=y && py+24>=y) {
            py=y-24; dy=0; ground=1;
        }
        if (!taken[i] && px>x+76 && px<x+124 && py>y-76 && py<y-4) {
            taken[i]=1; ++score; collected=i;
        }
    }
    if(ground && px>=1152) checkpoint=1;
    if(py>=456) {
        if(!fast) reset_game();
        else {
            if(falls<99) ++falls;
            px=checkpoint ? 1192 : 40;
            py=checkpoint ? 280 : 360;
            dx=dy=0; ground=1;
            last_cam[0]=last_cam[1]=-1;
        }
    }
    if(ground && px>=2184) won=1;
}

/* All scenery scrolls in four-pixel increments. Clip before calling lib80. */
static void strip(int x,int y,int w,int h,int c)
{
    if(x<0) { w+=x; x=0; }
    if(w>0 && x<640) fill(x,y,w,h,c);
}

static void game(void)
{
    int i,x,y,cam;
    cam=px-224;
    if(cam<0) cam=0;
    if(cam>1664) cam=1664;
    gpu_clear(87);
    fill(0,212,640,268,123);
    fill(520,66,56,52,254);
    for(i=0;i<8;++i) {
        x=i*212-cam/2;
        y=100+(i&1)*44;
        strip(x,y,104,14,PAPER);
        strip(x+20,y-14,48,14,PAPER);
        strip(x+40,248,120,232,78);
        strip(x+64,224,72,24,78);
    }
    fill(0,418,640,62,10);
    fill(0,418,640,4,31);
    for(i=0;i<8;++i) {
        x=i*288-cam;
        y=top[i];
        if(x<=-224 || x>=640) continue;
        strip(x,y,224,480-y,INK);
        strip(x+8,y+16,208,464-y,69);
        strip(x,y,224,8,156);
        strip(x,y+8,224,8,20);
        if(!taken[i] && x+100>=0 && x+124<=640)
            gpu_blit_keyed(x+100,y-44,24,24,576,0,0);
    }
    x=2200-cam;
    strip(x,176,4,96,INK);
    strip(x+4,176,40,26,233);
    gpu_blit_keyed(px-cam,py,24,24,0,0,0);
    fill(0,0,640,32,INK);
    label(12,8,"SKY RELAY     /8    A/D Run  S Stop  Space Jump  R Reset  Q Desk",PAPER);
    gpu_char(116,8,'0'+score,GOLD);
    if(won) {
        fill(188,128,264,56,INK);
        label(208,148,"RELAY ONLINE!   R Play again",GOLD);
    }
}

/* Each page is a 640-pixel circular cache of world columns. */

static int ring(int x)
{
    while(x>=640) x-=640;
    return x;
}

/* Pre-clipped, aligned spans on the hot path. sccz80 stores 16-bit ints
   little endian, matching the first eight bytes of a FILL packet. */
extern int gpu_sys_command(int,int,char *);
static struct {
    int x,y,w,h;
    unsigned char color,pad[4];
} span;
static void paint(int x,int y,int w,int h,int color)
{
    span.x=x; span.y=y; span.w=w; span.h=h; span.color=color;
    gpu_sys_command(GPU_OP_FILL,2,(char *)&span);
}

/* Rebuild one contiguous section of the physical page. */
static void band(int world,int x,int w)
{
    int i,l,r,y,a,b;
    i=world/288;
    paint(x,112,w,306,39);
    for(a=(x+63)&~63;a<x+w;a+=64) {
        y=124+((a>>1)%101);
        paint(a,y,4,2,151);
    }
    if(i==0 || world+w>i*288+224) {
        paint(x,374,w,44,71);
        paint(x,398,w,20,107);
    }
    for(;i<8 && i*288<world+w;++i) {
        l=i*288-world+x;
        r=l+224;
        y=top[i];
        a=l<x ? x : l;
        b=r>x+w ? x+w : r;
        if(b>a) {
            paint(a,y,b-a,418-y,34);
            paint(a,y,b-a,13,18);
            paint(a,y,b-a,5,i==4 ? GOLD : 127);
            paint(a,y+16,b-a,3,71);
            /* Lit windows are anchored to world columns across both seams. */
            for(a=(a+15)&~15; a<b; a+=16) {
                if(a+4<=b) paint(a,y+24,4,7,((a-l)&16) ? 79 : 249);
            }
        }
        if(!taken[i] && l+100<x+w && l+124>x) {
            gpu_clip(x,112,x+w,418);
            gpu_sprite(l+100,y-44,24,24,576,0,0);
            gpu_clip(0,0,640,480);
        }
        if(i==7 && x+w>l+184) {
            a=l+184;
            if(a>=x && a<x+w) fill(a,176,4,96,INK);
            a+=4;
            if(a<x) a=x;
            b=l+228;
            if(b>x+w) b=x+w;
            if(b>a) fill(a,176,b-a,26,233);
        }
    }
}

static void repair(int world,int w)
{
    int x;
    x=ring(world);
    if(x+w>640) {
        band(world,x,640-x);
        band(world+640-x,0,w+x-640);
    } else band(world,x,w);
}

static void night(void)
{
    int i,x,y;
    gpu_clear(39);
    fill(0,0,640,46,2);
    fill(0,46,640,31,3);
    fill(0,77,640,14,35);
    for(i=0;i<27;++i) {
        x=(i*92+24)%640;
        y=10+(i*37)%78;
        fill(x,y,4,2,i&1 ? 151 : PAPER);
        if(!(i&3) && x>4 && x<632) {
            fill(x-4,y,12,2,151);
            fill(x,y-4,4,10,PAPER);
        }
    }
    fill(488,22,32,64,254);
    fill(480,28,48,52,254);
    fill(472,38,64,32,254);
    fill(476,32,56,44,254);
    fill(516,36,8,8,250);
    fill(504,58,12,6,250);
    for(i=0;i<3;++i) {
        x=32+i*212; y=66+(i&1)*17;
        fill(x,y,144,10,79);
        fill(x+32,y-10,76,13,79);
        fill(x+52,y-18,40,12,79);
        fill(x+12,y+10,108,4,43);
        fill(x+52,y-18,40,3,151);
    }
    fill(0,418,640,62,1);
    fill(0,418,640,7,19);
    fill(0,418,640,2,127);
    for(i=0;i<640;i+=80) fill(i+8,432,40,3,15);
}

static void hud(void)
{
    int i;
    fill(16,444,608,28,34);
    label(28,450,"SKY RELAY",PAPER);
    label(132,450,"STARS   /8",GOLD);
    gpu_char(188,450,'0'+score,GOLD);
    for(i=0;i<8;++i) fill(240+16*i,454,12,8,taken[i] ? GOLD : 73);
    label(396,450,"FALLS",PAPER);
    gpu_char(448,450,'0'+falls/10,127);
    gpu_char(456,450,'0'+falls%10,127);
    label(496,450,checkpoint ? "BEACON ON" : "BEACON OFF",checkpoint ? GOLD : 151);
}

static void fast_game(void)
{
    int cam,prev,x,i,u,pose;
    cam=px-224;
    if(cam<0) cam=0;
    if(cam>1664) cam=1664;
    prev=last_cam[page];
    if(prev<0) {
        night();
        hud();
        repair(cam,640);
    } else {
        /* Restore the previous bot on this page, then refresh exposed columns.
           Above the platforms a single small erase is sufficient. */
        x=ring(old_x[page]);
        i=old_x[page]/288;
        u=old_x[page]-i*288;
        if(x<=616 && old_y[page]+24<=374 && old_y[page]+24<=top[i] &&
            (old_y[page]>=228 || ((x+63)&~63)>=x+24) && u<=200 &&
            (u<=76 || u>=124 || taken[i]) && (i!=7 || u<=160))
            paint(x,old_y[page],24,24,39);
        else {
            repair(old_x[page],24);
        }
        if(old_score[page]!=score+checkpoint*16) {
            if((old_score[page]&15)!=score) repair(collected*288+100,24);
            hud();
        }
        if(cam>prev) repair(prev+640,cam-prev);
        if(cam<prev) repair(cam,prev-cam);
    }
    last_cam[page]=cam;
    old_x[page]=px; old_y[page]=py; old_score[page]=score+checkpoint*16;
    x=ring(px);
    pose=0;
    if(!ground) pose=1728;
    else if(dx && (px&16)) pose=1152;
    gpu_sprite(x,py,24,24,pose,0,0);
    if(x>616) gpu_sprite(x-640,py,24,24,pose,0,0);
    gpu_scroll(ring(cam),0);
    if(won) {
        /* Camera stops at 1664, so screen x=296 is physical x=40. */
        fill(16,120,272,48,INK);
        label(32,136,score==8 ? "PERFECT   /8     R Play again" : "ONLINE!   /8     R Play again",GOLD);
        gpu_char(104,136,'0'+score,GOLD);
    }
}

static unsigned int ticks(void)
{
    static unsigned int value[2];
    l80_syscall(3,0,(int)value,0);
    return value[0];
}

static void rate(int y,unsigned int elapsed)
{
    unsigned int n;
    n=elapsed ? 48000U/elapsed : 0;
    gpu_char(340,y,'0'+n/100,GOLD);
    gpu_char(348,y,'0'+(n/10)%10,GOLD);
    gpu_char(356,y,'.',GOLD);
    gpu_char(364,y,'0'+n%10,GOLD);
    label(380,y,"FPS",PAPER);
}

static void flip(void)
{
    gpu_present();
    page=1-page;
}

static void benchmark(void)
{
    int pass,i;
    unsigned int begin,results[2];
    for(pass=0;pass<2;++pass) {
        fast=pass;
        reset_game();
        px=352; py=308; dx=8;
        for(i=0;i<50;++i) {
            if(i==2) begin=ticks();
            step(px==456 ? ' ' : 0);
            if(pass) fast_game();
            else { gpu_scroll(0,0); game(); }
            flip();
        }
        results[pass]=ticks()-begin;
    }
    gpu_scroll(0,0);
    gpu_clear(INK);
    label(172,144,"SKY RELAY    /    48 PRESENTS",PAPER);
    label(172,194,"FULL REDRAW",PAPER);
    label(172,226,"RING SCROLL",PAPER);
    rate(194,results[0]); rate(226,results[1]);
    label(172,302,"Press any key to return",31);
    flip();
    getchar();
}

/* Reference viewport and deliberately unaligned cuts through four edges. */
static void chart(void)
{
    int i;
    gpu_clear(INK);
    fill(120,112,400,256,18);
    for(i=0;i<400;i+=40) fill(120+i,112,20,256,14);
    label(144,56,"SPRITE CLIP    /    STRIDE 24    /    KEY 00",PAPER);
    gpu_clip(120,112,520,368);
    for(i=0;i<5;++i) {
        gpu_sprite(101+4*i,140+40*i,24,24,0,0,0);
        gpu_sprite(499+4*i,140+40*i,24,24,0,0,0);
        gpu_sprite(176+64*i,93+4*i,24,24,0,0,0);
        gpu_sprite(176+64*i,347+4*i,24,24,0,0,0);
    }
    gpu_sprite(-32,-32,24,24,0,0,0);
    gpu_sprite(309,226,24,24,0,0,0);
    gpu_clip(0,0,640,480);
    gpu_sprite(-11,-7,24,24,0,0,0);
    gpu_sprite(627,469,24,24,0,0,0);
    label(128,406,"Arrows scroll XY   R reset   Q desk",PAPER);
}

static void clip_test(void)
{
    int x,y,k;
    x=y=0;
    for(k=0;k<2;++k) { gpu_scroll(0,0); chart(); flip(); }
    for(;;) {
        k=getchar();
        if(k=='q' || k=='Q') return;
        if(k==17 || k=='w') y=y ? y-1 : 479;
        if(k==18 || k=='s') y=y==479 ? 0 : y+1;
        if(k==19 || k=='d') x=x==636 ? 0 : x+4;
        if(k==20 || k=='a') x=x ? x-4 : 636;
        if(k=='r') x=y=0;
        gpu_scroll(x,y);
        flip();
    }
}

extern int h_out(unsigned int) __z88dk_fastcall;
int cx=304,cy=192;
static int dragging,grabx,graby;
static int clamp(int x,int hi)
{
    return x<0 ? 0 : (x>hi ? hi : x);
}

/* Move the hardware overlay without redrawing a static window. */
int desk_input(void)
{
    int k;
    for(;;) {
        if(!mouse_active) return getchar();
        k=l80_syscall(33,0,0,0)&255;
        if(k) return k;
        if(!mouse_poll()) {
            if(!mouse_active) return 259;
            continue;
        }
        if(mouse_dx || mouse_dy) {
            cx=clamp(cx+mouse_dx,639);
            cy=clamp(cy-mouse_dy,479);
            gpu_cursor(cx,cy,1);
        }
        if(mouse_press&1) return 256;
        if(mouse_press&2) return 257;
        if(dragging) return 258;
    }
}
static void pointer(void)
{
    int x,y,c;
    h_out(0x4f00);
    for(y=0;y<32;++y) for(x=0;x<32;++x) {
        c=0;
        if(y<19 && x<=y/2) c=(!x || x==y/2 || y==18) ? INK : PAPER;
        h_out(0x4e00|c);
    }
}

static int hit(int id)
{
    return cx>=wx[id] && cx<wx[id]+352 && cy>=wy[id] && cy<wy[id]+204;
}

static int desktop_input(void)
{
    int k,x,y;
    for(;;) {
        k=desk_input();
        if(k==259) { moving=dragging=0; return 259; }
        if(k==257) { dragging=0; return 'k'; }
        if(k==256) {
            moving=dragging=0;
            if(cy<28) {
                if(cx>=108 && cx<188) return 'f';
                if(cx>=188 && cx<260) return 'g';
                if(cx>=260 && cx<348) return 'l';
                if(cx>=348 && cx<412) return 'b';
                if(cx>=412 && cx<480) return 'c';
            }
            if(!hit(focus) && hit(1-focus)) focus=1-focus;
            if(!hit(focus)) continue;
            x=cx-wx[focus]; y=cy-wy[focus];
            if(y<28) { dragging=1; grabx=x; graby=y; }
            if(x>=24 && x<104 && y>=68 && y<150) return focus ? 'g' : 'f';
            return 259;
        }
        if(k==258) {
            x=clamp(cx-grabx,280)&~3;
            y=clamp(cy-graby-32,204)+32;
            if(!(mouse_down&1)) dragging=0;
            if(x==wx[focus] && y==wy[focus]) continue;
            wx[focus]=x; wy[focus]=y;
            return 259;
        }
        dragging=0;
        return k;
    }
}

static int mouse_key(int k)
{
    int x,y,u,v;
    if(k==21 || k=='j') {
        if(moving) moving=0;
        else {
            if(!hit(focus) && hit(1-focus)) focus=1-focus;
            if(hit(focus) && cy<wy[focus]+28) moving=1;
        }
        return 1;
    }
    if(k==22 || k=='k') { moving=0; focus=1-focus; return 1; }
    u=v=0;
    if(k==17 || k=='w') v=-12;
    if(k==18 || k=='s') v=12;
    if(k==19 || k=='d') u=16;
    if(k==20 || k=='a') u=-16;
    x=cx+u; y=cy+v;
    if(x<0 || x>639 || (moving && (wx[focus]+u<0 || wx[focus]+u>280))) u=0;
    if(y<0 || y>479 || (moving && (wy[focus]+v<32 || wy[focus]+v>236))) v=0;
    cx+=u; cy+=v;
    if(moving) { wx[focus]+=u; wy[focus]+=v; }
    return moving;
}

int main(void)
{
    int key,play;
    if(gpu_init()) return 1;
    if(sprite(bot,0) || sprite(star,576) || sprite(runner,1152) || sprite(air,1728)) {
        gpu_shutdown();
        puts("Sprite upload failed");
        return 1;
    }
    pointer();
    mouse_open();
    play=0;
    for(;;) {
        if(play==1) fast_game();
        else if(play==2) { gpu_scroll(0,0); game(); }
        else {
            gpu_scroll(0,0);
            desktop();
            gpu_cursor(cx,cy,1);
        }
        flip();
        if(play && !won && (dx || !ground))
            key=l80_syscall(33,0,0,0)&255;
        else key=play ? getchar() : desktop_input();
        if(play) {
            if(key>='A' && key<='Z') key+=32;
            if(key=='q') play=0;
            else step(key);
            continue;
        }
        for(;;) {
            if(key==259) break;
            if(key=='m' || key=='M') { mouse_close(); mouse_open(); break; }
            if(key>='A' && key<='Z') key+=32;
            if(key=='q') {
                mouse_close();
                gpu_cursor(0,0,0);
                gpu_shutdown();
                return 0;
            }
            if(key=='f' || key=='1' || key=='2' ||
               ((key==21 || key=='j') && !moving && !focus &&
                cx>=wx[0]+24 && cx<wx[0]+104 && cy>=wy[0]+68 && cy<wy[0]+150)) {
                gpu_cursor(cx,cy,mouse_active);
                files(key=='2');
                break;
            }
            if(key=='b' || key=='g' || key=='l' || key=='c') {
                gpu_cursor(0,0,0);
                if(key=='b') benchmark();
                else if(key=='c') clip_test();
                else { play=key=='g' ? 1 : 2; fast=play==1; reset_game(); }
                break;
            }
            if(key==9 || key=='t') { focus=1-focus; moving=0; break; }
            if(key==' ') { moving=!moving; break; }
            if(mouse_key(key)) break;
            gpu_cursor(cx,cy,1);
            key=desktop_input();
        }
    }
}
