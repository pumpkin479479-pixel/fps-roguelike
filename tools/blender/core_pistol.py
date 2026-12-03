"""コア「スパロウ」(オートマチックのハンドガン、9mm)と、そこに付ける拡張パーツのモデル。

設計書「コアの個性」: コア(本体)は交換できず、性格を持つ。パーツを足すと見た目が大きく変わる。
パーツの役割は「伸ばす / 補う / 尖らせる」。銃身の下には近接枠(銃剣・ドリル)がある。

構造(glTF / Godot でも同じ名前の木になる):
    core_pistol              … 根
      frame                  … フレーム(グリップ・用心鉄・下のレール・ストックの差し込み口)。動かない
      slide                  … スライド(照門・照星込み)。撃つたびに後ろへ動く
        nameplate            … 右側面の銘板(名前の刻印はゲーム側で付ける)
        slot_sight           … サイト枠(スライドと一緒に動く)
      barrel                 … コアの銃身(排莢口とスライドの先から見える)
      trigger                … 引き金(原点 = 回転軸)
      slot_<枠>              … 取り付け位置。子に <枠>_A, <枠>_B … の候補(1つだけ表示)。A が素の状態
        tip                  … (barrel 枠のみ)弾が出る位置
      muzzle / ejection_port / ads_eye / front_post_tip … 位置の目印

枠と候補:
    barrel  A 標準(ネジ保護キャップ) B コンペンセイター(伸ばす) C カービンキット(補う) D 6連銃身(尖らせる)
    mag     A 標準 B ロング(補う) C ドラム(尖らせる)
    sight   A カバー(アイアンサイトのみ) B ミニドット C 小型スコープ
    stock   A なし B 折りたたみブレース
    melee   A なし B 銃剣 C ドリル

実行(bpy):      python tools/blender/core_pistol.py --out assets/models/guns/core_pistol.glb --render tools/blender/renders
座標: Blender の +Y が銃口方向、+Z が上、+X が右。原点はグリップを握る所の上端。単位 m。
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunlib as g  # noqa: E402
import core_parts as cp  # noqa: E402
from gunshape import (cut, cutters, flip_down, hollow_tube_y, holes_x, knurl_ring, pin, rail,  # noqa: E402
                      ring_xz, slot_x, tube_z)

from mathutils import Matrix, Vector  # noqa: E402

RR = g.rounded_rect
g.reset_scene()


def circle(r, n=24):
    return [(r * math.cos(math.tau * k / n), r * math.sin(math.tau * k / n)) for k in range(n)]


def disk_cut_y(y0, y1, r, z, x=0.0, n=24):
    """Y 方向の丸い止まり穴の削り型(銃口の穴など)。"""
    return g.loft("c", [g.ring_y(y0, z, circle(r, n), x=x), g.ring_y(y1, z, circle(r, n), x=x)], "recess", smooth_angle=60)


# ======================= 基本寸法 =======================
BORE_Z = 0.031
SL_Y0, SL_Y1 = -0.072, 0.124      # スライド
SL_Z0, SL_TOP = 0.0145, 0.048
SL_W = 0.030
FR_W = 0.0285                      # フレーム
BARREL_TIP = 0.129                 # コアの銃身の先(拡張パーツの取り付け位置)
RAIL_TOP = -0.0075                 # 下のレールの上面(フレームの下面)
RAIL_BOT = RAIL_TOP - 0.0065
GRIP_TOP = (-0.010, -0.008)        # グリップ上端(前後, 高さ)
GRIP_LEN, GRIP_SLOPE = 0.094, 0.32
GRIP_D = 0.050


def grip_center(t):
    """グリップの中心線(t=0 上端、1 下端)。"""
    return (GRIP_TOP[0] - 0.012 - t * GRIP_LEN * GRIP_SLOPE, GRIP_TOP[1] - t * GRIP_LEN)


GRIP_BOTTOM = grip_center(1.07)

# ======================= スライド =======================
SL_CH = 0.006


def slide_sec(w, top, ch, bot=SL_Z0):
    """断面: 上の角を2段に落とす(肩に細い面ができ、斜め上から見て面が分かれる)。"""
    return [(w / 2, bot), (w / 2, top - ch), (w / 2 - ch * 0.45, top - ch * 0.35), (w / 2 - ch * 1.05, top),
            (-w / 2 + ch * 1.05, top), (-w / 2 + ch * 0.45, top - ch * 0.35), (-w / 2, top - ch), (-w / 2, bot)]


# 前端は下を斜めに落とし(4mm)、上も少し下げて締める
slide = g.loft("slide_body", [ring_xz(SL_Y0, slide_sec(SL_W, SL_TOP, SL_CH)),
                              ring_xz(SL_Y1 - 0.016, slide_sec(SL_W, SL_TOP, SL_CH)),
                              ring_xz(SL_Y1, slide_sec(SL_W - 0.003, SL_TOP - 0.004, SL_CH + 0.002, bot=SL_Z0 + 0.0045))],
                 "paint", smooth_angle=20)
g.bevel(slide, 0.0028, 3, angle=30)
cs = [g.box("c", (0.004, 0.030, SL_TOP), (0.022, 0.040, 0.020), "recess"),             # 排莢口(右上)
      g.box("c", (0, -0.030, SL_TOP), (0.0225, 0.0335, 0.003), "recess"),              # サイトの台の窪み
      disk_cut_y(SL_Y1 - 0.012, SL_Y1 + 0.01, 0.0075, BORE_Z)]                         # 銃身の通る穴
for sx in (1, -1):
    for i in range(5):    # 後ろの滑り止め溝
        y = -0.066 + i * 0.0055
        cs.append(slot_x(y - 0.0012, y + 0.0012, 0.030, 0.022, x=sx * SL_W / 2, depth=0.004))
    for i in range(3):    # 前の滑り止め溝
        y = 0.094 + i * 0.0055
        cs.append(slot_x(y - 0.0012, y + 0.0012, 0.030, 0.020, x=sx * SL_W / 2, depth=0.004))
    cs.append(slot_x(0.056, 0.088, 0.024, 0.007, x=sx * SL_W / 2, depth=0.003, mat="paint"))   # 前の浅い肉抜き
cs.append(slot_x(-0.037, 0.005, 0.028, 0.011, x=-SL_W / 2, depth=0.003, mat="paint"))         # 左の浅いパネル
cs.append(slot_x(-0.037, 0.005, 0.028, 0.011, x=SL_W / 2, depth=0.003, mat="paint"))          # 右の銘板の窪み
cut(slide, cutters(cs))
g.bevel(slide, 0.0006, 2, angle=50)
# 照門(後ろ): 台 + U 字の切り欠き
rs = g.box("rear_sight", (0, -0.062, SL_TOP + 0.0035), (0.024, 0.010, 0.008), "anodized", bevel=0.0012)
cut(rs, cutters([g.box("c", (0, -0.062, SL_TOP + 0.0085), (0.0045, 0.02, 0.008), "recess")]))
rs_dots = [g.box("rs_dot", (sx * 0.0055, -0.0568, SL_TOP + 0.0055), (0.0022, 0.0006, 0.0022), "plate") for sx in (1, -1)]
# 照星(前): 細い柱 + 後ろ面のオレンジの目印
fs = g.box("front_sight", (0, 0.114, SL_TOP + 0.003), (0.0045, 0.007, 0.008), "anodized", bevel=0.0008)
fs_dot = g.box("fs_dot", (0, 0.1104, SL_TOP + 0.0045), (0.0032, 0.0008, 0.0032), "sight_orange")
slide = g.join("slide", [slide, rs, fs, fs_dot] + rs_dots)
g.set_pivot(slide, (0, SL_Y0, BORE_Z))

# 銘板: スライド右側面の窪みにはめる金属の板
NP_Y0, NP_Y1, NP_Z, NP_H = -0.036, 0.004, 0.028, 0.0095
nameplate = g.loft("nameplate_body", [
    g.ring((SL_W / 2 - 0.0012, (NP_Y0 + NP_Y1) / 2, NP_Z), (0, 1, 0), (0, 0, 1), RR(NP_Y1 - NP_Y0, NP_H, 0.002, 3)),
    g.ring((SL_W / 2 + 0.0003, (NP_Y0 + NP_Y1) / 2, NP_Z), (0, 1, 0), (0, 0, 1), RR(NP_Y1 - NP_Y0, NP_H, 0.002, 3)),
], "plate", smooth_angle=30)
g.bevel(nameplate, 0.0003, 1, angle=30)
np_screws = [g.tube_x("np_screw", (SL_W / 2 + 0.0007, yy, NP_Z), 0.0008, 0.0012, "steel_worn", segments=12) for yy in (NP_Y0 + 0.0035, NP_Y1 - 0.0035)]
nameplate = g.join("nameplate", [nameplate] + np_screws)
g.set_pivot(nameplate, (SL_W / 2 + 0.0003, (NP_Y0 + NP_Y1) / 2, NP_Z))

# ======================= コアの銃身 =======================
hood = g.box("barrel_hood", (0.0, 0.030, 0.0395), (0.017, 0.040, 0.012), "steel_bright", bevel=0.0012)
b_tube = g.tube_y("barrel_tube", -0.010, BARREL_TIP - 0.004, 0.0068, "steel", z=BORE_Z, segments=28)
b_crown = hollow_tube_y("barrel_crown", BARREL_TIP - 0.006, BARREL_TIP, 0.0068, 0.0046, "steel", z=BORE_Z, segments=28)
b_bore = g.tube_y("barrel_bore", BARREL_TIP - 0.006, BARREL_TIP - 0.005, 0.0047, "recess", z=BORE_Z, segments=20)
barrel = g.join("barrel", [hood, b_tube, b_crown, b_bore])

# ======================= フレーム =======================
frame_body = g.prism("frame_body", [
    (-0.074, SL_Z0 + 0.0005), (0.117, SL_Z0 + 0.0005), (0.122, SL_Z0 - 0.004), (0.122, RAIL_TOP + 0.004), (0.118, RAIL_TOP + 0.0005),
    (0.064, RAIL_TOP + 0.0005), (0.060, -0.012),
    (0.004, -0.012), (-0.040, -0.012), (-0.068, -0.004), (-0.084, 0.004), (-0.082, 0.010),
], FR_W, "polymer")
g.bevel(frame_body, 0.0025, 3, angle=30)
cs = []
for sx in (1, -1):
    cs.append(slot_x(0.074, 0.112, 0.003, 0.006, x=sx * FR_W / 2, depth=0.003, mat="polymer"))   # ダストカバー側面の溝
    cs.append(g.box("c", (sx * FR_W / 2, 0.020, SL_Z0 - 0.001), (0.003, 0.150, 0.003), "polymer"))  # スライドとの境目の段(面を一段)
cut(frame_body, cutters(cs))
g.bevel(frame_body, 0.0006, 2, angle=50)
acc_rail = rail("acc_rail", 0.072, 0.120, 0.0, mat="polymer")
flip_down(acc_rail, RAIL_TOP + 0.0004)


def grip_body():
    rings = []
    widths = [0.030, 0.031, 0.031, 0.032, 0.031, 0.030]
    depths = [GRIP_D, 0.049, 0.047, 0.048, 0.049, 0.048]
    n = len(widths)
    for i in range(n):
        t = i / (n - 1)
        yc, zc = grip_center(t)
        rings.append(g.ring((0, yc, zc), (1, 0, 0), (0, 1, 0), RR(widths[i], depths[i], min(widths[i], depths[i]) * 0.45, 4)))
    for k, grow in ((1, 0.003), (2, 0.0035)):      # 下端は少し広げる(マグウェル)
        yc, zc = grip_center(1.0 + k * 0.035)
        w, d = widths[-1] + grow, depths[-1] + grow
        rings.append(g.ring((0, yc, zc), (1, 0, 0), (0, 1, 0), RR(w, d, min(w, d) * 0.45, 4)))
    body = g.loft("grip_body", rings, "polymer", smooth_angle=70)
    g.subdivide(body, 1)
    return body


grip = grip_body()
# グリップ側面の滑り止め(ゴムの板、斜めの平行四辺形)
grip_pads = []
for sx in (1, -1):
    pts = []
    for (t, dy) in ((0.20, 0.0115), (0.20, -0.0115), (0.86, -0.0085), (0.86, 0.0085)):
        yc, zc = grip_center(t)
        pts.append((yc + dy, zc))
    pad = g.prism("grip_pad", pts, 0.0018, "rubber", x=sx * 0.0153)
    g.bevel(pad, 0.0006, 2)
    grip_pads.append(pad)
# 背面の差し込み口(ストック枠): 四角い台に四角い穴。コアの共通規格
STOCK_P = (0, -0.051, -0.024)
sock = cp.stock_socket(STOCK_P[1], STOCK_P[2])
# 用心鉄
guard = g.sweep_yz("trigger_guard", [(0, 0.061, -0.010), (0, 0.061, -0.031), (0, 0.054, -0.041), (0, 0.020, -0.043),
                                     (0, 0.002, -0.039), (0, -0.006, -0.032)], RR(0.012, 0.0058, 0.0022, 2), "polymer")
guard_corner = g.prism("guard_corner", [(0.061, -0.026), (0.061, -0.0335), (0.0545, -0.0405), (0.050, -0.0405)], 0.012, "polymer")
g.bevel(guard_corner, 0.0015, 2)
# 操作部品: スライドストップ(左)、分解レバー(両側)、マガジンキャッチ(左)
slide_stop = g.prism("slide_stop", [(-0.004, 0.0105), (0.040, 0.0105), (0.044, 0.0065), (0.030, 0.004), (-0.004, 0.0060)], 0.0026,
                     "anodized", x=-(FR_W / 2 + 0.0012))
g.bevel(slide_stop, 0.0007, 2)
takedown = [g.box("takedown", (sx * (FR_W / 2 + 0.0008), 0.052, 0.004), (0.0026, 0.010, 0.0045), "anodized", bevel=0.0008) for sx in (1, -1)]
mag_rel = g.box("mag_release", (-(FR_W / 2 + 0.0005), 0.000, -0.016), (0.004, 0.008, 0.009), "anodized", bevel=0.0012)
fr_pins = [pin(sx * (FR_W / 2 + 0.0003), py, pz, r=0.0019) for sx in (1, -1) for (py, pz) in [(0.040, 0.006), (-0.050, 0.004)]]
frame = g.join("frame", [frame_body, acc_rail, grip, sock, guard, guard_corner, slide_stop, mag_rel] + grip_pads + takedown + fr_pins)

# ======================= 引き金 =======================
trigger = g.prism("trigger_blade", [(0.030, -0.011), (0.037, -0.011), (0.036, -0.022), (0.031, -0.032), (0.027, -0.034),
                                    (0.029, -0.026), (0.031, -0.018)], 0.0065, "anodized")
g.bevel(trigger, 0.0008, 2)
trigger.name = "trigger"
g.set_pivot(trigger, (0, 0.034, -0.010))

fixed = [frame, slide, barrel, trigger]

# ======================= 差し替えパーツ =======================
SIGHT_P = (0, -0.030, SL_TOP - 0.0015)
SLOTS = {
    "barrel": (0, BARREL_TIP, BORE_Z),
    "mag": (0, GRIP_BOTTOM[0], GRIP_BOTTOM[1]),
    "sight": SIGHT_P,
    "stock": STOCK_P,
    "melee": (0, 0.096, RAIL_BOT),
}
variants = {k: [] for k in SLOTS}


def add_variant(slot, obj, label):
    obj.name = f"{slot}_{label}"
    obj.data.name = obj.name
    g.set_pivot(obj, SLOTS[slot])
    variants[slot].append(obj)
    return obj


def add_empty(slot, label):
    """「付けていない」候補(形の無い目印)。"""
    e = g.empty(f"{slot}_{label}", SLOTS[slot])
    variants[slot].append(e)
    return e


def tip(obj, y):
    t = g.empty("tip", (0, y, BORE_Z))
    g.attach(t, obj)


by = BARREL_TIP


def frame_mount(y_front, z_top):
    """大きな銃身パーツをフレームで支える黒い金具: ダストカバーを左右からはさむ板 + フレームの前の台。"""
    parts = []
    for sx in (1, -1):
        pl = g.box("fm_plate", (sx * (FR_W / 2 + 0.0013), 0.110, (RAIL_TOP - 0.002 + SL_Z0 - 0.0015) / 2),
                   (0.0026, 0.026, SL_Z0 - 0.0015 - RAIL_TOP + 0.002), "anodized", bevel=0.0008)
        parts.append(pl)
        parts += [g.tube_x("fm_screw", (sx * (FR_W / 2 + 0.0028), yy, 0.004), 0.0012, 0.0017, "steel_worn", segments=12)
                  for yy in (0.102, 0.118)]
    blk = g.box("fm_block", (0, (0.1215 + y_front) / 2, (RAIL_BOT + z_top) / 2), (0.031, y_front - 0.1215, z_top - RAIL_BOT),
                "anodized", bevel=0.0018)
    parts.append(blk)
    return parts


# ---- 銃身 A: 標準(ネジ山の保護キャップ)
cap = g.tube_y("cap", by - 0.001, by + 0.006, 0.0074, "anodized", z=BORE_Z, segments=28)
cut(cap, cutters([disk_cut_y(by + 0.004, by + 0.010, 0.0046, BORE_Z)]))
g.bevel(cap, 0.0006, 2)
cap_k = knurl_ring("cap_k", (0, by + 0.0025, BORE_Z), "y", 0.0074, 0.004, "anodized", n=18)
bA = add_variant("barrel", g.join("barrel_tmp", [cap] + cap_k), "A")
tip(bA, by + 0.006)

# ---- 銃身 B: コンペンセイター(スライドと同じ断面の箱。上に逃がし穴)。軽さを保ったまま反動を抑える
cy0, cy1 = by + 0.0015, by + 0.034
cmp_sec = [(0.0130, 0.0235), (0.0130, 0.039), (0.0070, 0.0445), (-0.0070, 0.0445), (-0.0130, 0.039), (-0.0130, 0.0235),
           (-0.0070, 0.0185), (0.0070, 0.0185)]
cmp = g.loft("comp", [ring_xz(cy0, cmp_sec), ring_xz(cy1 - 0.006, cmp_sec),
                      ring_xz(cy1, [(x * 0.9, BORE_Z + (z - BORE_Z) * 0.85) for (x, z) in cmp_sec])], "anodized", smooth_angle=20)
g.bevel(cmp, 0.0022, 3, angle=30)
cs = [disk_cut_y(cy0 - 0.01, cy1 + 0.01, 0.0050, BORE_Z)]
for i in range(2):
    cs.append(g.box("c", (0, cy0 + 0.010 + i * 0.011, 0.046), (0.012, 0.0055, 0.024), "recess"))   # 上の逃がし穴
for sx in (1, -1):
    cs.append(slot_x(cy0 + 0.006, cy1 - 0.008, BORE_Z, 0.005, x=sx * 0.0130, depth=0.003, mat="anodized"))
cut(cmp, cutters(cs))
g.bevel(cmp, 0.0005, 2, angle=50)
cmp_screws = [g.tube_x("cmp_screw", (sx * 0.0132, cy0 + 0.0045, BORE_Z + 0.006), 0.0012, 0.0014, "steel_worn", segments=12) for sx in (1, -1)]
cmp_ring = g.tube_y("cmp_ring", by - 0.001, cy0 + 0.001, 0.0090, "steel_bright", z=BORE_Z, segments=28)   # 銃身との境目の輪
bB = add_variant("barrel", g.join("barrel_tmp", [cmp, cmp_ring] + cmp_screws), "B")
tip(bB, cy1)

# ---- 銃身 C: カービンキット(長い銃身 + 角形のハンドガード + 上のレール)。中距離の弱さを補う
KY0, KY1 = by + 0.010, by + 0.145
KS = 0.036
kit_collar = g.tube_y("kit_collar", by - 0.001, KY0 + 0.002, 0.0115, "anodized", z=BORE_Z, segments=32)
g.bevel(kit_collar, 0.0008, 2)
kit_barrel = g.tube_y("kit_barrel", by, KY1 + 0.030, 0.0068, "steel", z=BORE_Z, segments=28)
kch = 0.008
k_sec = [(KS / 2, BORE_Z - KS / 2 + kch), (KS / 2, BORE_Z + KS / 2 - kch), (KS / 2 - kch, BORE_Z + KS / 2),
         (-KS / 2 + kch, BORE_Z + KS / 2), (-KS / 2, BORE_Z + KS / 2 - kch), (-KS / 2, BORE_Z - KS / 2 + kch),
         (-KS / 2 + kch, BORE_Z - KS / 2), (KS / 2 - kch, BORE_Z - KS / 2)]
kit_hg = g.loft("kit_hg", [ring_xz(KY0, k_sec), ring_xz(KY1, k_sec)], "paint", smooth_angle=20)
g.bevel(kit_hg, 0.0025, 3, angle=30)
cs = [disk_cut_y(KY0 - 0.01, KY1 + 0.01, 0.0110, BORE_Z)]     # 中を抜く(先から銃身が見える)
for sx in (1, -1):
    for i in range(4):                                        # M-LOK 風の長穴(側面)
        yc = KY0 + 0.022 + i * 0.030
        cs.append(slot_x(yc - 0.0095, yc + 0.0095, BORE_Z, 0.0065, x=sx * KS / 2, depth=0.008))
for i in range(4):                                            # 下面の長穴
    yc = KY0 + 0.022 + i * 0.030
    cs.append(g.loft("c", [g.ring((0, yc, BORE_Z - KS / 2 - 0.004), (1, 0, 0), (0, 1, 0), RR(0.0065, 0.019, 0.0032, 4)),
                           g.ring((0, yc, BORE_Z - KS / 2 + 0.004), (1, 0, 0), (0, 1, 0), RR(0.0065, 0.019, 0.0032, 4))], "recess"))
cut(kit_hg, cutters(cs))
g.bevel(kit_hg, 0.0006, 2, angle=50)
kit_rail = rail("kit_rail", KY0 + 0.004, KY1 - 0.002, BORE_Z + KS / 2 - 0.0003, mat="anodized")
kit_fs = g.box("kit_fs", (0, KY1 - 0.010, BORE_Z + KS / 2 + 0.012), (0.004, 0.006, 0.014), "anodized", bevel=0.0008)
kit_fs_base = g.box("kit_fs_base", (0, KY1 - 0.010, BORE_Z + KS / 2 + 0.0055), (0.020, 0.014, 0.006), "anodized", bevel=0.0012)
kit_fs_dot = g.box("kit_fs_dot", (0, KY1 - 0.0132, BORE_Z + KS / 2 + 0.016), (0.003, 0.0008, 0.003), "sight_orange")
# 先の小さなマズルブレーキ
mb_y0, mb_y1 = KY1 + 0.024, KY1 + 0.050
kit_brake = g.tube_y("kit_brake", mb_y0, mb_y1, 0.0105, "anodized", z=BORE_Z, segments=32)
cut(kit_brake, cutters([disk_cut_y(mb_y0 - 0.01, mb_y1 + 0.01, 0.0050, BORE_Z)]
                       + [g.box("c", (0, mb_y0 + 0.008 + i * 0.010, BORE_Z), (0.030, 0.0045, 0.010), "recess") for i in range(2)]))
g.bevel(kit_brake, 0.0007, 2)
kit_pins = [pin(sx * (KS / 2 + 0.0003), KY0 + 0.007, BORE_Z, r=0.0022) for sx in (1, -1)]
bC = add_variant("barrel", g.join("barrel_tmp", [kit_collar, kit_barrel, kit_hg, kit_rail, kit_fs, kit_fs_base, kit_fs_dot, kit_brake]
                                  + kit_pins + frame_mount(KY0 + 0.012, 0.019)), "C")
tip(bC, mb_y1)

# ---- 銃身 D: 6連の回転銃身(ガトリング)。コアの何倍も大きい「尖らせ」パーツ
GY0 = by + 0.012
G_R = 0.0195            # 銃身を並べる半径
g_house = g.tube_y("g_house", GY0, GY0 + 0.040, 0.034, "paint", z=BORE_Z, segments=40)
g.bevel(g_house, 0.0025, 3, angle=35)
g_house_ring = g.tube_y("g_house_ring", GY0 + 0.040, GY0 + 0.048, 0.031, "anodized", z=BORE_Z, segments=40)
g.bevel(g_house_ring, 0.0010, 2)
g_collar = g.tube_y("g_collar", by - 0.001, GY0 + 0.002, 0.0150, "anodized", z=BORE_Z, segments=32)   # 銃身とつなぐ黒い輪
g.bevel(g_collar, 0.0008, 2)
g_parts = [g_house, g_house_ring, g_collar] + frame_mount(GY0 + 0.010, -0.001)
for k in range(6):
    a = math.tau * k / 6 + math.pi / 6
    bx, bz = math.cos(a) * G_R, BORE_Z + math.sin(a) * G_R
    g_parts.append(g.tube_y("g_barrel", GY0 + 0.044, GY0 + 0.222, 0.0062, "steel", x=bx, z=bz, segments=20))
    g_parts.append(hollow_tube_y("g_muzzle", GY0 + 0.222, GY0 + 0.230, 0.0066, 0.0038, "steel", x=bx, z=bz, segments=20))
    g_parts.append(g.tube_y("g_bore", GY0 + 0.223, GY0 + 0.224, 0.0039, "recess", x=bx, z=bz, segments=12))
for (yy, ln) in ((GY0 + 0.118, 0.010), (GY0 + 0.198, 0.014)):     # 銃身を束ねる輪
    rr = g.tube_y("g_clamp", yy, yy + ln, 0.0285, "paint", z=BORE_Z, segments=40)
    g.bevel(rr, 0.0018, 2)
    g_parts.append(rr)
g_parts.append(g.tube_y("g_axle", GY0 + 0.040, GY0 + 0.226, 0.0055, "steel_bright", z=BORE_Z, segments=20))
g_motor = g.box("g_motor", (0.031, GY0 + 0.022, BORE_Z - 0.010), (0.016, 0.034, 0.026), "paint", bevel=0.003)
g_motor_cap = g.box("g_motor_cap", (0.039, GY0 + 0.022, BORE_Z - 0.010), (0.004, 0.026, 0.018), "anodized", bevel=0.0012)
g_vents = [g.box("g_vent", (0.0, GY0 + 0.010 + i * 0.008, BORE_Z + 0.0345), (0.030, 0.003, 0.002), "anodized", bevel=0.0006)
           for i in range(3)]
bD = add_variant("barrel", g.join("barrel_tmp", g_parts + [g_motor, g_motor_cap] + g_vents), "D")
tip(bD, GY0 + 0.230)

# ---- マガジン(グリップの下端から下へ)。グリップの傾きに沿わせる
my, mz = GRIP_BOTTOM


def mag_ring(depth_below, w, d, r=None):
    """グリップ下端から depth_below 下の断面。"""
    t = 1.07 + depth_below / GRIP_LEN
    yc, zc = grip_center(t)
    return g.ring((0, yc, zc), (1, 0, 0), (0, 1, 0), RR(w, d, r if r is not None else min(w, d) * 0.3, 3))


def base_plate(at):
    p = g.loft("mag_plate", [mag_ring(at, 0.031, 0.050), mag_ring(at + 0.008, 0.029, 0.048), mag_ring(at + 0.010, 0.026, 0.044)],
               "paint", smooth_angle=50)
    g.bevel(p, 0.0012, 2, angle=40)
    return p


# A: 標準(底板だけ見える)
add_variant("mag", base_plate(0.0), "A")
# B: ロング(グリップの下へ 50mm 伸びる。右の窓から弾が見える)
mb_body = g.loft("mag_long", [mag_ring(-0.004, 0.024, 0.038), mag_ring(0.050, 0.024, 0.038)], "polymer", smooth_angle=50)
win = []
for i in range(4):
    yc, zc = grip_center(1.07 + (0.008 + i * 0.010) / GRIP_LEN)
    win.append(slot_x(yc - 0.0024, yc + 0.0024, zc, 0.0048, x=0.012, depth=0.006))
cut(mb_body, cutters(win))
g.bevel(mb_body, 0.0008, 2, angle=40)
yc, zc = grip_center(1.07 + 0.024 / GRIP_LEN)
mb_cases = g.box("mag_cases", (0.0075, yc, zc), (0.005, 0.014, 0.042), "brass")
mb_cases.data.transform(Matrix.Translation((0.0075, yc, zc)) @ Matrix.Rotation(-math.atan(GRIP_SLOPE), 4, "X")
                        @ Matrix.Translation((-0.0075, -yc, -zc)))
add_variant("mag", g.join("mag_tmp", [mb_body, mb_cases, base_plate(0.050)]), "B")
# C: ドラム(大きな円盤。ピンクの外周に黒い窓と中心のハブ)
neck = g.loft("drum_neck", [mag_ring(-0.004, 0.024, 0.038), mag_ring(0.028, 0.024, 0.040)], "polymer", smooth_angle=50)
DY, DZ = grip_center(1.07 + 0.066 / GRIP_LEN)
DR, DW = 0.050, 0.046
drum = g.tube_x("drum", (0, DY, DZ), DW, DR, "paint", segments=56)
g.bevel(drum, 0.0040, 3, angle=35)
cs = []
for k in range(6):
    a = math.tau * k / 6
    for sx in (1, -1):
        cs.append(slot_x(DY + math.cos(a) * 0.031 - 0.0095, DY + math.cos(a) * 0.031 + 0.0095, DZ + math.sin(a) * 0.031, 0.019,
                         x=sx * DW / 2, depth=0.008, mat="polymer"))
cut(drum, cutters(cs))
g.bevel(drum, 0.0006, 2, angle=50)
hub = g.tube_x("drum_hub", (0, DY, DZ), DW + 0.004, 0.017, "polymer", segments=40)
g.bevel(hub, 0.0015, 2)
key = g.tube_x("drum_key", (DW / 2 + 0.004, DY, DZ), 0.004, 0.008, "steel_worn", segments=24)
key_bar = g.box("drum_key_bar", (DW / 2 + 0.0065, DY, DZ), (0.003, 0.018, 0.004), "steel_worn", bevel=0.0008)
add_variant("mag", g.join("mag_tmp", [neck, drum, hub, key, key_bar]), "C")

# ---- サイト(スライドの上。スライドと一緒に動く)
sy0, sz0 = SIGHT_P[1], SIGHT_P[2]
# A: カバー(何も付けない。アイアンサイトで狙う)
cov = g.box("cover", (0, sy0, sz0 + 0.00125), (0.0215, 0.0330, 0.0025), "anodized", bevel=0.0007)
cov_s = [tube_z("cov_screw", (0, sy0 + dy, sz0 + 0.0026), 0.0006, 0.0013, "steel_worn", segments=12) for dy in (-0.010, 0.010)]
add_variant("sight", g.join("sight_tmp", [cov] + cov_s), "A")
# B: ミニドット(共通パーツ)。スライドの窪みを埋める栓付き
sight_b, RD_Z = cp.minidot(sy0, sz0, plug=(0.0215, 0.0330, 0.0015))
add_variant("sight", sight_b, "B")
# C: 小型スコープ(共通パーツ)
add_variant("sight", cp.scope(sy0, sz0)[0], "C")

# ---- ストック(グリップ背面の差し込み口)
add_empty("stock", "A")
add_variant("stock", cp.brace_stock(STOCK_P[1], STOCK_P[2]), "B")

# ---- 近接(下のレール。前端 y=0.121)
add_empty("melee", "A")
add_variant("melee", cp.bayonet(0.121, RAIL_TOP, RAIL_BOT), "B")
add_variant("melee", cp.drill(0.121, RAIL_TOP, RAIL_BOT), "C")

# ======================= まとめる =======================
root = g.empty("core_pistol", (0, 0, 0))
for p in fixed:
    g.attach(p, root)
g.attach(nameplate, slide)
for slot, objs in variants.items():
    s = g.empty("slot_" + slot, SLOTS[slot])
    g.attach(s, slide if slot == "sight" else root)
    for o in objs:
        g.attach(o, s)
points = {
    "muzzle": (0, BARREL_TIP + 0.006, BORE_Z),
    "ejection_port": (SL_W / 2 + 0.004, 0.030, 0.042),
    "ads_eye": (0, SIGHT_P[1] - 0.012, RD_Z),        # ミニドットの窓の後ろ
    "front_post_tip": (0, 0.114, SL_TOP + 0.007),
}
for k, v in points.items():
    g.empty(k, v, root)

print(f"[core_pistol] ポリゴン数(三角形・全候補込み): {g.poly_count()}")
print("[core_pistol] 候補: " + ", ".join(f"{k}×{len(v)}" for k, v in variants.items()))

args = g.cli_args()
if args["out"]:
    g.export_glb(args["out"])
    print(f"[core_pistol] 書き出し: {args['out']}")
if args["render"]:
    for objs in variants.values():
        for o in objs[1:]:
            o.hide_render = True
            for c in o.children:
                c.hide_render = True
    g.render_views(args["render"], "core_pistol", ads_eye=Vector(points["ads_eye"]), front_post=Vector(points["front_post_tip"]), eye_dist=0.10)
    print(f"[core_pistol] 画像: {args['render']}")
