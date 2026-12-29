/* Read-only 8.3 directory browser. CF through the OS, SD via CMD 16h. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int h_in(unsigned int) __z88dk_fastcall;
extern int h_out(unsigned int) __z88dk_fastcall;
extern int h_readdir(char *) __z88dk_fastcall;
extern int l80_syscall(int,int,int,int);
#define ROWS 8
#define MAX_DEPTH 16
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
static int drive,depth,selected,first,count,more,details;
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
static int accept_entry(int *skip)
{
    char *s;
    int i,c;
    if(entry[0]==229 || entry[0]=='.' || (entry[11]&8)) return 0;
    if(*skip) { --*skip; return 0; }
    if(count==ROWS) { more=1; return 1; }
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
    cluster[count].hi=drive ? word(entry+20)&4095 : 0;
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
                if(accept_entry(&skip)) return 1;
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

static int list_cf(int skip)
{
    int err;
    if(l80_syscall(9,(int)"",parents[depth].lo,0)==-1) return 0;
    for(;;) {
        err=h_readdir(entry);
        if(err) return err==0x24;
        if(accept_entry(&skip)) return 1;
    }
}

static void load_dir(int position)
{
    int ok;
    details=0;
    count=more=0;
    problem=0;
    first=position&~7;
    selected=position-first;
    if(drive) {
        ok=mount_sd() && list_sd(first);
        if(!ok) problem="SD unavailable / FAT32 read error";
    } else if(!list_cf(first)) problem="CF directory read error";
    if(problem) count=more=0;
    if(selected>=count) selected=count ? count-1 : 0;
}

static char number[12];
static Wide place[10]={{51712,15258},{57600,1525},{38528,152},{16960,15},{34464,1},{10000,0},{1000,0},{100,0},{10,0},{1,0}};
static Wide ordinal;
static char *decimal(Wide *value)
{
    char *p;
    int i,c;
    Wide n;
    copy32(&n,value);
    p=number;
    for(i=0;i<10;++i) {
        c='0';
        while(!less(&n,&place[i])) { sub32(&n,&place[i]); ++c; }
        if(c!='0' || p!=number || i==9) *p++=c;
    }
    *p=0;
    return number;
}
static void bevel(int x,int y,int w,int h)
{
    box(x,y,w,h,BLACK);
    box(x,y,w-4,h-2,WHITE);
    box(x+4,y+2,w-8,h-4,GRAY);
}

static void icon(int x,int y,int dir,int color)
{
    if(dir) {
        box(x,y,12,5,BLACK);
        box(x,y+3,24,13,BLACK);
        box(x+4,y+2,4,4,YELLOW);
        box(x+4,y+5,16,9,YELLOW);
        box(x+4,y+7,16,1,WHITE);
    } else {
        box(x+4,y,16,17,BLACK);
        box(x+8,y+1,8,15,WHITE);
        box(x+8,y+4,8,3,color);
        box(x+8,y+10,8,1,73);
    }
}
static void disk(int y,int sd)
{
    int color;
    color=sd==drive ? BLUE : GRAY;
    box(60,y,120,32,color);
    box(68,y+6,28,20,BLACK);
    box(72,y+8,20,16,sd ? 35 : 146);
    box(76,y+10,12,5,sd ? YELLOW : WHITE);
    box(84,y+19,4,3,28);
    text(104,y+8,sd ? "D: SD" : "C: CF",color==BLUE ? WHITE : BLACK);
}
static void draw_files(void)
{
    int i,y,c,top;
    gpu_scroll(0,0);
    gpu_clear(SEA);
    box(0,0,640,28,GRAY);
    text(12,6,"Pixel Desk    File    View    Window    Help",BLACK);
    text(508,6,"Z80  /  332",BLUE);
    box(44,54,576,372,1);
    bevel(36,46,576,372);
    box(44,51,560,24,BLUE);
    bevel(48,54,20,18);
    box(52,62,12,2,BLACK);
    text(200,55,"File Manager  -  Pixel Desk",WHITE);
    text(556,55,"v  ^",WHITE);
    text(56,81,"File    Disk    Tree    Options    Help",BLACK);
    box(48,103,552,2,73);
    box(48,105,552,1,WHITE);
    disk(114,0); disk(150,1);
    text(64,193,"Directory",BLACK);
    box(56,214,128,162,WHITE);
    top=depth>5 ? depth-5 : 0;
    for(i=top;i<=depth;++i) {
        y=222+24*(i-top);
        if(i==depth) box(60,y,120,19,BLUE);
        c=i==depth ? WHITE : BLACK;
        text(64,y+1,i ? "+" : "/",c);
        text(80,y+1,i ? path[i] : drive ? "SD CARD" : "CF CARD",c);
    }
    box(192,114,404,262,BLACK);
    box(196,116,396,258,WHITE);
    box(196,116,396,26,GRAY);
    text(216,121,"Name",BLACK);
    text(384,121,"Type",BLACK);
    text(480,121,"Size (B)",BLACK);
    if(problem) text(216,164,problem,224);
    else if(!count) text(216,164,"Empty directory",73);
    for(i=0;i<count;++i) {
        y=148+i*28;
        c=i==selected ? WHITE : BLACK;
        if(i==selected) box(200,y-3,388,24,BLUE);
        icon(212,y,folder[i],drive ? 228 : 18);
        text(248,y,names[i],c);
        text(384,y,folder[i] ? "Folder" : "File",c);
        if(!folder[i]) text(480,y,decimal(&size[i]),c);
    }
    text(56,388,drive ? "FAT32" : "FAT16",BLUE);
    text(196,388,"First",BLACK);
    ordinal.lo=count ? first+1 : 0;
    text(248,388,decimal(&ordinal),BLACK);
    if(more) text(316,388,"More >",BLUE);
    text(492,388,"Read only",73);
    if(details && count) {
        box(164,184,340,132,BLACK);
        bevel(156,176,340,132);
        box(164,180,324,22,BLUE);
        text(176,183,"Properties",WHITE);
        icon(180,218,0,18);
        text(220,218,names[selected],BLACK);
        text(180,244,"Bytes",BLACK);
        text(268,244,decimal(&size[selected]),BLACK);
        text(180,274,"Use Shell to run programs",BLUE);
        bevel(416,272,60,22);
        text(436,275,"OK",BLACK);
    }
    box(0,448,640,32,GRAY);
    text(8,456,"1 CF  2 SD  Up/Down  Enter Open  Back Parent  PgUp/Dn  R Refresh  Q Desk",0);
    gpu_present();
}

extern int desk_input(void);
extern int cx,cy;
void files(int which)
{
    int k,pos,i;
    drive=which; depth=0; parents[0].lo=parents[0].hi=0;
    load_dir(0);
    for(;;) {
        draw_files();
        k=desk_input();
        if(!details && k==256) {
            if(cx>=48 && cx<72 && cy>=51 && cy<76) k='q';
            else if(cx>=60 && cx<180 && cy>=114 && cy<146) k='1';
            else if(cx>=60 && cx<180 && cy>=150 && cy<182) k='2';
            else if(cx>=196 && cx<592 && cy>=145 && cy<369) {
                i=(cy-145)/28;
                if(i<count) { selected=i; k=13; }
            } else if(cy>=380 && cy<410 && cx>=300 && cx<384) k=24;
            else if(cy>=380 && cy<410 && cx>=184 && cx<300) k=23;
            else if(cx>=56 && cx<184 && cy>=214 && cy<376) k=8;
        }
        if(k==257) k=depth ? 8 : 'q';
        if(k>='A' && k<='Z') k+=32;
        pos=first+selected;
        if(details) { details=0; continue; }
        if(k=='q' || k==27) return;
        if(k=='1' || k=='2' || k==9) {
            drive=k==9 ? !drive : k-'1';
            depth=0; parents[0].lo=parents[0].hi=0; load_dir(0);
        } else if(k=='r') load_dir(0);
        else if(k==17 || k=='w') {
            if(selected) --selected;
            else if(first) load_dir(first-1);
        } else if(k==18 || k=='s') {
            if(selected+1<count) ++selected;
            else if(more && first<32752) load_dir(first+ROWS);
        } else if(k==23 && first) load_dir(first-ROWS);
        else if(k==24 && more && first<32752) load_dir(first+ROWS);
        else if(k==8 || k==127 || k==20 || k=='a') {
            if(depth) { --depth; load_dir(back[depth]); }
            else load_dir(0);
        } else if((k==13 || k==19 || k=='d' || k==21 || k=='j') && count && !problem) {
            if(!folder[selected]) details=1;
            else if(depth==MAX_DEPTH) problem="Depth limit reached";
            else {
                back[depth]=pos;
                ++depth; copy32(&parents[depth],&cluster[selected]);
                for(i=0;i<13;++i) path[depth][i]=names[selected][i];
                load_dir(0);
            }
        }
    }
}
