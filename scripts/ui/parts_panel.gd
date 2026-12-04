class_name PartsPanel
extends CanvasLayer
## パーツの付け替え画面(Tab で開く / 閉じる)。開いている間も時間は進み、プレイヤーは無敵。
##
## 左 = 持ち物欄: 持っているパーツを1個ずつマスで並べる(アイコン・名前・レア度の色・出来)。
##      枠ごとの絞り込み、「この銃に付く物だけ」、並べ替え。新しく手に入れた物は NEW。
## 中 = 銃の模型と、枠の札(付いているパーツ)。札から模型の部品へ線を引く。
## 右 = 詳しい情報と性能。持ち物を指すと「付けるとどう変わるか」を緑 / 赤で出す。
##
## 操作: 持ち物をクリック or 札へドラッグ → 付ける(前に付いていた物は持ち物へ戻る)
##       札を右クリック or 持ち物欄へドラッグ → 外す / 札をクリック → 持ち物欄をその枠で絞り込む
##
## パーツの在庫 [{id, seed}] は試射場 / ラン(inventory)が持つ。拾ったパーツは1個ずつ性能が違う(PartRoll)。
## 「使い放題」が ON なら、在庫に加えて標準品(seed 0、∞ 印)も全部選べる。

const SORTS := ["種類順", "レア度順", "出来順", "拾った順"]
## 札の置き場所(舞台の空き場所に対する割合。0 = 左 / 上の端、1 = 右 / 下の端)と、模型の写る範囲
const CARD_POS := {
	"sight": Vector2(0.0, 0.0),
	"barrel": Vector2(0.5, 0.0),
	"muzzle": Vector2(1.0, 0.0),
	"stock": Vector2(0.0, 1.0),
	"mag": Vector2(0.5, 1.0),
	"melee": Vector2(1.0, 1.0),
}
const PREVIEW_RECT := Rect2(0.0, 0.17, 1.0, 0.66)

## 見たことのあるパーツ("id:seed")。開いたときに無い物が NEW
static var _seen := {}

var _player: Player
var _range: Node
var _root: Control
var _gun_tabs: HBoxContainer
var _gun_title: Label
var _gun_note: Label
var _stage: Control
var _preview: GunPreview
var _lines: Control
var _cards := {}
var _grid: GridContainer
var _scroll: ScrollContainer
var _inv_title: Label
var _filter_row: HFlowContainer
var _fit_btn: CheckBox
var _sort_btn: OptionButton
var _detail: RichTextLabel
var _stats_title: Label
var _stats: RichTextLabel
var _msg: Label
var _unlimited_btn: Button
var _empty_label: Label

var _filter := ""
## 基本は今の銃に付く物だけ出す(12/4 アル)。チェックを外すと全部
var _only_fit := true
var _sort := 0
var _before := {}
## 指しているもの: {"item": {id, seed}} / {"slot": 枠} / {}
var _hover := {}
var _msg_t := 0.0
var _new := {}


func setup(p: Player, range_node: Node) -> void:
	_player = p
	_range = range_node


func _ready() -> void:
	layer = 5
	for it in _inventory():
		_seen[_key(it)] = true
	_build()
	visible = false
	_player.holder.gun_changed.connect(func():
		if visible:
			_rebuild())


