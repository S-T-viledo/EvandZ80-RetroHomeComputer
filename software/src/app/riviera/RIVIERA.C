/* RIVIERA GP - Sunwell Z80 / RGB332. One step = 1/30 game second.
   Track distance is measured in quarters of a metre. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/FS.H"
#include "/LIB80/INCLUDE/GAMEDAT.H"
extern int l80_syscall(int,int,int,int);
extern int gpu_sys_command(int,int,char *);
extern unsigned int shapes[];
extern unsigned char curves[],grades[],proj[],sizes[],trees[],deflect[],mapX[],mapY[];
extern int pages;
#define INK 5
#define WHITE 255
#define ICE 127
#define GOLD 253
#define LAP 7424
#define END 14848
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
    gpu_text(240,200,"R I V I E R A   G P",ICE);
    gpu_text(212,234,"LOADING  /  RIVIERA  GP",WHITE);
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


/* Pitched GPU sprite with independent viewport clipping. */
int base,cam,bend,horizon,curve16;
void blit(int x,int y,int w,int h,int pitch,unsigned int lo,int hi){
    int skip;
    if(x>=320 || x+w<=0 || y<0 || y>=480)return;
    if(x<0){
        skip=-x;w-=skip;x=0;
        lo+=skip;if(lo<skip)hi++;
    }
    if(w>320-x)w=320-x;
    if(h>480-y)h=480-y;
    pkt[0]=x+base;pkt[1]=y;pkt[2]=w;pkt[3]=h;
    pkt[4]=lo;pkt[5]=hi;pkt[6]=pitch&255;
    send(18);
}
void sprite(int x,int y,int id) __naked {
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
    ld a,(_pkt+4)
    ld (_pkt+12),a
    pop hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld c,(hl)
    inc hl
    ld b,(hl)
    ex de,hl
    ld de,(_pkt+6)
    or a
    sbc hl,de
    ret c
    ld (_pkt+2),hl
    ; Clip the sprite bottom (map markers can extend below row 479).
    add hl,de
    ld de,480
    or a
    sbc hl,de
    jr c,rv_y_ok
    jr z,rv_y_ok
    ex de,hl
    ld hl,(_pkt+6)
    or a
    sbc hl,de
    ret c
    ret z
    ld (_pkt+6),hl
.rv_y_ok
    ld hl,(_pkt+4)
    srl h
    rr l
    ex de,hl
    ld h,b
    ld l,c
    or a
    sbc hl,de
    bit 7,h
    jr z,rv_blit_right
    ld de,(_pkt+4)
    add hl,de
    ret nc
    ld a,h
    or l
    ret z
    ld (_pkt+4),hl
    ex de,hl
    or a
    sbc hl,de
    ld de,(_pkt+8)
    add hl,de
    ld (_pkt+8),hl
    jr nc,rv_blit_zero
    ld hl,_pkt+10
    inc (hl)
.rv_blit_zero
    ld hl,0
.rv_blit_right
    ld de,(_base)
    push hl
    add hl,de
    ld (_pkt),hl
    pop de
    ld hl,320
    or a
    sbc hl,de
    ret c
    ret z
    ld de,(_pkt+4)
    or a
    sbc hl,de
    jr nc,rv_sprite_ready
    add hl,de
    ld (_pkt+4),hl
.rv_sprite_ready
    ld b,18
    jp pr_send
#endasm
}
/* Signed byte times unsigned byte, high byte only. */
int center(int u) __z88dk_fastcall __naked {
#asm
    ld de,_deflect
    add hl,de
    ld a,(_curve16)
    ld e,a
    ld a,(hl)
    call rv_mul
    ; Shared near-road origin, only bend the far field.
    sra h
    sra h
    ld a,(_cam)
    neg
    add a,160
    add a,h
    ld l,a
    ld h,0
    ret
.rv_mul
    ld d,0
    bit 7,e
    jr z,rv_unsigned
    dec d
.rv_unsigned
    ld hl,0
    add hl,hl
    add a,a
    jr nc,rv_m0
    add hl,de
.rv_m0
    add hl,hl
    add a,a
    jr nc,rv_m1
    add hl,de
.rv_m1
    add hl,hl
    add a,a
    jr nc,rv_m2
    add hl,de
.rv_m2
    add hl,hl
    add a,a
    jr nc,rv_m3
    add hl,de
.rv_m3
    add hl,hl
    add a,a
    jr nc,rv_m4
    add hl,de
.rv_m4
    add hl,hl
    add a,a
    jr nc,rv_m5
    add hl,de
.rv_m5
    add hl,hl
    add a,a
    jr nc,rv_m6
    add hl,de
.rv_m6
    add hl,hl
    add a,a
    jr nc,rv_m7
    add hl,de
.rv_m7
    ret
#endasm
}
int mode,frame,quit;
#define CARS 14
int dist[CARS],speed[CARS],frac[CARS],side[CARS],done[CARS];
int place[8],order[8],sequence;
int paint[]={0,1,2,3,4,5,6,7,2,6,5,4,7,3};
/* Signed distance along the physical circuit, including the lap seam. */
int ahead(int a,int b){
    int gap;
    gap=dist[a]-dist[b];
    if(gap>LAP/2)gap-=LAP;
    if(gap<-LAP/2)gap+=LAP;
    return gap;
}
/* Extra cars share the same road and collision pass but never score.
   Introduce one beyond the 410-unit draw range only on a clear stretch. */
