/* J.S. Bach, BWV 846 Prelude, bars 1-4, repeated for timbre A/B.
   Franz Kroll, Bach-Gesellschaft Ausgabe XIV, Breitkopf & Haertel, 1866.
   Original attacks in score order. Noise doubles the low-note attack. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/PSG.H"
extern int l80_syscall(int,int,int,int);
extern int h_out(unsigned int) __z88dk_fastcall;
static int period[20]={
    428,339,285,214,170,
    428,381,254,190,160,
    454,381,285,190,160,
    428,339,285,214,170
};
static int note[8]={0,1,2,3,4,2,3,4};
static int route[8]={0,1,2,4,5,6,7,2};
static int shape[8]={16,8,4,0,6,16,4,8};
static int level[8],mute[8],pos,paused,dirty=2;
static unsigned int ticks(void)
{
    static unsigned int value[2];
    l80_syscall(3,0,(int)value,0);
    return value[0];
}

static void attack(void)
{
    int i,j,ch,v;
    j=pos&7;
    ch=route[j];
    for(i=0;i<8;++i) {
        if(!j) level[i]=0;
        else if(i>=2 && level[i]>0) level[i]=(level[i]*3)/4;
    }
    level[ch]=ch==0 ? 6 : 9;
    psg_period(ch,period[((pos>>4)&3)*5+note[j]]);
    if(!j) { h_out(0x48e4); level[3]=2; }
    for(i=0;i<8;++i) {
        v=mute[i] ? 0 : level[i];
        if(i==3) h_out(0x48ff-v);
        else psg_shape(i,15-v,pos<64 ? 0 : shape[i]);
    }
}

static void meters(void)
{
    int i,x,v;
    if(dirty) {
        --dirty;
        gpu_clear(1);
        gpu_text(40,30,"J. S. BACH   /   PRELUDE IN C MAJOR     BWV 846",255);
        gpu_text(40,58,"BGA XIV    1866    /    MEASURES 01 - 04",151);
        gpu_fill_rect(40,94,560,2,47);
        gpu_text(40,432,"1-8 Mute    Space Pause    R Restart    Q Exit",255);
    }
    gpu_fill_rect(40,110,560,292,1);
    gpu_text(40,118,paused ? "PAUSED" : (pos<64 ? "A   /   SQUARE" : "B   /   PULSE + SAW"),252);
    for(i=0;i<8;++i) {
        x=48+i*68;
        v=(paused || mute[i]) ? 0 : level[i]*18;
        if(v) gpu_fill_rect(x,342-v,48,v,i==3 ? 244 : (i<4 ? 31 : 159));
        gpu_fill_rect(x,344,48,2,75);
        gpu_char(x+20,354,'1'+i,255);
        gpu_text(x+12,376,mute[i] ? "OFF" : (i==3 ? "LFS" :
                 (pos<64 ? "SQR" : (shape[i]==16 ? "SAW" : "PWM"))),151);
    }
    gpu_fill_rect(40,410,560,3,37);
    gpu_fill_rect(40,410,4+((pos*139/127)*4),3,252);
    gpu_present();
}

int main(void)
{
    unsigned int start;
    int key,noise;
    if(gpu_init()) return 1;
    psg_silence();
    start=ticks();
    for(;;) {
        if(!paused) attack();
        meters();
        noise=1;
        do {
            if(noise && ticks()-start>=3U) {
                h_out(0x48ff);
                noise=0;
            }
            key=l80_syscall(33,0,0,0)&255;
            if(key>='A' && key<='Z') key+=32;
            if(key=='q') { psg_silence(); gpu_shutdown(); return 0; }
            if(key==' ') {
                paused=!paused;
                psg_silence();
                pos=pos&120;
                start=ticks();
                break;
            }
            if(key=='r') {
                pos=0; paused=0;
                psg_silence(); start=ticks(); break;
            }
            if(key>='1' && key<='8') {
                mute[key-'1']=!mute[key-'1'];
                if(paused) meters();
            }
            if(!paused && ticks()-start>=15U) {
                start+=15U;
                pos=(pos+1)&127;
                break;
            }
        } while(1);
    }
}
