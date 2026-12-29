/* Kernel remote mouse. Raw Y is positive up. No EXX: PS/2 owns HL'. */
#include "/LIB80/INCLUDE/MOUSE.H"
extern int l80_syscall(int,int,int,int);
int mouse_active,mouse_dx,mouse_dy,mouse_down,mouse_press;
static unsigned int stamp;
static unsigned int now(void)
{
    static unsigned int t[2];
    l80_syscall(3,0,(int)t,0);
    return t[0];
}

static int init_device(void) __naked
{
#asm
    ld a,47
    rst 8
    ld hl,0
    ret c
    inc hl
    ret
#endasm
}

static int packet(void) __naked
{
#asm
    ld a,48
    rst 8
    jr c,mouse_failed
    bit 6,b
    jr z,mouse_x_ok
    ld hl,0
.mouse_x_ok
    ld (_mouse_dx),hl
    bit 7,b
    jr z,mouse_y_ok
    ld de,0
.mouse_y_ok
    ld (_mouse_dy),de
    ld l,a
    ld h,0
    ret
.mouse_failed
    ld hl,-1
    ret
#endasm
}

int mouse_open(void)
{
    mouse_down=mouse_press=0;
    mouse_active=init_device();
    stamp=now();
    return mouse_active;
}

void mouse_close(void)
{
    if(mouse_active) l80_syscall(49,0,0,0);
    mouse_active=mouse_down=mouse_press=mouse_dx=mouse_dy=0;
}

int mouse_poll(void)
{
    int buttons;
    mouse_press=mouse_dx=mouse_dy=0;
    /* Two 100 Hz tick boundaries guarantee a full tick for keyboard service. */
    if(!mouse_active || (unsigned int)(now()-stamp)<2) return 0;
    buttons=packet();
    stamp=now();
    if(buttons<0) { mouse_close(); return 0; }
    mouse_press=buttons & ~mouse_down;
    mouse_down=buttons;
    return 1;
}
