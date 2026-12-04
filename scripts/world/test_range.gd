extends Node3D
## 試射場(M1 のメインシーン)。
## 部屋、プレイヤー、敵、落ちている銃を用意する。敵を倒すと一定確率で銃が丸ごと落ちる。
##   F3 … 弾幕ショー(重装の敵を増やして画面を弾で埋める。負荷の体感用)
##   F4 … 足元にランダムな銃を1丁落とす
##   Tab … パーツの付け替え(PartsPanel) / X … 見ている銃を分解して、付いていたパーツを1つ得る
##   F6 … 敵を出す / 消す(拠点では入口横の端末に E でも切り替えられる)
## hub = true(scenes/armory.tscn)のときは「拠点」: 武器棚・作業台・距離別のカカシの射撃レーンがあり、
## 敵は最初は出ない。武器棚の銃は取るとすぐ補充される。
## 手前にカカシ(DPS 計測用の的)を3体、近・中・遠に置く。

const GUN_DIR := "res://data/guns/"
const SHOOTERS := 6
const HEAVIES := 2
const DROP_CHANCE := 0.45

var gun_types: Array[GunType] = []
var storm := false
## 拠点として組み立てる(scenes/armory.tscn)
@export var hub := false
## 敵が出ているか(F6 で切り替え)
var enemies_on := true
var _console: Node3D
var _console_label: Label3D
## 出撃ゲート(拠点だけ)。E でランに出る
var _gate: Node3D
const RUN_SCENE := "res://scenes/run.tscn"
## パーツの在庫 [{id, seed}](PartRoll)
var inventory: Array = []
## 試遊用: パーツを在庫に関係なく何でも付けられる
var unlimited := true
## 敵が落とす銃のうち、コア(パーツが付く銃)の割合
const CORE_DROP_CHANCE := 0.7

var _hud: Node

var _bm: BulletManager
var _player: Player
var _rng := RandomNumberGenerator.new()
var _storm_enemies: Array[Enemy] = []


func _ready() -> void:
	_rng.randomize()
	_load_gun_types()
	enemies_on = not hub
	if "--enemies" in OS.get_cmdline_user_args():
		enemies_on = true
	if hub:
		RoomBuilder.build(self, false)
		_build_hub()
	else:
		RoomBuilder.build(self)

	_bm = BulletManager.new()
	add_child(_bm)

	_player = preload("res://scenes/player.tscn").instantiate()
	_player.position = Vector3(0, 0.1, 26 if hub else 22)
	add_child(_player)
	_player.add_to_group("player")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--yaw="):  # 画面確認用: 向きを変えて始める
			_player.rotation_degrees.y = float(a.trim_prefix("--yaw="))
	# 初期装備: 2つのコア(素の状態)。開発用に `-- --start-gun=ak47` で1丁目を変えられる。
	# `-- --parts=hd_cannon,melee_drill` で1丁目にパーツを付けて始める(画面確認用)
	var start_id := "sparrow"
	var start_parts := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--start-gun="):
			start_id = a.trim_prefix("--start-gun=")
		elif a.begins_with("--parts="):
			start_parts = a.trim_prefix("--parts=").split(",", false)
		elif a == "--no-unlimited":
			unlimited = false
		elif a.begins_with("--give-parts="):
			# 開発用: 抽選済みのパーツを N 個在庫に入れて始める
			for k in int(a.trim_prefix("--give-parts=")):
				var p: Dictionary = GunParts.PARTS[_rng.randi() % GunParts.PARTS.size()]
				inventory.append({"id": p.id, "seed": _rng.randi() | 1})
	if GunViewer.carry_gun:
		# 観察台から戻ったときは、見ていた銃をそのまま持つ
		_player.holder.give(GunViewer.carry_gun)
		GunViewer.carry_gun = null
	else:
		var second := "hound" if start_id != "hound" else "sparrow"
		var first := _bare(_find_type(start_id))
		for id in start_parts:
			var p := GunParts.get_part(id)
			if not p.is_empty():
				first.parts[p.slot] = id
		first.recompute()
		first.ammo = first.magazine
		first.speedloaders = first.speedloaders_max
		_player.holder.give(first)
		_player.holder.give(_bare(_find_type(second)))
		_player.holder.switch_to(0)

	var hud := preload("res://scripts/ui/hud.gd").new()
	hud.setup(_player, _bm, self)
	add_child(hud)
	_hud = hud
	var panel := PartsPanel.new()
	panel.setup(_player, self)
	add_child(panel)
	if "--open-parts" in OS.get_cmdline_user_args():
		panel.toggle.call_deferred()

	if enemies_on:
		_spawn_wave()
	if hub:
		return

	# カカシ(近 6m・中 15m・遠 30m)
	for pos in [Vector3(-3, 1.1, 16), Vector3(3, 1.3, 7), Vector3(0, 1.6, -8)]:
		var d := Enemy.new().setup(Enemy.Kind.DUMMY, pos)
		add_child(d)

	# 全種を1丁ずつ床に並べる(コアはパーツ付きで抽選)。コアは手前にもう1列
	var n := gun_types.size()
	for k in n:
		var x := -20.0 + 40.0 * k / maxf(n - 1, 1)
		add_child(GunPickup.create(GunInstance.roll(gun_types[k], _rng.randi()), Vector3(x, 0, 18)))
	var cores := gun_types.filter(func(t: GunType): return t.core_id != "")
	for k in 4:
		add_child(GunPickup.create(GunInstance.roll(cores[k % cores.size()], _rng.randi()), Vector3(-9 + k * 6, 0, 25)))


