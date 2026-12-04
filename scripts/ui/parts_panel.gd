class_name PartsPanel
extends CanvasLayer
## パーツの付け替え画面(Tab で開く / 閉じる)。開いている間も時間は進み、プレイヤーは無敵。
## 持っている銃の枠ごとに ◀ ▶ でパーツを選ぶと、その場で手元の銃の見た目と性能が変わる。
## 右側に、開いた時点からの性能の変化を出す(緑 = 良くなった、赤 = 悪くなった)。
##
## パーツの在庫は試射場(TestRange.inventory)が持つ。「使い放題」を切ると、分解(X)で手に入れた分だけ使える。

var _player: Player
var _range: Node
var _root: Control
var _title: Label
var _note: Label
var _rows: VBoxContainer
var _stats: RichTextLabel
var _inv: Label
var _unlimited_btn: Button
var _before := {}


func setup(p: Player, range_node: Node) -> void:
	_player = p
	_range = range_node


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # 画面のどこを押しても視点操作に戻らないように
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.25)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.position = Vector2(24, 90)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.88)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 28)
	panel.add_child(hb)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 560
	left.add_theme_constant_override("separation", 8)
	hb.add_child(left)
	_title = _label(left, 26)
	_note = _label(left, 16)
	_note.modulate = Color(0.75, 0.8, 0.9)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	left.add_child(_rows)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	left.add_child(tools)
	var reset := Button.new()
	reset.text = "全部外す"
	reset.pressed.connect(_strip_all)
	tools.add_child(reset)
	_unlimited_btn = Button.new()
	_unlimited_btn.toggle_mode = true
	_unlimited_btn.toggled.connect(func(on: bool):
		_range.set("unlimited", on)
		_rebuild())
	tools.add_child(_unlimited_btn)
	_inv = _label(left, 15)
	_inv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inv.modulate = Color(0.85, 0.85, 0.8)
	var help := _label(left, 14)
	help.text = "Tab で閉じる / 1・2 で持ち替え中の銃を切り替え / X で落ちている銃を分解してパーツを1つ得る"
	help.modulate = Color(0.6, 0.6, 0.65)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 420
	hb.add_child(right)
	_label(right, 20).text = "性能(開いた時からの変化)"
	_stats = RichTextLabel.new()
	_stats.bbcode_enabled = true
	_stats.fit_content = true
	_stats.scroll_active = false
	_stats.custom_minimum_size = Vector2(420, 360)
	_stats.add_theme_font_size_override("normal_font_size", 18)
	right.add_child(_stats)

	visible = false
	_player.holder.gun_changed.connect(func():
		if visible:
			_rebuild())


func _label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _input(event: InputEvent) -> void:
	# Tab は GUI のフォーカス移動に使われるので、先に拾う
	if event.is_action_pressed("customize"):
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_release_mouse"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	# ランの戦闘中などは開けない(閉じるのはいつでも)
	if not visible and _range.has_method("panel_lock_reason"):
		var why: String = _range.call("panel_lock_reason")
		if why != "":
			if _range.has_method("notify"):
				_range.call("notify", why)
			return
	visible = not visible
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var g := _player.holder.gun()
		_before = _snapshot(g) if g else {}
		_rebuild()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_dt: float) -> void:
	if visible:
		_player.invuln = maxf(_player.invuln, 0.1)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ======================= 中身 =======================

