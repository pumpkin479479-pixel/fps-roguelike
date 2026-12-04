class_name RunState
extends RefCounted
## 1回のラン(拠点から出て、ステージを抜けて、戻るまで)の状態。
##
## マルチ対応を見越して、ここには「数値と文字列だけ」を置く(ノードを持たない)。
##   - ステージの形・敵の配置・宝箱・報酬の抽選は seed から決まる(StagePlan / roll_*)。
##     ホストは seed を送るだけで、全員が同じステージを組み立てられる。
##   - 状態を変えるのは下の「出来事」の関数だけ(enter_segment / enemy_killed / open_chest / take_part / boss_killed / finish)。
##     マルチではホストがこれを呼び、結果を全員に配る形にする。
##   - to_dict() / from_dict() で丸ごと送れる・保存できる。
##
## 今のシーンをまたいで残すため、進行中のランは static 変数 current に置く。

enum Phase { PLAYING, DONE }

## 敵を倒したときにパーツを落とす確率
const DROP_SHOOTER := 0.15
const DROP_HEAVY := 0.8
## 報酬の3択の数と、最低のレア度(中ボス = レア以上、ボス = エピック以上)
const REWARD_CHOICES := 3
const REWARD_MIN_RARITY := {"mid": 1, "boss": 2}
## 宝箱のパーツの最低レア度
const CHEST_MIN_RARITY := 1
## 区画の敵を全滅させたときの回復 / 中ボス・ボスを倒したときの回復
const CLEAR_HEAL := 12.0
const BOSS_HEAL := 40.0

## 進行中のラン(拠点では null)
static var current: RunState
## 直前のランの結果(拠点に戻ったとき表示する)
static var last_result := {}

var seed_value := 0
## 入った区画のうち一番奥の番号
var room := 0
var phase := Phase.PLAYING
## 持っている銃 [{type, seed, parts, part_seeds}]
var loadout: Array = []
## パーツの在庫 [{id, seed}](1個ずつ性能が違う。PartRoll)
var inventory: Array = []
var kills := 0
## 手に入れたパーツ [{id, seed}](手に入れた順)
var picked: Array = []
var elapsed := 0.0
## "clear" / "dead" / ""(途中)
var result := ""
## 敵が出た区画の番号
var entered: Array = []
## 開けた宝箱(区画の番号)
var chests_opened: Array = []
## 倒した中ボス・ボス("mid" / "boss")
var bosses: Array = []
## マルチ: 仲間が持っているコア(ドロップ・宝箱の候補に混ぜる。ホストが決めて配る)
var team_cores: Array = []

var _plan: Array = []


static func start(seed_val: int, guns: Array) -> RunState:
	var r := RunState.new()
	r.seed_value = seed_val
	for g in guns:
		r.loadout.append(g)
	current = r
	last_result = {}
	return r


## ステージの設計図(区画の一覧。StagePlan)
func plan() -> Array:
	if _plan.is_empty():
		_plan = StagePlan.make(seed_value)
	return _plan


func room_count() -> int:
	return plan().size()


## 用途ごとの乱数(seed と番号と用途から決まる。同じ seed なら誰が作っても同じ)
func rng_for(idx: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, idx, what])
	return r


# ======================= 報酬の抽選 =======================

## 持っているコアに付くパーツの候補(共通パーツ + そのコア専用)。
## own_only = false なら仲間のコアの分も混ぜる(みんなで取り合うドロップ・宝箱)
func part_pool(own_only := false) -> Array:
	var cores := {}
	for g in loadout:
		var t := GunLibrary.find(g.type)
		if t and t.core_id != "":
			cores[t.core_id] = true
	if not own_only:
		for c in team_cores:
			cores[c] = true
	var out := []
	for p in GunParts.PARTS:
		if p.core == "" or cores.has(p.core):
			out.append(p.id)
	return out


## 区画 idx の報酬の選択肢 [{id, seed}](種類の重複なし)。min_rarity 以上のレア度にする。
## 報酬は各自で選ぶので、自分のコアだけから。who(マルチの参加者番号)ごとに中身が変わる
func roll_rewards(idx: int, min_rarity := 0, who := 1) -> Array:
	var rng := rng_for(idx, "reward" if who == 1 else "reward%d" % who)
	var pool := part_pool(true)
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


## 区画 idx の宝箱の中身 {id, seed}
func roll_chest(idx: int) -> Dictionary:
	var rng := rng_for(idx, "chest")
	var pool := part_pool()
	var id: String = pool[rng.randi() % pool.size()]
	return {"id": id, "seed": PartRoll.seed_at_least(id, rng.randi() | 1, CHEST_MIN_RARITY)}


# ======================= 出来事 =======================

func enter_segment(idx: int) -> void:
	if not entered.has(idx):
		entered.append(idx)
	room = maxi(room, idx)


func enemy_killed() -> int:
	kills += 1
	return kills


func open_chest(idx: int) -> Dictionary:
	if chests_opened.has(idx):
		return {}
	chests_opened.append(idx)
	return roll_chest(idx)


func boss_killed(which: String) -> void:
	if not bosses.has(which):
		bosses.append(which)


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
		"elapsed": elapsed, "result": result, "rooms": room_count(), "entered": entered.duplicate(),
		"chests_opened": chests_opened.duplicate(), "bosses": bosses.duplicate(),
	}


## みんなで共有する分(ホストが配る)。在庫・持っている銃・拾った物は各自のもの
func shared_dict() -> Dictionary:
	return {
		"room": room, "phase": phase, "kills": kills, "elapsed": elapsed, "entered": entered.duplicate(),
		"chests_opened": chests_opened.duplicate(), "bosses": bosses.duplicate(), "team_cores": team_cores.duplicate(),
	}


## ホストから来た共有の分を反映する
func apply_shared(d: Dictionary) -> void:
	room = int(d.get("room", room))
	kills = int(d.get("kills", kills))
	elapsed = float(d.get("elapsed", elapsed))
	entered = (d.get("entered", entered) as Array).duplicate()
	chests_opened = (d.get("chests_opened", chests_opened) as Array).duplicate()
	bosses = (d.get("bosses", bosses) as Array).duplicate()
	team_cores = (d.get("team_cores", team_cores) as Array).duplicate()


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
	r.entered = d.get("entered", []).duplicate()
	r.chests_opened = d.get("chests_opened", []).duplicate()
	r.bosses = d.get("bosses", []).duplicate()
	return r
