"""ホーネット9(元ネタ: 現代のコンパクトな 9mm サブマシンガン。APC9 / MPX あたりの系統)のモデル。

目標品質: X の銃ビューア「CV9-K」(project-files の concept/reference/cv9k/)。
部品を個別に作って組み立て、取り付け枠(スロット)ごとに差し替えられるようにする。

構造(glTF / Godot でも同じ名前の木になる):
    smg9                     … 根
      upper_receiver         … 上部の本体(上面のレール込み)。動かない
      lower_receiver         … 下部の本体(マガジンの差し込み口・用心鉄)。動かない
      bolt                   … 排莢口から見えるボルト。撃つたびに後ろ(-Y)へ動く
      charging_handle        … 左側のコッキングハンドル
      trigger                … 引き金(原点 = 回転軸)
      magazine               … マガジン(中の弾も込み)。リロードで下へ抜く
      slot_<枠>              … 取り付け位置。子に <枠>_A, <枠>_B … の候補を持ち、ゲームでは1つだけ表示する
        <枠>_A / <枠>_B       … 差し替えパーツ。原点 = 取り付け位置(どの銃にも同じ規格で付く)
          tip                … (マズルのみ)弾が出る位置
      muzzle / ejection_port / ads_eye / front_post_tip … 位置の目印

枠: stock(ストック) grip(グリップ) barrel(銃身) muzzle(マズル) handguard(ハンドガード)
    foregrip(フォアグリップ) sight(サイト) option(ライト・レーザー)
ネジやピンは本体と一体(別パーツにしない)。

色: 塗装部分は素材 "paint"。ゲーム側(gun_visual.gd / smg_showcase.gd)で色を差し替えて色違いを作る。

実行(bpy):      python tools/blender/smg9.py --out assets/models/guns/smg9.glb --render tools/blender/renders
実行(Windows):  tools\\blender\\build_all.bat
座標: Blender の +Y が銃口方向、+Z が上、+X が右。原点はグリップを握る所の上端。単位 m。
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunlib as g  # noqa: E402

import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

RR = g.rounded_rect
g.reset_scene()

# ======================= 基本寸法 =======================
BORE_Z = 0.036            # 銃身の中心の高さ
REC_W = 0.040             # 上部本体の幅
REC_Y0, REC_Y1 = -0.105, 0.175
REC_Z0, REC_TOP = 0.002, 0.066
RAIL_Z = REC_TOP          # レールの下面
RAIL_H = 0.0065           # レールの高さ(土台 + 歯)
HG_Y0, HG_Y1 = REC_Y1, 0.315   # ハンドガード
HG_W, HG_H = 0.044, 0.050
BARREL_Y1 = 0.335
LOW_W = 0.036
MAG_Y = 0.083             # マガジンの中心(前後)
MAG_W, MAG_D = 0.022, 0.038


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


# ======================= 上部本体(アッパーレシーバー) =======================
# 断面: 上の左右の角を大きく斜めに落とす(上や斜めから見たとき面が分かれて厚みが出る)
UP_CH = 0.0065
UP_SEC = [(REC_W / 2, REC_Z0), (REC_W / 2, REC_TOP - UP_CH), (REC_W / 2 - UP_CH * 0.8, REC_TOP),
          (-REC_W / 2 + UP_CH * 0.8, REC_TOP), (-REC_W / 2, REC_TOP - UP_CH), (-REC_W / 2, REC_Z0)]
upper = g.loft("upper_body", [ring_xz(REC_Y0, UP_SEC), ring_xz(REC_Y1, UP_SEC)], "paint", smooth_angle=20)
g.bevel(upper, 0.0032, 3, angle=30)   # 大きな外周の面取り(先に掛けてから、細部を削る)
cs = []
cs.append(g.box("c", (REC_W / 2, 0.064, 0.034), (0.020, 0.058, 0.024), "recess"))           # 排莢口(右)
cs.append(g.box("c", (-REC_W / 2, 0.010, 0.046), (0.008, 0.170, 0.0075), "recess"))         # コッキングハンドルの溝(左)
cs.append(g.box("c", (-REC_W / 2, -0.030, 0.026), (0.005, 0.070, 0.016), "recess"))         # 左の黒い窓(浅い凹み)
for sx in (1, -1):
    cs.append(slot_x(-0.098, -0.042, 0.030, 0.026, x=sx * REC_W / 2, depth=0.004, mat="paint"))                 # 後ろの浅いパネル
    cs.append(slot_x(0.098, 0.168, 0.040, 0.016 if sx > 0 else 0.010, x=sx * REC_W / 2, depth=0.004, mat="paint"))  # 前の浅いパネル(右は銘板が入る)
cs += [slot_x(-0.060 - 0.0042, -0.060 + 0.0042, 0.016, 0.0084, x=-REC_W / 2, depth=0.006)]         # スリングの QD 穴(左)
for sx in (1, -1):
    cs.append(slot_x(0.112, 0.160, 0.022, 0.009, x=sx * REC_W / 2, depth=0.005, mat="paint"))            # 前の肉抜き(浅い)
for i in range(3):                                                                           # 後ろの斜めの滑り止め溝
    cs.append(slot_x(-0.078 + i * 0.008 - 0.0015, -0.078 + i * 0.008 + 0.0015, 0.034, 0.024, x=REC_W / 2, depth=0.005))
cut(upper, cutters(cs))
g.bevel(upper, 0.0007, 2, angle=50)   # 削った縁だけ細く面取り(大きな角との描き分け)
top_rail = rail("top_rail", REC_Y0 + 0.004, REC_Y1, RAIL_Z)
# 右側: 排莢口の後ろの薬莢そらし(出っ張り)
deflector = g.prism("deflector", [(0.020, 0.024), (0.026, 0.050), (0.034, 0.050), (0.032, 0.024)], 0.006, "paint",
                    x=REC_W / 2 + 0.002)
g.bevel(deflector, 0.0012, 2)
# 後ろのストック取り付けブロック(ヒンジ)
hinge = g.box("hinge_block", (0, REC_Y0 - 0.009, 0.028), (0.034, 0.018, 0.046), "anodized")
cut(hinge, cutters(holes_x([(REC_Y0 - 0.009, 0.040)], 0.0035)))
g.bevel(hinge, 0.002, 2, angle=40)
up_pins = [pin(sx * (REC_W / 2 + 0.0005), py, pz) for sx in (1, -1) for (py, pz) in [(-0.090, 0.016), (0.150, 0.046)]]
up_pins += [pin(sx * 0.0175, REC_Y0 - 0.009, 0.040, r=0.0042, mat="steel") for sx in (1, -1)]
upper_receiver = g.join("upper_receiver", [upper, top_rail, deflector, hinge] + up_pins)

# ======================= 下部本体(ロアレシーバー) =======================
lower = g.prism("lower_body", [
    (-0.096, REC_Z0), (0.116, REC_Z0), (0.116, -0.018), (0.112, -0.066), (0.118, -0.078),
    (0.050, -0.078), (0.054, -0.066), (0.054, -0.022), (-0.008, -0.022), (-0.030, -0.014), (-0.096, -0.012),
], LOW_W, "paint")
g.bevel(lower, 0.0030, 3, angle=30)
cs = [g.box("c", (0, MAG_Y, -0.050), (MAG_W + 0.003, MAG_D + 0.003, 0.070), "recess")]       # マガジンの差し込み口
for sx in (1, -1):
    cs.append(g.box("c", (sx * LOW_W / 2, 0.084, -0.046), (0.003, 0.050, 0.044), "paint"))  # マグウェル側面の窪み
    cs.append(g.box("c", (sx * LOW_W / 2, 0.030, -0.010), (0.003, 0.030, 0.0018), "recess"))
cut(lower, cutters(cs))
g.bevel(lower, 0.0007, 2, angle=50)
# 用心鉄
guard = g.sweep_yz("trigger_guard", [(0, 0.052, -0.020), (0, 0.052, -0.040), (0, 0.045, -0.049), (0, 0.020, -0.050),
                                     (0, 0.002, -0.046), (0, -0.006, -0.030)], RR(0.012, 0.005, 0.002, 2), "paint")
# セレクター(左右)、マガジンキャッチ(右)、ボルトキャッチ(左)
selector = []
for sx in (1, -1):
    s = g.prism("selector", [(-0.032, -0.010), (-0.020, -0.004), (-0.012, -0.008), (-0.020, -0.014)], 0.003, "anodized",
                x=sx * (LOW_W / 2 + 0.0018))
    g.bevel(s, 0.0008, 2)
    selector.append(s)
mag_catch = g.box("mag_catch", (LOW_W / 2 + 0.0015, 0.047, -0.016), (0.004, 0.010, 0.010), "anodized", bevel=0.0012)
bolt_catch = g.box("bolt_catch", (-(LOW_W / 2 + 0.0015), 0.060, -0.006), (0.004, 0.020, 0.006), "anodized", bevel=0.001)
low_pins = [pin(sx * (LOW_W / 2 + 0.0004), py, pz) for sx in (1, -1) for (py, pz) in [(-0.080, -0.004), (0.104, -0.008), (-0.026, -0.008)]]
lower_receiver = g.join("lower_receiver", [lower, guard, mag_catch, bolt_catch] + selector + low_pins)

# ======================= 動く部品 =======================
bolt = g.box("bolt_body", (REC_W / 2 - 0.006, 0.064, 0.034), (0.010, 0.052, 0.020), "steel_bright", bevel=0.0012)
cut(bolt, cutters([g.box("c", (REC_W / 2 - 0.001, 0.072, 0.034), (0.006, 0.020, 0.004), "recess")]))  # エキストラクターの溝
bolt_face = g.box("bolt_extractor", (REC_W / 2 - 0.0015, 0.084, 0.039), (0.003, 0.012, 0.004), "steel_worn", bevel=0.0006)
bolt = g.join("bolt", [bolt, bolt_face])
g.set_pivot(bolt, (REC_W / 2 - 0.006, 0.064, 0.034))

ch_stem = g.box("ch_stem", (-REC_W / 2 - 0.004, 0.088, 0.046), (0.012, 0.006, 0.006), "anodized", bevel=0.001)
ch_knob = g.loft("ch_knob", [g.ring((-REC_W / 2 - 0.010, 0.088, 0.046), (0, 1, 0), (0, 0, 1), RR(0.014, 0.010, 0.004, 3)),
                             g.ring((-REC_W / 2 - 0.018, 0.088, 0.046), (0, 1, 0), (0, 0, 1), RR(0.016, 0.012, 0.005, 3))],
                 "anodized", smooth_angle=60)
charging_handle = g.join("charging_handle", [ch_stem, ch_knob])
g.set_pivot(charging_handle, (-REC_W / 2, 0.088, 0.046))

trigger = g.prism("trigger_blade", [(0.036, -0.018), (0.042, -0.018), (0.040, -0.030), (0.034, -0.041), (0.030, -0.043),
                                    (0.032, -0.036), (0.035, -0.028)], 0.0065, "bronze")
g.bevel(trigger, 0.0008, 2)
trigger.name = "trigger"
g.set_pivot(trigger, (0, 0.040, -0.016))

# マガジン: 黒い樹脂、右側に残弾が見える穴の列、底は塗装色
MAG_TOP, MAG_BOT = -0.004, -0.205
mag_body = g.loft("mag_body", [
    g.ring((0, MAG_Y, MAG_BOT), (1, 0, 0), (0, 1, 0), RR(MAG_W, MAG_D, 0.0045, 3)),
    g.ring((0, MAG_Y, MAG_TOP), (1, 0, 0), (0, 1, 0), RR(MAG_W, MAG_D, 0.0045, 3)),
], "polymer", smooth_angle=50)
win = [slot_x(MAG_Y - 0.004 - 0.0024, MAG_Y - 0.004 + 0.0024, -0.030 - i * 0.0125, 0.0048, x=MAG_W / 2, depth=0.010) for i in range(13)]
cut(mag_body, cutters(win))
g.bevel(mag_body, 0.0010, 2, angle=40)
ribs = [g.box("mag_rib", (-MAG_W / 2 - 0.0004, MAG_Y, -0.040 - i * 0.008), (0.0016, MAG_D - 0.008, 0.0028), "polymer", bevel=0.0006)
        for i in range(19)]
mag_pad = g.loft("mag_pad", [g.ring((0, MAG_Y + 0.002, MAG_BOT - 0.016), (1, 0, 0), (0, 1, 0), RR(MAG_W + 0.006, MAG_D + 0.010, 0.006, 3)),
                             g.ring((0, MAG_Y + 0.002, MAG_BOT + 0.004), (1, 0, 0), (0, 1, 0), RR(MAG_W + 0.005, MAG_D + 0.008, 0.005, 3))],
                 "paint", smooth_angle=50)
g.bevel(mag_pad, 0.0015, 2, angle=40)
pad_grip = [g.box("pad_line", (MAG_W / 2 + 0.003, MAG_Y - 0.008 + i * 0.006, MAG_BOT - 0.006), (0.0015, 0.0025, 0.010), "polymer")
            for i in range(3)]
# 中の弾: 穴から見える薬莢の列(真鍮)と、一番上の弾(弾頭つき)
case_col = g.box("mag_cases", (MAG_W / 2 - 0.0045, MAG_Y - 0.004, (-0.030 + -0.180) / 2), (0.006, 0.020, 0.170), "brass")
top_case = g.tube_y("mag_top_case", MAG_Y - 0.012, MAG_Y + 0.007, 0.0049, "brass", z=MAG_TOP + 0.002, segments=16)
top_bullet = g.tube_y("mag_top_bullet", MAG_Y + 0.007, MAG_Y + 0.016, 0.0047, "copper", z=MAG_TOP + 0.002, segments=16,
                      radius1=0.0022)
magazine = g.join("magazine", [mag_body, mag_pad, case_col, top_case, top_bullet] + ribs + pad_grip)
g.set_pivot(magazine, (0, MAG_Y, MAG_TOP))

# 銘板: 右側面の窪みにはめ込む金属の板。名前の刻印はゲーム側(展示台)で板の上に付ける
NP_Y0, NP_Y1, NP_Z, NP_H = 0.101, 0.165, 0.040, 0.0128
nameplate = g.loft("nameplate_body", [
    g.ring((REC_W / 2 - 0.0012, (NP_Y0 + NP_Y1) / 2, NP_Z), (0, 1, 0), (0, 0, 1), RR(NP_Y1 - NP_Y0, NP_H, 0.002, 3)),
    g.ring((REC_W / 2 + 0.0008, (NP_Y0 + NP_Y1) / 2, NP_Z), (0, 1, 0), (0, 0, 1), RR(NP_Y1 - NP_Y0, NP_H, 0.002, 3)),
], "plate", smooth_angle=30)
g.bevel(nameplate, 0.0005, 2, angle=30)
np_screws = [g.tube_x("np_screw", (REC_W / 2 + 0.0009, yy, NP_Z), 0.0008, 0.0014, "steel_worn", segments=12) for yy in (NP_Y0 + 0.004, NP_Y1 - 0.004)]
nameplate = g.join("nameplate", [nameplate] + np_screws)
g.set_pivot(nameplate, (REC_W / 2 + 0.0008, (NP_Y0 + NP_Y1) / 2, NP_Z))

fixed = [upper_receiver, lower_receiver, bolt, charging_handle, trigger, magazine, nameplate]

# ======================= 差し替えパーツ =======================
# 各パーツは「取り付け位置」を原点にして作る。set_pivot で原点を移し、slot_<枠> の子にする。
SLOTS = {
    "stock": (0, REC_Y0 - 0.018, 0.040),
    "grip": (0, -0.004, -0.014),
    "barrel": (0, HG_Y0, BORE_Z),
    "muzzle": (0, BARREL_Y1, BORE_Z),
    "handguard": (0, HG_Y0, BORE_Z),
    "foregrip": (0, 0.262, BORE_Z - HG_H / 2),
    "sight": (0, 0.012, RAIL_Z + RAIL_H),
    "option": (HG_W / 2, 0.296, BORE_Z),
}
variants = {k: [] for k in SLOTS}


def add_variant(slot, obj, label):
    """obj を slot の候補として登録する(名前は <枠>_<label>)。"""
    obj.name = f"{slot}_{label}"
    obj.data.name = obj.name
    g.set_pivot(obj, SLOTS[slot])
    variants[slot].append(obj)
    return obj


# ---- ストック A: 折りたたみ式の骨組み(三角)
sy = SLOTS["stock"][1]
# 棒は横から見た形を押し出して作り(削りが確実に効く)、角を大きく丸める
TOP_A, TOP_B = (sy, 0.044), (-0.290, 0.036)       # 上の棒の中心線(前, 後ろ)
LOW_A, LOW_B = (sy - 0.006, 0.004), (-0.285, -0.050)


def bar_profile(a, b, h):
    """a→b の中心線に沿った太さ h の帯(YZ 平面の四角形)。"""
    dy, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dy, dz)
    ny, nz = -dz / ln * h / 2, dy / ln * h / 2
    return [(a[0] + ny, a[1] + nz), (b[0] + ny, b[1] + nz), (b[0] - ny, b[1] - nz), (a[0] - ny, a[1] - nz)]


def on_line(a, b, y):
    return a[1] + (y - a[0]) / (b[0] - a[0]) * (b[1] - a[1])


top_bar = g.prism("st_top", bar_profile(TOP_A, TOP_B, 0.024), 0.020, "paint")
cut(top_bar, cutters(holes_x([(y, on_line(TOP_A, TOP_B, y)) for y in [sy - 0.045 - i * 0.032 for i in range(4)]], 0.0062)))
low_bar = g.prism("st_low", bar_profile(LOW_A, LOW_B, 0.016), 0.016, "paint")
cut(low_bar, cutters([slot_x(yc - 0.010, yc + 0.010, on_line(LOW_A, LOW_B, yc), 0.005) for yc in (sy - 0.060, sy - 0.100)]))
st_plate = g.prism("st_plate", [(-0.282, 0.052), (-0.298, 0.052), (-0.298, -0.072), (-0.282, -0.066)], 0.026, "paint")
st_pad = g.prism("st_pad", [(-0.298, 0.054), (-0.312, 0.052), (-0.314, -0.072), (-0.298, -0.074)], 0.032, "rubber")
cut(st_pad, cutters([g.box("c", (0, -0.312, 0.042 - i * 0.0085), (0.04, 0.006, 0.0032), "recess") for i in range(13)]))
st_hinge = g.box("st_hinge", (0, sy - 0.006, 0.026), (0.030, 0.016, 0.040), "anodized")
for o in (st_plate, st_pad, st_hinge):
    g.bevel(o, 0.0015, 2, angle=40)
for o in (top_bar, low_bar):
    g.bevel(o, 0.0035, 3, angle=40)
stock_a = g.join("stock_tmp", [top_bar, low_bar, st_plate, st_pad, st_hinge])
add_variant("stock", stock_a, "A")

# ---- ストック B: 伸縮式(チューブ + 樹脂のストック)
tube = g.tube_y("stb_tube", -0.250, sy + 0.004, 0.0125, "anodized", z=0.036, segments=24)
stb_body = g.prism("stb_body", [(-0.200, 0.052), (-0.335, 0.050), (-0.340, -0.060), (-0.322, -0.062), (-0.272, 0.010),
                                (-0.230, 0.022), (-0.200, 0.024)], 0.030, "polymer")
cut(stb_body, cutters([slot_x(-0.300, -0.250, 0.005, 0.016)]))
g.bevel(stb_body, 0.003, 3, angle=40)
stb_pad = g.prism("stb_pad", [(-0.335, 0.052), (-0.350, 0.050), (-0.352, -0.064), (-0.340, -0.062)], 0.032, "rubber")
g.bevel(stb_pad, 0.002, 2)
stb_lever = g.box("stb_lever", (0, -0.212, 0.021), (0.010, 0.020, 0.006), "paint", bevel=0.0015)  # チューブの下に接する調整レバー
add_variant("stock", g.join("stock_tmp", [tube, stb_body, stb_pad, stb_lever]), "B")


# ---- グリップ: 断面を斜めにつなぐ(くびれと手のひらの膨らみ)
def grip(widths, depths, slope=0.30, length=0.092, finger=False):
    rings = []
    n = len(widths)
    gy, gz = SLOTS["grip"][1], SLOTS["grip"][2]
    for i in range(n):
        t = i / (n - 1)
        zc = gz - t * length
        yc = gy - 0.012 - t * length * slope
        d = depths[i]
        if finger and 0.2 < t < 0.9:
            d += 0.003 * math.sin(t * math.pi * 6)
        rings.append(g.ring((0, yc, zc), (1, 0, 0), (0, 1, 0), RR(widths[i], d, min(widths[i], d) * 0.45, 4)))
    # 下端は少し広げて手が滑り落ちない形にする(別の板は付けない)
    for k, grow in ((1, 0.004), (2, 0.0045)):
        t = 1.0 + k * 0.035
        zc = gz - t * length
        yc = gy - 0.012 - t * length * slope
        w, d = widths[-1] + grow, depths[-1] + grow
        rings.append(g.ring((0, yc, zc), (1, 0, 0), (0, 1, 0), RR(w, d, min(w, d) * 0.45, 4)))
    body = g.loft("grip_body", rings, "polymer", smooth_angle=70)
    g.subdivide(body, 1)
    # 上端の肩: 本体の下面に当たる平らな台。本体より少し細く、段差で別部品だと分かる
    shoulder = g.loft("grip_shoulder", [
        g.ring((0, gy - 0.010, gz + 0.006), (1, 0, 0), (0, 1, 0), RR(LOW_W - 0.004, 0.050, 0.006, 3)),
        g.ring((0, gy - 0.012, gz - 0.006), (1, 0, 0), (0, 1, 0), RR(widths[0] + 0.002, depths[0] + 0.004, 0.008, 3)),
    ], "polymer", smooth_angle=50)
    g.bevel(shoulder, 0.0012, 2, angle=35)
    return g.join("grip_tmp", [body, shoulder])


add_variant("grip", grip([0.026, 0.029, 0.030, 0.031, 0.030, 0.029], [0.044, 0.042, 0.040, 0.042, 0.043, 0.042]), "A")
add_variant("grip", grip([0.025, 0.027, 0.028, 0.028, 0.028, 0.028, 0.027], [0.040, 0.040, 0.039, 0.040, 0.040, 0.040, 0.039],
                         slope=0.22, finger=True), "B")

# ---- 銃身(ハンドガードの中から先へ)
barrel_t = g.tube_y("barrel_tube", HG_Y0 - 0.06, BARREL_Y1, 0.0078, "steel", z=BORE_Z, segments=28)
barrel_nut = g.tube_y("barrel_nut", BARREL_Y1 - 0.036, BARREL_Y1 - 0.024, 0.0098, "bronze", z=BORE_Z, segments=28)
g.bevel(barrel_nut, 0.0008, 2)
add_variant("barrel", g.join("barrel_tmp", [barrel_t, barrel_nut]), "A")
by = BARREL_Y1


# ---- マズル A: コンペンセイター(穴あき)、B: サプレッサー
def muzzle_tip(obj, y):
    tip = g.empty("tip", (0, y, BORE_Z))
    g.attach(tip, obj)


comp = g.tube_y("comp", by, by + 0.050, 0.0128, "anodized", z=BORE_Z, segments=32)
cs = [g.tube_y("c", by + 0.040, by + 0.06, 0.0050, "recess", z=BORE_Z, segments=20)]
for i in range(3):
    for a in range(4):
        ang = math.radians(45 + 90 * a)
        cs.append(g.box("c", (math.cos(ang) * 0.012, by + 0.012 + i * 0.012, BORE_Z + math.sin(ang) * 0.012),
                        (0.010, 0.0055, 0.010), "recess"))
cut(comp, cutters(cs))
g.bevel(comp, 0.0008, 2)
comp_ring = g.tube_y("comp_ring", by - 0.002, by + 0.006, 0.0135, "bronze", z=BORE_Z, segments=32)
g.bevel(comp_ring, 0.0007, 2)
mz_a = g.join("muzzle_tmp", [comp, comp_ring])
add_variant("muzzle", mz_a, "A")
muzzle_tip(mz_a, by + 0.050)

sup = g.tube_y("sup", by + 0.008, by + 0.150, 0.0170, "anodized", z=BORE_Z, segments=36)
cut(sup, cutters([g.tube_y("c", by + 0.14, by + 0.16, 0.0048, "recess", z=BORE_Z, segments=20)]
                   + [g.box("c", (0, by + 0.030 + i * 0.012, BORE_Z + 0.017), (0.040, 0.004, 0.003), "recess") for i in range(8)]))
g.bevel(sup, 0.0015, 3, angle=40)
sup_ring = g.tube_y("sup_ring", by - 0.002, by + 0.010, 0.0150, "bronze", z=BORE_Z, segments=36)
g.bevel(sup_ring, 0.0008, 2)
mz_b = g.join("muzzle_tmp", [sup, sup_ring])
add_variant("muzzle", mz_b, "B")
muzzle_tip(mz_b, by + 0.150)

# ---- ハンドガード: 角を落とした八角形の筒、側面に M-LOK の長穴、上にレール、下に短いレール
hg_sec = RR(HG_W, HG_H, 0.010, 1)       # 1 分割 = 角を斜めに落とした八角形
hg = g.loft("hg_body", [g.ring_y(HG_Y0, BORE_Z, hg_sec), g.ring_y(HG_Y1 - 0.006, BORE_Z, hg_sec),
                        g.ring_y(HG_Y1, BORE_Z, RR(HG_W - 0.006, HG_H - 0.006, 0.008, 1))], "paint", smooth_angle=30)
cs = [g.tube_y("c", HG_Y0 - 0.01, HG_Y1 + 0.01, 0.0135, "recess", z=BORE_Z, segments=24)]   # 中は空洞(銃身が通る)
for sx in (1, -1):
    for y0 in (0.190, 0.236, 0.282):
        cs.append(slot_x(y0, y0 + 0.032, BORE_Z - 0.002, 0.0078, x=sx * HG_W / 2, depth=0.012))
    for i in range(5):  # 上段の小さい丸穴(冷却)
        cs.append(slot_x(0.195 + i * 0.026 - 0.002, 0.195 + i * 0.026 + 0.002, BORE_Z + 0.0105, 0.004, x=sx * HG_W / 2, depth=0.012))
cut(hg, cutters(cs))
g.bevel(hg, 0.0015, 2, angle=35)
hg_rail = rail("hg_rail", HG_Y0 + 0.002, HG_Y1 - 0.004, BORE_Z + HG_H / 2 - 0.0005)
hg_low = rail("hg_low_rail", 0.238, 0.292, 0.0)
flip_down(hg_low, BORE_Z - HG_H / 2 + 0.0005)  # 歯を下向きにして、ハンドガードの下面に付ける
hg_pins = [pin(sx * (HG_W / 2 + 0.0003), py, BORE_Z - 0.016, r=0.0024) for sx in (1, -1) for py in (0.185, 0.320)]
hga = g.join("handguard_tmp", [hg, hg_rail, hg_low] + hg_pins)
add_variant("handguard", hga, "A")

# ---- フォアグリップ A: 縦型、B: ハンドストップ(斜め)
fy, fz = SLOTS["foregrip"][1], SLOTS["foregrip"][2]
# A: 縦型(細めで下へ少し太る、前面に指掛けの溝)。レールに付く台(クランプ)は金属で、境目が見えるよう幅を変える
fg_rings = []
for t, w, d in [(0.0, 0.024, 0.032), (0.12, 0.024, 0.032), (0.18, 0.026, 0.030), (0.5, 0.027, 0.030), (0.85, 0.029, 0.032),
                (0.97, 0.030, 0.033), (1.0, 0.028, 0.031)]:
    fg_rings.append(g.ring((0, fy, fz - 0.010 - t * 0.064), (1, 0, 0), (0, 1, 0), RR(w, d, min(w, d) * 0.42, 4)))
fga = g.loft("fg_body", fg_rings, "polymer", smooth_angle=70)
g.subdivide(fga, 1)
fg_grooves = [g.box("fg_groove", (0, fy + 0.0158, fz - 0.026 - i * 0.008), (0.020, 0.002, 0.0028), "polymer", bevel=0.0007) for i in range(5)]
fga_clamp = g.prism("fg_clamp", [(fy - 0.020, fz + 0.0005), (fy + 0.020, fz + 0.0005), (fy + 0.017, fz - 0.010), (fy - 0.017, fz - 0.010)],
                    0.028, "anodized")
g.bevel(fga_clamp, 0.0012, 2)
fg_bolt = g.tube_x("fg_bolt", (0.0145, fy, fz - 0.005), 0.003, 0.0032, "steel_worn", segments=16)
add_variant("foregrip", g.join("foregrip_tmp", [fga, fga_clamp, fg_bolt] + fg_grooves), "A")
# B: 斜めのハンドストップ(前が下がった楔形、後ろ面に浅い凹み)
fgb = g.prism("fgb_body", [(fy - 0.034, fz + 0.0005), (fy + 0.022, fz + 0.0005), (fy + 0.028, fz - 0.006), (fy + 0.020, fz - 0.016),
                           (fy - 0.006, fz - 0.030), (fy - 0.016, fz - 0.030), (fy - 0.030, fz - 0.010)], 0.024, "polymer")
g.bevel(fgb, 0.0045, 4, angle=30)
fgb_rib = g.prism("fgb_rib", [(fy - 0.014, fz - 0.031), (fy - 0.004, fz - 0.031), (fy + 0.014, fz - 0.019), (fy + 0.006, fz - 0.017)],
                  0.014, "polymer")
g.bevel(fgb_rib, 0.0015, 2)
add_variant("foregrip", g.join("foregrip_tmp", [fgb, fgb_rib]), "B")

# ---- サイト A: チューブ型のドットサイト(マウント付き)、B: 箱型のホロサイト、C: 折りたたみのアイアンサイト
sx0, sy0, sz0 = SLOTS["sight"]
OPT_Z = sz0 + 0.034            # 光学サイトの中心の高さ
# A: 小型ドットサイト(Aimpoint Micro T-2 風)+ 高さ上げのマウント。マウント → 本体 → レンズ枠 の段差が見えるように
mount = g.prism("rd_mount", [(sy0 - 0.022, sz0), (sy0 + 0.022, sz0), (sy0 + 0.018, sz0 + 0.006), (sy0 + 0.012, sz0 + 0.014),
                             (sy0 - 0.012, sz0 + 0.014), (sy0 - 0.018, sz0 + 0.006)], 0.024, "anodized")
cut(mount, cutters([slot_x(sy0 - 0.008, sy0 + 0.008, sz0 + 0.008, 0.008)]))   # 肉抜き
g.bevel(mount, 0.0012, 2)
mount_clamp = g.box("rd_clamp", (0.0150, sy0, sz0 + 0.004), (0.006, 0.030, 0.008), "anodized", bevel=0.0012)
mount_nut = g.tube_x("rd_nut", (0.0195, sy0, sz0 + 0.004), 0.004, 0.0048, "steel_worn", segments=6)  # 六角ナット
body_base = g.box("rd_body_base", (0, sy0, sz0 + 0.0175), (0.022, 0.034, 0.008), "optic", bevel=0.0015)
rd_tube = hollow_tube_y("rd_tube", sy0 - 0.017, sy0 + 0.017, 0.0165, 0.0122, "optic", z=OPT_Z)
g.bevel(rd_tube, 0.0012, 2)
rd_ring_f = hollow_tube_y("rd_ring_f", sy0 + 0.015, sy0 + 0.021, 0.0172, 0.0128, "anodized", z=OPT_Z)   # 前のレンズ枠
rd_ring_r = hollow_tube_y("rd_ring_r", sy0 - 0.021, sy0 - 0.015, 0.0172, 0.0128, "anodized", z=OPT_Z)   # 後ろのレンズ枠
for o in (rd_ring_f, rd_ring_r):
    g.bevel(o, 0.0008, 2)
rd_lens = g.tube_y("rd_lens", sy0 + 0.010, sy0 + 0.011, 0.0123, "lens", z=OPT_Z, segments=32)
rd_turret_t = tube_z("rd_turret_top", (0, sy0 - 0.002, OPT_Z + 0.0195), 0.008, 0.0062, "optic")
rd_turret_r = g.tube_x("rd_turret_side", (0.0195, sy0 - 0.002, OPT_Z), 0.008, 0.0062, "optic", segments=24)
knurls = knurl_ring("rd_knurl", (0, sy0 - 0.002, OPT_Z + 0.0195), "z", 0.0062, 0.006, "optic", n=18)
rd_dot = g.tube_y("rd_dot", sy0 + 0.0098, sy0 + 0.0100, 0.0009, "reticle", z=OPT_Z, segments=12)
add_variant("sight", g.join("sight_tmp", [mount, mount_clamp, mount_nut, body_base, rd_tube, rd_ring_f, rd_ring_r, rd_lens, rd_dot,
                                          rd_turret_t, rd_turret_r] + knurls), "A")

# B: ホロサイト(EOTech EXPS3 風): 長い台座、窓の枠、上を覆うフード、前に横向きの電池室、左にボタン、右にレバー
HB_Z = sz0 + 0.030
hb_base = g.prism("hb_base", [(sy0 - 0.032, sz0), (sy0 + 0.030, sz0), (sy0 + 0.030, sz0 + 0.012), (sy0 - 0.026, sz0 + 0.014),
                              (sy0 - 0.032, sz0 + 0.010)], 0.030, "optic")
g.bevel(hb_base, 0.0025, 3, angle=35)
hb_win = g.loft("hb_window", [
    g.ring_y(sy0 + 0.004, HB_Z, RR(0.032, 0.028, 0.004, 3)), g.ring_y(sy0 + 0.020, HB_Z, RR(0.032, 0.028, 0.004, 3))], "optic", smooth_angle=40)
cut(hb_win, cutters([g.loft("c", [g.ring_y(sy0 - 0.01, HB_Z, RR(0.026, 0.022, 0.003, 3)),
                                  g.ring_y(sy0 + 0.03, HB_Z, RR(0.026, 0.022, 0.003, 3))], "recess")]))
g.bevel(hb_win, 0.0008, 2)
# フード: 窓の上と左右を覆う U 字の帯(窓より一回り大きい)
hood_path = [(0.0185, sy0 - 0.012, sz0 + 0.012), (0.0185, sy0 - 0.012, HB_Z + 0.012)]
hb_hood = []
for sxh in (1, -1):
    hb_hood.append(g.box("hb_hood_side", (sxh * 0.0195, sy0 + 0.000, HB_Z - 0.002), (0.004, 0.040, 0.030), "anodized", bevel=0.0012))
hb_hood.append(g.box("hb_hood_top", (0, sy0 + 0.000, HB_Z + 0.0165), (0.043, 0.040, 0.004), "anodized", bevel=0.0012))
hb_glass = g.box("hb_glass", (0, sy0 + 0.012, HB_Z), (0.027, 0.001, 0.023), "lens")
hb_batt = g.tube_x("hb_battery", (0, sy0 + 0.024, sz0 + 0.010), 0.034, 0.0085, "optic", segments=28)
hb_cap = g.tube_x("hb_cap", (0.0185, sy0 + 0.024, sz0 + 0.010), 0.004, 0.0090, "anodized", segments=28)
hb_btn = [g.box("hb_btn", (-0.0158, sy0 - 0.018 + i * 0.010, sz0 + 0.010), (0.003, 0.007, 0.006), "rubber", bevel=0.001) for i in range(2)]
hb_lever = g.prism("hb_lever", [(sy0 - 0.020, sz0 + 0.002), (sy0 + 0.004, sz0 + 0.002), (sy0 + 0.002, sz0 + 0.008), (sy0 - 0.016, sz0 + 0.009)],
                   0.003, "steel_worn", x=0.0165)
g.bevel(hb_lever, 0.0008, 2)
hb_dot = g.tube_y("hb_dot", sy0 + 0.0112, sy0 + 0.0114, 0.0007, "reticle", z=HB_Z, segments=12)
hb_ring = []
for k in range(20):  # 点のまわりの円(ホロサイトらしい照準)
    a_ = math.tau * k / 20
    c_ = Vector((math.cos(a_) * 0.0048, sy0 + 0.0113, HB_Z + math.sin(a_) * 0.0048))
    rb = g.box("hb_ring", tuple(c_), (0.0017, 0.0002, 0.0005), "reticle")
    rb.data.transform(Matrix.Translation(c_) @ Matrix.Rotation(-a_ + math.pi / 2, 4, "Y") @ Matrix.Translation(-c_))
    hb_ring.append(rb)
add_variant("sight", g.join("sight_tmp", [hb_base, hb_win, hb_glass, hb_batt, hb_cap, hb_lever, hb_dot] + hb_hood + hb_ring + hb_btn), "B")

ir_base = g.box("ir_base", (0, sy0, sz0 + 0.004), (0.022, 0.020, 0.008), "anodized", bevel=0.0012)
ir_leaf = g.box("ir_leaf", (0, sy0 - 0.004, sz0 + 0.018), (0.020, 0.005, 0.022), "anodized")
cut(ir_leaf, cutters([g.tube_y("c", sy0 - 0.02, sy0 + 0.02, 0.0022, "recess", z=sz0 + 0.024, segments=16)]))
g.bevel(ir_leaf, 0.0010, 2)
FRONT_IRON_Y = HG_Y1 - 0.018
fz0 = BORE_Z + HG_H / 2 + RAIL_H - 0.0005
if_base = g.box("if_base", (0, FRONT_IRON_Y, fz0 + 0.004), (0.022, 0.016, 0.008), "anodized", bevel=0.0012)
if_ears = [g.box("if_ear", (sx * 0.008, FRONT_IRON_Y, fz0 + 0.016), (0.004, 0.006, 0.020), "anodized", bevel=0.0008) for sx in (1, -1)]
if_post = g.box("if_post", (0, FRONT_IRON_Y, fz0 + 0.014), (0.0025, 0.004, 0.018), "sight_orange")
add_variant("sight", g.join("sight_tmp", [ir_base, ir_leaf, if_base, if_post] + if_ears), "C")

# ---- オプション A: ライト(右側面)、B: レーザー
ox, oy, oz = SLOTS["option"]
# 共通の台座: ハンドガードの M-LOK 穴に付ける短いレール(金属、塗装色と分かれて見える)
def side_rail():
    base = g.box("opt_rail_base", (ox + 0.0016, oy, oz - 0.002), (0.0032, 0.042, 0.016), "anodized", bevel=0.0008)
    teeth = []
    for i in range(4):
        teeth.append(g.box("opt_rail_t", (ox + 0.0045, oy - 0.015 + i * 0.010, oz - 0.002), (0.0028, 0.0052, 0.016), "anodized", bevel=0.0005))
    return [base] + teeth


# A: ライト(SureFire M600 Scout 風): オフセットの台(つまみネジ付き)→ 1インチの本体 → 太いヘッド → 後ろのスイッチ
LX, LZ = ox + 0.021, oz + 0.004
lt_mount = g.prism("lt_mount", [(oy - 0.014, oz - 0.012), (oy + 0.014, oz - 0.012), (oy + 0.012, oz + 0.008), (oy - 0.012, oz + 0.008)],
                   0.012, "anodized", x=ox + 0.010)
g.bevel(lt_mount, 0.0015, 2)
lt_thumb = g.tube_x("lt_thumb", (ox + 0.006, oy, oz - 0.016), 0.004, 0.0055, "anodized", segments=8)
lt_body = g.tube_y("lt_body", oy - 0.040, oy + 0.022, 0.0112, "anodized", x=LX, z=LZ, segments=32)
lt_head = g.tube_y("lt_head", oy + 0.020, oy + 0.044, 0.0128, "anodized", x=LX, z=LZ, segments=36, radius1=0.0142)
lt_bezel = hollow_tube_y("lt_bezel", oy + 0.042, oy + 0.047, 0.0145, 0.0112, "steel_worn", z=LZ, x=LX)
lt_lens = g.tube_y("lt_lens", oy + 0.0435, oy + 0.0440, 0.0113, "glow", x=LX, z=LZ, segments=32)
lt_tail = g.tube_y("lt_tail", oy - 0.050, oy - 0.039, 0.0105, "rubber", x=LX, z=LZ, segments=28, radius1=0.0112)
lt_grooves = knurl_ring("lt_knurl", (LX, oy - 0.012, LZ), "y", 0.0112, 0.020, "anodized", n=24)
for o in (lt_body, lt_head, lt_tail):
    g.bevel(o, 0.0010, 2)
add_variant("option", g.join("option_tmp", side_rail() + [lt_mount, lt_thumb, lt_body, lt_head, lt_bezel, lt_lens, lt_tail] + lt_grooves), "A")

# B: 小型レーザー(四角い箱に窓が2つ: 赤いレーザーと照明用)。上面にスイッチ
ZX = ox + 0.016
lz_body = g.loft("lz_body", [g.ring_y(oy - 0.024, oz - 0.002, [(x + ZX, z) for (x, z) in RR(0.020, 0.024, 0.005, 3)]),
                             g.ring_y(oy + 0.024, oz - 0.002, [(x + ZX, z) for (x, z) in RR(0.020, 0.024, 0.005, 3)])], "anodized", smooth_angle=50)
cut(lz_body, cutters([g.tube_y("c", oy + 0.016, oy + 0.03, 0.0032, "recess", x=ZX, z=oz + 0.004, segments=20),
                      g.tube_y("c", oy + 0.016, oy + 0.03, 0.0040, "recess", x=ZX, z=oz - 0.007, segments=20)]))
g.bevel(lz_body, 0.0012, 2, angle=40)
lz_dot = g.tube_y("lz_dot", oy + 0.0190, oy + 0.0195, 0.0032, "reticle", x=ZX, z=oz + 0.004, segments=16)
lz_lens2 = g.tube_y("lz_lens2", oy + 0.0190, oy + 0.0195, 0.0040, "lens", x=ZX, z=oz - 0.007, segments=16)
lz_sw = g.box("lz_sw", (ZX, oy - 0.012, oz + 0.0115), (0.010, 0.014, 0.003), "rubber", bevel=0.001)
lz_adj = [g.tube_x("lz_adj", (ZX + 0.0105, oy - 0.006 + i * 0.010, oz - 0.002), 0.002, 0.0028, "steel_worn", segments=12) for i in range(2)]
add_variant("option", g.join("option_tmp", side_rail() + [lz_body, lz_dot, lz_lens2, lz_sw] + lz_adj), "B")

# ======================= まとめる =======================
root = g.empty("smg9", (0, 0, 0))
for p in fixed:
    g.attach(p, root)
for slot, objs in variants.items():
    s = g.empty("slot_" + slot, SLOTS[slot], root)
    for o in objs:
        g.attach(o, s)
points = {
    "muzzle": (0, BARREL_Y1 + 0.050, BORE_Z),
    "ejection_port": (REC_W / 2 + 0.004, 0.064, 0.040),
    "ads_eye": (0, SLOTS["sight"][1] - 0.021, OPT_Z),       # ドットサイト A の筒の後ろの中心
    "front_post_tip": (0, SLOTS["sight"][1] + 0.020, OPT_Z),
}
for k, v in points.items():
    g.empty(k, v, root)

print(f"[smg9] ポリゴン数(三角形・全候補込み): {g.poly_count()}")
print(f"[smg9] 部品: {len(fixed)} 固定 + " + ", ".join(f"{k}×{len(v)}" for k, v in variants.items()))

args = g.cli_args()
if args["out"]:
    g.export_glb(args["out"])
    print(f"[smg9] 書き出し: {args['out']}")
if args["render"]:
    # 確認画像は候補 A だけを出す(B 以降は隠す)
    for objs in variants.values():
        for o in objs[1:]:
            o.hide_render = True
            for c in o.children:
                c.hide_render = True
    g.render_views(args["render"], "smg9", ads_eye=Vector(points["ads_eye"]), front_post=Vector(points["front_post_tip"]), eye_dist=0.10)
    print(f"[smg9] 画像: {args['render']}")
