class_name GunInstance
extends RefCounted
## ドロップした1丁の銃。銃種 + シード値 + レベルだけで性能が決まる
## (通信やセーブでは type_id / seed / level / rarity の数十バイトを送れば同じ銃が再現できる)。
##
## 性能 = (銃種の基礎値 × ±15% のばらつき × レア度・レベル補正) にパーツの効果を掛ける(recompute)。
## パーツは parts = {枠: パーツ id}(GunParts)。付いていない枠は素の状態。

enum Rarity { COMMON, RARE, EPIC, LEGEND }
const RARITY_NAMES := ["コモン", "レア", "エピック", "レジェンド"]
const RARITY_COLORS := [Color(0.85, 0.85, 0.85), Color(0.35, 0.65, 1.0), Color(0.75, 0.4, 1.0), Color(1.0, 0.7, 0.2)]
## レア度ごとのダメージ補正
const RARITY_DAMAGE := [1.0, 1.1, 1.22, 1.35]

var type: GunType
var seed_value := 0
var level := 1
var rarity := Rarity.COMMON

## 付いているパーツ {枠: パーツ id}
var parts := {}
## 付いているパーツの抽選 seed {枠: seed}(PartRoll。無い / 0 は標準品)
var part_seeds := {}
## パーツを付ける前の性能(ばらつき込み)
var base := {}

# 最終性能
var fire_mode := 0
var damage := 0.0
var rpm := 0.0
var magazine := 0
var reload_time := 0.0
var pellets := 1
var spread_deg := 0.0
var bullet_speed := 0.0
var recoil := 0.0
var weight := 0.0
var charge_time := 0.0
var bullet_life := 0.0
var bullet_size := 0.0
var pierce := 0
## パーツの特殊効果
var ammo_per_shot := 1
var shot_count := 1
var spinup := 0.0
var speedloaders_max := 0
var speedload_mult := 1.0
var melee := ""
var melee_damage := 0.0
var melee_rate := 1.0
var empty_melee_mult := 1.0
var ads_spread := 0.4
var ads_zoom := 0.0

## 実行中の状態
var ammo := 0
var speedloaders := 0


static func roll(gun_type: GunType, seed_val: int, lvl := 1) -> GunInstance:
	var g := GunInstance.new()
	g.type = gun_type
	g.seed_value = seed_val
	g.level = lvl
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var r := rng.randf()
	g.rarity = Rarity.LEGEND if r > 0.97 else Rarity.EPIC if r > 0.85 else Rarity.RARE if r > 0.55 else Rarity.COMMON
	# ばらつき: 0.85〜1.15。良い方向に振れるほうが嬉しい性能と、小さいほうが嬉しい性能がある
	var lv := 1.0 + 0.08 * (lvl - 1)
	g.base = {
		"damage": gun_type.damage * _v(rng) * RARITY_DAMAGE[g.rarity] * lv,
		"rpm": gun_type.rpm * _v(rng),
		"magazine": gun_type.magazine if gun_type.fixed_magazine else maxi(1, roundi(gun_type.magazine * _v(rng))),
		"reload": gun_type.reload_time * _v(rng),
		"pellets": maxi(1, roundi(gun_type.pellets * _v(rng))),
		"spread": gun_type.spread_deg * _v(rng),
		"bullet_speed": gun_type.bullet_speed * _v(rng),
		"recoil": gun_type.recoil * _v(rng),
		"weight": gun_type.weight * _v(rng),
		"charge_time": gun_type.charge_time * _v(rng),
	}
	# パーツの抽選は性能のばらつきの後(同じシードなら、パーツ付きでも素の性能は同じ)
	g.parts = GunParts.roll_parts(gun_type.core_id, rng)
	for slot in GunParts.SLOT_ORDER:
		if g.parts.has(slot):
			g.part_seeds[slot] = rng.randi() | 1
	g.recompute()
	g.ammo = g.magazine
	g.speedloaders = g.speedloaders_max
	return g