# ======================= 画面の組み立て =======================

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # 画面のどこを押しても視点操作に戻らないように
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.025, 0.03, 0.04, 1.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)

	# ---- 上: 見出しと銃の切り替え ----
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	vb.add_child(top)
	var title := _label(top, 26)
	title.text = "銃のカスタマイズ"
	_gun_tabs = HBoxContainer.new()
	_gun_tabs.add_theme_constant_override("separation", 6)
	top.add_child(_gun_tabs)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var close := Button.new()
	close.text = "閉じる [Tab]"
	close.pressed.connect(toggle)
	top.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	vb.add_child(body)

	# ---- 左: 持ち物欄 ----
	var left := _box(body, 548)
	_inv_title = _label(left, 20)
	_filter_row = HFlowContainer.new()
	_filter_row.add_theme_constant_override("h_separation", 4)
	_filter_row.add_theme_constant_override("v_separation", 4)
	left.add_child(_filter_row)
	var opt := HBoxContainer.new()
	opt.add_theme_constant_override("separation", 10)
	left.add_child(opt)
	_fit_btn = CheckBox.new()
	_fit_btn.text = "この銃に付く物だけ"
	_fit_btn.button_pressed = _only_fit
	_fit_btn.toggled.connect(func(on: bool):
		_only_fit = on
		_rebuild_inventory())
	opt.add_child(_fit_btn)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_child(sp2)
	_sort_btn = OptionButton.new()
	for s in SORTS:
		_sort_btn.add_item(s)
	_sort_btn.item_selected.connect(func(i: int):
		_sort = i
		_rebuild_inventory())
	opt.add_child(_sort_btn)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_drag_forwarding(Callable(), _inv_can_drop, _inv_drop)
	left.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(_grid)
	_empty_label = _label(left, 15)
	_empty_label.modulate = Color(0.6, 0.62, 0.68)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint := _label(left, 13)
	hint.text = "クリック / 銃の札へドラッグで付ける。札へ指すと付く場所が光る"
	hint.modulate = Color(0.55, 0.57, 0.63)

	# ---- 中: 銃の模型と枠の札 ----
	var mid := _box(body, 0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gun_title = _label(mid, 24)
	_gun_note = _label(mid, 15)
	_gun_note.modulate = Color(0.72, 0.76, 0.85)
	_stage = Control.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.custom_minimum_size = Vector2(520, 420)
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage.resized.connect(_layout_stage)
	mid.add_child(_stage)
	_preview = GunPreview.new()
	_stage.add_child(_preview)
	_preview.set_drag_forwarding(Callable(), _stage_can_drop, _stage_drop)
	_lines = Control.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.draw.connect(_draw_lines)
	_stage.add_child(_lines)
	for slot in GunParts.SLOT_ORDER:
		var c := PartWidgets.SlotCard.new(self, slot)
		_stage.add_child(c)
		_cards[slot] = c
	_layout_stage.call_deferred()
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	mid.add_child(tools)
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
	_msg = _label(tools, 15)
	_msg.modulate = PartWidgets.ACCENT

	# ---- 右: 詳しい情報と性能 ----
	var right := _box(body, 380)
	_detail = _rich(right, 15)
	_detail.custom_minimum_size.y = 190
	var sep := HSeparator.new()
	right.add_child(sep)
	_stats_title = _label(right, 17)
	_stats = _rich(right, 16)
	_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var help := _label(vb, 13)
	help.text = "Tab / Esc で閉じる   1・2 で銃を切り替え   札を右クリックで外す   札をクリックで持ち物を絞り込み   X で落ちている銃を分解してパーツを1つ得る"
	help.modulate = Color(0.55, 0.57, 0.63)


func _box(parent: Node, width: int) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.95)
	sb.border_color = Color(0.2, 0.22, 0.27)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	pc.add_theme_stylebox_override("panel", sb)
	if width > 0:
		pc.custom_minimum_size.x = width
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pc.add_child(v)
	return v


func _label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _rich(parent: Node, size: int) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	parent.add_child(r)
	return r


func _layout_stage() -> void:
	if _preview == null or _cards.size() < GunParts.SLOT_ORDER.size():
		return
	var s := _stage.size
	_preview.position = s * PREVIEW_RECT.position
	_preview.size = s * PREVIEW_RECT.size
	for slot in _cards:
		var c: Control = _cards[slot]
		var f: Vector2 = CARD_POS.get(slot, Vector2.ZERO)
		c.position = f * (s - c.size)
	_preview.call_deferred("_reframe")


# ======================= 開く / 閉じる =======================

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
		_new.clear()
		for it in _inventory():
			if not _seen.has(_key(it)):
				_new[_key(it)] = true
		_hover = {}
		_rebuild()
		PartIcons.render_missing(self, func(_n: int): _rebuild())
		_dev_args()
	else:
		for it in _inventory():
			_seen[_key(it)] = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(dt: float) -> void:
	if visible:
		_player.invuln = maxf(_player.invuln, 0.1)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_lines.queue_redraw()
		if _msg_t > 0.0:
			_msg_t -= dt
			if _msg_t <= 0.0:
				_msg.text = ""


