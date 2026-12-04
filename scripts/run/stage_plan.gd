class_name StagePlan
extends RefCounted
## ステージ1つの設計図を seed から作る(数値だけ。ノードは作らない)。
##
## ステージは「区画」を順につないだ一本道。区画は前(-z)か左右(±x)へ伸び、後ろには戻らない。
## 区画どうしは扉の無い開口(幅 OPEN_W)でつながる。部屋の区切りはあっても、閉じ込めはしない。
##   通路 … 細長い。敵は少なめ
##   部屋 … 中くらい。宝箱や置いてある銃が出やすい
##   広間 … 広い。敵が多く、重装も出る
##   中ボス / ボス … 広い闘技場。倒すと報酬の3択(ボスはステージクリア)
## ボスの部屋以外には、ときどき高低差を混ぜる(アリーナ系 FPS のように坂で上り下りする):
##   張り出し … 壁ぎわの高い通路(高さ DECK_H)。端の坂から上がれる
##   高台     … 部屋の中ほどの高い台。1辺に坂
##   くぼみ   … 床より PIT_D 低い所。中の坂で出入りする
##
## 区画 = {
##   type, rect: [x0, z0, x1, z1](x0 < x1, z0 < z1), openings: [[辺, 中心]](辺は "n" "s" "e" "w"),
##   boxes: [[中心, 大きさ]], enemies: [[種類, 位置]], boss: "" / "mid" / "boss",
##   chest: 位置 か null, guns: [[位置, 銃種 id, seed]], fury,
##   decks: [[中心, 大きさ]](上に乗れる高い台), ramps: [[低い端, 高い端, 幅]](坂の上面の中心線),
##   pit: [x0, z0, x1, z1] か null(くぼみ。底の高さは -PIT_D),
## }
## 位置はすべてワールド座標。床の高さは 0(高台の上・くぼみの中は height_at で求める)。

const OPEN_W := 8.0
## 区画の並び。* の所は候補からランダム
const LAYOUT := ["start", "corridor", "room", "*", "corridor", "*", "mid", "corridor", "*", "*", "room", "boss"]
const FILL := ["room", "hall", "corridor", "hall"]
## 区画の大きさ [短い辺の範囲, 長い辺の範囲](m)。通路は進む向きに長い
const SIZES := {
	"start": [[14, 14], [14, 14]],
	"corridor": [[16, 20], [30, 40]],
	"room": [[36, 42], [36, 46]],
	"hall": [[50, 56], [54, 62]],
	"mid": [[48, 48], [52, 52]],
	"boss": [[52, 52], [54, 54]],
}
## 敵どうしの間隔(m)
const MIN_GAP := 8.0
## 中ボス・ボスの硬さ(重装の何倍か)と弾幕の濃さ
const BOSS_HP := {"mid": 5.0, "boss": 11.0}
const BOSS_FURY := {"mid": 1.4, "boss": 1.8}
const BOSS_SIZE := {"mid": 1.8, "boss": 2.6}
## 高低差: 高い台の高さ、くぼみの深さ、坂の長さ(水平)と幅、張り出しの奥行き
const DECK_H := 3.5
const PIT_D := 3.0
const RAMP_RUN := 8.0
const RAMP_W := 3.5
const BALCONY_D := 5.0
## 区画の種類ごとの出やすさ [張り出し, 高台, くぼみ]
const STRUCT_CHANCE := {
	"room": [0.5, 0.25, 0.35], "hall": [0.7, 0.6, 0.45], "mid": [0.6, 0.5, 0.0],
}


static func make(seed_val: int) -> Array:
	# 区画を置けなくなったら(行き止まりに巻き込まれた)、別の並べ方で最初からやり直す
	for attempt in 30:
		var segs := _try(seed_val, attempt)
		if not segs.is_empty():
			return segs
	return _try(seed_val, -1)


