class_name GunParts
extends RefCounted
## 拡張パーツの一覧と、モデルへの付け外し。
##
## 1パーツ = 「どのコアの」「どの枠に」「モデルのどの候補(文字)で」付くか + 性能の変え方。
## 共通パーツ(サイト・ストック・近接)は core を "" にして、どのコアにも付く。
## 枠の種類はモデルから読む(slot_<枠> の名前を "__" で切って重複を除く)。新しい枠(マズル等)は
## モデルに slot_muzzle を作り、ここに slot="muzzle" のパーツを足すだけで付け替えられる。
##
## 性能の変え方(mods):
##   掛け算: damage rpm reload spread bullet_speed recoil life bullet_size
##   足し算: magazine_add weight_add pierce_add
##   特殊:   magazine_mul       … 装弾数の倍率(足し算より先)
##           fire_mode          … 撃ち方を変える(GunType.FireMode)
##           ammo_per_shot      … 1回撃つと消費する弾の数(2連キャノン = 2)
##           shot_count         … 1回撃つと出る弾の数(銃身の数)
##           spinup             … 撃ち始めから全速になるまでの秒数(ガトリング)
##           speedloaders       … 高速リロードの回数(敵を倒すと1個戻る)。speedload_mult が時間の倍率
##           melee / melee_damage / melee_rate / empty_melee_mult … 近接攻撃
##           ads_spread / ads_zoom … 構えたときの拡散の倍率 / 追加のズーム(度)

const SLOT_NAMES := {
	"barrel": "銃身",
	"muzzle": "銃口",
	"mag": "弾倉",
	"sight": "サイト",
	"stock": "ストック",
	"melee": "近接",
}
## 枠の並び順(モデルに無い枠は出さない)
const SLOT_ORDER := ["barrel", "muzzle", "mag", "sight", "stock", "melee"]
const ROLE_NAMES := ["伸ばす", "補う", "尖らせる"]
enum Role { EXTEND, COMPENSATE, EXTREME }

## コアの性格(パネルに出す説明)
const CORE_NOTES := {
	"sparrow": "オートの拳銃。一発は軽いが、手数とリロードの速さで押す",
	"hound": "リボルバー。一発が重く貫通する。6発でリロードが遅い",
}

