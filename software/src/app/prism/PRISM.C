/* PRISM RUN - Sunwell Z80 / RGB332. One step = 1/30 game second.
   Track distance is measured in eighths of a metre, 48 units per tile. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/GAMEDAT.H"
extern int l80_syscall(int,int,int,int);
extern int gpu_sys_command(int,int,char *);
extern unsigned char lanes[],walls[],pads[],gems[],turn[],jumpY[];
extern unsigned char deckHi[],gemLift[],gemId[],wallId[],padId[],brakeId[];
extern unsigned int shapes[],deckLo[];
extern unsigned char units[],objectsAt[],arches[];
extern int pages,project[],nearY[];
extern unsigned char rays[];
#define WHITE 255
#define ICE 127
#define GOLD 253
#define INK 6
#define RED 233
#define READY 0
#define PLAY 1
#define PAUSED 2
#define CRASH 3
#define WIN 4
#define END 8640
unsigned char packed[4480],raw[4224],stream[643];
unsigned int pkt[7];
int tile,phase;
int mode,distance,speed,goal,offset,jump,boost,gear,score,elapsed;
int sector,anim,reason,miss,buffer,quit,roll;
unsigned char taken[204];
int bottom[3],widths[]={320,216,320},starts[]={0,212,320};


/* Input and output include a 127-byte guard for the final token.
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
    ld hl,_raw+4096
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
    ld hl,_raw+4096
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
    gpu_text(240,200,"P R I S M   /   R U N",ICE);
    gpu_text(212,234,"LOADING  /  GALACTIC ROUTE",WHITE);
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
        if(n<=0 || n>4352 || fs_read(packed,n)!=n || unpack(n))return 1;
        for(j=0;j<8;j++){
            stream[0]=0;stream[1]=(i<<4)+(j<<1);stream[2]=i>>4;
            expand(raw+(j<<9));
            if(gpu_sys_command(8,128,(char *)stream))return 1;
        }
    }
    return 0;
}
/* Fast two-word path. Retry only a full FIFO (kernel status 55h). */
void send(int op) __z88dk_fastcall __naked {
#asm
    ld b,l
    ld c,2
.pr_send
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
/* Projected widths keep sprites inside the horizontal viewport. */
void pic(int x,int y,int id) __naked {
#asm
    ld hl,2
    add hl,sp
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    push hl
    ex de,hl
    add hl,hl
    add hl,hl
    add hl,hl
    ld de,_shapes
    add hl,de
    ld de,_pkt+4
    ld bc,8
    ldir
    pop hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld c,(hl)
    inc hl
    ld b,(hl)
    ld hl,(_pkt+6)
    ex de,hl
    or a
    sbc hl,de
    ret c
    ld (_pkt+2),hl
    ; Crop the last rows as a sprite crosses the bottom edge.
    ex de,hl
    ld hl,480
    or a
    sbc hl,de
    ret c
    ret z
    ld de,(_pkt+6)
    or a
    sbc hl,de
    jr nc,pr_whole
    add hl,de
    ld (_pkt+6),hl
.pr_whole
    ld hl,(_pkt+4)
    srl h
    rr l
    ex de,hl
    ld h,b
    ld l,c
    or a
    sbc hl,de
    ld (_pkt),hl
    ld bc,0x0702
    jp pr_send
#endasm
}
void strip(int k,int top){
    int idx;
    if(top>=bottom[k])return;
    idx=k*336+top-144;
    pkt[0]=starts[k];pkt[1]=top;pkt[2]=widths[k];pkt[3]=bottom[k]-top;
    pkt[4]=deckLo[idx];pkt[5]=deckHi[idx];
    send(7);
}
/* Header and padded text payload are contiguous. Update only digits
   that changed instead of repacking both text strings for every page. */
char hud[54]="12345678PRISM RUN   S1    0000 M    * 00    000 S";
char leftText[24]="12345678<<< GO LEFT";
char rightText[24]="12345678GO RIGHT >>>";
char brakeText[19]="12345678BRAKE!";
char boostText[19]="12345678BOOST!";
char speedText[19]="12345678000 KM/H";
int lastM=-1,lastScore=-1,lastTime=-1,lastSpeed=-1;
void label(char *s,int x,int y,int color,int n){
    s[0]=x;s[1]=x>>8;s[2]=y;s[3]=y>>8;
    s[4]=color;s[5]=n;s[6]=s[7]=0;
}
void number(char *out,int n,int count){
    int a;
    if(count==4){
        a='0';if(n>=1000){a++;n-=1000;}
        *out++=a;
    }
    if(count>=3){
        a='0';while(n>=100){a++;n-=100;}
        *out++=a;
    }
    a='0';while(n>=10){a++;n-=10;}
    *out++=a;*out='0'+n;
}
/* Project the gate with the lane width every frame. Keep the crown
   above the route and let the legs pass outside the viewport. */
void gate(int u,int y){
    int a,b,c,top,knee,side;
    a=u;b=u+(u>>1)+(u>>2);c=u<<1;
    top=134-u;if(top<0)top=0;
    knee=134-(u>>1);side=134+(u>>1);
    if(b>319)b=319;
    line(320-a,top,320+a,top,ICE);
    line(320-a,top+1,320+a,top+1,31);
    line(320-b,knee,320-a,top,31);
    line(320+b,knee,320+a,top,31);
    if(c>319)c=319;
    if(b<319){
        line(320-c,side,320-b,knee,ICE);
        line(320+c,side,320+b,knee,ICE);
    }
    if(c<319){
        line(320-c,y,320-c,side,31);
        line(320+c,y,320+c,side,31);
        line(321-c,y,321-c,side,ICE);
        line(319+c,y,319+c,side,ICE);
    }
}
void objects(int i,int y){
    int u;
    if(y>=600)return;
    u=y>=480?207:units[y];
    if(arches[i] && y<480)gate(u,y);
    if(pads[i])pic(320,y,pads[i]==2?brakeId[u]:padId[u]);
    if(walls[i])pic(320+(walls[i]-2)*u,y,wallId[u]);
    if(gems[i] && !taken[i])pic(320+(gems[i]-2)*u,y-gemLift[u],gemId[u]);
}
/* Full-width seam at projected row HL. Use the same rounded half-lane
   width as narrow spans and avoid rebuilding a five-argument call. */
void seam(int row) __z88dk_fastcall __naked {
#asm
    ld (_pkt+2),hl
    ld (_pkt+6),hl
    ld de,_units
    add hl,de
    ld l,(hl)
    ld h,0
    srl l
    ld d,h
    ld e,l
    add hl,hl
    add hl,de
    ld d,h
    ld e,l
    ld bc,320
    add hl,bc
    ld (_pkt+4),hl
    ld hl,320
    or a
    sbc hl,de
    ld (_pkt),hl
    ld hl,6
    ld (_pkt+8),hl
    ld bc,0x0502
    jp pr_send
#endasm
}
void road(void){
    int first,i,j,z,y,b,mask,u,left,right;
    first=tile;z=phase;
    /* Combine unbroken runs of each lane into a single transparent blit. */
    bottom[0]=bottom[1]=bottom[2]=480;
    for(j=-1,b=48-z;j<=14;j++,b+=48){
        mask=lanes[first+j];
        if(mask==7)continue;
        y=project[b];
        /* Collapse adjacent tiles with identical lane coverage. */
        while(j<14 && lanes[first+j+1]==mask){j++;b+=48;}
        u=project[b+48];
        if(!(mask&1)){strip(0,y);bottom[0]=u;}
        if(!(mask&2)){strip(1,y);bottom[1]=u;}
        if(!(mask&4)){strip(2,y);bottom[2]=u;}
    }
    y=project[816-z];
    strip(0,y);strip(1,y);strip(2,y);
    for(j=14,b=768-z;j>=-1;j--,b-=48){
        i=first+j;mask=lanes[i];
        if(!mask)continue;
        y=project[b];
        if(y<480 && mask==7 && i!=182 && lanes[i-1])seam(y);
        else if(y<480){
            u=units[y]>>1;
            left=320+((mask&1)?-3*u:(mask&2)?-u:u);
            right=320+((mask&4)?3*u:(mask&2)?u:-u);
            line(left,y,right,y,i==182?WHITE:!lanes[i-1]?GOLD:6);
            if(i==182 || !lanes[i-1])line(left,y-1,right,y-1,WHITE);
        }
        if(objectsAt[i])objects(i,b<50?nearY[b]:project[b+24]);
    }
}
/* FAT16 create is exclusive. Alternate two small records so a failed
   write cannot discard the last valid best. Only remove our own records. */
char *slots[]={"/PRISM0.HI","/PRISM1.HI"};
unsigned char record[6];
int best,bestSlot,newBest,failedSave,brake;
char resultText[]="SCORE 00      BEST 00";
int readSlot(int slot){
    int n;
    if(fs_open_read(slots[slot])==-1)return -1;
    n=fs_read(record,6);fs_close_read();
    if(n!=5 || record[0]!='P' || record[1]!='R' || record[2]!='1' ||
       record[3]>90 || record[3]+record[4]!=255)return -1;
    return record[3];
}
void loadBest(void){
    int a,b;
    a=readSlot(0);b=readSlot(1);
    bestSlot=b>a;
    best=bestSlot?b:a;
    if(best<0)best=0;
}
int saveBest(void){
    int slot;
    slot=1-bestSlot;
    if(readSlot(slot)>=0 && fs_delete(slots[slot])==-1)return 0;
    if(fs_create_write(slots[slot])==-1)return 0;
    record[0]='P';record[1]='R';record[2]='1';
    record[3]=best;record[4]=255-best;
    if(fs_write(record,5)!=5 || fs_close_write()==-1){fs_abort_write();return 0;}
    bestSlot=slot;
    return 1;
}
void finish(void){
    mode=WIN;anim=0;speed=boost=brake=0;
    newBest=score>best;
    if(newBest)best=score;
    if(newBest || failedSave)failedSave=!saveBest();
    number(resultText+6,score,2);number(resultText+19,best,2);
}
void spawn(void){
    tile=sector*60+2;phase=0;
    distance=sector*2880;offset=goal=jump=boost=brake=miss=buffer=roll=0;
    speed=5;gear=5;mode=PLAY;
}
void reset(void){
    int i;
    for(i=0;i<204;i++)taken[i]=0;
    elapsed=sector=score=anim=0;spawn();
}
void lose(int cause){
    mode=CRASH;anim=0;reason=cause;elapsed+=60;
}
void step(void){
    int i,j,lane,ground,height;
    if(mode==WIN){
        if(anim<12){distance+=(12-anim)>>1;roll+=4;}
        if(anim<120)anim++;
        return;
    }
    if(mode==CRASH){
        if(++anim>=30)spawn();
        return;
    }
    if(mode!=PLAY)return;
    elapsed++;
    if(offset<goal){offset+=14;if(offset>goal)offset=goal;}
    if(offset>goal){offset-=14;if(offset<goal)offset=goal;}
    if(buffer && !jump && miss<=2){jump=1;buffer=0;}
    else if(jump && ++jump>24)jump=0;
    if(buffer)buffer--;
    if(boost)boost--;
    if(brake)brake--;
    speed=gear;
    if(boost && gear!=3)speed=8;
    if(brake>0)speed=3;
    distance+=speed;roll+=speed;
    i=2+distance/48;j=distance-(i-2)*48;
    tile=i;phase=j;
    lane=offset< -66?1:offset>66?3:2;
    ground=lanes[i]&(1<<(lane-1));
    height=jumpY[jump];
    if(!jump && !ground){
        if(++miss>2){lose(1);return;}
    }else miss=0;
    if(!jump && lane==2 && j>=13 && j<=35){
        if(pads[i]==1){boost=33;brake=0;}
        if(pads[i]==2){brake=22;boost=0;}
    }
    if(j>=13 && j<=35 && walls[i]==lane && height<52){lose(2);return;}
    if(j>=15 && j<=33 && gems[i]==lane && !taken[i] && height<52){
        taken[i]=1;score++;
    }
    if(distance>=END && !jump){
        finish();
    }else if(sector<2 && distance>=(sector+1)*2880 && !jump)sector++;
}
void key(int k){
    if(k>='a' && k<='z')k-=32;
    if(k=='Q' || k==27){quit=1;return;}
    if(k=='R'){reset();return;}
    if(k=='P'){
        if(mode==PLAY)mode=PAUSED;
        else if(mode==PAUSED)mode=PLAY;
        return;
    }
    if(k==32 || k==13){
        if(mode==READY || mode==WIN)reset();
        else if(mode==PLAY)buffer=5;
        return;
    }
    if(mode!=PLAY)return;
    if((k==20 || k=='A') && goal>-132)goal-=132;
    if((k==19 || k=='D') && goal<132)goal+=132;
    if(k==17 || k=='W')gear=7;
    if(k==18 || k=='S')gear=3;
    if(k=='X')gear=5;
}
int paperX[36],paperY[36];
void fireworks(void){
    int i,j,t,x,y,color;
    unsigned char *ray;
    for(i=0;i<2;i++){
        t=(anim+12*i)%36+4;
        x=i?410:30;y=(i?65:52)+(t*t>>5);
        color=((anim/40+i)&1)?ICE:GOLD;
        ray=rays+((t-4)<<6);
        for(j=0;j<16;j++){
            line(x+ray[0],y+ray[1],x+ray[2],y+ray[3],color);
            ray+=4;
        }
    }
    for(i=0;i<36;i++){
        if(!anim){x=(i*79)%620;y=(i*43)%432;}
        else{
            x=paperX[i]+i%5+1;y=paperY[i]+3+(i&3);
            if(x>=620)x-=620;
            if(y>=432)y-=432;
        }
        paperX[i]=x;paperY[i]=y;
        box((x+8)&~3,y+38,4,6,(i*47&127)+128);
    }
}
/* The display latches flips at 60 Hz. Three 100 Hz timer edges take
   20..30 ms, so even a light frame targets the second refresh. */
unsigned int timer[2],started;
unsigned int ticks(void){
    l80_syscall(3,0,(int)timer,0);
    return timer[0];
}
void draw(void){
    int y,i,metres;
    pkt[0]=pkt[1]=pkt[4]=pkt[5]=0;pkt[2]=640;pkt[3]=480;
    send(6);
    if(mode!=PLAY){tile=distance/48+2;phase=distance-(tile-2)*48;}
    road();
    y=356-jumpY[jump];
    if(mode==CRASH && reason==1)y+=anim*9;
    if(mode!=CRASH && (lanes[tile]&(offset< -66?1:offset>66?4:2)))pic(320+offset,363,16);
    pic(320+offset,y,(roll>>1)&15);
    metres=distance>>3;if(metres>1080)metres=1080;
    box(0,0,640,36,INK);
    hud[21]='1'+sector;
    if(lastM!=metres){number(hud+26,metres,4);lastM=metres;}
    if(lastScore!=score){number(hud+38,score,2);lastScore=score;}
    i=elapsed/30;
    if(lastTime!=i){number(hud+44,i,3);lastTime=i;}
    gpu_sys_command(10,10,hud);
    box(360,15,268,6,43);
    if(metres>=16)box(360,15,(metres>>4)*4,6,mode==WIN?GOLD:ICE);
    if(mode==PLAY){
        i=turn[tile];
        if(i)gpu_sys_command(10,4,i==1?leftText:rightText);
        else if(brake)gpu_sys_command(10,3,brakeText);
        else if(boost)gpu_sys_command(10,3,boostText);
        box(12,444,88,24,INK);
        if(lastSpeed!=speed){number(speedText+8,(speed*27)>>1,3);lastSpeed=speed;}
        gpu_sys_command(10,3,speedText);
    }else{
        if(mode==WIN && anim<120)fireworks();
        box(176,60,288,64,INK);
        box(176,60,288,3,mode==CRASH?RED:ICE);
        if(mode==READY){
            gpu_text(240,72,"P R I S M    R U N",ICE);
            gpu_text(244,96,"SPACE  /  LAUNCH",WHITE);
            box(48,438,544,28,INK);
            gpu_text(60,444,"A D  STEER   W S  SPEED   X  CRUISE   SPACE  JUMP   P  PAUSE",WHITE);
        }else if(mode==WIN){
            box(176,124,288,22,INK);
            gpu_text(232,69,failedSave?"FINISH / SAVE FAILED":newBest?"FINISH  /  NEW RECORD":"FINISH  /  1080 M",GOLD);
            gpu_text(236,94,resultText,WHITE);
            gpu_text(224,119,"SPACE  REPLAY     Q  EXIT",ICE);
        }else if(mode==CRASH){
            gpu_text(232,72,reason==1?"LOST IN SPACE   +2 S":"COLLISION       +2 S",RED);
            gpu_text(232,96,"RETURN TO CHECKPOINT",WHITE);
        }else{
            gpu_text(236,72,"PAUSED  /  P  RESUME",ICE);
            gpu_text(232,96,"R  RESTART    Q  EXIT",WHITE);
        }
    }
    if(mode==PLAY){
        for(i=0;i<128 && (unsigned int)(ticks()-started)<3;i++){}
    }
    gpu_present();
}
int main(void){
    int k,dirty,err;
    if(game_data_open("PRISM.DAT","PRM2"))return 1;
    if(gpu_init()){fs_close_read();return 2;}
    err=upload();fs_close_read();
    if(err){gpu_shutdown();puts("Check PRISM.DAT: read or upload failed.\r\n");return 3;}
    label(leftText,272,75,GOLD,11);label(rightText,272,75,GOLD,12);
    label(brakeText,292,75,RED,6);
    label(boostText,292,75,ICE,6);
    label(hud,16,10,WHITE,41);label(speedText,24,448,ICE,8);
    loadBest();
    reset();mode=READY;draw();
    while(!quit){
        dirty=mode==PLAY || mode==CRASH || (mode==WIN && anim<120);
        k=l80_syscall(33,0,0,0)&255;
        if(k){key(k);dirty=1;}
        if(dirty && !quit){started=ticks();step();draw();}
    }
    gpu_shutdown();return 0;
}
