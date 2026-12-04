extends Node
## マルチプレイの入口(自動読み込み "Net")。
##
## つなぎ方:
##   F7 … ホストを開く(ポート 24680 で待つ)    F8 … 同じ PC のホスト(127.0.0.1)に参加    F9 … 切る
##   起動オプション: `-- --host` / `-- --join=127.0.0.1` / `--port=24680` / `--name=アル`
## 考え方:
##   - シングルが基準。つないでいなければ何も変わらない(multiplayer は「ひとりでホスト」扱い)
##   - ホスト権威: 敵・ラン状態・落ちている物の取り合いはホストが決めて配る。各自の移動と照準は各自が決める
##   - 通信は全部この Node の 2 つの RPC(確実 _r / 速さ優先 _u)を通す。中身は (種類, 引数) の組。
##     シーンの形に縛られないので、拠点にいる人とランにいる人が混ざっても壊れない
##   - つなぎ方そのものは NetTransport(今は ENet)。Steam にするときはここだけ差し替える
## ランの中の同期は RunSync(scripts/net/run_sync.gd)。Net.handler に登録されて on_net() で受ける。

signal roster_changed
## つないだ / 切れた(ホストが抜けたときも)
signal status_changed
## 確認テスト(tests/net_check.gd)どうしの連絡
signal test_msg(from: int, args: Array)

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4
const RUN_SCENE := "res://scenes/run.tscn"

var transport: NetTransport = ENetTransport.new()
var port := DEFAULT_PORT
var my_name := ""
## 参加者 {peer_id: 名前}(自分も入る。つないでいなければ空)
var names := {}
## 参加者が持っているコア {peer_id: [core_id]}(ホストがドロップの候補に使う)
var cores := {}
## ランの中の受け手(RunSync)。on_net(from, type, args) を持つ
var handler: Object
## ホストから「ランに出る」を受けたときの中身(RunSync が読む)
var join_info := {}

var _ui: CanvasLayer
var _status: Label
var _msg: Label
var _msg_t := 0.0
var _joining := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	my_name = "P%d" % (OS.get_process_id() % 1000)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connect_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	_build_ui()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--name="):
			my_name = a.trim_prefix("--name=")
		elif a.begins_with("--port="):
			port = int(a.trim_prefix("--port="))
	for a in args:
		if a == "--host":
			host.call_deferred()
		elif a.begins_with("--join="):
			join.call_deferred(a.trim_prefix("--join="))
		elif a.begins_with("--net-test="):
			# 2つ起動して確かめる(tests/net_check.sh)
			var t: Node = load("res://tests/net_check.gd").new()
			t.set("role", a.trim_prefix("--net-test="))
			add_child(t)


# ======================= つなぐ・切る =======================

func online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## ホストか(つないでいないときもホスト扱い = シングルはそのまま全部自分で決める)
func is_host() -> bool:
	return not online() or multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id() if online() else 1


## 参加者の数(自分を含む)
func player_count() -> int:
	return maxi(names.size(), 1)


func host() -> bool:
	if online():
		notice("もうつながっている(F9 で切る)")
		return false
	var p := transport.create_host(port, MAX_PLAYERS - 1)
	if p == null:
		notice("ホストを開けなかった(ポート %d が使用中?)" % port)
		return false
	multiplayer.multiplayer_peer = p
	names = {1: my_name}
	cores = {1: _my_cores()}
	notice("ホストを開いた: ポート %d。もう1つの画面で F8 を押すと参加できる" % port)
	_after_status()
	# ラン中にホストを開いたら、今のランを途中参加できるようにする
	if handler and handler.has_method("on_went_online"):
		handler.on_went_online()
	return true


func join(target := "127.0.0.1") -> bool:
	if online() or _joining:
		notice("もうつながっている(F9 で切る)")
		return false
	if RunState.current != null:
		notice("ランの途中では参加できない(拠点に戻ってから)")
		return false
	var p := transport.create_client(target, port)
	if p == null:
		notice("参加できなかった: %s" % target)
		return false
	multiplayer.multiplayer_peer = p
	_joining = true
	notice("%s に参加しようとしている…" % target)
	_after_status()
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	multiplayer.multiplayer_peer.close()
	_reset()
	notice("切った(ひとりに戻った)")
	if handler and handler.has_method("on_offline"):
		handler.on_offline()


func _reset() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	names = {}
	cores = {}
	_joining = false
	_after_status()


func _after_status() -> void:
	status_changed.emit()
	roster_changed.emit()


func _on_connected() -> void:
	_joining = false
	names[my_id()] = my_name
	send_host("hello", [my_name, _my_cores()])
	notice("ホストにつながった。ホストが出撃すると一緒にランへ出る")
	_after_status()


func _on_connect_failed() -> void:
	_reset()
	notice("つながらなかった(ホストは F7 で開いている?)")


func _on_server_gone() -> void:
	_reset()
	notice("ホストとの接続が切れた")
	if handler and handler.has_method("on_host_lost"):
		handler.on_host_lost()


func _on_peer_connected(_id: int) -> void:
	pass  # 名前は hello で受ける


func _on_peer_disconnected(id: int) -> void:
	var who: String = names.get(id, "?")
	names.erase(id)
	cores.erase(id)
	if online():
		notice("%s が抜けた" % who)
	if multiplayer.is_server():
		send_all("roster", [names])
	if handler and handler.has_method("on_peer_left"):
		handler.on_peer_left(id)
	roster_changed.emit()


