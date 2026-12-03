class_name SmgShowcase
extends Node3D
## 銃の展示台(CV9-K 風のビューア): 白いスタジオで銃を眺め、色違い・パーツ差し替え・分解図・ワイヤーフレーム・発砲を試す。
## 対象は「slot_<枠>」を持つモデル(tools/blender/smg9.py のホーネット9、core_pistol.py のコア「スパロウ」など)。
## モデルごとの名前・分解図・撮影する組み合わせは PROFILES にまとめる(モデルのファイル名で選ぶ)。
##
## 操作: 左ドラッグ 回る / ホイール 近づく・離れる / 1〜6 色 / E 分解 / W ワイヤーフレーム / F 撃つ(押しっぱなし)
##       右のパネルで枠ごとのパーツを切り替え / Esc 試射場へ戻る
##
## 起動(開発用):
##   godot --path . res://scenes/smg_showcase.tscn -- [--model=res://assets/models/guns/smg9.glb]
##   撮影: --shots=DIR  決まった構図を順に撮って DIR/*.png に保存し、終了する

const MODEL := "res://assets/models/guns/smg9.glb"
const GUN_POS := Vector3(0, 1.0, 0)

## 色違い: 名前, 塗装の色, 欠けて出る下地の色, 樹脂の色
const SCHEMES := [
	["SAKURA", Color(0.86, 0.13, 0.40), Color(0.95, 0.93, 0.93), Color(0.035, 0.036, 0.04)],
	["XENO", Color(0.90, 0.90, 0.88), Color(0.55, 0.56, 0.58), Color(0.035, 0.036, 0.04)],
	["BLAZE", Color(0.95, 0.40, 0.18), Color(0.95, 0.90, 0.85), Color(0.06, 0.05, 0.05)],
	["VENOM", Color(0.30, 0.85, 0.45), Color(0.92, 0.95, 0.92), Color(0.035, 0.04, 0.036)],
	["COBALT", Color(0.18, 0.42, 0.92), Color(0.88, 0.90, 0.95), Color(0.035, 0.036, 0.045)],
	["STEALTH", Color(0.30, 0.31, 0.33), Color(0.62, 0.63, 0.66), Color(0.03, 0.03, 0.032)],
]
## 枠の日本語名
const SLOT_NAMES := {
	"sight": "サイト", "muzzle": "マズル", "stock": "ストック", "grip": "グリップ",
	"foregrip": "フォアグリップ", "option": "オプション", "barrel": "銃身", "handguard": "ハンドガード",
	"mag": "マガジン", "melee": "近接",
}
## モデルごとの設定: 表示名、刻印、桜マークの位置、動く部品(ボルト/スライド)、分解図、撮影する組み合わせ
const PROFILES := {
	"smg9": {
		"title": "HORNET-9", "sub": "ホーネット9", "engrave": "HORNET-9  9x19", "engrave_px": 0.000095,
		"sakura": ["lower_receiver", Vector3(0.0186, -0.045, -0.084), 90.0],
		"bolt": "bolt", "recoil": 0.045, "rpm": 900.0, "dist": 1.15,
		"names": {
			"sight_A": "ドットサイト", "sight_B": "ホロサイト", "sight_C": "アイアンサイト",
			"muzzle_A": "コンペンセイター", "muzzle_B": "サプレッサー",
			"stock_A": "折りたたみ", "stock_B": "伸縮式",
			"grip_A": "標準", "grip_B": "指掛け付き",
			"foregrip_A": "縦型", "foregrip_B": "ハンドストップ",
			"option_A": "ライト", "option_B": "レーザー",
		},
		"explode": {
			"upper_receiver": Vector3(0, 0.05, 0),
			"lower_receiver": Vector3(0, -0.03, 0),
			"bolt": Vector3(0.10, 0.06, 0),
			"charging_handle": Vector3(-0.10, 0.06, 0),
			"trigger": Vector3(0, -0.08, 0),
			"magazine": Vector3(0, -0.20, 0),
			"nameplate": Vector3(0.09, 0.05, 0),
			"slot_stock": Vector3(0, 0.0, 0.17),
			"slot_grip": Vector3(0, -0.11, 0.06),
			"slot_barrel": Vector3(0, -0.005, -0.10),
			"slot_handguard": Vector3(0, 0.07, -0.15),
			"slot_muzzle": Vector3(0, 0.0, -0.28),
			"slot_foregrip": Vector3(0, -0.12, -0.17),
			"slot_sight": Vector3(0, 0.16, 0.02),
			"slot_option": Vector3(0.12, 0.03, -0.22),
		},
	},
	"core_pistol": {
		"title": "SPARROW", "sub": "コア: スパロウ(オートマチック 9mm)", "engrave": "SPARROW  9x19", "engrave_px": 0.000058,
		"sakura": ["slide", Vector3(-0.0152, -0.003, -0.056), -90.0],
		"bolt": "slide", "recoil": 0.026, "rpm": 600.0, "dist": 0.7,
		"names": {
			"barrel_A": "標準", "barrel_B": "ロングスライド", "barrel_C": "6連ガトリング",
			"muzzle_A": "なし", "muzzle_B": "コンペンセイター", "muzzle_C": "サイレンサー",
			"mag_A": "標準", "mag_B": "ロング", "mag_C": "ドラム",
			"sight_A": "アイアンサイト", "sight_B": "ミニドット", "sight_C": "小型スコープ",
			"stock_A": "なし", "stock_B": "折りたたみ",
			"melee_A": "なし", "melee_B": "銃剣", "melee_C": "ドリル",
		},
		"explode": {
			"frame": Vector3(0, -0.02, 0),
			"slide": Vector3(0, 0.07, 0.02),
			"barrel": Vector3(0, 0.035, -0.06),
			"trigger": Vector3(0, -0.07, 0),
			"slot_barrel": Vector3(0, 0.0, -0.16),
			"slot_mag": Vector3(0, -0.14, 0.04),
			"slot_stock": Vector3(0, 0.0, 0.16),
			"slot_sight": Vector3(0, 0.08, 0.0),
		},
		## 撮影する組み合わせ: [ファイル名, 説明, {枠: 候補}, カメラの距離]
		"builds": [
			["01_core", "素のコア", {}, 0.62],
			["02_extend", "伸ばす: ロングスライド + 小型スコープ", {"barrel": "B", "sight": "C"}, 0.9],
			["03_compensate", "補う: コンペンセイター + ロングマガジン + ストック + ミニドット", {"muzzle": "B", "mag": "B", "stock": "B", "sight": "B"}, 0.95],
			["04_extreme", "尖らせる: 6連ガトリング + ドラム + ドリル + ストック", {"barrel": "C", "mag": "C", "melee": "C", "stock": "B", "sight": "B"}, 1.05],
			["05_bayonet", "ロングスライド + サイレンサー + 銃剣", {"barrel": "B", "muzzle": "C", "sight": "B", "melee": "B"}, 1.0],
		],
	},
	"core_revolver": {
		"title": "HOUND", "sub": "コア: ハウンド(リボルバー .357)", "engrave": "HOUND  .357", "engrave_px": 0.000040,
		"sakura": ["frame", Vector3(-0.0137, 0.041, 0.007), -90.0],
		"bolt": "", "spin": "cylinder", "recoil": 0.0, "rpm": 240.0, "dist": 0.7,
		"names": {
			"barrel_A": "標準", "barrel_B": "ハンターバレル", "barrel_C": "2連ハンドキャノン", "barrel_D": "ハンドガトリング",
			"muzzle_A": "なし", "muzzle_B": "コンペンセイター", "muzzle_C": "サイレンサー",
			"mag_A": "なし", "mag_B": "スピードローダー",
			"sight_A": "アイアンサイト", "sight_B": "ミニドット", "sight_C": "スカウトスコープ",
			"stock_A": "なし", "stock_B": "折りたたみ",
			"melee_A": "なし", "melee_B": "銃剣", "melee_C": "ドリル",
		},
		"explode": {
			"frame": Vector3(0, -0.01, 0),
			"grip": Vector3(0, -0.06, 0.04),
			"crane": Vector3(-0.09, -0.01, 0),
			"hammer": Vector3(0, 0.05, 0.03),
			"trigger": Vector3(0, -0.06, 0),
			"slot_barrel": Vector3(0, 0.02, -0.16),
			"slot_mag": Vector3(-0.08, -0.03, 0),
			"slot_sight": Vector3(0, 0.08, 0.0),
			"slot_stock": Vector3(0, 0.0, 0.16),
		},
		"builds": [
			["01_core", "素のコア(標準銃身)", {}, 0.62],
			["02_extend", "伸ばす: ハンターバレル + スカウトスコープ", {"barrel": "B", "sight": "C"}, 0.85],
			["03_compensate", "補う: コンペンセイター + スピードローダー + ストック + ミニドット", {"muzzle": "B", "mag": "B", "stock": "B", "sight": "B"}, 0.95],
			["04_extreme", "尖らせる: 2連ハンドキャノン + ドリル + ミニドット", {"barrel": "C", "melee": "C", "sight": "B"}, 0.95],
			["05_gatling", "尖らせる: ハンドガトリング + サイレンサー + 銃剣", {"barrel": "D", "muzzle": "C", "melee": "B", "sight": "B"}, 0.95],
		],
	},
}

