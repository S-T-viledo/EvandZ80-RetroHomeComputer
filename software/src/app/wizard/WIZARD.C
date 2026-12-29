#include "/LIB80/INCLUDE/PSG.H"
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/GAMEDAT.H"
extern int l80_syscall(int,int,int,int);
extern int gpu_sys_command(int,int,char *);

#define pages 480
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
    gpu_text(240,200,"W I Z A R D",ICE);
    gpu_text(212,234,"THE WIZARD OF THE AGES",WHITE);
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

extern unsigned char replacements[],world[],props[],foes[],tempo[],songs[];
extern int pitch[];
#define CLOCK (*(volatile unsigned int *)0xff00)
#define MAX 32
int state,stage,x,y,vy,dir,ground,keys,prev,frame,hp,lives,runes,spell,energy,points;
int camera,limit,gate,air,hit,charge,delay,paused,quit,mute,extra,spawnX,spawnY;
int ex[MAX],ey[MAX],life[MAX],type[MAX],home[MAX],ed[MAX],count;
int shot,sx,sy,sd,power,kind,slow,bolt,bx,by,bvx,bvy,boss,bhp,timer,fx;
unsigned char map[2000],*flags;
int song,beat,secret;
unsigned int tick;
char *names[]={"ANCIENT GREECE / 432 BC","THE ROMAN EMPIRE / 80 AD","THE FUTURE / 2982","BEYOND TIME / ????"};
char *rivals[]={"THE STORM MAGE","THE FIRE MAGE","THE TECHNO MAGE","THE TIME DRAGON"};
char *magic[]={"SPARK","LIGHTNING BOLT","FIREBALL","SLOW TIME"};
int colors[]={240,127,232,253};
int ab(int n){return n<0?-n:n;}
void tune(int k){
    psg_silence();song=k;beat=0;tick=CLOCK-20;
}
void music(void){
    int i,n;
    if(mute||paused||CLOCK-tick<2*tempo[song])return;
    tick=CLOCK;
    for(i=0;i<3;i++){
        n=songs[song*384+i*128+beat];
        if(n)psg_period(i,pitch[n]);
        psg_shape(i,n?11+i:15,i==1?16:4);
    }
    beat=(beat+1)&127;
}
void sound(int n){
    if(mute)return;
    fx=3;psg_period(4,n);psg_shape(4,6,16);
}
void picture(int px,int py,int w,int h,unsigned int low,int bank){
    int skip;
    if(px>=640||px+w<=0||py>=480||py<0)return;
    pkt[6]=w&255;bank|=(w>>8)<<4;
    if(px<0){skip=-px;low+=skip;if(low<skip)bank++;w-=skip;px=0;}
    if(px+w>640)w=640-px;
    if(py+h>480)h=480-py;
    pkt[0]=px;pkt[1]=py;pkt[2]=w;pkt[3]=h;pkt[4]=low;pkt[5]=bank;send(18);
}
void sprite(int id,int px,int py){
    id+=stage*48;
    picture((px-camera)*2,64+py*2,48,42,id<<11,8+(id>>5));
}
/* $B900/$BA00 in the original select a column of ten metatiles.
   Each native 32x32 tile occupies 1024 bytes in the GPU atlas. */
