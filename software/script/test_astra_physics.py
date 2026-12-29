"""Repeatable slope and rolling tests against the compiled Z80 game."""
from run_astra import boot, OUT, render_graphics, advance_frame
import struct
import time


def verify(m, serial, mouse):
    # Identify the app's runtime arrays using two known, settled Claude balls.
    # Only the paused test machine is modified. No test hooks in ASTRA.ZE.
    for dx in (-27, 54):
        mouse.move(dx, 0, 1)
        m.run_ticks(900000)
        mouse.move(0, 0, 0)
        m.run_ticks(15000000)
    ram = m.bus.ram
    marker = struct.pack('<hh', 117*8, 171*8)
    # Resting anchors can repeat the marker. Validate the array layout below.
    base = bytes(ram).find(marker)
    assert base >= 0
    stride = 72*2

    def write(offset, values):
        data = struct.pack('<'+'h'*len(values), *values)
        for n, c in enumerate(data):
            ram[base+offset+n] = c

    def read(offset, n=1):
        return struct.unpack_from('<'+'h'*n, bytes(ram), base+offset)

    count = 9*stride+4
    assert read(stride, 2) == (3552, 3552)
    assert read(4*stride, 2) == (2, 2)
    assert read(count, 2) == (2, 171)

    def ball(x, y, level, r, awake=0, vx=0):
        return x*8, y*8, vx, 0, level, r, awake

    def load(rows):
        serial.push(b'p')
        m.run_ticks(2000000)
        for i, values in enumerate(zip(*rows)):
            write(i*stride, values)
        write(7*stride, [2, 1])  # redraw both HUD pages and start simulation
        write(7*stride+4, [0]*len(rows))
        write(8*stride+4, [3 if r[1] == (464-r[5])*8 else 0 for r in rows])
        write(count, [len(rows)])
        serial.push(b'p')

    def run(name, ticks):
        page = m.gpu.page_active
        frames = []
        for t in range(ticks):
            m.run_ticks(60000)
            if m.gpu.page_active != page:
                page = m.gpu.page_active
                frames.append(t)
                if len(frames) == 2:
                    render_graphics(m.gpu.display_frame()).save(OUT/(name+'-start.png'))
        assert len(frames) > 2 and not m.gpu.fifo_error
        fps = (len(frames)-2)*122.88/(frames[-1]-frames[1])
        print(name, round(fps, 1), 'fps at 7.3728 MHz')
        render_graphics(m.gpu.display_frame()).save(OUT/(name+'.png'))

    load([ball(35,433,4,31), ball(108,444,2,20), ball(100,394,4,31,1),
          ball(152,453,0,11), ball(152,427,1,15)])
    run('slope', 520)
    assert read(count) == (4,)
    assert sorted(read(4*stride, 4)) == [0,1,2,5]
    rows = [ball(45,444,2,20,1,24)] + [
        ball(260,453-27*i,i%2,11+4*(i%2)) for i in range(8)]
    load(rows)
    run('roll', 240)
    distance = read(0)[0]/8-45
    assert 60 <= distance <= 100 and read(2*stride) == (0,)
    print('roll distance', distance, 'px')
    # Exercise the accelerated runner on the same board, without Tk.
    load(rows)
    start = time.perf_counter()
    for _ in range(32):
        page = m.gpu.page_active
        advance_frame(m,page)
        assert page != m.gpu.page_active
    print('32 frame advances in', round(time.perf_counter()-start,3), 's')

    # Mixed radii and alternating supports previously caused a permanent
    # limit cycle. Check both the internal state and the presented pixels.
    pile = []
    for row in range(3):
        for j in range(7-row):
            k = 1 + j%2 + 2*(row%2)
            r = [11,15,20,25,31][k]
            pile.append(ball(22+40*j+20*row,464-r-53*row,k,r,1))
    load(pile)
    for tick in range(100):
        m.run_ticks(3000000)
        n = read(count)[0]
        if not any(read(6*stride,n)):
            break
    print('pile', n, 'balls, awake', sum(read(6*stride,n)))
    assert not any(read(6*stride,n))
    snapshot = bytes(m.gpu.pages[m.gpu.page_active])
    coords = read(0,n),read(stride,n)
    for _ in range(60):
        m.run_ticks(120000)
        assert coords == (read(0,n),read(stride,n))
        assert bytes(m.gpu.pages[m.gpu.page_active]) == snapshot
    serial.push(b' ')
    m.run_ticks(2000000)
    assert read(count)[0] == n+1 and read(6*stride,n+1)[-1]


if __name__ == '__main__':
    machine, serial, mouse = boot()
    try:
        verify(machine, serial, mouse)
    finally:
        machine.close()