## パーツの効果を掛けて最終性能を出す。付け替えのたびに呼ぶ
func recompute() -> void:
	var mul := {"damage": 1.0, "rpm": 1.0, "reload": 1.0, "spread": 1.0, "bullet_speed": 1.0, "recoil": 1.0, "life": 1.0,
		"bullet_size": 1.0}
	var mag_mul := 1.0
	var mag_add := 0
	var w_add := 0.0
	var p_add := 0
	fire_mode = type.fire_mode
	ammo_per_shot = 1
	shot_count = 1
	spinup = 0.0
	speedloaders_max = 0
	speedload_mult = 1.0
	melee = ""
	melee_damage = 0.0
	melee_rate = 1.0
	empty_melee_mult = 1.0
	ads_spread = 0.4
	ads_zoom = 0.0
	for slot in part_seeds.keys():
		if not parts.has(slot):
			part_seeds.erase(slot)
	for slot in parts:
		var p := GunParts.get_part(parts[slot])
		if p.is_empty():
			continue
		var m: Dictionary = part_roll(slot).mods
		for k in m:
			match k:
				"magazine_mul": mag_mul *= m[k]
				"magazine_add": mag_add += int(m[k])
				"weight_add": w_add += m[k]
				"pierce_add": p_add += int(m[k])
				"fire_mode": fire_mode = m[k]
				"ammo_per_shot": ammo_per_shot = int(m[k])
				"shot_count": shot_count = int(m[k])
				"spinup": spinup = m[k]
				"speedloaders": speedloaders_max = int(m[k])
				"speedload_mult": speedload_mult = m[k]
				"melee": melee = m[k]
				"melee_damage": melee_damage = m[k]
				"melee_rate": melee_rate = m[k]
				"empty_melee_mult": empty_melee_mult = m[k]
				"ads_spread": ads_spread = m[k]
				"ads_zoom": ads_zoom = m[k]
				_:
					if mul.has(k):
						mul[k] *= m[k]
	damage = base.damage * mul.damage
	rpm = base.rpm * mul.rpm
	magazine = maxi(1, roundi(base.magazine * mag_mul) + mag_add)
	reload_time = base.reload * mul.reload
	pellets = base.pellets
	spread_deg = base.spread * mul.spread
	bullet_speed = base.bullet_speed * mul.bullet_speed
	recoil = base.recoil * mul.recoil
	weight = base.weight + w_add
	charge_time = base.charge_time
	bullet_life = type.bullet_life * mul.life
	bullet_size = type.bullet_size * mul.bullet_size
	pierce = type.pierce + p_add
	ammo = mini(ammo, magazine)
	speedloaders = mini(speedloaders, speedloaders_max)


## 枠に付いているパーツの抽選結果
func part_roll(slot: String) -> Dictionary:
	return PartRoll.make(parts.get(slot, ""), int(part_seeds.get(slot, 0)))


## 枠に付いているパーツ {id, seed}("" なら付いていない)
func part_item(slot: String) -> Variant:
	if not parts.has(slot):
		return ""
	return {"id": parts[slot], "seed": int(part_seeds.get(slot, 0))}


## パーツを付ける / 外す(item = {id, seed} か "")。recompute はしない
func set_part(slot: String, item: Variant) -> void:
	if item is Dictionary:
		parts[slot] = item.id
		part_seeds[slot] = int(item.seed)
	else:
		parts.erase(slot)
		part_seeds.erase(slot)


static func _v(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(0.85, 1.15)


func display_name() -> String:
	return type.display_name


## 重さ → 移動速度の倍率。3kg を基準に、重いほど遅く(最大 -25%)、軽い拳銃は少し速い(最大 +5%)
static func speed_multiplier(total_weight: float) -> float:
	return clampf(1.0 - (total_weight - 3.0) * 0.045, 0.75, 1.05)


## 1回撃ったときの総ダメージ
func shot_damage() -> float:
	return damage * pellets * shot_count


func dps() -> float:
	return shot_damage() * rpm / 60.0


func stat_lines() -> PackedStringArray:
	var mode := ["フルオート", "セミオート", "チャージ"][fire_mode] as String
	var n := pellets * shot_count
	var lines := PackedStringArray([
		"%s  Lv%d  %s" % [RARITY_NAMES[rarity], level, mode],
		"威力 %.0f%s   連射 %.0f/分" % [damage, (" ×%d" % n) if n > 1 else "", rpm],
		"装弾 %d%s   リロード %.2f秒" % [magazine, (" (1回で%d発)" % ammo_per_shot) if ammo_per_shot > 1 else "", reload_time],
		"拡散 %.1f° (構え %.1f°)   弾速 %.0f m/s" % [spread_deg, spread_deg * ads_spread, bullet_speed],
		"反動 %.1f   重さ %.1f kg (移動 %+d%%)" % [recoil, weight, roundi((speed_multiplier(weight) - 1.0) * 100.0)],
		"DPS %.0f%s" % [dps(), ("   貫通 %d" % pierce) if pierce > 0 else ""],
	])
	var extra := PackedStringArray()
	if spinup > 0.0:
		extra.append("回転 %.1f秒で全速" % spinup)
	if speedloaders_max > 0:
		extra.append("ローダー %d/%d" % [speedloaders, speedloaders_max])
	if melee != "":
		extra.append("%s %.0f%s" % ["銃剣" if melee == "bayonet" else "ドリル", melee_damage if melee == "bayonet" else melee_damage * melee_rate,
			"" if melee == "bayonet" else "/秒 (弾切れ ×%.0f)" % empty_melee_mult])
	if not extra.is_empty():
		lines.append("   ".join(extra))
	return lines
