/* Shared vertices, orthographic projection, one decal per visible face. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int l80_syscall(int,int,int,int);
extern int yaw[],vy[],sines[];
extern unsigned char tile[],faces[];
int xy[120],z[60],ct[361],st[361],width[361];
int angle,tilt=9,rate=2,paused,aspect,dirty=2,op=GPU_OP_TEXTRI;
int packet[7],*yaw_row,*depth_ptr;

/* Rotate the cached quarter turn by the remaining quadrant. Table
   addresses are biased to accept signed coordinates from -180 to 180. */
static void project(void)
{
    yaw_row=yaw+(angle&31)*120;
    depth_ptr=z;
#asm
    push ix
    push iy
    ld ix,(_yaw_row)
    ld iy,_xy
    ld bc,_vy
.ball_project
    push bc
    ld l,(ix+0)
    ld h,(ix+1)
    ld e,(ix+2)
    ld d,(ix+3)
    ld a,(_angle)
    bit 5,a
    jr z,ball_quadrant
    ex de,hl
    call ball_neg_de
.ball_quadrant
    ld a,(_angle)
    bit 6,a
    jr z,ball_x
    call ball_neg_de
    ex de,hl
    call ball_neg_de
    ex de,hl
.ball_x
    ld bc,_width+360
    call ball_lookup
    ld (iy+0),l
    ld (iy+1),h
    pop bc
    ld a,(bc)
    ld l,a
    inc bc
    ld a,(bc)
    ld h,a
    inc bc
    push bc
    push hl
    push de
    ld bc,_ct+360
    call ball_lookup
    ld bc,232
    add hl,bc
    ex de,hl
    ld bc,_st+360
    call ball_lookup
    ex de,hl
    or a
    sbc hl,de
    ld (iy+2),l
    ld (iy+3),h
    pop hl
    ld bc,_ct+360
    call ball_lookup
    ex de,hl
    pop hl
    ld bc,_st+360
    call ball_lookup
    add hl,de
    ex de,hl
    ld hl,(_depth_ptr)
    ld (hl),e
    inc hl
    ld (hl),d
    inc hl
    ld (_depth_ptr),hl
    ld bc,4
    add ix,bc
    add iy,bc
    ld bc,_z+120
    or a
    sbc hl,bc
    pop bc
    jp nz,ball_project
    pop iy
    pop ix
    jr ball_project_done
.ball_lookup
    add hl,hl
    add hl,bc
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    ret
.ball_neg_de
    xor a
    sub e
    ld e,a
    ld a,0
    sbc a,d
    ld d,a
    ret
.ball_project_done
#endasm
}

/* Stream static vertex indices. Preserve the PS/2 ISR alternate registers.
   The first triangle of each face selects the decal, the ears are solid. */
static int emit(void)
{
#asm
    ld hl,_faces
.ball_face
    ld a,(hl)
    or a
    jr z,ball_done
    inc hl
    ld b,a
    ld de,64
.ball_depth
    ld a,(hl)
    inc hl
    push hl
    ld l,a
    ld h,0
    push bc
    ld bc,_z
    add hl,bc
    ld c,(hl)
    inc hl
    ld b,(hl)
    ld h,b
    ld l,c
    add hl,de
    ex de,hl
    pop bc
    pop hl
    djnz ball_depth
    ld a,(hl)
    ld (_packet+12),a
    inc hl
    ld b,(hl)
    inc hl
    bit 7,d
    jr z,ball_visible
.ball_skip
    inc hl
    inc hl
    inc hl
    djnz ball_skip
    jr ball_face
.ball_done
    ld hl,0
    ret
.ball_visible
    ld a,(_op)
.ball_tri
    push bc
    push af
    ld de,_packet
    ld a,3
.ball_vertex
    ld c,(hl)
    inc hl
    push hl
    ld b,0
    ld hl,_xy
    add hl,bc
    ldi
    ldi
    ldi
    ldi
    pop hl
    dec a
    jr nz,ball_vertex
    pop af
    push hl
    ld b,a
    ld c,2
.ball_retry
    push bc
    ld hl,_packet
    ld a,42
    rst 8
    pop bc
    jr nc,ball_sent
    cp $55
    jr nz,ball_error
    push bc
    ld b,100
    ld a,44
    rst 8
    pop bc
    jr nc,ball_retry
.ball_error
    pop hl
    pop bc
    ld hl,1
    ret
.ball_sent
    pop hl
    pop bc
    ld a,39
    djnz ball_tri
    jp ball_face
#endasm
}

/* Cache the two tilt products and display scaling until a control changes. */
static void scales(void)
{
    int i,c,t,w,a,b,d;
    c=sines[(tilt+32)&127]; t=sines[tilt];
    w=aspect==0 ? 128 : (aspect==1 ? 115 : 96);
    a=b=d=64;
    for(i=0;i<=180;++i) {
        ct[180+i]=a>>7; ct[180-i]=-(a>>7);
        st[180+i]=b>>7; st[180-i]=-(b>>7);
        width[180+i]=320+(d>>7); width[180-i]=320-(d>>7);
        a+=c; b+=t; d+=w;
    }
    dirty=2;
}

static int draw(void)
{
    project();
    if(dirty) {
        --dirty;
        gpu_clear(1);
        gpu_fill_rect(216,418,208,12,0);
        gpu_text(16,12,op==GPU_OP_TRI ? "TRI 27h  /  SOLID" : "TRI 28h  /  TEXTURE 16x16",151);
        gpu_text(460,12,aspect==0 ? "4:3   X100%" : (aspect==1 ? "X90%" : "16:9   X75%"),255);
        gpu_text(16,450,"A/D Spin  W/S Tilt  P Aspect  T Texture  Space Pause  N Step  Q Exit",255);
        if(paused) gpu_text(540,422,"PAUSED",252);
    } else gpu_fill_rect(140,52,360,360,1);
    if(emit()) return 1;
    return gpu_present();
}

int main(void)
{
    int key,err;
    if(gpu_init()) return 1;
    scales();
    err=gpu_texture16(tile);
    while(!err) {
        err=draw();
        if(err) break;
        if(paused) key=getchar();
        else key=l80_syscall(33,0,0,0)&255;
        if(key>='A' && key<='Z') key+=32;
        if(key=='q') break;
        if(key==' ') { paused=!paused; dirty=2; }
        if(key=='p') { if(++aspect==3) aspect=0; scales(); }
        if(key=='t') { op=op==GPU_OP_TRI ? GPU_OP_TEXTRI : GPU_OP_TRI; dirty=2; }
        if(key=='a' || key==20) rate=-2;
        if(key=='d' || key==19) rate=2;
        if(key=='w' || key==17) { tilt=(tilt+3)&127; scales(); }
        if(key=='s' || key==18) { tilt=(tilt+125)&127; scales(); }
        if(key=='n') { if(!paused) dirty=2; paused=1; angle=(angle+1)&127; }
        if(!paused) angle=(angle+rate)&127;
    }
    gpu_shutdown();
    if(err) puts("Triangle command failed. Check FPGA version.");
    return err;
}
