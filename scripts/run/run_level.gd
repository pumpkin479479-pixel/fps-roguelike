extends Node3D
## ランの本体(scenes/run.tscn)。拠点の出撃ゲートから来る。
##
## ステージは区画を一本道につないだもの(StagePlan)。扉は無く、閉じ込めもしない。
## 区画に入るとその区画の敵が出る。奥へ進むほど敵が多く、硬くなる。
##   - 敵はときどきパーツを落とす(重装は高い確率で)
##   - 宝箱(E で開ける): レア以上のパーツが1つ
##   - 置いてある銃: E で拾う(持ち替え) / X で分解してパーツを1つ
##   - 中ボス・ボス: 倒すと報酬のパーツが3つ並ぶ(1つだけ拾える。中ボスはレア以上、ボスはエピック以上)
##   - ボスを倒すと出口が出る。出口に入るとクリア
## 拾ったパーツは Tab の付け替え画面で付ける(敵が残っている間は不可)。倒れると拠点に戻る。
##
## 状態(進んだ区画、在庫、宝箱、撃破数など)は RunState に置き、このスクリプトは見た目と入力だけを受け持つ。
## マルチの同期は子の RunSync(scripts/net/run_sync.gd)。つないでいるときだけ、ホストに頼む・ホストから受ける形に変わる。

const WALL_H := 8.0
const HUB_SCENE := "res://scenes/armory.tscn"
const END_DELAY := 3.5
const FLOOR_COLORS := {
	"start": Color(0.28, 0.36, 0.32), "corridor": Color(0.30, 0.30, 0.34), "room": Color(0.33, 0.32, 0.30),
	"hall": Color(0.30, 0.33, 0.37), "mid": Color(0.38, 0.28, 0.26), "boss": Color(0.40, 0.22, 0.22),
}

## HUD / 付け替え画面が読む値(試射場と同じ名前)
var inventory: Array = []
var unlimited := false
var enemies_on := true
var storm := false

var state: RunState
var _plan: Array = []
var _bm: BulletManager
var _player: Player
var _hud: Node
var _panel: PartsPanel
var _rng := RandomNumberGenerator.new()
## 区画ごとの生きている敵 {区画: [Enemy]}
var _alive := {}
## 中ボス・ボス {区画: Enemy}
var _bosses := {}
## 宝箱 {区画: StaticBody3D}
var _chests := {}
var _portal: Node3D
var _ending := false
var sync: RunSync
var _end_t := 0.0

var _ui: CanvasLayer
var _info: Label
var _boss_bar: Label
var _look: Label
var _banner: Label


func _ready() -> void:
	_rng.randomize()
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
	_plan = state.plan()

	RoomBuilder._environment(self)
	_build_stage()

	_bm = BulletManager.new()
	var lo := Vector3(1e9, -10, 1e9)
	var hi := Vector3(-1e9, 60, -1e9)
	for seg in _plan:
		var r: Array = seg.rect
		lo = Vector3(minf(lo.x, r[0]), -10, minf(lo.z, r[1]))
		hi = Vector3(maxf(hi.x, r[2]), 60, maxf(hi.z, r[3]))
	_bm.bounds_min = lo - Vector3(10, 0, 10)
	_bm.bounds_max = hi + Vector3(10, 0, 10)
	add_child(_bm)

	_player = preload("res://scenes/player.tscn").instantiate()
	_player.position = StagePlan.center(_plan[0]) + Vector3(0, 0.1, 3)
	_player.respawn_on_death = false
	add_child(_player)
	_player.add_to_group("player")
	_player.died.connect(_on_player_died)
	_face_exit(0)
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
	sync = RunSync.new().setup(self)
	add_child(sync)
	# 開発用: `-- --warp-seg=6` で区画 6 の入口から始める(手前の区画は飛ばす)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--warp-seg="):
			var k := clampi(int(a.trim_prefix("--warp-seg=")), 1, _plan.size() - 1)
			var op: Array = _plan[k].openings[0]
			var p := StagePlan.opening_pos(_plan[k], op)
			_player.position = p + (StagePlan.center(_plan[k]) - p).normalized() * 3.0 + Vector3(0, 0.1, 0)
			_player.look_at(StagePlan.center(_plan[k]) + Vector3(0, _player.position.y, 0), Vector3.UP)
	_hud.call("toast", "ラン開始: 奥のボスを倒して出口へ")


