"""Launch SLAG.ZE on the Z80 emulator using a private FAT16 disk."""
import shutil
import sys
import tempfile
from pathlib import Path
from run_voxel import ROOT, BIN, Machine, ScriptedBackend, read_rom, build, render_graphics

OUT = ROOT/'tmp/slag'

def boot(export=False):
    OUT.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        root=Path(temp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        for name in ('SLAG.ZE','SLAG.DAT'):
            shutil.copyfile(BIN/name,root/'BIN'/name)
        cf=build(str(root),None)
    if export:
        (OUT/'slag.img').write_bytes(cf)
    m=Machine(rom=read_rom(),cf_image=cf)
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14000000)
    m.enable_flat_ram()
    serial.push_line('RUN /BIN/SLAG.ZE')
    g=m.gpu
    for i in range(450):
        m.run_ticks(2000000)
        if g.mode_active and g.pages[g.page_active][124*640+132]==253:
            print('Ready after',2*(i+1),'M ticks',flush=True)
            return m,serial
        if i>30 and not g.mode_active:break
    print(i,serial.text()[-300:],g.mode_active,g.fifo_error,g.retired)
    render_graphics(g.display_frame()).save(OUT/'error.png')
    m.close()
    raise RuntimeError('SLAG boot failed')

def snap(m,name):
    render_graphics(m.gpu.display_frame()).save(OUT/(name+'.png'))
    assert not m.gpu.fifo_error

def test(m,s):
    from struct import unpack_from
    from test_voxel_jump import scan
    ram=m.bus.ram
    raw=bytes(ram)
    loc,=[i for i in range(4096,49000) if raw[i+13]==3 and raw[i+17]==0
          and set(raw[i:i+256])=={0,1,2,3} and raw[i+256:i+260]==bytes((24,0,216,0))]
    def stats():
        return unpack_from('<11H',bytes(ram),loc+478)
    def pos():
        return unpack_from('<3H',bytes(ram),loc+256)
    def frame():
        page=m.gpu.page_active
        for _ in range(150):
            m.run_ticks(20000)
            assert not m.gpu.fifo_error
            if m.gpu.page_active!=page:return
        raise AssertionError('no flip')
    def path(a,b):
        queue=[(a,[])]
        seen=set()
        for i,route in queue:
            if i in seen:continue
            seen.add(i)
            if i==b:return route
            for d in (-16,16,-1,1):
                if not ram[loc+i+d]:queue.append((i+d,route+[d]))
        if b is None:
            assert len(seen)==bytes(ram[loc:loc+256]).count(0)
        else:raise AssertionError('unreachable')
    snap(m,'start')
    print('state',pos(),stats())
    assert not any(m.gpu.psg.gain)
    layouts=set()
    for j in range(12):
        s.push(b'n')
        frame();frame()
        path(209,None)
        layouts.add(bytes(ram[loc:loc+256]))
    assert len(layouts)==12
    snap(m,'play')
    for _ in range(4):
        if any(m.gpu.psg.gain):break
        frame()
    assert any(m.gpu.psg.gain)
    before=m.gpu.psg.noise_reset
    m.pio.a.int_enable=m.pio.b.int_enable=False
    scan(m,0x29)
    for _ in range(10):frame()
    scan(m,0xf0);scan(m,0x29)
    frame();frame()
    print('shots',stats())
    assert stats()[6]>=1 and m.gpu.psg.noise_reset > before
    s.push(b'r')
    for _ in range(10):frame()
    assert stats()[3]==16
    s.push(b'p')
    frame();frame()
    assert stats()[0]==2 and not any(m.gpu.psg.gain)
    snap(m,'pause')
    s.push(b'p')
    frame();frame()
    # Axis-aligned sprint through the actual generated map via the serial controller.
    for a,b in [(209,221),(221,29)]:
        for d in path(a,b):
            s.push(bytes([160+{-16:1,16:2,-1:4,1:8}[d]]))
            for _ in range(4):
                frame()
                if stats()[0]!=1:break
            if stats()[0]!=1:break
        print(pos(),stats())
        assert stats()[5]==1
    assert stats()[0]==4
    snap(m,'exit')
    s.push(bytes([128])+b'n')
    frame();frame()
    assert stats()[0]==1 and stats()[5]==0
    s.push(b'q')
    m.run_ticks(4000000)
    assert not m.gpu.mode_active and not any(m.gpu.psg.gain)
    print('12 maps, PS/2 fire, reload, pause, pickup, extraction, restart and quit OK')



def play(m,s,realtime=False):
    from time import perf_counter
    import tkinter as tk
    from PIL import ImageTk
    root=tk.Tk()
    root.title('SLAG  |  WASD move   Arrows turn   Space fire   Enter start   N new   Q exit')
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
        if k=="space" and m.gpu.pages[m.gpu.page_active][124*640+132]==253:s.push(b" ")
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


