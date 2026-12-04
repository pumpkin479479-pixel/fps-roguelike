class_name PartShape
extends RefCounted
## パーツの抽選の出来(PartRoll の length / size)に合わせて、モデルの部品を伸び縮みさせる。
## モデルは作り直さず、表示中の候補(barrel_B など)の大きさを変えるだけ。
##   銃身・マズル・近接・ストック … 前後(z)に length 倍、太さは size 倍
##   弾倉 … 上下(y)に length 倍
##   サイト … 全体を size 倍
## 候補の中の入れ子の枠(slot_muzzle__B など)は逆に縮めて、先に付く部品が引き伸ばされないようにする
## (位置は親に合わせて動くので、長い銃身ならマズルも先へずれる)。
## スパロウの長いスライドのように、コア側にある「この銃身のときだけ出る部品」(hidewhen_barrel_*)も同じ長さで伸ばす。

const META := "_rest_scale"


static func apply(view: Node, g: GunInstance) -> void:
	# いったん全部元の大きさへ(付け替えのたびに呼ばれる)
	for n in view.find_children("*", "Node3D", true, false):
		if n.has_meta(META):
			(n as Node3D).scale = n.get_meta(META)
	if g == null:
		return
	for slot_node in view.find_children("slot_*", "Node3D", true, false):
		var slot := GunParts._base(String(slot_node.name)).trim_prefix("slot_")
		if not g.parts.has(slot):
			continue
		var part := GunParts.get_part(g.parts[slot])
		if part.is_empty():
			continue
		var roll := g.part_roll(slot)
		var length: float = roll.length
		var size: float = roll.size
		if absf(length - 1.0) < 0.005 and absf(size - 1.0) < 0.005:
			continue
		var k := _axis_scale(slot, length, size)
		for c in slot_node.get_children():
			if c is Node3D and GunParts._base(String(c.name)) == slot + "_" + String(part.letter):
				_scale(c, k)
				_counter(c, k)
				if slot == "barrel":
					_stretch_core_parts(view, String(part.letter), k)


static func _axis_scale(slot: String, length: float, size: float) -> Vector3:
	match slot:
		"mag":
			return Vector3(size, length, size)
		"sight":
			return Vector3.ONE * size
		_:
			return Vector3(size, size, length)


static func _scale(n: Node3D, k: Vector3) -> void:
	if not n.has_meta(META):
		n.set_meta(META, n.scale)
	n.scale = (n.get_meta(META) as Vector3) * k


## 中の枠は逆に縮める(大きさは元のまま、位置だけ親に合わせて動く)
static func _counter(n: Node, k: Vector3) -> void:
	for c in n.get_children():
		var name := String(c.name)
		if c is Node3D and name.begins_with("slot_"):
			_scale(c, Vector3(1.0 / k.x, 1.0 / k.y, 1.0 / k.z))


## コア側の「この銃身のときに出る部品」(hidewhen_barrel_XY で、今の文字を含まないもの)を前後に伸ばす
static func _stretch_core_parts(view: Node, letter: String, k: Vector3) -> void:
	for n in view.find_children("hidewhen_barrel_*", "Node3D", true, false):
		var letters := GunParts._base(String(n.name)).trim_prefix("hidewhen_barrel_")
		if not letters.contains(letter):
			_scale(n, Vector3(1, 1, k.z))
