"""Boot both apps on the mouse kernel. Timed PIO model follows test_mouse.py."""
from pathlib import Path
import argparse
import re
import shutil
import tempfile
from run_voxel import BIN, ROOT, OUT, read_rom, Machine, ScriptedBackend, build, render_graphics
from test_pixel import LargeCard
from test_voxel_jump import scan

DEST=ROOT/'Tang-nano-20k(FPGA gpu)/impl/mouse'

class Mouse:
    def __init__(self,m):
        self.m=m
        self.start=None
        self.clock=self.calls=0
        self.latch=255
        self.packet=[8,0,0]
        m.cpu.set_input_callback(self.read)
        m.cpu.set_output_callback(self.write)
        m.cpu._on_tick=self.tick

    def tick(self,n):
        # z80.run may return at an internal frame boundary before the
        # requested budget expires. PS/2 edges follow executed cycles.
        self.clock+=n-self.m.cpu._machine.ticks_to_stop
        self.m._on_tick(n)

    def now(self):
        return self.clock+4096-self.m.cpu._machine.ticks_to_stop

    def write(self,port,value):
        self.m.bus._io_write(port,value)
        # The driver writes 07h to disable PIO IRQs. The simple bus
        # model misinterprets the preceding mode/direction bytes.
        if port&255==5 and value==7:
            self.m.pio.a.int_enable=False
        if port&255!=4:
            return
        if self.latch==55 and value==183:
            self.start=self.now()+3000
            reply=([250,170,0] if self.calls==0 else
                   [250] if self.calls==1 else [250]+self.packet)
            self.packet[1:]=[0,0]
            self.packet[0]&=15
            self.bits=[]
            for byte in reply:
                self.bits+=[0]+[(byte>>i)&1 for i in range(8)]
                self.bits+=[1^(byte.bit_count()&1),1,1]
            self.calls+=1
        self.latch=value

    def read(self,port):
        if port&255!=4:
            return self.m.bus._io_read(port)
        idle=255 if self.latch&8 else 253
        if self.start is None or self.now()<self.start:
            return idle
        n,phase=divmod(self.now()-self.start,738)
        if n<11:
            data=0 if n==10 else (self.latch>>6)&1
        elif 13<=n<13+len(self.bits) and (n-13)%12!=11:
            data=self.bits[n-13]
        else:
            return idle
        return 207 | data<<4 | int(phase>=369)<<5

    def send(self,x=0,y=0,b=0,flags=0):
        before=self.calls
        self.packet=[8|b|(16 if x<0 else 0)|(32 if y<0 else 0)|flags,x&255,y&255]
        for _ in range(2500):
            self.m.run_ticks(4096)
            if self.calls>=before+2:
                return
        raise AssertionError(('poll stalled',before,self.calls,hex(self.m.cpu.pc)))

    def press(self,code):
        # Inject the keyboard make and break after a mouse transfer.
        self.send()
        for _ in range(100):
            self.m.run_ticks(4096)
            if self.latch==255:
                break
        assert self.latch==255
        def bits(port):
            if port&255==4:
                return self.m.pio.a.input
            return self.m.bus._io_read(port)
        self.m.cpu.set_input_callback(bits)
        try:
            for value in (code,240,code):
                scan(self.m,value)
        finally:
            self.m.cpu.set_input_callback(self.read)

def check(app):
    m=Machine(rom=read_rom(),cf_image=(DEST/'cf.img').read_bytes())
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.gpu.mount_sd(LargeCard())
    m.run_ticks(14_000_000)
    m.pio.a.int_enable=m.pio.b.int_enable=False
    mouse=Mouse(m)
    g=m.gpu
    rom=(DEST.parent.parent/'rtl/font_rom_8x16.v').read_text()
    rows=[int(v,16) for v in re.findall(r"font_normal\[\d+\] = 8'h(..)",rom)]
    g._font={32+i:rows[i*16:i*16+16] for i in range(95)}
    poses=[]
    execute=g._execute
    def trace(kind,args):
        if kind=='VOX':
            poses.append(args)
        execute(kind,args)
    g._execute=trace
    serial.push_line('RUN /BIN/'+app+'.ZE')
    try:
        for _ in range(24000):
            m.run_ticks(4096)
            if mouse.calls>=4: break
        print(app,mouse.calls,'commands',len(poses),'voxel frames')
        assert mouse.calls>=4 and g.mode_active and g.curs_enable
        def save(name):
            render_graphics(g.display_frame()).save(DEST/(name+'.png'))
        send=mouse.send
        if app=='PIXEL3':
            desk=g.display_frame()
            assert (g.curs_x,g.curs_y)==(304,192)
            send(b=1)
            send(40,-32,1)
            send()
            assert (g.curs_x,g.curs_y)==(344,224)
            assert g.display_frame()[180*640+240]!=desk[180*640+240]
            save('drag')
            send(-232,60)
            send(b=1)
            send()
            save('files')
            cf=g.display_frame()
            assert cf[114*640+61]==2
            assert g.curs_enable
            send(0,0,1)
            send()
            save('sd')
            assert g.display_frame()[150*640+61]==2
            send(b=2)
            send()
            assert g.curs_enable
        else:
            assert (g.curs_x,g.curs_y)==(304,224)
            save('spawn')
            initial=bytes(g.voxels)
            send(b=2)
            built=bytes(g.voxels)
            assert sum(a!=b for a,b in zip(initial,built))==1
            send(b=2)
            assert bytes(g.voxels)==built
            send()
            send(b=1)
            assert bytes(g.voxels)==initial
            send()
            pose=poses[-1]
            send(18,12)
            assert poses[-1][5]>0 and poses[-1][7]>0 and poses[-1]!=pose
            save('look')
            send(-18,-12)
            assert poses[-1]==pose
            send(120,100,flags=192)
            assert poses[-1]==pose
            mouse.press(0x1d)
            send()
            assert poses[-1][:4]!=pose[:4]
        mouse.press(0x15)  # Q
        m.run_ticks(5_000_000)
        assert not g.mode_active and not g.curs_enable and not g.fifo_error
        print(app,'PASS')
    finally:
        m.close()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--built',action='store_true',help='Test local impl/mouse builds instead of software/bin')
    apps=DEST if parser.parse_args().built else BIN
    DEST.mkdir(exist_ok=True,parents=True)
    OUT.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(dir=DEST) as tmp:
        root=Path(tmp)
        (root/'BIN').mkdir()
        for f in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/f,root/f)
        for f in ('PIXEL3.ZE','VOXEL.ZE'):
            shutil.copyfile(apps/f,root/'BIN'/f)
        build(str(root),str(DEST/'cf.img'))
    for app in ('PIXEL3','VOXEL'):
        check(app)
