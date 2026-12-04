class_name PartPickup
extends Area3D
## 床に落ちているパーツ1つ。E で拾うと在庫に入る(Tab の付け替え画面で使う)。
## 見た目は役割の色の箱(伸ばす = 青、補う = 緑、尖らせる = 赤)。
## group が空でなければ「報酬の選択肢」: 同じ group のどれか1つを拾うと残りは消える。

const ROLE_COLORS := [Color(0.35, 0.65, 1.0), Color(0.4, 0.95, 0.5), Color(1.0, 0.4, 0.3)]

var part_id := ""
var group := ""
var _box: MeshInstance3D
var _t := 0.0


static func create(id: String, pos: Vector3, choice_group := "") -> PartPickup:
	var p := PartPickup.new()
	p.part_id = id
	p.group = choice_group
	p.position = pos
	return p


func part() -> Dictionary:
	return GunParts.get_part(part_id)


## 画面に出す説明(名前・枠・付くコア・役割・効果)
func describe() -> String:
	var p := part()
	var core := "共通" if p.core == "" else String(GunParts.CORE_NAMES.get(p.core, p.core))
	return "%s  [%s]\n%s・%s\n%s" % [p.name, GunParts.ROLE_NAMES[p.role], GunParts.slot_name(p.slot), core, p.desc]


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
	var c: Color = ROLE_COLORS[p.role]
	_box = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.45, 0.45, 0.45)
	_box.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 0.8
	_box.material_override = mat
	_box.position.y = 0.6
	add_child(_box)

	var light := OmniLight3D.new()
	light.light_color = c
	light.light_energy = 1.2
	light.omni_range = 2.2
	light.position.y = 0.6
	add_child(light)

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.text = "%s\n%s" % [p.name, GunParts.slot_name(p.slot)]
	label.modulate = c.lightened(0.3)
	label.outline_size = 10
	label.font_size = 48
	label.pixel_size = 0.004
	label.position.y = 1.25
	add_child(label)


func _process(dt: float) -> void:
	_t += dt
	_box.rotation = Vector3(_t * 0.7, _t * 1.3, 0)
	_box.position.y = 0.6 + sin(_t * 2.5) * 0.08
