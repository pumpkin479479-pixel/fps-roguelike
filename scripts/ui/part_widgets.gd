class_name PartWidgets
extends RefCounted
## 付け替え画面の部品: 持ち物欄の1マス(Tile)と、銃の枠の札(SlotCard)。
## どちらも自分で描く(アイコン + 名前 + レア度の色)。押した・ドラッグした等は panel に知らせる。

const BG := Color(0.11, 0.12, 0.15)
const BG_HOVER := Color(0.17, 0.19, 0.24)
const LINE := Color(0.32, 0.35, 0.42)
const ACCENT := Color(1.0, 0.78, 0.3)
## 枠ごとの目印の色(持ち物のマスと銃の札で同じ色)
const SLOT_COLORS := {
	"barrel": Color(0.95, 0.55, 0.3),
	"muzzle": Color(0.95, 0.85, 0.35),
	"mag": Color(0.45, 0.8, 0.45),
	"sight": Color(0.4, 0.75, 1.0),
	"stock": Color(0.75, 0.6, 0.95),
	"melee": Color(1.0, 0.45, 0.55),
}


static func slot_color(slot: String) -> Color:
	return SLOT_COLORS.get(slot, Color(0.7, 0.7, 0.7))


static func rarity_color(item: Variant) -> Color:
	if not (item is Dictionary) or int(item.seed) == 0:
		return Color(0.62, 0.64, 0.68)
	return GunInstance.RARITY_COLORS[PartRoll.make(item.id, int(item.seed)).rarity]


