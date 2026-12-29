/* FAT32 reader adapted from tools/FILES.C. Only the first root cluster is playable. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int h_in(unsigned int) __z88dk_fastcall;
extern int h_out(unsigned int) __z88dk_fastcall;
extern int l80_syscall(int,int,int,int);
#define ROWS 10
#define MAX_DEPTH 16
#include "/LIB80/INCLUDE/STRING.H"
#define text gpu_text
#define box gpu_fill_rect
#define WHITE 255
#define GRAY 182
#define BLUE 2
#define BLACK 0
#define SEA 18
#define YELLOW 252

static unsigned char sector[512],entry[32];
/* z88dk's long helpers can overwrite the alternate PS/2 ISR registers.
   Keep FAT32 values as pairs of native words, including file sizes. */
typedef struct { unsigned int lo,hi; } Wide;
static Wide fat, data_start, root, total_clusters;
static unsigned int spc;
static int depth,selected,first,count,more;
static char *problem;
static char names[ROWS][13],path[MAX_DEPTH+1][13];
static Wide cluster[ROWS],size[ROWS],parents[MAX_DEPTH+1];
static int back[MAX_DEPTH+1],folder[ROWS];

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
    copy32(&parents[0],&root);
    return 1;
}

/* Return true once we have one extra entry for the next page. */
static char shortname[ROWS][11];
static int reachable[ROWS];
static int accept_entry(int *skip,int chain)
{
    char *s;
    int i,c;
    if(entry[0]==229 || entry[0]=='.' || (entry[11]&8)) return 0;
    if(*skip) { --*skip; return 0; }
    if(count==ROWS) { more=1; return 1; }
    reachable[count]=!depth && !chain;
    for(i=0;i<11;i++)shortname[count][i]=entry[i];
    s=names[count];
    for(i=0;i<11;++i) {
        c=entry[i];
        if(c==' ') continue;
        if(i==8) *s++='.';
        *s++=c>=33 && c<127 ? c : '?';
    }
    *s=0;
    folder[count]=entry[11]&16;
    cluster[count].lo=word(entry+26);
    cluster[count].hi=word(entry+20)&4095;
    load(&size[count],entry+28);
    ++count;
    return 0;
}

static int list_sd(int skip)
{
    Wide current,block;
    int i,j,k,chain,index;
    copy32(&current,&parents[depth]);
    for(chain=0;chain<1024;++chain) {
        if(less(&current,&two) || !less(&current,&total_clusters)) return 0;
        copy32(&block,&current); sub32(&block,&two);
        for(i=spc;i>1;i>>=1) add32(&block,&block);
        add32(&block,&data_start);
        for(i=0;i<spc;++i) {
            if(!read_sector(&block)) return 0;
            if(++block.lo==0) ++block.hi;
            for(j=0;j<512;j+=32) {
                if(!sector[j]) return 1;
                for(k=0;k<32;++k) entry[k]=sector[j+k];
                if(accept_entry(&skip,chain)) return 1;
            }
        }
        index=(current.lo&127)*4;
        copy32(&block,&current);
        for(i=0;i<7;++i) halve(&block);
        add32(&block,&fat);
        if(!read_sector(&block)) return 0;
        load(&current,sector+index); current.hi&=4095;
        if(current.hi==4095 && current.lo>=65528U) return 1;
    }
    return 0;
}


#define INK 1
#define PANEL 6
#define MINT 127
#define AMBER 248
#define PAPER 219
#define GROOVE 37
#define LABEL 232
#define PHOTO 16
#define MOVIE 17
#define MUSIC 18
#define WIDE 19
#define DECK 0
#define MENU 1
#define OPEN 2

