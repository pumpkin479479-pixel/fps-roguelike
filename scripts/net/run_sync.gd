class_name RunSync
extends Node
## ランの中のマルチ同期(RunLevel の子)。つないでいないときは何もしない。
##
## ホスト権威の分け方:
##   ホストが決める … 区画に入ったか(誰か1人でも入れば)、敵の動き・弾幕・体力・撃破、共有のラン状態
##                   (撃破数・宝箱・中ボス/ボス)、落ちている物の取り合い(先に頼んだ人が取る)、ランの終わり
##   各自が決める   … 自分の移動・照準・射撃、自分に当たった敵弾、自分の在庫と付け替え、報酬の3択(各自で選ぶ)
##   ダメージ       … 撃った本人の画面で当たった分をホストへ知らせ、ホストが体力を減らす(撃つ側の手応え優先)
## 送るもの(Net の (種類, 引数) で):
##   pos   各自 → 全員   自分の位置・向き・体力(30 回/秒、速さ優先)
##   en    ホスト → 全員 敵の位置・体力・溜めの光(20 回/秒、速さ優先)。知らない番号の敵は写しを作る
##   es    ホスト → 全員 敵の弾(撃った瞬間に。各自の画面で動かして、自分に当たったかは自分で判定)
##   ps    各自 → 全員   自分の弾(見た目だけ) / beam レールガンの線
##   dmg   参加者 → ホスト 敵に当てたダメージと押し
##   kill / cleared / boss_down / shared / end   ホスト → 全員 出来事と共有のラン状態
##   req_item / req_gun / req_chest / drop_gun / portal / downed   参加者 → ホスト のお願い
##   item_add / item_del / gun_add / gun_del / chest / hurt / full_sync   ホスト → 参加者 の返事

const SEND_POS_EVERY := 2      # 物理フレーム(60/秒)何回に1回
const SEND_ENEMY_EVERY := 3
const SEND_SHARED_SEC := 0.3
## 倒れてから仲間の所で復活するまで(秒)。全員倒れたらランは終わり
const REVIVE_TIME := 10.0
const REVIVE_HP := 0.5
const ENEMY_STRIDE := 12
const ESHOT_STRIDE := 9
const PSHOT_STRIDE := 12
const DMG_STRIDE := 4

var level: Node3D
## 仲間の分身 {peer_id: RemotePlayer}
var avatars := {}
## 参加者の画面: 敵の写し {net_id: Enemy} と、最後に届いた時刻
var puppets := {}
var _puppet_seen := {}

var _frame := 0
var _shared_t := 0.0
var _shared_last := ""
var _eshots := PackedFloat32Array()
var _pshots := PackedFloat32Array()
var _dmg := PackedFloat32Array()
var _next_item := 1
var _next_gun := 1
var _revive_t := 0.0
var _waiting_sync := false
var _pat_names: Array = []


func setup(lv: Node3D) -> RunSync:
	level = lv
	name = "RunSync"
	return self


func _ready() -> void:
	_pat_names = Enemy.COLORS.keys()
	Net.handler = self
	Enemy.net_shot = _on_enemy_shot
	Enemy.net_hit = _on_puppet_hit
	GunHolder.net_shot = _on_my_shot
	GunHolder.net_beam = _on_my_beam
	if Net.online() and not Net.is_host():
		var info: Dictionary = Net.join_info
		Net.join_info = {}
		if info.has("shared"):
			level.state.apply_shared(info.shared)
		_waiting_sync = bool(info.get("late", false))
		# 同時に出撃したときは横にずらして並ぶ
		level._player.position += Vector3(2.0 * (Net.names.keys().find(Net.my_id()) % 4), 0, 0)
		Net.send_host("in_run", [])


func _exit_tree() -> void:
	if Net.handler == self:
		Net.handler = null
	Enemy.net_shot = Callable()
	Enemy.net_hit = Callable()
	GunHolder.net_shot = Callable()
	GunHolder.net_beam = Callable()


func online() -> bool:
	return Net.online()


