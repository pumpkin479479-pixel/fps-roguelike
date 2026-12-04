class_name PartRoll
extends RefCounted
## 拾ったパーツ1個の性能の抽選。パーツ1個 = {id, seed}(数値だけなので通信・保存しやすい)。
## seed から レア度 → 性能ごとの出来(q)→ 最終的な効果(mods)と 見た目の伸び縮み(shape) が決まる。
##
## - レア度は平均を底上げするだけ。同じレア度でも性能ごとに出来がばらつく
## - 「癖付き」: 1つの性能が大きく良く、別の1つが大きく悪い(25%)
## - エピック以上は、パーツに無い性能が1〜2個おまけで付く
## - seed 0 は「標準品」(表の数値そのまま。拠点の使い放題で使う)
##
## q は「良さ」: 0 が標準、+0.4 でかなり良い、-0.4 でかなり悪い。良し悪しの向きは STAT_DIR。

const RARITY_MEAN := [-0.04, 0.1, 0.22, 0.36]
const SPREAD := 0.22
const QUIRK_CHANCE := 0.25
const QUIRK := 0.45

## 抽選する性能: +1 = 大きいほど良い、-1 = 小さいほど良い
const STAT_DIR := {
	"damage": 1, "rpm": 1, "reload": -1, "spread": -1, "bullet_speed": 1, "recoil": -1, "life": 1,
	"bullet_size": 1, "melee_damage": 1, "melee_rate": 1, "ads_spread": -1, "speedload_mult": -1,
	"spinup": -1, "magazine_add": 1, "magazine_mul": 1, "weight_add": -1,
}
## おまけの性能の候補
const AFFIXES := ["damage", "rpm", "spread", "recoil", "reload", "bullet_speed"]
const STAT_NAMES := {
	"damage": "威力", "rpm": "連射", "reload": "リロード", "spread": "拡散", "bullet_speed": "弾速",
	"recoil": "反動", "life": "射程", "bullet_size": "弾の太さ", "melee_damage": "近接威力",
	"melee_rate": "近接の速さ", "ads_spread": "構えた拡散", "speedload_mult": "高速リロード",
	"spinup": "回り始め", "magazine_add": "装弾", "magazine_mul": "装弾", "weight_add": "重さ",
}
## 見た目の長さを決める性能(枠ごとに、先にあるものを使う)
const SHAPE_STAT := {
	"barrel": ["bullet_speed", "damage", "rpm"],
	"muzzle": ["bullet_speed", "recoil", "spread"],
	"mag": ["magazine_add", "magazine_mul"],
	"sight": ["ads_spread"],
	"stock": ["recoil"],
	"melee": ["melee_damage"],
}

static var _cache := {}


## {id, seed} → 抽選結果
## {id, seed, rarity, quirk, q: {性能: 出来}, mods: {最終の効果}, length, size, score}
static func make(id: String, seed_val: int) -> Dictionary:
	var key := "%s:%d" % [id, seed_val]
	if _cache.has(key):
		return _cache[key]
	var p := GunParts.get_part(id)
	var out := {"id": id, "seed": seed_val, "rarity": 0, "quirk": false, "q": {}, "mods": {}, "length": 1.0, "size": 1.0, "score": 0.0}
	if p.is_empty():
		return out
	var base: Dictionary = p.mods
	out.mods = base.duplicate()
	if seed_val == 0:
		_cache[key] = out
		return out

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([id, seed_val])
	var r := rng.randf()
	var rarity := 3 if r > 0.97 else 2 if r > 0.85 else 1 if r > 0.55 else 0
	out.rarity = rarity
	var mean: float = RARITY_MEAN[rarity]

	# 抽選する性能: パーツが持っているもの
	var q := {}
	for k in base:
		if STAT_DIR.has(k):
			q[k] = mean + rng.randf_range(-SPREAD, SPREAD)
	# おまけ(エピック 1 個、レジェンド 2 個)
	var extra := 0 if rarity < 2 else rarity - 1
	var pool: Array = AFFIXES.filter(func(a): return not q.has(a))
	for k in extra:
		if pool.is_empty():
			break
		var a: String = pool[rng.randi() % pool.size()]
		pool.erase(a)
		q[a] = mean * 0.8 + rng.randf_range(0.0, SPREAD)
	# 癖付き: 1つを大きく上げ、別の1つ(無ければおまけを足して)を大きく下げる
	if rng.randf() < QUIRK_CHANCE and not q.is_empty():
		out.quirk = true
		var keys := q.keys()
		var up: String = keys[rng.randi() % keys.size()]
		q[up] += QUIRK
		var down_pool: Array = keys.filter(func(k): return k != up)
		var down: String
		if down_pool.is_empty():
			down = pool[rng.randi() % pool.size()] if not pool.is_empty() else "weight_add"
			q[down] = 0.0
		else:
			down = down_pool[rng.randi() % down_pool.size()]
		q[down] -= QUIRK
	for k in q:
		q[k] = clampf(q[k], -0.9, 0.9)
	out.q = q

	# 効果に反映
	var mods := out.mods as Dictionary
	for k in q:
		mods[k] = _apply(k, mods.get(k, null), q[k])
	# 見た目: 長さは枠の代表の性能、太さは全体の出来
	var sum := 0.0
	for k in q:
		sum += q[k]
	out.score = sum / maxf(q.size(), 1)
	var main_q := 0.0
	for s in SHAPE_STAT.get(p.slot, []):
		if q.has(s):
			main_q = q[s]
			break
	out.length = clampf(1.0 + 0.32 * main_q, 0.78, 1.32)
	out.size = clampf(1.0 + 0.12 * out.score, 0.92, 1.1)
	_cache[key] = out
	return out


