/* DUSK desktop. All apps share the same process, heap-free state and GPU. */
#include "/LIB80/INCLUDE/MOUSE.H"
#include "/LIB80/INCLUDE/STRING.H"
extern int l80_syscall(int,int,int,int);
extern int h_out(unsigned int) __z88dk_fastcall;
extern int h_readdir(char *) __z88dk_fastcall;
extern int gpu_sys_init(void);
extern int gpu_sys_present(void);
extern int gpu_sys_shutdown(void);
extern int gpu_sys_command(int,int,char *);
#define FILES 0
#define CLOCK 1
#define BLOCKS 2
#define PAINT 3
#define INFO 4
#define NOTES 5
#define TERM 6
#define CALC 7
#define N 8
#define BLACK 0
#define INK 1
#define DEEP 6
#define SEA 15
#define SKY 95
#define ICE 191
#define WHITE 255
#define PAPER 219
#define GRAY 146
#define SHADE 73
#define GOLD 248
#define PINK 238
#define MINT 126
#define RED 228
#define BLUE 47
#define PURPLE 107
#define SYS l80_syscall

char *names[]={"Files","Clock","Mosaic","Paint","System","Notes","Console","Calc"};
int wx[]={104,356,244,112,120,144,132,204};
int wy[]={40,52,36,44,52,100,88,74};
int ww[]={464,256,328,500,432,440,472,256};
int wh[]={332,292,368,360,348,308,304,300};
int accent[]={GOLD,PINK,MINT,BLUE,SKY,WHITE,BLACK,PAPER};
int opened[N],order[N],visible,front=-1;
int mx=320,my=212,menu,menurow,drag,grabx,graby,done,confirm;
int page,refresh,base[2],x,y,w,h;
unsigned int pkt[7];
/* Paint display list. Capture only complete committed strokes, keyed to
 * the current canvas geometry. A record stores the opcode and nine used
 * bytes. The FIFO reads four more ignored bytes, including at the end. */
#define LIST_BYTES 3600
unsigned char displayList[LIST_BYTES+5], *tail;
int cached,recording,fullList;
void resetlist(void){
    cached=fullList=0;tail=displayList;*tail=0;
}
void capture(unsigned int opcode) __z88dk_fastcall __naked {
#asm
    ld de,(_tail)
    ld bc,_displayList+3600
    ld a,d
    cp b
    jr c,dusk_store
    jr nz,dusk_full
    ld a,e
    cp c
    jr c,dusk_store
.dusk_full
    ld hl,1
    ld (_fullList),hl
    ret
.dusk_store
    ld a,l
    ld (de),a
    inc de
    ld hl,_pkt
    ld bc,9
    ldir
    ld (_tail),de
    ret
#endasm
}
unsigned char quota=24;
int pending;
void service_pointer(void);
void replay(void) __naked {
#asm
    ld hl,_displayList
.dusk_next
    ld a,(hl)
    or a
    ret z
    ld b,a
    ld c,2
    push hl
    inc hl
    ld a,42
    rst 8
    pop hl
    jr nc,dusk_sent
    cp 0x55
    ret nz
    push hl
    ld b,100
    ld a,44
    rst 8
    pop hl
    ret c
    jr dusk_next
.dusk_sent
    push hl
    call dusk_yield
    pop hl
    ld de,10
    add hl,de
    jr dusk_next
#endasm
}

unsigned int seconds,mins,hours,fraction,stamp,busy,loadpct;
char timebuf[]="00:00:00";
char digits[7];
unsigned int ticks(void){
    unsigned int t[2];
    SYS(3,0,(int)t,0);
    return t[0];
}
int clamp(int a,int max){return a<0?0:(a>max?max:a);}
int hit(int a,int b,int c,int d){return mx>=a && my>=b && mx<a+c && my<b+d;}
void invalidate(void){base[0]=base[1]=0;refresh=1;}
/* sccz80 pushes words left to right. Pack directly from the stack,
   keeping syscall 42 and its FIFO backpressure contract. */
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
    jr dusk_shape
