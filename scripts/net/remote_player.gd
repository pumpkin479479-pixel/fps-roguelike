class_name RemotePlayer
extends Node3D
## 仲間の分身(自分の画面に見える他のプレイヤー)。
## 本人の画面から届く位置・向き・体力をなめらかに追うだけ。見た目は仮(色つきの体と、持っている銃の向き)。
## 敵はこの分身も狙う(group "players")。ホストの画面で突撃に殴られたら、本人へ知らせる。

const COLORS := [Color(0.3, 0.75, 1.0), Color(0.4, 1.0, 0.5), Color(1.0, 0.8, 0.3), Color(0.95, 0.45, 1.0)]

var peer_id := 0
var display_name := ""
var hp := 100.0
var max_hp := 100.0
var downed := false
## 敵弾の当たり判定(Player と同じ値。ここでは使わないが、敵が読むことがある)
var hit_radius := 0.3
var hit_height := 1.4
## 殴られたとき(ホストの画面)。(peer_id, ダメージ, どこから)
var on_hit := Callable()

var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_pitch := 0.0
var _has_pos := false
var _body: MeshInstance3D
var _head: Node3D
var _gun: MeshInstance3D
var _label: Label3D
var _mat: StandardMaterial3D


static func create(id: int, name_text: String, color_idx: int) -> RemotePlayer:
	var r := RemotePlayer.new()
	r.peer_id = id
	r.display_name = name_text
	r._mat = StandardMaterial3D.new()
	r._mat.albedo_color = COLORS[color_idx % COLORS.size()]
	r._mat.emission_enabled = true
	r._mat.emission = r._mat.albedo_color * 0.35
	return r


func _ready() -> void:
	add_to_group("players")
	add_to_group("remote_players")
	_body = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.38
	cap.height = 1.7
	_body.mesh = cap
	_body.position.y = 0.85
	_body.material_override = _mat
	add_child(_body)
	_head = Node3D.new()
	_head.position.y = 1.55
	add_child(_head)
	# 目(向いている方が分かるように)
	var visor := MeshInstance3D.new()
	var vb := BoxMesh.new()
	vb.size = Vector3(0.42, 0.12, 0.1)
	visor.mesh = vb
	visor.position = Vector3(0, 0.02, -0.34)
	var vm := StandardMaterial3D.new()
	vm.albedo_color = Color(0.1, 0.1, 0.12)
	vm.emission_enabled = true
	vm.emission = Color(0.9, 0.95, 1.0)
	visor.material_override = vm
	_head.add_child(visor)
	# 銃(箱): 右手の位置から前へ
	_gun = MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.1, 0.14, 0.7)
	_gun.mesh = gb
	_gun.position = Vector3(0.28, -0.3, -0.45)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.18, 0.18, 0.2)
	_gun.material_override = gm
	_head.add_child(_gun)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.25
	_label.font_size = 40
	_label.outline_size = 8
	_label.pixel_size = 0.006
	_label.modulate = _mat.albedo_color.lightened(0.3)
	add_child(_label)


## 本人から届いた状態
func apply_net(pos: Vector3, yaw: float, pitch: float, hp_now: float, hp_max: float, is_downed: bool, gun_name: String) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_pitch = pitch
	hp = hp_now
	max_hp = hp_max
	downed = is_downed
	if not _has_pos:
		_has_pos = true
		position = pos
		rotation.y = yaw
	if _label:
		_label.text = "%s%s\n%s" % [display_name, "(倒れた)" if downed else "", gun_name]


func _process(dt: float) -> void:
	var k := clampf(dt * 18.0, 0.0, 1.0)
	if position.distance_to(_net_pos) > 6.0:
		position = _net_pos
	else:
		position = position.lerp(_net_pos, k)
	rotation.y = lerp_angle(rotation.y, _net_yaw, k)
	_head.rotation.x = lerp_angle(_head.rotation.x, _net_pitch, k)
	_body.rotation.z = lerpf(_body.rotation.z, PI * 0.5 if downed else 0.0, k)
	_body.position.y = lerpf(_body.position.y, 0.4 if downed else 0.85, k)
	# 体力が少ないと点滅する
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	_mat.emission_energy_multiplier = 1.0 if f >= 0.35 else 0.5 + 2.0 * blink


## 突撃の敵に殴られた(ホストの画面)。本人へ知らせる
func take_bullet_hit(amount: float, from := Vector3.INF) -> void:
	if downed:
		return
	if on_hit.is_valid():
		on_hit.call(peer_id, amount, from)
