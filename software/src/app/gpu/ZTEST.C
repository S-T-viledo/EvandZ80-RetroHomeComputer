/* Two intersecting surfaces. Order is intentionally reversible. */
#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MESH.H"
extern int l80_syscall(int,int,int,int);
static unsigned char points[]={
    -96,-57,-48,0, 96,-57,48,0, 96,57,48,0, -96,57,-48,0,
    -96,-57,48,0, 96,-57,-48,0, 96,57,-48,0, -96,57,48,0
};
static unsigned char faces[]={0,1,2,31,0,2,3,27,4,5,6,244,4,6,7,236};
static unsigned char matrix[]={64,0,0,0,64,0,0,0,64};
static int test=MESH_DEPTH,reverse,wide,paused,delta,step=2;

static int draw(void)
{
    int i,k;
    if(gpu_clear(1)) return 1;
    if(test && mesh_zclear()) return 1;
    gpu_text(32,24,test ? "DEPTH  /  ON" : "DEPTH  /  OFF",255);
    gpu_text(364,24,reverse ? "ORDER  /  AMBER - CYAN" : "ORDER  /  CYAN - AMBER",159);
    gpu_text(32,434,"Z Depth    B Order    P Aspect    Space Pause    Q Exit",255);
    for(i=0;i<2;++i) {
        k=i^reverse;
        if(mesh_draw(k*4,4,k*2,2,0,k ? 12 : -12,190+(k ? delta : -delta),wide|test,0)) return 1;
    }
    return gpu_present();
}
int main(void)
{
    int key,err;
    if(gpu_init()) return 1;
    err=mesh_upload(0,0,8,points) || mesh_upload(1,0,4,faces) || mesh_matrix(matrix);
    while(!err) {
        err=draw();
        if(err) break;
        if(paused) key=getchar();
        else key=l80_syscall(33,0,0,0)&255;
        if(key>='A' && key<='Z') key+=32;
        if(key=='q') break;
        if(key=='z') test^=MESH_DEPTH;
        if(key=='b') reverse=!reverse;
        if(key=='p') wide=!wide;
        if(key==' ') paused=!paused;
        if(!paused) {
            delta+=step;
            if(delta>=42 || delta<=-42) step=-step;
        }
    }
    gpu_shutdown();
    return err;
}
