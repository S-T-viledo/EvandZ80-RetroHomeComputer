/* PULSE - Piano roll PSG workstation. No heap or alternate ISR registers. */
#include "/LIB80/INCLUDE/MOUSE.H"
#include "/LIB80/INCLUDE/PSG.H"
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/STRING.H"
extern int l80_syscall(int,int,int,int);
extern int h_out(unsigned int) __z88dk_fastcall;
extern int h_in(unsigned int) __z88dk_fastcall;
extern int gpu_sys_init(void);
extern int gpu_sys_present(void);
extern int gpu_sys_shutdown(void);
extern int gpu_sys_command(int,int,char *);
#define SYS l80_syscall
#define INK 1
#define WHITE 255
#define PANEL 38
#define SEA 42
#define MINT 127
#define GOLD 248
#define DIM 183
#define OLD_SIZE 2080
#define SIZE 8224
int loaded;
extern unsigned char fugue[];
#define BPM song[4]
#define BARS song[5]
#define WAVE(i) song[6+(i)]
#define VOL(i) song[14+(i)]
#define MUTE(i) song[22+(i)]
#define CELL(b,r,c) song[32+128*(b)+16*(r)+(c)]
unsigned char song[SIZE],stage[SIZE],clip[128];
char name[]="/PULSE01.PLS";
int slot=1,changed,confirm,done,hasclip;
char *status="L draw/move  R erase";
int mx=320,my=360;
unsigned int pkt[7];
unsigned int ticks(void){
    unsigned int t[2];
    SYS(3,0,(int)t,0);
    return t[0];
}
int clamp(int a,int max){return a<0?0:(a>max?max:a);}
int hit(int a,int b,int c,int d){return mx>=a && my>=b && mx<a+c && my<b+d;}

/* Stack-packed GPU calls adapted from DUSK. Keep kernel FIFO retries. */
void box(int a,int b,int c,int d,int f) __naked {
#asm
    ld hl,4
    add hl,sp
    ld a,(hl)
    inc hl
    bit 7,(hl)
    ret nz
    or (hl)
    ret z
    inc hl
    ld a,(hl)
    inc hl
    bit 7,(hl)
    ret nz
    or (hl)
    ret z
    ld a,4
    jr pulse_shape
#endasm
}
void line(int a,int b,int c,int d,int f) __naked {
#asm
    ld a,5
.pulse_shape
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
    jr pulse_push
#endasm
}
void glyph(int a,int b,int c,int f) __naked {
#asm
    ld hl,2
    add hl,sp
    ld a,(hl)
    ld (_pkt+5),a
    inc hl
    inc hl
    ld a,(hl)
    ld (_pkt+4),a
    inc hl
    inc hl
    ld de,_pkt+2
    ldi
    ldi
    ld de,_pkt
    ldi
    ldi
    ld hl,0
    ld (_pkt+6),hl
    ld bc,0x0901
.pulse_push
    push bc
    ld hl,_pkt
    ld a,42
    rst 8
    pop bc
    ret nc
    cp 0x55
    ret nz
    push bc
    ld b,100
    ld a,44
    rst 8
    pop bc
    ret c
    jr pulse_push
#endasm
}
/* Keep the glyph row and color across a run, including pointer polls. */
void text(int a,int b,char *s,int f) __naked {
#asm
    ld hl,2
    add hl,sp
    ld a,(hl)
    ld (_pkt+5),a
    inc hl
    inc hl
    ld c,(hl)
    inc hl
    ld b,(hl)
    inc hl
    ld de,_pkt+2
    ldi
    ldi
    inc bc
    inc bc
    ld a,(hl)
    and 252
    ld e,a
    inc hl
    ld d,(hl)
    ld hl,0
    ld (_pkt+6),hl
    ld h,b
    ld l,c
.pulse_char
    ld a,d
    cp 2
    jr c,pulse_inside
    ret nz
    ld a,e
    cp 121
    ret nc
.pulse_inside
    ld a,(hl)
    or a
    ret z
    cp 32
    jr z,pulse_space
    ld (_pkt+4),a
    ld (_pkt),de
    push hl
    push de
    ld bc,0x0901
    call pulse_push
    pop de
    pop hl
.pulse_space
    inc hl
    ld a,e
    add a,8
    ld e,a
    jr nc,pulse_char
    inc d
    jr pulse_char
#endasm
}
char digits[7];
char *num(unsigned int v){
    int i;
    i=6;
    do{digits[--i]=48+v%10;v/=10;}while(v);
    return digits+i;
}

void cursor(int enabled){
    pkt[0]=(mx&255)|(my<<8);pkt[1]=(mx>>8)|((my>>8)<<2)|(enabled?8:0);
    gpu_sys_command(17,0,(char*)pkt);
}
void pointer(void){
    int a,b,c;
    h_out(0x4f00);
    for(b=0;b<32;b++)for(a=0;a<32;a++){
        c=0;
        if(b<17 && a<=b*2/3)c=(!a || a==b*2/3 || b==16)?INK:WHITE;
        if(b>=13 && b<21 && a>=b/3 && a<=b/3+3)c=(a==b/3 || a==b/3+3 || b==20)?INK:WHITE;
        h_out(0x4e00|c);
    }
}