## 開発用(画面確認): `--panel-filter=barrel` で絞り込み、`--panel-hover=3` で持ち物の4つ目を指した状態、
## `--panel-hover-slot=mag` で札を指した状態にする
func _dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--panel-filter="):
			_set_filter(a.trim_prefix("--panel-filter="))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--panel-hover="):
			var k := int(a.trim_prefix("--panel-hover="))
			if k < _grid.get_child_count():
				var t: PartWidgets.Tile = _grid.get_child(k)
				t.hovered = true
				_hover_item(t.item)
		elif a.begins_with("--panel-hover-slot="):
			_hover_slot(a.trim_prefix("--panel-hover-slot="))


func _say(text: String) -> void:
	_msg.text = text
	_msg_t = 3.0


# ======================= 中身 =======================

func _inventory() -> Array:
	return _range.get("inventory") if _range else []


static func _key(it: Dictionary) -> String:
	return "%s:%d" % [it.id, int(it.seed)]


func _rebuild() -> void:
	var h := _player.holder
	var g := h.gun()
	_unlimited_btn.set_pressed_no_signal(_range.get("unlimited"))   # 信号を出すと作り直しが入れ子になる
	_unlimited_btn.text = "試遊: 標準品も使い放題 %s" % ("ON" if _range.get("unlimited") else "OFF")
	# 銃のタブ
	for c in _gun_tabs.get_children():
		_gun_tabs.remove_child(c)
		c.queue_free()
	for i in h.slots.size():
		var b := Button.new()
		b.text = " %d  %s " % [i + 1, h.slots[i].display_name()]
		b.toggle_mode = true
		b.button_pressed = i == h.current
		b.add_theme_font_size_override("font_size", 17)
		var idx := i
		b.pressed.connect(func(): h.switch_to(idx))
		_gun_tabs.add_child(b)
	if g == null:
		_gun_title.text = "銃を持っていない"
		_preview.show_gun(null)
		_rebuild_inventory()
		return
	if _before.get("_gun") != g:
		_before = _snapshot(g)
	_gun_title.text = g.display_name()
	var core := g.type.core_id
	_gun_note.text = GunParts.CORE_NOTES.get(core, "この銃はコアではないので、パーツを付け替えられない")
	_preview.show_gun(g)
	var slots := GunParts.model_slots(h.view()) if core != "" and h.view() else PackedStringArray()
	for slot in _cards:
		var c: PartWidgets.SlotCard = _cards[slot]
		c.visible = slots.has(slot)
		c.item = g.part_item(slot)
		c.blocked = ""
		if c.visible and not (c.item is Dictionary) and not _slot_present(slot):
			c.blocked = "今の銃身には付かない"
		elif c.visible and GunParts.parts_for(core, slot).is_empty():
			c.blocked = "このコアには無い"
		c.selected = _filter == slot
		c.queue_redraw()
	_rebuild_inventory()
	_show_info()


