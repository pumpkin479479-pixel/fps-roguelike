extends Node
## 付け替え画面(PartsPanel)の付け外しを確かめる(--headless で動く)。
##   godot --headless --path . res://tests/panel_check.tscn
## 持ち物から付ける → 持ち物から減る / 前の物は戻る、外す → 戻る、別コア専用は付かない、絞り込み。

var _fail := 0


func _ready() -> void:
	var r: Node3D = load("res://scenes/armory.tscn").instantiate()
	add_child(r)
	await get_tree().process_frame
	r.set("unlimited", false)
	var inv: Array = r.get("inventory")
	inv.append({"id": "sp_drum", "seed": 11})
	inv.append({"id": "sp_longmag", "seed": 23})
	inv.append({"id": "hd_hunter", "seed": 35})
	inv.append({"id": "muzzle_supp", "seed": 47})
	var panel: PartsPanel = r.find_children("*", "PartsPanel", true, false)[0]
	var player: Player = get_tree().get_first_node_in_group("player")
	player.holder.switch_to(0)
	await get_tree().process_frame
	var g := player.holder.gun()
	_check("1丁目はスパロウ", g.type.core_id == "sparrow")
	panel.toggle()
	await get_tree().process_frame
	_check("最初は付く物だけ: ハウンド専用は出ない (%d)" % _tiles(panel), _tiles(panel) == 3)
	panel.set("_only_fit", false)
	panel.call("_rebuild_inventory")
	_check("チェックを外すと持ち物が4マス", _tiles(panel) == 4)
	_check("4個とも NEW", _tiles(panel, true) == 4)

	panel.call("_equip_item", {"id": "sp_drum", "seed": 11})
	_check("ドラムを付けた", g.parts.get("mag") == "sp_drum" and int(g.part_seeds.mag) == 11)
	_check("持ち物から減る (%d)" % inv.size(), inv.size() == 3)
	_check("装弾数が増えた (%d)" % g.magazine, g.magazine > 20)
	panel.call("_equip_item", {"id": "sp_longmag", "seed": 23})
	_check("ロングマガジンに替えるとドラムが戻る", g.parts.get("mag") == "sp_longmag" and _has(inv, "sp_drum", 11) and inv.size() == 3)

	panel.call("_equip_item", {"id": "hd_hunter", "seed": 35})
	_check("ハウンド専用はスパロウに付かない", not g.parts.has("barrel") and _has(inv, "hd_hunter", 35))
	_check("理由が出る", String(panel.call("_fit_reason", {"id": "hd_hunter", "seed": 35})).contains("専用"))

	panel.call("_equip_item", {"id": "muzzle_supp", "seed": 47})
	_check("サイレンサーが付く", g.parts.get("muzzle") == "muzzle_supp")
	panel.call("_unequip", "muzzle")
	_check("外すと持ち物に戻る", not g.parts.has("muzzle") and _has(inv, "muzzle_supp", 47))

	panel.call("_set_filter", "barrel")
	await get_tree().process_frame
	_check("銃身で絞り込むと1マス", _tiles(panel) == 1)
	panel.call("_set_filter", "")
	panel.set("_only_fit", true)
	panel.call("_rebuild_inventory")
	_check("この銃に付く物だけ: ハウンド専用が消える (%d)" % _tiles(panel), _tiles(panel) == 2)

	panel.call("_hover_item", {"id": "sp_drum", "seed": 11})
	var stats: RichTextLabel = panel.get("_stats")
	_check("指すと付けた後の性能が出る", stats.text.contains("→"))

	panel.call("_strip_all")
	_check("全部外すと4個に戻る", inv.size() == 4 and g.parts.is_empty())
	panel.toggle()
	panel.toggle()
	await get_tree().process_frame
	_check("閉じて開き直すと NEW は消える", _tiles(panel, true) == 0)
	_check("閉じても「付く物だけ」はそのまま", panel.get("_only_fit") == true)
	print("[panel] 失敗 %d 件" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _tiles(panel: PartsPanel, only_new := false) -> int:
	var grid: GridContainer = panel.get("_grid")
	var n := 0
	for t in grid.get_children():
		if t.is_queued_for_deletion():
			continue
		if not only_new or t.is_new:
			n += 1
	return n


func _has(inv: Array, id: String, s: int) -> bool:
	for it in inv:
		if it.id == id and int(it.seed) == s:
			return true
	return false


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", what])
	if not ok:
		_fail += 1
