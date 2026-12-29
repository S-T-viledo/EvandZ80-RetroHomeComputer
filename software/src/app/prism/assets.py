"""Build the Z80 RGB332 atlas, perspective table and route from the host game."""
from pathlib import Path
from PIL import Image, ImageDraw
import json, math, re, struct
import numpy as np

root=Path(__file__).parent
route=(root/'host/track.js').read_text(encoding='utf8')
def data(name):
    return json.loads(re.search(r'const '+name+r'=(\[.*\])',route)[1])

# Two spare tiles before the start, then the deck beyond the finish.
mask=[7]*204
walls=[0]*204
pads=[0]*204
gems=[0]*204
turn=[0]*204
for a,b,k in data('narrow'):
    for i in range(a,b): mask[i+2]=6 if k>0 else 3
for a,b,k in data('bridges'):
    for i in range(a,b): mask[i+2]=4 if k>0 else 1
    for i in range(a-5,a): turn[i+2]=k+2
for i in data('gaps'): mask[i+2]=0
for i in data('boosts'): pads[i+2]=1
# Each brake has a neighbouring lane so the player can dodge it.
for i in [13,26,46,58,71,84,100,118,142,161,176]:
    assert mask[i+2] in (3,6,7) and not pads[i+2]
    pads[i+2]=2
