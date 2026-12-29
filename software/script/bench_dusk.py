"""Measure input through page flip, including mouse packets and vsync."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from emulator import Machine
from emulator.devices.ps2 import PS2
from emulator.backends.serial_backend import ScriptedBackend
from emulator.tools.make_cf_image import software_card
from emulator.core.bus import SYSTEM_CLOCK_HZ
from emulator.ui.screen import render_graphics

root=Path(__file__).resolve().parents[2]
out=root/'tmp/dusk'
out.mkdir(parents=True,exist_ok=True)
m=Machine(rom=(root/'rom/bin/bootrom.bin').read_bytes(),cf_image=software_card(root/'software/bin'))
b=ScriptedBackend()
m.set_serial_backend(b)
ps=PS2(m)
g=m.gpu
def run(n): m.run_ticks(int(n*1000000))
def key(k): b.push(bytes([k]))
def move(x,y,button=0): ps.move(x-g.curs_x,g.curs_y-y,button)
def click(x,y):
    move(x,y);run(1);move(x,y,1);run(5);move(x,y);run(1)
def snap(s): render_graphics(g.display_frame()).save(out/(s+'.png'))
def measure(label,action,count=10):
    times=[]
    for i in range(count):
        p=g.page_active
        t=m.cpu.cycles
        action(i)
        while g.page_active==p and m.cpu.cycles-t<4000000:
            m.run_ticks(8192)
        if g.page_active==p:
            raise AssertionError((label,'no update'))
        times.append(m.cpu.cycles-t)
    print(label,round(SYSTEM_CLOCK_HZ*len(times)/sum(times),1),'fps', [round(v*1000/SYSTEM_CLOCK_HZ) for v in times],flush=True)
run(14)
m.enable_flat_ram()
b.push_line('RUN /BIN/DUSK.ZE')
run(62)
key(50);run(6)
move(414,66);run(1);move(414,66,1);run(1)
measure('drag',lambda i:move(398-12*i,76+4*i,1))
move(g.curs_x,g.curs_y);run(6)
key(27);run(5);key(51);run(6)
measure('game',lambda i:key(19 if i%2 else 20))
# Include a hard drop so the timed sequence covers a new piece.
key(32);run(3)
measure('next moves',lambda i:key(19 if i%2 else 20),6)
key(27);run(5);key(52);run(6)
move(150,176);run(1);move(150,176,1);run(1)
measure('pen',lambda i:move(160+12*i,180+6*i,1))
# Optionally add 100 extra segments before measuring shape preview.
if '--dense' in sys.argv:
    for i in range(100):
        move(170+i,280+i%7,1);run(.28)
move(g.curs_x,g.curs_y);run(7)
click(550,89);run(13)
move(302,188);run(1);move(302,188,1);run(1)
measure('oval',lambda i:move(346+14*i,244+8*i,1))
snap('preview-dense' if '--dense' in sys.argv else 'preview')
assert g.display_frame()[252*640+302]==0
move(g.curs_x,g.curs_y);run(5)
assert g.display_frame()[252*640+302]==0
assert not g.fifo_error
m.close()

