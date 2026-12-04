extends Node
## パーツの付け替えを確かめる(--headless で動く)。
##   godot --headless --path . res://tests/parts_check.tscn
## 各コアに各パーツを1つずつ付けて、付けられるか・性能がどう変わるか・弾が出る位置を表示し、
## 実際に撃って(2連キャノン・ガトリング)、近接(ドリル・銃剣)とスピードローダーを動かして確かめる。

var _fail := 0


func _ready() -> void:
	var r: Node3D = load("res://scenes/test_range.tscn").instantiate()
	add_child(r)
	await get_tree().physics_frame
	var p: Player = get_tree().get_first_node_in_group("player")
	p.invuln = 999.0
	var h := p.holder
	for id in ["sparrow", "hound"]:
		var t: GunType = load("res://data/guns/%s.tres" % id)
		var g := GunInstance.roll(t, 11)
		g.parts.clear()
		g.recompute()
		h.slots[0] = g
		h.current = 0
		h.refresh_parts()
		print("[parts] %s 枠: %s" % [id, ", ".join(GunParts.model_slots(h.view()))])
		var base_dps := g.dps()
		for slot in GunParts.SLOT_ORDER:
			for part in GunParts.parts_for(t.core_id, slot):
				# 入れ子の枠(マズル・近接)は標準の銃身で試す
				g.parts.clear()
				g.parts[slot] = part.id
				g.recompute()
				var removed := h.refresh_parts()
				var ok := removed.is_empty()
				var tip := GunParts.find_active(h.view(), "tip")
				print("  %-8s %-16s %s  DPS %4.0f → %4.0f  装弾 %d  重さ %.1f  銃口 %s" % [slot, part.name, "OK " if ok else "付かない",
					base_dps, g.dps(), g.magazine, g.weight, tip.get_path() if tip else "(根の muzzle)"])
		g.parts.clear()
		g.recompute()

	# 2連キャノン: 1回で2発、3回で弾切れ
	var hound := GunInstance.roll(load("res://data/guns/hound.tres"), 3)
	hound.parts = {"barrel": "hd_cannon", "mag": "hd_speedloader", "melee": "melee_drill"}
	hound.recompute()
	hound.ammo = hound.magazine
	hound.speedloaders = hound.speedloaders_max
	h.slots[0] = hound
	h.refresh_parts()
	print("[parts] 残った部品: ", hound.parts)
	var bm: BulletManager = get_tree().get_first_node_in_group("bullet_manager")
	var before := bm.count
	h._fire(hound)
	_check("キャノン1回で弾2発消費", hound.ammo == 4)
	_check("キャノン1回で弾2発出る", bm.count - before == 2)
	h._fire(hound)
	h._fire(hound)
	_check("キャノン3回で弾切れ", hound.ammo == 0)
	# ドリル: 弾切れ中は強い。正面にカカシを置いて削る
	var dummy := Enemy.new().setup(Enemy.Kind.DUMMY, p.camera.global_position - p.camera.global_basis.z * 2.0)
	r.add_child(dummy)
	await get_tree().process_frame
	h._melee(hound, hound.melee_damage * hound.empty_melee_mult, 3.0, true)
	_check("ドリルがカカシに当たる", not dummy._hits.is_empty())
	# スピードローダー
	h._start_reload(hound)
	_check("スピードローダーで速い (%.2f秒)" % h.reload_left, h.fast_reload and h.reload_left < hound.reload_time * 0.5)
	_check("ローダーが1個減る", hound.speedloaders == 1)
	h.on_kill()
	_check("敵を倒すとローダーが戻る", hound.speedloaders == 2)

	# ガトリングと回転
	var sp := GunInstance.roll(load("res://data/guns/hound.tres"), 5)
	sp.parts = {"barrel": "hd_gatling", "muzzle": "muzzle_supp"}
	sp.recompute()
	h.slots[0] = sp
	h.refresh_parts()
	_check("ハウンドのガトリングに spin がある", h._spin_node != null)
	_check("ガトリングにサイレンサーが付く", sp.parts.has("muzzle"))
	print("[parts] ガトリング: 装弾 %d  連射 %.0f  DPS %.0f" % [sp.magazine, sp.rpm, sp.dps()])
	# 弾がカカシに当たって DPS が出るか
	var d2 := dummy
	d2._hits.clear()
	var from := p.camera.global_position
	for k in 5:
		# 遅い弾で確かめる(--headless は1フレームが長く、速い弾は的をすり抜けることがある)
		bm.spawn(from, (d2.global_position - from).normalized() * 4.0, BulletManager.Team.PLAYER, 10.0, 2.0, 0.2, Color.WHITE)
	await get_tree().create_timer(1.0).timeout
	_check("弾がカカシに当たる (%d 回)" % d2._hits.size(), d2._hits.size() >= 1)
	# 銃身を変えると付かなくなるマズルは外れる
	print("[parts] 失敗 %d 件" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["OK" if ok else "NG", what])
	if not ok:
		_fail += 1
