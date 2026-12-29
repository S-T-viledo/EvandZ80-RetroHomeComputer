/* Astra - Sunwell Z80 / RGB332. Positions and step velocities in eighths
   of a pixel. Resting balls wake when a support merges. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MOUSE.H"
extern int l80_syscall(int,int,int,int);
extern int radius[];
extern unsigned int low[];
extern unsigned char bank[],runs[];
#define MAXBALLS 72
#define WIDTH 288
#define FLOOR 464
#define LIMIT 70
#define INK 68
#define PAPER 254
#define FIELD 250
#define RED 228
#define PLAY 0
#define PAUSE 1
#define LOST 2
#define WON 3
char *names[]={"Qwen3 0.6B","Llama 4 Scout","Claude Haiku 4.5",
 "Gemini 2.5 Flash","DeepSeek R1","Grok 4","Claude Sonnet 4.5",
 "GPT-5","Gemini 3 Pro","GPT-5.6 Sol","GPT-6.3 Astra"};
char *messages[]={"","PAUSED  /  P TO RESUME","GAME OVER  /  R TO RETRY","ASTRA!  /  P TO CONTINUE"};
struct gpu_stream req;
char pixels[256];
int upload(void){
    unsigned char *p;
    int n,c,k;
    p=runs;k=0;
    req.pixels=pixels;
    req.offset_low=req.offset_high=0;
    while((n=*p++)!=0){
        c=*p++;
        while(n--){
            pixels[k++]=c;
            if(k==256){
                req.words=64;
                if(gpu_stream(&req))return 1;
                req.offset_low+=256;
                if(!req.offset_low)req.offset_high++;
                k=0;
            }
        }
    }
    if(!k)return 0;
    req.words=k>>2;
    return gpu_stream(&req);
}
/* The playfield already clips each sprite. Assemble the GPU packet
   once, retaining the driver FIFO backpressure and page-flip handling. */
extern int gpu_sys_command(int,int,char *);
unsigned int packet[7];
void sprite(int x,int y,int v){
    packet[0]=x;packet[1]=y;
    packet[2]=packet[3]=v>=11?24:radius[v]*2;
    packet[4]=low[v];packet[5]=bank[v];
    gpu_sys_command(GPU_OP_BLIT_T,2,(char *)packet);
}
void backdrop(void){
    int i;
    packet[0]=16;packet[1]=76;packet[2]=288;packet[3]=396;
    packet[4]=FIELD;packet[5]=0;
    gpu_sys_command(GPU_OP_FILL,2,(char *)packet);
    packet[1]=8;packet[3]=68;packet[4]=PAPER;
    gpu_sys_command(GPU_OP_FILL,2,(char *)packet);
    packet[1]=76;packet[2]=16;packet[3]=3;packet[4]=RED;
    for(i=16;i<304;i+=24){
        packet[0]=i;
        gpu_sys_command(GPU_OP_FILL,2,(char *)packet);
    }
}
int x[MAXBALLS],y[MAXBALLS],vx[MAXBALLS],vy[MAXBALLS];
int level[MAXBALLS],rad[MAXBALLS],awake[MAXBALLS];
int hud,active;
int rest[MAXBALLS],supported[MAXBALLS];
int count,aim,current,nextball,state,delay,warning,won;
unsigned int score,best,seed;
unsigned int clock100(void){
    unsigned int t[2];
    l80_syscall(3,0,(int)t,0);
    return t[0];
}
int clamp(int a,int lo,int hi){
    if(a<lo)return lo;
    if(a>hi)return hi;
    return a;
}
void reset(void){
    count=score=state=delay=warning=won=0;
    active=0;hud=2;aim=144;current=nextball=2;
    seed=clock100()|1;
}
void drop(void){
    int i,r;
    if(state || delay || count>=MAXBALLS)return;
    i=count++;
    r=rad[i]=radius[current];
    level[i]=current;
    x[i]=clamp(aim,r,WIDTH-r)<<3;y[i]=34<<3;rest[i]=0;
    vx[i]=vy[i]=0;awake[i]=1;
    current=nextball;
    seed^=seed<<7;seed^=seed>>9;seed^=seed<<8;
    nextball=seed&3;
    delay=9;hud=2;active=1;
}
void fuse(int i,int j){
    int k,v,reach;
    /* Wake neighbours of both disappearing supports, not the entire pile. */
    for(k=0;k<count;k++){
        reach=(rad[k]+rad[i]+6)<<3;
        if(((x[k]-x[i])<reach && (x[i]-x[k])<reach &&
            (y[k]-y[i])<reach && (y[i]-y[k])<reach) ||
           ((x[k]-x[j])<reach && (x[j]-x[k])<reach &&
            (y[k]-y[j])<reach && (y[j]-y[k])<reach)){
            awake[k]=1;rest[k]=0;
        }
    }
    hud=2;v=++level[i];rad[i]=radius[v];
    score+=1<<v;
    if(score>best)best=score;
    if(v==10 && !won){state=WON;won=1;}
    x[i]=(x[i]+x[j])>>1;y[i]=(y[i]+y[j])>>1;
    vx[i]=(vx[i]+vx[j])/2;vy[i]=(vy[i]+vy[j])/2;
    k=--count;
    if(j!=k){
        x[j]=x[k];y[j]=y[k];vx[j]=vx[k];vy[j]=vy[k];
        level[j]=level[k];rad[j]=rad[k];
        awake[j]=awake[k];rest[j]=0;supported[j]=supported[k];
    }

}
/* Unsigned squared distances fit in 16 bits after the box test. */
int root16(unsigned int n){
    unsigned int bit,a;
    bit=16384;a=0;
    while(bit){
        if(n>=a+bit){n-=a+bit;a=(a>>1)+bit;}
        else a>>=1;
        bit>>=2;
    }
    return a;
}
/* Q3 positions and velocities. The normal uses five fractional bits.
   Inverse masses are proportional to 1 / radius squared, scaled to
   keep all intermediate products within a signed 16-bit register. */