const PARTS := [
	# ---------------- スパロウ(オート) ----------------
	{"id": "sp_comp", "core": "sparrow", "slot": "barrel", "letter": "B", "name": "コンペンセイター", "role": Role.EXTEND,
		"desc": "連射しても跳ねにくい。手数をそのまま当てる",
		"mods": {"recoil": 0.45, "spread": 0.75, "weight_add": 0.1}},
	{"id": "sp_carbine", "core": "sparrow", "slot": "barrel", "letter": "C", "name": "カービンキット", "role": Role.COMPENSATE,
		"desc": "長い銃身で中距離に届く。少し重い",
		"mods": {"damage": 1.35, "bullet_speed": 1.6, "spread": 0.45, "life": 1.6, "recoil": 0.8, "rpm": 0.9, "weight_add": 0.9}},
	{"id": "sp_gatling", "core": "sparrow", "slot": "barrel", "letter": "D", "name": "ハンドガトリング", "role": Role.EXTREME,
		"desc": "回り始めるまで遅いが、回りきると弾をばら撒く。とても重い",
		"mods": {"fire_mode": GunType.FireMode.AUTO, "rpm": 3.2, "spinup": 0.6, "damage": 0.75, "spread": 2.2, "recoil": 0.45,
			"weight_add": 3.0}},
	{"id": "sp_longmag", "core": "sparrow", "slot": "mag", "letter": "B", "name": "ロングマガジン", "role": Role.COMPENSATE,
		"desc": "装弾数 +12",
		"mods": {"magazine_add": 12, "reload": 1.15, "weight_add": 0.2}},
	{"id": "sp_drum", "core": "sparrow", "slot": "mag", "letter": "C", "name": "ドラムマガジン", "role": Role.EXTREME,
		"desc": "装弾数4倍。リロードは2倍遅い",
		"mods": {"magazine_mul": 4.0, "reload": 2.0, "weight_add": 1.0}},
	# ---------------- ハウンド(リボルバー) ----------------
	{"id": "hd_hunter", "core": "hound", "slot": "barrel", "letter": "B", "name": "ハンターバレル", "role": Role.EXTEND,
		"desc": "もっと重く、もっと遠く。貫通 +2",
		"mods": {"damage": 1.3, "spread": 0.4, "bullet_speed": 1.5, "life": 1.5, "pierce_add": 2, "weight_add": 0.4}},
	{"id": "hd_cannon", "core": "hound", "slot": "barrel", "letter": "C", "name": "2連ハンドキャノン", "role": Role.EXTREME,
		"desc": "1回で2発使い、太い弾を2発撃つ。満装填で3回",
		"mods": {"ammo_per_shot": 2, "shot_count": 2, "damage": 1.6, "bullet_size": 2.4, "recoil": 2.0, "rpm": 0.75, "spread": 1.6,
			"weight_add": 2.2}},
	{"id": "hd_gatling", "core": "hound", "slot": "barrel", "letter": "D", "name": "ハンドガトリング", "role": Role.EXTREME,
		"desc": "一発の重さを捨てて弾をばら撒く。ベルト給弾で30発。とても重い",
		"mods": {"fire_mode": GunType.FireMode.AUTO, "rpm": 6.0, "spinup": 0.7, "damage": 0.4, "spread": 3.5, "recoil": 0.2,
			"magazine_mul": 5.0, "reload": 1.3, "pierce_add": -1, "weight_add": 3.0}},
	{"id": "hd_speedloader", "core": "hound", "slot": "mag", "letter": "B", "name": "スピードローダー", "role": Role.COMPENSATE,
		"desc": "2回だけリロードが3倍速い。敵を倒すと1個戻る",
		"mods": {"speedloaders": 2, "speedload_mult": 0.3, "weight_add": 0.2}},
	# ---------------- 共通 ----------------
	{"id": "muzzle_comp", "core": "", "slot": "muzzle", "letter": "B", "name": "コンペンセイター", "role": Role.COMPENSATE,
		"desc": "銃口の跳ね上がりを抑える",
		"mods": {"recoil": 0.5, "spread": 0.85, "weight_add": 0.1}},
	{"id": "muzzle_supp", "core": "", "slot": "muzzle", "letter": "C", "name": "サイレンサー", "role": Role.EXTEND,
		"desc": "弾が速く遠くまで飛ぶ。威力は少し落ちる",
		"mods": {"bullet_speed": 1.3, "life": 1.3, "spread": 0.8, "damage": 0.92, "weight_add": 0.3}},
	{"id": "sight_dot", "core": "", "slot": "sight", "letter": "B", "name": "ミニドット", "role": Role.COMPENSATE,
		"desc": "構えたときの拡散が半分",
		"mods": {"ads_spread": 0.5}},
	{"id": "sight_scope", "core": "", "slot": "sight", "letter": "C", "name": "小型スコープ", "role": Role.EXTEND,
		"desc": "構えるとよく当たり、大きくズーム。腰だめは少し散る",
		"mods": {"ads_spread": 0.2, "ads_zoom": 18.0, "spread": 1.15}},
	{"id": "stock_brace", "core": "", "slot": "stock", "letter": "B", "name": "折りたたみブレース", "role": Role.COMPENSATE,
		"desc": "反動と拡散を抑える。少し重い",
		"mods": {"recoil": 0.55, "spread": 0.8, "weight_add": 0.6}},
	{"id": "melee_bayonet", "core": "", "slot": "melee", "letter": "B", "name": "銃剣", "role": Role.COMPENSATE,
		"desc": "V で突き。前へ踏み込む",
		"mods": {"melee": "bayonet", "melee_damage": 90.0, "melee_rate": 2.2, "weight_add": 0.2}},
	{"id": "melee_drill", "core": "", "slot": "melee", "letter": "C", "name": "ドリル", "role": Role.EXTREME,
		"desc": "V 長押しで削る。弾切れ中は3倍の威力で、左クリックでも回る",
		"mods": {"melee": "drill", "melee_damage": 16.0, "melee_rate": 9.0, "empty_melee_mult": 3.0, "weight_add": 0.9}},
]

static var _by_id := {}
static var _dup_re: RegEx


static func get_part(id: String) -> Dictionary:
	if _by_id.is_empty():
		for p in PARTS:
			_by_id[p.id] = p
	return _by_id.get(id, {})


