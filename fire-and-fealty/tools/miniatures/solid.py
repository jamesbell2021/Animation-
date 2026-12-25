"""Solid shapes, described by distance: how far is this point from the surface?

A figure is a kit of parts, a part is a short list of lumps, and a lump is one of the shapes below. Lumps of a part
flow into each other like putty (`k` says how much). Parts only meet, with a hard line between them, which is what
lets a belt look strapped on instead of grown.

Everything here runs millions of times for one figure, so it is compiled by numba.
"""
import math
import numpy as np
from numba import njit, prange

# Shapes
BALL, ROD, BOX, DRUM, RING, BEND, PLATE, LOFT = range(8)
# What a lump does to the ones before it. TINT leaves the shape alone and only paints the second colour.
ADD, CUT, KEEP, TINT = range(4)
# Fine texture, pressed into the surface when the paint is baked
PLAIN, MAIL, QUILT, HAIR, CLOTH, HIDE, GRAIN, SAND, DENT, WEAVE = range(10)

EDGE = 0.0045   # half the thickness a blade is ground down to: castings are never sharp
WIDTH = 64      # numbers a lump may use
# Columns every lump has. The shape's own numbers start at OWN.
KIND, OP, K, PART, TEX, AMP, SIZE, SECOND, BX, BY, BZ, BR = range(12)
ORIGIN = 12     # 3 numbers
AXES = 15       # 9 numbers: the lump's x, y and z axes, in rows
OWN = 24


@njit(cache=True, fastmath=True, inline="always")
def _hash(x, y, z):
    h = (x * 374761393 + y * 668265263 + z * 2147483647 + 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


@njit(cache=True, fastmath=True)
def noise(x, y, z):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    ix, iy, iz = int(ix), int(iy), int(iz)
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz)
    a = _hash(ix, iy, iz) * (1 - fx) + _hash(ix + 1, iy, iz) * fx
    b = _hash(ix, iy + 1, iz) * (1 - fx) + _hash(ix + 1, iy + 1, iz) * fx
    c = _hash(ix, iy, iz + 1) * (1 - fx) + _hash(ix + 1, iy, iz + 1) * fx
    d = _hash(ix, iy + 1, iz + 1) * (1 - fx) + _hash(ix + 1, iy + 1, iz + 1) * fx
    return ((a * (1 - fy) + b * fy) * (1 - fz) + (c * (1 - fy) + d * fy) * fz) * 2 - 1


@njit(cache=True, fastmath=True)
def pebbles(x, y, z):
    """Rounded lumps packed at random: 1 on top of one, 0 in the cracks."""
    ix, iy, iz = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
    best = 9.0
    for i in range(-1, 2):
        for j in range(-1, 2):
            for k in range(-1, 2):
                cx, cy, cz = ix + i, iy + j, iz + k
                dx = cx + 0.5 + 0.4 * (_hash(cx, cy, cz) * 2 - 1) - x
                dy = cy + 0.5 + 0.4 * (_hash(cx + 57, cy, cz) * 2 - 1) - y
                dz = cz + 0.5 + 0.4 * (_hash(cx, cy + 91, cz) * 2 - 1) - z
                r = 0.55 + 0.45 * _hash(cx + 13, cy + 7, cz + 3)
                best = min(best, (dx * dx + dy * dy + dz * dz) / (r * r))
    return max(0.0, 1.0 - best)