const HELP := """[ラン]  F1 で表示切替
奥へ進むと敵が出る。中ボス・ボスを倒すと報酬のパーツが3つ並ぶ(1つだけ拾える)
E パーツ・銃を拾う / 宝箱を開ける   X 置いてある銃を分解してパーツを1つ
Tab パーツの付け替え(敵が残っている間は不可)
WASD 移動 / Shift ダッシュ / Space ジャンプ / Ctrl スライディング / Q 回避
左クリック 射撃 / 右クリック 構える / R リロード / 1・2 持ち替え / V 近接"""


## 付け替え画面を開けないとき、その理由(PartsPanel が見る)
func panel_lock_reason() -> String:
	if _ending:
		return "ランは終わった"
	if _fighting():
		return "敵が残っている間は付け替えできない"
	return ""


func notify(text: String) -> void:
	_hud.call("toast", text)


func _fighting() -> bool:
	if sync and sync.puppet_count() > 0:
		return true
	for k in _alive:
		if not (_alive[k] as Array).is_empty():
			return true
	return false


# ======================= ステージを組み立てる =======================

func _build_stage() -> void:
	var wall_mat := RoomBuilder._mat(Color(0.43, 0.45, 0.50), true)
	var box_mat := RoomBuilder._mat(Color(0.62, 0.48, 0.30), false)
	var plat_mat := RoomBuilder._mat(Color(0.30, 0.45, 0.60), false)
	var deck_mat := RoomBuilder._mat(Color(0.36, 0.40, 0.47), true)
	var ramp_mat := RoomBuilder._mat(Color(0.70, 0.62, 0.32), false)
	var pit_mat := RoomBuilder._mat(Color(0.20, 0.22, 0.26), true)
	var floor_mats := {}
	for t in FLOOR_COLORS:
		floor_mats[t] = RoomBuilder._mat(FLOOR_COLORS[t], true)
	var types := GunLibrary.all()
	types.sort_custom(func(a, b): return a.id < b.id)
	var cores := types.filter(func(t): return t.core_id != "")

	for i in _plan.size():
		var seg: Dictionary = _plan[i]
		var r: Array = seg.rect
		var w: float = r[2] - r[0]
		var d: float = r[3] - r[1]
		var c := StagePlan.center(seg)
		_floor(seg, floor_mats[seg.type], pit_mat)
		for dk in seg.decks:
			RoomBuilder._box(self, dk[0], dk[1], deck_mat)
		for rp in seg.ramps:
			_ramp(rp[0], rp[1], float(rp[2]), ramp_mat)
		for side in ["n", "s", "e", "w"]:
			_wall(seg, side, wall_mat)
		for b in seg.boxes:
			var size: Vector3 = b[1]
			RoomBuilder._box(self, b[0], size, plat_mat if size.y < 1.5 or size.x >= 6.0 else box_mat)
		if seg.boss != "":
			var op: Array = seg.openings[0]
			var p := StagePlan.opening_pos(seg, op)
			var lbl := _sign("中ボス" if seg.boss == "mid" else "ボス", p + Vector3(0, 6.2, 0) + (c - p).normalized() * 0.8, 120)
			lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			lbl.modulate = Color(1.0, 0.5, 0.4)
		if seg.chest != null:
			_chests[i] = _make_chest(seg.chest, c)
		for j in seg.guns.size():
			var gd: Array = seg.guns[j]
			var grng := RandomNumberGenerator.new()
			grng.seed = int(gd[2])
			var t: GunType = cores[grng.randi() % cores.size()] if grng.randf() < 0.7 else types[grng.randi() % types.size()]
			var gun := GunInstance.roll(t, grng.randi())
			var gp := GunPickup.create(gun, gd[0])
			gp.set_meta("net_id", "s%d_%d" % [i, j])  # マルチで同じ銃を指す番号(seed から全員同じ)
			add_child(gp)
	# 最初の区画の札
	_sign("ラン seed %d\n奥のボスを倒して出口へ" % state.seed_value, StagePlan.center(_plan[0]) + Vector3(0, 3.2, -4), 64).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y


