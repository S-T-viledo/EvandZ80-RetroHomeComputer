#include "/LIB80/INCLUDE/PSG.H"
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/GAMEDAT.H"
extern int l80_syscall(int,int,int,int);
extern int gpu_sys_command(int,int,char *);
extern unsigned int shapes[];
extern int pages;
#define INK 5
#define WHITE 255
#define ICE 127
#define GOLD 253

unsigned char packed[2304],raw[2176],stream[643];
unsigned int pkt[9];/* Input and output include a 127-byte guard for the final token.
   Reject truncated, zero-length or overlong blocks before submission. */
int unpack(int n) __z88dk_fastcall __naked {
#asm
    ld de,_packed
    add hl,de
    push hl
    ld hl,_packed
    ld de,_raw
.pr_token
    ld a,(hl)
    inc hl
    or a
    jr z,pr_bad
    jp m,pr_repeat
    ld c,a
    ld b,0
    ldir
    jr pr_check
.pr_repeat
    and 127
    jr z,pr_bad
    ld b,a
    ld a,(hl)
    inc hl
.pr_copy
    ld (de),a
    inc de
    djnz pr_copy
.pr_check
    pop bc
    push bc
    or a
    sbc hl,bc
    jr nc,pr_end
    add hl,bc
    push hl
    ld hl,_raw+2048
    or a
    sbc hl,de
    pop hl
    jr c,pr_bad
    jr nz,pr_token
.pr_bad
    pop bc
    ld hl,1
    ret
.pr_end
    pop bc
    ld a,h
    or l
    jr nz,pr_fail
    ld hl,_raw+2048
    sbc hl,de
    ret
.pr_fail
    ld hl,1
    ret
#endasm
}
/* GPU FIFO words carry four pixels and one unused byte. */
void expand(unsigned char *src) __z88dk_fastcall __naked {
#asm
    ld de,_stream+3
    ld a,128
.pr_pack
    ldi
    ldi
    ldi
    ldi
    inc de
    dec a
    jr nz,pr_pack
    ret
#endasm
}
void loading(int n){
    gpu_clear(INK);
    gpu_text(240,200,"S L A G  /  Z 8 0",ICE);
    gpu_text(212,234,"LOADING  /  FOUNDRY",WHITE);
    gpu_fill_rect(192,270,256,4,43);
    if(n)gpu_fill_rect(192,270,((n*64)/pages)*4,4,ICE);
    gpu_present();
}
int upload(void){
    int i,j,n;
    for(i=0;i<pages;i++){
        if(!(i&15))loading(i);
        if(fs_read(packed,2)!=2)return 1;
        n=packed[0]+(packed[1]<<8);
        if(n<=0 || n>2176 || fs_read(packed,n)!=n || unpack(n))return 1;
        for(j=0;j<4;j++){
            stream[0]=0;stream[1]=(i<<3)+(j<<1);stream[2]=i>>5;
            expand(raw+(j<<9));
            if(gpu_sys_command(8,128,(char *)stream))return 1;
        }
    }
    return 0;
}
/* Fixed-length commands: check FREE_HI/FIFO_ERROR before writing
   3 complete FIFO words. The board decodes the low eight port bits. */
void send(int op) __z88dk_fastcall __naked {
#asm
    ld b,l
.pr_send
    in a,(0x47)
    and 0x14
    cp 0x10
    jr nz,rv_room
    ld a,b
    out (0x46),a
    ld a,2
    out (0x46),a
    ld hl,_pkt
    ld c,0x46
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    outi
    ret
.rv_room
    or a
    ret nz
    push bc
    ld b,100
    ld a,44
    rst 8
    pop bc
    ret c
    jr pr_send
#endasm
}
/* sccz80 passes 16-bit arguments left to right. Reverse the five
   words directly into the shared FILL/LINE packet. */
void box(int x,int y,int w,int h,int color) __naked {
#asm
    ld a,4
    jr pr_coords
#endasm
}
void line(int a,int b,int c,int d,int color) __naked {
#asm
    ld a,5
.pr_coords
    ld hl,2
    add hl,sp
    ld de,_pkt+8
    ldi
    ldi
    ld de,_pkt+6
    ldi
    ldi
    ld de,_pkt+4
    ldi
    ldi
    ld de,_pkt+2
    ldi
    ldi
    ld de,_pkt
    ldi
    ldi
    ld b,a
    ld c,2
    jp pr_send
#endasm
}


