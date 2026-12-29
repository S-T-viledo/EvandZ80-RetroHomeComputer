"""PULSE timing, keyboard tuning and drum retrigger checks on an isolated CF."""
from run_voxel import ROOT, BIN, read_rom, Machine, ScriptedBackend, build, render_graphics
from emulator.devices.ps2 import PS2
from pathlib import Path
import tempfile
import shutil

out = ROOT / 'tmp/pulse'
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as d:
    root = Path(d)
    (root/'BIN').mkdir()
    for f in ['OS.BIN','SHELL.BIN']:
        shutil.copyfile(BIN/f,root/f)
    shutil.copyfile(BIN/'PULSE.ZE',root/'BIN/PULSE.ZE')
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
    while abs(x-g.curs_x)>240 or abs(y-g.curs_y)>240:
        ps.move(max(-230,min(230,x-g.curs_x)),max(-230,min(230,g.curs_y-y)),buttons)
        run(2)
    ps.move(x-g.curs_x,g.curs_y-y,buttons)
    run(n)
    assert (g.curs_x,g.curs_y)==(x,y),(x,y,g.curs_x,g.curs_y)

def click(x,y):
    move(x,y,0,1)
    move(x,y,1,2)
    move(x,y,0,8)

run(14)
m.enable_flat_ram()
b.push_line("RUN /BIN/PULSE.ZE")
run(84)
print(b.text()[-140:])
assert g.curs_enable and g.mode_active


def fire(x,y):
    move(x,y,0,1)
    move(x,y,1,.32)
    note=g.psg.period[0]
    move(x,y,0,1)
    return note

def bench(x,y,hold):
    move(x,y,0,2)
    if not hold:move(x,y,1,1)
    ps.move(0,0,hold)
    last=g.page_active
    flips=[]
    for j in range(100):
        run(.036864)
        if g.page_active!=last:
            flips.append((j+1)*5);last=g.page_active
    print('click',x,y,flips)
    assert flips and flips[0]<=120 and not g.fifo_error
    move(x,y,0,6)
bench(88,165,0)
bench(581,420,1)
for i,voice in enumerate([4,5,6,2]):
    x=26+i*56
    move(x,466,0,2)
    move(x,466,1,.31)
    assert (g.psg.noise,g.psg.gain[3])==(voice,9),(i,g.psg.noise,g.psg.gain)
    move(x,466,0,3)
    assert g.psg.gain[3]==0
snap('drums')
# Four adjacent sixteenths should retrigger the noise generator four times.
move(86,165,0,2)
move(86,165,1,1)
move(135,165,1,1)
move(135,165,0,5)
before=g.psg.noise_reset
key(' ',4.4)
assert g.psg.noise_reset-before==4, (before,g.psg.noise_reset)
assert not g.psg.gain[3]
click(26,466)
assert g.psg.noise==4 and g.psg.noise_reset>before+4
key(' ',5)
assert not any(g.psg.gain)
move(86,165,0,2)
move(86,165,2,1)
move(135,165,2,1)
move(135,165,0,6)
before=g.psg.noise_reset
key(' ',4.4)
assert g.psg.noise_reset==before
key(' ',5)
click(40,422)
for y,first in [(350,1),(65,25)]:
    click(616,y)
    pitches=[]
    for i in range(24):
        n=i+first
        row=346-i*12
        if (n-1)%12 in (1,3,6,8,10):
            assert g.pages[g.page_fill][row*640+18]==0
        period=fire(18,row)
        expected=round(126000000/1126/(440*2**((n-22)/12)))
        assert expected==period,(n,expected,period)
        pitches.append(period)
    print('PSG periods bottom to top', pitches)
assert not g.fifo_error
m.close()