## 持ち物欄を作り直す
func _rebuild_inventory() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)   # 同じフレームで2回作り直しても重ならないように、すぐ外す
		c.queue_free()
	var inv := _inventory()
	var items: Array = []
	for k in inv.size():
		items.append({"item": inv[k], "order": k, "inf": false})
	if _range.get("unlimited"):
		for p in GunParts.PARTS:
			items.append({"item": {"id": p.id, "seed": 0}, "order": -1, "inf": true})
	# 枠ごとの数(絞り込みボタンに出す)
	# 「付く物だけ」のときは付く物の数
	var counts := {}
	var fit_counts := {}
	var fit_all := 0
	for e in items:
		if not e.inf:
			var s: String = GunParts.get_part(e.item.id).slot
			counts[s] = int(counts.get(s, 0)) + 1
			if _fit_reason(e.item) == "":
				fit_counts[s] = int(fit_counts.get(s, 0)) + 1
				fit_all += 1
	_inv_title.text = "持ち物  %d 個(この銃に付く %d)" % [inv.size(), fit_all]
	for c in _filter_row.get_children():
		_filter_row.remove_child(c)
		c.queue_free()
	var shown_counts := fit_counts if _only_fit else counts
	_add_filter("", "全部 %d" % (fit_all if _only_fit else inv.size()))
	for s in GunParts.SLOT_ORDER:
		_add_filter(s, "%s %d" % [GunParts.slot_name(s), int(shown_counts.get(s, 0))])
	# 絞り込み
	var shown: Array = []
	for e in items:
		var part := GunParts.get_part(e.item.id)
		if part.is_empty():
			continue
		if _filter != "" and part.slot != _filter:
			continue
		e.fit = _fit_reason(e.item) == ""
		if _only_fit and not e.fit:
			continue
		shown.append(e)
	shown.sort_custom(_sorter)
	# 枠で絞り込んだら横長の候補行(フルネーム・出来・付けたときの主な変化を並べて見比べる)
	var wide := _filter != ""
	_grid.columns = 1 if wide else 5
	var fit_n := 0
	for e in shown:
		if e.fit and not e.inf:
			fit_n += 1
		var t := PartWidgets.Tile.new(self, e.item, wide)
		t.fits = e.fit
		t.infinite = e.inf
		t.is_new = _new.has(_key(e.item)) and not e.inf
		if wide:
			t.reason = "" if e.fit else _fit_reason(e.item)
			t.diffs = _diff_pairs(e.item) if e.fit else []
		_grid.add_child(t)
	if wide:
		_inv_title.text = "%s  ・  この銃に付く物 %d / 全 %d" % [GunParts.slot_name(_filter), fit_n, int(counts.get(_filter, 0))]
	_empty_label.visible = shown.is_empty()
	if inv.is_empty() and not _range.get("unlimited"):
		_empty_label.text = "パーツを持っていない。敵のドロップ・宝箱・落ちている銃の分解(X)で手に入る"
	else:
		_empty_label.text = "この条件のパーツは無い"


func _add_filter(slot: String, text: String) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = _filter == slot
	b.add_theme_font_size_override("font_size", 14)
	if slot != "":
		b.add_theme_color_override("font_color", PartWidgets.slot_color(slot))
	b.pressed.connect(func(): _set_filter(slot))
	_filter_row.add_child(b)


func _sorter(a: Dictionary, b: Dictionary) -> bool:
	# 使い放題の標準品は最後
	if a.inf != b.inf:
		return b.inf
	# 今の銃に付く物を先に
	if a.fit != b.fit:
		return a.fit
	var ra := PartRoll.make(a.item.id, int(a.item.seed))
	var rb := PartRoll.make(b.item.id, int(b.item.seed))
	match _sort:
		1:
			if ra.rarity != rb.rarity:
				return ra.rarity > rb.rarity
			return ra.score > rb.score
		2:
			if absf(ra.score - rb.score) > 0.0001:
				return ra.score > rb.score
		3:
			return a.order > b.order
	# 種類順: 枠 → パーツの並び → レア度 → 出来
	var pa := _part_order(a.item.id)
	var pb := _part_order(b.item.id)
	if pa != pb:
		return pa < pb
	if ra.rarity != rb.rarity:
		return ra.rarity > rb.rarity
	return ra.score > rb.score


static func _part_order(id: String) -> int:
	var p := GunParts.get_part(id)
	var base := GunParts.SLOT_ORDER.find(p.slot) * 100
	return base + GunParts.PARTS.find(p)


func _set_filter(slot: String) -> void:
	_filter = slot
	_rebuild()


func _toggle_filter(slot: String) -> void:
	_set_filter("" if _filter == slot else slot)


## 今の銃身でこの枠が表示されているか
func _slot_present(slot: String) -> bool:
	for letter in ["A", "B", "C", "D"]:
		if GunParts.attachable(_player.holder.view(), slot, letter):
			return true
	return false


## 今持っている銃にこのパーツを付けられないなら、その理由
func _fit_reason(item: Variant) -> String:
	var g := _player.holder.gun()
	var part := GunParts.get_part(item.id)
	if g == null or part.is_empty():
		return "銃を持っていない"
	var core := g.type.core_id
	if core == "":
		return "この銃はパーツを付けられない"
	if part.core != "" and part.core != core:
		return "%s専用" % GunParts.CORE_NAMES.get(part.core, part.core)
	var view := _player.holder.view()
	if view == null or not GunParts.model_slots(view).has(part.slot):
		return "この銃には%sの枠が無い" % GunParts.slot_name(part.slot)
	if not GunParts.attachable(view, part.slot, part.letter):
		return "今の銃身には付かない"
	return ""


# ======================= 付け外し =======================

