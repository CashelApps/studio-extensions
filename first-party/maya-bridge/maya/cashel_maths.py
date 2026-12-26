# Copyright (c) 2026 Cashel. See NOTICE-cashel.maya-bridge.txt.
"""Small matrix, rotation and number helpers shared by the bridge's scripts.

Matrices are flat lists of 16 numbers with the move in places 12 to 14.
That is how glTF writes them and also how Maya's xform and getAttr return
them, so one list means the same placement on both sides. Rotations are
quaternions written x, y, z, w as glTF writes them; Maya's rotate values
are degrees in its xyz order.
"""

import math

IDENTITY = (1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)


def finite(values):
    return all(isinstance(v, (int, float)) and math.isfinite(v) for v in values)


def multiply(a, b):
    """a then b, for points written as columns: the matrix b times a."""
    out = [0.0] * 16
    for col in range(4):
        for row in range(4):
            out[col * 4 + row] = sum(b[k * 4 + row] * a[col * 4 + k] for k in range(4))
    return out


def inverse(m):
    """The inverse of a 4 by 4 matrix, or None when it has none."""
    a = list(m)
    inv = [0.0] * 16
    inv[0] = a[5] * a[10] * a[15] - a[5] * a[11] * a[14] - a[9] * a[6] * a[15] + a[9] * a[7] * a[14] + a[13] * a[6] * a[11] - a[13] * a[7] * a[10]
    inv[4] = -a[4] * a[10] * a[15] + a[4] * a[11] * a[14] + a[8] * a[6] * a[15] - a[8] * a[7] * a[14] - a[12] * a[6] * a[11] + a[12] * a[7] * a[10]
    inv[8] = a[4] * a[9] * a[15] - a[4] * a[11] * a[13] - a[8] * a[5] * a[15] + a[8] * a[7] * a[13] + a[12] * a[5] * a[11] - a[12] * a[7] * a[9]
    inv[12] = -a[4] * a[9] * a[14] + a[4] * a[10] * a[13] + a[8] * a[5] * a[14] - a[8] * a[6] * a[13] - a[12] * a[5] * a[10] + a[12] * a[6] * a[9]
    inv[1] = -a[1] * a[10] * a[15] + a[1] * a[11] * a[14] + a[9] * a[2] * a[15] - a[9] * a[3] * a[14] - a[13] * a[2] * a[11] + a[13] * a[3] * a[10]
    inv[5] = a[0] * a[10] * a[15] - a[0] * a[11] * a[14] - a[8] * a[2] * a[15] + a[8] * a[3] * a[14] + a[12] * a[2] * a[11] - a[12] * a[3] * a[10]
    inv[9] = -a[0] * a[9] * a[15] + a[0] * a[11] * a[13] + a[8] * a[1] * a[15] - a[8] * a[3] * a[13] - a[12] * a[1] * a[11] + a[12] * a[3] * a[9]
    inv[13] = a[0] * a[9] * a[14] - a[0] * a[10] * a[13] - a[8] * a[1] * a[14] + a[8] * a[2] * a[13] + a[12] * a[1] * a[10] - a[12] * a[2] * a[9]
    inv[2] = a[1] * a[6] * a[15] - a[1] * a[7] * a[14] - a[5] * a[2] * a[15] + a[5] * a[3] * a[14] + a[13] * a[2] * a[7] - a[13] * a[3] * a[6]
    inv[6] = -a[0] * a[6] * a[15] + a[0] * a[7] * a[14] + a[4] * a[2] * a[15] - a[4] * a[3] * a[14] - a[12] * a[2] * a[7] + a[12] * a[3] * a[6]
    inv[10] = a[0] * a[5] * a[15] - a[0] * a[7] * a[13] - a[4] * a[1] * a[15] + a[4] * a[3] * a[13] + a[12] * a[1] * a[7] - a[12] * a[3] * a[5]
    inv[14] = -a[0] * a[5] * a[14] + a[0] * a[6] * a[13] + a[4] * a[1] * a[14] - a[4] * a[2] * a[13] - a[12] * a[1] * a[6] + a[12] * a[2] * a[5]
    inv[3] = -a[1] * a[6] * a[11] + a[1] * a[7] * a[10] + a[5] * a[2] * a[11] - a[5] * a[3] * a[10] - a[9] * a[2] * a[7] + a[9] * a[3] * a[6]
    inv[7] = a[0] * a[6] * a[11] - a[0] * a[7] * a[10] - a[4] * a[2] * a[11] + a[4] * a[3] * a[10] + a[8] * a[2] * a[7] - a[8] * a[3] * a[6]
    inv[11] = -a[0] * a[5] * a[11] + a[0] * a[7] * a[9] + a[4] * a[1] * a[11] - a[4] * a[3] * a[9] - a[8] * a[1] * a[7] + a[8] * a[3] * a[5]
    inv[15] = a[0] * a[5] * a[10] - a[0] * a[6] * a[9] - a[4] * a[1] * a[10] + a[4] * a[2] * a[9] + a[8] * a[1] * a[6] - a[8] * a[2] * a[5]
    det = a[0] * inv[0] + a[1] * inv[4] + a[2] * inv[8] + a[3] * inv[12]
    if not det or not math.isfinite(det):
        return None
    return [v / det for v in inv]


