extends Node
## マルチの確認テスト。同じ PC で 2 つ起動して、ホストと参加者がそれぞれ確かめる(--headless で動く)。
##   sh tests/net_check.sh
## (中身: godot --headless --path . res://scenes/armory.tscn -- --host --net-test=host
##        godot --headless --path . res://scenes/armory.tscn -- --join=127.0.0.1 --net-test=client)
## 確かめること: つながる → ホストの出撃で一緒にランへ → 互いの分身が動く → 敵の写しが出る・敵弾が届く →
## 参加者のダメージで敵が倒れる → 落ちたパーツ・置いてある銃の取り合い → ホストがランを終えると全員終わる

var role := "host"
var _fail := 0
var _inbox: Array = []


func _ready() -> void:
	Net.test_msg.connect(func(_f, a): _inbox.append(a))
	await get_tree().create_timer(0.5).timeout
	match role:
		"host": await _host()
		"client": await _client()
		"late_host": await _late_host()
		"late_client": await _late_client()
	print("[net_check %s] 失敗 %d 件" % [role, _fail])
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(1 if _fail > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print("  [%s] %s: %s" % ["OK" if ok else "NG", role, what])
	if not ok:
		_fail += 1


## cond が true になるまで待つ(最大 sec 秒)
func _until(cond: Callable, sec := 10.0) -> bool:
	var t := 0.0
	while not cond.call():
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if t > sec:
			return false
	return true


## 相手からの合図 name を待つ。届いた引数を返す
func _wait_msg(name: String, sec := 20.0) -> Array:
	var got: Array = []  # ラムダからは中身の書き換えだけが外に見える
	var ok := await _until(func():
		for m in _inbox:
			if m[0] == name:
				got.append_array(m)
				_inbox.erase(m)
				return true
		return false, sec)
	if not ok:
		_check(false, "合図 %s が来ない" % name)
	return got


func _say(args: Array) -> void:
	Net.send_all("test", args)


func _level() -> Node:
	var s := get_tree().current_scene
	return s if s and s.get("sync") != null else null


# ======================= ホスト =======================

func _host() -> void:
	_check(await _until(func(): return Net.names.size() == 2, 20.0), "参加者がつながる")
	await get_tree().create_timer(0.5).timeout
	get_tree().current_scene.start_run(7)
	_check(await _until(func(): return _level() != null), "ランに出る")
	var lv := _level()
	_check(await _until(func(): return lv.sync.avatars.size() == 1), "参加者の分身が出る")
	# 区画 1 に入って敵を出す
	var c: Vector3 = StagePlan.center(lv._plan[1])
	lv._player.global_position = c + Vector3(0, 0.5, 0)
	_check(await _until(func(): return lv._alive.has(1)), "区画 1 で敵が出る")
	var n: int = (lv._alive[1] as Array).size()
	_say(["enemies", n])
	# 参加者のダメージで1体倒れる
	_check(await _until(func(): return lv.state.kills >= 1, 8.0), "参加者のダメージで敵が倒れる(ホストの撃破数)")
	# 参加者が動いた位置が分身に届く
	var m := await _wait_msg("moved")
	if not m.is_empty():
		var av: RemotePlayer = lv.sync.avatars.values()[0]
		_check(await _until(func(): return av.global_position.distance_to(m[1]) < 0.3, 3.0), "参加者の移動が分身に届く")
	# パーツを参加者の足元に落とす → 参加者が取る
	lv.sync.spawn_part({"id": "hd_cannon", "seed": 12345}, m[1] if not m.is_empty() else c)
	await _wait_msg("picked")
	_check(lv.sync._find("part_pickups", "p1") == null, "参加者が取ったパーツはホストの画面から消える")
	var gm := await _wait_msg("gun_taken")
	_check(not gm.is_empty() and lv.sync._find("pickups", gm[1]) == null and lv.sync._find("pickups", "d1") != null,
		"参加者が拾った銃が消え、捨てた銃が床に出る")
	await get_tree().create_timer(0.3).timeout
	lv._end_run("clear")
	await _wait_msg("ended")
	_check(await _until(func(): return get_tree().current_scene and get_tree().current_scene.get("hub") == true, 8.0), "拠点に戻る")


# ======================= 参加者 =======================

func _client() -> void:
	_check(await _until(func(): return Net.online(), 20.0), "ホストにつながる")
	_check(await _until(func(): return _level() != null, 20.0), "ホストの出撃で一緒にランへ出る")
	var lv := _level()
	_check(lv.state.seed_value == 7, "同じ seed のステージ")
	_check(await _until(func(): return lv.sync.avatars.size() == 1), "ホストの分身が出る")
	var m := await _wait_msg("enemies")
	var want: int = m[1] if not m.is_empty() else -1
	_check(await _until(func(): return lv.sync.puppet_count() == want), "敵の写しが %d 体出る" % want)
	_check(await _until(func(): return lv._bm.count > 0, 6.0), "敵の弾が届く")
	_check(lv.panel_lock_reason() != "", "敵がいる間は付け替えできない(参加者でも)")
	# 写しを撃つ(ダメージはホストへ)
	var target: Enemy = lv.sync.puppets.values()[0]
	var tid := target.net_id
	target.take_damage(99999.0)
	_check(await _until(func(): return not lv.sync.puppets.has(tid), 5.0), "倒した敵の写しが消える")
	_check(await _until(func(): return lv.state.kills >= 1, 3.0), "撃破数が共有される")
	# 動く
	var to: Vector3 = StagePlan.center(lv._plan[0]) + Vector3(3, 0.2, 2)
	lv._player.global_position = to
	await get_tree().create_timer(0.3).timeout
	_say(["moved", lv._player.global_position])
	# 足元にパーツが落ちてくる → 拾う
	var inv0: int = lv.state.inventory.size()
	_check(await _until(func(): return lv.sync._find("part_pickups", "p1") != null, 5.0), "ホストが落としたパーツが見える")
	var pp: Node = lv.sync._find("part_pickups", "p1")
	if pp:
		lv.sync.request_item(pp)
		_check(await _until(func(): return lv.state.inventory.size() == inv0 + 1, 3.0), "パーツを拾うと自分の在庫に入る")
	_say(["picked"])
	# 置いてある銃を拾う(今持っている銃は床へ)
	var gp: Node = null
	for n in get_tree().get_nodes_in_group("pickups"):
		if str(n.get_meta("net_id", "")).begins_with("s"):
			gp = n
			break
	_check(gp != null, "置いてある銃に番号が付いている")
	var gid: String = str(gp.get_meta("net_id")) if gp else ""
	if gp:
		var gname: String = gp.gun.display_name()
		lv.sync.request_gun(gp, "take")
		_check(await _until(func(): return lv._player.holder.gun().display_name() == gname, 3.0), "置いてある銃を拾える")
		_check(await _until(func(): return lv.sync._find("pickups", "d1") != null, 3.0), "捨てた銃が床に出る(ホストが番号を付ける)")
	_say(["gun_taken", gid])
	_check(await _until(func(): return lv._ending, 8.0), "ホストがランを終えると自分も終わる")
	_check(RunState.last_result.get("result") == "clear" and RunState.last_result.inventory.size() == inv0 + 1,
		"自分の結果に自分の在庫が残る")
	_say(["ended"])
	_check(await _until(func(): return get_tree().current_scene and get_tree().current_scene.get("hub") == true, 8.0), "拠点に戻る")


# ======================= 途中参加 =======================
## ホストはランの途中(区画 1 で戦っている)。参加者は拠点から F8 相当でつなぐ

func _late_host() -> void:
	_check(await _until(func(): return _level() != null), "ランの画面")
	var lv := _level()
	lv._player.global_position = StagePlan.center(lv._plan[1]) + Vector3(0, 0.5, 0)
	_check(await _until(func(): return lv._alive.has(1)), "区画 1 で敵が出る")
	_check(await _until(func(): return lv.sync.avatars.size() == 1, 20.0), "途中参加の分身が出る")
	_say(["host_pos", lv._player.global_position])
	await _wait_msg("done", 20.0)
	# 全員倒れたら終わる: ホストが倒れても参加者が生きていれば続く
	lv._player.take_bullet_hit(9999.0)
	await get_tree().create_timer(0.5).timeout
	_check(not lv._ending and lv._player.downed, "ホストが倒れても仲間が生きていれば続く")
	_say(["die"])
	_check(await _until(func(): return lv._ending, 5.0), "全員倒れるとランが終わる")


func _late_client() -> void:
	_check(await _until(func(): return Net.online(), 20.0), "ラン中のホストにつながる")
	_check(await _until(func(): return _level() != null, 10.0), "途中からランへ入る")
	var lv := _level()
	var m := await _wait_msg("host_pos")
	_check(await _until(func(): return lv.state.entered.has(1), 3.0), "共有のラン状態(入った区画)が届く")
	_check(await _until(func(): return lv.sync.puppet_count() > 0, 3.0), "戦っている敵の写しが出る")
	if not m.is_empty():
		_check(lv._player.global_position.distance_to(m[1]) < 4.0, "ホストの近くに出る")
	_say(["done"])
	await _wait_msg("die")
	lv._player.take_bullet_hit(9999.0)
	_check(await _until(func(): return lv._ending, 5.0), "全員倒れたのでランが終わる")
	_check(RunState.last_result.get("result") == "dead", "結果は倒れた")