var _gun: Node3D
var _p: Dictionary = {}         # PROFILES のうち、このモデルの設定
var _parts: Dictionary = {}      # 名前 → [ノード, 元の位置]
var _choice: Dictionary = {}     # 枠 → 候補の記号(A, B …)
var _slots: Array[String] = []
var _scheme := 0
var _explode := 0.0
var _explode_target := 0.0
var _wire := false
var _wire_nodes: Array[Node3D] = []
var _paint_mats: Array[ShaderMaterial] = []
var _plastic_mats: Array[ShaderMaterial] = []

var _cam: Camera3D
var _yaw := deg_to_rad(18.0)    # 0 = 銃の右側から見る
var _pitch := 0.22
var _dist := 1.15
var _drag := false

var _bolt: Node3D
var _bolt_rest := Vector3.ZERO
var _bolt_t := 1.0
var _fire_hold := false
var _cooldown := 0.0
var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _flash_t := 0.0
var _casings: Array = []         # [ノード, 速度, 回転速度, 残り時間]
var _rng := RandomNumberGenerator.new()

var _title: Label
var _sub: Label
var _slot_labels: Dictionary = {}
var _explode_slider: HSlider
var _view_buttons: Array[Button] = []
var _scheme_buttons: Array[Button] = []


func _ready() -> void:
	_rng.seed = 3
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_studio()
	var path := MODEL
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="):
			path = a.trim_prefix("--model=")
		elif a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	var key := path.get_file().get_basename()
	_p = PROFILES.get(key, PROFILES["smg9"])
	_dist = float(_p["dist"])
	_load_gun(path)
	_make_ui()
	_set_scheme(0)
	_update_cam()
	if shots != "":
		_run_shots(shots)