# ======================= 拠点 =======================
## 射撃位置の台(z = FIRE_LINE)から奥(-z)へ射撃レーン。手前(+z)が武器庫。
const FIRE_LINE := 18.0


func _build_hub() -> void:
	var wood := _flat(Color(0.42, 0.30, 0.20))
	var metal := _flat(Color(0.25, 0.27, 0.31))
	var stripe := _flat(Color(0.95, 0.75, 0.2))
	# 射撃位置の台(中央は通路として空ける)と床の黄色い線
	for sx in [-1, 1]:
		RoomBuilder._box(self, Vector3(sx * 11.0, 0.5, FIRE_LINE), Vector3(18, 1.0, 0.8), metal)
	RoomBuilder._box(self, Vector3(0, 0.005, FIRE_LINE - 0.6), Vector3(40, 0.01, 0.15), stripe)
	# 射撃レーン: レーンを分ける低い仕切りと、距離の札、カカシ
	for x in [-12.0, -4.0, 4.0, 12.0]:
		RoomBuilder._box(self, Vector3(x, 0.4, FIRE_LINE - 6.0), Vector3(0.3, 0.8, 10), metal)
	var lanes := [[-16.0, 5.0], [-8.0, 10.0], [8.0, 20.0], [16.0, 35.0]]
	for l in lanes:
		var z: float = FIRE_LINE - float(l[1])
		var d := Enemy.new().setup(Enemy.Kind.DUMMY, Vector3(l[0], 1.3, z))
		add_child(d)
		_sign("%dm" % int(l[1]), Vector3(l[0], 3.6, z), 96)
		RoomBuilder._box(self, Vector3(l[0], 0.005, z), Vector3(3, 0.01, 0.15), stripe)
	# 奥の広場(敵を出したときに戦う所): 遮蔽物と二段ジャンプの足場、坂
	var box_mat := _flat(Color(0.62, 0.48, 0.30))
	for p: Vector3 in [Vector3(-6, 0, -12), Vector3(6, 0, -20), Vector3(-18, 0, -22), Vector3(20, 0, -8), Vector3(0, 0, -6)]:
		RoomBuilder._box(self, p + Vector3(0, 1, 0), Vector3(2, 2, 2), box_mat)
	RoomBuilder._box(self, Vector3(-24, 2.5, -10), Vector3(6, 0.5, 6), _flat(Color(0.30, 0.45, 0.60)))
	RoomBuilder._ramp(self, Vector3(24, 0, -14), Vector3(6, 3, 12), _flat(Color(0.30, 0.45, 0.60)))

	# 武器庫: 奥の壁ぞいに武器棚。左がコア(パーツ付け替えできる)、右がその他の銃
	var rack_z := 30.5
	RoomBuilder._box(self, Vector3(-11, 0.45, rack_z), Vector3(18, 0.9, 1.6), wood)
	RoomBuilder._box(self, Vector3(11, 0.45, rack_z), Vector3(18, 0.9, 1.6), wood)
	_sign("コア(パーツを付け替えられる)", Vector3(-11, 3.4, rack_z + 1.0), 64)
	_sign("その他の銃", Vector3(11, 3.4, rack_z + 1.0), 64)
	var cores := gun_types.filter(func(t: GunType): return t.core_id != "")
	var others := gun_types.filter(func(t: GunType): return t.core_id == "")
	# コアは素の状態を1丁ずつ + パーツ付きを2丁ずつ
	var core_list := []
	for t in cores:
		core_list.append([t, true])
		core_list.append([t, false])
		core_list.append([t, false])
	_place_rack(core_list, -19.0, -3.0, rack_z)
	_place_rack(others.map(func(t): return [t, false]), 3.0, 19.0, rack_z)

	# 武器庫は壁の影になって暗いので照明を足す
	for lp: Vector3 in [Vector3(-11, 5, 27), Vector3(11, 5, 27), Vector3(0, 5, 22)]:
		var lamp := OmniLight3D.new()
		lamp.position = lp
		lamp.omni_range = 14.0
		lamp.light_energy = 1.6
		lamp.light_color = Color(1.0, 0.93, 0.82)
		add_child(lamp)

	# 作業台(左)と、敵を出す端末(右)
	RoomBuilder._box(self, Vector3(-14, 0.45, 23), Vector3(4, 0.9, 2), wood)
	_sign("作業台\nTab パーツ付け替え / X 銃を分解", Vector3(-14, 2.2, 23), 48)
	_console = RoomBuilder._box(self, Vector3(14, 0.7, 23), Vector3(1.2, 1.4, 0.8), metal)
	_console_label = _sign("", Vector3(14, 2.3, 23), 56)
	_update_console()
	_build_gate()


