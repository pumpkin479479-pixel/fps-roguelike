"""どのコアにも付く共通の拡張パーツ(サイト・ストック・近接)。

設計書「付け替えたパーツの見た目」: サイトとオプション(近接も)は全銃共通のモデルを、各コアの取り付け位置に付ける。
ここの関数は取り付け位置(アンカー)を受け取り、その位置に組み上げた1つのオブジェクトを返す。
呼び出し側(core_pistol.py, core_revolver.py)が add_variant で枠に登録する(原点 = 取り付け位置)。
"""

import math

from mathutils import Matrix

import gunlib as g
from gunshape import cut, cutters, hollow_tube_y, holes_x, knurl_ring, pin, slot_x, tube_z

RR = g.rounded_rect


# ======================= サイト =======================
def minidot(sy0, sz0, lift=0.003, plug=None):
    """ミニドットサイト(箱型の本体 + 窓の枠 + 傾いたレンズ)と台座の板。
    sy0, sz0: 取り付け面の中心(前後, 高さ)。plug=(幅, 長さ, 深さ) なら取り付け面の窪みを埋める栓も付ける。
    戻り値: (オブジェクト, 窓の中心の高さ)"""
    rd_z = sz0 + 0.0165 + lift
    base_z = sz0 + (plug[2] if plug else 0.0)       # 台座の板の下面(栓があれば窪みの上)
    rd_base = g.prism("rd_base", [(sy0 - 0.021, sz0), (sy0 + 0.021, sz0), (sy0 + 0.021, sz0 + 0.008), (sy0 - 0.014, sz0 + 0.009),
                                  (sy0 - 0.021, sz0 + 0.006)], 0.026, "optic")
    g.bevel(rd_base, 0.0018, 2, angle=35)
    win_z = sz0 + 0.0165
    rd_win = g.loft("rd_window", [g.ring_y(sy0 + 0.004, win_z, RR(0.026, 0.020, 0.005, 3)), g.ring_y(sy0 + 0.016, win_z, RR(0.026, 0.020, 0.005, 3))],
                    "optic", smooth_angle=40)
    cut(rd_win, cutters([g.loft("c", [g.ring_y(sy0 - 0.01, win_z, RR(0.019, 0.014, 0.003, 3)), g.ring_y(sy0 + 0.03, win_z, RR(0.019, 0.014, 0.003, 3))],
                                "recess")]))
    g.bevel(rd_win, 0.0010, 2)
    rd_hood = g.prism("rd_hood", [(sy0 + 0.002, win_z + 0.010), (sy0 + 0.018, win_z + 0.010), (sy0 + 0.016, win_z + 0.0125), (sy0 + 0.004, win_z + 0.0125)],
                      0.024, "anodized")
    g.bevel(rd_hood, 0.0010, 2)
    rd_lens = g.box("rd_lens", (0, sy0 + 0.012, win_z), (0.020, 0.001, 0.015), "lens")
    rd_dot = g.tube_y("rd_dot", sy0 + 0.0108, sy0 + 0.0110, 0.0008, "reticle", z=win_z, segments=12)
    rd_emit = g.box("rd_emitter", (0, sy0 - 0.010, sz0 + 0.0080), (0.008, 0.006, 0.0026), "anodized", bevel=0.0008)
    rd_btn = [g.box("rd_btn", (sx * 0.0135, sy0 - 0.006, sz0 + 0.0045), (0.0014, 0.006, 0.004), "rubber", bevel=0.0005) for sx in (1, -1)]
    body = g.join("sight_tmp", [rd_base, rd_win, rd_hood, rd_lens, rd_dot, rd_emit] + rd_btn)
    body.data.transform(Matrix.Translation((0, 0, lift + (plug[2] if plug else 0.0))))
    parts = [body]
    if plug:
        parts.append(g.box("rd_plug", (0, sy0, sz0 + plug[2] / 2), (plug[0], plug[1], plug[2]), "anodized"))
    parts.append(g.box("rd_plate", (0, sy0, base_z + lift / 2), (0.0290, 0.0460, lift), "anodized", bevel=0.0008))
    parts += [tube_z("rd_plate_screw", (0, sy0 + dy, base_z + lift), 0.0005, 0.0013, "steel_worn", segments=12) for dy in (-0.0205, 0.0205)]
    return g.join("sight_tmp", parts), rd_z + (plug[2] if plug else 0.0)


