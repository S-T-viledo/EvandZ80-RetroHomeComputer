"""Generate RGB332 sprites and fixed point projection tables."""
from pathlib import Path
from PIL import Image, ImageDraw
import math,struct,art
root=Path(__file__).resolve().parent
atlas=bytearray()
shapes=[]
def canvas(w,h):
    global im,draw
    im=Image.new('L',(w,h))
    draw=ImageDraw.Draw(im)
def box(x,y,w,h,col):
    draw.rectangle((x,y,x+w-1,y+h-1),col)
def put(a):
    addr=len(atlas)
    shapes.extend([*a.size,addr&65535,addr>>16])
    atlas.extend(a.tobytes())
    atlas.extend(bytes(-len(atlas)%4))
robots=[*range(16,82,2),*range(84,132,4),*range(136,209,8)]
items=[*range(8,66,2),*range(68,113,4)]
for kind in range(4):
    canvas(64,64)
    if not kind:
        for x in (14,36):
            box(x,40,14,21,4);box(x+2,43,10,10,74);box(x+2,46,10,2,240);box(x-1,55,16,3,110)
        for x in (3,46):
            box(x,17,15,27,4);box(x+1,18,13,10,164);box(x+1,18,13,3,244)
            box(x+2,31,11,10,110);box(x+4,33,7,6,4);box(x+5,34,5,4,240)
        box(14,16,36,28,4);box(16,20,32,16,164);box(16,20,32,4,244)
        box(20,5,24,16,4);box(22,6,20,5,74);box(23,6,18,2,146)
        box(23,12,18,6,224);box(25,13,14,4,240);box(29,13,6,4,255)
        box(20,26,24,13,4)
        for x in range(22,43,4):box(x,28,2,9,110)
    else:
        box(2,20,60,41,4);box(5,23,54,33,74);box(5,23,54,4,146);box(9,29,46,24,5)
        if kind==1:
            for x in range(14,49,8):box(x,33,5,16,248)
        if kind==2:box(27,31,10,20,127);box(18,37,28,8,127)
        if kind==3:box(11,31,42,20,240);box(11,35,42,5,5);box(41,44,7,4,255)
    for w in (items if kind else robots):
        a=im.resize((w,w),0)
        if kind:a=a.crop((0,w*20//64,w,w))
        put(a)
assert len(shapes)//4==178
canvas(208,144)
for i in range(144):
    w=22+i*3//5
    for r,col in [(w,4),(w-6,110),(w-10,74),(w-16,37)]:
        box(104-r,i,2*r,1,col)
for i in range(7):
    w=15+i*4
    box(104-w,16+i*9,2*w,6,4);box(104-w,16+i*9,2*w,2,146)
for x in (84,116):box(x,1,8,14,4);box(x+2,2,4,9,127)
for i in range(55):
    for x in (54-i//2,140+i//2):box(x,62+i,14,1,240 if i>5 else 252)
box(62,80,84,64,4);box(66,84,76,58,74);box(72,89,64,46,5)
for x in range(80,128,8):box(x,98,5,26,127)
put(im)
canvas(64,64)
for i in range(0,360,30):
    x=math.cos(math.radians(i));y=math.sin(math.radians(i))
    draw.polygon([(32+31*x,32+31*y),(32-10*y,32+10*x),(32+10*y,32-10*x)],240)
draw.ellipse((20,20,44,44),255)
put(im)

put(art.hud())
for glyph in art.digits():put(glyph)
for title in ('SLAG','PAUSED','OFFLINE','ESCAPED'):put(art.title(title))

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
with (root.parents[2]/'bin/SLAG.DAT').open('wb') as f:
    f.write(b'SLG3')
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
    print('int pages='+str(len(atlas)//2048)+';',file=f)
    array('shapes',shapes,'unsigned int')
    array('wave',[round(512*math.sin(math.pi*i/64)) for i in range(160)],'int')
    array('wallTile',art.wall())
    for name,k,sizes in [('enemySize',4200,robots),('itemSize',1850,items)]:
        array(name,[min(range(len(sizes)),key=lambda i:abs(sizes[i]-k/max(1,d))) for d in range(256)])

