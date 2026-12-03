"""コア「ハウンド」(.357 リボルバー)と、そこに付ける拡張パーツのモデル。

ハウンド357(tools/blender/revolver.py)を元に、塗装と樹脂の配色にして、スパロウと同じ枠を付けた。
コアの性格: 一発が重い。弾詰まりしない。装弾数6でリロードが遅い。
パーツの役割は「伸ばす / 補う / 尖らせる」。銃身の下(ラグの下のレール)には近接枠がある。

動く部品(revolver.py と同じ): hammer(撃鉄)、trigger(引き金)、crane → cylinder(撃つたびに 60° 回る)→ ejector, round_k
枠と候補:
    barrel  A なし B ハンターバレル(伸ばす) C マグナポート(補う) D 2連ハンドキャノン(尖らせる)
    mag     A なし B スピードローダー2個(左のグリップ横。補う)
    sight   A アイアンサイト B ミニドット(上面) C スカウトスコープ(銃身のリブの上)
    stock   A なし B 折りたたみブレース
    melee   A なし B 銃剣 C ドリル
サイト・ストック・近接は共通パーツ(core_parts.py)。

実行(bpy):      python tools/blender/core_revolver.py --out assets/models/guns/core_revolver.glb --render tools/blender/renders
座標: Blender の +Y が銃口方向、+Z が上、+X が右。原点はグリップを握る所の上端。単位 m。
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunlib as g  # noqa: E402
import core_parts as cp  # noqa: E402
from gunshape import cut, cutters, flip_down, hollow_tube_y, rail, slot_x  # noqa: E402

from mathutils import Matrix, Vector  # noqa: E402

RR = g.rounded_rect
g.reset_scene()

# ======================= 基本寸法 =======================
# 設定画 docs/concept/revolver/rev_side.png(左側面)を 1px = 0.19mm として読み取った値。
# 原点は「引き金の上のフレーム下面」と「グリップ上端」の交点あたり。
BORE_Z = 0.043                 # 銃身の中心の高さ
CHAMBER_R = 0.0135             # シリンダー軸から薬室までの距離
CYL_AXIS_Z = BORE_Z - CHAMBER_R
CYL_R = 0.0195                 # シリンダーの半径(直径 39mm)
CYL_Y0, CYL_Y1 = 0.0135, 0.0535  # シリンダーの後端・前端
CHAMBER_HOLE = 0.0048
BARREL_Y0, BARREL_Y1 = 0.060, 0.176
BARREL_R = 0.0085
FRAME_TOP = 0.056
WIN_Y0, WIN_Y1, WIN_Z0, WIN_Z1 = 0.0125, 0.0525, 0.0085, 0.0500  # シリンダーの窓
CRANE_P = (-0.0135, 0.0065)    # クレーンの回転軸(X, Z)。銃身と平行。ここを中心に左下へ振り出す
CRANE_SWING_DEG = 95.0         # 振り出す角度(Godot 側の revolver_rig.gd と同じ)
ROD_Y1 = 0.104                 # 押し棒の先端
CHAMBER_ANGLES = [math.radians(90 + 60 * k) for k in range(6)]  # 0 番が一番上(銃身の後ろ)

# ======================= 照準像の設計(構えた画面から逆算) =======================
ADS_VFOV_DEG = 52.0
SCREEN_H = 900
EYE_DIST = 0.24                # 目から照門まで(data/guns/revolver357.tres の ads_eye_dist と同じ)
PX_PER_RAD = (SCREEN_H / 2) / math.tan(math.radians(ADS_VFOV_DEG / 2))
REAR_Y, FRONT_Y = 0.004, 0.166
FRONT_DIST = EYE_DIST + (FRONT_Y - REAR_Y)
SIGHT_PX = dict(notch_w=58, notch_depth=26, rear_w=150, post_w=18)
NOTCH_TOP = 0.0645             # 上面(0.056)より 8.5mm 上。撃鉄の頭(0.054)が溝を塞がない高さ


def at_rear(px):
    return px / PX_PER_RAD * EYE_DIST


def at_front(px):
    return px / PX_PER_RAD * FRONT_DIST


NOTCH_W, NOTCH_DEPTH, REAR_W = at_rear(SIGHT_PX["notch_w"]), at_rear(SIGHT_PX["notch_depth"]), at_rear(SIGHT_PX["rear_w"])
POST_W = at_front(SIGHT_PX["post_w"])
POST_TIP = NOTCH_TOP
print(f"[core_revolver] 照準: 溝 幅{NOTCH_W * 1000:.1f} 深さ{NOTCH_DEPTH * 1000:.1f} 照門幅{REAR_W * 1000:.1f} 照星 幅{POST_W * 1000:.1f} (mm)")


def capsule(ax, az, bx, bz, r, n=8):
    """(ax,az) と (bx,bz) を結ぶ丸い板の輪郭(XZ 面)。"""
    ang = math.atan2(bz - az, bx - ax)
    pts = []
    for i in range(n + 1):
        t = ang + math.pi / 2 + math.pi * i / n
        pts.append((ax + r * math.cos(t), az + r * math.sin(t)))
    for i in range(n + 1):
        t = ang - math.pi / 2 + math.pi * i / n
        pts.append((bx + r * math.cos(t), bz + r * math.sin(t)))
    return pts


def capsule_y(name, y0, y1, r, mat):
    """クレーンの腕の形を Y 方向に押し出す。"""
    px, pz = CRANE_P
    return g.loft(name, [g.ring_y(y0, 0.0, capsule(px, pz, 0.0, CYL_AXIS_Z, r)),
                         g.ring_y(y1, 0.0, capsule(px, pz, 0.0, CYL_AXIS_Z, r))], mat, smooth_angle=50)


# ======================= フレーム(動かない本体。横から見た形を1枚で作り、窓と溝を削る) =======================
FW = 0.026  # フレームの厚み(シリンダー直径 39mm より細く、シリンダーが左右に張り出して見える)
# 後ろの形は設定画どおり: 照門の下から斜めに落ちる肩 → 撃鉄の下で「く」の字にえぐれる → グリップの背へ
# 前の下側はシリンダーと同心の円弧(シリンダー周りが丸い塊に見えるように)
BELLY_R = 0.0345
_belly = [(CYL_Y0 + 0.020 + BELLY_R * math.cos(a), CYL_AXIS_Z + BELLY_R * math.sin(a))
          for a in [math.radians(-8 - 112 * i / 10) for i in range(11)]]
frame_body = g.prism("frame_body", [
    (0.070, FRAME_TOP), (0.070, 0.034)] + _belly + [  # 前(銃身の付け根)→ 丸い腹
    (0.004, 0.0005), (-0.012, 0.006), (-0.026, 0.016), (-0.034, 0.022),                 # 下 → 後ろ(グリップに隠れる)
    (-0.035, 0.026), (-0.029, 0.0275), (-0.022, 0.0285), (-0.017, 0.031),              # グリップの背の上端 → えぐれ
    (-0.0145, 0.036), (-0.0128, 0.041), (-0.0095, 0.047), (-0.0055, 0.0525), (-0.002, FRAME_TOP),  # 斜めの肩
], FW, "paint")
g.cut(frame_body, g.box("c", (0, (WIN_Y0 + WIN_Y1) / 2, (WIN_Z0 + WIN_Z1) / 2),
                        (0.05, WIN_Y1 - WIN_Y0, WIN_Z1 - WIN_Z0), "recess"))            # シリンダーの窓
g.cut(frame_body, g.box("c", (0, -0.019, 0.047), (0.0085, 0.042, 0.050), "recess"))  # 撃鉄の溝
# クレーンの腕が収まる切り欠き(左へ抜ける)
g.cut(frame_body, capsule_y("c", WIN_Y1 - 0.001, 0.0612, 0.0063, "recess"))
g.cut(frame_body, g.box("c", (-0.022, 0.057, 0.008), (0.020, 0.0092, 0.020), "recess"))
g.bevel(frame_body, 0.0030, 3, angle=40)  # 丸めの面取り(角に光が回って箱に見えにくい)
# シリンダーの周りの黒い輪(左右の側面に少し浮かせる)。窓とクレーンの切り欠きで切る
_rc = (CYL_Y0 + 0.020, CYL_AXIS_Z)
cyl_ring = hollow_tube_y("cyl_ring", -(FW / 2 + 0.0005), FW / 2 + 0.0005, 0.0322, 0.0300, "anodized", segments=56)
cyl_ring.data.transform(Matrix.Translation((0, _rc[0], _rc[1])) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
g.cut(cyl_ring, g.box("c", (0, (WIN_Y0 + WIN_Y1) / 2, (WIN_Z0 + WIN_Z1) / 2), (0.05, WIN_Y1 - WIN_Y0 + 0.002, WIN_Z1 - WIN_Z0 + 0.002), "recess"))
g.cut(cyl_ring, capsule_y("c", WIN_Y1 - 0.001, 0.0615, 0.0068, "recess"))
g.cut(cyl_ring, g.box("c", (0, 0.03, FRAME_TOP + 0.010), (0.05, 0.1, 0.020), "recess"))   # 上面にはみ出さない
# 用心鉄(下が平らぎみの輪)
guard_path = [(0, 0.044, 0.002)]
for i in range(15):  # 前の縦棒から、丸く後ろへ回る
    t = math.pi * i / 14
    guard_path.append((0, 0.024 + 0.020 * math.copysign(abs(math.cos(t)) ** 0.75, math.cos(t)), -0.010 - 0.016 * math.sin(t) ** 0.55))
guard_path.append((0, 0.004, 0.002))
guard = g.sweep_yz("trigger_guard", guard_path,
                   RR(0.009, 0.0050, 0.0020, 2), "paint")
# シリンダーを外すラッチ(左側、シリンダーの後ろ)
latch = g.box("cylinder_latch", (-(FW / 2 + 0.0015), 0.002, 0.031), (0.006, 0.013, 0.008), "anodized", bevel=0.0015)
# 側面のネジ(右と左)
screws = [g.tube_x(f"side_screw_{i}", (sx * (FW / 2 + 0.0003), py, pz), 0.002, 0.0026, "steel_worn", segments=14)
          for i, (sx, py, pz) in enumerate([(1, -0.020, 0.024), (1, 0.004, 0.005), (1, 0.062, 0.030), (-1, -0.020, 0.024)])]
# ストックの差し込み口(グリップ背面の上。コア共通の規格)
STOCK_P = (0, -0.043, 0.004)
sock = cp.stock_socket(STOCK_P[1], STOCK_P[2])
sock_base = g.prism("stock_base", [(-0.031, 0.024), (-0.0395, 0.020), (-0.045, -0.006), (-0.042, -0.012), (-0.033, -0.008)],
                    0.020, "anodized", bevel=0.0015)
frame = g.join("frame", [frame_body, cyl_ring, guard, latch, sock, sock_base] + screws)

# ======================= 照門(トップストラップ後端の四角い調整式) =======================
rear_sight = g.box("rear_sight_body", (0, REAR_Y, (FRAME_TOP + NOTCH_TOP) / 2), (REAR_W, 0.012, NOTCH_TOP - FRAME_TOP + 0.001),
                   "anodized", bevel=0.0012)
g.cut(rear_sight, g.box("c", (0, REAR_Y, NOTCH_TOP), (NOTCH_W, 0.03, NOTCH_DEPTH * 2), "recess"))
rs_screw = g.tube_x("rear_sight_screw", (REAR_W / 2 + 0.001, REAR_Y, (FRAME_TOP + NOTCH_TOP) / 2), 0.002, 0.0022, "steel_worn",
                    segments=12)

# ======================= 銃身(上にベンチリブ、下に押し棒を覆う長いラグ) =======================
barrel = g.tube_y("barrel_tube", BARREL_Y0, BARREL_Y1, BARREL_R, "steel", z=BORE_Z, segments=32)
g.cut(barrel, g.tube_y("c", BARREL_Y1 - 0.010, BARREL_Y1 + 0.01, 0.0045, "recess", z=BORE_Z, segments=20))  # 銃口
RIB_Z, RIB_H = BORE_Z + 0.0095, 0.0055
RIB_TOP = RIB_Z + RIB_H / 2
rib = g.box("barrel_rib", (0, (BARREL_Y0 + BARREL_Y1) / 2, RIB_Z), (0.0085, BARREL_Y1 - BARREL_Y0, RIB_H), "paint", bevel=0.001)
for yc in (0.084, 0.108, 0.132):  # ベンチリブの長い穴
    g.cut(rib, g.box("c", (0, yc, RIB_Z - 0.0008), (0.02, 0.016, 0.0030), "recess"))
LUG_Z0 = 0.020
# 断面は下が丸い(四角い箱に見えないように)。上半分は銃身に埋まる
LUG_SEC = RR(0.0165, BORE_Z - LUG_Z0, 0.0078, 5)
lug = g.loft("barrel_lug", [g.ring_y(BARREL_Y0, (BORE_Z + LUG_Z0) / 2, LUG_SEC),
                            g.ring_y(BARREL_Y1, (BORE_Z + LUG_Z0) / 2, LUG_SEC)], "paint", smooth_angle=50)
g.cut(lug, g.tube_y("c", BARREL_Y0 - 0.001, ROD_Y1 + 0.002, 0.0045, "recess", z=CYL_AXIS_Z, segments=20))   # 押し棒の通る穴
g.cut(lug, g.box("c", (0, (0.068 + ROD_Y1 + 0.002) / 2, CYL_AXIS_Z), (0.03, ROD_Y1 + 0.002 - 0.068, 0.0072), "recess"))  # 横から見える窓
# 照星(リブの上のランプ)
front_sight = g.prism("front_sight", [(FRONT_Y - 0.016, RIB_TOP - 0.0005), (FRONT_Y - 0.002, POST_TIP), (FRONT_Y + 0.004, POST_TIP),
                                      (FRONT_Y + 0.006, RIB_TOP - 0.0005)], POST_W, "steel_worn", bevel=0.0006)
# 照星のオレンジ: 後ろ側の斜面の上 35% に、斜面から少し浮かせた板として貼る(構えたとき縦に数 px 見えるように)
_ay, _az = FRONT_Y - 0.016, RIB_TOP - 0.0005
_by, _bz = FRONT_Y - 0.002, POST_TIP
_cy, _cz = _by - (_by - _ay) * 0.35, _bz - (_bz - _az) * 0.35
_l = math.hypot(_by - _ay, _bz - _az)
_ny, _nz = -(_bz - _az) / _l * 0.0004, (_by - _ay) / _l * 0.0004   # 斜面の外向き(後ろ上)へ 0.4mm
sight_dot = g.prism("front_sight_insert", [(_cy + _ny, _cz + _nz), (_by + _ny, _bz + _nz + 0.0002), (FRONT_Y + 0.0015, POST_TIP + 0.0002),
                                           (FRONT_Y + 0.0015, _cz)], POST_W + 0.0004, "sight_orange")
bore = g.tube_y("bore_dark", BARREL_Y1 - 0.011, BARREL_Y1 - 0.009, 0.0046, "recess", z=BORE_Z, segments=20)
# ラグの下のレール(近接枠)
RAIL_TOP = LUG_Z0 + 0.0004
RAIL_BOT = RAIL_TOP - 0.0065
RAIL_FRONT = BARREL_Y1 - 0.004


def lug_rail(y0, y1, top=RAIL_TOP):
    r = rail("lug_rail", y0, y1, 0.0, mat="anodized")
    flip_down(r, top)
    return r


def barrel_collar():
    """銃身の付け根の段: フレームと同じ色の太い襟(中央の量感を前へつなぐ)。"""
    z0, z1 = LUG_Z0 - 0.0025, RIB_TOP + 0.0015
    c = g.loft("barrel_collar", [g.ring_y(y, (z0 + z1) / 2, RR(w, z1 - z0, 0.0065, 4)) for (y, w) in
                                 ((BARREL_Y0 + 0.008, 0.0232), (BARREL_Y0 + 0.014, 0.0232), (BARREL_Y0 + 0.017, 0.0200))],
               "paint", smooth_angle=40)
    g.bevel(c, 0.0008, 2, angle=50)
    return c


# 銃身はすべて差し替え(barrel 枠)。A がこの標準銃身
barrel_std_parts = [barrel, rib, lug, bore, lug_rail(0.122, RAIL_FRONT), barrel_collar(), front_sight, sight_dot]

# ======================= グリップ(木。設定画のように下へ広がる) =======================
gt, gb = Vector((0, -0.017, 0.016)), Vector((0, -0.044, -0.060))
axis = (gb - gt).normalized()
fwd = Vector((0, -axis.z, axis.y))
grip_rings = []
# (位置, 幅, 前後の奥行き, 前後のずれ): 肩で広く → 中指の上でくびれ → 手のひらで膨らみ → 底で広がる
for t, w, d, o in [(0.0, 0.028, 0.034, 0.000), (0.10, 0.033, 0.042, -0.002), (0.30, 0.031, 0.036, 0.001),
                   (0.55, 0.035, 0.043, -0.001), (0.80, 0.036, 0.047, -0.003), (0.95, 0.034, 0.050, -0.004),
                   (1.0, 0.030, 0.047, -0.004)]:
    grip_rings.append(g.ring(gt + (gb - gt) * t + fwd * o, (1, 0, 0), fwd, RR(w, d, w * 0.45, 5)))
grip = g.loft("grip", grip_rings, "polymer", smooth_angle=60)
g.bevel(grip, 0.003, 3, angle=50)
grip.name = "grip"

# ======================= 撃鉄(軸: X、原点は軸ピン。+ に回すと起きる) =======================
HAMMER_PIVOT = (0, -0.008, 0.028)
hammer = g.prism("hammer", [(-0.004, 0.022), (0.001, 0.030), (0.001, 0.048), (-0.005, 0.0525), (-0.013, 0.0538),
                            (-0.022, 0.0540), (-0.030, 0.0548), (-0.036, 0.0545), (-0.039, 0.0520), (-0.033, 0.0495),
                            (-0.025, 0.0475), (-0.018, 0.0425), (-0.014, 0.034), (-0.013, 0.024)],
                 0.0075, "steel_worn", bevel=0.0008)
for k in range(4):  # 指をかける所の刻み
    g.cut(hammer, g.box("c", (0, -0.024 - k * 0.0035, 0.0545), (0.02, 0.0012, 0.003), "recess"))
hammer_pin = g.tube_x("hammer_pin", (0, HAMMER_PIVOT[1], HAMMER_PIVOT[2]), 0.0345, 0.0024, "steel_worn", segments=12)
g.set_pivot(hammer, HAMMER_PIVOT)

# ======================= 引き金(軸: X。- に回すと引かれる) =======================
TRIGGER_PIVOT = (0, 0.021, 0.001)
trigger = g.prism("trigger", [(0.017, 0.004), (0.025, 0.004), (0.024, -0.006), (0.026, -0.016), (0.031, -0.022),
                              (0.027, -0.0235), (0.019, -0.016), (0.016, -0.006)], 0.0075, "steel_worn", bevel=0.0008)
g.set_pivot(trigger, TRIGGER_PIVOT)

# ======================= シリンダー(6発) =======================
cyl = g.tube_y("cylinder_body", CYL_Y0, CYL_Y1, CYL_R, "steel_bright", z=CYL_AXIS_Z, segments=48)
g.bevel(cyl, 0.0015, 2, angle=30)
for a in CHAMBER_ANGLES:  # 薬室
    g.cut(cyl, g.tube_y("c", CYL_Y0 - 0.002, CYL_Y1 + 0.002, CHAMBER_HOLE, "recess",
                        x=CHAMBER_R * math.cos(a), z=CYL_AXIS_Z + CHAMBER_R * math.sin(a), segments=20))
for a in CHAMBER_ANGLES:  # 溝(フルート)。薬室と薬室の間、前から後ろの手前まで
    b = a + math.radians(30)
    g.cut(cyl, g.tube_y("c", CYL_Y0 + 0.011, CYL_Y1 + 0.01, 0.0040, "recess",
                        x=(CYL_R + 0.0012) * math.cos(b), z=CYL_AXIS_Z + (CYL_R + 0.0012) * math.sin(b), segments=16))
g.cut(cyl, g.tube_y("c", CYL_Y0 - 0.001, CYL_Y0 + 0.0022, 0.0100, "recess", z=CYL_AXIS_Z, segments=24))  # 星形の板の座
cylinder = cyl
cylinder.name = "cylinder"
g.set_pivot(cylinder, (0, CYL_Y0, CYL_AXIS_Z))

# エジェクター: 星形の板 + 押し棒(シリンダー軸の上)。後ろへ滑って薬莢を押し出す
star = g.tube_y("ejector_star", CYL_Y0 - 0.0002, CYL_Y0 + 0.0020, 0.0096, "steel_worn", z=CYL_AXIS_Z, segments=24)
rod = g.tube_y("ejector_rod", CYL_Y1, ROD_Y1, 0.0032, "steel_worn", z=CYL_AXIS_Z, segments=16)
rod_head = g.tube_y("ejector_rod_head", ROD_Y1 - 0.007, ROD_Y1, 0.0041, "steel_worn", z=CYL_AXIS_Z, segments=16)
ejector = g.join("ejector", [star, rod, rod_head])
g.set_pivot(ejector, (0, CYL_Y0, CYL_AXIS_Z))

# 弾: 薬莢(縁・雷管つき)と弾頭。薬室ごとに1つ
rounds = []
for k, a in enumerate(CHAMBER_ANGLES):
    x, z = CHAMBER_R * math.cos(a), CYL_AXIS_Z + CHAMBER_R * math.sin(a)
    case = g.tube_y("case", CYL_Y0, CYL_Y0 + 0.033, 0.0046, "brass", x=x, z=z, segments=16)
    rim = g.tube_y("rim", CYL_Y0 - 0.0013, CYL_Y0, 0.0055, "brass", x=x, z=z, segments=16)
    primer = g.tube_y("primer", CYL_Y0 - 0.0016, CYL_Y0 - 0.0012, 0.0020, "primer", x=x, z=z, segments=12)
    rnd = g.join(f"round_{k}", [case, rim, primer])
    g.set_pivot(rnd, (x, CYL_Y0, z))
    bullet = g.tube_y(f"bullet_{k}", CYL_Y0 + 0.033, CYL_Y0 + 0.040, 0.0044, "copper", x=x, z=z, segments=16, radius1=0.0026)
    g.set_pivot(bullet, (x, CYL_Y0 + 0.033, z))
    g.attach(bullet, rnd)
    rounds.append(rnd)

# ======================= クレーン(シリンダーを振り出す腕) =======================
px, pz = CRANE_P
arm = capsule_y("crane_arm", CYL_Y1 + 0.0003, 0.0600, 0.0055, "paint")
sleeve = g.tube_y("crane_sleeve", CYL_Y1, 0.0605, 0.0042, "steel", x=px, z=pz, segments=16)
crane = g.join("crane", [arm, sleeve])
g.set_pivot(crane, (px, CYL_Y0, pz))

# 親子: crane → cylinder → (ejector, round_k → bullet_k)
g.attach(cylinder, crane)
g.attach(ejector, cylinder)
for rnd in rounds:
    g.attach(rnd, cylinder)


# 銘板: グリップの右面(名前の刻印はゲーム側で付ける)。銃身を差し替えても残る場所
_np_c = gt + (gb - gt) * 0.47 + fwd * 0.001
_np_x0, _np_x1 = 0.0158, 0.0176
_np_sec = RR(0.034, 0.011, 0.0025, 3)
nameplate = g.loft("nameplate_body", [g.ring((_np_x0, _np_c.y, _np_c.z), axis, fwd, _np_sec),
                                      g.ring((_np_x1, _np_c.y, _np_c.z), axis, fwd, _np_sec)], "plate", smooth_angle=30)
g.bevel(nameplate, 0.0003, 1, angle=30)
nameplate.name = "nameplate"
g.set_pivot(nameplate, (_np_x1, _np_c.y, _np_c.z))

# 照門はスコープを付けると台座に隠れるので消す
rs_holder = g.empty("hidewhen_sight_C", (0, REAR_Y, FRAME_TOP))
g.attach(rear_sight, rs_holder)
g.attach(rs_screw, rs_holder)
fixed = [frame, rs_holder, grip, hammer, hammer_pin, trigger, crane, nameplate]


def circle(r, n=24):
    return [(r * math.cos(math.tau * k / n), r * math.sin(math.tau * k / n)) for k in range(n)]


def disk_cut_y(y0, y1, r, z, x=0.0, n=24):
    return g.loft("c", [g.ring_y(y0, z, circle(r, n), x=x), g.ring_y(y1, z, circle(r, n), x=x)], "recess", smooth_angle=60)


# ======================= 差し替えパーツ =======================
# 銃身はコアの銃身ごと置き換える(A 標準 B ハンター C 2連ハンドキャノン D ハンドガトリング)。
# マズル(先端)と近接(下のレール)は銃身ごとに位置が違うので、各銃身の子に入れ子の枠を持つ:
#   barrel_B の子に slot_muzzle__B(muzzle_A__B …)と slot_melee__B(melee_A__B …)。"__" 以降は区別用の接尾辞。
SIGHT_P = (0, 0.034, FRAME_TOP)
MAG_P = (-0.018, -0.032, -0.012)
SLOTS = {
    "barrel": (0, BARREL_Y0, BORE_Z),
    "mag": MAG_P,
    "sight": SIGHT_P,
    "stock": STOCK_P,
}
variants = {k: [] for k in SLOTS}


def add_variant(slot, obj, label):
    obj.name = f"{slot}_{label}"
    obj.data.name = obj.name
    g.set_pivot(obj, SLOTS[slot])
    variants[slot].append(obj)
    return obj


def add_empty(slot, label):
    e = g.empty(f"{slot}_{label}", SLOTS[slot])
    variants[slot].append(e)
    return e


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
        ("A", None, None), ("B", cp.bayonet(rf, top, bot), None), ("C", cp.drill(rf, top, bot), None)])


by = BARREL_Y1

# ---- 銃身 A: 標準(コアの銃身)
bA = add_variant("barrel", g.join("barrel_tmp", barrel_std_parts), "A")
mark(bA, "front_post_tip__A", (0, FRONT_Y, POST_TIP))
muzzle_slot(bA, "A", by, [(BORE_Z, BARREL_R)])
melee_slot(bA, "A", RAIL_FRONT, RAIL_TOP)

# ---- 銃身 B: ハンターバレル(伸ばす)。リブとラグごと長い1本の銃身
HB1 = by + 0.090
hb_tube = g.tube_y("hb_tube", BARREL_Y0, HB1, BARREL_R, "steel", z=BORE_Z, segments=32)
cut(hb_tube, cutters([disk_cut_y(HB1 - 0.010, HB1 + 0.01, 0.0045, BORE_Z)]))
hb_rib = g.box("hb_rib", (0, (BARREL_Y0 + HB1) / 2, RIB_Z), (0.0085, HB1 - BARREL_Y0, RIB_H), "paint", bevel=0.001)
cut(hb_rib, cutters([g.box("c", (0, yc, RIB_Z - 0.0008), (0.02, 0.018, 0.0030), "recess") for yc in (0.086, 0.116, 0.146, 0.176, 0.206, 0.236)]))
_lc = (BORE_Z + LUG_Z0) / 2
hb_lug = g.loft("hb_lug", [g.ring_y(BARREL_Y0, _lc, LUG_SEC), g.ring_y(HB1 - 0.030, _lc, LUG_SEC),
                           g.ring_y(HB1 - 0.010, _lc + 0.005, RR(0.0165, BORE_Z - LUG_Z0 - 0.010, 0.0065, 5))], "paint", smooth_angle=50)
cut(hb_lug, cutters([g.tube_y("c", BARREL_Y0 - 0.001, ROD_Y1 + 0.002, 0.0045, "recess", z=CYL_AXIS_Z, segments=20),
                     g.box("c", (0, (0.068 + ROD_Y1 + 0.002) / 2, CYL_AXIS_Z), (0.03, ROD_Y1 + 0.002 - 0.068, 0.0072), "recess")]))
hb_bore = g.tube_y("hb_bore", HB1 - 0.011, HB1 - 0.009, 0.0046, "recess", z=BORE_Z, segments=20)
hb_fs = g.prism("hb_fs", [(HB1 - 0.020, RIB_TOP - 0.0005), (HB1 - 0.008, POST_TIP), (HB1 - 0.003, POST_TIP), (HB1 - 0.001, RIB_TOP - 0.0005)],
                POST_W, "steel_worn", bevel=0.0006)
hb_fs_dot = g.box("hb_fs_dot", (0, HB1 - 0.0085, POST_TIP - 0.002), (POST_W + 0.0004, 0.0012, 0.003), "sight_orange")
bB = add_variant("barrel", g.join("barrel_tmp", [hb_tube, hb_rib, hb_lug, hb_bore, hb_fs, hb_fs_dot, barrel_collar(),
                                                 lug_rail(0.150, HB1 - 0.034)]), "B")
mark(bB, "front_post_tip__B", (0, HB1 - 0.006, POST_TIP))
muzzle_slot(bB, "B", HB1, [(BORE_Z, BARREL_R)])
melee_slot(bB, "B", HB1 - 0.034, RAIL_TOP)

# ---- 銃身 C: 2連ハンドキャノン(尖らせる)。フレームの前が丸ごと砲の箱になり、上下2本の太い砲身が伸びる
HC0, HC1 = 0.066, 0.120
CN_ZS, CN_R = (0.052, 0.020), 0.0135
CN1 = 0.300
HC_Z0, HC_Z1 = 0.003, 0.064
hc_box = g.loft("hc_box", [g.ring_y(y, (HC_Z0 + HC_Z1) / 2, RR(w, (HC_Z1 - HC_Z0) * hs, 0.010, 4)) for (y, w, hs) in
                           ((HC0, 0.026, 0.96), (HC0 + 0.010, 0.046, 1.0), (HC1 - 0.006, 0.046, 1.0), (HC1, 0.042, 0.94))],
                "paint", smooth_angle=35)
cut(hc_box, cutters([g.box("c", (sx * 0.023, (HC0 + HC1) / 2 + 0.004, (HC_Z0 + HC_Z1) / 2), (0.004, 0.034, 0.046), "recess") for sx in (1, -1)]))
g.bevel(hc_box, 0.0008, 2, angle=50)
hc_plates = [g.box("hc_plate", (sx * 0.0215, (HC0 + HC1) / 2 + 0.004, (HC_Z0 + HC_Z1) / 2), (0.0025, 0.032, 0.044), "anodized", bevel=0.0008)
             for sx in (1, -1)]
hc_bolts = [g.tube_x("hc_bolt", (sx * 0.0232, yy, zz), 0.002, 0.0026, "steel_worn", segments=6)
            for sx in (1, -1) for yy in (HC0 + 0.020, HC1 - 0.008) for zz in (0.014, 0.054)]
hc_parts = [hc_box] + hc_plates + hc_bolts
for cz in CN_ZS:
    hc_parts.append(g.tube_y("cn_tube", HC1 - 0.002, CN1 - 0.020, CN_R, "steel", z=cz, segments=36))
    bell = hollow_tube_y("cn_bell", CN1 - 0.024, CN1, CN_R + 0.0035, CN_R - 0.003, "anodized", z=cz, segments=40)
    g.bevel(bell, 0.0012, 2)
    hc_parts += [bell, g.tube_y("cn_bell_ring", CN1 - 0.022, CN1 - 0.017, CN_R + 0.0040, "paint", z=cz, segments=40),
                 g.tube_y("cn_bore", CN1 - 0.022, CN1 - 0.021, CN_R - 0.0025, "recess", z=cz, segments=24)]
_cm = sum(CN_ZS) / 2
_csec = RR(2 * CN_R + 0.006, CN_ZS[0] - CN_ZS[1] + 2 * CN_R + 0.006, CN_R + 0.002, 6)
for yy in (HC1 + 0.050, HC1 + 0.115):            # 2本の砲身をまとめて締める板
    rr = g.loft("cn_clamp", [g.ring_y(yy, _cm, _csec), g.ring_y(yy + 0.012, _cm, _csec)], "anodized", smooth_angle=50)
    g.bevel(rr, 0.0010, 2)
    hc_parts.append(rr)
hc_parts.append(g.box("hc_web", (0, (HC1 + CN1 - 0.03) / 2, _cm), (0.010, CN1 - 0.03 - HC1, 0.014), "anodized", bevel=0.002))
hc_shield = g.box("hc_shield", (0, (HC1 + CN1 - 0.04) / 2, CN_ZS[0] + CN_R + 0.003), (0.022, CN1 - 0.05 - HC1, 0.004), "anodized", bevel=0.0015)
cut(hc_shield, cutters([g.box("c", (0, HC1 + 0.020 + i * 0.026, CN_ZS[0] + CN_R + 0.003), (0.012, 0.012, 0.010), "recess") for i in range(6)]))
hc_fs = g.prism("hc_fs", [(CN1 - 0.060, CN_ZS[0] + CN_R + 0.004), (CN1 - 0.050, POST_TIP + 0.006), (CN1 - 0.046, POST_TIP + 0.006),
                          (CN1 - 0.042, CN_ZS[0] + CN_R + 0.004)], POST_W, "steel_worn", bevel=0.0006)
hc_parts += [hc_shield, hc_fs, lug_rail(HC0 + 0.010, HC1 - 0.004, top=HC_Z0)]
bC = add_variant("barrel", g.join("barrel_tmp", hc_parts), "C")
mark(bC, "front_post_tip__C", (0, CN1 - 0.048, POST_TIP + 0.006))
muzzle_slot(bC, "C", CN1, [(cz, CN_R + 0.0035) for cz in CN_ZS])
melee_slot(bC, "C", HC1 - 0.004, HC_Z0)

# ---- 銃身 D: ハンドガトリング(尖らせる)。フレームの前に箱、6本の銃身が回る(spin: 回転軸は銃身の中心線)
GT0, GT1 = 0.096, 0.252
GT_RING, GT_R = 0.0112, 0.0042
gd_box = g.loft("gt_box", [g.ring_y(y, BORE_Z - 0.004, RR(w, 0.056 * hs, 0.012, 4)) for (y, w, hs) in
                           ((HC0, 0.026, 0.92), (HC0 + 0.008, 0.042, 1.0), (GT0 - 0.004, 0.042, 1.0), (GT0, 0.038, 0.94))],
                "paint", smooth_angle=35)
cut(gd_box, cutters([g.box("c", (0, HC0 + 0.014 + i * 0.006, BORE_Z + 0.024), (0.030, 0.0030, 0.010), "recess") for i in range(3)]))
g.bevel(gd_box, 0.0008, 2, angle=50)
gd_hanger = g.box("gt_hanger", (0, (GT0 + 0.172) / 2, 0.019), (0.012, 0.172 - GT0 + 0.004, 0.010), "anodized", bevel=0.002)
gd_bearing = hollow_tube_y("gt_bearing", 0.166, 0.178, 0.0195, 0.0168, "paint", z=BORE_Z, segments=48)
g.bevel(gd_bearing, 0.0008, 2)
gd_motor = g.tube_x("gt_motor", (-0.022, HC0 + 0.016, BORE_Z - 0.012), 0.010, 0.0085, "anodized", segments=24)
gd_parts = [gd_box, gd_hanger, gd_bearing, gd_motor, lug_rail(GT0 + 0.010, 0.164, top=0.014)]
bD = add_variant("barrel", g.join("barrel_tmp", gd_parts), "D")
spin_parts = [g.tube_y("gt_shaft", GT0 - 0.002, GT1 - 0.004, 0.0032, "steel_worn", z=BORE_Z, segments=16)]
for k in range(6):
    a = math.tau * k / 6
    x, z = GT_RING * math.cos(a), BORE_Z + GT_RING * math.sin(a)
    t = g.tube_y("gt_barrel", GT0 - 0.002, GT1, GT_R, "steel", x=x, z=z, segments=20)
    cut(t, cutters([disk_cut_y(GT1 - 0.008, GT1 + 0.01, 0.0024, z, x=x, n=16)]))
    spin_parts.append(t)
for yy, mat in ((0.130, "anodized"), (0.214, "anodized"), (GT1 - 0.010, "paint")):
    disc = g.tube_y("gt_clamp", yy, yy + 0.007, 0.0172, mat, z=BORE_Z, segments=48)
    cut(disc, cutters([disk_cut_y(yy - 0.01, yy + 0.02, GT_R + 0.0002, BORE_Z + GT_RING * math.sin(math.tau * k / 6),
                                  x=GT_RING * math.cos(math.tau * k / 6), n=16) for k in range(6)]))
    g.bevel(disc, 0.0007, 2)
    spin_parts.append(disc)
spin = g.join("spin", spin_parts)
g.set_pivot(spin, (0, GT0, BORE_Z))
g.attach(spin, bD)
mark(bD, "front_post_tip__D", (0, 0.172, BORE_Z + 0.0195))
muzzle_slot(bD, "D", GT1, [(BORE_Z, 0.0172)])
melee_slot(bD, "D", 0.164, 0.014)

# ---- マガジン: スピードローダー(グリップ左横のホルダーに2個)。リロードの遅さを補う
add_empty("mag", "A")
sl_parts = []
_sl_c = [gt + (gb - gt) * t for t in (0.30, 0.68)]
_sl_c = [(c.y + 0.002, c.z) for c in _sl_c]
# ホルダー: 2つの丸い受け皿をつないだ8の字の板(グリップの左面に当てる)+ 受け皿の縁 + 上下の留め具
holder = g.prism("sl_holder", capsule(_sl_c[0][0], _sl_c[0][1], _sl_c[1][0], _sl_c[1][1], 0.0205, n=12), 0.004, "paint",
                 x=-0.0185, bevel=0.0012)
sl_parts.append(holder)
for (yc, zc) in _sl_c:
    cup = hollow_tube_y("sl_cup", -0.0030, 0.0030, 0.0198, 0.0176, "polymer", segments=40)
    cup.data.transform(Matrix.Translation((-0.0225, yc, zc)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
    sl_parts.append(cup)
for (yc, zc), dz in ((_sl_c[0], 0.020), (_sl_c[1], -0.020)):
    sl_parts.append(g.box("sl_clip", (-0.0160, yc, zc + dz), (0.006, 0.010, 0.005), "anodized", bevel=0.0012))
for (yc, zc) in _sl_c:
    body = g.tube_x("sl_body", (-0.0255, yc, zc), 0.012, 0.0172, "anodized", segments=36)
    g.bevel(body, 0.0010, 2)
    knob = g.tube_x("sl_knob", (-0.0335, yc, zc), 0.005, 0.0060, "steel_worn", segments=20)
    sl_parts += [body, knob]
    for k in range(6):            # 弾頭(外向き)
        a = math.tau * k / 6 + math.pi / 6
        by_, bz_ = yc + math.cos(a) * 0.0105, zc + math.sin(a) * 0.0105
        sl_parts.append(g.tube_x("sl_case", (-0.0325, by_, bz_), 0.004, 0.0046, "brass", segments=16))
        tipc = g.tube_y("sl_tip", -0.0040, 0.0, 0.0044, "copper", segments=16, radius1=0.0024)
        tipc.data.transform(Matrix.Translation((-0.0385, by_, bz_)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
        sl_parts.append(tipc)
add_variant("mag", g.join("mag_tmp", sl_parts), "B")

# ---- サイト: A アイアン(コアのまま) B ミニドット(上面) C スカウトスコープ(リブの上)
add_empty("sight", "A")
sight_b, RD_Z = cp.minidot(SIGHT_P[1], FRAME_TOP)
add_variant("sight", sight_b, "B")
sc_obj, SC_Z = cp.scope(0.030, FRAME_TOP, length=0.056)
add_variant("sight", sc_obj, "C")
# 構えたときの目の位置(サイトごと)
mark(variants["sight"][0], "ads_eye__A", (0, REAR_Y - 0.030, NOTCH_TOP))
mark(variants["sight"][1], "ads_eye__B", (0, SIGHT_P[1] - 0.012, RD_Z))
mark(variants["sight"][2], "ads_eye__C", (0, 0.030 - 0.028 - 0.040, SC_Z))

# ---- ストック・近接(共通パーツ)
add_empty("stock", "A")
add_variant("stock", cp.brace_stock(STOCK_P[1], STOCK_P[2]), "B")

# ======================= まとめる =======================
root = g.empty("core_revolver", (0, 0, 0))
for p in fixed:
    g.attach(p, root)
for slot, objs in variants.items():
    s = g.empty("slot_" + slot, SLOTS[slot])
    g.attach(s, root)
    for o in objs:
        g.attach(o, s)
points = {
    "muzzle": (0, BARREL_Y1 + 0.001, BORE_Z),   # 標準銃身の銃口(候補ごとの弾の出る所は各候補の子の tip)
    "ads_eye": (0, SIGHT_P[1] - 0.012, RD_Z),        # ミニドットの窓の後ろ
    "front_post_tip": (0, FRONT_Y, POST_TIP),
}
for k, v in points.items():
    g.empty(k, v, root)

print(f"[core_revolver] ポリゴン数(三角形・全候補込み): {g.poly_count()}")
print("[core_revolver] 候補: " + ", ".join(f"{k}×{len(v)}" for k, v in variants.items()))

args = g.cli_args()
if args["out"]:
    g.export_glb(args["out"])
    print(f"[core_revolver] 書き出し: {args['out']}")
if args["render"]:
    for objs in variants.values():
        for o in objs[1:]:
            o.hide_render = True
            for c in o.children:
                c.hide_render = True
    g.render_views(args["render"], "core_revolver", ads_eye=Vector((0, REAR_Y, NOTCH_TOP)), front_post=Vector(points["front_post_tip"]),
                   eye_dist=EYE_DIST)
    print(f"[core_revolver] 画像: {args['render']}")
