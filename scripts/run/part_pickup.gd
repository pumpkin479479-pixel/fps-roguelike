class_name PartPickup
extends Area3D
## 床に落ちているパーツ1つ。E で拾うと在庫に入る(Tab の付け替え画面で使う)。
## 見た目はパーツそのもの(PartModel。抽選の伸び縮みも反映)。レア度の色で光り、光の柱が上へ伸びる。札の色もレア度。
## group が空でなければ「報酬の選択肢」: 同じ group のどれか1つを拾うと残りは消える。

const ROLE_COLORS := [Color(0.35, 0.65, 1.0), Color(0.4, 0.95, 0.5), Color(1.0, 0.4, 0.3)]

var part_id := ""
## 性能の抽選 seed(PartRoll)
var part_seed := 0
var group := ""
var _box: Node3D
var _t := 0.0


## item = {id, seed}
static func create(item: Dictionary, pos: Vector3, choice_group := "") -> PartPickup:
	var p := PartPickup.new()
	p.part_id = item.id
	p.part_seed = int(item.seed)
	p.group = choice_group
	p.position = pos
	return p


func part() -> Dictionary:
	return GunParts.get_part(part_id)


func item() -> Dictionary:
	return {"id": part_id, "seed": part_seed}


func roll() -> Dictionary:
	return PartRoll.make(part_id, part_seed)


## 画面に出す説明(名前・枠・付くコア・役割・効果)
func describe() -> String:
	var p := part()
	var core := "共通" if p.core == "" else String(GunParts.CORE_NAMES.get(p.core, p.core))
	var lines := PackedStringArray()
	for l in PartRoll.stat_lines(roll()):
		lines.append(l[0])
	return "%s  [%s]  %s\n%s・%s  %s\n%s" % [p.name, GunParts.ROLE_NAMES[p.role], PartRoll.headline(roll()),
		GunParts.slot_name(p.slot), core, p.desc, "\n".join(lines)]


func _ready() -> void:
	add_to_group("part_pickups")
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.6
	cs.shape = shape
	add_child(cs)

	var p := part()
	var r := roll()
	var rc: Color = GunInstance.RARITY_COLORS[r.rarity]
	# パーツそのものの形(銃のモデルから取り出す)。無ければ役割の色の箱
	_box = PartModel.build(item())
	if _box:
		var size: Vector3 = _box.get_meta("size")
		_box.scale = Vector3.ONE * (0.55 / maxf(maxf(size.x, size.y), maxf(size.z, 0.01)))
	else:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * 0.4
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ROLE_COLORS[p.role]
		mi.material_override = mat
		_box = mi
	_box.position.y = 0.55
	add_child(_box)

	# レア度の色の光: 足元の光の輪と、上へ伸びる光の柱
	var light := OmniLight3D.new()
	light.light_color = rc
	light.light_energy = 1.6 + 0.4 * int(r.rarity)
	light.omni_range = 2.6
	light.position.y = 0.5
	add_child(light)
	add_child(_beam(rc, 1.6 + 0.5 * int(r.rarity)))

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "%s\n%s・%s" % [p.name, GunParts.slot_name(p.slot), GunInstance.RARITY_NAMES[r.rarity]]
	label.modulate = rc
	label.outline_size = 10
	label.font_size = 48
	label.pixel_size = 0.004
	label.position.y = 1.35
	add_child(label)


## 上へ伸びて薄れていく光の柱(高さ h)
static func _beam(c: Color, h: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.1
	mesh.bottom_radius = 0.24
	mesh.height = h
	mesh.cap_top = false
	mesh.cap_bottom = false
	mi.mesh = mesh
	mi.position.y = h * 0.5
	var grad := Gradient.new()
	grad.set_color(0, Color(c, 0.35))  # 足元は濃い
	grad.set_color(1, Color(c, 0.0))   # 上へ行くほど薄れる
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 1)
	tex.fill_to = Vector2(0, 0)
	tex.width = 4
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.albedo_color = Color(1, 1, 1, 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _process(dt: float) -> void:
	_t += dt
	_box.rotation = Vector3(0, _t * 1.2, 0)
	_box.position.y = 0.55 + sin(_t * 2.5) * 0.06
