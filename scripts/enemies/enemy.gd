class_name Enemy
extends Node3D
## 試作用の敵。2Dの絵を3D空間に立てて表示する(常にカメラを向く板)。
##   射手 … 宙に浮いて漂い、自機狙いの奇数弾・自機外しの偶数弾・連弾を撃つ
##   重装 … 硬くて遅い。自機の高さに合わせたリング弾と渦巻き弾
##   突撃 … 地面を走って近づき、溜めてから突進して殴る(近接)。突進のあとは隙だらけ
##   カカシ … 動かず撃たず倒れない。直近3秒の DPS と、最後の1発(1回)のダメージを表示する(銃の比較用)
## ボス(is_boss)は重装の見た目のまま、いろいろな弾幕を順番に出す。
## 物理ボディは持たない。弾との当たり判定は BulletManager のグリッドで行う。
##
## 弾幕は STG の定石に沿う(docs/enemies.md):
##   奇数弾(自機狙い) … 真ん中の1発がプレイヤーへ。横に動けば避けられる
##   偶数弾(自機外し) … プレイヤーの所が隙間になる。動かなければ当たらない
##   連弾           … 撃ち始めの向きで数発。横に動き続ければ当たらない
##   リング / 渦巻き   … 全方位。プレイヤーの高さを通るように撃つ(高い所にいる大きな敵でも外れない)
##   ばらまき        … プレイヤーの方へ散らす(ボス)
## どの弾幕も撃つ前に、その弾の色に光る「溜め」(WINDUP 秒)がある。

signal killed(enemy: Enemy)

enum Kind { SHOOTER, HEAVY, DUMMY, CHARGER }

## 弾幕の種類ごとの色(溜めの光も同じ色)
const COLORS := {
	"odd": Color(1.0, 0.3, 0.6), "even": Color(1.0, 0.6, 0.2), "stream": Color(1.0, 0.25, 0.25),
	"ring": Color(0.6, 0.35, 1.0), "ring_gap": Color(1.0, 0.9, 0.3), "spiral": Color(0.3, 0.9, 1.0),
	"spray": Color(0.5, 1.0, 0.4),
}
const PATTERNS := {
	Kind.SHOOTER: ["odd", "even", "odd", "stream"],
	Kind.HEAVY: ["ring", "spiral", "ring_gap"],
}
const BOSS_PATTERNS := ["ring_gap", "odd", "spiral", "spray", "even", "ring", "stream"]
## 撃つ前の溜め(秒)
const WINDUP := 0.45
## 狙う所(プレイヤーの足元からの高さ)
const AIM_H := 1.0
## これより遠いと撃たない(m)
const RANGE := 55.0

## 突撃: 走る速さ、溜め始める距離、溜め・突進・隙の長さ、突進の速さ、殴りの届く距離とダメージ
const CH_SPEED := 6.0
const CH_START := 4.0
const CH_WIND := 0.55
const CH_LUNGE := 0.3
const CH_LUNGE_SPEED := 15.0
const CH_RECOVER := 1.0
const CH_REACH := 1.4
const CH_DMG := 20.0
const CH_HEIGHT := 0.9

var kind := Kind.SHOOTER
var hit_radius := 0.8
var max_hp := 120.0
var hp := 120.0
var dead := false
var is_boss := false
## 弾幕の濃さの倍率(F3 の弾幕ショーで上げる)
var fury := 1.0

## マルチ: 参加者の画面の敵は「写し」(remote)。動きはホストから届いた位置を追うだけで、
## 受けたダメージはホストへ知らせる(体力を減らして倒すのはホストだけ)
var remote := false
## マルチで敵を見分ける番号(区画 × 100 + 何体目)
var net_id := -1
## 溜めの光の強さ(0〜1)。ホストが写しへ送る
var glow_now := 0.0
var _net_pos := Vector3.ZERO
## ホストの敵が弾を撃ったとき(マルチで配る)。(位置, 速度, ダメージ, 大きさ, 弾幕の種類)
static var net_shot := Callable()
## 写しが撃たれた / 殴られたとき(ホストへ知らせる)。(net_id, ダメージ, 押す速さ)
static var net_hit := Callable()

var _sprite: Sprite3D
var _label: Label3D
var _recent_dmg := 0.0
var _recent_t := 0.0
var _flash := 0.0
var _anchor := Vector3.ZERO
var _t := 0.0
var _bm: BulletManager
var _rng := RandomNumberGenerator.new()