func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)   # 同じフレームで2回作り直しても重ならないように、すぐ外す
		c.queue_free()
	var h := _player.holder
	var g := h.gun()
	_unlimited_btn.set_pressed_no_signal(_range.get("unlimited"))   # 信号を出すと作り直しが入れ子になる
	_unlimited_btn.text = "試遊: パーツ使い放題 %s" % ("ON" if _range.get("unlimited") else "OFF")
	if g == null:
		_title.text = "銃を持っていない"
		return
	if _before.get("_gun") != g:
		_before = _snapshot(g)
	_title.text = g.display_name()
	var core := g.type.core_id
	if core == "" or h.view() == null:
		_note.text = "この銃はコアではないので、パーツを付け替えられない"
		_update_stats(g)
		_update_inventory()
		return
	_note.text = GunParts.CORE_NOTES.get(core, "")
	for slot in GunParts.model_slots(h.view()):
		var opts := _options(g, slot)
		if opts.size() <= 1 and not g.parts.has(slot):
			# 付けられる物が無い枠(今の銃身にその枠が無い、在庫が無い)
			if not GunParts.parts_for(core, slot).is_empty():
				_add_row(slot, "— (%s)" % ("この銃身には付かない" if not _slot_present(slot) else "在庫なし"), "", [], -1, g)
			continue
		var cur := String(g.parts.get(slot, ""))
		var idx := opts.find(cur)
		var p := GunParts.get_part(cur)
		var name := "標準" if slot == "barrel" else "なし"
		var desc := ""
		if not p.is_empty():
			name = "%s  [%s]" % [p.name, GunParts.ROLE_NAMES[p.role]]
			desc = p.desc
		_add_row(slot, name, desc, opts, idx, g)
	_update_stats(g)
	_update_inventory()


## 今の銃身でこの枠が表示されているか
func _slot_present(slot: String) -> bool:
	for letter in ["A", "B", "C", "D"]:
		if GunParts.attachable(_player.holder.view(), slot, letter):
			return true
	return false


## この枠で選べるパーツ id の一覧(先頭の "" は素の状態)
func _options(g: GunInstance, slot: String) -> Array:
	var out := [""]
	var view := _player.holder.view()
	var inv: Dictionary = _range.get("inventory")
	var unlimited: bool = _range.get("unlimited")
	for p in GunParts.parts_for(g.type.core_id, slot):
		var have: bool = unlimited or int(inv.get(p.id, 0)) > 0 or g.parts.get(slot, "") == p.id
		if have and GunParts.attachable(view, slot, p.letter):
			out.append(p.id)
	return out


func _add_row(slot: String, name: String, desc: String, opts: Array, idx: int, g: GunInstance) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)
	var sl := Label.new()
	sl.text = GunParts.slot_name(slot)
	sl.custom_minimum_size.x = 80
	sl.add_theme_font_size_override("font_size", 20)
	row.add_child(sl)
	var prev := Button.new()
	prev.text = "◀"
	prev.disabled = opts.size() <= 1
	prev.pressed.connect(func(): _choose(g, slot, opts[posmod(idx - 1, opts.size())]))
	row.add_child(prev)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 380
	row.add_child(col)
	var nl := Label.new()
	nl.text = name
	nl.add_theme_font_size_override("font_size", 20)
	col.add_child(nl)
	if desc != "":
		var dl := Label.new()
		dl.text = desc
		dl.add_theme_font_size_override("font_size", 14)
		dl.modulate = Color(0.7, 0.75, 0.8)
		col.add_child(dl)
	var next := Button.new()
	next.text = "▶"
	next.disabled = opts.size() <= 1
	next.pressed.connect(func(): _choose(g, slot, opts[posmod(idx + 1, opts.size())]))
	row.add_child(next)


## パーツを付け替える。外したパーツは在庫に戻る(使い放題のときは数えない)
func _choose(g: GunInstance, slot: String, id: String) -> void:
	var inv: Dictionary = _range.get("inventory")
	var unlimited: bool = _range.get("unlimited")
	var old := String(g.parts.get(slot, ""))
	if old == id:
		return
	if not unlimited:
		if old != "":
			inv[old] = int(inv.get(old, 0)) + 1
		if id != "":
			inv[id] = int(inv.get(id, 0)) - 1
			if inv[id] <= 0:
				inv.erase(id)
	if id == "":
		g.parts.erase(slot)
	else:
		g.parts[slot] = id
	g.recompute()
	# 見た目を作り直す。銃身を変えて付かなくなったパーツ(マズル・近接)は在庫へ
	var removed := _player.holder.refresh_parts()
	if not unlimited:
		for r in removed:
			inv[r] = int(inv.get(r, 0)) + 1
	_rebuild()