def normalised(q):
    length = math.sqrt(sum(c * c for c in q))
    if not length or not math.isfinite(length):
        return (0.0, 0.0, 0.0, 1.0)
    return tuple(c / length for c in q)


def compose(t, r, s):
    """The matrix that scales by s, then turns by r, then moves by t."""
    x, y, z, w = normalised(r)
    sx, sy, sz = s
    return [
        (1 - 2 * (y * y + z * z)) * sx, 2 * (x * y + z * w) * sx, 2 * (x * z - y * w) * sx, 0.0,
        2 * (x * y - z * w) * sy, (1 - 2 * (x * x + z * z)) * sy, 2 * (y * z + x * w) * sy, 0.0,
        2 * (x * z + y * w) * sz, 2 * (y * z - x * w) * sz, (1 - 2 * (x * x + y * y)) * sz, 0.0,
        t[0], t[1], t[2], 1.0,
    ]


def quaternion_of(rows):
    """The quaternion of a pure rotation given as its three axes."""
    (m00, m01, m02), (m10, m11, m12), (m20, m21, m22) = rows
    # rows[i] is axis i, so the matrix entry at row r, column c is rows[c][r].
    trace = m00 + m11 + m22
    if trace > 0:
        s = math.sqrt(trace + 1.0) * 2
        q = ((m12 - m21) / s, (m20 - m02) / s, (m01 - m10) / s, 0.25 * s)
    elif m00 > m11 and m00 > m22:
        s = math.sqrt(1.0 + m00 - m11 - m22) * 2
        q = (0.25 * s, (m10 + m01) / s, (m20 + m02) / s, (m12 - m21) / s)
    elif m11 > m22:
        s = math.sqrt(1.0 + m11 - m00 - m22) * 2
        q = ((m10 + m01) / s, 0.25 * s, (m21 + m12) / s, (m20 - m02) / s)
    else:
        s = math.sqrt(1.0 + m22 - m00 - m11) * 2
        q = ((m20 + m02) / s, (m21 + m12) / s, 0.25 * s, (m01 - m10) / s)
    q = normalised(q)
    return q if q[3] >= 0 else tuple(-c for c in q)