@njit(cache=True, fastmath=True)
def texture(kind, u, v, size, x, y, z):
    """How far the surface stands out here, from -1 to 1. u runs round the lump and v along it."""
    if kind == MAIL:        # rows of rings, each row leaning the other way
        row = math.floor(v / size)
        t = v / size - row
        lean = 1.0 if row % 2 == 0 else -1.0
        s = u / (size * 0.72) + lean * 0.3 * math.sin(math.pi * t)
        return math.sin(math.pi * t) ** 0.6 * (1.15 + 0.85 * math.cos(2 * math.pi * s)) - 1.0
    if kind == QUILT:       # stuffed tubes, stitched down now and then
        a = abs(math.sin(math.pi * u / size))
        b = abs(math.sin(math.pi * v / size / 2.6))
        return (a ** 0.5) * 1.5 - 1 + 0.5 * b ** 0.35
    if kind == HAIR:        # strands
        w = 0.5 * noise(x * 11, y * 11, z * 11)
        a = abs(math.sin(math.pi * (u / size + w)))
        return a * 1.6 - 1.0 + 0.3 * noise(u / size * 2.3, v * 6, 3.1)
    if kind == CLOTH:
        return noise(x * 9 / size, y * 5 / size, z * 9 / size) * 0.7 + noise(x * 21 / size, y * 13 / size, z * 21 / size) * 0.3
    if kind == HIDE:
        return noise(x / size, y / size, z / size) * 0.6 + noise(x * 2.7 / size, y * 2.7 / size, z * 2.7 / size) * 0.4
    if kind == GRAIN:
        a = noise(u / size, v / size * 0.09, 1.7) + 0.5 * noise(u / size * 2.3, v / size * 0.2, 5.1)
        return 1.0 - 2.2 * abs(a)
    if kind == SAND:
        return pebbles(x / size, y / size, z / size) * 1.6 - 0.5 + 0.5 * pebbles(x * 2.3 / size, y * 2.3 / size, z * 2.3 / size)
    if kind == DENT:        # hammered plate
        return noise(x / size, y / size, z / size)
    if kind == WEAVE:       # plaited straw or wicker
        a, b = u / size, v / size * 0.7
        return math.sin(math.pi * a) * math.sin(math.pi * b) + 0.4 * noise(a * 3, b * 3, 0.5)
    return 0.0


@njit(cache=True, fastmath=True, inline="always")
def _seg2(px, py, ax, ay, bx, by):
    ex, ey = bx - ax, by - ay
    t = ((px - ax) * ex + (py - ay) * ey) / (ex * ex + ey * ey + 1e-12)
    t = min(1.0, max(0.0, t))
    dx, dy = px - ax - ex * t, py - ay - ey * t
    return dx * dx + dy * dy