func is_host() -> bool:
	return Net.is_host()


# ======================= 毎フレーム =======================

func _physics_process(dt: float) -> void:
	if not online():
		return
	_frame += 1
	var p: Player = level._player
	if _frame % SEND_POS_EVERY == 0 and p:
		var g: GunInstance = p.holder.gun()
		Net.send_all("pos", [p.global_position, p.rotation.y, p.head.rotation.x, p.hp, p.max_hp, p.downed,
			g.display_name() if g else ""], false)
	if is_host():
		if _frame % SEND_ENEMY_EVERY == 0:
			_send_enemies()
		_shared_t -= dt
		if _shared_t <= 0.0:
			_shared_t = SEND_SHARED_SEC
			var d: Dictionary = level.state.shared_dict()
			d.erase("elapsed")  # 時間だけ進んだときは送らない
			var key := str(d)
			if key != _shared_last:
				_shared_last = key
				Net.send_all("shared", [level.state.shared_dict()])
		_check_all_down()
	else:
		_drop_stale_puppets()
	_flush()
	_tick_revive(dt)


func _flush() -> void:
	if not _eshots.is_empty():
		Net.send_all("es", [_eshots])
		_eshots = PackedFloat32Array()
	if not _pshots.is_empty():
		Net.send_all("ps", [_pshots])
		_pshots = PackedFloat32Array()
	if not _dmg.is_empty():
		Net.send_host("dmg", [_dmg])
		_dmg = PackedFloat32Array()


## ホスト: 生きている敵をまとめて送る
func _send_enemies() -> void:
	var buf := PackedFloat32Array()
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or e.net_id < 0:
			continue
		var t := e.net_tint()
		var boss := 0.0
		if e.has_meta("boss"):
			boss = 1.0 if e.get_meta("boss") == "mid" else 2.0
		var gp := e.global_position
		buf.append_array([e.net_id, e.kind, boss, gp.x, gp.y, gp.z, e.hp, e.max_hp, e.glow_now, t.r, t.g, t.b])
	Net.send_all("en", [buf], false)


# ======================= 受ける =======================

func on_net(from: int, type: String, a: Array) -> void:
	match type:
		"pos":
			_on_pos(from, a)
		"en":
			if from == 1 and a.size() == 1 and a[0] is PackedFloat32Array:
				_on_enemies(a[0])
		"es":
			if from == 1 and a.size() == 1 and a[0] is PackedFloat32Array:
				_on_enemy_shots(a[0])
		"ps":
			if a.size() == 1 and a[0] is PackedFloat32Array:
				_on_player_shots(a[0])
		"beam":
			if a.size() == 3:
				GunHolder.Beam.spawn(level, a[0], a[1], a[2])
		"dmg":
			if is_host() and a.size() == 1 and a[0] is PackedFloat32Array:
				_on_damage(from, a[0])
		"in_run":
			if is_host():
				_on_peer_in_run(from)
		"full_sync":
			if from == 1 and a.size() == 1:
				_on_full_sync(a[0])
		"shared":
			if from == 1 and a.size() == 1 and a[0] is Dictionary:
				level.state.apply_shared(a[0])
		"kill":
			if from == 1 and a.size() == 2:
				_on_kill(int(a[0]), int(a[1]))
		"cleared":
			if from == 1:
				level._segment_cleared(int(a[0]))
		"boss_down":
			if from == 1 and a.size() == 2:
				_on_boss_down(int(a[0]), str(a[1]))
		"item_add":
			if from == 1 and a.size() == 3:
				_add_item(str(a[0]), a[1], a[2])
		"item_del":
			if from == 1 and a.size() == 2:
				_del_item(str(a[0]), int(a[1]))
		"gun_add":
			if from == 1 and a.size() == 3:
				_add_gun(str(a[0]), a[1], a[2])
		"gun_del":
			if from == 1 and a.size() == 3:
				_del_gun(str(a[0]), int(a[1]), str(a[2]))
		"chest":
			if from == 1:
				level._show_chest_opened(int(a[0]))
		"hurt":
			if from == 1 and a.size() == 2:
				level._player.take_bullet_hit(float(a[0]), a[1])
		"end":
			if from == 1:
				level._end_run(str(a[0]))
		# --- 参加者からのお願い(ホストが受ける) ---
		"req_item":
			if is_host():
				_grant_item(str(a[0]), from)
		"req_gun":
			if is_host() and a.size() == 2:
				_grant_gun(str(a[0]), str(a[1]), from)
		"req_chest":
			if is_host() and a.size() == 2:
				_grant_chest(int(a[0]), a[1])
		"drop_gun":
			if is_host() and a.size() == 2 and a[0] is Dictionary:
				spawn_gun_data(a[0], a[1])
		"portal":
			if is_host():
				level._end_run("clear")