## 自分が今持っている銃のコア(ドロップの候補用)
func _my_cores() -> Array:
	var out := []
	var p := get_tree().get_first_node_in_group("player")
	if p and p.get("holder"):
		for g in p.holder.slots:
			if g.type.core_id != "" and not out.has(g.type.core_id):
				out.append(g.type.core_id)
	return out


## 全員のコア(ホストがラン開始時に RunState.team_cores に入れる)
func all_cores() -> Array:
	var out := []
	for id in cores:
		for c in cores[id]:
			if not out.has(c):
				out.append(c)
	return out


func peer_name(id: int) -> String:
	return names.get(id, "P%d" % id)


# ======================= 送る =======================

## 自分以外の全員へ
func send_all(type: String, args: Array, reliable := true) -> void:
	if not online():
		return
	if reliable:
		_r.rpc(type, args)
	else:
		_u.rpc(type, args)


## 1人へ
func send_to(id: int, type: String, args: Array, reliable := true) -> void:
	if not online() or id == my_id():
		return
	if reliable:
		_r.rpc_id(id, type, args)
	else:
		_u.rpc_id(id, type, args)


## ホストへ(自分がホストならその場で自分が受ける)
func send_host(type: String, args: Array, reliable := true) -> void:
	if is_host():
		_dispatch(my_id(), type, args)
	else:
		send_to(1, type, args, reliable)


@rpc("any_peer", "call_remote", "reliable")
func _r(type: String, args: Array) -> void:
	_dispatch(multiplayer.get_remote_sender_id(), type, args)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _u(type: String, args: Array) -> void:
	_dispatch(multiplayer.get_remote_sender_id(), type, args)


func _dispatch(from: int, type: String, args: Array) -> void:
	match type:
		"hello":
			if not multiplayer.is_server() or args.size() < 2:
				return
			names[from] = str(args[0])
			cores[from] = args[1] if args[1] is Array else []
			notice("%s が参加した" % names[from])
			send_all("roster", [names])
			roster_changed.emit()
			if handler and handler.has_method("on_peer_joined"):
				handler.on_peer_joined(from)
		"roster":
			if from != 1 or args.is_empty() or not (args[0] is Dictionary):
				return
			names = args[0]
			roster_changed.emit()
		"start_run":
			if from == 1:
				_start_run_from_host(args)
		"test":
			test_msg.emit(from, args)
		_:
			if handler:
				handler.on_net(from, type, args)


# ======================= ラン =======================

## ホストが出撃した(拠点の start_run から呼ぶ)。参加者にも同じ seed でランに出てもらう
func host_started_run(state: RunState) -> void:
	if not online() or not multiplayer.is_server():
		return
	state.team_cores = all_cores()
	send_all("start_run", [state.seed_value, state.shared_dict(), false])


## ラン中のホストへ途中参加した人に、今のランを送る(RunSync から呼ぶ)
func send_run_to(id: int, state: RunState) -> void:
	send_to(id, "start_run", [state.seed_value, state.shared_dict(), true])


func _start_run_from_host(args: Array) -> void:
	if args.size() < 3 or RunState.current != null:
		return
	join_info = {"seed": int(args[0]), "shared": args[1], "late": bool(args[2])}
	# 拠点にいれば、そこで持っている2丁を素の状態で持ち出す
	var scene := get_tree().current_scene
	if scene and scene.has_method("start_run"):
		scene.start_run(int(args[0]))
	else:
		var seed_val := int(args[0])
		RunState.start(seed_val, [
			{"type": "sparrow", "seed": seed_val, "parts": {}},
			{"type": "hound", "seed": seed_val + 1, "parts": {}},
		])
		get_tree().change_scene_to_file.call_deferred(RUN_SCENE)


# ======================= 画面 =======================

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).physical_keycode:
		KEY_F7:
			host()
		KEY_F8:
			join("127.0.0.1")
		KEY_F9:
			leave()


func notice(text: String) -> void:
	print("[net] ", text)
	if _msg:
		_msg.text = text
		_msg_t = 5.0


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 30
	add_child(_ui)
	_status = Label.new()
	_msg = Label.new()
	for l: Label in [_status, _msg]:
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(l)
	_msg.modulate = Color(0.7, 0.95, 1.0)


func _process(dt: float) -> void:
	_msg_t -= dt
	_msg.visible = _msg_t > 0.0
	var vp := get_viewport().get_visible_rect().size
	var t := ""
	if online():
		var who := PackedStringArray()
		for id in names:
			who.append(names[id] + ("(自分)" if id == my_id() else ""))
		var ping := ""
		if not multiplayer.is_server():
			var ms := transport.ping_ms(multiplayer.multiplayer_peer, 1)
			if ms >= 0:
				ping = "  ping %dms" % ms
		t = "%s %d人: %s%s   F9 切る" % ["ホスト" if multiplayer.is_server() else "参加中", player_count(), ", ".join(who), ping]
	elif _joining:
		t = "参加しようとしている…"
	else:
		t = "ひとり   F7 ホストを開く / F8 参加(同じPC)"
	_status.text = t
	# 右上(左上は FPS、左下は体力、上の中央はランの進行)
	_status.reset_size()
	_status.position = Vector2(vp.x - _status.size.x - 14, 10)
	_msg.reset_size()
	_msg.position = Vector2(vp.x - _msg.size.x - 14, 36)
