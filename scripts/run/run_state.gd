class_name RunState
extends RefCounted
## 1回のラン(拠点から出て、部屋を抜けて、戻るまで)の状態。
##
## マルチ対応を見越して、ここには「数値と文字列だけ」を置く(ノードを持たない)。
##   - 部屋の形・敵の配置・報酬の抽選は seed から決まる(plan_room / roll_*)。
##     ホストは seed を送るだけで、全員が同じ部屋を組み立てられる。
##   - 状態を変えるのは下の「出来事」の関数だけ(enter_room / enemy_killed / take_part / finish)。
##     マルチではホストがこれを呼び、結果を全員に配る形にする。
##   - to_dict() / from_dict() で丸ごと送れる・保存できる。
##
## 今のシーンをまたいで残すため、進行中のランは static 変数 current に置く。

enum Phase { ENTRANCE, FIGHT, CLEARED, DONE }

## 部屋の数と中身(index 0 は最初の部屋)。[射手, 重装, 弾幕の濃さ]
const ROOMS := [
	[3, 0, 1.0],
	[5, 0, 1.0],
	[4, 1, 1.0],
	[4, 2, 1.2],
]
## 敵を倒したときにパーツを落とす確率
const DROP_SHOOTER := 0.18
const DROP_HEAVY := 1.0
## 部屋をクリアしたとき並ぶ報酬の数(1つだけ選べる)
const REWARD_CHOICES := 3
## 部屋をクリアしたときの回復
const CLEAR_HEAL := 25.0

## 進行中のラン(拠点では null)
static var current: RunState
## 直前のランの結果(拠点に戻ったとき表示する)
static var last_result := {}

var seed_value := 0
var room := 0
var phase := Phase.ENTRANCE
## 持っている銃 [{type, seed, parts}]
var loadout: Array = []
## パーツの在庫 [{id, seed}](1個ずつ性能が違う。PartRoll)
var inventory: Array = []
var kills := 0
## 手に入れたパーツ [{id, seed}](手に入れた順)
var picked: Array = []
var elapsed := 0.0
## "clear" / "dead" / ""(途中)
var result := ""


static func start(seed_val: int, guns: Array) -> RunState:
	var r := RunState.new()
	r.seed_value = seed_val
	for g in guns:
		r.loadout.append(g)
	current = r
	last_result = {}
	return r


func room_count() -> int:
	return ROOMS.size()


func is_last_room() -> bool:
	return room >= ROOMS.size() - 1


## 部屋ごとの乱数(seed と部屋番号と用途から決まる。同じ seed なら誰が作っても同じ)
func rng_for(idx: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, idx, what])
	return r


# ======================= 部屋の設計図(データだけ) =======================

## 部屋 idx の設計図。{w, d, boxes: [[中心, 大きさ]], enemies: [[種類, 位置]], fury}
## 位置は部屋の入口の中央を原点に、奥が -z。
func plan_room(idx: int) -> Dictionary:
	var rng := rng_for(idx, "room")
	var w := float(rng.randi_range(7, 9) * 4)    # 28〜36m
	var d := float(rng.randi_range(6, 8) * 4)    # 24〜32m
	var boxes: Array = []
	# 遮蔽物: 箱と柱。入口の前と、出口の手前の報酬の場所は空ける
	var n := rng.randi_range(4, 7)
	var tries := 0
	while boxes.size() < n and tries < 60:
		tries += 1
		var size: Vector3
		match rng.randi() % 4:
			0: size = Vector3(2, 2, 2)
			1: size = Vector3(4, 2, 2)
			2: size = Vector3(2, 6, 2)     # 柱
			_: size = Vector3(3, 1.2, 3)   # 低い台(乗れる)
		var c := Vector3(rng.randf_range(-w * 0.5 + 3, w * 0.5 - 3), size.y * 0.5, -rng.randf_range(5, d - 5))
		if absf(c.x) < 3.5 and c.z > -7:
			continue
		# 出口の手前(報酬が並ぶ所)は広く空ける
		if absf(c.x) < 8.0 and c.z < -d + 12:
			continue
		var ok := true
		for b in boxes:
			if (b[0] as Vector3).distance_to(c) < 4.5:
				ok = false
				break
		if ok:
			boxes.append([c, size])
	# 足場(二段ジャンプで乗る)を1つ
	if rng.randf() < 0.7:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		boxes.append([Vector3(side * (w * 0.5 - 4), 2.5, -d * rng.randf_range(0.35, 0.65)), Vector3(6, 0.5, 6)])

	var spec: Array = ROOMS[idx]
	var enemies: Array = []
	for k in int(spec[0]) + int(spec[1]):
		var kind := Enemy.Kind.SHOOTER if k < int(spec[0]) else Enemy.Kind.HEAVY
		# 奥の 2/3 に、高さ 2〜5m で浮かべる
		var p := Vector3(rng.randf_range(-w * 0.5 + 4, w * 0.5 - 4), rng.randf_range(2.0, 5.0), -rng.randf_range(d * 0.35, d - 4))
		enemies.append([kind, p])
	return {"w": w, "d": d, "boxes": boxes, "enemies": enemies, "fury": float(spec[2])}


