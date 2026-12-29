"""Generate indexed models and Q2.6 matrices. No projected coordinates."""
from math import sin,cos,tau
from pathlib import Path
from random import Random

out=Path(__file__).resolve().parents[1]/'impl/sky'
out.mkdir(exist_ok=True,parents=True)
arrays=[]
def emit(name,values,typ='unsigned char'):
    rows=[','.join(str(x if typ=='int' else x&255) for x in values[i:i+24])
          for i in range(0,len(values),24)]
    arrays.append(f'{typ} {name}[]={{\n'+',\n'.join(rows)+'};\n')

verts=[]
faces=[]
def vertex(x,y,z):
    verts.append(tuple(map(round,(x,y,z))))
    return len(verts)-1

def tri(a,b,c,color,center=None):
    if center is not None:
        p=verts[a]
        x,y,z=[u-v for u,v in zip(verts[b],p)]
        i,j,k=[u-v for u,v in zip(verts[c],p)]
        normal=(y*k-z*j,z*i-x*k,x*j-y*i)
        if sum(n*(v-w) for n,v,w in zip(normal,center,p))<0:
            b,c=c,b
    faces.append((a,b,c,color))

def quad(a,b,c,d,col,other=None,center=None):
    tri(a,b,c,col,center)
    tri(a,c,d,other if other is not None else col,center)

def finish(name):
    assert len(verts)<=255 and len(faces)<=255
    assert all(-128<=v<=127 for p in verts for v in p)
    print(name,len(verts),len(faces))
    emit(name+'V',[n for v in verts for n in (*v,0)])
    emit(name+'F',[n for f in faces for n in f])
    emit(name+'N',[len(verts),len(faces)])
    verts.clear()
    faces.clear()

# Swept-wing research aircraft. Local X points to the nose, Y down.
for sign in (-1,1):
    for root,tip,span in [((-57,46),(-68,-42),100),((-94,-57),(-102,-88),48)]:
        def wing(x,z):
            return vertex(x,0,sign*z)
        a,b=wing(root[0],5),wing(root[1],5)
        c,d=wing(tip[1]+6,span-10),wing(tip[0]+2,span-10)
        e,f=wing(tip[1],span),wing(tip[0],span)
        mid=wing(root[0]+18,25)
        for h,j,col in [(a,b,0x97),(b,c,0xff),(c,d,0xdb),(d,a,0x6f)]:
            tri(h,j,mid,col,(0,12,0))
        quad(c,e,f,d,0xec,0xe4,(0,12,0))
        if span==100:
            quad(vertex(-21,-3,48*sign),vertex(-8,-3,48*sign),
                 vertex(-22,-3,62*sign),vertex(-31,-3,62*sign),0x0f,None,(0,10,0))

def hull(sections,colors):
    prev=None
    for i,(x,y,h,w) in enumerate(sections):
        ring=[vertex(x,y-h*cos(j*tau/8),w*sin(j*tau/8)) for j in range(8)]
        if prev:
            for j in range(8):
                k=(j+1)%8
                color=colors[j] if isinstance(colors[j],int) else colors[j][i-1]
                quad(prev[j],ring[j],ring[k],prev[k],color,None,(x-1,y,0))
        prev=ring

hull([(-100,0,7,9),(-72,0,10,12),(-22,0,14,17),(49,0,12,13),(76,0,8,9),(111,0,0,0)],
     [[0x6e,0xff,0xff,0xff,0xb7],[0x25,0x93,0x0f,0xec,0x6e],
      0x6e,0x26,0x26,0x6e,[0x25,0x93,0x0f,0xec,0x6e],[0x6e,0xff,0xff,0xff,0xb7]])
hull([(-3,-11,0,0),(29,-14,10,10),(60,-10,0,0)],
     [0x5f,0x0f,0x07,0x25,0x25,0x07,0x0b,0x9f])