## 床。くぼみがあれば、くぼみの周りを厚い床(側面がくぼみの壁になる)で囲み、底を張る
func _floor(seg: Dictionary, mat: Material, pit_mat: Material) -> void:
	var r: Array = seg.rect
	if seg.pit == null:
		var c := StagePlan.center(seg)
		RoomBuilder._box(self, Vector3(c.x, -0.5, c.z), Vector3(r[2] - r[0], 1, r[3] - r[1]), mat)
		return
	var p: Array = seg.pit
	var t := StagePlan.PIT_D + 1.0
	for q in [[r[0], r[1], r[2], p[1]], [r[0], p[3], r[2], r[3]], [r[0], p[1], p[0], p[3]], [p[2], p[1], r[2], p[3]]]:
		if q[2] - q[0] > 0.01 and q[3] - q[1] > 0.01:
			RoomBuilder._box(self, Vector3((q[0] + q[2]) * 0.5, -t * 0.5, (q[1] + q[3]) * 0.5), Vector3(q[2] - q[0], t, q[3] - q[1]), mat)
	RoomBuilder._box(self, Vector3((p[0] + p[2]) * 0.5, -StagePlan.PIT_D - 0.5, (p[1] + p[3]) * 0.5), Vector3(p[2] - p[0], 1, p[3] - p[1]), pit_mat)


## 坂: 上面が a から b へ伸びる板(厚さ 0.4)
func _ramp(a: Vector3, b: Vector3, w: float, mat: Material) -> void:
	var dir := b - a
	var body := RoomBuilder._box(self, Vector3.ZERO, Vector3(w, 0.4, dir.length() + 0.3), mat)
	body.basis = Basis.looking_at(dir.normalized(), Vector3.UP)
	body.position = (a + b) * 0.5 - body.basis.y * 0.2


## 区画の辺 side の壁(開口の所は空ける)。壁は区画の外側に厚さ 1 で立てる
func _wall(seg: Dictionary, side: String, mat: Material) -> void:
	var r: Array = seg.rect
	var holes: Array = []
	for op in seg.openings:
		if op[0] == side:
			holes.append(float(op[1]))
	holes.sort()
	var horizontal := side == "n" or side == "s"
	var a: float = (r[0] - 1.0) if horizontal else r[1]
	var b: float = (r[2] + 1.0) if horizontal else r[3]
	var fixed: float
	match side:
		"n": fixed = r[1] - 0.5
		"s": fixed = r[3] + 0.5
		"e": fixed = r[2] + 0.5
		_: fixed = r[0] - 0.5
	var cur := a
	for h in holes + [INF]:
		var end: float = b if h == INF else h - StagePlan.OPEN_W * 0.5
		if end - cur > 0.05:
			var mid := (cur + end) * 0.5
			var len := end - cur
			if horizontal:
				RoomBuilder._box(self, Vector3(mid, WALL_H * 0.5, fixed), Vector3(len, WALL_H, 1), mat)
			else:
				RoomBuilder._box(self, Vector3(fixed, WALL_H * 0.5, mid), Vector3(1, WALL_H, len), mat)
		if h != INF:
			cur = h + StagePlan.OPEN_W * 0.5


func _make_chest(pos: Vector3, face_to: Vector3) -> StaticBody3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.55, 0.2)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.35, 0.05)
	var body := RoomBuilder._box(self, pos + Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 0.9), m)
	body.look_at(Vector3(face_to.x, body.position.y, face_to.z), Vector3.UP)
	body.set_meta("chest", true)
	var l := Label3D.new()
	l.text = "宝箱 [E]"
	l.font_size = 56
	l.outline_size = 10
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 1.2
	l.modulate = Color(1.0, 0.85, 0.4)
	body.add_child(l)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.4)
	light.omni_range = 3.0
	light.position.y = 1.0
	body.add_child(light)
	return body