for i,k in data('blocks'): walls[i+2]=k+2
for i in range(0,180,4):
    k=[2,1,3,2,3,1][i//4%6]
    for j in range(i+2,i+4):
        for l in (k,2,1,3):
            if mask[j]&(1<<(l-1)) and walls[j]!=l:
                gems[j]=l
                break

atlas=bytearray()
def put(img):
    pos=len(atlas)
    atlas.extend(img.tobytes())
    atlas.extend(bytes(-len(atlas)%4))
    return pos

# Quantize the existing Milky Way picture for the board's RGB332 framebuffer.
sky=Image.open(root/'host/galaxy.png').convert('RGB').resize((640,480),Image.Resampling.LANCZOS)
rgb=np.asarray(sky,dtype=float)
y,x=np.indices((480,640))
noise=np.random.default_rng(9).uniform(-.18,.18,(480,640))
lum=rgb.max(axis=2)
rgb*=1.18
r,g,b=[np.clip(np.round(rgb[:,:,k]*n/255+noise),0,n).astype('uint8') for k,n in enumerate((7,7,3))]
sky=(r<<5)|(g<<2)|b
sky[(lum>67)&(lum>np.roll(lum,1,0)*1.6)]=183
sky[lum>155]=255
put(Image.fromarray(sky))

# Three independently clipped, preprojected trapezoids. At the marble's
# depth each lane is 132 pixels wide. Zero is the sprite transparency key.
offsets=[]
for k,w,x0 in [(-1,320,0),(0,216,212),(1,320,320)]:
    im=Image.new('L',(w,336))
    d=ImageDraw.Draw(im)
    for row in range(336):
        unit=(row+10)*.6
        left=round(320+(k-.5)*unit)-x0
        right=round(320+(k+.5)*unit)-x0-1
        if right<left:continue
        d.line((left,row,right,row),79 if not k else 43)
        border=max(1,round(unit*.045))
        d.line((left,row,min(right,left+border),row),6)
        d.line((max(left,right-border),row,right,row),6)
        stripe=max(1,round(unit*.025))
        if k<=0:d.line((left,row,left+stripe-1,row),127 if k else 119)
        if k>=0:d.line((right-stripe+1,row,right,row),127 if k else 119)
    offsets.append(put(im))
sprites=[]
def sprite(im):
    sprites.append((put(im),*im.size))

# Actual rolling sphere, sampled in 16 orientations, with a fixed key light.
colors=np.array([[255,24,74],[255,104,9],[255,226,8],[20,240,130],[0,172,255],[91,55,254],[255,39,184]])
Y,X=np.indices((64,64))
X=(X-31.5)/31.7
Y=(31.5-Y)/31.7
Z=np.sqrt(np.maximum(0,1-X**2-Y**2))
for f in range(16):
    a=f*math.pi/8
    lat=Y*np.cos(a)-Z*np.sin(a)
    theta=np.arctan2(X,Y*np.sin(a)+Z*np.cos(a))+lat*1.48
    u=(theta*7/(2*math.pi)+.3)%7
    c=colors[u.astype(int)].astype(float)
    c[u%1<.044]=255
    c*=np.clip(.62+.5*Z+.26*Y-.16*X,.42,1.15)[:,:,None]
    c+=np.maximum(0,-.36*X+.5*Y+.79*Z)[:,:,None]**44*340
    c=np.minimum(255,c).astype('uint8')
    pix=(c[:,:,0]&224)|((c[:,:,1]>>3)&28)|(c[:,:,2]>>6)
    pix[Z==0]=0
    sprite(Image.fromarray(pix))

def tile(w,h):
    im=Image.new('L',(w,h))
    return im,ImageDraw.Draw(im)
im,d=tile(72,16)
d.ellipse((0,0,71,15),fill=5)
sprite(im)
# At long range lane width changes by roughly 1 px/frame; nearer
# the camera, a frame covers several pixels. Spend atlas space accordingly.
levels=list(range(10,46,1))+list(range(46,82,3))+list(range(82,132,5))+list(range(132,211,10))
scale_ids=[]
for kind in range(4):
    ids={}
    lookup={}
    for u in levels:
        w=max(4,round(u*[.31,.72,.79,.79][kind]))
        h=max(4,round(w*[1.25,.60,.4,.4][kind]))
        lookup[u]=ids.get((w,h),len(sprites))
        if (w,h) in ids:continue
        ids[w,h]=len(sprites)
        im,d=tile(w,h)
        if kind==0:
            d.polygon([(w//2,0),(w-1,h//2),(w//2,h-1),(0,h//2)],fill=240)
            d.polygon([(w//2,0),(w-1,h//2),(0,h//2)],fill=253)
            d.line((w//2,0,0,h//2),255,max(1,w//20))
        elif kind==1:
            d.rectangle((0,0,w-1,h-1),fill=161,outline=229,width=max(1,w//30))
            d.rectangle((0,0,w-1,h//6),fill=237)
            for j in range(4):
                x=w*(1+2*j)//10
                d.line((x,h*2//3,x+w//10,h//3),254,max(1,w//20))
        else:
            margin=w//10
            d.polygon([(0,h-1),(margin,0),(w-margin-1,0),(w-1,h-1)],fill=18 if kind==2 else 224)
            for j in range(2):
                y=h*(j*2+1)//4
                if kind==2:
                    d.line([(margin,y+h//5),(w//2,y),(w-1-margin,y+h//5)],159,max(1,w//20))
                else:
                    d.line((margin+1,y,w-margin-2,y),255,max(1,w//18))
        sprite(im)
    scale_ids.append([lookup[min(levels,key=lambda n:abs(n-v))] for v in range(216)])
    print('Distinct sizes:',len(ids))
print('atlas',len(atlas),'sprites',len(sprites))
assert len(sprites)<=256
# PackBits-style 4 KiB blocks. Coded lengths 1..127 are literals, 129..255
# repeat the next byte. Each decoded block is streamed out before the next.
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

atlas.extend(bytes(-len(atlas)%4096))
assert len(atlas)<=1048576
with (root.parents[2]/'bin/PRISM.DAT').open('wb') as f:
    f.write(b'PRM2')
    for i in range(0,len(atlas),4096):
        encoded=encode(atlas[i:i+4096])
        assert len(encoded)<=4352
        f.write(struct.pack('<H',len(encoded)))
        f.write(encoded)
    print(len(atlas),f.tell())

with (root/'TRACK.C').open('w') as f:
    def array(name,a,typ='unsigned char'):
        print(typ+' '+name+'[]={',file=f)
        print(',\n'.join(','.join(map(str,a[k:k+24])) for k in range(0,len(a),24)),file=f)
        print('};',file=f)
    print('/* Generated by assets.py. Distances in eighths of a metre. */',file=f)
    print('int pages='+str(len(atlas)//4096)+';',file=f)
    for name,v in zip(['lanes','walls','pads','gems','turn'],[mask,walls,pads,gems,turn]):array(name,v)
    for name,values in [('deck',[base+i*w for base,w in zip(offsets,[320,216,320]) for i in range(336)])]:
        array(name+'Lo',[x%65536 for x in values],'unsigned int')
        array(name+'Hi',[x>>16 for x in values])
    # Four little-endian words match bytes 4..11 of BLIT_T, key zero.
    array('shapes',[v for address,w,h in sprites for v in (w,h,address&65535,address>>16)],'unsigned int')
    array('gemLift',[u//6 for u in range(216)])
    for name,ids in zip(['gemId','wallId','padId','brakeId'],scale_ids):array(name,ids)
    array('project',[480 if d< -22 else min(480,134+round(14208/(64+d))) for d in range(-96,865)],'int')
    array('nearY',[600 if b<=8 else min(600,134+round(14208/(b-8))) for b in range(50)],'int')
    array('units',[max(0,y-134)*3//5 for y in range(481)])

    array('objectsAt',[int(bool(pads[i] or walls[i] or gems[i] or i==6 or i%20==2)) for i in range(204)])
    array('arches',[int(i==6 or i>=22 and i%20==2) for i in range(204)])
    array('jumpY',[round(86*4*t*(24-t)/576) for t in range(25)])

    # Signed offsets encoded with a bias of 100 for the two fireworks.
    rays=[]
    for t in range(4,40):
        for j in range(16):
            x,y=[int(int(100*fn(j*math.pi/8))*t/40) for fn in (math.cos,math.sin)]
            rays.extend((100+x,100+y,100+x-int(x/3),100+y-int(y/3)))
    array('rays',rays)
