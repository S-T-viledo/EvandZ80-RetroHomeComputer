"""RGB332 atlas and distance tables for the Riviera Z80 port."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import math,struct,random,json,subprocess
root=Path(__file__).resolve().parent
rng=random.Random(128)
atlas=bytearray()
sprites=[]
def put(im):
    pos=len(atlas)
    atlas.extend(im.tobytes())
    atlas.extend(bytes(-len(atlas)%4))
    sprites.append((im.width,im.height,pos&65535,(pos>>16)|((im.width>>8)<<4)))
def canvas(w,h):
    global im,d,B,P,L,E
    im=Image.new('L',(w,h))
    d=ImageDraw.Draw(im)
    B=lambda *p:d.rectangle(p[:4],p[4])
    P=lambda c,*p:d.polygon(p,c)
    L=lambda c,*p:d.line(p,c)
    E=lambda *p:d.ellipse(p[:4],p[4])

# Wide pitched asphalt texture, read in horizontal perspective bands.
canvas(512,272)
for y in range(272):
    u=y+18
    w=int(u*.78)
    for r,col in [(256,84 if y//11%2 else 80),(int(u*1.05),116),
                  (w+max(2,u//14),255 if (2048//u)%6<3 else 229),
                  (w,42),(w-2,182),(w-3,73)]:
        B(256-r,y,256+r,y,col)
    for side in (-1,1):
        x=256+side*int(u*.51)
        L(41,x-u//21,y,x+u//21,y)
        x=256+side*int(u*.94)
        B(x-u//35,y,x+u//35,y,146)
        B(x,y,x+1,y,219)
asphalt=im.copy()
put(im)
for zone in range(3):
    canvas(448,224)
    for y,c in [(0,47),(32,51),(69,87),(102,123),(138,159),(184,151)]:
        B(0,y,448,224,c)
    for i in range(13):
        x,y=rng.randrange(448),rng.randrange(15,117)
        for j in range(5):
            r=rng.randrange(4,15)
            E(x+j*8-r,y-r,x+j*8+r,y+4,223)
    for layer in range(2):
        for x in range(-10,490,36):
            y=rng.randrange(45,132)+layer*41+(27 if zone!=1 else 0)
            P([118,77][layer],x-80,210,x,y,x+100,210)
            P([82,45][layer],x-14,175,x,y,x+100,210,x+18,183)
            if y<115:P(223,x-11,y+23,x,y,x+14,y+23,x+3,y+16,x,y+21)
    if zone==0:
        for x in range(0,448,17):
            y=rng.randrange(91,184)
            B(x,y,x+18,210,182);B(x+12,y,x+17,210,109)
            for j in range(y+4,211,7):B(x+2,j,x+10,j+3,78)
    B(0,193,447,224,51 if zone==2 else 80)
    if zone==2:
        for x in range(0,448,62):
            P(255,x,202,x+9,183,x+9,202);L(219,x,204,x+17,204)
    put(im)

# Hand shaded coupe in rear three-quarter perspective.
def coupe(i,turn):
    canvas(104,84)
    dark,mid,hi,glint=[(128,196,229,238),(3,11,47,111),(168,240,248,253),
        (12,20,25,126),(98,135,171,207),(145,218,254,255),(164,232,236,245),(5,37,73,146)][i]
    a=turn*10
    E(0,68,103,83,37)
    for x in (6,82):
        B(x,53,x+15,80,4)
        for j in range(3):L(37,x+2+j*5,75,x+2+j*5,79)
    P(dark,5,69,3,48,15+a,22,89+a,22,100,48,98,69)
    P(mid,4,49,12+a,22,20+a,17,84+a,17,92+a,22,100,49,95,70,9,70)
    P(hi,4,45,13+a,23,91+a,23,100,45,95,52,9,52)
    P(hi,12,37,19+a,6,24+a,3,80+a,3,85+a,7,92,37)
    for x in (43,55):
        B(x+a,4,x+6+a,14,255)
        P(255,x+a//2,35,x+6+a//2,35,x+6,49,x,49)
    P(5,16,36,22+a,13,82+a,13,88,36)
    P(42,19,33,24+a,15,80+a,15,85,33)
    P(78,19,33,24+a,15,62+a,15,39,33)
    P(111,26+a,16,48+a,16,21,29)
    for x in (8+a,87+a):
        B(x,19,x+8,23,dark);B(x,19,x+8,20,glint)
    B(6,52,97,66,dark);B(8,53,95,63,4)
    B(8,68,95,75,5);B(5,74,98,76,37)
    for x in (12,72):
        for j in range(3):
            k=x+7*j
            B(k,54,k+4,61,224);B(k,55,k+4,57,237)
        for k in (x+2,x+12):
            E(k,67,k+8,74,182);E(k+1,69,k+7,73,4)
        B(x+6,42,x+9,51,5)
    B(36,63,67,72,218)
    d.text((39,63),'GP 0'+str(i+1),fill=5,font=ImageFont.load_default(size=9))
    B(5,39,98,44,4);B(6,39,97,40,glint)
    for x in (4,96):B(x,37,x+3,46,5)
    L(glint,9,49,94,49)
    return im
# Far cars advance in 2-pixel steps. Only retain the actual rear
# decal for the polygonal cars to keep the atlas within a single MiB.
sizes=list(range(8,40,2))
tails=list(range(38,105,6))
for i in range(8):
    car=coupe(i,0)
    for w in sizes:put(car.resize((w,round(w*.81)),0))
for i in range(8):
    rear=coupe(i,0).crop((0,37,104,84))
    for w in tails:put(rear.resize((w,round(w*47/104)),0))
canvas(80,120)
for x in range(4,80,13):
    y=rng.randrange(72,82)
    B(x,y,x+9,115,5);B(x,y,x+9,y+16,rng.choice([230,252,11,255,27]))
    B(x+1,y-10,x+8,y-1,245);B(x,y-11,x+8,y-9,72)
    L(245,x,y+7,x-5,y-6);L(245,x+9,y+6,x+12,y-4)
B(0,98,79,119,182);B(0,98,79,100,255);B(0,104,79,117,11)
d.text((6,103),'RIVIERA GP',font=ImageFont.load_default(size=12),fill=255)
crowd=im.crop((0,64,80,120))
for w in range(8,105,4):put(crowd.resize((w,round(w*.7)),0))
print('Atlas before bridge:',len(atlas))
js="""const {sample,lengthM}=require('./host/race.js')
console.log(JSON.stringify(Array.from({length:464},(_,i)=>{
  const s=sample(i*lengthM/464)
  return [s.h,s.f.y,s.p.x,s.p.z]
})))"""
route=json.loads(subprocess.check_output(['node','-e',js],cwd=root))
# The bridge starts at a bank boundary so the scan bands can share the same addressing.
assert len(atlas)<=13*65536
atlas.extend(bytes(13*65536-len(atlas)))
d=ImageDraw.Draw(asphalt)
for y in range(272):
    u=y+18
    for sign in (-1,1):
        x=256+sign*int(u*.91)
        d.line((x,y,x+sign*256,y),[55,51,51,51,51,51,87][(y//3)%7])
        d.line((x,y,x+sign*(u//14),y),110)
        d.line((x,y,x+sign*2,y),255)
        if y%13==1:
            d.line((x+sign*rng.randrange(27,45),y,x+sign*66,y),159)
put(asphalt)
canvas(104,60)
points=[(4+round((r[2]+65)*.20),3+round((r[3]+270)*.11)) for r in route]
for w,c in [(6,5),(4,182),(2,41)]:d.line(points+[points[0]],c,width=w)
put(im)
for c in (229,47):
    canvas(8,8);E(0,0,7,7,255);E(1,1,6,6,c);put(im)
# Only the lettering is a decal. The frame and flags are projected faces.
assert len(sprites)==257
canvas(384,80)
font=ImageFont.load_default(size=60)
d.text((0,0),'RIVIERA GP',font=font,fill=255)
letters=im.crop(im.getbbox())
for h in range(4,27):
    put(letters.resize((h*7,h),Image.Resampling.NEAREST))

def encode(a):
    out=bytearray()
    i=0
    while i<len(a):
        n=1
        while n<127 and i+n<len(a) and a[i+n]==a[i]:n+=1
        if n>=3:
            out.extend((n+128,a[i]))
        else:
            while n<127 and i+n<len(a):
                if i+n+2<len(a) and a[i+n]==a[i+n+1]==a[i+n+2]:break
                n+=1
            out.append(n)
            out.extend(a[i:i+n])
        i+=n
    return out

atlas.extend(bytes(-len(atlas)%2048))
assert len(atlas)<=1048576
with (root.parents[2]/'bin/RIVIERA.DAT').open('wb') as f:
    f.write(b'RIV3')
    for i in range(0,len(atlas),2048):
        encoded=encode(atlas[i:i+2048])
        assert len(encoded)<=2176
        f.write(struct.pack('<H',len(encoded)))
        f.write(encoded)
    print(len(atlas),f.tell())

with (root/'ATLAS.C').open('w') as f:
    def array(name,a,typ='unsigned char'):
        print(typ+' '+name+'[]={',file=f)
        print(',\n'.join(','.join(map(str,a[k:k+24])) for k in range(0,len(a),24)),file=f)
        print('};',file=f)
    print('/* Generated by assets.py. Distances in quarters of a metre. */',file=f)
    print('int pages='+str(len(atlas)//2048)+';',file=f)

    array('shapes',[x for item in sprites for x in item],'unsigned int')
    # Fixed 1856 m loop, one route sample every four metres.
    def smooth(i,k):
        return sum(route[(i+j)%464][k] for j in range(-3,5))/8
    array('curves',[max(0,min(16,8+round(smooth(i+4,0)*320))) for i in range(464)])
    array('grades',[max(0,min(32,16+round(smooth(i+3,1)*95))) for i in range(464)])
    array('proj',[min(252,round(8192/(40+i))) for i in range(-8,512)])
    array('sizes',[min(range(len(ws)),key=lambda j:abs(ws[j]-u*.44))
                   for u in range(256) for ws in [sizes if u<86 else tails]])
    array('trees',[max(0,min(24,round((u*.72-8)/4))) for u in range(256)])
    array('deflect',[round(10*(1-min(1,u/208))**2*16) for u in range(256)])
    array('mapX',[round((r[2]+65)*.20) for r in route])
    array('mapY',[round((r[3]+270)*.11) for r in route])

    # Static FPGA mesh cache. Object units are 1/128 of the projected
    # road depth. Face indices are absolute and shared by both cameras.
    verts, faces, models = [], [], []
    def model(draw):
        start, first = len(verts), len(faces)
        def poly(c,*pts):
            ids=[]
            for p in pts:
                p=p if len(p)==3 else (*p,0)
                if p not in verts[start:]:verts.append(p)
                ids.append(verts.index(p,start))
            for j in range(2,len(ids)):
                faces.append((ids[0],ids[j-1],ids[j],c))
        def rect(c,x,y,w,h):
            poly(c,(x,y),(x+w,y),(x+w,y+h),(x,y+h))
        draw(poly,rect)
        models.extend((len(verts)-start,first,len(faces)-first,start))
    def pine(p,b):
        b(104,-4,-35,8,35)
        for j in range(3):
            w=44-j*8
            y=-32-j*16
            p(8,(0,y-64),(w,y),(-w,y))
            p(48+j*4,(0,y-64),(-w//4,y),(-w,y))
    def block(p,b):
        b(218,-44,-124,88,124)
        b(146,20,-124,24,124)
        for i in range(9):
            b(78,-40,-118+13*i,56,7)
            b(42,24,-118+13*i,16,7)
        for x in (-26,-10,6):b(218,x,-120,3,118)
    def oak(p,b):
        b(104,-4,-36,8,36)
        p(48,(-12,-126),(12,-126),(44,-94),(-44,-94))
        b(12,-44,-94,88,46)
        p(12,(-44,-48),(44,-48),(22,-32),(-22,-32))
        p(88,(-12,-126),(12,-126),(0,-94),(-44,-94))
        p(48,(-44,-94),(0,-94),(-11,-48),(-44,-48))
    def bridge(p,b):
        for x in (-43,-31,30,42):
            p(254,(0,-120),(2,-120),(x+2,0),(x,0))
        b(164,-16,-128,32,128)
        b(229,-16,-128,16,128)
        b(255,-16,-96,32,8)
    def shell(p,b):
        p(1,(-28,-18,67),(28,-18,67),(28,-3,0),(-28,-3,0))
        p(1,(-20,-33,43),(20,-33,43),(27,-21,0),(-27,-21,0))
    def glazing(p,b):
        for x in (-9,3):
            p(255,(x,-33,43),(x+6,-33,43),(x+6,-33,24),(x,-33,24))
        p(5,(-20,-33,24),(20,-33,24),(24,-21,2),(-24,-21,2))
        p(42,(-18,-32,23),(18,-32,23),(22,-22,3),(-22,-22,3))
        p(78,(-18,-32,23),(8,-32,23),(-4,-22,3),(-22,-22,3))
        p(111,(-16,-32,23),(-5,-32,23),(-20,-23,4))
    for fun in (pine,block,oak,bridge,shell,glazing):model(fun)
    # Gantry is anchored at the horizon. Shared grid corners keep
    # both flags and the asphalt chequers inside the 256-vertex cache.
    def gantry(p,b):
        for x in (-124,116):
            b(37,x,-40,8,167)
            b(182,x+3,-40,2,167)
        b(5,-124,-72,248,32)
        b(253,-124,-40,248,3)
        for x in (-108,84):
            for i in range(3):
                for j in range(4):
                    if not (i+j)%2:b(255,x+8*i,-72+8*j,8,8)
    def stripe(p,b):
        for i in range(8):
            for j in range(2):
                b(255 if (i+j)%2 else 5,-96+i*24,-5+j*5,24,5)
    model(gantry)
    model(stripe)
    assert len(verts)<=256 and len(faces)<=256
    print('Mesh cache:',len(verts),len(faces))
    array('models',models)
    array('geometry',[len(verts),len(faces)]+[n&255 for v in verts for n in (*v,0)]+[n for tri in faces for n in tri])