int tilebank,skipX;
void column(unsigned char *tiles) __z88dk_fastcall __naked {
#asm
    ld b,10
    ld de,64
.wz_tile
    ld (_pkt+2),de
    ld a,(hl)
    inc hl
    push hl
    push bc
    ld b,a
    and 63
    rlca
    rlca
    ld (_pkt+9),a
    ld a,b
    rlca
    rlca
    and 3
    ld hl,_tilebank
    add a,(hl)
    ld (_pkt+10),a
    ld b,18
    call pr_send
    pop bc
    pop hl
    ld de,(_pkt+2)
    push hl
    ld hl,32
    add hl,de
    ex de,hl
    pop hl
    djnz wz_tile
    ret
#endasm
}
void terrain(void){
    int i,p,w;
    unsigned char *src;
    tilebank=stage<<1;
    src=map+(camera>>4)*10;
    p=-(camera&15)*2;
    pkt[3]=pkt[6]=32;
    for(i=0;p<640;i++){
        pkt[0]=p<0?0:p;pkt[4]=p<0?-p:0;
        pkt[2]=p<0?32+p:p>608?640-p:32;
        pkt[5]=0;column(src);src+=10;p+=32;
    }
}
int tile(int px,int py){
    if(px<0||px>=limit)return 1;
    if(py<0||py>=160)return 0;
    return flags[map[(px>>4)*10+(py>>4)]];
}
int solid(int px,int py){
    int t;
    t=tile(px,py);
    return t==1||t==11||t==8||t==14;
}
void position(void){
    x=spawnX;y=spawnY;vy=dir=ground=air=charge=delay=shot=bolt=slow=0;hit=36;
}
void level(int k){
    int i,j;
    unsigned char *f;
    stage=k;flags=props+k*128;f=foes+k*96;
    limit=k==3?1280:3200;gate=limit-352;
    for(i=0;i<2000;i++)map[i]=world[k*2000+i];
    count=0;
    while(count<32 && f[count]){
        i=count++;ex[i]=home[i]=16*f[i]+8;
        type[i]=f[64+i]&3;ey[i]=16*f[32+i]+8;
        life[i]=f[64+i]>=8?3:1;ed[i]=-1;
    }
    if(stage==1 && secret)for(i=0;i<2000;i++)if(flags[map[i]]==14)map[i]=replacements[128+map[i]];
    hp=6;energy=32;spell=k;runes=boss=timer=frame=0;
    spawnX=40;spawnY=127;position();state=1;tune(8);
}
void damage(void){
    if(hit)return;
    sound(900);hit=32;
    if(--hp<=0){
        if(!--lives){state=3;tune(5);return;}
        hp=6;position();
    }
}
void encounter(void){
    int i;
    tune(6);boss=1;bhp=stage==3?34:12+stage*6;timer=0;
    spawnX=limit-280;spawnY=127;position();
    for(i=0;i<count;i++)life[i]=0;
    hit=32;
}
void pickup(void){
    int i,t,px,py;
    px=x>>4;py=(y-9)>>4;
    if(py<0||py>=10)return;
    i=px*10+py;t=flags[map[i]];
    if(t==3||t==12){damage();return;}

    if(t==8||t==14)return;
    if(t==4){runes++;points+=250;}
    else if(t==5){energy=32;points+=20;}
    else if(t==6){hp=6;points+=50;}
    else if(t==9){if((spawnX>>4)==px)return;spawnX=x;spawnY=y;points+=50;}
    else if(t==10){secret=1;points+=100;}
    else return;
    if(t!=9)map[i]=replacements[stage*128+map[i]];sound(155);
}
void move(void){
    int dx,n,i,t;
    dx=(keys&8?3:0)-(keys&4?3:0);
    if(dx)dir=dx<0;
    n=x+dx;
    if(n>=6&&n<limit-6&&(boss?n>=limit-312:n<gate)&&
       !solid(n+(dir?-5:5),y-2)&&!solid(n+(dir?-5:5),y-16))x=n;
    if((keys&1)&&!(prev&1)&&(ground||!air)){
        if(!ground)air=1;
        vy=-11;ground=0;sound(320);
    }
    if(vy<9)vy++;
    ground=0;
    for(i=0;i<ab(vy);i++){
        if(vy<0){
            if(y<=18||solid(x,y-19)){vy=0;break;}
            y--;
        }else{
            t=tile(x,y+1);
            if(solid(x,y+1)||(!(y+1&15)&&(t==2||t==13))){
                vy=air=0;ground=1;break;
            }
            y++;
        }
    }
    if(y>=160){hit=0;damage();position();return;}
    if(!boss){
        pickup();
        if(runes>=3&&x>=gate-9)encounter();
    }
}


