extends CanvasLayer
## 画面表示: 照準、体力、回避の再使用、弾数、銃の性能、負荷(FPS / 弾数 / 更新時間)、操作説明

const HELP := """[操作]  F1 で表示切替
WASD 移動 / Shift ダッシュ / Space ジャンプ(空中でもう1回)
Ctrl か C  スライディング(走りながら) / Q か Alt  回避
左クリック 射撃 / 右クリック 構える / R リロード
1・2・ホイール 持ち替え / E 銃を拾う(2丁まで、3丁目は入れ替え) / X 見ている銃を分解
Tab パーツの付け替え / V 近接(銃床で殴る。銃剣・ドリルを付けるとそちら)
右奥の出撃ゲートで E: ランに出る
F6 敵を出す・消す / F3 弾幕ショー / F4 銃を1丁落とす / F5 持っている銃を観察台で見る / Esc マウス解放"""

var _player: Player
var _bm: BulletManager
var _range: Node

var _perf: Label
var _gun: Label
var _status: Label
var _help: Label
var _pickup: Label
var _cross: Control
var _hurt: ColorRect
var _hurt_a := 0.0
var _toast: Label
var _toast_t := 0.0
## 被弾方向の表示(画面中央のまわりの赤い弧)
var _arrows: HitArrows


func setup(p: Player, bm: BulletManager, range_node: Node) -> void:
	_player = p
	_bm = bm
	_range = range_node


func _ready() -> void:
	_perf = _label(Vector2(16, 12), 18)
	_help = _label(Vector2(16, 120), 17)
	_help.text = HELP
	_status = _label(Vector2.ZERO, 22)
	_gun = _label(Vector2.ZERO, 19)
	_gun.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pickup = _label(Vector2.ZERO, 18)
	_toast = _label(Vector2.ZERO, 24)
	_toast.modulate = Color(1, 0.9, 0.5)

	_hurt = ColorRect.new()
	_hurt.color = Color(1, 0, 0, 0)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_hurt)
	move_child(_hurt, 0)

	_cross = Crosshair.new()
	add_child(_cross)

	_player.damaged.connect(func(_a): _hurt_a = 0.35)
	_arrows = HitArrows.new()
	_arrows.player = _player
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arrows)
	_player.hit_from.connect(_arrows.add)


func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## 操作説明を差し替える(ランなど、試射場と操作が違う場面で)
func set_help(text: String) -> void:
	if _help:
		_help.text = text


## 画面中央の上に一言出す(分解で得たパーツなど)
func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 2.5


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help.visible = not _help.visible