## 1回分の並べ方。置けない区画が出たら [] を返す(attempt = -1 は最後の手段で、重なっても置く)
static func _try(seed_val: int, attempt: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_val, "stage", attempt])
	var segs: Array = []
	for i in LAYOUT.size():
		var type: String = LAYOUT[i]
		if type == "*":
			type = FILL[rng.randi() % FILL.size()]
		var seg := {"type": type, "openings": [], "boxes": [], "enemies": [], "boss": "", "chest": null, "guns": [], "fury": 1.0,
			"decks": [], "ramps": [], "pit": null}
		if i == 0:
			seg.rect = [-7.0, -7.0, 7.0, 7.0]
		else:
			var prev: Dictionary = segs[i - 1]
			# 向き: 前を多めに(候補に2回入れる)。重なるなら次の候補
			var order: Array = []
			var pool := ["n", "n", "e", "w"]
			while not pool.is_empty():
				var d: String = pool[rng.randi() % pool.size()]
				pool.erase(d)
				if not order.has(d):
					order.append(d)
			var placed := false
			for d in order:
				var r := _attach(prev.rect, d, type, rng)
				# 重なるなら小さめの大きさでもう1回
				if _overlaps(r, segs):
					r = _attach(prev.rect, d, type, rng, 0.7)
				if not _overlaps(r, segs):
					seg.rect = r
					prev.openings.append([d, _open_center(prev.rect, d)])
					seg.openings.append([_opposite(d), _open_center(prev.rect, d)])
					placed = true
					break
			if not placed and attempt >= 0:
				return []
			if not placed:
				# どこにも置けない(まれ): 前へ強引に置く
				var r := _attach(prev.rect, "n", type, rng)
				seg.rect = r
				prev.openings.append(["n", _open_center(prev.rect, "n")])
				seg.openings.append(["s", _open_center(prev.rect, "n")])
		segs.append(seg)
	for i in segs.size():
		_fill(segs[i], i, segs.size(), rng, seed_val)
	return segs


## 前の区画の辺 d に、新しい区画をくっつける(開口は前の区画の辺の中央)
static func _attach(prev: Array, d: String, type: String, rng: RandomNumberGenerator, shrink := 1.0) -> Array:
	var sz: Array = SIZES[type]
	var short := maxf(float(rng.randi_range(int(sz[0][0]), int(sz[0][1]))) * shrink, OPEN_W + 3.0)
	var long := maxf(float(rng.randi_range(int(sz[1][0]), int(sz[1][1]))) * shrink, OPEN_W + 3.0)
	var cx: float = (prev[0] + prev[2]) * 0.5
	var cz: float = (prev[1] + prev[3]) * 0.5
	# 新しい区画の中心は開口の線上から少しずらす(まっすぐ過ぎないように)
	var off := rng.randf_range(-0.25, 0.25)
	match d:
		"n":
			var w := short
			var h := long
			var x: float = cx + off * maxf(w - OPEN_W - 2.0, 0.0)
			return [x - w * 0.5, prev[1] - h, x + w * 0.5, prev[1]]
		"e":
			var w := long
			var h := short
			var z: float = cz + off * maxf(h - OPEN_W - 2.0, 0.0)
			return [prev[2], z - h * 0.5, prev[2] + w, z + h * 0.5]
		_:
			var w := long
			var h := short
			var z: float = cz + off * maxf(h - OPEN_W - 2.0, 0.0)
			return [prev[0] - w, z - h * 0.5, prev[0], z + h * 0.5]


## 開口の中心(辺に沿った座標)。前の区画の辺の中央だが、新しい区画の辺の範囲に収める
static func _open_center(prev: Array, d: String) -> float:
	if d == "n" or d == "s":
		return (prev[0] + prev[2]) * 0.5
	return (prev[1] + prev[3]) * 0.5


static func _opposite(d: String) -> String:
	return {"n": "s", "s": "n", "e": "w", "w": "e"}[d]


static func _overlaps(r: Array, segs: Array) -> bool:
	for s in segs:
		var o: Array = s.rect
		if r[0] < o[2] - 0.5 and r[2] > o[0] + 0.5 and r[1] < o[3] - 0.5 and r[3] > o[1] + 0.5:
			return true
	return false


## 開口の中心のワールド座標(床)
static func opening_pos(seg: Dictionary, op: Array) -> Vector3:
	var r: Array = seg.rect
	match op[0]:
		"n": return Vector3(op[1], 0, r[1])
		"s": return Vector3(op[1], 0, r[3])
		"e": return Vector3(r[2], 0, op[1])
		_: return Vector3(r[0], 0, op[1])


static func center(seg: Dictionary) -> Vector3:
	var r: Array = seg.rect
	return Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)