## 文字を幅に収める(はみ出す分は … にする)
static func fit_text(font: Font, text: String, size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return text
	var s := text
	while s.length() > 1 and font.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		s = s.substr(0, s.length() - 1)
	return s + "…"


static func draw_icon(c: CanvasItem, item: Variant, rect: Rect2, dim := false) -> void:
	if not (item is Dictionary):
		return
	var tex := PartIcons.get_icon(item.id)
	var mod := Color(1, 1, 1, 0.35) if dim else Color.WHITE
	if tex:
		# 縦横比を保って rect に収める
		var ts := tex.get_size()
		var k := minf(rect.size.x / ts.x, rect.size.y / ts.y)
		var sz := ts * k
		c.draw_texture_rect(tex, Rect2(rect.position + (rect.size - sz) * 0.5, sz), false, mod)
	else:
		# 絵が無いとき(テスト等): 枠の頭文字
		var part := GunParts.get_part(item.id)
		var font := ThemeDB.fallback_font
		var t := GunParts.slot_name(part.get("slot", "")).left(2)
		c.draw_string(font, rect.position + Vector2(0, rect.size.y * 0.62), t, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22,
			slot_color(part.get("slot", "")) * mod)


## 持ち物欄の1マス
class Tile extends Control:
	const W := 96
	const H := 104
	var panel: Node
	var item: Variant
	var fits := true
	var is_new := false
	var infinite := false
	var hovered := false
	## 横長の候補行(枠で絞り込んだとき)。reason = 付かない理由、diffs = 付けたときの主な変化 [[文字, 良いか]]
	var wide := false
	var reason := ""
	var diffs: Array = []

	func _init(p: Node, it: Variant, is_wide := false) -> void:
		panel = p
		item = it
		wide = is_wide
		custom_minimum_size = Vector2(504, 66) if wide else Vector2(W, H)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func():
			hovered = true
			queue_redraw()
			panel.call("_hover_item", item))
		mouse_exited.connect(func():
			hovered = false
			queue_redraw()
			panel.call("_hover_clear"))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not e.double_click:
			panel.call("_equip_item", item)
			accept_event()

	func _get_drag_data(_at: Vector2) -> Variant:
		var pv := Control.new()
		var t := Tile.new(panel, item)
		t.size = Vector2(W, H)
		t.position = -Vector2(W, H) * 0.5
		t.modulate.a = 0.85
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv.add_child(t)
		set_drag_preview(pv)
		panel.call("_drag_started", item)
		return {"item": item}

	func _draw() -> void:
		if wide:
			_draw_wide()
			return
		var part := GunParts.get_part(item.id)
		var rc := PartWidgets.rarity_color(item)
		var r := Rect2(Vector2.ZERO, size)
		var bg := PartWidgets.BG_HOVER if hovered else PartWidgets.BG
		# レア度の色を下からうっすら
		draw_rect(r, bg)
		draw_rect(Rect2(0, size.y * 0.55, size.x, size.y * 0.45), Color(rc, 0.10 if fits else 0.04))
		draw_rect(Rect2(0, size.y - 4, size.x, 4), Color(rc, 0.9 if fits else 0.3))
		var border := PartWidgets.ACCENT if hovered and fits else Color(rc, 0.55) if fits else PartWidgets.LINE
		draw_rect(r, border, false, 2.0 if hovered else 1.0)
		# 枠の色の札(左上)
		var sc := PartWidgets.slot_color(part.slot)
		var font := get_theme_default_font()
		var tag := GunParts.slot_name(part.slot)
		draw_rect(Rect2(3, 3, 6, 14), Color(sc, 1.0 if fits else 0.35))
		draw_string(font, Vector2(12, 15), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.78, 0.84, 1.0 if fits else 0.45))
		if is_new:
			draw_string(font, Vector2(size.x - 30, 15), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PartWidgets.ACCENT)
		elif infinite:
			draw_string(font, Vector2(size.x - 18, 16), "∞", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.7, 0.72, 0.78))
		PartWidgets.draw_icon(self, item, Rect2(4, 20, size.x - 8, 46), not fits)
		var name := PartWidgets.fit_text(font, part.name, 12, size.x - 8)
		draw_string(font, Vector2(4, 82), name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 12, Color(0.93, 0.94, 0.96, 1.0 if fits else 0.45))
		var roll := PartRoll.make(item.id, int(item.seed))
		var sub := "標準品" if int(item.seed) == 0 else "%s出来%+d%%" % ["癖 " if roll.quirk else "", roundi(roll.score * 100)]
		var subc := Color(0.6, 0.62, 0.68) if int(item.seed) == 0 else (Color(0.55, 1.0, 0.6) if roll.score >= 0 else Color(1.0, 0.55, 0.5))
		draw_string(font, Vector2(4, 97), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - 8, 11, Color(subc, 1.0 if fits else 0.45))


	func _draw_wide() -> void:
		var part := GunParts.get_part(item.id)
		var rc := PartWidgets.rarity_color(item)
		var roll := PartRoll.make(item.id, int(item.seed))
		var font := get_theme_default_font()
		var r := Rect2(Vector2.ZERO, size)
		var a := 1.0 if fits else 0.45
		draw_rect(r, PartWidgets.BG_HOVER if hovered else PartWidgets.BG)
		draw_rect(Rect2(0, 0, 5, size.y), Color(rc, a))   # レア度は左の帯
		draw_rect(r, PartWidgets.ACCENT if hovered and fits else PartWidgets.LINE, false, 2.0 if hovered else 1.0)
		PartWidgets.draw_icon(self, item, Rect2(10, 6, 92, size.y - 12), not fits)
		var x := 112.0
		draw_string(font, Vector2(x, 24), part.name, HORIZONTAL_ALIGNMENT_LEFT, 230, 17, Color(0.95, 0.95, 0.97, a))
		var sub := "標準品" if int(item.seed) == 0 else "%s%s  出来 %+d%%" % [GunInstance.RARITY_NAMES[roll.rarity],
			"  癖付き" if roll.quirk else "", roundi(roll.score * 100)]
		draw_string(font, Vector2(x, 46), sub, HORIZONTAL_ALIGNMENT_LEFT, 240, 13, Color(rc, a))
		if is_new:
			draw_string(font, Vector2(size.x - 36, 18), "NEW", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, PartWidgets.ACCENT)
		elif infinite:
			draw_string(font, Vector2(size.x - 20, 20), "∞", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.72, 0.78))
		# 右側: 付けたときの主な変化(付かない物は理由)
		var dx := 350.0
		if reason != "":
			draw_string(font, Vector2(dx, 38), reason, HORIZONTAL_ALIGNMENT_LEFT, size.x - dx - 8, 13, Color(1.0, 0.6, 0.5, 0.8))
			return
		for k in diffs.size():
			var d: Array = diffs[k]
			draw_string(font, Vector2(dx, 22 + k * 17), String(d[0]), HORIZONTAL_ALIGNMENT_LEFT, size.x - dx - 6, 13,
				Color(0.55, 1.0, 0.6) if d[1] else Color(1.0, 0.55, 0.5))