@njit(cache=True, fastmath=True)
def shape(L, pool, px, py, pz):
    """Distance from one lump, and where on it: (d, u, v)."""
    kind = int(L[KIND])
    dx, dy, dz = px - L[ORIGIN], py - L[ORIGIN + 1], pz - L[ORIGIN + 2]
    x = dx * L[AXES] + dy * L[AXES + 1] + dz * L[AXES + 2]
    y = dx * L[AXES + 3] + dy * L[AXES + 4] + dz * L[AXES + 5]
    z = dx * L[AXES + 6] + dy * L[AXES + 7] + dz * L[AXES + 8]
    o = OWN
    if kind == BALL:
        rx, ry, rz = L[o], L[o + 1], L[o + 2]
        k0 = math.sqrt((x / rx) ** 2 + (y / ry) ** 2 + (z / rz) ** 2)
        k1 = math.sqrt((x / rx ** 2) ** 2 + (y / ry ** 2) ** 2 + (z / rz ** 2) ** 2)
        d = k0 * (k0 - 1.0) / k1 if k1 > 1e-9 else -min(rx, ry, rz)
        return d, math.atan2(x, z) * (rx + rz) * 0.5, y
    if kind == ROD:         # from the origin up y for h, radius r0 to r1, squashed along z
        h, r0, r1, sq = L[o], L[o + 1], L[o + 2], L[o + 3]
        qz = z / sq
        q = math.sqrt(x * x + qz * qz)
        b = (r0 - r1) / h
        a = math.sqrt(max(0.0, 1 - b * b))
        k = -q * b + y * a
        if k < 0:
            d = math.sqrt(q * q + y * y) - r0
        elif k > a * h:
            d = math.sqrt(q * q + (y - h) ** 2) - r1
        else:
            d = q * a + y * b - r0
        t = min(1.0, max(0.0, y / h))
        return d * min(1.0, sq), math.atan2(x, qz) * (r0 + (r1 - r0) * t), y
    if kind == BOX:         # half sizes, rounding, and how much narrower the top is
        hx, hy, hz, r, tx, tz = L[o], L[o + 1], L[o + 2], L[o + 3], L[o + 4], L[o + 5]
        t = min(1.0, max(0.0, y / hy * 0.5 + 0.5))
        sx, sz = 1 + (tx - 1) * t, 1 + (tz - 1) * t
        qx, qy, qz = abs(x) - hx * sx + r, abs(y) - hy + r, abs(z) - hz * sz + r
        d = math.sqrt(max(qx, 0.0) ** 2 + max(qy, 0.0) ** 2 + max(qz, 0.0) ** 2) + min(max(qx, qy, qz), 0.0) - r
        u = x if abs(z) / hz > abs(x) / hx else z
        return d * 0.95, u, y
    if kind == DRUM:        # along y from -h to h, radius r0 to r1, rounded rim, squashed along z
        h, r0, r1, r, sq = L[o], L[o + 1], L[o + 2], L[o + 3], L[o + 4]
        qz = z / sq
        q = math.sqrt(x * x + qz * qz)
        t = min(1.0, max(0.0, y / h * 0.5 + 0.5))
        slope = (r1 - r0) / (2 * h)
        a = (q - (r0 + (r1 - r0) * t) + r) / math.sqrt(1 + slope * slope)
        b = abs(y) - h + r
        d = min(max(a, b), 0.0) + math.sqrt(max(a, 0.0) ** 2 + max(b, 0.0) ** 2) - r
        return d * min(1.0, sq), math.atan2(x, qz) * max(r0, r1), y
    if kind == RING:        # a loop round y, possibly oval, of a thick or strap-like section
        rx, rz, r, tall = L[o], L[o + 1], L[o + 2], L[o + 3]
        k0 = math.sqrt((x / rx) ** 2 + (z / rz) ** 2)
        k1 = math.sqrt((x / rx ** 2) ** 2 + (z / rz ** 2) ** 2)
        a = k0 * (k0 - 1.0) / k1 if k1 > 1e-9 else -min(rx, rz)
        th = math.atan2(x, z) * (rx + rz) * 0.5
        b = max(0.0, abs(y) - tall)
        return math.sqrt(a * a + b * b) - r, th, y
    if kind == BEND:        # a tube along a curve from a to c, pulled towards b
        ax, ay, az, bx, by, bz, cx, cy, cz = L[o], L[o + 1], L[o + 2], L[o + 3], L[o + 4], L[o + 5], L[o + 6], L[o + 7], L[o + 8]
        r0, r1, sq = L[o + 9], L[o + 10], L[o + 11]
        best, along, run, rim = 1e9, 0.0, 0.0, 0.0
        n = 10
        qx, qy, qz = ax, ay, az
        for i in range(1, n + 1):
            t = i / n
            s = 1 - t
            wx = s * s * ax + 2 * s * t * bx + t * t * cx
            wy = s * s * ay + 2 * s * t * by + t * t * cy
            wz = s * s * az + 2 * s * t * bz + t * t * cz
            ex, ey, ez = wx - qx, wy - qy, wz - qz
            l2 = ex * ex + ey * ey + ez * ez + 1e-12
            f = min(1.0, max(0.0, ((x - qx) * ex + (y - qy) * ey + (z - qz) * ez) / l2))
            gx, gy, gz = x - qx - ex * f, y - qy - ey * f, (z - qz - ez * f) / sq
            g = math.sqrt(gx * gx + gy * gy + gz * gz) - (r0 + (r1 - r0) * (i - 1 + f) / n)
            l = math.sqrt(l2)
            if g < best:
                best, along = g, run + f * l
                # How far round the tube, measured from a direction that stays put along the curve.
                sx, sy, sz = (0.0, ez, -ey) if abs(ex) < 0.8 * l else (-ez, 0.0, ex)
                sl = math.sqrt(sx * sx + sy * sy + sz * sz) + 1e-9
                sx, sy, sz = sx / sl, sy / sl, sz / sl
                tx, ty, tz = (ey * sz - ez * sy) / l, (ez * sx - ex * sz) / l, (ex * sy - ey * sx) / l
                rim = math.atan2(gx * sx + gy * sy + gz * sz, gx * tx + gy * ty + gz * tz)
            run += l
            qx, qy, qz = wx, wy, wz
        return best * min(1.0, sq), rim * (r0 + r1) * 0.5, along
    if kind == PLATE:       # an outline cut from sheet: thick, with an edge ground to `bevel`, bent round y by `bow`
        first, n = int(L[o]), int(L[o + 1])
        thick, bevel, bow, r = L[o + 2], L[o + 3], L[o + 4], L[o + 5]
        z += bow * x * x
        best = 1e9
        inside = False
        j = n - 1
        for i in range(n):
            ax, ay = pool[first + i * 2], pool[first + i * 2 + 1]
            bx, by = pool[first + j * 2], pool[first + j * 2 + 1]
            best = min(best, _seg2(x, y, ax, ay, bx, by))
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                inside = not inside
            j = i
        flat = math.sqrt(best)
        if inside:
            flat = -flat
        half = thick * 0.5
        if bevel > 0:
            half = min(half, max(0.0, -flat) * bevel + EDGE)
        a, b = flat + r, abs(z) - half + r
        d = min(max(a, b), 0.0) + math.sqrt(max(a, 0.0) ** 2 + max(b, 0.0) ** 2) - r
        return d * (0.8 if bevel > 0 or bow != 0 else 1.0), x, y
    # LOFT: rings stacked up y, blended smoothly. Each ring is (y, rx, rz, cx, cz, fold).
    first, n = int(L[o]), int(L[o + 1])
    folds, phase, shell, r, gap0, gap1, box = L[o + 2], L[o + 3], L[o + 4], L[o + 5], L[o + 6], L[o + 7], L[o + 8]
    y0, y1 = pool[first], pool[first + (n - 1) * 6]
    t = min(y1, max(y0, y))
    i = 0
    while i < n - 2 and t > pool[first + (i + 1) * 6]:
        i += 1
    a = first + i * 6
    span = pool[a + 6] - pool[a] + 1e-9
    f = (t - pool[a]) / span
    f2, f3 = f * f, f * f * f
    h1, h2, h3, h4 = 1 - 3 * f2 + 2 * f3, 3 * f2 - 2 * f3, f - 2 * f2 + f3, f3 - f2
    e1, e2, e3, e4 = 6 * f2 - 6 * f, 6 * f - 6 * f2, 1 - 4 * f + 3 * f2, 3 * f2 - 2 * f
    val0 = val1 = val2 = val3 = val4 = 0.0
    slope = 0.0
    for c in range(1, 6):
        p0, p1 = pool[a + c], pool[a + 6 + c]
        # Slopes from the neighbours, held back so that the outline never bulges past the rings it was given.
        s = (p1 - p0) / span
        m0 = m1 = s
        if i > 0:
            q = (p0 - pool[a - 6 + c]) / (pool[a] - pool[a - 6] + 1e-9)
            m0 = 0.0 if q * s <= 0 else 2 * q * s / (q + s)
        if i < n - 2:
            q = (pool[a + 12 + c] - p1) / (pool[a + 12] - pool[a + 6] + 1e-9)
            m1 = 0.0 if q * s <= 0 else 2 * q * s / (q + s)
        val = h1 * p0 + h2 * p1 + (h3 * m0 + h4 * m1) * span
        if c <= 2:
            slope = max(slope, abs((e1 * p0 + e2 * p1) / span + e3 * m0 + e4 * m1))
        if c == 1: val0 = val
        elif c == 2: val1 = val
        elif c == 3: val2 = val
        elif c == 4: val3 = val
        else: val4 = val
    rx, rz = max(val0, 1e-3), max(val1, 1e-3)
    qx, qz = x - val2, z - val3
    ex, ez = abs(qx / rx), abs(qz / rz)
    th = math.atan2(qx / rx, qz / rz)
    if box != 2.0:      # squarer than an oval
        k0 = (ex ** box + ez ** box) ** (1.0 / box)
        d = (k0 - 1.0) * min(rx, rz) * (0.6 + 0.4 * max(ex, ez) / (k0 + 1e-9))
    else:
        k0 = math.sqrt(ex * ex + ez * ez)
        k1 = math.sqrt((qx / (rx * rx)) ** 2 + (qz / (rz * rz)) ** 2)
        d = k0 * (k0 - 1.0) / k1 if k1 > 1e-9 else -min(rx, rz)
    if folds > 0 and val4 > 0:
        # Cloth hangs in rounded ridges with sharp valleys, never evenly.
        w = folds * th + phase + 0.9 * math.sin(2 * th + phase) + (y - y0) * 1.5 * math.sin(th * 1.0 + phase * 2)
        deep = 0.75 + 0.45 * math.sin(2 * th + phase * 2.3)
        d -= val4 * ((2.1 * abs(math.sin(0.5 * w)) ** 0.8 - 1.2) * deep + 0.35 * math.sin(3 * th + phase * 1.7))
        d *= 0.85
    if shell > 0:
        d = abs(d + shell * 0.5) - shell * 0.5
    d /= math.sqrt(1 + min(slope, 4.0) ** 2)
    if gap1 > gap0:         # an opening, for a cloak or a hood: angles round y, from the front
        g = th if th >= gap0 else th + 2 * math.pi
        if gap0 < g < gap1:
            e = min(g - gap0, gap1 - g) * min(rx, rz) * 0.9
            h = max(0.02 - abs(d - e), 0.0) / 0.02
            d = max(d, e) + h * h * 0.005
    b = abs(y - (y0 + y1) * 0.5) - (y1 - y0) * 0.5
    d = min(max(d + r, b + r), 0.0) + math.sqrt(max(d + r, 0.0) ** 2 + max(b + r, 0.0) ** 2) - r
    return d, th * (rx + rz) * 0.5, y


