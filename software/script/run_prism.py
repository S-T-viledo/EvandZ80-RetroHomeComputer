"""Launch PRISM.ZE on the Z80 emulator using a private FAT16 disk."""
import shutil
import sys
import tempfile
from pathlib import Path
from run_voxel import ROOT, BIN, Machine, ScriptedBackend, read_rom, build, render_graphics

OUT = ROOT/'tmp/prism'

def valid_record(data):
    return len(data)==5 and data[:3]==b'PR1' and data[3]<=90 and data[3]+data[4]==255

def best_record(m):
    # The runner recreates its CF at startup. Carry only the game's
    # highest valid record forward, never the OS or an entire disk image.
    from cf_walk import list_dir, read_cluster
    disk=m.cf._media
    start=int.from_bytes(disk[454:458],'little')
    boot=disk[start*512:(start+1)*512]
    root=start+int.from_bytes(boot[14:16],'little')+boot[16]*int.from_bytes(boot[22:24],'little')
    data=root+(int.from_bytes(boot[17:19],'little')+15)//16
    records=[]
    for name,ext,attr,cluster,size in list_dir(disk,None,data,boot[13],disk[root*512:data*512]):
        if name in ('PRISM0','PRISM1') and ext=='HI' and size==5 and cluster>=2:
            entry=read_cluster(disk,data,boot[13],cluster)[:5]
            if valid_record(entry):records.append(entry)
    return max(records,default=b'')

def persist(m,path):
    record=best_record(m)
    if not record:return
    previous=path.read_bytes() if path.exists() else b''
    if valid_record(previous) and previous>=record:return
    temp=path.with_suffix('.new')
    temp.write_bytes(record)
    temp.replace(path)

def boot(export=False,save=None):
    OUT.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as temp:
        root=Path(temp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        for name in ('PRISM.ZE','PRISM.DAT'):
            shutil.copyfile(BIN/name,root/'BIN'/name)
        if save and save.exists():
            data=save.read_bytes()
            if valid_record(data):(root/'PRISM0.HI').write_bytes(data)
        cf=build(str(root),None)
    if export:
        (OUT/'prism.img').write_bytes(cf)
    m=Machine(rom=read_rom(),cf_image=cf)
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14000000)
    m.enable_flat_ram()
    serial.push_line('RUN /BIN/PRISM.ZE')
    g=m.gpu
    for i in range(450):
        m.run_ticks(2000000)
        if g.mode_active and g.pages[g.page_active][60*640+180]==127:
            print('Ready after',2*(i+1),'M ticks',flush=True)
            return m,serial
        if i>30 and not g.mode_active:break
    print(i,serial.text()[-300:],g.mode_active,g.fifo_error,g.retired)
    render_graphics(g.display_frame()).save(OUT/'error.png')
    m.close()
    raise RuntimeError('PRISM boot failed')

def snap(m,name):
    render_graphics(m.gpu.display_frame()).save(OUT/(name+'.png'))
    assert not m.gpu.fifo_error