void traffic(void){
    int i,p,g,slot,clear,keep,x;
    slot=-1;
    for(i=8;i<CARS;i++){
        if(!done[i]){
            if(speed[i]<46)speed[i]++;
            frac[i]+=speed[i];dist[i]+=frac[i]>>4;frac[i]&=15;
            if(dist[i]>=LAP)dist[i]-=LAP;
            keep=0;
            for(p=0;p<2;p++){
                g=ahead(i,p);
                if(!done[p] && g>=-96 && g<=640)keep=1;
            }
            if(!keep)done[i]=1;
        }
        if(done[i])slot=i;
    }
    if(slot<0 || (frame&7))return;
    for(p=0;p<2;p++){
        if(done[p] || speed[p]<54 || dist[p]>END-440)continue;
        clear=1;
        for(i=0;i<CARS;i++){
            if(i==p || done[i])continue;
            g=ahead(i,p);
            if(g>0 && g<460){clear=0;break;}
        }
        if(!clear)continue;
        dist[slot]=dist[p]+432;
        if(dist[slot]>=LAP)dist[slot]-=LAP;
        g=ahead(slot,1-p);
        if(!done[1-p] && g>=-32 && g<=410)continue;
        x=side[p];
        if(x<-64)x=-64;
        if(x>64)x=64;
        side[slot]=x;speed[slot]=46+((sequence*7)&15);
        done[slot]=frac[slot]=0;
        paint[slot]=2+sequence;
        if(++sequence==6)sequence=0;
        return;
    }
}
int coast[2],held[2],pulse[2],steer[2],flash[2];
int absolute(int x){return x<0?-x:x;}
int section(int d){return (d>=LAP?d-LAP:d)>>4;}
void reset(void){
    int i;
    frame=sequence=0;mode=1;
    for(i=8;i<CARS;i++)done[i]=1;
    for(i=0;i<8;i++){
        dist[i]=(i>>1)*36;side[i]=(i&1)?43:-43;
        speed[i]=frac[i]=done[i]=0;
        place[i]=7-(i&6)+(i&1);order[i]=6-(i&6)+(i&1);
        if(i<2)coast[i]=held[i]=pulse[i]=steer[i]=flash[i]=0;
    }
}
/* Read-only cursor on KEYBOARD.ASM IM2 ring. OS owns the tail. */
#define RAW_HEAD (*(volatile unsigned char *)0xff14)
unsigned char cursorBit,bitCount,scanByte,odd,releaseKey,extendedKey;
unsigned char pads[2],physical[2];
unsigned char autoGas,showKeys,badFrames,startErrors;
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
void key(int k){
    int p,b;
    if(k>='a' && k<='z')k-=32;
    if(k=='1'){autoGas=1;return;}
    if(k=='2'){showKeys=1;return;}
    if(k=='3'){showKeys=0;return;}
    if(k=='0'){
        autoGas=badFrames=0;startErrors=OS_ERRORS;
        pads[0]=pads[1]=held[0]=held[1]=0;
        return;
    }
    if(k=='Q'||k==27){quit=1;return;}
    if(k=='R'){reset();return;}
    if(k=='P'){if(mode==1)mode=2;else if(mode==2)mode=1;return;}
    if(k==32||k==13){if(!mode||mode==3)reset();return;}
    /* The launcher sends complete held-key masks. Ordinary SIO/PS2
       key presses still work as latched throttle and steering pulses. */
    if(k>=128 && k<160){physical[(k>>4)&1]=0;held[(k>>4)&1]=k&15;pulse[(k>>4)&1]=0;return;}
    if(mode!=1)return;
    p=k>=17 && k<=20;
    b=held[p];
    if(k=='W'||k==17)b=(b&12)|1;
    if(k=='S'||k==18)b=(b&12)|2;
    if(k=='A'||k==20){b=(b&3)|4;pulse[p]=7;}
    if(k=='D'||k==19){b=(b&3)|8;pulse[p]=7;}
    held[p]=b;
}
/* Narrow phase after the assembly contact filter. */
void resolve(int i,int j){
    int gap,delta,a,b,t;
            gap=ahead(j,i);
            if(absolute(gap)>=17)return;
            delta=side[j]-side[i];
            if(absolute(delta)>=50)return;
            a=gap>0?i:j;b=i+j-a;
            if(absolute(gap)>11 && absolute(delta)<38){
                dist[a]-=17-absolute(gap);
                if(dist[a]<0)dist[a]=a<8?0:dist[a]+LAP;
                if(speed[a]>speed[b])speed[a]=speed[b];
            }else{
                t=(51-absolute(delta))>>1;
                if(delta<0)t=-t;
                side[i]-=t;side[j]+=t;
            }
}
/* Reuse the previous order until a car passes its predecessor. */
int ranked(void) __naked {
#asm
    ld hl,_order
    ld bc,0x7fff
    ld a,8
.rv_rank
    push af
    ld e,(hl)
    ld d,0
    inc hl
    inc hl
    push hl
    ld hl,_dist
    add hl,de
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld h,b
    ld l,c
    or a
    sbc hl,de
    pop hl
    jr c,rv_overtake
    jr nz,rv_rank_ok
    jr rv_rank_ok
.rv_overtake
    pop af
    ld hl,0
    ret
.rv_rank_ok
    ld b,d
    ld c,e
    pop af
    dec a
    jr nz,rv_rank
    ld hl,1
    ret
#endasm
}
/* Filter both axes in registers. Only overlapping pairs reach the
   full response. Re-read positions after a collision. */
void contacts(void) __naked {
#asm
    push ix
    ld ix,_dist
    ld c,0
.rv_outer
    ld a,(ix+112)
    or (ix+113)
    jr nz,rv_outer_next
    ld b,c
.rv_after_pair
    inc b
    ld a,b
    cp 14
    jr nc,rv_outer_next
    add a,a
    ld e,a
    ld d,0
    ld hl,_dist
    add hl,de
    ld a,16
    sub (ix+0)
    ld e,a
.rv_inner
    ld a,(hl)
    add a,e
    cp 33
    jr nc,rv_inner_next
    push hl
    push de
    ld de,112
    add hl,de
    ld a,(hl)
    inc hl
    or (hl)
    jr nz,rv_no_pair
    ld de,-29
    add hl,de
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld l,(ix+84)
    ld h,(ix+85)
    or a
    sbc hl,de
    ld de,49
    add hl,de
    ld a,h
    or a
    jr nz,rv_no_pair
    ld a,l
    cp 99
    jr nc,rv_no_pair
    pop de
    pop hl
    push bc
    ld h,0
    ld l,c
    push hl
    ld l,b
    push hl
    call _resolve
    pop hl
    pop hl
    pop bc
    jr rv_after_pair
.rv_no_pair
    pop de
    pop hl
.rv_inner_next
    inc hl
    inc hl
    inc b
    ld a,b
    cp 14
    jr c,rv_inner
.rv_outer_next
    inc ix
    inc ix
    inc c
    ld a,c
    cp 13
    jp c,rv_outer
    pop ix
    ld hl,_side
    ld b,14
.rv_clamp
    ld e,(hl)
    inc hl
    ld d,(hl)
    dec hl
    push hl
    ld hl,102
    add hl,de
    bit 7,h
    jr nz,rv_low
    ld a,h
    or a
    jr nz,rv_high
    ld a,l
    cp 205
    jr c,rv_clamped
.rv_high
    ld de,102
    jr rv_clamped
.rv_low
    ld de,-102
.rv_clamped
    pop hl
    ld (hl),e
    inc hl
    ld (hl),d
    inc hl
    djnz rv_clamp
    ret
#endasm
}
void rivals(void) __naked {
#asm
    push ix
    ld ix,_dist+4
    ld bc,360
    ld a,2
.rv_ai
    push af
    push bc
    ld e,a
    ld a,(ix+112)
    or (ix+113)
    jp nz,rv_ai_next
    ld l,(ix+0)
    ld h,(ix+1)
    add hl,bc
    bit 1,h
    ld a,14
    jr nz,rv_lane
    neg
.rv_lane
    bit 0,e
    jr z,rv_left_lane
    add a,48
    jr rv_lane_set
.rv_left_lane
    sub 48
.rv_lane_set
    xor 128
    ld b,a
    ld a,(ix+84)
    xor 128
    cp b
    jr z,rv_speed
    jr nc,rv_steer_l
    ; Crossing zero also updates the signed high byte.
    inc (ix+84)
    jr nz,rv_speed
    inc (ix+85)
    jr rv_speed
.rv_steer_l
    dec (ix+84)
    ld a,(ix+84)
    cp 255
    jr nz,rv_speed
    dec (ix+85)
.rv_speed
    ld l,(ix+0)
    ld a,(ix+1)
    cp 29
    jr c,rv_first
    sub 29
.rv_first
    ld h,a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld bc,_curves
    add hl,bc
    ld a,(hl)
    sub 8
    jp p,rv_curve
    neg
.rv_curve
    ld b,a
    add a,a
    add a,b
    ld b,a
    ld a,e
    and 3
    add a,a
    ld c,a
    add a,a
    add a,c
    add a,76
    sub b
    cp (ix+28)
    jr z,rv_advance
    jr c,rv_slow
    inc (ix+28)
    jr rv_advance
.rv_slow
    dec (ix+28)
.rv_advance
    ld a,(ix+28)
    add a,(ix+56)
    ld b,a
    and 15
    ld (ix+56),a
    ld a,b
    rrca
    rrca
    rrca
    rrca
    and 15
    add a,(ix+0)
    ld (ix+0),a
    jr nc,rv_ai_next
    inc (ix+1)
    ld a,(ix+1)
    cp 58
    jr c,rv_ai_next
    xor a
    ld (ix+0),a
    ld (ix+28),a
    ld hl,(_frame)
    ld (ix+112),l
    ld (ix+113),h
.rv_ai_next
    inc ix
    inc ix
    pop hl
    ld bc,180
    add hl,bc
    ld b,h
    ld c,l
    pop af
    inc a
    cp 8
    jp nz,rv_ai
    pop ix
    ret
#endasm
}
/* Input masks: gas, brake, left, right. Keep both players in step
   with their original quarter-metre integrator. */
