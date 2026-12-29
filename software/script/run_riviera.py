"""Launch RIVIERA.ZE on the Z80 emulator using a private FAT16 disk."""
import shutil
import sys
import tempfile
from pathlib import Path
from run_voxel import ROOT, BIN, Machine, ScriptedBackend, read_rom, build, render_graphics

OUT = ROOT/'tmp/riviera'

def boot(export=False):
    OUT.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        root=Path(temp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        for name in ('RIVIERA.ZE','RIVIERA.DAT'):
            shutil.copyfile(BIN/name,root/'BIN'/name)
        cf=build(str(root),None)
    if export:
        (OUT/'riviera.img').write_bytes(cf)
    m=Machine(rom=read_rom(),cf_image=cf)
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14000000)
    m.enable_flat_ram()
    serial.push_line('RUN /BIN/RIVIERA.ZE')
    g=m.gpu
    for i in range(450):
        m.run_ticks(2000000)
        if g.mode_active and g.pages[g.page_active][49*640+200]==253:
            print('Ready after',2*(i+1),'M ticks',flush=True)
            return m,serial
        if i>30 and not g.mode_active:break
    print(i,serial.text()[-300:],g.mode_active,g.fifo_error,g.retired)
    render_graphics(g.display_frame()).save(OUT/'error.png')
    m.close()
    raise RuntimeError('RIVIERA boot failed')

def snap(m,name):
    render_graphics(m.gpu.display_frame()).save(OUT/(name+'.png'))
    assert not m.gpu.fifo_error

def test(m,s):
    import struct
    snap(m,'start')
    # Locate the starting grid in RAM without changing the machine.
    address=bytes(m.bus.ram).find(struct.pack('<8H',0,0,36,36,72,72,108,108),0x1000)
    assert address>=0x1000
    def state():
        return struct.unpack_from('<78h',bytes(m.bus.ram),address)

    # Exercise independent throttle, steering, braking and pause.
    s.push(b' '+bytes([129,145]))
    m.run_ticks(45000000)
    s.push(bytes([133,146]))
    m.run_ticks(14000000)
    snap(m,'steering')
    s.push(b'p')
    m.run_ticks(12000000)
    snap(m,'pause')
    before=m.gpu.display_frame()
    m.run_ticks(3000000)
    assert m.gpu.display_frame()==before
    s.push(b'r'+bytes([129,145]))
    traffic_seen=False
    zones=set()
    for i in range(500):
        m.run_ticks(6000000)
        assert m.gpu.mode_active and not m.gpu.fifo_error
        data=state()
        if i%20==0:print(i,data[:2],data[64:70],flush=True)
        for player in (0,1):
            d=data[player]%7424
            zone='bridge' if 5390<d<6150 else 'forest' if 920<d<2180 else None
            if zone and zone not in zones:
                snap(m,zone)
                zones.add(zone)
        if not traffic_seen:
            for j in range(8,14):
                if data[56+j]:continue
                if any(17<(data[j]-data[p])%7424<70 for p in (0,1)):
                    snap(m,'traffic')
                    traffic_seen=True
        if i in (1,4,10,17,24,30,40,50,65,74):
            snap(m,'lap'+str(i))
        if m.gpu.pages[m.gpu.page_active][49*640+318]==253:
            assert i>25 and traffic_seen and len(zones)==2
            assert data[0]==data[1]==14848
            assert sorted(data[70:78])==list(range(1,9))
            snap(m,'end')
            print('Finish after',6*(i+1),'M ticks')
            break
    else:raise AssertionError('No finish')
    s.push(b' ')
    m.run_ticks(12000000)
    assert m.gpu.pages[m.gpu.page_active][49*640+200]!=253
    s.push(b'q')
    m.run_ticks(12000000)
    assert not m.gpu.mode_active
    print('Replay and exit OK')

def play(m,s,realtime=False):
    from time import perf_counter
    import tkinter as tk
    from PIL import ImageTk
    root=tk.Tk()
    root.title('RIVIERA GP  |  Z80  |  WASD vs Arrows   Space start   P pause   R restart   Q exit')
    view=tk.Label(root,borderwidth=0)
    view.pack()

    down=set()
    groups=[('w','s','a','d'),('Up','Down','Left','Right')]
    def sync():
        for i,group in enumerate(groups):
            mask=sum(1<<j for j,k in enumerate(group) if k in down)
            s.push(bytes([128+16*i+mask]))
    def press(event):
        k=event.keysym
        if len(k)==1:k=k.lower()
        if k in down:return
        down.add(k)
        if k in ('q','r','p','space','Return','Escape'):
            s.push({'space':b' ','Return':b' ','Escape':b'q'}.get(k,k.encode()))
        sync()
    def release(event):
        k=event.keysym
        down.discard(k.lower() if len(k)==1 else k)
        sync()
    def clear(event):
        down.clear()
        sync()
    root.bind('<KeyPress>',press)
    root.bind('<KeyRelease>',release)
    root.bind('<FocusOut>',clear)
    page=None
    deadline=perf_counter()
    period=120000/7372800 if realtime else 1/30
    def refresh():
        nonlocal page,deadline
        for _ in range(1 if realtime else 60):
            m.run_ticks(120000)
            if not m.gpu.mode_active:
                root.destroy()
                return
            if page!=m.gpu.page_active:
                page=m.gpu.page_active
                view.photo=ImageTk.PhotoImage(render_graphics(m.gpu.display_frame()))
                view.configure(image=view.photo)
                break
        deadline=max(deadline+period,perf_counter()-period)
        root.after(max(1,round(1000*(deadline-perf_counter()))),refresh)
    refresh()
    root.mainloop()



if __name__=='__main__':
    m,s=boot('--image' in sys.argv)
    try:
        if '--test' in sys.argv:test(m,s)
        else:play(m,s,'--realtime' in sys.argv)
    finally:m.close()


