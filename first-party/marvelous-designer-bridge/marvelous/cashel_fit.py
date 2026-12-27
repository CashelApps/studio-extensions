# Copyright (c) 2026 Cashel. See NOTICE-cashel.marvelous-designer-bridge.txt.
"""Fit clothes from Marvelous Designer back onto the character's bones.

Written from scratch by Cashel. Each point of a garment takes the bone
weights of the nearest place on the body, blended across that body
triangle's corners, so the clothes bend with the character in play. The
garment is then put in the skin's bind space, as glTF asks of a skinned
mesh. Nothing here needs Marvelous Designer.
"""

import math

import cashel_glb as glb
from cashel_job import require

MOST_INFLUENCES = 4
# Far above any character: a body of a million small triangles fills about three million.
MOST_PLACES = 8 * 1024 * 1024


def placing(sent, exported):
    """The scale and move that puts Marvelous Designer's body back on the sent one.

    Both are lists of points. Marvelous Designer may change the unit or set
    the body on the ground, so the clothes are moved the same way the body
    moved, worked out from the two bodies' boxes.
    """
    low_s, high_s = glb.bounds(sent)
    low_e, high_e = glb.bounds(exported)
    size_s = max(high_s[n] - low_s[n] for n in range(3))
    size_e = max(high_e[n] - low_e[n] for n in range(3))
    require(size_s > 1e-9 and size_e > 1e-9,
            "The character's body has no size. Choose a character with a body.")
    scale = size_s / size_e
    require(1e-6 < scale < 1e6, "Marvelous Designer's body doesn't match the character. Open it again from Studio.")
    centre_s = [(low_s[n] + high_s[n]) / 2 for n in range(3)]
    centre_e = [(low_e[n] + high_e[n]) / 2 for n in range(3)]
    for n in range(3):
        span_s, span_e = high_s[n] - low_s[n], (high_e[n] - low_e[n]) * scale
        require(abs(span_s - span_e) <= 0.02 * size_s + 1e-6,
                "The character's body was changed or moved in Marvelous Designer. "
                "Open it again from Studio, or put the body back as it was, then send again.")
    move = [centre_s[n] - centre_e[n] * scale for n in range(3)]
    return lambda p: (p[0] * scale + move[0], p[1] * scale + move[1], p[2] * scale + move[2])