# ======================= スタジオ(白い背景・柔らかい光・床の影) =======================
func _build_studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.95, 0.955, 0.965)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.85, 0.88, 0.92)
	sm.sky_horizon_color = Color(0.95, 0.95, 0.96)
	sm.ground_bottom_color = Color(0.35, 0.36, 0.38)
	sm.ground_horizon_color = Color(0.8, 0.8, 0.82)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.background_energy_multiplier = 1.12
	env.ssao_enabled = true
	env.ssao_radius = 0.08
	env.ssao_intensity = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-62, 35, 0)
	key.light_energy = 1.5
	key.light_angular_distance = 6.0   # 大きな光源として影の縁をぼかす(Forward+)
	key.shadow_blur = 2.0
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 4.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.45
	add_child(fill)
	# 後ろ上からの細い光: 上面と角に反射の線を出して形を読みやすくする
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-35, 160, 0)
	rim.light_energy = 0.7
	rim.light_specular = 1.6
	add_child(rim)

	# 床(白、影だけ落ちる)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.93, 0.94, 0.95)
	fm.roughness = 1.0
	floor_mi.material_override = fm
	floor_mi.position = Vector3(0, GUN_POS.y - 0.32, 0)
	add_child(floor_mi)

	_cam = Camera3D.new()
	_cam.fov = 32
	_cam.near = 0.01
	add_child(_cam)