void players(void) __naked {
#asm
    push ix
    push iy
    ld ix,_dist
    ld iy,_coast
    ld b,2
.rv_p
    push bc
    ld a,(ix+112)
    or (ix+113)
    jp nz,rv_player_end
    ld a,(iy+16)
    or a
    jr z,rv_gas
    dec (iy+16)
.rv_gas
    ld a,(ix+28)
    ld c,(iy+4)
    bit 1,c
    jr nz,rv_brake
    ld a,(_autoGas)
    or c
    and 1
    ld a,(ix+28)
    jr z,rv_coast
    add a,2
    cp 113
    jr c,rv_acc
    ld a,112
    jr rv_acc
.rv_brake
    sub 5
    jr nc,rv_acc
    xor a
    jr rv_acc
.rv_coast
    or a
    jr z,rv_acc
    dec a
.rv_acc
    ld (ix+28),a
    xor a
    bit 3,c
    jr z,rv_notright
    ld a,6
.rv_notright
    bit 2,c
    jr z,rv_turn
    sub 6
.rv_turn
    sub (iy+12)
    jr z,rv_pulse
    jp m,rv_reduce
    inc (iy+12)
    jr nz,rv_pulse
    inc (iy+13)
    jr rv_pulse
.rv_reduce
    dec (iy+12)
    ld a,(iy+12)
    cp 255
    jr nz,rv_pulse
    dec (iy+13)
.rv_pulse
    ld a,(iy+8)
    or a
    jr z,rv_motion
    dec (iy+8)
    jr nz,rv_motion
    ld a,c
    and 3
    ld (iy+4),a
.rv_motion
    ld a,(ix+28)
    ld e,(iy+12)
    cp 32
    jr nc,rv_fast
    call rv_mul
    bit 7,h
    jr z,rv_shrink
    ld de,31
    add hl,de
.rv_shrink
    add hl,hl
    add hl,hl
    add hl,hl
    ld e,h
.rv_fast
    ld a,(ix+84)
    add a,e
    ld b,a
    ld a,(ix+28)
    sub 48
    jr c,rv_limit
    jr z,rv_limit
    ld c,a
    ld l,(ix+0)
    ld a,(ix+1)
    cp 29
    jr c,rv_plap
    sub 29
.rv_plap
    ld h,a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld de,_curves
    add hl,de
    ld a,(hl)
    sub 8
    jr z,rv_limit
    ld e,a
    ld a,c
    call rv_mul
    ld de,-112
    bit 7,h
    jr nz,rv_negative
.rv_under
    add hl,de
    jr nc,rv_limit
    dec b
    jr rv_under
.rv_negative
    ld de,112
.rv_over
    add hl,de
    bit 7,h
    jr nz,rv_extra
    ld a,h
    or l
    jr nz,rv_limit
.rv_extra
    inc b
    jr rv_over
.rv_limit
    ld a,b
    add a,102
    cp 205
    jr c,rv_inside
    bit 7,b
    ld b,102
    jr z,rv_hit
    ld b,-102
.rv_hit
    ld (iy+16),4
    ld a,(ix+28)
    cp 37
    jr c,rv_inside
    sub 6
    ld (ix+28),a
.rv_inside
    ld (ix+84),b
    ld a,b
    rla
    sbc a,a
    ld (ix+85),a
    ld a,(ix+56)
    add a,(ix+28)
    ld b,a
    and 15
    ld (ix+56),a
    ld a,b
    rrca
    rrca
    rrca
    rrca
    and 15
    add a,(ix+0)
    ld (ix+0),a
    jr nc,rv_player_end
    inc (ix+1)
    ld a,(ix+1)
    cp 58
    jr c,rv_player_end
    ld a,(ix+0)
    ld (iy+0),a
    xor a
    ld (ix+0),a
    ld (ix+28),a
    ld hl,(_frame)
    ld (ix+112),l
    ld (ix+113),h
.rv_player_end
    inc ix
    inc ix
    inc iy
    inc iy
    pop bc
    dec b
    jp nz,rv_p
    pop iy
    pop ix
    ret
#endasm
}
void step(void){
    int i,j,pos,car;
    if(mode!=1)return;
    if(frame<29999)frame++;
    /* Only the chase camera rolls through. Times and positions stay fixed. */
    for(i=0;i<2;i++)if(done[i] && coast[i]<32)
        coast[i]+=1+((32-coast[i])>>3);
    rivals();
    players();
    traffic();
    contacts();
    if(!ranked()){
    for(i=0;i<8;i++){
        car=order[i];
        pos=i;
        while(pos){
            j=order[pos-1];
            if(dist[j]>dist[car] || (dist[j]==dist[car] && (done[j]<done[car] || (done[j]==done[car] && j<car))))break;
            order[pos]=j;pos--;
        }
        order[pos]=car;
    }
    for(i=0;i<8;i++)place[order[i]]=i+1;
    }
    if(coast[0]>=32 && coast[1]>=32)mode=3;
}
/* Each band is a 512-pitch window into the asphalt. Only its
   horizontal origin and destination y depend on the camera. */