# ======================= 報酬の抽選 =======================

## 持っているコアに付くパーツの候補(共通パーツ + そのコア専用)
func part_pool() -> Array:
	var cores := {}
	for g in loadout:
		var t := GunLibrary.find(g.type)
		if t and t.core_id != "":
			cores[t.core_id] = true
	var out := []
	for p in GunParts.PARTS:
		if p.core == "" or cores.has(p.core):
			out.append(p.id)
	return out


## 部屋 idx をクリアしたときの選択肢 [{id, seed}](種類の重複なし)。min_rarity 以上のレア度にする
func roll_rewards(idx: int, min_rarity := 0) -> Array:
	var rng := rng_for(idx, "reward")
	var pool := part_pool()
	var out := []
	while out.size() < REWARD_CHOICES and not pool.is_empty():
		var id: String = pool[rng.randi() % pool.size()]
		pool.erase(id)
		out.append({"id": id, "seed": PartRoll.seed_at_least(id, rng.randi() | 1, min_rarity)})
	return out


## k 体目に倒した敵が落とすパーツ {id, seed}(空なら落とさない)
func roll_drop(idx: int, k: int, kind: Enemy.Kind) -> Dictionary:
	var rng := rng_for(idx, "drop%d" % k)
	var chance := DROP_HEAVY if kind == Enemy.Kind.HEAVY else DROP_SHOOTER
	if rng.randf() >= chance:
		return {}
	var pool := part_pool()
	if pool.is_empty():
		return {}
	return {"id": pool[rng.randi() % pool.size()], "seed": rng.randi() | 1}


# ======================= 出来事 =======================

func enter_room(idx: int) -> void:
	room = idx
	phase = Phase.FIGHT


func room_cleared() -> void:
	phase = Phase.CLEARED


func enemy_killed() -> int:
	kills += 1
	return kills


func take_part(item: Dictionary) -> void:
	inventory.append(item.duplicate())
	picked.append(item.duplicate())


func finish(how: String, guns: Array) -> void:
	result = how
	phase = Phase.DONE
	loadout = guns.duplicate(true)
	last_result = to_dict()
	current = null


func to_dict() -> Dictionary:
	return {
		"seed": seed_value, "room": room, "phase": phase, "loadout": loadout.duplicate(true),
		"inventory": inventory.duplicate(true), "kills": kills, "picked": picked.duplicate(true),
		"elapsed": elapsed, "result": result, "rooms": room_count(),
	}


static func from_dict(d: Dictionary) -> RunState:
	var r := RunState.new()
	r.seed_value = d.seed
	r.room = d.room
	r.phase = d.phase
	r.loadout = d.loadout.duplicate(true)
	r.inventory = d.inventory.duplicate(true)
	r.kills = d.kills
	r.picked = d.picked.duplicate(true)
	r.elapsed = d.elapsed
	r.result = d.result
	return r
