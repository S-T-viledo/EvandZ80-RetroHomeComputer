#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MESH.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern int l80_syscall(int,int,int,int);
extern int load_model(void);
extern void advance_model(void);
extern int draw_model(int);
extern char title[],controls[];
int wide,rate=1;
static int paused,dirty=2;

static int frame(int key)
{
    if(dirty) {
        --dirty;
        gpu_clear(1);
        gpu_fill_rect(16,36,608,1,47);
        gpu_fill_rect(16,428,608,1,47);
        gpu_text(16,10,title,255);
        gpu_text(440,10,wide ? "PERSPECTIVE   X75%" : "PERSPECTIVE  X100%",159);
        gpu_text(16,442,controls,255);
        if(paused) gpu_text(328,10,"PAUSED",252);
    } else gpu_fill_rect(0,38,640,390,1);
    if(draw_model(key)) return 1;
    return gpu_present();
}

int main(void)
{
    int key=0,err;
    if(gpu_init()) return 1;
    err=load_model();
    while(!err) {
        err=frame(key);
        if(err) break;
        if(paused) key=getchar();
        else key=l80_syscall(33,0,0,0)&255;
        if(key>='A' && key<='Z') key+=32;
        if(key=='q') break;
        if(key=='p') { wide=!wide; dirty=2; }
        if(key==' ') { paused=!paused; dirty=2; }
        if(key=='a') rate=-1;
        if(key=='d') rate=1;
        if(key=='n' && !paused) { paused=1; dirty=2; }
        if(!paused || key=='n') advance_model();
    }
    gpu_shutdown();
    if(err) puts("Check mesh FPGA version.");
    return err;
}
