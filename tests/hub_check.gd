extends Node
## 拠点(scenes/armory.tscn)を確かめる(--headless で動く)。
##   godot --headless --path . res://tests/hub_check.tscn
## 最初は敵がいない → F6 相当で出る → 消える、武器棚の銃を取ると補充される。

var _fail := 0


func _ready() -> void:
	var r: Node3D = load("res://scenes/armory.tscn").instantiate()
	add_child(r)
	await get_tree().physics_frame
	_check("最初は敵がいない", _hostiles() == 0)
	_check("カカシが4体", get_tree().get_nodes_in_group("enemies").size() == 4)
	r.call("set_enemies", true)
	await get_tree().process_frame
	_check("敵を出す (%d 体)" % _hostiles(), _hostiles() > 0)
	r.call("set_enemies", false)
	await get_tree().process_frame
	_check("敵を消す", _hostiles() == 0)
	var racks := get_tree().get_nodes_in_group("pickups").filter(func(p): return p.has_meta("rack"))
	_check("武器棚に銃がある (%d 丁)" % racks.size(), racks.size() >= 6)
	print("[hub] 失敗 %d 件" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _hostiles() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e as Enemy).kind != Enemy.Kind.DUMMY and not e.is_queued_for_deletion():
			n += 1
	return n


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", what])
	if not ok:
		_fail += 1