func _equip_item(item: Dictionary) -> void:
	var why := _fit_reason(item)
	if why != "":
		_say("付けられない: " + why)
		return
	var g := _player.holder.gun()
	var part := GunParts.get_part(item.id)
	_choose(g, part.slot, item)
	_say("%s を付けた" % part.name)


func _unequip(slot: String) -> void:
	var g := _player.holder.gun()
	if g == null or not g.parts.has(slot):
		return
	var name: String = GunParts.get_part(g.parts[slot]).name
	_choose(g, slot, "")
	_say("%s を外した" % name)


## パーツを付け替える。拾ったパーツ(seed が 0 でない物)は付けると在庫から減り、外すと在庫に戻る。
## 標準品(seed 0)は使い放題のときだけ選べて、在庫には数えない
func _choose(g: GunInstance, slot: String, item: Variant) -> void:
	var inv := _inventory()
	var old: Variant = g.part_item(slot)
	if _same(old, item):
		return
	_return_to(inv, old)
	if item is Dictionary and int(item.seed) != 0:
		for k in inv.size():
			if _same(inv[k], item):
				inv.remove_at(k)
				break
	g.set_part(slot, item)
	g.recompute()
	# 見た目を作り直す。銃身を変えて付かなくなったパーツ(マズル・近接)は在庫へ
	for r in _player.holder.refresh_parts():
		_return_to(inv, r)
		_seen[_key(r)] = true
	_hover = {}
	_rebuild()


## パーツ {id, seed} が同じものか
static func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		return a.id == b.id and int(a.seed) == int(b.seed)
	return not (a is Dictionary) and not (b is Dictionary)


static func _return_to(inv: Array, item: Variant) -> void:
	if item is Dictionary and int(item.seed) != 0:
		inv.append(item)


func _strip_all() -> void:
	var g := _player.holder.gun()
	if g == null:
		return
	var inv := _inventory()
	for slot in g.parts.keys():
		var it: Variant = g.part_item(slot)
		_return_to(inv, it)
		if it is Dictionary:
			_seen[_key(it)] = true
		g.set_part(slot, "")
	g.recompute()
	_player.holder.refresh_parts()
	_rebuild()
	_say("全部外した")


# ---- ドラッグ ----

func _drag_started(item: Dictionary) -> void:
	_hover_item(item)


func _inv_can_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("remove")


func _inv_drop(_at: Vector2, data: Variant) -> void:
	_unequip(data.remove)


func _stage_can_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("item") and _fit_reason(data.item) == ""


func _stage_drop(_at: Vector2, data: Variant) -> void:
	_equip_item(data.item)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and visible:
		_hover_clear()


# ======================= 指しているものの情報 =======================

func _hover_item(item: Dictionary) -> void:
	_hover = {"item": item}
	_show_info()


func _hover_slot(slot: String) -> void:
	_hover = {"slot": slot}
	_show_info()


func _hover_clear() -> void:
	if get_viewport() and get_viewport().gui_is_dragging():
		return
	_hover = {}
	_show_info()


