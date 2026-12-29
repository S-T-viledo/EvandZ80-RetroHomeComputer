"""Boot JET and SOLAR independently, capture FIFO bytes and exercise PS/2."""
import re
import sys
import shutil
import tempfile
from struct import pack
from pathlib import Path
from run_voxel import BIN, ROOT, OUT, read_rom, Machine, ScriptedBackend, build, render_graphics
from test_voxel_jump import scan

DEST=ROOT/'Tang-nano-20k(FPGA gpu)/impl/sky'

def check(m,app):
    serial=ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    g=m.gpu
    rom=(DEST.parent.parent/'rtl/font_rom_8x16.v').read_text()
    rows=[int(v,16) for v in re.findall(r"font_normal\[\d+\] = 8'h(..)",rom)]
    assert len(rows)==2304
    g._font={32+i:rows[i*16:i*16+16] for i in range(95)}
    data=bytearray()
    push=g._push_fifo_byte
    def trace(v):
        data.append(v)
        push(v)
    g._push_fifo_byte=trace
    serial.push_line('RUN /BIN/'+app+'.ZE')
    m.pio.a.int_enable=m.pio.b.int_enable=False

    def press(key):
        assert m.cpu.alt_hl>>8==0xfd
        for code in (key,0xf0,key):
            scan(m,code)

    def frame(name):
        prev=g.page_active
        for _ in range(22000):
            m.run_ticks(4096)
            assert not g.fifo_error and not g.engine_err
            if prev!=g.page_active:
                break
        else:
            raise AssertionError(serial.text()[-250:])
        page=g.display_frame()
        if name:
            print(name,len(data),'bytes',len(set(page)),'colors',(_+1)*4096,'ticks')
            (DEST/(name+'.bin')).write_bytes(data)
            (DEST/(name+'.rgb')).write_bytes(page)
            render_graphics(page).save(DEST/(name+'.png'))
        data.clear()
        assert len(set(page))>=(6 if app=='ZTEST' else 9) and len(page)-page.count(1)>3000
        return page

    name=app.lower()
    a=frame(name)
    if app=='ZTEST':
        assert a[240*640+250]==27 or a[240*640+250]==31
        assert a[240*640+390] in (244,236)
        press(0x29)
        on=frame('on')
        press(0x32)
        rev=frame('reverse')
        assert rev[240*640+250]==on[240*640+250]
        assert rev[240*640+390]==on[240*640+390]
        press(0x1a)
        off=frame('off')
        assert off[240*640+390] in (27,31)
        press(0x15)
        m.run_ticks(2_000_000)
        assert not g.mode_active
        print('DEPTH PASS')
        return
    b=frame(name+'_turn')
    assert b!=a
    c=frame(name+'_steady')
    if '--loop' in sys.argv:
        frames=[render_graphics(p) for p in (a,b,c)]
        for i in range(125):
            frames.append(render_graphics(frame(None)))
        last=frame(None)
        if last!=a:
            print('loop differences',sum(x!=y for x,y in zip(a,last)))
        frames[0].save(DEST/(name+'.gif'),save_all=True,append_images=frames[1:],
                       duration=60 if app=='JET' else 90,loop=0)
        assert last==a
    press(0x29)
    pause=frame(name+'_pause')
    m.run_ticks(1_000_000)
    assert m.cpu.halted
    press(0x4d)
    assert frame(name+'_wide')!=pause
    press(0x4d)
    assert frame(name+'_native')==pause
    if app=='JET':
        press(0x1b)
        assert frame('away')!=pause
        press(0x1d)
        assert frame('near')==pause
    press(0x31)
    assert frame(name+'_step')!=pause
    press(0x15)
    m.run_ticks(2_000_000)
    assert not g.mode_active
    print(app,'PASS')

def boot(app,verify=check):
    image=DEST/(app+'.img')
    with tempfile.TemporaryDirectory(dir=DEST) as tmp:
        root=Path(tmp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        shutil.copyfile(DEST/(app+'.ZE'),root/'BIN'/(app+'.ZE'))
        build(str(root),str(image))
    m=Machine(rom=read_rom(),cf_image=image.read_bytes())
    try:
        verify(m,app)
    finally:
        m.close()

def tile():
    # Rotate a keyed 16x16 sprite by 90 degrees and magnify it 3x.
    stream=bytearray([3,0,73,0,0])
    page=bytearray([73])*307200
    for i in range(256):
        stream.extend([0x29,0,i,i if i%3 else 0,0])
    stream.extend(pack('<BB6HB',0x2c,2,57,7,57,55,9,7,0))
    stream.extend(pack('<BB6HB',0x2d,2,9,55,9,7,57,55,0))
    for y in range(48):
        for x in range(48):
            t=(15-x//3)*16+y//3
            if t%3:
                page[(y+7)*640+x+9]=t
    (DEST/'keyed.bin').write_bytes(stream)
    (DEST/'keyed.rgb').write_bytes(page)

if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    tile()
    for app in (('ZTEST','JET') if '--depth' in sys.argv else ('JET','SOLAR')):
        boot(app)