## 仲間の位置(初めて来たら分身を作る)
func _on_pos(from: int, a: Array) -> void:
	if a.size() < 7 or level._ending:
		return
	var av: RemotePlayer = avatars.get(from)
	if av == null:
		av = RemotePlayer.create(from, Net.peer_name(from), Net.names.keys().find(from) + 1)
		av.on_hit = _on_avatar_hit
		level.add_child(av)
		avatars[from] = av
		level.notify("%s が来た" % av.display_name)
	av.apply_net(a[0], float(a[1]), float(a[2]), float(a[3]), float(a[4]), bool(a[5]), str(a[6]))


func on_peer_left(id: int) -> void:
	var av: RemotePlayer = avatars.get(id)
	if av:
		av.queue_free()
		avatars.erase(id)


## ホスト: ラン中に誰かが参加した → 今のランへ呼ぶ
func on_peer_joined(id: int) -> void:
	for c in Net.cores.get(id, []):
		if not level.state.team_cores.has(c):
			level.state.team_cores.append(c)
	Net.send_run_to(id, level.state)


## ホスト: 参加者のランの画面ができた → 今の様子を丸ごと送る
func _on_peer_in_run(id: int) -> void:
	var items := []
	for n in get_tree().get_nodes_in_group("part_pickups"):
		var pp := n as PartPickup
		if pp.has_meta("net_id") and not pp.is_queued_for_deletion():
			items.append([pp.get_meta("net_id"), pp.item(), pp.global_position])
	var guns := []
	for n in get_tree().get_nodes_in_group("pickups"):
		var gp := n as GunPickup
		if gp.has_meta("net_id") and not gp.is_queued_for_deletion():
			guns.append([gp.get_meta("net_id"), GunLibrary.to_data(gp.gun), gp.global_position])
	Net.send_to(id, "full_sync", [{
		"shared": level.state.shared_dict(), "items": items, "guns": guns,
		"host_pos": level._player.global_position, "portal": level._portal != null,
	}])


## 参加者: ホストから今の様子が届いた
func _on_full_sync(d: Dictionary) -> void:
	level.state.apply_shared(d.get("shared", {}))
	for k in level.state.chests_opened:
		level._show_chest_opened(int(k))
	# 落ちている物を揃える(置いてある銃は自分の画面にもあるので、無くなった物だけ消す)
	var keep := {}
	for g in d.get("guns", []):
		keep[str(g[0])] = true
		if _find("pickups", str(g[0])) == null:
			_add_gun(str(g[0]), g[1], g[2])
	for n in get_tree().get_nodes_in_group("pickups"):
		if n.has_meta("net_id") and not keep.has(str(n.get_meta("net_id"))):
			n.queue_free()
	for it in d.get("items", []):
		if _find("part_pickups", str(it[0])) == null:
			_add_item(str(it[0]), it[1], it[2])
	if d.get("portal", false) and level._portal == null:
		var c: Vector3 = StagePlan.center(level._plan[-1])
		level._portal = level._make_portal(Vector3(c.x, 0, c.z - 5.0))
	if _waiting_sync:
		_waiting_sync = false
		var hp: Vector3 = d.get("host_pos", level._player.global_position)
		level._player.global_position = hp + Vector3(1.5, 0.3, 0)
		level._player.velocity = Vector3.ZERO
		level.notify("途中から参加した")