static int ui,choice,mode,active,hidden,quit,refresh,phase,alt;
static int painted[2],page,angle[2],kind[ROWS];
static char title[13],keyname[11],clockstr[9];
static char *formats[]={"RGB332","AV 15 fps","PCM 48 kHz","RGB565"};
static char *state="Ready";
static unsigned int total,elapsed,last,partial,spun,duration[ROWS];
static unsigned int ticks(void){
    unsigned int t[2];
    l80_syscall(3,0,(int)t,0);
    return t[0];
}
static int key(void){
    int a,k;
    a=(*(volatile unsigned char *)0xff08)&12;
    if(a && !alt){alt=a;return 256;}
    alt=a;
    k=l80_syscall(33,0,0,0)&255;
    if(k>='a' && k<='z')k-=32;
    return k;
}
static void digits(char *s,unsigned int n){
    s[0]='0'+n/10;s[1]='0'+n%10;
}
static char *stamp(unsigned int n){
    digits(clockstr,n/3600);
    digits(clockstr+3,(n/60)%60);
    digits(clockstr+6,n%60);
    clockstr[2]=clockstr[5]=':';
    return clockstr;
}
/* Divide a scaled file size by a small divisor without long arithmetic.
 * The quotient fits 16 bits even for a 4 GiB FAT32 file. */