void bands(int bank) __z88dk_fastcall __naked {
#asm
    push ix
    ld a,l
    ld (_pkt+10),a
    ld hl,(_base)
    ld (_pkt),hl
    ld hl,(_horizon)
    ld (_pkt+2),hl
    ld hl,320
    ld (_pkt+4),hl
    xor a
    ld (_pkt+7),a
    ld (_pkt+9),a
    ld (_pkt+11),a
    ld (_pkt+12),a
    ld ix,rv_bands
.rv_next_band
    ld l,(ix+0)
    ld h,0
    call _center
    xor a
    sub l
    ld (_pkt+8),a
    ld a,(ix+1)
    ld (_pkt+6),a
    ld b,18
    call pr_send
    ld a,(ix+1)
    ld e,a
    ld d,0
    ld hl,(_pkt+2)
    add hl,de
    ld (_pkt+2),hl
    ld hl,_pkt+9
    add a,a
    add a,(hl)
    ld (hl),a
    jr nc,rv_same_bank
    inc hl
    inc (hl)
.rv_same_bank
    inc ix
    inc ix
    ld a,(ix+0)
    or a
    jr nz,rv_next_band
    pop ix
    ret
.rv_bands
    ; (midpoint depth, height), covering exactly 238 rows
    defb 21,6,27,6,33,6,39,6,45,6,51,6,57,6,63,6,72,12,84,12,96,12,108,12,120,12,132,12
    defb 150,24,174,24,198,24,222,24,245,22,0
#endasm
}
void road(int zone){
    sprite(160-(curve16>>2),224,1+zone);
    bands(zone==2?45:32);
}
/* Convex faces in viewport coordinates. Pin the outer edge at the
   split so one camera cannot draw into the other camera's page. */

int edge(int x){
    if(x<0)return base;
    if(x>320)return base+320;
    return base+x;
}
/* Clip the local coordinates while packing the GPU vertices. IX addresses
   sccz80 arguments, last argument at IX+4 after saving IX. */
void face(int a,int b,int c,int d,int e,int f,int g,int h,int color) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld a,(ix+4)
    ld (_pkt+12),a
    ld l,(ix+20)
    ld h,(ix+21)
    call rv_x
    ld (_pkt),hl
    ld l,(ix+18)
    ld h,(ix+19)
    call rv_y
    ld (_pkt+2),hl
    ld l,(ix+16)
    ld h,(ix+17)
    call rv_x
    ld (_pkt+4),hl
    ld l,(ix+14)
    ld h,(ix+15)
    call rv_y
    ld (_pkt+6),hl
    ld l,(ix+12)
    ld h,(ix+13)
    call rv_x
    ld (_pkt+8),hl
    ld l,(ix+10)
    ld h,(ix+11)
    call rv_y
    ld (_pkt+10),hl
    ld l,(ix+8)
    ld h,(ix+9)
    call rv_x
    ld (_pkt+14),hl
    ld l,(ix+6)
    ld h,(ix+7)
    call rv_y
    ld (_pkt+16),hl
    jr rv_quad
.rv_x
    ld a,h
    or a
    jr z,rv_in
    jp m,rv_left
    dec a
    jr nz,rv_right
    ld a,l
    cp 64
    jr c,rv_in
.rv_right
    ld hl,320
.rv_in
    ld de,(_base)
    add hl,de
    ret
.rv_left
    ld hl,(_base)
    ret
.rv_y
    ld a,h
    or a
    ret z
    dec a
    jr nz,rv_floor
    ld a,l
    cp 224
    ret c
.rv_floor
    ld hl,480
    ret
.rv_quad
    pop ix
    ld bc,0x2702
    call pr_send
    ld hl,_pkt+8
    ld de,_pkt+4
    ld bc,4
    ldir
    inc hl
    inc hl
    ld bc,4
    ldir
    ld bc,0x2702
    jp pr_send
#endasm
}
void panel(int x,int y,int r,int a,int b,int w,int color) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld a,(ix+4)
    ld (_pkt+12),a
    ld l,(ix+14)
    ld h,(ix+15)
    call rv_y
    ld (_pkt+2),hl
    ld (_pkt+6),hl
    ld l,(ix+16)
    ld h,(ix+17)
    ld c,(ix+12)
    ld b,(ix+13)
    push hl
    add hl,bc
    call rv_x
    ld (_pkt+4),hl
    pop hl
    or a
    sbc hl,bc
    call rv_x
    ld (_pkt),hl
    ld l,(ix+8)
    ld h,(ix+9)
    call rv_y
    ld (_pkt+10),hl
    ld (_pkt+16),hl
    ld l,(ix+10)
    ld h,(ix+11)
    ld c,(ix+6)
    ld b,(ix+7)
    push hl
    add hl,bc
    call rv_x
    ld (_pkt+8),hl
    pop hl
    or a
    sbc hl,bc
    call rv_x
    ld (_pkt+14),hl
    jp rv_quad
#endasm
}
extern unsigned char models[],geometry[];
unsigned char transform[]={64,0,0,0,64,0,0,0,64};
void uploadModels(void){
    int i,j,k;
    unsigned char *p;
    p=geometry+2;
    for(k=0;k<2;k++){
        for(i=0;i<geometry[k];i++){
            pkt[0]=(i<<8)+k;
            for(j=2;j<6;j++)((unsigned char *)pkt)[j]=*p++;
            send(43);
        }
    }
}
void matrix(int yaw){
    int i;
    if(transform[2]==(unsigned char)yaw && transform[5]==(unsigned char)((horizon-258)>>2))return;
    transform[2]=yaw;
    transform[5]=(horizon-258)>>2;
#asm
    ld hl,_transform
    ld de,_pkt+1
    ld bc,9
    ldir
#endasm
    ((unsigned char *)pkt)[0]=2;
    send(43);
}
/* Convert a signed pixel offset to world coordinates without a long
   multiply. Depth is 32..488, the second term supplies bit eight. */
int translate(int x,int depth) __naked {
#asm
    ld hl,2
    add hl,sp
    ld a,(hl)
    inc hl
    ld b,(hl)
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)
.rv_translate
    ld h,d
    ld l,e
    add hl,hl
    add hl,hl
    ex de,hl
    ld hl,0
    ld c,0
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t0
    add hl,de
    jr nc,rv_tcarry0
    inc c
.rv_tcarry0
    bit 7,d
    jr z,rv_t0
    dec c
.rv_t0
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t1
    add hl,de
    jr nc,rv_tcarry1
    inc c
.rv_tcarry1
    bit 7,d
    jr z,rv_t1
    dec c
.rv_t1
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t2
    add hl,de
    jr nc,rv_tcarry2
    inc c
.rv_tcarry2
    bit 7,d
    jr z,rv_t2
    dec c
.rv_t2
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t3
    add hl,de
    jr nc,rv_tcarry3
    inc c
.rv_tcarry3
    bit 7,d
    jr z,rv_t3
    dec c
.rv_t3
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t4
    add hl,de
    jr nc,rv_tcarry4
    inc c