func _show_info() -> void:
	var g := _player.holder.gun()
	if g == null:
		_detail.text = ""
		_stats.text = ""
		return
	var glow_slot := ""
	if _hover.has("item"):
		var item: Dictionary = _hover.item
		var part := GunParts.get_part(item.id)
		var why := _fit_reason(item)
		if why == "":
			glow_slot = part.slot
		var cur: Variant = g.part_item(part.slot)
		var head := ""
		if why == "" and not _same(cur, item):
			var cur_name := "空き" if not (cur is Dictionary) else String(GunParts.get_part(cur.id).name)
			head = "[color=#ffc84d]%s: %s → %s[/color]\n" % [GunParts.slot_name(part.slot), cur_name, part.name]
		_detail.text = head + _item_text(item, why)
		if why == "" and not _same(cur, item):
			var after := _snapshot(_with_part(g, part.slot, item))
			_stats_title.text = "性能: 付けると(変わる所が上)"
			_stats.text = _stats_text(_snapshot(g), after, g)
		else:
			_stats_title.text = "性能: 今"
			_stats.text = _stats_text(_snapshot(g), _snapshot(g), g)
	elif _hover.has("slot"):
		var slot: String = _hover.slot
		var cur: Variant = g.part_item(slot)
		if cur is Dictionary:
			_detail.text = "[color=#8a8f99]付いている[/color]\n" + _item_text(cur, "") + \
				"\n[color=#8a8f99]クリックで候補を絞り込み / 右クリック or 持ち物欄へドラッグで外す[/color]"
			_stats_title.text = "性能: 今"
			_stats.text = _stats_text(_snapshot(g), _snapshot(g), g)
		else:
			_detail.text = "[b]%s[/b]: 空き\n[color=#8a8f99]クリックで、持ち物をこの枠の物だけに絞り込み[/color]" % GunParts.slot_name(slot)
			_stats_title.text = "性能: 今"
			_stats.text = _stats_text(_snapshot(g), _snapshot(g), g)
	else:
		_detail.text = "[b]%s[/b]  %s\n[color=#a8b0bf]%s[/color]\n\n[color=#8a8f99]持ち物を指すと、付けたときの性能の変化が出る[/color]" % [
			g.display_name(), "%s Lv%d" % [GunInstance.RARITY_NAMES[g.rarity], g.level], GunParts.CORE_NOTES.get(g.type.core_id, "")]
		_stats_title.text = "性能: 今(開いた時からの変化)"
		_stats.text = _stats_text(_before, _snapshot(g), g)
	for slot in _cards:
		var c: PartWidgets.SlotCard = _cards[slot]
		var glow: bool = slot == glow_slot
		if c.glow != glow:
			c.glow = glow
			c.queue_redraw()


func _item_text(item: Dictionary, why: String) -> String:
	var part := GunParts.get_part(item.id)
	var roll := PartRoll.make(item.id, int(item.seed))
	var rc := PartWidgets.rarity_color(item).to_html(false)
	var core := "共通" if part.core == "" else "%s専用" % GunParts.CORE_NAMES.get(part.core, part.core)
	var t := "[color=#%s][b]%s[/b][/color]   [color=#%s]%s[/color]\n" % [rc, part.name, PartWidgets.slot_color(part.slot).to_html(false),
		GunParts.slot_name(part.slot)]
	t += "[color=#a8b0bf]%s ・ %s ・ %s[/color]\n" % [core, GunParts.ROLE_NAMES[part.role], PartRoll.headline(roll)]
	t += "%s\n" % part.desc
	var lines := PackedStringArray()
	for l in PartRoll.stat_lines(roll):
		lines.append("[color=%s]%s[/color]" % ["#8cff99" if l[1] else "#ff8c80", l[0]])
	t += "[font_size=13]%s[/font_size]" % "   ".join(lines)
	if why != "":
		t += "\n[color=#ff9a80]付けられない: %s[/color]" % why
	else:
		var g := _player.holder.gun()
		var cur: Variant = g.part_item(part.slot)
		if cur is Dictionary and not _same(cur, item):
			t += "\n[color=#8a8f99]付けると、今付いている物は持ち物へ戻る[/color]"
	return t


## 付けたときの主な変化(変わり幅の大きい順に3つ)[[文字, 良いか]]。候補行に出す
func _diff_pairs(item: Dictionary) -> Array:
	var g := _player.holder.gun()
	var part := GunParts.get_part(item.id)
	if g == null or part.is_empty() or _same(g.part_item(part.slot), item):
		return [["付いている", true]] if g and _same(g.part_item(part.slot), item) else []
	var a := _snapshot(g)
	var b := _snapshot(_with_part(g, part.slot, item))
	var out: Array = []
	for m in METRICS:
		var key: String = m[1]
		var va: float = a[key]
		var vb: float = b[key]
		if m[3] % va == m[3] % vb:
			continue
		var better: bool = (vb > va) == m[2]
		var txt := ""
		var mag := 0.0
		if key == "move":
			txt = "移動 %+.0fpt" % (vb - va)
			mag = absf(vb - va) / 100.0
		elif absf(va) < 0.001:
			txt = "%s %s" % [String(m[0]).get_slice(" ", 0), m[3] % vb]
			mag = 1.0
		else:
			var pct := (vb - va) / absf(va) * 100.0
			txt = "%s %+.0f%%" % [String(m[0]).get_slice(" ", 0), pct]
			mag = absf(pct) / 100.0
		out.append([txt, better, mag])
	out.sort_custom(func(x, y): return x[2] > y[2])
	return out.slice(0, 3)