# 弾幕: 次に撃つまでの待ち、溜め中の弾幕、撃っている最中の弾幕(渦巻きなど時間のかかるもの)
var _cool := 0.0
var _wind := 0.0
var _pat := ""
var _pat_i := 0
var _run_t := 0.0
var _tick := 0.0
var _spiral := 0.0
var _locked := Vector3.ZERO
var _tint := Color.WHITE

# 突撃
enum CState { CHASE, WIND, LUNGE, RECOVER }
var _cs := CState.CHASE
var _cs_t := 0.0
var _dir := Vector3.FORWARD
var _hit_done := false
## 殴られて押される速さ(だんだん弱まる)
var _kb := Vector3.ZERO

static var _textures := {}


func setup(k: Kind, pos: Vector3, fury_mult := 1.0) -> Enemy:
	kind = k
	position = pos
	fury = fury_mult
	match kind:
		Kind.HEAVY:
			max_hp = 600.0
			hit_radius = 1.3
		Kind.DUMMY:
			max_hp = 1e9
			hit_radius = 0.9
		Kind.CHARGER:
			max_hp = 150.0
			hit_radius = 0.75
		_:
			max_hp = 120.0
			hit_radius = 0.8
	hp = max_hp
	return self


func _ready() -> void:
	add_to_group("enemies")
	_rng.randomize()
	_anchor = position
	_t = _rng.randf() * 10.0
	_cool = _rng.randf_range(0.6, 1.6)
	_pat_i = _rng.randi() % 4
	_spiral = _rng.randf() * TAU
	_bm = get_tree().get_first_node_in_group("bullet_manager") as BulletManager

	_sprite = Sprite3D.new()
	_sprite.texture = _texture_for(kind)
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.pixel_size = hit_radius * 2.3 / 32.0
	add_child(_sprite)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, hit_radius + 0.6, 0)
	_label.font_size = 64
	_label.outline_size = 12
	_label.modulate = Color(1, 0.95, 0.5)
	if kind == Kind.DUMMY:
		_label.font_size = 48
		_label.text = "カカシ\n撃って DPS を測る"
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0008
	add_child(_label)


func _process(dt: float) -> void:
	if dead:
		return
	_t += dt
	if kind == Kind.DUMMY:
		_dummy_process(dt)
		return
	if remote:
		_remote_process(dt)
		return
	var player := _target()
	var glow := 0.0
	if kind == Kind.CHARGER:
		glow = _charger_process(dt, player)
	else:
		# ふわふわ漂う
		var amp := 3.0 if kind == Kind.SHOOTER else 1.2
		if _kb.length() > 0.01:
			_anchor += _kb * dt
			_kb = _kb.move_toward(Vector3.ZERO, dt * 25.0)
		position = _anchor + Vector3(sin(_t * 0.6) * amp, sin(_t * 1.4) * 0.4, cos(_t * 0.45) * amp)
		if player and global_position.distance_to(player.global_position) < RANGE * (1.5 if is_boss else 1.0):
			glow = _attack_process(dt, player.global_position + Vector3(0, AIM_H, 0))
	glow_now = glow
	_draw_state(dt, glow)


## 狙う相手: 一番近い、倒れていないプレイヤー(マルチでは仲間の分身も含む)
func _target() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Node3D
		if p == null or p.get("downed"):
			continue
		var d := p.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


## 写し: ホストから届いた位置へなめらかに寄せる
func _remote_process(dt: float) -> void:
	if position.distance_to(_net_pos) > 8.0:
		position = _net_pos
	else:
		position = position.lerp(_net_pos, clampf(dt * 15.0, 0.0, 1.0))
	_draw_state(dt, glow_now)


## ホストから届いた状態(位置・体力・溜めの光と色)
func apply_net(pos: Vector3, hp_now: float, hp_max: float, glow: float, tint: Color) -> void:
	if _net_pos == Vector3.ZERO and position == Vector3.ZERO:
		position = pos
	_net_pos = pos
	hp = hp_now
	max_hp = hp_max
	glow_now = glow
	_tint = tint


func net_tint() -> Color:
	return _tint