## 出来 qv を性能 k の値 v(無ければ素の状態)に掛ける
static func _apply(k: String, v: Variant, qv: float) -> Variant:
	var dir: int = STAT_DIR[k]
	match k:
		"magazine_add":
			return maxi(0, roundi(float(v if v != null else 0) * (1.0 + qv) + (4.0 * qv if v == null else 0.0)))
		"magazine_mul":
			var m := float(v if v != null else 1.0)
			return maxf(1.0, 1.0 + (m - 1.0) * (1.0 + 0.6 * qv))
		"weight_add":
			# 重さは悪い出来ほど重い。癖で足されたときは素の 0.6kg から
			var w := float(v if v != null else 0.6)
			return maxf(0.0, w * (1.0 - 0.7 * qv))
		_:
			var f := maxf(0.2, 1.0 + 0.75 * qv)
			var m := float(v if v != null else 1.0)
			return m * f if dir > 0 else m / f


## 説明の行(性能ごとに、最終の効果と標準品からの差。▲ = 良い方向)。[文字, 良い差か]
static func stat_lines(roll: Dictionary) -> Array:
	var out := []
	var base: Dictionary = GunParts.get_part(roll.id).get("mods", {})
	for k in roll.q:
		var v = roll.mods[k]
		var txt := ""
		match k:
			"magazine_add": txt = "装弾 %+d" % int(v)
			"weight_add": txt = "重さ +%.1fkg" % float(v)
			"magazine_mul": txt = "装弾 ×%.1f" % float(v)
			"melee_damage", "melee_rate": txt = "%s %.1f" % [STAT_NAMES[k], float(v)]
			_: txt = "%s ×%.2f" % [STAT_NAMES.get(k, k), float(v)]
		var qv: float = roll.q[k]
		# 標準品からの差(良くなった向きを +): 掛け算の性能は比、足し算の性能は差
		var std: Variant = base.get(k, null)
		var diff := ""
		if k in ["magazine_add", "weight_add"]:
			var dv := float(v) - float(std if std != null else 0.0)
			if absf(dv) >= 0.05:
				diff = ("%+d" % roundi(dv)) if k == "magazine_add" else ("%+.1fkg" % dv)
		else:
			var r := float(v) / float(std if std != null else 1.0)
			var pct := (r - 1.0) * 100.0
			if absf(pct) >= 1.0:
				diff = "%+d%%" % roundi(pct)
		if diff != "":
			txt += "  %s %s" % ["▲" if qv > 0 else "▼", diff]
		if not base.has(k):
			txt += " (おまけ)"
		out.append([txt, qv >= 0.0])
	return out


## 1行の要約: 「レア 癖付き 出来 +12%」
static func headline(roll: Dictionary) -> String:
	if int(roll.seed) == 0:
		return "標準品"
	return "%s%s  出来 %+d%%" % [GunInstance.RARITY_NAMES[roll.rarity], "  癖付き" if roll.quirk else "", roundi(roll.score * 100)]


## 報酬用: レア度が min_rarity 以上になる seed を、元の seed から決まった順に探す
static func seed_at_least(id: String, seed_val: int, min_rarity: int) -> int:
	var s := seed_val
	for k in 200:
		if s != 0 and int(make(id, s).rarity) >= min_rarity:
			return s
		s = hash([s, k]) & 0x7fffffff
	return s