#endasm
}
void line(int a,int b,int c,int d,int f) __naked {
#asm
    ld a,5
.dusk_shape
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
    ld hl,(_recording)
    dec l
    jr nz,dusk_normal
    push af
    ld l,a
    call _capture
    pop af
.dusk_normal
    ld b,a
    ld c,2
    jr dusk_push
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
.dusk_push
    push bc
    ld hl,_pkt
    ld a,42
    rst 8
    pop bc
    jr nc,dusk_yield
    cp 0x55
    ret nz
    push bc
    ld b,100
    ld a,44
    rst 8
    pop bc
    ret c
    jr dusk_push
.dusk_yield
    ld hl,_quota
    dec (hl)
    ret nz
    ld (hl),24
    jp _service_pointer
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
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld hl,0
    ld (_pkt+6),hl
    ld h,b
    ld l,c
.dusk_char
    ld a,d
    cp 2
    jr c,dusk_inside
    ret nz
    ld a,e
    cp 121
    ret nc
.dusk_inside
    ld a,(hl)
    or a
    ret z
    cp 32
    jr z,dusk_space
    ld (_pkt+4),a
    ld (_pkt),de
    push hl
    push de
    ld bc,0x0901
    call dusk_push
    pop de
    pop hl
.dusk_space
    inc hl
    ld a,e
    add a,8
    ld e,a
    jr nc,dusk_char
    inc d
    jr dusk_char
#endasm
}
char *num(unsigned int v){
    int i;
    i=6;
    do{digits[--i]=48+v%10;v/=10;}while(v);
    return digits+i;
}
void bevel(int a,int b,int c,int d,int bg,int sun,int shadow){
    box(a,b,c,d,shadow);box(a,b,c-4,d-3,sun);
    box(a+4,b+3,c-8,d-6,bg);
}
void button(int a,int b,int c,char *s,int on){
    box(a+4,b,c-8,24,BLACK);box(a,b+3,c,18,BLACK);
    box(a+4,b+2,c-8,20,on?BLACK:WHITE);
    text(a+(c-8*strlen(s))/8*4,b+4,s,on?WHITE:BLACK);
}
unsigned int cursorPkt[2];
void cursor(int enabled){
    cursorPkt[0]=(mx&255)|(my<<8);cursorPkt[1]=(mx>>8)|((my>>8)<<2)|(enabled?8:0);
    gpu_sys_command(17,0,(char*)cursorPkt);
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
/* Half-widths of 4-pixel clock bands, sampled at pixel centers. */
unsigned char band32[]={32,32,32,28,28,24,20,12,0};
unsigned char band96[]={96,96,96,96,96,92,92,92,88,88,88,84,80,80,76,72,68,64,60,56,48,44,32,20,0};
unsigned char band88[]={88,88,88,88,88,84,84,84,80,80,76,76,72,68,68,64,60,52,48,40,32,20,0};
unsigned char band80[]={80,80,80,80,76,76,76,76,72,72,68,64,64,60,56,52,44,40,32,16,0};
void disc(int a,int b,unsigned char *p,int col){
    int u,v,t;
    v=0;
    while(*p){
        u=*p;t=v;
        do{p++;v+=4;}while(*p==u);
        if(!t)box(a-u,b-v,u+u,v+v,col);
        else{box(a-u,b+t,u+u,v-t,col);box(a-u,b-v,u+u,v-t,col);}
    }
}
void icon(int id,int a,int b){
    int c;
    c=accent[id];
    box(a+4,b+5,32,28,INK);
    box(a,b,32,28,c);
    if(id==FILES){
        box(a,b-4,16,6,GOLD);box(a,b+6,32,3,WHITE);box(a,b+10,32,16,252);
    }else if(id==CLOCK){
        box(a+4,b+3,24,22,WHITE);box(a+16,b+6,4,10,INK);box(a+16,b+14,8,3,INK);
    }else if(id==BLOCKS){
        box(a,b,32,28,INK);box(a+4,b+5,12,10,MINT);box(a+16,b+16,12,10,PINK);box(a+4,b+16,12,10,GOLD);
    }else if(id==PAINT){
        box(a+4,b+4,24,20,WHITE);box(a+8,b+8,8,8,RED);box(a+16,b+13,8,8,BLUE);
        line(a+10,b+23,a+29,b+2,BLACK);
    }else if(id==INFO){
        box(a+4,b+4,24,16,DEEP);box(a+12,b+21,8,7,SHADE);box(a+4,b+26,24,3,PAPER);
    }else if(id==NOTES){
        box(a,b,32,5,RED);box(a+4,b+10,24,2,GRAY);box(a+4,b+16,24,2,GRAY);box(a+4,b+22,16,2,GRAY);
    }else if(id==CALC){
        box(a+4,b+3,24,7,INK);
        text(a+4,b+11,"+ =",BLACK);
    }else text(a+4,b+6,">_",MINT);
}
int minw[]={464,248,280,364,424,264,472,220};
int minh[]={232,288,328,248,336,170,194,236};
int tx,ty,tw,th,tracking;
#define DESK 114
void roundbox(int a,int b,int c,int d,int f){
    box(a+8,b,c-16,d,f);
    box(a+4,b+2,4,d-4,f);box(a+c-8,b+2,4,d-4,f);
    box(a,b+6,4,d-12,f);box(a+c-4,b+6,4,d-12,f);
}
void wallpaper(void){
    int i,a,b;
    box(0,0,640,448,DESK);
    for(i=0;i<N;i++){
        b=7+i*55;
        icon(i,28,b);
        a=44-4*strlen(names[i]);
        box(a-4,b+34,8*strlen(names[i])+8,17,WHITE);
        text(a,b+34,names[i],BLACK);
    }
}
void taskbar(void){
    int i;
    box(0,448,640,32,BLACK);
    box(0,450,640,28,WHITE);
    box(8,454,20,20,BLACK);box(12,456,12,10,WHITE);
    box(16,469,8,2,WHITE);
    text(36,456,"Start",BLACK);
    for(i=0;i<N;i++)if(opened[i]){
        box(84+60*i,453,60,22,front==i?BLACK:PAPER);
        text(84+60*i+(60-8*strlen(names[i]))/8*4,456,names[i],front==i?WHITE:BLACK);
    }
    timebuf[5]=0;text(580,456,timebuf,BLACK);timebuf[5]=':';
}
void startmenu(void){
    int i,b;
    roundbox(4,152,196,296,BLACK);roundbox(8,154,188,290,WHITE);
    for(i=0;i<=N;i++){
        b=158+31*i;
        if(menurow==i)box(12,b,180,31,BLACK);
        box(24,b+7,20,17,menurow==i?WHITE:BLACK);
        box(28,b+9,12,13,i==N?RED:accent[i]);
        text(56,b+7,i==N?"Exit to Shell":names[i],menurow==i?WHITE:BLACK);
    }
}

/* Shared CF workspace. Commands never run another application. */
#define ROWS 15
#define PERPAGE ((wh[FILES]-152)/20)
unsigned char entry[32];
char files[ROWS][13],dirpath[64]="/",selection[13],source[13],value[13],io[512];
unsigned int sizes[ROWS];
char units[ROWS];
int dirs[ROWS],cwd,sourceDir,offset,count,extra,sel,op;
char *status="Select a folder or file";
char *tools[]={"Up","Folder","New","Rename","Copy","Paste","Delete"};
char *asks[]={"","New folder","New empty file","Rename to","","Copy as","Delete? Y / N"};
char history[11][54],command[49];
int clen,verify,termDirty[2];
char *target,*dest;
int service;
/* Carry, not HL, reports success for metadata calls (HL can be FFFF). */
int mutate(void) __naked {
#asm
    ld a,(_service)
    ld hl,(_target)
    ld de,(_cwd)
    ld bc,(_cwd)
    cp 17
    jr nz,do_mutation
    ld de,(_dest)
.do_mutation
    rst 8
    ld hl,0
    ret c
    inc hl
    ret
#endasm
}
int change(int id,char *a,char *b){
    service=id;target=a;dest=b;
    return mutate();
}
int equal(char *a,char *b){return !strcmp(a,b);}
int valid(char *s){
    int n,dot;
    n=dot=0;
    while(*s){
        if(*s=='.'){
            if(dot || !n)return 0;
            dot=1;n=0;
        }else{
            if(*s=='/' || *s==92 || *s<33 || *s==':')return 0;
            n++;if(n>(dot?3:8))return 0;
        }
        s++;
    }
    return n!=0;
}
void listing(void){
    int i,k,j,err;
    char *s;
    count=sel=extra=0;
    if(SYS(9,(int)"",cwd,0)==-1){status="Cannot read CF";return;}
    k=offset;
    for(;;){
        err=h_readdir((char *)entry);
        if(err){if(err!=36)status="CF read error";break;}
        if(entry[0]==229 || entry[0]=='.' || (entry[11]&8))continue;
        if(k){k--;continue;}
        if(count==PERPAGE){extra=1;break;}
        s=files[count];j=0;
        for(i=0;i<11;i++){
            if(entry[i]==32)continue;
            if(i==8)s[j++]='.';
            s[j++]=entry[i];
        }
        s[j]=0;dirs[count]=entry[11]&16;
        sizes[count]=entry[28]|((unsigned int)entry[29]<<8);
        units[count]='B';
        if(entry[30] || entry[31]){
            if(entry[31]>=4){
                units[count]='M';
                sizes[count]=(entry[30]>>4)+((unsigned int)entry[31]<<4);
            }else{
                units[count]='K';
                sizes[count]=(sizes[count]>>10)+((unsigned int)entry[30]<<6)+((unsigned int)entry[31]<<14);
            }
        }
        count++;
    }
}
int cd(char *s){
    int n,d;
    n=strlen(dirpath);
    if(equal(s,"/")){cwd=0;dirpath[1]=0;}
    else if(equal(s,"..")){
        if(n>1){
            n--;while(n>1 && dirpath[n-1]!='/')n--;
            strcpy(io,dirpath);io[n]=0;
            if(n>1)io[n-1]=0;
            d=n==1?0:SYS(11,(int)io,0,0);
            if(d==-1)return 0;
            cwd=d;dirpath[n]=0;
        }
    }else{
        if(!valid(s) || n+strlen(s)>60)return 0;
        d=SYS(11,(int)s,cwd,0);
        if(d==-1)return 0;
        cwd=d;strcat(dirpath,s);strcat(dirpath,"/");
    }
    offset=0;listing();invalidate();return 1;
}
int copyfile(int from,char *s,char *out){
    int n,ok;
    if(SYS(6,(int)s,from,0)==-1)return 0;
    if(!change(12,out,0)){SYS(8,0,0,0);return 0;}
    ok=1;
    do{
        n=SYS(7,(int)io,0,512);
        if(n<0 || (n && SYS(13,(int)io,0,n)!=n)){ok=0;break;}
    }while(n==512);
    SYS(8,0,0,0);
    if(ok && change(14,0,0))return 1;
    SYS(15,0,0,0);return 0;
}
int operation(int id,char *a,char *b){
    int ok;
    ok=0;
    if(!valid(a) || ((id==3 || id==5) && !valid(b)))return 0;
    if(id==1)ok=change(18,a,0);
    if(id==2 && change(12,a,0)){
        ok=change(14,0,0);
        if(!ok)SYS(15,0,0,0);
    }
    if(id==3)ok=change(17,a,b);
    if(id==5)ok=copyfile(sourceDir,a,b);
    if(id==6)ok=change(16,a,0);
    if(id==7)ok=change(19,a,0);
    if(ok){
        if(id==7 || (id==6 && cwd==sourceDir && equal(source,a)))source[0]=0;
        offset=0;listing();invalidate();
    }
    return ok;
}
void nextpage(int delta){
    if(delta>0 && extra)offset+=PERPAGE;
    else if(delta<0 && offset)offset-=PERPAGE;
    else return;
    listing();
}
void fileview(void){
    int i,b;
    char *s;
    s=dirpath;if(strlen(s)>46)s+=strlen(s)-46;
    text(x+12,y+34,"CF:",INK);text(x+40,y+34,s,INK);
    for(i=0;i<7;i++)button(x+8+64*i,y+56,64,tools[i],0);
    bevel(x+8,y+86,w-16,h-134,WHITE,SHADE,WHITE);
    for(i=0;i<count;i++){
        b=y+94+i*20;
        if(i==sel)box(x+16,b,w-32,19,DEEP);
        box(x+24,b+4,16,11,dirs[i]?GOLD:GRAY);
        text(x+52,b+1,files[i],i==sel?WHITE:INK);
        text(x+248,b+1,dirs[i]?"<DIR>":"FILE",i==sel?ICE:SHADE);
    }
    for(i=0;i<count;i++)if(!dirs[i]){
        b=y+95+i*20;
        text(x+w-112,b,num(sizes[i]),i==sel?ICE:SHADE);
        glyph(x+w-60,b,units[i],i==sel?ICE:SHADE);
    }
    if(!count)text(x+32,y+104,"Empty folder",SHADE);
    text(x+12,y+h-34,status,INK);
    button(x+292,y+h-38,60,"Enter",0);
    button(x+356,y+h-38,44,"<",0);button(x+404,y+h-38,44,">",0);
    if(op){
        bevel(x+56,y+110,352,110,PAPER,WHITE,INK);
        text(x+76,y+124,asks[op],INK);
        box(x+76,y+151,304,22,WHITE);
        text(x+84,y+154,op==6?selection:value,INK);
        button(x+220,y+182,80,"OK",1);button(x+304,y+182,84,"Cancel",0);
    }
}
int upper(int k){return k>=97 && k<=122?k-32:k;}
void filekey(int k,int a,int b){
    int i,ok,n;
    refresh=1;
    if(op){
        if(k==256){
            if(hit(x+220,y+182,80,24))k=13;
            else if(hit(x+304,y+182,84,24))k=27;
        }
        if(k==27 || (op==6 && upper(k)=='N')){op=0;return;}
        if(op==6 && upper(k)=='Y')k=13;
        if(k==13){
            if(op==6)ok=operation(dirs[sel]?7:6,selection,0);
            else if(op==3)ok=operation(3,selection,value);
            else if(op==5)ok=operation(5,source,value);
            else ok=operation(op,value,0);
            status=ok?"Done":"Failed - check name / CF";op=0;return;
        }
        n=strlen(value);
        if(op==6)return;
        if(k==8 && n)value[n-1]=0;
        if(k>32 && k<127 && n<12){value[n]=upper(k);value[n+1]=0;}
        return;
    }
    if(k==17 && sel)sel--;
    if(k==18 && sel+1<count)sel++;
    if(k==23 || (k==256 && hit(x+356,y+h-38,44,24)))nextpage(-1);
    if(k==24 || (k==256 && hit(x+404,y+h-38,44,24)))nextpage(1);
    if(k==256 && b>=94 && b<94+20*PERPAGE && (b-94)/20<count){
        i=(b-94)/20;
        if(i==sel && dirs[i])k=13;
        sel=i;
    }
    if(k==256 && hit(x+292,y+h-38,60,24))k=13;
    if(k==13 && count){
        if(dirs[sel])status=cd(files[sel])?"Folder opened":"Cannot enter";
        else status="Files are not executable here";
    }
    i=-1;
    if(k==256 && b>=56 && b<80 && a>=8 && a<456)i=(a-8)/64;
    if(k==8)i=0;
    if(k==25)i=6;
    if(i<0)return;
    if(!i){cd("..");status="CF browser";return;}
    if((i==3 || i==4 || i==6) && !count)return;
    if(count)strcpy(selection,files[sel]);
    if(i==4){
        if(dirs[sel]){status="Copy files only";return;}
        strcpy(source,selection);sourceDir=cwd;status="Copied - choose Paste";return;
    }
    if(i==5 && !source[0]){status="Copy a file first";return;}
    op=i;value[0]=0;
    if(i==5)strcpy(value,source);
}
void logline(char *s){
    int i;
    termDirty[0]=termDirty[1]=1;
    for(i=0;i<10;i++)strcpy(history[i],history[i+1]);
    if(strlen(s)>53){memcpy(history[10],s,53);history[10][53]=0;}
    else strcpy(history[10],s);
}
char *arg(char *s){
    while(*s && *s!=' ')s++;
    if(*s)*s++=0;
    while(*s==' ')s++;
    return s;
}
void execute(void){
    char *a,*b;
    int i,id,ok;
    logline(command);
    a=arg(command);b=arg(a);id=0;
    if(equal(command,"HELP")){
        logline("DIR  MORE  CD name|..|/  CLS  TIME  EXIT");
        logline("MD RD TOUCH DEL REN old new COPY src dst");return;
    }
    if(equal(command,"EXIT")){refresh=2;return;}
    if(equal(command,"CLS")){for(i=0;i<11;i++)history[i][0]=0;return;}
    if(equal(command,"TIME")){logline(timebuf);return;}
    if(equal(command,"CD")){
        if(*a && !cd(a))logline("Directory not found");
        else logline(dirpath);
        return;
    }
    if(equal(command,"DIR") || equal(command,"MORE")){
        if(command[0]=='D'){offset=0;listing();}else nextpage(1);
        for(i=0;i<count;i++){
            strcpy(io,dirs[i]?"<DIR>  ":"       ");strcat(io,files[i]);logline(io);
        }
        if(extra)logline("MORE for next page");
        invalidate();
        if(!count)logline("Empty");return;
    }
    if(equal(command,"MD") || equal(command,"MKDIR"))id=1;
    if(equal(command,"TOUCH"))id=2;
    if(equal(command,"REN"))id=3;
    if(equal(command,"COPY"))id=5;
    if(equal(command,"DEL"))id=6;
    if(equal(command,"RD") || equal(command,"RMDIR"))id=7;
    if(!id){logline("Unknown command. Type HELP.");return;}
    if(id>=6){
        if(!valid(a)){logline("Invalid name");return;}
        verify=id;strcpy(selection,a);logline("Confirm delete [Y/N]");return;
    }
    i=sourceDir;sourceDir=cwd;ok=operation(id,a,b);sourceDir=i;
    logline(ok?"OK":"Failed - check name / CF");
}
void consolekey(int k){
    if(k==256)return;
    refresh=1;k=upper(k);
    if(verify){
        if(k=='Y')logline(operation(verify,selection,0)?"OK":"Failed");
        else logline("Cancelled");
        verify=0;return;
    }
    if(k==13){execute();clen=0;}
    if(k==8 && clen)clen--;
    if(k>=32 && k<127 && clen<48)command[clen++]=k;
    command[clen]=0;
}
void prompt(void){
    box(x+12,y+h-36,w-24,24,BLACK);
    text(x+16,y+h-34,">",WHITE);text(x+32,y+h-34,command,WHITE);
    box(x+32+8*clen,y+h-19,8,2,MINT);
}
void consoleview(void){
    int i;
    box(x+8,y+32,w-16,h-40,BLACK);
    for(i=10;i>=0 && h-84-(10-i)*18>=36;i--)text(x+16,y+h-84-(10-i)*18,history[i],MINT);
    text(x+16,y+h-58,"CF:",ICE);text(x+44,y+h-58,strlen(dirpath)>50?dirpath+strlen(dirpath)-50:dirpath,ICE);
    termDirty[page]=0;prompt();
}

/* Local scratchpad, with hard newlines and soft wrapping. */
#define COLS ((ww[NOTES]-40)/8)
#define NROWS ((wh[NOTES]-100)/16)
char note[1024];
int length,caret,toprow,currow,col;
void layout(void){
    int i,r,c;
    r=c=0;
    for(i=0;i<=length;i++){
        if(i==caret){currow=r;col=c;}
        if(i==length)break;
        if(note[i]==13 || ++c==COLS){
            c=0;r++;

        }
    }
    if(currow<toprow)toprow=currow;
    if(currow>=toprow+NROWS)toprow=currow-NROWS+1;
}
int rowend(int i){
    int a;
    a=i;
    while(a<length && note[a]!=13 && a-i<COLS)a++;
    return a;
}
int rowbegin(int i){
    int j;
    j=i;while(j && note[j-1]!=13)j--;
    return i-(i-j)%COLS;
}
void noteskey(int k,int a,int b){
    int i,e,r;
    refresh=1;
    if(k==256){
        if(b<40 || b>=40+16*NROWS)return;
        i=0;r=toprow+(b-40)/16;
        while(r-- && i<length){
            e=rowend(i);
            if(e==length){i=e;break;}
            i=e+(note[e]==13);
        }
        caret=i+clamp((a-20)/8,rowend(i)-i);
    }
    if(k==20 && caret)caret--;
    if(k==19 && caret<length)caret++;
    if(k==21)caret=rowbegin(caret);
    if(k==22)caret=rowend(rowbegin(caret));
    if(k==17 || k==18){
        i=rowbegin(caret);
        if(k==17 && i)i=rowbegin(i-1);
        if(k==18){
            e=rowend(i);
            if(e<length)i=e+(note[e]==13);
        }
        caret=i+clamp(col,rowend(i)-i);
    }
    if(k==8 && caret){caret--;k=25;}
    if(k==25 && caret<length){
        length--;memmove(note+caret,note+caret+1,length-caret);
    }
    if(((k>=32 && k<127) || k==13) && length<1023){
        memmove(note+caret+1,note+caret,length-caret);
        note[caret++]=k;length++;
    }
    layout();
}
void notesview(void){
    int i,j,r;
    bevel(x+8,y+32,w-16,h-78,WHITE,SHADE,WHITE);
    i=0;
    for(r=0;r<toprow+NROWS;r++){
        j=0;
        while(i<length && note[i]!=13 && j<COLS){
            if(r>=toprow && note[i]!=32)glyph(x+20+j*8,y+40+(r-toprow)*16,note[i],INK);
            i++;j++;
        }
        if(i==length)break;
        if(j<COLS)i++;
    }
    box(x+20+8*col,y+54+(currow-toprow)*16,8,2,RED);
    text(x+16,y+h-34,"RAM only",SHADE);
    text(x+w-136,y+h-34,num(length),INK);text(x+w-96,y+h-34,"/ 1023",INK);
}

/* Vector history lets Paint survive covering, moving and minimizing. */
#define STROKES 640
/* The top two style bits store bit 8 of the two X coordinates. */
unsigned char ax[STROKES+1],bx[STROKES+1];
unsigned char ay[STROKES+1],by[STROKES+1],style[STROKES+1],ink[STROKES+1];
int dirtyPreview[2],px1,py1;
#define PW (ww[PAINT]-36)
#define PH (wh[PAINT]-120)
/* Per-axis scaling, in sixteenths of pixels with 16-bit products. */
int mapped(int v,int from,int to){
    if(from==to)return v;
    {
        unsigned int a,b,q;
        a=(unsigned int)(v>>4)*to;
        q=a/from;
        b=(a%from)*16+(v&15)*to;
        return q*16+(b+from/2)/from;
    }
}
int palette[]={0,255,146,224,244,252,28,30,31,3,71,135,227,237};
char *shapes[]={"Pen","Line","Box","Fill","Undo","Clr","Oval"};
int toolstep(void){return w>=500?64:((w-16)/28)*4;}
int paintN,tool,color,weight,sx,sy,drawing,drawn[2],moved;
int ellipse[]={0,20,38,52,61,64,61,52,38,20,0,-20,-38,-52,-61,-64,-61,-52,-38,-20,0,20,38,52,61};
void stroke(int i){
    int a,b,c,d,t,f,j,u;
    a=x+16+mapped(ax[i]+((style[i]&64)<<2),463,PW-1);c=x+16+mapped(bx[i]+((style[i]&128)<<1),463,PW-1);
    b=y+100+mapped(ay[i],239,PH-1);d=y+100+mapped(by[i],239,PH-1);
    t=style[i]&7;u=1+((style[i]>>3)&3)*2;f=ink[i];
    if(i==paintN){u=1;if(t==3)t=2;}
    if(t==4){
        int rx,ry,px,py,nx,ny;
        rx=(c-a)/2;ry=(d-b)/2;
        a+=rx;b+=ry;px=a;py=b+ry;
        for(j=1;j<=20;j++){
            nx=a+((ellipse[j]*rx)>>6);ny=b+((ellipse[j==20?5:j+5]*ry)>>6);
            line(px,py,nx,ny,f);
            for(t=1;t<u;t++){
                line(px+t,py,nx+t,ny,f);
                line(px,py+t,nx,ny+t,f);
            }
            px=nx;py=ny;
        }
    }else if(t<2){
        for(j=0;j<u;j++){
            line(a+j,b,c+j,d,f);
            if(j)line(a,b+j,c,d+j,f);
        }
    }else{
        if(a>c){j=a;a=c;c=j;}
        if(b>d){j=b;b=d;d=j;}
        if(t==3)box(a&~3,b,(c&~3)-(a&~3)+4,d-b+1,f);
        else for(j=0;j<u;j++){
            line(a,b+j,c,b+j,f);line(a,d+j,c,d+j,f);
            line(a+j,b,a+j,d,f);line(c+j,b,c+j,d,f);
        }
    }
}
void strokes(int first){
    int i;
    unsigned char *start;
    if(!first && cached){replay();first=cached;}
    for(i=first;i<paintN;i++){
        start=tail;
        recording=!fullList && i==cached;
        stroke(i);
        if(recording){
            recording=0;
            if(fullList)tail=start;
            else cached++;
            *tail=0;
        }
    }
    drawn[page]=paintN;
}
int toolbar[2];
void painttools(void){
    int i;
    int spacing,pitch;
    spacing=toolstep();pitch=w>=500?24:16;
    for(i=0;i<7;i++)button(x+12+i*spacing,y+34,spacing-4,shapes[i],i==6?tool==4:(i<4 && i==tool));
    for(i=0;i<14;i++)bevel(x+12+pitch*i,y+64,pitch,24,palette[i],i==color?INK:WHITE,i==color?WHITE:SHADE);
    for(i=0;i<3;i++)button(x+w-124+40*i,y+64,36,num(i*2+1),weight==i);
    toolbar[page]=0;
}
void paintview(void){
    painttools();
    bevel(x+8,y+92,w-16,h-102,WHITE,SHADE,WHITE);
    dirtyPreview[page]=0;
    strokes(0);
    if(paintN==STROKES)text(x+404,y+h-34,"FULL",RED);
}
void paintkey(int a,int b){
    int i,pitch;
    if(b>=34 && b<58 && a>=12){
        i=(a-12)/toolstep();
        if(i<4)tool=i;
        if((i==4 || i==5) && paintN){
            paintN=i==4?paintN-1:0;resetlist();
            drawn[0]=drawn[1]=-1;refresh=1;return;
        }
        if(i==6)tool=4;
    }
    if(b>=64 && b<88){
        pitch=w>=500?24:16;
        if(a>=12 && a<12+14*pitch)color=(a-12)/pitch;
        if(a>=w-124 && a<w-4)weight=(a-w+124)/40;
    }
    if(a>=16 && a<16+PW && b>=100 && b<100+PH){
        sx=mapped(a-16,PW-1,463);sy=mapped(b-100,PH-1,239);drawing=1;moved=0;px1=sx;py1=sy;return;
    }
    toolbar[0]=toolbar[1]=refresh=1;
}
void brush(int release){
    int a,b,i;
    if(!drawing)return;
    a=mapped(clamp(mx-wx[PAINT]-16,PW-1),PW-1,463);
    b=mapped(clamp(my-wy[PAINT]-100,PH-1),PH-1,239);
    if(release)drawing=0;
    if(paintN==STROKES)return;
    if(tool && !release && a==px1 && b==py1)return;
    if(!tool && a==sx && b==sy && (!release || moved))return;
    moved=1;px1=a;py1=b;
    i=paintN;
    ax[i]=sx;ay[i]=sy;bx[i]=a;by[i]=b;style[i]=tool+8*weight+((sx&256)>>2)+((a&256)>>1);ink[i]=palette[color];
    if(!tool || release){paintN++;sx=a;sy=b;}
    refresh=1;
}

/* Alarm clock, 60 positions clockwise from noon. */
int dial[]={0,10,21,31,41,50,59,67,74,81,87,91,95,98,99,100,99,98,95,91,87,81,74,67,59,50,41,31,21,10,0,-10,-21,-31,-41,-50,-59,-67,-74,-81,-87,-91,-95,-98,-99,-100,-99,-98,-95,-91,-87,-81,-74,-67,-59,-50,-41,-31,-21,-10,0,10,21,31,41,50,59,67,74,81,87,91,95,98,99};
void hand(int a,int b,int n,int r,int f){
    line(a,b,a+dial[n]*r/100,b-dial[n+15]*r/100,f);
}
void clockview(void){
    int i,a,b;
    a=x+128;b=y+158;
    box(a-4,b-114,8,24,INK);box(a-16,b-116,32,8,GOLD);
    disc(a-72,b-76,band32,RED);disc(a+72,b-76,band32,RED);
    box(a-80,b+68,20,26,INK);box(a+60,b+68,20,26,INK);
    disc(a,b,band96,INK);disc(a,b,band88,GOLD);disc(a,b,band80,WHITE);
    for(i=0;i<60;i+=5)box(a+(dial[i]*70/100/4)*4-4,b-dial[i+15]*70/100-3,8,6,INK);
    text(a-8,b-60,"12",INK);text(a+52,b-8,"3",INK);
    text(a-4,b+44,"6",INK);text(a-56,b-8,"9",INK);
    hand(a,b,hours%12*5+mins/12,41,INK);
    hand(a+1,b,hours%12*5+mins/12,41,INK);
    hand(a,b,mins,60,DEEP);hand(a,b,seconds,64,RED);
    box(a-4,b-4,8,8,RED);
    text(a-32,y+264,timebuf,INK);
}
char memused[]="@USED@";
char memfree[]="@FREE@";
void infoview(void){
    int i;
    i=y+44;
    text(x+20,i,"DUSK  1.0     /     Z80 SBC",DEEP);
    text(x+20,i+30,"CPU    Z80  7.3728 MHz    IM 2 / 100 Hz",INK);
    text(x+20,i+52,"RAM    64 KiB map     Boot ROM V2  16 KiB",INK);
    text(x+20,i+74,"GPU    Tang Nano 20K   640x480 RGB332",INK);
    text(x+20,i+96,"I/O    SIO  PIO  CTC   PS/2 keyboard + mouse",INK);
    text(x+20,i+118,"Disk   CF FAT16     SD FAT32 via FPGA",INK);
    text(x+20,i+140,"Audio  8-channel PSG + PCM   /   I2S",INK);
    text(x+20,i+162,"OS     Z8AP   RST 08h    Shell 1.3",INK);
    text(x+20,i+184,"Logic  ATF22V10C   GW2AR   8 MiB SDRAM",INK);
    text(x+20,i+206,mouse_active?"Input  PS/2 mouse online":"Input  keyboard only",INK);
    i+=40;
    text(x+20,i+194,"App bytes",DEEP);text(x+108,i+194,memused,INK);
    text(x+184,i+194,"Headroom",DEEP);text(x+268,i+194,memfree,INK);
    text(x+20,i+222,"UI busy",DEEP);text(x+92,i+222,num(loadpct),INK);
    text(x+124,i+222,"%",INK);box(x+144,i+224,260,12,SHADE);box(x+144,i+224,loadpct*64/100*4,12,SEA);
}

/* Mosaic: small polyominoes, including + and stairs, on an 11 x 16 board.
   A 3x3 bit mask rotates around the central cell. */
int pieces[]={186,409,151,146,201,307,178,19};
unsigned char grid[176];
int gx,gy,mask,piece,over,paused,preview,cleared;
unsigned int score,seed=843,fall;
unsigned char offx[]={0,1,2,0,1,2,0,1,2};
unsigned char offy[]={0,0,0,1,1,1,2,2,2};
int gx0[2],gy0[2],drop0[2],bits0[2],boardDirty[2];
void boardchanged(void){boardDirty[0]=boardDirty[1]=1;}
int fits(int a,int b,int bits){
    int i,u,v;
    for(i=0;i<9;i++,bits>>=1)if(bits&1){
        u=a+offx[i];v=b+offy[i];
        if(u<0 || u>=11 || v>=16 || grid[v*11+u])return 0;
    }
    return 1;
}
void spawn(void){
    boardchanged();piece=preview;mask=pieces[piece];gx=4;gy=0;
    seed=seed*25173U+13849U;preview=(seed>>8)&7;
    if(!fits(gx,gy,mask)){over=1;boardDirty[0]=boardDirty[1]=2;}
    fall=ticks();
}
void newgame(void){
    memset((char *)grid,0,176);score=over=paused=cleared=0;preview=3;spawn();
}
void descend(void){
    int i,j,b;
    if(fits(gx,gy+1,mask)){gy++;return;}
    b=mask;
    for(i=0;i<9;i++,b>>=1)if(b&1)grid[(gy+offy[i])*11+gx+offx[i]]=piece+4;
    for(i=15;i>=0;i--){
        for(j=0;j<11 && grid[i*11+j];j++);
        if(j==11){
            memmove((char*)grid+11,(char*)grid,11*i);
            memset((char*)grid,0,11);score+=100;cleared++;i++;
        }
    }
    score+=5;spawn();
}
void gamekey(int k){
    int i,r;
    k=upper(k);refresh=1;
    if(k=='R'){newgame();boardDirty[0]=boardDirty[1]=2;return;}
    if(k=='P'){boardDirty[0]=boardDirty[1]=2;paused=!paused;fall=ticks();}
    if(over || paused)return;
    if(k==20 && fits(gx-1,gy,mask))gx--;
    if(k==19 && fits(gx+1,gy,mask))gx++;
    if(k==17){
        r=0;
        for(i=0;i<9;i++)if(mask&(1<<i))r|=1<<((offx[i])*3+2-offy[i]);
        if(fits(gx,gy,r))mask=r;
    }
    if(k==32)while(fits(gx,gy+1,mask))gy++;
    if(k==18 || k==32){descend();fall=ticks();}
}
int cellw,cellh,side;
unsigned char settled[2][176];
void gamebounds(void){
    cellw=((w-140)/11)&~3;cellh=(h-64)/16;side=x+36+11*cellw;
}
void progress(void){
    int i,b;
    box(side,y+72,100,42,PAPER);
    text(side+4,y+74,num(score),INK);
    text(side+4,y+94,"Rows",DEEP);text(side+52,y+94,num(cleared),INK);
    if(over || paused)text(side,y+h-62,over?"GAME OVER":"PAUSED",RED);
    else{
        text(side,y+h-60,"Next",DEEP);
        box(side+48,y+h-72,48,48,INK);
        b=pieces[preview];
        for(i=0;i<9;i++,b>>=1)if(b&1)
            box(side+56+12*offx[i],y+h-66+12*offy[i],8,10,palette[preview+4]);
    }
}
void tile(int a,int b,int c){
    a=x+16+cellw*a;b=y+44+cellh*b;
    box(a,b,cellw,cellh-1,palette[c]);box(a,b,cellw,2,WHITE);box(a,b+2,4,cellh-6,ICE);
}
void moving(int erase){
    int i,b,landing,row,dist,u,v;
    if(erase){
        b=bits0[page];
        for(i=0;i<9;i++,b>>=1)if(b&1){
            u=x+16+(gx0[page]+offx[i])*cellw;
            box(u,y+44+(gy0[page]+offy[i])*cellh,cellw,cellh-1,INK);
            box(u,y+40+(drop0[page]+offy[i]+1)*cellh,cellw,2,INK);
        }
    }
    if(erase && boardDirty[page]){
        for(i=0;i<176;i++)if(settled[page][i]!=grid[i]){
            if(grid[i])tile(i%11,i/11,grid[i]);
            else box(x+16+cellw*(i%11),y+44+cellh*(i/11),cellw,cellh-1,INK);
            settled[page][i]=grid[i];
        }
        boardDirty[page]=0;progress();
    }
    landing=gy;
    if(!over){
        dist=16;b=mask;
        for(i=0;i<9;i++,b>>=1)if(b&1){
            u=gx+offx[i];v=gy+offy[i];
            row=v+1;
            while(row<16 && row<=v+dist && !grid[row*11+u])row++;
            if(row-v-1<dist)dist=row-v-1;
        }
        landing+=dist;
        b=mask;
        for(i=0;i<9;i++,b>>=1)if(b&1)
            box(x+16+(gx+offx[i])*cellw,y+40+(landing+offy[i]+1)*cellh,cellw,2,GRAY);
    }
    b=mask;
    for(i=0;i<9;i++,b>>=1)if(b&1)tile(gx+offx[i],gy+offy[i],piece+4);
    gx0[page]=gx;gy0[page]=gy;drop0[page]=landing;bits0[page]=mask;
}
void gameview(void){
    int i;
    gamebounds();
    bevel(x+8,y+36,16+cellw*11,16+cellh*16,INK,SHADE,WHITE);
    for(i=0;i<176;i++){
        if(grid[i])tile(i%11,i/11,grid[i]);
        settled[page][i]=grid[i];
    }
    moving(0);boardDirty[page]=0;
    text(side+4,y+50,"SCORE",DEEP);
    text(side,y+116,"Up   Rotate",INK);text(side,y+136,"L/R  Move",INK);
    text(side,y+156,"Down Step",INK);text(side,y+176,"Space Drop",INK);
    button(side,y+h-132,100,paused?"P Resume":"P Pause",paused);
    button(side,y+h-104,100,"R Reset",0);
    progress();
}
/* Decimal calculator. Store a signed mantissa and a decimal scale;
   avoid long and float helpers that use the PS/2 interrupt registers. */
char *keys="C<%/789*456-123+N0.=";
int val,scale,decimal,acc,places,oper,fresh,err;
int magnitude(int n){return n<0?-n:n;}
void failcalc(void){err=1;val=scale=decimal=oper=0;fresh=1;}
void evaluate(void){
    int sign,a,b,r,q;
    if(!oper)return;
    sign=(acc<0)!=(val<0);a=magnitude(acc);b=magnitude(val);
    if(oper=='*'){
        if(b && a>32767/b){failcalc();return;}
        val=acc*val;scale+=places;
    }else if(oper=='/'){
        if(!b){failcalc();return;}
        q=a/b;r=a%b;
        places-=scale;
        while((r && places<4 || places<0) && q<=3276){
            /* Compute a decimal digit without overflowing 10*r. */
            int i,z,t;
            z=t=0;
            for(i=0;i<10;i++){
                if(z>=b-r){z-=b-r;t++;}else z+=r;
            }
            if(q==3276 && t>7)break;
            q=q*10+t;r=z;places++;
        }
        if(places<0){failcalc();return;}
        val=sign?-q:q;scale=places;
    }else{
        while(places<scale && magnitude(acc)<=3276){acc*=10;places++;}
        while(scale<places && magnitude(val)<=3276){val*=10;scale++;}
        if(oper=='-')val=-val;
        if(scale!=places || ((acc<0)==(val<0) && magnitude(acc)>32767-magnitude(val))){
            failcalc();return;
        }
        val+=acc;
    }
    while(scale && !(val%10)){scale--;val/=10;}
    if(scale>4)failcalc();
}
void calckey(int k,int a,int b){
    int n;
    if(k==256){
        if(a<16 || b<78 || a>=16+4*((w-32)/4) || b>=78+5*((h-96)/5))return;
        k=keys[(b-78)/((h-96)/5)*4+(a-16)/((w-32)/4)];
    }
    refresh=1;k=upper(k);
    if(k=='C'){err=val=scale=oper=fresh=decimal=0;return;}
    if(err)return;
    if(k==8 || k=='<'){
        val/=10;if(scale)scale--;else decimal=0;fresh=0;return;
    }
    if(k=='N'){val=-val;fresh=0;return;}
    if(k=='%'){if(scale<=2)scale+=2;else failcalc();return;}
    if(k=='.' || (k>='0' && k<='9')){
        if(fresh)val=scale=decimal=fresh=0;
        if(k=='.'){decimal=1;return;}
        n=k-'0';
        if(scale==4 || magnitude(val)>(32767-n)/10){failcalc();return;}
        val=val*10+(val<0?-n:n);if(decimal)scale++;
        return;
    }
    if(k==13)k='=';
    if(k=='+' || k=='-' || k=='/' || k=='*' || k=='='){
        if(!fresh)evaluate();
        if(err)return;
        acc=val;places=scale;oper=k=='='?0:k;
        fresh=1;decimal=0;
    }
}
void calcview(void){
    int i,a,b,v;
    char s[2];
    box(x+12,y+36,w-24,32,INK);
    if(oper)glyph(x+20,y+44,oper,ICE);
    if(err)text(x+w-156,y+44,"Error   C: clear",WHITE);
    else{
        a=x+w-40;v=magnitude(val);
        for(i=0;i<scale;i++){
            glyph(a,y+44,48+v%10,WHITE);v/=10;a-=8;
        }
        if(decimal || scale){glyph(a,y+44,'.',WHITE);a-=8;}
        do{glyph(a,y+44,48+v%10,WHITE);v/=10;a-=8;}while(v);
        if(val<0)glyph(a,y+44,'-',WHITE);
    }
    for(i=0;i<20;i++){
        a=x+16+(i%4)*((w-32)/4);b=y+78+(i/4)*((h-96)/5);
        s[0]=keys[i];s[1]=0;
        button(a&~3,b,((w-32)/4-4)&~3,i==16?"+/-":s,(i%4)==3);
    }
}
void bounds(int id){
    x=wx[id];y=wy[id];w=ww[id];h=wh[id];
}
void client(int id){
    bounds(id);
    if(id==CLOCK || id==INFO){
        x+=((w-minw[id])/8)*4;y+=(h-minh[id])/2;
    }
}
void window(int id){
    int a,i;
    bounds(id);
    roundbox(x,y,w,h,BLACK);
    roundbox(x+4,y+2,w-8,h-4,PAPER);
    box(x+4,y+28,w-8,2,BLACK);
    if(id==front)for(i=0;i<6;i++)box(x+12,y+8+3*i,w-24,1,BLACK);
    a=x+((w-8*strlen(names[id]))/8)*4;
    box(a-8,y+5,16+8*strlen(names[id]),22,PAPER);
    text(a,y+7,names[id],BLACK);
    box(x+8,y+5,24,22,PAPER);
    box(x+12,y+7,16,16,BLACK);box(x+16,y+9,8,12,WHITE);
    box(x+w-32,y+5,24,22,PAPER);
    box(x+w-28,y+7,16,16,BLACK);box(x+w-24,y+9,8,8,WHITE);
    for(i=0;i<3;i++)line(x+w-18+i*4,y+h-5,x+w-5,y+h-18+i*4,BLACK);
    client(id);
    if(id==FILES)fileview();
    if(id==CLOCK)clockview();
    if(id==BLOCKS)gameview();
    if(id==PAINT)paintview();
    if(id==INFO)infoview();
    if(id==NOTES)notesview();
    if(id==TERM)consoleview();
    if(id==CALC)calcview();
}
/* The two pages cannot be read back. Use cheap outlines during a drag
   and composite the real windows once on release. */
int iconsClean[2];
void wireframe(void){
    int i,id;
    if(!iconsClean[page])wallpaper();
    else box(88,0,552,448,DESK);
    iconsClean[page]=tx>=88;
    for(i=0;i<visible-1;i++){
        id=order[i];bounds(id);
        if(x<88)iconsClean[page]=0;
        box(x,y,w,h,GRAY);box(x+4,y+2,w-8,h-4,DESK);
        text(x+12,y+6,names[id],PAPER);
    }
    roundbox(tx,ty,tw,th,BLACK);
    roundbox(tx+4,ty+2,tw-8,th-4,WHITE);
    box(tx+8,ty+28,tw-16,th-36,DESK);
    text(tx+16,ty+6,names[front],BLACK);
    text(tx+tw-100,ty+6,num(tw),BLACK);
    glyph(tx+tw-64,ty+6,'x',BLACK);
    text(tx+tw-44,ty+6,num(th),BLACK);
}
/* All frames use the same corner radius. */
int covered(int i){
    int a,b;
    a=order[i];
    while(++i<visible){
        b=order[i];
        if(wx[b]<=wx[a] && wy[b]<=wy[a] &&
           wx[b]+ww[b]>=wx[a]+ww[a] && wy[b]+wh[b]>=wy[a]+wh[a])return 1;
    }
    return 0;
}
int clocklayer[2];
void render(void){
    int i;
    quota=24;
    if(tracking){quota=255;wireframe();gpu_sys_present();page^=1;refresh=0;return;}
    if(!base[page]){
        if(iconsClean[page])box(88,0,552,448,DESK);
        else wallpaper();
        iconsClean[page]=!menu;
        for(i=0;i<visible;i++){
            if(wx[order[i]]<88)iconsClean[page]=0;
            if(!covered(i))window(order[i]);
        }
        taskbar();
        if(menu)startmenu();
        if(confirm){
            bevel(136,174,368,124,PAPER,WHITE,INK);
            text(160,194,"Exit to Shell? RAM work will be lost.",INK);
            button(196,244,108,"Y  Exit",1);button(332,244,108,"N  Stay",0);
        }
        base[page]=1;
    }else if(clocklayer[page] && !menu && !confirm){
        for(i=clocklayer[page]-1;i<visible;i++)if(!covered(i))window(order[i]);
    }else if(front==BLOCKS && boardDirty[page]!=2){
        quota=255;client(BLOCKS);gamebounds();moving(1);
    }else if(front==TERM && !termDirty[page]){
        bounds(TERM);prompt();
    }else if(front==PAINT && drawn[page]>=0){
        bounds(PAINT);
        if(toolbar[page])painttools();
        if(dirtyPreview[page]){
            box(x+12,y+96,w-24,h-110,WHITE);
            drawn[page]=dirtyPreview[page]=0;
        }
        if(drawing)quota=160;
        strokes(drawn[page]);
        if(paintN==STROKES)text(x+404,y+h-34,"FULL",RED);
    }else if(front>=0)window(front);
    if(front==PAINT && drawing && tool && moved && !confirm && !menu){
        bounds(PAINT);stroke(paintN);dirtyPreview[page]=1;
    }
    clocklayer[page]=0;
    gpu_sys_present();page^=1;refresh=0;
}
void removeview(int id){
    int i;
    for(i=0;i<visible;i++)if(order[i]==id){
        visible--;for(;i<visible;i++)order[i]=order[i+1];break;
    }
    front=visible?order[visible-1]:-1;
    if(front==BLOCKS)fall=ticks();
    invalidate();
}
void focus(int id){
    menu=op=verify=drawing=drag=0;
    if(id==N){confirm=1;invalidate();return;}
    removeview(id);order[visible++]=id;front=id;opened[id]=1;
    if(id==FILES){listing();status="Select / Enter folder";}
    if(id==BLOCKS)fall=ticks();
}
void hide(int close){
    if(front<0)return;
    if(close)opened[front]=0;
    op=verify=drawing=drag=0;
    removeview(front);
}
void delivery(int k){
    int a,b;
    if(front<0)return;
    client(front);a=mx-x;b=my-y;
    if(front==CALC)calckey(k,a,b);
    if(front==FILES)filekey(k,a,b);
    if(front==TERM){consolekey(k);if(refresh==2)hide(1);}
    if(front==NOTES)noteskey(k,a,b);
    if(front==PAINT && k==256)paintkey(a,b);
    if(front==BLOCKS){
        if(k==256){
            gamebounds();
            if(hit(side,y+h-132,100,24))k='P';
            else if(hit(side,y+h-104,100,24))k='R';
            else return;
        }
        gamekey(k);
    }
}
void click(void){
    int i,id;
    if(confirm){
        if(hit(196,244,108,24))done=1;
        if(hit(332,244,108,24)){confirm=0;invalidate();}
        return;
    }
    if(hit(4,453,80,24)){menu=!menu;menurow=0;invalidate();return;}
    if(menu){
        menu=0;invalidate();
        if(hit(12,158,180,279))focus((my-158)/31);
        return;
    }
    if(my>=448){
        if(mx>=84 && mx<564){
            i=(mx-84)/60;
            if(opened[i]){if(front==i)hide(0);else focus(i);}
        }
        return;
    }
    for(i=visible-1;i>=0;i--){
        id=order[i];bounds(id);
        if(!hit(x,y,w,h))continue;
        if(front!=id)focus(id);
        if(mx>=x+w-20 && my>=y+h-20 && !op)drag=2;
        else if(my<y+30){
            if(mx<x+32){hide(1);return;}
            if(mx>=x+w-32){hide(0);return;}
            drag=1;
        }else{delivery(256);return;}
        tx=x;ty=y;tw=w;th=h;
        grabx=mx-x;graby=my-y;
        if(drag==2){grabx=w-grabx;graby=h-graby;}
        return;
    }
    if(mx<88 && my/55<N)focus(my/55);
}
void keyboard(int k){
    int i;
    if(confirm){
        if(upper(k)=='Y')done=1;
        else{confirm=0;invalidate();}
        return;
    }
    if(drag || drawing)return;
    if(menu){
        if(k==17)menurow=(menurow+N)%(N+1);
        if(k==18)menurow=(menurow+1)%(N+1);
        if(k==13)focus(menurow);
        if(k==27)menu=0;
        invalidate();return;
    }
    if(k==27){
        if(op || verify)delivery(k);
        else if(front>=0)hide(0);
        else{menu=1;invalidate();}
        return;
    }
    if(k==30){menu=1;menurow=0;invalidate();return;}
    if(k==9){
        for(i=1;i<=N;i++)if(opened[(front+i)%N]){focus((front+i)%N);return;}
    }
    if(front<0){
        if(k>='1' && k<='8')focus(k-'1');
        if(upper(k)=='Q')focus(N);
    }else delivery(k);
}
int sample_pointer(void){
    if(!mouse_poll())return 0;
    if(mouse_dx || mouse_dy){
        mx=clamp(mx+mouse_dx,639);my=clamp(my-mouse_dy,479);cursor(1);
    }
    return 1;
}
/* Cursor is an overlay. Dispatch clicks only after the scene is complete
   so rendering cannot recurse or change the window stack mid-frame. */
void service_pointer(void){
    if(!pending && sample_pointer() && ((mouse_press&1) ||
       ((drag || drawing) && (!(mouse_down&1) || mouse_dx || mouse_dy))))pending=1;
}
void motion(void){
    int a,b;
    if(pending)pending=0;
    else if(!sample_pointer())return;
    if(mouse_press&1)click();
    if(drag && front>=0){
        if(!(mouse_press&1) && (mouse_dx || mouse_dy)){
            if(drag==1){
                tx=clamp(mx-grabx,640-tw)&~3;ty=clamp(my-graby,448-th);
            }else{
                a=minw[front];b=minh[front];
                tw=(a+clamp(mx-wx[front]+grabx-a,640-wx[front]-a))&~3;
                th=b+clamp(my-wy[front]+graby-b,448-wy[front]-b);
            }
            tracking=refresh=1;
        }
        if(!(mouse_down&1)){
            if(tracking){
                wx[front]=tx;wy[front]=ty;ww[front]=tw;wh[front]=th;
                if(front==NOTES)layout();
                if(front==PAINT)resetlist();
                if(front==FILES && drag==2 && !op){offset=0;listing();}
                invalidate();
            }
            tracking=drag=0;
        }
    }
    if(drawing)brush(!(mouse_down&1));
}
void two(char *s,int n){s[0]=48+n/10;s[1]=48+n%10;}
void timer(void){
    unsigned int now,delta;
    int i;
    now=ticks();delta=now-stamp;stamp=now;fraction+=delta;
    if(fraction>=100){
        loadpct=busy>=fraction?100:busy*100/fraction;busy=0;
        while(fraction>=100){
            fraction-=100;
            if(++seconds>=60){
                seconds=0;if(++mins>=60){mins=0;hours=(hours+1)%24;}
                invalidate();
            }
        }
        two(timebuf,hours);two(timebuf+3,mins);two(timebuf+6,seconds);
        if(!menu && !confirm && !drag && !drawing){
            if(front==CLOCK || front==INFO)refresh=1;
            /* Refresh a visible clock and the layers above it. Skip it
               when the active window covers its entire face. */
            for(i=0;front!=BLOCKS && front!=PAINT && i+1<visible;i++)if(order[i]==CLOCK){
                if(wx[front]<=wx[CLOCK]+24 && wy[front]<=wy[CLOCK]+58 &&
                   wx[front]+ww[front]>=wx[CLOCK]+232 &&
                   wy[front]+wh[front]>=wy[CLOCK]+284)break;
                clocklayer[0]=clocklayer[1]=i+1;
                refresh=1;
            }
        }
    }
    if(front==BLOCKS && !drag && !menu && !confirm && !paused && !over && now-fall>=75-clamp(cleared*3,48))gamekey(18);
}
int main(void){
    int i,k;
    unsigned int t;
    if(gpu_sys_init())return 1;
    pointer();mouse_open();cursor(mouse_active);
    logline("Dusk console   /   CF FAT16");
    logline("Type HELP for commands. No program execution.");
    resetlist();newgame();stamp=ticks();invalidate();
    while(!done){
        timer();
        if(refresh){
            t=ticks();render();busy+=ticks()-t;
        }
        motion();
        if(!refresh && ((!base[page] && (front==PAINT || front==BLOCKS)) ||
           (front==PAINT && (drawn[page]<0 || toolbar[page])) || (front==BLOCKS && boardDirty[page])) &&
           !menu && !confirm && !tracking && !drawing)refresh=1;
        for(i=0;i<8;i++){
            k=SYS(33,0,0,0)&255;
            if(!k || done)break;
            keyboard(k);
        }
    }
    cursor(0);mouse_close();gpu_sys_shutdown();return 0;
}