def decompose(m):
    """The move, turn and scale of a matrix with no shear."""
    t = (m[12], m[13], m[14])
    axes = [list(m[0:3]), list(m[4:7]), list(m[8:11])]
    scale = [math.sqrt(sum(c * c for c in axis)) for axis in axes]
    det = (axes[0][0] * (axes[1][1] * axes[2][2] - axes[1][2] * axes[2][1])
           - axes[0][1] * (axes[1][0] * axes[2][2] - axes[1][2] * axes[2][0])
           + axes[0][2] * (axes[1][0] * axes[2][1] - axes[1][1] * axes[2][0]))
    if det < 0:
        scale[0] = -scale[0]
    rows = []
    for axis, size in zip(axes, scale):
        rows.append([c / size for c in axis] if size else [0.0, 0.0, 0.0])
    if not all(scale):
        return t, (0.0, 0.0, 0.0, 1.0), tuple(scale)
    return t, quaternion_of(rows), tuple(scale)


def euler_of(q):
    """Maya rotate values in degrees, xyz order, for a quaternion."""
    x, y, z, w = normalised(q)
    rx = math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y))
    sy = max(-1.0, min(1.0, 2 * (w * y - z * x)))
    ry = math.asin(sy)
    rz = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
    return tuple(math.degrees(a) for a in (rx, ry, rz))


def quaternion_from_euler(degrees):
    """The quaternion of Maya rotate values in degrees, xyz order."""
    rx, ry, rz = (math.radians(a) / 2 for a in degrees)
    cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
    q = (sx * cy * cz - cx * sy * sz, cx * sy * cz + sx * cy * sz,
         cx * cy * sz - sx * sy * cz, cx * cy * cz + sx * sy * sz)
    return normalised(q)


def nearest_euler(angles, before):
    """The same turn as angles, written as close as it can be to before.

    Keys made one by one from quaternions can jump by 360 degrees, or flip
    to the other way of writing the same turn, between frames. Maya would
    then spin the long way round between them.
    """
    def wrapped(a, b):
        return a + 360.0 * round((b - a) / 360.0)
    first = tuple(wrapped(a, b) for a, b in zip(angles, before))
    x, y, z = angles
    other = (x + 180.0, 180.0 - y, z + 180.0)
    second = tuple(wrapped(a, b) for a, b in zip(other, before))

    def distance(c):
        return sum(abs(a - b) for a, b in zip(c, before))
    return first if distance(first) <= distance(second) else second


def slerp(a, b, f):
    dot = sum(x * y for x, y in zip(a, b))
    if dot < 0:
        b, dot = tuple(-c for c in b), -dot
    if dot > 0.9995:
        return normalised(tuple(x + (y - x) * f for x, y in zip(a, b)))
    angle = math.acos(max(-1.0, min(1.0, dot)))
    sa = math.sin(angle)
    wa, wb = math.sin((1 - f) * angle) / sa, math.sin(f * angle) / sa
    return normalised(tuple(x * wa + y * wb for x, y in zip(a, b)))


def same_turn(a, b, tolerance):
    """Whether two quaternions turn the same way, to within tolerance."""
    dot = abs(sum(x * y for x, y in zip(normalised(a), normalised(b))))
    return 1.0 - min(1.0, dot) <= tolerance


def lerp(a, b, f):
    return tuple(x + (y - x) * f for x, y in zip(a, b))


def close(a, b, tolerance):
    return all(abs(x - y) <= tolerance * max(1.0, abs(x), abs(y)) for x, y in zip(a, b))


def thin(times, values, rotation, tolerance=1e-5):
    """Drop keys that sit on the line between their neighbours.

    Every first and last key is kept, so a clip keeps its length.
    """
    if len(times) <= 2:
        return list(times), list(values)
    kept_t, kept_v = [times[0]], [values[0]]
    for i in range(1, len(times) - 1):
        t0, v0 = kept_t[-1], kept_v[-1]
        t1, v1 = times[i + 1], values[i + 1]
        f = (times[i] - t0) / (t1 - t0) if t1 != t0 else 0.0
        if rotation:
            redundant = same_turn(slerp(v0, v1, f), values[i], tolerance * 1e-3)
        else:
            redundant = close(lerp(v0, v1, f), values[i], tolerance)
        if not redundant:
            kept_t.append(times[i])
            kept_v.append(values[i])
    kept_t.append(times[-1])
    kept_v.append(values[-1])
    return kept_t, kept_v
