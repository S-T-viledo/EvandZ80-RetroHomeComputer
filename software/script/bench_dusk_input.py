"""Sample cursor motion and page flips during post-click scene changes."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from emulator import Machine
from emulator.devices.ps2 import PS2
from emulator.backends.serial_backend import ScriptedBackend
from emulator.tools.make_cf_image import software_card
from emulator.core.bus import SYSTEM_CLOCK_HZ

root=Path(__file__).resolve().parents[2]
m=Machine(rom=(root/'rom/bin/bootrom.bin').read_bytes(),cf_image=software_card(root/'software/bin'))
b=ScriptedBackend()
m.set_serial_backend(b)
ps=PS2(m)
g=m.gpu
def run(n): m.run_ticks(int(n*1000000))
def move(x,y,button=0): ps.move(x-g.curs_x,g.curs_y-y,button)
run(14)
m.enable_flat_ram()
b.push_line('RUN /BIN/DUSK.ZE')
run(62)
def trace(name,button,dx=1):
    # Send pointer motion at 50Hz for 1.6s. Include the release/click in the sample.
    times=[];flips=[];p=g.page_active;old=g.curs_x
    for j in range(80):
        ps.move(dx,0,button if not j else 0)
        m.run_ticks(SYSTEM_CLOCK_HZ//50)
        if g.curs_x!=old:
            times.append(j+1);old=g.curs_x
        if g.page_active!=p:
            flips.append(j+1);p=g.page_active
    gaps=[b-a for a,b in zip([0]+times,times+[80])]
    print(name,'cursor updates',len(times),'max gap ms',20*max(gaps),'flip ms',[v*20 for v in flips],flush=True)
    run(4)
    assert flips and max(gaps)<=4, (name, flips, gaps)
    assert not g.fifo_error

move(44,87);run(2)
trace('open clock',1)
move(410,62);run(2);move(410,62,1);run(1);move(300,90,1);run(1)
trace('release clock',0)
move(44,190);run(2)
trace('open paint over clock',1)
move(340,58);run(2);move(340,58,1);run(1);move(307,80,1);run(1)
trace('release paint over clock',0)
move(540,111);run(2)
trace('paint tool',1,-1)
move(44,250);run(2)
trace('open system on top',1)
move(44,360);run(2)
trace('open console on top',1)
move(36,466);run(2)
trace('start menu',1)
m.close()