extern int wave[];
extern unsigned char enemySize[],itemSize[];
#define CLOCK (*(volatile unsigned int *)0xff00)
#define N 13
unsigned char maze[256];
int px,py,angle,dx,dy,rx,ry;
int ox[N],oy[N],life[N],cool[N],kind[N],order[N],z[N],screen[N];
int mode,quit,hp,ammo,reserve,card,score,fire,hurt,reload,frame;
unsigned int seed;
int halfX[7],halfY[7];
/* Visible wall spans, sorted left to right, and endpoint inverse depths. */
int edge[81],wallH[80],spanCount;
int cropLeft,cropRight=640;
int absolute(int a){return a<0?-a:a;}
int rnd(void){
    seed^=seed<<7;seed^=seed>>9;seed^=seed<<8;
    return seed&255;
}
int solid(int x,int y){return maze[(y&240)+(x>>4)];}
void makeMini(void);
void reset(void){
    int i,x,y,t,j;
    seed^=CLOCK;
    if(!seed)seed=1973;
    /* Each odd cell links north or west. Both routes lead to (1,1).
       Extra passages create cycles but never remove a connection. */
    for(i=0;i<256;i++)maze[i]=1+(rnd()&1);
    for(y=1;y<14;y+=2)for(x=1;x<14;x+=2){
        t=y*16+x;maze[t]=0;
        if(x>1 && (y==1 || (rnd()&1)))maze[t-1]=0;
        else if(y>1)maze[t-16]=0;
    }
    for(i=0;i<36;i++){
        x=1+rnd()%13;y=1+rnd()%13;
        if((x|y)&1)maze[y*16+x]=0;
    }
    maze[193]=maze[161]=0;maze[13]=3;
    makeMini();
    px=24;py=216;angle=96;
    for(i=0;i<N;i++){
        do{
            x=24+(rnd()%7)*32;y=24+(rnd()%7)*32;
            if(i==0){x=24;y=152;}
            if(i==12){x=y=216;}
            for(j=0;j<i;j++)if(ox[j]==x && oy[j]==y)break;
        }while(j<i || (x==24 && y>=184) || (i!=12 && x==216 && y==216));
        ox[i]=x;oy[i]=y;life[i]=i<7?3:1;cool[i]=18+i;
        kind[i]=i<7?0:i<10?1:i<12?2:3;
    }
    for(i=0;i<7;i++)halfX[i]=halfY[i]=0;
    hp=100;ammo=16;reserve=64;
    card=score=fire=hurt=reload=frame=0;mode=1;
}
void imageAt(int id,int x,int y){
    unsigned int *s,lo;
    int w,h,hi,skip;
    s=shapes+(id<<2);w=s[0];h=s[1];lo=s[2];hi=s[3];
    if(x>=cropRight||x+w<=cropLeft||y>=480||y<0)return;
    if(x<cropLeft){skip=cropLeft-x;w-=skip;lo+=skip;if(lo<skip)hi++;x=cropLeft;}
    if(x+w>cropRight)w=cropRight-x;
    if(y+h>480)h=480-y;
    pkt[0]=x;pkt[1]=y;pkt[2]=w;pkt[3]=h;
    pkt[4]=lo;pkt[5]=hi|((s[0]>>8)<<4);pkt[6]=s[0]&255;send(18);
}
void camera(void){
    dx=wave[angle+32];dy=wave[angle];

}
/* Native PSG score, 100 Hz kernel clock. Bass, gated pulse, kick,
   noise, cannon, sentry and a separate high countervoice. */
extern int h_out(unsigned int) __z88dk_fastcall;
int bass[]={906,906,762,1017,906,679,762,807};
int riff[]={2,0,1,2,0,3,1,0,2,1,0,3,2,0,1,3};
int melody[]={227,0,0,170,0,190,0,0,0,151,170,0,227,0,0,254,
              0,113,0,135,0,0,151,0,170,0,190,0,0,254,227,0};