int enemyX,enemyY;
void cast(void){
    int i,t;
    if((keys&2)&&!(prev&2))spell=spell>=stage?0:spell+1;
    if(delay)delay--;
    if((keys&16)&&!delay&&!shot&&charge<14)charge++;
    if(charge && (!(keys&16)||charge==14)){
        kind=energy>=3?spell:0;
        if(kind)energy-=3;
        if(kind==3)slow=110;
        power=(charge>=7?3:1)+(kind==2?2:kind==1?1:0);
        sx=x;sy=y-10;sd=dir?-9:9;shot=36;delay=3;charge=0;sound(215);
    }
    if(shot){
        sx+=sd;shot--;
        if(sx<0||sx>=limit||solid(sx,sy)){
            if(tile(sx,sy)==8 && (kind==1||kind==2)){
                i=(sx>>4)*10;
                for(t=i;t<i+10;t++)if(flags[map[t]]==8)
                    map[t]=replacements[stage*128+map[t]];
                points+=50;sound(650);
            }
            shot=0;
        }
    }
}
void enemies(void){
    int i,d,n;
    for(i=0;i<count;i++)if(life[i]){
        d=ex[i]-x;
        if(ab(d)>192)continue;
        if(!slow||!(frame&3)){
            if(type[i]==1){
                ex[i]+=d>0?-1:1;ey[i]+=ey[i]<y-8?1:-1;
            }else{
                n=ex[i]+ed[i];
                if(ab(n-home[i])>30||solid(n,ey[i])||!tile(n,ey[i]+10))ed[i]=-ed[i];
                else ex[i]=n;
            }
        }
        if(shot&&ab(ex[i]-sx)<12&&ab(ey[i]-sy)<15){
            life[i]-=power;if(life[i]<0)life[i]=0;
            if(!life[i])points+=100;
            if(kind!=1)shot=0;
        }
        if(life[i]&&ab(d)<12&&ab(y-9-ey[i])<16)damage();
    }
}
void duel(void){
    int d;
    if(!slow||!(frame&3))timer++;
    enemyX=limit-72-ab((timer%96)-48);
    enemyY=stage==3?62+ab((timer%80)-40):102+ab((timer%28)-14);
    if(!bolt && timer%36==1){
        bx=enemyX;by=enemyY;bvx=x<bx?-4:4;bvy=(y-10-by)/26;bolt=80;sound(135);
    }
    if(bolt){
        if(!slow||!(frame&1)){bx+=bvx;by+=bvy;bolt--;}
        if(ab(x-bx)<9&&ab(y-9-by)<13){bolt=0;damage();}
    }
    if(ab(enemyX-x)<18&&ab(enemyY-y+9)<23)damage();
    if(shot&&ab(enemyX-sx)<20&&ab(enemyY-sy)<24){
        shot=0;bhp-=power;sound(660);
        if(bhp<=0){
            points+=1000;
            if(stage==3){state=4;tune(7);}
            else level(stage+1);
        }
    }
}
void step(void){
    frame++;
    if(hit)hit--;
    if(slow)slow--;
    if(fx && !--fx)psg_shape(4,15,0);
    if(!(frame&15)&&energy<32)energy++;
    move();
    if(state!=2)return;
    cast();
    if(boss)duel();else enemies();
}
void dot(int px,int py,int radius,int col){
    int a;
    a=(px-camera)*2;
    if(a<16||a>=624||py<8||py>151)return;
    box((a-radius)&~3,64+py*2-radius,radius*2,radius*2,col);
    box(a&~3,62+py*2,4,4,255);
}
char hud[]="LIVES 0      RUNES 0/3      SPELL";
char score[]="SCORE 00000";
void drawGame(void){
    int i,j,k,n;
    camera=x-144;if(camera<0)camera=0;
    if(camera>limit-320||boss)camera=limit-320;
    terrain();music();
    for(i=0;i<count;i++)if(life[i]&&ab(ex[i]-camera-160)<180)
        sprite(32+type[i]*2+((frame>>2)&1),ex[i]-12,ey[i]-12);
    if(boss){
        k=stage==3?40+((timer>>3)&1)*4:40;
        if(stage==3){
            sprite(k,enemyX-24,enemyY-21);sprite(k+1,enemyX,enemyY-21);
            sprite(k+2,enemyX-24,enemyY);sprite(k+3,enemyX,enemyY);
        }else{
            sprite(k,enemyX-12,enemyY-21);sprite(k+1,enemyX-12,enemyY);
        }
        if(bolt)dot(bx,by,8,229);
    }
    if(!hit||!(frame&2)){
        n=charge?3:!ground?2:(keys&12)?(frame>>1)&1:0;
        sprite(spell*8+dir*4+n,x-12,y-20);
    }
    if(shot)dot(sx,sy,power>2?12:8,colors[kind]);
    if(charge)dot(x+(dir?-13:13),y-10,charge>=7?8:4,colors[spell]);
    box(0,0,640,64,5);box(0,384,640,96,5);
    box(0,60,640,4,colors[stage]);box(0,384,640,4,colors[stage]);
    caption(20,20,names[stage],WHITE);
    if(boss)caption(292,20,rivals[stage],GOLD);
    else if(x>gate-110&&runes<3)caption(292,20,"NEED THREE RUNES",229);
    else if(runes==3)caption(304,20,"GATE OPEN  >>>",GOLD);
    n=points;for(i=10;i>=6;i--){score[i]='0'+n%10;n/=10;}
    caption(524,20,score,ICE);
    hud[6]='0'+lives;hud[19]='0'+runes;
    caption(20,399,hud,255);caption(300,399,magic[spell],colors[spell]);
    caption(20,436,"HP",255);caption(228,436,"MP",255);
    for(i=0;i<6;i++)box(48+i*24,438,20,12,i<hp?229:37);
    box(256,438,128,12,37);if(energy)box(256,438,energy*4,12,127);
    if(boss){caption(420,436,"RIVAL",255);if(bhp>0)box(472,438,bhp*4,12,240);}
    else caption(420,436,slow?"TIME SLOWED":"P PAUSE     Q EXIT",127);
}
void draw(void){
    if(state==2)drawGame();
    else{
        gpu_clear(5);
        if(!state){
            picture(160,32,320,200,0,14);
            caption(196,252,"THREE WIZARDS AND A DRAGON",253);
            caption(192,275,"BROKE THE HOURGLASS OF TIME.",255);
            caption(164,298,"COLLECT THREE RUNES TO OPEN EACH GATE.",255);
            caption(124,334,"LEFT/RIGHT MOVE   UP JUMP   DOWN SPELL",127);
            caption(144,357,"SPACE CAST   HOLD FOR A CHARGED SPELL",127);
            caption(200,402,"PRESS ENTER OR SPACE TO PLAY",253);
        }else{
            caption(200,166,state==1?names[stage]:state==3?"GAME OVER":"THE HOURGLASS IS WHOLE",253);
            caption(200,201,state==1?rivals[stage]:state==3?"TIME WAITS FOR NO WIZARD":"YOU ARE THE WIZARD OF THE AGES",255);
            if(state==1)caption(200,232,magic[stage],colors[stage]);
            caption(200,299,"PRESS ENTER OR SPACE",127);
        }
        caption(200,448,"VITOMIND 2026   /   Z80 PORT",146);
    }
    if(paused){box(216,200,208,48,5);caption(240,216,"PAUSED   P RESUME",253);}
    gpu_present();
}
void key(int k){
    if(k>='a'&&k<='z')k-=32;
    if(k=='Q'||k==27)quit=1;
    if(k=='B'){mute=!mute;tune(song);}
    if(k=='P'&&state==2){paused=!paused;tune(song);}
    if(k>=128&&k<192){held[0]=k&63;physical[0]=0;}
    if(k>=192&&k<208){held[1]=k&15;physical[1]=0;}
    if(k==32||k==13){
        if(!state||state>=3){lives=3;points=secret=0;level(0);}
        else if(state==1){state=2;tune(stage+1);}
        else if(k==32)extra=16;
    }
    if(k=='W'||k==17)extra=1;
    if(k=='S'||k==18)extra=2;
    if(k=='A'||k==20)extra=4;
    if(k=='D'||k==19)extra=8;
}
int main(void){
    int err,i,k,dirty;
    if(game_data_open("WIZARD.DAT","WIZ1"))return 1;
    if(gpu_init()){fs_close_read();return 2;}
    err=upload();fs_close_read();
    if(err){gpu_shutdown();return 3;}
    tune(0);draw();cursorBit=RAW_HEAD;
    while(!quit){
        music();dirty=state==2&&!paused;extra=0;
        for(i=0;i<10;i++){
            k=l80_syscall(33,0,0,0)&255;
            if(!k)break;
            key(k);dirty=1;
        }
        readPads();keys=held[0]|held[1]|extra;
        if(dirty&&!quit){
            if(state==2&&!paused)step();
            draw();
        }
        prev=keys;
    }
    psg_silence();gpu_shutdown();return 0;
}