@njit(cache=True, fastmath=True)
def part(L, first, last, pool, px, py, pz, fine):
    """Distance from one part, and how much of its second colour shows here."""
    d = 1e9
    tint = 0.0
    for i in range(first, last):
        l = L[i]
        op = int(l[OP])
        k = l[K]
        cx, cy, cz = px - l[BX], py - l[BY], pz - l[BZ]
        far = math.sqrt(cx * cx + cy * cy + cz * cz) - l[BR]
        if op == ADD:
            if far > d + k:
                continue
        elif op == CUT:
            if far > k - d:
                continue
        elif op == TINT:
            if not fine or far > 0.02:
                continue
        e, u, v = shape(l, pool, px, py, pz)
        if fine and l[AMP] != 0 and (op == ADD or op == KEEP) and abs(e) < 0.1:
            e -= l[AMP] * texture(int(l[TEX]), u, v, l[SIZE], px, py, pz)
        if op == ADD:
            if d > 1e8:
                d = e
                tint = l[SECOND]
            else:
                if k > 0:
                    h = max(k - abs(d - e), 0.0) / k
                    s = h * h * 0.25 * k
                    w = min(1.0, max(0.0, 0.5 + (d - e) / (0.12 * k + 0.004)))
                else:
                    s = 0.0
                    w = 1.0 if e < d else 0.0
                tint += (l[SECOND] - tint) * w
                d = min(d, e) - s
        elif op == CUT:
            e = -e
            if k > 0:
                h = max(k - abs(d - e), 0.0) / k
                s = h * h * 0.25 * k
            else:
                s = 0.0
            if e > d and l[SECOND] >= 0:
                tint = l[SECOND]
            d = max(d, e) + s
        elif op == KEEP:
            d = max(d, e)
        else:
            soft = max(l[K], 0.0015)
            w = min(1.0, max(0.0, 0.5 - e / soft))
            tint += (l[SECOND] - tint) * w * l[AMP]
    return d, tint