func _sign(text: String, pos: Vector3, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 12
	l.pixel_size = 0.01
	l.position = pos
	add_child(l)
	return l


## 区画 k の出口(次の区画への開口)の方を向く
func _face_exit(k: int) -> void:
	var seg: Dictionary = _plan[k]
	if seg.openings.is_empty():
		return
	var p := StagePlan.opening_pos(seg, seg.openings[-1])
	_player.look_at(Vector3(p.x, _player.position.y, p.z), Vector3.UP)


# ======================= 進行 =======================

func _physics_process(dt: float) -> void:
	if _ending:
		_end_t -= dt
		if _end_t <= 0.0:
			_ending = false
			get_tree().change_scene_to_file.call_deferred(HUB_SCENE)
		return
	state.elapsed += dt
	# 区画に入ったか・倒しきったかはホストが決める(マルチでは誰か1人でも入れば敵が出る)
	if Net.is_host():
		for pos in _player_positions():
			var k := _segment_at(pos)
			if k >= 0 and not state.entered.has(k):
				_enter_segment(k)
		# 全滅した区画
		for i in _alive.keys():
			var list: Array = _alive[i]
			var n := list.size()
			list = list.filter(func(e): return is_instance_valid(e) and not e.dead)
			_alive[i] = list
			if n > 0 and list.is_empty():
				_segment_cleared(i)
				sync.segment_cleared(i)
	if _portal and _player.global_position.distance_to(_portal.global_position) < 1.8 and not _player.downed:
		if Net.is_host():
			_end_run("clear")
		else:
			sync.request_portal()
	if _player.downed:
		return
	if Input.is_action_just_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_interact()
	if Input.is_action_just_pressed("dismantle") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var gp := looked_pickup()
		if gp:
			if Net.online() and gp.has_meta("net_id"):
				sync.request_gun(gp, "dismantle")
			else:
				dismantle(gp)


## 生きているプレイヤーの位置(自分と、マルチなら仲間)
func _player_positions() -> Array:
	var out := []
	if not _player.downed:
		out.append(_player.global_position)
	if sync:
		for id in sync.avatars:
			var av: RemotePlayer = sync.avatars[id]
			if not av.downed:
				out.append(av.global_position)
	return out


func _on_player_died() -> void:
	if Net.online() and not _ending:
		sync.local_down()
	else:
		_end_run("dead")


## 位置がどの区画の中か(区画の端 0.8m は数えない。開口を少し越えたら入ったことにする)
func _segment_at(p: Vector3) -> int:
	for i in _plan.size():
		var r: Array = _plan[i].rect
		if p.x > r[0] + 0.8 and p.x < r[2] - 0.8 and p.z > r[1] + 0.8 and p.z < r[3] - 0.8:
			return i
	return -1


func _enter_segment(k: int) -> void:
	state.enter_segment(k)
	var seg: Dictionary = _plan[k]
	if seg.enemies.is_empty():
		return
	if _panel.visible:
		_panel.toggle()
	var list: Array = []
	for idx in seg.enemies.size():
		var e: Array = seg.enemies[idx]
		var is_boss: bool = seg.boss != "" and idx == seg.enemies.size() - 1
		var fury: float = seg.fury * (StagePlan.BOSS_FURY[seg.boss] if is_boss else 1.0)
		var en := Enemy.new().setup(e[0], e[1], fury)
		en.net_id = k * 100 + idx
		if is_boss:
			en.max_hp *= StagePlan.BOSS_HP[seg.boss]
			en.hp = en.max_hp
			en.hit_radius *= StagePlan.BOSS_SIZE[seg.boss]
			en.set_meta("boss", seg.boss)
			en.is_boss = true
			_bosses[k] = en
		en.killed.connect(_on_enemy_killed.bind(k))
		add_child(en)
		list.append(en)
	_alive[k] = list
	if seg.boss != "":
		_hud.call("toast", "%s が現れた!" % ("中ボス" if seg.boss == "mid" else "ボス"))


func _on_enemy_killed(e: Enemy, seg: int) -> void:
	var n := state.enemy_killed()
	if sync.enemy_killed(e) == Net.my_id():
		_player.holder.on_kill()
	if e.has_meta("boss"):
		_boss_down(seg, String(e.get_meta("boss")), e.global_position)
		sync.boss_down(seg, String(e.get_meta("boss")))
		return
	var drop := state.roll_drop(seg, n, e.kind)
	if not drop.is_empty():
		_spawn_part(drop, _ground_below(e.global_position))


## みんなで取り合うパーツを床に置く(マルチならホストが番号を付けて配る)
func _spawn_part(item: Dictionary, pos: Vector3) -> void:
	if Net.online():
		sync.spawn_part(item, pos)
	else:
		call_deferred("add_child", PartPickup.create(item, pos))


func _segment_cleared(k: int) -> void:
	if _plan[k].boss != "":
		return
	_player.hp = minf(_player.max_hp, _player.hp + RunState.CLEAR_HEAL)
	if not _fighting():
		_hud.call("toast", "敵を倒しきった  体力 +%d  (Tab で付け替えできる)" % int(RunState.CLEAR_HEAL))


func _boss_down(k: int, which: String, _at: Vector3) -> void:
	state.boss_killed(which)
	_player.hp = minf(_player.max_hp, _player.hp + RunState.BOSS_HEAL)
	# 報酬は各自で選ぶ(自分の画面だけに、自分のコア用の3つが並ぶ)
	var choices := state.roll_rewards(k, RunState.REWARD_MIN_RARITY[which], Net.my_id())
	var group := "reward%d" % k
	var c := StagePlan.center(_plan[k])
	# 報酬は区画の中央付近に横に並べる
	for i in choices.size():
		var x := (i - (choices.size() - 1) * 0.5) * 3.5
		call_deferred("add_child", PartPickup.create(choices[i], Vector3(c.x + x, 0, c.z + 2.0), group))
	var s := _sign("報酬: 1つだけ選ぶ", Vector3(c.x, 3.0, c.z + 2.0), 40)
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	if which == "boss":
		_portal = _make_portal(Vector3(c.x, 0, c.z - 5.0))
		_hud.call("toast", "ボスを倒した! 報酬を選んで、光る出口へ")
	else:
		_hud.call("toast", "中ボスを倒した! 報酬を1つ選ぶ  体力 +%d" % int(RunState.BOSS_HEAL))
	_bosses.erase(k)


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


# ======================= 拾う・開ける =======================

func _interact() -> void:
	# マルチでは、みんなで取り合う物はホストに頼む(先に頼んだ人が取る)。報酬の3択は各自の物なのでそのまま
	var net := Net.online()
	var p := looked_part()
	if p:
		if net and p.has_meta("net_id"):
			sync.request_item(p)
		else:
			pick(p)
		return
	var gp := looked_pickup()
	if gp:
		if net and gp.has_meta("net_id"):
			sync.request_gun(gp, "take")
		else:
			take_gun(gp)
		return
	var ch := _looked_chest()
	if ch >= 0:
		if net:
			sync.request_chest(ch)
		else:
			open_chest(ch)


func _ray(dist: float, mask: int) -> Dictionary:
	var cam := _player.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * dist, mask)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)