func _draw_state(dt: float, glow: float) -> void:
	# 被弾の白い光、溜めの光、ダメージ表示
	_flash = maxf(0.0, _flash - dt * 8.0)
	var f := 1.0 + _flash * 3.0
	_sprite.modulate = Color(f, f, f).lerp(_tint * 2.2, glow)
	_sprite.scale = Vector3.ONE * (1.0 + 0.12 * glow)
	_recent_t -= dt
	if _recent_t <= 0.0:
		_recent_dmg = 0.0
		_label.text = ""
	else:
		_label.modulate.a = clampf(_recent_t / 0.3, 0.0, 1.0)


# ======================= 弾幕 =======================

## 待つ → 溜める → 撃つ。溜めの光の強さ(0〜1)を返す
func _attack_process(dt: float, target: Vector3) -> float:
	if _run_t > 0.0:
		_run_t -= dt
		_tick -= dt
		if _tick <= 0.0:
			_fire_tick(target)
		if _run_t <= 0.0:
			_cool = _cooldown()
		return 0.0
	if _wind > 0.0:
		_wind -= dt
		if _wind <= 0.0:
			_fire(target)
		return clampf(1.0 - _wind / WINDUP, 0.0, 1.0)
	_cool -= dt
	if _cool <= 0.0:
		var list: Array = BOSS_PATTERNS if is_boss else PATTERNS[kind]
		_pat = list[_pat_i % list.size()]
		_pat_i += 1
		_tint = COLORS[_pat]
		_wind = WINDUP
	return 0.0


func _cooldown() -> float:
	if is_boss:
		return _rng.randf_range(0.5, 0.9) / fury
	if kind == Kind.HEAVY:
		return _rng.randf_range(1.0, 1.5) / fury
	return _rng.randf_range(1.2, 1.9) / fury


## 溜め終わりに撃つ。時間のかかる弾幕は _run_t を立てて _fire_tick に任せる
func _fire(target: Vector3) -> void:
	var from := global_position
	var aim := (target - from).normalized()
	_locked = aim
	match _pat:
		"odd":
			var n := 7 if is_boss else (5 if fury > 1.1 else 3)
			_fan(aim, n, 11.0, 12.0)
			if is_boss:
				_run_t = 0.7
				_tick = 0.35
				_cool = 0.0
				return
		"even":
			_fan(aim, 6 if is_boss else 4, 11.0, 12.0)
		"stream":
			_run_t = 0.12 * (8 if is_boss else 5)
			_tick = 0.0
			return
		"ring":
			_ring(target, _ring_n(), 0.0, 8.0)
		"ring_gap":
			_ring(target, _ring_n(), 0.5, 8.0)
		"spiral":
			_run_t = 2.2 if is_boss else 1.6
			_tick = 0.0
			return
		"spray":
			_run_t = 1.4
			_tick = 0.0
			return
	_cool = _cooldown()


func _fire_tick(target: Vector3) -> void:
	var from := global_position
	match _pat:
		"odd":
			# ボスの奇数弾は少し遅れてもう1回(撃ち直しで狙い直す)
			_fan((target - from).normalized(), 7, 11.0, 12.0)
			_tick = 99.0
		"stream":
			_shot(from, _locked * 15.0, "stream", 0.5)
			_tick = 0.12
		"spiral":
			var arms := 6 if is_boss else 4
			for k in arms:
				_shot(from, _level_dir(_spiral + TAU * k / arms, from, target) * 9.0, "spiral", 0.5)
			_spiral += 0.23
			_tick = 0.1 / fury
		"spray":
			var aim := (target - from).normalized()
			var d := aim.rotated(Vector3.UP, deg_to_rad(_rng.randf_range(-35.0, 35.0)))
			d = (d + Vector3(0, _rng.randf_range(-0.12, 0.12), 0)).normalized()
			_shot(from, d * _rng.randf_range(7.0, 12.0), "spray", 0.55)
			_tick = 0.05 / fury


## 扇。n が奇数なら真ん中がプレイヤーへ(自機狙い)、偶数ならプレイヤーの所が隙間(自機外し)
func _fan(aim: Vector3, n: int, step_deg: float, speed: float) -> void:
	for k in n:
		var a := deg_to_rad((k - (n - 1) * 0.5) * step_deg)
		_shot(global_position, aim.rotated(Vector3.UP, a) * speed, _pat, 0.55)


func _ring_n() -> int:
	return mini(int((32 if is_boss else 24) * fury), 64)


