from pathlib import Path
from PIL import Image,ImageDraw
import struct,subprocess,sys,tempfile
root=Path(__file__).resolve().parent
src=root/'c64'
# Keep the supplied assembler and disassembly untouched. Rebind its
# original hard-coded Desktop paths to the source and a scratch output.
with tempfile.TemporaryDirectory() as tmp:
    target=Path(tmp)/'wizard.prg'
    asm=Path(tmp)/'assemble.py'
    lines=(src/'asm65.py').read_text(encoding='utf8').splitlines()
    lines[2:4]=['SRC='+repr(str(src/'wizard.asm')),'OUT='+repr(str(target))]
    asm.write_text('\n'.join(lines),encoding='utf8')
    subprocess.run([sys.executable,str(asm)],check=True)
    prg=target.read_bytes()
assert prg==(src/'the-wizard-of-the-ages.prg').read_bytes()
m=bytearray(65536)
m[2049:2049+len(prg)-2]=prg[2:]
m[0xd000:0xe000]=m[0x9d3b:0xad3b]
def unpack(i):
    a=bytearray()
    while m[i]:
        n=m[i];i+=1
        if n<128:a.extend(m[i:i+n]);i+=n
        else:
            d=m[i];i+=1
            if not n&64:d+=256*m[i];i+=1
            for _ in range(3+(n&63)):a.append(a[-d])
    return a
def age(k):
    return [unpack(m[i+k]+m[i+4+k]*256) for i in (0x9d1b,0x9d23,0x9d2b,0x9d33)]


palette=[4,255,164,127,170,53,43,253,204,136,237,37,109,158,115,182]
def multi(img,x,y,v,colors):
    for i in range(4):
        t=colors[(v>>(6-2*i))&3]
        if t:img.putpixel((x+i*2,y),t);img.putpixel((x+i*2+1,y),t)
