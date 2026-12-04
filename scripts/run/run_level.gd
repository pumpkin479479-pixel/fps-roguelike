extends Node3D
## ランの本体(scenes/run.tscn)。拠点の出撃ゲートから来る。
##
## 部屋を奥(-z)へ一列につないで最初に全部組み立てる。部屋に入ると敵が出て、全滅させると
##   - 体力が少し戻る
##   - 報酬のパーツが3つ並ぶ(1つ拾うと残りは消える)
##   - 次の部屋への扉が開く(最後の部屋なら出口が出る)
## 敵はときどきパーツを落とす(重装は必ず)。拾ったパーツは Tab の付け替え画面で付ける(戦闘中は不可)。
## 倒れるか出口に入ると、結果を出して拠点に戻る。
##
## 状態(どの部屋か、在庫、撃破数など)は RunState に置き、このスクリプトは見た目と入力だけを受け持つ。

const START_DEPTH := 12.0
const START_WIDTH := 16.0
const WALL_H := 8.0
const DOOR_W := 4.0
const DOOR_H := 4.5
const HUB_SCENE := "res://scenes/armory.tscn"
const END_DELAY := 3.5

## HUD / 付け替え画面が読む値(試射場と同じ名前)
var inventory: Array = []
var unlimited := false
var enemies_on := true
var storm := false

var state: RunState
var _bm: BulletManager
var _player: Player
var _hud: Node
var _panel: PartsPanel
## 各部屋の入口の z(部屋 k は z_entry[k] から z_entry[k] - d まで)
var _entry_z: Array[float] = []
var _plans: Array = []
## 部屋 k の入口の扉(閉じている間だけある)
var _doors := {}
## 次に入る部屋
var _next_room := 0
var _fighting := false
var _room_enemies: Array = []
var _portal: Node3D
var _ending := false
var _end_t := 0.0

var _ui: CanvasLayer
var _info: Label
var _look: Label
var _banner: Label


func _ready() -> void:
	state = RunState.current
	if state == null:
		# シーンを直接開いたとき(開発用): 素のスパロウとハウンドで始める
		var seed_val := randi()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--run-seed="):
				seed_val = int(a.trim_prefix("--run-seed="))
		state = RunState.start(seed_val, [
			{"type": "sparrow", "seed": seed_val, "parts": {}},
			{"type": "hound", "seed": seed_val + 1, "parts": {}},
		])
	inventory = state.inventory

	RoomBuilder._environment(self)
	_build_rooms()

	_bm = BulletManager.new()
	_bm.bounds_min = Vector3(-40, -10, _entry_z[-1] - 50.0)
	_bm.bounds_max = Vector3(40, 60, START_DEPTH + 10.0)
	add_child(_bm)

	_player = preload("res://scenes/player.tscn").instantiate()
	_player.position = Vector3(0, 0.1, START_DEPTH - 3.0)
	_player.respawn_on_death = false
	add_child(_player)
	_player.add_to_group("player")
	_player.died.connect(func(): _end_run("dead"))
	for d in state.loadout:
		var g := GunLibrary.from_data(d)
		if g:
			_player.holder.give(g)
	_player.holder.switch_to(0)

	var hud := preload("res://scripts/ui/hud.gd").new()
	hud.setup(_player, _bm, self)
	add_child(hud)
	_hud = hud
	hud.call("set_help", HELP)
	_panel = PartsPanel.new()
	_panel.setup(_player, self)
	add_child(_panel)
	_build_ui()
	# 開発用: `-- --warp-room=2` で部屋 3 に入ったところから始める(前の部屋は飛ばす)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--warp-room="):
			_next_room = clampi(int(a.trim_prefix("--warp-room=")), 0, state.room_count() - 1)
			_open_door(_next_room)
			_player.position = Vector3(0, 0.1, _entry_z[_next_room] - 3.0)
	_hud.call("toast", "ラン開始: 部屋は %d つ。奥へ進む" % state.room_count())