.rv_tcarry4
    bit 7,d
    jr z,rv_t4
    dec c
.rv_t4
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t5
    add hl,de
    jr nc,rv_tcarry5
    inc c
.rv_tcarry5
    bit 7,d
    jr z,rv_t5
    dec c
.rv_t5
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t6
    add hl,de
    jr nc,rv_tcarry6
    inc c
.rv_tcarry6
    bit 7,d
    jr z,rv_t6
    dec c
.rv_t6
    add hl,hl
    rl c
    add a,a
    jr nc,rv_t7
    add hl,de
    jr nc,rv_tcarry7
    inc c
.rv_tcarry7
    bit 7,d
    jr z,rv_t7
    dec c
.rv_t7
    ld l,h
    ld h,c
    inc b
    dec b
    ret z
    add hl,de
    ret
#endasm
}
void instance(int id,int tint) __naked {
#asm
    ld hl,2
    add hl,sp
    ld c,(hl)
    inc hl
    inc hl
    ld a,(hl)
.rv_instance
    add a,a
    add a,a
    ld l,a
    ld h,0
    ld de,_models
    add hl,de
    ld a,3
    ld (_pkt),a
    ld de,_pkt+1
    ld a,c
    ld (_pkt+11),a
    xor a
    ld (_pkt+10),a
    ldi
    ldi
    ldi
    ld a,(hl)
    ld (_pkt+12),a
    ld b,43
    jp pr_send
#endasm
}
void modelAt(int id,int x,int y,int z,int tint) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld l,(ix+6)
    ld h,(ix+7)
    ld de,40
    add hl,de
    push hl
    add hl,hl
    add hl,hl
    ld (_pkt+8),hl
    ld hl,(_base)
    ld de,-320
    add hl,de
    ld e,(ix+10)
    ld d,(ix+11)
    add hl,de
    ex de,hl
    pop bc
    push bc
    ld a,c
    call rv_translate
    ld (_pkt+4),hl
    ld l,(ix+8)
    ld h,(ix+9)
    ld de,-240
    add hl,de
    ex de,hl
    pop bc
    ld a,c
    call rv_translate
    ld (_pkt+6),hl
    ld a,(ix+12)
    ld c,(ix+4)
    pop ix
    jp rv_instance
#endasm
}
int enamel[]={229,47,248,25,171,254,236,73};
void coupe(int j,int z,int u,int x){
    int id,k,y,yaw,w,top,glass,tail,t;
    unsigned int *decal;
    id=paint[j];y=horizon+u-18;
    k=sizes[u];decal=shapes+((132+id*12+k)<<2);
    w=decal[0]>>1;
    if(x+w<-25 || x-w>345)return;
    yaw=j<2?steer[j]:0;
    if(x>w+8 && x+w<312 && y<480){
        matrix((base?40:-40)+yaw*2);
        modelAt(4,x,y,z,enamel[id]);
        instance(5,0);
    }else{
        /* Mesh rejects a whole primitive across the screen edge. */
        /* Keep a continuous roof and rear window across the split.
           The HUD covers the bottom 60 rows after both views draw. */
        top=y-(u>>2)-(u>>3);
        glass=top+(w>>2);
        tail=y-decal[1]+3;
        k=x+((160-x)>>3)+yaw;
        t=w-(w>>2);
        panel(k,top,t,x,y-5,w,enamel[id]);
        panel(k-(w>>3),top,w>>4,k-(w>>3),glass,w>>4,WHITE);
        panel(k+(w>>3),top,w>>4,k+(w>>3),glass,w>>4,WHITE);
        panel(k,glass,t-2,x,tail,w-6,5);
        panel(k,glass+2,t-4,x,tail-2,w-8,42);
        panel(k-(t>>1),glass+2,t>>2,x-(t>>1),tail-2,t>>3,78);
    }
    if(j>=8){
        k=x+((160-x)>>3);w=decal[0]>>1;
        panel(k,y-(u>>2)-(u>>4)-3,w>>2,k,y-(u>>2)-(u>>4),w>>2,GOLD);
    }
    sprite(x,y,132+id*12+sizes[u]);
    if(j<2 && (held[j]&2)){
        k=w>>2;
        panel(x-3*k,y-(w>>1)-4,k,x-3*k,y-(w>>1),k,GOLD);
        panel(x+3*k,y-(w>>1)-4,k,x+3*k,y-(w>>1),k,GOLD);
    }
}
int visible[CARS],depth[CARS];
unsigned char nvisible;
/* Walk the race order first, then traffic. Normalize distance to
   [-23, LAP-24] and reject non-visible cars before sorting. */
int collect(int p) __z88dk_fastcall __naked {
#asm
    push ix
    push iy
    xor a
    ld (_nvisible),a
    ld a,l
    add a,a
    ld c,a
    ld b,0
    ld hl,_dist
    add hl,bc
    ld e,(hl)
    inc hl
    ld d,(hl)
    ld hl,_coast
    add hl,bc
    ld a,(hl)
    ld l,a
    ld h,0
    add hl,de
    ex de,hl
    ld hl,23
    or a
    sbc hl,de
    push hl
    pop iy
    ld ix,_order
    ld b,0
    ld d,0
.rv_car
    ld a,b
    cp 8
    jr nc,rv_car_id
    ld a,(ix+0)
    inc ix
    inc ix
.rv_car_id
    add a,a
    ld e,a
    cp c
    jr z,rv_self
    ld hl,_done
    add hl,de
    ld a,(hl)
    inc hl
    or (hl)
    jp nz,rv_skip_car
    ld hl,_dist
    add hl,de
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    push iy
    pop de
    add hl,de
    bit 7,h
    jr z,rv_forward
    ld a,h
    add a,29
    ld h,a
    jp rv_range
.rv_forward
    ld a,h
    cp 29
    jr c,rv_range
    sub 29
    ld h,a
.rv_range
    ld d,0
    ld a,h
    cp 2
    jr nc,rv_skip_car
    or a
    jr z,rv_in_range
    ld a,l
    cp 178
    jr nc,rv_skip_car
.rv_in_range
    ld de,-23
    add hl,de
    ld d,0
    jr rv_insert
.rv_self
    ld hl,0
.rv_insert
    ; Append in traversal order.
    push bc
    push hl
    ld a,b
    cp 8
    jr nc,rv_keep_id
    ld a,(ix-2)
.rv_keep_id
    ld c,a
    ld a,(_nvisible)
    ld e,a
    inc a
    ld (_nvisible),a
    ld hl,_visible
    add hl,de
    add hl,de
    ld (hl),c
    inc hl
    ld (hl),0
    ld hl,_depth
    add hl,de
    add hl,de
    pop bc
    ld (hl),c
    inc hl
    ld (hl),b
    pop bc
.rv_skip_car
    inc b
    ld a,b
    cp 14
    jp nz,rv_car
    ld a,(_nvisible)
    ld l,a
    ld h,0
    pop iy
    pop ix
    ret
#endasm
}
int carX,carU,carY,dropY;
/* Depth comes from collect(), in race order except for traffic and
   lapped cars. Insertion-sort only entries that are out of order. */