/* FAT32 sector interface as in PLAYER, with chain traversal for project data. */
static unsigned char sector[512];
/* z88dk's long helpers can overwrite the alternate PS/2 ISR registers.
   Keep FAT32 values as pairs of native words, including file sizes. */
typedef struct { unsigned int lo,hi; } Wide;
static Wide fat, data_start, root, total_clusters;
static unsigned int spc;
static unsigned int word(unsigned char *p)
{
    return p[0] | ((unsigned int)p[1]<<8);
}
static void load(Wide *v,unsigned char *p)
{
    v->lo=word(p); v->hi=word(p+2);
}
static void copy32(Wide *a,Wide *b)
{
    a->lo=b->lo; a->hi=b->hi;
}
static int less(Wide *a,Wide *b)
{
    if(a->hi!=b->hi) return a->hi<b->hi;
    return a->lo<b->lo;
}
static void add32(Wide *a,Wide *b)
{
    unsigned int lo;
    lo=a->lo+b->lo;
    a->hi+=b->hi+(lo<a->lo);
    a->lo=lo;
}
static void sub32(Wide *a,Wide *b)
{
    a->hi-=b->hi+(a->lo<b->lo);
    a->lo-=b->lo;
}
static void halve(Wide *a)
{
    a->lo=(a->lo>>1)|(a->hi<<15);
    a->hi>>=1;
}
static Wide two={2,0};
static int read_sector(Wide *block)
{
    unsigned int i;
    int s;
    if((h_in(0x4a)&9)!=8) return 0;
    h_out(0x4a00);
    h_out(0x4b00|(block->lo&255));
    h_out(0x4b00|(block->lo>>8));
    h_out(0x4b00|(block->hi&255));
    h_out(0x4b00|(block->hi>>8));
    h_out(0x4a16);
    for(i=0;i<30000;++i) {
        s=h_in(0x4a);
        if(!(s&1)) break;
    }
    if((s&13)!=8) return 0;
    for(i=0;i<512;++i) sector[i]=h_in(0x4c);
    return 1;
}

static int boot_sector(void)
{
    return word(sector+11)==512 && sector[13] && !(sector[13]&(sector[13]-1)) &&
        word(sector+14) && sector[16] && sector[16]<=2 && !word(sector+17) &&
        !word(sector+22) && (word(sector+36)||word(sector+38)) && word(sector+510)==0xaa55;
}

static int mount_sd(void)
{
    Wide base,len,reserved,span;
    int i;
    base.lo=base.hi=0;
    if(!read_sector(&base)) return 0;
    if(!boot_sector()) {
        if(word(sector+510)!=0xaa55) return 0;
        for(i=446;i<510;i+=16)
            if(sector[i+4]==11 || sector[i+4]==12) break;
        if(i==510) return 0;
        load(&base,sector+i+8);
        if(!read_sector(&base) || !boot_sector()) return 0;
    }
    spc=sector[13];
    load(&root,sector+44); root.hi&=4095;
    load(&len,sector+32);
    reserved.lo=word(sector+14); reserved.hi=0;
    load(&span,sector+36);
    if(span.hi>=512) return 0;
    copy32(&fat,&base); add32(&fat,&reserved);
    for(i=0;i<sector[16];++i) add32(&reserved,&span);
    if(!less(&reserved,&len)) return 0;
    copy32(&data_start,&base); add32(&data_start,&reserved);
    copy32(&total_clusters,&len); sub32(&total_clusters,&reserved);
    add32(&len,&base);
    if(less(&len,&base)) return 0;
    for(i=spc;i>1;i>>=1) halve(&total_clusters);
    add32(&total_clusters,&two);
    for(i=0;i<7;++i) add32(&span,&span);
    if(less(&span,&total_clusters) || less(&root,&two) || !less(&root,&total_clusters)) return 0;

    return 1;
}


