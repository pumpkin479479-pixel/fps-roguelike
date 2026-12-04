class_name PartModel
extends RefCounted
## パーツ1個の見た目だけを取り出す(床に落ちているパーツ用)。
## パーツ専用のモデルは作らず、コアの銃のモデル(glb)の中にある候補(barrel_B など)を複製する。
## 抽選の出来に合わせた伸び縮み(PartShape と同じ向き)もかける。
## 共通パーツ(サイト・ストック・近接・マズル)はスパロウのモデルから取る。

const COMMON_CORE := "sparrow"

static var _scenes := {}


## item = {id, seed}。見つからなければ null
static func build(item: Dictionary) -> Node3D:
	var part := GunParts.get_part(item.id)
	if part.is_empty():
		return null
	var core: String = part.core if part.core != "" else COMMON_CORE
	var src := _model_for(core)
	if src == null:
		return null
	var want := "%s_%s" % [part.slot, part.letter]
	var found: Node3D = null
	for n in src.find_children(want + "*", "Node3D", true, false):
		if GunParts._base(String(n.name)) == want:
			found = n
			break
	if found == null:
		src.free()
		return null
	var copy := found.duplicate() as Node3D
	src.free()
	copy.transform = Transform3D.IDENTITY
	copy.visible = true
	# 中の枠や目印は外す(パーツ単体の形だけ残す)
	for c in copy.find_children("*", "Node3D", true, false):
		if not is_instance_valid(c):
			continue   # 先に外した枠の中にあった
		var nm := String(c.name)
		if nm.begins_with("slot_") or nm.begins_with("tip") or nm.begins_with("ads_eye") or nm.begins_with("front_post_tip"):
			c.get_parent().remove_child(c)
			c.free()
	for c in copy.find_children("*", "Node3D", true, false):
		(c as Node3D).visible = true
	var roll := PartRoll.make(item.id, int(item.seed))
	GunVisual._apply_surfaces(copy, clampf(0.6 - 0.15 * int(roll.rarity), 0.05, 1.0), float(int(item.seed) % 50))
	copy.scale = PartShape._axis_scale(part.slot, roll.length, roll.size)
	# 真ん中を原点に寄せる
	var holder := Node3D.new()
	holder.add_child(copy)
	var box := _aabb(copy)
	copy.position = -box.get_center()
	holder.set_meta("size", box.size)
	return holder


static func _model_for(core: String) -> Node3D:
	if not _scenes.has(core):
		var path := ""
		for t in GunLibrary.all():
			if t.core_id == core and t.model_path != "":
				path = t.model_path
				break
		_scenes[core] = load(path) if path != "" and ResourceLoader.exists(path) else null
	var ps: PackedScene = _scenes[core]
	return ps.instantiate() as Node3D if ps else null


## 見えるメッシュ全部を囲む箱(root の座標で、root の scale 込み)
static func _aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var xf := _local_xf(mi as Node3D, root)
		var b := xf * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return AABB(Vector3(-0.05, -0.05, -0.05), Vector3(0.1, 0.1, 0.1))
	return box


## n の root の親から見た変換(木に入っていなくても計算できるように手でたどる)
static func _local_xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null:
		xf = (cur as Node3D).transform * xf
		if cur == root:
			break
		cur = cur.get_parent()
	return xf
