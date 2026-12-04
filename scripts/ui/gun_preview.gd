class_name GunPreview
extends SubViewportContainer
## 付け替え画面の真ん中に出す銃の模型。付け替えるたびに組み直して、全体が収まるように写す。
## anchor(枠) で、その枠の部品が画面のどこに写っているかを返す(枠の札から線を引くため)。

var _vp: SubViewport
var _cam: Camera3D
var _model: Node3D
var _gun: GunInstance
## ゆっくり左右に振る(立体に見せる)
var _t := 0.0
var _yaw := 0.0
var _box := AABB()


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	PartIcons._add_light(_vp)
	_cam = Camera3D.new()
	_vp.add_child(_cam)


func show_gun(g: GunInstance) -> void:
	if _model:
		_model.queue_free()
		_model = null
	_gun = g
	if g == null:
		return
	_model = GunVisual.build_instance(g)
	_vp.add_child(_model)
	GunParts.apply_visual(_model, g)
	_reframe()


func _reframe() -> void:
	if _model == null:
		return
	var box := AABB()
	var first := true
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not GunParts._visible_chain(m, _model):
			continue
		var b := m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	_box = box
	PartIcons.frame(_cam, box, size if size.x > 0 else Vector2(600, 330), 1.12)


func _process(dt: float) -> void:
	if _model == null or not is_visible_in_tree():
		return
	# 少しだけ左右に振る(真横だけだと平たく見える)。枠の線は毎フレーム追う
	_t += dt
	var yaw := sin(_t * 0.6) * 0.12
	if absf(yaw - _yaw) > 0.0005:
		_yaw = yaw
		_model.rotation.y = _yaw
	queue_redraw()


## 枠の部品が写っている画面上の位置(このコントロールの座標)。見つからなければ null
func anchor(slot: String) -> Variant:
	if _model == null:
		return null
	var pts: Array[Vector3] = []
	for s in _model.find_children("slot_*", "Node3D", true, false):
		if GunParts._base(String(s.name)).trim_prefix("slot_") != slot or not GunParts._visible_chain(s, _model):
			continue
		var box := AABB()
		var first := true
		for k in s.get_children():
			if not (k is Node3D) or not (k as Node3D).visible:
				continue
			for mi in [k] + k.find_children("*", "MeshInstance3D", true, false):
				if mi is MeshInstance3D and PartIcons._owns(k, mi):
					var b: AABB = mi.global_transform * mi.get_aabb()
					box = b if first else box.merge(b)
					first = false
		pts.append(box.get_center() if not first else (s as Node3D).global_position)
	if pts.is_empty():
		return null
	var p := _cam.unproject_position(pts[0])
	return p * (size / Vector2(_vp.size)) if _vp.size.x > 0 else p
