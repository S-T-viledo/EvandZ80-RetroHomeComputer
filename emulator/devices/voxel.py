"""Integer reference model of the HDMI GPU's voxel_frame.v, not game logic."""
from struct import unpack
from . import raster


def _texel(mat, s, t, face):
    grain = ((s ^ ((t >> 1) | ((t & 1) << 2))) + (s & t)) & 7
    if mat == 1:
        c = 0x9C if grain == 0 else 0x78 if grain < 4 else 0x54
    elif mat == 2:
        c = 0x69 if t == 0 or s == 0 else 0xB6 if grain < 3 else 0x92
    elif mat == 3:
        c = 0x68 if s in (1, 6) or grain == 0 else 0xAD
    elif mat == 4:
        c = 0x78 if grain < 2 else 0x34 if grain < 5 else 0x2C
    elif mat == 5:
        c = 0xDA if t % 4 == 0 or s == (t & 4) else 0xC8
    elif mat == 6:
        return 0xFF if s == t or s + t == 7 else 0x1F
    else:
        c = 0xFE if grain < 2 else 0xF5
    if face == 1 and c & 0xE0:
        c -= 32
    if face != 2 and c & 0x1C:
        c -= 4
    return c


def _trace(cells, px, py, pz, dx, dy, dz, sky):
    """Grid DDA. Origin and distances to planes are in 1/256 blocks."""
    x, y, z = px >> 8, py >> 8, pz >> 8
    sx, sy, sz = (1 if d >= 0 else -1 for d in (dx, dy, dz))
    ax, ay, az = abs(dx), abs(dy), abs(dz)
    tx = 256 - (px & 255) if sx > 0 else px & 255
    ty = 256 - (py & 255) if sy > 0 else py & 255
    tz = 256 - (pz & 255) if sz > 0 else pz & 255
    if not (ax or ay or az):
        return sky
    while True:
        # Compare times by cross multiplication; advance ALL tied axes.
        xy, xz, yz = tx*ay - ty*ax, tx*az - tz*ax, ty*az - tz*ay
        mx = ax and xy <= 0 and xz <= 0
        my = ay and xy >= 0 and yz <= 0
        mz = az and xz >= 0 and yz >= 0
        if mx:
            x += sx
        if my:
            y += sy
        if mz:
            z += sz
        if not (0 <= x < 16 and 0 <= y < 16 and 0 <= z < 8):
            return sky
        mat = cells[z*256 + y*16 + x]
        if mat:
            # Evaluate the exact intersection in world space. Clamp to the
            # entered cell for negative-going rays on a shared edge.
            if mz:
                face, t, speed = 2, tz, az
            elif mx:
                face, t, speed = 1, tx, ax
            else:
                face, t, speed = 0, ty, ay
            pu, du, cu = (py, dy, y) if face == 1 else (px, dx, x)
            pv, dv, cv = (py, dy, y) if face == 2 else (pz, dz, z)
            u = min(7, (pu + du*t//speed - 256*cu) >> 5)
            v = min(7, (pv + dv*t//speed - 256*cv) >> 5)
            return _texel(mat, u, v if face == 2 else 7-v, face)
        if mx:
            tx += 256
        if my:
            ty += 256
        if mz:
            tz += 256


_LUT = bytes(_texel(m, u, v, f) for m in range(8) for f in range(3)
             for v in range(8) for u in range(8))


def render_voxels(page, cells, params):
    if raster.native and isinstance(cells, bytearray):
        raster.native.voxel(raster.buffer(page, 307200), raster.buffer(cells, 2048),
                            _LUT, raster.Params(*unpack('<HHB8b', params)))
        return
    px, py, pz, fx, fy, fz, rx, ry, ux, uy, uz = unpack('<HHB8b', params)
    for row in range(240):
        vertical = 120 - row
        dz = 256 * fz + vertical * uz
        sky = 0x6F if dz < -32 else 0xBB if dz < 3040 else 0x77 if dz < 7008 else 0x4F
        line = bytearray()
        for col in range(320):
            dx = 256 * fx + (col - 160) * rx + vertical * ux
            dy = 256 * fy + (col - 160) * ry + vertical * uy
            color = _trace(cells, px, py, pz << 4, dx, dy, dz, sky)
            line.extend((color, color))
        page[row * 1280:(row + 1) * 1280] = line * 2