## 区画の中身: 遮蔽物、敵、宝箱、置いてある銃
static func _fill(seg: Dictionary, i: int, n: int, rng: RandomNumberGenerator, seed_val: int) -> void:
	var r: Array = seg.rect
	var type: String = seg.type
	var depth := float(i) / float(n - 1)   # 0 〜 1(奥ほど強い)
	var doors: Array = []
	for op in seg.openings:
		doors.append(opening_pos(seg, op))
	var path := doors.duplicate()
	if path.size() == 1:
		path.append(center(seg))

	# 高低差(ボスの部屋と通路以外)
	_structures(seg, rng, path, doors)
	var blocked := _footprints(seg, 1.5)

	# 遮蔽物: 開口のそばと、開口どうしを結ぶ線の上は空ける(必ず通れるように)
	var want := {"start": 0, "corridor": 5, "room": 10, "hall": 16, "mid": 10, "boss": 12}[type] as int
	var tries := 0
	while seg.boxes.size() < want and tries < want * 15:
		tries += 1
		var size: Vector3
		match rng.randi() % 5:
			0: size = Vector3(2, 2, 2)
			1: size = Vector3(4, 2, 2) if rng.randf() < 0.5 else Vector3(2, 2, 4)
			2: size = Vector3(2, 6, 2)     # 柱
			3: size = Vector3(3, 1.2, 3)   # 低い台
			_: size = Vector3(6, 0.5, 6) + Vector3(0, 2.0, 0)   # 足場(下は空かないが乗れる高台)
		var c := Vector3(rng.randf_range(r[0] + 2 + size.x * 0.5, r[2] - 2 - size.x * 0.5), size.y * 0.5,
			rng.randf_range(r[1] + 2 + size.z * 0.5, r[3] - 2 - size.z * 0.5))
		if not _clear_of_path(c, size, path, doors):
			continue
		var ok := true
		var fp := [c.x - size.x * 0.5, c.z - size.z * 0.5, c.x + size.x * 0.5, c.z + size.z * 0.5]
		for b in blocked:
			if _rects_touch(fp, b):
				ok = false
		for b in seg.boxes:
			if Vector2(b[0].x, b[0].z).distance_to(Vector2(c.x, c.z)) < (maxf(size.x, size.z) + maxf(b[1].x, b[1].z)) * 0.5 + 1.5:
				ok = false
				break
		if ok:
			seg.boxes.append([c, size])

	# 敵: 種類ごとの数。奥ほど多く、重装も混ざる
	var shooters := 0
	var heavies := 0
	var chargers := 0
	match type:
		"corridor":
			shooters = 2 + int(depth * 2.0)
			chargers = 1 if depth > 0.3 and rng.randf() < 0.5 else 0
		"room":
			shooters = 2 + int(depth * 2.0)
			heavies = 1 if depth > 0.5 and rng.randf() < 0.5 else 0
			chargers = 1 + int(depth * 1.5)
		"hall":
			shooters = 3 + int(depth * 3.0)
			heavies = 1 + (1 if depth > 0.6 else 0)
			chargers = 2 + int(depth * 1.5)
		"mid":
			shooters = 2
			chargers = 2
		"boss":
			shooters = 2
			heavies = 1
			chargers = 2
	seg.fury = 1.0 + depth * 0.25
	for k in shooters + heavies + chargers:
		var kind := Enemy.Kind.SHOOTER if k < shooters else (Enemy.Kind.HEAVY if k < shooters + heavies else Enemy.Kind.CHARGER)
		seg.enemies.append([kind, _enemy_pos(seg, kind, rng, doors, seg.enemies)])
	if type == "mid" or type == "boss":
		seg.boss = type
		var c := center(seg)
		seg.enemies.append([Enemy.Kind.HEAVY, Vector3(c.x, 4.5, c.z)])

	# 宝箱: 部屋は 60%、広間は 40%、通路は 15%(壁ぎわ)
	var chest_chance := {"room": 0.6, "hall": 0.4, "corridor": 0.15}.get(type, 0.0) as float
	var spots := _footprints(seg, 1.0)
	if rng.randf() < chest_chance:
		seg.chest = _wall_spot(r, rng, doors, spots)
	# 置いてある銃: 部屋と広間で 35%
	if (type == "room" or type == "hall") and rng.randf() < 0.35:
		seg.guns.append([_wall_spot(r, rng, doors, spots), "", rng.randi()])


## 箱が開口のそばや通り道をふさがないか
static func _clear_of_path(c: Vector3, size: Vector3, path: Array, doors: Array) -> bool:
	var rad := maxf(size.x, size.z) * 0.5
	for d in doors:
		if Vector2(c.x, c.z).distance_to(Vector2(d.x, d.z)) < rad + 4.5:
			return false
	for k in path.size() - 1:
		var a := Vector2(path[k].x, path[k].z)
		var b := Vector2(path[k + 1].x, path[k + 1].z)
		var p := Geometry2D.get_closest_point_to_segment(Vector2(c.x, c.z), a, b)
		if p.distance_to(Vector2(c.x, c.z)) < rad + 2.5:
			return false
	return true