int mass[]={2,4,6,10,15,21,30,42,56,77,103};

int blocked[MAXBALLS],again;
int anchorX[MAXBALLS],anchorY[MAXBALLS],braces[MAXBALLS];
int magnitude(int a){return a<0?-a:a;}
void bounds(int i){
    int r,b;
    r=rad[i]<<3;
    b=(WIDTH<<3)-r;
    if(x[i]<r){x[i]=r;if(vx[i]<0)vx[i]=-vx[i]/5;}
    if(x[i]>b){x[i]=b;if(vx[i]>0)vx[i]=-vx[i]/5;}
    b=(FLOOR<<3)-r;
    if(y[i]>=b){
        y[i]=b;supported[i]=3;
        if(vy[i]>0)vy[i]=vy[i]>30?-vy[i]/6:0;
    }
}
/* Return 1 when a merge invalidates the pair indices. */
int contact(int i,int j,int dx,int dy,int s){
    int fixed,d,nx,ny,depth,closing,ma,mb,total,f,g,ax,ay,bx,by;
    unsigned int dd;
    dd=(unsigned int)dx*dx+(unsigned int)dy*dy;
    if(dd>(unsigned int)s*s)return 0;
    if(level[i]==level[j] && level[i]<10){fuse(i,j);return 1;}
    d=root16(dd);
    if(!d){nx=0;ny=i<j?32:-32;}
    else{
        nx=dx*32/d;ny=dy*32/d;
    }
    /* A supported lower ball can roll, but the floor cancels the
       downward component. Pass that correction up the contact chain. */
    fixed=0;
    if(ny< -8 && supported[j])fixed=1;
    if(ny>8 && supported[i])fixed=2;
    /* 1: rolls left, 2: rolls right, 3: balanced. A single
       off-centre contact is never sufficient for sleeping. */
    if(nx>24){blocked[i]|=1;blocked[j]|=2;}
    if(nx< -24){blocked[i]|=2;blocked[j]|=1;}
    if(ny< -8)supported[i]|=dx<0?1:(dx>0?2:3);
    if(ny>8)supported[j]|=dx<0?2:(dx>0?1:3);
    ma=mass[level[i]];mb=mass[level[j]];total=ma+mb;
    /* Position projection is independent of rebound. Measure penetration
       with the subpixel separation, not the rounded integer distance. */
    depth=(s<<3)-(((x[i]-x[j])/2)*nx/16+((y[i]-y[j])/2)*ny/16);
    depth=clamp(depth-3,0,128);
    closing=((vx[j]-vx[i])*nx+(vy[j]-vy[i])*ny)/32;
    /* A resting contact absorbs small corrections. Do not feed gravity
       back into sleeping neighbours as a fresh impulse every tick. */
    if(!awake[j] && closing<=14 && depth<=20 && !(ny>8 && magnitude(vx[i])>3)){
        if(depth>1){x[i]+=nx*depth/32;y[i]+=ny*depth/32;}
        if(closing>0){vx[i]+=nx*closing/32;vy[i]+=ny*closing/32;}
        return 0;
    }
    if(depth<=1 && closing<=0)return 0;
    if(depth>9 || closing>10)again=1;
    if(depth>1){
        f=(depth*mb+(total>>1))/total;
        g=depth-f;
        x[i]+=nx*f/32;x[j]-=nx*g/32;
        if(fixed==1)y[i]+=ny*depth/32;
        else if(fixed==2)y[j]-=ny*depth/32;
        else{y[i]+=ny*f/32;y[j]-=ny*g/32;}
    }
    if(closing>0){
        /* Suppress restitution at resting contacts. */
        if(closing>24)closing+=closing>>3;
        f=(closing*mb+(total>>1))/total;
        g=closing-f;
        ax=nx*f/32;ay=ny*f/32;bx=nx*g/32;by=ny*g/32;
        vx[i]+=ax;vx[j]-=bx;
        if(fixed==1)vy[i]+=ny*closing/32;
        else if(fixed==2)vy[j]-=ny*closing/32;
        else{vy[i]+=ay;vy[j]-=by;}
    }
    if(!awake[j]){
        awake[j]=1;rest[j]=0;
    }

    return 0;
}
/* Conservative 2-pixel bounds. Scan four bytes per ball without calling
   the C arithmetic helpers for every distant pair. Only the candidate
   list is approximate; contact() still checks the exact squared distance. */
