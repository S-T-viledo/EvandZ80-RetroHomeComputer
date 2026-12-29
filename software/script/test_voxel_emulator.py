"""SIO integration checks and replay vectors for tb_voxel.v (run_voxel.py --test)."""
from struct import unpack


def verify(m, serial, out):
    from emulator.ui.screen import render_graphics
    gpu = m.gpu
    execute = gpu._execute
    poses = []

    def trace(kind, args):
        execute(kind, args)
        if kind == 'VOX':
            poses.append(args)
            if len(poses) == 2:
                # The hidden page before crosshair/HUD. Replay the complete
                # material RAM then the exact tilted camera sent by the Z80.
                commands = bytearray()
                for i, mat in enumerate(gpu.voxels):
                    commands.extend((0x25, 0, i & 255, i >> 8, mat))
                commands.extend(b'\x26\x02' + args)
                (out / 'cmds.bin').write_bytes(commands)
                (out / 'frame.bin').write_bytes(gpu.pages[1 - gpu.page_active])

    def send(key):
        prev = gpu.page_active
        serial.push(key)
        for _ in range(300):
            # A single peripheral batch: don't enter the next airborne
            # frame before inspecting the page that just flipped.
            m.run_ticks(4096)
            if prev != gpu.page_active or gpu.fifo_error:
                break
        assert gpu.mode_active and not gpu.fifo_error and gpu.cmd_done, serial.text()[-200:]
        assert prev != gpu.page_active, key
        return unpack('<HHB8b', poses[-1])

    gpu._execute = trace
    initial = bytes(gpu.pages[gpu.page_active])
    assert len(set(initial)) > 12 and {0,1,2,5,6,7} <= set(gpu.voxels)
    render_graphics(initial).save(out / 'sunwell.png')
    assert send(b'\x13')[3] > 0                  # right
    assert send(b'\x11')[5] > 0                  # up
    assert send(b'\x1b[D')[3] == 0               # ANSI left
    assert send(b'\x1b[B')[5] == 0               # ANSI down
    assert gpu.pages[gpu.page_active] == initial
    assert send(b'\x12')[5] < 0 and send(b'\x1b[A')[5] == 0
    assert send(b'\x14')[3] < 0 and send(b'\x1b[C')[3] == 0
    assert send(b'A')[0] == 2112 and send(b'd')[0] == 2176
    assert send(b'w')[1] == 2176+64 and send(b'S')[1] == 2176
    assert gpu.pages[gpu.page_active] == initial
    send(b'3')
    send(b'g')
    assert gpu.voxels[512 + 11*16 + 8] == 3
    send(b'f')
    assert gpu.voxels[512 + 11*16 + 8] == 0
    send(b'f')
    assert gpu.voxels[512 + 12*16 + 8] == 0
    for _ in range(15):
        pos = send(b'w')
    assert pos[1] == 7*256 + 192, pos  # shifted 4 cells; pedestal blocks feet

    # The kernel tick must advance even while polling. Send a second space
    # in the air (no double jump), then move onto the cleared pedestal.
    begin = len(poses)
    assert send(b' ')[2] > 40
    serial.push(b' ')
    moved = False
    for _ in range(200):
        m.run_ticks(50_000)
        if not moved and poses[-1][4] >= 56:
            serial.push(b'ww')
            moved = True
        if moved and m.cpu.halted and gpu.cmd_done:
            break
    heights = [p[4] for p in poses[begin:]]
    assert moved and max(heights) == 61 and heights[-1] == 56, heights
    assert unpack('<H', poses[-1][2:4])[0] == 8*256+64
    render_graphics(gpu.pages[gpu.page_active]).save(out / 'pedestal.png')
    serial.push(b'ss')
    for _ in range(120):
        m.run_ticks(50_000)
        if poses[-1][4] == 40 and m.cpu.halted:
            break
    assert poses[-1][4] == 40 and m.cpu.halted, poses[-1]
    assert not gpu.fifo_error
    # One warm-up, 32 timed flips, then a separate result frame. Decode
    # the visible pixels, not the application's internal text buffer.
    from emulator.devices.font import FONT
    import re

    def panel():
        page = gpu.pages[gpu.page_active]
        return b''.join(page[y*640+12:y*640+124] for y in range(12, 36))

    before = len(poses)
    console = serial.text()
    serial.push(b'b')
    m.run_ticks(12_000_000)
    assert len(poses) == before+34 and poses[-1] == poses[-2] == poses[before]
    assert serial.text() == console and gpu.cmd_done and not gpu.fifo_error
    result = panel()
    assert set(result) == {0, 255}
    glyphs = {bytes(FONT[ord(c)]): c for c in 'AVG FPS0123456789.'}
    label = ''
    for x in range(8, 104, 8):
        rows = bytes(sum((result[y*112+x+j] & 1) << (7-j) for j in range(8))
                     for y in range(4, 20))
        label += glyphs[rows]
    assert re.fullmatch(r'AVG [ 0-9][0-9]\.[0-9] FPS', label), label
    assert float(label[4:8]) > 0
    render_graphics(gpu.pages[gpu.page_active]).save(out / 'fps.png')
    send(b's')
    assert panel() == result
    assert send(b' ')[2] > 40 and panel() == result
    serial.push(b'q')
    m.run_ticks(3_000_000)
    assert not gpu.mode_active and serial.text().rstrip().endswith('/>'), serial.text()[-200:]
    print('PASS: boot, texture, PS/2 codes, ANSI, WASD, build/dig, collision, jump, landing, fall, FPS HUD, exit')
    print('Preview and RTL vectors:', out)