int validcluster(Wide *v){return !less(v,&two) && less(v,&total_clusters);}
void firstblock(Wide *v,Wide *block){
    int i;
    copy32(block,v);sub32(block,&two);
    for(i=spc;i>1;i>>=1)add32(block,block);
    add32(block,&data_start);
}
int advance(Wide *v){
    Wide block;
    int i,j;
    j=(v->lo&127)*4;copy32(&block,v);
    for(i=0;i<7;i++)halve(&block);
    add32(&block,&fat);
    if(!read_sector(&block))return 0;
    load(v,sector+j);v->hi&=4095;
    return validcluster(v);
}
int sdload(void){
    Wide v,block;
    int i,j,k,n;
    char key[12];
    if(!mount_sd())return 0;
    strcpy(key,"PULSE01 PLS");
    key[5]=name[6];key[6]=name[7];
    copy32(&v,&root);
    for(n=0;n<128;n++){
        firstblock(&v,&block);
        for(i=0;i<spc;i++){
            if(!read_sector(&block))return 0;
            for(j=0;j<512;j+=32){
                if(!sector[j])return 0;
                if(sector[j+11]&24)continue;
                for(k=0;k<11 && sector[j+k]==key[k];k++);
                if(k!=11)continue;
                loaded=word(sector+j+28);
                if((loaded!=SIZE && loaded!=OLD_SIZE) || word(sector+j+30))return 0;
                v.lo=word(sector+j+26);v.hi=word(sector+j+20)&4095;
                if(!validcluster(&v))return 0;
                n=0;
                while(n<loaded){
                    firstblock(&v,&block);
                    for(k=0;k<spc && n<loaded;k++){
                        if(!read_sector(&block))return 0;
                        for(j=0;j<512 && n<loaded;j++)stage[n++]=sector[j];
                        if(!++block.lo)++block.hi;
                    }
                    if(n<loaded && !advance(&v))return 0;
                }
                return 1;
            }
            if(!++block.lo)++block.hi;
        }
        if(!advance(&v))return 0;
    }
    return 0;
}
unsigned int checksum(unsigned char *p,int length){
    unsigned int v;
    int i;
    v=0;
    for(i=0;i<length;i++)if(i!=30 && i!=31)v=(v<<5)+(v>>11)+p[i];
    return v;
}
int valid(void){
    int i;
    if(stage[0]!='P'||stage[1]!='L'||stage[2]!='S'||stage[3]!=(loaded==SIZE?2:1) ||
       stage[4]<40 || stage[4]>220 || !stage[5] || stage[5]>(loaded==SIZE?64:16) ||
       checksum(stage,loaded)!=word(stage+30))return 0;
    for(i=0;i<8;i++)if(stage[6+i]>3 || stage[14+i]>15 || stage[22+i]>1)return 0;
    for(i=32;i<loaded;i++)if(stage[i]>48)return 0;
    return 1;
}
int cfload(void){
    int ok;
    char extra;
    if(fs_open_read(name)==-1)return 0;
    loaded=fs_read(stage,SIZE);
    ok=(loaded==SIZE || loaded==OLD_SIZE) && fs_read(&extra,1)==0;
    fs_close_read();return ok;
}
int writefile(char *path){
    if(fs_create_write(path)==-1)return 0;
    if(fs_write(song,SIZE)==SIZE && fs_close_write()!=-1)return 1;
    fs_abort_write();return 0;
}
int renamefile(char *src,char *dest){
    return SYS(17,(int)src,(int)dest,fs_getcwd())!=-1;
}
int save(void){
    unsigned int v;
    song[3]=2;v=checksum(song,SIZE);song[30]=v;song[31]=v>>8;
    if(fs_open_read(name)==-1)return writefile(name);
    fs_close_read();
    if(!writefile("/PULSE.TMP"))return 0;
    if(!renamefile(name,"/PULSE.BAK")){
        fs_delete("/PULSE.TMP");return 0;
    }
    if(!renamefile("/PULSE.TMP",name)){
        if(renamefile("/PULSE.BAK",name))fs_delete("/PULSE.TMP");
        return 0;
    }
    fs_delete("/PULSE.BAK");return 1;
}

int left,top=30,span=32,step=16,solo=-1,ghost=1,menu,source,current;
int drag,anchor,start,end,delta,target,length,grab,oldx,oldy;
int track,col,bar,pitch=13,playing,loop,pos,playbar,preview;
unsigned int last,phase,audition;
int period[]={855,807,762,719,679,641,605,571,539,509,480,453,428,404,381,360,339,320,302,285,269,254,240,227,214,202,191,180,170,160,151,143,135,127,120,113,107,101,95,90,85,80,76,71,67,64,60,57};
int shape[]={0,16,4,2},noise[]={4,5,6,2};
char *waves[]={"SQR","SAW","P25","P12","HAT","SNR","LOW","TIK"};
char *notes[]={"C","C#","D","D#","E","F","F#","G","G#","A","A#","B"};
int channels[]={0,1,2,4,5,6,7,3};
void tone(int r,int n){
    int a,c;
    c=channels[r];a=15;
    if(n && (solo<0 || solo==r))if(MUTE(r)==0)a=15-VOL(r);
    if(r==7){
        if(n)h_out(0x48e0|noise[WAVE(r)]);
        h_out(0x48f0|a);
    }else{
        if(n)psg_period(c,period[n-1]);
        psg_shape(c,a,shape[WAVE(r)]);
    }
}
int previewTrack;
void stop(void){playing=preview=0;psg_silence();}
void hear(void){
    if(playing)return;
    if(preview && previewTrack!=track)tone(previewTrack,0);
    previewTrack=track;tone(track,pitch);preview=1;audition=ticks();
}
unsigned int drumTime;
int drumming;
void beat(void){
    int r;
    for(r=0;r<8;r++)tone(r,CELL(playbar,r,pos));
    drumming=CELL(playbar,7,pos);
    drumTime=ticks();
}
int refresh,dirty[2],page,pending;
/* The cursor is independent of the framebuffer. Keep it responsive while
   painting, but wait for the main loop before dispatching a button. */
int sample(void){
    if(!mouse_poll())return 0;
    if(mouse_dx || mouse_dy){
        mx=clamp(mx+mouse_dx,639);my=clamp(my-mouse_dy,479);cursor(1);
    }
    return 1;
}
void redraw(int mask){dirty[0]|=mask;dirty[1]|=mask;refresh=1;}
void clockwork(void){
    unsigned int now,dt;
    if(!drag && !pending && sample() && (mouse_press&3))pending=1;
    if(!preview && !playing)return;
    now=ticks();
    if(preview && now-audition>=(previewTrack==7?6:18)){
        tone(previewTrack,0);preview=0;
    }
    if(!playing)return;
    if(drumming && now-drumTime>=6){
        h_out(0x48ff);drumming=0;
    }
    dt=now-last;last=now;
    phase+=dt*BPM;
    while(phase>=1500){
        phase-=1500;
        if(++pos==16){
            pos=0;
            if(!loop && ++playbar>=BARS)playbar=0;
            if(!drag && !menu){
                bar=playbar;
                if(bar*16<left || bar*16>=left+span){
                    left=bar*16;redraw(10);
                }
            }
        }
        beat();refresh=1;
    }
}


