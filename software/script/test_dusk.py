"""DUSK end-to-end desktop smoke test, isolated FAT16 and PS/2 mouse."""
from run_voxel import ROOT, BIN, read_rom, Machine, ScriptedBackend, build, render_graphics
from emulator.devices.ps2 import PS2
from pathlib import Path
import tempfile
import shutil

out = ROOT / 'tmp/dusk'
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as d:
    root = Path(d)
    (root/'BIN').mkdir()
    for f in ['OS.BIN','SHELL.BIN']:
        shutil.copyfile(BIN/f,root/f)
    shutil.copyfile(BIN/'DUSK.ZE',root/'BIN/DUSK.ZE')
    original = bytes(range(256))*4 + b'dusk!'
    (root/'DEMO.TXT').write_bytes(original)
    cf = build(str(root),None)

m = Machine(rom=read_rom(),cf_image=cf)
b = ScriptedBackend()
m.set_serial_backend(b)
ps = PS2(m)
g = m.gpu

def run(n):
    m.run_ticks(int(n*1000000))

def snap(s):
    render_graphics(g.display_frame()).save(out/(s+'.png'))
    print(s, g.curs_x, g.curs_y, g.curs_enable, g.fifo_error, flush=True)

def key(k,n=5):
    b.push(k if isinstance(k,bytes) else k.encode())
    run(n)

def move(x,y,buttons=0,n=4):
    ps.move(x-g.curs_x,g.curs_y-y,buttons)
    run(n)
    assert (g.curs_x,g.curs_y)==(x,y),(x,y,g.curs_x,g.curs_y)

def click(x,y):
    move(x,y,0,1)
    move(x,y,1,6)
    move(x,y,0,1)

run(14)
m.enable_flat_ram()
b.push_line("RUN /BIN/DUSK.ZE")
run(64)
print(b.text()[-140:])
snap("desk")
assert g.mode_active and g.curs_enable
click(38,465)
snap("menu")
click(80,202)
snap("clock")
for i,name in enumerate(["files","clock","game","paint","info","notes","term"]):
    key(b'\x1b')
    key(str(i+1),8)
    snap(name)

def typekeys(s):
    for c in s:
        key(c,2 if c!='\r' else 5)
def entries():
    media=m.cf._media
    return [bytes(media[i:i+11]) for i in range(258*512,290*512,32)
            if media[i] not in (0,229)]

typekeys("md lab\r")
print(entries())
snap("mkdir")
assert b'LAB        ' in entries()
typekeys("copy demo.txt dup.txt\r")
snap("copy")
assert b'DUP     TXT' in entries()
typekeys("ren dup.txt new.txt\r")
assert b'NEW     TXT' in entries()
typekeys("cd lab\rtouch a.txt\rdir\r")
snap("sub")
key(b'\x1b')
key('1')
snap('shared')
key(b'\x1b')
key('7')
typekeys("del a.txt\rycd ..\rrd lab\ry")
run(6)
snap('deleted')
print(entries())
assert b'LAB        ' not in entries()

# Verify the FAT chain payload after COPY + REN.
def rootdata_dir(name):
    import struct
    disk=m.cf._media
    p=next(p for p in range(258*512,290*512,32) if disk[p:p+11]==name.encode().ljust(11))
    c=struct.unpack_from('<H',disk,p+26)[0]
    a=290*512+(c-2)*4096
    return disk[a:a+4096]

def rootdata(name):
    import struct
    disk=m.cf._media
    p=next(p for p in range(258*512,290*512,32) if disk[p:p+11]==name)
    c,n=struct.unpack_from('<HI',disk,p+26)
    data=bytearray()
    while len(data)<n:
        assert 2<=c<65528
        a=290*512+(c-2)*4096
        data+=disk[a:a+4096]
        c=struct.unpack_from('<H',disk,1024+c*2)[0]
    return data[:n]