const HELP := """[ラン]  F1 で表示切替
部屋に入ると敵が出る。全滅させると報酬のパーツが3つ並ぶ(1つだけ拾える)
E パーツを拾う / Tab パーツの付け替え(戦闘中は不可)
敵はときどきパーツを落とす(重装は必ず)。倒れたら拠点へ戻る
WASD 移動 / Shift ダッシュ / Space ジャンプ / Ctrl スライディング / Q 回避
左クリック 射撃 / 右クリック 構える / R リロード / 1・2 持ち替え / V 近接"""


## 付け替え画面を開けないとき、その理由(PartsPanel が見る)
func panel_lock_reason() -> String:
	if _fighting:
		return "戦闘中は付け替えできない(敵を全滅させると開ける)"
	if _ending:
		return "ランは終わった"
	return ""


## HUD が呼ぶ。ランには落ちている銃は無い
func looked_pickup() -> GunPickup:
	return null


# ======================= 部屋を組み立てる =======================

func _build_rooms() -> void:
	var floor_mat := RoomBuilder._mat(Color(0.30, 0.32, 0.36), true)
	var wall_mat := RoomBuilder._mat(Color(0.43, 0.45, 0.50), true)
	var box_mat := RoomBuilder._mat(Color(0.62, 0.48, 0.30), false)
	var plat_mat := RoomBuilder._mat(Color(0.30, 0.45, 0.60), false)
	var start_mat := RoomBuilder._mat(Color(0.28, 0.36, 0.32), true)

	# 最初の小部屋(z = 0 〜 START_DEPTH)
	_floor_and_sides(0.0, START_DEPTH, START_WIDTH, start_mat, wall_mat)
	RoomBuilder._box(self, Vector3(0, WALL_H * 0.5, START_DEPTH + 0.5), Vector3(START_WIDTH + 2, WALL_H, 1), wall_mat)
	_sign("ラン seed %d\n奥の部屋へ進む" % state.seed_value, Vector3(0, 3.2, START_DEPTH - 8.0), 72)

	var z := 0.0
	var prev_w := START_WIDTH
	for k in state.room_count():
		var plan := state.plan_room(k)
		_plans.append(plan)
		_entry_z.append(z)
		var w: float = plan.w
		var d: float = plan.d
		_floor_and_sides(z - d, z, w, floor_mat, wall_mat)
		# 入口の壁(前の部屋と共有)。真ん中に扉の穴
		_wall_with_door(z, maxf(w, prev_w) + 2.0, wall_mat)
		_sign("部屋 %d / %d%s" % [k + 1, state.room_count(), "(最後)" if k == state.room_count() - 1 else ""],
			Vector3(0, DOOR_H + 1.2, z + 0.6), 80)
		if k > 0:
			_close_door(k)
		for b in plan.boxes:
			var c: Vector3 = b[0]
			var s: Vector3 = b[1]
			RoomBuilder._box(self, Vector3(c.x, c.y, z + c.z), s, plat_mat if s.y < 1.0 else box_mat)
		z -= d
		prev_w = w
	_entry_z.append(z)
	# 一番奥の壁
	RoomBuilder._box(self, Vector3(0, WALL_H * 0.5, z - 0.5), Vector3(prev_w + 2, WALL_H, 1), wall_mat)


## z0(奥)〜 z1(手前)の床と左右の壁
func _floor_and_sides(z0: float, z1: float, w: float, floor_mat: Material, wall_mat: Material) -> void:
	var d := z1 - z0
	var cz := (z0 + z1) * 0.5
	RoomBuilder._box(self, Vector3(0, -0.5, cz), Vector3(w, 1, d), floor_mat)
	for sx in [-1.0, 1.0]:
		RoomBuilder._box(self, Vector3(sx * (w * 0.5 + 0.5), WALL_H * 0.5, cz), Vector3(1, WALL_H, d), wall_mat)


func _wall_with_door(z: float, w: float, mat: Material) -> void:
	var side := (w - DOOR_W) * 0.5
	for sx in [-1.0, 1.0]:
		RoomBuilder._box(self, Vector3(sx * (DOOR_W * 0.5 + side * 0.5), WALL_H * 0.5, z), Vector3(side, WALL_H, 1), mat)
	RoomBuilder._box(self, Vector3(0, DOOR_H + (WALL_H - DOOR_H) * 0.5, z), Vector3(DOOR_W, WALL_H - DOOR_H, 1), mat)