int colors[]={127,187,249,119,222,215,251,252};
int prev[2],thumb,travel,offset,keyTop[2];
char *files[]={"New","Open CF","Open SD","Save","Save As","Copy bar","Paste bar","Clear bar","Exit"};
char *examples[]={"Three Windows"};
int items[]={9,2,3,1,10,4,5,6,7};
void roundfill(int x,int y,int w,int h,int c){
    box(x+4,y,w-8,h,c);
    box(x,y+3,w,h-6,c);
}
void btn(int x,int y,int w,char *s,int on){
    roundfill(x,y,w,24,on?MINT:PANEL);
    text(x+(w-strlen(s)*8)/2,y+4,s,on?INK:WHITE);
}
void header(void){
    int i;
    box(0,0,640,40,INK);
    for(i=0;i<4;i++)box(8+8*i,18-i*3,4,9+i*3,MINT);
    text(44,12,"PULSE",MINT);
    btn(92,8,60,"File v",menu==1);
    btn(156,8,96,"Examples v",menu==2);
    btn(264,8,52,"Play",playing);btn(320,8,52,"Stop",0);btn(376,8,52,"Loop",loop);
    text(440,12,"BPM",DIM);btn(472,8,88,"-     +",0);
    text(504,12,num(BPM),WHITE);
}
void strip(int i){
    int j,x,c;
    x=((8+78*i)&~3)+4;
    c=colors[i];
    box(x,436,64,6,i==track?c:PANEL);
    if(MUTE(i) || (solo>=0 && solo!=i))box(x,437,64,4,224);
    else{
        unsigned char *p;
        int a;
        p=&CELL(bar,i,0);j=0;
        while(j<16){
            if(!p[j]){j++;continue;}
            a=j++;
            while(j<16 && p[j])j++;
            box(x+4*a,436,4*(j-a),6,i==track?INK:c);
        }
    }
}
int shown[2];
void controls(int full){
    int i,x,c;
    box(0,376,full?640:256,full?78:30,INK);
    text(8,382,"Track",DIM);text(56,382,num(track+1),colors[track]);
    btn(76,378,76,"<     >",0);
    text(100,382,waves[WAVE(track)+(track==7?4:0)],WHITE);
    btn(156,378,96,"- Vol    +",0);text(216,382,num(VOL(track)),MINT);
    if(full || shown[page]!=track){
    btn(256,378,52,"Mute",MUTE(track));btn(312,378,52,"Solo",solo==track);
    btn(368,378,64,"Ghost",ghost);
    btn(436,378,104,"- Len     +",0);text(500,382,num(BARS),MINT);
    btn(544,378,88,"- Zoom +",0);
    }
    for(i=0;i<8;i++){
        if(!full && i!=track && i!=shown[page])continue;
        x=8+78*i;x&=~3;c=colors[i];
        roundfill(x,410,72,38,i==track?c:PANEL);
        box(x+8,410,56,2,c);
        text(x+8,415,num(i+1),i==track?INK:WHITE);
        text(x+28,415,waves[WAVE(i)+(i==7?4:0)],i==track?INK:WHITE);
        strip(i);
        clockwork();
    }
}
int report,eraseLo,eraseHi,guideReady[2];
void footer(void){
    box(0,454,640,26,PANEL);
    if(confirm){
        text(8,459,status,GOLD);btn(480,455,60,"Yes",1);btn(548,455,84,"Cancel",0);return;
    }
    if(track==7){
        int i;
        for(i=0;i<4;i++)btn(4+i*56,455,52,waves[4+i],WAVE(7)==i);
    }else text(8,459,status,DIM);
    box(236,454,244,26,PANEL);
    if(source==3)text(252,459,"Three Windows",MINT);
    else if(!source)text(280,459,"Untitled",MINT);
    else{
        text(248,459,source==1?"CF / PULSE":"SD / PULSE",MINT);
        glyph(328,459,48+current/10,MINT);glyph(336,459,48+current%10,MINT);
        text(344,459,".PLS",MINT);
    }
    if(changed)text(384,459,"*",GOLD);
    if(track==7 && report){
        text(408,459,status,DIM);return;
    }
    text(424,459,"Space:Play",DIM);
    text(524,459,num(left/16+1),MINT);text(544,459,"-",DIM);
    text(556,459,num(1+clamp((left+span-1)/16,BARS-1)),MINT);
    text(580,459,"/",DIM);text(596,459,num(BARS),MINT);
}
#define AT(r,t) CELL((t)>>4,r,(t)&15)
#define LIMIT (16*BARS)
#define MAXLEFT (LIMIT>span?LIMIT-span:0)
int black(int n){return notes[(n-1)%12][1];}
void piano(void){
    int i,y,n;
    box(0,64,80,288,INK);box(4,64,64,288,WHITE);
    for(i=0;i<24;i++){
        y=64+i*12;n=top-i;
        if(black(n)){
            box(4,y+6,64,1,109);box(4,y,40,12,0);box(4,y+9,36,1,36);
        }else{
            if((n-1)%12==0 || (n-1)%12==5)box(4,y+11,64,1,109);
            glyph(48,y-2,notes[(n-1)%12][0],0);
            glyph(56,y-2,51+(n-1)/12,0);
        }
    }
}
void scrollbars(void){
    int x,y;
    box(0,352,640,24,INK);text(8,356,"1/16",DIM);
    roundfill(80,356,512,16,PANEL);
    thumb=MAXLEFT?512*span/LIMIT:512;
    if(thumb<32)thumb=32;
    thumb&=~3;travel=512-thumb;
    offset=0;if(MAXLEFT)offset=((left/16)*travel/(MAXLEFT/16))&~3;
    x=80+offset;roundfill(x,357,thumb,14,110);
    box((x+thumb/2-4)&~3,360,8,7,DIM);
    text(604,356,num(span/16),MINT);text(616,356,"B",DIM);
    box(596,64,44,288,INK);
    roundfill(604,64,24,288,PANEL);
    y=64+(48-top)*6;roundfill(608,y,16,144,110);box(612,y+68,8,6,DIM);
}
/* Repaint only the edited time span on each framebuffer. The extra
   column either side restores end grips after joining/splitting notes. */