def scope(sy0, sz0, length=0.080):
    """小型スコープ(台座 + 筒 + 前後のふくらみ + 上の調整つまみ)。戻り値: (オブジェクト, 筒の中心の高さ)"""
    sc_z = sz0 + 0.026
    h = length / 2
    sc_mount = g.prism("sc_mount", [(sy0 - 0.028, sz0), (sy0 + 0.028, sz0), (sy0 + 0.024, sz0 + 0.008), (sy0 + 0.020, sz0 + 0.015),
                                   (sy0 - 0.020, sz0 + 0.015), (sy0 - 0.024, sz0 + 0.008)], 0.024, "anodized")
    cut(sc_mount, cutters([slot_x(sy0 - 0.010, sy0 + 0.010, sz0 + 0.008, 0.006)]))
    g.bevel(sc_mount, 0.0012, 2)
    sc_tube = hollow_tube_y("sc_tube", sy0 - h, sy0 + h, 0.0110, 0.0085, "optic", z=sc_z)
    sc_eye = hollow_tube_y("sc_eye", sy0 - h - 0.020, sy0 - h + 0.002, 0.0150, 0.0120, "optic", z=sc_z)
    sc_obj = hollow_tube_y("sc_obj", sy0 + h - 0.002, sy0 + h + 0.024, 0.0165, 0.0135, "optic", z=sc_z)
    for o in (sc_tube, sc_eye, sc_obj):
        g.bevel(o, 0.0008, 2)
    sc_lens = [g.tube_y("sc_lens", yy, yy + 0.001, r, "lens", z=sc_z, segments=32)
               for (yy, r) in ((sy0 - h - 0.010, 0.0122), (sy0 + h + 0.014, 0.0136))]
    sc_tur = tube_z("sc_turret", (0, sy0, sc_z + 0.014), 0.010, 0.0065, "anodized")
    sc_turk = knurl_ring("sc_tk", (0, sy0, sc_z + 0.016), "z", 0.0065, 0.005, "anodized", n=18)
    sc_rings = [g.tube_y("sc_ring", sy0 + dy - 0.003, sy0 + dy + 0.003, 0.0124, "anodized", z=sc_z, segments=32) for dy in (-0.012, 0.012)]
    cy = sy0 - h - 0.0098
    sc_cross = [g.box("sc_cross", (0, cy, sc_z), (0.020, 0.0002, 0.0006), "reticle"),
                g.box("sc_cross", (0, cy, sc_z), (0.0006, 0.0002, 0.020), "reticle")]
    sc_knobs = [g.tube_x("sc_knob", (0.0135, sy0 + dy, sz0 + 0.006), 0.004, 0.0040, "anodized", segments=16) for dy in (-0.016, 0.016)]
    return g.join("sight_tmp", sc_knobs + [sc_mount, sc_tube, sc_eye, sc_obj, sc_tur] + sc_lens + sc_turk + sc_rings + sc_cross), sc_z


# ======================= ストック =======================
def bar_profile(a, b, h):
    dy, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dy, dz)
    ny, nz = -dz / ln * h / 2, dy / ln * h / 2
    return [(a[0] + ny, a[1] + nz), (b[0] + ny, b[1] + nz), (b[0] - ny, b[1] - nz), (a[0] - ny, a[1] - nz)]


def on_line(a, b, y):
    return a[1] + (y - a[0]) / (b[0] - a[0]) * (b[1] - a[1])


