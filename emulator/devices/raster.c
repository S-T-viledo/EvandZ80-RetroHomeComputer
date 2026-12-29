/* Integer raster kernels. Keep results identical to gpu.py and voxel.py. */
#ifdef _WIN32
#define API __declspec(dllexport)
#else
#define API
#endif
typedef unsigned char byte;
static int smaller(int a,int b) { return a < b ? a : b; }
static int larger(int a,int b) { return a > b ? a : b; }
static int edge(int ax,int ay,int bx,int by,int x,int y) {
    return (bx-ax)*(2*(y-ay)+1) - (by-ay)*(2*(x-ax)+1);
}
static int inclusive(int ax,int ay,int bx,int by) {
    return by < ay || (by == ay && bx > ax);
}
API void triangle(byte *page, byte *depth, const byte *tex, const int *v) {
    int a=v[0], b=v[1], c=v[2], d=v[3], e=v[4], f=v[5];
    int area=2*((c-a)*(f-b)-(d-b)*(e-a));
    if (area <= 0) return;
    int x0=larger(0,smaller(a,smaller(c,e))), x1=smaller(640,larger(a,larger(c,e)));
    int y0=larger(0,smaller(b,smaller(d,f))), y1=smaller(480,larger(b,larger(d,f)));
    int ab=!inclusive(a,b,c,d), bc=!inclusive(c,d,e,f), ca=!inclusive(e,f,a,b);
    for (int y=y0;y<y1;y++) {
        int s=edge(e,f,a,b,x0,y), t=edge(a,b,c,d,x0,y);
        for (int x=x0;x<x1;x++,s+=2*(f-b),t+=2*(b-d)) {
            if (s<ca || t<ab || area-s-t<bc) continue;
            int i=y*640+x, ink=v[6];
            if (v[8]>=0) {
                int u=256*s/area, w=256*t/area;
                int z=((256-u-w)*v[8]+u*v[9]+w*v[10])/256;
                if (z<=depth[i]) continue;
                depth[i]=(byte)z;
            }
            if (v[7]) {
                int addr=16*smaller(15,16*t/area)+smaller(15,16*s/area);
                if (v[7]&2) addr^=255;
                if (tex[addr]) ink=tex[addr];
                else if (v[7]&4) continue;
            }
            page[i]=(byte)ink;
        }
    }
}

/* Python // rounds down even for negative ray components. */
static int coord(int p,int delta,int distance,int speed,int cell) {
    int n=delta*distance;
    return larger(0,smaller(7,(p+(n<0 ? n-speed+1 : n)/speed-256*cell)>>5));
}
static int ray(const byte *map,const byte *lut,int px,int py,int pz,
               int dx,int dy,int dz,int sky) {
    int x=px>>8,y=py>>8,z=pz>>8;
    int sx=dx>=0?1:-1, sy=dy>=0?1:-1, sz=dz>=0?1:-1;
    int ax=dx*sx, ay=dy*sy, az=dz*sz;
    int tx=sx>0?256-(px&255):px&255;
    int ty=sy>0?256-(py&255):py&255;
    int tz=sz>0?256-(pz&255):pz&255;
    if (!(ax|ay|az)) return sky;
    for (;;) {
        int xy=tx*ay-ty*ax, xz=tx*az-tz*ax, yz=ty*az-tz*ay;
        int mx=ax && xy<=0 && xz<=0, my=ay && xy>=0 && yz<=0, mz=az && xz>=0 && yz>=0;
        if (mx) x+=sx;
        if (my) y+=sy;
        if (mz) z+=sz;
        if ((unsigned)x>=16 || (unsigned)y>=16 || (unsigned)z>=8) return sky;
        int mat=map[z*256+y*16+x];
        if (mat) {
            int face=mz?2:mx?1:0, dist=mz?tz:mx?tx:ty, speed=mz?az:mx?ax:ay;
            int u=face==1?coord(py,dy,dist,speed,y):coord(px,dx,dist,speed,x);
            int v=mz?coord(py,dy,dist,speed,y):7-coord(pz,dz,dist,speed,z);
            return lut[((smaller(mat,7)*3+face)*8+v)*8+u];
        }
        if (mx) tx+=256;
        if (my) ty+=256;
        if (mz) tz+=256;
    }
}
API void voxel(byte *page,const byte *map,const byte *lut,const int *v) {
    for (int row=0;row<240;row++) {
        int h=120-row, dz=256*v[5]+h*v[10];
        int sky=dz<-32?111:dz<3040?187:dz<7008?119:79;
        for (int col=0;col<320;col++) {
            int dx=256*v[3]+(col-160)*v[6]+h*v[8];
            int dy=256*v[4]+(col-160)*v[7]+h*v[9];
            int i=row*1280+col*2;
            page[i]=page[i+1]=page[i+640]=page[i+641]=
                (byte)ray(map,lut,v[0],v[1],v[2]*16,dx,dy,dz,sky);
        }
    }
}

/* Staging is a 20-bit circular address space. Sprite pitch may exceed width. */
API void blit(byte *page, const byte *staging, const int *v) {
    int x=v[0],y=v[1],w=v[2],h=v[3],src=v[4],key=v[5],pitch=v[6];
    if ((unsigned)x>=640 || (unsigned)y>=480 || w>640-x || h>480-y) return;
    for (int row=0;row<h;row++) {
        byte *dst=page+640*(y+row)+x;
        for (int col=0;col<w;col++) {
            int pixel=staging[(src+col)&0xfffff];
            if (pixel!=key) dst[col]=(byte)pixel;
        }
        src+=pitch;
    }
}