int beat,playing,mute,gun,blast,kick,gate,lead;
unsigned int lastTick,phase;
void tone(int ch,int length,int level,int shape){
    if(length)psg_period(ch,length);
    psg_shape(ch,15-level,shape);
}
void audioStop(void){
    psg_silence();playing=gun=blast=kick=gate=lead=0;
}
void musicStep(void){
    int b,r,n;
    b=beat&15;r=bass[beat>>3];n=riff[b];
    if(n)tone(0,n==1?r>>1:n==2?r:(r*3)>>2,4,16);
    else tone(0,0,0,16);
    if((b&3)==2 || b==7){
        tone(1,(r>>2)+(b==7?0:2),2,3);gate=6;
    }
    if(!(b&3)){tone(2,620,6,0);kick=7;}
    n=melody[beat&31];
    if(n && beat>=16){tone(6,n,3,4);lead=10;}
    beat=(beat+1)&63;
}
void audioTick(void){
    unsigned int now,dt;
    if(mode!=1 || mute){
        if(playing)audioStop();
        return;
    }
    now=CLOCK;
    if(!playing){playing=1;beat=0;phase=0;lastTick=now;musicStep();}
    dt=now-lastTick;if(!dt)return;
    lastTick=now;if(dt>50)dt=50;
    if(gun){
        gun-=dt;
        if(gun<=0){gun=0;tone(4,0,0,16);h_out(0x48ff);}
        else{tone(4,1000-gun*48,gun,16);h_out(0x48ff-gun);}
    }
    if(blast){
        blast-=dt;
        if(blast<=0){blast=0;tone(5,0,0,3);}
        else tone(5,76+(16-blast)*23,(blast>>1)+1,3);
    }
    if(kick){
        kick-=dt;
        if(kick<=0){kick=0;tone(2,0,0,0);}
        else tone(2,1000-kick*39,kick,0);
    }
    if(gate){gate-=dt;if(gate<=0){gate=0;tone(1,0,0,3);}}
    if(lead){lead-=dt;if(lead<=0){lead=0;tone(6,0,0,4);}}
    phase+=dt;
    while(phase>=13){phase-=13;musicStep();}
}
void shotSound(void){
    if(mute)return;
    audioTick();gun=12;
    h_out(0x48e4);h_out(0x48f1);tone(4,369,12,16);
}
void attackSound(void){
    if(mute)return;
    audioTick();blast=16;tone(5,76,9,3);
}
/* 2D grid DDA. error is (nextX * |rayY| - nextY * |rayX|).
   Distances are in half units, avoiding a zero on grid boundaries.
   Only the difference is accumulated, bounded by 32 * 725. */
int origin,stepX,stepY,jumpX,jumpY;
int walk(int error) __z88dk_fastcall __naked {
#asm
    push ix
    push hl
    pop ix
    ld hl,(_origin)
    ld de,(_stepX)
    ld bc,(_stepY)
.sg_dda
    ld a,ixh
    or a
    jp p,sg_cross_y
    add hl,de
    ld a,(hl)
    or a
    jr nz,sg_vertical
    push de
    ld de,(_jumpX)
    add ix,de
    pop de
    jr sg_dda
.sg_cross_y
    add hl,bc
    ld a,(hl)
    or a
    jr nz,sg_horizontal
    push bc
    ld bc,(_jumpY)
    add ix,bc
    pop bc
    jr sg_dda
.sg_horizontal
    inc h
.sg_vertical
    ld de,_maze
    or a
    sbc hl,de
    pop ix
    ret
#endasm
}
int leftX,rightX;
int clipY(int y){return y<0?0:y>416?416:y;}
/* Keep the same clockwise winding on the two halves. */
void panel(int a,int b,int c,int d,int color) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld hl,(_leftX)
    ld (_pkt),hl
    ld hl,(_rightX)
    ld (_pkt+4),hl
    ld (_pkt+8),hl
    ld a,(ix+4)
    ld (_pkt+12),a
    ld e,(ix+12)
    ld d,(ix+13)
    call sg_clip
    ld (_pkt+2),hl
    ld e,(ix+10)
    ld d,(ix+11)
    call sg_clip
    ld (_pkt+6),hl
    ld e,(ix+6)
    ld d,(ix+7)
    call sg_clip
    ld (_pkt+10),hl
    ld b,39
    call pr_send
    ld hl,(_pkt+10)
    ld (_pkt+6),hl
    ld hl,(_leftX)
    ld (_pkt+8),hl
    ld e,(ix+8)
    ld d,(ix+9)
    call sg_clip
    ld (_pkt+10),hl
    pop ix
    ld b,39
    jp pr_send
.sg_clip
    ld hl,208
    or a
    sbc hl,de
    bit 7,h
    jr nz,sg_zero
    ld a,h
    or a
    ret z
    dec a
    jr nz,sg_bottom
    ld a,l
    cp 160
    ret c
.sg_bottom
    ld hl,416
    ret
.sg_zero
    ld hl,0
    ret