func _strip_all() -> void:
	var g := _player.holder.gun()
	if g == null:
		return
	var inv: Dictionary = _range.get("inventory")
	if not _range.get("unlimited"):
		for slot in g.parts:
			inv[g.parts[slot]] = int(inv.get(g.parts[slot], 0)) + 1
	g.parts.clear()
	g.recompute()
	_player.holder.refresh_parts()
	_rebuild()


func _update_inventory() -> void:
	var inv: Dictionary = _range.get("inventory")
	var names := PackedStringArray()
	for id in inv:
		var p := GunParts.get_part(id)
		if not p.is_empty():
			var core := "共通" if p.core == "" else ("スパロウ" if p.core == "sparrow" else "ハウンド")
			names.append("%s(%s・%s)×%d" % [p.name, core, GunParts.slot_name(p.slot), inv[id]])
	_inv.text = "在庫: " + (" / ".join(names) if not names.is_empty() else "なし(X で銃を分解すると手に入る)")


# ======================= 性能の比較 =======================

## [表示名, キー, 大きいほど良いか, 書式]
const METRICS := [
	["1回のダメージ", "shot", true, "%.0f"],
	["DPS", "dps", true, "%.0f"],
	["連射 (/分)", "rpm", true, "%.0f"],
	["装弾数", "magazine", true, "%d"],
	["撃てる回数", "shots", true, "%d"],
	["リロード (秒)", "reload", false, "%.2f"],
	["拡散 (°)", "spread", false, "%.2f"],
	["構えた拡散 (°)", "ads", false, "%.2f"],
	["反動", "recoil", false, "%.2f"],
	["弾速 (m/s)", "speed", true, "%.0f"],
	["貫通", "pierce", true, "%d"],
	["重さ (kg)", "weight", false, "%.1f"],
	["移動速度", "move", true, "%+.0f%%"],
]


func _snapshot(g: GunInstance) -> Dictionary:
	return {
		"_gun": g,
		"shot": g.shot_damage(),
		"dps": g.dps(),
		"rpm": g.rpm,
		"magazine": g.magazine,
		"shots": ceili(float(g.magazine) / g.ammo_per_shot),
		"reload": g.reload_time,
		"spread": g.spread_deg,
		"ads": g.spread_deg * g.ads_spread,
		"recoil": g.recoil,
		"speed": g.bullet_speed,
		"pierce": g.pierce,
		"weight": g.weight,
		"move": (GunInstance.speed_multiplier(g.weight) - 1.0) * 100.0,
	}


func _update_stats(g: GunInstance) -> void:
	var now := _snapshot(g)
	var t := ""
	for m in METRICS:
		var key: String = m[1]
		var v: float = now[key]
		var b: float = _before.get(key, v)
		var line := "%s  [b]%s[/b]" % [m[0], m[3] % v]
		if absf(v - b) > 0.005 * maxf(absf(b), 1.0):
			var better: bool = (v > b) == m[2]
			var pct := "" if absf(b) < 0.001 else "  (%+.0f%%)" % ((v - b) / absf(b) * 100.0)
			line += "  [color=%s]%s %s%s[/color]" % ["#7dff8a" if better else "#ff7d7d", "▲" if v > b else "▼", m[3] % b, pct]
		t += line + "\n"
	var extra := PackedStringArray()
	if g.spinup > 0.0:
		extra.append("撃ち始めは遅く、%.1f秒で全速" % g.spinup)
	if g.ammo_per_shot > 1:
		extra.append("1回で%d発使う" % g.ammo_per_shot)
	if g.speedloaders_max > 0:
		extra.append("スピードローダー %d/%d(リロード ×%.1f)" % [g.speedloaders, g.speedloaders_max, g.speedload_mult])
	if g.melee == "bayonet":
		extra.append("V: 銃剣 %.0f ダメージ、踏み込み" % g.melee_damage)
	elif g.melee == "drill":
		extra.append("V: ドリル %.0f/秒(弾切れ中は ×%.0f、左クリックでも回る)" % [g.melee_damage * g.melee_rate, g.empty_melee_mult])
	if not extra.is_empty():
		t += "\n[color=#ffd27d]" + "\n".join(extra) + "[/color]"
	_stats.text = t