# ======================= 銃の読み込み =======================
func _load_gun(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("モデルが読めない: " + path)
		return
	_gun = scene.instantiate() as Node3D
	_gun.position = GUN_POS
	add_child(_gun)
	GunVisual._apply_surfaces(_gun, 0.0, 4.0)  # 新品のきれいな状態(傷・擦れは後で wear で足す)
	for mi in _gun.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for k in m.mesh.get_surface_count():
			var sm := m.get_surface_override_material(k) as ShaderMaterial
			if sm == null:
				continue
			var kind := int(sm.get_shader_parameter("kind"))
			if kind == 3 and not _paint_mats.has(sm):
				_paint_mats.append(sm)
			elif kind == 2 and not _plastic_mats.has(sm):
				_plastic_mats.append(sm)
	# 分解図で動かす部品(固定部品と枠)
	var root := _gun.get_child(0) as Node3D if _gun.get_child_count() == 1 else _gun
	for k in _p["explode"]:
		var c := root.find_child(String(k), true, false) as Node3D   # 部品の中の枠(スライドの上のサイトなど)も対象
		if c:
			_parts[String(k)] = [c, c.position]
	# 枠は部品の中にあってもよい(スライドの上のサイト枠など)
	for key in GunVisual.slot_keys(_gun):
		_slots.append(key)
		_choice[key] = "A"
	GunVisual.show_default_parts(_gun, _choice)
	_bolt = _gun.find_child(String(_p["bolt"]), true, false) as Node3D if String(_p["bolt"]) != "" else null
	if _bolt:
		_bolt_rest = _bolt.position
	_add_markings()

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.65, 0.3)
	_flash_light.omni_range = 2.0
	_flash_light.light_energy = 0.0
	add_child(_flash_light)
	_flash_mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	_flash_mesh.mesh = q
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_texture = _flash_texture()
	fm.albedo_color = Color(1.0, 0.75, 0.35)
	_flash_mesh.material_override = fm
	_flash_mesh.visible = false
	add_child(_flash_mesh)


## 刻印とマーク(デカールの代わり。部品の子にするので分解図でも一緒に動く)
func _add_markings() -> void:
	# 銘板(nameplate)に名前を刻印したように見せる: 暗い文字 + 右下に少しずらした明るい縁(彫りの段差の光)
	var plate := _gun.find_child("nameplate", true, false) as Node3D
	if plate:
		for k in 2:
			var l := Label3D.new()
			l.text = String(_p["engrave"])
			l.font_size = 64
			l.pixel_size = float(_p["engrave_px"])
			l.outline_size = 0
			l.double_sided = false
			l.shaded = true
			l.modulate = Color(0.92, 0.93, 0.95, 0.9) if k == 0 else Color(0.08, 0.08, 0.09, 1.0)
			# k=0: 光る縁(下へ少しずらす)、k=1: 彫りの影(手前)
			l.position = Vector3(0.0002 + k * 0.0001, -0.00025 if k == 0 else 0.0, 0.00025 if k == 0 else 0.0)
			l.rotation_degrees = Vector3(0, 90, 0)
			plate.add_child(l)
	var sak: Array = _p["sakura"]
	var lower := _gun.find_child(String(sak[0]), true, false) as Node3D
	if lower:
		var s := Sprite3D.new()
		s.texture = _sakura_texture()
		s.pixel_size = 0.00011
		s.double_sided = false
		s.position = sak[1]
		s.rotation_degrees = Vector3(0, float(sak[2]), 0)
		lower.add_child(s)


## 5枚の花びらのマーク(画像を作らずにコードで描く)
func _sakura_texture() -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var p := Vector2(x, y) - c
			var r := p.length() / (n * 0.5)
			var a := atan2(p.y, p.x) + PI / 2
			# 花びら: 5回対称の丸い形、先に切れ込み
			var petal := absf(cos(a * 2.5))
			var notch := 1.0 - 0.18 * pow(absf(sin(a * 5.0 * 0.5 * 2.0)), 8.0)
			var edge := (0.55 + 0.42 * pow(petal, 0.6)) * notch
			if r < edge:
				var col := Color(1, 1, 1, 1)
				if r < 0.16:
					col = Color(0.95, 0.55, 0.7)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _flash_texture() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := (Vector2(x, y) - Vector2(n, n) * 0.5) / (n * 0.5)
			var a := atan2(p.y, p.x)
			var star := 0.35 + 0.65 * pow(absf(cos(a * 3.0)), 6.0)
			var v := clampf(1.0 - p.length() / star, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, v * v))
	return ImageTexture.create_from_image(img)


# ======================= 色・パーツ・表示 =======================
func _set_scheme(i: int) -> void:
	_scheme = i
	var s: Array = SCHEMES[i]
	for m in _paint_mats:
		m.set_shader_parameter("base_color", s[1])
		m.set_shader_parameter("edge_color", s[2])
	for m in _plastic_mats:
		m.set_shader_parameter("base_color", s[3])
	for k in _scheme_buttons.size():
		_scheme_buttons[k].button_pressed = k == i
	_update_title()