## このコアのこの枠に付くパーツ(モデルにその候補があるかは見ない)
static func parts_for(core: String, slot: String) -> Array:
	var out := []
	for p in PARTS:
		if p.slot == slot and (p.core == "" or p.core == core):
			out.append(p)
	return out


static func slot_name(slot: String) -> String:
	return SLOT_NAMES.get(slot, slot)


# ======================= モデルとの対応 =======================

## "slot_barrel__D" → "barrel"、"muzzle_A__D" → "muzzle_A"
static func _base(n: String) -> String:
	var i := n.find("__")
	if i >= 0:
		n = n.substr(0, i)
	# Blender の重複名(tip.001)は取り込み時に tip_001 などになるので、末尾の番号を落とす
	if _dup_re == null:
		_dup_re = RegEx.create_from_string("[._]\\d{3}$")
	return _dup_re.sub(n, "")


## モデルにある枠(SLOT_ORDER の順。知らない枠は後ろ)
static func model_slots(view: Node) -> PackedStringArray:
	var found := {}
	for s in view.find_children("slot_*", "Node3D", true, false):
		found[_base(String(s.name)).trim_prefix("slot_")] = true
	var out := PackedStringArray()
	for k in SLOT_ORDER:
		if found.has(k):
			out.append(k)
	for k in found:
		if not out.has(k):
			out.append(k)
	return out


## 選んだパーツ → モデルの候補の文字 {枠: 文字}
static func choice_of(g: GunInstance) -> Dictionary:
	var c := {}
	for slot in g.parts:
		var p := get_part(g.parts[slot])
		if not p.is_empty():
			c[slot] = p.letter
	return c


## モデルに選んだパーツを表示する
static func apply_visual(view: Node, g: GunInstance) -> void:
	GunVisual.show_default_parts(view, choice_of(g))


## 今の見た目で、この枠の候補 letter が付けられるか(入れ子の枠は、親の候補が表示中のときだけ付く)。
## apply_visual の後に呼ぶ。
static func attachable(view: Node, slot: String, letter: String) -> bool:
	for s in view.find_children("slot_*", "Node3D", true, false):
		if _base(String(s.name)).trim_prefix("slot_") != slot or not _visible_chain(s, view):
			continue
		for k in s.get_children():
			if _base(String(k.name)) == slot + "_" + letter:
				return true
	return false


## 付けられないパーツを外す(銃身を変えてマズル枠が無くなった等)。外したパーツの id を返す
static func drop_unattachable(view: Node, g: GunInstance) -> PackedStringArray:
	var removed := PackedStringArray()
	apply_visual(view, g)
	# 外側の枠から順に確かめる(銃身を外すと中の枠も消えるので、1つずつ外して見た目を更新)
	for slot in SLOT_ORDER + g.parts.keys():
		if not g.parts.has(slot):
			continue
		var p := get_part(g.parts[slot])
		if p.is_empty() or not attachable(view, slot, p.letter):
			removed.append(g.parts[slot])
			g.parts.erase(slot)
			apply_visual(view, g)
	if not removed.is_empty():
		g.recompute()
	return removed


static func _visible_chain(n: Node, root: Node) -> bool:
	while n != null and n != root:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return true


## 表示中の目印を探す(候補の中の "tip" や "ads_eye" を、根の同名の点より優先する)。
## 一番深い所にあるものを返す(マズル枠の tip > 銃身の tip)
static func find_active(view: Node, name: String) -> Node3D:
	var best: Node3D = null
	var best_depth := -1
	for n in view.find_children(name + "*", "Node3D", true, false):
		if _base(String(n.name)) != name or not _visible_chain(n, view):
			continue
		var d := 0
		var p := n.get_parent()
		while p != null and p != view:
			d += 1
			p = p.get_parent()
		if d > best_depth:
			best_depth = d
			best = n
	return best


## ランダムに付けたパーツ(ドロップ品用)。枠ごとに chance の確率で何か付く
static func roll_parts(core: String, rng: RandomNumberGenerator, chance := 0.45) -> Dictionary:
	var out := {}
	if core == "":
		return out
	for slot in SLOT_ORDER:
		var list := parts_for(core, slot)
		if list.is_empty() or rng.randf() > chance:
			continue
		out[slot] = list[rng.randi() % list.size()].id
	return out
