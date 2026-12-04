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
##
## 区画 = {
##   type, rect: [x0, z0, x1, z1](x0 < x1, z0 < z1), openings: [[辺, 中心]](辺は "n" "s" "e" "w"),
##   boxes: [[中心, 大きさ]], enemies: [[種類, 位置]], boss: "" / "mid" / "boss",
##   chest: 位置 か null, guns: [[位置, 銃種 id, seed]], fury,
## }
## 位置はすべてワールド座標。床の高さは 0。

const OPEN_W := 8.0
## 区画の並び。* の所は候補からランダム
const LAYOUT := ["start", "corridor", "room", "*", "corridor", "*", "mid", "corridor", "*", "*", "room", "boss"]
const FILL := ["room", "hall", "corridor", "hall"]
## 区画の大きさ [短い辺の範囲, 長い辺の範囲](m)。通路は進む向きに長い
const SIZES := {
	"start": [[14, 14], [14, 14]],
	"corridor": [[13, 16], [26, 36]],
	"room": [[28, 34], [28, 36]],
	"hall": [[40, 48], [42, 52]],
	"mid": [[44, 44], [46, 46]],
	"boss": [[52, 52], [54, 54]],
}
## 敵どうしの間隔(m)
const MIN_GAP := 8.0
## 中ボス・ボスの硬さ(重装の何倍か)と弾幕の濃さ
const BOSS_HP := {"mid": 5.0, "boss": 11.0}
const BOSS_FURY := {"mid": 1.4, "boss": 1.8}
const BOSS_SIZE := {"mid": 1.8, "boss": 2.6}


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
		var seg := {"type": type, "openings": [], "boxes": [], "enemies": [], "boss": "", "chest": null, "guns": [], "fury": 1.0}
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

	# 遮蔽物: 開口のそばと、開口どうしを結ぶ線の上は空ける(必ず通れるように)
	var want := {"start": 0, "corridor": 4, "room": 8, "hall": 14, "mid": 10, "boss": 12}[type] as int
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
		for b in seg.boxes:
			if Vector2(b[0].x, b[0].z).distance_to(Vector2(c.x, c.z)) < (maxf(size.x, size.z) + maxf(b[1].x, b[1].z)) * 0.5 + 1.5:
				ok = false
				break
		if ok:
			seg.boxes.append([c, size])

	# 敵: 種類ごとの数。奥ほど多く、重装も混ざる
	var shooters := 0
	var heavies := 0
	match type:
		"corridor":
			shooters = 2 + int(depth * 2.0)
		"room":
			shooters = 3 + int(depth * 2.0)
			heavies = 1 if depth > 0.5 and rng.randf() < 0.5 else 0
		"hall":
			shooters = 4 + int(depth * 3.0)
			heavies = 1 + (1 if depth > 0.6 else 0)
		"mid":
			shooters = 2
		"boss":
			shooters = 3
			heavies = 1
	seg.fury = 1.0 + depth * 0.25
	for k in shooters + heavies:
		var kind := Enemy.Kind.SHOOTER if k < shooters else Enemy.Kind.HEAVY
		seg.enemies.append([kind, _enemy_pos(r, rng, doors, seg.enemies)])
	if type == "mid" or type == "boss":
		seg.boss = type
		var c := center(seg)
		seg.enemies.append([Enemy.Kind.HEAVY, Vector3(c.x, 4.5, c.z)])

	# 宝箱: 部屋は 60%、広間は 40%、通路は 15%(壁ぎわ)
	var chest_chance := {"room": 0.6, "hall": 0.4, "corridor": 0.15}.get(type, 0.0) as float
	if rng.randf() < chest_chance:
		seg.chest = _wall_spot(r, rng, doors)
	# 置いてある銃: 部屋と広間で 35%
	if (type == "room" or type == "hall") and rng.randf() < 0.35:
		seg.guns.append([_wall_spot(r, rng, doors), "", rng.randi()])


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
static func _enemy_pos(r: Array, rng: RandomNumberGenerator, doors: Array, others: Array) -> Vector3:
	for k in 40:
		var p := Vector3(rng.randf_range(r[0] + 3, r[2] - 3), rng.randf_range(2.0, 5.0), rng.randf_range(r[1] + 3, r[3] - 3))
		var near := false
		for d in doors:
			if Vector2(p.x, p.z).distance_to(Vector2(d.x, d.z)) < 9.0:
				near = true
		for o in others:
			if Vector2(p.x, p.z).distance_to(Vector2(o[1].x, o[1].z)) < (MIN_GAP if k < 30 else MIN_GAP * 0.5):
				near = true
		if not near:
			return p
	return Vector3((r[0] + r[2]) * 0.5, 3.0, (r[1] + r[3]) * 0.5)


## 壁ぎわの空いた所(宝箱・銃を置く)
static func _wall_spot(r: Array, rng: RandomNumberGenerator, doors: Array) -> Vector3:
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
		if ok:
			return p
	return Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)
