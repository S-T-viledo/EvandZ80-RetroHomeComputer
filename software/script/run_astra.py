"""Boot ASTRA.ZE from a private CF. Default: paced video with adaptive CPU.
--realtime uses board clock speed. --test runs at board speed, --image exports CF.
"""
import shutil
import sys
import tempfile
from pathlib import Path
from run_voxel import ROOT, BIN, Machine, ScriptedBackend, read_rom, build, render_graphics
from emulator.devices.ps2 import PS2

OUT = ROOT/'tmp/astra'

def boot(export=False):
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        root = Path(tmp)
        (root/'BIN').mkdir()
        for name in ['OS.BIN','SHELL.BIN']:
            shutil.copyfile(BIN/name,root/name)
        shutil.copyfile(BIN/'ASTRA.ZE',root/'BIN/ASTRA.ZE')
        cf = build(str(root), None)
    if export:
        (OUT/"astra.img").write_bytes(cf)
    m = Machine(rom=read_rom(),cf_image=cf)
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    mouse = PS2(m)
    m.run_ticks(14000000)
    m.enable_flat_ram()
    serial.push_line('RUN /BIN/ASTRA.ZE')
    for i in range(300):
        m.run_ticks(1000000)
        if m.gpu.mode_active and m.gpu.pages[m.gpu.page_active][120*640+20]==250:
            break
    else:
        m.close()
        raise RuntimeError(serial.text()[-200:])
    m.run_ticks(1500000)
    return m,serial,mouse

def test(m,s,mouse):
    def snap(name,n):
        m.run_ticks(n*1000000)
        g=m.gpu
        render_graphics(g.display_frame()).save(OUT/(name+'.png'))
        print(name,g.mode_active,g.fifo_error,flush=True)
        assert g.mode_active and not g.fifo_error
    def field():
        page = m.gpu.pages[m.gpu.page_active]
        return b''.join(page[i*640+16:i*640+304] for i in range(8,472))
    snap('start',3)
    initial = field()
    s.push(b' ')
    snap('first',14)
    assert field()[-40*288:].count(0xcd)>300
    mouse.move(0,0,1)
    m.run_ticks(1000000)
    mouse.move(0,0,0)
    snap('merge',16)
    merged = field()
    assert merged[-50*288:].count(0x16)>500 and 0xcd not in merged[-50*288:]
    s.push(b'p')
    snap('pause',2)
    assert field()!=merged
    s.push(b'r')
    snap('reset',2)
    assert field()==initial
    for dx in [0,-95,50,110,35,-115]*4:
        mouse.move(dx,0,1)
        m.run_ticks(800000)
        mouse.move(0,0,0)
        m.run_ticks(8000000)
    snap('stack',12)
    assert field()[-160*288:].count(250)<38000
    s.push(b'r')
    m.run_ticks(2000000)
    for _ in range(42):
        s.push(b' ')
        m.run_ticks(10000000)
        if field()[202*288+18]==68:
            break
    snap('over',2)
    assert field()[202*288+18]==68
    s.push(b'r')
    m.run_ticks(2000000)
    assert field()==initial
    # Two Claude balls 54 pixels apart, then Gemini one pixel left
    # of centre. The old solver oscillated 3 px without moving either base.
    def drop(dx):
        mouse.move(dx,0,1)
        m.run_ticks(900000)
        mouse.move(0,0,0)
        m.run_ticks(15000000)

    def claude_edges():
        bottom = field()[-120*288:]
        xs = [i%288 for i,c in enumerate(bottom) if c==0xcd]
        return min(xs),max(xs)

    # The third model comes from the game clock. Check the aiming sprite.
    for attempt in range(24):
        s.push(b'r')
        m.run_ticks(2000000+attempt*120000)
        drop(-27)
        drop(54)
        if field()[:60*288].count(0x16)>500:
            break
    else:
        raise AssertionError('No Gemini in third position')
    left,right = claude_edges()
    drop(-28)
    snap('gap',18)
    new_left,new_right = claude_edges()
    assert new_left < left-3 and new_right > right+3
    settled = field()
    assert settled[-50*288:].count(0x16)>500
    for _ in range(12):
        m.run_ticks(500000)
        assert field()==settled, 'Oscillating gap contact'
    print('Outward travel (px):',left-new_left,new_right-right)
    s.push(b'q')
    m.run_ticks(3000000)
    assert not m.gpu.mode_active

def advance_frame(m,page,realtime=False):
    # A 120k slice is shorter than one vertical interval. Never skip
    # a presented page, even if the Z80 needs several slices to draw it.
    for _ in range(1 if realtime else 16):
        m.run_ticks(120000)
        if not m.gpu.mode_active or m.gpu.page_active!=page:
            break

def play(m,serial,mouse,realtime=False):
    import tkinter as tk
    from time import perf_counter
    from PIL import ImageTk

    root = tk.Tk()
    root.title('Astra | Z80 | A/D or mouse | Space to drop | P pause | R restart | Q exit')
    view = tk.Label(root, borderwidth=0)
    view.pack()
    arrows = {'Right':b'\x13','Left':b'\x14','Down':b'\x12'}
    def key(event):
        data=arrows.get(event.keysym,event.char.encode('ascii','ignore'))
        if data:
            serial.push(data)
    root.bind('<KeyPress>',key)
    last_x = None
    def motion(event):
        nonlocal last_x
        if last_x is not None:
            mouse.move(event.x-last_x,0,0)
        last_x=event.x
    view.bind('<Motion>',motion)
    def click(event):
        mouse.move(0,0,1)
        mouse.move(0,0,0)
    view.bind('<Button-1>',click)
    # Account for emulator and image conversion time instead of adding
    # a fixed sleep to each slice. Sample at least once per video page.
    period=120000/7372800 if realtime else 1/30
    deadline=perf_counter()
    def refresh():
        nonlocal deadline
        advance_frame(m,view.page,realtime)
        deadline=max(deadline+period,perf_counter()-period)
        if not m.gpu.mode_active:
            root.destroy()
            return
        if view.page!=m.gpu.page_active:
            view.page=m.gpu.page_active
            view.photo=ImageTk.PhotoImage(render_graphics(m.gpu.display_frame()))
            view.configure(image=view.photo)
        root.after(max(1,round(1000*(deadline-perf_counter()))),refresh)
    view.page=None
    refresh()
    root.mainloop()

if __name__=='__main__':
    machine,serial,mouse=boot('--image' in sys.argv)
    try:
        if '--test' in sys.argv:
            test(machine,serial,mouse)
        else:
            play(machine,serial,mouse,'--realtime' in sys.argv)
    finally:
        machine.close()