#endasm
}
int ax,ay,startX,startY,fracX,fracY;
int nextRay(void) __naked {
#asm
    ld hl,(_rx)
    ld de,(_ax)
    add hl,de
    ld (_rx),hl
    ld de,(_startX)
    add hl,de
    ld bc,1
    ld a,(_fracX)
    call sg_axis
    ld (_stepX),bc
    push hl
    push af
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ex de,hl
    ld hl,0
    or a
    sbc hl,de
    ld (_jumpY),hl
    ld hl,(_ry)
    ld de,(_ay)
    add hl,de
    ld (_ry),hl
    ld de,(_startY)
    add hl,de
    ld bc,16
    ld a,(_fracY)
    call sg_axis
    ld (_stepY),bc
    ex de,hl
    pop bc
    pop hl
    push de
    ex de,hl
    call sg_mul5
    pop de
    push hl
    ld a,b
    call sg_mul5
    pop bc
    or a
    sbc hl,bc
    push hl
    ex de,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld (_jumpX),hl
    pop hl
    jp _walk
.sg_axis
    sra h
    rr l
    sra h
    rr l
    sra h
    rr l
    bit 7,h
    jr nz,sg_neg
    neg
    add a,32
    ret
.sg_neg
    push af
    xor a
    sub c
    ld c,a
    dec b
    ex de,hl
    ld hl,0
    or a
    sbc hl,de
    pop af
    ret
.sg_mul5
    rlca
    rlca
    rlca
    ld hl,0
    add hl,hl
    add a,a
    jr nc,sg_skip0
    add hl,de
.sg_skip0
    add hl,hl
    add a,a
    jr nc,sg_skip1
    add hl,de
.sg_skip1
    add hl,hl
    add a,a
    jr nc,sg_skip2
    add hl,de
.sg_skip2
    add hl,hl
    add a,a
    jr nc,sg_skip3
    add hl,de
.sg_skip3
    add hl,hl
    add a,a
    jr nc,sg_skip4
    add hl,de
.sg_skip4
    ret
#endasm
}

/* Horizontal material boundaries live at fixed world heights.
   Split at the actual intersection with the screen before clipping.
   Clamping the vertices first flattens every nearby corner. */
int offset320(int r,int d);
int wallStart,wallEnd;
void layer(int l,int r,int color){
    int x;
    leftX=wallStart;rightX=wallEnd;
    if((l>208 && r<208)||(r>208 && l<208)){
        /* Keep alternate registers reserved for the PS/2 ISR. */
        x=offset320(absolute(208-l),absolute(r-l));
        x=leftX+((unsigned int)x*((rightX-leftX+1)>>2)+40)/80;
        if(x>leftX && x<rightX){
            rightX=x;
            panel(l,208,-l,-208,color);
            leftX=x;rightX=wallEnd;
            panel(208,r,-208,-r,color);
            return;
        }
    }
    panel(l,r,-l,-r,color);
}
void face(int id,int start,int stop,int l,int r){
    int a,b,c,d,m,shade,light,trim;

    wallStart=start;wallEnd=stop;
    m=maze[id&255];
    shade=(id&256)?78:41;
    trim=(id&256)?146:74;
    light=m==3?(card?124:228):(id&256)?240:31;
    /* Never scale the entire texture into the visible fragment.
       These metal courses continue through the screen edges. */
    layer(l,r,5);
    a=l>>3;b=r>>3;
    if(l<242||r<242)layer(l-a,r-b,light);
    if(l<278||r<278)layer(l-2*a,r-2*b,shade);
    c=l>>1;d=r>>1;
    if(c<208||d<208)layer(c,d,5);
    layer(c-(a>>1),d-(b>>1),trim);
    layer(c-a,d-b,shade);
    layer(a+(a>>1),b+(b>>1),5);
    layer(a,b,m==3?light:(id&256)?74:37);
    if(m==3 && stop-start>=48)gpu_text(((start+stop)/2-16)&~3,200,"EXIT",255);
}
int heightAt(int id,int vx,int vy){
    int dist,ray;
    if(id&256){dist=((id&240)-py)*2-1;ray=absolute(vy);}
    else{dist=(((id&15)<<4)-px)*2-1;ray=absolute(vx);}
    if(dist<0)dist=-dist-32;
    return (ray*10+(dist>>1))/dist;
}
/* Skip consecutive rays on a single face without a C call per sample. */
int column;
int span(int previous) __z88dk_fastcall __naked {
#asm
    push iy
    push hl
    pop iy
.sg_span
    ld hl,_column
    inc (hl)
    ld a,(hl)
    cp 80
    jr z,sg_end
    and 15
    jr nz,sg_scan
    push iy
    call _audioTick
    pop iy
.sg_scan
    call _nextRay
    ld a,l
    cp iyl
    jr nz,sg_changed
    ld a,h
    cp iyh
    jr z,sg_span
.sg_changed
    pop iy
    ret
.sg_end
    ld hl,(_rx)
    ld de,(_ax)
    add hl,de
    ld (_rx),hl
    ld hl,(_ry)
    ld de,(_ay)
    add hl,de
    ld (_ry),hl
    ld hl,-1
    pop iy
    ret
#endasm
}
/* Project the actual corner between adjacent ray hits. Keep the DDA
   bracket at silhouettes where the two faces do not share a vertex. */
/* 320*r/d with ten fractional bits. |r| < 2*d for on-screen
   points. Keep the remainder below 32768 throughout the division. */
