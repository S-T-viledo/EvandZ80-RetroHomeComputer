"""Launch WIZARD.ZE on the Z80 emulator using a private FAT16 disk."""
import shutil
import sys
import tempfile
from pathlib import Path
from run_voxel import ROOT, BIN, Machine, ScriptedBackend, read_rom, build, render_graphics

OUT = ROOT/'tmp/wiztest'

def boot(export=False):
    OUT.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        root=Path(temp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        for name in ('WIZARD.ZE','WIZARD.DAT'):
            shutil.copyfile(BIN/name,root/'BIN'/name)
        cf=build(str(root),None)
    if export:
        (OUT/'wizard.img').write_bytes(cf)
    m=Machine(rom=read_rom(),cf_image=cf)
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14000000)
    m.enable_flat_ram()
    serial.push_line('RUN /BIN/WIZARD.ZE')
    g=m.gpu
    for i in range(450):
        m.run_ticks(2000000)
        if g.mode_active and 253 in g.pages[g.page_active][402*640:418*640]:
            print('Ready after',2*(i+1),'M ticks',flush=True)
            return m,serial
        if i>30 and not g.mode_active:break
    print(i,serial.text()[-300:],g.mode_active,g.fifo_error,g.retired)
    render_graphics(g.display_frame()).save(OUT/'error.png')
    m.close()
    raise RuntimeError('WIZARD boot failed')

def snap(m,name):
    render_graphics(m.gpu.display_frame()).save(OUT/(name+'.png'))
    assert not m.gpu.fifo_error

def test(m,s):
    import struct
    from test_voxel_jump import scan
    ram=m.bus.ram
    def frame():
        page=m.gpu.page_active
        for j in range(300):
            m.run_ticks(20000)
            assert not m.gpu.fifo_error
            if m.gpu.page_active!=page:return
        raise AssertionError("no frame")
    def run(n):
        for _ in range(n):frame()
    snap(m,'title')
    s.push(b'\r')
    frame()
    raw=bytes(ram)
    base=raw.find(struct.pack('<6H',1,0,40,127,0,0),0x1000)
    assert base>0x1000
    def rd(offset):
        return ram[base+offset]+256*ram[base+offset+1]
    def wr(offset,value):
        ram[base+offset]=value&255
        ram[base+offset+1]=value>>8
    s.push(b'\r')
    run(3)
    run(2)
    snap(m,'play')
    assert rd(0)==2 and any(m.gpu.psg.gain)
    m.pio.a.int_enable=m.pio.b.int_enable=False
    scan(m,0x23)
    run(4)
    scan(m,0xf0);scan(m,0x23)
    run(2)
    assert rd(4)>40
    s.push(bytes([145]))
    run(4)
    assert rd(6)<127 and rd(42)>0
    s.push(bytes([128]))
    run(2)
    assert rd(444)
    snap(m,'cast')
    s.push(b'p')
    run(2)
    assert rd(46)==1
    s.push(b'p')
    run(2)
    # Test fixtures position the player at the real rune and gate tiles.
    # All pickups, damage, gate checks and level transitions run in the guest.
    for age in range(4):
        assert rd(2)==age
        if age:
            snap(m,'intro'+str(age))
            s.push(b'\r');run(3)
        snap(m,'age'+str(age))
        flags=rd(2476)
        indexes=[i for i in range(800 if age==3 else 2000) if ram[flags+ram[base+476+i]]==4]
        assert len(indexes)==3, (age,indexes)
        for i in indexes:
            m.run_ticks(90000)
            wr(4,16*(i//10)+8);wr(6,16*(i%10)+16);wr(8,0)
            run(2)
        print('age',age,'runes',rd(24),flush=True)
        assert rd(24)==3
        m.run_ticks(90000)
        wr(4,rd(36)-8);wr(6,126);wr(8,0)
        run(3)
        assert rd(468)
        snap(m,'boss'+str(age))
        # Supply collision fixtures to exercise the native boss hit handler.
        for _ in range(16):
            if rd(0)!=2:break
            m.run_ticks(90000)
            wr(444,10);wr(446,rd(2490)-9);wr(448,rd(2492))
            wr(450,9);wr(452,3)
            frame()
        if rd(0)==2:frame()
        assert rd(0)==(4 if age==3 else 1), (rd(0),rd(470))
    snap(m,'end')
    s.push(b'\r');frame()
    assert rd(0)==1 and rd(2)==0
    s.push(b'q');m.run_ticks(6000000)
    assert not m.gpu.mode_active and not any(m.gpu.psg.gain)
    print('Wizard smoke and stage fixtures passed')


def play(m,s,realtime=False):
    from time import perf_counter
    import tkinter as tk
    from PIL import ImageTk
    root=tk.Tk()
    root.title('WIZARD  |  Arrows move/jump/spell   Space cast   Enter start   Q exit')
    view=tk.Label(root,borderwidth=0)
    view.pack()

    stream = None
    try:
        import sounddevice as sd
        from emulator.devices.psg import Mixer, RATE
        mixer = Mixer(m.gpu.psg)
        def produce(output, frames, timing, status):
            output[:] = mixer.render(frames)
        stream = sd.RawOutputStream(samplerate=RATE, channels=1, dtype='int16',
                                    blocksize=512, callback=produce)
        stream.start()
    except (ImportError, OSError, RuntimeError) as exc:
        print('PSG output unavailable:', exc)
    except Exception as exc:
        print('Unable to open audio device:', exc)
    down=set()
    groups=[('w','s','a','d','space','Shift_L'),('Up','Down','Left','Right')]
    def sync():
        for i,group in enumerate(groups):
            mask=sum(1<<j for j,k in enumerate(group) if k in down)
            s.push(bytes([128+64*i+mask]))
    def press(event):
        k=event.keysym
        if len(k)==1:k=k.lower()
        if k in down:return
        down.add(k)
        if k in ('q','r','p','n','m','b','Return','Escape'):
            s.push({'space':b' ','Return':b'\r','Escape':b'q'}.get(k,k.encode()))
        if k=="space":s.push(b" ")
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
    try:
        root.mainloop()
    finally:
        if stream is not None:
            stream.close()



if __name__=='__main__':
    m,s=boot('--image' in sys.argv)
    try:
        if '--test' in sys.argv:test(m,s)
        else:play(m,s,'--realtime' in sys.argv)
    finally:m.close()