## 出撃ゲート: 右奥の角。E で今持っている銃を素の状態にしてランへ出る
func _build_gate() -> void:
	var gp := Vector3(25, 0, 24)
	var frame := _flat(Color(0.2, 0.22, 0.26))
	# 拠点の中央(-x 側)から見て正面になるよう、z 方向に開いた門にする
	for sz in [-1.6, 1.6]:
		RoomBuilder._box(self, gp + Vector3(0, 1.75, sz), Vector3(0.5, 3.5, 0.5), frame)
	RoomBuilder._box(self, gp + Vector3(0, 3.7, 0), Vector3(0.5, 0.4, 3.7), frame)
	var mi := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(0.1, 3.3, 2.7)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.5, 0.2, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(1.0, 0.45, 0.15)
	m.emission_energy_multiplier = 3.0
	mi.material_override = m
	mi.position = gp + Vector3(0, 1.75, 0)
	add_child(mi)
	_gate = mi
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.55, 0.25)
	glow.light_energy = 3.0
	glow.omni_range = 8.0
	glow.position = gp + Vector3(-1.5, 2, 0)
	add_child(glow)
	var title := _sign("出撃ゲート [E]", gp + Vector3(0, 5.0, 0), 140)
	title.modulate = Color(1.0, 0.75, 0.45)
	_sign("今の2丁を素の状態で持って出る", gp + Vector3(0, 4.2, 0), 64)
	# 直前のランの結果
	if not RunState.last_result.is_empty():
		var l := _sign("前回のラン\n" + RunHud.summary(RunState.last_result), gp + Vector3(-5.5, 3.2, 1.5), 40)
		l.modulate = Color(0.6, 1.0, 0.7) if RunState.last_result.result == "clear" else Color(1.0, 0.65, 0.6)


func _looking_at_gate() -> bool:
	if _gate == null:
		return false
	var cam := _player.camera
	var to := _gate.global_position - cam.global_position
	return to.length() < 4.0 and (-cam.global_basis.z).dot(to.normalized()) > 0.6


## ランに出る。持っている銃はパーツを外して持ち出す(パーツはランの中で集める)
func start_run(seed_val := -1) -> void:
	var guns: Array = []
	for g in _player.holder.slots:
		var d := GunLibrary.to_data(g)
		d.parts = {}
		d.part_seeds = {}
		guns.append(d)
	var state := RunState.start(seed_val if seed_val >= 0 else randi(), guns)
	# マルチ: ホストなら参加者も同じ seed でランへ出る
	Net.host_started_run(state)
	get_tree().change_scene_to_file.call_deferred(RUN_SCENE)