int offset320(int r,int d) __naked {
#asm
    ld hl,2
    add hl,sp
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ld a,h
    push af
    bit 7,h
    jr z,sg_positive
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
.sg_positive
    ld bc,0
    ld a,11
.sg_fraction
    sla c
    rl b
    or a
    sbc hl,de
    jr nc,sg_one
    add hl,de
    jr sg_shift
.sg_one
    inc c
.sg_shift
    add hl,hl
    dec a
    jr nz,sg_fraction
    ld h,b
    ld l,c
    add hl,hl
    add hl,hl
    add hl,bc
    ld de,8
    add hl,de
    ld b,4
.sg_round
    srl h
    rr l
    djnz sg_round
    pop af
    bit 7,a
    ret z
    ex de,hl
    ld hl,0
    or a
    sbc hl,de
    ret
#endasm
}
int boundary(int old,int next,int x,int vx,int vy){
    int a,b,d,t;
    if(next<0)return 640;
    if((old^next)&256){
        a=(old&256)?next:old;b=(old&256)?old:next;
        a=(a&15)+(vx<0);b=(b>>4&15)+(vy<0);
    }else if(old&256){
        if(absolute(old-next)!=1)return x;
        a=(old>next?old:next)&15;b=((old>>4)&15)+(vy<0);
    }else{
        if(absolute(old-next)!=16)return x;
        b=((old>next?old:next)>>4)&15;a=(old&15)+(vx<0);
    }
    a=a*32-px*2-1;b=b*32-py*2-1;
    d=a*(dx>>4)+b*(dy>>4);
    if(d<=0)return x;
    t=b*(dx>>4)-a*(dy>>4);
    if(absolute(t)>d)return x;
    t=320+offset320(t,d);
    return absolute(t-x)<=4?t:x;
}
int jointH[80];
void walls(void){
    int k,first,last,h1,h2,edgeX,edgeY,end,shared,shift,base,high,n,x,h,group;
    origin=(int)(maze+(py&240)+(px>>4));
    fracX=(px&15)*2+1;fracY=(py&15)*2+1;
    ax=-dy/5;ay=dx/5;
    rx=dx*8-40*ax;ry=dy*8-40*ay;
    startX=(ax>>1)-ax;startY=(ay>>1)-ay;
    group=base=spanCount=first=column=0;
    edgeX=rx>>3;edgeY=ry>>3;
    shared=0;last=nextRay();
    while(last>=0){
        h1=shared?shared:heightAt(last,edgeX,edgeY);
        k=span(last);
        edgeX=(rx-ax)>>3;edgeY=(ry-ay)>>3;
        end=boundary(last,k,column<<3,edgeX,edgeY);
        if(end<=first||end>=640&&k>=0)end=column<<3;
        shift=end-(column<<3);
        edgeX+=((shift*ax)>>6);edgeY+=((shift*ay)>>6);
        h2=heightAt(last,edgeX,edgeY);
        shared=0;
        if(k>=0 && ((last^k)&256)){
            shift=heightAt(k,edgeX,edgeY);
            if(absolute(shift-h2)<=(h2>>4)+2)shared=h2=(h2+shift)>>1;
        }
        if(first==base)high=h1;
        edge[spanCount]=first;
        jointH[spanCount]=h1;
        wallH[spanCount++]=(h1+h2)>>1;
        edge[spanCount]=end;
        /* Continuous plane, independent occlusion intervals for sprites. */
        if(k<0 || ((last^k)&256) || maze[last&255]==3 || maze[k&255]==3 ||
           ((last^k)&((last&256)?240:15))){
            face(last,base,end,high,h2);
            for(n=group;n<spanCount;n++){
                x=edge[n];h=jointH[n];
                if(!x)continue;
                line(x,clipY(208-h),x,clipY(208+h),5);
                if(edge[n+1]-x>4){
                    line(x+1,clipY(208-(h>>1)),x+1,clipY(208+(h>>1)),110);
                    h=h>>2;
                    if(h>5&&h<205){
                        line(x+2,208-h,x+2,210-h,183);
                        line(x+2,206+h,x+2,208+h,183);
                    }
                }
            }
            group=spanCount;base=end;
        }
        last=k;first=end;
    }
}
/* Reuse the same first boundary test for sprites and hitscan. */
int clearPath(int a,int b){
    int u,v,x,y,k;
    if(!a&&!b)return 1;
    origin=(int)(maze+(py&240)+(px>>4));
    x=(px&15)*2+1;y=(py&15)*2+1;
    if(a<0){stepX=-1;u=-a;}else{stepX=1;u=a;x=32-x;}
    if(b<0){stepY=-16;v=-b;}else{stepY=16;v=b;y=32-y;}
    jumpX=v<<5;jumpY=-(u<<5);
    k=walk(x*v-y*u);
    if(k&256)return b<0?(k&240)<((py+b)&240):(k&240)>((py+b)&240);
    return a<0?(k&15)<((px+a)>>4):(k&15)>((px+a)>>4);
}
int visible;
/* Project in 1/64 world units. The sub-tile movement of a sentry
   is shared between both frames of its AI update. */