func _process(dt: float) -> void:
	_perf.text = "FPS %d  (%.1f ms)\n弾 %d 発   弾の更新 %.2f ms   地形判定 %d 回\n敵 %d 体%s" % [
		Engine.get_frames_per_second(), dt * 1000.0, _bm.count, _bm.last_update_usec / 1000.0,
		_bm.last_ray_count, get_tree().get_nodes_in_group("enemies").size(),
		("   [弾幕ショー中]" if _range.get("storm") else "") + ("" if _range.get("enemies_on") else "   [敵なし: F6 で出す]")]

	var dodge := "回避 OK" if _player.dodge_cooldown <= 0.0 else "回避 %.1f" % _player.dodge_cooldown
	var state := ["", "  スライディング", "  回避中"][_player.state] as String
	_status.text = "体力 %d / %d   %s   速度 %.1f m/s (重さ補正 %+d%%)%s%s" % [
		ceili(_player.hp), _player.max_hp, dodge,
		Vector2(_player.velocity.x, _player.velocity.z).length(),
		roundi((_player.speed_mult - 1.0) * 100.0), state,
		"   無敵" if _player.invuln > 0.0 else ""]

	var h := _player.holder
	var g := h.gun()
	if g:
		var ammo := ("高速リロード中…" if h.fast_reload else "リロード中…") if h.reloading else "%d / %d" % [g.ammo, g.magazine]
		if g.ammo_per_shot > 1 and not h.reloading:
			ammo += "  (あと %d 回)" % ceili(float(g.ammo) / g.ammo_per_shot)
		if g.spinup > 0.0:
			ammo += "  回転 " + "|".repeat(roundi(h.spin * 10)) + ".".repeat(10 - roundi(h.spin * 10))
		if h.drilling:
			ammo += "  ドリル!!" if g.ammo <= 0 else "  ドリル"
		var slots := ""
		for k in h.slots.size():
			slots += ("[%d] %s   " if k == h.current else " %d  %s   ") % [k + 1, h.slots[k].display_name()]
		var charge := ""
		if g.fire_mode == GunType.FireMode.CHARGE:
			charge = "\nチャージ " + "|".repeat(roundi(h.charge * 20)) + ".".repeat(20 - roundi(h.charge * 20))
		_gun.text = "%s\n%s  %s%s\n%s" % [slots, g.display_name(), ammo, charge, "\n".join(g.stat_lines())]
		_gun.modulate = Color.WHITE

	var p: GunPickup = _range.call("looked_pickup")
	if p:
		var lines := p.gun.stat_lines()
		var parts := PackedStringArray()
		for slot in p.gun.parts:
			parts.append(GunParts.get_part(p.gun.parts[slot]).name)
		_pickup.text = "[E] 拾う  [X] 分解: %s\n%s%s" % [p.gun.display_name(), "\n".join(lines),
			("\nパーツ: " + " / ".join(parts)) if not parts.is_empty() else ""]
		_pickup.modulate = GunInstance.RARITY_COLORS[p.gun.rarity]
	else:
		_pickup.text = ""

	# 画面サイズに合わせて配置(ラベルは文字量で大きさが変わるので毎フレーム置き直す)
	var vp := get_viewport().get_visible_rect().size
	_status.reset_size()
	_status.position = Vector2(16, vp.y - _status.size.y - 16)
	_gun.reset_size()
	_gun.position = vp - _gun.size - Vector2(16, 16)
	_pickup.position = vp * 0.5 + Vector2(40, 30)
	_toast_t -= dt
	_toast.visible = _toast_t > 0.0
	_toast.reset_size()
	_toast.position = Vector2((vp.x - _toast.size.x) * 0.5, vp.y * 0.22)
	_cross.position = vp * 0.5
	_arrows.position = vp * 0.5
	_arrows.tick(dt)

	_hurt_a = maxf(0.0, _hurt_a - dt)
	_hurt.color.a = _hurt_a
	(_cross as Crosshair).spread = g.spread_deg * (0.4 if h.aiming else 1.0) if g else 1.0
	_cross.visible = not h.aiming  # 構えている間は照準器で狙うので十字は消す
	_cross.queue_redraw()


class Crosshair extends Control:
	var spread := 2.0

	func _draw() -> void:
		var gap := 6.0 + spread * 5.0
		var c := Color(1, 1, 1, 0.9)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(d * gap, d * (gap + 10.0), Color.BLACK, 4.0)
			draw_line(d * gap, d * (gap + 10.0), c, 2.0)
		draw_circle(Vector2.ZERO, 2.0, c)


## 被弾した向きを、画面中央のまわりの赤い弧で 1 秒ほど出す(どこから撃たれたか分かるように)
class HitArrows extends Control:
	var player: Node3D
	var _hits: Array = []   # [どこから, 残り時間]

	func add(from: Vector3) -> void:
		_hits.append([from, 1.0])
		if _hits.size() > 6:
			_hits.pop_front()

	func tick(dt: float) -> void:
		for h in _hits:
			h[1] -= dt
		_hits = _hits.filter(func(h): return h[1] > 0.0)
		queue_redraw()

	func _draw() -> void:
		if player == null:
			return
		for h in _hits:
			var to: Vector3 = (h[0] as Vector3) - player.global_position
			var local := player.global_basis.inverse() * to
			# 前(-z)が画面の上
			var a := atan2(local.x, -local.z) - PI * 0.5
			var col := Color(1.0, 0.15, 0.1, 0.85 * clampf(float(h[1]) * 1.5, 0.0, 1.0))
			draw_arc(Vector2.ZERO, 110.0, a - 0.35, a + 0.35, 16, Color(0, 0, 0, col.a * 0.6), 10.0)
			draw_arc(Vector2.ZERO, 110.0, a - 0.35, a + 0.35, 16, col, 6.0)
