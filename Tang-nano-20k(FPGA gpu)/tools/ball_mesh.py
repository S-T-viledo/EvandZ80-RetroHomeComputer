"""Truncated icosahedron and a quarter turn of shared XZ coordinates."""
from itertools import combinations, product
from math import pi, sin, sqrt, dist, atan2
from pathlib import Path

def dot(a,b):
    return sum(x*y for x,y in zip(a,b))

def cross(a,b):
    x,y,z=a
    u,v,w=b
    return y*w-z*v,z*u-x*w,x*v-y*u

def mesh():
    phi=(1+sqrt(5))/2
    points=[]
    for a,b in product((-1,1),repeat=2):
        p=(0,a,b*phi)
        points.extend(p[i:]+p[:i] for i in range(3))
    edges=[(i,j) for i in range(12) for j in range(12)
           if abs(dist(points[i],points[j])-2)<1e-8]
    vertices=[tuple(2*a+b for a,b in zip(points[i],points[j])) for i,j in edges]
    faces=[[k for k,(i,j) in enumerate(edges) if i==v] for v in range(12)]
    for tri in combinations(range(12),3):
        if all(pair in edges for pair in combinations(tri,2)):
            faces.append([k for k,(i,j) in enumerate(edges) if i in tri and j in tri])
    assert len(vertices)==60 and [len(f) for f in faces]==[5]*12+[6]*20
    for face in faces:
        normal=tuple(sum(vertices[i][j] for i in face) for j in range(3))
        v=cross(normal,vertices[face[0]])
        u=cross(v,normal)
        face.sort(key=lambda i:atan2(dot(v,vertices[i]),dot(u,vertices[i])))
    sides={(a,b) for f in faces for a,b in zip(f,f[1:]+f[:1])}
    assert len(sides)==180 and all((b,a) in sides for a,b in sides)
    return [[round(x*174/sqrt(dot(p,p))) for x in p] for p in vertices],faces

if __name__=='__main__':
    verts,faces=mesh()
    colors=[0x42,0x65,0x83,0x26,0x49,0x22,0x62,0x46,0x61,0x29,0x45,0x82,
            0xff,0xfc,0x5f,0xf5,0x7e,0xf0,0x9f,0xfa,0x3b,0xf9,
            0xbb,0xf2,0xdf,0x9d,0xfe,0xf6,0x7b,0xfb,0xbf,0xde]
    arrays={'vy':[v[1] for v in verts]}
    # Quarter-turn symmetry keeps all 128 yaw steps in 7680 bytes.
    arrays['yaw']=[]
    for i in range(32):
        c,s=sin((i+32)*pi/64),sin(i*pi/64)
        for x,y,z in verts:
            arrays['yaw'].extend([round(x*c+z*s),round(z*c-x*s)])
    arrays['sines']=[round(128*sin(i*pi/64)) for i in range(128)]
    # Byte offsets for the Z80. Put one decal on the central triangle.
    stream=[]
    for face,c in zip(faces,colors):
        tri=[0,2,4,0,1,2,2,3,4]
        if len(face)==6:
            tri.extend([4,5,0])
        stream.extend([len(face),*[2*i for i in face],c,len(tri)//3,
                       *[4*face[i] for i in tri]])
    stream.append(0)
    # A faceted medallion with a highlight. UV axes meet at 60 degrees.
    tile=[]
    for v in range(16):
        for u in range(16):
            a,b=u-5,v-5
            r=max(abs(a),abs(b),abs(a+b))
            tile.append(0xff if (a,b) in [(-1,0),(-1,1)] else
                        0xfc if r<=1 else 0xf0 if r==2 else 0x25 if r==3 else 0)
    dest=Path(__file__).resolve().parents[1]/'impl/ball'
    dest.mkdir(exist_ok=True,parents=True)
    (dest/'MESH.C').write_text(''.join('int '+name+'[]={'+','.join(map(str,values))+'};\n'
                                      for name,values in arrays.items())+
                               'unsigned char tile[]={'+','.join(map(str,tile))+'};\n'
                               'unsigned char faces[]={'+','.join(map(str,stream))+'};\n')
