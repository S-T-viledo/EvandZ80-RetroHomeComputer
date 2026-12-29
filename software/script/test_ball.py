"""Boot BALL.ZE and export its real FIFO bytes and physical framebuffer."""
import re
import sys
import shutil
import tempfile
from struct import pack
from pathlib import Path
from run_voxel import BIN, ROOT, OUT, read_rom, Machine, ScriptedBackend, build, render_graphics
from test_voxel_jump import scan

DEST = ROOT/'Tang-nano-20k(FPGA gpu)/impl/ball'


def verify(m):
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    g = m.gpu
    rom = (DEST.parent.parent/'rtl/font_rom_8x16.v').read_text()
    rows = [int(v,16) for v in re.findall(r"font_normal\[\d+\] = 8'h(..)",rom)]
    assert len(rows)==2304
    g._font={32+i:rows[i*16:i*16+16] for i in range(95)}
    data=bytearray()
    push=g._push_fifo_byte
    def trace(value):
        data.append(value)
        push(value)
    g._push_fifo_byte=trace
    serial.push_line('RUN /BIN/BALL.ZE')
    m.pio.a.int_enable=m.pio.b.int_enable=False

    def frame(name):
        prev=g.page_active
        for _ in range(18000):
            m.run_ticks(4096)
            assert not g.fifo_error
            if prev!=g.page_active:
                break
        else:
            raise AssertionError(serial.text()[-200:])
        page=g.display_frame()
        if name:
            print(name,len(data),'bytes',len(set(page)),'colors',(_+1)*4096,'ticks')
        assert len(set(page))>=16 and page[232*640+320]!=1
        for y in range(92,373):
            assert 1 not in page[y*640+272:y*640+368]
        if name:
            (DEST/(name+'.bin')).write_bytes(data)
            (DEST/(name+'.rgb')).write_bytes(page)
            render_graphics(page).save(DEST/(name+'.png'))
        data.clear()
        return page

    def press(code):
        assert m.cpu.alt_hl>>8==0xfd
        for value in (code,0xf0,code):
            scan(m,value)

    a=frame('ball')
    b=frame('spin')
    assert b!=a
    c=frame('steady')
    assert c!=b
    if '--loop' in sys.argv:
        frames=[render_graphics(a),render_graphics(b),render_graphics(c)]
        for _ in range(61):
            frames.append(render_graphics(frame(None)))
        assert frame(None)==a
        frames[0].save(DEST/'rotation.gif',save_all=True,append_images=frames[1:],
                       duration=100,loop=0)
    press(0x29)
    frame('pause')
    m.run_ticks(2000000)
    assert m.cpu.halted
    press(0x31)
    frame('step')
    press(0x1d)
    tilt=frame('tilt')
    def span(page):
        return sum(p!=1 for p in page[232*640:233*640])
    press(0x4d)
    mid=frame('mid')
    press(0x4d)
    wide=frame('wide')
    assert span(tilt)>span(mid)>span(wide)
    press(0x4d)
    assert frame('native')==tilt
    press(0x2c)
    assert frame('solid')!=tilt
    press(0x2c)
    assert frame('decal')==tilt
    press(0x15)
    m.run_ticks(2000000)
    assert not g.mode_active
    print('BALL PASS')


def edges():
    # Two squares split on the pixel-center diagonal. Reverse draw order
    # to catch double coverage as well as holes. Include a culled triangle.
    cmds=bytearray([3,0,1,0,0])
    page=bytearray([1])*307200
    for x,y,n in [(0,0,17),(101,95,77),(623,463,17)]:
        a=(x,y); b=(x+n,y); c=(x+n,y+n); d=(x,y+n)
        pair=[(a,b,c,252),(a,c,d,31)]
        if x==101:
            pair.reverse()
        for u,v,w,col in pair+[(a,c,b,224),(a,a,d,224)]:
            cmds.extend(pack('<BB6HB',39,2,*u,*v,*w,col))
        for j in range(n):
            for i in range(n):
                page[(y+j)*640+x+i]=252 if i>=j else 31
    (DEST/'edges.bin').write_bytes(cmds)
    (DEST/'edges.rgb').write_bytes(page)
    # Asymmetric texels and both halves of a quad, spanning unaligned words.
    cmds=bytearray([3,0,1,0,0])
    page=bytearray([1])*307200
    for i in range(256):
        cmds.extend([0x29,0,i,i,0])
    cmds.extend(pack('<BB6HB',0x28,2,7,9,55,9,7,57,33))
    cmds.extend(pack('<BB6HB',0x2a,2,55,57,7,57,55,9,33))
    for y in range(48):
        for x in range(48):
            page[(y+9)*640+x+7]=(y//3*16+x//3) or 33
    (DEST/'quad.bin').write_bytes(cmds)
    (DEST/'quad.rgb').write_bytes(page)


if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    edges()
    with tempfile.TemporaryDirectory(dir=DEST) as tmp:
        root=Path(tmp)
        (root/'BIN').mkdir()
        for name in ('OS.BIN','SHELL.BIN'):
            shutil.copyfile(BIN/name,root/name)
        shutil.copyfile(DEST/'BALL.ZE',root/'BIN/BALL.ZE')
        build(str(root),str(DEST/'cf.img'))
    m=Machine(rom=read_rom(),cf_image=(DEST/'cf.img').read_bytes())
    try:
        verify(m)
    finally:
        m.close()