## 枠のノード(銃身の候補ごとに入れ子で何個もある枠は最初の1つ。候補の並びはどれも同じ)
func _slot_node(slot: String) -> Node:
	var node := _gun.find_child("slot_" + slot, true, false)
	return node if node else _gun.find_child("slot_" + slot + "__*", true, false)


func _cycle_part(slot: String, step: int) -> void:
	var node := _slot_node(slot)
	if node == null:
		return
	var names: Array[String] = []
	for c in node.get_children():
		names.append(GunVisual.base_name(c.name).trim_prefix(slot + "_"))
	var idx := names.find(String(_choice[slot]))
	_choice[slot] = names[(idx + step + names.size()) % names.size()]
	GunVisual.show_default_parts(_gun, _choice)
	if _wire:
		_set_wire(true)
	_update_slot_labels()


func _set_view(mode: int) -> void:
	# 0 = 通常 / 1 = 分解 / 2 = ワイヤーフレーム
	_explode_target = 0.85 if mode == 1 else 0.0
	_set_wire(mode == 2)
	for k in _view_buttons.size():
		_view_buttons[k].button_pressed = k == mode


## ワイヤーフレーム: 白い面 + 黒い線(三角形の辺を線のメッシュにして重ねる)
func _set_wire(on: bool) -> void:
	_wire = on
	for n in _wire_nodes:
		n.queue_free()
	_wire_nodes.clear()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.96, 0.96, 0.97)
	white.roughness = 0.9
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.albedo_color = Color(0.25, 0.26, 0.3)
	for mi in _gun.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.material_overlay = null
		m.set_meta("wire", on)
		if on:
			m.material_override = white
			if m.is_visible_in_tree():
				var lines := MeshInstance3D.new()
				lines.mesh = _edges(m.mesh)
				lines.material_override = line_mat
				m.add_child(lines)
				_wire_nodes.append(lines)
		else:
			m.material_override = null


func _edges(mesh: Mesh) -> ArrayMesh:
	var pts := PackedVector3Array()
	var seen := {}
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			for e in 3:
				var a := v[idx[t + e]]
				var b := v[idx[t + (e + 1) % 3]]
				var key := str(a.snapped(Vector3.ONE * 1e-5)) + str(b.snapped(Vector3.ONE * 1e-5))
				var key2 := str(b.snapped(Vector3.ONE * 1e-5)) + str(a.snapped(Vector3.ONE * 1e-5))
				if seen.has(key) or seen.has(key2):
					continue
				seen[key] = true
				pts.append(a)
				pts.append(b)
	var out := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	out.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return out


# ======================= 発砲 =======================
func _fire() -> void:
	_bolt_t = 0.0
	if _p.has("spin"):   # リボルバー: 撃つたびにシリンダーを 1 発分(60°)回す
		var cyl := _gun.find_child(String(_p["spin"]), true, false) as Node3D
		if cyl:
			cyl.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(60.0))
	for sp in _gun.find_children("spin*", "Node3D", true, false):   # ガトリングの銃身: 撃つたびに 1 本分回す
		if (sp as Node3D).is_visible_in_tree():
			(sp as Node3D).rotate_object_local(Vector3(0, 0, 1), deg_to_rad(60.0))
	_flash_t = 0.05
	var tip := _muzzle_tip()
	_flash_light.global_position = tip
	_flash_mesh.global_position = tip + _gun.global_basis.z * -0.03
	_flash_mesh.rotation.z = _rng.randf() * TAU
	var port := _gun.find_child("ejection_port", true, false) as Node3D
	if port:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0048
		cm.bottom_radius = 0.0048
		cm.height = 0.019
		c.mesh = cm
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.85, 0.62, 0.25)
		bm.metallic = 0.9
		bm.roughness = 0.3
		c.material_override = bm
		add_child(c)
		c.global_position = port.global_position
		c.rotation = Vector3(PI / 2, 0, 0)
		var vel := _gun.global_basis * Vector3(_rng.randf_range(1.2, 1.8), _rng.randf_range(1.0, 1.6), _rng.randf_range(0.0, 0.4))
		_casings.append([c, vel, Vector3(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20), 0), 1.5])


func _muzzle_tip() -> Vector3:
	# 見えている "tip" のうち一番前(銃口の先のパーツ > 銃身の先)
	var best: Node3D = null
	for t in _gun.find_children("tip*", "Node3D", true, false):
		var n := t as Node3D
		if n.is_visible_in_tree() and (best == null or _gun.to_local(n.global_position).z < _gun.to_local(best.global_position).z):
			best = n
	if best:
		return best.global_position
	var m := _gun.find_child("muzzle", true, false) as Node3D
	return m.global_position if m else _gun.global_position