# ======================= 敵 =======================

## 参加者: 敵の様子。知らない番号なら写しを作る
func _on_enemies(buf: PackedFloat32Array) -> void:
	var now := Time.get_ticks_msec()
	for i in range(0, buf.size() - ENEMY_STRIDE + 1, ENEMY_STRIDE):
		var id := int(buf[i])
		var pos := Vector3(buf[i + 3], buf[i + 4], buf[i + 5])
		var e: Enemy = puppets.get(id)
		if e == null or not is_instance_valid(e):
			e = _make_puppet(id, int(buf[i + 1]), int(buf[i + 2]), pos)
		e.apply_net(pos, buf[i + 6], buf[i + 7], buf[i + 8], Color(buf[i + 9], buf[i + 10], buf[i + 11]))
		_puppet_seen[id] = now


func _make_puppet(id: int, kind: int, boss: int, pos: Vector3) -> Enemy:
	var e := Enemy.new().setup(kind as Enemy.Kind, pos)
	e.remote = true
	e.net_id = id
	var seg := id / 100
	if boss > 0:
		var which := "mid" if boss == 1 else "boss"
		e.is_boss = true
		e.hit_radius *= StagePlan.BOSS_SIZE[which]
		e.set_meta("boss", which)
		level._bosses[seg] = e
	level.add_child(e)
	puppets[id] = e
	# 敵が出た区画に入った: 付け替え画面は閉じる
	if level._panel.visible:
		level._panel.toggle()
	if boss > 0 and not level.state.bosses.has(e.get_meta("boss")):
		level.notify("%s が現れた!" % ("中ボス" if boss == 1 else "ボス"))
	return e


func puppet_count() -> int:
	var n := 0
	for id in puppets:
		var e: Enemy = puppets[id]
		if is_instance_valid(e) and not e.dead:
			n += 1
	return n


## しばらく届かない写しは消す(撃破の知らせを取りこぼしたとき用)
func _drop_stale_puppets() -> void:
	var now := Time.get_ticks_msec()
	for id in puppets.keys():
		if now - int(_puppet_seen.get(id, now)) > 2000:
			_remove_puppet(id)


func _remove_puppet(id: int) -> void:
	var e: Enemy = puppets.get(id)
	puppets.erase(id)
	_puppet_seen.erase(id)
	if e and is_instance_valid(e):
		e.dead = true
		e.queue_free()


func _on_kill(id: int, killer: int) -> void:
	_remove_puppet(id)
	if killer == Net.my_id():
		level._player.holder.on_kill()


## ホスト: 敵が倒れた。みんなに知らせて、倒した人を返す
func enemy_killed(e: Enemy) -> int:
	var killer := int(e.get_meta("last_hitter", 1))
	if online():
		Net.send_all("kill", [e.net_id, killer])
	return killer


## ホストの敵が弾を撃った → みんなの画面にも出す
func _on_enemy_shot(from: Vector3, vel: Vector3, dmg: float, size: float, pat: String) -> void:
	if not online() or not is_host():
		return
	_eshots.append_array([from.x, from.y, from.z, vel.x, vel.y, vel.z, dmg, size, _pat_names.find(pat)])


func _on_enemy_shots(buf: PackedFloat32Array) -> void:
	for i in range(0, buf.size() - ESHOT_STRIDE + 1, ESHOT_STRIDE):
		var pat: String = _pat_names[clampi(int(buf[i + 8]), 0, _pat_names.size() - 1)]
		level._bm.spawn(Vector3(buf[i], buf[i + 1], buf[i + 2]), Vector3(buf[i + 3], buf[i + 4], buf[i + 5]),
			BulletManager.Team.ENEMY, buf[i + 6], 7.0, buf[i + 7], Enemy.COLORS[pat])


