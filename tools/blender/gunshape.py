"""銃モデル共通の形の部品(レール、筒、削り型など)。smg9.py で作ったものを他の銃でも使えるように切り出した。"""

import math

import bmesh
from mathutils import Matrix, Vector

import gunlib as g

RR = g.rounded_rect


def rail(name, y0, y1, z, mat="paint", w=0.0212):
    """ピカティニーレール: 土台の帯 + 10mm 間隔の歯(断面は台形)。"""
    base = g.box(name + "_base", (0, (y0 + y1) / 2, z + 0.0014), (w, y1 - y0, 0.0028), mat)
    teeth = []
    n = int((y1 - y0 - 0.004) / 0.010) + 1
    for i in range(n):
        yc = y0 + 0.004 + i * 0.010
        if yc + 0.0026 > y1:
            break
        # 歯の断面(XZ)は台形: 上が少し細い
        t = g.loft(f"{name}_t{i}", [
            g.ring_y(yc - 0.0026, z + 0.0028, [(w / 2, 0), (w / 2 - 0.0018, 0.0037), (-w / 2 + 0.0018, 0.0037), (-w / 2, 0)]),
            g.ring_y(yc + 0.0026, z + 0.0028, [(w / 2, 0), (w / 2 - 0.0018, 0.0037), (-w / 2 + 0.0018, 0.0037), (-w / 2, 0)]),
        ], mat, smooth_angle=20)
        teeth.append(t)
    r = g.join(name, [base] + teeth)
    g.bevel(r, 0.0005, 1, angle=30, flat=True)
    return r


def flip_down(obj, z_top):
    """z=0 を下面にして作った部品を上下反転し、上面が z_top に来るように置く。"""
    obj.data.transform(Matrix.Translation((0, 0, z_top)) @ Matrix.Scale(-1, 4, (0, 0, 1)))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()


def tube_z(name, center, length, radius, mat, segments=20):
    """Z 方向(縦)の円柱。"""
    o = g.tube_y(name, -length / 2, length / 2, radius, mat, segments=segments)
    o.data.transform(Matrix.Translation(center) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    return o


def hollow_tube_y(name, y0, y1, r_out, r_in, mat, z=0.0, x=0.0, segments=40):
    """Y 方向の中空の筒(サイトの筒など)。削りを使わずに直接作る(前後が素通しで覗ける)。"""
    bm = bmesh.new()
    rings = []
    for (y, r) in ((y0, r_in), (y0, r_out), (y1, r_out), (y1, r_in)):
        rings.append([bm.verts.new((x + r * math.cos(math.tau * k / segments), y, z + r * math.sin(math.tau * k / segments)))
                      for k in range(segments)])
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for k in range(segments):
            j = (k + 1) % segments
            bm.faces.new((a[k], a[j], b[j], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = g._new_object(name, bm, mat)
    g.smooth(o, 40)
    return o


def ring_xz(y, sec):
    """XZ 平面の断面(横, 縦)を Y の位置に置く。"""
    return [Vector((x, y, z)) for (x, z) in sec]


def knurl_ring(name, center, axis, radius, length, mat, n=20):
    """つまみの外周の細かい溝(縦の小さな箱を円周に並べる)。axis は "y" か "z"。"""
    parts = []
    for k in range(n):
        a = math.tau * k / n
        if axis == "z":
            c = (center[0] + math.cos(a) * radius, center[1] + math.sin(a) * radius, center[2])
            b = g.box(name, c, (0.0012, 0.0012, length), mat)
            b.data.transform(Matrix.Translation(Vector(c)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation(-Vector(c)))
        else:
            c = (center[0] + math.cos(a) * radius, center[1], center[2] + math.sin(a) * radius)
            b = g.box(name, c, (0.0012, length, 0.0012), mat)
            b.data.transform(Matrix.Translation(Vector(c)) @ Matrix.Rotation(-a, 4, "Y") @ Matrix.Translation(-Vector(c)))
        parts.append(b)
    return parts


def cutters(objs):
    """削る形のリスト(まとめて1つにすると重なりで削りが失敗することがあるので、1つずつ削る)。"""
    return objs


def cut(obj, objs):
    for c in objs:
        g.cut(obj, c)
    return obj


def pin(x, y, z, r=0.0022, mat="steel_worn"):
    """側面のピン・ネジの頭(本体と一体にする小さな丸)。"""
    return g.tube_x("pin", (x, y, z), 0.0016, r, mat, segments=16)


def holes_x(points, r, depth=0.08):
    """X 方向に貫通する丸穴の削り型。points は (y, z)。"""
    # 円柱(tube_x)で貫通させると削りが壁を作らず失敗するので、丸い断面のロフトで削る
    return [slot_x(py - r, py + r, pz, 2 * r, depth=depth) for (py, pz) in points]


def slot_x(y0, y1, zc, h, x=0.0, depth=0.08, mat="recess"):
    """X 方向の角丸の長穴(M-LOK の穴、肉抜き)の削り型。"""
    return g.loft("c", [g.ring((x - depth / 2, (y0 + y1) / 2, zc), (0, 1, 0), (0, 0, 1), RR(y1 - y0, h, h / 2 - 1e-4, 4)),
                        g.ring((x + depth / 2, (y0 + y1) / 2, zc), (0, 1, 0), (0, 0, 1), RR(y1 - y0, h, h / 2 - 1e-4, 4))],
                  mat, smooth_angle=60)
