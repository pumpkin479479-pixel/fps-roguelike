class_name NetTransport
extends RefCounted
## 通信のつなぎ方(差し替え口)。Godot の MultiplayerPeer を作って返すだけの役。
##
## 今は ENetTransport(IP とポートで直接つなぐ。同じ PC で 2 つ起動して試す用)。
## Steam にするときは SteamTransport(GodotSteam の SteamMultiplayerPeer + ロビー)を同じ形で作り、
## Net.transport を差し替えるだけでよい。ゲーム側(RunSync など)は MultiplayerPeer の種類を知らない。


## 待ち受けを始める(ホスト)。失敗したら null
func create_host(_port: int, _max_clients: int) -> MultiplayerPeer:
	return null


## 相手につなぐ(参加)。target は ENet なら "IP" か "IP:ポート"、Steam ならロビー ID の予定
func create_client(_target: String, _port: int) -> MultiplayerPeer:
	return null


## 相手との往復の時間(ミリ秒)。分からなければ -1
func ping_ms(_mp: MultiplayerPeer, _peer_id: int) -> int:
	return -1


func label() -> String:
	return "?"