def brace_stock(sty, stz):
    """折りたたみブレース(差し込み金具 → ヒンジ → 上下の棒 → 肩当て)。sty, stz: 差し込み口の位置(前後, 高さ)。"""
    plug = g.box("st_plug", (0, sty - 0.002, stz), (0.0078, 0.012, 0.0078), "anodized", bevel=0.0008)
    collar = g.box("st_collar", (0, sty - 0.0075, stz + 0.002), (0.022, 0.006, 0.026), "anodized", bevel=0.0015)
    st_hinge = g.box("st_hinge", (0, sty - 0.014, stz + 0.004), (0.026, 0.016, 0.040), "paint", bevel=0.002)
    cut(st_hinge, cutters(holes_x([(sty - 0.014, stz + 0.016)], 0.0030)))
    top_a, top_b = (sty - 0.018, stz + 0.020), (sty - 0.194, stz + 0.048)
    low_a, low_b = (sty - 0.018, stz - 0.012), (sty - 0.189, stz - 0.028)
    top_bar = g.prism("st_top", bar_profile(top_a, top_b, 0.020), 0.018, "polymer")
    cut(top_bar, cutters(holes_x([(y, on_line(top_a, top_b, y)) for y in [sty - 0.050 - i * 0.034 for i in range(4)]], 0.0052)))
    low_bar = g.prism("st_low", bar_profile(low_a, low_b, 0.014), 0.014, "polymer")
    for o in (top_bar, low_bar):
        g.bevel(o, 0.0030, 3, angle=40)
    p0, p1, p2, p3 = sty - 0.185, sty - 0.201, sty - 0.214, sty - 0.216
    st_plate = g.prism("st_plate", [(p0, stz + 0.058), (p1, stz + 0.058), (p1, stz - 0.034), (p0, stz - 0.030)], 0.026, "polymer")
    g.bevel(st_plate, 0.0020, 2, angle=40)
    st_pad = g.prism("st_pad", [(p1, stz + 0.060), (p2, stz + 0.058), (p3, stz - 0.034), (p1, stz - 0.036)], 0.030, "rubber")
    cut(st_pad, cutters([g.box("c", (0, sty - 0.215, stz + 0.051 - i * 0.0085), (0.04, 0.005, 0.0030), "recess") for i in range(10)]))
    g.bevel(st_pad, 0.0012, 2)
    st_pins = [pin(sx * 0.0135, sty - 0.014, stz + 0.016, r=0.0036, mat="steel") for sx in (1, -1)]
    return g.join("stock_tmp", [plug, collar, st_hinge, top_bar, low_bar, st_plate, st_pad] + st_pins)


def stock_socket(sty, stz):
    """コア側の差し込み口(四角い台に四角い穴)。コアの共通規格。"""
    sock = g.box("stock_socket", (0, sty + 0.003, stz), (0.017, 0.010, 0.017), "anodized", bevel=0.0012)
    cut(sock, cutters([g.box("c", (0, sty - 0.003, stz), (0.008, 0.010, 0.008), "recess")]))
    return sock


# ======================= 近接(下のレール) =======================
def rail_clamp(y0, y1, rail_top, rail_bot):
    """レールをはさむ金具(下が近接パーツの土台)。"""
    c = g.box("m_clamp", (0, (y0 + y1) / 2, rail_bot - 0.005), (0.028, y1 - y0, 0.016), "anodized", bevel=0.0018)
    band = g.box("m_clamp_band", (0, y0 + 0.004, rail_bot - 0.005), (0.0292, 0.004, 0.0168), "paint", bevel=0.0008)
    side = [g.box("m_clamp_side", (sx * 0.0125, (y0 + y1) / 2, rail_top - 0.003), (0.003, y1 - y0 - 0.004, 0.008), "anodized", bevel=0.0008)
            for sx in (1, -1)]
    screw = g.tube_x("m_screw", (0.0140, (y0 + y1) / 2, rail_bot - 0.002), 0.002, 0.0030, "steel_worn", segments=6)
    return [c, band, screw] + side