void vehicles(int p) __z88dk_fastcall __naked {
#asm
    call _collect
    push ix
    push iy
    ld b,l
    ld ix,_depth
    ld iy,_visible
    dec b
    jr z,rv_sorted
.rv_sort
    inc ix
    inc ix
    inc iy
    inc iy
    ld l,(ix+0)
    ld h,(ix+1)
    ld e,(ix-2)
    ld d,(ix-1)
    or a
    sbc hl,de
    jr z,rv_sort_next
    bit 7,h
    jr nz,rv_sort_next
    push ix
    push iy
    add hl,de
    ld c,(iy+0)
.rv_shift
    ld (ix+0),e
    ld (ix+1),d
    ld a,(iy-2)
    ld (iy+0),a
    dec ix
    dec ix
    dec iy
    dec iy
    push hl
    push ix
    pop hl
    ld de,_depth
    or a
    sbc hl,de
    pop hl
    jr z,rv_place
    ld e,(ix-2)
    ld d,(ix-1)
    push hl
    or a
    sbc hl,de
    pop hl
    jp p,rv_shift
.rv_place
    ld (iy+0),c
    ld (ix+0),l
    ld (ix+1),h
    pop iy
    pop ix
.rv_sort_next
    dec b
    jp nz,rv_sort
.rv_sorted
    ld ix,_depth
    ld iy,_visible
.rv_render
    ld l,(ix+0)
    ld h,(ix+1)
    ld de,8
    add hl,de
    ld a,0
    bit 7,h
    jr z,rv_depth_ok
    ld a,l
    neg
    add a,a
    ld e,a
    add a,a
    add a,e
    ld hl,0
.rv_depth_ok
    ld (_dropY),a
    ld de,_proj
    add hl,de
    ld l,(hl)
    ld h,0
    push hl
    call _center
    pop bc
    push hl
    ld e,(iy+0)
    ld d,0
    ld hl,_side
    add hl,de
    add hl,de
    ld e,(hl)
    ld a,c
    call rv_mul
    ; Extend before doubling: screen offsets can exceed 127.
    ld a,h
    rla
    sbc a,a
    add hl,hl
    rla
    ld l,h
    ld h,a
    pop de
    add hl,de
    ld (_carX),hl
    ld a,c
    ld (_carU),a
    ld hl,_sizes
    add hl,bc
    ld b,(hl)
    ld a,(iy+0)
    add a,a
    ld e,a
    ld d,0
    ld hl,_paint
    add hl,de
    ld a,(hl)
    ld l,a
    ld a,c
    cp 86
    jr nc,rv_near
    ld a,l
    rlca
    rlca
    rlca
    rlca
    add a,b
    add a,4
    ld l,a
    ld h,0
    push hl
    ld hl,(_carX)
    push hl
    ld b,0
    ld hl,(_horizon)
    add hl,bc
    ld de,-18
    add hl,de
    push hl
    jp rv_draw_decal
.rv_near
    ld a,(_dropY)
    or a
    jr nz,rv_detail
    ld a,(iy+0)
    cp 8
    jr nc,rv_detail
    cp 2
    jr nc,rv_body
    add a,a
    ld e,a
    ld hl,_held
    add hl,de
    bit 1,(hl)
    jr nz,rv_detail
    ld hl,_steer
    add hl,de
    ld a,(hl)
    or a
    jr nz,rv_detail
.rv_body
    ld a,(_carU)
    srl a
    srl a
    add a,6
    ld e,a
    ld hl,(_carX)
    bit 7,h
    jr nz,rv_detail
    or a
    sbc hl,de
    jr c,rv_detail
    add hl,de
    add hl,de
    ld de,320
    or a
    sbc hl,de
    jr nc,rv_detail
    ld a,(_carU)
    ld l,a
    ld h,0
    ld de,(_horizon)
    add hl,de
    ld de,-18
    add hl,de
    ld (_carY),hl
    ld de,420
    or a
    sbc hl,de
    jr c,rv_cached
.rv_detail
    ld a,(_dropY)
    ld e,a
    ld d,0
    ld hl,(_horizon)
    push hl
    add hl,de
    ld (_horizon),hl
    ld l,(iy+0)
    ld h,0
    push hl
    ld l,(ix+0)
    ld h,(ix+1)
    or a
    sbc hl,de
    ld a,e
    or a
    jr z,rv_detail_z
    ld hl,-8
.rv_detail_z
    push hl
    ld hl,(_carU)
    push hl
    ld hl,(_carX)
    push hl
    call _coupe
    pop hl
    pop hl
    pop hl
    pop hl
    pop hl
    ld (_horizon),hl
    jp rv_car_next
.rv_cached
    ld a,(iy+0)
    ld e,a
    ld d,0
    ld hl,_enamel
    add hl,de
    add hl,de
    ld c,(hl)
    ld a,e
    add a,a
    add a,e
    add a,a
    add a,a
    add a,b
    add a,132
    ld l,a
    ld h,0
    push hl
    ld hl,(_carX)
    push hl
    ld de,(_carY)
    push de
    ld a,(_base+1)
    or a
    ld hl,-40
    jr z,rv_cam
    ld hl,40
.rv_cam
    push bc
    push hl
    call _matrix
    pop hl
    pop bc
.rv_model
    ld hl,4
    push hl
    ld hl,(_carX)
    push hl
    ld hl,(_carY)
    push hl
    ld l,(ix+0)
    ld h,(ix+1)
    push hl
    push bc
    call _modelAt
    pop hl
    pop hl
    pop hl
    pop hl
    pop hl
    ld a,5
    ld c,0
    call rv_instance
.rv_draw_decal
    pop de
    pop bc
    pop hl
    push bc
    push de
    push hl
    call _sprite
    pop hl
    pop hl
    pop hl
.rv_car_next
    inc ix
    inc ix
    inc iy
    inc iy
    ld hl,_nvisible
    dec (hl)
    jp nz,rv_render
    pop iy
    pop ix
    ret
#endasm
}
void landmark(int kind,int dir,int x,int y,int z,int u){
    int r,w,t;
    r=(u>>2)+(u>>3);
    if(x+r<=0 || x-r>=320)return;
    if(kind==2){sprite(x,y,228+trees[u]);return;}
    if(kind==3){
        w=u>>5;
        panel(x,y-(u>>1),w+1,x,y,w+1,73);
        panel(x,y-u+(u>>2),r,x,y-(u>>1)+(u>>3),r,5);
        face(x-r,y-u+(u>>2),x,y-u+(u>>2),x+r,y-(u>>1),x,y-(u>>1),252);
        face(x,y-(u>>1),x+r,y-(u>>1),x,y-(u>>1)+(u>>3),x-r,y-(u>>1)+(u>>3),252);
        return;
    }
    if(x>r+2 && x+r<318){
        modelAt(kind>=4?kind-2:kind,x,y,z,0);
        return;
    }
    /* Clip roadside solids that straddle the split in screen space. */
    if(kind==5){
        w=u>>3;
        panel(x,y-u,w,x,y,w,164);
        panel(x-(w>>1),y-u,w>>1,x-(w>>1),y,w>>1,229);
    }else if(kind==1){
        panel(x,y-u,r,x,y,r,218);
        for(t=1;t<8;t+=2){
            w=y-((t*u)>>3);
            panel(x,w,r-3,x,w+(u>>4),r-3,78);
        }
    }else{
        panel(x,y-(u>>2),u>>5,x,y,u>>5,104);
        panel(x,y-u,kind?u>>3:0,x,y-(u>>2),r,48);
    }
}
/* Finish plane. Continue past the axle until the camera has gone
   under the beam. The road table ends at -8, before the camera. */
