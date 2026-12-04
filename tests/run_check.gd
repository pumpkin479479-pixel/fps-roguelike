extends Node
## ランを確かめる(--headless で動く)。
##   godot --headless --path . res://tests/run_check.tscn
## ステージの設計図(同じ seed で同じ、区画が重ならない、つながっている、中ボスとボスがいる)を何本も確かめ、
## 1本を通しで進める: 区画に入ると敵、宝箱、置いてある銃の分解、中ボス・ボスの報酬3択、出口、倒れたとき。

var _fail := 0


func _ready() -> void:
	# 設計図をいくつもの seed で
	var bad := 0
	var chests := 0
	var guns := 0
	var length := 0.0
	for s in 200:
		var plan := StagePlan.make(s * 7 + 1)
		if str(plan) != str(StagePlan.make(s * 7 + 1)):
			bad += 1
			print("  seed %d: 同じ seed で違う" % s)
		for i in plan.size():
			var a: Array = plan[i].rect
			for j in range(i + 1, plan.size()):
				var b: Array = plan[j].rect
				if a[0] < b[2] - 0.5 and a[2] > b[0] + 0.5 and a[1] < b[3] - 0.5 and a[3] > b[1] + 0.5:
					bad += 1
					print("  seed %d: 区画 %d と %d が重なる" % [s, i, j])
			if i > 0:
				# 前の区画との開口が、両方の区画の辺の上にある
				var op: Array = plan[i].openings[0]
				var p := StagePlan.opening_pos(plan[i], op)
				var prev_ok := false
				for pop in plan[i - 1].openings:
					if StagePlan.opening_pos(plan[i - 1], pop).distance_to(p) < 0.01:
						prev_ok = true
				if not prev_ok:
					bad += 1
					print("  seed %d: 区画 %d の開口が前とずれる" % [s, i])
			if plan[i].chest != null:
				chests += 1
			guns += plan[i].guns.size()
			length += StagePlan.center(plan[i]).distance_to(StagePlan.center(plan[maxi(i - 1, 0)]))
		var bosses := plan.filter(func(g): return g.boss != "").map(func(g): return g.boss)
		if bosses != ["mid", "boss"]:
			bad += 1
	print("  200 本: 宝箱 平均 %.1f 個、置いてある銃 平均 %.1f 丁、道のり 平均 %.0f m" % [chests / 200.0, guns / 200.0, length / 200.0])
	_check("設計図: 同じ seed で同じ・重ならない・つながる・中ボスとボス", bad == 0)

	RunState.start(11, [{"type": "sparrow", "seed": 1, "parts": {}}, {"type": "hound", "seed": 2, "parts": {}}])
	var r: Node3D = load("res://scenes/run.tscn").instantiate()
	add_child(r)
	await get_tree().physics_frame
	var st: RunState = r.state
	var plan: Array = st.plan()
	var player: Player = r.get("_player")
	_check("銃を2丁持っている", player.holder.slots.size() == 2)
	_check("最初は敵がいない", _hostiles() == 0)
	_check("付け替えできる", r.call("panel_lock_reason") == "")

	var opened := 0
	var dismantled := 0
	for k in range(1, plan.size()):
		var seg: Dictionary = plan[k]
		player.global_position = StagePlan.center(seg) + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		await _frames(3)
		if not seg.enemies.is_empty():
			if _hostiles() == 0:
				_check("区画 %d (%s): 敵が出る" % [k, seg.type], false)
			if r.call("panel_lock_reason") == "":
				_check("区画 %d: 敵がいる間は付け替え不可" % k, false)
		# 宝箱
		if r.get("_chests").has(k):
			var before := st.picked.size()
			r.call("open_chest", k)
			await _frames(1)
			var drops := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "")
			if drops.is_empty():
				_check("区画 %d: 宝箱からパーツ" % k, false)
			else:
				var best: PartPickup = drops[-1]
				_check("区画 %d: 宝箱はレア以上 (%s)" % [k, PartRoll.headline(best.roll())], int(best.roll().rarity) >= 1)
				r.call("pick", best)
				opened += 1
			_check("宝箱は1回だけ", (r.call("open_chest", k) == null) or st.chests_opened.count(k) == 1)
			if st.picked.size() != before + 1:
				_check("区画 %d: 宝箱のパーツを拾えた" % k, false)
		# 置いてある銃を分解
		for gp in get_tree().get_nodes_in_group("pickups"):
			if (gp as GunPickup).gun.type.core_id != "" and gp.global_position.distance_to(StagePlan.center(seg)) < 40.0:
				var before := st.inventory.size()
				r.call("dismantle", gp)
				dismantled += 1
				_check("区画 %d: 置いてある銃を分解してパーツ" % k, st.inventory.size() == before + 1)
				break
		# 全滅させる
		for e in get_tree().get_nodes_in_group("enemies"):
			if not e.is_queued_for_deletion():
				e.call("take_damage", 1e7)
		await _frames(3)
		if seg.boss != "":
			var rewards := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "reward%d" % k)
			var min_r: int = RunState.REWARD_MIN_RARITY[seg.boss]
			_check("%s: 報酬が3つ、レア度 %d 以上" % [seg.boss, min_r],
				rewards.size() == 3 and rewards.all(func(p): return int(p.roll().rarity) >= min_r))
			if not rewards.is_empty():
				r.call("pick", rewards[0])
				await _frames(2)
				var left := get_tree().get_nodes_in_group("part_pickups").filter(func(p): return p.group == "reward%d" % k)
				_check("%s: 1つ拾うと残りは消える" % seg.boss, left.is_empty())
	_check("全部の区画に入った", st.entered.size() == plan.size() - 1 or st.entered.size() == plan.size())
	_check("敵を倒しきると付け替えできる", r.call("panel_lock_reason") == "")
	_check("中ボスとボスを倒した", st.bosses == ["mid", "boss"])
	print("  宝箱 %d 個、分解 %d 丁、撃破 %d、在庫 %d" % [opened, dismantled, st.kills, st.inventory.size()])
	_check("在庫は RunState と同じもの", r.get("inventory") == st.inventory and not st.inventory.is_empty())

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
	r.set("_end_t", 999.0)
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