func _nearest(group: String, max_d: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_d
	for n in get_tree().get_nodes_in_group(group):
		if n.is_queued_for_deletion():
			continue
		var d := (n as Node3D).global_position.distance_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## 視線の先 4m 以内のパーツ。無ければ足元 1.6m 以内
func looked_part() -> PartPickup:
	var hit := _ray(4.0, 8 | 1)
	if not hit.is_empty() and hit.collider is PartPickup:
		return hit.collider
	return _nearest("part_pickups", 1.6) as PartPickup


## 視線の先 4m 以内の銃(HUD も性能の表示に使う)
func looked_pickup() -> GunPickup:
	if _player == null:
		return null
	var hit := _ray(4.0, 8 | 1)
	if not hit.is_empty() and hit.collider is GunPickup:
		return hit.collider
	return _nearest("pickups", 1.6) as GunPickup


func _looked_chest() -> int:
	var hit := _ray(3.5, 1)
	for k in _chests:
		var ch: Node3D = _chests[k]
		if not is_instance_valid(ch) or state.chests_opened.has(k):
			continue
		if (not hit.is_empty() and hit.collider == ch) or ch.global_position.distance_to(_player.global_position) < 2.0:
			return k
	return -1


func pick(p: PartPickup) -> void:
	state.take_part(p.item())
	_hud.call("toast", "拾った: %s(%s・%s)  Tab で付ける" % [p.part().name, GunParts.slot_name(p.part().slot), PartRoll.headline(p.roll())])
	if p.group != "":
		for n in get_tree().get_nodes_in_group("part_pickups"):
			if n != p and (n as PartPickup).group == p.group:
				n.queue_free()
	p.queue_free()


func take_gun(gp: GunPickup) -> void:
	var dropped := _player.holder.give(gp.gun)
	var pos := gp.global_position
	gp.queue_free()
	if dropped:
		if Net.online():
			sync.spawn_gun(dropped, pos)
		else:
			add_child(GunPickup.create(dropped, pos))
	_hud.call("toast", "持ち替えた: %s" % gp.gun.display_name())


## 銃を分解: 付いていたパーツ(抽選込み)から1つ。付いていなければそのコアのパーツを新しく1つ
func dismantle(gp: GunPickup) -> void:
	var g := gp.gun
	if g.type.core_id == "":
		_hud.call("toast", "%s はコアではないので分解できない" % g.display_name())
		return
	var pool: Array = []
	for slot in g.parts:
		pool.append(g.part_item(slot))
	if pool.is_empty():
		for slot in GunParts.SLOT_ORDER:
			for part in GunParts.parts_for(g.type.core_id, slot):
				pool.append({"id": part.id, "seed": 0})
	var rng := state.rng_for(g.seed_value, "dismantle")
	var item: Dictionary = pool[rng.randi() % pool.size()].duplicate()
	if int(item.seed) == 0:
		item.seed = rng.randi() | 1
	state.take_part(item)
	var part := GunParts.get_part(item.id)
	_hud.call("toast", "分解: %s(%s・%s)" % [part.name, GunParts.slot_name(part.slot), PartRoll.headline(PartRoll.make(item.id, int(item.seed)))])
	gp.queue_free()


func open_chest(k: int) -> void:
	var item := state.open_chest(k)
	if item.is_empty():
		return
	var ch: Node3D = _chests[k]
	var out := ch.global_position + (_player.global_position - ch.global_position).normalized() * 1.3
	add_child(PartPickup.create(item, Vector3(out.x, 0, out.z)))
	_show_chest_opened(k)
	_hud.call("toast", "宝箱: %s が出た" % GunParts.get_part(item.id).name)


## 宝箱を開いた見た目にする
func _show_chest_opened(k: int) -> void:
	var ch: Node3D = _chests.get(k)
	if ch == null or not is_instance_valid(ch) or ch.has_meta("opened"):
		return
	ch.set_meta("opened", true)
	var mi := ch.get_child(0) as MeshInstance3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.28, 0.2)
	mi.material_override = m
	for c in ch.get_children():
		if c is Label3D:
			c.text = "空"
			c.modulate = Color(0.7, 0.7, 0.7)
		elif c is OmniLight3D:
			c.queue_free()