## 銃の枠の札(付いているパーツを出す。持ち物から落とすと付く、右クリックで外す)
class SlotCard extends Control:
	const W := 172
	const H := 70
	var panel: Node
	var slot := ""
	var item: Variant = ""
	## "" なら付けられる。文字があれば付けられない理由(灰色で出す)
	var blocked := ""
	var hovered := false
	## 持ち物のマスを指している / ドラッグ中で、ここに付く
	var glow := false
	## 持ち物欄をこの枠で絞り込み中
	var selected := false

	func _init(p: Node, s: String) -> void:
		panel = p
		slot = s
		size = Vector2(W, H)
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func():
			hovered = true
			queue_redraw()
			panel.call("_hover_slot", slot))
		mouse_exited.connect(func():
			hovered = false
			queue_redraw()
			panel.call("_hover_clear"))

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT:
				panel.call("_toggle_filter", slot)
				accept_event()
			elif e.button_index == MOUSE_BUTTON_RIGHT:
				panel.call("_unequip", slot)
				accept_event()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("item") and panel.call("_fit_reason", data.item) == "" \
			and GunParts.get_part(data.item.id).slot == slot

	func _drop_data(_at: Vector2, data: Variant) -> void:
		panel.call("_equip_item", data.item)

	func _get_drag_data(_at: Vector2) -> Variant:
		if not (item is Dictionary):
			return null
		var l := Label.new()
		l.text = "  外す: " + String(GunParts.get_part(item.id).name)
		set_drag_preview(l)
		return {"remove": slot}

	func _draw() -> void:
		var font := get_theme_default_font()
		var sc := PartWidgets.slot_color(slot)
		var r := Rect2(Vector2.ZERO, size)
		var dim := blocked != ""
		draw_rect(r, Color(0.08, 0.09, 0.11, 0.92) if not hovered else PartWidgets.BG_HOVER)
		var bc := PartWidgets.ACCENT if glow else (sc if (selected or hovered) and not dim else PartWidgets.LINE)
		draw_rect(r, bc, false, 3.0 if glow else (2.0 if selected or hovered else 1.0))
		draw_rect(Rect2(0, 0, 5, size.y), Color(sc, 0.4 if dim else 1.0))
		draw_string(font, Vector2(12, 17), GunParts.slot_name(slot), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color(sc, 0.5 if dim else 1.0))
		if selected:
			draw_string(font, Vector2(size.x - 52, 17), "表示中", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, sc)
		elif glow:
			draw_string(font, Vector2(size.x - 52, 17), "装着先", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, PartWidgets.ACCENT)
		if dim:
			draw_string(font, Vector2(12, 46), blocked, HORIZONTAL_ALIGNMENT_LEFT, size.x - 18, 13, Color(0.55, 0.57, 0.62))
			return
		if not (item is Dictionary):
			draw_string(font, Vector2(12, 44), "空き", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.6, 0.62, 0.68))
			var hint := "ここへドラッグで付ける" if glow else "クリックで候補を表示"
			draw_string(font, Vector2(12, 64), hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - 18, 11,
				PartWidgets.ACCENT if glow else Color(0.5, 0.52, 0.58))
			return
		var part := GunParts.get_part(item.id)
		var rc := PartWidgets.rarity_color(item)
		PartWidgets.draw_icon(self, item, Rect2(8, 22, 56, 42))
		var tx := 68.0
		draw_string(font, Vector2(tx, 40), PartWidgets.fit_text(font, part.name, 13, size.x - tx - 6), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 13, Color(0.95, 0.95, 0.97))
		draw_rect(Rect2(5, size.y - 3, size.x - 5, 3), rc)
		draw_string(font, Vector2(tx, 60), PartWidgets.fit_text(font, PartRoll.headline(PartRoll.make(item.id, int(item.seed))), 11,
			size.x - tx - 6), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.73, 0.8))