## 敵の位置: 開口から離し、ほかの敵とも MIN_GAP 以上あける(全員が弾を撃つので固まると避けきれない)
## 浮く敵は足元の床(高台の上・くぼみの中も)から 1.8〜3.6m、突撃は床の上
static func _enemy_pos(seg: Dictionary, kind: Enemy.Kind, rng: RandomNumberGenerator, doors: Array, others: Array) -> Vector3:
	var r: Array = seg.rect
	var boxes: Array = seg.boxes.map(func(b): return [b[0].x - b[1].x * 0.5 - 0.8, b[0].z - b[1].z * 0.5 - 0.8, b[0].x + b[1].x * 0.5 + 0.8, b[0].z + b[1].z * 0.5 + 0.8])
	for k in 40:
		var p := Vector3(rng.randf_range(r[0] + 3, r[2] - 3), 0.0, rng.randf_range(r[1] + 3, r[3] - 3))
		var ground := height_at(seg, p.x, p.z)
		if kind == Enemy.Kind.CHARGER:
			p.y = ground + Enemy.CH_HEIGHT
		else:
			p.y = ground + rng.randf_range(1.8, 3.6) + (1.0 if kind == Enemy.Kind.HEAVY else 0.0)
		var near := false
		# 箱の中に立たない(浮く敵は箱より高ければよい)
		for b in boxes:
			if p.x > b[0] and p.x < b[2] and p.z > b[1] and p.z < b[3] and (kind == Enemy.Kind.CHARGER or p.y < 6.5):
				near = true
		for d in doors:
			if Vector2(p.x, p.z).distance_to(Vector2(d.x, d.z)) < 9.0:
				near = true
		for o in others:
			if Vector2(p.x, p.z).distance_to(Vector2(o[1].x, o[1].z)) < (MIN_GAP if k < 30 else MIN_GAP * 0.5):
				near = true
		if not near:
			return p
	var c := center(seg)
	return Vector3(c.x, height_at(seg, c.x, c.z) + (Enemy.CH_HEIGHT if kind == Enemy.Kind.CHARGER else 3.0), c.z)


## 壁ぎわの空いた所(宝箱・銃を置く)。高い台やくぼみの所は避ける
static func _wall_spot(r: Array, rng: RandomNumberGenerator, doors: Array, avoid: Array = []) -> Vector3:
	for k in 20:
		var side := rng.randi() % 4
		var p: Vector3
		match side:
			0: p = Vector3(rng.randf_range(r[0] + 2, r[2] - 2), 0, r[1] + 1.5)
			1: p = Vector3(rng.randf_range(r[0] + 2, r[2] - 2), 0, r[3] - 1.5)
			2: p = Vector3(r[0] + 1.5, 0, rng.randf_range(r[1] + 2, r[3] - 2))
			_: p = Vector3(r[2] - 1.5, 0, rng.randf_range(r[1] + 2, r[3] - 2))
		var ok := true
		for d in doors:
			if Vector2(p.x, p.z).distance_to(Vector2(d.x, d.z)) < 5.0:
				ok = false
		for a in avoid:
			if p.x > a[0] and p.x < a[2] and p.z > a[1] and p.z < a[3]:
				ok = false
		if ok:
			return p
	return Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)



# ======================= 高低差 =======================