def bayonet(rf, rail_top, rail_bot):
    """銃剣(握り → つば → 幅広で先を斜めに切った刃)。rf: レールの前端。"""
    bz = rail_bot - 0.014
    handle = g.box("bay_handle", (0, rf - 0.005, bz), (0.012, 0.024, 0.014), "polymer", bevel=0.003)
    grooves = [g.box("bay_groove", (0, rf - 0.013 + i * 0.005, bz - 0.0072), (0.010, 0.0022, 0.0016), "polymer", bevel=0.0006) for i in range(4)]
    guard = g.box("bay_guard", (0, rf + 0.0085, bz - 0.001), (0.017, 0.004, 0.030), "anodized", bevel=0.0012)
    blade = g.prism("bay_blade", [(rf + 0.010, bz + 0.0095), (rf + 0.107, bz + 0.0095), (rf + 0.131, bz - 0.003), (rf + 0.123, bz - 0.0125),
                                  (rf + 0.010, bz - 0.0125)], 0.0050, "blade")
    g.bevel(blade, 0.0017, 2, angle=30)
    spine = g.prism("bay_spine", [(rf + 0.010, bz + 0.0112), (rf + 0.105, bz + 0.0112), (rf + 0.108, bz + 0.0080), (rf + 0.010, bz + 0.0080)],
                    0.0075, "anodized")
    g.bevel(spine, 0.0010, 2)
    grind = g.prism("bay_grind", [(rf + 0.015, bz - 0.0030), (rf + 0.115, bz - 0.0030), (rf + 0.1235, bz - 0.0110), (rf + 0.015, bz - 0.0110)],
                    0.0058, "steel_worn")
    g.bevel(grind, 0.0012, 2)
    return g.join("melee_tmp", rail_clamp(rf - 0.023, rf, rail_top, rail_bot) + [handle, guard, blade, spine, grind] + grooves)


def drill(rf, rail_top, rail_bot):
    """ドリル(モーターの筒 → チャック → ねじれた溝のある刃)。銃身より太い、目立つ大きさ。rf: レールの前端。"""
    dz = rail_bot - 0.024
    motor = g.loft("dr_motor", [g.ring_y(rf + dy, dz, RR(0.044 * s, 0.044 * s, 0.019 * s, 4)) for (dy, s) in
                                ((-0.035, 0.84), (-0.030, 1.0), (0.025, 1.0), (0.032, 0.86))], "anodized", smooth_angle=50)
    cut(motor, cutters([g.box("c", (0, rf - 0.021 + i * 0.009, dz + 0.022), (0.030, 0.004, 0.008), "recess") for i in range(4)]))
    g.bevel(motor, 0.0006, 2, angle=50)
    cap = g.tube_y("dr_cap", rf - 0.042, rf - 0.033, 0.016, "rubber", z=dz, segments=32)
    band = g.tube_y("dr_band", rf + 0.001, rf + 0.015, 0.0232, "paint", z=dz, segments=40)
    neck = g.box("dr_neck", (0, rf - 0.013, rail_bot - 0.010), (0.024, 0.032, 0.016), "anodized", bevel=0.0025)
    chuck = g.tube_y("dr_chuck", rf + 0.031, rf + 0.057, 0.0160, "steel_bright", z=dz, segments=32, radius1=0.0120)
    g.bevel(chuck, 0.0008, 2)
    knurl = knurl_ring("dr_k", (0, rf + 0.042, dz), "y", 0.0150, 0.012, "steel_bright", n=24)
    rings = []
    nb = 44
    for i in range(nb + 1):
        t = i / nb
        y = rf + 0.054 + t * 0.125
        r = 0.0165 * (1.0 - t) ** 0.9 + 0.0004
        rot = t * 7.0                       # 約1.1回(少ない巻き数で太い螺旋)
        pts = []
        for k in range(40):
            th = math.tau * k / 40
            rr = r * (0.45 + 0.55 * abs(math.cos(th)) ** 0.30)   # 2枚の羽(溝の深い断面)
            pts.append((rr * math.cos(th + rot), rr * math.sin(th + rot)))
        rings.append(g.ring_y(y, dz, pts))
    bit = g.loft("dr_bit", rings, "blade", smooth_angle=35)
    return g.join("melee_tmp", rail_clamp(rf - 0.025, rf, rail_top, rail_bot) + [motor, cap, band, neck, chuck, bit] + knurl)


# ======================= 入れ子の枠(銃身ごとのマズル・近接) =======================
# 銃身はコアの銃身ごと置き換える。マズル(先端)と近接(下のレール)は銃身ごとに位置が違うので、
# 各銃身の候補の子に入れ子の枠 slot_<枠>__<銃身の文字> を持つ(gun_visual.gd は "__" 以降を無視して同じ枠として扱う)。
def mark(parent, name, pos):
    """目印の空ノード(tip: 弾の出る所、ads_eye: 構えたときの目、front_post_tip: 照星の先)。"""
    g.attach(g.empty(name, pos), parent)