def test(m,s):
    import json
    import re
    import struct
    from time import perf_counter
    track=(ROOT/'software/src/app/prism/host/track.js').read_text(encoding='utf8')
    def table(name):
        return json.loads(re.search(r'const '+name+r'=(\[.*\])',track)[1])
    hazards=[48*i+24 for i in table('gaps')]
    hazards.extend(48*i+24 for i,k in table('blocks') if k==0)
    bridges=table('bridges')
    # Stay left through the boost/wall combination before gap 140.
    bridges=[(a,139 if a==132 else b,k) for a,b,k in bridges]
    hazards.remove(137*48+24)
    snap(m,'start')
    s.push(b' ')
    m.run_ticks(3000000)
    # Locate the start-of-run state in emulated RAM for read-only telemetry.
    ram=bytes(m.bus.ram)
    markers=[a for a in range(0x1000,0xc300)
             if ram[a:a+2]==b'\x01\x00' and 10<struct.unpack_from('<H',ram,a+2)[0]<150
             and struct.unpack_from('<6h',ram,a+4)==(5,0,0,0,0,5)]
    assert len(markers)==1,markers
    def state():
        return struct.unpack_from('<17h',bytes(m.bus.ram),markers[0])
    def key(ch):
        s.push(ch)
        m.run_ticks(1500000)
    snap(m,'race')
    key(b'p')
    assert state()[0]==2
    dist=state()[1]
    m.run_ticks(2000000)
    assert dist==state()[1]
    key(b'p')
    for i in range(140):
        m.run_ticks(500000)
        if state()[0]==3:break
    m.run_ticks(1000000)
    assert state()[0]==3 and state()[12]==1,state()
    snap(m,'fall')
    for i in range(70):
        m.run_ticks(500000)
        if state()[0]==1:break
    assert state()[1]<50
    key(b'r')
    # Count actual display refreshes per presented page. Each sample
    # spans less than one 60 Hz interval, including in adaptive mode.
    from collections import Counter
    last=-1
    last_page=m.gpu.page_active
    phase=m.gpu.frame_ticks
    flips=[]
    vblanks=0
    seen=set()
    slow_frames=0
    start=perf_counter()
    for n in range(16000):
        m.run_ticks(110000)
        if m.gpu.frame_ticks<phase:vblanks+=1
        phase=m.gpu.frame_ticks
        if m.gpu.page_active!=last_page:
            flips.append(vblanks)
            last_page=m.gpu.page_active
        status,d,v,goal,x,jump,boost,gear,score,t,stage,anim,*_=state()
        if status==4:break
        if status==3:
            m.run_ticks(1000000)
            snap(m,'failure')
            raise AssertionError(state())
        if t==last:continue
        last=t
        target=next((132*k for a,b,k in bridges if a*48-115<=d<b*48),0)
        if target!=goal:
            s.push(b'd' if target>goal else b'a')
        elif jump==0 and any(0<h-d<=v*11 for h in hazards):
            s.push(b' ')
        slow_frames=slow_frames+1 if v==3 else 0
        for name,condition in [('brake',slow_frames==4),('jump',jump==12),('bridge',d>1450 and abs(x)==132),
                               ('second',stage==1),('third',stage==2)]:
            if condition and name not in seen:
                snap(m,name)
                seen.add(name)
        assert not m.gpu.fifo_error
    assert status==4 and score>0 and seen=={'jump','bridge','second','third','brake'},state()
    periods=Counter(b-a for a,b in zip(flips,flips[1:]))
    fps=60*(len(flips)-1)/(flips[-1]-flips[0])
    print('Finish',d,score,t,'steps',round(fps,2),'fps, vblanks/frame',dict(periods),
          'host',round(perf_counter()-start,2),'s')
    m.run_ticks(18000000)
    snap(m,'finish')
    record=best_record(m)
    assert record and record[3]==score,record
    print('Saved score',score)
    key(b' ')
    assert state()[0]==1 and state()[1]<60
    # Run to the second sector again. Deliberately strike its right
    # obstacle, then verify the actual shell binary resumes at 360 m.
    last=-1
    for _ in range(6500):
        m.run_ticks(110000)
        status,d,v,goal,x,jump,boost,gear,score,t,stage,anim,*_=state()
        if status==3:break
        if t==last:continue
        last=t
        target=132 if stage==1 or 30*48-115<=d<33*48 else 0
        if target!=goal:s.push(b'd' if target>goal else b'a')
        elif not jump and any(0<h-d<=v*11 for h in hazards):s.push(b' ')
    # The Z80 stores mode before storing the collision cause. Read both
    # after the crash frame is drawn, not mid-instruction sequence.
    m.run_ticks(1500000)
    assert status==3 and stage==1 and state()[12]==2,state()
    snap(m,'collision')
    for _ in range(100):
        m.run_ticks(500000)
        if state()[0]==1:break
    assert state()[0]==1 and 2880<=state()[1]<2920,state()
    print('Collision and 360 m checkpoint OK')
    key(b'q')
    assert not m.gpu.mode_active
    print('Replay and exit OK')
    # Exercise the interactive runner's save/restore path in isolation.
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        saved=Path(tmp)/'best.hi'
        persist(m,saved)
        assert saved.read_bytes()==record
        replay,_=boot(save=saved)
        try:
            assert best_record(replay)==record
            # readSlot() read the five bytes and loadBest() chose slot 0.
            assert record+bytes((0,record[3],0,0,0)) in bytes(replay.bus.ram)
        finally:
            replay.close()
    print('Best score restored after reboot')

def play(m,s,realtime=False):
    from time import perf_counter
    import tkinter as tk
    from PIL import ImageTk
    root=tk.Tk()
    root.title('PRISM RUN  |  Z80  |  Arrows steer / speed   Space jump   P pause   R restart   Q exit')
    view=tk.Label(root,borderwidth=0)
    view.pack()
    keys={'Left':20,'Right':19,'Up':17,'Down':18,'Escape':27,'space':32,'Return':13}
    down=set()
    def press(event):
        if event.keysym in down:return
        down.add(event.keysym)
        k=keys.get(event.keysym)
        if k is not None:s.push(bytes([k]))
        elif event.char.lower() in ('a','d','w','s','p','r','q','x'):
            s.push(event.char.encode('ascii'))
    root.bind('<KeyPress>',press)
    root.bind('<KeyRelease>',lambda e:down.discard(e.keysym))
    root.bind('<FocusOut>',lambda e:down.clear())
    page=None
    deadline=perf_counter()
    period=120000/7372800 if realtime else 1/30
    def refresh():
        nonlocal page,deadline
        for _ in range(1 if realtime else 12):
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
    save=None if '--test' in sys.argv else OUT/'best.hi'
    m,s=boot('--image' in sys.argv,save)
    try:
        if '--test' in sys.argv:test(m,s)
        else:play(m,s,'--realtime' in sys.argv)
    finally:
        try:
            if save:persist(m,save)
        finally:
            m.close()