func _close_door(k: int) -> void:
	if _doors.has(k):
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.2, 0.15)
	m.emission_enabled = true
	m.emission = Color(0.6, 0.1, 0.05)
	_doors[k] = RoomBuilder._box(self, Vector3(0, DOOR_H * 0.5, _entry_z[k]), Vector3(DOOR_W, DOOR_H, 0.6), m)


func _open_door(k: int) -> void:
	if _doors.has(k):
		_doors[k].queue_free()
		_doors.erase(k)


func _sign(text: String, pos: Vector3, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 12
	l.pixel_size = 0.01
	l.position = pos
	add_child(l)
	return l


# ======================= 進行 =======================

func _physics_process(dt: float) -> void:
	if _ending:
		_end_t -= dt
		if _end_t <= 0.0:
			_ending = false
			get_tree().change_scene_to_file.call_deferred(HUB_SCENE)
		return
	state.elapsed += dt
	var pz := _player.global_position.z
	# 次の部屋に入った(入口から 2.5m 奥へ進んだ)ら戦闘開始
	if not _fighting and _next_room < state.room_count() and pz < _entry_z[_next_room] - 2.5:
		_enter_room(_next_room)
	if _fighting:
		_room_enemies = _room_enemies.filter(func(e): return is_instance_valid(e) and not e.dead)
		if _room_enemies.is_empty():
			_clear_room()
	if _portal and _player.global_position.distance_to(_portal.global_position) < 1.8:
		_end_run("clear")
	if Input.is_action_just_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var p := looked_part()
		if p:
			pick(p)


func _enter_room(k: int) -> void:
	_next_room = k + 1
	_fighting = true
	state.enter_room(k)
	if _panel.visible:
		_panel.toggle()
	var plan: Dictionary = _plans[k]
	var z: float = _entry_z[k]
	_player.set("_spawn_pos", Vector3(0, 0.1, z - 2.0))  # 落ちたときの戻り先
	for e in plan.enemies:
		var pos: Vector3 = e[1]
		var en := Enemy.new().setup(e[0], Vector3(pos.x, pos.y, z + pos.z), plan.fury)
		en.killed.connect(_on_enemy_killed)
		add_child(en)
		_room_enemies.append(en)
	_hud.call("toast", "部屋 %d / %d  敵 %d 体" % [k + 1, state.room_count(), _room_enemies.size()])


func _on_enemy_killed(e: Enemy) -> void:
	var n := state.enemy_killed()
	_player.holder.on_kill()
	var drop := state.roll_drop(state.room, n, e.kind)
	if not drop.is_empty():
		call_deferred("add_child", PartPickup.create(drop, _ground_below(e.global_position)))


func _clear_room() -> void:
	_fighting = false
	state.room_cleared()
	_bm.clear()
	_player.hp = minf(_player.max_hp, _player.hp + RunState.CLEAR_HEAL)
	var k := state.room
	var exit_z: float = _entry_z[k + 1]
	if state.is_last_room():
		_portal = _make_portal(Vector3(0, 0, exit_z + 6.0))
		_hud.call("toast", "最後の部屋をクリア! 光る出口に入ると拠点へ戻る")
	else:
		_open_door(k + 1)
		_hud.call("toast", "部屋クリア! 体力 +%d。報酬を1つ選ぶ(Tab で付け替え)" % int(RunState.CLEAR_HEAL))
	# 報酬: 出口の手前に3つ並べる
	var choices := state.roll_rewards(k)
	var group := "reward%d" % k
	for i in choices.size():
		var x := (i - (choices.size() - 1) * 0.5) * 3.5
		add_child(PartPickup.create(choices[i], Vector3(x, 0, exit_z + 7.0), group))
	if not choices.is_empty():
		_sign("報酬: 1つだけ選ぶ", Vector3(0, 3.0, exit_z + 7.0), 40)


func _make_portal(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.2
	mesh.bottom_radius = 1.2
	mesh.height = 3.0
	mi.mesh = mesh
	mi.position.y = 1.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 0.9, 1.0, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.3, 0.8, 1.0)
	m.emission_energy_multiplier = 2.0
	mi.material_override = m
	n.add_child(mi)
	var l := Label3D.new()
	l.text = "出口(拠点へ)"
	l.font_size = 72
	l.outline_size = 12
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.position.y = 3.6
	n.add_child(l)
	add_child(n)
	return n


## 敵の真下の床(箱の上ならその上)
func _ground_below(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 20.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(p.x, 0, p.z)


# ======================= パーツを拾う =======================

## 視線の先 4m 以内のパーツ。無ければ足元 1.6m 以内
func looked_part() -> PartPickup:
	var cam := _player.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 4.0, 8 | 1)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.collider is PartPickup:
		return hit.collider
	var best: PartPickup = null
	var best_d := 1.6
	for n in get_tree().get_nodes_in_group("part_pickups"):
		if n.is_queued_for_deletion():
			continue
		var d := (n as Node3D).global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func pick(p: PartPickup) -> void:
	state.take_part(p.item())
	_hud.call("toast", "拾った: %s(%s・%s)  Tab で付ける" % [p.part().name, GunParts.slot_name(p.part().slot), PartRoll.headline(p.roll())])
	if p.group != "":
		for n in get_tree().get_nodes_in_group("part_pickups"):
			if n != p and (n as PartPickup).group == p.group:
				n.queue_free()
	p.queue_free()


# ======================= 終わり =======================

func _end_run(how: String) -> void:
	if _ending or state.phase == RunState.Phase.DONE:
		return
	_ending = true
	_end_t = END_DELAY
	_fighting = false
	var guns: Array = []
	for g in _player.holder.slots:
		guns.append(GunLibrary.to_data(g))
	state.finish(how, guns)
	if _panel.visible:
		_panel.toggle()
	_player.invuln = 999.0
	_player.set_physics_process(false)
	_player.holder.set_process(false)
	for n in get_tree().get_nodes_in_group("enemies"):
		n.set_process(false)
	_bm.clear()
	_banner.text = ("クリア!" if how == "clear" else "倒れた…") + "\n" + RunHud.summary(RunState.last_result, false) + "\n\n拠点に戻る"
	_banner.modulate = Color(0.6, 1.0, 0.7) if how == "clear" else Color(1.0, 0.55, 0.5)
	_banner.visible = true


# ======================= 画面 =======================

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 4
	add_child(_ui)
	_info = _ui_label(24)
	_look = _ui_label(20)
	_banner = _ui_label(40)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false


func _ui_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(l)
	return l


func _process(_dt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var total := state.inventory.size()
	var room_txt := "入口"
	if state.phase == RunState.Phase.DONE:
		room_txt = "ラン終了"
	elif _next_room > 0:
		room_txt = "部屋 %d / %d%s" % [state.room + 1, state.room_count(), "" if _fighting else " クリア"]
	var foe := "   敵 残り %d" % _room_enemies.size() if _fighting else ""
	_info.text = "%s%s   在庫パーツ %d   撃破 %d   %s" % [room_txt, foe, total, state.kills, RunHud.time_text(state.elapsed)]
	_info.reset_size()
	_info.position = Vector2((vp.x - _info.size.x) * 0.5, 14)
	var p := looked_part() if not _ending else null
	_look.visible = p != null
	if p:
		_look.text = "[E] 拾う%s\n%s" % ["(報酬: 1つだけ)" if p.group != "" else "", p.describe()]
		_look.modulate = GunInstance.RARITY_COLORS[p.roll().rarity].lightened(0.2)
		_look.reset_size()
		_look.position = vp * 0.5 + Vector2(40, 30)
	_banner.reset_size()
	_banner.position = (vp - _banner.size) * 0.5


func notify(text: String) -> void:
	_hud.call("toast", text)