func _process(dt: float) -> void:
	_explode = move_toward(_explode, _explode_target, dt * 1.6)
	var e := ease(_explode, -2.0)
	for k in _parts:
		var p: Array = _parts[k]
		(p[0] as Node3D).position = p[1] + _p["explode"][k] * e
	if absf(_explode - _explode_target) > 0.0001 or _explode > 0.0:
		_update_cam()
	if _explode_slider and not _explode_slider.has_focus():
		_explode_slider.set_value_no_signal(_explode * 100.0)

	_cooldown -= dt
	if (_fire_hold or Input.is_key_pressed(KEY_F)) and _cooldown <= 0.0 and _explode < 0.01:
		_cooldown = 60.0 / float(_p["rpm"])
		_fire()
	if _bolt:
		_bolt_t = minf(1.0, _bolt_t + dt / 0.06)
		var k := _bolt_t / 0.35 if _bolt_t < 0.35 else 1.0 - (_bolt_t - 0.35) / 0.65
		var bolt_ex: Vector3 = _p["explode"].get(String(_p["bolt"]), Vector3.ZERO)
		_bolt.position = _bolt_rest + Vector3(0, 0, float(_p["recoil"]) * clampf(k, 0.0, 1.0)) + bolt_ex * ease(_explode, -2.0)
	_flash_t -= dt
	_flash_light.light_energy = 6.0 if _flash_t > 0.0 else 0.0
	_flash_mesh.visible = _flash_t > 0.0
	for c in _casings.duplicate():
		var n := c[0] as Node3D
		c[1] += Vector3(0, -9.8, 0) * dt
		n.global_position += c[1] * dt
		n.rotation += c[2] * dt
		c[3] -= dt
		if c[3] <= 0.0 or n.global_position.y < GUN_POS.y - 0.32:
			n.queue_free()
			_casings.erase(c)


# ======================= カメラ・入力 =======================
func _update_cam() -> void:
	var target := GUN_POS + Vector3(0, -0.02, -0.06)
	var dir := Vector3(cos(_pitch) * cos(_yaw), sin(_pitch), cos(_pitch) * sin(_yaw))
	var d := _dist * lerpf(1.0, 1.35, ease(_explode, -2.0))
	_cam.position = target + dir * d
	_cam.look_at(target, Vector3.UP)
	# 右のパネルの分だけ、銃を画面の左寄りに見せる
	_cam.h_offset = 0.10 * d


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = maxf(0.35, _dist * 0.92)
			_update_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist = minf(2.5, _dist / 0.92)
			_update_cam()
	elif event is InputEventMouseMotion and _drag:
		var mm := event as InputEventMouseMotion
		_yaw += mm.relative.x * 0.008
		_pitch = clampf(_pitch + mm.relative.y * 0.006, -1.2, 1.3)
		_update_cam()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key >= KEY_1 and key <= KEY_6:
			_set_scheme(key - KEY_1)
		elif key == KEY_E:
			_set_view(0 if _explode_target > 0.0 else 1)
		elif key == KEY_W:
			_set_view(0 if _wire else 2)
		elif key == KEY_ESCAPE:
			get_tree().change_scene_to_file("res://scenes/test_range.tscn")