## 全方位。half = 0 ならプレイヤーへの1発を含み、0.5 ならプレイヤーの所が隙間になる
func _ring(target: Vector3, n: int, half: float, speed: float) -> void:
	var from := global_position
	var base := atan2(target.z - from.z, target.x - from.x)
	for k in n:
		var a := base + TAU * (k + half) / n
		_shot(from, _level_dir(a, from, target) * speed, _pat, 0.7)


## 水平の向き a で、プレイヤーとの距離まで進んだときにプレイヤーの高さを通る向き
static func _level_dir(a: float, from: Vector3, target: Vector3) -> Vector3:
	var flat := Vector2(target.x - from.x, target.z - from.z).length()
	var slope := (target.y - from.y) / maxf(flat, 4.0)
	return Vector3(cos(a), slope, sin(a)).normalized()


func _shot(from: Vector3, vel: Vector3, pat: String, size: float) -> void:
	var dmg := 8.0 if size >= 0.7 else 6.0
	if _bm and _bm.spawn(from, vel, BulletManager.Team.ENEMY, dmg, 7.0, size, COLORS[pat]) and net_shot.is_valid():
		net_shot.call(from, vel, dmg, size, pat)


# ======================= 突撃(近接) =======================

## 走って近づく → 溜める(赤く光る) → 突進して殴る → 隙。溜めの光の強さを返す
func _charger_process(dt: float, player: Node3D) -> float:
	_cs_t -= dt
	var glow := 0.0
	_tint = Color(1.0, 0.2, 0.15)
	var to := Vector3.ZERO
	if player:
		to = player.global_position - global_position
		to.y = 0.0
	match _cs:
		CState.CHASE:
			if player and to.length() < RANGE:
				if to.length() < CH_START:
					_cs = CState.WIND
					_cs_t = CH_WIND
					_dir = to.normalized()
				else:
					_walk(to.normalized(), CH_SPEED * dt)
		CState.WIND:
			glow = clampf(1.0 - _cs_t / CH_WIND, 0.0, 1.0)
			# 溜めの間はゆっくりプレイヤーの方へ向き直す(最後の 0.2 秒は向きを固定)
			if player and _cs_t > 0.2 and to.length() > 0.1:
				_dir = _dir.slerp(to.normalized(), clampf(dt * 6.0, 0.0, 1.0)).normalized()
			if _cs_t <= 0.0:
				_cs = CState.LUNGE
				_cs_t = CH_LUNGE
				_hit_done = false
		CState.LUNGE:
			glow = 1.0
			_walk(_dir, CH_LUNGE_SPEED * dt)
			if player and not _hit_done:
				var d := player.global_position - global_position
				if Vector2(d.x, d.z).length() < CH_REACH and absf(d.y + CH_HEIGHT) < 1.4:
					_hit_done = true
					player.call("take_bullet_hit", CH_DMG, global_position)
			if _cs_t <= 0.0:
				_cs = CState.RECOVER
				_cs_t = CH_RECOVER
		CState.RECOVER:
			if _cs_t <= 0.0:
				_cs = CState.CHASE
	if _kb.length() > 0.01:
		_walk(_kb.normalized(), _kb.length() * dt)
		_kb = _kb.move_toward(Vector3.ZERO, dt * 25.0)
	_separate(dt)
	_stick_to_floor(dt)
	return glow


## 壁や箱にぶつかるなら少しずつ向きを変えて避ける
func _walk(dir: Vector3, dist: float) -> void:
	var space := get_world_3d().direct_space_state
	for ang in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var d := dir.rotated(Vector3.UP, ang)
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + d * (dist + hit_radius), 1)
		if space.intersect_ray(q).is_empty():
			global_position += d * dist
			return


## 突撃どうしで重ならない
func _separate(dt: float) -> void:
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e == self or e.kind != Kind.CHARGER or e.dead:
			continue
		var d := global_position - e.global_position
		d.y = 0.0
		if d.length() < 1.6 and d.length() > 0.01:
			_walk(d.normalized(), (1.6 - d.length()) * dt * 4.0)


## 足元の床(坂・高台・低い所)に合わせる。段差を落ちるときは速めに
func _stick_to_floor(dt: float) -> void:
	var p := global_position
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 12.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var want: float = hit.position.y + CH_HEIGHT
	global_position.y = move_toward(p.y, want, dt * (20.0 if want < p.y else 12.0))


## カカシ: 直近の被弾 [時刻, ダメージ]
var _hits: Array = []
var _burst := 0.0
var _burst_t := 0.0