int damageLo[2],damageHi[2],stripBar[2];
void damage(int a,int b){
    int i;
    for(i=0;i<2;i++){
        if(!(dirty[i]&16) || a-1<damageLo[i])damageLo[i]=a-1;
        if(!(dirty[i]&16) || b+1>damageHi[i])damageHi[i]=b+1;
    }
    redraw(16);
}
/* On track changes with ghost notes enabled, just recolor the old
   and new voices. Both use identical geometry. */
void roll(int full){
    int i,j,x,y,t,n,r,a,b,c,w,base,hi;
    unsigned char *p;
    int relayer;
    relayer=full==2;
    base=left;hi=base+span;if(hi>LIMIT)hi=LIMIT;
    if(!relayer){
    if(full){
    box(0,40,640,24,PANEL);text(8,44,"BAR",DIM);
    if(menu || keyTop[page]!=top){piano();keyTop[page]=top;}
    clockwork();
    }else{
        if(damageLo[page]>base)base=damageLo[page];
        if(damageHi[page]<hi)hi=damageHi[page];
        if(base>=hi)return;
    }
    x=80+(base-left)*step;w=(hi-base)*step;
    box(x,64,w,288,INK);
    for(i=0;i<24;i++)box(x,64+i*12,w,10,black(top-i)?5:37);
    for(i=0;i<hi-base;i++){
        t=base+i;x=80+step*(t-left);
        line(x,64,x,351,t%4?INK:74);
        if(!full)continue;
        if(!(t%16))text(x+4,44,num(t/16+1),MINT);
        else if(!(t%4))text(x+4,44,num((t%16)/4+1),DIM);
        if(!(i%16))clockwork();
    }
    if(full && hi<left+span)box(80+(hi-left)*step,64,(left+span-hi)*step,288,INK);
    }
    for(j=ghost?0:8;j<=8;j++){
        if(j==track)continue;
        r=j==8?track:j;
        if(relayer && j!=8 && r!=shown[page])continue;
        t=base;p=&AT(r,t);
        while(t<hi){
            n=*p++;a=t++;if(!(t&15))p+=112;
            if(!n)continue;
            while(t<hi && *p==n){p++;t++;if(!(t&15))p+=112;}
            if(n>top || n<=top-24)continue;
            x=80+(a-left)*step;y=64+(top-n)*12;w=(t-a)*step-4;
            b=t==hi && hi<left+span && hi<LIMIT && AT(r,hi)==n;
            if(b)w+=4;
            c=j==8?colors[r]:78;
            box(x,y+1,w,9,c);
            if(!b && w>=12 && j==8)box(x+w-4,y+3,4,5,SEA);
        }
        clockwork();
    }
    if(full==1){scrollbars();prev[page]=-1;}
}