unsigned char boxes[MAXBALLS*4],hits[MAXBALLS+1];
void candidates(unsigned int index) __z88dk_fastcall __naked {
#asm
    push ix
    add hl,hl
    add hl,hl
    ld de,_boxes
    add hl,de
    push hl
    pop ix
    ld hl,_boxes
    ld de,_hits
    ld a,(_count)
    ld b,a
    ld c,0
.astra_scan
    ld a,(ix+1)
    cp (hl)
    jr c,astra_skip3
    inc hl
    ld a,(hl)
    cp (ix+0)
    jr c,astra_skip2
    inc hl
    ld a,(ix+3)
    cp (hl)
    jr c,astra_skip1
    inc hl
    ld a,(hl)
    cp (ix+2)
    jr c,astra_next
    ld a,c
    ld (de),a
    inc de
    jr astra_next
.astra_skip3
    inc hl
.astra_skip2
    inc hl
.astra_skip1
    inc hl
.astra_next
    inc hl
    inc c
    djnz astra_scan
    ld a,255
    ld (de),a
    pop ix
    ret
#endasm
}
void makeboxes(void){
    int i,r,a,b;
    unsigned char *t;
    t=boxes;
    for(i=0;i<count;i++){
        r=(rad[i]<<3)+12;
        a=x[i];b=y[i];
        *t++=b<r?0:(b-r)>>4;
        *t++=(b+r)>>4;
        *t++=a<r?0:(a-r)>>4;
        *t++=(a+r)>>4;
    }
}
int dragphase;
/* Two supports can alternate across frames due to 1/8-pixel rounding.
   Remember their directions only while the centre stays in the same
   small neighbourhood. Never lock an unbraced single slope. */