# ======================= 画面の表示 =======================
func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_title = Label.new()
	_title.position = Vector2(48, 28)
	_title.add_theme_font_size_override("font_size", 72)
	_title.add_theme_color_override("font_color", Color(0.1, 0.11, 0.13))
	layer.add_child(_title)
	_sub = Label.new()
	_sub.position = Vector2(52, 16)
	_sub.add_theme_font_size_override("font_size", 18)
	_sub.add_theme_color_override("font_color", Color(0.2, 0.5, 0.35))
	layer.add_child(_sub)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -400
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.97, 0.98)
	sb.border_color = Color(0.85, 0.86, 0.88)
	sb.border_width_left = 2
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	box.add_child(_heading("色"))
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	for i in SCHEMES.size():
		var b := _button(SCHEMES[i][0], func() -> void: _set_scheme(i))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(108, 34)
		var st := StyleBoxFlat.new()
		st.bg_color = SCHEMES[i][1]
		st.set_corner_radius_all(3)
		b.add_theme_stylebox_override("normal", st)
		var stp := st.duplicate() as StyleBoxFlat
		stp.border_color = Color(0.1, 0.1, 0.12)
		stp.set_border_width_all(3)
		b.add_theme_stylebox_override("pressed", stp)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_color_override("font_color", Color(1, 1, 1) if i != 1 else Color(0.2, 0.2, 0.2))
		b.add_theme_color_override("font_pressed_color", Color(1, 1, 1) if i != 1 else Color(0.2, 0.2, 0.2))
		grid.add_child(b)
		_scheme_buttons.append(b)

	box.add_child(_heading("パーツ"))
	for slot in _slots:
		var node := _slot_node(slot)
		if node == null or node.get_child_count() < 2:
			continue
		var row := HBoxContainer.new()
		var name_l := Label.new()
		name_l.text = SLOT_NAMES.get(slot, slot)
		name_l.custom_minimum_size = Vector2(120, 0)
		name_l.add_theme_color_override("font_color", Color(0.3, 0.32, 0.36))
		row.add_child(name_l)
		row.add_child(_button("<", func() -> void: _cycle_part(slot, -1)))
		var v := Label.new()
		v.custom_minimum_size = Vector2(150, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_theme_color_override("font_color", Color(0.75, 0.42, 0.1))
		row.add_child(v)
		_slot_labels[slot] = v
		row.add_child(_button(">", func() -> void: _cycle_part(slot, 1)))
		box.add_child(row)
	_update_slot_labels()

	box.add_child(_heading("表示"))
	var views := HBoxContainer.new()
	for i in 3:
		var b := _button(["通常", "分解", "ワイヤー"][i], func() -> void: _set_view(i))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(108, 34)
		views.add_child(b)
		_view_buttons.append(b)
	_view_buttons[0].button_pressed = true
	box.add_child(views)
	_explode_slider = HSlider.new()
	_explode_slider.max_value = 100
	_explode_slider.value_changed.connect(func(v: float) -> void:
		_explode = v / 100.0
		_explode_target = _explode)
	box.add_child(_explode_slider)

	var fire := Button.new()
	fire.text = "撃つ (F)"
	fire.custom_minimum_size = Vector2(0, 56)
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0.1, 0.11, 0.13)
	fire.add_theme_stylebox_override("normal", fs)
	fire.add_theme_color_override("font_color", Color(0.35, 0.9, 0.6))
	fire.add_theme_font_size_override("font_size", 26)
	fire.button_down.connect(func() -> void: _fire_hold = true)
	fire.button_up.connect(func() -> void: _fire_hold = false)
	box.add_child(fire)
	var help := Label.new()
	help.text = "左ドラッグ 回す / ホイール 寄る\n1〜6 色 / E 分解 / W ワイヤー"
	help.add_theme_color_override("font_color", Color(0.5, 0.52, 0.56))
	help.add_theme_font_size_override("font_size", 14)
	box.add_child(help)


func _heading(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(0.15, 0.16, 0.2))
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _update_title() -> void:
	if _title:
		_title.text = String(_p["title"])
		_sub.text = String(_p["sub"]) + "  //  " + String(SCHEMES[_scheme][0])


func _update_slot_labels() -> void:
	for slot in _slot_labels:
		var key: String = String(slot) + "_" + String(_choice[slot])
		(_slot_labels[slot] as Label).text = _p["names"].get(key, key)


