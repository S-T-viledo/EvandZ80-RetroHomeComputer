#include "/LIB80/INCLUDE/GPU.H"
#include "/LIB80/INCLUDE/MESH.H"
#include "/LIB80/INCLUDE/STDIO.H"
extern unsigned char spaceV[],spaceF[],spaceN[],sphereN[],body[],orbit[],distance[],saturn[],stars[];
extern int sine[];
extern int wide,rate;
/* Keep the nearest planet inside the region cleared on both pages. */
#define CAMERA_Z 398
char title[]="SOLAR SYSTEM   /   EIGHT PLANETS";
char controls[]="A/D Direction    P Aspect    Space Pause    N Step    Q Exit";
static int pos[9]={0,7,49,105,76,17,60,115,87};
static int speed[9]={0,8,7,6,5,4,3,2,1};
static int tint[9]={0,182,249,31,228,245,254,159,47};
static int shade[9]={0,109,204,11,160,172,181,86,39};
static int px[9],py[9],pz[9],order[9];

int load_model(void)
{
    if(mesh_upload(0,0,spaceN[0],spaceV)) return 1;
    return mesh_upload(1,0,spaceN[1],spaceF);
}

void advance_model(void)
{
    int i;
    for(i=1;i<=8;++i) pos[i]=(pos[i]+rate*speed[i])&127;
}

static int rings(unsigned char *mat,int x,int y,int z,int color)
{
    if(mesh_matrix(mat)) return 1;
    return mesh_draw(60,48,80,48,x,y,z,wide,color);
}

int draw_model(int key)
{
    int i,j,k,r,u,w;
    if(mesh_matrix(stars) || mesh_draw(140,114,160,38,0,0,104,0,0)) return 1;
    pz[0]=CAMERA_Z;
    order[0]=0;
    for(i=1;i<=8;++i) {
        if(rings(orbit+(i-1)*9,0,0,CAMERA_Z,0x25)) return 1;
        r=distance[i-1];
        u=pos[i];
        px[i]=r*sine[(u+32)&127]/64;
        w=r*sine[u]/64;
        py[i]=-w*48/64;
        pz[i]=CAMERA_Z+w*43/64;
        j=i;
        while(j>0 && pz[order[j-1]]<pz[i]) {
            order[j]=order[j-1];
            --j;
        }
        order[j]=i;
    }
    for(j=0;j<=8;++j) {
        k=order[j];
        if(k==6 && (mesh_matrix(saturn) ||
            mesh_draw(108,32,128,16,px[k],py[k],pz[k],wide,0))) return 1;
        if(mesh_matrix(body+k*9)) return 1;
        if(mesh_draw(0,sphereN[0],0,k ? 50 : sphereN[1],px[k],py[k],pz[k],wide,tint[k])) return 1;
        if(k && mesh_draw(30,30,50,30,px[k],py[k],pz[k],wide,shade[k])) return 1;
        if(k==6 && (mesh_matrix(saturn) ||
            mesh_draw(108,32,144,16,px[k],py[k],pz[k],wide,0))) return 1;
    }
    return 0;
}