void settle(int i){
    int a,b;
    a=x[i];b=y[i];
    if(magnitude(vx[i])>8 || magnitude(vy[i])>22){
        rest[i]=0;return;
    }
    if(!rest[i] || magnitude(a-anchorX[i])>10 || magnitude(b-anchorY[i])>18){
        anchorX[i]=a;anchorY[i]=b;
        braces[i]=supported[i];rest[i]=1;return;
    }
    braces[i]|=supported[i];
    if(rest[i]<12)rest[i]++;
    if(rest[i]>=8 && supported[i] && braces[i]==3){
        awake[i]=0;vx[i]=vy[i]=0;
        supported[i]=3;
    }
}
void simulate(void){
    unsigned char *hit;
    int i,j,pass,dx,dy,s,top,nearby,xi,yi,ri;
    dragphase^=1;
    if(delay)delay--;
    top=active=again=0;
    for(i=0;i<count;i++){
        if(!awake[i])continue;
        supported[i]=blocked[i]=0;
        vy[i]=clamp(vy[i]+6,-96,96);
        vx[i]=clamp(vx[i],-88,88);
        x[i]+=vx[i];y[i]+=vy[i];
        bounds(i);
    }
    /* Revisit shared supports after the first pass. Sleeping neighbours
       still participate and can receive the impact of a falling ball. */
    for(pass=0;pass<2;pass++){
        if(count>=10)makeboxes();
        nearby=0;
        for(i=0;i<count;i++){
            if(!awake[i])continue;
            xi=x[i];yi=y[i];ri=rad[i];
            if(count>=10){candidates(i);hit=hits;}
            j=-1;
            while(1){
                if(count>=10){j=*hit++;if(j==255)break;}
                else if(++j>=count)break;
                if(i==j || (j<i && awake[j]))continue;
                s=ri+rad[j];
                dy=(yi-y[j]+4)>>3;
                if(dy>s || dy< -s)continue;
                dx=(xi-x[j]+4)>>3;
                if(dx>s || dx< -s)continue;
                if(contact(i,j,dx,dy,s)){
                    for(j=0;j<count;j++)bounds(j);
                    active=1;return;
                }
                nearby=1;xi=x[i];yi=y[i];
            }
        }
        if(!nearby)break;
        for(i=0;i<count;i++)if(awake[i])bounds(i);
        if(!again)break;
    }
    for(i=0;i<count;i++){
        if(awake[i]){
            if(supported[i]){
                if(magnitude(vy[i])<=5 || (supported[i]==3 && vy[i]>0))vy[i]=0;
                /* Resolve the part of gravity lost to integer rounding on
                   shallow slopes. Walls can brace the downhill side. */
                if(supported[i]==1){
                    if((blocked[i]&1) || x[i]<=(rad[i]<<3))supported[i]=3;
                    else if(vx[i]>-6)vx[i]--;
                }else if(supported[i]==2){
                    if((blocked[i]&2) || x[i]>=((WIDTH-rad[i])<<3))supported[i]=3;
                    else if(vx[i]<6)vx[i]++;
                }else if(dragphase){
                    if(vx[i]>0)vx[i]--;
                    else if(vx[i]<0)vx[i]++;
                }
            }
            settle(i);
            if(awake[i])active=1;
        }
        if((!awake[i] || supported[i]) && y[i]<((LIMIT+rad[i])<<3))top=1;
    }
    if(top)warning++;
    else warning=0;
    if(warning>=22 || count==MAXBALLS)state=LOST;
}
void number(int a,unsigned int n){
    char buf[6];
    int i;
    buf[5]=0;
    for(i=4;i>=0;i--){buf[i]='0'+n%10;n/=10;}
    gpu_text(a,44,buf,INK);
}
void panel(void){
    int i,b;
    gpu_clear(PAPER);
    gpu_fill_rect(12,4,296,472,INK);
    gpu_fill_rect(324,8,300,27,INK);
    gpu_text(340,14,"MODEL MERGE   /   GPT-6.3 ASTRA",PAPER);
    gpu_text(336,44,"SCORE",INK);gpu_text(480,44,"BEST",INK);
    gpu_text(336,72,"NEXT",INK);
    gpu_fill_rect(324,104,300,2,INK);
    for(i=0;i<11;i++){
        b=112+27*i;
        sprite(340,b,i+11);
        gpu_text(380,b+4,names[i],INK);
    }
    gpu_fill_rect(324,414,300,2,INK);
    gpu_text(332,424,"< > / A D   AIM     SPACE   DROP",INK);
    gpu_text(332,448,"P   PAUSE    R   RESET    Q   EXIT",INK);
}
void updatehud(void){
    gpu_fill_rect(380,40,96,24,PAPER);
    gpu_fill_rect(520,40,96,24,PAPER);
    number(392,score);number(536,best);
    gpu_fill_rect(380,68,236,32,PAPER);
    sprite(388,68,11+nextball);
    gpu_text(424,72,names[nextball],INK);
}
void paint(void){
    int i,b,r;
    backdrop();
    /* Each display page needs the panel only once per HUD change. */
    if(hud){updatehud();hud--;}
    if(!delay){
        r=radius[current];b=clamp(aim,r,WIDTH-r);
        sprite(16+b-r,42-r,current);
        gpu_line(16+b,83,16+b,106,INK);
    }
    for(i=0;i<count;i++){
        r=rad[i];
        b=(y[i]>>3)-r;
        sprite(16+(x[i]>>3)-r,8+(b<0?0:b),level[i]);
    }
    if(state){
        gpu_fill_rect(32,208,256,48,INK);
        gpu_text(60,224,messages[state],PAPER);
    }
    gpu_present();
}
int main(void){
    int k,dirty,quit;
    if(gpu_init())return 1;
    gpu_clear(PAPER);
    gpu_text(220,224,"LOADING  /  GPT-6.3 ASTRA",INK);
    gpu_present();
    if(upload()){gpu_shutdown();return 2;}
    mouse_open();reset();panel();paint();panel();paint();
    quit=0;
    while(!quit){
        dirty=0;
        if(mouse_poll()){
            if(mouse_dx){aim+=mouse_dx;dirty=1;}
            if(mouse_press&1){drop();dirty=1;}
        }
        k=l80_syscall(33,0,0,0)&255;
        if(k){
            dirty=1;
            if(k>='a' && k<='z')k-=32;
            if(k==27 || k=='Q')quit=1;
            if(k=='R')reset();
            if(k=='P' && state!=LOST)state=state?PLAY:PAUSE;
            if(k==20 || k=='A')aim-=9;
            if(k==19 || k=='D')aim+=9;
            if(k==32 || k==18 || k==13)drop();
        }
        aim=clamp(aim,radius[current],WIDTH-radius[current]);
        if(!state && (active || delay || warning)){simulate();dirty=1;}
        if(dirty)paint();
    }
    mouse_close();gpu_shutdown();return 0;
}