def closest_on_triangle(p, a, b, c):
    """The closest point on triangle abc to p, as barycentric weights (u, v, w) and the squared distance."""
    ab = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
    ac = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
    ap = (p[0] - a[0], p[1] - a[1], p[2] - a[2])
    d1 = ab[0] * ap[0] + ab[1] * ap[1] + ab[2] * ap[2]
    d2 = ac[0] * ap[0] + ac[1] * ap[1] + ac[2] * ap[2]
    if d1 <= 0 and d2 <= 0:
        u, v, w = 1.0, 0.0, 0.0
    else:
        bp = (p[0] - b[0], p[1] - b[1], p[2] - b[2])
        d3 = ab[0] * bp[0] + ab[1] * bp[1] + ab[2] * bp[2]
        d4 = ac[0] * bp[0] + ac[1] * bp[1] + ac[2] * bp[2]
        cp = (p[0] - c[0], p[1] - c[1], p[2] - c[2])
        d5 = ab[0] * cp[0] + ab[1] * cp[1] + ab[2] * cp[2]
        d6 = ac[0] * cp[0] + ac[1] * cp[1] + ac[2] * cp[2]
        vc = d1 * d4 - d3 * d2
        vb = d5 * d2 - d1 * d6
        va = d3 * d6 - d5 * d4
        if d3 >= 0 and d4 <= d3:
            u, v, w = 0.0, 1.0, 0.0
        elif vc <= 0 and d1 >= 0 and d3 <= 0:
            t = d1 / (d1 - d3)
            u, v, w = 1 - t, t, 0.0
        elif d6 >= 0 and d5 <= d6:
            u, v, w = 0.0, 0.0, 1.0
        elif vb <= 0 and d2 >= 0 and d6 <= 0:
            t = d2 / (d2 - d6)
            u, v, w = 1 - t, 0.0, t
        elif va <= 0 and (d4 - d3) >= 0 and (d5 - d6) >= 0:
            t = (d4 - d3) / ((d4 - d3) + (d5 - d6))
            u, v, w = 0.0, 1 - t, t
        else:
            total = va + vb + vc
            if abs(total) < 1e-30:
                u, v, w = 1.0, 0.0, 0.0
            else:
                v, w = vb / total, vc / total
                u = 1 - v - w
    q = (a[0] * u + b[0] * v + c[0] * w, a[1] * u + b[1] * v + c[1] * w, a[2] * u + b[2] * v + c[2] * w)
    return (u, v, w), (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2


class Grid:
    """Body triangles sorted into cubes, so the nearest is found without trying them all."""

    def __init__(self, points, triangles):
        self.points = points
        self.triangles = triangles
        low, high = glb.bounds(points)
        size = max(max(high[n] - low[n] for n in range(3)), 1e-6)
        self.cell = size / 48.0
        self.low = low
        self.cells = {}
        places = 0
        self.span = [int((high[n] - low[n]) / self.cell) + 1 for n in range(3)]
        for index, (a, b, c) in enumerate(triangles):
            pa, pb, pc = points[a], points[b], points[c]
            lo = [self.at(min(pa[n], pb[n], pc[n]), n) for n in range(3)]
            hi = [self.at(max(pa[n], pb[n], pc[n]), n) for n in range(3)]
            places += (hi[0] - lo[0] + 1) * (hi[1] - lo[1] + 1) * (hi[2] - lo[2] + 1)
            require(places <= MOST_PLACES,
                    "This character's body is made of too many large triangles to fit clothes to. "
                    "Use a simpler version of the model.")
            for x in range(lo[0], hi[0] + 1):
                for y in range(lo[1], hi[1] + 1):
                    for z in range(lo[2], hi[2] + 1):
                        self.cells.setdefault((x, y, z), []).append(index)

    def at(self, value, axis):
        return int(math.floor((value - self.low[axis]) / self.cell))

    def nearest(self, p):
        """(triangle, barycentric weights) of the body place nearest p."""
        # A point outside the grid starts from the nearest cell inside it:
        # every cell more than ring cells from there is still at least
        # ring cells from the point.
        home = [min(max(self.at(p[n], n), 0), self.span[n] - 1) for n in range(3)]
        best = None
        ring = 0
        while ring <= max(self.span):
            ranges = [range(max(home[n] - ring, 0), min(home[n] + ring, self.span[n] - 1) + 1) for n in range(3)]
            for x in ranges[0]:
                for y in ranges[1]:
                    edge_xy = abs(x - home[0]) == ring or abs(y - home[1]) == ring
                    zs = ranges[2] if edge_xy else [z for z in (home[2] - ring, home[2] + ring) if z in ranges[2]]
                    for z in zs:
                        for index in self.cells.get((x, y, z), ()):
                            a, b, c = self.triangles[index]
                            weights, distance = closest_on_triangle(
                                p, self.points[a], self.points[b], self.points[c])
                            if best is None or distance < best[0]:
                                best = (distance, index, weights)
            # Anything outside this ring is at least ring cells away.
            if best is not None and best[0] <= (ring * self.cell) ** 2:
                break
            ring += 1
        return best[1], best[2]


def influences(body, grid, p):
    """The bone weights for a garment point at p: the nearest body place's, blended."""
    triangle, weights = grid.nearest(p)
    total = {}
    for corner, share in zip(body.triangles[triangle], weights):
        for joint, weight in body.influences[corner]:
            total[joint] = total.get(joint, 0.0) + weight * share
    pairs = sorted(total.items(), key=lambda pair: (-pair[1], pair[0]))[:MOST_INFLUENCES]
    pairs = [pair for pair in pairs if pair[1] > 1e-4]
    if not pairs:
        return []
    sum_ = sum(w for _, w in pairs)
    return [(joint, weight / sum_) for joint, weight in pairs]


def back_normal(matrix, normal):
    """A world normal in bind space: the transpose of the skin's matrix carries it
    (the inverse-transpose of its inverse), so uneven bone scale keeps it square."""
    out = [sum(matrix[i * 4 + j] * normal[j] for j in range(3)) for i in range(3)]
    size = math.sqrt(sum(v * v for v in out))
    return tuple(v / size for v in out) if size > 1e-12 else None


def fit(body, pieces, place):
    """Garments for cashel_glb.dress from the pieces read from Marvelous Designer.

    place moves a point from Marvelous Designer's space to the character's.
    """
    skinned = body.skin is not None
    grid = Grid(body.points, body.triangles) if skinned else None
    garments = []
    fallback = None
    for piece in pieces:
        points, normals, weights = [], [], []
        for index, raw in enumerate(piece["points"]):
            p = place(raw)
            normal = piece["normals"][index]
            if skinned:
                pairs = influences(body, grid, p)
                if not pairs:
                    # A body triangle no skin moves: hold on to the skin's first bone.
                    if fallback is None:
                        fallback = [(0, 1.0)]
                    pairs = fallback
                matrix = glb.blend((body.joints[joint], weight) for joint, weight in pairs)
                undo = glb.invert(matrix)
                require(undo is not None, "A bone of this character has no size, so clothes can't follow it.")
                points.append(glb.point(undo, p))
                normals.append(back_normal(matrix, normal) if normal else None)
                weights.append(pairs)
            else:
                points.append(p)
                normals.append(glb.direction(glb.IDENTITY, normal) if normal else None)
        normals = fill_normals(points, piece["triangles"], normals)
        garments.append({"name": piece["name"], "points": points, "normals": normals, "uvs": piece["uvs"],
                         "triangles": piece["triangles"], "influences": weights if skinned else None,
                         "colour": piece["colour"], "picture": piece["picture"]})
    return garments


def fill_normals(points, triangles, normals):
    """Normals for points the OBJ gave none, from the triangles around them."""
    if all(n is not None for n in normals):
        return normals
    sums = [[0.0, 0.0, 0.0] for _ in points]
    for a, b, c in triangles:
        pa, pb, pc = points[a], points[b], points[c]
        u = (pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2])
        v = (pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2])
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        for corner in (a, b, c):
            for k in range(3):
                sums[corner][k] += n[k]
    return [given if given is not None else glb.direction(glb.IDENTITY, tuple(total))
            for given, total in zip(normals, sums)]
