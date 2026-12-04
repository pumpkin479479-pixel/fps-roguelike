class_name GunLibrary
extends RefCounted
## data/guns/ の銃種を読んで id で引けるようにする。
## 銃を数値だけ({type, seed, parts, part_seeds})にして渡す / 戻すのもここ(ラン状態・将来の通信用)。

const GUN_DIR := "res://data/guns/"

static var _types := {}


static func all() -> Array:
	_load()
	return _types.values()


static func find(id: String) -> GunType:
	_load()
	return _types.get(id)


static func _load() -> void:
	if not _types.is_empty():
		return
	for f in DirAccess.get_files_at(GUN_DIR):
		# 書き出し後は .tres.remap になるので両方を見る
		var path := GUN_DIR + f.trim_suffix(".remap")
		if path.ends_with(".tres"):
			var t := load(path) as GunType
			if t:
				_types[t.id] = t


## 銃 → {type, seed, parts, part_seeds}。性能は type と seed から再現できるので、これだけで足りる
static func to_data(g: GunInstance) -> Dictionary:
	return {"type": g.type.id, "seed": g.seed_value, "parts": g.parts.duplicate(), "part_seeds": g.part_seeds.duplicate()}


## {type, seed, parts, part_seeds} → 銃(弾は満タン)
static func from_data(d: Dictionary) -> GunInstance:
	var t := find(d.type)
	if t == null:
		return null
	var g := GunInstance.roll(t, int(d.seed))
	g.parts = (d.parts as Dictionary).duplicate()
	g.part_seeds = (d.get("part_seeds", {}) as Dictionary).duplicate()
	g.recompute()
	g.ammo = g.magazine
	g.speedloaders = g.speedloaders_max
	return g