void project(void){
    int i,a,b,f,r,j,t,u,v;
    u=(dx+4)>>3;v=(dy+4)>>3;
    visible=0;
    for(i=0;i<N;i++)if(life[i]){
        a=ox[i]-px;b=oy[i]-py;
        f=a*u+b*v;r=b*u-a*v;
        if(i<7){
            f+=(halfX[i]*u+halfY[i]*v)>>1;
            r+=(halfY[i]*u-halfX[i]*v)>>1;
        }
        if(f<128||absolute(r)>f+450||absolute(r)>f+(f>>1)||f>16000)continue;
        t=320+offset320(r,f);
        if(t< -104||t>=744)continue;
        screen[i]=t;z[i]=f;
        j=visible++;
        while(j && z[order[j-1]]<f){order[j]=order[j-1];j--;}
        order[j]=i;
    }
}
/* Clip at wall silhouettes instead of discarding a sprite as soon as
   its centre passes behind an edge. Merge adjacent visible runs. */
void billboard(int id,int x,int y,int w,int h,int flash){
    int n,l,r,start;
    start=-1;
    /* Quickly locate the first potentially visible span. */
    n=0;
    while(n+4<spanCount && edge[n+4]<=x)n+=4;
    for(;n<spanCount;n++){
        l=edge[n];r=edge[n+1];
        if(r<=x)continue;
        if(l>=x+w)break;
        if(wallH[n]<=h+1){
            if(start<0)start=l;
        }else if(start>=0){
            cropLeft=start;cropRight=l;
            imageAt(id,x,y);
            if(flash)imageAt(179,x+(w>>1)-32,y+(w>>1)-32);
            start=-1;
        }
    }
    if(start>=0){
        cropLeft=start;cropRight=edge[n];
        imageAt(id,x,y);
        if(flash)imageAt(179,x+(w>>1)-32,y+(w>>1)-32);
    }
    cropLeft=0;cropRight=640;
}
void objects(void){
    int j,i,k,id,w,y,f,h;
    for(j=0;j<visible;j++){
        i=order[j];k=kind[i];f=(z[i]+32)>>6;
        id=k?55+(k-1)*41+itemSize[f]:enemySize[f];
        w=shapes[id<<2];
        h=20480/(z[i]>>3);
        y=208+h-shapes[(id<<2)+1];
        if(y<416)billboard(id,screen[i]-(w>>1),y,w,h,!k&&cool[i]<4);
    }
}

