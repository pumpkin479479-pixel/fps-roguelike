extends Node3D
## 試射場(M1 のメインシーン)。
## 部屋、プレイヤー、敵、落ちている銃を用意する。敵を倒すと一定確率で銃が丸ごと落ちる。
##   F3 … 弾幕ショー(重装の敵を増やして画面を弾で埋める。負荷の体感用)
##   F4 … 足元にランダムな銃を1丁落とす
##   Tab … パーツの付け替え(PartsPanel) / X … 見ている銃を分解して、付いていたパーツを1つ得る
## 手前にカカシ(DPS 計測用の的)を3体、近・中・遠に置く。

const GUN_DIR := "res://data/guns/"
const SHOOTERS := 6
const HEAVIES := 2
const DROP_CHANCE := 0.45

var gun_types: Array[GunType] = []
var storm := false
## パーツの在庫 {パーツ id: 個数}
var inventory := {}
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
	RoomBuilder.build(self)

	_bm = BulletManager.new()
	add_child(_bm)

	_player = preload("res://scenes/player.tscn").instantiate()
	_player.position = Vector3(0, 0.1, 22)
	add_child(_player)
	_player.add_to_group("player")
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

	# カカシ(近 6m・中 15m・遠 30m)
	for pos in [Vector3(-3, 1.1, 16), Vector3(3, 1.3, 7), Vector3(0, 1.6, -8)]:
		var d := Enemy.new().setup(Enemy.Kind.DUMMY, pos)
		add_child(d)

	for k in SHOOTERS:
		_spawn_enemy(Enemy.Kind.SHOOTER)
	for k in HEAVIES:
		_spawn_enemy(Enemy.Kind.HEAVY)

	# 全種を1丁ずつ床に並べる(コアはパーツ付きで抽選)。コアは手前にもう1列
	var n := gun_types.size()
	for k in n:
		var x := -20.0 + 40.0 * k / maxf(n - 1, 1)
		add_child(GunPickup.create(GunInstance.roll(gun_types[k], _rng.randi()), Vector3(x, 0, 18)))
	var cores := gun_types.filter(func(t: GunType): return t.core_id != "")
	for k in 4:
		add_child(GunPickup.create(GunInstance.roll(cores[k % cores.size()], _rng.randi()), Vector3(-9 + k * 6, 0, 25)))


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
	var pos := Vector3(_rng.randf_range(-24, 24), _rng.randf_range(2.0, 5.0), _rng.randf_range(-26, 6))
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
	# 少し待って同じ種類を補充する
	var kind := e.kind
	get_tree().create_timer(3.0).timeout.connect(func(): _spawn_enemy(kind))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("bullet_storm"):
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
		get_tree().change_scene_to_file.call_deferred("res://scenes/gun_viewer.tscn")
	elif event.is_action_pressed("spawn_gun"):
		var t := _drop_type()
		var p := _player.global_position - _player.global_basis.z * 2.0
		p.y = _player.global_position.y
		add_child(GunPickup.create(GunInstance.roll(t, _rng.randi()), p))


func _physics_process(_dt: float) -> void:
	# E で正面の銃を拾う
	if Input.is_action_just_pressed("interact"):
		var p := looked_pickup()
		if p:
			var dropped := _player.holder.give(p.gun)
			var pos := p.global_position
			p.queue_free()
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
	var pool: Array = g.parts.values()
	var bonus := pool.is_empty()
	if bonus:
		for slot in GunParts.SLOT_ORDER:
			for part in GunParts.parts_for(g.type.core_id, slot):
				pool.append(part.id)
	var id: String = pool[_rng.randi() % pool.size()]
	inventory[id] = int(inventory.get(id, 0)) + 1
	var part := GunParts.get_part(id)
	_hud.call("toast", "分解: %s を手に入れた(%s)" % [part.name, GunParts.slot_name(part.slot)])
	p.queue_free()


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
