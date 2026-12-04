class_name ENetTransport
extends NetTransport
## IP とポートで直接つなぐ(Godot 標準の ENet)。同じ PC なら 127.0.0.1。


func create_host(port: int, max_clients: int) -> MultiplayerPeer:
	var p := ENetMultiplayerPeer.new()
	if p.create_server(port, max_clients) != OK:
		return null
	return p


func create_client(target: String, port: int) -> MultiplayerPeer:
	var addr := target
	if target.contains(":"):
		addr = target.get_slice(":", 0)
		port = int(target.get_slice(":", 1))
	var p := ENetMultiplayerPeer.new()
	if p.create_client(addr, port) != OK:
		return null
	return p


func ping_ms(mp: MultiplayerPeer, peer_id: int) -> int:
	var e := mp as ENetMultiplayerPeer
	if e == null:
		return -1
	var pp := e.get_peer(peer_id)
	if pp == null:
		return -1
	return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func label() -> String:
	return "直接(ENet)"