@njit(cache=True, fastmath=True)
def whole(L, parts, bounds, pool, px, py, pz, start):
    """Distance from the whole figure, or `start` if nothing is nearer."""
    d = start
    for i in range(parts.shape[0]):
        cx, cy, cz = px - bounds[i, 0], py - bounds[i, 1], pz - bounds[i, 2]
        if math.sqrt(cx * cx + cy * cy + cz * cz) - bounds[i, 3] > d:
            continue
        e, _ = part(L, parts[i, 0], parts[i, 1], pool, px, py, pz, False)
        d = min(d, e)
    return d


@njit(cache=True, fastmath=True, parallel=True)
def field(L, first, last, pool, origin, step, nx, ny, nz):
    """One part's distance at every corner of a grid."""
    out = np.empty((nx, ny, nz), np.float32)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                out[i, j, k] = part(L, first, last, pool, origin[0] + i * step, origin[1] + j * step, origin[2] + k * step, False)[0]
    return out


@njit(cache=True, fastmath=True, parallel=True)
def buried(L, parts, bounds, pool, pts, own, deep):
    """Which points lie well inside some other part, where nobody will ever see them."""
    out = np.zeros(len(pts), np.bool_)
    for i in prange(len(pts)):
        x, y, z = pts[i]
        for j in range(parts.shape[0]):
            if j == own:
                continue
            cx, cy, cz = x - bounds[j, 0], y - bounds[j, 1], z - bounds[j, 2]
            if cx * cx + cy * cy + cz * cz > bounds[j, 3] ** 2:
                continue
            if part(L, parts[j, 0], parts[j, 1], pool, x, y, z, False)[0] < -deep:
                out[i] = True
                break
    return out