## 自分が撃った弾 → 仲間の画面にも(見た目だけ)
func _on_my_shot(pos: Vector3, vel: Vector3, life: float, size: float, color: Color, pierce: int) -> void:
	if not online():
		return
	_pshots.append_array([pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, life, size, color.r, color.g, color.b, pierce])


func _on_my_beam(from: Vector3, to: Vector3, color: Color) -> void:
	if online():
		Net.send_all("beam", [from, to, color])


func _on_player_shots(buf: PackedFloat32Array) -> void:
	for i in range(0, buf.size() - PSHOT_STRIDE + 1, PSHOT_STRIDE):
		var size := buf[i + 7]
		# ダメージ 0: 敵に当たると消えるだけ(本当のダメージは撃った本人が知らせてくる)
		level._bm.spawn(Vector3(buf[i], buf[i + 1], buf[i + 2]), Vector3(buf[i + 3], buf[i + 4], buf[i + 5]),
			BulletManager.Team.PLAYER, 0.0, buf[i + 6], size, Color(buf[i + 8], buf[i + 9], buf[i + 10]),
			maxf(size * 0.6, 0.12), int(buf[i + 11]))


## 参加者: 写しに当てた → ホストへ(1フレーム分まとめて)
func _on_puppet_hit(id: int, amount: float, knock: Vector3) -> void:
	if online():
		_dmg.append_array([id, amount, knock.x, knock.z])


## ホスト: 参加者が当てたダメージ
func _on_damage(from: int, buf: PackedFloat32Array) -> void:
	var by_id := {}
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e and not e.dead and e.net_id >= 0:
			by_id[e.net_id] = e
	for i in range(0, buf.size() - DMG_STRIDE + 1, DMG_STRIDE):
		var e: Enemy = by_id.get(int(buf[i]))
		if e == null or e.dead:
			continue
		e.set_meta("last_hitter", from)
		var knock := Vector3(buf[i + 2], 0, buf[i + 3])
		if knock != Vector3.ZERO:
			e.knockback(knock)
		if buf[i + 1] > 0.0:
			e.take_damage(buf[i + 1])


## ホストの画面で仲間の分身が殴られた → 本人へ
func _on_avatar_hit(id: int, amount: float, from: Vector3) -> void:
	Net.send_to(id, "hurt", [amount, from])


# ======================= 出来事 =======================

## ホスト: 区画の敵を倒しきった
func segment_cleared(k: int) -> void:
	if online() and is_host():
		Net.send_all("cleared", [k])


## ホスト: 中ボス・ボスを倒した
func boss_down(k: int, which: String) -> void:
	if online() and is_host():
		Net.send_all("boss_down", [k, which])


func _on_boss_down(k: int, which: String) -> void:
	var e: Enemy = level._bosses.get(k)
	var at: Vector3 = e.global_position if e and is_instance_valid(e) else StagePlan.center(level._plan[k])
	level._boss_down(k, which, at)


## ホスト: ランを終える(全員)
func end_run(how: String) -> void:
	if online() and is_host():
		Net.send_all("end", [how])


## 参加者: 出口に入った → ホストに頼む
func request_portal() -> void:
	Net.send_host("portal", [])


func on_host_lost() -> void:
	level._end_run("lost")


# ======================= 倒れる・復活 =======================

## 自分が倒れた(マルチ)。仲間が生きていれば REVIVE_TIME 後にその横で復活
func local_down() -> void:
	var p: Player = level._player
	p.downed = true
	p.invuln = 999.0
	p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	_revive_t = REVIVE_TIME
	level.notify("倒れた… 仲間が生きていれば %d 秒で復活" % int(REVIVE_TIME))


func _tick_revive(dt: float) -> void:
	var p: Player = level._player
	if not p.downed or level._ending:
		return
	_revive_t -= dt
	if _revive_t > 0.0:
		return
	for id in avatars:
		var av: RemotePlayer = avatars[id]
		if not av.downed:
			p.downed = false
			p.hp = p.max_hp * REVIVE_HP
			p.invuln = 2.0
			p.global_position = av.global_position + Vector3(1.2, 0.3, 0)
			p.set_physics_process(true)
			level.notify("%s の横で復活した" % av.display_name)
			return