## 枠を1つ差し替えた銃の写し(性能を比べるだけ。モデルは作らない)
static func _with_part(g: GunInstance, slot: String, item: Variant) -> GunInstance:
	var c := GunInstance.new()
	c.type = g.type
	c.seed_value = g.seed_value
	c.level = g.level
	c.rarity = g.rarity
	c.base = g.base
	c.parts = g.parts.duplicate()
	c.part_seeds = g.part_seeds.duplicate()
	c.set_part(slot, item)
	c.recompute()
	return c


# ======================= 枠の札から模型への線 =======================

func _draw_lines() -> void:
	var any_hot := false
	for slot in _cards:
		var c: PartWidgets.SlotCard = _cards[slot]
		any_hot = any_hot or c.glow or c.hovered
	for slot in _cards:
		var c: PartWidgets.SlotCard = _cards[slot]
		if not c.visible or c.blocked != "":
			continue
		var a: Variant = _preview.anchor(slot)
		if a == null:
			continue
		var p: Vector2 = _preview.position + (a as Vector2)
		var r := Rect2(c.position, c.size)
		# 札の辺のうち、部品に近い所から引く
		var from := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
		var col := PartWidgets.slot_color(slot)
		var hot := c.glow or c.hovered or c.selected
		col.a = 1.0 if hot else (0.12 if any_hot else 0.45)
		_lines.draw_line(from, p, col, 2.5 if hot else 1.5, true)
		_lines.draw_circle(p, 5.0 if hot else 3.5, col)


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
	["射程 (m)", "range", true, "%.0f"],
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
		"range": g.bullet_speed * g.bullet_life,
		"pierce": g.pierce,
		"weight": g.weight,
		"move": (GunInstance.speed_multiplier(g.weight) - 1.0) * 100.0,
	}


## 性能の表。before → now で変わった所を緑(良い) / 赤(悪い)で出す
func _stats_text(before: Dictionary, now: Dictionary, g: GunInstance) -> String:
	var changed := ""
	var same := ""
	for m in METRICS:
		var key: String = m[1]
		var v: float = now[key]
		var b: float = before.get(key, v)
		var vs: String = m[3] % v
		var bs: String = m[3] % b
		var diff := ""
		# 表示の桁で同じなら変化なし(丸めで 20 → 20 -2% のようにならないように)
		if vs != bs:
			var better: bool = (v > b) == m[2]
			var amount := ""
			if key == "move":
				amount = " %+.0fpt" % (v - b)   # もともと % の値なので差はポイントで
			elif absf(b) >= 0.001:
				amount = " %+.0f%%" % ((v - b) / absf(b) * 100.0)
			diff = "[color=%s]%s%s[/color]" % ["#7dff8a" if better else "#ff7d7d", "▲" if better else "▼", amount]
			changed += "[cell][color=#a8b0bf]%s[/color]   [/cell][cell][color=#8a8f99]%s →[/color] [b]%s[/b]   [/cell][cell]%s[/cell]" % [
				m[0], bs, vs, diff]
		else:
			same += "[cell][color=#a8b0bf]%s[/color]   [/cell][cell][b]%s[/b]   [/cell][cell][/cell]" % [m[0], vs]
	var t := "[table=3]" + changed + same + "[/table]"
	var src: GunInstance = now.get("_gun", g)
	var extra := PackedStringArray()
	if src.spinup > 0.0:
		extra.append("撃ち始めは遅く、%.1f秒で全速" % src.spinup)
	if src.ammo_per_shot > 1:
		extra.append("1回で%d発使う" % src.ammo_per_shot)
	if src.speedloaders_max > 0:
		extra.append("スピードローダー %d回(リロード ×%.1f)" % [src.speedloaders_max, src.speedload_mult])
	if src.melee == "bayonet":
		extra.append("V: 銃剣 %.0f ダメージ、踏み込み" % src.melee_damage)
	elif src.melee == "drill":
		extra.append("V: ドリル %.0f/秒(弾切れ中は ×%.0f)" % [src.melee_damage * src.melee_rate, src.empty_melee_mult])
	if not extra.is_empty():
		t += "\n[color=#ffd27d]" + "\n".join(extra) + "[/color]"
	return t
