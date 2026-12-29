"""PULSE end-to-end desktop smoke test, isolated FAT16 and PS/2 mouse."""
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
    for _ in range(4):
        if abs(x-g.curs_x)<=240 and abs(y-g.curs_y)<=240:
            break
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
snap('start')

def drag(x,y,u,v,button=1):
    move(x,y,0,2)
    move(x,y,button,1)
    move(u,v,button,1)
    if x==88 and y==165: snap("guide")
    move(u,v,0,10)

# Draw, move, trim, erase and audition a melody and a percussion trigger.
def ink(x,y):
    return g.pages[g.page_fill][y*640+x]==127

drag(88,165,133,165)
assert ink(84,165) and ink(131,165) and not ink(149,165)
drag(88,165,104,177)
assert not ink(84,165) and ink(100,177) and ink(134,177)
drag(154,177,120,177)
snap("trim")
assert ink(100,177) and not ink(134,177)
drag(108,177,133,177,2)
assert not ink(100,177)
click(88,165)
click(584,424)
click(88,165)
click(120,20)
snap('file')
click(150,164)
click(240,260)
run(40)
snap("saved")
from run_pulse import boot, export
work=tempfile.TemporaryDirectory(dir=out)
folder=Path(work.name)
export(m.cf._media,folder)
data=(folder/'PULSE01.PLS').read_bytes()

assert len(data)==8224 and data[32]==22 and data[144]
key(" ",5)
print(g.psg.period,g.psg.gain)
run(16)
snap('play')
key(" ",5)
assert not any(g.psg.gain)
key(b'\x1b',6)
assert not g.mode_active
b.push_line('RUN /BIN/PULSE.ZE')
run(86)
key('o')
run(40)
snap("cf")
key(' ',0.36)
print(g.psg.period,g.psg.gain)
assert g.psg.period[0]==254 and g.psg.gain[0]==9 and g.psg.gain[3]==9
key(' ',10)
from emulator.devices.sd import FolderCard
path=folder/'PULSE01.PLS'
path.write_bytes(data)
damaged=folder/'bad.bin'
damaged.write_bytes(data[:-1]+b'\xff')
card=FolderCard({path.name:path,'PULSE02.PLS':damaged})
g.mount_sd(card)
key('x');key('y',10);key('d');key('y')
run(40)
snap('sd')
key('.');key('d')
run(40)
snap('invalid')
key(',')
key(' ',0.36)
assert g.psg.period[0]==254 and g.psg.gain[0]==9
key(' ',10)
assert not any(g.psg.gain) and not g.fifo_error

key('c');key(']',10);key('v');key('y',10)
key('w');key('s');key('y',45)
snap('replace')
card.close()
export(m.cf._media,folder)
new=(folder/'PULSE01.PLS').read_bytes()
assert new[5]==2 and new[6]==1 and new[160]==22 and new[272]==22
m.close()
m=boot(folder)
ps=PS2(m)
g=m.gpu
run(85)
assert g.curs_enable
click(120,20);click(148,83);click(248,258)
run(40)
click(284,20)
assert g.psg.shape[0]==16 and g.psg.period[0]==254
# One beat per bar at 120 BPM, repeated every 2 simulated seconds.
from emulator.core.bus import SYSTEM_CLOCK_HZ
samples=[]
cycles=[]
ticks=[]
for j in range(445):
    m.run_ticks(SYSTEM_CLOCK_HZ//50)
    cycles.append(m.cpu.cycles)
    ticks.append(int.from_bytes(m.bus.ram[0xff00:0xff04],'little'))
    if g.psg.gain[0]:
        samples.append(j)
starts=[x for x in samples if x-1 not in samples]
print('bar triggers',starts,[(cycles[b]-cycles[a])/SYSTEM_CLOCK_HZ for a,b in zip(starts,starts[1:])])
intervals=[ticks[b]-ticks[a] for a,b in zip(starts,starts[1:])]
print('kernel ticks per bar', intervals)
assert len(intervals)>=3 and all(197<=n<=203 for n in intervals)
click(336,20)
assert not any(g.psg.gain)

click(200,20)
click(208,54)
run(8)
snap("fugue")
click(284,20)
run(78)
snap("voices")
click(340,20)
drag(100,364,305,364)
snap("scroll")
drag(612,185,612,278)
snap("pitch")
click(610,390)
click(392,390)
click(340,20)
click(120,20)
click(140,166)
click(428,214)
click(248,258)
run(40)
export(m.cf._media,folder)
assert (folder/'PULSE02.PLS').read_bytes()==(ROOT/'software/src/app/pulse/PULSE99.PLS').read_bytes()
click(284,20)
run(78)
assert g.psg.period[2] and not g.fifo_error
m.close()
# Load a legacy file, grow to bar 64 and edit the last step.
old=bytearray(data[:2080])
old[3]=1
check=0
for value in old[:30]+old[32:]:
    check=((check<<5)+(check>>11)+value)&65535
old[30:32]=check.to_bytes(2,'little')
(folder/'PULSE01.PLS').write_bytes(old)
m=boot(folder)
ps=PS2(m)
g=m.gpu
b=ScriptedBackend()
m.set_serial_backend(b)
run(85)
key('o',25)
key(' ',0.36)
assert g.psg.period[0]==254 and g.psg.gain[0]==9
key(' ',3)
for _ in range(8):
    key('aaaaaaaa',35)
for _ in range(8):
    key(']]]]]]]]',32)
click(588,426)
click(582,274)
snap("last")
key('s',3)
key('y',45)
export(m.cf._media,folder)
last=(folder/'PULSE01.PLS').read_bytes()
assert last[5]==64 and last[32]==22 and last[-1]==13
key('o',40)
key('s',3)
key('y',45)
export(m.cf._media,folder)
assert (folder/'PULSE01.PLS').read_bytes()==last
m.close()
work.cleanup()
print('PULSE OK')




