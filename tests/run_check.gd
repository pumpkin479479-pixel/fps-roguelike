extends Node
## ランを確かめる(--headless で動く)。
##   godot --headless --path . res://tests/run_check.tscn
## 同じ seed なら同じ部屋 → 部屋に入ると敵が出る → 全滅で扉が開き報酬が3つ → 1つ拾うと残りが消える
## → 戦闘中は付け替え画面が開かない → 最後の部屋のあと出口 → 結果が残る。倒れたときも結果が残る。

var _fail := 0


func _ready() -> void:
	# 同じ seed なら同じ設計図
	var a := RunState.new()
	a.seed_value = 42
	a.loadout = [{"type": "sparrow", "seed": 1, "parts": {}}]
	var b := RunState.from_dict(a.to_dict())
	_check("同じ seed で同じ部屋", str(a.plan_room(2)) == str(b.plan_room(2)) and str(a.roll_rewards(1)) == str(b.roll_rewards(1)))
	_check("スパロウだけならハウンド専用パーツは出ない",
		a.part_pool().all(func(id): return GunParts.get_part(id).core != "hound"))

	RunState.start(7, [{"type": "sparrow", "seed": 1, "parts": {}}, {"type": "hound", "seed": 2, "parts": {}}])
	var r: Node3D = load("res://scenes/run.tscn").instantiate()
	add_child(r)
	await get_tree().physics_frame
	var st: RunState = r.state
	var player: Player = r.get("_player")
	_check("銃を2丁持っている", player.holder.slots.size() == 2)
	_check("最初は敵がいない", _hostiles() == 0)

	for k in st.room_count():
		var ez: float = r.get("_entry_z")[k]
		player.global_position = Vector3(0, 0.1, ez - 4.0)
		await _frames(3)
		_check("部屋 %d: 敵が出る (%d 体)" % [k + 1, _hostiles()], _hostiles() > 0)
		_check("部屋 %d: 戦闘中は付け替え不可" % (k + 1), r.call("panel_lock_reason") != "")
		for e in get_tree().get_nodes_in_group("enemies"):
			e.call("take_damage", 99999.0)
		await _frames(3)
		_check("部屋 %d: 全滅でクリア" % (k + 1), st.phase == RunState.Phase.CLEARED and r.call("panel_lock_reason") == "")
		var rewards := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "reward%d" % k)
		_check("部屋 %d: 報酬が3つ" % (k + 1), rewards.size() == 3)
		if k < st.room_count() - 1:
			_check("部屋 %d: 次の扉が開く" % (k + 1), not r.get("_doors").has(k + 1))
		var before := st.picked.size()
		r.call("pick", rewards[0])
		await _frames(2)
		var left := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "reward%d" % k)
		_check("部屋 %d: 1つ拾うと残りは消える" % (k + 1), left.is_empty() and st.picked.size() == before + 1)

	_check("撃破数を数えている (%d)" % st.kills, st.kills >= 16)
	# 落ちたパーツ(重装は必ず落とす)
	var drops := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "")
	_check("敵がパーツを落とす (%d 個)" % drops.size(), drops.size() >= 3)

	# 在庫のパーツを付け替え画面と同じ手順で付ける
	var inv: Dictionary = r.get("inventory")
	_check("在庫は RunState と同じもの", inv == st.inventory and not inv.is_empty())

	# 出口
	var portal: Node3D = r.get("_portal")
	_check("出口が出る", portal != null)
	player.global_position = portal.global_position + Vector3(0, 0.1, 0)
	await _frames(2)
	_check("出口でランが終わる", RunState.current == null and RunState.last_result.get("result") == "clear")
	print(RunHud.summary(RunState.last_result))
	r.queue_free()
	await _frames(2)

	# 倒れたとき
	RunState.start(8, [{"type": "hound", "seed": 3, "parts": {}}])
	r = load("res://scenes/run.tscn").instantiate()
	add_child(r)
	await get_tree().physics_frame
	player = r.get("_player")
	player.take_bullet_hit(1000.0)
	await _frames(1)
	_check("倒れるとランが終わる", RunState.last_result.get("result") == "dead" and player.hp <= 0.0)
	r.set("_end_t", 0.0)   # 拠点へ戻るのを待たない
	r.queue_free()

	print("[run] 失敗 %d 件" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _hostiles() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e as Enemy).kind != Enemy.Kind.DUMMY and not e.is_queued_for_deletion() and not e.dead:
			n += 1
	return n


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", what])
	if not ok:
		_fail += 1