## 武器棚に銃を並べる。bare なら素の状態(パーツなし)
func _place_rack(list: Array, x0: float, x1: float, z: float) -> void:
	for k in list.size():
		var x := x0 + (x1 - x0) * (k + 0.5) / list.size()
		_rack_gun(list[k][0], list[k][1], Vector3(x, 0.9, z))


func _rack_gun(t: GunType, bare: bool, pos: Vector3) -> void:
	var g := _bare(t) if bare else GunInstance.roll(t, _rng.randi())
	var p := GunPickup.create(g, pos)
	p.set_meta("rack", [t, bare])
	add_child(p)


func _sign(text: String, pos: Vector3, size: int, on_floor := false) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 12
	l.pixel_size = 0.006
	l.position = pos
	if on_floor:
		l.rotation_degrees.x = -90
	else:
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(l)
	return l


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _update_console() -> void:
	if _console_label:
		_console_label.text = "敵: %s\n[E] / F6 で切り替え" % ("出ている" if enemies_on else "なし")
		_console_label.modulate = Color(1, 0.5, 0.4) if enemies_on else Color(0.6, 1, 0.7)


## 敵を出す / 消す
func set_enemies(on: bool) -> void:
	enemies_on = on
	if on:
		_spawn_wave()
	else:
		storm = false
		_storm_enemies.clear()
		for n in get_tree().get_nodes_in_group("enemies"):
			var e := n as Enemy
			if e and e.kind != Enemy.Kind.DUMMY:
				e.dead = true
				e.queue_free()
		_bm.clear()
	_update_console()
	if _hud:
		_hud.call("toast", "敵を出した" if on else "敵を消した")


func _spawn_wave() -> void:
	for k in SHOOTERS:
		_spawn_enemy(Enemy.Kind.SHOOTER)
	for k in HEAVIES:
		_spawn_enemy(Enemy.Kind.HEAVY)


func _load_gun_types() -> void:
	for f in DirAccess.get_files_at(GUN_DIR):
		# 書き出し後は .tres.remap になるので両方を見る
		var path := GUN_DIR + f.trim_suffix(".remap")
		if path.ends_with(".tres"):
			var t := load(path) as GunType
			if t:
				gun_types.append(t)


## パーツの付いていない素の銃(性能のばらつきだけ)
func _bare(t: GunType) -> GunInstance:
	var g := GunInstance.roll(t, _rng.randi())
	g.parts.clear()
	g.part_seeds.clear()
	g.recompute()
	g.ammo = g.magazine
	g.speedloaders = g.speedloaders_max
	return g


## 落とす銃の種類: コアを多めに
func _drop_type() -> GunType:
	var cores := gun_types.filter(func(t: GunType): return t.core_id != "")
	if not cores.is_empty() and _rng.randf() < CORE_DROP_CHANCE:
		return cores[_rng.randi() % cores.size()]
	return gun_types[_rng.randi() % gun_types.size()]


func _find_type(id: String) -> GunType:
	for t in gun_types:
		if t.id == id:
			return t
	return gun_types[0]


func _spawn_enemy(kind: Enemy.Kind, fury := 1.0) -> Enemy:
	# 拠点では奥の広場だけに出す
	var pos := Vector3(_rng.randf_range(-24, 24), _rng.randf_range(2.0, 5.0), _rng.randf_range(-26, -4) if hub else _rng.randf_range(-26, 6))
	var e := Enemy.new().setup(kind, pos, fury)
	e.killed.connect(_on_enemy_killed)
	add_child(e)
	return e


