"""Drive the real Z80 program across both 64-cell seams and check the GPU cache."""
from pathlib import Path
from struct import unpack_from
import tempfile

import run_voxel as game


def exercise(m, serial, output):
    gpu = m.gpu
    execute = gpu._execute
    poses = []
    writes = []

    def trace(kind, args):
        if kind == 'VOX':
            poses.append(args)
            return  # shade only the landmark frames during this long walk
        if kind == 'VOXSET':
            writes.append(args)
        execute(kind, args)

    gpu._execute = trace

    def press(key):
        before = bytes(gpu.voxels)
        writes.clear()
        prev = gpu.page_active
        serial.push(key)
        for _ in range(350):
            m.run_ticks(4096)
            if gpu.page_active != prev:
                break
        assert gpu.page_active != prev and gpu.cmd_done and not gpu.fifo_error
        assert m.cpu.alt_hl == 0xfd00
        if writes:
            changed = {i for i in range(2048) if before[i] != gpu.voxels[i]}
            assert len(changed) == len(writes)
            assert changed == {xy+z*256 for xy,z,_ in writes}
        else:
            assert before == gpu.voxels
        return unpack_from('<HHB', poses[-1])

    def circuit(key, axis, start):
        # The camera moves backwards four local cells when the window moves.
        origin = start
        first = bytes(gpu.voxels)
        distance = 0
        updates = []
        for step in range(256):
            old = bytes(gpu.voxels)
            pos = press(key)
            assert pos[2] == 40, pos
            delta = pos[axis]-origin
            assert delta in (64, 64-1024), (key, step, pos)
            origin = pos[axis]
            distance += delta
            if delta < 0:
                distance += 1024
                updates.append(len(writes))
                # Compare the 12-cell overlap including all eight layers.
                stride = 16 if axis else 1
                for i, new in enumerate(gpu.voxels):
                    if (i//stride)&15 < 12:
                        assert new == old[i+4*stride], (key,step,i)
            if key == b'w' and step == 41:
                execute('VOX', poses[-1])
                game.render_graphics(gpu.pages[1-gpu.page_active]).save(output/'trail.png')
        assert len(updates)==16 and distance==64*256
        assert first == gpu.voxels and origin == start
        print(key, '64 cells, 16 shifts; min/max updates:', min(updates), max(updates))

    # Place a brick, leave the area and return via the opposite edge.
    press(b'g')
    assert gpu.voxels[512+11*16+8] == 5
    circuit(b'd', 0, 2176)
    press(b'f')
    assert not gpu.voxels[512+11*16+8]
    for _ in range(4):
        press(b'a')
    circuit(b'w', 1, 2176)
    serial.push(b'q')
    m.run_ticks(3_000_000)
    assert not gpu.mode_active and serial.text().rstrip().endswith('/>')


if __name__ == '__main__':
    out = game.OUT
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        game.OUT = Path(tmp)
        m,b = game.boot()
        try:
            initial = bytes(m.gpu.voxels)
            exercise(m,b,out)
        finally:
            m.close()
        for seed in (2073, 42):
            m,b = game.boot(seed)
            try:
                assert (initial == m.gpu.voxels) == (seed == 2073)
            finally:
                m.close()
    print('PASS: world wrap, edit persistence, deltas, terrain seeds')