@njit(cache=True, fastmath=True)
def slope(L, first, last, pool, x, y, z, e, fine):
    """The way out of the surface."""
    a = part(L, first, last, pool, x + e, y - e, z - e, fine)[0]
    b = part(L, first, last, pool, x - e, y - e, z + e, fine)[0]
    c = part(L, first, last, pool, x - e, y + e, z - e, fine)[0]
    d = part(L, first, last, pool, x + e, y + e, z + e, fine)[0]
    nx, ny, nz = a - b - c + d, -a - b + c + d, -a + b - c + d
    n = math.sqrt(nx * nx + ny * ny + nz * nz) + 1e-12
    return nx / n, ny / n, nz / n


@njit(cache=True, fastmath=True, parallel=True)
def settle(L, first, last, pool, pts):
    """Moves points on to the surface and finds which way it faces."""
    out = np.empty((len(pts), 3), np.float32)
    nrm = np.empty((len(pts), 3), np.float32)
    for i in prange(len(pts)):
        x, y, z = pts[i]
        for _ in range(4):
            d = part(L, first, last, pool, x, y, z, False)[0]
            nx, ny, nz = slope(L, first, last, pool, x, y, z, 0.002, False)
            d = min(0.006, max(-0.006, d))
            x -= nx * d; y -= ny * d; z -= nz * d
        out[i, 0], out[i, 1], out[i, 2] = x, y, z
        nrm[i, 0], nrm[i, 1], nrm[i, 2] = slope(L, first, last, pool, x, y, z, 0.004, False)
    return out, nrm


# Directions spread over a half sphere, for judging how much light gets into a corner.
_n = 12
_SKY = np.array([(math.sin(math.acos(1 - (i + 0.5) / _n)) * math.cos(i * 2.399963), math.sin(math.acos(1 - (i + 0.5) / _n)) * math.sin(i * 2.399963),
                  1 - (i + 0.5) / _n) for i in range(_n)])