def title():
    bitmap,chars,colors=map(unpack,(0x7e3f,0x977e,0x9ac7))
    im=Image.new('L',(320,200))
    for i,v in enumerate(bitmap):
        t=chars[i//8]
        multi(im,i//8%40*8,i//320*8+i%8,v,[palette[z] for z in (0,t>>4,t&15,colors[i//8]&15)])
    return im
def tile(k,t):
    a,b,c,d=levels[k]
    im=Image.new('L',(16,16))
    for j in range(4):
        n=t+256*j;ch=a[n];col=a[n+1024]&15
        for y in range(8):
            u=j%2*8;v=j//2*8+y
            bits=b[ch*8+y] if ch*8+y<len(b) else 0
            if col&8:multi(im,u,v,bits,[palette[z] for z in (a[0x1279],a[0x1261],a[0x1262],col&7)])
            else:
                for x in range(8):im.putpixel((u+x,v),palette[col if bits&(128>>x) else a[0x1279]])
    return im
def sprite(data,idx,color,overlay=None):
    im=Image.new('L',(24,21))
    for j in range(63):
        x=j%3*8;y=j//3
        multi(im,x,y,data[idx*64+j],[0,4,palette[color],255])
        if overlay is not None:
            for t in range(8):
                if data[overlay*64+j]&(128>>t):im.putpixel((x+t,y),palette[10])
    return im
levels=[age(k) for k in range(4)]
def preview():
    im=Image.new('L',(320,680))
    for k,(a,b,c,d) in enumerate(levels):
        for j,t in enumerate(a[0xa00:0xa00+200]):im.paste(tile(k,t),(j//10*16,k*160+j%10*16))
    for i in range(12):im.paste(sprite(levels[0][2],i,8),(i*26,645))
    im=im.convert('P')
    im.putpalette([int(v) for n in range(256) for v in ((n>>5)*255/7,(n>>2&7)*255/7,(n&3)*85)])
    im.save(root.parents[3]/'tmp/wiztest/tiles.png')


def track(song,ch):
    song=m[0x3c15+song]+256*m[0x3c1e+song]
    seq=m[song+1+ch*2]+256*m[song+2+ch*2]
    p=trans=note=0
    length=1
    for _ in range(256):
        while True:
            if not p or m[p]==255:
                while True:
                    n=m[seq];seq+=1
                    if n==255:
                        base=m[song+1+ch*2]+256*m[song+2+ch*2]
                        seq=base+m[seq]
                    elif n>=128:trans=n-160
                    else:break
                p=m[0x3b1c+n]+256*m[0x3b42+n]
            n=m[p];p+=1
            if n>=192:continue
            if n>=128:length=(n&63)+1;continue
            if n!=97:note=0 if n==96 else (n+trans)&127
            break
        yield from [note]*length

def build():
    import itertools
    data=bytearray(0xf0000)
    maps=[];types=[];enemies=[];replacements=[]
    for k,(a,b,c,d) in enumerate(levels):
        ids={};props=[];layout=[];replace=[0]*128
        for t in a[2560:2560+10*a[4704]]:
            raw=tile(k,t).resize((32,32),0).tobytes()
            key=(raw,a[2048+t])
            if key not in ids:
                idx=len(ids);ids[key]=idx;props.append(key[1])
                off=(128*k+idx)*1024;data[off:off+1024]=raw
            layout.append(ids[key])
            if key[1] in (4,5,6,8,10,11,14):
                sub=a[2304+t]
                if not a[2048+sub]:
                    raw2=tile(k,sub).resize((32,32),0).tobytes()
                    if (raw2,0) not in ids:
                        idx=len(ids);ids[(raw2,0)]=idx;props.append(0)
                        off=(128*k+idx)*1024;data[off:off+1024]=raw2
                    replace[ids[key]]=ids[(raw2,0)]
        replacements.extend(replace)
        print(k,len(ids),len(layout))
        assert len(ids)<=128
        maps.extend(layout+[0]*(2000-len(layout)))
        types.extend(props+[0]*(128-len(props)))
        enemies.extend(a[0x1200:0x1260])
        def put(i,img):
            off=0x80000+(k*48+i)*2048
            data[off:off+2016]=img.resize((48,42),0).tobytes()
        for spell in range(4):
            h=unpack(m[0x34c8+spell]+256*m[0x34cc+spell])
            for j,frame in enumerate((0,1,4,5,7,8,11,12)):
                put(spell*8+j,sprite(h,frame*2+1,m[0x34c4+spell],frame*2))
        for j in range(8):
            put(32+j,sprite(c,j//2*4+j%2,a[0x1264+j//2]))
        for j in range(8):
            put(40+j,sprite(c,(24+j if k==3 else 16+j%4),a[0x1268]))
    data[0xe0000:0xe0000+64000]=title().tobytes()
    out=root.parents[2]/'bin'
    with (out/'WIZARD.DAT').open('wb') as f:
        f.write(b'WIZ1')
        for j in range(0,len(data),2048):
            enc=encode(data[j:j+2048])
            f.write(struct.pack('<H',len(enc)));f.write(enc)
    with (root/'LEVELS.C').open('w') as f:
        def array(name,a,kind='unsigned char'):
            print(kind+' '+name+'[]={',file=f)
            print(',\n'.join(','.join(map(str,a[n:n+32])) for n in range(0,len(a),32)),file=f)
            print('};',file=f)
        array('replacements',replacements);array('world',maps);array('props',types);array('foes',enemies)
        array('tempo',[m[m[0x3c15+k]+256*m[0x3c1e+k]] for k in range(9)])
        array('songs',[v for k in range(9) for ch in range(3) for v in itertools.islice(track(k,ch),128)])
        array('pitch',[min(1023,round(111900*16777216/985248/max(1,m[0x34d0+n]+256*m[0x3550+n]))) for n in range(128)],'int')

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


if __name__=='__main__':build()