int gateX(int u){
    if(u<256)return center(u);
    return 160-cam;
}
int floorY(int y){return y<32?32:y;}
void finishGate(int d,int sub){
    int z,u,x,y,r,w,i,k,h,t,b,l,a,c,v,q,mid,outer;
    z=LAP-d;if(z<=0)z+=LAP;
    if(z>448)z-=LAP;
    if(z<-24 || d<32)return;
    u=z<-8?8192/(40+z):proj[z+8];
    if(sub){
        v=z<=-8?8192/(39+z):proj[z+7];
        u+=((v-u)*sub+8)>>4;
    }
    x=gateX(u);y=horizon+u-18;
    r=u-(u>>4);w=(u>>5)+1;
    /* The chequered ground stripe uses the same vanishing point
       as the asphalt. Keep the two rows on opposite sides of z. */
    if(u>=42 && y<410 && x>u && x+u<320){
        modelAt(7,x,y,z,0);
    }else if(y<440 && u>=42){
        h=(u>>4);
        w=(u*3+64)>>7; /* half a tile in four-pixel units */
        w=w<<3;
        l=(x-4*w)&~3;
        a=l<0?0:l;
        c=l+8*w;if(c>320)c=320;
        if(c>a)box(base+a,y-h,c-a,h+h,INK);
        t=y;
        for(i=0;i<8;i++){
            a=l<0?0:l;l+=w;
            c=l>320?320:l;
            if(c>a)box(base+a,t,c-a,h,WHITE);
            t=t==y?y-h:y;
        }
    }
    w=(u>>5)+1;
    mid=horizon-18;
    if(x>u+2 && x+u<318){
        modelAt(6,x,mid,z,0);
        h=(u+4)>>3;if(h<4)h=4;
        sprite(x,mid-((u*7)>>4)+(h>>1),257+h-4);
        return;
    }
    t=floorY(mid-((u*9)>>4));
    b=floorY(mid-((u*5)>>4));
    if(y>420)y=420;
    for(i=-1;i<=1;i+=2){
        l=x+i*r;
        if(l+w<0 || l-w>=320)continue;
        panel(l,t,w,l,y,w,37);
        panel(l-i*(w>>1),t,1+(w>>2),l-i*(w>>1),y,1+(w>>2),182);
    }
    if(b<=32)return;
    outer=r+w;
    panel(x,t,outer,x,b,outer,INK);
    panel(x,b,outer,x,b+1+(u>>6),outer,GOLD);
    h=(u+4)>>3;if(h<4)h=4;if(h>26)h=26;
    q=mid-((u*7)>>4);
    if(q+(h>>1)>=32)sprite(x,q+(h>>1),257+h-4);
    /* Only the visible squares need to be sent at the viewport edge. */
    k=((u+16)>>5)<<2;
    for(i=-1;i<=1;i+=2){
        l=(x+i*(r-k-k))&~3;
        if(l-k<0 || l+k>320 || q-k<32)continue;
        box(base+l-k,q-k,k,k,WHITE);
        box(base+l,q,k,k,WHITE);
    }
}
void dashes(int d) __z88dk_fastcall __naked {
#asm
    ld a,l
    and 31
    ld e,a
    ld a,144
    sub e
    ld e,a
    ld d,0
    ld hl,_proj+8
    add hl,de
    ld b,4
.rv_dash
    push bc
    push hl
    ld l,(hl)
    ld h,0
    push hl
    call _center
    pop bc
    push hl
    ld hl,(_horizon)
    add hl,bc
    ld de,-18
    add hl,de
    ld (_pkt+2),hl
    ld hl,255
    ld (_pkt+8),hl
    ld hl,4
    ld a,c
    cp 131
    jr c,rv_thin
    ld l,8
.rv_thin
    ld (_pkt+4),hl
    add hl,hl
    ld (_pkt+6),hl
    srl c
    srl c
    pop hl
    push hl
    push bc
    or a
    sbc hl,bc
    call nc,rv_dash_box
    pop bc
    pop hl
    add hl,bc
    call rv_dash_box
    pop hl
    ld de,-32
    add hl,de
    pop bc
    djnz rv_dash
    ret
.rv_dash_box
    ld a,h
    or a
    jr z,rv_dash_on
    ld a,l
    cp 57
    ret nc
.rv_dash_on
    ld a,l
    and 252
    ld l,a
    ld de,(_base)
    add hl,de
    ld (_pkt),hl
    ld b,4
    jp pr_send
#endasm
}
/* Resolve scenery types once per track, not once per camera per frame. */
unsigned char decor[116];
int decoX,decoY,decoU;
void initDecor(void){
    int t,k;
    for(t=0;t<116;t++){
        k=t>=84 && t<100?5:t<11 || t>108 || (t>=54 && t<=73)?1:0;
        if(k!=5){
            if(t&1)k=curves[t<<2]>12?3:4;
            else if(!(t&3))k=2;
        }
        decor[t]=k;
    }
}
void scenery(int d) __z88dk_fastcall __naked {
#asm
    push ix
    push iy
    push hl
    ld a,l
    and 63
    ld e,a
    ld d,0
    ld hl,256
    or a
    sbc hl,de
    push hl
    pop ix
    pop de
    push de
    add hl,de
    add hl,hl
    add hl,hl
    ld a,h
    cp 116
    jr c,rv_decor_idx
    sub 116
.rv_decor_idx
    ld e,a
    ld d,0
    ld hl,_decor
    add hl,de
    push hl
    pop iy
.rv_scene
    ld hl,_proj+8
    push ix
    pop de
    add hl,de
    ld l,(hl)
    ld h,0
    ld (_decoU),hl
    ld de,(_horizon)
    add hl,de
    ld de,-18
    add hl,de
    ld (_decoY),hl
    ld hl,(_decoU)
    call _center
    ld (_decoX),hl
    push iy
    pop hl
    ld de,_decor
    or a
    sbc hl,de
    bit 0,l
    jr nz,rv_scene_left
    ld de,1
    call rv_side
    jr rv_scene_end
.rv_scene_left
    ld de,-1
    call rv_side
.rv_scene_end
    ld a,(iy+0)
    cp 5
    jr nz,rv_decor_next
    push iy
    pop hl
    ld de,_decor
    or a
    sbc hl,de
    bit 0,l
    ld de,-1
    jr z,rv_second
    ld de,1
.rv_second
    call rv_side
.rv_decor_next
    push iy
    pop hl
    ld de,_decor
    or a
    sbc hl,de
    jr nz,rv_decor_dec
    ld iy,_decor+116
.rv_decor_dec
    dec iy
    ld de,-64
    add ix,de
    push ix
    pop hl
    ld de,8
    add hl,de
    bit 7,h
    jp z,rv_scene
    pop hl
    pop iy
    pop ix
    jp _dashes
.rv_side
    ld a,(iy+0)
    ld l,a
    ld h,0
    push hl
    push de
    ld hl,(_decoU)
    ld a,l
    srl a
    srl a
    ld c,a
    ld b,0
    add hl,bc
    bit 7,d
    jr z,rv_plus
    ex de,hl
    ld hl,(_decoX)
    or a
    sbc hl,de
    jr rv_at
.rv_plus
    ld de,(_decoX)
    add hl,de
.rv_at
    push hl
    ld a,(iy+0)
    cp 2
    jr z,rv_regular
    cp 3
    jr z,rv_regular
    ld a,(_decoU)
    srl a
    add a,3
    ld e,a
    ld d,0
    or a
    sbc hl,de
    jr c,rv_regular
    add hl,de
    add hl,de
    ld de,320
    or a
    sbc hl,de
    jr nc,rv_regular
    pop hl
    pop de
    pop bc
    ld a,c
    cp 4
    jr c,rv_normal
    sub 2
.rv_normal
    ld c,a
    push bc
    push hl
    ld hl,(_decoY)
    push hl
    push ix
    ld hl,0
    push hl
    call _modelAt
    pop hl
    pop hl
    pop hl
    pop hl
    pop hl
    ret
.rv_regular
    ld hl,(_decoY)
    push hl
    push ix
    ld hl,(_decoU)
    push hl
    call _landmark
    pop hl
    pop hl
    pop hl
    pop hl
    pop hl
    pop hl
    ret
#endasm
}
/* Preformatted HUD text. Send complete padded FIFO words directly,
   without walking and repacking the same strings for both views. */