void popup(void){
    int i,x,y;
    x=menu==2?156:92;
    if(menu<=2){
        roundfill(x,36,184,menu==2?40:264,INK);
        for(i=0;i<(menu==2?1:9);i++)btn(x+4,44+28*i,176,menu==2?examples[i]:files[i],0);
    }else{
        roundfill(160,164,320,124,INK);
        text(192,180,menu==3?"Open CF":menu==4?"Open SD":"Save As / CF",MINT);
        btn(184,208,44,"-",0);text(264,212,name+1,WHITE);btn(412,208,44,"+",0);
        btn(192,248,120,"OK",1);btn(324,248,120,"Cancel",0);
    }
}
/* Dashes fit in the reserved gaps between rows. Reuse one fill packet. */
void dashes(void) __naked {
#asm
    ld b,24
.pulse_dash
    push bc
    ld bc,0x0402
    call pulse_push
    ld hl,(_pkt+2)
    ld de,12
    add hl,de
    ld (_pkt+2),hl
    pop bc
    djnz pulse_dash
    ret
#endasm
}
void marker(int t,int color){
    if(t<0)return;
    pkt[0]=80+t*step;pkt[1]=74;pkt[2]=4;pkt[3]=2;pkt[4]=color;
    dashes();
}
void render(void){
    int mask,t,present;
    present=refresh;
    mask=dirty[page];dirty[page]=refresh=0;
    if(mask&16){
        t=page?oldy:oldx;
        if(t>=0)box(80,t,512,2,INK);
    }
    if(mask&1)header();
    clockwork();
    if(mask&2)roll(1);
    else if(mask&32){if(ghost && !(mask&16))roll(2);else roll(1);}
    else if(mask&16)roll(0);
    if((mask&4) || ((mask&96) && stripBar[page]!=bar))controls(1);
    else if(mask&96)controls(0);
    else if(stripBar[page]!=bar){
        for(t=0;t<8;t++){strip(t);if(t==3)clockwork();}
    }else if(mask&16)strip(track);
    stripBar[page]=bar;shown[page]=track;
    if(mask&8)footer();

    if(menu)popup();
    else{
        t=(playing?playbar*16+pos:bar*16+col)-left;
        if(t<0 || t>=span)t=-1;
        if(prev[page]!=t || (mask&19)){
            if(prev[page]!=t)marker(prev[page],INK);
            marker(t,GOLD);prev[page]=t;
            box(568,8,72,24,INK);
            text(572,12,num(bar+1),GOLD);text(592,12,":",GOLD);
            text(604,12,num(1+(playing?pos:col)),GOLD);
        }
    }
    /* Catch up a stale back buffer without waiting a second vsync. */
    if(present){gpu_sys_present();page^=1;}
}
void resetview(void){
    left=bar=track=col=loop=0;solo=-1;top=30;ghost=1;redraw(15);
}
void blank(void){
    int i;
    memset(song,0,SIZE);
    song[0]='P';song[1]='L';song[2]='S';song[3]=2;
    BPM=120;BARS=2;
    for(i=0;i<8;i++){VOL(i)=9;WAVE(i)=i%4;}
    source=changed=0;resetview();
}
void edit(int mask){
    if(!changed)mask|=8;
    changed=1;redraw(mask);
}
void message(char *s){status=s;redraw(8);}
void action(int a,int yes){
    int i,ok;
    confirm=0;redraw(8);
    if(a==4){
        for(i=0;i<128;i++)clip[i]=CELL(bar,0,i);
        hasclip=1;message("Bar copied");return;
    }
    if(a==5 && !hasclip){message("Copy a bar first");return;}
    if(a<=3 || a>=7){stop();redraw(1);}
    if(!yes){
        if(a==1 && fs_open_read(name)!=-1){
            fs_close_read();confirm=a;message("Replace this CF project?");return;
        }
        if((a==2 || a==3 || a>=7) && changed){
            confirm=a;message("Discard unsaved edits?");return;
        }
        if(a==6 || a==5){
            confirm=a;message(a==6?"Clear current bar?":"Replace current bar with copy?");return;
        }
    }
    if(a==9){report=0;blank();message("New project");return;}
    if(a==8){
        report=0;
        /* The score stores three voices at eighth-note resolution. */
        memset(song,0,SIZE);
        memcpy(song,fugue,32);
        for(i=0;i<32*24;i++){
            ok=32+128*(i/24)+2*(i%24);
            song[ok]=song[ok+1]=fugue[32+i];
        }
        resetview();source=3;edit(15);
        message("D minor / Space to play");
    }else if(a==1){
        if(save()){source=1;current=slot;changed=0;message("Saved to CF");}
        else message("Write failed - check CF, PULSE.TMP and PULSE.BAK");
    }else if(a==2 || a==3){
        report=1;ok=a==2?cfload():sdload();
        if(!ok){message("Cannot read slot - check card and file");return;}
        if(!valid()){message("Invalid project - edits kept");return;}
        memcpy(song,stage,loaded);
        if(loaded==OLD_SIZE)memset(song+OLD_SIZE,0,SIZE-OLD_SIZE);
        resetview();source=a-1;current=slot;changed=0;message(a==2?"Opened from CF":"Opened from SD - Save writes to CF");
    }else if(a==7)done=1;
    else{
        for(i=0;i<128;i++)CELL(bar,0,i)=a==6?0:clip[i];
        edit(6);message(a==6?"Bar cleared":"Bar pasted");
    }
}
void transport(void){
    if(playing)stop();
    else{
        stop();playing=1;pos=col;phase=0;playbar=bar;last=ticks();beat();
    }
    if(!playing){bar=col=0;left=0;redraw(10);}
    redraw(1);
}
void selectslot(int d){
    slot=1+clamp(slot-1+d,98);
    name[6]=48+slot/10;name[7]=48+slot%10;
    message("Choose file");
}