func _dummy_process(dt: float) -> void:
	_flash = maxf(0.0, _flash - dt * 8.0)
	var f := 1.0 + _flash * 3.0
	_sprite.modulate = Color(f, f, f)
	_burst_t -= dt
	var now := Time.get_ticks_msec() / 1000.0
	while not _hits.is_empty() and now - float(_hits[0][0]) > 3.0:
		_hits.pop_front()
	if _hits.is_empty():
		if _burst_t < -2.0:
			_label.text = "カカシ\n撃って DPS を測る"
		return
	var sum := 0.0
	for h in _hits:
		sum += h[1]
	var span := clampf(now - float(_hits[0][0]), 0.5, 3.0)
	_label.text = "DPS %d\n1回 %d" % [roundi(sum / span), roundi(_burst)]


## 殴られて押される(プレイヤーの銃床殴り)。突撃は溜め・突進が止まってよろける。
## 重装は半分、ボスとカカシは動かない
func knockback(v: Vector3) -> void:
	if dead or is_boss or kind == Kind.DUMMY:
		return
	if remote:
		if net_hit.is_valid():
			net_hit.call(net_id, 0.0, v)
		return
	_kb = v * (0.5 if kind == Kind.HEAVY else 1.0)
	if kind == Kind.CHARGER:
		_cs = CState.RECOVER
		_cs_t = maxf(_cs_t, 0.7)


func take_damage(amount: float) -> void:
	if dead:
		return
	if kind == Kind.DUMMY:
		_flash = 1.0
		_hits.append([Time.get_ticks_msec() / 1000.0, amount])
		# 同じフレーム付近(0.05秒以内)の被弾は「1回」にまとめる(散弾・2連キャノン)
		_burst = amount if _burst_t <= 0.0 else _burst + amount
		_burst_t = 0.05
		return
	_flash = 1.0
	_recent_dmg += amount
	_recent_t = 0.8
	_label.text = str(roundi(_recent_dmg))
	if remote:
		# 写しは体力を減らさない(ホストが減らして、倒れたら知らせてくる)
		if net_hit.is_valid():
			net_hit.call(net_id, amount, Vector3.ZERO)
		return
	hp -= amount
	if hp <= 0.0:
		dead = true
		killed.emit(self)
		queue_free()


## 敵の絵(32x32)をコードで描く。本番は画像生成AIで描いた絵に差し替える。
static func _texture_for(k: Kind) -> Texture2D:
	if _textures.has(k):
		return _textures[k]
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var body := Color(0.85, 0.25, 0.35) if k == Kind.SHOOTER else Color(0.45, 0.3, 0.75)
	if k == Kind.DUMMY:
		body = Color(0.9, 0.75, 0.3)
	elif k == Kind.CHARGER:
		body = Color(0.95, 0.5, 0.15)
	var dark := body.darkened(0.5)
	for y in 32:
		for x in 32:
			var dx := x - 15.5
			var dy := y - 15.5
			var d := sqrt(dx * dx + dy * dy)
			var c := Color(0, 0, 0, 0)
			if k == Kind.DUMMY:
				# 的: 同心円
				if d < 15.0:
					c = body if int(d / 3.0) % 2 == 0 else Color(0.95, 0.95, 0.9)
			elif k == Kind.CHARGER:
				# とげとげの突撃: 下すぼまりの体と、上に2本の角
				var hw := 13.0 - maxf(dy, 0.0) * 0.45
				if absf(dx) < hw and dy > -12 and dy < 15:
					c = body if absf(dx) < hw - 1.5 else dark
				if dy < -6 and dy > -15 and absf(absf(dx) - 8.0 - (dy + 6) * 0.35) < 1.6:
					c = dark
			elif k == Kind.HEAVY:
				# 角ばった重装
				if absf(dx) < 14 and absf(dy) < 13:
					c = body if absf(dx) < 12.5 and absf(dy) < 11.5 else dark
				if absf(dy) < 2 and absf(dx) < 15:
					c = dark
			else:
				if d < 13.5:
					c = body if d < 12.0 else dark
				# 左右の羽
				if absf(dy) < 3 and absf(dx) < 15.5 and d >= 12.0:
					c = dark
			# 目
			if d < 6.0:
				c = Color(1, 1, 0.9)
			if d < 3.0:
				c = Color(0.1, 0.05, 0.1)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_textures[k] = tex
	return tex