void caption(int x,int y,int color,char *text) __naked {
#asm
    push ix
    ld ix,0
    add ix,sp
    ld l,(ix+4)
    ld h,(ix+5)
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
    ld a,(ix+6)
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
char info[]="P1    7/8     LAP 1/2     000 KM/H";
char clockText[]="TIME  000.0";
void digits(char *out,int n){
    int a;
    a='0';while(n>=100){a++;n-=100;}*out++=a;
    a='0';while(n>=10){a++;n-=10;}*out++=a;*out='0'+n;
}
void view(int p){
    int d,k,x,zone,color,time,next,part;
    base=p?320:0;d=dist[p];if(done[p])d=LAP+coast[p];k=section(d);
    if(k==464)k=0;
    zone=k>=333 && k<398?2:k<41 || k>435 || (k>215 && k<293)?0:1;
    cam=side[p]-(side[p]>>2);
    if(cam>76)cam=76;else if(cam< -76)cam=-76;
    next=k==463?0:k+1;part=d&15;
    bend=curves[k]-8;
    curve16=bend*16+((int)curves[next]-(int)curves[k])*part;
    if(curve16==128)curve16=127;
    horizon=184+grades[k]+((((int)grades[next]-(int)grades[k])*part+8)>>4);
    color=p?47:229;
    road(zone);scenery(d);finishGate(d,done[p]?0:frac[p]);
    vehicles(p);
    d=dist[p];
    box(base,0,320,32,INK);
    box(base,29,320,3,flash[p]?GOLD:color);
    info[1]='1'+p;info[6]='0'+place[p];info[18]=d>=LAP?'2':'1';
    digits(info+26,(speed[p]*27)>>4);
    caption(base+24,7,WHITE,info);
    box(base,420,320,60,INK);
    time=done[p]?done[p]:frame;
    time/=3;digits(clockText+6,time/10);clockText[10]='0'+time%10;
    caption(base+(p?64:16),432,ICE,clockText);
    caption(base+(p?208:160),432,GOLD,done[p]?"FINISHED":!mode?(p?"ARROW KEYS":"W A S D"):bend>3?"RIGHT >>>":bend<-3?"<<< LEFT":"RIVIERA GP");
    x=base+(p?64:16);
    box(x,458,240,5,41);
    if(d>=256)box(x,458,d==END?240:((d>>6)+(d>>11))&~3,5,color);
}
char diagnostic[]="P1 .... P2 .... RX 000 OS 000";
void inputStatus(void){
    int i;
    for(i=0;i<4;i++){
        diagnostic[3+i]=(pads[0]&(1<<i))?"WSAD"[i]:'.';
        diagnostic[11+i]=(pads[1]&(1<<i))?"UDLR"[i]:'.';
    }
    digits(diagnostic+19,badFrames);
    digits(diagnostic+26,(OS_ERRORS-startErrors)&255);
    box(192,118,256,24,INK);
    gpu_text(200,122,diagnostic,GOLD);
}
void draw(void){
    int i,k;
    view(0);view(1);
    box(316,0,8,480,INK);
    base=160;
    sprite(160,480,254);
    for(i=0;i<2;i++){
        k=section(dist[i]);if(k==464)k=0;
        sprite(112+mapX[k],427+mapY[k],255+i);
    }
    if(mode!=1){
        box(200,49,240,59,INK);box(200,49,240,3,GOLD);
        gpu_text(240,60,!mode?"R I V I E R A   G P":mode==2?"PAUSED  /  P RESUME":place[0]<place[1]?"P1  WINS  THE  DUEL":"P2  WINS  THE  DUEL",GOLD);
        gpu_text(232,83,mode==2?"R  RESTART   Q  EXIT":"SPACE  START   Q EXIT",WHITE);
    }
    if(showKeys)inputStatus();
    if(autoGas)gpu_text(296,34,"AUTO",GOLD);
    gpu_present();
}
int main(void){
    int k,dirty,i,err;
    if(game_data_open("RIVIERA.DAT","RIV3"))return 1;
    if(gpu_init()){fs_close_read();return 2;}
    err=upload();fs_close_read();
    if(err){gpu_shutdown();puts("Check RIVIERA.DAT: read or upload failed.\r\n");return 3;}
    uploadModels();initDecor();reset();mode=0;

    draw();
    startErrors=OS_ERRORS;cursorBit=RAW_HEAD;
    while(!quit){
        dirty=mode==1;
        for(i=0;i<8;i++){
            k=l80_syscall(33,0,0,0)&255;
            if(!k)break;
            key(k);dirty=1;
        }
        readPads();
        if(dirty && !quit){step();draw();}
    }
    gpu_shutdown();return 0;
}



