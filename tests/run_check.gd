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
	var decks := 0
	var pits := 0
	var struct_bad := 0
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
		for seg in plan:
			decks += seg.decks.size()
			pits += 1 if seg.pit != null else 0
			if seg.type == "boss" and (not seg.decks.is_empty() or seg.pit != null):
				struct_bad += 1
			# 坂の上の端は台の上(またはくぼみの縁 = 床)の高さにつながる
			for rp in seg.ramps:
				var top: Vector3 = rp[1]
				var low: Vector3 = rp[0]
				var inward := top + (top - low).normalized() * 0.6
				var want := 0.0 if low.y < 0.0 else top.y
				if absf(StagePlan.height_at(seg, inward.x, inward.z) - want) > 0.01:
					struct_bad += 1
					print("  seed %d: 坂の上が台につながらない %s" % [s, seg.type])
			# 突撃は床の上、浮く敵は床より上
			for e in seg.enemies:
				var g := StagePlan.height_at(seg, e[1].x, e[1].z)
				if e[0] == Enemy.Kind.CHARGER and absf(e[1].y - g - Enemy.CH_HEIGHT) > 0.01:
					struct_bad += 1
				elif e[0] != Enemy.Kind.CHARGER and e[1].y < g + 1.5:
					struct_bad += 1
			# 区画の中で、開口から開口まで歩いて行ける(通り道に台やくぼみが無い)
			var fp := StagePlan._footprints(seg, 0.0)
			for k in seg.openings.size() - 1:
				var a := StagePlan.opening_pos(seg, seg.openings[k])
				var b := StagePlan.opening_pos(seg, seg.openings[k + 1])
				for t in 50:
					var q := a.lerp(b, t / 49.0)
					for f in fp:
						if q.x > f[0] and q.x < f[2] and q.z > f[1] and q.z < f[3]:
							struct_bad += 1
	print("  200 本: 宝箱 平均 %.1f 個、置いてある銃 平均 %.1f 丁、道のり 平均 %.0f m、高い台 平均 %.1f、くぼみ 平均 %.1f" % [chests / 200.0, guns / 200.0, length / 200.0, decks / 200.0, pits / 200.0])
	_check("設計図: 同じ seed で同じ・重ならない・つながる・中ボスとボス", bad == 0)
	_check("高低差: 坂が台につながる・通り道をふさがない・ボスの部屋には無い・敵が床に埋まらない", struct_bad == 0 and decks > 0 and pits > 0)

	# 弾幕の向き: 高い所(ボス)から全方位に撃っても、プレイヤーとの距離でプレイヤーの高さを通る
	var from := Vector3(0, 6.0, 0)
	var target := Vector3(15, 1.0, 4)
	var flat := Vector2(target.x, target.z).length()
	var worst := 0.0
	for k in 16:
		var d := Enemy._level_dir(TAU * k / 16.0, from, target)
		var t := flat / Vector2(d.x, d.z).length()
		worst = maxf(worst, absf(from.y + d.y * t - target.y))
	_check("リング弾はプレイヤーの高さを通る (ずれ %.2f m)" % worst, worst < 0.01)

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

	# プレイヤーの当たり判定: 胸の高さで横 0.5m を通る弾は当たらない、真ん中は当たる
	var bm: BulletManager = r.get("_bm")
	var start_hp := player.hp
	var pp := player.global_position
	bm.spawn(pp + Vector3(0.5, 1.0, -4.0), Vector3(0, 0, 12), BulletManager.Team.ENEMY, 6.0, 2.0, 0.55, Color.RED)
	await _frames(40)
	_check("横 0.5m を通る弾は当たらない", player.hp == start_hp)
	bm.spawn(pp + Vector3(0.0, 1.0, -4.0), Vector3(0, 0, 12), BulletManager.Team.ENEMY, 6.0, 2.0, 0.55, Color.RED)
	await _frames(40)
	_check("真ん中の弾は当たる", player.hp < start_hp)
	# 頭の上 (1.9m) は当たらない
	var hp2 := player.hp
	bm.spawn(pp + Vector3(0.0, 1.95, -4.0), Vector3(0, 0, 12), BulletManager.Team.ENEMY, 6.0, 2.0, 0.55, Color.RED)
	await _frames(40)
	_check("頭の上をかすめる弾は当たらない", player.hp == hp2)

	# 突撃: 近づいて溜めてから殴る。床の高さに立つ
	var ch := Enemy.new().setup(Enemy.Kind.CHARGER, pp + Vector3(0, 0.9, -9))
	add_child(ch)
	var hp3 := player.hp
	var t_hit := -1.0
	for f in 240:
		await get_tree().physics_frame
		player.global_position = pp
		if player.hp < hp3 and t_hit < 0.0:
			t_hit = f / 60.0
	_check("突撃が近づいて殴る (%.1f 秒後)" % t_hit, t_hit > 0.7)
	_check("突撃は床の上に立つ (高さ %.2f)" % ch.global_position.y, absf(ch.global_position.y - 0.9) < 0.15)
	ch.queue_free()

	# 銃床殴り(近接パーツなしの V): 当たって、向こうへ押され、突撃は止まる
	await _frames(2)
	var cam := player.camera
	var fwd := -cam.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var ch2 := Enemy.new().setup(Enemy.Kind.CHARGER, pp + fwd * 1.8 + Vector3(0, 0.9, 0))
	add_child(ch2)
	await _frames(1)
	player.holder.set("_melee_cd", 0.0)
	var hits: int = player.holder.bash()
	var bash_from := ch2.global_position
	await _frames(20)
	player.global_position = pp
	var moved := (ch2.global_position - bash_from).dot(fwd)
	_check("銃床殴りが当たる (%d 体、体力 %.0f)" % [hits, ch2.hp], hits == 1 and ch2.hp <= ch2.max_hp - GunHolder.BASH_DAMAGE + 0.1)
	_check("銃床殴りで押し返す (%.1f m)" % moved, moved > 1.0)
	ch2.queue_free()
	player.hp = player.max_hp
	await _frames(2)

	var opened := 0
	var dismantled := 0
	var ramp_bad := 0
	var ramps_seen := 0
	var space := r.get_world_3d().direct_space_state
	for k in range(1, plan.size()):
		var seg: Dictionary = plan[k]
		# 坂と台: 真上から下へ線を当てると、決めた高さに床がある
		for rp in seg.ramps:
			ramps_seen += 1
			for t in 9:
				var q: Vector3 = (rp[0] as Vector3).lerp(rp[1], (t + 0.5) / 9.0)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.9, q + Vector3.DOWN * 3.0, 1))
				if hit.is_empty() or absf(hit.position.y - q.y) > 0.25:
					ramp_bad += 1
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
			if (gp as GunPickup).gun.type.core_id != "" and gp.global_position.distance_to(StagePlan.center(seg)) < 45.0:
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
	_check("坂の上を歩ける(上面に沿って床がある)", ramp_bad == 0 and ramps_seen > 0)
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