#define RAW_HEAD (*(volatile unsigned char *)0xff14)
unsigned char cursorBit,bitCount,scanByte,odd,releaseKey,extendedKey;
unsigned char pads[2],physical[2];
int held[2],pulse[2],badFrames;
#define OS_ERRORS (*(volatile unsigned char *)0xff18)
void scanKey(int code){
    int p,mask;
    if(code==224){extendedKey=1;return;}
    if(code==240){releaseKey=1;return;}
    p=extendedKey;
    mask=0;
    if(p){
        if(code==117)mask=1;
        if(code==114)mask=2;
        if(code==107)mask=4;
        if(code==116)mask=8;
    }else{
        if(code==29)mask=1;
        if(code==27)mask=2;
        if(code==28)mask=4;
        if(code==35)mask=8;
        if(code==41)mask=16;
        if(code==18)mask=32;
    }
    if(mask){
        physical[p]=1;
        if(releaseKey)pads[p]&=~mask;
        else pads[p]|=mask;
    }
    releaseKey=extendedKey=0;
}
void readPads(void){
    int p,b;
    unsigned char end=RAW_HEAD;
    while(cursorBit!=end){
        b=((volatile unsigned char *)0xfd00)[cursorBit++]&1;
        if(!bitCount){
            if(!b){bitCount=1;odd=scanByte=0;}
        }else if(bitCount<10){
            odd^=b;
            if(bitCount<9)scanByte=(scanByte>>1)|(b<<7);
            bitCount++;
        }else{
            bitCount=0;
            if(b && odd)scanKey(scanByte);
            else {releaseKey=extendedKey=0;badFrames++;}
        }
    }
    for(p=0;p<2;p++)if(physical[p]){
        held[p]=pads[p];pulse[p]=0;
    }
}
int pulseKey,delay,showMap;
void key(int k){
    int m;
    if(k>='a'&&k<='z')k-=32;
    if(k=='Q'||k==27){quit=1;return;}
    if(k=='N'||((k==13||k==32)&&mode!=1&&mode!=2)){reset();return;}
    if(k=='P'){if(mode==1)mode=2;else if(mode==2)mode=1;return;}
    if(k=='B'){mute=!mute;return;}
    if(k=='M'){showMap=!showMap;return;}
    if(k=='R' && mode==1 && !reload && reserve && ammo<16)reload=8;
    if(k>=128&&k<192){held[0]=k-128;physical[0]=0;return;}
    if(k>=192&&k<208){held[1]=k-192;physical[1]=0;return;}
    m=0;
    if(k=='W'||k==17)m=1;
    if(k=='S'||k==18)m=2;
    if(k=='A')m=4;
    if(k=='D')m=8;
    if(k==32)m=16;
    if(k==20)m=64;
    if(k==19)m=128;
    if(m){pulseKey=m;delay=1;}
}
int openAt(int x,int y){
    return !solid(x-3,y-3)&&!solid(x+3,y-3)&&!solid(x-3,y+3)&&!solid(x+3,y+3);
}
void step(void){
    int m,a,b,u,v,i,j,d,t,target,best,r;
    m=held[0]|(held[1]&3)|((held[1]&12)<<4);
    if(delay){delay--;m|=pulseKey;}
    frame++;
    if(m&64)angle=(angle-2)&127;
    if(m&128)angle=(angle+2)&127;
    camera();
    a=(m&1?1:0)-(m&2?1:0);b=(m&8?1:0)-(m&4?1:0);
    u=(a*dx-b*dy)*(m&32?4:2);v=(a*dy+b*dx)*(m&32?4:2);
    u=(u+256)>>9;v=(v+256)>>9;
    if(openAt(px+u,py))px+=u;
    if(openAt(px,py+v))py+=v;
    if(hurt)hurt--;
    if(fire)fire--;
    if(reload && !--reload){
        t=16-ammo;if(t>reserve)t=reserve;
        ammo+=t;reserve-=t;
    }
    for(i=0;i<7;i++)halfX[i]=halfY[i]=0;
    target=-1;best=250;
    for(i=0;i<N;i++)if(life[i]){
        a=ox[i]-px;b=oy[i]-py;d=absolute(a)+absolute(b);
        if(kind[i]){
            if(d<12){
                if(kind[i]==1)reserve+=32;
                if(kind[i]==2){
                    if(hp==100)continue;
                    hp+=40;if(hp>100)hp=100;
                }
                if(kind[i]==3)card=1;
                life[i]=0;
            }
            continue;
        }
        if((m&16)&&!fire&&!reload){
            r=(b*(dx>>3)-a*(dy>>3))>>6;
            t=(a*(dx>>3)+b*(dy>>3))>>6;
            if(t>0 && t<best && absolute(r)<=5 && clearPath(a,b)){best=t;target=i;}
        }
        if(d>120||((i+frame)&1)||!clearPath(a,b))continue;
        if(d>23){
            u=a>0?-1:a<0?1:0;v=b>0?-1:b<0?1:0;
            if(openAt(ox[i]+u,oy[i])){ox[i]+=u;halfX[i]=-u;}
            if(openAt(ox[i],oy[i]+v)){oy[i]+=v;halfY[i]=-v;}
        }
        if(--cool[i]<=0){cool[i]=18;hp-=8;hurt=3;attackSound();}
    }
    if((m&16)&&!fire&&!reload){
        if(!ammo&&reserve)reload=8;
        else{
            if(target>=0&&(ammo||best<=26))if(!--life[target])score++;
            shotSound();fire=ammo?3:6;if(ammo)ammo--;
        }
    }
    if(hp<=0){hp=0;mode=3;}
    else if(card && py<29 && px>=208 && px<224)mode=4;
}
/* Cache the static minimap runs once per layout. */
unsigned char runs[512];
int nruns;
void makeMini(void){
    int x,y,i,j;
    nruns=0;
    for(y=0;y<15;y++){
        for(x=0;x<15;){
            if(!maze[y*16+x]){x++;continue;}
            i=x++;while(x<15&&maze[y*16+x])x++;
            runs[nruns++]=16+i*8;
            runs[nruns++]=16+y*8;
            runs[nruns++]=(x-i)*8;
        }
    }
}
void mini(void){
    int i,j,k,a,x,y,u,v;
    i=16+(px>>1);j=16+(py>>1);
    box(4,4,144,144,5);
    pkt[0]=pkt[1]=pkt[2]=0;
    pkt[3]=8;pkt[4]=74;
#asm
    ld hl,_runs
    ld bc,(_nruns)
    add hl,bc
    ex de,hl
    ld hl,_runs
.sg_map
    ld a,(hl)
    ld (_pkt),a
    inc hl
    ld a,(hl)
    ld (_pkt+2),a
    inc hl
    ld a,(hl)
    ld (_pkt+4),a
    inc hl
    push de
    push hl
    ld b,4
    call pr_send
    pop hl
    pop de
    ld a,l
    cp e
    jr nz,sg_map
    ld a,h
    cp d
    jr nz,sg_map
#endasm
    /* A 12px margin outside the map keeps the arc round at corners. */
    for(k=-16;k<=16;k+=4){
        a=(angle+k)&127;
        x=i+((wave[a+32]*21)>>9);y=j+((wave[a]*21)>>9);

        if(k>-16){
            pkt[0]=i;pkt[1]=j;pkt[2]=u;pkt[3]=v;pkt[4]=x;pkt[5]=y;
            pkt[6]=k==0||k==4?127:27;send(39);
            line(u,v,x,y,127);
        }
        u=x;v=y;
    }
    line(i,j,i+(dx>>6),j+(dy>>6),127);
    box(120,16,8,8,127);
    if(!card)box(120,120,8,8,240);
    i=16+(px>>1);j=16+(py>>1);
    box((i-2)&~3,j-2,8,5,255);

}
void caption(int x,int y,char *text,int color) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld l,(ix+6)
    ld h,(ix+7)
    push hl
    xor a
    ld bc,40
    cpir
    ld a,39
    sub c
    ld e,a
    ld d,0
