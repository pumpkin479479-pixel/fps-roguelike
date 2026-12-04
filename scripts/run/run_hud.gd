class_name RunHud
extends RefCounted
## ランの結果の文章(ランの終わりの画面と、拠点の結果の札で使う)


static func time_text(sec: float) -> String:
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]


## RunState.to_dict() の中身 → 何行かの要約
## with_result = false なら先頭の「クリア / 倒れた」を省く(見出しを別に出すとき)
static func summary(r: Dictionary, with_result := true) -> String:
	if r.is_empty():
		return ""
	var reached: int = int(r.room) + 1
	var lines := PackedStringArray()
	var head := ("クリア  " if r.result == "clear" else "倒れた  ") if with_result else ""
	lines.append("%s部屋 %d / %d  撃破 %d  %s" % [head, reached, int(r.rooms), int(r.kills), time_text(r.elapsed)])
	var names := PackedStringArray()
	for it in r.picked:
		var p := GunParts.get_part(it.id)
		if not p.is_empty():
			names.append("%s(%s)" % [p.name, GunInstance.RARITY_NAMES[PartRoll.make(it.id, int(it.seed)).rarity]])
	lines.append("拾ったパーツ %d: %s" % [names.size(), " / ".join(names) if not names.is_empty() else "なし"])
	for g in r.loadout:
		var t := GunLibrary.find(g.type)
		var parts := PackedStringArray()
		for slot in g.parts:
			parts.append(GunParts.get_part(g.parts[slot]).name)
		lines.append("%s: %s" % [t.display_name if t else g.type, " / ".join(parts) if not parts.is_empty() else "素のまま"])
	return "\n".join(lines)
