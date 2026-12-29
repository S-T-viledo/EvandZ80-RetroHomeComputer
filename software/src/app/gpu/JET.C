#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MESH.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern unsigned char jetV[],jetF[],jetN[],turn[],depth[];
extern int wide,rate;
static int angle=10,zoom,depth_test=MESH_DEPTH;
char title[]="FLIGHT LAB   /   VECTOR 01";
char controls[]="A/D Spin   W/S Zoom   Z Depth   P Aspect   Space Pause   N Step   Q Exit";

int load_model(void)
{
    if(mesh_upload(0,0,jetN[0],jetV)) return 1;
    return mesh_upload(1,0,jetN[1],jetF);
}

void advance_model(void)
{
    angle=(angle+rate)&127;
}

int draw_model(int key)
{
    if(key=='w' && zoom>=10) zoom-=10;
    if(key=='s' && zoom<120) zoom+=10;
    if(key=='z') depth_test^=MESH_DEPTH;
    if(depth_test && mesh_zclear()) return 1;
    gpu_text(16,48,depth_test ? "Z ON " : "Z OFF",159);
    if(mesh_matrix(turn+angle*9)) return 1;
    return mesh_draw(0,jetN[0],0,jetN[1],0,0,depth[angle]+zoom,wide|depth_test,0);
}
