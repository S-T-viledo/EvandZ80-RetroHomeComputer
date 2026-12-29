#ifndef GPU_MESH_H
#define GPU_MESH_H
#define GPU_OP_MESH 43
#define MESH_WIDE 1
#define MESH_DEPTH 2
extern int mesh_zclear(void);
/* Vertex records are signed xyz plus padding. Faces are abc and RGB332. */
extern int mesh_upload(int faces,int first,int n,unsigned char *records);
extern int mesh_matrix(unsigned char *q6);
/* C80 supports eight arguments. Last word = flags + 256*tint. */
extern int mesh_draw(int base,int nv,int first,int nf,int x,int y,int z,int flags_tint);
#endif