def nested_slot(parent, slot, label, pos, items):
    """parent の子に入れ子の枠 slot_<slot>__<label> を作る。items: [(候補の文字, オブジェクト or None, tip の位置 or None)]"""
    s_ = g.empty(f"slot_{slot}__{label}", pos)
    g.attach(s_, parent)
    for letter, obj, tip_pos in items:
        name = f"{slot}_{letter}__{label}"
        if obj is None:
            obj = g.empty(name, pos)
        else:
            obj.name = name
            obj.data.name = name
            g.set_pivot(obj, pos)
        g.attach(obj, s_)
        if tip_pos is not None:
            mark(obj, "tip", tip_pos)


def circle(r, n=24):
    return [(r * math.cos(math.tau * k / n), r * math.sin(math.tau * k / n)) for k in range(n)]


def disk_cut_y(y0, y1, r, z, x=0.0, n=24):
    return g.loft("c", [g.ring_y(y0, z, circle(r, n), x=x), g.ring_y(y1, z, circle(r, n), x=x)], "recess", smooth_angle=60)


# ---- マズル(先端): どの銃身の先にも付く。bores: [(高さ, 銃口の半径)]。戻り値 (オブジェクト, 先端の y)
def compensator(y, bores):
    L, parts = 0.032, []
    for (z, r) in bores:
        R = r + 0.0045
        body = g.loft("comp", [g.ring_y(y - 0.003, z, circle(R - 0.001, 32)), g.ring_y(y, z, circle(R, 32)),
                               g.ring_y(y + L - 0.004, z, circle(R, 32)), g.ring_y(y + L, z, circle(R - 0.0015, 32))], "anodized", smooth_angle=40)
        cs = [disk_cut_y(y - 0.01, y + L + 0.01, max(r * 0.55, 0.0045), z)]
        cs += [g.box("c", (0, y + 0.008 + i * 0.008, z + R), (R * 0.9, 0.0040, R * 0.9), "recess") for i in range(3)]
        cs += [slot_x(y + 0.006 + i * 0.008, y + 0.010 + i * 0.008, z, R * 0.9, x=sx * R, depth=0.004) for sx in (1, -1) for i in range(3)]
        cut(body, cutters(cs))
        ring_ = g.tube_y("comp_ring", y + 0.001, y + 0.004, R + 0.0006, "paint", z=z, segments=32)
        parts += [body, ring_]
    return g.join("muzzle_tmp", parts), y + L


def suppressor(y, bores):
    L, parts = 0.095, []
    for (z, r) in bores:
        R = r + 0.0075
        body = g.loft("supp", [g.ring_y(y - 0.004, z, circle(r + 0.002, 36)), g.ring_y(y + 0.006, z, circle(R, 36)),
                               g.ring_y(y + L - 0.008, z, circle(R, 36)), g.ring_y(y + L, z, circle(R - 0.004, 36))], "anodized", smooth_angle=40)
        cut(body, cutters([disk_cut_y(y + L - 0.01, y + L + 0.01, max(r * 0.5, 0.004), z)]))
        g.bevel(body, 0.0006, 2, angle=50)
        band = g.tube_y("supp_band", y + 0.030, y + 0.042, R + 0.0005, "paint", z=z, segments=36)
        parts += [body, band]
    return g.join("muzzle_tmp", parts), y + L


def muzzle_slot(parent, label, y, bores):
    tip0 = (0, y + 0.001, bores[0][0])
    comp, cy = compensator(y, bores)
    supp, sy = suppressor(y, bores)
    nested_slot(parent, "muzzle", label, (0, y, bores[0][0]), [
        ("A", None, tip0), ("B", comp, (0, cy, bores[0][0])), ("C", supp, (0, sy, bores[0][0]))])


def melee_slot(parent, label, rf, top):
    bot = top - 0.0065
    nested_slot(parent, "melee", label, (0, rf, bot), [
        ("A", None, None), ("B", bayonet(rf, top, bot), None), ("C", drill(rf, top, bot), None)])