# ======================= 撮影(開発用) =======================
func _run_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	if _p.has("builds"):
		await _run_build_shots(dir)
		return
	await _wait(0.6)
	await _save(dir + "/01_standard.png")
	_yaw = deg_to_rad(160.0)
	_update_cam()
	await _wait(0.2)
	await _save(dir + "/02_left_rear.png")
	_yaw = deg_to_rad(18.0)
	_update_cam()
	_set_view(1)
	await _wait(1.2)
	await _save(dir + "/03_exploded.png")
	_set_view(2)
	await _wait(0.3)
	await _save(dir + "/04_wire.png")
	_set_view(0)
	for i in [1, 2, 4]:
		_set_scheme(i)
		await _wait(0.2)
		await _save(dir + "/05_scheme_%s.png" % SCHEMES[i][0])
	_set_scheme(0)
	for slot in ["sight", "muzzle", "stock", "grip", "foregrip", "option"]:
		_cycle_part(slot, 1)
	await _wait(0.3)
	await _save(dir + "/06_variants_B.png")
	_cycle_part("sight", 1)
	await _wait(0.2)
	await _save(dir + "/07_iron.png")
	for slot in ["sight", "muzzle", "stock", "grip", "foregrip", "option"]:
		_choice[slot] = "A"
	GunVisual.show_default_parts(_gun, _choice)
	_update_slot_labels()
	_fire()
	await _wait(0.025)
	await _save(dir + "/08_fire.png")
	_yaw = deg_to_rad(-25.0)
	_pitch = 0.5
	_dist = 0.5
	_update_cam()
	await _wait(0.2)
	await _save(dir + "/09_top_close.png")
	# 構えた視点: 目(ads_eye の少し後ろ)からサイト越しに前を見る
	var eye := _gun.find_child("ads_eye", true, false) as Node3D
	if eye:
		_cam.h_offset = 0.0
		_cam.fov = 40
		_cam.global_position = eye.global_position + _gun.global_basis.z * 0.10
		_cam.look_at(eye.global_position - _gun.global_basis.z * 2.0, Vector3.UP)
		await _wait(0.2)
		await _save(dir + "/10_aim.png")
		_cycle_part("sight", 1)
		await _wait(0.2)
		await _save(dir + "/11_aim_holo.png")
		_cycle_part("sight", -1)
	_cam.fov = 32
	_yaw = deg_to_rad(60.0)
	_pitch = 0.15
	_dist = 0.45
	_update_cam()
	await _wait(0.2)
	await _save(dir + "/12_nameplate.png")
	get_tree().quit()


## 組み合わせごとに撮る(コアと拡張パーツの見え方の確認用)
func _apply_build(parts: Dictionary) -> void:
	for slot in _choice:
		_choice[slot] = String(parts.get(slot, "A"))
	GunVisual.show_default_parts(_gun, _choice)
	_update_slot_labels()


func _run_build_shots(dir: String) -> void:
	await _wait(0.6)
	for b in _p["builds"]:
		_apply_build(b[2])
		_yaw = deg_to_rad(18.0)
		_pitch = 0.22
		_dist = float(b[3])
		_update_cam()
		_sub.text = String(b[1])
		await _wait(0.25)
		await _save(dir + "/" + String(b[0]) + ".png")
	# 補う構成を左から(左側に付くパーツの確認)
	var comp: Array = _p["builds"][2]
	_apply_build(comp[2])
	_sub.text = String(comp[1])
	_dist = float(comp[3])
	_yaw = deg_to_rad(200.0)
	_pitch = 0.2
	_update_cam()
	await _wait(0.25)
	await _save(dir + "/12_compensate_left.png")
	var ext: Array = _p["builds"][3]
	_apply_build(ext[2])
	_sub.text = String(ext[1])
	_dist = float(ext[3])
	_yaw = deg_to_rad(155.0)
	_pitch = 0.3
	_update_cam()
	await _wait(0.2)
	await _save(dir + "/06_extreme_left_rear.png")
	_yaw = deg_to_rad(18.0)
	_pitch = 0.22
	_dist = float(ext[3]) * 1.12   # 分解するとドラムが下へ出るので少し引く
	_set_view(1)
	await _wait(1.2)
	await _save(dir + "/07_extreme_exploded.png")
	_set_view(0)
	await _wait(1.0)
	_set_scheme(4)
	_fire()
	_flash_t = 0.5   # 撮影は1コマが重いので、炎を少し長く残す
	await _wait(0.02)
	await _save(dir + "/08_extreme_fire_cobalt.png")
	_set_scheme(0)
	_apply_build(_p["builds"][1][2])
	_dist = 0.42
	_yaw = deg_to_rad(-30.0)
	_pitch = 0.45
	_update_cam()
	await _wait(0.3)
	await _save(dir + "/09_top_close.png")
	_yaw = deg_to_rad(60.0)
	_pitch = 0.12
	_dist = 0.32
	_update_cam()
	await _wait(0.2)
	await _save(dir + "/10_nameplate.png")
	var eye := _gun.find_child("ads_eye", true, false) as Node3D
	if eye:
		_cam.h_offset = 0.0
		_cam.fov = 40
		_cam.global_position = eye.global_position + _gun.global_basis.z * 0.16
		_cam.look_at(eye.global_position - _gun.global_basis.z * 2.0, Vector3.UP)
		await _wait(0.2)
		await _save(dir + "/11_aim_dot.png")
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