@njit(cache=True, fastmath=True, parallel=True)
def daylight(L, parts, bounds, pool, pts, owner):
    """How much sky each spot can see: 0 in a crack, 1 out in the open. Also which way the broad form faces there."""
    out = np.empty((len(pts), 4), np.float32)
    for i in prange(len(pts)):
        x, y, z = pts[i]
        o = owner[i]
        sx, sy, sz = slope(L, parts[o, 0], parts[o, 1], pool, x, y, z, 0.012, False)
        tx, ty, tz = (0.0, -sz, sy) if abs(sx) < 0.8 else (sz, 0.0, -sx)
        l = math.sqrt(tx * tx + ty * ty + tz * tz)
        tx, ty, tz = tx / l, ty / l, tz / l
        ux, uy, uz = sy * tz - sz * ty, sz * tx - sx * tz, sx * ty - sy * tx
        sky, total = 0.0, 0.0
        for s in range(len(_SKY)):
            c0, c1, c2 = _SKY[s, 0], _SKY[s, 1], _SKY[s, 2]
            vx, vy, vz = tx * c0 + ux * c1 + sx * c2, ty * c0 + uy * c1 + sy * c2, tz * c0 + uz * c1 + sz * c2
            w = c2 * (0.55 + 0.45 * vy)
            open_ = 1.0
            for h in (0.035, 0.09, 0.2):
                f = whole(L, parts, bounds, pool, x + sx * 0.006 + vx * h, y + sy * 0.006 + vy * h, z + sz * 0.006 + vz * h, h)
                open_ = min(open_, max(0.0, f / h * 2.2))
                if open_ <= 0:
                    break
            sky += w * open_
            total += w
        out[i, 0], out[i, 1], out[i, 2], out[i, 3] = sky / total, sx, sy, sz
    return out


@njit(cache=True, parallel=True)
def share(yy, xx, few, light, owner, size):
    """Gives every texel the average of the lit ones round it that belong to the same part and face about the same way."""
    grid = np.full((size, size), -1, np.int64)
    for j in range(len(few)):
        grid[yy[few[j]], xx[few[j]]] = j
    out = np.ones(len(yy), np.float32)
    for i in prange(len(yy)):
        total, w = 0.0, 0.0
        for r in (1, 2, 4):
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    y, x = yy[i] + dy, xx[i] + dx
                    if 0 <= y < size and 0 <= x < size and grid[y, x] >= 0 and owner[few[grid[y, x]]] == owner[i]:
                        g = 1.0 / (0.5 + dx * dx + dy * dy)
                        total += light[grid[y, x], 0] * g
                        w += g
            if w > 0:
                break
        if w > 0:
            out[i] = total / w
    return out


@njit(cache=True, fastmath=True, parallel=True)
def paint(L, parts, bounds, pool, pts, owner, styles, light):
    """The paint job. For each point: tone (0 wash, 0.5 base coat, 1 highlight), second colour, and the normal.

    styles, for each part: how strong the wash, the edge highlight and the light from above are, how much the brush
    wanders, and the base tone.
    """
    out = np.empty((len(pts), 5), np.float32)
    for i in prange(len(pts)):
        x, y, z = pts[i]
        o = owner[i]
        a, b = parts[o, 0], parts[o, 1]
        for _ in range(3):
            d = part(L, a, b, pool, x, y, z, True)[0]
            nx, ny, nz = slope(L, a, b, pool, x, y, z, 0.0025, True)
            d = min(0.005, max(-0.005, d))
            x -= nx * d; y -= ny * d; z -= nz * d
        nx, ny, nz = slope(L, a, b, pool, x, y, z, 0.0022, True)
        sx, sy, sz = slope(L, a, b, pool, x, y, z, 0.012, False)
        d, tint = part(L, a, b, pool, x, y, z, True)
        # Edges stand out from the average of what is round them, hollows sink below it.
        bend = [0.0, 0.0, 0.0]
        for s in range(3):
            e = 0.006 if s == 0 else (0.016 if s == 1 else 0.042)
            t = 0.0
            for q in range(3):
                for sign in (-1.0, 1.0):
                    t += part(L, a, b, pool, x + (e * sign if q == 0 else 0.0), y + (e * sign if q == 1 else 0.0), z + (e * sign if q == 2 else 0.0), s == 0)[0]
            bend[s] = (t / 6 - d) / e
        edge = min(1.0, max(0.0, bend[0] * 3.2 - 0.18)) * 0.6 + min(1.0, max(0.0, bend[1] * 2.6 - 0.2)) * 0.55
        dip = min(1.0, max(0.0, -bend[0] * 5.0)) * 0.6 + min(1.0, max(0.0, -bend[1] * 3.6)) * 0.7
        swell = min(1.0, max(-1.0, (bend[2] - 0.16) * 3.0))
        # Where parts meet, thinned paint runs into the join.
        join = 0.0
        for s in range(3):
            h = 0.007 * 2.4 ** s
            f = whole(L, parts, bounds, pool, x + sx * h, y + sy * h, z + sz * h, h)
            join += max(0.0, 1.0 - max(f, 0.0) / h) / 3
        sky = light[i]
        wash, bright, zenith, wander, base = styles[o, 0], styles[o, 1], styles[o, 2], styles[o, 3], styles[o, 4]
        tone = base + zenith * ((ny * 0.6 + sy * 0.4) * (0.5 + 0.5 * sky) + (swell * 0.7 if swell > 0 else swell * 1.1))
        tone -= wash * ((1 - sky) * 0.62 + join * 0.42 + dip * 0.5)
        tone += bright * edge * (0.45 + 0.55 * sky) * (0.75 + 0.25 * sy) * (1 - 0.7 * join)
        tone += wander * (noise(x * 24, y * 24, z * 24) * 0.6 + noise(x * 60, y * 60, z * 60) * 0.4)
        out[i, 0] = min(1.0, max(0.0, tone))
        out[i, 1] = min(1.0, max(0.0, tint))
        out[i, 2], out[i, 3], out[i, 4] = nx, ny, nz
    return out