func _on_enemy_killed(e: Enemy) -> void:
	_player.holder.on_kill()
	if _rng.randf() < DROP_CHANCE:
		var t := _drop_type()
		var p := e.global_position
		p.y = 0.0
		call_deferred("add_child", GunPickup.create(GunInstance.roll(t, _rng.randi()), p))
	if e in _storm_enemies:
		_storm_enemies.erase(e)
		return
	# 少し待って同じ種類を補充する(敵を消している間はしない)
	var kind := e.kind
	get_tree().create_timer(3.0).timeout.connect(func():
		if enemies_on:
			_spawn_enemy(kind))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_enemies"):
		set_enemies(not enemies_on)
	elif event.is_action_pressed("bullet_storm"):
		storm = not storm
		if storm:
			for k in 8:
				_storm_enemies.append(_spawn_enemy(Enemy.Kind.HEAVY, 3.0))
		else:
			for e in _storm_enemies:
				if is_instance_valid(e):
					e.queue_free()
			_storm_enemies.clear()
	elif event.is_action_pressed("gun_viewer"):
		# 持っている銃を観察台で見る
		var g := _player.holder.gun()
		GunViewer.start_gun_id = g.type.id if g else ""
		GunViewer.carry_gun = g
		GunViewer.return_scene = scene_file_path
		get_tree().change_scene_to_file.call_deferred("res://scenes/gun_viewer.tscn")
	elif event.is_action_pressed("spawn_gun"):
		var t := _drop_type()
		var p := _player.global_position - _player.global_basis.z * 2.0
		p.y = _player.global_position.y
		add_child(GunPickup.create(GunInstance.roll(t, _rng.randi()), p))


func _physics_process(_dt: float) -> void:
	# E で正面の銃を拾う
	if Input.is_action_just_pressed("interact"):
		if _looking_at_console():
			set_enemies(not enemies_on)
			return
		if _looking_at_gate():
			if Net.is_host():
				start_run()
			else:
				_hud.call("toast", "参加中: ホストが出撃すると一緒にランへ出る")
			return
		var p := looked_pickup()
		if p:
			var dropped := _player.holder.give(p.gun)
			var pos := p.global_position
			p.queue_free()
			if p.has_meta("rack"):
				# 武器棚の銃はすぐ補充する。持ちきれず捨てた銃は足元へ
				var info: Array = p.get_meta("rack")
				get_tree().create_timer(0.8).timeout.connect(func(): _rack_gun(info[0], info[1], pos))
				pos = _player.global_position - _player.global_basis.z * 1.2
				pos.y = _player.global_position.y
			if dropped:
				add_child(GunPickup.create(dropped, pos))
	# X で正面の銃を分解: 付いていたパーツから1つ(無ければそのコアのパーツから1つ)を在庫へ
	if Input.is_action_just_pressed("dismantle") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var p := looked_pickup()
		if p:
			_dismantle(p)


func _dismantle(p: GunPickup) -> void:
	var g := p.gun
	if g.type.core_id == "":
		_hud.call("toast", "%s はコアではないので分解できない" % g.display_name())
		return
	# 付いていたパーツ(抽選込みでそのまま)。無ければそのコアのパーツから新しく1つ
	var pool: Array = []
	for slot in g.parts:
		pool.append(g.part_item(slot))
	if pool.is_empty():
		for slot in GunParts.SLOT_ORDER:
			for part in GunParts.parts_for(g.type.core_id, slot):
				pool.append({"id": part.id, "seed": _rng.randi() | 1})
	var item: Dictionary = pool[_rng.randi() % pool.size()]
	if int(item.seed) == 0:
		item.seed = _rng.randi() | 1
	inventory.append(item)
	var part := GunParts.get_part(item.id)
	_hud.call("toast", "分解: %s を手に入れた(%s・%s)" % [part.name, GunParts.slot_name(part.slot),
		PartRoll.headline(PartRoll.make(item.id, int(item.seed)))])
	p.queue_free()


func _looking_at_console() -> bool:
	if _console == null:
		return false
	var cam := _player.camera
	var to := _console.global_position - cam.global_position
	return to.length() < 3.5 and (-cam.global_basis.z).dot(to.normalized()) > 0.8


## 視線の先 4m 以内にある銃。無ければ近くの銃(足元に落ちたものを拾いやすく)
func looked_pickup() -> GunPickup:
	var cam := _player.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 4.0, 8 | 1)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider is GunPickup:
		return hit.collider
	var best: GunPickup = null
	var best_d := 1.6
	for n in get_tree().get_nodes_in_group("pickups"):
		var d := (n as Node3D).global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best
