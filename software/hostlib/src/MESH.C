#include "/LIB80/INCLUDE/MESH.H"
extern int gpu_sys_command(int,int,char *);
static unsigned char buf[13];

static int submit(void)
{
    return gpu_sys_command(GPU_OP_MESH,2,(char *)buf);
}

int mesh_zclear(void)
{
    buf[0]=4;
    return submit();
}

int mesh_upload(int faces,int first,int n,unsigned char *records)
{
    int i,j,err;
    if(first<0 || first>255 || n<1 || n>256-first) return 112;
    buf[0]=faces ? 1 : 0;
    for(i=0;i<n;++i) {
        buf[1]=first+i;
        for(j=2;j<6;++j) buf[j]=*records++;
        err=submit();
        if(err) return err;
    }
    return 0;
}

int mesh_matrix(unsigned char *q6)
{
    int i;
    buf[0]=2;
    for(i=1;i<10;++i) buf[i]=*q6++;
    return submit();
}

int mesh_draw(int base,int nv,int first,int nf,int x,int y,int z,int wide,int tint)
{
    if(base<0 || base>255 || first<0 || first>255 || nv<1 || nf<1 ||
       nv>255 || nf>255 || nv>256-base || nf>256-first ||
       x < -3200 || x>3200 || y < -3200 || y>3200 || z < -3200 || z>3200) return 112;
    buf[0]=3; buf[1]=nv; buf[2]=first; buf[3]=nf;
    buf[4]=x; buf[5]=x>>8; buf[6]=y; buf[7]=y>>8;
    buf[8]=z; buf[9]=z>>8; buf[10]=wide; buf[11]=tint; buf[12]=base;
    return submit();
}