@njit(cache=True)
def fill(uv, tris, size):
    """Which triangle covers each texel, and where in it: an index and two weights."""
    who = np.full((size, size), -1, np.int32)
    w = np.zeros((size, size, 2), np.float32)
    for t in range(len(tris)):
        ax, ay = uv[tris[t, 0]] * size - 0.5
        bx, by = uv[tris[t, 1]] * size - 0.5
        cx, cy = uv[tris[t, 2]] * size - 0.5
        area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(area) < 1e-9:
            continue
        for j in range(max(0, int(min(ay, by, cy) - 1)), min(size, int(max(ay, by, cy) + 2))):
            for i in range(max(0, int(min(ax, bx, cx) - 1)), min(size, int(max(ax, bx, cx) + 2))):
                v = ((i - ax) * (cy - ay) - (cx - ax) * (j - ay)) / area
                s = ((bx - ax) * (j - ay) - (i - ax) * (by - ay)) / area
                # A little over the edge as well, so that no texel a triangle touches is left bare.
                if v >= -0.001 and s >= -0.001 and v + s <= 1.001:
                    who[j, i] = t; w[j, i, 0] = v; w[j, i, 1] = s
                elif who[j, i] < 0:
                    m = min(v, s, 1 - v - s)
                    if m > -0.35 * 2 / math.sqrt(abs(area)) - 0.02 and m > -0.5:
                        who[j, i] = t
                        v2, s2 = min(1.0, max(0.0, v)), min(1.0, max(0.0, s))
                        o = max(1.0, v2 + s2)
                        w[j, i, 0] = v2 / o; w[j, i, 1] = s2 / o
    return who, w


def warm():
    """Compiles everything once, so that several processes don't each do it."""
    L = np.zeros((1, WIDTH))
    L[0, KIND], L[0, BR], L[0, OWN:OWN + 3], L[0, AXES:AXES + 9] = BALL, 1.0, 0.5, np.eye(3).reshape(9)
    spans, bounds, pool, at = np.array([[0, 1]], np.int64), np.array([[0.0, 0, 0, 1]]), np.zeros(1), np.array([[0.5, 0.0, 0.0]])
    field(L, 0, 1, pool, np.zeros(3), 0.1, 2, 2, 2)
    buried(L, spans, bounds, pool, at, 0, 0.01)
    settle(L, 0, 1, pool, at)
    one, o = np.zeros(1, np.int64), np.zeros((1, 5))
    share(one, one, one, daylight(L, spans, bounds, pool, at, one), one, 4)
    paint(L, spans, bounds, pool, at, one, o, np.ones(1, np.float32))
    fill(np.zeros((3, 2)), np.array([[0, 1, 2]]), 4)
