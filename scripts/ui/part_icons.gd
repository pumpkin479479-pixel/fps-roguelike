class_name PartIcons
extends RefCounted
## パーツの絵(持ち物欄のアイコン)を、銃のモデルからその部品だけ写して作る。
## 1パーツ1回だけ写して覚えておく(同じ種類なら絵は同じ。出来による伸び縮みは銃のプレビューで見せる)。
## 画面の無い環境(--headless のテスト)では作らない → null を返し、呼ぶ側は文字だけで出す。

const SIZE := Vector2i(192, 120)
## 写した絵 {パーツ id: Texture2D}
static var _cache := {}
static var _busy := false


static func get_icon(id: String) -> Texture2D:
	return _cache.get(id)


static func has_all() -> bool:
	for p in GunParts.PARTS:
		if not _cache.has(p.id):
			return false
	return true


static func can_render() -> bool:
	return DisplayServer.get_name() != "headless"


## まだ無い絵を1枚ずつ写す。終わると done を呼ぶ(写せた枚数を渡す)
static func render_missing(host: Node, done: Callable) -> void:
	if _busy or not can_render():
		return
	_busy = true
	var n := 0
	for p in GunParts.PARTS:
		if _cache.has(p.id):
			continue
		var tex := await _render(host, p)
		if not is_instance_valid(host):
			break
		_cache[p.id] = tex
		n += 1
	_busy = false
	if n > 0 and is_instance_valid(host):
		done.call(n)


## パーツが付くコアの銃種(共通パーツは最初に見つかったコア)
static func type_for(part: Dictionary) -> GunType:
	for t: GunType in GunLibrary.all():
		if t.core_id == "":
			continue
		if part.core == "" or part.core == t.core_id:
			return t
	return null


## 部品だけを写す。ほかの部品は消さずにカメラに映らない層へ移す(親の部品を消すと子も消えるので)
static func _render(host: Node, part: Dictionary) -> Texture2D:
	var t := type_for(part)
	if t == null:
		return null
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(vp)
	var root := GunVisual.build(t, 0.15, 3.0)
	vp.add_child(root)
	GunVisual.show_default_parts(root, {part.slot: part.letter})
	var target := _find_candidate(root, part.slot, part.letter)
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if target != null and _owns(target, m):
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		else:
			m.layers = 2
	_add_light(vp)
	var cam := Camera3D.new()
	cam.cull_mask = 1
	vp.add_child(cam)
	frame(cam, box if not first else AABB(Vector3(-0.05, -0.05, -0.1), Vector3(0.1, 0.1, 0.2)), Vector2(SIZE), 1.15)
	for k in 3:
		await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return ImageTexture.create_from_image(img)


## 表示中の候補(slot_<枠> の子 <枠>_<文字>)
static func _find_candidate(root: Node, slot: String, letter: String) -> Node3D:
	for s in root.find_children("slot_*", "Node3D", true, false):
		if GunParts._base(String(s.name)).trim_prefix("slot_") != slot or not GunParts._visible_chain(s, root):
			continue
		for k in s.get_children():
			if GunParts._base(String(k.name)) == slot + "_" + letter:
				return k as Node3D
	return null


## m が候補 target の部品か(target の中の入れ子の枠 = 別のパーツは含めない)
static func _owns(target: Node, m: Node) -> bool:
	if not GunParts._visible_chain(m, target.get_parent()):
		return false
	var n := m
	while n != null:
		if n == target:
			return true
		if String(n.name).begins_with("slot_"):
			return false
		n = n.get_parent()
	return false


static func _add_light(vp: Node) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.74, 0.8)
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 60, 0)
	sun.light_energy = 1.5
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, -120, 0)
	rim.light_energy = 0.7
	vp.add_child(rim)


## 正投影カメラを、銃の右横から少し上・後ろ寄りに向け、box が area に収まるようにする(銃口は画面の右)
static func frame(cam: Camera3D, box: AABB, area: Vector2, margin := 1.1) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var c := box.get_center()
	var dir := Vector3(1.0, 0.32, 0.18).normalized()
	cam.look_at_from_position(c + dir * 3.0, c, Vector3.UP)
	# 箱の8隅をカメラの向きで測って、縦横の大きさを出す
	var inv := cam.global_transform.affine_inverse()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var p := inv * box.get_endpoint(i)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var w := (hi.x - lo.x) * margin
	var h := (hi.y - lo.y) * margin
	# Godot の正投影の size は縦の大きさ(keep_aspect = KEEP_HEIGHT)
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = maxf(h, w * area.y / area.x)
	# 中心のずれを直す(箱の中心と、写る範囲の中心)
	var mid := Vector2((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5)
	cam.global_position += cam.global_basis.x * mid.x + cam.global_basis.y * mid.y
	cam.near = 0.01
	cam.far = 10.0