.rv_hud_word
    inc d
    sub 5
    jr c,rv_hud_room
    jr nz,rv_hud_word
.rv_hud_room
    in a,(0x47)
    bit 2,a
    jr nz,rv_hud_cancel
    bit 4,a
    jr z,rv_hud_room
    ld a,10
    out (0x46),a
    ld a,d
    inc a
    out (0x46),a
    ld a,(ix+10)
    out (0x46),a
    ld a,(ix+11)
    out (0x46),a
    ld a,(ix+8)
    out (0x46),a
    ld a,(ix+9)
    out (0x46),a
    ld a,(ix+4)
    out (0x46),a
    ld a,e
    out (0x46),a
    xor a
    out (0x46),a
    out (0x46),a
    ld a,d
    add a,a
    add a,a
    add a,d
    sub e
    ld d,a
    pop hl
    ld b,e
    ld c,0x46
    otir
    ld a,d
    or a
    jr z,rv_hud_ok
    ld b,a
    xor a
.rv_hud_pad
    out (0x46),a
    djnz rv_hud_pad
.rv_hud_ok
    pop ix
    ret
.rv_hud_cancel
    pop hl
    pop ix
    ret
#endasm
}
void number(int x,int n){
    int a;
    a=0;while(n>=100){a++;n-=100;}
    imageAt(181+a,x,442);
    a=0;while(n>=10){a++;n-=10;}
    imageAt(181+a,x+22,442);imageAt(181+n,x+44,442);
}
void draw(void){
    int i,k;
    camera();
    box(0,0,640,208,5);
    box(0,208,640,208,37);
    for(i=0;i<5;i++){
        k=32+i*36;
        box(320-k,i*37,k*2,10,110);
        box(0,406-i*36,640,3,5);
    }
    audioTick();walls();audioTick();project();objects();
    if(fire>=2)imageAt(179,288,224);
    imageAt(178,216,reload?330:fire?280:272);
    box(308,208,24,2,255);box(320,198,4,21,255);
    if(showMap)mini();
    box(0,416,640,64,INK);box(0,416,640,4,hurt?224:240);
    imageAt(180,0,420);
    number(16,hp);number(120,ammo);number(206,reserve);
    imageAt(181+score,306,442);
    caption(404,442,card?"CARD OK  /  EXIT NE":"GET CARD  /  SOUTH EAST",card?127:253);
    caption(404,459,reload?"RELOADING":!ammo&&!reserve?"MELEE":mute?"B MUTED  M MAP  N NEW  Q EXIT":"B AUDIO  M MAP  N NEW  Q EXIT",127);
    if(mode!=1){
        box(132,124,376,118,5);box(132,124,376,4,253);
        imageAt(mode?190+mode:191,137,132);
        caption(164,192,"WASD MOVE   ARROWS TURN   SPACE FIRE",255);
        caption(164,215,mode==2?"P RESUME":"ENTER START    R RELOAD    SHIFT RUN",127);
    }
    audioTick();gpu_present();
}
int main(void){
    int k,i,dirty,err;
    if(game_data_open("SLAG.DAT","SLG3"))return 1;
    if(gpu_init()){fs_close_read();return 2;}
    err=upload();fs_close_read();
    if(err){gpu_shutdown();return 3;}

    audioStop();seed=CLOCK;reset();mode=0;showMap=1;draw();cursorBit=RAW_HEAD;
    while(!quit){
        dirty=mode==1;
        for(i=0;i<12;i++){
            k=l80_syscall(33,0,0,0)&255;
            if(!k)break;
            key(k);dirty=1;
        }
        readPads();
        if(dirty&&!quit){if(mode==1)step();draw();}
    }
    audioStop();gpu_shutdown();return 0;
}