static unsigned int divide(Wide *bytes,int shift,unsigned int d){
    int i;
    Wide n;
    copy32(&n,bytes);
    while(shift--)halve(&n);
    for(i=0;i<16;i++){
        n.hi=(n.hi<<1)|(n.lo>>15);
        n.lo<<=1;
        if(n.hi>=d){n.hi-=d;n.lo++;}
    }
    if(n.hi>=((d+1)>>1))n.lo++;
    return n.lo;
}
static void classify(int i){
    char *ext;
    ext=shortname[i]+8;
    kind[i]=0;duration[i]=0;
    if(folder[i])return;
    if(!memcmp(ext,"RGB",3))kind[i]=PHOTO;
    if(!memcmp(ext,"565",3))kind[i]=WIDE;
    if(!memcmp(ext,"PCM",3)){
        kind[i]=MUSIC;
        duration[i]=divide(&size[i],8,375);
    }
    if(!memcmp(ext,"AV ",3)){
        kind[i]=MOVIE;
        duration[i]=divide(&size[i],9,2445);
    }
}
static void invalidate(void){
    painted[0]=painted[1]=0;refresh=1;
}
static void load_dir(int position){
    int i;
    problem=0;count=more=0;
    first=position/ROWS*ROWS;
    selected=position-first;
    if(!(h_in(0x4a)&8))problem="No SD card mounted";
    else if(!mount_sd() || !list_sd(first))problem="Cannot read SD / FAT32";
    if(problem)count=more=0;
    if(selected>=count)selected=count?count-1:0;
    for(i=0;i<count;i++)classify(i);
    invalidate();
}
static void frame(int x,int y,int w,int h,int color){
    box(x,y,w,2,color);box(x,y+h-2,w,2,color);
    box(x,y,4,h,color);box(x+w-4,y,4,h,color);
}
static void center(int y,char *s,int color){
    text(320-4*strlen(s),y,s,color);
}
static void browser(void){
    int i,y,f;
    char *label;
    box(52,58,548,372,BLACK);
    box(44,50,548,372,PANEL);
    frame(48,54,540,364,MINT);
    box(72,46,132,20,PANEL);
    text(80,48," Open from SD ",WHITE);
    text(72,76,"SD:/",AMBER);
    if(depth>1)text(104,76,".../",AMBER);
    if(depth)text(depth>1?136:104,76,path[depth],AMBER);
    text(72,104,"   Filename           Format             Duration",MINT);
    box(72,125,492,2,MINT);
    for(i=0;i<count;i++){
        y=132+22*i;
        f=kind[i] || folder[i]?WHITE:GRAY;
        if(i==selected){
            box(68,y,500,21,AMBER);f=INK;
            text(76,y+2,">",f);
        }
        text(96,y+2,names[i],f);
        label=folder[i]?"<DIR>":"--";
        if(kind[i])label=formats[kind[i]-PHOTO];
        text(248,y+2,label,f);
        if(kind[i]==MOVIE || kind[i]==MUSIC)
            text(400,y+2,stamp(duration[i]),f);
        if(!reachable[i] && kind[i])text(488,y+2,"root only",f);
    }
    if(!count)center(208,problem?problem:"Empty directory",AMBER);
    box(72,358,492,2,MINT);
    if(problem && count)text(72,367,problem,AMBER);
    else text(72,367,"Enter Open    Backspace Parent    Esc Cancel",WHITE);
    text(72,391,"Up/Down   PgUp/PgDn   R Refresh",MINT);
    if(first)text(500,391,"<",WHITE);
    if(more)text(544,391,">",WHITE);
}
static int dx[]={32,32,28,24,16,8,0,-8,-16,-24,-28,-32,-32,-32,-28,-24,-16,-8,0,8,16,24,28,32};
static int dy[]={0,8,16,24,28,32,32,32,28,24,16,8,0,-8,-16,-24,-28,-32,-32,-32,-28,-24,-16,-8};
/* Precomputed GPU packets. Only the label changes between frames. */
extern int gpu_sys_command(int,int,char *);
static unsigned int platter[]={/* PLATTER */,0};
static void record(void){
    unsigned int *packet;
    for(packet=platter;*packet;packet+=8)
        gpu_sys_command(*packet,2,(char *)(packet+1));
}
static void marker(int a,int c){
    box(316+dx[a],228+dy[a],8,8,c);
    box(316-dx[a],230-dy[a],8,4,c);
}
static void bars(void){
    int f;
    box(0,0,640,28,PAPER);
    box(0,452,640,28,PAPER);
    if(ui==MENU)box(8,0,64,28,INK);
    text(24,6,"File",ui==MENU?WHITE:INK);
    center(6,title[0]?title:"SD PLAYER",INK);
    text(536,6,"Alt Menu",INK);
    if(ui==OPEN){
        text(16,458,"SD / FAT32",INK);
        center(458,"RGB   565   AV   PCM",INK);
        text(504,458,"Esc Cancel",INK);
        return;
    }
    if(mode){
        text(16,458,active?"P Stop":"P Replay",INK);
        if(mode==MUSIC || mode==MOVIE){
            text(244,458,stamp(elapsed),INK);
            text(316,458,"/",INK);
            text(332,458,stamp(total),INK);
        }
    }else text(16,458,"O Open",INK);
    text(508,458,"H Hide bars",INK);
    if(ui==MENU){
        box(12,32,152,64,BLACK);
        box(8,28,152,64,PAPER);
        box(12,34+choice*26,144,26,PANEL);
        f=choice?INK:WHITE;
        text(24,39,"Open        O",f);
        text(24,65,"Exit        Q",choice?WHITE:INK);
    }
}
static unsigned int shown[2];
static int bars_dirty;
static void draw(void){
    int clean,controls;
    clean=!painted[page];
    controls=clean || bars_dirty || ui!=DECK || mode!=MUSIC || shown[page]!=elapsed;
    if(clean){
        box(0,0,640,480,INK);
        if(ui==OPEN)browser();
        else if(mode==MUSIC)record();
        else {
            frame(104,136,432,196,PANEL);
            frame(112,144,416,180,GROOVE);
            center(182,mode?formats[mode-PHOTO]:"SD PLAYER",MINT);
            center(222,title[0]?title:"RGB   565   AV   PCM",WHITE);
            center(270,mode?"P  Replay    O  Open":"O  Open a file",AMBER);
        }
        painted[page]=1;
    }
    if(ui!=OPEN){
        if(mode==MUSIC){
            if(!clean)marker(angle[page],LABEL);
            marker(phase,WHITE);angle[page]=phase;
        }
        if(controls){
            box(0,396,640,28,INK);
            if(!hidden || !active)center(400,state,MINT);
        }
    }
    if(controls){
        if(!hidden || ui!=DECK)bars();
        else {box(0,0,640,28,INK);box(0,452,640,28,INK);}
        shown[page]=elapsed;
        if(bars_dirty)bars_dirty--;
    }
    gpu_present();page^=1;refresh=0;
}
static int idle(void){
    unsigned int i;
    h_out(0x4a1f);
    for(i=0;i<30000;i++)if(!(h_in(0x4a)&1))return 1;
    return 0;
}
static void stop(void){
    state=idle()?"Stopped":"SD still busy";
    active=0;hidden=0;invalidate();
}
static void play(void){
    int i;
    if(!mode)return;
    stop();ui=DECK;
    if((h_in(0x4a)&9)!=8){state="SD not ready";return;}
    elapsed=partial=phase=0;
    if(mode==MUSIC){
        state="Loading PCM";
        draw();draw();
    }
    h_out(0x4a00);
    for(i=0;i<11;i++)h_out(0x4b00|(unsigned char)keyname[i]);
    h_out(0x4a00|mode);
    last=spun=ticks();
    state="Playing   /   PCM 48 kHz";
    active=1;refresh=1;bars_dirty=2;
}
static void update(void){
    int s;
    unsigned int now;
    if(!active)return;
    s=h_in(0x4a);
    now=ticks();
    if((s&4) || !(s&1)){
        if(s&4)state="Media error - check format and SD layout";
        else {
            elapsed=total;
            state=(s&32)?"Finished / audio underrun":"Finished";
        }
        active=hidden=0;invalidate();return;
    }
    if(mode!=MUSIC && mode!=MOVIE)return;
    if(s&2){
        partial+=now-last;
        while(partial>=100){
            partial-=100;
            if(elapsed<total)elapsed++;
        }
    }
    last=now;
    if(mode==MUSIC && now-spun>=8){
        spun=now;phase=(phase+1)%24;refresh=1;
        if(s&32)state="Playing / audio underrun";
    }
}
static void open_files(void){
    int i;
    if(active)stop();
    hidden=0;ui=OPEN;depth=0;load_dir(0);
    for(i=0;i<count;i++){
        if(kind[i] && reachable[i]){selected=i;break;}
    }
}
static void choose(int k){
    int i;
    i=selected;
    if(k==27){ui=DECK;invalidate();return;}
    if(k=='R'){open_files();return;}
    if(k==8 && depth){depth--;load_dir(back[depth]);return;}
    if(!count)return;
    problem=0;
    if(k==17){
        if(i)selected--;
        else if(first){load_dir(first-1);return;}
    }
    if(k==18){
        if(i+1<count)selected++;
        else if(more){load_dir(first+ROWS);return;}
    }
    if(k==23 && first){load_dir(first-ROWS);return;}
    if(k==24 && more){load_dir(first+ROWS);return;}
    if(k==21)selected=0;
    if(k==22)selected=count-1;
    if(k==13){
        if(folder[i]){
            if(depth==MAX_DEPTH)problem="Directory too deep";
            else{
                back[depth]=first+i;
                depth++;copy32(&parents[depth],&cluster[i]);
                strcpy(path[depth],names[i]);load_dir(0);return;
            }
        }else if(!kind[i])problem="Supported: .RGB  .565  .AV  .PCM";
        else if(!reachable[i])problem="Playback requires first SD root cluster";
        else{
            mode=kind[i];total=duration[i];
            strcpy(title,names[i]);memcpy(keyname,shortname[i],11);
            play();return;
        }
    }
    invalidate();
}
static void input(int k){
    if(k==256){
        if(active && mode!=MUSIC)stop();
        ui=ui==MENU?DECK:MENU;choice=hidden=0;invalidate();return;
    }
    if(ui==OPEN){choose(k);return;}
    if(k=='Q'){quit=1;return;}
    if(k=='O'){open_files();return;}
    if(k==27){
        if(active && mode!=MUSIC){stop();return;}
        ui=ui==MENU?DECK:MENU;choice=0;hidden=0;invalidate();return;
    }
    if(ui==MENU){
        if(k==17 || k==18){choice^=1;refresh=1;}
        if(k==13){if(choice)quit=1;else open_files();}
        return;
    }
    if(k=='P'){if(active)stop();else play();}
    if(k=='H' && (!active || mode==MUSIC)){hidden^=1;bars_dirty=2;refresh=1;}
}
int main(void){
    int k;
    if(!idle())return 1;
    h_out(0x4a15);
    if(gpu_init())return 1;
    open_files();
    while(!quit){
        update();
        if(refresh && (!active || mode==MUSIC))draw();
        k=key();
        if(k)input(k);
    }
    idle();gpu_shutdown();return 0;
}