void jumpbar(int d){
    bar=clamp(bar+d,BARS-1);col=0;
    left=clamp(bar*16,MAXLEFT);
    if(playing)playbar=bar;
    redraw(14);
}
void putnote(int erase){
    CELL(bar,track,col)=erase?0:pitch;
    if(!erase)hear();
    edit(6);
}
void mute(void){MUTE(track)^=1;tone(track,0);edit(4);}
void voice(int n){
    report=0;WAVE(track)=n;edit(64);
    if(track==7){
        redraw(8);
        if(playing){tone(7,1);drumming=1;drumTime=ticks();return;}
    }
    hear();
}
void cycle(void){voice((WAVE(track)+1)%4);}
void openmenu(int n){
    if(n)stop();
    menu=n;redraw(15);
}
void choose(int a){
    if(a==10 || (a==1 && source!=1)){openmenu(5);return;}
    if(a==2 || a==3){openmenu(a+1);return;}
    if(a==1)selectslot(current-slot);
    openmenu(0);action(a,0);
}
void accept(void){
    int a;
    a=menu==5?1:menu-1;openmenu(0);action(a,0);
}
int timeat(void){return clamp(left+clamp(mx-80,511)/step,LIMIT-1);}
int noteat(void){return top-clamp(my-64,287)/12;}
void begin(int right){
    int t,n;
    t=timeat();n=noteat();
    if(right){
        drag=4;eraseLo=t;eraseHi=t+1;
    }else drag=1;
    anchor=start=t;end=t+1;pitch=n;
    if(AT(track,t)==n){
        while(start && AT(track,start-1)==n)start--;
        while(end<LIMIT && AT(track,end)==n)end++;
        if(!right){
            drag=2;
            if(t==end-1 && (mx-80)%step>=(step==8?4:step-8))drag=3;
        }
    }
    oldx=oldy=-1;guideReady[0]=guideReady[1]=0;
    delta=t-start;length=end-start;target=start;
    if(right)target=t;
    if(!right)hear();
}
void update(int release){
    int t,n,i,d,k,firstErased;
    if(drag==5 || drag==6){
        if(drag==5){
            if(travel)left=16*((clamp(mx-grab-80,travel)*(MAXLEFT/16)+travel/2)/travel);
        }else top=48-clamp((my-grab-64+3)/6,24);
        if(release){
            if(drag==5 && !playing){bar=left/16;col=0;}
            drag=0;redraw(14);
        }
        else{scrollbars();gpu_sys_present();page^=1;}
        return;
    }
    t=timeat();n=noteat();
    if(drag==1){
        target=t<anchor?t:anchor;
        length=(t<anchor?anchor-t:t-anchor)+1;
    }
    if(drag==2){
        target=clamp(t-delta,LIMIT-length);
        if(n!=pitch){pitch=n;hear();}
    }
    if(drag==3)length=1+clamp(t-start,LIMIT-start-1);
    if(drag==4){
        /* Remove whole contiguous notes along the swept row. */
        d=target<t?1:-1;
        for(i=target;;i+=d){
            if(AT(track,i)==n){
                k=i;
                while(k && AT(track,k-1)==n)k--;
                firstErased=k;
                while(k<LIMIT && AT(track,k)==n){
                    AT(track,k)=0;k++;
                }
                if(eraseLo>firstErased)eraseLo=firstErased;
                if(eraseHi<k)eraseHi=k;
                changed=1;
            }
            if(i==t)break;
        }
        target=t;pitch=n;length=1;
    }
    if(!release){
        /* Reserve the two-pixel row gutters for reversible drag guides. */
        i=page?oldy:oldx;
        if(i>=0)box(80,i,512,2,INK);
        i=74+12*(top-pitch);
        if(page)oldy=i;else oldx=i;
        d=clamp(target-left,span);
        k=clamp(target+length-left,span);
        box(80+d*step,i,(k-d)*step,2,drag==4?224:GOLD);
        if(!guideReady[page]){
            box(0,454,640,26,PANEL);
            text(12,459,drag==4?"Erase":"Note",DIM);
            text(160,459,"Step",DIM);text(280,459,"Length",DIM);
            guideReady[page]=1;
        }else{
            box(72,458,40,18,PANEL);
            box(204,458,32,18,PANEL);
            box(344,458,32,18,PANEL);
        }
        text(72,459,notes[(pitch-1)%12],MINT);
        text(100,459,num(3+(pitch-1)/12),MINT);
        text(204,459,num(target+1),WHITE);
        text(344,459,num(length),WHITE);
        gpu_sys_present();page^=1;return;
    }
    if(drag==4){damage(eraseLo,eraseHi);drag=0;redraw(8);return;}
    i=page?oldy:oldx;
    if(i>=0)box(80,i,512,2,INK);
    damage(start,end);damage(target,target+length);
    if(drag!=1)for(i=start;i<end;i++)AT(track,i)=0;
    if(drag!=4)for(i=target;i<target+length;i++)AT(track,i)=pitch;
    if(!playing){i=drag==2?target+delta:target;bar=i/16;col=i%16;}
    drag=0;edit(8);message("L draw/move  R erase");
}
void click(int right){
    int i,n,t,d;
    if(confirm){
        if(hit(480,455,60,24))action(confirm,1);
        else if(hit(548,455,84,24)){confirm=0;message("Cancelled");}
        return;
    }
    if(menu){
        if(menu==1 && hit(96,44,176,252)){choose(items[(my-44)/28]);return;}
        if(menu==2 && hit(160,44,176,24)){choose(8);return;}
        if(menu>=3){
            if(hit(184,208,44,24)){selectslot(right?-10:-1);return;}
            if(hit(412,208,44,24)){selectslot(right?10:1);return;}
            if(hit(192,248,120,24)){accept();return;}
        }
        openmenu(0);return;
    }
    if(report){report=0;redraw(8);}
    if(hit(80,64,512,288)){
        if(left+(mx-80)/step<LIMIT)begin(right);
        return;
    }
    if(hit(4,64,64,288)){
        pitch=noteat();
        if(mx>=44 && black(pitch))pitch+=(my-64)%12<6?1:-1;
        pitch=1+clamp(pitch-1,47);hear();return;
    }
    if(hit(80,40,512,24)){
        t=timeat();bar=t/16;col=t%16;
        if(playing){pos=col;playbar=bar;phase=0;last=ticks();beat();}
        redraw(4);return;
    }
    if(hit(80,352,512,24)){
        drag=5;grab=mx-80-offset;
        if(grab<0 || grab>=thumb)grab=thumb/2;
        return;
    }
    if(hit(596,64,44,288)){
        drag=6;grab=my-64-(48-top)*6;
        if(grab<0 || grab>=144)grab=72;
        return;
    }
    if(hit(92,8,60,24))openmenu(1);
    if(hit(156,8,96,24))openmenu(2);
    if(hit(264,8,52,24) && !playing)transport();
    if(hit(320,8,52,24)){stop();jumpbar(-bar);redraw(1);}
    if(hit(376,8,52,24)){loop=!loop;redraw(1);}
    if(hit(472,8,88,24)){BPM=40+clamp(BPM-40+(mx<516?-1:1)*(right?10:1),180);edit(1);}
    if(track==7 && hit(4,455,224,24)){voice((mx-4)/56);return;}
    if(hit(8,410,624,38)){
        i=(mx-8)/78;if(i<7 && mx>=((8+78*(i+1))&~3))i++;
        if(i!=track){track=i;redraw(32|8);}
        else if(i==7)cycle();
    }
    if(hit(76,378,76,24)){
        if(mx<112)WAVE(track)=(WAVE(track)+2)%4;
        cycle();
    }
    if(hit(156,378,96,24)){VOL(track)=clamp(VOL(track)+(mx<204?-1:1),15);edit(4);hear();}
    if(hit(256,378,52,24))mute();
    if(hit(312,378,52,24)){solo=solo==track?-1:track;psg_silence();if(playing)beat();redraw(4);}
    if(hit(368,378,64,24)){ghost=!ghost;redraw(6);}
    if(hit(436,378,104,24)){
        BARS=1+clamp(BARS-1+(mx<488?-1:1)*(right?8:1),63);jumpbar(0);edit(4);
    }
    if(hit(544,378,88,24)){
        if(mx<588 && span<64)span*=2;
        if(mx>=588 && span>16)span/=2;
        step=512/span;left=clamp(bar*16,MAXLEFT);redraw(10);
    }
}
void key(int k){
    if(k>=97 && k<=122)k-=32;
    if(confirm){
        if(k==13 || k=='Y')action(confirm,1);
        else if(k==27 || k=='N'){confirm=0;message("Cancelled");}
        return;
    }
    if(menu){
        if(k==27)openmenu(0);
        else if(menu>=3){
            if(k==13)accept();
            if(k==20 || k==19)selectslot(k==20?-1:1);
        }
        return;
    }
    if(k==32)transport();
    if(k==27)action(7,0);
    if(k=='F')action(8,0);
    if(k=='S')action(1,0);
    if(k=='O')action(2,0);
    if(k=='D')action(3,0);
    if(k=='C')action(4,0);
    if(k=='V')action(5,0);
    if(k=='X')action(6,0);
    if(k=='M')mute();
    if(k=='W')cycle();
    if(k=='L'){loop=!loop;redraw(1);}
    if(k==13)putnote(0);
    if(k==8 || k==127)putnote(1);
    if(k==17)track=(track+7)%8;
    if(k==18)track=(track+1)%8;
    if(k==19)col=(col+1)%16;
    if(k==20)col=(col+15)%16;
    if(k==17 || k==18){report=0;redraw(32|8);}
    if(k==19 || k==20)refresh=1;
    if(k=='-' || k=='+' || k=='='){pitch=1+clamp(pitch-1+(k=='-'?-1:1),47);hear();redraw(4);}
    if(k=='[' || k==']')jumpbar(k=='['?-1:1);
    if(k==',' || k=='.')selectslot(k==','?-1:1);
    if(k=='T' || k=='R'){BPM=40+clamp(BPM-40+(k=='T'?1:-1),180);edit(1);}
    if(k=='A' || k=='Z'){BARS=1+clamp(BARS-1+(k=='A'?1:-1),63);jumpbar(0);edit(4);}
    if(k=='U' || k=='J'){VOL(track)=clamp(VOL(track)+(k=='U'?1:-1),15);edit(4);hear();}
}
int main(void){
    int i,k;
    if(gpu_sys_init())return 1;
    pointer();mouse_open();cursor(mouse_active);stop();
    blank();
    prev[0]=prev[1]=-1;
    redraw(31);
    while(!done){
        clockwork();
        if(dirty[page] || (!drag && refresh))render();
        clockwork();
        if(pending || sample()){
            pending=0;
            if(!drag && (mouse_press&3))click(mouse_press&2);
            if(drag && (!(mouse_down&3) || mouse_dx || mouse_dy))update(!(mouse_down&3));
        }
        k=SYS(33,0,0,0)&255;
        if(k && !done && !drag)key(k);
    }
    stop();cursor(0);mouse_close();gpu_sys_shutdown();return 0;
}
