extends Node
## パーツの性能抽選(PartRoll)と見た目の伸び縮み(PartShape)を確かめる(--headless で動く)。
##   godot --headless --path . res://tests/roll_check.tscn

var _fail := 0


func _ready() -> void:
	# 同じ seed なら同じ結果
	_check("同じ seed で同じ抽選", str(PartRoll.make("hd_hunter", 123)) == str(PartRoll.make("hd_hunter", 123)))
	_check("seed 0 は標準品", PartRoll.make("hd_hunter", 0).mods == GunParts.get_part("hd_hunter").mods)

	# 分布: レア度の割合、癖付きの割合、レア度ごとの平均の出来
	var n := 4000
	var count := [0, 0, 0, 0]
	var score := [0.0, 0.0, 0.0, 0.0]
	var quirks := 0
	var min_len := 9.0
	var max_len := 0.0
	var mixed := 0   # 良い性能と悪い性能が混ざっている
	for k in n:
		var r := PartRoll.make("hd_hunter", k * 7919 + 1)
		count[r.rarity] += 1
		score[r.rarity] += r.score
		if r.quirk:
			quirks += 1
		min_len = minf(min_len, r.length)
		max_len = maxf(max_len, r.length)
		var pos := false
		var neg := false
		for s in r.q:
			pos = pos or r.q[s] > 0.1
			neg = neg or r.q[s] < -0.1
		if pos and neg:
			mixed += 1
	for k in 4:
		score[k] /= maxf(count[k], 1)
	print("  レア度 %s  平均の出来 %s  癖付き %d%%  一部だけ良い %d%%  長さ %.2f〜%.2f" % [str(count),
		str(score.map(func(v): return snappedf(v, 0.01))), quirks * 100 / n, mixed * 100 / n, min_len, max_len])
	_check("レア度が高いほど平均が良い", score[0] < score[1] and score[1] < score[2] and score[2] < score[3])
	_check("レジェンドは 1〜6%", count[3] > n * 0.01 and count[3] < n * 0.06)
	_check("同じレア度でも幅がある", _range_of("hd_hunter", 1) > 0.25)
	_check("癖付きが 15〜35%", quirks > n * 0.15 and quirks < n * 0.35)
	_check("長さが変わる", min_len < 0.9 and max_len > 1.15)
	_check("報酬用: 指定のレア度以上が出る", PartRoll.make("sp_drum", PartRoll.seed_at_least("sp_drum", 5, 2)).rarity >= 2)

	# 見本を数個
	for k in 6:
		var r := PartRoll.make("sp_long", k * 31 + 3)
		var lines := PackedStringArray()
		for l in PartRoll.stat_lines(r):
			lines.append(l[0])
		print("  ロングスライド #%d  %s  長さ %.2f  | %s" % [k, PartRoll.headline(r), r.length, " / ".join(lines)])

	# 見た目: 長い銃身ほど銃口が前へ。付け替えて戻すと元の大きさ
	var t := GunLibrary.find("hound")
	var g := GunInstance.roll(t, 1)
	g.parts.clear()
	g.part_seeds.clear()
	var view := GunVisual.build_instance(g)
	add_child(view)
	var long_seed := _seed_with_length("hd_hunter", 1.2, true)
	var short_seed := _seed_with_length("hd_hunter", 0.88, false)
	var tips := []
	for sd in [short_seed, 0, long_seed]:
		g.set_part("barrel", {"id": "hd_hunter", "seed": sd})
		g.set_part("muzzle", {"id": "muzzle_supp", "seed": 0})
		g.recompute()
		GunParts.apply_visual(view, g)
		var tip := GunParts.find_active(view, "tip")
		tips.append(view.to_local(tip.global_position).z if tip else 0.0)
	print("  銃口の z (短い / 標準 / 長い): %s" % str(tips.map(func(v): return snappedf(v, 0.001))))
	_check("長い銃身ほど銃口が前(-z)", tips[0] > tips[1] and tips[1] > tips[2])
	var muzzle_node := _visible("muzzle_C", view)
	_check("先に付くマズルは引き伸ばされない", muzzle_node != null and absf(muzzle_node.global_transform.basis.get_scale().z - muzzle_node.global_transform.basis.get_scale().x) < 0.01)
	g.set_part("barrel", "")
	g.recompute()
	GunParts.apply_visual(view, g)
	var b := _visible("barrel_B", view)
	_check("外すと元の大きさ", b == null or b.scale.is_equal_approx(Vector3.ONE))

	print("[roll] 失敗 %d 件" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _range_of(id: String, rarity: int) -> float:
	var lo := 9.0
	var hi := -9.0
	for k in 3000:
		var r := PartRoll.make(id, k * 104729 + 11)
		if r.rarity == rarity:
			lo = minf(lo, r.score)
			hi = maxf(hi, r.score)
	return hi - lo


func _seed_with_length(id: String, target: float, longer: bool) -> int:
	for k in 5000:
		var s := k * 13 + 5
		var l: float = PartRoll.make(id, s).length
		if (longer and l >= target) or (not longer and l <= target):
			return s
	return 1


func _visible(prefix: String, root: Node) -> Node3D:
	for n in root.find_children(prefix + "*", "Node3D", true, false):
		if GunParts._visible_chain(n, root) and GunParts._base(String(n.name)) == prefix:
			return n
	return null


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", what])
	if not ok:
		_fail += 1