## 足元の高さ(高い台の上なら台の高さ、坂なら途中の高さ、くぼみなら底)。箱(遮蔽物)は数えない
static func height_at(seg: Dictionary, x: float, z: float) -> float:
	var h := 0.0
	if seg.pit != null:
		var p: Array = seg.pit
		if x > p[0] and x < p[2] and z > p[1] and z < p[3]:
			h = -PIT_D
	for d in seg.decks:
		var c: Vector3 = d[0]
		var sz: Vector3 = d[1]
		if absf(x - c.x) < sz.x * 0.5 and absf(z - c.z) < sz.z * 0.5:
			h = maxf(h, c.y + sz.y * 0.5)
	for rp in seg.ramps:
		var a: Vector3 = rp[0]
		var b: Vector3 = rp[1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := Vector2(x - a.x, z - a.z).dot(ab) / ab.length_squared()
		var side := absf(Vector2(x - a.x, z - a.z).cross(ab.normalized()))
		if t >= 0.0 and t <= 1.0 and side < float(rp[2]) * 0.5:
			h = maxf(h, lerpf(a.y, b.y, t)) if a.y >= 0.0 else lerpf(a.y, b.y, t)
	return h


## 高い台・坂・くぼみが床に占める四角(margin だけ広げる)
static func _footprints(seg: Dictionary, margin: float) -> Array:
	var out: Array = []
	for d in seg.decks:
		var c: Vector3 = d[0]
		var sz: Vector3 = d[1]
		out.append([c.x - sz.x * 0.5 - margin, c.z - sz.z * 0.5 - margin, c.x + sz.x * 0.5 + margin, c.z + sz.z * 0.5 + margin])
	for rp in seg.ramps:
		out.append(_ramp_rect(rp, margin))
	if seg.pit != null:
		var p: Array = seg.pit
		out.append([p[0] - margin, p[1] - margin, p[2] + margin, p[3] + margin])
	return out


static func _ramp_rect(rp: Array, margin: float) -> Array:
	var a: Vector3 = rp[0]
	var b: Vector3 = rp[1]
	var hw: float = float(rp[2]) * 0.5
	var along_x := absf(b.x - a.x) > absf(b.z - a.z)
	var wx := margin + (0.0 if along_x else hw)
	var wz := margin + (hw if along_x else 0.0)
	return [minf(a.x, b.x) - wx, minf(a.z, b.z) - wz, maxf(a.x, b.x) + wx, maxf(a.z, b.z) + wz]


static func _rects_touch(a: Array, b: Array) -> bool:
	return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


## 四角が開口のそばや通り道(開口どうしを結ぶ線)にかからないか
static func _rect_clear(rc: Array, path: Array, doors: Array, gap: float) -> bool:
	var grown := [rc[0] - gap, rc[1] - gap, rc[2] + gap, rc[3] + gap]
	for d in doors:
		var dd := [d.x - 4.5, d.z - 4.5, d.x + 4.5, d.z + 4.5]
		if _rects_touch(grown, dd):
			return false
	for k in path.size() - 1:
		var a := Vector2(path[k].x, path[k].z)
		var b := Vector2(path[k + 1].x, path[k + 1].z)
		var steps := int(a.distance_to(b) / 0.5) + 1
		for s in steps + 1:
			var p := a.lerp(b, float(s) / steps)
			if p.x > grown[0] and p.x < grown[2] and p.y > grown[1] and p.y < grown[3]:
				return false
	return true


## 張り出し・高台・くぼみを置く(置けなければ無し)
static func _structures(seg: Dictionary, rng: RandomNumberGenerator, path: Array, doors: Array) -> void:
	var chance: Array = STRUCT_CHANCE.get(seg.type, [0.0, 0.0, 0.0])
	var r: Array = seg.rect
	if rng.randf() < chance[0]:
		# 張り出し: 開口の無い辺の壁ぎわ。片方の角から伸び、先に坂
		var sides := ["n", "s", "e", "w"].filter(func(sd): return not seg.openings.any(func(op): return op[0] == sd))
		for t in 4:
			if sides.is_empty():
				break
			var sd: String = sides[rng.randi() % sides.size()]
			sides.erase(sd)
			if _balcony(seg, sd, rng, path, doors):
				break
	if rng.randf() < chance[1]:
		for t in 12:
			if _platform(seg, rng, path, doors):
				break
	if rng.randf() < chance[2]:
		for t in 12:
			if _pit(seg, rng, path, doors):
				break


## 辺 sd に沿った座標(u: 辺に沿う、v: 壁から内へ)をワールドへ
static func _side_pos(r: Array, sd: String, u: float, v: float, y: float) -> Vector3:
	match sd:
		"n": return Vector3(u, y, r[1] + v)
		"s": return Vector3(u, y, r[3] - v)
		"w": return Vector3(r[0] + v, y, u)
		_: return Vector3(r[2] - v, y, u)


static func _balcony(seg: Dictionary, sd: String, rng: RandomNumberGenerator, path: Array, doors: Array) -> bool:
	var r: Array = seg.rect
	var horizontal := sd == "n" or sd == "s"
	var u0: float = r[0] if horizontal else r[1]
	var u1: float = r[2] if horizontal else r[3]
	var length := u1 - u0
	var b := clampf(length * rng.randf_range(0.4, 0.55), 10.0, length - RAMP_RUN - 6.0)
	if b < 8.0:
		return false
	# 左の角から伸ばすか、右の角からか
	var from_low := rng.randf() < 0.5
	var ua := u0 if from_low else u1 - b
	var ub := ua + b
	var ramp_top := ub if from_low else ua
	var ramp_low := ramp_top + (RAMP_RUN if from_low else -RAMP_RUN)
	var c := _side_pos(r, sd, (ua + ub) * 0.5, BALCONY_D * 0.5, DECK_H * 0.5)
	var size := Vector3(b, DECK_H, BALCONY_D) if horizontal else Vector3(BALCONY_D, DECK_H, b)
	var ramp := [_side_pos(r, sd, ramp_low, RAMP_W * 0.5, 0.0), _side_pos(r, sd, ramp_top, RAMP_W * 0.5, DECK_H), RAMP_W]
	var deck_rc := [c.x - size.x * 0.5, c.z - size.z * 0.5, c.x + size.x * 0.5, c.z + size.z * 0.5]
	if not _rect_clear(deck_rc, path, doors, 2.0) or not _rect_clear(_ramp_rect(ramp, 0.0), path, doors, 2.0):
		return false
	seg.decks.append([c, size])
	seg.ramps.append(ramp)
	return true


static func _platform(seg: Dictionary, rng: RandomNumberGenerator, path: Array, doors: Array) -> bool:
	var r: Array = seg.rect
	var w := rng.randf_range(7.0, 10.0)
	var d := rng.randf_range(7.0, 10.0)
	var h := DECK_H - 0.5
	var c := Vector3(rng.randf_range(r[0] + 4 + w * 0.5, r[2] - 4 - w * 0.5), h * 0.5,
		rng.randf_range(r[1] + 4 + d * 0.5, r[3] - 4 - d * 0.5))
	if r[2] - r[0] < w + 8 + RAMP_RUN or r[3] - r[1] < d + 8 + RAMP_RUN:
		return false
	# 坂はどれか1辺の真ん中から外へ
	var dirs := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	var dir: Vector3 = dirs[rng.randi() % 4]
	var edge := c + Vector3(dir.x * w * 0.5, 0, dir.z * d * 0.5)
	var ramp := [Vector3(edge.x, 0, edge.z) + dir * RAMP_RUN, Vector3(edge.x, h, edge.z), RAMP_W]
	var rc := [c.x - w * 0.5, c.z - d * 0.5, c.x + w * 0.5, c.z + d * 0.5]
	var rr := _ramp_rect(ramp, 0.0)
	if rr[0] < r[0] + 1 or rr[2] > r[2] - 1 or rr[1] < r[1] + 1 or rr[3] > r[3] - 1:
		return false
	for f in _footprints(seg, 3.0):
		if _rects_touch(rc, f) or _rects_touch(rr, f):
			return false
	if not _rect_clear(rc, path, doors, 2.0) or not _rect_clear(rr, path, doors, 2.0):
		return false
	seg.decks.append([c, Vector3(w, h, d)])
	seg.ramps.append(ramp)
	return true


static func _pit(seg: Dictionary, rng: RandomNumberGenerator, path: Array, doors: Array) -> bool:
	var r: Array = seg.rect
	var long := rng.randf_range(RAMP_RUN + 4.0, RAMP_RUN + 8.0)
	var short := rng.randf_range(9.0, 12.0)
	var along_x := rng.randf() < 0.5
	var w := long if along_x else short
	var d := short if along_x else long
	if r[2] - r[0] < w + 6 or r[3] - r[1] < d + 6:
		return false
	var x0 := rng.randf_range(r[0] + 3, r[2] - 3 - w)
	var z0 := rng.randf_range(r[1] + 3, r[3] - 3 - d)
	var pit := [x0, z0, x0 + w, z0 + d]
	for f in _footprints(seg, 3.0):
		if _rects_touch(pit, f):
			return false
	if not _rect_clear(pit, path, doors, 2.0):
		return false
	# 坂は長い辺に沿って、片方の端(縁)から底へ。壁ぎわに寄せる
	var hw := RAMP_W * 0.5
	var ramp: Array
	if along_x:
		var z := z0 + hw
		ramp = [Vector3(x0 + RAMP_RUN, -PIT_D, z), Vector3(x0, 0, z), RAMP_W]
	else:
		var x := x0 + hw
		ramp = [Vector3(x, -PIT_D, z0 + RAMP_RUN), Vector3(x, 0, z0), RAMP_W]
	seg.pit = pit
	seg.ramps.append(ramp)
	return true