## ホスト: 全員倒れていたらランを終える
func _check_all_down() -> void:
	if level._ending or not level._player.downed:
		return
	for id in avatars:
		if not (avatars[id] as RemotePlayer).downed:
			return
	level._end_run("dead")


# ======================= 落ちている物 =======================

func _find(group: String, id: String) -> Node:
	for n in get_tree().get_nodes_in_group(group):
		if n.has_meta("net_id") and str(n.get_meta("net_id")) == id and not n.is_queued_for_deletion():
			return n
	return null


## ホスト: みんなで取り合うパーツを床に置く
func spawn_part(item: Dictionary, pos: Vector3) -> void:
	var id := "p%d" % _next_item
	_next_item += 1
	_add_item(id, item, pos)
	Net.send_all("item_add", [id, item, pos])


func _add_item(id: String, item: Dictionary, pos: Vector3) -> void:
	var pp := PartPickup.create(item, pos)
	pp.set_meta("net_id", id)
	level.add_child.call_deferred(pp)


## 拾いたい(ホストへ頼む。ホストなら自分で決める)
func request_item(pp: PartPickup) -> void:
	Net.send_host("req_item", [str(pp.get_meta("net_id"))])


## ホスト: 先に頼んだ人が取る
func _grant_item(id: String, who: int) -> void:
	if _find("part_pickups", id) == null:
		return
	Net.send_all("item_del", [id, who])
	_del_item(id, who)


func _del_item(id: String, taker: int) -> void:
	var pp := _find("part_pickups", id) as PartPickup
	if pp == null:
		return
	if taker == Net.my_id():
		level.pick(pp)
	else:
		pp.queue_free()


## 置いてある銃 / 捨てた銃: 拾う・分解するのもホストが決める
func request_gun(gp: GunPickup, mode: String) -> void:
	Net.send_host("req_gun", [str(gp.get_meta("net_id")), mode])


func _grant_gun(id: String, mode: String, who: int) -> void:
	if _find("pickups", id) == null:
		return
	Net.send_all("gun_del", [id, who, mode])
	_del_gun(id, who, mode)


func _del_gun(id: String, taker: int, mode: String) -> void:
	var gp := _find("pickups", id) as GunPickup
	if gp == null:
		return
	if taker != Net.my_id():
		gp.queue_free()
	elif mode == "dismantle":
		level.dismantle(gp)
	else:
		level.take_gun(gp)


## 銃を床に置く(持ち替えで捨てた銃)。参加者はホストに頼む
func spawn_gun(g: GunInstance, pos: Vector3) -> void:
	if is_host():
		spawn_gun_data(GunLibrary.to_data(g), pos)
	else:
		Net.send_host("drop_gun", [GunLibrary.to_data(g), pos])


func spawn_gun_data(data: Dictionary, pos: Vector3) -> void:
	var id := "d%d" % _next_gun
	_next_gun += 1
	_add_gun(id, data, pos)
	Net.send_all("gun_add", [id, data, pos])


func _add_gun(id: String, data: Dictionary, pos: Vector3) -> void:
	var g := GunLibrary.from_data(data)
	if g == null:
		return
	var gp := GunPickup.create(g, pos)
	gp.set_meta("net_id", id)
	level.add_child.call_deferred(gp)


## 宝箱を開けたい
func request_chest(k: int) -> void:
	Net.send_host("req_chest", [k, level._player.global_position])


## ホスト: 宝箱を開ける。中身は頼んだ人の方へ出す(誰が拾ってもよい)
func _grant_chest(k: int, who_pos: Vector3) -> void:
	var item: Dictionary = level.state.open_chest(k)
	if item.is_empty():
		return
	var ch: Node3D = level._chests[k]
	var out := ch.global_position + (who_pos - ch.global_position).normalized() * 1.3
	spawn_part(item, Vector3(out.x, 0, out.z))
	level._show_chest_opened(k)
	Net.send_all("chest", [k])