assert rootdata(b'NEW     TXT')==original
key(b'\x1b')
key('1')
click(200,106)
key(b'ART\r',8)
snap('folder')
assert b'ART        ' in entries()
click(262,106)
key(b'WORK.TXT\r',8)
assert b'WORK    TXT' in entries()
key(b'\x16')
snap("new")
# Copy DEMO.TXT to the ART directory from the GUI.
click(174,160)
click(393,108)
click(174,222)
click(423,345)
click(465,108)
key(b'\r',8)
snap("paste")
assert b'DEMO    TXT' in rootdata_dir("ART")
key(b'\x1b')
key("7")
typekeys("dir\r")
snap("artdir")
typekeys("cd /\r")
key(b'\x1b')
key('1')
key(b'\x1b')
key('6')
key(b'Dusk on the Z80\rSeven tools, one desktop.',18)
snap('memo')
key(b'\x1b')
key('4')
click(201,118)
click(548,118)
move(160,180)
move(160,180,1)
move(266,256,1)
move(328,165,1)
move(328,165)
snap('brush')
assert g.display_frame()[210*640+202]==224
click(330,90)
click(349,116)
move(340,210)
move(340,210,1)
move(484,322,1)
move(484,322)
snap('canvas')
assert g.display_frame()[250*640+380]==3
click(415,90)
assert g.display_frame()[250*640+380]==255
click(557,89)
click(278,119)
move(345,210)
move(345,210,1)
move(482,328,1)
snap("live_oval")
assert g.display_frame()[269*640+345]==28
move(482,328)
snap('oval')
move(603,395)
move(603,395,1)
move(623,424,1)
snap("resize")
move(623,424,0,9)
snap("wide_paint")
assert g.display_frame()[418*640+500]==255
# Restore Paint in a narrower window, then check the transformed canvas.
move(623,424)
move(623,424,1)
move(502,349,1)
move(502,349,0,10)
snap('compact')
assert 28 in g.display_frame()[160*640:340*640]
key(b'\x1b')
key('3')
key(b'\x14\x11 ',6)
key('p',6)
snap('stack')
# Verify rendering after a real PS/2 key, then drag the title bar.
ps.key('p', True)
ps.key('p', False)
run(6)
move(300,50)
move(300,50,1)
move(148,64,1,7)
move(148,64)
click(44,89)
run(10)
snap("showcase")
key(b'\x1b',7)
key(b'\x1b')
key('2')
move(399,64)
move(399,64,1)
move(175,100,1,8)
move(175,100,0)
snap('drag')
# Raise Notes, then switch back to the clock. Verify the previous
# window survives and that clock hands advance without moving the mouse.
click(414,466)
run(8)
snap('overlap')
click(180,463)
run(8)
snap('multi')
clock=bytes(g.display_frame())
run(15)
assert bytes(g.display_frame()) != clock
key(b'\x1b')
key(b'\x1b')
key('8',8)
snap("calc")
def display():
    return b''.join(bytes(g.pages[g.page_active][r*640+224:r*640+444]) for r in range(122,146))
for expr,expected in [('12+34=','46'),('7/2=','3.5'),('3.5*4=','14'),('74-23=','51')]:
    key('c'+expr,10)
    result=display()
    snap('result')
    key('c'+expected,10)
    assert display()==result,expr
key('c1/0=',8)
snap('zero')
key('c',6)
click(300,210)  # 8
click(412,286)  # +
click(247,210)  # 7
click(410,332)  # =
snap('mousecalc')
answer=display()
key('c15',8)
assert answer==display()
move(451,366)
move(451,366,1)
move(537,400,1)
move(537,400,0,8)
snap("resizedcalc")
# Place the calculator alongside the clock and check both are visible.
move(281,86)
move(281,86,1)
move(373,94,1)
move(373,94,0,8)
click(172,466)
move(532,433)
run(8)
snap('platinum')
key(b'\x1b',7)
key(b'\x1b')
key('q')
snap('exit')
key('y',6)
assert not g.mode_active and not g.curs_enable and not g.fifo_error
assert b.text().rstrip().endswith('/>')
print('DUSK OK')
m.close()



