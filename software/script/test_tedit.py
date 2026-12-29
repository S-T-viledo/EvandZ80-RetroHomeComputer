from run_voxel import ROOT, BIN, read_rom, Machine, ScriptedBackend, build, render_graphics
from pathlib import Path
import tempfile, shutil

out=ROOT/'tmp/tedit'
out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=out) as d:
    root=Path(d)
    (root/'BIN').mkdir()
    for f in ['OS.BIN','SHELL.BIN']:
        shutil.copyfile(BIN/f,root/f)
    shutil.copyfile(BIN/'TEDIT.ZE',root/'BIN/TEDIT.ZE')
    big=b'0123456789'*399+b'\r\n'+b'abcdefghij'*850
    (root/'BIG.TXT').write_bytes(big)
    sample = ('TEDIT   /   编辑器使用说明\r\n\r\n'
              '  Alt     File / Option / Preference\r\n'
              '  Shift   中文拼音 / English\r\n'
              '  F2      保存文件        F3   打开文件\r\n'
              '  F4      新建文件        F5   另存为\r\n\r\n'
              '  Option > Select text     选择文本\r\n'
              '  Option > Copy            复制\r\n'
              '  Option > Cut             剪切\r\n'
              '  Option > Paste           粘贴\r\n\r\n'
              '  PgUp / PgDn   向上翻页 / 向下翻页\r\n').encode('gb2312')
    sample += b'\r\n' * 10 + b'Second page\r\n' + b'Line\r\n'*28
    (root/'NOTES.TXT').write_bytes(sample)
    build(str(root),str(out/'cf.img'))
m=Machine(rom=read_rom(),cf_image=(out/'cf.img').read_bytes())
from emulator.devices.ps2 import PS2
ps=PS2(m)
b=ScriptedBackend()
m.set_serial_backend(b)
def run(n):
    m.run_ticks(n*1000000)
def snap(s):
    render_graphics(m.gpu.pages[m.gpu.page_active]).save(out/(s+'.png'))
def feed(data):
    for c in data:
        b.push(bytes([c]))
        run(3)
run(14)
b.push_line('RUN /BIN/TEDIT.ZE')
run(100)
assert 'RUN /BIN/TEDIT.ZE' in b.text()
snap('boot')
feed(b'ABC\x1ani hao \x1a')
ps.key('Alt_L',True)
run(4)
ps.key('Alt_L',False)
run(2)
m.pio.ps2=None
snap('menu')
assert m.gpu.pages[m.gpu.page_active][4*640+12]==0
feed(b'\x1b\x1eA.TXT\r')
run(15)
snap('save')
feed(b'!\x1e')
run(20)
snap('overwrite')

def readfile(entry):
    import struct
    image=m.cf._media
    root=258*512
    i=next(i for i in range(root,root+16384,32) if image[i:i+11]==entry)
    cluster,n=struct.unpack_from('<HI',image,i+26)
    data=bytearray()
    while len(data)<n:
        assert 2<=cluster<0xfff8
        off=root+16384+(cluster-2)*4096
        data+=image[off:off+4096]
        cluster=struct.unpack_from('<H',image,1024+cluster*2)[0]
    return data[:n]
assert readfile(b'A       TXT')==b'ABC\xc4\xe3\xba\xc3!'
print('overwrite OK')
option=b'\x1b\x13'
# Start between B and C in ABC你好!, extend over C你, then shrink and
# re-extend. Check the solid highlight across the two rows below each
# glyph. Exclude the underline at the current caret position.
feed(b'\x15\x13\x13'+option)
snap('option')
feed(b'\r')
def check_selection(cells, caret):
    page=m.gpu.pages[m.gpu.page_active]
    actual=[i for i in range(8) if page[41*640+12+i*8]==255]
    assert actual==sorted(set(cells+[caret])), (actual,cells,caret)
check_selection([],2)
feed(b'\x13\x13')
snap('middle')
check_selection([2,3,4],5)
feed(b'\x14')
check_selection([2],3)
feed(b'\x13'+option+b'\x12\r')
# Paste at end, then select the original C你 backwards and cut.
feed(b'\x16'+option+b'\x12'*3+b'\r')
feed(b'\x15'+b'\x13'*4+option+b'\r\x14\x14')
check_selection([2,3,4],2)
feed(option+b'\x12'*2+b'\r\x1fMID.TXT\r')
run(12)
assert readfile(b'MID     TXT')=='AB好!C你'.encode('gb2312')
print('middle selection OK')
feed(b'\x1cBIG.TXT\r')
run(35)
snap('big')
feed(b'\x18')
run(12)
feed(b'\x18')
run(45)
snap('next')
feed(b'Z\x1e')
run(85)
snap('stream')
feed(b'\x15')
run(10)
segment=bytes(m.gpu.pages[m.gpu.page_active])[:640*456]
saved=readfile(b'BIG     TXT')
assert saved==big[:3992]+b'Z'+big[3992:], (len(saved),saved.find(b'Z'))
print('stream OK')
feed(b'\x17')
run(95)
snap('back')
assert bytes(m.gpu.pages[m.gpu.page_active])[:640*456] != segment
feed(b'\x18')
run(65)
feed(b'\x18')
run(50)
snap('forward')
assert bytes(m.gpu.pages[m.gpu.page_active])[:640*456] == segment

# Mark A and B, copy, paste at end, then cut the first A.
feed(b'\x1dABC\x15')
feed(option+b'\r\x13\x13'+option+b'\x12\r\x16')
feed(option+b'\x12'*3+b'\r\x15')
feed(option+b'\r\x13'+option+b'\x12'*2+b'\r')
feed(b'\x1fCLIP.TXT\r')
run(12)
snap('clip')
assert readfile(b'CLIP    TXT')==b'BCAB'
feed(b'\x1b\x14\r')
snap('colors')
assert m.gpu.pages[m.gpu.page_active][4*640+170]==3
feed(b'\x11\r\x1b\x1cNOTES.TXT\r')
run(20)
snap('notes')
assert readfile(b'NOTES   TXT')==sample
first=bytes(m.gpu.pages[m.gpu.page_active])
feed(b'\x18')
run(12)
snap('page')
assert bytes(m.gpu.pages[m.gpu.page_active]) != first
feed(b'\x17')
run(18)
assert bytes(m.gpu.pages[m.gpu.page_active]) == first
feed(b'\x16!\x1b\x11\rn')
run(10)
snap('cancel')
assert not b.text().rstrip().endswith('/>')
assert readfile(b'NOTES   TXT')==sample
feed(b'\x1b\x11\ry')
run(8)
assert b.text().rstrip().endswith('/>')
print('clipboard, colors, paging, unsaved prompt and exit OK')
b.push_line('RUN /BIN/TEDIT.ZE NOTES.TXT')
run(115)
snap('argument')
assert bytes(m.gpu.pages[m.gpu.page_active]) == first
print('startup path OK')
m.close()