for sign in (-1,1):
    fin=[vertex(x,y,sign*z) for x,y,z in [(-90,-7,6),(-48,-9,6),(-82,-40,16),(-97,-40,16)]]
    quad(*fin,0x2f,0x07)
    quad(*reversed(fin),0x2f,0x07)
    top=[vertex(x,-46,sign*18) for x in (-87,-98)]
    quad(fin[2],*top,fin[3],0xfc)
    quad(fin[3],*reversed(top),fin[2],0xfc)
jet=verts.copy()
finish('jet')
aircraft=arrays
arrays=[]

# One sphere for all bodies, with warm facets for the sun.
for i in range(6):
    lat=(i/5-.5)*tau/2
    for j in range(10):
        vertex(64*cos(lat)*cos(tau*j/10),64*sin(lat),64*cos(lat)*sin(tau*j/10))
for i in range(5):
    for j in range(10):
        a=i*10+j
        b=i*10+(j+1)%10
        if i: tri(a,b,a+10,[0xfc,0xfc,0xf8,0xf4,0xec][i],(0,0,0))
        if i<4: tri(a+10,b,b+10,0xfc if i<2 else 0xf0,(0,0,0))
emit('sphereN',[len(verts),len(faces)])
# A thin 3D annulus for orbit guides and Saturn.
for i in range(24):
    for r in (117,119):
        vertex(r*cos(tau*i/24),0,r*sin(tau*i/24))
for i in range(24):
    a=60+i*2
    b=60+((i+1)%24)*2
    quad(a,b,b+1,a+1,0x25,None,(0,5,0))
# Saturn's near and far semicircles can be drawn around the sphere.
for i in range(16):
    for r in (84,124):
        vertex(r*cos(tau*i/16),0,r*sin(tau*i/16))
for i in range(16):
    a=108+i*2
    b=108+((i+1)%16)*2
    quad(a,b,b+1,a+1,0xf6,0xb6,(0,5,0))
rng=Random(218)
for i in range(38):
    x,y=rng.randrange(-122,122),rng.randrange(-76,68)
    a=vertex(x,y,0)
    b=vertex(x+1,y,0)
    c=vertex(x,y+1,0)
    tri(a,b,c,rng.choice([0x49,0x92,0x97,0xdb]))
finish('space')

def matrix(a,b,s):
    return [round(s*v) for v in (cos(a),0,sin(a),sin(a)*sin(b),cos(b),
                                  -cos(a)*sin(b),-sin(a)*cos(b),sin(b),cos(a)*cos(b))]
turn=[matrix(tau*i/128,.58+.16*sin(tau*i/64),64) for i in range(128)]
depth=[183+round(17*sin(tau*i/128)) for i in range(128)]
for i,m in enumerate(turn):
    for p in jet:
        x,y,z=[sum(a*b for a,b in zip(m[k:k+3],p))//64 for k in (0,3,6)]
        depth[i]=max(depth[i],max(abs(x)*256//305,abs(y)*256//182,16)+1-z)
for _ in range(12):
    depth=[max(d,depth[i-1]-2,depth[(i+1)%128]-2) for i,d in enumerate(depth)]
assert max(depth)<256
solar=arrays
arrays=aircraft
emit('turn',[v for row in turn for v in row])
emit('depth',depth)
(out/'AIRFRAME.C').write_text(''.join(arrays))
arrays=solar
emit('sine',[round(64*sin(i*tau/128)) for i in range(128)],'int')
radii=[59,77,94,112,143,175,199,221]
sizes=[42,5,8,9,6,16,13,9,8]
emit('body',[v for r in sizes for v in matrix(0,0,r)])
emit('orbit',[v for r in radii for v in matrix(0,.84,r*64/118)])
emit('distance',radii)
emit('saturn',matrix(0,.52,13))
emit('stars',matrix(0,0,64))
(out/'ORBITS.C').write_text(''.join(arrays))
