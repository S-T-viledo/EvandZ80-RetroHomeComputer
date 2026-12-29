"""Boot PIXEL3.ZE in a private CF image and inspect displayed frames."""
import shutil
import tempfile
import re
from pathlib import Path

from run_voxel import BIN, ROOT, OUT, read_rom, Machine, ScriptedBackend, build, render_graphics

from pixel_cards import test_card, LargeCard

DEST = ROOT / 'Tang-nano-20k(FPGA gpu)/impl/desk'


def check_world(page, staging, x, y, cam, score):
    """Repaint world space without using the ring or either page's history."""
    first, bottom = 112, 418
    ref = bytearray([39]) * ((bottom-first)*640)

    def box(left, top, width, end, color):
        a, b = max(0, left-cam), min(640, left+width-cam)
        if b > a:
            row = bytes([color])*(b-a)
            for line in range(top-first, end-first):
                ref[line*640+a:line*640+b] = row

    def sprite(left, top, offset):
        for i in range(576):
            u = left-cam+i%24
            if 0 <= u < 640 and staging[offset+i]:
                ref[(top-first+i//24)*640+u] = staging[offset+i]

    box(cam,374,640,398,71)
    box(cam,398,640,bottom,107)
    for a in range(0,2304,64):
        sy = 124+((a%640)//2)%101
        box(a,sy,4,sy+2,151)
    heights = [384,332,292,352,304,256,316,272]
    for i, top in enumerate(heights):
        box(288*i, top, 224, bottom, 34)
        box(288*i, top, 224, top+13, 18)
        box(288*i, top, 224, top+5, 252 if i==4 else 127)
        box(288*i, top+16, 224, top+19, 71)
        for u in range(0,224,16):
            box(288*i+u, top+24, 4, top+31, 79 if u&16 else 249)
        if i >= score:
            sprite(288*i+100, top-44, 576)
    box(2200, 176, 4, 272, 33)
    box(2204, 176, 40, 202, 233)
    grounded = any(i*288-24<x<i*288+224 and y+24==t for i,t in enumerate(heights))
    sprite(x, y, (1152 if x&16 else 0) if grounded else 1728)
    actual = page[first*640:bottom*640]
    if actual != ref:
        i = next(i for i, c in enumerate(actual) if c != ref[i])
        raise AssertionError((x, y, cam, i%640, first+i//640, actual[i], ref[i]))


def verify(m):
    serial = ScriptedBackend()
    m.set_serial_backend(serial)
    m.run_ticks(14_000_000)
    gpu = m.gpu
    gpu.mount_sd(test_card())
    # Match the normal ASCII bank used by blit_engine.
    rom = (DEST.parent.parent / 'rtl/font_rom_8x16.v').read_text()
    rows = [int(v, 16) for v in re.findall(r"font_normal\[\d+\] = 8'h(..)", rom)]
    assert len(rows) == 2304
    gpu._font = {32+i: rows[i*16:i*16+16] for i in range(95)}
    push = gpu._push_fifo_byte
    commands = bytearray()

    def trace(value):
        commands.append(value)
        push(value)

    gpu._push_fifo_byte = trace
    serial.push_line('RUN /BIN/PIXEL3.ZE')

    def frame(key=b'', name=None):
        prev = gpu.page_active
        if key:
            serial.push(key)
        for i in range(20000 if name == 'desk' else 3000):
            m.run_ticks(4096)
            assert not gpu.fifo_error and not gpu.engine_err, commands[-30:]
            if gpu.page_active != prev:
                break
        else:
            raise AssertionError((key, name, serial.text()[-300:], len(commands)))
        page = gpu.display_frame()
        if name:
            render_graphics(page).save(DEST / (name + '.png'))
            # 11h is consumed locally by host_bus_interface, before the FIFO.
            raw = bytearray()
            pos = 0
            while pos < len(commands):
                end = pos+5*(1+commands[pos+1])
                if commands[pos] != 17:
                    raw.extend(commands[pos:end])
                pos = end
            (DEST / (name + '.bin')).write_bytes(raw)
            (DEST / (name + '.rgb')).write_bytes(gpu.pages[gpu.page_active])
            print(name, len(commands), 'FIFO bytes, ~', (i+1)*4096, 'T-states')
        commands.clear()
        return page

    desk = frame(name='desk')
    cf = frame(b'f','cf')
    frame(b'\r','bin')
    frame(b'\r','info')
    frame(b'\r')
    frame(b'\x18','page2')
    frame(b'\x08')
    sd = frame(b'2','sd')
    for value in (b'282752', b'167116800', b'8388608', b'614400', b'307200', b'README.TXT'):
        assert value in (DEST/'sd.bin').read_bytes(), value
    child = frame(b'\r','pictures')
    assert b'FOREST.565' in (DEST/'pictures.bin').read_bytes()
    assert frame(b'\x08') == sd
    gpu.mount_sd(LargeCard())
    assert frame(b'r') == sd
    assert frame(b'\r') == child
    gpu.mount_sd(b'')
    frame(b'r','unavailable')
    assert b'SD unavailable' in (DEST/'unavailable.bin').read_bytes()
    assert frame(b'1') == cf
    assert frame(b'q') == desk
    assert frame(b't', 'raised') != desk
    assert frame(b't') == desk
    frame(b'\x15')
    frame(b'\x14')
    moved = frame(b'\x15', 'moved')
    assert moved != desk
    assert gpu.curs_enable and gpu.curs_x == 288
    chart = frame(b'c', 'clip')
    assert frame() == chart
    # Reconstruct the patterned viewport independently of the host clipper.
    viewport = bytearray(bytes([14]*20+[18]*20)*10*256)
    sprites = [(309, 226)]
    for i in range(5):
        sprites.extend([(101+4*i, 140+40*i), (499+4*i, 140+40*i),
                        (176+64*i, 93+4*i), (176+64*i, 347+4*i)])
    for left, top in sprites:
        for i, color in enumerate(gpu.staging[:576]):
            u, v = left+i%24-120, top+i//24-112
            if color and 0 <= u < 400 and 0 <= v < 256:
                viewport[v*400+u] = color
    for y in range(256):
        start = (112+y)*640
        assert chart[start:start+640] == bytes([33])*120 + viewport[y*400:y*400+400] + bytes([33])*120
    assert frame(b'\x14')[:4] == chart[636:640]
    assert frame(b'\x11')[:4] == chart[-4:]
    assert frame(b'r') == chart
    assert frame(b'q') == moved
    frame(b'l', 'legacy')
    assert frame(b'q') == moved
    game = frame(b'g', 'start')
    assert game[360*640+40] == 39 and game[360*640+50] == 252
    frame(b'd')
    for _ in range(60):
        if frame()[360*640+50] == 252:
            break
    else:
        raise AssertionError('fall did not reset level')
    assert frame(b'r') == game
    height, velocity, score, launch = 360, 0, 0, -1
    for x in range(48, 2185, 8):
        jump = (x - 176) % 288 == 0
        page = frame(b'd' if x == 48 else b' ' if jump else b'',
                     {48:'run', 248:'jump', 2184:'finish'}.get(x))
        cam = max(0,min(1664,x-224))
        assert gpu.origins[gpu.page_active] == (cam % 640, 0)
        floor = [384,332,292,352,304,256,316,272][x//288]-24
        if jump:
            # SIO can arrive just after the nonblocking poll within a 4096-T batch.
            launch = x if page[(height-20)*640+x-cam+10] == 252 else x+8
        velocity = -20 if x == launch else velocity+2
        height = min(floor, height+velocity)
        if height == floor:
            velocity = 0
        if x%288 == 80:
            score += 1
        if x < 2184:
            check_world(page, gpu.staging, x, height, cam, score)
    assert page[128*640+296] == 33
    for y, bits in enumerate(gpu._font[ord('8')]):
        row = (136+y)*640+360
        assert page[row:row+8] == bytes(252 if bits & (128 >> x) else 33 for x in range(8))
    assert frame(b'r') == game
    # Jump four gaps, then run off the gold checkpoint platform.
    for x in range(48, 1361, 8):
        jump = (x-176) % 288 == 0 and x < 1152
        frame(b'd' if x == 48 else b' ' if jump else b'')
    for _ in range(32):
        respawn = frame()
        if gpu.origins[gpu.page_active] == (328,0):
            assert respawn[280*640+234] == 252
            break
    else:
        raise AssertionError('checkpoint missed')
    assert frame(b'r') == game
    # Reverse the camera while the first gap is still under the player.
    frame(b'd')
    for _ in range(15):
        frame()
    frame(b' ')
    for _ in range(8):
        frame()
    assert gpu.origins[gpu.page_active][0] > 0
    frame(b'a')
    for _ in range(10):
        frame()
    assert gpu.origins[gpu.page_active][0] == 0
    # A running level may already be painting when the reset byte arrives.
    if frame(b'r') != game:
        assert frame() == game
    assert frame(b'q') == moved
    frame(b'b')
    for i in range(99):
        frame(name={20:'old',70:'new'}.get(i))
    frame(name='fps')
    assert frame(b'x') == moved
    serial.push(b'q')
    m.run_ticks(2_000_000)
    assert not gpu.mode_active
    print('PIXEL PASS')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DEST) as tmp:
        root = Path(tmp)
        (root / 'BIN').mkdir()
        for name in ('OS.BIN', 'SHELL.BIN'):
            shutil.copyfile(BIN / name, root / name)
        shutil.copyfile(DEST / 'PIXEL3.ZE', root / 'BIN/PIXEL3.ZE')
        for app in ('BASIC','ASM','EDIT','C80','VOXEL','SKY','HELLO','SUDOKU','GTEST','IME'):
            shutil.copyfile(BIN / (app+'.ZE'), root / 'BIN' / (app+'.ZE'))
        build(str(root), str(DEST / 'cf.img'))
    m = Machine(rom=read_rom(), cf_image=(DEST / 'cf.img').read_bytes())
    try:
        verify(m)
    finally:
        m.close()


if __name__ == '__main__':
    main()