# ======================= 終わり =======================

## how: "clear" / "dead" / "lost"(マルチでホストとの接続が切れた)
func _end_run(how: String) -> void:
	if _ending or state.phase == RunState.Phase.DONE:
		return
	sync.end_run(how)  # ホストなら全員のランを終える
	_ending = true
	_end_t = END_DELAY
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
	var head := "クリア!" if how == "clear" else ("ホストとの接続が切れた" if how == "lost" else "倒れた…")
	_banner.text = head + "\n" + RunHud.summary(RunState.last_result, false) + "\n\n拠点に戻る"
	_banner.modulate = Color(0.6, 1.0, 0.7) if how == "clear" else Color(1.0, 0.55, 0.5)
	_banner.visible = true


# ======================= 画面 =======================

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 4
	add_child(_ui)
	_info = _ui_label(24)
	_boss_bar = _ui_label(26)
	_boss_bar.modulate = Color(1.0, 0.55, 0.45)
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
	var progress := "ラン終了" if state.phase == RunState.Phase.DONE else "進行 %d%%" % roundi(100.0 * state.room / maxf(_plan.size() - 1, 1))
	var marks := ""
	if state.bosses.has("mid"):
		marks += "  中ボス撃破"
	var foe := sync.puppet_count() if sync else 0
	for k in _alive:
		foe += (_alive[k] as Array).size()
	_info.text = "%s%s   %s在庫パーツ %d   撃破 %d   %s" % [progress, marks, ("敵 %d   " % foe) if foe > 0 else "",
		state.inventory.size(), state.kills, RunHud.time_text(state.elapsed)]
	_info.reset_size()
	_info.position = Vector2((vp.x - _info.size.x) * 0.5, 14)
	# 中ボス・ボスの体力
	_boss_bar.visible = false
	for k in _bosses:
		var b: Enemy = _bosses[k]
		if is_instance_valid(b) and not b.dead:
			var f := b.hp / b.max_hp
			_boss_bar.text = "%s  %s%s" % ["中ボス" if b.get_meta("boss") == "mid" else "ボス",
				"█".repeat(ceili(f * 30)), "░".repeat(30 - ceili(f * 30))]
			_boss_bar.visible = true
			_boss_bar.reset_size()
			_boss_bar.position = Vector2((vp.x - _boss_bar.size.x) * 0.5, 50)
	var text := ""
	var col := Color.WHITE
	if not _ending:
		var p := looked_part()
		if p:
			text = "[E] 拾う%s\n%s" % ["(報酬: 1つだけ)" if p.group != "" else "", p.describe()]
			col = GunInstance.RARITY_COLORS[p.roll().rarity].lightened(0.2)
		elif _looked_chest() >= 0:
			text = "[E] 宝箱を開ける"
			col = Color(1.0, 0.85, 0.4)
	_look.visible = text != ""
	if text != "":
		_look.text = text
		_look.modulate = col
		_look.reset_size()
		_look.position = vp * 0.5 + Vector2(40, 30)
	_banner.reset_size()
	_banner.position = (vp - _banner.size) * 0.5
